# Questo è il nodo da utilizzare come radice della scena.
# Contiene le variabili globali utilizzate dai Living Items nella scena.
@tool
extends LivingItem
class_name LivingEnvironment

@export var OMEKA_BASE_URL: String = "https://omekas.livingculture.it"
## Omeka events for this environment (filled on editor rebuild / restore).
@export var omeka_events: Array[LivingEvent] = []
## Ordered Omeka item ids used by guided visit navigation.
@export var visit_path: Array[int] = []

var nextsave_pwd: String
var _rebuild_in_progress: bool = false
var _omeka_event_service := OmekaEventService.new()

## stream player for one-shot event triggered sounds
var _event_stream_player: AudioStreamPlayer

# ==============================================================================
# CONTROLLI EDITOR
# ==============================================================================
@export_tool_button("(Re-)build Environment") var rebuild_environment_btn = rebuild_environment
@export_tool_button("Save/Upload scene to server") var upload_scene_btn = upload_scene
@export_tool_button("List scenes in server") var list_remote_scenes_btn = list_remote_scenes

# ==============================================================================
# SEGNALI DI RETE
# ==============================================================================
signal scene_upload_success(save_name: String, remote_url: String)
signal scene_upload_error(reason: String)

signal scene_list_success(list: Array[Dictionary])
signal scene_list_error(reason: String)

signal scene_download_success(local_path: String)
signal scene_download_error(reason: String)

signal rebuild_completed(success: bool)
signal import_progress(text: String)

# ==============================================================================
# LIFECYCLE
# ==============================================================================
func _ready() -> void:
	super._ready()

	_event_stream_player = AudioStreamPlayer.new()
	add_child(_event_stream_player)

	_bootstrap_visit_path_runtime() # Usato per debug finché non abbiamo l'ordine degli oggetti da database
	# Scene-owned visit target (also ensured after instantiate_children / rebuild).
	LivingTargetObject.ensure_under.call_deferred(self)


func _enter_tree():
	scene_upload_success.connect(_on_scene_upload_success, CONNECT_DEFERRED)
	scene_upload_error.connect(_on_scene_upload_error, CONNECT_DEFERRED)
	scene_list_success.connect(_on_scene_list_success, CONNECT_DEFERRED)
	scene_list_error.connect(_on_scene_list_error, CONNECT_DEFERRED)


func _exit_tree():
	scene_upload_success.disconnect(_on_scene_upload_success)
	scene_upload_error.disconnect(_on_scene_upload_error)
	scene_list_success.disconnect(_on_scene_list_success)
	scene_list_error.disconnect(_on_scene_list_error)


func _ensure_self_is_root() -> bool:
	var scene_root: Node = null
	if Engine.is_editor_hint():
		scene_root = get_tree().edited_scene_root
	else:
		scene_root = get_tree().current_scene

	if self == scene_root:
		return true

	push_error("LivingEnvironment is supposed to be the root. self is '%s', while root is '%s'" % [self.name, scene_root.name])
	return false

# ==============================================================================
# FLUSSO DI RICOSTRUZIONE
# ==============================================================================
func rebuild_environment():
	if _rebuild_in_progress:
		print("LivingEnvironment: rebuild già in corso, ignoro richiesta duplicata.")
		return
	_rebuild_in_progress = true
	
	if build_finished.is_connected(_on_rebuild_guard_finished):
		build_finished.disconnect(_on_rebuild_guard_finished)
	build_finished.connect(_on_rebuild_guard_finished, CONNECT_ONE_SHOT)

	# =======================================================
	# FASE 0: Prefetch albero Omeka (tipi noti prima dello spawn)
	# =======================================================
	print("LivingEnvironment: Avvio FASE 0 (Prefetch albero Omeka)...")
	var prefetch_ok := await _prefetch_omeka_tree()
	if not prefetch_ok:
		_rebuild_in_progress = false
		if build_finished.is_connected(_on_rebuild_guard_finished):
			build_finished.disconnect(_on_rebuild_guard_finished)
		rebuild_completed.emit(false)
		return

	# =======================================================
	# FASE 1: Fetch e Download
	# =======================================================
	self.auto_fetch_metadata = true
	self.auto_instantiate_children = true
	self.auto_download_medium = true
	self.auto_instantiate_medium = false
	self.auto_recurse_children = true
	
	print("LivingEnvironment: Avvio FASE 1 (Fetch e Download)...")
	self.fetch_omeka_info()

	var all_finished = false
	while not all_finished:
		await get_tree().process_frame
		await get_tree().process_frame

		var all_items = self.find_children("*", "LivingItem", true, true)
		all_items.append(self)
		var finished_count = 0
		var tracked_count = 0
		for item in all_items:
			# Scene-owned targets are not part of the Omeka build graph.
			if item is LivingTargetObject and (item as LivingTargetObject).is_scene_target():
				continue
			tracked_count += 1
			if item.build_state == BuildState.READY or item.build_state == BuildState.ERROR:
				finished_count += 1

		if tracked_count > 0 and finished_count == tracked_count:
			all_finished = true

	if Engine.is_editor_hint():
		await _get_events()

	# =======================================================
	# FASE 1.5: ATTESA IMPORTAZIONE FILE DA PARTE DI GODOT
	# =======================================================
	print("LivingEnvironment: Download conclusi. Calcolo dei file da importare...")
	if Engine.is_editor_hint():
		var fs = _get_fs()
		if fs != null:
			var all_items = self.find_children("*", "LivingItem", true, true)
			all_items.append(self)
			
			# Contiamo quanti file devono essere importati
			var pending_files: Array[String] = []
			for item in all_items:
				var m_path = item.media_path
				var t_path = item.thumbnail_path
				var paths_to_check: Array[String] = [m_path, t_path]
				
				# Se è uno ZIP, controlliamo tutti i file estratti nella sua cartella!
				if item.media_type == "application/zip" and m_path != "":
					var extract_dir = m_path.get_base_dir()
					_collect_files_recursive(extract_dir, paths_to_check)
				
				for p in paths_to_check:
					if p != "" and FileAccess.file_exists(p):
						var ext = p.get_extension().to_lower()
						if ext in ["glb", "gltf", "png", "jpg", "jpeg", "hdr", "ogg", "wav", "mp3"]:
							var import_file := p + ".import"
							# Se l'item ha appena scaricato o il file su disco è più recente della ricevuta .import, eliminiamo quella vecchia per forzare il reimport.
							if FileAccess.file_exists(import_file) and (item._must_reinstantiate_medium or FileAccess.get_modified_time(p) > FileAccess.get_modified_time(import_file)):
								DirAccess.remove_absolute(import_file)
								
							# Se il file .import manca, lo mettiamo nella lista dei "ricercati"
							if not FileAccess.file_exists(import_file):
								if not pending_files.has(p): pending_files.append(p)

			# Se c'è almeno un file da importare, ci mettiamo in attesa blindata
			if pending_files.size() > 0:
				import_progress.emit("Verifying resources (%d files)..." % pending_files.size())
				print("LivingEnvironment: In attesa dell'importazione fisica di %d file..." % pending_files.size())
				
				# Se Godot sta già scansionando/reimportando, attendiamo prima di avviare un altro scan
				var pre_scan_wait := 0
				while fs.is_scanning() and pre_scan_wait < 600:
					await get_tree().create_timer(0.1).timeout
					pre_scan_wait += 1

				# Svegliamo l'Editor solo per i file ancora privi di .import
				var still_pending: Array[String] = []
				for p in pending_files:
					if not FileAccess.file_exists(p + ".import"):
						still_pending.append(p)
						fs.update_file(p)
				if still_pending.size() > 0 and not fs.is_scanning():
					fs.scan()
				
				# Non ci fidiamo di Godot, guardiamo i file sul disco e attendiamo la fine dello scan.
				# Finché il numero di .import continua a salire o l'editor sta importando non scatta il timeout.
				var idle_counter = 0
				var last_imported_count = -1
				while true:
					var imported_count = 0
					for p in pending_files:
						if FileAccess.file_exists(p + ".import"):
							imported_count += 1
					
					if imported_count != last_imported_count:
						last_imported_count = imported_count
						idle_counter = 0
						import_progress.emit("Importing resources (%d/%d)..." % [imported_count, pending_files.size()])
					elif not fs.is_scanning():
						idle_counter += 1
					
					# Usciamo quando tutti i .import esistono e lo scan dell'editor è terminato (o dopo 60s di inattività)
					if (imported_count >= pending_files.size() and not fs.is_scanning()) or idle_counter > 600:
						break
						
					await get_tree().create_timer(0.1).timeout

				print("LivingEnvironment: Tutte le risorse sono state importate con successo!")
			else:
				print("LivingEnvironment: Tutti i file sono già importati e pronti.")
	# =======================================================
	# FASE 2: Istanziazione
	# =======================================================
	print("LivingEnvironment: File pronti. Avvio FASE 2 (Istanziazione media)...")
	self.auto_fetch_metadata = false
	self.auto_instantiate_children = false
	self.auto_download_medium = false
	self.auto_instantiate_medium = true
	self.auto_recurse_children = true	
	
	# Aspettiamo che il giro di istanziazione sia totalmente finito, quando lo è lanciamo il segnale
	self.build_finished.connect(func(_succ: bool):
		rebuild_completed.emit(true)
	, CONNECT_ONE_SHOT)
	
	self.fetch_omeka_info()

func _on_rebuild_guard_finished(_success: bool) -> void:
	_rebuild_in_progress = false


# Fase 0: download full Omeka tree into _omeka_tree (friendly meta only).
func _prefetch_omeka_tree() -> bool:
	if item_id <= 0:
		push_error("LivingEnvironment: prefetch failed — invalid item_id.")
		return false

	var base_url := str(OMEKA_BASE_URL).strip_edges().trim_suffix("/")
	if base_url == "":
		push_error("LivingEnvironment: prefetch failed — OMEKA_BASE_URL is empty.")
		return false

	var prefetcher := OmekaTreePrefetcher.new()
	prefetcher.progress.connect(func(fetched: int, queued: int):
		import_progress.emit("Prefetch Omeka: %d done, %d queued" % [fetched, queued])
	)

	var result := await prefetcher.prefetch_tree(self, base_url, item_id)
	if not result.get("ok", false):
		push_error("LivingEnvironment: prefetch failed — %s" % str(result.get("error", "unknown")))
		_omeka_tree.clear()
		return false

	_omeka_tree = result.get("tree", {})
	print("LivingEnvironment: Prefetch OK — %d items." % _omeka_tree.size())
	return true


func _get_events() -> void:
	if item_id <= 0:
		push_warning("LivingEnvironment: skip event sync — invalid item_id.")
		return

	var base_url := str(OMEKA_BASE_URL).strip_edges().trim_suffix("/")
	if base_url == "":
		push_warning("LivingEnvironment: skip event sync — OMEKA_BASE_URL is empty.")
		return

	var result := await _omeka_event_service.fetch_events_for_environment(
		self,
		base_url,
		item_id
	)
	if not result.get("ok", false):
		push_warning(
			"LivingEnvironment: event sync failed for id %d (%s)."
			% [item_id, str(result.get("error", "unknown error"))]
		)
		omeka_events.clear()
		return

	omeka_events = result.get("events", [])
	_omeka_event_service.print_events_to_console(omeka_events, item_id, title)
	notify_property_list_changed()

# ==============================================================================
# FUNZIONALITA' SALVATAGGIO (UPLOAD, DOWNLOAD E LISTA)
# ==============================================================================
func upload_scene(custom_file_path: String = ""):
	var temp_upload_path := ""
	var path_to_upload := custom_file_path
	if path_to_upload == "":
		if self.scene_file_path == "":
			push_error("Scene has no file path (unsaved scene?)")
			scene_upload_error.emit("Scene has no file path (unsaved scene?)")
			return
		var clean_res := LivingSceneSanitizer.create_clean_scene_copy(self.scene_file_path)
		if not clean_res.get("ok", false):
			var err := str(clean_res.get("error", "Failed preparing scene for upload."))
			push_error(err)
			scene_upload_error.emit(err)
			return
		temp_upload_path = str(clean_res.get("temp_path", ""))
		path_to_upload = temp_upload_path

	var local_path := ProjectSettings.globalize_path(path_to_upload)
	var remote_name := path_to_upload.get_file()
	var remote_dir_uri = self.medium_uri
	var remote_pwd = self.nextsave_pwd
	
	print("Uploading file '%s' to '%s'" % [local_path, remote_dir_uri])

	if temp_upload_path != "":
		var cleanup := func(_a = "", _b = ""):
			if FileAccess.file_exists(temp_upload_path):
				DirAccess.remove_absolute(temp_upload_path)
		scene_upload_success.connect(func(_s, _u): cleanup.call(), CONNECT_ONE_SHOT)
		scene_upload_error.connect(func(_r): cleanup.call(), CONNECT_ONE_SHOT)

	var uploader = HTTPUploader.new(
		remote_dir_uri,
		remote_pwd,
		local_path,
		remote_name,
		scene_upload_success,
		scene_upload_error
	)
	add_child(uploader)
	uploader.do_upload()

func _on_scene_upload_success(save_name: String, remote_url: String):
	print("Scene '%s' successfully uploaded to '%s'" % [save_name, remote_url])

func _on_scene_upload_error(err: String):
	push_error("Scene upload failed: %s" % err)

func list_remote_scenes():
	var remote_dir_uri = self.medium_uri
	var remote_pwd = self.nextsave_pwd

	var lister = HTTPLister.new(
		remote_dir_uri,
		remote_pwd,
		scene_list_success,
		scene_list_error
	)
	add_child(lister)
	lister.do_list()

func _on_scene_list_success(file_list: Array[Dictionary]):
	var remote_scenes = []
	for f in file_list:
		var file_name: String = f["name"]
		var file_type: String = f["type"]

		if not file_type == "file": continue
		if not file_name.ends_with(".tscn"): continue

		remote_scenes.append(f)
		
	print("Got list of %s files. Recognized %s scenes:" % [file_list.size(), remote_scenes.size()])
	for s in remote_scenes:
		print("- %s" % s)

func _on_scene_list_error(err: String):
	push_error("Scene list failed: %s" % err)

func download_scene(remote_name: String):
	var local_dir = "res://curated_scenes/"
	if not DirAccess.dir_exists_absolute(local_dir):
		DirAccess.make_dir_recursive_absolute(local_dir)
		
	print("Downloading '%s' to '%s'" % [remote_name, local_dir])
	
	var downloader = HTTPDownloader.new(
		self.medium_uri, 
		local_dir, 
		"", 
		scene_download_success, 
		scene_download_error
	)
	
	downloader.remote_pwd = self.nextsave_pwd
	downloader.target_remote_file = remote_name
	add_child(downloader)
	downloader.do_download()
	
func _collect_files_recursive(dir_path: String, out_array: Array[String]) -> void:
	if not DirAccess.dir_exists_absolute(dir_path): return
	var d = DirAccess.open(dir_path)
	if d:
		d.list_dir_begin()
		var file_name = d.get_next()
		while file_name != "":
			if file_name != "." and file_name != "..":
				var full_path = dir_path.path_join(file_name)
				if d.current_is_dir():
					_collect_files_recursive(full_path, out_array)
				else:
					out_array.append(full_path)
			file_name = d.get_next()
		d.list_dir_end()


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


func _bootstrap_visit_path_runtime() -> void:
	if Engine.is_editor_hint() or not visit_path.is_empty():
		return

	visit_path = _collect_visit_item_ids_from_scene()
	if visit_path.is_empty():
		push_warning("LivingEnvironment: visit_path bootstrap found no LivingObject children.")


func _collect_visit_item_ids_from_scene() -> Array[int]:
	var ids: Array[int] = []
	var seen: Dictionary = {}
	for node in find_children("*", "LivingObject", true, false):
		if node is not Living3DModelObject and node is not LivingTargetObject and node is not LivingFlatMediaObject:
			# Skip Living3DModelObject, we want the parent LivingObject
			continue
		var object := node as LivingObject
		if object == null:
			continue
		var id: int = object.item_id
		if object is LivingTargetObject:
			id = (object as LivingTargetObject).get_effective_item_id()
		if id > 0 and not seen.has(id):
			ids.append(id)
			seen[id] = true
	return ids


# ==============================================================================
# AUDIO
# ==============================================================================


func play_sound(stream: AudioStream) -> void:

	# Load the stream
	if stream == null:
		push_error("LivingEnvironment.play_sound: stream is null")
		return

	print("Playing event sound ", stream, " loaded from ", stream.resource_path)
	_event_stream_player.stream = stream
	_event_stream_player.play()
