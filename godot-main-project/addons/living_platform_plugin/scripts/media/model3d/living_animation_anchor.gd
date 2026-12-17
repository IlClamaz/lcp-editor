@tool
extends Marker3D
class_name LivingAnimationAnchor

## Persistent 3D anchor sibling of Living3DModelAnimated under Living3DModelAnimatedObject.
## Protected from LivingSceneSanitizer so it survives scene save and server upload.

const VISUAL_NODE_NAME := "_AnchorEditorVisual"

@export var anchor_color: Color = Color(0.2, 0.78, 0.95, 0.85):
	set(v):
		anchor_color = v
		if Engine.is_editor_hint() and is_inside_tree():
			_rebuild_editor_visual()


func _ready() -> void:
	if Engine.is_editor_hint():
		_rebuild_editor_visual()
	else:
		var vis := get_node_or_null(VISUAL_NODE_NAME)
		if vis != null:
			vis.queue_free()


## Returns world transform preserving position and horizontal yaw only (upright).
func get_yaw_transform() -> Transform3D:
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	var yaw := 0.0
	if fwd.length_squared() >= 1e-6:
		fwd = fwd.normalized()
		yaw = atan2(-fwd.x, -fwd.z)
	return Transform3D(Basis(Vector3.UP, yaw), global_position)


func _rebuild_editor_visual() -> void:
	var existing := get_node_or_null(VISUAL_NODE_NAME)
	if existing != null:
		existing.queue_free()

	var root := Node3D.new()
	root.name = VISUAL_NODE_NAME
	add_child(root)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = anchor_color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = false

	# Base floor ring/disc
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.28
	cyl.bottom_radius = 0.28
	cyl.height = 0.02
	disc.mesh = cyl
	disc.material_override = mat
	disc.position = Vector3(0.0, 0.01, 0.0)
	root.add_child(disc)

	# Forward direction stem (-Z in Godot)
	var shaft := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.06, 0.025, 0.48)
	shaft.mesh = box
	shaft.material_override = mat
	shaft.position = Vector3(0.0, 0.02, -0.26)
	root.add_child(shaft)

	# Forward arrowhead (-Z)
	var tip := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.12
	cone.height = 0.22
	tip.mesh = cone
	tip.material_override = mat
	tip.rotation_degrees.x = -90.0
	tip.position = Vector3(0.0, 0.02, -0.56)
	root.add_child(tip)
