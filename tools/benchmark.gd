extends SceneTree
## Repeatable performance benchmark. Run with:
##
##   godot --path <project> -s tools/benchmark.gd
##
## Plays a fixed scripted route - the same corners taken, the same jumps and
## slides at the same ticks - so two runs are comparable. Reports percentiles
## rather than an average, because a runner that averages 60 but drops to 20 at
## every corner feels broken, and an average hides exactly that.
##
## Kept in the repo on purpose: Phase 14 tuning and the Phase 15 device build
## both need a number that means the same thing each time.

const WARMUP := 120
const SAMPLES := 900

var _player: PlayerController
var _frames := 0
var _fps: Array[float] = []
var _draw: Array[float] = []
var _prims: Array[float] = []
var _peak_vram := 0.0


func _initialize() -> void:
	# Pinned, or a window the OS decides to size differently makes two runs
	# incomparable - which is exactly what happened on the first measurement.
	DisplayServer.window_set_size(Vector2i(720, 1280))
	var main = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(main)
	var hud = main.get_node_or_null("DebugHud")
	if hud != null:
		hud.show_touch_buttons = false
	_player = main.get_node("Player")
	# Deterministic track: the same pieces in the same order every run.
	var track: TrackManager = main.get_node("TrackManager")
	track._rng.seed = 20240819
	var obstacles = main.get_node_or_null("ObstacleManager")
	if obstacles != null:
		obstacles._rng.seed = 20240819
	var coins = main.get_node_or_null("CoinManager")
	if coins != null:
		coins._rng.seed = 20240819


func _process(_delta: float) -> bool:
	_frames += 1

	# Scripted input, identical every run.
	var pending: int = _player.get_pending_turn_direction()
	if pending >= 0:
		_player.swipe_controller.emit_direction(pending)
	elif _frames % 47 == 0:
		_player.swipe_controller.emit_direction(SwipeController.Direction.UP)
	elif _frames % 83 == 0:
		_player.swipe_controller.emit_direction(SwipeController.Direction.DOWN)

	if _frames > WARMUP:
		_fps.append(Engine.get_frames_per_second())
		_draw.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		_prims.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		_peak_vram = maxf(_peak_vram, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))

	if _frames >= WARMUP + SAMPLES:
		_report()
		return true
	return false


func _percentile(values: Array[float], fraction: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	var index: int = clampi(int(float(sorted.size() - 1) * fraction), 0, sorted.size() - 1)
	return sorted[index]


func _mean(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var total := 0.0
	for v in values:
		total += v
	return total / float(values.size())


func _report() -> void:
	var window_size: Vector2i = DisplayServer.window_get_size()
	print("--- benchmark ---------------------------------------------")
	print("resolution      %dx%d   3d scale %.2f" % [
		window_size.x, window_size.y,
		ProjectSettings.get_setting("rendering/scaling_3d/scale", 1.0)])
	print("distance run    %.0f m" % _player.distance_travelled)
	print("fps  mean %5.1f   median %5.1f   1%% low %5.1f   min %5.1f" % [
		_mean(_fps), _percentile(_fps, 0.5), _percentile(_fps, 0.01), _percentile(_fps, 0.0)])
	print("draw calls      mean %6.0f   max %6.0f" % [_mean(_draw), _percentile(_draw, 1.0)])
	print("primitives      mean %6.0f   max %6.0f" % [_mean(_prims), _percentile(_prims, 1.0)])
	print("peak video mem  %.1f MB" % (_peak_vram / 1048576.0))
	print("-----------------------------------------------------------")
