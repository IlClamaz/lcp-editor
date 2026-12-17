@tool
extends RefCounted
class_name LivingToolsMenu

## Manages the Project -> Tools -> Living Culture Platform submenu and its dialogs,
## exposing all core plugin capabilities even when the Curator Dock UI is hidden.

signal toggle_dock_requested(show: bool)

const SUBMENU_NAME := "Living Culture Platform"

enum MenuId {
	TOGGLE_DOCK = 1,
	NEW_ENVIRONMENT = 2,
	DOWNLOAD_SCENE = 3,
	ENSURE_SETUP = 4,
	REBUILD_ENV = 5,
	UPLOAD_SCENE = 6,
	SYNC_DYNAMIC_PROPS = 7,
	CHECK_UPDATE = 8,
	SET_NEXTCLOUD_PASSWORD = 9,
}

enum ProfileMenuId {
	APPLY_CURATOR = 101,
	APPLY_DEVELOPER = 102,
	RESTORE_DEFAULT = 103,
}

var _plugin: EditorPlugin
var _editor_interface: EditorInterface
var _settings: LivingEditorSettings
var _scene_setup: LivingSceneSetup
var _instantiator: LivingEnvironmentInstantiator
var _remote: LivingRemoteSceneService
var _dl_progress: LivingDownloadProgress
var _updater: LivingPluginUpdater
var _dynamic_props_service := OmekaDynamicPropertiesTableService.new()

var _menu: PopupMenu
var _profile_menu: PopupMenu
var _dock_available: bool = true


func register(
	plugin: EditorPlugin,
	editor_interface: EditorInterface,
	settings: LivingEditorSettings,
	scene_setup: LivingSceneSetup,
	instantiator: LivingEnvironmentInstantiator,
	remote: LivingRemoteSceneService,
	dl_progress: LivingDownloadProgress,
	updater: LivingPluginUpdater,
	dock_available: bool,
	dock_visible: bool
) -> void:
	_plugin = plugin
	_editor_interface = editor_interface
	_settings = settings
	_scene_setup = scene_setup
	_instantiator = instantiator
	_remote = remote
	_dl_progress = dl_progress
	_updater = updater
	_dock_available = dock_available

	_menu = PopupMenu.new()
	_menu.name = "LivingCulturePlatformTools"

	_menu.add_check_item("Show Curator Dock", MenuId.TOGGLE_DOCK)
	var dock_idx := _menu.get_item_index(MenuId.TOGGLE_DOCK)
	_menu.set_item_checked(dock_idx, dock_visible and dock_available)
	_menu.set_item_disabled(dock_idx, not dock_available)

	_menu.add_separator()
	_menu.add_item("New Living Environment...", MenuId.NEW_ENVIRONMENT)
	_menu.add_item("Download Remote Scene...", MenuId.DOWNLOAD_SCENE)
	_menu.add_item("Ensure Camera & Lights in Scene", MenuId.ENSURE_SETUP)
	_menu.add_item("(Re-)build Current Environment", MenuId.REBUILD_ENV)
	_menu.add_item("Save & Upload Clean Scene", MenuId.UPLOAD_SCENE)
	_menu.add_item("Set Nextcloud Password...", MenuId.SET_NEXTCLOUD_PASSWORD)
	_menu.add_item("Sync Omeka Dynamic Properties", MenuId.SYNC_DYNAMIC_PROPS)

	_menu.add_separator()
	_profile_menu = PopupMenu.new()
	_profile_menu.name = "LivingCulturePlatformProfiles"
	_profile_menu.add_item("Apply Curator Profile", ProfileMenuId.APPLY_CURATOR)
	_profile_menu.add_item("Apply Developer Profile", ProfileMenuId.APPLY_DEVELOPER)
	_profile_menu.add_item("Restore Default Profile", ProfileMenuId.RESTORE_DEFAULT)
	_profile_menu.id_pressed.connect(_on_profile_menu_id_pressed)
	_menu.add_child(_profile_menu)
	_menu.add_submenu_item("Editor Feature Profile", _profile_menu.name)

	_menu.add_separator()
	_menu.add_item("Check / Pull Plugin Update (GitHub)...", MenuId.CHECK_UPDATE)

	_menu.id_pressed.connect(_on_menu_id_pressed)
	_plugin.add_tool_submenu_item(SUBMENU_NAME, _menu)

	if _updater != null and not _updater.check_finished.is_connected(_on_updater_check_finished):
		_updater.check_finished.connect(_on_updater_check_finished)
	_refresh_update_menu_label()


func unregister() -> void:
	if _updater != null and _updater.check_finished.is_connected(_on_updater_check_finished):
		_updater.check_finished.disconnect(_on_updater_check_finished)
	if _plugin != null:
		_plugin.remove_tool_menu_item(SUBMENU_NAME)
	if is_instance_valid(_profile_menu):
		_profile_menu.queue_free()
	if is_instance_valid(_menu):
		_menu.queue_free()
	_profile_menu = null
	_menu = null


func set_dock_checked(checked: bool) -> void:
	if _menu == null:
		return
	var idx := _menu.get_item_index(MenuId.TOGGLE_DOCK)
	if idx >= 0:
		_menu.set_item_checked(idx, checked and _dock_available)


func _on_menu_id_pressed(id: int) -> void:
	match id:
		MenuId.TOGGLE_DOCK:
			var idx := _menu.get_item_index(MenuId.TOGGLE_DOCK)
			var next_state := not _menu.is_item_checked(idx)
			_menu.set_item_checked(idx, next_state)
			toggle_dock_requested.emit(next_state)
		MenuId.NEW_ENVIRONMENT:
			_prompt_new_environment()
		MenuId.DOWNLOAD_SCENE:
			_prompt_download_scene()
		MenuId.ENSURE_SETUP:
			_ensure_setup_current_scene()
		MenuId.REBUILD_ENV:
			_rebuild_current_environment()
		MenuId.UPLOAD_SCENE:
			_upload_current_scene()
		MenuId.SET_NEXTCLOUD_PASSWORD:
			_prompt_set_nextcloud_password()
		MenuId.SYNC_DYNAMIC_PROPS:
			_sync_dynamic_properties()
		MenuId.CHECK_UPDATE:
			_handle_check_or_update()


func _on_profile_menu_id_pressed(id: int) -> void:
	match id:
		ProfileMenuId.APPLY_CURATOR:
			LivingProfileManager.apply_profile(LivingProfileManager.CURATOR_PROFILE_NAME)
		ProfileMenuId.APPLY_DEVELOPER:
			LivingProfileManager.apply_profile(LivingProfileManager.DEVELOPER_PROFILE_NAME)
		ProfileMenuId.RESTORE_DEFAULT:
			LivingProfileManager.apply_profile("")


func _ensure_setup_current_scene() -> void:
	var env := _settings.get_environment(_editor_interface)
	if env == null:
		_show_notice("Open a LivingEnvironment scene first.")
		return
	_scene_setup.ensure_all(env, _settings.edited_scene_root(_editor_interface))
	EditorInterface.mark_scene_as_unsaved()
	print("LivingPlatform: Camera and lights verified in current scene.")


func _rebuild_current_environment() -> void:
	var env := _settings.get_environment(_editor_interface)
	if env == null:
		_show_notice("Open a LivingEnvironment scene first.")
		return
	env.rebuild_environment()


func _upload_current_scene() -> void:
	var env := _settings.get_environment(_editor_interface)
	if env == null:
		_show_notice("Open a LivingEnvironment scene first.")
		return
	if _settings.edited_scene_root(_editor_interface).scene_file_path == "":
		_show_notice("Please save the scene locally before uploading.")
		return
	_editor_interface.save_scene()
	var env_id := int(env.item_id)
	var pwd := _settings.load_env_password(_editor_interface, env_id).strip_edges()
	if pwd == "":
		var auth_res := await LivingNextcloudAuthDialog.prompt_password(
			_editor_interface,
			_settings,
			env_id,
			"Enter the Nextcloud password to save and upload scenes:"
		)
		if not auth_res.get("confirmed", false):
			return
		pwd = str(auth_res.get("password", ""))
	await _run_tools_upload(env_id, pwd, true)


func _run_tools_upload(env_id: int, pwd: String, allow_retry: bool) -> void:
	var state := {"done": false, "ok": false, "msg": ""}
	var on_done := func(ok: bool, msg: String):
		state["done"] = true
		state["ok"] = ok
		state["msg"] = msg
	_remote.upload_finished.connect(on_done, CONNECT_ONE_SHOT)
	_remote.upload_scene(_editor_interface, pwd)

	var base_ctrl := _editor_interface.get_base_control() if _editor_interface != null else null
	var tree := base_ctrl.get_tree() if base_ctrl != null else null
	while not state["done"] and tree != null and is_instance_valid(base_ctrl):
		await tree.process_frame

	if state["ok"]:
		_show_notice(str(state["msg"]))
		return

	var err_msg := str(state["msg"])
	if allow_retry and LivingEditorSettings.is_auth_error(err_msg):
		var retry_res := await LivingNextcloudAuthDialog.prompt_password(
			_editor_interface,
			_settings,
			env_id,
			"Authentication failed (401). Please enter the Nextcloud password:"
		)
		if retry_res.get("confirmed", false):
			await _run_tools_upload(env_id, str(retry_res.get("password", "")), false)
			return

	_show_notice(err_msg)
	push_error("LivingPlatform: " + err_msg)


func _prompt_set_nextcloud_password() -> void:
	var env := _settings.get_environment(_editor_interface)
	var env_id := int(env.item_id) if env != null and int(env.item_id) > 0 else 0
	var res := await LivingNextcloudAuthDialog.prompt_password(_editor_interface, _settings, env_id)
	if res.get("confirmed", false) and env != null:
		env.nextsave_pwd = str(res.get("password", ""))


func _sync_dynamic_properties() -> void:
	var base_url := _settings.load_global_default_url(_editor_interface)
	var res := await _dynamic_props_service.fetch_and_save_dynamic_properties(_plugin, base_url)
	if not res.get("ok", false):
		_show_notice("Dynamic properties sync failed: %s" % str(res.get("error", "unknown")))
		return
	var fs := _editor_interface.get_resource_filesystem()
	if fs != null:
		fs.update_file(str(res.get("path", LivingConstants.STATE_JSON_PATH)))
	_show_notice("Synced %d dynamic property row(s)." % int(res.get("count", 0)))


func _prompt_new_environment() -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = "New Living Environment"

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)

	var url_edit := _add_labeled_line_edit(vbox, "Omeka Base URL:", _settings.load_global_default_url(_editor_interface))
	var id_spin := _add_labeled_int_spin(vbox, "Environment Item ID:", 1, 9999999, 1)
	var name_edit := _add_labeled_line_edit(vbox, "Scene Name (optional):", "")

	dialog.add_child(vbox)
	_editor_interface.get_base_control().add_child(dialog)

	dialog.confirmed.connect(func():
		var url := url_edit.text.strip_edges()
		var env_id := int(id_spin.value)
		var env_name := name_edit.text.strip_edges()
		if env_name == "":
			env_name = "env_%d" % env_id
		_settings.save_global_default_url(_editor_interface, url)
		_instantiator.run(env_id, env_name, url)
		dialog.queue_free()
	)
	dialog.canceled.connect(func():
		dialog.queue_free()
	)
	dialog.popup_centered(Vector2(420, 180))


func _prompt_download_scene() -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = "Download Remote Scene"

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)

	var env := _settings.get_environment(_editor_interface)
	var default_id := int(env.item_id) if env != null and int(env.item_id) > 0 else 1

	var url_edit := _add_labeled_line_edit(vbox, "Omeka Base URL:", _settings.load_global_default_url(_editor_interface))
	var id_spin := _add_labeled_int_spin(vbox, "Environment Item ID:", 1, 9999999, default_id)
	var file_edit := _add_labeled_line_edit(vbox, "Remote .tscn Filename:", "")
	var pwd_edit := _add_labeled_line_edit(vbox, "Nextcloud Password (optional):", _settings.load_env_password(_editor_interface, default_id))
	pwd_edit.secret = true

	dialog.add_child(vbox)
	_editor_interface.get_base_control().add_child(dialog)

	dialog.confirmed.connect(func():
		var url := url_edit.text.strip_edges()
		var env_id := int(id_spin.value)
		var fname := file_edit.text.strip_edges()
		var pwd := pwd_edit.text.strip_edges()
		_settings.save_global_default_url(_editor_interface, url)
		_remote.workflow_finished.connect(func(_ok: bool, msg: String):
			_show_notice(msg)
		, CONNECT_ONE_SHOT)
		_remote.download_and_setup_remote_scene(_plugin, _editor_interface, url, env_id, fname, pwd, _dl_progress)
		dialog.queue_free()
	)
	dialog.canceled.connect(func():
		dialog.queue_free()
	)
	dialog.popup_centered(Vector2(440, 230))


func _add_labeled_line_edit(parent: Control, label_text: String, initial: String) -> LineEdit:
	var lbl := Label.new()
	lbl.text = label_text
	parent.add_child(lbl)
	var edit := LineEdit.new()
	edit.text = initial
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(edit)
	return edit


func _add_labeled_int_spin(parent: Control, label_text: String, min_v: int, max_v: int, initial: int) -> SpinBox:
	var lbl := Label.new()
	lbl.text = label_text
	parent.add_child(lbl)
	var spin := SpinBox.new()
	spin.min_value = min_v
	spin.max_value = max_v
	spin.rounded = true
	spin.value = initial
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(spin)
	return spin


func _show_notice(msg: String) -> void:
	if _editor_interface == null:
		return
	var d := AcceptDialog.new()
	d.title = "Living Culture Platform"
	d.dialog_text = msg
	_editor_interface.get_base_control().add_child(d)
	d.confirmed.connect(func(): d.queue_free())
	d.canceled.connect(func(): d.queue_free())
	d.popup_centered()


func _on_updater_check_finished(_ok: bool, _update_available: bool, _latest_version: String, _message: String) -> void:
	_refresh_update_menu_label()


func _refresh_update_menu_label() -> void:
	if _menu == null or _updater == null:
		return
	var idx := _menu.get_item_index(MenuId.CHECK_UPDATE)
	if idx < 0:
		return
	if _updater.update_available:
		_menu.set_item_text(idx, "A new plugin version is available (%s) - Update..." % _updater.latest_version)
	else:
		_menu.set_item_text(idx, "Check / Pull Plugin Update (GitHub)...")


func _handle_check_or_update() -> void:
	if _updater == null:
		return
	var repo := _settings.load_github_repo(_editor_interface)
	if not _updater.update_available:
		var res := await _updater.check_for_updates(_plugin, repo)
		_refresh_update_menu_label()
		if not res.get("ok", false):
			_show_notice("Update check failed: %s" % str(res.get("message", "Error")))
			return
		if not res.get("update_available", false):
			_show_notice(str(res.get("message", "Plugin is already up to date.")))
			return
	prompt_install_update()


func prompt_install_update() -> void:
	if _updater == null or _editor_interface == null:
		return
	var dialog := ConfirmationDialog.new()
	dialog.title = "Plugin Update from GitHub"
	dialog.ok_button_text = "Update now"

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)

	var header := Label.new()
	header.text = "A new plugin version is available!\nCurrent version: %s  ->  New release: %s" % [
		_updater.get_installed_version(),
		_updater.latest_version
	]
	header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(header)

	var repo_lbl := Label.new()
	repo_lbl.text = "GitHub Repository (owner/repo):"
	vbox.add_child(repo_lbl)

	var repo_edit := LineEdit.new()
	repo_edit.text = _settings.load_github_repo(_editor_interface)
	repo_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(repo_edit)

	if _updater.latest_release_notes != "":
		var notes := TextEdit.new()
		notes.editable = false
		notes.text = _updater.latest_release_notes
		notes.custom_minimum_size = Vector2(420, 120)
		notes.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		vbox.add_child(notes)

	dialog.add_child(vbox)
	_editor_interface.get_base_control().add_child(dialog)

	dialog.confirmed.connect(func():
		var repo := repo_edit.text.strip_edges()
		if repo != "":
			_settings.save_github_repo(_editor_interface, repo)
		dialog.queue_free()
		_run_install_update(repo)
	)
	dialog.canceled.connect(func():
		dialog.queue_free()
	)
	dialog.popup_centered(Vector2(460, 240))


func _run_install_update(repo: String) -> void:
	var res := await _updater.download_and_install_update(_plugin, repo)
	_refresh_update_menu_label()
	if not res.get("ok", false):
		_show_notice(str(res.get("message", "Update failed.")))
		return

	var fs := _editor_interface.get_resource_filesystem()
	if fs != null:
		fs.scan()

	var restart_dialog := ConfirmationDialog.new()
	restart_dialog.title = "Update Complete"
	restart_dialog.dialog_text = str(res.get("message", "Plugin updated.")) + "\n\nDo you want to restart the editor now?"
	restart_dialog.ok_button_text = "Restart Editor"
	restart_dialog.cancel_button_text = "Later"
	_editor_interface.get_base_control().add_child(restart_dialog)
	restart_dialog.confirmed.connect(func():
		restart_dialog.queue_free()
		EditorInterface.restart_editor(true)
	)
	restart_dialog.canceled.connect(func():
		restart_dialog.queue_free()
	)
	restart_dialog.popup_centered()
