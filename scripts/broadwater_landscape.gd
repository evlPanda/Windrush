extends Node3D
## Low-poly terrain and coastal town based on the Broadwater elevation grid.

const Terrain = preload("res://scripts/broadwater_terrain.gd")
const Geometry = preload("res://scripts/geometry.gd")
const Water = preload("res://scripts/water_surface.gd")
const CHUNK := 48
const FAR_TERRAIN_STRIDE := 3
const ShearwaterScenery = preload("res://scripts/shearwater_scenery.gd")

var ground_material := StandardMaterial3D.new()
var random := RandomNumberGenerator.new()


func _ready() -> void:
	Terrain.load_terrain()
	ground_material.vertex_color_use_as_albedo = true
	ground_material.roughness = 0.95
	ground_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	for z in range(0, Terrain.grid_height - 1, CHUNK):
		for x in range(0, Terrain.GRID_WIDTH - 1, CHUNK):
			_build_ground_chunk(x, z)
	if Terrain.location_index == 2:
		var scenery := ShearwaterScenery.new()
		scenery.name = "ShearwaterScenery"
		add_child(scenery)
	else:
		_build_coastal_town()
		_build_vegetation()


func _ground_colour(height: float, at: Vector2) -> Color:
	var sand := Color("e5cf9a")
	var grass := Color("82b76b")
	var forest := Color("5c965d")
	var shade := 0.96 + sin(at.x * 0.021 + at.y * 0.037) * 0.035 + sin(at.x * 0.073 - at.y * 0.052) * 0.025
	var color := sand.lerp(grass, smoothstep(0.6, 2.7, height)).lerp(forest, smoothstep(5.0, 14.0, height))
	if Terrain.location_index == 2:
		if ShearwaterScenery.CRAB_ISLAND.has_point(at) and height > -0.28:
			color = Color("786f45").lerp(Color("507d49"), smoothstep(-0.1, 0.8, height))
		elif ShearwaterScenery.STRADBROKE.has_point(at):
			color = Color("f0d9a0").lerp(Color("b0bb75"), smoothstep(1.2, 3.5, height)).lerp(Color("82aa66"), smoothstep(4.5, 10.0, height))
		elif ShearwaterScenery.PARK.has_point(at) and height > 0.55:
			color = Color("87b96b")
	return Color(color.r * shade, color.g * shade, color.b * shade)


func _build_ground_chunk(start_x: int, start_z: int) -> void:
	var columns := mini(CHUNK, Terrain.GRID_WIDTH - 1 - start_x) + 1
	var rows := mini(CHUNK, Terrain.grid_height - 1 - start_z) + 1
	var visible := false
	for z in range(rows):
		for x in range(columns):
			if Terrain.elevation_at_grid(start_x + x, start_z + z) > -1.7:
				visible = true
				break
		if visible:
			break
	if not visible:
		return
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	var has_shore := false
	vertices.resize(columns * rows)
	normals.resize(vertices.size())
	colours.resize(vertices.size())
	for z in range(rows):
		for x in range(columns):
			var gx := start_x + x
			var gz := start_z + z
			var height := Terrain.elevation_at_grid(gx, gz)
			has_shore = has_shore or (height >= -2.4 and height <= 2.0)
			var at := Terrain.origin + Vector2(gx, gz) * Terrain.STEP
			var slope_x := (Terrain.elevation_at_grid(gx + 1, gz) - Terrain.elevation_at_grid(gx - 1, gz)) / (2.0 * Terrain.STEP)
			var slope_z := (Terrain.elevation_at_grid(gx, gz + 1) - Terrain.elevation_at_grid(gx, gz - 1)) / (2.0 * Terrain.STEP)
			var index := z * columns + x
			vertices[index] = Vector3(at.x, Water.SEA_LEVEL + height, at.y)
			normals[index] = Vector3(-slope_x, 1.0, -slope_z).normalized()
			colours[index] = _ground_colour(height, at)
	# Keep the coastal chunks at survey resolution. Inland chunks retain
	# the original boundary vertices, so they meet neighbouring chunks exactly.
	var stride := 1 if has_shore else FAR_TERRAIN_STRIDE
	for z in range(0, rows - 1, stride):
		for x in range(0, columns - 1, stride):
			var end_x := mini(x + stride, columns - 1)
			var end_z := mini(z + stride, rows - 1)
			if stride == 1:
				var i := z * columns + x
				if maxf(maxf(vertices[i].y, vertices[i + 1].y), maxf(vertices[i + columns].y, vertices[i + columns + 1].y)) < Water.SEA_LEVEL - 1.7:
					continue
				indices.append_array(PackedInt32Array([i, i + 1, i + columns, i + 1, i + columns + 1, i + columns]))
			else:
				_append_inland_cell(indices, columns, rows, x, z, end_x, end_z)
	if indices.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var instance := Geometry.add_mesh(self, mesh, ground_material)
	instance.name = "TerrainChunk"
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _append_inland_cell(indices: PackedInt32Array, columns: int, rows: int, x: int, z: int, end_x: int, end_z: int) -> void:
	var a := z * columns + x
	var b := z * columns + end_x
	var c := end_z * columns + x
	var d := end_z * columns + end_x
	if x > 0 and z > 0 and end_x < columns - 1 and end_z < rows - 1:
		indices.append_array(PackedInt32Array([a, b, c, b, d, c]))
		return
	# Boundary fan uses all neighbouring edge samples, preserving seams.
	var perimeter := PackedInt32Array([a])
	for gx in range(x + 1, end_x):
		if z == 0:
			perimeter.append(z * columns + gx)
	perimeter.append(b)
	for gz in range(z + 1, end_z):
		if end_x == columns - 1:
			perimeter.append(gz * columns + end_x)
	perimeter.append(d)
	for gx in range(end_x - 1, x, -1):
		if end_z == rows - 1:
			perimeter.append(end_z * columns + gx)
	perimeter.append(c)
	for gz in range(end_z - 1, z, -1):
		if x == 0:
			perimeter.append(gz * columns + x)
	if end_x - x < 2 or end_z - z < 2:
		for gz in range(z, end_z):
			for gx in range(x, end_x):
				var i := gz * columns + gx
				indices.append_array(PackedInt32Array([i, i + 1, i + columns, i + 1, i + columns + 1, i + columns]))
		return
	var center := (z + (end_z - z) / 2) * columns + x + (end_x - x) / 2
	for i in range(perimeter.size()):
		indices.append_array(PackedInt32Array([center, perimeter[i], perimeter[(i + 1) % perimeter.size()]]))


func _build_coastal_town() -> void:
	random.seed = 271960
	# Low-rise mainland neighbourhoods and the Southport skyline. Positions
	# are stylized clusters constrained to measured dry land.
	var centres := [Vector2(-2250, -1200), Vector2(-2250, 100), Vector2(-2100, 1200), Vector2(-1700, 2350), Vector2(-900, 3650), Vector2(-150, 3200)]
	var building_mesh := BoxMesh.new()
	building_mesh.size = Vector3.ONE
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.82
	var transforms: Array[Transform3D] = []
	var colours: Array[Color] = []
	for i in range(centres.size()):
		var centre: Vector2 = centres[i]
		for j in range(65):
			var at := centre + Vector2(random.randf_range(-420, 420), random.randf_range(-460, 460))
			var ground := Terrain.elevation(at)
			if ground < 2.5 or ground > 24.0:
				continue
			var tower := Terrain.location_index == 1 and i >= 3 and j < 17
			var width := random.randf_range(17, 31) if tower else random.randf_range(10, 20)
			var height := random.randf_range(24, 85) if tower else random.randf_range(3.5, 12)
			var size := Vector3(width, height, width * random.randf_range(0.7, 1.4))
			var centre_3d := Vector3(at.x, Water.SEA_LEVEL + ground + height * 0.5, at.y)
			transforms.append(Transform3D(Basis.from_scale(size), centre_3d))
			colours.append([Color("d8dedd"), Color("afb9bc"), Color("e9dec9"), Color("9db6bf")][j % 4])
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = building_mesh
	multimesh.instance_count = transforms.size()
	for i in range(transforms.size()):
		multimesh.set_instance_transform(i, transforms[i])
		multimesh.set_instance_color(i, colours[i])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.name = "SouthportBuildings"
	add_child(instance)


func _build_vegetation() -> void:
	# The Spit, Wave Break Island and South Stradbroke's foreshore have a
	# dense parkland character. Batch simple toy-like coastal trees.
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.18
	trunk_mesh.bottom_radius = 0.27
	trunk_mesh.height = 1.0
	trunk_mesh.radial_segments = 5
	var crown_mesh := SphereMesh.new()
	crown_mesh.radius = 0.5
	crown_mesh.height = 1.0
	crown_mesh.radial_segments = 6
	crown_mesh.rings = 3
	var trunk_transforms: Array[Transform3D] = []
	var crown_transforms: Array[Transform3D] = []
	var areas := [Rect2(-1100, -4600, 1200, 2450), Rect2(-1850, -2500, 850, 850), Rect2(-650, -1900, 900, 3100), Rect2(-2350, -1000, 650, 2600)]
	for area in areas:
		for i in range(270):
			var at: Vector2 = area.position + Vector2(random.randf(), random.randf()) * area.size
			var height := Terrain.elevation(at)
			if height < 1.3 or height > 12.0:
				continue
			var ground := Vector3(at.x, height + Water.SEA_LEVEL, at.y)
			var tree_height := random.randf_range(3.5, 7.0)
			var spread := random.randf_range(2.5, 5.0)
			trunk_transforms.append(Transform3D(Basis.from_scale(Vector3(1, tree_height, 1)), ground + Vector3.UP * tree_height * 0.5))
			crown_transforms.append(Transform3D(Basis.from_scale(Vector3(spread, spread * 0.75, spread)), ground + Vector3.UP * tree_height))
	_add_tree_batch(trunk_mesh, trunk_transforms, Color("997b58"))
	_add_tree_batch(crown_mesh, crown_transforms, Color("438f57"))


func _add_tree_batch(mesh: Mesh, transforms: Array[Transform3D], color: Color) -> void:
	var trees := MultiMesh.new()
	trees.transform_format = MultiMesh.TRANSFORM_3D
	trees.mesh = mesh
	trees.instance_count = transforms.size()
	for i in range(transforms.size()):
		trees.set_instance_transform(i, transforms[i])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = trees
	instance.material_override = Geometry.material(color)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
