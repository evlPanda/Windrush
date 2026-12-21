extends Node3D
## Recognisable low-poly features around Shearwater Park and the north Broadwater.

const Terrain = preload("res://scripts/broadwater_terrain.gd")
const Geometry = preload("res://scripts/geometry.gd")
const Water = preload("res://scripts/water_surface.gd")
const STREET_DATA := "res://assets/maps/shearwater-streets.json"
const CRAB_ISLAND := Rect2(-2110, -6070, 620, 1130)
const STRADBROKE := Rect2(-1300, -8700, 1450, 6500)
const PARK := Rect2(-2180, -4800, 100, 450)

var random := RandomNumberGenerator.new()
var house_count := 0
var road_polygon_count := 0
var mangrove_count := 0
var island_tree_count := 0


func _ready() -> void:
	random.seed = 271460
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(STREET_DATA))
	if data is Dictionary:
		_build_streets(data.roads)
		_build_houses(data.houses)
	_build_mangroves()
	_build_stradbroke_trees()
	_build_park()
	_build_bayview_harbour()


func _ground(at: Vector2) -> float:
	return Water.SEA_LEVEL + Terrain.elevation(at)


func _instance_batch(batch_name: String, mesh: Mesh, transforms: Array[Transform3D], colours: Array[Color], parent: Node3D = null) -> MultiMeshInstance3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.86
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for i in range(transforms.size()):
		multimesh.set_instance_transform(i, transforms[i])
		multimesh.set_instance_color(i, colours[i])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.name = batch_name
	(parent if parent != null else self).add_child(instance)
	return instance


func _chunk_tree_batch(batch_name: String, mesh: Mesh, transforms: Array[Transform3D], colours: Array[Color], cell_size: float) -> void:
	# Cull distant woodland in spatial batches instead of drawing the entire
	# island's forest whenever a single tree is visible.
	var chunks := {}
	for i in range(transforms.size()):
		var at := transforms[i].origin
		var cell := Vector2i(floori(at.x / cell_size), floori(at.z / cell_size))
		if not chunks.has(cell):
			var batch_transforms: Array[Transform3D] = []
			var batch_colours: Array[Color] = []
			chunks[cell] = [batch_transforms, batch_colours]
		chunks[cell][0].append(transforms[i])
		chunks[cell][1].append(colours[i])
	var group := Node3D.new()
	group.name = batch_name
	add_child(group)
	for cell in chunks:
		_instance_batch("Trees", mesh, chunks[cell][0], chunks[cell][1], group)


func _build_streets(roads: Array) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in roads:
		var points := PackedVector2Array()
		for point in ring:
			points.append(Vector2(point[0], point[1]))
		var triangles := Geometry2D.triangulate_polygon(points)
		if triangles.is_empty():
			continue
		road_polygon_count += 1
		for i in range(0, triangles.size(), 3):
			_road_triangle(surface, points[triangles[i]], points[triangles[i + 1]], points[triangles[i + 2]])
	if road_polygon_count > 0:
		var roads_mesh := Geometry.add_mesh(self, surface.commit(), Geometry.material(Color("7c8587")))
		roads_mesh.name = "RunawayBayStreets"
		roads_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _road_triangle(surface: SurfaceTool, a: Vector2, b: Vector2, c: Vector2) -> void:
	# Split long triangles so the narrow road ribbons follow the surveyed terrain.
	var ab := a.distance_squared_to(b)
	var bc := b.distance_squared_to(c)
	var ca := c.distance_squared_to(a)
	if maxf(ab, maxf(bc, ca)) > 1600.0:
		if ab >= bc and ab >= ca:
			var midpoint := (a + b) * 0.5
			_road_triangle(surface, a, midpoint, c)
			_road_triangle(surface, midpoint, b, c)
		elif bc >= ca:
			var midpoint := (b + c) * 0.5
			_road_triangle(surface, a, b, midpoint)
			_road_triangle(surface, a, midpoint, c)
		else:
			var midpoint := (c + a) * 0.5
			_road_triangle(surface, a, b, midpoint)
			_road_triangle(surface, midpoint, b, c)
		return
	for at in [a, b, c]:
		surface.set_normal(Vector3.UP)
		surface.add_vertex(Vector3(at.x, maxf(_ground(at) + 0.22, Water.SEA_LEVEL + 0.45), at.y))


func _build_houses(houses: Array) -> void:
	var walls: Array[Transform3D] = []
	var roofs: Array[Transform3D] = []
	var wall_colours: Array[Color] = []
	var roof_colours: Array[Color] = []
	var wall_palette := [Color("f2e3c6"), Color("dce0db"), Color("e0c2a5"), Color("c3cdd0"), Color("d6dacf")]
	var roof_palette := [Color("a8654d"), Color("686c70"), Color("91816c"), Color("b17360"), Color("828d90")]
	for house in houses:
		var at := Vector2(house[0], house[1])
		# Leave the marina tower lots open for their individual architecture.
		if Rect2(-2550, -3330, 245, 235).has_point(at) or PARK.grow(8.0).has_point(at) or _ground(at) < 0.55:
			continue
		var heading := Basis(Vector3.UP, float(house[2]))
		var width: float = house[3]
		var depth: float = house[4]
		var height: float = house[5]
		var ground := _ground(at)
		var roof_height := random.randf_range(1.5, 2.6)
		walls.append(Transform3D(heading.scaled_local(Vector3(width, height, depth)), Vector3(at.x, ground + height * 0.5, at.y)))
		roofs.append(Transform3D(heading.scaled_local(Vector3(width + 0.7, roof_height, depth + 0.7)), Vector3(at.x, ground + height + roof_height * 0.5, at.y)))
		wall_colours.append(wall_palette[random.randi_range(0, wall_palette.size() - 1)])
		roof_colours.append(roof_palette[random.randi_range(0, roof_palette.size() - 1)])
	house_count = walls.size()
	var wall_mesh := BoxMesh.new()
	wall_mesh.size = Vector3.ONE
	var roof_mesh := PrismMesh.new()
	roof_mesh.size = Vector3.ONE
	_instance_batch("RunawayBayHouses", wall_mesh, walls, wall_colours)
	_instance_batch("RunawayBayRoofs", roof_mesh, roofs, roof_colours)


func _tree_meshes() -> Array[Mesh]:
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.16
	trunk.bottom_radius = 0.28
	trunk.height = 1.0
	trunk.radial_segments = 4
	var crown := SphereMesh.new()
	crown.radius = 0.5
	crown.height = 1.0
	crown.radial_segments = 5
	crown.rings = 2
	return [trunk, crown]


func _build_mangroves() -> void:
	var trunks: Array[Transform3D] = []
	var crowns: Array[Transform3D] = []
	var trunk_colours: Array[Color] = []
	var crown_colours: Array[Color] = []
	var foliage := [Color("315f42"), Color("3d774b"), Color("4b8653"), Color("57975b")]
	# Dense, overlapping low crowns on the actual intertidal island surface.
	# The slightly submerged fringe represents mangroves rooted in tidal mud.
	for z in range(int(CRAB_ISLAND.position.y), int(CRAB_ISLAND.end.y), 12):
		for x in range(int(CRAB_ISLAND.position.x), int(CRAB_ISLAND.end.x), 12):
			var at := Vector2(x, z) + Vector2(random.randf_range(-3.5, 3.5), random.randf_range(-3.5, 3.5))
			var height := Terrain.elevation(at)
			if height < -0.28 or height > 2.0:
				continue
			var ground := Vector3(at.x, _ground(at), at.y)
			var trunk_height := random.randf_range(2.0, 3.8)
			var spread := random.randf_range(10.0, 15.0)
			trunks.append(Transform3D(Basis.from_scale(Vector3(1.4, trunk_height, 1.4)), ground + Vector3.UP * trunk_height * 0.5))
			crowns.append(Transform3D(Basis.from_scale(Vector3(spread, spread * 0.48, spread * 0.92)), ground + Vector3.UP * (trunk_height + 0.6)))
			trunk_colours.append(Color("80694a"))
			crown_colours.append(foliage[random.randi_range(0, foliage.size() - 1)])
	mangrove_count = crowns.size()
	var meshes := _tree_meshes()
	_chunk_tree_batch("CrabIslandMangroveTrunks", meshes[0], trunks, trunk_colours, 350.0)
	_chunk_tree_batch("CrabIslandMangroveCanopy", meshes[1], crowns, crown_colours, 350.0)


func _build_stradbroke_trees() -> void:
	var trunks: Array[Transform3D] = []
	var crowns: Array[Transform3D] = []
	var trunk_colours: Array[Color] = []
	var crown_colours: Array[Color] = []
	var foliage := [Color("47794b"), Color("638d55"), Color("72995e"), Color("3f714c")]
	for z in range(int(STRADBROKE.position.y), int(STRADBROKE.end.y), 25):
		for x in range(int(STRADBROKE.position.x), int(STRADBROKE.end.x), 25):
			var at := Vector2(x, z) + Vector2(random.randf_range(-8, 8), random.randf_range(-8, 8))
			var height := Terrain.elevation(at)
			# Preserve both sandy beaches and the wind-blown low dune edges.
			if height < 1.8 or height > 28.0:
				continue
			var sand_edge := minf(Terrain.elevation(at + Vector2(18, 0)), Terrain.elevation(at - Vector2(18, 0)))
			if sand_edge < 0.9 or random.randf() < 0.12:
				continue
			var ground := Vector3(at.x, _ground(at), at.y)
			var tree_height := random.randf_range(4.5, 9.0)
			var spread := random.randf_range(10.0, 18.0)
			trunks.append(Transform3D(Basis.from_scale(Vector3(1.5, tree_height, 1.5)), ground + Vector3.UP * tree_height * 0.5))
			crowns.append(Transform3D(Basis.from_scale(Vector3(spread, spread * 0.8, spread)), ground + Vector3.UP * tree_height))
			trunk_colours.append(Color("947d59"))
			crown_colours.append(foliage[random.randi_range(0, foliage.size() - 1)])
	island_tree_count = crowns.size()
	var meshes := _tree_meshes()
	_chunk_tree_batch("SouthStradbrokeTrunks", meshes[0], trunks, trunk_colours, 500.0)
	_chunk_tree_batch("SouthStradbrokeWoodland", meshes[1], crowns, crown_colours, 500.0)


func _build_park() -> void:
	# A few shade trees along the road and at the ends of the park, leaving
	# the middle lawn and the sandy access to the water clear for rigging.
	var trunks: Array[Transform3D] = []
	var crowns: Array[Transform3D] = []
	var trunk_colours: Array[Color] = []
	var crown_colours: Array[Color] = []
	for at in [Vector2(-2170, -4770), Vector2(-2170, -4730), Vector2(-2175, -4650), Vector2(-2170, -4560), Vector2(-2155, -4515), Vector2(-2170, -4435), Vector2(-2160, -4380)]:
		if Terrain.elevation(at) < 0.8:
			continue
		var ground := Vector3(at.x, _ground(at), at.y)
		trunks.append(Transform3D(Basis.from_scale(Vector3(1.5, 5.5, 1.5)), ground + Vector3.UP * 2.75))
		crowns.append(Transform3D(Basis.from_scale(Vector3(10.0, 6.5, 10.0)), ground + Vector3.UP * 6.0))
		trunk_colours.append(Color("8a735b"))
		crown_colours.append(Color("5f9d59"))
	var meshes := _tree_meshes()
	_instance_batch("ShearwaterParkTrunks", meshes[0], trunks, trunk_colours)
	_instance_batch("ShearwaterParkShadeTrees", meshes[1], crowns, crown_colours)


func _build_bayview_harbour() -> void:
	# The four buildings have different silhouettes and the waterfront
	# Broadwater Tower is the highest of this recognisable skyline.
	_build_tower("BroadwaterTower", Vector2(-2400, -3145), Vector2(37, 34), 105, 34, true)
	_build_tower("BayviewTower", Vector2(-2510, -3200), Vector2(33, 30), 82, 26, true)
	_build_tower("LeewardTower", Vector2(-2420, -3285), Vector2(29, 26), 62, 20, false)
	_build_tower("LesColonnades", Vector2(-2375, -3245), Vector2(28, 24), 57, 18, false)


func _build_tower(tower_name: String, at: Vector2, footprint: Vector2, height: float, floors: int, rounded: bool) -> void:
	var ground := _ground(at)
	var core: Mesh
	var balcony: Mesh
	if rounded:
		var round_core := CylinderMesh.new()
		round_core.top_radius = 0.5
		round_core.bottom_radius = 0.5
		round_core.height = 1.0
		round_core.radial_segments = 12
		core = round_core
		balcony = round_core
	else:
		var box := BoxMesh.new()
		box.size = Vector3.ONE
		core = box
		balcony = box
	var tower := Geometry.add_mesh(self, core, Geometry.material(Color("86aab9")), Vector3(at.x, ground + height * 0.5, at.y))
	tower.name = tower_name
	tower.scale = Vector3(footprint.x * 0.84, height, footprint.y * 0.84)
	tower.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var transforms: Array[Transform3D] = []
	var colours: Array[Color] = []
	for floor in range(floors + 1):
		var at_height := ground + 1.0 + (height - 1.0) * floor / floors
		transforms.append(Transform3D(Basis.from_scale(Vector3(footprint.x, 0.68, footprint.y)), Vector3(at.x, at_height, at.y)))
		colours.append(Color("ebe7d9"))
	_instance_batch(tower_name + "Balconies", balcony, transforms, colours)
