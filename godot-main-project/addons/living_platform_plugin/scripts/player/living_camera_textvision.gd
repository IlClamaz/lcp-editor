extends Node3D

class_name LivingCameraTextVision

# Riferimenti
@export var camera: Node3D
## The instance to manage the floating HUDs
@export var caption_manager: CaptionManager


func _ready() -> void:

	if caption_manager == null:
		caption_manager = CaptionManager.new(self)


func _process(delta: float) -> void:

	if camera:
		caption_manager._process(delta)


func raycast_closest_in_group(group_name: String, ray_length: float = 1000.0) -> LivingItem:
	var space_state := get_world_3d().direct_space_state
	var ray_origin: Vector3 = camera.global_position
	var ray_target: Vector3 = ray_origin + camera.global_transform.basis * Vector3(0.0, 0.0, -ray_length)

	var exclude: Array[RID] = []

	while true:
		var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_target)
		query.exclude = exclude
		query.collide_with_bodies = true
		query.collide_with_areas = false
		query.collision_mask = LivingConstants.LIVING_3DMODEL_FRONT_FACE_COLLISION_LAYER | LivingConstants.LIVING_3DMODEL_VOLUME_COLLISION_LAYER
		var result: Dictionary = space_state.intersect_ray(query)

		if result.is_empty():
			return null

		var node: Node = result["collider"]
		while node != null:
			if node.is_in_group(group_name):
				assert(node is LivingItem)
				return node as LivingItem
			node = node.get_parent()

		exclude.append(result["rid"])

	return null


func raycast_all_in_group(group_name: String, blocking_group: String = "", ray_length: float = 1000.0) -> Array[LivingItem]:
	var space_state := get_world_3d().direct_space_state
	var ray_origin: Vector3 = camera.global_position
	var ray_target: Vector3 = ray_origin + camera.global_transform.basis * Vector3(0.0, 0.0, -ray_length)

	var exclude: Array[RID] = []
	var found: Array[LivingItem] = []
	var seen_items: Dictionary = {}
	var blocked := false

	while true:
		var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_target)
		query.exclude = exclude
		query.collide_with_bodies = true
		query.collide_with_areas = false
		query.collision_mask = LivingConstants.LIVING_3DMODEL_FRONT_FACE_COLLISION_LAYER | LivingConstants.LIVING_3DMODEL_VOLUME_COLLISION_LAYER
		var result: Dictionary = space_state.intersect_ray(query)

		if result.is_empty():
			break

		exclude.append(result["rid"])

		var node: Node = result["collider"]
		while node != null:
			if blocking_group != "" and node.is_in_group(blocking_group):
				blocked = true
				break
			if node.is_in_group(group_name):
				assert(node is LivingItem)
				if not seen_items.has(node):
					found.append(node as LivingItem)
					seen_items[node] = true
				break
			node = node.get_parent()

		if blocked:
			break

	return found
