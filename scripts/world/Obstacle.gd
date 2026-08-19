extends Area3D
class_name Obstacle
## A hazard placed on the track.
##
## Whether an obstacle can be cleared is decided by *geometry*, not by checking
## the player's state. A jumpable obstacle is simply short, and its collision
## shape sits low enough that a jump arc passes over it; a slide obstacle hangs
## in the air with a gap underneath that only the slide capsule fits through.
##
## That matters because it keeps one source of truth. If the shapes are right,
## then the jump height, the slide capsule and the hitboxes can never disagree
## with each other the way a `if player.is_jumping(): ignore` check eventually
## does.
##
## Obstacles are Areas rather than bodies on purpose: running into one should
## end the run, not shove the runner sideways.

## How the player is expected to get past this.
enum Clear {
	JUMP,   ## Low. Jump over it.
	SLIDE,  ## Overhead. Slide under it.
	DODGE,  ## Full height, one lane. Change lane.
}

signal player_hit(obstacle: Obstacle)

@export var obstacle_id: StringName = &"stone_block"
@export var clear_method: Clear = Clear.JUMP

## How many lanes this piece occupies. Full-width pieces (3) must be cleared
## vertically; single-lane pieces leave somewhere to go sideways.
@export_range(1, 3) var lane_span: int = 1


func _ready() -> void:
	# Layer 3 (obstacle), scanning only for layer 2 (player).
	collision_layer = GameConfig.MASK_OBSTACLE
	collision_mask = GameConfig.MASK_PLAYER
	monitorable = true
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if body is PlayerController:
		player_hit.emit(self)


## Called by ObstacleManager when taken from the pool.
func activate(at: Transform3D) -> void:
	global_transform = at
	visible = true
	set_deferred(&"monitoring", true)


func deactivate() -> void:
	visible = false
	set_deferred(&"monitoring", false)
