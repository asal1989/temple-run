extends MultiMeshInstance3D
class_name VineScatter
## Hanging vines dropping from canopy height - the single most-requested
## jungle signifier that was completely absent before. Each vine is a bent
## strip built from a handful of segments so it reads as trailing down and
## slightly swaying rather than a rigid rod.

@export var count: int = 18
@export var band_near: float = 5.0
@export var band_far: float = 11.0
@export var length: float = 24.0
@export_enum("Both:0", "Left:-1", "Right:1") var side: int = 0
@export var hang_height_min: float = 2.5
@export var hang_height_max: float = 4.5
@export var seed_value: int = 1
@export var color: Color = Color(0.2, 0.4, 0.16)


func _ready() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _build_vine_mesh(mat)
	multimesh.instance_count = count
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in count:
		var s_side: float = (-1.0 if i % 2 == 0 else 1.0) if side == 0 else float(side)
		var x: float = s_side * rng.randf_range(band_near, band_far)
		var z: float = -rng.randf_range(0.0, length)
		var h: float = rng.randf_range(hang_height_min, hang_height_max)
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(1.0, h, 1.0))
		multimesh.set_instance_transform(i, Transform3D(basis, Vector3(x, h, z)))


## A thin bent strip: straight for the top third, curving outward toward the
## bottom the way a vine trailing in still air actually hangs, rather than a
## perfectly straight cylinder that reads as a rope, not a plant.
func _build_vine_mesh(mat: StandardMaterial3D) -> ArrayMesh:
	var segments := 10
	var width := 0.1
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	for i in segments + 1:
		var t: float = float(i) / float(segments)
		var y: float = -t
		var bow: float = sin(t * PI * 0.5) * 0.12
		# Leaves bulge the strip wider every third segment, so the silhouette
		# reads as trailing foliage rather than a bare vine rope.
		var bulge: float = width * (1.8 if i % 3 == 0 else 1.0)
		var left := Vector3(-bulge, y, bow)
		var right := Vector3(bulge, y, bow)
		verts.append(left)
		verts.append(right)
		normals.append(Vector3(0, 0, 1))
		normals.append(Vector3(0, 0, 1))
		uvs.append(Vector2(0, t))
		uvs.append(Vector2(1, t))
		if i < segments:
			var base: int = i * 2
			indices.append_array([base, base + 1, base + 2, base + 1, base + 3, base + 2])

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, mat)
	return mesh
