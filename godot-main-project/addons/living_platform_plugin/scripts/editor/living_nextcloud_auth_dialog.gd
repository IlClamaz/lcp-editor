@tool
extends RefCounted
class_name LivingNextcloudAuthDialog

## Shared Editor modal dialog to configure or prompt for a Nextcloud share password.
## Stores passwords strictly in Godot local EditorSettings (never in .tscn or Git).


static func prompt_password(
	editor_interface: EditorInterface,
	settings: LivingEditorSettings,
	env_id: int = 0,
	reason_text: String = ""
) -> Dictionary:
	if editor_interface == null or settings == null:
		return {"confirmed": false, "password": ""}

	var base_ctrl := editor_interface.get_base_control()
	if base_ctrl == null:
		return {"confirmed": false, "password": ""}

	var ed_scale := editor_interface.get_editor_scale()
	if ed_scale <= 0.0:
		ed_scale = 1.0

	var dialog := ConfirmationDialog.new()
	dialog.title = "Nextcloud Password"
	dialog.ok_button_text = "Save"
	dialog.wrap_controls = true

	var vbox := VBoxContainer.new()
	vbox.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	vbox.add_theme_constant_override("separation", 8)

	var desc := Label.new()
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(360.0 * ed_scale, 0.0)
	if reason_text.strip_edges() != "":
		desc.text = reason_text
	elif env_id > 0:
		desc.text = "Enter the Nextcloud password for Environment #%d (saved only in your local EditorSettings)." % env_id
	else:
		desc.text = "Enter the default Nextcloud password (saved only in your local EditorSettings)."
	vbox.add_child(desc)

	var pwd_edit := LineEdit.new()
	pwd_edit.secret = true
	pwd_edit.placeholder_text = "Nextcloud share password..."
	pwd_edit.text = settings.load_env_password(editor_interface, env_id)
	pwd_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pwd_edit.custom_minimum_size = Vector2(360.0 * ed_scale, 0.0)
	vbox.add_child(pwd_edit)

	var show_chk := CheckBox.new()
	show_chk.text = "Show password"
	show_chk.toggled.connect(func(pressed: bool):
		pwd_edit.secret = not pressed
	)
	vbox.add_child(show_chk)

	var default_chk := CheckBox.new()
	default_chk.text = "Use as default for all environments"
	default_chk.button_pressed = (env_id <= 0 or not settings.has_explicit_env_password(editor_interface, env_id))
	vbox.add_child(default_chk)

	dialog.add_child(vbox)
	base_ctrl.add_child(dialog)

	var result := {"done": false, "confirmed": false, "password": ""}

	var commit_accept := func():
		if result["done"]:
			return
		var pwd := pwd_edit.text.strip_edges()
		if default_chk.button_pressed or env_id <= 0:
			settings.save_default_nextcloud_password(editor_interface, pwd)
			if env_id > 0 and settings.has_explicit_env_password(editor_interface, env_id):
				settings.save_env_password(editor_interface, env_id, "")
		else:
			settings.save_env_password(editor_interface, env_id, pwd)
		result["confirmed"] = true
		result["password"] = pwd
		result["done"] = true

	dialog.confirmed.connect(func():
		commit_accept.call()
		dialog.queue_free()
	)
	dialog.canceled.connect(func():
		if not result["done"]:
			result["done"] = true
		dialog.queue_free()
	)
	pwd_edit.text_submitted.connect(func(_text: String):
		commit_accept.call()
		dialog.hide()
		dialog.queue_free()
	)

	dialog.reset_size()
	dialog.popup_centered()
	dialog.reset_size.call_deferred()
	pwd_edit.grab_focus()
	pwd_edit.select_all()

	var tree := base_ctrl.get_tree()
	while not result["done"] and tree != null and is_instance_valid(base_ctrl):
		await tree.process_frame

	return {"confirmed": result["confirmed"], "password": result["password"]}
