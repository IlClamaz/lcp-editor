@tool
extends RefCounted
class_name LivingProfileManager

## Opt-in EditorFeatureProfile applicator (Curator / Developer / Default).

const CURATOR_PROFILE_NAME := "Curator"
const DEVELOPER_PROFILE_NAME := "Developer"
const PROFILE_BASE_DIR := "res://addons/living_platform_plugin/profiles"


static func apply_profile(profile_name: String) -> bool:
	if profile_name == "":
		EditorInterface.set_current_feature_profile("")
		_apply_editor_layout(false)
		var es := EditorInterface.get_editor_settings()
		if es != null:
			es.set("run/output/always_open_output_on_play", true)
		print("LivingPlatform: Restored default EditorFeatureProfile.")
		return true

	var source_path := PROFILE_BASE_DIR.path_join(profile_name + ".profile")
	if not FileAccess.file_exists(source_path):
		push_warning("LivingPlatform: Feature profile not found at %s" % source_path)
		return false

	var editor_paths := EditorInterface.get_editor_paths()
	var profiles_dir := editor_paths.get_config_dir().path_join("feature_profiles")
	var target_profile_path := profiles_dir.path_join(profile_name + ".profile")

	if not DirAccess.dir_exists_absolute(profiles_dir):
		DirAccess.make_dir_recursive_absolute(profiles_dir)

	var content := FileAccess.get_file_as_string(source_path)
	var f := FileAccess.open(target_profile_path, FileAccess.WRITE)
	if f == null:
		push_error("LivingPlatform: Cannot write feature profile to %s" % target_profile_path)
		return false
	f.store_string(content)
	f.close()

	# Force reload when re-applying an already active profile name.
	if EditorInterface.get_current_feature_profile() == profile_name:
		EditorInterface.set_current_feature_profile("")
	EditorInterface.set_current_feature_profile(profile_name)

	_apply_editor_layout(profile_name == CURATOR_PROFILE_NAME)
	EditorInterface.set_main_screen_editor("3D")

	var settings := EditorInterface.get_editor_settings()
	if settings != null:
		settings.set("run/output/always_open_output_on_play", profile_name != CURATOR_PROFILE_NAME)

	print("LivingPlatform: Applied EditorFeatureProfile '%s'." % profile_name)
	return true


static func _apply_editor_layout(curator_mode: bool) -> void:
	var base := EditorInterface.get_base_control()
	if base == null:
		return

	var fs := EditorInterface.get_file_system_dock()
	var right_ul := base.find_child("DockSlotRightUL", true, false) as TabContainer
	var left_br := base.find_child("DockSlotLeftBR", true, false) as TabContainer
	var insp_dock := _find_editor_dock(base, "Inspector")

	if curator_mode:
		if insp_dock != null and insp_dock.has_method("close"):
			insp_dock.call("close")
		if fs != null and right_ul != null:
			if fs.get_parent() != right_ul:
				fs.reparent(right_ul)
			if fs.has_method("open"):
				fs.call("open")
			_focus_dock_tab(right_ul, "Curator")
	else:
		if fs != null and left_br != null:
			if fs.get_parent() != left_br:
				fs.reparent(left_br)
			if fs.has_method("open"):
				fs.call("open")
		if insp_dock != null and insp_dock.has_method("open"):
			insp_dock.call("open")


static func _find_editor_dock(node: Node, target_name: String) -> Node:
	if node == null:
		return null
	if node.is_class("EditorDock") and str(node.name) == target_name:
		return node
	for child in node.get_children():
		var found := _find_editor_dock(child, target_name)
		if found != null:
			return found
	return null


static func _focus_dock_tab(tc: TabContainer, tab_name: String) -> void:
	if tc == null:
		return
	for i in range(tc.get_tab_count()):
		var ctrl := tc.get_tab_control(i)
		if tc.get_tab_title(i) == tab_name or (ctrl != null and str(ctrl.name) == tab_name):
			if ctrl != null and ctrl.has_method("make_visible"):
				ctrl.call_deferred("make_visible")
			else:
				tc.set_deferred("current_tab", i)
			return
