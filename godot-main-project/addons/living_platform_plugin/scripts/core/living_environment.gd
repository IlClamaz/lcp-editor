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
var _lcp_sync_pid: int = -1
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
	if _lcp_sync_pid > 0 and OS.is_process_running(_lcp_sync_pid):
		OS.kill(_lcp_sync_pid)
		_lcp_sync_pid = -1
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
	# FASE 0: LCP Sync (Python Worker - Download & Manifest)
	# =======================================================
	print("LivingEnvironment: Avvio FASE 0 (LCP Sync via Python)...")
	var sync_ok := await _run_lcp_sync_worker()
	if not sync_ok:
		_rebuild_in_progress = false
		if build_finished.is_connected(_on_rebuild_guard_finished):
			build_finished.disconnect(_on_rebuild_guard_finished)
		rebuild_completed.emit(false)
		return

	# =======================================================
	# FASE 1: Ricostruzione Gerarchia Nodi (Senza chiamate HTTP)
	# =======================================================
	self.auto_fetch_metadata = true
	self.auto_instantiate_children = true
	self.auto_download_medium = false
	self.auto_instantiate_medium = false
	self.auto_recurse_children = true
	self._omeka_tree = _omeka_tree
	
	print("LivingEnvironment: Avvio FASE 1 (Ricostruzione gerarchia da metadati offline)...")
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
							# Se il file su disco è più recente della ricevuta .import, eliminiamo quella vecchia per forzare il reimport.
							if FileAccess.file_exists(import_file) and FileAccess.get_modified_time(p) > FileAccess.get_modified_time(import_file):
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


# Esegue il sync worker Python esterno (lcp_sync.py) che scarica tutti i media e genera lcp_manifest.json
func _run_lcp_sync_worker() -> bool:
	if item_id <= 0:
		push_error("LivingEnvironment: LCP Sync fallito — invalid item_id.")
		return false

	var base_url := str(OMEKA_BASE_URL).strip_edges().trim_suffix("/")
	if not base_url.begins_with("http://") and not base_url.begins_with("https://"):
		base_url = "https://" + base_url
	if base_url == "https://":
		push_error("LivingEnvironment: LCP Sync fallito — OMEKA_BASE_URL è vuoto.")
		return false

	var script_path := ProjectSettings.globalize_path("res://addons/living_platform_plugin/tools/lcp_sync.py")
	if not FileAccess.file_exists(script_path):
		script_path = ProjectSettings.globalize_path("res://tools/lcp_sync.py")
		if not FileAccess.file_exists(script_path):
			push_error("LivingEnvironment: lcp_sync.py non trovato a: %s" % script_path)
			return false

	var dest_dir := ProjectSettings.globalize_path("res://downloaded_living_media")
	if not DirAccess.dir_exists_absolute(dest_dir):
		DirAccess.make_dir_recursive_absolute(dest_dir)

	import_progress.emit("Avvio LCP Sync Worker...")
	print("LivingEnvironment: Avvio lcp_sync.py per item %d su %s..." % [item_id, base_url])

	var python_bin := _find_python_executable()
	if python_bin == "":
		push_error("LivingEnvironment: Eseguibile Python (python/py) non trovato nel PATH di sistema.")
		return false

	var args: PackedStringArray = [
		"-u",
		script_path,
		"--url", base_url,
		"--id", str(item_id),
		"--profile", "engine",
		"--dest", dest_dir
	]
	if nextsave_pwd != "":
		args.append("--password")
		args.append(nextsave_pwd)

	var pipe_res := OS.execute_with_pipe(python_bin, args, false)
	var pid: int = int(pipe_res.get("pid", -1))
	if pipe_res.is_empty() or pid <= 0:
		push_error("LivingEnvironment: Impossibile avviare lcp_sync.py tramite pipe.")
		return false

	_lcp_sync_pid = pid
	var stdio: FileAccess = pipe_res.get("stdio")
	var stderr_pipe: FileAccess = pipe_res.get("stderr")
	var all_err: PackedStringArray = []

	while OS.is_process_running(pid):
		_drain_lcp_pipe(stdio, false, all_err)
		_drain_lcp_pipe(stderr_pipe, true, all_err)
		if not is_inside_tree():
			if OS.is_process_running(pid):
				OS.kill(pid)
			_lcp_sync_pid = -1
			return false
		await get_tree().create_timer(0.1).timeout

	_drain_lcp_pipe(stdio, false, all_err)
	_drain_lcp_pipe(stderr_pipe, true, all_err)

	var exit_code := OS.get_process_exit_code(pid)
	_lcp_sync_pid = -1

	if exit_code != 0:
		var err_msg := "Python worker terminato con codice %d:\n%s" % [exit_code, "\n".join(all_err)]
		push_error("LivingEnvironment: %s" % err_msg)
		return false

	# Carichiamo il manifest generato
	var manifest_path := "res://downloaded_living_media/lcp_manifest.json"
	if not FileAccess.file_exists(manifest_path):
		push_error("LivingEnvironment: %s non trovato dopo l'esecuzione di lcp_sync." % manifest_path)
		return false

	var manifest_file := FileAccess.open(manifest_path, FileAccess.READ)
	if manifest_file == null:
		push_error("LivingEnvironment: Impossibile leggere %s" % manifest_path)
		return false

	var json_str := manifest_file.get_as_text()
	manifest_file.close()

	var json_parser := JSON.new()
	if json_parser.parse(json_str) != OK:
		push_error("LivingEnvironment: Errore parsing JSON di %s: %s" % [manifest_path, json_parser.get_error_message()])
		return false

	var manifest = json_parser.data
	if typeof(manifest) != TYPE_DICTIONARY:
		push_error("LivingEnvironment: Formato manifest non valido (atteso dizionario).")
		return false

	# Popoliamo _omeka_tree
	_omeka_tree.clear()
	var items_dict: Dictionary = manifest.get("items", {})
	for k in items_dict.keys():
		var meta_val = items_dict[k]
		if typeof(meta_val) == TYPE_DICTIONARY:
			var int_id := int(k)
			if int_id > 0:
				_omeka_tree[int_id] = meta_val
			_omeka_tree[str(k)] = meta_val

	# Se la radice ha metadati ma non è in _omeka_tree con int_id
	if not _omeka_tree.has(item_id) and items_dict.has(str(item_id)):
		_omeka_tree[item_id] = items_dict[str(item_id)]

	# Popoliamo omeka_events
	omeka_events.clear()
	var raw_events = manifest.get("events", [])
	if typeof(raw_events) == TYPE_ARRAY:
		for ev_data in raw_events:
			if typeof(ev_data) == TYPE_DICTIONARY:
				omeka_events.append(_parse_manifest_event(ev_data))
		if not omeka_events.is_empty():
			_omeka_event_service.print_events_to_console(omeka_events, item_id, title)
			notify_property_list_changed()

	print("LivingEnvironment: LCP Sync completato con successo — %d items, %d eventi." % [_omeka_tree.size(), omeka_events.size()])
	return true


func _drain_lcp_pipe(pipe: FileAccess, is_stderr: bool, err_log: PackedStringArray) -> void:
	if pipe == null:
		return
	while true:
		var line := pipe.get_line()
		if line == "" and pipe.get_error() != OK:
			break
		var line_str := line.strip_edges()
		if line_str != "":
			print("[lcp_sync] %s" % line_str)
			if is_stderr:
				err_log.append(line_str)
			else:
				import_progress.emit(line_str)


func _find_python_executable() -> String:
	for cand in ["python", "py", "python3"]:
		var test_out: Array = []
		var code := OS.execute(cand, ["--version"], test_out, false)
		if code == 0:
			return cand
	return ""


func _parse_manifest_event(dict: Dictionary) -> LivingEvent:
	var event := LivingEvent.new()
	event.id = int(dict.get("id", 0))
	event.title = str(dict.get("title", "")).strip_edges()
	event.environment_id = int(dict.get("environment_id", item_id))
	
	var trigger_key := str(dict.get("trigger_type", "")).strip_edges().to_upper().replace(" ", "_").replace("-", "_")
	if trigger_key in LivingEvent.TriggerType:
		event.trigger_type = LivingEvent.TriggerType[trigger_key]
	else:
		event.trigger_type = LivingEvent.TriggerType.CONDITION_CHECK
		
	event.triggering_item_id = int(dict.get("triggering_item_id", 0))
	
	event.preconditions.clear()
	for p in dict.get("preconditions", []):
		event.preconditions.append(str(p).strip_edges())
		
	var action_key := str(dict.get("action", "")).strip_edges().to_upper().replace(" ", "_").replace("-", "_")
	if action_key in LivingEvent.ActionType:
		event.action = LivingEvent.ActionType[action_key]
	else:
		event.action = LivingEvent.ActionType.ACTIVATE_TRIGGER
		
	event.action_params.clear()
	for param in dict.get("action_params", []):
		event.action_params.append(int(param))
		
	event.effects.clear()
	for eff in dict.get("effects", []):
		event.effects.append(str(eff).strip_edges())
		
	return event


# Fase 0 Legacy (fallback): download full Omeka tree into _omeka_tree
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
