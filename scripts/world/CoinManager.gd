extends Node3D
class_name CoinManager
## Lays currency out along the track and handles picking it up.
##
## Hangs off the same `segment_spawned` signal the obstacles use, so the two
## stay independent — but it asks ObstacleManager which lanes are already taken
## before placing anything, because coins buried inside a stone block are worse
## than no coins at all.
##
## Patterns are deliberately readable: a straight line to follow, an arc that
## rewards a jump, a zigzag that pulls the runner across lanes. Each one is a
## reason to move rather than decoration.

signal picked_up(collectible: Collectible, total_value: int)

@export var track_manager_path: NodePath
@export var player_path: NodePath
@export var obstacle_manager_path: NodePath
## Ordered cheapest first; later entries are rarer and worth more.
@export var collectible_scenes: Array[PackedScene] = []
## Power-up pickups. One may replace a currency run on a given segment.
@export var power_up_scenes: Array[PackedScene] = []
## Chance a segment carries a power-up instead of currency.
@export_range(0.0, 1.0) var power_up_chance: float = 0.12
## No power-ups before this distance, so the opening is not a giveaway.
@export var power_up_min_distance: float = 120.0

@export_group("Layout")
## Spacing between pickups within a run of them, in metres.
@export var spacing: float = 2.2
@export_range(2, 12) var run_length: int = 6
## Height above the track for ground-level pickups.
@export var hover_height: float = 0.9
## Extra height at the peak of an arc pattern, tuned to sit inside the jump arc.
@export var arc_height: float = 1.5
## Chance a segment gets any currency at all.
@export_range(0.0, 1.0) var fill_chance: float = 0.75
## Chance a run is made of something rarer than a plain coin.
@export_range(0.0, 1.0) var rare_chance: float = 0.18

@export_group("Magnet")
## Metres the magnet power-up reaches.
@export var magnet_radius: float = 7.0
## How fast attracted pickups fly in.
@export var magnet_speed: float = 22.0

var _track: TrackManager
var _player: PlayerController
var _obstacles: ObstacleManager
## collectible_id -> Array[Collectible] waiting to be reused.
var _pools: Dictionary = {}
var _active: Array[Collectible] = []
var _magnet_active: bool = false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_track = get_node_or_null(track_manager_path) as TrackManager
	_player = get_node_or_null(player_path) as PlayerController
	_obstacles = get_node_or_null(obstacle_manager_path) as ObstacleManager
	if _track == null or _player == null:
		push_error("CoinManager: track_manager_path and player_path must both be set.")
		return
	if collectible_scenes.is_empty():
		push_warning("CoinManager: no collectible_scenes assigned; the track will have no coins.")
	_track.segment_spawned.connect(_on_segment_spawned)


func _physics_process(delta: float) -> void:
	if _player == null:
		return
	if _magnet_active:
		_apply_magnet(delta)
	_recycle_passed()


# --- placement ----------------------------------------------------------------

func _on_segment_spawned(segment: TrackSegment) -> void:
	if collectible_scenes.is_empty() or segment.is_turn():
		return
	if segment.obstacle_row_offsets.is_empty():
		return
	if (_rng.randf() < power_up_chance and not power_up_scenes.is_empty()
			and segment.track_distance > power_up_min_distance):
		_place_power_up(segment)
		return
	if _rng.randf() > fill_chance:
		return

	var pattern: int = _rng.randi_range(0, 2)
	var lane: int = _rng.randi_range(0, GameConfig.LANE_COUNT - 1)
	# Start far enough in that a run does not straddle the segment seam.
	var start_z: float = -4.0 - _rng.randf() * 4.0
	var scene: PackedScene = _pick_scene()

	for i in run_length:
		var z: float = start_z - float(i) * spacing
		if z < -GameConfig.SEGMENT_LENGTH + 2.0:
			break
		var this_lane: int = lane
		var height: float = hover_height

		match pattern:
			1:
				# Arc: rises into the middle of the run, sitting where a jump
				# takes the runner.
				var t: float = float(i) / maxf(float(run_length - 1), 1.0)
				height = hover_height + sin(t * PI) * arc_height
			2:
				# Zigzag across lanes, one step every two pickups.
				this_lane = clampi(lane + (0 if (i / 2) % 2 == 0 else 1), 0, GameConfig.LANE_COUNT - 1)

		var world_distance: float = segment.track_distance + absf(z)
		if _is_blocked(world_distance, this_lane, height):
			continue

		var item: Collectible = _take_from_pool(scene)
		if item == null:
			return
		var local := Transform3D(Basis.IDENTITY,
			Vector3(GameConfig.lane_to_x(this_lane), height, z))
		item.activate(segment.global_transform * local)
		_active.append(item)


## Drops a single power-up mid-segment, in a lane nothing else is using.
func _place_power_up(segment: TrackSegment) -> void:
	var scene: PackedScene = power_up_scenes[_rng.randi_range(0, power_up_scenes.size() - 1)]
	var z: float = -10.0 - _rng.randf() * 4.0
	var lanes: Array[int] = [0, 1, 2]
	lanes.shuffle()
	for lane in lanes:
		if _is_blocked(segment.track_distance + absf(z), lane, hover_height):
			continue
		var item: Collectible = _take_from_pool(scene)
		if item == null:
			return
		var local := Transform3D(Basis.IDENTITY,
			Vector3(GameConfig.lane_to_x(lane), hover_height + 0.2, z))
		item.activate(segment.global_transform * local)
		_active.append(item)
		return


## True when a hazard already owns this spot. Arc patterns are allowed over
## jumpable hazards, which is the classic "coins over the obstacle" reward, but
## anything at ground level defers to the hazard.
func _is_blocked(distance: float, lane: int, height: float) -> bool:
	if _obstacles == null:
		return false
	return _obstacles.is_occupied(distance, lane, height, 2.5)


func _pick_scene() -> PackedScene:
	if collectible_scenes.size() == 1 or _rng.randf() > rare_chance:
		return collectible_scenes[0]
	# Bias toward the less valuable end of the rare tail.
	var top: int = collectible_scenes.size() - 1
	var index: int = 1 + int(pow(_rng.randf(), 2.0) * float(top))
	return collectible_scenes[clampi(index, 1, top)]


# --- magnet -------------------------------------------------------------------

## Turned on and off by PowerUpManager.
func set_magnet_active(active: bool) -> void:
	_magnet_active = active


func _apply_magnet(delta: float) -> void:
	var target: Vector3 = _player.global_position + Vector3(0.0, 0.9, 0.0)
	for item in _active:
		if item.global_position.distance_to(target) <= magnet_radius:
			item.attract_toward(target, delta, magnet_speed)


# --- pooling ------------------------------------------------------------------

func _pool_for(id: StringName) -> Array:
	if not _pools.has(id):
		_pools[id] = []
	return _pools[id]


func _take_from_pool(scene: PackedScene) -> Collectible:
	# The pool is keyed by id, which is only known after one instance exists, so
	# probe the scene once and reuse that instance from then on.
	var probe_id: StringName = _scene_id(scene)
	var pool: Array = _pool_for(probe_id)
	if not pool.is_empty():
		return pool.pop_back()
	var item := scene.instantiate() as Collectible
	if item == null:
		push_error("CoinManager: a scene in collectible_scenes is not a Collectible.")
		return null
	add_child(item)
	item.collected.connect(_on_collected)
	return item


var _scene_ids: Dictionary = {}

func _scene_id(scene: PackedScene) -> StringName:
	if _scene_ids.has(scene):
		return _scene_ids[scene]
	var probe := scene.instantiate() as Collectible
	var id: StringName = probe.collectible_id if probe != null else &"unknown"
	if probe != null:
		probe.free()
	_scene_ids[scene] = id
	return id


func _recycle_passed() -> void:
	var forward: Vector3 = -_player.path_frame.basis.z
	var i: int = _active.size() - 1
	while i >= 0:
		var item: Collectible = _active[i]
		var behind: float = (item.global_position - _player.global_position).dot(forward)
		if behind < -GameConfig.SEGMENT_LENGTH:
			_retire(i)
		i -= 1


func _retire(index: int) -> void:
	var item: Collectible = _active[index]
	item.deactivate()
	_pool_for(item.collectible_id).push_back(item)
	_active.remove_at(index)


func _on_collected(item: Collectible) -> void:
	var index: int = _active.find(item)
	if index < 0:
		return
	picked_up.emit(item, item.value)
	_retire(index)


# --- lifecycle ----------------------------------------------------------------

func reset() -> void:
	while not _active.is_empty():
		_retire(_active.size() - 1)
	_magnet_active = false


func get_active_count() -> int:
	return _active.size()
