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

	EditorInterface.set_current_feature_profile(profile_name)

	var settings := EditorInterface.get_editor_settings()
	if settings != null:
		settings.set("run/output/always_open_output_on_play", profile_name != CURATOR_PROFILE_NAME)

	print("LivingPlatform: Applied EditorFeatureProfile '%s'." % profile_name)
	return true
