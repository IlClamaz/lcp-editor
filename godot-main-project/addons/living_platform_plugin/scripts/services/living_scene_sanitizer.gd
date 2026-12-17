@tool
extends RefCounted
class_name LivingSceneSanitizer

## Strips generated runtime/media child nodes from a LivingEnvironment scene
## before uploading a lightweight .tscn to Nextcloud.


## Recursively frees generated media children inside [param node], keeping structural
## LivingItem / camera / lights / stargate / game controller nodes intact.
static func clean_media_recursive(node: Node) -> void:
	if node == null:
		return
	for child in node.get_children():
		var is_protected := (
			child is LivingItem
			or child is LivingCamera
			or child is LivingLights
			or child is LivingStargate
			or child is LivingAnimationAnchor
			or child is LivingAnimationPath
			or child is GestureGameController
			or child is ExperienceController
			or child is SketcherGameController
			or child is SketcherGameCoordinator
		)
		if node is LivingItem and not is_protected:
			child.free()
		else:
			clean_media_recursive(child)


## Creates a temporary cleaned copy of [param scene_path] under user:// for upload.
## Returns { "ok": bool, "temp_path": String, "error": String }.
static func create_clean_scene_copy(scene_path: String) -> Dictionary:
	var trimmed := scene_path.strip_edges()
	if trimmed == "" or not FileAccess.file_exists(trimmed):
		return {"ok": false, "temp_path": "", "error": "Scene file not found: %s" % scene_path}

	var packed := load(trimmed) as PackedScene
	if packed == null:
		return {"ok": false, "temp_path": "", "error": "Failed loading scene for upload: %s" % trimmed}

	var temp_root := packed.instantiate(PackedScene.GEN_EDIT_STATE_DISABLED)
	if temp_root == null:
		return {"ok": false, "temp_path": "", "error": "Failed instantiating scene for upload."}

	clean_media_recursive(temp_root)

	var clean_packed := PackedScene.new()
	var pack_err := clean_packed.pack(temp_root)
	temp_root.free()
	if pack_err != OK:
		return {"ok": false, "temp_path": "", "error": "Failed packing cleaned scene (%s)." % str(pack_err)}

	var temp_upload_path := "user://".path_join(trimmed.get_file())
	var save_err := ResourceSaver.save(clean_packed, temp_upload_path)
	if save_err != OK:
		return {"ok": false, "temp_path": "", "error": "Impossible creating temporary clean file."}

	return {"ok": true, "temp_path": temp_upload_path, "error": ""}
