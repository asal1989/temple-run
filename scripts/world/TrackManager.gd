extends Node3D
class_name TrackManager
## Keeps ground under the player forever.
##
## Phase 1 scope: a straight placeholder path built from one segment scene.
## The recycling and pooling machinery is real, though, because retrofitting
## pooling later is far more invasive than writing it now — Phase 4 only has to
## add segment *variants* and turn handling on top.
##
## Segments are never freed: they are hidden, removed from the active list, and
## handed back to a pool. On a mid-range Android phone that keeps allocation out
## of the hot path entirely.

@export var segment_scene: PackedScene
@export var player_path: NodePath

## How many segments are kept in front of the player.
@export_range(2, 16) var segments_ahead: int = 6
## How far behind the player a segment must be before it is recycled. One extra
## segment of slack stops a segment vanishing inside the camera's view.
@export var recycle_buffer: float = GameConfig.SEGMENT_LENGTH

var _player: Node3D
var _active: Array[TrackSegment] = []
var _pool: Array[TrackSegment] = []
## World Z where the next segment will be placed. Decreases as we build ahead.
var _next_spawn_z: float = 0.0


func _ready() -> void:
	_player = get_node_or_null(player_path) as Node3D
	if segment_scene == null:
		push_error("TrackManager: segment_scene is not assigned; no track will spawn.")
		return
	if _player == null:
		push_error("TrackManager: player_path does not point at a Node3D.")
		return
	_build_initial_track()


func _physics_process(_delta: float) -> void:
	if _player == null or segment_scene == null:
		return
	_recycle_passed_segments()
	_extend_track()


func _build_initial_track() -> void:
	# Start one segment *behind* the player so there is ground under the spawn
	# point and a little scenery visible in the first camera frame.
	_next_spawn_z = GameConfig.SEGMENT_LENGTH
	for i in segments_ahead + 1:
		if not _spawn_next():
			return


func _extend_track() -> void:
	var horizon: float = _player.global_position.z - float(segments_ahead) * GameConfig.SEGMENT_LENGTH
	# `while`, not `if`: a speed boost or a long frame can require more than one
	# segment in a single tick.
	while _next_spawn_z > horizon:
		# Bail out rather than spin: a failed spawn leaves _next_spawn_z
		# unchanged, which would otherwise lock the loop for the whole frame.
		if not _spawn_next():
			set_physics_process(false)
			return


func _recycle_passed_segments() -> void:
	var cutoff: float = _player.global_position.z + recycle_buffer
	# Segments are appended front-to-back, so the oldest is always index 0.
	while not _active.is_empty() and _active[0].global_position.z > cutoff:
		var segment: TrackSegment = _active.pop_front()
		segment.deactivate()
		_pool.push_back(segment)


func _spawn_next() -> bool:
	var segment: TrackSegment = _take_from_pool()
	if segment == null:
		return false
	segment.activate(Vector3(0.0, 0.0, _next_spawn_z))
	_active.push_back(segment)
	_next_spawn_z -= segment.length
	return true


func _take_from_pool() -> TrackSegment:
	if not _pool.is_empty():
		return _pool.pop_back()
	var segment := segment_scene.instantiate() as TrackSegment
	if segment == null:
		push_error("TrackManager: segment_scene root must use the TrackSegment script.")
		return null
	add_child(segment)
	return segment


## Clears the track back to its starting state. Used by restart in a later phase.
func reset() -> void:
	for segment in _active:
		segment.deactivate()
		_pool.push_back(segment)
	_active.clear()
	_build_initial_track()


## Debug/HUD helper.
func get_active_segment_count() -> int:
	return _active.size()
