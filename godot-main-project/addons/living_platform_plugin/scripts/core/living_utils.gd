class_name LivingUtils


## Returns the root [LivingEnvironment] node of the current scene.
## Works both in-game (uses [SceneTree.current_scene]) and in the editor (uses [SceneTree.edited_scene_root]).
## Returns [code]null[/code] if no root scene is active, and asserts if the root is not a [LivingEnvironment].
static func get_root_LivingEnvironment(n: Node) -> LivingEnvironment:

	var tree: SceneTree = n.get_tree()
	var living_root: Node = tree.edited_scene_root if Engine.is_editor_hint() else tree.current_scene

	if living_root == null:
		return null

	assert (living_root is LivingEnvironment)

	return living_root


static func _set_owner_recursive(n: Node, owner: Node) -> void:
	if n == null or owner == null:
		return
	if not is_instance_valid(n) or not is_instance_valid(owner):
		return
	if not n.is_inside_tree() or not owner.is_inside_tree():
		# Se serve, puoi fare call_deferred qui, ma di solito non serve con Undo/Redo.
		return

	# owner deve essere antenato del nodo
	if n != owner and not owner.is_ancestor_of(n):
		return

	# set owner su n e subtree
	n.owner = owner
	for c in n.get_children():
		_set_owner_recursive(c, owner)


static func floor_distance(a: Vector3, b: Vector3) -> float:

	var a_floor := Vector3(a.x, 0.0, a.z)
	var b_floor := Vector3(b.x, 0.0, b.z)
	
	return a_floor.distance_to(b_floor)


## Returns the AABB of the given node in its own reference space, but without its own transformations.
## You can compute an AABB of the object positoned and rotated in space by composing it with the Node3D global_transform.
## If the selected node has no bounding box (e.g., because of missing geometries), the returned AABB will have position in 0,0,0 and size 0,0,0. Hence, its volume (see `.get_volume()`) will be 0.0.
static func get_node_aabb(root: Node3D, exclude_set: Array[Node3D] = []) -> AABB:
	return _collect_aabb_recursive(root, root, exclude_set)


## Transform of `node` in `root` space. Uses global_transform when both are in the
## tree (so top_level nodes are correct); otherwise composes local transforms.
static func _transform_to_root(root: Node3D, node: Node3D) -> Transform3D:
	if root == null or node == null:
		return Transform3D.IDENTITY
	if root.is_inside_tree() and node.is_inside_tree():
		return root.global_transform.affine_inverse() * node.global_transform
	var xform := Transform3D.IDENTITY
	var cursor: Node = node
	while cursor is Node3D:
		xform = (cursor as Node3D).transform * xform
		if cursor == root:
			return xform
		cursor = cursor.get_parent()
	return xform


static func _collect_aabb_recursive(root: Node3D, node: Node3D, exclude_set: Array[Node3D] = []) -> AABB:
	var result: AABB
	var has_result := false

	if node in exclude_set:
		return AABB(Vector3.ZERO, Vector3.ZERO)

	if node is VisualInstance3D:
		var vi := node as VisualInstance3D
		var local_aabb: AABB = vi.get_aabb()
		var to_root: Transform3D = _transform_to_root(root, node)
		result = to_root * local_aabb
		has_result = true

	for child in node.get_children():
		if child is Node3D:
			var child_aabb = _collect_aabb_recursive(root, child, exclude_set)
			if child_aabb: # if not null
				assert (child_aabb is AABB)
				if has_result:
					result = result.merge(child_aabb)
				else:
					result = child_aabb
					has_result = true

	return result if has_result else AABB(Vector3.ZERO, Vector3.ZERO)


## Returns the AABB of the given node in its own reference space, but considering ONLY
## children named "Volume" or "volume" (case-insensitive).
static func get_volume_aabb(root: Node3D) -> AABB:
	return _collect_volume_aabb_recursive(root, root)


static func _collect_volume_aabb_recursive(root: Node3D, node: Node3D) -> AABB:
	var result: AABB
	var has_result := false

	# Aggiunto il controllo sul nome in modo case-insensitive
	if node is VisualInstance3D and node.name.to_lower() == LivingConstants.LIVING_3DMODEL_VOLUME_COLLISION_NODE:
		var vi := node as VisualInstance3D
		var local_aabb: AABB = vi.get_aabb()
		var to_root: Transform3D = _transform_to_root(root, node)
		result = to_root * local_aabb
		has_result = true

	# Continuiamo a scavare nei figli per trovare tutti i "volume" annidati
	for child in node.get_children():
		if child is Node3D:
			var child_aabb = _collect_volume_aabb_recursive(root, child)
			
			# Il controllo originale per capire se child_aabb contiene dei dati
			if child_aabb: 
				assert (child_aabb is AABB)
				if has_result:
					result = result.merge(child_aabb)
				else:
					result = child_aabb
					has_result = true

	return result if has_result else AABB(Vector3.ZERO, Vector3.ZERO)


## Returns a new AABB scaled by [param factor] around its center point, keeping the center fixed.
static func scale_aabb_around_center(aabb: AABB, factor: float) -> AABB:
	var center = aabb.position + aabb.size * 0.5
	var half_size = aabb.size * 0.5 * factor
	var new_pos = center - half_size
	var new_size = half_size * 2.0
	return AABB(new_pos, new_size)


#
# Triggers
#

static func get_object_trigger_info(obj: Node3D) -> MeshInstance3D:

	# Area triggers
	var triggers = obj.find_children(LivingConstants.LIVING_3DMODEL_TRIGGER_COLLISION_NODE, "MeshInstance3D", true, false)
	triggers += obj.find_children(LivingConstants.LIVING_3DMODEL_TRIGGER_COLLISION_NODE.to_lower(), "MeshInstance3D", true, false)

	if triggers.is_empty():
		return null

	if triggers.size() > 1:
		print("Warning: more than 1 Trigger(s) (%) found for object %" % [triggers.length, obj.name])

	var trigger_mesh := triggers[0] as MeshInstance3D
	print("Found Trigger '%s'" % trigger_mesh.name)

	return trigger_mesh


#
#
#

## Parses a NextCloud public share link and returns { "base_url": String, "token": String }.
## Example: https://nextcloud.example.com/s/5ZK4QSbQGr9bktT
## -> { "base_url": "https://nextcloud.example.com", "token": "5ZK4QSbQGr9bktT" }
static func parse_nextcloud_share_link(shared_url: String) -> Dictionary:
	var url_regex := RegEx.new()
	url_regex.compile(r"^(https?)://([^/]+)(/.+)?$")
	var m := url_regex.search(shared_url)
	if m == null:
		push_error("Invalid URL: %s" % shared_url)
		return {}
	var scheme := m.get_string(1)
	var netloc  := m.get_string(2)
	var path    := m.get_string(3)
	if path == null:
		path = ""
	var parts := path.trim_prefix("/").trim_suffix("/").split("/")
	if parts.size() < 2 or parts[0] != "s":
		push_error("Unexpected share URL format: %s" % shared_url)
		return {}
	return { "base_url": "%s://%s" % [scheme, netloc], "token": parts[1] }


static func argmin(arr: Array) -> int:
	if arr.is_empty():
		return -1

	var min_val: float = arr[0]
	var min_idx: int = 0
	for i in range(1, arr.size()):
		var x = arr[i]
		if x < min_val:
			min_val = x
			min_idx = i
	return min_idx


## Given the ID of an environment:
## - scan the directory of saved scenes (SAVED_SCENES_FOLDER)
##   - filter by environment by reading item_id on the root LivingEnvironment node
## - sort them by date of last file modification
## - returns the most recent one
## - or returns "" if the environment has never been saved.
static func get_most_recent_scene(environment_id: int) -> String:
	var dir_path := "res://" + LivingConstants.SAVED_SCENES_FOLDER
	var candidates: Array[Dictionary] = []

	# ResourceLoader.list_directory works in exported builds; DirAccess/FileAccess text
	# scanning of res:// does not (see Godot docs on DirAccess in exported projects).
	for file_name in ResourceLoader.list_directory(dir_path):
		if file_name.begins_with(".") or not file_name.ends_with(".tscn"):
			continue
		var full_path := dir_path.path_join(file_name)
		if not ResourceLoader.exists(full_path):
			continue
		if _scene_root_environment_id(full_path) != environment_id:
			continue
		candidates.append({
			"path": full_path,
			"mtime": FileAccess.get_modified_time(full_path),
		})

	if candidates.is_empty():
		return ""

	candidates.sort_custom(func(a, b): return a["mtime"] < b["mtime"])
	return candidates.back()["path"]


static func _scene_root_environment_id(scene_path: String) -> int:
	var packed := load(scene_path) as PackedScene
	if packed == null:
		return -1

	var state := packed.get_state()
	for i in state.get_node_count():
		if state.get_node_path(i) != NodePath("."):
			continue
		for prop_idx in state.get_node_property_count(i):
			if state.get_node_property_name(i, prop_idx) == "item_id":
				return int(state.get_node_property_value(i, prop_idx))
		return -1

	return -1


## Returns the unscaled base size in meters of [param root] from its Volume AABB
## (falling back to visual AABB, or Vector3.ONE when empty).
static func get_item_base_size(root: Node3D) -> Vector3:
	if root == null:
		return Vector3.ONE
	var aabb: AABB = get_volume_aabb(root)
	if aabb.size.is_zero_approx():
		aabb = get_node_aabb(root)
	if aabb.size.is_zero_approx():
		return Vector3.ONE
	return aabb.size


## Collects a flat pre-order inventory snapshot of LivingItem nodes under [param env_root].
static func scan_environment(env_root: LivingEnvironment) -> Array:
	var out: Array = []
	if env_root == null:
		return out
	_scan_environment_r(env_root, out, 0)
	return out


static func _scan_environment_r(n: LivingItem, accumulator: Array, level: int) -> void:
	var is_locked := n.has_meta(LivingConstants.META_EDIT_LOCK) and bool(n.get_meta(LivingConstants.META_EDIT_LOCK))
	accumulator.append({
		"name": n.name,
		"visible": n.is_visible_in_tree(),
		"locked": is_locked,
		"nesting_level": level,
		"instance_id": n.get_instance_id(),
		"node_path": n.get_path(),
		"thumbnail_path": n.thumbnail_path,
		"type": n.get_script().get_global_name() if n.get_script() != null else n.get_class(),
	})
	for c in n.get_children():
		if c is LivingItem:
			# Slideshow sources: hide from inventory (slideshow is one object).
			if n is LivingSlideShowObject:
				continue
			_scan_environment_r(c, accumulator, level + 1)


## Formats a curated scene filename (e.g. "env_-_2026-01-01_-_xy.tscn") into a display title.
static func to_pretty_scene_name(file_name: String) -> String:
	if file_name == "":
		return "New Scene"
	var base: String = file_name.get_basename()
	base = base.replace("_-_", " - ")
	base = base.replace("_", " ")
	var words: PackedStringArray = base.split(" ")
	for i in range(words.size()):
		if words[i].length() > 0:
			if i == words.size() - 1 and words[i].length() <= 3:
				words[i] = words[i].to_upper()
			else:
				words[i] = words[i].substr(0, 1).to_upper() + words[i].substr(1)
	return " ".join(words)


## Sanitizes a human-readable scene name into a safe lowercase .tscn filename.
static func to_safe_scene_filename(pretty_name: String) -> String:
	var regex := RegEx.new()
	regex.compile("[^a-zA-Z0-9_\\s-]")
	var sanitized: String = regex.sub(pretty_name, "", true)

	var safe: String = sanitized.strip_edges().to_lower()
	safe = safe.replace(" - ", "_-_")
	safe = safe.replace(" ", "_")

	while safe.find("__") != -1:
		safe = safe.replace("__", "_")

	if safe == "" or safe == ".tscn":
		safe = "new_scene"

	if not safe.ends_with(".tscn"):
		safe += ".tscn"

	return safe
