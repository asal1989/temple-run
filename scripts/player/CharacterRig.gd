extends Node3D
class_name CharacterRig
## Procedurally animates the Explorer.
##
## Every pose in `data/design_reference.md` (run / jump / slide / turn / fall /
## death) is generated in code from joint angles rather than baked into an
## AnimationPlayer. For an endless runner that is the better trade:
##
##   * the run cycle stays locked to actual ground speed, so when Phase 9 ramps
##     the speed the legs keep up instead of sliding;
##   * poses blend from wherever the body currently is, so a slide interrupted
##     by a jump does not snap;
##   * it costs no animation data and no skinning work on mobile.
##
## When real rigged art replaces the primitive rig, this script is deleted and
## an AnimationTree takes over — the `PlayerState` names already line up.

enum Joint { HIPS, TORSO, NECK, ARM_L, ELBOW_L, ARM_R, ELBOW_R, LEG_L, KNEE_L, LEG_R, KNEE_R }

const _JOINT_PATHS := {
	Joint.HIPS: ^"Root/Hips",
	Joint.TORSO: ^"Root/Hips/Torso",
	Joint.NECK: ^"Root/Hips/Torso/Neck",
	Joint.ARM_L: ^"Root/Hips/Torso/ArmL",
	Joint.ELBOW_L: ^"Root/Hips/Torso/ArmL/Elbow",
	Joint.ARM_R: ^"Root/Hips/Torso/ArmR",
	Joint.ELBOW_R: ^"Root/Hips/Torso/ArmR/Elbow",
	Joint.LEG_L: ^"Root/Hips/LegL",
	Joint.KNEE_L: ^"Root/Hips/LegL/Knee",
	Joint.LEG_R: ^"Root/Hips/LegR",
	Joint.KNEE_R: ^"Root/Hips/LegR/Knee",
}

## Where to read state and velocity from. Defaults to the parent, which is how
## the rig sits inside Player.tscn.
@export var player_path: NodePath = ^".."

@export_group("Run cycle")
## Stride cycles per metre travelled. This is what keeps the feet from skating
## when the run speed changes.
@export var stride_rate: float = 0.29
@export var leg_swing: float = 0.85
@export var knee_bend: float = 1.25
@export var arm_swing: float = 0.7
@export var elbow_bend: float = 0.85
@export var run_lean: float = 0.2
## Vertical bounce of the whole body, in metres.
@export var bob_height: float = 0.05

@export_group("Blending")
## How fast joints converge on the target pose.
@export var blend_speed: float = 16.0
## The run cycle is driven every frame, so it can converge faster than the
## one-shot poses without looking twitchy.
@export var run_blend_speed: float = 26.0

var _player: PlayerController
var _root: Node3D
var _joints: Array[Node3D] = []
var _target: Array[Vector3] = []
var _root_pos_target: Vector3 = Vector3.ZERO
var _root_rot_target: Vector3 = Vector3.ZERO
var _phase: float = 0.0
var _blend: float = 0.0


func _ready() -> void:
	_root = $Root
	_player = get_node_or_null(player_path) as PlayerController
	if _player == null:
		push_warning("CharacterRig: no PlayerController at '%s'; rig will idle." % player_path)
	_joints.resize(Joint.size())
	_target.resize(Joint.size())
	for joint in _JOINT_PATHS:
		var node := get_node_or_null(_JOINT_PATHS[joint]) as Node3D
		if node == null:
			push_error("CharacterRig: missing joint node '%s'." % _JOINT_PATHS[joint])
			return
		_joints[joint] = node
		_target[joint] = Vector3.ZERO


func _process(delta: float) -> void:
	if _player == null or _joints.is_empty() or _joints[0] == null:
		return

	var state: PlayerState = _player.state
	# Along the corridor, not world Z, so the stride survives a corner.
	var speed: float = absf(_player.velocity.dot(-_player.path_frame.basis.z))
	var grounded: bool = not state.is_airborne()

	# Advance the stride by distance, not by time, so the cycle stays in step
	# with the ground at any speed.
	if grounded and not state.is_sliding() and not state.is_dead():
		_phase = fposmod(_phase + speed * stride_rate * delta * TAU, TAU)

	_reset_targets()
	match state.current:
		PlayerState.State.RUN:
			_pose_run()
			_blend = run_blend_speed
		PlayerState.State.JUMP:
			_pose_jump()
			_blend = blend_speed
		PlayerState.State.FALL:
			_pose_fall()
			_blend = blend_speed
		PlayerState.State.SLIDE:
			_pose_slide()
			_blend = blend_speed
		PlayerState.State.DEAD:
			_pose_death()
			_blend = blend_speed

	_blend_toward_targets(delta)


func _reset_targets() -> void:
	for i in _target.size():
		_target[i] = Vector3.ZERO
	_root_pos_target = Vector3.ZERO
	_root_rot_target = Vector3.ZERO


## Positive X rotation swings a limb forward (toward -Z), so a knee bending
## backward is a negative angle and an elbow bending forward is positive.
func _pose_run() -> void:
	var swing: float = sin(_phase)
	_target[Joint.LEG_L] = Vector3(swing * leg_swing, 0.0, 0.0)
	_target[Joint.LEG_R] = Vector3(-swing * leg_swing, 0.0, 0.0)
	# A leg only folds while it is travelling backward through the stride.
	_target[Joint.KNEE_L] = Vector3(-(maxf(-swing, 0.0) * knee_bend + 0.12), 0.0, 0.0)
	_target[Joint.KNEE_R] = Vector3(-(maxf(swing, 0.0) * knee_bend + 0.12), 0.0, 0.0)
	# Arms counter-swing against the legs.
	_target[Joint.ARM_L] = Vector3(-swing * arm_swing, 0.0, 0.0)
	_target[Joint.ARM_R] = Vector3(swing * arm_swing, 0.0, 0.0)
	_target[Joint.ELBOW_L] = Vector3(elbow_bend, 0.0, 0.0)
	_target[Joint.ELBOW_R] = Vector3(elbow_bend, 0.0, 0.0)
	_target[Joint.TORSO] = Vector3(run_lean, 0.0, 0.0)
	# Head counter-rotates so the runner keeps looking down the track.
	_target[Joint.NECK] = Vector3(-run_lean * 0.8, 0.0, 0.0)
	# Two footfalls per stride cycle, hence the doubled frequency.
	_root_pos_target = Vector3(0.0, absf(sin(_phase * 2.0)) * bob_height, 0.0)


func _pose_jump() -> void:
	# A running leap: lead knee tucked high, trailing leg extended behind.
	_target[Joint.LEG_L] = Vector3(1.0, 0.0, 0.0)
	_target[Joint.KNEE_L] = Vector3(-1.35, 0.0, 0.0)
	_target[Joint.LEG_R] = Vector3(-0.55, 0.0, 0.0)
	_target[Joint.KNEE_R] = Vector3(-0.85, 0.0, 0.0)
	_target[Joint.ARM_L] = Vector3(-1.35, 0.0, -0.25)
	_target[Joint.ARM_R] = Vector3(0.95, 0.0, 0.25)
	_target[Joint.ELBOW_L] = Vector3(0.8, 0.0, 0.0)
	_target[Joint.ELBOW_R] = Vector3(0.7, 0.0, 0.0)
	_target[Joint.TORSO] = Vector3(0.12, 0.0, 0.0)
	_target[Joint.NECK] = Vector3(-0.1, 0.0, 0.0)


func _pose_fall() -> void:
	# Arms out for balance, legs reaching for the ground.
	_target[Joint.ARM_L] = Vector3(-0.35, 0.0, -1.05)
	_target[Joint.ARM_R] = Vector3(-0.35, 0.0, 1.05)
	_target[Joint.ELBOW_L] = Vector3(0.45, 0.0, 0.0)
	_target[Joint.ELBOW_R] = Vector3(0.45, 0.0, 0.0)
	_target[Joint.LEG_L] = Vector3(0.35, 0.0, 0.0)
	_target[Joint.LEG_R] = Vector3(-0.2, 0.0, 0.0)
	_target[Joint.KNEE_L] = Vector3(-0.5, 0.0, 0.0)
	_target[Joint.KNEE_R] = Vector3(-0.35, 0.0, 0.0)
	_target[Joint.TORSO] = Vector3(-0.12, 0.0, 0.0)


## Feet-first slide. The hips drop and the legs fold forward so the silhouette
## fits under the low obstacles (`swing_log`, `fire_trap`) it exists to clear.
func _pose_slide() -> void:
	_root_pos_target = Vector3(0.0, -0.43, 0.0)
	_target[Joint.LEG_L] = Vector3(1.0, 0.0, 0.06)
	_target[Joint.KNEE_L] = Vector3(-1.6, 0.0, 0.0)
	_target[Joint.LEG_R] = Vector3(1.15, 0.0, -0.06)
	_target[Joint.KNEE_R] = Vector3(-1.5, 0.0, 0.0)
	_target[Joint.TORSO] = Vector3(-1.05, 0.0, 0.0)
	# Head pitches back up so the runner still faces down the track.
	_target[Joint.NECK] = Vector3(0.8, 0.0, 0.0)
	_target[Joint.ARM_L] = Vector3(-1.5, 0.0, -0.3)
	_target[Joint.ARM_R] = Vector3(-1.2, 0.0, 0.3)
	_target[Joint.ELBOW_L] = Vector3(0.5, 0.0, 0.0)
	_target[Joint.ELBOW_R] = Vector3(0.9, 0.0, 0.0)


## Used from Phase 5 onward, when a collision ends the run.
func _pose_death() -> void:
	_root_pos_target = Vector3(0.0, -0.55, 0.0)
	_root_rot_target = Vector3(-0.35, 0.0, 0.25)
	_target[Joint.TORSO] = Vector3(-0.5, 0.0, 0.0)
	_target[Joint.NECK] = Vector3(0.3, 0.0, 0.0)
	_target[Joint.ARM_L] = Vector3(-2.2, 0.0, -0.5)
	_target[Joint.ARM_R] = Vector3(-2.0, 0.0, 0.5)
	_target[Joint.LEG_L] = Vector3(0.7, 0.0, 0.2)
	_target[Joint.LEG_R] = Vector3(0.45, 0.0, -0.2)
	_target[Joint.KNEE_L] = Vector3(-0.9, 0.0, 0.0)
	_target[Joint.KNEE_R] = Vector3(-1.1, 0.0, 0.0)


func _blend_toward_targets(delta: float) -> void:
	# Frame-rate independent smoothing, so the pose settles at the same rate
	# whether the phone is holding 60 FPS or dropping frames.
	var weight: float = 1.0 - exp(-_blend * delta)
	for i in _joints.size():
		var joint: Node3D = _joints[i]
		if joint != null:
			joint.rotation = joint.rotation.lerp(_target[i], weight)
	_root.position = _root.position.lerp(_root_pos_target, weight)
	_root.rotation = _root.rotation.lerp(_root_rot_target, weight)


## Snaps instantly to the current target instead of easing in. Used on restart
## so a revived runner does not unfold out of the death pose.
func snap_to_pose() -> void:
	for i in _joints.size():
		if _joints[i] != null:
			_joints[i].rotation = _target[i]
	_root.position = _root_pos_target
	_root.rotation = _root_rot_target
	_phase = 0.0
