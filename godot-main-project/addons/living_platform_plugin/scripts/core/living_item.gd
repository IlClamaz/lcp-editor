@tool
extends Node3D
class_name LivingItem

# ==============================================================================
# COSTANTI E VARIABILI GLOBALI
# ==============================================================================
const OMEKA_TITLE_MAX_LEN: int = LivingConstants.OMEKA_TITLE_MAX_LEN
var MEDIA_SAVE_PATH: String = "res://downloaded_living_media"
var living_video_player_scene = load("res://addons/living_platform_plugin/scripts/media/video/living_video.tscn") if ResourceLoader.exists("res://addons/living_platform_plugin/scripts/media/video/living_video.tscn") else null
const LIVING_SLIDESHOW_SCENE_PATH := "res://addons/living_platform_plugin/scripts/media/slideshow/living_slideshow.tscn"
## Concrete visible medium type, set from Omeka participatory item type when instantiating.

@export var item_id: int = 0
@export_group("OMEKAS")
@export var title: String = ""
@export var modified: String = ""
@export_multiline var short_description: String = ""
@export_multiline var long_description: String = ""
@export_multiline var catalog_description: String = ""
@export var resource_class: int = 0
@export var components: Array[int] = []
@export var areas: Array[int] = []
@export var medium_uri: String = ""
@export var thumbnail_uri: String = ""

# ==============================================================================
# STATO BUILD E TRACKING
# ==============================================================================
enum BuildState { IDLE, FETCHING, SPAWNING_CHILDREN, DOWNLOADING, READY, ERROR }

signal build_state_changed(new_state: int)
signal build_finished(success: bool)
signal _dummy_success(filename: String, local_path: String, type: String)
signal _dummy_error(reason: String)

# Per tracciare lo stato dello scaricamento (quindi dei micro-cambiamenti) lato UI e capire se ci sono errori...
signal download_media_success(filename: String, path: String, type: String)
signal download_media_error(reason: String)
signal download_thumbnail_success(filename: String, path: String, type: String)
signal download_thumbnail_error(reason: String)

var _build_state: int = BuildState.IDLE  # Così teniamo traccia dello stato del nodo.
var build_state: int:
	get: return _build_state
	set(v):
		_build_state = v
		build_state_changed.emit(_build_state) # Quando cambia, mandiamo un messaggio con lo stato nuovo

var _pending_children: int = 0  # Contatore per sapere se ci sono ancora dei "figli" che devono terminare il download, quando finisce si fa -1 
var _pending_downloads: int = 0 # Simile a sopra, diventa 1 quando il nodo fa partire la richiesta HTTP per scaricare il media da Nextcloud. Torna a 0 quando il download è completato (o fallito)
var _is_using_cache: bool = false # Diventa true non appena il nodo legge il file JSON locale ed esegue il controllo (la "Probe") con Nextcloud. Se dopo i controlli scopre che deve scaricare di nuovo il file da internet (perché obsoleto o mancante), torna a false
var _must_reinstantiate_medium: bool = false # Diventa true solo ed esclusivamente se il file .glb è stato appena scaricato e sovrascritto sul disco.

# ==============================================================================
# CONTROLLI EDITOR E IMPOSTAZIONI
# ==============================================================================
@export_group("REFRESH AND MEDIUM")
@export_tool_button("Sincronizza Item da DB") var fetch_omeka_info_btn = fetch_omeka_info

@export var auto_fetch_metadata: bool = true
@export var auto_instantiate_children: bool = true
@export var auto_download_medium: bool = true
@export var auto_instantiate_medium: bool = true
@export var auto_recurse_children: bool = true

@export_tool_button("Instantiate Components and Areas") var instantiate_children_btn = instantiate_children
@export_tool_button("Instantiate Media") var instantiate_medium_btn = instantiate_medium

@export var media_filename: String
@export var media_path: String
@export var media_type: String
@export var participatory_item_type: String = ""
@export var thumbnail_path: String = ""
@export_group("")

## Prefetch tree from Fase 0: item_id -> friendly meta (no Omeka field names).
## When present, Fase 1 applies metadata from here and skips per-item GET.
var _omeka_tree: Dictionary = {}

func _ready() -> void:
	# true se è in esecuzione nell'editor...
	if not Engine.is_editor_hint(): print("Item '%s' ready." % self.name)

func set_item_visible(v: bool):
	for c in get_children():
		if c is LivingItem: (c as LivingItem).set_item_visible(v)

# ==============================================================================
# FLUSSO MASTER DI COSTRUZIONE DELL'ITEM
# ==============================================================================
func fetch_omeka_info():
	if auto_download_medium and not auto_instantiate_medium:
		print("Fase 1 (Download) per '%s'." % name)
	elif not auto_download_medium and auto_instantiate_medium:
		print("Fase 2 (Istanziazione) per '%s'." % name)
		
	_reset_build_tracking() # mettiamo i pending_children e pending_download a 0
	build_state = BuildState.FETCHING
	call_deferred("_run_build_process_async") # Quando l'editor è "libero" lo chiama

func _run_build_process_async() -> void:
	# Chiediamo i metadati a Omeka SOLO se ce n'è davvero bisogno
	if auto_fetch_metadata:
		var meta_ok = await _fetch_omeka_metadata_async() 
		if not meta_ok:
			_fail_build("Errore fetch JSON da Omeka per %s" % name)
			return

	# "Leggi il JSON di Omeka e, se scopri di essere composto da altri elementi o aree, 
	# crea subito i loro nodi base (es. LivingObject-1739) e attaccateli sotto".
	# genera lo scheletro della scena, quando facciamo la ricorsione
	# altrimenti lo fa solo per sè
	if auto_instantiate_children: 
		build_state = BuildState.SPAWNING_CHILDREN
		instantiate_children()

	# "Ora che hai aggiornato te stesso, prendi tutti i tuoi figli (LivingItem) 
	# e ordina anche a loro di aggiornarsi (chiamando il loro fetch_omeka_info())".
	if auto_recurse_children:
		for child in get_children():
			if child is LivingItem:
				child.auto_fetch_metadata = auto_fetch_metadata
				child.auto_instantiate_children = auto_instantiate_children
				child.auto_recurse_children = auto_recurse_children
				child.auto_download_medium = auto_download_medium
				child.auto_instantiate_medium = auto_instantiate_medium
				child._omeka_tree = _omeka_tree
				_begin_child_build(child) # aumenta i pending children
				child.fetch_omeka_info() # rilanciamo il flusso sui figli

	# Qui scarichiamo i media...
	# Controlla su Nextcloud se c'è un modello 3D o un'immagine legata a te. 
	# Se c'è (e se la cache è vecchia), scarica fisicamente il file .glb o .jpg nella cartella locale del PC
	if auto_download_medium:
		build_state = BuildState.DOWNLOADING
		_mark_download_started()
		await _sync_media_async()
		_mark_download_done()

	if auto_recurse_children and _pending_children > 0:
		while _pending_children > 0:
			if not is_inside_tree():
				return
			await get_tree().process_frame

	if auto_instantiate_medium:
		await _instantiate_medium_for_build()

	_try_emit_build_finished()

func _instantiate_medium_for_build() -> void:
	if Engine.is_editor_hint() and media_path != "" and _must_reinstantiate_medium:
		await _deferred_force_reimport_and_instantiate()
	else:
		await instantiate_medium()

# Quando cambia un media su nextcloud, 
# _must_reinstantiate_medium è true, quindi cancelliamo e reinstaziamo il media nuovo
func _deferred_force_reimport_and_instantiate() -> void:
	# Distruggiamo le vecchie istanze
	for child in get_children():
		if _is_living_medium_node(child):
			child.owner = null
			remove_child(child)
			child.queue_free()
			
	# Aspettiamo il prossimo frame per essere sicuri che i nodi siano spariti
	await get_tree().process_frame
	
	if not Engine.is_editor_hint() or media_path == "":
		await instantiate_medium()
		return
	
	var fs = _get_fs()
	
	# Aspettiamo se il LivingEnvironment sta ancora scansionando la Fase 1.5
	while fs.is_scanning():
		if not is_inside_tree(): return
		await get_tree().process_frame
		
	# I file .import sono già stati creati, ci basta costringere Godot a ignorare la cache
	var ext = media_path.get_extension().to_lower()
	if ext in ["glb", "gltf"]:
		var type_hint = "PackedScene"
		ResourceLoader.load(media_path, type_hint, ResourceLoader.CACHE_MODE_IGNORE)
	elif ext not in ["zip", "pck"]:
		# Ricarichiamo la RAM per tutti gli altri file (immagini, video, testi) 
		ResourceLoader.load(media_path, "", ResourceLoader.CACHE_MODE_IGNORE)
		
	# 4. Finalmente istanziamo
	await instantiate_medium()

# ==============================================================================
# METADATA + STRUTTURA
# ==============================================================================
func _fetch_omeka_metadata_async() -> bool:
	# Prefer prefetched friendly meta from Fase 0 (no extra HTTP).
	var cached := _get_prefetched_meta_for_self()
	if not cached.is_empty():
		_apply_prefetched_meta(cached)
		return true

	var living_root: Node = get_tree().edited_scene_root if Engine.is_editor_hint() else get_tree().current_scene
	if living_root == null: 
		return false
	
	var base_url := str(living_root.get("OMEKA_BASE_URL")).strip_edges().trim_suffix("/")
	var item_url := base_url + "/api/items?pretty_print=1&id=" + str(item_id)
	
	var response = await HTTPDownloader.request_json(self, item_url, 25.0)
	if not response.get("ok", false): 
		return false
	
	var data = response.get("json", [])
	if typeof(data) != TYPE_ARRAY or data.is_empty(): 
		return false
	var item_dict = data[0]
	if typeof(item_dict) != TYPE_DICTIONARY: 
		return false

	# Parse via prefetcher so LivingItem never knows Omeka field names.
	var meta := OmekaTreePrefetcher.new().parse_item_metadata(item_dict)
	_apply_prefetched_meta(meta)
	return true


func _get_prefetched_meta_for_self() -> Dictionary:
	if item_id <= 0 or _omeka_tree.is_empty():
		return {}
	if _omeka_tree.has(item_id):
		var meta = _omeka_tree[item_id]
		if typeof(meta) == TYPE_DICTIONARY and not meta.is_empty():
			return meta
	var str_id := str(item_id)
	if _omeka_tree.has(str_id):
		var meta_s = _omeka_tree[str_id]
		if typeof(meta_s) == TYPE_DICTIONARY and not meta_s.is_empty():
			return meta_s
	return {}


# Applies friendly meta from OmekaTreePrefetcher / LCP Sync (no Omeka JSON keys here).
func _apply_prefetched_meta(meta: Dictionary) -> void:
	title = str(meta.get(LivingConstants.OMEKA_META_TITLE, LivingConstants.OMEKA_DEFAULT_ITEM_TITLE))
	self.name = title.substr(0, OMEKA_TITLE_MAX_LEN)
	modified = str(meta.get(LivingConstants.OMEKA_META_MODIFIED, ""))
	short_description = str(meta.get(LivingConstants.OMEKA_META_SHORT_DESCRIPTION, ""))
	long_description = str(meta.get(LivingConstants.OMEKA_META_LONG_DESCRIPTION, ""))
	catalog_description = str(meta.get(LivingConstants.OMEKA_META_CATALOG_DESCRIPTION, ""))
	resource_class = int(meta.get(LivingConstants.OMEKA_META_RESOURCE_CLASS, 0))
	participatory_item_type = str(meta.get(LivingConstants.OMEKA_META_PARTICIPATORY_ITEM_TYPE, ""))
	medium_uri = str(meta.get(LivingConstants.OMEKA_META_MEDIUM_URI, ""))
	thumbnail_uri = str(meta.get(LivingConstants.OMEKA_META_THUMBNAIL_URI, ""))

	if meta.has("media_path") and str(meta["media_path"]) != "":
		media_path = str(meta["media_path"])
		media_filename = media_path.get_file()
		_must_reinstantiate_medium = true
	if meta.has("media_type") and str(meta["media_type"]) != "":
		media_type = str(meta["media_type"])
	if meta.has("thumbnail_path") and str(meta["thumbnail_path"]) != "":
		thumbnail_path = str(meta["thumbnail_path"])

	components.clear()
	for cid in meta.get(LivingConstants.OMEKA_META_COMPONENTS, []):
		components.append(int(cid))
	areas.clear()
	for aid in meta.get(LivingConstants.OMEKA_META_AREAS, []):
		areas.append(int(aid))

	notify_property_list_changed()


func _participatory_type_from_tree(component_id: int) -> String:
	var meta = {}
	if _omeka_tree.has(component_id):
		meta = _omeka_tree[component_id]
	elif _omeka_tree.has(str(component_id)):
		meta = _omeka_tree[str(component_id)]
	else:
		return ""
	if typeof(meta) != TYPE_DICTIONARY:
		return ""
	return str(meta.get(LivingConstants.OMEKA_META_PARTICIPATORY_ITEM_TYPE, ""))


# Uses _omeka_tree for typed spawn/replace when available.
# If tree is empty (manual Instantiate Children), creates generic LivingObject and does not replace.
# If type is known and an existing child has the wrong class, replace it keeping transform + LivingObject props.
func instantiate_children() -> void:
	var existing_children = {} # Questo serve al "refresh", se ho già un element o un'area con quell'id come figlio, non lo ricreo
	for child in get_children():
		# Scene-owned LivingTargetObject are not Omeka components — keep them out of orphan cleanup.
		if child is LivingItem and not (child is LivingTargetObject):
			existing_children[child.item_id] = child

	for c in components:
		var item_type := _participatory_type_from_tree(c)
		if existing_children.has(c):
			var old_child: LivingItem = existing_children[c]
			# Senza tipo noto non sostituiamo (evita replace aggressivi da bottone manuale).
			if item_type != "" and not _component_matches_type(old_child, item_type):
				print(
					"LivingItem: type mismatch for id %d (have %s, want '%s') — replacing node, keeping transform."
					% [c, old_child.get_class(), item_type]
				)
				_replace_living_component(old_child, c, item_type)
			existing_children.erase(c)
		else:
			var new_element := _create_living_component(c, item_type)
			add_child(new_element)
			if Engine.is_editor_hint(): new_element.owner = get_tree().edited_scene_root

	for a in areas:
		if existing_children.has(a):
			existing_children.erase(a)
		else:
			var new_area := LivingArea.new()
			new_area.item_id = a
			new_area.name = "LivingArea-" + str(a)
			add_child(new_area)
			if Engine.is_editor_hint(): new_area.owner = get_tree().edited_scene_root

	# il dizionario existing_children conterrà solo i nodi che erano presenti in Godot, 
	# ma che non sono stati depennati perché non c'erano nei dati di Omeka. 
	# Significa che il curatore ha cancellato quegli elementi dal database online
	for old_child in existing_children.values():  
		old_child.owner = null
		remove_child(old_child)
		old_child.queue_free()

	LivingTargetObject.ensure_under(self)


# True if node is already the class expected for this Omeka participatory type.
func _component_matches_type(node: LivingItem, participatory_item_type: String) -> bool:
	match participatory_item_type:
		LivingConstants.PARTICIPATORY_TYPE_SUONO:
			return node is LivingAudioObject
		LivingConstants.PARTICIPATORY_TYPE_OGGETTO:
			return node is Living3DModelObject
		LivingConstants.PARTICIPATORY_TYPE_OGGETTO_ANIMATO:
			return node is Living3DModelAnimatedObject
		LivingConstants.PARTICIPATORY_TYPE_CROWD:
			return node is LivingCrowdObject
		LivingConstants.PARTICIPATORY_TYPE_MODELLO_CONTENITORE:
			return node is LivingContainerModelObject
		LivingConstants.PARTICIPATORY_TYPE_STARGATE:
			return node is LivingStargateObject
		LivingConstants.PARTICIPATORY_TYPE_IMMAGINE:
			return node is LivingImageObject
		LivingConstants.PARTICIPATORY_TYPE_VIDEO:
			return node is LivingVideoObject
		LivingConstants.PARTICIPATORY_TYPE_SLIDESHOW:
			return node is LivingSlideShowObject
		LivingConstants.PARTICIPATORY_TYPE_VIDEO360:
			return node is LivingVideo360Object
		_:
			# Typed subclasses also `is LivingObject` — exclude them from the generic bucket.
			return node is LivingObject and not _is_typed_living_object(node)


func _is_typed_living_object(node: LivingItem) -> bool:
	return (
		node is LivingAudioObject
		or node is Living3DModelObject
		or node is LivingTargetObject
		or node is Living3DModelAnimatedObject
		or node is LivingCrowdObject
		or node is LivingContainerModelObject
		or node is LivingStargateObject
		or node is LivingFlatMediaObject
		or node is LivingVideo360Object
	)


# Creates the correct LivingItem subclass for a component id.
# Extend this match as new typed parents are introduced (Video, Image, …).
func _create_living_component(component_id: int, participatory_item_type: String) -> LivingItem:
	var node: LivingItem
	match participatory_item_type:
		LivingConstants.PARTICIPATORY_TYPE_SUONO:
			node = LivingAudioObject.new()
			node.name = "LivingAudioObject-" + str(component_id)
		LivingConstants.PARTICIPATORY_TYPE_OGGETTO:
			node = Living3DModelObject.new()
			node.name = "Living3DModelObject-" + str(component_id)
		LivingConstants.PARTICIPATORY_TYPE_OGGETTO_ANIMATO:
			node = Living3DModelAnimatedObject.new()
			node.name = "Living3DModelAnimatedObject-" + str(component_id)
		LivingConstants.PARTICIPATORY_TYPE_CROWD:
			node = LivingCrowdObject.new()
			node.name = "LivingCrowdObject-" + str(component_id)
		LivingConstants.PARTICIPATORY_TYPE_MODELLO_CONTENITORE:
			node = LivingContainerModelObject.new()
			node.name = "LivingContainerModelObject-" + str(component_id)
		LivingConstants.PARTICIPATORY_TYPE_STARGATE:
			node = LivingStargateObject.new()
			node.name = "LivingStargateObject-" + str(component_id)
		LivingConstants.PARTICIPATORY_TYPE_IMMAGINE:
			node = LivingImageObject.new()
			node.name = "LivingImageObject-" + str(component_id)
		LivingConstants.PARTICIPATORY_TYPE_VIDEO:
			node = LivingVideoObject.new()
			node.name = "LivingVideoObject-" + str(component_id)
		LivingConstants.PARTICIPATORY_TYPE_SLIDESHOW:
			node = LivingSlideShowObject.new()
			node.name = "LivingSlideShowObject-" + str(component_id)
		LivingConstants.PARTICIPATORY_TYPE_VIDEO360:
			node = LivingVideo360Object.new()
			node.name = "LivingVideo360Object-" + str(component_id)
		_:
			node = LivingObject.new()
			node.name = "LivingObject-" + str(component_id)
	node.item_id = component_id
	if participatory_item_type != "":
		node.participatory_item_type = participatory_item_type
	return node


func _replace_living_component(old_node: LivingItem, component_id: int, participatory_item_type: String) -> void:
	var snap := _snapshot_living_component(old_node)
	var child_index := old_node.get_index()
	var previous_owner := old_node.owner
	var preserved_helpers: Array[Node] = []
	for c in old_node.get_children():
		if c is LivingAnimationAnchor or c is LivingAnimationPath:
			old_node.remove_child(c)
			preserved_helpers.append(c)

	old_node.owner = null
	remove_child(old_node)
	old_node.queue_free()

	var fresh := _create_living_component(component_id, participatory_item_type)
	_restore_living_component(fresh, snap)
	add_child(fresh)
	move_child(fresh, child_index)
	var resolved_owner := previous_owner if previous_owner != null else (get_tree().edited_scene_root if Engine.is_editor_hint() else null)
	if Engine.is_editor_hint():
		fresh.owner = resolved_owner
	for helper in preserved_helpers:
		fresh.add_child(helper)
		if Engine.is_editor_hint() and resolved_owner != null:
			helper.owner = resolved_owner


func _snapshot_living_component(node: LivingItem) -> Dictionary:
	var snap := {
		"transform": node.transform,
		"visible": node.visible,
	}
	if node is LivingVisitableObject:
		snap["show_caption"] = (node as LivingVisitableObject).show_caption
	if node is LivingFlatMediaObject:
		var flat := node as LivingFlatMediaObject
		snap["curvature"] = flat.curvature
		snap["diagonal"] = flat.diagonal
	if node is Living3DModelObject:
		snap["face_visible"] = (node as Living3DModelObject).face_visible
	if node is Living3DModelAnimatedObject:
		var anim := node as Living3DModelAnimatedObject
		if "face_visible" in anim:
			snap["face_visible"] = anim.get("face_visible")
		snap["behavior_mode"] = anim.behavior_mode
		snap["move_speed"] = anim.move_speed
		snap["random_poses_playing"] = anim.random_poses_playing
		snap["moving"] = anim.moving
		snap["random_spawn"] = anim.random_spawn
		snap["autonomous_path_name"] = anim.autonomous_path_name
		snap["wander_radius"] = anim.wander_radius
		snap["path_target_mode"] = anim.path_target_mode
		snap["path_traversal_mode"] = anim.path_traversal_mode
		snap["extra_pose_chain_chance"] = anim.extra_pose_chain_chance
		snap["extra_pose_chain_min"] = anim.extra_pose_chain_min
		snap["extra_pose_chain_max"] = anim.extra_pose_chain_max
		snap["single_clip_name"] = anim.single_clip_name
		snap["single_clip_loop"] = anim.single_clip_loop
		snap["single_clip_motion_type"] = anim.single_clip_motion_type
		snap["single_clip_approach"] = anim.single_clip_approach
		snap["single_clip_anchor_name"] = anim.single_clip_anchor_name
		snap["single_clip_path_name"] = anim.single_clip_path_name
		snap["choreography_steps"] = anim.choreography_steps.duplicate()
		snap["loop_choreography"] = anim.loop_choreography
		snap["choreography_end_idle"] = anim.choreography_end_idle
	if node is LivingCrowdObject:
		snap["density"] = (node as LivingCrowdObject).density
	for meta_key in [LivingConstants.META_IS_BORN, LivingConstants.META_EDIT_GROUP, LivingConstants.META_EDIT_LOCK]:
		if node.has_meta(meta_key):
			snap["meta_%s" % meta_key] = node.get_meta(meta_key)
	return snap


func _restore_living_component(node: LivingItem, snap: Dictionary) -> void:
	if snap.has("transform"):
		node.transform = snap["transform"]
	if snap.has("visible"):
		node.visible = snap["visible"]
	if node is LivingVisitableObject:
		var visitable := node as LivingVisitableObject
		if snap.has("show_caption"):
			visitable.show_caption = snap["show_caption"]
	if node is LivingFlatMediaObject:
		var flat := node as LivingFlatMediaObject
		if snap.has("curvature"):
			flat.curvature = snap["curvature"]
		if snap.has("diagonal"):
			flat.diagonal = snap["diagonal"]
	if node is Living3DModelObject and snap.has("face_visible"):
		(node as Living3DModelObject).face_visible = snap["face_visible"]
	if node is Living3DModelAnimatedObject:
		var anim := node as Living3DModelAnimatedObject
		if snap.has("face_visible") and "face_visible" in anim:
			anim.set("face_visible", snap["face_visible"])
		if snap.has("behavior_mode"):
			anim.behavior_mode = snap["behavior_mode"]
		if snap.has("move_speed"):
			anim.move_speed = snap["move_speed"]
		if snap.has("random_poses_playing"):
			anim.random_poses_playing = snap["random_poses_playing"]
		if snap.has("moving"):
			anim.moving = snap["moving"]
		if snap.has("random_spawn"):
			anim.random_spawn = snap["random_spawn"]
		if snap.has("autonomous_path_name"):
			anim.autonomous_path_name = snap["autonomous_path_name"]
		if snap.has("wander_radius"):
			anim.wander_radius = snap["wander_radius"]
		if snap.has("path_target_mode"):
			anim.path_target_mode = snap["path_target_mode"]
		if snap.has("path_traversal_mode"):
			anim.path_traversal_mode = snap["path_traversal_mode"]
		if snap.has("extra_pose_chain_chance"):
			anim.extra_pose_chain_chance = snap["extra_pose_chain_chance"]
		if snap.has("extra_pose_chain_min"):
			anim.extra_pose_chain_min = snap["extra_pose_chain_min"]
		if snap.has("extra_pose_chain_max"):
			anim.extra_pose_chain_max = snap["extra_pose_chain_max"]
		if snap.has("single_clip_name"):
			anim.single_clip_name = snap["single_clip_name"]
		if snap.has("single_clip_loop"):
			anim.single_clip_loop = snap["single_clip_loop"]
		if snap.has("single_clip_motion_type"):
			anim.single_clip_motion_type = snap["single_clip_motion_type"]
		if snap.has("single_clip_approach"):
			anim.single_clip_approach = snap["single_clip_approach"]
		if snap.has("single_clip_anchor_name"):
			anim.single_clip_anchor_name = snap["single_clip_anchor_name"]
		if snap.has("single_clip_path_name"):
			anim.single_clip_path_name = snap["single_clip_path_name"]
		if snap.has("choreography_steps"):
			anim.choreography_steps.assign(snap["choreography_steps"])
		if snap.has("loop_choreography"):
			anim.loop_choreography = snap["loop_choreography"]
		if snap.has("choreography_end_idle"):
			anim.choreography_end_idle = snap["choreography_end_idle"]
	if node is LivingCrowdObject and snap.has("density"):
		(node as LivingCrowdObject).density = snap["density"]
	for meta_key in [LivingConstants.META_IS_BORN, LivingConstants.META_EDIT_GROUP, LivingConstants.META_EDIT_LOCK]:
		var snap_key := "meta_%s" % meta_key
		if snap.has(snap_key):
			node.set_meta(meta_key, snap[snap_key])

# ==============================================================================
# DOWNLOAD / SYNC
# ==============================================================================

# DOWNLOAD DEI MEDIA

# {  Formato CACHE
#   "media_path": "", # dal downloader, dove si trova nel filesystem
#   "media_remote_content_length": "", # fp con head
#   "media_remote_etag": "", # fp con head
#   "media_remote_last_modified": "", # fp con head
#   "media_type": "", # dal downloader
#   "thumb_path": "", # dal downloader
#   "thumb_source_uri": "" # dal downloader
# }
func _sync_media_async() -> void:
	if medium_uri == "" and thumbnail_uri == "": return #ad esempio i living_area...
	
	# definiamo il percorso della cartella dell'item, così sappiamo dove scaricare
	var item_dir = MEDIA_SAVE_PATH.path_join(str(item_id)) 
	if not DirAccess.dir_exists_absolute(item_dir): DirAccess.make_dir_recursive_absolute(item_dir)
			
	var cache_path = item_dir.path_join("cache_info.json")  
	var cache_data = _read_cache(cache_path) # vediamo se esiste e se c'è la otteniamo come dizionario
	
	_is_using_cache = true 
	_must_reinstantiate_medium = false
	var cleaned_item_dir := false

	# Se c'è l'uri e non è una cartella /s...
	if medium_uri != "" and not _looks_like_directory_medium_uri(medium_uri):
		
		var remote_fp = await _get_remote_fingerprint_async(medium_uri, "")
		var local_fp = _build_media_fingerprint_from_cache(cache_data) # Prendiamola dalla cache, se c'è il dizionario avrà valori pieni, altrimenti vuoti
		# Il file esiste già nel filesystem?
		var file_exists = cache_data.get("media_path", "") != "" and FileAccess.file_exists(cache_data["media_path"]) 
		var media_uri_changed = cache_data.has("media_source_uri") and str(cache_data.get("media_source_uri", "")) != medium_uri
		
		# QUA CI ENTRA SE: il file NON esiste (media mancante)
		# O se l'URI del media è cambiato
		# O se (ha una fingerprint remota valida E la fp online è DIVERSA dalla cache)
		if not file_exists or media_uri_changed or (_has_valid_media_fingerprint(remote_fp) and not _media_fingerprint_equal(remote_fp, local_fp)):
			print("Item %d: Media obsoleto o mancante. Pulizia cartella e avvio download..." % item_id)
			_is_using_cache = false # Quindi non stiamo usando la cache
			_must_reinstantiate_medium = true # Quindi dobbiamo reistanziare il media

			# Prima di pulire la cartella su disco rimuoviamo eventuali nodi media istanziati (evita lock file e riferimenti obsoleti).
			await _clear_instantiated_medium_children_async()
			_prepare_clean_item_dir(item_dir)
			cleaned_item_dir = true
			cache_data = {}
			media_path = ""
			media_type = ""
			media_filename = ""
			thumbnail_path = ""

			# QUI SCARICHIAMO EFFETTIVAMENTE, non entriamo finché non abbiamo il file
			var dl_res = await _download_file_async(medium_uri, item_dir, str(item_id) + "-", "")
			if dl_res.get("ok", false):
				media_path = dl_res["local_path"] # prendiamoli dal downloader
				media_type = dl_res["type"]
				media_filename = media_path.get_file()
				remote_fp["media_path"] = media_path # aggiorniamo la fp
				remote_fp["media_type"] = media_type
				remote_fp["media_source_uri"] = medium_uri
				_update_cache(cache_path, remote_fp) # mettiamo la fp nella cache
			
				if media_type == "application/zip":
					print("Item %d: È uno ZIP. Estrazione in corso (Fase 1)..." % item_id)
					_extract_zip_package(media_path, item_dir)
				
				if Engine.is_editor_hint():
					var fs = _get_fs()
					if fs != null:
						fs.update_file(media_path)
						# Aggiorniamo l'editor anche sulla cartella per fargli vedere i file estratti
						fs.update_file(item_dir)
				
				download_media_success.emit(media_filename, media_path, media_type) # aggiorniamo UI!
			else:
				if Engine.is_editor_hint():
					var fs = _get_fs()
					if fs != null:
						fs.update_file(item_dir)
				download_media_error.emit(dl_res["error"])
		else:
			print("Item %d: Cache file principale valida." % item_id)
			media_path = cache_data.get("media_path", "")
			media_type = cache_data.get("media_type", "")
			if media_type == "": media_type = _get_fallback_media_type(media_path)
			media_filename = media_path.get_file()
			if not cache_data.has("media_source_uri"):
				_update_cache(cache_path, {"media_source_uri": medium_uri})
			download_media_success.emit(media_filename, media_path, media_type)

	if thumbnail_uri != "": # Stessa cosa per la thumb e il suo path + uri...
		var thumb_exists = not cleaned_item_dir and cache_data.get("thumb_path", "") != "" and FileAccess.file_exists(cache_data["thumb_path"])
		if not thumb_exists or cache_data.get("thumb_source_uri", "") != thumbnail_uri:
			if not cleaned_item_dir and (medium_uri == "" or _looks_like_directory_medium_uri(medium_uri)):
				_prepare_clean_item_dir(item_dir)
				cleaned_item_dir = true
				cache_data = {}
			elif not cleaned_item_dir:
				_remove_file_and_import_if_inside_dir(str(cache_data.get("thumb_path", "")), item_dir)

			var dl_res = await _download_file_async(thumbnail_uri, item_dir, str(item_id) + "-thumbnail-", "")
			if dl_res.get("ok", false):
				thumbnail_path = dl_res["local_path"]
				_update_cache(cache_path, {"thumb_path": thumbnail_path, "thumb_source_uri": thumbnail_uri})
				download_thumbnail_success.emit(thumbnail_path.get_file(), thumbnail_path, "image/jpeg")
			else:
				download_thumbnail_error.emit(dl_res["error"])
		else:
			thumbnail_path = cache_data.get("thumb_path", "")
			download_thumbnail_success.emit(thumbnail_path.get_file(), thumbnail_path, "image/jpeg")

func _clear_instantiated_medium_children_async() -> void:
	var removed_any := false
	for child in get_children():
		if _is_living_medium_node(child):
			child.owner = null
			remove_child(child)
			child.queue_free()
			removed_any = true
	if removed_any and is_inside_tree():
		await get_tree().process_frame

func _prepare_clean_item_dir(item_dir: String) -> void:
	var normalized_root := MEDIA_SAVE_PATH.simplify_path().trim_suffix("/")
	var normalized_dir := item_dir.simplify_path().trim_suffix("/")
	if normalized_root == "" or normalized_dir == "" or normalized_dir == normalized_root:
		push_warning("LivingItem: rifiutata pulizia cartella non valida: %s" % item_dir)
		return
	if not normalized_dir.begins_with(normalized_root + "/"):
		push_warning("LivingItem: rifiutata pulizia cartella fuori da MEDIA_SAVE_PATH: %s" % item_dir)
		return

	if DirAccess.dir_exists_absolute(item_dir):
		_clear_directory_contents(item_dir)
	else:
		DirAccess.make_dir_recursive_absolute(item_dir)

func _clear_directory_contents(dir_path: String) -> bool:
	if not DirAccess.dir_exists_absolute(dir_path):
		return true
	var dir := DirAccess.open(dir_path)
	if dir == null:
		push_warning("LivingItem: impossibile aprire la cartella da pulire: %s" % dir_path)
		return false

	dir.include_hidden = true
	dir.include_navigational = false
	var list_err := dir.list_dir_begin()
	if list_err != OK:
		push_warning("LivingItem: list_dir_begin fallito per %s (%s)" % [dir_path, error_string(list_err)])
		return false

	var entries: Array[Dictionary] = []
	var entry_name := dir.get_next()
	while entry_name != "":
		if entry_name != "." and entry_name != "..":
			entries.append({
				"name": entry_name,
				"is_dir": dir.current_is_dir(),
			})
		entry_name = dir.get_next()
	dir.list_dir_end()

	var all_ok := true
	for entry in entries:
		var full_path := dir_path.path_join(str(entry["name"]))
		if bool(entry["is_dir"]):
			if not _clear_directory_contents(full_path):
				all_ok = false
			var rm_dir_err := DirAccess.remove_absolute(full_path)
			if rm_dir_err != OK and rm_dir_err != ERR_DOES_NOT_EXIST:
				push_warning("LivingItem: impossibile rimuovere sottocartella %s (%s)" % [full_path, error_string(rm_dir_err)])
				all_ok = false
		else:
			var rm_file_err := DirAccess.remove_absolute(full_path)
			if rm_file_err != OK and rm_file_err != ERR_DOES_NOT_EXIST:
				push_warning("LivingItem: impossibile rimuovere file %s (%s)" % [full_path, error_string(rm_file_err)])
				all_ok = false
	return all_ok

func _remove_file_and_import_if_inside_dir(file_path: String, item_dir: String) -> void:
	if file_path == "":
		return
	var normalized_dir := item_dir.simplify_path().trim_suffix("/")
	var normalized_file := file_path.simplify_path()
	if not normalized_file.begins_with(normalized_dir + "/"):
		return
	if FileAccess.file_exists(file_path):
		DirAccess.remove_absolute(file_path)
	var import_path := file_path + ".import"
	if FileAccess.file_exists(import_path):
		DirAccess.remove_absolute(import_path)

func _get_fallback_media_type(path: String, header_type: String = "") -> String:
	if header_type != "" and header_type != "application/octet-stream": return header_type
	var ext = path.get_extension().to_lower()
	if ext in ["png"]: return "image/png"
	elif ext in ["jpg", "jpeg"]: return "image/jpeg"
	elif ext in ["txt"]: return "text/plain"
	elif ext in ["ogg", "ogv"]: return "video/ogg"
	elif ext in ["glb", "gltf"]: return "model/gltf-binary"
	elif ext in ["zip", "pck"]: return "application/zip"
	return "application/octet-stream"

func _get_remote_fingerprint_async(uri: String, pwd: String) -> Dictionary:
	# Facciamo una HEAD, prendiamo solo l'etichetta del file
	var head_res = await HTTPDownloader.request_head(self, uri, 10.0, pwd)
	# Poi estraiamo la fingerprint
	var fp = _build_media_fingerprint_from_headers(head_res.get("headers", []))

	# Se la HEAD dovesse fallire, facciamo una GET
	if not head_res.get("ok", false) or not _has_valid_media_fingerprint(fp):
		var get_res = await HTTPDownloader.request_probe_get(self, uri, 10.0, pwd)
		if get_res.get("ok", false): return _build_media_fingerprint_from_headers(get_res.get("headers", []))
	return fp

func _download_file_async(uri: String, local_dir: String, prefix: String, pwd: String) -> Dictionary:
	var downloader := HTTPDownloader.new(uri, local_dir, prefix, _dummy_success, _dummy_error)
	downloader.remote_pwd = pwd.strip_edges()
	add_child(downloader) # Mettiamo il nodo HTTP come figlio

	var result = {"ok": false, "local_path": "", "error": "", "type": ""} # Viene riempito dal nodo http
	downloader.success_signal.connect(func(_fname, path, type):
		result["ok"] = true
		result["local_path"] = path # Qui avremo il path nel filesystem
		result["type"] = _get_fallback_media_type(path, type) # Qui nel caso in cui type non ci venga restituito, lo inferiamo dal path
	, CONNECT_ONE_SHOT)
	
	downloader.error_signal.connect(func(err): result["error"] = err, CONNECT_ONE_SHOT)
	downloader.do_download() # Qui avviene effettivamente il downoload

	while not result["ok"] and result["error"] == "":
		if not is_instance_valid(downloader) or downloader.is_queued_for_deletion():
			if result["error"] == "" and not result["ok"]: result["error"] = "Download interrotto."
			break # In caso di errori o cancellazioni del nodo, break
		await get_tree().process_frame # Non bloccante, aspettiamo finchè result non è pieno

	return result

func _read_cache(path: String) -> Dictionary: # Trasformiamo il json in un dizionario
	if FileAccess.file_exists(path):
		# Se esiste, leggiamo e poi trasformiamo in coppie chiave-valori
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(parsed) == TYPE_DICTIONARY: return parsed
	return {} # altrimenti ritorniamo

func _update_cache(path: String, new_data: Dictionary) -> void:
	var data = _read_cache(path)
	data.merge(new_data, true)
	var f = FileAccess.open(path, FileAccess.WRITE)
	if f: 
		f.store_string(JSON.stringify(data))
		f.close()

# QUESTO FORSE VIENE TOLTO, NON SO SE NE AVREMO, per ora solo l'env
# In quel caso, lo skippa perché ritorna false
func _looks_like_directory_medium_uri(uri: String) -> bool:
	if uri == "": return false
	if uri.contains("/public.php/dav/files/"):
		var marker := "/public.php/dav/files/"
		var idx := uri.find(marker)
		if idx == -1: return false
		var rest := uri.substr(idx + marker.length()).strip_edges().trim_suffix("/")
		return rest != "" and rest.split("/").size() == 1
	if uri.contains("/s/"): return not uri.ends_with("/download")
	return false

func _build_media_fingerprint_from_headers(headers: PackedStringArray) -> Dictionary:
	# Ritorniamo un dizionario con questi 3 campi, ottenuti dalla HEAD o dalla GET
	# Prendiamo tutti e tre per sicurezza, non è detto che dal server funzioni sempre etag
	return {
		"media_remote_etag": _get_header_value(headers, "etag"),
		"media_remote_last_modified": _get_header_value(headers, "last-modified"),
		"media_remote_content_length": _get_header_value(headers, "content-length")
	}

func _build_media_fingerprint_from_cache(cache_data: Dictionary) -> Dictionary:
	return {
		"media_remote_etag": str(cache_data.get("media_remote_etag", "")).strip_edges(),
		"media_remote_last_modified": str(cache_data.get("media_remote_last_modified", "")).strip_edges(),
		"media_remote_content_length": str(cache_data.get("media_remote_content_length", "")).strip_edges()
	}

func _has_valid_media_fingerprint(fingerprint: Dictionary) -> bool: # controlla che la fingerprint non sia nulla
	return (str(fingerprint.get("media_remote_etag", "")).strip_edges() != ""
		or str(fingerprint.get("media_remote_last_modified", "")).strip_edges() != ""
		or str(fingerprint.get("media_remote_content_length", "")).strip_edges() != "")

func _media_fingerprint_equal(a: Dictionary, b: Dictionary) -> bool:
	var a_etag := str(a.get("media_remote_etag", "")).strip_edges()
	var b_etag := str(b.get("media_remote_etag", "")).strip_edges()
	var a_lm := str(a.get("media_remote_last_modified", "")).strip_edges()
	var b_lm := str(b.get("media_remote_last_modified", "")).strip_edges()
	var a_len := str(a.get("media_remote_content_length", "")).strip_edges()
	var b_len := str(b.get("media_remote_content_length", "")).strip_edges()

	# 1. Controlliamo PRIMA l'ETag, che è il dato più sicuro e assoluto
	if a_etag != "" and b_etag != "": 
		return a_etag == b_etag
		
	# 2. Se per qualche motivo manca l'ETag, usiamo la combinazione data + peso
	if a_lm != "" and b_lm != "" and a_len != "" and b_len != "": 
		return a_lm == b_lm and a_len == b_len
		
	# 3. Fallback disperati
	if a_lm != "" and b_lm != "": return a_lm == b_lm
	if a_len != "" and b_len != "": return a_len == b_len
	return false

# Legge gli header ottenuti dalla get o dalla probe per la fp e ne estrae il valore
func _get_header_value(headers: PackedStringArray, header_name: String) -> String:
	var prefix := header_name.to_lower() + ":"
	for h in headers:
		var line := str(h)
		var low := line.to_lower()
		if low.begins_with(prefix):
			return line.substr(line.find(":") + 1).strip_edges()
	return ""

# ==============================================================================
# ISTANZIAZIONE E TRACKING ERRORI
# ==============================================================================
func _is_living_medium_node(child: Node) -> bool:
	return (
		child is Living3DModel
		or child is LivingTarget
		or child is LivingImage
		or child is LivingVideo
		or child is LivingVideo360
		or child is LivingText
		or child is LivingScene
		or child is LivingCrowd
		or child is Living3DModelAnimated
		or child is LivingSlideShow
		or child is LivingStargate
		or child is LivingAudio
		or child is AudioStreamPlayer
	)

func _participatory_type_needs_media_path(item_type: String) -> bool:
	return item_type in [
		LivingConstants.PARTICIPATORY_TYPE_IMMAGINE,
		LivingConstants.PARTICIPATORY_TYPE_VIDEO,
		LivingConstants.PARTICIPATORY_TYPE_VIDEO360,
		LivingConstants.PARTICIPATORY_TYPE_OGGETTO,
		LivingConstants.PARTICIPATORY_TYPE_OGGETTO_ANIMATO,
		LivingConstants.PARTICIPATORY_TYPE_CROWD,
		LivingConstants.PARTICIPATORY_TYPE_MODELLO_CONTENITORE,
		LivingConstants.PARTICIPATORY_TYPE_SUONO,
	]

func _participatory_type_is_structural(item_type: String) -> bool:
	return item_type in [
		LivingConstants.PARTICIPATORY_TYPE_AMBIENTE,
		LivingConstants.PARTICIPATORY_TYPE_AREA,
	]

func _find_living_medium_child() -> Node:
	for child in get_children():
		if _is_living_medium_node(child):
			return child
	return null

func instantiate_medium() -> void:
	if participatory_item_type == "":
		print("Skipping medium instantiation for '%s': No participatory item type." % self.name)
		return

	if _participatory_type_is_structural(participatory_item_type):
		return

	if _participatory_type_needs_media_path(participatory_item_type) and media_path == "":
		print("Skipping medium instantiation for '%s': No media path." % self.name)
		return

	# Nota particolare per lo Stargate: 
	# se è di tipo Stargate, non guardiamo il media_path ma cerchiamo direttamente se ha già un figlio stargate, 
	# in quel caso non facciamo nulla (perché magari è già stato istanziato e il media è lo stesso), 
	# altrimenti lo creiamo nuovo.
	# QUESTO SI FIXA USANDO CLASSI SPECIFICHE "MIDDLE" PER I VARI MEDIA.
	if participatory_item_type == LivingConstants.PARTICIPATORY_TYPE_STARGATE:
		var existing_medium := _find_living_medium_child()
		if existing_medium != null:
			return
	
	# Se stiamo usando la cache e non dobbiamo reinstanziare il medium, allora non facciamo nulla.
	if _is_using_cache and not _must_reinstantiate_medium:
		for child in get_children():
			if _is_living_medium_node(child):
				print("LivingItem: Media già presente e aggiornato.")
				return 

	for child in get_children():
		if _is_living_medium_node(child):
			child.owner = null
			remove_child(child)
			child.queue_free()
	
	var new_child = null
	
	match participatory_item_type:
		LivingConstants.PARTICIPATORY_TYPE_IMMAGINE:
			new_child = LivingImage.new()
			new_child.name = "LivingImage-" + str(item_id)
			new_child.image_path = media_path
		LivingConstants.PARTICIPATORY_TYPE_VIDEO:
			new_child = living_video_player_scene.instantiate()
			new_child.name = "LivingVideo-" + str(item_id)
			new_child.video_path = media_path
		LivingConstants.PARTICIPATORY_TYPE_VIDEO360:
			new_child = LivingVideo360.new()
			new_child.name = "LivingVideo360-" + str(item_id)
			new_child.video_path = media_path
		LivingConstants.PARTICIPATORY_TYPE_OGGETTO_ANIMATO:
			new_child = Living3DModelAnimated.new()
			new_child.name = "Living3DModelAnimated-" + str(item_id)
			new_child.model_path = media_path
		LivingConstants.PARTICIPATORY_TYPE_OGGETTO:
			new_child = Living3DModel.new()
			new_child.name = "Living3DModel-" + str(item_id)
			new_child.model_path = media_path
		LivingConstants.PARTICIPATORY_TYPE_CROWD:
			new_child = LivingCrowd.new()
			new_child.name = "LivingCrowd-" + str(item_id)
			new_child.model_path = media_path
		LivingConstants.PARTICIPATORY_TYPE_MODELLO_CONTENITORE:
			self.visible = true
			new_child = LivingScene.new()
			new_child.name = "LivingScene-" + str(item_id)
			new_child.pack_path = media_path
			var extract_dir = media_path.get_base_dir()
			self.set_meta(LivingConstants.META_EDIT_LOCK, true)
			new_child.set_meta(LivingConstants.META_EDIT_LOCK, true)
			new_child.extraction_dir = extract_dir
			new_child.entry_scene_path = extract_dir.path_join(LivingConstants.LIVING_ENVIRONMENT_TEMPLATE_FILENAME)
		LivingConstants.PARTICIPATORY_TYPE_SLIDESHOW:
			var slideshow_scene: PackedScene = load(LIVING_SLIDESHOW_SCENE_PATH)
			if slideshow_scene == null:
				push_error("LivingItem: impossibile caricare la scena slideshow: %s" % LIVING_SLIDESHOW_SCENE_PATH)
				return
			new_child = slideshow_scene.instantiate()
			new_child.name = "LivingSlideShow-" + str(item_id)
			if media_path != "":
				new_child.set("frame_model_path", media_path)
		LivingConstants.PARTICIPATORY_TYPE_STARGATE:
			new_child = LivingStargate.new()
			new_child.name = "LivingStargate-" + str(item_id)
		LivingConstants.PARTICIPATORY_TYPE_SUONO:
			new_child = LivingAudio.new()
			new_child.name = "LivingAudio-" + str(item_id)
			(new_child as LivingAudio).set_audio_path(media_path)
		_:
			push_error("Unknown participatory item type '%s' for item %d" % [participatory_item_type, item_id])
			return
	
	add_child(new_child)
	_must_reinstantiate_medium = false
	
	if Engine.is_editor_hint():
		var root = get_tree().edited_scene_root
		new_child.owner = root if root != null else self.owner
		_mark_unsaved()

func get_pending_downloads() -> int: return maxi(0, _pending_downloads) # prendiamo il massimo tra 0 e _pending_downloads
	
func _reset_build_tracking() -> void:
	_pending_children = 0
	_pending_downloads = 0

func _try_emit_build_finished() -> void:
	if _pending_children > 0 or _pending_downloads > 0: return
	build_state = BuildState.READY
	build_finished.emit(true)

func _fail_build(reason: String = "") -> void:
	if reason.strip_edges() != "": push_error(reason)
	build_state = BuildState.ERROR
	build_finished.emit(false)

func _begin_child_build(child: LivingItem) -> void:
	_pending_children += 1
	child.build_finished.connect(func(_success: bool): # Mi collego al segnale del figlio, 
		_pending_children -= 1
		_try_emit_build_finished() # quando finisce, provo a lanciare il build finished per il padre, solo effettivamente l'ultimo che finisce riuscirà a farlo lanciare
	, CONNECT_ONE_SHOT)

func _mark_download_started() -> void:
	_pending_downloads += 1
	build_state = BuildState.DOWNLOADING

func _mark_download_done() -> void:
	_pending_downloads -= 1
	if _pending_downloads < 0: _pending_downloads = 0 # Questione di sicurezza, con la rete potrebbe succedere
	_try_emit_build_finished()

func _extract_zip_package(zip_path: String, extraction_dir: String) -> void:
	var zip := ZIPReader.new()
	if zip.open(zip_path) != OK: return

	var uid_regex = RegEx.new()
	uid_regex.compile(" uid=\"uid://[^\"]*\"")
	var zip_files = zip.get_files()

	for file_name in zip_files:
		var content := zip.read_file(file_name)
		var out_path := extraction_dir.path_join(file_name)

		if file_name.ends_with(".tscn") or file_name.ends_with(".tres") or file_name.ends_with(".material"):
			var text = content.get_string_from_utf8()
			var modified = false
			
			if text.find("uid=\"uid://") != -1:
				text = uid_regex.sub(text, "", true)
				modified = true
			
			for dependency in zip_files:
				var original_path = "res://" + dependency
				var new_path = extraction_dir.path_join(dependency)
				if text.find(original_path) != -1:
					text = text.replace(original_path, new_path)
					modified = true
					
			if modified: content = text.to_utf8_buffer()

		var base_dir := out_path.get_base_dir()
		if not DirAccess.dir_exists_absolute(base_dir):
			DirAccess.make_dir_recursive_absolute(base_dir)
			
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		if f != null:
			f.store_buffer(content)
			f.close()
			
			# Avvisiamo l'Editor di questo specifico nuovo file estratto
			if Engine.is_editor_hint():
					var fs = _get_fs()
					if fs != null:
						fs.update_file(out_path)

	zip.close()

# Funzioni helper per nascondere EditorInterface al compilatore del gioco esportato
func _get_fs():
	if not Engine.is_editor_hint(): return null
	
	# Creiamo un micro-script fantasma in RAM
	var script = GDScript.new()
	script.source_code = "func execute():\n\treturn EditorInterface.get_resource_filesystem()"
	script.reload() # Lo compiliamo al volo
	
	# Creiamo un'istanza e la eseguiamo
	var obj = script.new()
	return obj.execute()

func _mark_unsaved():
	if not Engine.is_editor_hint(): return
	
	var script = GDScript.new()
	script.source_code = "func execute():\n\tEditorInterface.mark_scene_as_unsaved()"
	script.reload()
	
	var obj = script.new()
	obj.execute()
