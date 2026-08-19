extends Node3D
class_name ObstacleManager
## Populates freshly placed track segments with hazards.
##
## Listens to TrackManager rather than owning generation itself, so the track
## and the things on it stay independent: Phase 6 hangs coins off the same
## signal without either system knowing about the other.
##
## ## Fairness
##
## The brief asks for progressive difficulty that never becomes unfair. Three
## rules enforce that, and they are checked here rather than trusted to the
## random roll:
##
##   1. A row never blocks all three lanes with dodge-only pieces. There is
##      always a way through.
##   2. Rows are spaced by a minimum *reaction distance*, derived from the
##      runner's current speed, so there is always time to see and react.
##   3. Two rows needing opposite vertical actions (jump then slide) are never
##      placed within one reaction distance of each other.
##
## Difficulty raises the *density* of rows, not the tightness of the spacing,
## which is what keeps a fast run hard but still playable.

signal obstacle_hit(obstacle: Obstacle)

@export var track_manager_path: NodePath
@export var player_path: NodePath
## Every hazard this world can use.
@export var obstacle_scenes: Array[PackedScene] = []

@export_group("Difficulty")
## Chance a given row is occupied at the start of a run.
@export_range(0.0, 1.0) var base_density: float = 0.35
## Chance once the run has reached `density_ramp_distance`.
@export_range(0.0, 1.0) var max_density: float = 0.8
@export var density_ramp_distance: float = 1500.0
## No hazards at all before this distance, so a run always opens fairly.
@export var safe_opening_distance: float = 60.0

@export_group("Fairness")
## Seconds of warning the runner is guaranteed between two hazard rows. The
## distance this corresponds to grows automatically as the run speeds up.
@export var reaction_time: float = 0.75
## Never let the spacing fall below this many metres however fast the run gets.
@export var min_row_spacing: float = 8.0

var _track: TrackManager
var _player: PlayerController
## obstacle_id -> Array[Obstacle] waiting to be reused.
var _pools: Dictionary = {}
## Obstacles currently on the track, paired with the segment they belong to.
var _active: Array = []
## Prototype read once per scene so weights and spans are known before spawning.
var _catalogue: Array = []
## Distance along the track of the last row placed, and what it demanded.
var _last_row_distance: float = -1000.0
var _last_row_clear: int = -1
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_track = get_node_or_null(track_manager_path) as TrackManager
	_player = get_node_or_null(player_path) as PlayerController
	if _track == null or _player == null:
		push_error("ObstacleManager: track_manager_path and player_path must both be set.")
		return
	_build_catalogue()
	_track.segment_spawned.connect(_on_segment_spawned)


## Instantiates one of each hazard up front to read its metadata, then keeps
## those instances as the first entries in the pools. Reading `lane_span` and
## `clear_method` off a live node avoids duplicating that data in a resource
## that could drift out of step with the scene.
func _build_catalogue() -> void:
	for packed in obstacle_scenes:
		if packed == null:
			continue
		var probe := packed.instantiate() as Obstacle
		if probe == null:
			push_error("ObstacleManager: a scene in obstacle_scenes is not an Obstacle.")
			continue
		_catalogue.append({
			"scene": packed,
			"id": probe.obstacle_id,
			"clear": probe.clear_method,
			"span": probe.lane_span,
		})
		add_child(probe)
		probe.deactivate()
		probe.player_hit.connect(_on_obstacle_hit)
		_pool_for(probe.obstacle_id).push_back(probe)
	if _catalogue.is_empty():
		push_warning("ObstacleManager: no obstacles configured; the track will be empty.")


func _physics_process(_delta: float) -> void:
	_recycle_passed()


# --- placement ----------------------------------------------------------------

func _on_segment_spawned(segment: TrackSegment) -> void:
	if _catalogue.is_empty():
		return
	# Corners are left clear. A hazard on a corner would force a turn and a
	# dodge in the same instant, which is the unfair combination the brief warns
	# about.
	if segment.is_turn() or segment.obstacle_row_offsets.is_empty():
		return

	for offset in segment.obstacle_row_offsets:
		# Distance of this row measured along the track from the start.
		var row_distance: float = segment.track_distance + absf(offset)
		if row_distance < safe_opening_distance:
			continue
		if row_distance - _last_row_distance < _required_spacing():
			continue
		if _rng.randf() > _density_at(row_distance):
			continue
		_place_row(segment, offset, row_distance)


func _place_row(segment: TrackSegment, offset: float, row_distance: float) -> void:
	var entry: Dictionary = _pick_entry(row_distance)
	if entry.is_empty():
		return

	var lanes: Array[int] = _pick_lanes(entry)
	if lanes.is_empty():
		return

	for lane in lanes:
		var obstacle: Obstacle = _take_from_pool(entry)
		if obstacle == null:
			return
		# Full-width pieces sit on the centre line; single-lane pieces sit on
		# their lane.
		var x: float = 0.0 if int(entry["span"]) >= GameConfig.LANE_COUNT else GameConfig.lane_to_x(lane)
		var local := Transform3D(Basis.IDENTITY, Vector3(x, 0.0, offset))
		obstacle.activate(segment.global_transform * local)
		_active.append({
			"obstacle": obstacle,
			"id": entry["id"],
			"distance": row_distance,
			# -1 means the piece spans the whole track.
			"lane": -1 if int(entry["span"]) >= GameConfig.LANE_COUNT else lane,
			"clear": int(entry["clear"]),
		})

	_last_row_distance = row_distance
	_last_row_clear = int(entry["clear"])


## Metres the runner needs to see a hazard coming, at the speed it is running
## now. Tying this to speed rather than a constant is what stops Phase 9's speed
## ramp quietly turning fair spacing into unfair spacing.
func _required_spacing() -> float:
	return maxf(_player.forward_speed * reaction_time, min_row_spacing)


func _density_at(distance: float) -> float:
	var t: float = clampf(distance / maxf(density_ramp_distance, 1.0), 0.0, 1.0)
	return lerpf(base_density, max_density, t)


## Chooses a hazard, refusing one that would demand the opposite vertical action
## to the previous row when the two are close together.
func _pick_entry(row_distance: float) -> Dictionary:
	var too_close: bool = row_distance - _last_row_distance < _required_spacing() * 2.0
	var options: Array = []
	for entry in _catalogue:
		var clear: int = int(entry["clear"])
		var opposite_vertical: bool = (
			(clear == Obstacle.Clear.JUMP and _last_row_clear == Obstacle.Clear.SLIDE)
			or (clear == Obstacle.Clear.SLIDE and _last_row_clear == Obstacle.Clear.JUMP))
		if too_close and opposite_vertical:
			continue
		options.append(entry)
	if options.is_empty():
		return {}
	return options[_rng.randi_range(0, options.size() - 1)]


## Which lanes the hazard occupies. Full-width pieces return a single slot
## because one mesh covers the track; single-lane pieces may block one or two
## lanes, but never all three.
func _pick_lanes(entry: Dictionary) -> Array[int]:
	if int(entry["span"]) >= GameConfig.LANE_COUNT:
		return [GameConfig.LANE_CENTER]

	var lanes: Array[int] = [0, 1, 2]
	lanes.shuffle()
	# Blocking two of three lanes only once the run is under way; a single
	# blocker is the gentler shape and stays the common case.
	var count: int = 2 if _rng.randf() < 0.3 else 1
	return lanes.slice(0, count)


# --- pooling ------------------------------------------------------------------

func _pool_for(id: StringName) -> Array:
	if not _pools.has(id):
		_pools[id] = []
	return _pools[id]


func _take_from_pool(entry: Dictionary) -> Obstacle:
	var pool: Array = _pool_for(entry["id"])
	if not pool.is_empty():
		return pool.pop_back()
	var obstacle := (entry["scene"] as PackedScene).instantiate() as Obstacle
	if obstacle == null:
		return null
	add_child(obstacle)
	obstacle.player_hit.connect(_on_obstacle_hit)
	return obstacle


func _recycle_passed() -> void:
	var forward: Vector3 = -_player.path_frame.basis.z
	var i: int = _active.size() - 1
	while i >= 0:
		var obstacle: Obstacle = _active[i]["obstacle"]
		var behind: Vector3 = obstacle.global_position - _player.global_position
		if behind.dot(forward) < -GameConfig.SEGMENT_LENGTH:
			obstacle.deactivate()
			_pool_for(_active[i]["id"]).push_back(obstacle)
			_active.remove_at(i)
		i -= 1


## Whether a hazard already owns a spot, for systems placing things on the
## same track. Height matters: currency arcing over a jumpable hazard, or
## sitting under an overhead one, is a reward for doing the right thing rather
## than a clash.
func is_occupied(distance: float, lane: int, height: float, tolerance: float = 2.5) -> bool:
	for record in _active:
		if absf(float(record["distance"]) - distance) > tolerance:
			continue
		var record_lane: int = int(record["lane"])
		if record_lane != -1 and record_lane != lane:
			continue
		var clear: int = int(record["clear"])
		if clear == Obstacle.Clear.JUMP and height > 1.3:
			continue  # Arcs over the top of a low hazard.
		if clear == Obstacle.Clear.SLIDE and height < 0.95:
			continue  # Sits under an overhead hazard.
		return true
	return false


func _on_obstacle_hit(obstacle: Obstacle) -> void:
	obstacle_hit.emit(obstacle)
	_player.hit_obstacle(obstacle)


# --- lifecycle ----------------------------------------------------------------

func reset() -> void:
	for record in _active:
		record["obstacle"].deactivate()
		_pool_for(record["id"]).push_back(record["obstacle"])
	_active.clear()
	_last_row_distance = -1000.0
	_last_row_clear = -1


func get_active_count() -> int:
	return _active.size()
