extends MeshInstance3D

const GRID_X := 400
const GRID_Z := 225

func _ready() -> void:
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var w := GRID_X + 1
	var d := GRID_Z + 1
	if verts.size() != w * d:
		push_error("Jumlah vertex tidak cocok: %d (harusnya %d)" % [verts.size(), w * d])
		return

	var heights := PackedFloat32Array()
	heights.resize(w * d)
	for i in range(w * d):
		heights[i] = verts[i].y

	var shape := HeightMapShape3D.new()
	shape.map_width = w
	shape.map_depth = d
	shape.map_data = heights

	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.scale = Vector3(2.0, 1.0, 2.0)  # 1 sel heightmap = 2 m

	var body := StaticBody3D.new()
	body.add_child(cs)
	add_child(body)
