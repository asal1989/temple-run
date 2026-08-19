extends Node3D
class_name CameraRig
## Smoothed third-person chase camera.
##
## The rig is a sibling of the player rather than a child. Parenting the camera
## to the player would copy every lane-change twitch straight into the view;
## following in script lets the camera lag slightly sideways, which is what
## makes a lane change read as movement.
##
## Runs in `_physics_process` because it (a) follows a body that moves in the
## physics step, so matching the tick avoids jitter, and (b) queries the physics
## space for occlusion, which is only legal during a physics frame.

@export var player_path: NodePath
@export var camera_path: NodePath = ^"Camera3D"

@export_group("Follow")
## Camera offset behind (+Z) and above (+Y) the player.
@export var offset: Vector3 = Vector3(0.0, 3.4, 7.0)
## Higher = tighter follow. X is deliberately looser than Z so lane changes
## are given a moment to be seen before the camera catches up.
@export var follow_speed_x: float = 6.0
## Softer than X/Z: the camera should trail a jump rather than track it
## exactly, which keeps the horizon steady while the player arcs.
@export var follow_speed_y: float = 4.5
@export var follow_speed_z: float = 14.0
## How far ahead of the player the camera aims.
@export var look_ahead: float = 9.0
@export var look_height: float = 1.2

@export_group("Heading")
## How fast the camera swings round to the new corridor after a corner. Slower
## than the runner's own turn, so the corner reads as a sweep rather than a cut.
@export var turn_follow_speed: float = 7.0

@export_group("Tilt")
## Radians of roll per metre-per-second of the player's sideways speed.
@export var tilt_per_speed: float = 0.012
@export var max_tilt: float = 0.16
@export var tilt_speed: float = 6.0

@export_group("Occlusion")
## Pull the camera in when scenery comes between it and the player.
@export var avoid_occlusion: bool = true
## Stop this far short of whatever the ray hit, so the camera never sits
## exactly inside a wall face.
@export var occlusion_margin: float = 0.35
@export var min_distance: float = 1.5

var _player: Node3D
var _camera: Camera3D
var _tilt: float = 0.0
## Smoothed yaw of the corridor the camera is looking down.
var _yaw: float = 0.0
## Smoothed local distance of the camera, so returning from an occluded
## position eases back out instead of popping.
var _current_distance: float = 0.0


func _ready() -> void:
	_player = get_node_or_null(player_path) as Node3D
	_camera = get_node_or_null(camera_path) as Camera3D
	if _player == null:
		push_warning("CameraRig: player_path is not set to a Node3D; camera will not follow.")
	if _camera == null:
		push_error("CameraRig: no Camera3D found at camera_path '%s'." % camera_path)
		return
	_current_distance = offset.length()
	if _player is PlayerController:
		_yaw = (_player as PlayerController).path_frame.basis.get_euler().y
		rotation.y = _yaw
	if _player != null:
		# Snap into place on the first frame instead of flying in from origin.
		global_position = _player.global_position
		_place_camera(_current_distance)


func _physics_process(delta: float) -> void:
	if _player == null or _camera == null:
		return

	var target: Vector3 = _player.global_position
	global_position = Vector3(
		_damp(global_position.x, target.x, follow_speed_x, delta),
		_damp(global_position.y, target.y, follow_speed_y, delta),
		_damp(global_position.z, target.z, follow_speed_z, delta)
	)

	_update_heading(delta)
	_update_tilt(delta)
	_place_camera(_resolve_distance())
	# Aim down the corridor. Using world -Z here would leave the camera staring
	# at the old direction after a corner.
	var ahead: Vector3 = Basis(Vector3.UP, _yaw) * Vector3(0.0, 0.0, -look_ahead)
	# Aim with the rig's own up vector, not world up: look_at() sets a global
	# basis, so passing Vector3.UP here would silently cancel the roll applied
	# in _update_tilt().
	_camera.look_at(target + Vector3(0.0, look_height, 0.0) + ahead, global_transform.basis.y)


## Frame-rate independent exponential smoothing. Plain `lerp(a, b, speed*delta)`
## changes feel with the tick rate, which matters once Android drops frames.
func _damp(from: float, to: float, speed: float, delta: float) -> float:
	return lerpf(from, to, 1.0 - exp(-speed * delta))


## Swings the rig round to face down the runner's current corridor. Everything
## else - the offset, the occlusion ray, the look target - is expressed relative
## to the rig, so this one value is what makes corners work for the camera.
func _update_heading(delta: float) -> void:
	if not (_player is PlayerController):
		return
	var wanted: float = (_player as PlayerController).path_frame.basis.get_euler().y
	_yaw = lerp_angle(_yaw, wanted, 1.0 - exp(-turn_follow_speed * delta))
	rotation.y = _yaw


func _update_tilt(delta: float) -> void:
	var lateral: float = 0.0
	if _player is PlayerController:
		var p := _player as PlayerController
		# Project onto the corridor's right axis: velocity.x is a world value
		# and would read as zero on a corridor running along X.
		lateral = p.velocity.dot(p.path_frame.basis.x)
	var wanted: float = clampf(-lateral * tilt_per_speed, -max_tilt, max_tilt)
	_tilt = _damp(_tilt, wanted, tilt_speed, delta)
	rotation.z = _tilt


## Distance the camera should sit at this frame, shortened if scenery blocks the
## view of the player.
func _resolve_distance() -> float:
	var wanted: float = offset.length()
	if avoid_occlusion:
		var focus: Vector3 = _player.global_position + Vector3(0.0, look_height, 0.0)
		var ideal: Vector3 = to_global(offset)
		var space := get_world_3d().direct_space_state
		var query := PhysicsRayQueryParameters3D.create(focus, ideal)
		# World geometry only: never let the player capsule or a coin pull the
		# camera in.
		query.collision_mask = GameConfig.MASK_WORLD | GameConfig.MASK_CAMERA_BLOCKER
		# Cast before calling get_rid(): it lives on CollisionObject3D, and the
		# typed `_player` reference is only a Node3D.
		var body := _player as CollisionObject3D
		if body != null:
			query.exclude = [body.get_rid()]
		var hit: Dictionary = space.intersect_ray(query)
		if not hit.is_empty():
			var blocked: float = focus.distance_to(hit["position"]) - occlusion_margin
			wanted = clampf(blocked, min_distance, wanted)
	# Snap in fast when blocked, ease back out slowly — the reverse feels laggy.
	var speed: float = 30.0 if wanted < _current_distance else 6.0
	_current_distance = _damp(_current_distance, wanted, speed, get_physics_process_delta_time())
	return _current_distance


func _place_camera(distance: float) -> void:
	var direction: Vector3 = offset.normalized()
	_camera.position = direction * distance
