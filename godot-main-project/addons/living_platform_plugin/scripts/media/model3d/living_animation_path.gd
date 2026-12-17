@tool
extends Path3D
class_name LivingAnimationPath

## Persistent 3D walk curve sibling of Living3DModelAnimated under Living3DModelAnimatedObject.
## Protected from LivingSceneSanitizer so it survives scene save and server upload.

const VISUAL_NODE_NAME := "_PathEditorVisual"

var _pending_closed_loop: bool = false
var _syncing_curve: bool = false

@export var closed_loop: bool = false:
	set(v):
		_pending_closed_loop = v
		if curve != null and curve.closed != v:
			_syncing_curve = true
			curve.closed = v
			_syncing_curve = false
		if Engine.is_editor_hint() and is_inside_tree():
			_rebuild_editor_visual()
	get:
		if curve != null:
			return curve.closed
		return _pending_closed_loop

@export var ping_pong: bool = false

@export var path_color: Color = Color(0.25, 0.90, 0.45, 0.85):
	set(v):
		path_color = v
		if Engine.is_editor_hint() and is_inside_tree():
			_rebuild_editor_visual()

var _bound_curve: Curve3D = null


func _ready() -> void:
	if Engine.is_editor_hint() and (curve == null or curve.point_count == 0):
		var c := Curve3D.new()
		c.add_point(Vector3.ZERO)
		c.add_point(Vector3(0.0, 0.0, -2.0))
		c.add_point(Vector3(1.5, 0.0, -3.5))
		c.closed = _pending_closed_loop
		curve = c
	elif curve != null:
		_pending_closed_loop = curve.closed

	if Engine.is_editor_hint():
		_bind_curve_signal()
		_rebuild_editor_visual()
		set_process(true)
	else:
		set_process(false)
		_clear_editor_visuals()


func _process(_delta: float) -> void:
	if not Engine.is_editor_hint():
		return
	if curve != _bound_curve:
		_bind_curve_signal()
		_on_curve_changed()


func _bind_curve_signal() -> void:
	if _bound_curve != null and is_instance_valid(_bound_curve):
		if _bound_curve.changed.is_connected(_on_curve_changed):
			_bound_curve.changed.disconnect(_on_curve_changed)
	_bound_curve = curve
	if _bound_curve != null:
		if not _bound_curve.changed.is_connected(_on_curve_changed):
			_bound_curve.changed.connect(_on_curve_changed)


func _on_curve_changed() -> void:
	if _syncing_curve:
		return
	if curve != null:
		_pending_closed_loop = curve.closed
	if Engine.is_editor_hint():
		notify_property_list_changed()
		_rebuild_editor_visual()


func _clear_editor_visuals() -> void:
	for child in get_children():
		if child.name == VISUAL_NODE_NAME or child.has_meta("_is_path_editor_visual"):
			remove_child(child)
			child.free()


func _rebuild_editor_visual() -> void:
	_clear_editor_visuals()
	if not Engine.is_editor_hint() or curve == null or curve.point_count == 0:
		return

	var root := Node3D.new()
	root.name = VISUAL_NODE_NAME
	root.set_meta("_is_path_editor_visual", true)
	add_child(root)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = path_color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	# Control point markers
	var sphere := SphereMesh.new()
	sphere.radius = 0.09
	sphere.height = 0.18
	for i in range(curve.point_count):
		var pt_mesh := MeshInstance3D.new()
		pt_mesh.mesh = sphere
		pt_mesh.material_override = mat
		pt_mesh.position = curve.get_point_position(i) + Vector3(0.0, 0.06, 0.0)
		root.add_child(pt_mesh)

	# Sampled line segments so the path remains clearly visible when deselected
	var pts := curve.get_baked_points()
	if pts.size() >= 2:
		var im := ImmediateMesh.new()
		im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, mat)
		for p in pts:
			im.surface_add_vertex(p + Vector3(0.0, 0.04, 0.0))
		if curve.closed and not pts[pts.size() - 1].is_equal_approx(pts[0]):
			im.surface_add_vertex(pts[0] + Vector3(0.0, 0.04, 0.0))
		im.surface_end()
		var line_mi := MeshInstance3D.new()
		line_mi.mesh = im
		root.add_child(line_mi)


## Samples world-space waypoints along the curve at `step_spacing` meters.
func get_world_waypoints(step_spacing: float = 0.45) -> PackedVector3Array:
	var pts := PackedVector3Array()
	if curve == null or curve.point_count == 0:
		return pts
	if curve.point_count == 1:
		pts.append(to_global(curve.get_point_position(0)))
		return pts

	var total_len := curve.get_baked_length()
	if total_len <= 0.01:
		for i in range(curve.point_count):
			pts.append(to_global(curve.get_point_position(i)))
		return pts

	var spacing := maxf(step_spacing, 0.15)
	var d := 0.0
	while d < total_len:
		pts.append(to_global(curve.sample_baked(d)))
		d += spacing
	pts.append(to_global(curve.sample_baked(total_len)))
	return pts


## Returns world-space positions of the curve control nodes.
func get_node_world_positions() -> PackedVector3Array:
	var pts := PackedVector3Array()
	if curve == null:
		return pts
	for i in range(curve.point_count):
		pts.append(to_global(curve.get_point_position(i)))
	return pts


## Computes baked distance offsets monotonically for each control node on the curve.
func get_node_baked_offsets() -> PackedFloat32Array:
	var offsets := PackedFloat32Array()
	if curve == null or curve.point_count == 0:
		return offsets
	offsets.append(0.0)
	var total_len := curve.get_baked_length()
	var running := 0.0
	var seg := Curve3D.new()
	seg.bake_interval = curve.bake_interval
	for i in range(curve.point_count - 1):
		seg.clear_points()
		seg.add_point(curve.get_point_position(i), Vector3.ZERO, curve.get_point_out(i))
		seg.add_point(curve.get_point_position(i + 1), curve.get_point_in(i + 1), Vector3.ZERO)
		running += seg.get_baked_length()
		offsets.append(minf(running, total_len))
	return offsets


## Picks a random world spawn pose (position, -Z forward yaw, offset, node_index) on this path.
func get_random_spawn_pose(nodes_only: bool = false) -> Dictionary:
	if curve == null or curve.point_count == 0:
		return {}
	var total_len := curve.get_baked_length()
	var offsets := get_node_baked_offsets()
	var node_idx := -1
	var offset := 0.0
	var local_pos := curve.get_point_position(0)

	if nodes_only or total_len <= 0.01:
		node_idx = randi() % curve.point_count
		local_pos = curve.get_point_position(node_idx)
		offset = offsets[node_idx] if node_idx < offsets.size() else 0.0
	else:
		offset = randf_range(0.0, total_len)
		local_pos = curve.sample_baked(offset)

	var world_pos := to_global(local_pos)
	var yaw := 0.0
	if total_len > 0.05:
		var eps := minf(0.15, total_len * 0.25)
		var off_a := fposmod(offset - eps, total_len) if curve.closed else maxf(0.0, offset - eps)
		var off_b := fposmod(offset + eps, total_len) if curve.closed else minf(total_len, offset + eps)
		var pa := to_global(curve.sample_baked(off_a))
		var pb := to_global(curve.sample_baked(off_b))
		var fwd := Vector3(pb.x - pa.x, 0.0, pb.z - pa.z)
		if fwd.length_squared() > 0.0001:
			yaw = atan2(-fwd.x, -fwd.z)

	return {
		"position": world_pos,
		"yaw": yaw,
		"offset": offset,
		"node_index": node_idx,
	}


## Samples world waypoints along the curve between `from_offset` and `to_offset` (shortest arc if closed).
func get_world_arc_waypoints(from_offset: float, to_offset: float, step_spacing: float = 0.45) -> PackedVector3Array:
	var pts := PackedVector3Array()
	if curve == null or curve.point_count == 0:
		return pts
	var total_len := curve.get_baked_length()
	if total_len <= 0.01:
		pts.append(to_global(curve.get_point_position(0)))
		return pts

	var spacing := maxf(step_spacing, 0.15)
	if not curve.closed:
		var start_d := clampf(from_offset, 0.0, total_len)
		var end_d := clampf(to_offset, 0.0, total_len)
		var dist := absf(end_d - start_d)
		var dir := 1.0 if end_d >= start_d else -1.0
		var walked := spacing
		while walked < dist:
			pts.append(to_global(curve.sample_baked(start_d + dir * walked)))
			walked += spacing
		pts.append(to_global(curve.sample_baked(end_d)))
		return pts

	var a := fposmod(from_offset, total_len)
	var b := fposmod(to_offset, total_len)
	var fwd := fposmod(b - a, total_len)
	var bwd := total_len - fwd
	var dir := 1.0 if fwd <= bwd else -1.0
	var arc_len := fwd if fwd <= bwd else bwd
	var walked := spacing
	while walked < arc_len:
		pts.append(to_global(curve.sample_baked(fposmod(a + dir * walked, total_len))))
		walked += spacing
	pts.append(to_global(curve.sample_baked(b)))
	return pts


## Plans the next walking leg (`PackedVector3Array`) and updates `state` in place.
## target_mode: 0=Sequential, 1=Random Nodes, 2=Points on Curve
## traversal_mode: 0=Follow Curve, 1=Cut Across
func next_autonomous_leg(
	state: Dictionary,
	target_mode: int,
	traversal_mode: int,
	current_world_pos: Vector3,
	step_spacing: float = 0.45
) -> PackedVector3Array:
	var pts := PackedVector3Array()
	if curve == null or curve.point_count == 0:
		return pts
	if curve.point_count == 1:
		pts.append(to_global(curve.get_point_position(0)))
		return pts

	var total_len := curve.get_baked_length()
	var is_closed := curve.closed

	if target_mode == 0:
		var reverse := bool(state.get("reverse", false))
		var was_init := bool(state.get("initialized", false))
		state["initialized"] = true

		if traversal_mode == 1:
			var nodes := get_node_world_positions()
			if is_closed and nodes.size() >= 2:
				nodes.append(nodes[0])
			if reverse:
				nodes.reverse()
			var start_idx := 0
			if not was_init and not reverse and state.has("node_idx") and int(state["node_idx"]) >= 0:
				start_idx = int(state["node_idx"]) + 1
			for i in range(start_idx, nodes.size()):
				pts.append(nodes[i])
			if pts.is_empty():
				pts = nodes
		else:
			if not was_init and not reverse and state.has("offset") and total_len > 0.05:
				var start_off := clampf(float(state["offset"]), 0.0, total_len)
				var spacing := maxf(step_spacing, 0.15)
				var d := start_off + spacing
				while d < total_len:
					pts.append(to_global(curve.sample_baked(d)))
					d += spacing
				pts.append(to_global(curve.sample_baked(total_len)))
			else:
				pts = get_world_waypoints(step_spacing)
				if reverse:
					pts.reverse()

		if ping_pong and not is_closed:
			state["reverse"] = not reverse
		return pts

	var cur_offset := float(state.get("offset", 0.0))
	if not bool(state.get("initialized", false)):
		if state.has("offset"):
			cur_offset = float(state["offset"])
		else:
			cur_offset = curve.get_closest_offset(to_local(current_world_pos))
		state["initialized"] = true

	var target_offset := cur_offset
	var target_world := current_world_pos

	if target_mode == 1 or total_len <= 0.05:
		var offsets := get_node_baked_offsets()
		var cur_idx := int(state.get("node_idx", -1))
		var candidates: Array[int] = []
		var fallback: Array[int] = []
		for i in range(curve.point_count):
			if i == cur_idx:
				continue
			fallback.append(i)
			var w := to_global(curve.get_point_position(i))
			if Vector2(w.x - current_world_pos.x, w.z - current_world_pos.z).length() > 0.25:
				candidates.append(i)
		var pool := candidates if not candidates.is_empty() else fallback
		if pool.is_empty():
			return pts
		var next_idx: int = pool.pick_random()
		state["node_idx"] = next_idx
		target_offset = offsets[next_idx] if next_idx < offsets.size() else 0.0
		target_world = to_global(curve.get_point_position(next_idx))
	else:
		var min_sep := minf(1.0, total_len * 0.25)
		var best_off := randf_range(0.0, total_len)
		var best_world := to_global(curve.sample_baked(best_off))
		var best_dist := Vector2(best_world.x - current_world_pos.x, best_world.z - current_world_pos.z).length()
		for _try in range(7):
			if best_dist >= min_sep:
				break
			var cand_off := randf_range(0.0, total_len)
			var cand_world := to_global(curve.sample_baked(cand_off))
			var cand_dist := Vector2(cand_world.x - current_world_pos.x, cand_world.z - current_world_pos.z).length()
			if cand_dist > best_dist:
				best_off = cand_off
				best_world = cand_world
				best_dist = cand_dist
		state["node_idx"] = -1
		target_offset = best_off
		target_world = best_world

	state["offset"] = target_offset

	if traversal_mode == 1:
		pts.append(target_world)
		return pts

	var entry_world := to_global(curve.sample_baked(cur_offset))
	if Vector2(entry_world.x - current_world_pos.x, entry_world.z - current_world_pos.z).length() > 0.35:
		pts.append(entry_world)
	for wp in get_world_arc_waypoints(cur_offset, target_offset, step_spacing):
		pts.append(wp)
	return pts


## Picks a uniformly distributed XZ point within `radius` meters around `center_world`.
static func pick_random_point_in_radius(center_world: Vector3, radius: float) -> Vector3:
	if radius <= 0.05:
		return center_world
	var angle := randf_range(0.0, TAU)
	var dist := sqrt(randf()) * radius
	return Vector3(
		center_world.x + cos(angle) * dist,
		center_world.y,
		center_world.z + sin(angle) * dist
	)
