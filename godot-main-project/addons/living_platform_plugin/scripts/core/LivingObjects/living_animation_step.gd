@tool
extends Resource
class_name LivingAnimationStep

## Single step in a Living3DModelAnimatedObject choreography sequence.

enum MotionType {
	IN_PLACE,
	NON_IN_PLACE,
}

enum ApproachMode {
	NONE,
	WALK_DIRECT,
	WALK_PATH,
}

## Clip name inside the character's AnimationPlayer.
@export var anim_name: String = ""
## IN_PLACE keeps the character body at its origin; NON_IN_PLACE moves Root/Hips in space
## and disables capsule collisions during playback, consolidating arrival at the end.
@export var motion_type: MotionType = MotionType.IN_PLACE
## How the character reaches the anchor before starting this clip.
@export var approach: ApproachMode = ApproachMode.NONE
## Name of a LivingAnimationAnchor sibling under Living3DModelAnimatedObject (optional for IN_PLACE).
@export var anchor_node_name: String = ""
## Name of a LivingAnimationPath sibling used when approach == WALK_PATH.
@export var path_node_name: String = ""
## If true, loops this clip indefinitely (stops the sequence here).
@export var loop: bool = false
@export_range(0.1, 4.0, 0.05, "suffix:x") var speed_scale: float = 1.0
@export_range(0.0, 1.0, 0.01, "suffix:s") var blend_in: float = 0.22
## Optional shared group ID (e.g. "pas_de_deux_1"): all characters sharing this ID
## wait in idle after alignment and start their step on the exact same frame.
@export var sync_group: String = ""
## Optional idle pause (seconds) after completing the clip before moving to the next step.
@export_range(0.0, 30.0, 0.1, "suffix:s") var hold_after_sec: float = 0.0
