@tool
extends LivingFlatMediaObject
class_name LivingVideoObject

# Typed parent for Omeka "Video". Flat geometry + shared playback preview controls.

@export_group("BEHAVIOR")
@export_range(0.1, 1000.0, 0.1, "suffix:m") var trigger_area_distance: float = 10.0 :
	set(v):
		trigger_area_distance = maxf(v, 0.1)
		if not is_inside_tree():
			return
		apply_video_settings()


func _set(property: StringName, value: Variant) -> bool:
	if property == &"auto_pause_camera_distance":
		trigger_area_distance = float(value)
		return true
	return false

@export_group("VIDEO PREVIEW")
@export_tool_button("Play Video") var play_video_btn = play_video_preview
@export_tool_button("Toggle Pause") var toggle_pause_btn = toggle_pause_preview
@export_tool_button("Stop Video") var stop_video_btn = stop_video_preview


func _ready() -> void:
	super._ready()
	call_deferred("apply_video_settings")


func instantiate_medium() -> void:
	super.instantiate_medium()
	await get_tree().process_frame
	apply_video_settings()


func get_living_video_child() -> LivingVideo:
	for child in get_children():
		if child is LivingVideo:
			return child as LivingVideo
	return null


func build_video_settings() -> Dictionary:
	var raw_d: Variant = get("trigger_area_distance")
	var dist: float = 10.0 if raw_d == null else maxf(float(raw_d), 0.1)
	return {
		"trigger_area_distance": dist,
	}


func apply_video_settings() -> void:
	var video_child := get_living_video_child()
	if video_child == null:
		return
	video_child.apply_settings(build_video_settings())


func play_video_preview() -> void:
	apply_video_settings()
	var video_child := get_living_video_child()
	if video_child == null:
		push_warning("LivingVideoObject: nessun figlio LivingVideo — usa 'Instantiate Media'.")
		return
	video_child.play_video()


func toggle_pause_preview() -> void:
	var video_child := get_living_video_child()
	if video_child == null:
		return
	video_child.toggle_pause()


func stop_video_preview() -> void:
	var video_child := get_living_video_child()
	if video_child == null:
		return
	video_child.stop_video()
