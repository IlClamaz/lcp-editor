@tool
extends RefCounted
class_name LivingToolsMenu

## Manages the Project -> Tools -> Living Culture Platform submenu and its dialogs.

const SUBMENU_NAME := "Living Culture Platform"

enum MenuId {
	SET_NEXTCLOUD_PASSWORD = 1,
	CHECK_UPDATE = 2,
}

enum ProfileMenuId {
	APPLY_CURATOR = 101,
	APPLY_DEVELOPER = 102,
	RESTORE_DEFAULT = 103,
}

var _plugin: EditorPlugin
var _editor_interface: EditorInterface
var _settings: LivingEditorSettings
var _updater: LivingPluginUpdater

var _menu: PopupMenu
var _profile_menu: PopupMenu


func register(
	plugin: EditorPlugin,
	editor_interface: EditorInterface,
	settings: LivingEditorSettings,
	updater: LivingPluginUpdater
) -> void:
	_plugin = plugin
	_editor_interface = editor_interface
	_settings = settings
	_updater = updater

	_menu = PopupMenu.new()
	_menu.name = "LivingCulturePlatformTools"

	_menu.add_item("Set Nextcloud Password...", MenuId.SET_NEXTCLOUD_PASSWORD)

	_profile_menu = PopupMenu.new()
	_profile_menu.name = "LivingCulturePlatformProfiles"
	_profile_menu.add_item("Apply Curator Profile", ProfileMenuId.APPLY_CURATOR)
	_profile_menu.add_item("Apply Developer Profile", ProfileMenuId.APPLY_DEVELOPER)
	_profile_menu.add_item("Restore Default Profile", ProfileMenuId.RESTORE_DEFAULT)
	_profile_menu.id_pressed.connect(_on_profile_menu_id_pressed)
	_menu.add_child(_profile_menu)
	_menu.add_submenu_item("Editor Feature Profile", _profile_menu.name)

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


func _on_menu_id_pressed(id: int) -> void:
	match id:
		MenuId.SET_NEXTCLOUD_PASSWORD:
			_prompt_set_nextcloud_password()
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


func _prompt_set_nextcloud_password() -> void:
	var env := _settings.get_environment(_editor_interface)
	var env_id := int(env.item_id) if env != null and int(env.item_id) > 0 else 0
	var res := await LivingNextcloudAuthDialog.prompt_password(_editor_interface, _settings, env_id)
	if res.get("confirmed", false) and env != null:
		env.nextsave_pwd = str(res.get("password", ""))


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
	var ed_scale := _editor_interface.get_editor_scale()
	if ed_scale <= 0.0:
		ed_scale = 1.0
	var content_width := 420.0 * ed_scale

	var dialog := ConfirmationDialog.new()
	dialog.title = "Plugin Update from GitHub"
	dialog.ok_button_text = "Update now"
	dialog.wrap_controls = true

	var vbox := VBoxContainer.new()
	vbox.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	vbox.add_theme_constant_override("separation", 6)

	var header := Label.new()
	header.text = "A new plugin version is available!\nCurrent version: %s  ->  New release: %s" % [
		_updater.get_installed_version(),
		_updater.latest_version
	]
	header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.custom_minimum_size = Vector2(content_width, 0.0)
	vbox.add_child(header)

	var repo_lbl := Label.new()
	repo_lbl.text = "GitHub Repository (owner/repo):"
	vbox.add_child(repo_lbl)

	var repo_edit := LineEdit.new()
	repo_edit.text = _settings.load_github_repo(_editor_interface)
	repo_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	repo_edit.custom_minimum_size = Vector2(content_width, 0.0)
	vbox.add_child(repo_edit)

	if _updater.latest_release_notes != "":
		var notes := TextEdit.new()
		notes.editable = false
		notes.text = _updater.latest_release_notes
		notes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		notes.custom_minimum_size = Vector2(content_width, 140.0 * ed_scale)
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
	dialog.reset_size()
	dialog.popup_centered()
	dialog.reset_size.call_deferred()


func _run_install_update(repo: String) -> void:
	var res := await _updater.download_and_install_update(_plugin, repo)
	_refresh_update_menu_label()
	if not res.get("ok", false):
		_show_notice(str(res.get("message", "Update failed.")))
		return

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
		var fs := _editor_interface.get_resource_filesystem()
		if fs != null:
			fs.scan()
	)
	restart_dialog.popup_centered()
