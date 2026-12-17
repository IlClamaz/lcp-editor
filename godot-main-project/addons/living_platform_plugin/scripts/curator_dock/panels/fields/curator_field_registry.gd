@tool
extends RefCounted
class_name CuratorFieldRegistry

## Typed Appearance / Behavior / Layout matrix for Living*Object (design doc).


func specs_for(target: Node) -> Array[CuratorFieldSpec]:
	var out: Array[CuratorFieldSpec] = []
	if target == null:
		return out

	# --- Appearance: flat media ---
	if target is LivingFlatMediaObject:
		var curv_spec := CuratorFieldSpec.make_float(
			"curvature", "Curvature", CuratorFieldSpec.Section.APPEARANCE,
			-360.0, 360.0, 0.1, "°", true
		).with_tooltip("Curvature angle applied to the flat media surface in degrees (0° is flat).")
		curv_spec.visible_if = func(t):
			return t is LivingFlatMediaObject and (t as LivingFlatMediaObject)._has_2d_in_children()
		out.append(curv_spec)

		var diag_spec := CuratorFieldSpec.make_float(
			"diagonal", "Diagonal", CuratorFieldSpec.Section.APPEARANCE,
			0.01, 50.0, 0.01, "m", false
		).with_tooltip("Diagonal size of the media display in meters.")
		diag_spec.visible_if = func(t):
			return t is LivingFlatMediaObject and (t as LivingFlatMediaObject)._has_2d_in_children()
		out.append(diag_spec)

	# --- Appearance: slideshow extras ---
	if target is LivingSlideShowObject:
		out.append(CuratorFieldSpec.make_float(
			"controls_offset_y", "Controls Offset Y", CuratorFieldSpec.Section.APPEARANCE,
			-5.0, 0.0, 0.01, "m", false
		).with_tooltip("Vertical offset in meters for the slideshow navigation controls relative to the frame."))
		out.append(CuratorFieldSpec.make_vector2(
			"frame_opening_reference_size", "Frame Opening Ref", CuratorFieldSpec.Section.APPEARANCE,
			0.001, 10.0, 0.001
		).with_tooltip("Reference opening dimensions (width, height) in meters used to fit the slideshow frame."))
		out.append(CuratorFieldSpec.make_float(
			"frame_surface_offset", "Frame Surface Offset", CuratorFieldSpec.Section.APPEARANCE,
			0.0, 0.05, 0.0001, "m", false
		).with_tooltip("Depth offset in meters between the slide surface and the frame opening."))

	# --- Appearance: 3D face ---
	if target is Living3DModelObject:
		var face := CuratorFieldSpec.make_bool(
			"face_visible", "Face Visible", CuratorFieldSpec.Section.APPEARANCE
		).with_tooltip("Show or hide the front-face mesh/collider of the 3D model.")
		face.visible_if = func(t):
			return t is Living3DModelObject and (t as Living3DModelObject)._has_face_in_children()
		out.append(face)

	# --- Appearance: target border ---
	if target is LivingTargetObject:
		out.append(CuratorFieldSpec.make_bool(
			"border_visible", "Border Visible", CuratorFieldSpec.Section.APPEARANCE
		).with_tooltip("Show or hide the floor border around this target."))
		out.append(CuratorFieldSpec.make_color(
			"border_color", "Border Color", CuratorFieldSpec.Section.APPEARANCE
		).with_tooltip("Color of the floor border frame and floor label."))
		out.append(CuratorFieldSpec.make_float(
			"border_thickness_h", "Border Thickness H", CuratorFieldSpec.Section.APPEARANCE,
			0.001, 5.0, 0.01, "m", false
		).with_tooltip("Horizontal width of the floor border strokes in meters."))
		out.append(CuratorFieldSpec.make_float(
			"border_thickness_v", "Border Thickness V", CuratorFieldSpec.Section.APPEARANCE,
			0.001, 5.0, 0.01, "m", false
		).with_tooltip("Vertical height/thickness of the floor border in meters."))
		out.append(CuratorFieldSpec.make_float(
			"border_corner_radius", "Border Corner Radius", CuratorFieldSpec.Section.APPEARANCE,
			0.0, 10.0, 0.01, "m", true
		).with_tooltip("Corner radius of the floor border in meters (0 = sharp rectangle; large values form an ellipse)."))
		out.append(CuratorFieldSpec.make_float(
			"border_y", "Border Y", CuratorFieldSpec.Section.APPEARANCE,
			-50.0, 50.0, 0.01, "m", false
		).with_tooltip("Vertical Y position of the floor border in meters (useful if the floor is above or below y=0)."))
		out.append(CuratorFieldSpec.make_string(
			"border_text", "Border Text", CuratorFieldSpec.Section.APPEARANCE
		).with_tooltip("Custom label displayed on the floor border (leave empty to use the object name)."))
		out.append(CuratorFieldSpec.make_bool(
			"border_text_visible", "Border Text Visible", CuratorFieldSpec.Section.APPEARANCE
		).with_tooltip("Show or hide the text label on the floor border."))
		out.append(CuratorFieldSpec.make_float(
			"border_name_font_size", "Border Font Size", CuratorFieldSpec.Section.APPEARANCE,
			1.0, 256.0, 1.0, "", false
		).with_tooltip("Font size of the floor border label (independent of object scale)."))
		out.append(CuratorFieldSpec.make_float(
			"chalk_wear", "Chalk Wear", CuratorFieldSpec.Section.APPEARANCE,
			0.0, 1.0, 0.01, "", true
		).with_tooltip("Chalk erosion amount for the floor border (0 = solid paint, 1 = dusty, broken strokes)."))

	# --- Appearance: Stargate caption text only ---
	if target is LivingStargateObject:
		out.append(CuratorFieldSpec.make_string(
			"stargate_caption_text", "Stargate Text", CuratorFieldSpec.Section.APPEARANCE
		).with_tooltip("Text displayed on the Stargate portal label."))

	# --- Behavior: show_caption + visit marker (LivingVisitableObject) ---
	if target is LivingVisitableObject:
		out.append(CuratorFieldSpec.make_bool(
			"show_caption", "Show Text", CuratorFieldSpec.Section.BEHAVIOR
		).with_tooltip("When enabled, displays the short HUD caption when the visitor inspects this object."))
		out.append(CuratorFieldSpec.make_bool(
			"show_visit_point", "Show Visit Point", CuratorFieldSpec.Section.BEHAVIOR
		).with_tooltip("Show or hide the 3D visit-point marker in the scene (the visit pose itself remains active)."))

	# --- Behavior: video ---
	if target is LivingVideoObject:
		out.append(CuratorFieldSpec.make_float(
			"trigger_area_distance", "Trigger Area Distance", CuratorFieldSpec.Section.BEHAVIOR,
			0.1, 1000.0, 0.1, "m", false
		).with_tooltip("Extension in meters of the front trigger area: controls appear on entry, and the video pauses and hides controls on exit."))

	# --- Behavior: slideshow ---
	if target is LivingSlideShowObject:
		out.append(CuratorFieldSpec.make_bool(
			"loop_slides", "Loop Slides", CuratorFieldSpec.Section.BEHAVIOR
		).with_tooltip("When enabled, advancing past the last slide loops back to the first slide."))

	# --- Behavior: audio ---
	if target is LivingAudioObject:
		out.append_array(_audio_behavior_specs())

	# --- Appearance & Behavior: animated 3D ---
	if target is Living3DModelAnimatedObject:
		out.append_array(_animated_3d_specs())

	# --- Behavior: crowd ---
	if target is LivingCrowdObject:
		out.append(CuratorFieldSpec.make_int(
			"density", "Density", CuratorFieldSpec.Section.BEHAVIOR, 1, 40, 1
		).with_tooltip("Number of crowd agents spawned in the area (higher values increase crowd density)."))

	return out


## Which Layout subsections to show for this target.
## Keys: "position", "rotation", "scale" -> bool
func layout_visibility(target: Node) -> Dictionary:
	var show_position: bool = true
	var show_rotation: bool = true
	var show_scale: bool = true

	if target is LivingFlatMediaObject:
		# Size is controlled via Appearance.diagonal
		show_scale = false
	elif target is LivingCrowdObject:
		show_rotation = false
		show_scale = false
	elif target is LivingAudioObject:
		show_rotation = false
		show_scale = false
	elif target is LivingVideo360Object:
		show_rotation = false
		show_scale = false
	elif target is LivingArea:
		show_scale = false

	return {
		"position": show_position,
		"rotation": show_rotation,
		"scale": show_scale,
		"visit_position": target is LivingVisitableObject,
		"visit_rotation": target is LivingVisitableObject,
	}


func _audio_behavior_specs() -> Array[CuratorFieldSpec]:
	var atten_keys := PackedStringArray([
		"ATTENUATION_INVERSE_DISTANCE",
		"ATTENUATION_INVERSE_SQUARE_DISTANCE",
		"ATTENUATION_LOGARITHMIC",
		"ATTENUATION_DISABLED",
	])
	var specs: Array[CuratorFieldSpec] = []
	specs.append(CuratorFieldSpec.make_bool("autoplay", "Autoplay", CuratorFieldSpec.Section.BEHAVIOR).with_tooltip(
		"Automatically start playing the audio when the scene starts."
	))
	specs.append(CuratorFieldSpec.make_bool("loop", "Loop", CuratorFieldSpec.Section.BEHAVIOR).with_tooltip(
		"Loop the audio playback continuously."
	))
	specs.append(CuratorFieldSpec.make_float("volume_db", "Volume", CuratorFieldSpec.Section.BEHAVIOR, -80.0, 24.0, 0.1, "dB").with_tooltip(
		"Base volume gain in decibels (dB)."
	))
	specs.append(CuratorFieldSpec.make_float("max_db", "Max dB", CuratorFieldSpec.Section.BEHAVIOR, -24.0, 6.0, 0.1, "dB").with_tooltip(
		"Maximum volume cap in decibels (dB) when close to the listener."
	))
	specs.append(CuratorFieldSpec.make_float("pitch_scale", "Pitch", CuratorFieldSpec.Section.BEHAVIOR, 0.01, 4.0, 0.01).with_tooltip(
		"Playback speed and pitch multiplier (1.0 = normal)."
	))
	specs.append(CuratorFieldSpec.make_float("unit_size", "Unit Size", CuratorFieldSpec.Section.BEHAVIOR, 0.1, 100.0, 0.1, "m").with_tooltip(
		"Distance in meters at which the audio stays at full volume before attenuation begins."
	))
	specs.append(CuratorFieldSpec.make_float("max_distance", "Max Distance", CuratorFieldSpec.Section.BEHAVIOR, 0.0, 4096.0, 0.1, "m").with_tooltip(
		"Maximum hearing distance in meters beyond which the audio is silent (0 = infinite)."
	))
	specs.append(CuratorFieldSpec.make_enum("attenuation_model", "Attenuation Model", CuratorFieldSpec.Section.BEHAVIOR, atten_keys).with_tooltip(
		"Distance attenuation curve used to decrease volume as the listener moves away."
	))
	specs.append(CuratorFieldSpec.make_int("max_polyphony", "Max Polyphony", CuratorFieldSpec.Section.BEHAVIOR, 1, 32, 1).with_tooltip(
		"Maximum number of simultaneous overlapping instances of this sound."
	))
	specs.append(CuratorFieldSpec.make_float("panning_strength", "Panning Strength", CuratorFieldSpec.Section.BEHAVIOR, 0.0, 1.0, 0.01).with_tooltip(
		"Stereo spatialization strength (0 = no directional panning, 1 = full 3D panning)."
	))
	specs.append(CuratorFieldSpec.make_string("bus", "Bus", CuratorFieldSpec.Section.BEHAVIOR).with_tooltip(
		"Name of the Godot audio bus used for playback (e.g., Master)."
	))
	specs.append(CuratorFieldSpec.make_float(
		"attenuation_filter_cutoff_hz", "Atten. Filter Cutoff", CuratorFieldSpec.Section.BEHAVIOR,
		10.0, 20000.0, 1.0, "Hz"
	).with_tooltip("Low-pass filter cutoff frequency in Hz applied as the listener moves away."))
	specs.append(CuratorFieldSpec.make_float(
		"attenuation_filter_db", "Atten. Filter dB", CuratorFieldSpec.Section.BEHAVIOR,
		-80.0, 0.0, 0.1, "dB"
	).with_tooltip("Attenuation in dB applied by the distance low-pass filter."))
	return specs


func _animated_3d_specs() -> Array[CuratorFieldSpec]:
	var specs: Array[CuratorFieldSpec] = []
	var is_auto := func(t): return t is Living3DModelAnimatedObject and (t as Living3DModelAnimatedObject).behavior_mode == Living3DModelAnimatedObject.BehaviorMode.AUTONOMOUS
	var is_single := func(t): return t is Living3DModelAnimatedObject and (t as Living3DModelAnimatedObject).behavior_mode == Living3DModelAnimatedObject.BehaviorMode.SINGLE_CLIP
	var is_choreo := func(t): return t is Living3DModelAnimatedObject and (t as Living3DModelAnimatedObject).behavior_mode == Living3DModelAnimatedObject.BehaviorMode.CHOREOGRAPHY

	# --- Appearance: Editor Animation Preview ---
	var prev_anim := CuratorFieldSpec.make_string_enum(
		"preview_animation", "Preview Clip", CuratorFieldSpec.Section.APPEARANCE,
		func(t): return (t as Living3DModelAnimatedObject).get_available_animation_names(true),
		true
	).with_tooltip("Select an animation clip to preview on the character in the editor.")
	prev_anim.is_transient = true
	specs.append(prev_anim)

	var prev_anchor := CuratorFieldSpec.make_string_enum(
		"preview_anchor_name", "Preview Anchor", CuratorFieldSpec.Section.APPEARANCE,
		func(t): return (t as Living3DModelAnimatedObject).get_available_anchor_names(Living3DModelAnimatedObject.PREVIEW_ANCHOR_SELF),
		false
	).with_tooltip("Anchor marker used to position the character during editor animation preview.")
	prev_anchor.is_transient = true
	specs.append(prev_anchor)

	var prev_time := CuratorFieldSpec.make_float(
		"preview_time", "Preview Time", CuratorFieldSpec.Section.APPEARANCE,
		0.0, 10.0, 0.01, "s", true
	).with_tooltip("Scrub the current timestamp (in seconds) of the previewed animation clip.")
	prev_time.is_transient = true
	prev_time.max_provider = func(t):
		return maxf((t as Living3DModelAnimatedObject).get_preview_duration(), 0.1)
	specs.append(prev_time)

	var btn_play_clip := CuratorFieldSpec.make_button(
		"▶ Play Clip", CuratorFieldSpec.Section.APPEARANCE,
		func(t): (t as Living3DModelAnimatedObject).toggle_preview_playback(),
		false
	).with_tooltip("Play or pause the selected preview animation clip in the 3D viewport.")
	btn_play_clip.active_if = func(t): return (t as Living3DModelAnimatedObject).is_clip_preview_playing()
	btn_play_clip.active_label = "⏸ Pause Clip"
	btn_play_clip.active_color = Color(0.18, 0.56, 0.36, 1.0)
	specs.append(btn_play_clip)

	var btn_play_beh := CuratorFieldSpec.make_button(
		"▶ Preview Behavior", CuratorFieldSpec.Section.APPEARANCE,
		func(t): (t as Living3DModelAnimatedObject).toggle_behavior_preview(),
		false
	).with_tooltip("Preview the character's configured runtime behavior in the 3D viewport.")
	btn_play_beh.active_if = func(t): return (t as Living3DModelAnimatedObject).is_behavior_preview_playing()
	btn_play_beh.active_label = "⏹ Stop Behavior Preview"
	btn_play_beh.active_color = Color(0.18, 0.56, 0.36, 1.0)
	specs.append(btn_play_beh)

	specs.append(CuratorFieldSpec.make_button(
		"⏹ Stop & Reset Preview", CuratorFieldSpec.Section.APPEARANCE,
		func(t): (t as Living3DModelAnimatedObject).stop_preview_playback(),
		true
	).with_tooltip("Stop any active editor preview and reset the character to its rest pose."))

	# --- Behavior: Mode + Conditional Parameters ---
	var mode_spec := CuratorFieldSpec.make_enum(
		"behavior_mode", "Mode", CuratorFieldSpec.Section.BEHAVIOR,
		PackedStringArray(["Autonomous", "Single Clip", "Choreography"])
	).with_tooltip("Character behavior mode: Autonomous (free AI movement and poses), Single Clip (plays one animation), or Choreography (sequence of steps).")
	mode_spec.refresh_after_change = true
	specs.append(mode_spec)

	specs.append(CuratorFieldSpec.make_float(
		"move_speed", "Move Speed", CuratorFieldSpec.Section.BEHAVIOR,
		0.0, 50.0, 0.1, "m/s", false
	).with_tooltip("Character walking speed in meters per second."))

	# Autonomous
	var moving_spec := CuratorFieldSpec.make_bool("moving", "Moving", CuratorFieldSpec.Section.BEHAVIOR).with_tooltip(
		"When enabled, the character walks autonomously in addition to playing poses."
	)
	moving_spec.visible_if = is_auto
	moving_spec.refresh_after_change = true
	specs.append(moving_spec)

	var poses_spec := CuratorFieldSpec.make_bool("random_poses_playing", "Random Poses", CuratorFieldSpec.Section.BEHAVIOR).with_tooltip(
		"When enabled, plays random animations from available pose clips (excluding idle and walk)."
	)
	poses_spec.visible_if = is_auto
	specs.append(poses_spec)

	var spawn_spec := CuratorFieldSpec.make_bool("random_spawn", "Random Spawn", CuratorFieldSpec.Section.BEHAVIOR).with_tooltip(
		"On startup, places the character at a random point within Wander Radius (or along the Patrol Path if configured in the Inspector)."
	)
	spawn_spec.visible_if = is_auto
	spawn_spec.refresh_after_change = true
	specs.append(spawn_spec)

	var wander_spec := CuratorFieldSpec.make_float(
		"wander_radius", "Wander Radius", CuratorFieldSpec.Section.BEHAVIOR,
		0.0, 50.0, 0.5, "m", false
	).with_tooltip("Maximum radius (in meters) around the object's origin within which random spawning and free wandering occur.")
	wander_spec.visible_if = func(t):
		if not is_auto.call(t):
			return false
		var obj := t as Living3DModelAnimatedObject
		return not obj.has_valid_autonomous_path() and (obj.moving or obj.random_spawn)
	specs.append(wander_spec)

	# Single Clip
	for s in [
		CuratorFieldSpec.make_string_enum(
			"single_clip_name", "Clip", CuratorFieldSpec.Section.BEHAVIOR,
			func(t): return (t as Living3DModelAnimatedObject).get_available_animation_names(false)
		).with_tooltip("Animation clip to play in Single Clip mode."),
		CuratorFieldSpec.make_bool("single_clip_loop", "Loop Clip", CuratorFieldSpec.Section.BEHAVIOR).with_tooltip(
			"Loop the selected single animation clip continuously."
		),
		CuratorFieldSpec.make_enum(
			"single_clip_motion_type", "Motion Type", CuratorFieldSpec.Section.BEHAVIOR,
			PackedStringArray(["In Place", "Non In Place"])
		).with_tooltip("Whether the clip animates in place or uses root/path motion (Non In Place)."),
		CuratorFieldSpec.make_enum(
			"single_clip_approach", "Approach", CuratorFieldSpec.Section.BEHAVIOR,
			PackedStringArray(["None", "Walk Direct"])
		).with_tooltip("How the character approaches the target anchor before playing the clip (None or Walk Direct)."),
		CuratorFieldSpec.make_string_enum(
			"single_clip_anchor_name", "Anchor", CuratorFieldSpec.Section.BEHAVIOR,
			func(t): return (t as Living3DModelAnimatedObject).get_available_anchor_names("")
		).with_tooltip("Optional 3D Anchor Marker where the character performs the single clip."),
	]:
		s.visible_if = is_single
		specs.append(s)

	# Choreography
	for s in [
		CuratorFieldSpec.make_bool("loop_choreography", "Loop Sequence", CuratorFieldSpec.Section.BEHAVIOR).with_tooltip(
			"Repeat the choreography step sequence continuously."
		),
		CuratorFieldSpec.make_bool("choreography_end_idle", "End in Idle", CuratorFieldSpec.Section.BEHAVIOR).with_tooltip(
			"Return to the idle animation after finishing the choreography sequence."
		),
		CuratorFieldSpec.make_button(
			"+ Add Choreography Step", CuratorFieldSpec.Section.BEHAVIOR,
			func(t): (t as Living3DModelAnimatedObject).add_choreography_step(),
			true
		).with_tooltip("Append a new step to the choreography sequence (configure steps in the Inspector)."),
	]:
		s.visible_if = is_choreo
		specs.append(s)

	# Anchor Marker Selector & Actions (Path tools remain available in the Godot Inspector)
	var helper_sel := CuratorFieldSpec.make_string_enum(
		"editor_helper_target", "Anchor Marker", CuratorFieldSpec.Section.BEHAVIOR,
		func(t): return (t as Living3DModelAnimatedObject).get_available_anchor_names(""),
		false
	).with_tooltip("Select an existing 3D Anchor Marker to highlight or delete it.")
	specs.append(helper_sel)
	specs.append(CuratorFieldSpec.make_button(
		"Select Marker in 3D", CuratorFieldSpec.Section.BEHAVIOR,
		func(t): (t as Living3DModelAnimatedObject).select_helper_in_editor(),
		false
	).with_tooltip("Select the chosen Anchor Marker node in the 3D viewport and Scene tree."))
	specs.append(CuratorFieldSpec.make_button(
		"Delete Marker", CuratorFieldSpec.Section.BEHAVIOR,
		func(t): (t as Living3DModelAnimatedObject).delete_selected_helper(),
		true
	).with_tooltip("Delete the chosen Anchor Marker node from the scene."))
	specs.append(CuratorFieldSpec.make_button(
		"+ Add Anchor Marker", CuratorFieldSpec.Section.BEHAVIOR,
		func(t): (t as Living3DModelAnimatedObject).spawn_anchor_marker(),
		true
	).with_tooltip("Spawn a new 3D Anchor Marker child node for positioning animations."))

	return specs
