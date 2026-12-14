@tool
extends RefCounted
class_name LivingSceneSetup

## Ensures base scene nodes (player/camera, lights) exist in a LivingEnvironment scene.

const LIGHTS_SCENE := "res://addons/living_platform_plugin/scripts/media/lights/living_lights.tscn"
const PLAYER_SCENE := "res://addons/living_platform_plugin/scripts/player/living_camera.tscn"

const GROUP_LIGHTS := "living_lights"
const LEGACY_GROUP_LIGHTS := "curator_lights"
const GROUP_PLAYER := "living_player"
const LEGACY_GROUP_PLAYER := "curator_player"

const NAME_LIGHTS := "Living_Lights"
const NAME_PLAYER := "Living_Camera"


func has_lights(root: Node) -> bool:
	return _find_first_match(root, [GROUP_LIGHTS, LEGACY_GROUP_LIGHTS], NAME_LIGHTS) != null


func has_player(root: Node) -> bool:
	return _find_first_match(root, [GROUP_PLAYER, LEGACY_GROUP_PLAYER], NAME_PLAYER) != null


func ensure_lights(parent: Node, owner: Node) -> Node:
	if parent == null:
		return null
	var existing := _find_first_match(parent, [GROUP_LIGHTS, LEGACY_GROUP_LIGHTS], NAME_LIGHTS)
	if existing != null:
		return existing

	var packed := load(LIGHTS_SCENE) as PackedScene
	if packed == null:
		push_error("LivingSceneSetup: Cannot load lights scene: %s" % LIGHTS_SCENE)
		return null

	var inst := packed.instantiate()
	inst.name = NAME_LIGHTS
	inst.add_to_group(GROUP_LIGHTS)
	_add_child_persistent(parent, inst, owner)
	return inst


func ensure_player(parent: Node, owner: Node) -> Node:
	if parent == null:
		return null
	var existing := _find_first_match(parent, [GROUP_PLAYER, LEGACY_GROUP_PLAYER], NAME_PLAYER)
	if existing != null:
		return existing

	var packed := load(PLAYER_SCENE) as PackedScene
	if packed == null:
		push_error("LivingSceneSetup: Cannot load player scene: %s" % PLAYER_SCENE)
		return null

	var inst := packed.instantiate()
	inst.name = NAME_PLAYER
	inst.add_to_group(GROUP_PLAYER)
	_add_child_persistent(parent, inst, owner)
	return inst


func ensure_all(parent: Node, owner: Node) -> void:
	ensure_player(parent, owner)
	ensure_lights(parent, owner)


func _add_child_persistent(parent: Node, child: Node, owner: Node) -> void:
	parent.add_child(child)
	child.owner = owner


func _find_first_match(root: Node, groups: Array[String], expected_name: String) -> Node:
	if root == null:
		return null
	for g in groups:
		if root.is_in_group(g):
			return root
	if root.name == expected_name:
		return root
	for c in root.get_children():
		var found := _find_first_match(c, groups, expected_name)
		if found != null:
			return found
	return null
