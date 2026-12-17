@tool
extends CharacterBody3D
class_name Living3DModelAnimated

enum State { IDLE, WALKING }

const SYNC_BARRIER_META := "_living_anim_sync_barriers"

@export var model_path: String = ""
@export var move_speed: float = 2
@export var random_poses_playing: bool = true
@export var moving: bool = true
@export var random_spawn: bool = false
@export_range(0.0, 1.0, 0.01) var extra_pose_chain_chance: float = 0.35
@export_range(2, 6, 1) var extra_pose_chain_min: int = 2
@export_range(2, 6, 1) var extra_pose_chain_max: int = 3

@export_tool_button("Visualize 3D model") var load_model_btn: Callable = load_model

var ap: AnimationPlayer = null
var collision_shapes_created: bool = false

var walk_anim: String = ""
var idle_anim: String = ""
var pose_anims: Array[String]

# --- CONFIGURAZIONE COMPORTAMENTO (da Living3DModelAnimatedObject) ---
var behavior_mode: int = 0 # 0=AUTONOMOUS, 1=SINGLE_CLIP, 2=CHOREOGRAPHY
var autonomous_path_name: String = ""
var wander_radius: float = 3.0
var path_target_mode: int = 0
var path_traversal_mode: int = 0
var single_clip_name: String = ""
var single_clip_loop: bool = true
var single_clip_motion_type: int = 0
var single_clip_approach: int = 0
var single_clip_anchor_name: String = ""
var single_clip_path_name: String = ""
var choreography_steps: Array = []
var loop_choreography: bool = false
var choreography_end_idle: bool = true

# --- VARIABILI FISICA E SCHIVATA ---
var current_state: State = State.IDLE
var target_pos: Vector3 = Vector3.ZERO
var current_speed: float = 2.5
var current_nudge: Vector3 = Vector3.ZERO
var _choreo_physics_disabled: bool = false
var _walk_follow_target_y: bool = false

# --- VARIABILI AI AUTONOMA & COREOGRAFIA ---
var _ai_routine_active: bool = false
var _choreo_run_id: int = 0
var _active_sync_group: String = ""
var _initialized: bool = false
var _home_world_pos: Vector3 = Vector3.ZERO
var _path_spawn_state: Dictionary = {}
# -----------------------------------


func apply_settings(settings: Dictionary) -> void:
	if settings.has("behavior_mode"):
		behavior_mode = int(settings["behavior_mode"])
	if settings.has("move_speed"):
		move_speed = float(settings["move_speed"])
		current_speed = move_speed
	if settings.has("random_poses_playing"):
		random_poses_playing = bool(settings["random_poses_playing"])
	if settings.has("moving"):
		moving = bool(settings["moving"])
	if settings.has("random_spawn"):
		random_spawn = bool(settings["random_spawn"])
	if settings.has("autonomous_path_name"):
		autonomous_path_name = str(settings["autonomous_path_name"])
	if settings.has("wander_radius"):
		wander_radius = maxf(0.0, float(settings["wander_radius"]))
	if settings.has("path_target_mode"):
		path_target_mode = int(settings["path_target_mode"])
	if settings.has("path_traversal_mode"):
		path_traversal_mode = int(settings["path_traversal_mode"])
	if settings.has("extra_pose_chain_chance"):
		extra_pose_chain_chance = float(settings["extra_pose_chain_chance"])
	if settings.has("extra_pose_chain_min"):
		extra_pose_chain_min = int(settings["extra_pose_chain_min"])
	if settings.has("extra_pose_chain_max"):
		extra_pose_chain_max = int(settings["extra_pose_chain_max"])
	if settings.has("single_clip_name"):
		single_clip_name = str(settings["single_clip_name"])
	if settings.has("single_clip_loop"):
		single_clip_loop = bool(settings["single_clip_loop"])
	if settings.has("single_clip_motion_type"):
		single_clip_motion_type = int(settings["single_clip_motion_type"])
	if settings.has("single_clip_approach"):
		single_clip_approach = int(settings["single_clip_approach"])
	if settings.has("single_clip_anchor_name"):
		single_clip_anchor_name = str(settings["single_clip_anchor_name"])
	if settings.has("single_clip_path_name"):
		single_clip_path_name = str(settings["single_clip_path_name"])
	if settings.has("choreography_steps"):
		choreography_steps = settings["choreography_steps"]
	if settings.has("loop_choreography"):
		loop_choreography = bool(settings["loop_choreography"])
	if settings.has("choreography_end_idle"):
		choreography_end_idle = bool(settings["choreography_end_idle"])

func _ready() -> void:
	var scene_root := load_model()
	pose_anims = []
	if scene_root:
		ap = scene_root.get_node_or_null("AnimationPlayer")
		if ap:
			for anim_name in ap.get_animation_list():
				if "walk" in anim_name.to_lower():
					walk_anim = anim_name
				elif "idle" in anim_name.to_lower():
					idle_anim = anim_name
				else:
					pose_anims.append(anim_name)
		scene_root.rotation_degrees.y = 180
		if idle_anim != "":
			play_pose(idle_anim, false)
		if pose_anims.size() == 0:
			print("No pose animations found, autonomous behavior will be limited to movement only.")

	var parent_obj := get_parent()
	if parent_obj != null and parent_obj.has_method("build_animated_settings"):
		apply_settings(parent_obj.build_animated_settings())

	if not Engine.is_editor_hint():
		add_to_group("living_animated_bodies")
		_apply_autonomous_spawn()

		# 1. CREIAMO IL COLLIDER DINAMICAMENTE
		var collider = CollisionShape3D.new()
		var shape = CapsuleShape3D.new()

		shape.radius = self.scale.x * 0.4
		shape.height = self.scale.y * 1.8
		collider.shape = shape
		collider.position = Vector3(0, shape.height / 2.0, 0)
		add_child(collider)

		current_speed = move_speed
		_start_configured_behavior()

	_initialized = true

func _enter_tree() -> void:
	if _initialized and not Engine.is_editor_hint():
		reset_runtime_state()

func _exit_tree() -> void:
	stop_autonomous_behavior()
	_release_sync_registration()

## Ripristina movimento, animazione e AI come al primo ingresso in scena.
func reset_runtime_state() -> void:
	if Engine.is_editor_hint():
		return

	stop_autonomous_behavior()
	transform = Transform3D.IDENTITY
	_apply_autonomous_spawn()
	velocity = Vector3.ZERO
	current_state = State.IDLE
	current_speed = move_speed
	current_nudge = Vector3.ZERO
	target_pos = global_position
	_set_choreo_physics(true)

	if ap and idle_anim != "" and ap.has_animation(idle_anim):
		var anim_data: Animation = ap.get_animation(idle_anim)
		anim_data.loop_mode = Animation.LOOP_LINEAR
		ap.speed_scale = 1.0
		ap.play(idle_anim, 0.2)

	_start_configured_behavior()


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or _choreo_physics_disabled:
		return

	if current_state == State.IDLE:
		# Rallenta dolcemente fino a fermarsi
		velocity = velocity.move_toward(Vector3.ZERO, delta * 15.0)
		move_and_slide()
		return

	# --- LOGICA DI MOVIMENTO E SCHIVATA ---
	var flat_pos := Vector3(global_position.x, 0.0, global_position.z)
	var flat_target := Vector3(target_pos.x, 0.0, target_pos.z)
	var direction: Vector3 = flat_pos.direction_to(flat_target) if flat_pos.distance_to(flat_target) > 0.001 else Vector3.ZERO
	var target_speed: float = move_speed
	var target_nudge: Vector3 = Vector3.ZERO

	for i in range(get_slide_collision_count()):
		var collision: KinematicCollision3D = get_slide_collision(i)
		var collider_obj: Object = collision.get_collider()

		# Evita altri Character (Folla)
		if collider_obj is CharacterBody3D:
			target_speed = move_speed * 0.4
			var right_vector: Vector3 = Vector3(-direction.z, 0, direction.x).normalized()
			target_nudge = right_vector * 0.6
			break

	current_speed = lerpf(current_speed, target_speed, delta * 4.0)
	current_nudge = current_nudge.lerp(target_nudge, delta * 3.0)

	if ap and move_speed > 0:
		ap.speed_scale = current_speed / move_speed

	velocity = (direction * current_speed) + current_nudge
	if _walk_follow_target_y:
		var dist_xz := flat_pos.distance_to(flat_target)
		if dist_xz > 0.02 and current_speed > 0.01:
			var time_left := dist_xz / current_speed
			velocity.y = (target_pos.y - global_position.y) / maxf(time_left, delta)
		else:
			velocity.y = 0.0
	move_and_slide()


# ========================================
# API - AZIONI FISICHE (IL "CORPO")
# ========================================

## Comanda al character di camminare verso una coordinata precisa
func move_to(target: Vector3, follow_y: bool = false) -> void:
	if not is_inside_tree():
		return

	_walk_follow_target_y = follow_y
	target_pos = target if follow_y else Vector3(target.x, global_position.y, target.z)

	var look_target := Vector3(target_pos.x, global_position.y, target_pos.z)
	if Vector3(global_position.x, 0.0, global_position.z).distance_to(Vector3(look_target.x, 0.0, look_target.z)) > 0.05:
		look_at(look_target, Vector3.UP)

	if walk_anim != "" and ap:
		var w_data: Animation = ap.get_animation(walk_anim)
		w_data.loop_mode = Animation.LOOP_LINEAR
		if ap.current_animation != walk_anim or not ap.is_playing():
			ap.play(walk_anim, 0.25)

	current_state = State.WALKING

## Comanda al character di fermarsi sul posto
func stop_movement() -> void:
	_walk_follow_target_y = false
	current_state = State.IDLE
	if ap and walk_anim != "" and ap.current_animation == walk_anim:
		ap.stop()

## Pesca un'animazione idle a caso, la riproduce e restituisce quanto dura
func play_random_pose() -> float:
	if pose_anims.is_empty() or not ap: return 2.0

	var random_pose = pose_anims.pick_random()
	var anim_data: Animation = ap.get_animation(random_pose)
	anim_data.loop_mode = Animation.LOOP_NONE
	ap.play(random_pose, 0.5)

	var duration: float = anim_data.length
	return duration if duration > 0.0 else 2.0

## Mette in pausa il ciclo normale e mostra una posa specifica
func play_pose(pose_name: String, loop: bool = false) -> void:
	# Spegne l'AI quando gli chiedi di fare una posa!
	stop_autonomous_behavior()

	if not ap: return
	if not ap.has_animation(pose_name):
		push_error("Animation not found: ", pose_name)
		return

	var anim_data: Animation = ap.get_animation(pose_name)
	anim_data.loop_mode = Animation.LOOP_NONE if not loop else Animation.LOOP_LINEAR

	stop_movement()
	ap.play(pose_name, 0.5)

## Forza il character in idle in modo consistente.
## Ritorna true se un'animazione idle e' stata trovata e avviata.
func play_idle_pose(loop: bool = true) -> bool:
	if not ap:
		return false

	if idle_anim != "" and ap.has_animation(idle_anim):
		play_pose(idle_anim, loop)
		return true

	for anim_name in ap.get_animation_list():
		if "idle" in anim_name.to_lower():
			idle_anim = anim_name
			play_pose(idle_anim, loop)
			return true

	return false


# ========================================
# API - LOGICA AUTONOMA E COREOGRAFIE
# ========================================

func _start_configured_behavior() -> void:
	match behavior_mode:
		0: # AUTONOMOUS
			if random_poses_playing or moving:
				start_autonomous_behavior()
		1: # SINGLE_CLIP
			_start_single_clip_routine()
		2: # CHOREOGRAPHY
			_start_choreography_routine()


## Accende l'Intelligenza Artificiale che fa girovagare il character
func start_autonomous_behavior() -> void:
	if _ai_routine_active: return
	_ai_routine_active = true
	_autonomous_routine()

## Spegne l'Intelligenza Artificiale e qualsiasi coreografia attiva
func stop_autonomous_behavior() -> void:
	_ai_routine_active = false
	_choreo_run_id += 1
	_release_sync_registration()
	stop_movement()


func _start_single_clip_routine() -> void:
	if single_clip_name.strip_edges() == "":
		return
	_choreo_run_id += 1
	var run_id := _choreo_run_id
	var step := LivingAnimationStep.new()
	step.anim_name = single_clip_name
	step.loop = single_clip_loop
	step.motion_type = single_clip_motion_type as LivingAnimationStep.MotionType
	step.approach = single_clip_approach as LivingAnimationStep.ApproachMode
	step.anchor_node_name = single_clip_anchor_name
	step.path_node_name = single_clip_path_name
	_run_steps_async([step], false, not single_clip_loop, run_id)


func _start_choreography_routine() -> void:
	if choreography_steps.is_empty():
		return
	_choreo_run_id += 1
	var run_id := _choreo_run_id
	_run_steps_async(choreography_steps, loop_choreography, choreography_end_idle, run_id)


func _run_steps_async(steps: Array, should_loop: bool, end_in_idle: bool, run_id: int) -> void:
	await get_tree().process_frame
	while is_inside_tree() and _choreo_run_id == run_id:
		for raw_step in steps:
			if not is_inside_tree() or _choreo_run_id != run_id:
				return
			var step := raw_step as LivingAnimationStep
			if step == null or step.anim_name.strip_edges() == "":
				continue
			var looped_forever := await _execute_step(step, run_id)
			if looped_forever or not is_inside_tree() or _choreo_run_id != run_id:
				return
		if not should_loop:
			break

	if is_inside_tree() and _choreo_run_id == run_id and end_in_idle:
		_play_clip_direct(idle_anim, 0.2, true, 1.0)


func _execute_step(step: LivingAnimationStep, run_id: int) -> bool:
	var anchor := _resolve_anchor(step.anchor_node_name)
	var path_node := _resolve_path(step.path_node_name)
	var is_non_in_place := step.motion_type == LivingAnimationStep.MotionType.NON_IN_PLACE

	var target_tf := global_transform
	var has_anchor := anchor != null
	if has_anchor:
		var anchor_tf := anchor.get_yaw_transform()
		if is_non_in_place:
			target_tf = _compute_clip_entry_transform(step.anim_name, anchor_tf)
		else:
			target_tf = anchor_tf

	# 1. Approach
	if step.approach == LivingAnimationStep.ApproachMode.WALK_PATH and path_node != null:
		await _walk_path_node(path_node, false, run_id)
		if not is_inside_tree() or _choreo_run_id != run_id:
			return false
		if has_anchor:
			await _walk_to_point(target_tf.origin, 0.14, true, run_id)
	elif step.approach == LivingAnimationStep.ApproachMode.WALK_DIRECT and has_anchor:
		await _walk_to_point(target_tf.origin, 0.14, true, run_id)

	if not is_inside_tree() or _choreo_run_id != run_id:
		return false

	# 2. Align cleanly onto entry transform
	if has_anchor and (step.approach != LivingAnimationStep.ApproachMode.NONE or is_non_in_place):
		await _align_to_transform(target_tf, 0.25, run_id)
		if not is_inside_tree() or _choreo_run_id != run_id:
			return false

	# 3. Optional multi-character sync barrier
	if step.sync_group.strip_edges() != "":
		await _await_sync_group(step.sync_group.strip_edges(), run_id)
		if not is_inside_tree() or _choreo_run_id != run_id:
			return false

	# 4. Play animation clip
	if not ap or not ap.has_animation(step.anim_name):
		push_warning("Living3DModelAnimated: animation '%s' not found on %s" % [step.anim_name, name])
		return false

	var blend := step.blend_in
	if is_non_in_place:
		_set_choreo_physics(false)
		if has_anchor:
			var anchor_yaw_tf := anchor.get_yaw_transform()
			# If clip starts with a Root offset from anchor (e.g. pas_de_deux), swap at blend 0.0
			# so the neutral lead-in matches the aligned pose without sliding.
			if not target_tf.origin.is_equal_approx(anchor_yaw_tf.origin):
				blend = 0.0
			global_transform = anchor_yaw_tf

	_play_clip_direct(step.anim_name, blend, step.loop, step.speed_scale)
	if step.loop:
		return true

	while is_inside_tree() and _choreo_run_id == run_id:
		if ap == null or not ap.is_playing() or ap.current_animation != step.anim_name:
			break
		await get_tree().process_frame

	if not is_inside_tree() or _choreo_run_id != run_id:
		return false

	# 5. Consolidate arrival for non-in-place clips (zero snap-back)
	if is_non_in_place:
		_consolidate_root_arrival()
		_set_choreo_physics(true)
		if idle_anim != "" and ap and ap.has_animation(idle_anim):
			_play_clip_direct(idle_anim, 0.0, true, 1.0)

	if step.hold_after_sec > 0.0:
		if idle_anim != "" and ap and ap.has_animation(idle_anim) and ap.current_animation != idle_anim:
			_play_clip_direct(idle_anim, 0.2, true, 1.0)
		await get_tree().create_timer(step.hold_after_sec).timeout

	return false


func _apply_autonomous_spawn() -> void:
	_home_world_pos = global_position
	_path_spawn_state.clear()
	if behavior_mode != 0 or not random_spawn:
		return
	var path_node := _resolve_path(autonomous_path_name)
	if path_node != null and path_node.curve != null and path_node.curve.point_count >= 1:
		var nodes_only := path_target_mode == 1 or (path_target_mode == 0 and path_traversal_mode == 1)
		var pose := path_node.get_random_spawn_pose(nodes_only)
		if not pose.is_empty():
			global_position = pose["position"]
			global_rotation = Vector3(0.0, float(pose["yaw"]), 0.0)
			_path_spawn_state["offset"] = pose["offset"]
			if int(pose["node_index"]) >= 0:
				_path_spawn_state["node_idx"] = pose["node_index"]
	elif wander_radius > 0.05:
		global_position = LivingAnimationPath.pick_random_point_in_radius(_home_world_pos, wander_radius)


## Il ciclo vitale dell'AI aggiornato per differenziare i comportamenti
func _autonomous_routine() -> void:
	var path_node := _resolve_path(autonomous_path_name)
	var path_state := _path_spawn_state.duplicate()

	while is_inside_tree() and _ai_routine_active:

		# --- COMPORTAMENTO 1: POSE SUL POSTO ---
		if random_poses_playing:
			var duration: float = play_random_pose()
			await get_tree().create_timer(duration).timeout
			if not is_inside_tree() or not _ai_routine_active:
				break

		if not _ai_routine_active: break

		# --- COMPORTAMENTO 2: MOVIMENTO ---
		if moving:
			if random_poses_playing and not pose_anims.is_empty() and randf() < extra_pose_chain_chance:
				var chain_min: int = mini(extra_pose_chain_min, extra_pose_chain_max)
				var chain_max: int = maxi(extra_pose_chain_min, extra_pose_chain_max)
				var extra_poses_count: int = randi_range(chain_min, chain_max)
				for _i in range(extra_poses_count):
					var chained_duration: float = play_random_pose()
					await get_tree().create_timer(chained_duration).timeout
					if not is_inside_tree() or not _ai_routine_active:
						break

			if not is_inside_tree() or not _ai_routine_active:
				break

			path_node = _resolve_path(autonomous_path_name)
			if path_node != null and path_node.curve != null and path_node.curve.point_count >= 2:
				var waypoints := path_node.next_autonomous_leg(
					path_state,
					path_target_mode,
					path_traversal_mode,
					global_position,
					0.5
				)
				await _walk_waypoints_ai(waypoints)
			elif wander_radius > 0.05:
				var random_target := LivingAnimationPath.pick_random_point_in_radius(_home_world_pos, wander_radius)
				move_to(random_target)

				while current_state == State.WALKING and _ai_routine_active:
					if not is_inside_tree():
						break
					await get_tree().physics_frame
					if not is_inside_tree() or not _ai_routine_active:
						break
					if Vector2(global_position.x - target_pos.x, global_position.z - target_pos.z).length() < 0.2:
						stop_movement()
						break
			else:
				await get_tree().create_timer(1.0).timeout
				if not is_inside_tree() or not _ai_routine_active:
					break
		else:
			await get_tree().create_timer(1.0).timeout
			if not is_inside_tree() or not _ai_routine_active:
				break


func _walk_path_node_ai(path_node: LivingAnimationPath, reverse: bool) -> void:
	var waypoints := path_node.get_world_waypoints(0.5)
	if reverse:
		waypoints.reverse()
	await _walk_waypoints_ai(waypoints)


func _walk_waypoints_ai(waypoints: PackedVector3Array) -> void:
	if waypoints.is_empty():
		return
	var last_idx := waypoints.size() - 1
	for idx in range(waypoints.size()):
		if not is_inside_tree() or not _ai_routine_active:
			return
		var wp: Vector3 = waypoints[idx]
		var tol := 0.22 if idx != last_idx else 0.16
		move_to(wp, true)
		while current_state == State.WALKING and _ai_routine_active:
			if not is_inside_tree():
				return
			await get_tree().physics_frame
			if not is_inside_tree() or not _ai_routine_active:
				return
			if Vector2(global_position.x - wp.x, global_position.z - wp.z).length() < tol:
				break
	stop_movement()


func _walk_path_node(path_node: LivingAnimationPath, reverse: bool, run_id: int) -> void:
	var waypoints := path_node.get_world_waypoints(0.5)
	if waypoints.is_empty():
		return
	var indices := range(waypoints.size())
	if reverse:
		indices.reverse()
	for idx in indices:
		if not is_inside_tree() or _choreo_run_id != run_id:
			return
		var wp: Vector3 = waypoints[idx]
		var tol := 0.25 if idx != indices[-1] else 0.14
		await _walk_to_point(wp, tol, true, run_id)
	stop_movement()


func _walk_to_point(world_pt: Vector3, tolerance: float, follow_y: bool, run_id: int) -> void:
	var flat_dist := Vector2(global_position.x - world_pt.x, global_position.z - world_pt.z).length()
	if flat_dist <= tolerance:
		return
	move_to(world_pt, follow_y)
	while is_inside_tree() and _choreo_run_id == run_id and current_state == State.WALKING:
		await get_tree().physics_frame
		if not is_inside_tree() or _choreo_run_id != run_id:
			return
		flat_dist = Vector2(global_position.x - world_pt.x, global_position.z - world_pt.z).length()
		if flat_dist <= tolerance:
			stop_movement()
			return


func _align_to_transform(target_tf: Transform3D, duration: float, run_id: int) -> void:
	stop_movement()
	if idle_anim != "" and ap and ap.has_animation(idle_anim):
		_play_clip_direct(idle_anim, 0.2, true, 1.0)
	var target_yaw := _extract_yaw(target_tf.basis)
	var start_yaw := global_rotation.y
	var yaw_diff := wrapf(target_yaw - start_yaw, -PI, PI)

	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "global_position", target_tf.origin, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "global_rotation:y", start_yaw + yaw_diff, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tween.finished
	if _choreo_run_id != run_id:
		return


func _consolidate_root_arrival() -> void:
	if not ap or not ap.get_parent():
		return
	var skel := _find_model_skeleton(ap.get_parent())
	if skel == null:
		return
	var root_idx := skel.find_bone("Root")
	if root_idx == -1:
		root_idx = skel.find_bone("root")
	if root_idx != -1:
		var bone_world: Transform3D = skel.global_transform * skel.get_bone_global_pose(root_idx)
		var pose_yaw_delta: float = skel.get_bone_pose_rotation(root_idx).get_euler().y
		global_position = bone_world.origin
		global_rotation = Vector3(0.0, global_rotation.y + pose_yaw_delta, 0.0)
		return

	# Fallback for Mixamo-style rigs without a Root bone: project Hips XZ onto floor
	# and apply large elevation deltas (e.g. descending stairs).
	for hips_name in ["Hips", "mixamorig_Hips", "Pelvis"]:
		var hips_idx := skel.find_bone(hips_name)
		if hips_idx != -1:
			var hips_world: Transform3D = skel.global_transform * skel.get_bone_global_pose(hips_idx)
			var hips_rest_y := skel.get_bone_rest(hips_idx).origin.y
			var hips_local_y := skel.get_bone_global_pose(hips_idx).origin.y
			var delta_y := (hips_local_y - hips_rest_y) * skel.global_transform.basis.get_scale().y
			var next_y := global_position.y + delta_y if absf(delta_y) > 0.2 else global_position.y
			global_position = Vector3(hips_world.origin.x, next_y, hips_world.origin.z)
			return


func _compute_clip_entry_transform(anim_name: String, anchor_yaw_tf: Transform3D) -> Transform3D:
	if ap == null or not ap.has_animation(anim_name):
		return anchor_yaw_tf
	var anim := ap.get_animation(anim_name)
	var pos_t0 := Vector3.ZERO
	var rot_t0 := Quaternion.IDENTITY
	var found_root := false

	for i in range(anim.get_track_count()):
		var path_str := str(anim.track_get_path(i))
		if not (path_str.ends_with(":Root") or path_str.ends_with(":root")):
			continue
		found_root = true
		if anim.track_get_type(i) == Animation.TYPE_POSITION_3D:
			pos_t0 = anim.position_track_interpolate(i, 0.0)
		elif anim.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			rot_t0 = anim.rotation_track_interpolate(i, 0.0)

	var scene_root := ap.get_parent() as Node3D
	if not found_root:
		var hips_pos := Vector3.ZERO
		var hips_rot := Quaternion.IDENTITY
		var found_hips := false
		var matched_hips_name := ""
		for i in range(anim.get_track_count()):
			var path_str := str(anim.track_get_path(i))
			for hname in ["Hips", "mixamorig_Hips", "Pelvis"]:
				if path_str.ends_with(":" + hname):
					found_hips = true
					matched_hips_name = hname
					if anim.track_get_type(i) == Animation.TYPE_POSITION_3D:
						hips_pos = anim.position_track_interpolate(i, 0.0)
					elif anim.track_get_type(i) == Animation.TYPE_ROTATION_3D:
						hips_rot = anim.rotation_track_interpolate(i, 0.0)
		if not found_hips:
			return anchor_yaw_tf
		pos_t0 = Vector3(hips_pos.x, 0.0, hips_pos.z)
		var skel := _find_model_skeleton(scene_root) if scene_root else null
		if skel != null:
			var hips_idx := skel.find_bone(matched_hips_name)
			if hips_idx != -1:
				var rest_fwd := skel.get_bone_rest(hips_idx).basis.z
				var pose_fwd := Basis(hips_rot).z
				var yaw_delta := wrapf(atan2(pose_fwd.x, pose_fwd.z) - atan2(rest_fwd.x, rest_fwd.z), -PI, PI)
				rot_t0 = Quaternion(Vector3.UP, yaw_delta)

	var in_body_space: Transform3D
	if scene_root:
		var rot_body: Basis = scene_root.transform.basis * Basis(rot_t0) * scene_root.transform.basis.inverse()
		in_body_space = Transform3D(rot_body, scene_root.transform * pos_t0)
	else:
		in_body_space = Transform3D(Basis(rot_t0), pos_t0)
	return anchor_yaw_tf * in_body_space


func _await_sync_group(group_id: String, run_id: int) -> void:
	var tree := get_tree()
	if tree == null:
		return
	var expected := 0
	for n in tree.get_nodes_in_group("living_animated_bodies"):
		if n is Living3DModelAnimated and (n as Living3DModelAnimated)._has_sync_group(group_id):
			expected += 1
	if expected <= 1:
		return

	var barriers: Dictionary = tree.get_meta(SYNC_BARRIER_META, {})
	if not barriers.has(group_id):
		barriers[group_id] = {"ready": [], "released": false}
	var entry: Dictionary = barriers[group_id]
	if bool(entry.get("released", false)):
		# Previous round completed; start fresh barrier
		entry = {"ready": [], "released": false}
		barriers[group_id] = entry

	_active_sync_group = group_id
	var ready_arr: Array = entry["ready"]
	var my_id := get_instance_id()
	if not ready_arr.has(my_id):
		ready_arr.append(my_id)
	tree.set_meta(SYNC_BARRIER_META, barriers)

	if idle_anim != "" and ap and ap.has_animation(idle_anim):
		_play_clip_direct(idle_anim, 0.2, true, 1.0)

	if ready_arr.size() >= expected:
		entry["released"] = true
		_active_sync_group = ""
		return

	while is_inside_tree() and _choreo_run_id == run_id and not bool(entry.get("released", false)):
		await tree.process_frame
	_active_sync_group = ""


func _release_sync_registration() -> void:
	if _active_sync_group == "" or not is_inside_tree():
		_active_sync_group = ""
		return
	var tree := get_tree()
	if tree == null or not tree.has_meta(SYNC_BARRIER_META):
		_active_sync_group = ""
		return
	var barriers: Dictionary = tree.get_meta(SYNC_BARRIER_META, {})
	if barriers.has(_active_sync_group):
		var entry: Dictionary = barriers[_active_sync_group]
		entry["released"] = true
	_active_sync_group = ""


func _has_sync_group(group_id: String) -> bool:
	if behavior_mode != 2:
		return false
	for raw_step in choreography_steps:
		var step := raw_step as LivingAnimationStep
		if step != null and step.sync_group.strip_edges() == group_id:
			return true
	return false


func _set_choreo_physics(enabled: bool) -> void:
	_choreo_physics_disabled = not enabled
	for child in get_children():
		if child is CollisionShape3D:
			(child as CollisionShape3D).disabled = not enabled


func _play_clip_direct(anim_name: String, blend: float, loop: bool, spd: float) -> void:
	if not ap or anim_name == "" or not ap.has_animation(anim_name):
		return
	var anim := ap.get_animation(anim_name)
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	ap.speed_scale = spd
	ap.play(anim_name, blend)


func _resolve_anchor(anchor_name: String) -> LivingAnimationAnchor:
	var p := get_parent()
	if p != null and p.has_method("get_anchor_by_name"):
		return p.get_anchor_by_name(anchor_name)
	return null


func _resolve_path(path_name: String) -> LivingAnimationPath:
	var p := get_parent()
	if p != null and p.has_method("get_path_by_name"):
		return p.get_path_by_name(path_name)
	return null


func _extract_yaw(b: Basis) -> float:
	var fwd := -b.z
	fwd.y = 0.0
	if fwd.length_squared() < 1e-6:
		return 0.0
	return atan2(-fwd.x, -fwd.z)


# ========================================
# CORE E UTILITA' (Caricamento, Ossa, ecc.)
# ========================================

func load_model() -> Node3D:
	for child in get_children():
		child.queue_free()

	var model_root: Node3D = null
	if model_path.begins_with("res://"):
		print("Loading from resources ...")
		model_root = load_model_from_res()
	else:
		print("Loading from file ...")
		model_root = load_model_from_file()

	if model_root:
		add_child(model_root)
		model_root.position = Vector3.ZERO
		model_root.scale = Vector3.ONE
	else:
		push_error("Failed to load 3D model from path ", model_path)
	return model_root

func load_model_from_res() -> Node3D:
	if not ResourceLoader.exists(model_path): return null
	var model_scene = load(model_path)
	if model_scene is PackedScene:
		return model_scene.instantiate()
	return null

func load_model_from_file() -> Node3D:
	var gltf_doc := GLTFDocument.new()
	var gltf_state := GLTFState.new()
	var error := gltf_doc.append_from_file(model_path, gltf_state)
	if error != OK: return null
	var model_root := gltf_doc.generate_scene(gltf_state)
	_convert_to_runtime_glb_nodes(model_root)
	return model_root

func _convert_to_runtime_glb_nodes(node: Node):
	if node is ImporterMeshInstance3D:
		var mesh_instance = MeshInstance3D.new()
		if node.mesh: mesh_instance.mesh = node.mesh.get_mesh()
		mesh_instance.skin = node.skin
		mesh_instance.name = node.name
		mesh_instance.transform = node.transform
		var parent: Node = node.get_parent()
		if parent:
			parent.add_child(mesh_instance)
			parent.remove_child(node)
			node.queue_free()
			node = mesh_instance
	for child in node.get_children():
		_convert_to_runtime_glb_nodes(child)

func _get_named_node_or_bone_position(root: Node, candidate_names: Array[Variant], default_value: Vector3) -> Vector3:
	for candidate_name in candidate_names:
		var scene_node: Node = root.find_child(candidate_name, true, false)
		if scene_node:
			return scene_node.global_position

	var skeleton: Skeleton3D = _find_model_skeleton(root)
	if skeleton:
		for candidate_name in candidate_names:
			var bone_idx: int = skeleton.find_bone(candidate_name)
			if bone_idx != -1:
				var bone_transform: Transform3D = skeleton.get_bone_global_pose(bone_idx)
				return (skeleton.global_transform * bone_transform).origin

	return default_value

func get_chest_position() -> Vector3:
	if not ap or not ap.get_parent():
		return global_position

	var root: Node = ap.get_parent()
	var chest_names: Array[Variant] = [
		"UpperChest", "mixamorig_Spine2", "Chest", "mixamorig_Spine1",
		"Spine2", "Spine1", "Spine", "Torso", "Hips", "mixamorig_Hips"
	]
	return _get_named_node_or_bone_position(root, chest_names, global_position)

func get_shoulder_position(is_right: bool = true) -> Vector3:
	if not ap or not ap.get_parent():
		return global_position

	var root: Node = ap.get_parent()
	var shoulder_names: Array[Variant] = [
		"Shoulder.R", "Shoulder_R", "RightShoulder", "mixamorig_RightShoulder",
		"UpperArm.R", "UpperArm_R", "RightArm", "mixamorig_RightArm"
	] if is_right else [
		"Shoulder.L", "Shoulder_L", "LeftShoulder", "mixamorig_LeftShoulder",
		"UpperArm.L", "UpperArm_L", "LeftArm", "mixamorig_LeftArm"
	]
	return _get_named_node_or_bone_position(root, shoulder_names, get_chest_position())

func get_elbow_position(is_right: bool = true) -> Vector3:
	if not ap or not ap.get_parent():
		return global_position

	var root: Node = ap.get_parent()
	var elbow_names: Array[Variant] = [
		"ForeArm.R", "ForeArm_R", "RightForeArm", "mixamorig_RightForeArm",
		"LowerArm.R", "LowerArm_R", "RightLowerArm"
	] if is_right else [
		"ForeArm.L", "ForeArm_L", "LeftForeArm", "mixamorig_LeftForeArm",
		"LowerArm.L", "LowerArm_L", "LeftLowerArm"
	]
	return _get_named_node_or_bone_position(root, elbow_names, get_shoulder_position(is_right))

func get_arm_feedback_points(is_right: bool = true) -> Dictionary:
	var chest: Vector3 = get_chest_position()
	var shoulder: Vector3 = get_shoulder_position(is_right)
	var elbow: Vector3 = get_elbow_position(is_right)
	var hand: Vector3 = get_hand_position(is_right)

	return {
		"chest": chest,
		"shoulder": shoulder,
		"elbow": elbow,
		"hand": hand
	}

func get_hand_position(is_right: bool = true) -> Vector3:
	if not ap or not ap.get_parent():
		return Vector3.ZERO

	var bone_names: Array[Variant] = ["Hand.R", "Hand_R", "RightHand", "mixamorig_RightHand", "hand_right"] if is_right \
									 else ["Hand.L", "Hand_L", "LeftHand", "mixamorig_LeftHand", "hand_left"]
	var root: Node = ap.get_parent()
	return _get_named_node_or_bone_position(root, bone_names, global_position)

func get_pose_anchor_position() -> Vector3:
	if not ap or not ap.get_parent():
		return global_position

	var root: Node = ap.get_parent()
	var anchor_names: Array[Variant] = ["Head", "mixamorig_Head", "Neck", "mixamorig_Neck", "UpperChest", "Chest", "Spine2", "Spine1", "Spine", "Hips", "mixamorig_Hips", "Pelvis"]
	return _get_named_node_or_bone_position(root, anchor_names, global_position)

func _find_model_skeleton(root: Node) -> Skeleton3D:
	var skeleton_nodes: Array[Node] = root.find_children("*", "Skeleton3D", true, false)
	if skeleton_nodes.size() > 0: return skeleton_nodes[0] as Skeleton3D
	return null

func get_current_animation() -> String:
	return ap.current_animation if ap and ap.is_playing() else ""

func is_animation_playing() -> bool:
	return ap != null and ap.is_playing()

func await_animation_finish() -> void:
	if ap: await ap.animation_finished

func pause_animation() -> void:
	if ap and ap.is_playing(): ap.pause()

func resume_animation() -> void:
	if ap and not ap.is_playing(): ap.play()

func set_animation_position(position: float) -> void:
	if ap and ap.current_animation != "":
		ap.seek(clamp(position, 0.0, 1.0) * ap.get_animation(ap.current_animation).length)

func get_current_animation_length() -> float:
	if ap and ap.current_animation != "":
		var anim: Animation = ap.get_animation(ap.current_animation)
		if anim: return anim.length
	return 0.0

func get_current_animation_position() -> float:
	if ap and ap.current_animation != "":
		var anim: Animation = ap.get_animation(ap.current_animation)
		if anim and anim.length > 0: return ap.current_animation_position / anim.length
	return 0.0
