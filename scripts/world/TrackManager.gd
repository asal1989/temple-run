extends Node3D
class_name TrackManager
## Builds an endless track by chaining segments, and keeps ground under the
## runner forever.
##
## Placement is a cursor: a Transform3D holding where the next piece goes and
## which way it faces. Each placed segment reports its exit transform and the
## cursor moves there. Corners therefore need no special case — a corner is
## just a piece whose exit is rotated 90 degrees.
##
## Segments are never freed. They are hidden, dropped from the active list, and
## returned to a per-variant pool, so no allocation happens in the hot path on
## a mid-range Android phone.

signal segment_spawned(segment: TrackSegment)

@export var player_path: NodePath
## The pieces this world can be built from.
@export var variants: Array[TrackVariant] = []
## Always used for the opening stretch, and as the fallback when nothing else
## is eligible. Must be a straight.
@export var starter_variant: TrackVariant

## How many pieces are kept ahead of the runner.
@export_range(2, 16) var segments_ahead: int = 6
## How far behind the runner a piece must be before it is recycled. One extra
## segment of slack stops a piece vanishing inside the camera view.
@export var recycle_buffer: float = GameConfig.SEGMENT_LENGTH * 1.5
## Straight pieces placed before any corner or hazard can appear, so the run
## always opens somewhere fair.
@export_range(0, 10) var safe_opening_segments: int = 3
## Non-corner pieces required between two corners. Back-to-back corners give the
## runner no straight in which to read the next one, which is the definition of
## an unfair combination at speed.
@export_range(0, 5) var straights_between_turns: int = 1

var _player: PlayerController
var _active: Array[TrackSegment] = []
## variant id -> Array[TrackSegment] waiting to be reused.
var _pools: Dictionary = {}
## Where the next segment is placed, and which way it faces.
var _cursor: Transform3D = Transform3D.IDENTITY
## Distance from the start to the cursor, used against TrackVariant.min_distance.
var _built_distance: float = 0.0
var _placed_count: int = 0
var _last_variant_id: StringName = &""
var _consecutive: int = 0
## variant id -> index of the last placement, for cooldown checks.
var _last_placed_at: Dictionary = {}
## Pieces placed since the last corner, for the turn-spacing rule.
var _since_turn: int = 99
## False until the opening segments exist, so nothing extends a track that has
## not been built yet.
var _initialised: bool = false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_player = get_node_or_null(player_path) as PlayerController
	if _player == null:
		push_error("TrackManager: player_path does not point at a PlayerController.")
		return
	if starter_variant == null or starter_variant.scene == null:
		push_error("TrackManager: starter_variant must be set to a straight piece.")
		return
	_prewarm_pools()
	# Deferred on purpose. Systems that fill the track - obstacles, coins -
	# connect to `segment_spawned` in their own _ready(), which runs after this
	# one. Building here directly would emit the opening segments into the void
	# and the first run would start suspiciously empty.
	_build_initial_track.call_deferred()


func _physics_process(_delta: float) -> void:
	if _player == null or not _initialised:
		return
	_recycle_passed_segments()
	_extend_track()


## Instantiates one of every piece up front and parks it in the pool.
##
## Building a piece is not cheap - each one scatters several MultiMeshes - and
## doing it the first time a variant happens to come up mid-run is exactly when
## it hurts. The benchmark showed the cost as a 1%% low well under the median
## while the average looked fine.
func _prewarm_pools() -> void:
	var seen: Dictionary = {}
	for variant in variants + [starter_variant]:
		if variant == null or variant.scene == null or seen.has(variant.id):
			continue
		seen[variant.id] = true
		var segment := _take_from_pool(variant)
		if segment == null:
			continue
		segment.deactivate()
		_pool_for(variant.id).push_back(segment)


func _build_initial_track() -> void:
	# Start one piece behind the runner so there is ground under the spawn point
	# and some scenery in the very first camera frame.
	_cursor = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, GameConfig.SEGMENT_LENGTH))
	for i in segments_ahead + 1:
		if not _spawn_next():
			return
	_initialised = true


func _extend_track() -> void:
	# Compare along the runner's own path rather than a world axis, since after
	# a corner the track no longer runs along -Z.
	var horizon: float = _player.distance_travelled + float(segments_ahead) * GameConfig.SEGMENT_LENGTH
	# `while`, not `if`: a speed boost or a long frame can need more than one
	# piece in a single tick.
	while _built_distance < horizon:
		if not _spawn_next():
			set_physics_process(false)
			return


func _recycle_passed_segments() -> void:
	# Segments are appended front-to-back, so the oldest is always index 0.
	while _active.size() > 1:
		var oldest: TrackSegment = _active[0]
		if _player.global_position.distance_to(oldest.global_position) < recycle_buffer:
			break
		# Distance alone would also match a piece far *ahead*, so require that
		# the runner has actually gone past it.
		if not _is_behind_player(oldest):
			break
		_active.pop_front()
		oldest.deactivate()
		_pool_for(oldest.segment_id).push_back(oldest)


func _is_behind_player(segment: TrackSegment) -> bool:
	var to_segment: Vector3 = segment.global_position - _player.global_position
	# -Z of the player's path frame is forward, so a positive dot with +Z means
	# the piece is behind.
	return to_segment.dot(_player.path_frame.basis.z) > 0.0


func _spawn_next() -> bool:
	var variant: TrackVariant = _choose_variant()
	if variant == null:
		push_error("TrackManager: no usable variant; check the catalogue.")
		return false
	var segment: TrackSegment = _take_from_pool(variant)
	if segment == null:
		return false

	segment.track_distance = _built_distance
	segment.activate(_cursor)
	if segment.is_turn() and not segment.turn_entered.is_connected(_on_turn_entered):
		# Guarded: a corner coming back out of the pool is already wired up, and
		# connecting twice would offer the same turn to the runner twice.
		segment.turn_entered.connect(_on_turn_entered)
		segment.turn_exited.connect(_on_turn_exited)
	_active.push_back(segment)

	_cursor = segment.get_exit_transform()
	_built_distance += segment.travel_length
	_placed_count += 1
	_consecutive = _consecutive + 1 if variant.id == _last_variant_id else 1
	_last_variant_id = variant.id
	_last_placed_at[variant.id] = _placed_count
	_since_turn = 0 if variant.is_turn else _since_turn + 1
	segment_spawned.emit(segment)
	return true


## Weighted pick among the variants currently allowed. Returns the starter piece
## when nothing else qualifies, so generation can never stall.
func _choose_variant() -> TrackVariant:
	if _placed_count < safe_opening_segments:
		return starter_variant

	var eligible: Array[TrackVariant] = []
	var total: float = 0.0
	for variant in variants:
		if variant == null or variant.scene == null:
			continue
		if _built_distance < variant.min_distance:
			continue
		if variant.id == _last_variant_id and _consecutive >= variant.max_consecutive:
			continue
		if variant.is_turn and _since_turn < straights_between_turns:
			continue
		if variant.cooldown > 0 and _last_placed_at.has(variant.id):
			if _placed_count - int(_last_placed_at[variant.id]) <= variant.cooldown:
				continue
		eligible.append(variant)
		total += variant.weight

	if eligible.is_empty() or total <= 0.0:
		return starter_variant

	var roll: float = _rng.randf() * total
	for variant in eligible:
		roll -= variant.weight
		if roll <= 0.0:
			return variant
	return eligible.back()


func _pool_for(id: StringName) -> Array:
	if not _pools.has(id):
		_pools[id] = []
	return _pools[id]


func _take_from_pool(variant: TrackVariant) -> TrackSegment:
	var pool: Array = _pool_for(variant.id)
	if not pool.is_empty():
		return pool.pop_back()
	var segment := variant.scene.instantiate() as TrackSegment
	if segment == null:
		push_error("TrackManager: scene for variant '%s' is not a TrackSegment." % variant.id)
		return null
	segment.segment_id = variant.id
	add_child(segment)
	return segment


# --- turns --------------------------------------------------------------------

func _on_turn_entered(segment: TrackSegment) -> void:
	_player.enter_turn(segment.turn_direction, segment.get_turn_frame())


func _on_turn_exited(_segment: TrackSegment) -> void:
	_player.exit_turn()


# --- lifecycle ----------------------------------------------------------------

## Clears the track back to its starting state. Used by restart.
func reset() -> void:
	for segment in _active:
		# Signals stay connected: the segment is pooled, not freed, and
		# _spawn_next() will not double-connect it.
		segment.deactivate()
		_pool_for(segment.segment_id).push_back(segment)
	_active.clear()
	_built_distance = 0.0
	_placed_count = 0
	_consecutive = 0
	_last_variant_id = &""
	_last_placed_at.clear()
	_since_turn = 99
	set_physics_process(true)
	_build_initial_track()


## Debug/HUD helper.
func get_active_segment_count() -> int:
	return _active.size()


func get_last_segment_id() -> StringName:
	return _last_variant_id
