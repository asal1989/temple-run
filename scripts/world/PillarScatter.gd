extends MultiMeshInstance3D
class_name PillarScatter
## Carved stone pillars lining the track - the "ancient ruins" signifier that
## was entirely absent since the FBX ruins pack was abandoned twice this
## project for scale/axis bugs. A plain textured cylinder needs no import
## step and cannot suffer the same failure.

@export var count: int = 6
@export var band_near: float = 5.0
@export var band_far: float = 5.6
@export var length: float = 24.0
@export_enum("Both:0", "Left:-1", "Right:1") var side: int = 0
@export var height: float = 4.2
@export var radius: float = 0.5
@export var seed_value: int = 1
@export var texture: Texture2D


func _ready() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.72, 0.66, 0.52)
	mat.roughness = 0.9
	if texture != null:
		mat.albedo_texture = texture
		# The carved motif repeats about once per metre of real height in the
		# source photo; one repeat over the pillar's height reads as a single
		# carved column rather than a smeared or overly busy wrap.
		mat.uv1_scale = Vector3(2.2, height / 4.0, 1.0)

	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius * 1.08
	cyl.height = height
	cyl.radial_segments = 10
	cyl.material = mat

	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = cyl
	multimesh.instance_count = count
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in count:
		var s_side: float = (-1.0 if i % 2 == 0 else 1.0) if side == 0 else float(side)
		var x: float = s_side * rng.randf_range(band_near, band_far)
		var z: float = -length * (float(i / 2) / float(max(count / 2 - 1, 1)))
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU * 0.02))
		multimesh.set_instance_transform(i, Transform3D(basis, Vector3(x, height * 0.5, z)))
