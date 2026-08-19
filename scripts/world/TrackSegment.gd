extends Node3D
class_name TrackSegment
## One reusable piece of jungle path.
##
## A segment's origin sits at its *near* edge and it extends toward -Z, so
## chaining them is just `next_origin = previous_origin - length`. Phase 4
## replaces this single straight piece with the full variant set (turns,
## bridges, caves) but keeps this interface.

## Length along -Z in metres. Must match the ground mesh in the scene.
@export var length: float = GameConfig.SEGMENT_LENGTH


## World position where the next segment should start.
func get_end_position() -> Vector3:
	return global_position + Vector3(0.0, 0.0, -length)


## Called by TrackManager when this segment is pulled out of the pool.
## Nothing to restore yet; obstacles and coins hook in here from Phase 5.
func activate(at_position: Vector3) -> void:
	global_position = at_position
	visible = true
	set_process(true)


## Called before the segment goes back into the pool.
func deactivate() -> void:
	visible = false
	set_process(false)
