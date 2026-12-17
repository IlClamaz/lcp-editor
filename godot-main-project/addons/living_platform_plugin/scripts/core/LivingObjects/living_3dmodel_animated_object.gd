@tool
extends LivingObject
class_name Living3DModelAnimatedObject

# Typed parent for Omeka "OggettoAnimato".
# Owns behavior configuration (Autonomous / Single Clip / Choreography),
# editor animation & behavior preview, and child Anchor / Path helpers.

signal preview_state_changed(time_sec: float, duration_sec: float, clip_name: String, is_clip_playing: bool, is_behavior_playing: bool)

enum BehaviorMode {
	AUTONOMOUS,
	SINGLE_CLIP,
	CHOREOGRAPHY,
}

enum PathTargetMode {
	SEQUENTIAL,
	RANDOM_NODES,
	POINTS_ON_CURVE,
}

enum PathTraversalMode {
	FOLLOW_CURVE,
	CUT_ACROSS,
}

const PREVIEW_NONE := "[Nessuna]"
const PREVIEW_ANCHOR_SELF := "[Modello]"
const OPTION_NONE := ""

@export_group("BEHAVIOR")
@export var behavior_mode: BehaviorMode = BehaviorMode.AUTONOMOUS :
	set(v):
		behavior_mode = v
		notify_property_list_changed()
		if is_inside_tree():
			apply_animated_settings()

@export var move_speed: float = 2.0 :
	set(v):
		move_speed = maxf(0.0, v)
		if is_inside_tree():
			apply_animated_settings()

# --- Autonomous settings ---
@export_subgroup("Autonomous")
@export var moving: bool = true :
	set(v):
		moving = v
		if is_inside_tree():
			apply_animated_settings()
@export var random_poses_playing: bool = true :
	set(v):
		random_poses_playing = v
		if is_inside_tree():
			apply_animated_settings()
@export var random_spawn: bool = false :
	set(v):
		random_spawn = v
		if is_inside_tree():
			apply_animated_settings()
@export var autonomous_path_name: String = "" :
	set(v):
		autonomous_path_name = v
		notify_property_list_changed()
		if is_inside_tree():
			apply_animated_settings()
@export_range(0.0, 50.0, 0.5, "suffix:m") var wander_radius: float = 3.0 :
	set(v):
		wander_radius = maxf(0.0, v)
		if is_inside_tree():
			apply_animated_settings()
@export var path_target_mode: PathTargetMode = PathTargetMode.SEQUENTIAL :
	set(v):
		path_target_mode = v
		if is_inside_tree():
			apply_animated_settings()
@export var path_traversal_mode: PathTraversalMode = PathTraversalMode.FOLLOW_CURVE :
	set(v):
		path_traversal_mode = v
		if is_inside_tree():
			apply_animated_settings()
@export_range(0.0, 1.0, 0.01) var extra_pose_chain_chance: float = 0.35 :
	set(v):
		extra_pose_chain_chance = clampf(v, 0.0, 1.0)
		if is_inside_tree():
			apply_animated_settings()
@export_range(2, 6, 1) var extra_pose_chain_min: int = 2 :
	set(v):
		extra_pose_chain_min = clampi(v, 2, 6)
		if is_inside_tree():
			apply_animated_settings()
@export_range(2, 6, 1) var extra_pose_chain_max: int = 3 :
	set(v):
		extra_pose_chain_max = clampi(v, 2, 6)
		if is_inside_tree():
			apply_animated_settings()

# --- Single Clip settings ---
@export_subgroup("Single Clip")
@export var single_clip_name: String = "" :
	set(v):
		single_clip_name = v
		if is_inside_tree():
			apply_animated_settings()
@export var single_clip_loop: bool = true :
	set(v):
		single_clip_loop = v
		if is_inside_tree():
			apply_animated_settings()
@export var single_clip_motion_type: LivingAnimationStep.MotionType = LivingAnimationStep.MotionType.IN_PLACE :
	set(v):
		single_clip_motion_type = v
		if is_inside_tree():
			apply_animated_settings()
@export var single_clip_approach: LivingAnimationStep.ApproachMode = LivingAnimationStep.ApproachMode.NONE :
	set(v):
		single_clip_approach = v
		if is_inside_tree():
			apply_animated_settings()
@export var single_clip_anchor_name: String = "" :
	set(v):
		single_clip_anchor_name = v
		if is_inside_tree():
			apply_animated_settings()
@export var single_clip_path_name: String = "" :
	set(v):
		single_clip_path_name = v
		if is_inside_tree():
			apply_animated_settings()

# --- Choreography settings ---
@export_subgroup("Choreography")
@export var choreography_steps: Array[LivingAnimationStep] = [] :
	set(v):
		choreography_steps = v
		if is_inside_tree():
			apply_animated_settings()
@export var loop_choreography: bool = false :
	set(v):
		loop_choreography = v
		if is_inside_tree():
			apply_animated_settings()
@export var choreography_end_idle: bool = true :
	set(v):
		choreography_end_idle = v
		if is_inside_tree():
			apply_animated_settings()

@export_subgroup("Helpers")
@export var editor_helper_target: String = ""
@export_tool_button("Select Helper in 3D") var _btn_select_helper: Callable = select_helper_in_editor
@export_tool_button("Delete Helper") var _btn_delete_helper: Callable = delete_selected_helper
@export_tool_button("+ Add Anchor Marker") var _btn_add_anchor: Callable = spawn_anchor_marker
@export_tool_button("+ Add Walk Path") var _btn_add_path: Callable = spawn_walk_path
@export_tool_button("+ Add Choreography Step") var _btn_add_step: Callable = add_choreography_step

@export_group("ANIMATION PREVIEW")
@export var preview_animation: String = PREVIEW_NONE :
	set(v):
		preview_animation = v
		if _internal_preview_sync:
			return
		if Engine.is_editor_hint() and is_inside_tree():
			_stop_behavior_preview_only()
			_preview_playing = false
			preview_time = 0.0
			_apply_editor_preview()
			_emit_preview_state()
			notify_property_list_changed()
@export var preview_anchor_name: String = PREVIEW_ANCHOR_SELF :
	set(v):
		preview_anchor_name = v
		if Engine.is_editor_hint() and is_inside_tree():
			_apply_editor_preview()
@export_range(0.0, 10.0, 0.01, "suffix:s") var preview_time: float = 0.0 :
	set(v):
		preview_time = maxf(0.0, v)
		if _internal_preview_sync:
			return
		if Engine.is_editor_hint() and is_inside_tree() and not _preview_playing and not _behavior_preview_active:
			_apply_editor_preview()
@export_tool_button("Play / Pause Clip") var _btn_play_preview: Callable = toggle_preview_playback
@export_tool_button("Preview Behavior (Play / Stop)") var _btn_preview_behavior: Callable = toggle_behavior_preview
@export_tool_button("Stop & Reset Preview") var _btn_stop_preview: Callable = stop_preview_playback
@export_tool_button("Refresh Animations") var _btn_refresh_anims: Callable = refresh_editor_lists

var _preview_playing: bool = false
var _behavior_preview_active: bool = false
var _behavior_preview_run_id: int = 0
var _preview_sync_ready_group: String = ""
var _internal_preview_sync: bool = false


func _ready() -> void:
	super._ready()
	call_deferred("apply_animated_settings")
	if Engine.is_editor_hint():
		call_deferred("notify_property_list_changed")


func _process(delta: float) -> void:
	if not Engine.is_editor_hint():
		return

	if _behavior_preview_active:
		var child := get_living_3dmodel_animated_child()
		if child != null and child.ap != null and child.ap.current_animation != "":
			var cur_anim := str(child.ap.current_animation)
			var anim := child.ap.get_animation(cur_anim) if child.ap.has_animation(cur_anim) else null
			var dur := anim.length if anim != null else 0.0
			var pos := clampf(child.ap.current_animation_position, 0.0, maxf(dur, 0.0))
			_internal_preview_sync = true
			preview_animation = cur_anim
			preview_time = pos
			_internal_preview_sync = false
			preview_state_changed.emit(pos, dur, cur_anim, false, true)
		return

	if not _preview_playing:
		return
	var dur := get_preview_duration()
	if dur <= 0.0:
		stop_preview_playback()
		return
	_internal_preview_sync = true
	preview_time = fmod(preview_time + delta, dur)
	_internal_preview_sync = false
	_apply_editor_preview()
	_emit_preview_state()


func _notification(what: int) -> void:
	if what == NOTIFICATION_EDITOR_PRE_SAVE:
		stop_preview_playback()


func _exit_tree() -> void:
	if Engine.is_editor_hint():
		_preview_playing = false
		_stop_behavior_preview_only()
	super._exit_tree()


func instantiate_medium() -> void:
	super.instantiate_medium()
	await get_tree().process_frame
	await get_tree().process_frame
	apply_animated_settings()
	if Engine.is_editor_hint():
		notify_property_list_changed()


func get_living_3dmodel_animated_child() -> Living3DModelAnimated:
	for child in get_children():
		if child is Living3DModelAnimated:
			return child as Living3DModelAnimated
	return null


func get_anchor_by_name(anchor_name: String) -> LivingAnimationAnchor:
	var trimmed := anchor_name.strip_edges()
	if trimmed == "" or trimmed == PREVIEW_ANCHOR_SELF:
		return null
	for child in get_children():
		if child is LivingAnimationAnchor and child.name == trimmed:
			return child as LivingAnimationAnchor
	return null


func get_path_by_name(path_name: String) -> LivingAnimationPath:
	var trimmed := path_name.strip_edges()
	if trimmed == "":
		return null
	for child in get_children():
		if child is LivingAnimationPath and child.name == trimmed:
			return child as LivingAnimationPath
	return null


func has_valid_autonomous_path() -> bool:
	var p := get_path_by_name(autonomous_path_name)
	return p != null and p.curve != null and p.curve.point_count >= 2


func get_helper_by_name(helper_name: String) -> Node3D:
	var trimmed := helper_name.strip_edges()
	if trimmed == "":
		return null
	for child in get_children():
		if (child is LivingAnimationAnchor or child is LivingAnimationPath) and child.name == trimmed:
			return child as Node3D
	return null


func get_available_animation_names(include_none: bool = true) -> PackedStringArray:
	var list := PackedStringArray()
	if include_none:
		list.append(PREVIEW_NONE)
	var child := get_living_3dmodel_animated_child()
	if child != null and child.ap != null:
		for anim_name in child.ap.get_animation_list():
			list.append(str(anim_name))
	return list


func get_available_anchor_names(none_label: String = "") -> PackedStringArray:
	var list := PackedStringArray([none_label])
	for child in get_children():
		if child is LivingAnimationAnchor:
			list.append(str(child.name))
	return list


func get_available_path_names(none_label: String = "") -> PackedStringArray:
	var list := PackedStringArray([none_label])
	for child in get_children():
		if child is LivingAnimationPath:
			list.append(str(child.name))
	return list


func get_available_helper_names() -> PackedStringArray:
	var list := PackedStringArray([""])
	for child in get_children():
		if child is LivingAnimationAnchor or child is LivingAnimationPath:
			list.append(str(child.name))
	return list


func get_preview_duration() -> float:
	var child := get_living_3dmodel_animated_child()
	if child == null or child.ap == null:
		return 0.0
	if preview_animation == "" or preview_animation == PREVIEW_NONE:
		return 0.0
	if not child.ap.has_animation(preview_animation):
		return 0.0
	var anim := child.ap.get_animation(preview_animation)
	return anim.length if anim != null else 0.0


# ==============================================================================
# SETTINGS SYNC
# ==============================================================================

func build_animated_settings() -> Dictionary:
	return {
		"behavior_mode": int(behavior_mode),
		"move_speed": move_speed,
		"random_poses_playing": random_poses_playing,
		"moving": moving,
		"random_spawn": random_spawn,
		"autonomous_path_name": autonomous_path_name,
		"wander_radius": wander_radius,
		"path_target_mode": int(path_target_mode),
		"path_traversal_mode": int(path_traversal_mode),
		"extra_pose_chain_chance": extra_pose_chain_chance,
		"extra_pose_chain_min": extra_pose_chain_min,
		"extra_pose_chain_max": extra_pose_chain_max,
		"single_clip_name": single_clip_name,
		"single_clip_loop": single_clip_loop,
		"single_clip_motion_type": int(single_clip_motion_type),
		"single_clip_approach": int(single_clip_approach),
		"single_clip_anchor_name": single_clip_anchor_name,
		"single_clip_path_name": single_clip_path_name,
		"choreography_steps": choreography_steps,
		"loop_choreography": loop_choreography,
		"choreography_end_idle": choreography_end_idle,
	}


func apply_animated_settings() -> void:
	var animated_child := get_living_3dmodel_animated_child()
	if animated_child == null:
		return
	animated_child.apply_settings(build_animated_settings())


# ==============================================================================
# EDITOR HELPERS (SPAWN / SELECT / DELETE ANCHOR & PATH)
# ==============================================================================

func spawn_anchor_marker() -> LivingAnimationAnchor:
	var anchor := LivingAnimationAnchor.new()
	var idx := 1
	while get_node_or_null("Anchor_%d" % idx) != null:
		idx += 1
	anchor.name = "Anchor_%d" % idx
	add_child(anchor)
	anchor.position = Vector3.ZERO
	editor_helper_target = anchor.name
	if Engine.is_editor_hint():
		var root := get_tree().edited_scene_root
		anchor.owner = root if root != null else self.owner
		_mark_unsaved()
		_select_in_editor(anchor)
		notify_property_list_changed()
	return anchor


func spawn_walk_path() -> LivingAnimationPath:
	var path_node := LivingAnimationPath.new()
	var idx := 1
	while get_node_or_null("WalkPath_%d" % idx) != null:
		idx += 1
	path_node.name = "WalkPath_%d" % idx
	add_child(path_node)
	path_node.position = Vector3.ZERO
	editor_helper_target = path_node.name
	if Engine.is_editor_hint():
		var root := get_tree().edited_scene_root
		path_node.owner = root if root != null else self.owner
		_mark_unsaved()
		_select_in_editor(path_node)
		notify_property_list_changed()
	return path_node


func select_helper_in_editor() -> void:
	if not Engine.is_editor_hint():
		return
	var target_node := get_helper_by_name(editor_helper_target)
	if target_node == null:
		# Fallback: pick first available helper if none selected yet
		for child in get_children():
			if child is LivingAnimationAnchor or child is LivingAnimationPath:
				target_node = child as Node3D
				editor_helper_target = str(child.name)
				break
	if target_node == null:
		push_warning("Living3DModelAnimatedObject: nessun Anchor o WalkPath presente sotto '%s'." % name)
		return
	_select_in_editor(target_node)


func delete_selected_helper() -> void:
	if not Engine.is_editor_hint():
		return
	var target_node := get_helper_by_name(editor_helper_target)
	if target_node == null:
		return
	var deleted_name := str(target_node.name)
	remove_child(target_node)
	target_node.queue_free()
	if autonomous_path_name == deleted_name:
		autonomous_path_name = ""
	if single_clip_anchor_name == deleted_name:
		single_clip_anchor_name = ""
	if single_clip_path_name == deleted_name:
		single_clip_path_name = ""
	if preview_anchor_name == deleted_name:
		preview_anchor_name = PREVIEW_ANCHOR_SELF
	editor_helper_target = ""
	_mark_unsaved()
	_select_in_editor(self)
	notify_property_list_changed()


func add_choreography_step() -> void:
	var step := LivingAnimationStep.new()
	if preview_animation != "" and preview_animation != PREVIEW_NONE:
		step.anim_name = preview_animation
	var anchors := get_available_anchor_names()
	if anchors.size() > 1:
		step.anchor_node_name = anchors[1]
	var next_steps: Array[LivingAnimationStep] = choreography_steps.duplicate()
	next_steps.append(step)
	choreography_steps = next_steps
	if Engine.is_editor_hint():
		_mark_unsaved()
		notify_property_list_changed()


# ==============================================================================
# EDITOR PREVIEW: SINGLE CLIP & LIVE BEHAVIOR / CHOREOGRAPHY
# ==============================================================================

func is_clip_preview_playing() -> bool:
	return _preview_playing


func is_behavior_preview_playing() -> bool:
	return _behavior_preview_active


func _emit_preview_state() -> void:
	preview_state_changed.emit(preview_time, get_preview_duration(), preview_animation, _preview_playing, _behavior_preview_active)


func toggle_preview_playback() -> void:
	if not Engine.is_editor_hint():
		return
	_stop_behavior_preview_only()
	var dur := get_preview_duration()
	if dur <= 0.0:
		push_warning("Living3DModelAnimatedObject: seleziona un'animazione valida in Preview Clip.")
		_emit_preview_state()
		return
	_preview_playing = not _preview_playing
	if _preview_playing:
		_apply_editor_preview()
	_emit_preview_state()


func toggle_behavior_preview() -> void:
	if not Engine.is_editor_hint():
		return
	if _behavior_preview_active:
		stop_preview_playback()
		return
	_preview_playing = false
	var child := get_living_3dmodel_animated_child()
	if child == null or child.ap == null:
		push_warning("Living3DModelAnimatedObject: nessun modello animato istanziato per la preview.")
		_emit_preview_state()
		return
	_behavior_preview_active = true
	_behavior_preview_run_id += 1
	var run_id := _behavior_preview_run_id
	_emit_preview_state()
	_run_editor_behavior_preview(child, run_id)


func stop_preview_playback() -> void:
	_preview_playing = false
	_stop_behavior_preview_only()
	_internal_preview_sync = true
	preview_time = 0.0
	_internal_preview_sync = false
	var child := get_living_3dmodel_animated_child()
	if child != null:
		child.transform = Transform3D.IDENTITY
		if child.ap != null:
			child.ap.speed_scale = 1.0
			if child.idle_anim != "" and child.ap.has_animation(child.idle_anim):
				child.ap.play(child.idle_anim)
				child.ap.seek(0.0, true)
				child.ap.pause()
			elif preview_animation != "" and preview_animation != PREVIEW_NONE and child.ap.has_animation(preview_animation):
				child.ap.play(preview_animation)
				child.ap.seek(0.0, true)
				child.ap.stop()
			else:
				child.ap.stop()
	_emit_preview_state()


func _stop_behavior_preview_only() -> void:
	_behavior_preview_active = false
	_behavior_preview_run_id += 1
	_preview_sync_ready_group = ""


func refresh_editor_lists() -> void:
	notify_property_list_changed()


func _apply_editor_preview() -> void:
	var child := get_living_3dmodel_animated_child()
	if child == null or child.ap == null:
		return

	var anchor := get_anchor_by_name(preview_anchor_name)
	if anchor != null:
		child.global_transform = anchor.get_yaw_transform()
	else:
		child.transform = Transform3D.IDENTITY

	if preview_animation == "" or preview_animation == PREVIEW_NONE or not child.ap.has_animation(preview_animation):
		return

	var anim := child.ap.get_animation(preview_animation)
	if anim == null:
		return
	if child.ap.current_animation != preview_animation:
		child.ap.play(preview_animation)
		child.ap.pause()
	var t := clampf(preview_time, 0.0, anim.length)
	child.ap.seek(t, true)


func _run_editor_behavior_preview(child: Living3DModelAnimated, run_id: int) -> void:
	child.transform = Transform3D.IDENTITY
	match behavior_mode:
		BehaviorMode.AUTONOMOUS:
			await _preview_autonomous(child, run_id)
		BehaviorMode.SINGLE_CLIP:
			if single_clip_name.strip_edges() == "":
				push_warning("Living3DModelAnimatedObject: imposta una Clip in Behavior -> Single Clip.")
				stop_preview_playback()
				return
			var step := LivingAnimationStep.new()
			step.anim_name = single_clip_name
			step.loop = single_clip_loop
			step.motion_type = single_clip_motion_type
			step.approach = single_clip_approach
			step.anchor_node_name = single_clip_anchor_name
			step.path_node_name = single_clip_path_name
			await _preview_steps(child, [step], false, not single_clip_loop, run_id)
		BehaviorMode.CHOREOGRAPHY:
			if choreography_steps.is_empty():
				push_warning("Living3DModelAnimatedObject: aggiungi almeno uno step in Choreography.")
				stop_preview_playback()
				return
			await _preview_steps(child, choreography_steps, loop_choreography, choreography_end_idle, run_id)


func _preview_autonomous(child: Living3DModelAnimated, run_id: int) -> void:
	var home_pos := global_position
	var path_state := {}
	var initial_path := get_path_by_name(autonomous_path_name)
	if random_spawn:
		if initial_path != null and initial_path.curve != null and initial_path.curve.point_count >= 1:
			var nodes_only := path_target_mode == PathTargetMode.RANDOM_NODES or (path_target_mode == PathTargetMode.SEQUENTIAL and path_traversal_mode == PathTraversalMode.CUT_ACROSS)
			var pose := initial_path.get_random_spawn_pose(nodes_only)
			if not pose.is_empty():
				child.global_position = pose["position"]
				child.global_rotation = Vector3(0.0, float(pose["yaw"]), 0.0)
				path_state["offset"] = pose["offset"]
				if int(pose["node_index"]) >= 0:
					path_state["node_idx"] = pose["node_index"]
		elif wander_radius > 0.05:
			child.global_position = LivingAnimationPath.pick_random_point_in_radius(home_pos, wander_radius)

	if child.idle_anim != "" and child.ap != null and child.ap.has_animation(child.idle_anim):
		_preview_start_anim(child, child.idle_anim, 0.2, true, 1.0)

	while _is_preview_active(run_id, child):
		if random_poses_playing and not child.pose_anims.is_empty():
			var pose: String = child.pose_anims.pick_random()
			await _preview_play_one_shot(child, pose, 0.25, 1.0, run_id)
			if not _is_preview_active(run_id, child):
				return

		if moving:
			if random_poses_playing and not child.pose_anims.is_empty() and randf() < extra_pose_chain_chance:
				var chain_min: int = mini(extra_pose_chain_min, extra_pose_chain_max)
				var chain_max: int = maxi(extra_pose_chain_min, extra_pose_chain_max)
				var extra_poses_count: int = randi_range(chain_min, chain_max)
				for _i in range(extra_poses_count):
					var chained_pose: String = child.pose_anims.pick_random()
					await _preview_play_one_shot(child, chained_pose, 0.25, 1.0, run_id)
					if not _is_preview_active(run_id, child):
						return

			var path_node := get_path_by_name(autonomous_path_name)
			if path_node != null and path_node.curve != null and path_node.curve.point_count >= 2:
				var waypoints := path_node.next_autonomous_leg(
					path_state,
					int(path_target_mode),
					int(path_traversal_mode),
					child.global_position,
					0.45
				)
				await _preview_walk_waypoints(child, waypoints, run_id)
			elif wander_radius > 0.05:
				var wander_pt := LivingAnimationPath.pick_random_point_in_radius(home_pos, wander_radius)
				await _preview_walk_to(child, wander_pt, 0.2, true, run_id)
			else:
				await _preview_wait_sec(0.8, run_id)
		else:
			await _preview_wait_sec(0.8, run_id)


func _preview_steps(child: Living3DModelAnimated, steps: Array, should_loop: bool, end_in_idle: bool, run_id: int) -> void:
	while _is_preview_active(run_id, child):
		for raw_step in steps:
			if not _is_preview_active(run_id, child):
				return
			var step := raw_step as LivingAnimationStep
			if step == null or step.anim_name.strip_edges() == "":
				continue
			var looped_forever := await _preview_single_step(child, step, run_id)
			if looped_forever or not _is_preview_active(run_id, child):
				return
		if not should_loop:
			break

	if _is_preview_active(run_id, child) and end_in_idle and child.idle_anim != "":
		_preview_start_anim(child, child.idle_anim, 0.2, true, 1.0)


func _preview_single_step(child: Living3DModelAnimated, step: LivingAnimationStep, run_id: int) -> bool:
	var anchor := get_anchor_by_name(step.anchor_node_name)
	var path_node := get_path_by_name(step.path_node_name)
	var is_non_in_place := step.motion_type == LivingAnimationStep.MotionType.NON_IN_PLACE

	var target_tf := child.global_transform
	var has_anchor := anchor != null
	if has_anchor:
		var anchor_tf := anchor.get_yaw_transform()
		if is_non_in_place:
			target_tf = child._compute_clip_entry_transform(step.anim_name, anchor_tf)
		else:
			target_tf = anchor_tf

	# 1. Approach
	if step.approach == LivingAnimationStep.ApproachMode.WALK_PATH and path_node != null:
		await _preview_walk_path(child, path_node, false, run_id)
		if not _is_preview_active(run_id, child):
			return false
		if has_anchor:
			await _preview_walk_to(child, target_tf.origin, 0.14, true, run_id)
	elif step.approach == LivingAnimationStep.ApproachMode.WALK_DIRECT and has_anchor:
		await _preview_walk_to(child, target_tf.origin, 0.14, true, run_id)

	if not _is_preview_active(run_id, child):
		return false

	# 2. Align
	if has_anchor and (step.approach != LivingAnimationStep.ApproachMode.NONE or is_non_in_place):
		await _preview_align(child, target_tf, 0.25, run_id)
		if not _is_preview_active(run_id, child):
			return false

	# 3. Sync across any peers also running editor Behavior Preview with matching sync_group
	if step.sync_group.strip_edges() != "":
		await _preview_await_sync(child, step.sync_group.strip_edges(), run_id)
		if not _is_preview_active(run_id, child):
			return false

	# 4. Play clip
	if not child.ap.has_animation(step.anim_name):
		return false

	var blend := step.blend_in
	if is_non_in_place and has_anchor:
		var anchor_yaw_tf := anchor.get_yaw_transform()
		if not target_tf.origin.is_equal_approx(anchor_yaw_tf.origin):
			blend = 0.0
		child.global_transform = anchor_yaw_tf

	if step.loop:
		_preview_start_anim(child, step.anim_name, blend, true, step.speed_scale)
		return true

	await _preview_play_one_shot(child, step.anim_name, blend, step.speed_scale, run_id)
	if not _is_preview_active(run_id, child):
		return false

	if is_non_in_place:
		_consolidate_editor_root_arrival(child)
		if child.idle_anim != "":
			_preview_start_anim(child, child.idle_anim, 0.0, true, 1.0)

	if step.hold_after_sec > 0.0:
		if child.idle_anim != "":
			_preview_start_anim(child, child.idle_anim, 0.2, true, 1.0)
		await _preview_wait_sec(step.hold_after_sec, run_id)

	return false


func _preview_walk_path(child: Living3DModelAnimated, path_node: LivingAnimationPath, reverse: bool, run_id: int) -> void:
	var waypoints := path_node.get_world_waypoints(0.45)
	if reverse:
		waypoints.reverse()
	await _preview_walk_waypoints(child, waypoints, run_id)


func _preview_walk_waypoints(child: Living3DModelAnimated, waypoints: PackedVector3Array, run_id: int) -> void:
	if waypoints.is_empty():
		return
	var last_idx := waypoints.size() - 1
	for idx in range(waypoints.size()):
		if not _is_preview_active(run_id, child):
			return
		var wp: Vector3 = waypoints[idx]
		var tol := 0.22 if idx != last_idx else 0.14
		await _preview_walk_to(child, wp, tol, true, run_id)


func _preview_walk_to(child: Living3DModelAnimated, world_pt: Vector3, tolerance: float, follow_y: bool, run_id: int) -> void:
	var flat_dist := Vector2(child.global_position.x - world_pt.x, child.global_position.z - world_pt.z).length()
	if flat_dist <= tolerance:
		return
	if child.walk_anim != "":
		_preview_start_anim(child, child.walk_anim, 0.2, true, 1.0)

	var spd := maxf(move_speed, 0.2)
	while _is_preview_active(run_id, child):
		await get_tree().process_frame
		if not _is_preview_active(run_id, child):
			return
		var dt := clampf(get_process_delta_time(), 0.001, 0.1)

		var dest := world_pt if follow_y else Vector3(world_pt.x, child.global_position.y, world_pt.z)
		var step_dist := spd * dt
		var to_dest := dest - child.global_position
		var flat_to := Vector2(to_dest.x, to_dest.z)
		if flat_to.length() <= tolerance or to_dest.length() <= step_dist:
			child.global_position = dest
			return

		var look_pt := Vector3(dest.x, child.global_position.y, dest.z)
		if Vector2(child.global_position.x - look_pt.x, child.global_position.z - look_pt.z).length() > 0.05:
			child.look_at(look_pt, Vector3.UP)

		child.global_position = child.global_position.move_toward(dest, step_dist)


func _preview_align(child: Living3DModelAnimated, target_tf: Transform3D, duration: float, run_id: int) -> void:
	if child.idle_anim != "":
		_preview_start_anim(child, child.idle_anim, 0.2, true, 1.0)
	var start_pos := child.global_position
	var start_yaw := child.global_rotation.y
	var target_yaw := child._extract_yaw(target_tf.basis)
	var yaw_diff := wrapf(target_yaw - start_yaw, -PI, PI)

	var elapsed := 0.0
	while elapsed < duration and _is_preview_active(run_id, child):
		await get_tree().process_frame
		if not _is_preview_active(run_id, child):
			return
		elapsed += clampf(get_process_delta_time(), 0.001, 0.1)
		var u := clampf(elapsed / maxf(duration, 0.01), 0.0, 1.0)
		var s := u * u * (3.0 - 2.0 * u)
		child.global_position = start_pos.lerp(target_tf.origin, s)
		child.global_rotation = Vector3(0.0, start_yaw + yaw_diff * s, 0.0)


func _preview_await_sync(child: Living3DModelAnimated, group_id: String, run_id: int) -> void:
	var root := get_tree().edited_scene_root
	if root == null:
		root = get_tree().root
	if root == null:
		return
	var peers: Array[Living3DModelAnimatedObject] = []
	for node in root.find_children("*", "Living3DModelAnimatedObject", true, false):
		var obj := node as Living3DModelAnimatedObject
		if obj != null and obj._behavior_preview_active and obj._has_preview_sync_group(group_id):
			peers.append(obj)
	if peers.size() <= 1:
		return

	_preview_sync_ready_group = group_id
	if child.idle_anim != "":
		_preview_start_anim(child, child.idle_anim, 0.2, true, 1.0)

	while _is_preview_active(run_id, child):
		var all_ready := true
		for p in peers:
			if p._behavior_preview_active and p._preview_sync_ready_group != group_id:
				all_ready = false
				break
		if all_ready:
			await get_tree().process_frame
			_preview_sync_ready_group = ""
			return
		await get_tree().process_frame
	_preview_sync_ready_group = ""


func _has_preview_sync_group(group_id: String) -> bool:
	if behavior_mode != BehaviorMode.CHOREOGRAPHY:
		return false
	for raw_step in choreography_steps:
		var s := raw_step as LivingAnimationStep
		if s != null and s.sync_group.strip_edges() == group_id:
			return true
	return false


func _preview_start_anim(child: Living3DModelAnimated, anim_name: String, blend: float, loop: bool, spd: float) -> void:
	if child.ap == null or anim_name == "" or not child.ap.has_animation(anim_name):
		return
	var anim := child.ap.get_animation(anim_name)
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	child.ap.speed_scale = spd
	child.ap.play(anim_name, blend)


func _preview_play_one_shot(child: Living3DModelAnimated, anim_name: String, blend: float, spd: float, run_id: int) -> void:
	if child.ap == null or anim_name == "" or not child.ap.has_animation(anim_name):
		return
	_preview_start_anim(child, anim_name, blend, false, spd)
	while _is_preview_active(run_id, child):
		if not child.ap.is_playing() or child.ap.current_animation != anim_name:
			return
		await get_tree().process_frame


func _preview_wait_sec(sec: float, run_id: int) -> void:
	var elapsed := 0.0
	while elapsed < sec and _behavior_preview_active and _behavior_preview_run_id == run_id and is_inside_tree():
		await get_tree().process_frame
		elapsed += clampf(get_process_delta_time(), 0.001, 0.1)


func _consolidate_editor_root_arrival(child: Living3DModelAnimated) -> void:
	child._consolidate_root_arrival()


func _is_preview_active(run_id: int, child: Living3DModelAnimated) -> bool:
	return _behavior_preview_active and _behavior_preview_run_id == run_id and is_inside_tree() and child != null and is_instance_valid(child)


func _select_in_editor(node: Node) -> void:
	if node == null or not Engine.is_editor_hint() or not Engine.has_singleton("EditorInterface"):
		return
	var ei := Engine.get_singleton("EditorInterface")
	if ei == null:
		return
	var sel = ei.get_selection()
	if sel != null:
		sel.clear()
		sel.add_node(node)


# ==============================================================================
# INSPECTOR DYNAMIC ENUMS & CONDITIONAL VISIBILITY
# ==============================================================================

func _validate_property(property: Dictionary) -> void:
	var pname := String(property.name)

	if pname == "preview_animation":
		var anims := get_available_animation_names(true)
		property.hint = PROPERTY_HINT_ENUM
		property.hint_string = ",".join(anims)
		property.usage = PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_SCRIPT_VARIABLE
	elif pname == "preview_anchor_name":
		var anchors := get_available_anchor_names(PREVIEW_ANCHOR_SELF)
		property.hint = PROPERTY_HINT_ENUM
		property.hint_string = ",".join(anchors)
		property.usage = PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_SCRIPT_VARIABLE
	elif pname == "preview_time":
		var max_dur := maxf(get_preview_duration(), 0.1)
		property.hint = PROPERTY_HINT_RANGE
		property.hint_string = "0.0,%f,0.01,suffix:s" % max_dur
		property.usage = PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_SCRIPT_VARIABLE
	elif pname == "editor_helper_target":
		var helpers := get_available_helper_names()
		property.hint = PROPERTY_HINT_ENUM
		property.hint_string = ",".join(helpers)
		property.usage = PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_SCRIPT_VARIABLE
	elif pname == "single_clip_name":
		var anims_sc := get_available_animation_names(false)
		if not anims_sc.is_empty():
			property.hint = PROPERTY_HINT_ENUM
			property.hint_string = ",".join(anims_sc)
	elif pname == "single_clip_anchor_name":
		var anchors_sc := get_available_anchor_names(OPTION_NONE)
		property.hint = PROPERTY_HINT_ENUM
		property.hint_string = ",".join(anchors_sc)
	elif pname in ["single_clip_path_name", "autonomous_path_name"]:
		var paths := get_available_path_names(OPTION_NONE)
		property.hint = PROPERTY_HINT_ENUM
		property.hint_string = ",".join(paths)

	var is_auto := behavior_mode == BehaviorMode.AUTONOMOUS
	var is_single := behavior_mode == BehaviorMode.SINGLE_CLIP
	var is_choreo := behavior_mode == BehaviorMode.CHOREOGRAPHY

	var has_path := has_valid_autonomous_path()
	if pname in ["moving", "random_poses_playing", "random_spawn", "autonomous_path_name", "extra_pose_chain_chance", "extra_pose_chain_min", "extra_pose_chain_max"]:
		if not is_auto:
			property.usage = PROPERTY_USAGE_STORAGE | PROPERTY_USAGE_SCRIPT_VARIABLE
	elif pname == "wander_radius":
		if not is_auto or has_path or (not moving and not random_spawn):
			property.usage = PROPERTY_USAGE_STORAGE | PROPERTY_USAGE_SCRIPT_VARIABLE
	elif pname in ["path_target_mode", "path_traversal_mode"]:
		if not is_auto or not moving or not has_path:
			property.usage = PROPERTY_USAGE_STORAGE | PROPERTY_USAGE_SCRIPT_VARIABLE
	elif pname in ["single_clip_name", "single_clip_loop", "single_clip_motion_type", "single_clip_approach", "single_clip_anchor_name", "single_clip_path_name"]:
		if not is_single:
			property.usage = PROPERTY_USAGE_STORAGE | PROPERTY_USAGE_SCRIPT_VARIABLE
	elif pname in ["choreography_steps", "loop_choreography", "choreography_end_idle"]:
		if not is_choreo:
			property.usage = PROPERTY_USAGE_STORAGE | PROPERTY_USAGE_SCRIPT_VARIABLE
