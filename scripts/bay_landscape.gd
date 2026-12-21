extends Node3D

const Geometry = preload("res://scripts/geometry.gd")
const Water = preload("res://scripts/water_surface.gd")
const Bathymetry = preload("res://scripts/bathymetry.gd")
const ISLANDS = Bathymetry.ISLANDS
const Broadwater = preload("res://scripts/broadwater_terrain.gd")
const BroadwaterLandscape = preload("res://scripts/broadwater_landscape.gd")
const OCEAN_TILE_SIZE := 520.0
const OCEAN_DETAIL_TILE_SIZE := 320.0
const OCEAN_DETAIL_SUBDIVISIONS := 203
const OCEAN_OUTER_TILE_SIZE := (OCEAN_TILE_SIZE * 3.0 - OCEAN_DETAIL_TILE_SIZE) / 2.0
# Move by whole cells of the high-detail mesh so nearby waves retain the
# same world-space vertices when the nine ocean tiles are repositioned.
const OCEAN_RECENTER_STEP := OCEAN_DETAIL_TILE_SIZE / (OCEAN_DETAIL_SUBDIVISIONS + 1) * 64.0

var real_coast := false
var location_index := 0
var location_nodes: Array[Node] = []
var horizon := Node3D.new()
var buoy_nodes: Array[Node3D] = []
var ocean_material := ShaderMaterial.new()
var ocean_tiles := Node3D.new()
var barrel_revision := -1
var break_energy_revision := -1
var sun_direction := Vector3.UP
var sun: DirectionalLight3D
var sky_material: ProceduralSkyMaterial
var environment: Environment
var cloud_material: StandardMaterial3D
var water_light := Color.WHITE
var tree_trunk := Geometry.material(Color("987153"))
var leaf_light := Geometry.material(Color("61aa53"))
var leaf_dark := Geometry.material(Color("237c50"))
var sand := Geometry.material(Color("f1d39a"))
var grass_edge := Geometry.material(Color("8ebc67"))
var grass := Geometry.material(Color("499658"))
var rock := Geometry.material(Color("8b9a94"))


func _ready() -> void:
	_build_sky()
	_build_ocean()
	_build_location()


func set_location(index: int) -> void:
	if location_index == index:
		return
	location_index = index
	real_coast = index > 0
	for node in location_nodes:
		remove_child(node)
		node.queue_free()
	location_nodes.clear()
	buoy_nodes.clear()
	horizon.visible = real_coast
	_build_location()


func _build_location() -> void:
	var first := get_child_count()
	if real_coast:
		var terrain := BroadwaterLandscape.new()
		terrain.name = "ShearwaterTerrain" if location_index == 2 else "BroadwaterTerrain"
		add_child(terrain)
		if location_index == 2:
			_build_buoys([Vector2(-1950, -4500), Vector2(-1600, -4900), Vector2(-1450, -5500), Vector2(-1700, -3800), Vector2(-1450, -2900)])
		else:
			_build_buoys([Vector2(-1090, 650), Vector2(-1040, 1000), Vector2(-880, -350), Vector2(-1120, -1100), Vector2(-800, -1900), Vector2(-325, -2150), Vector2(200, -2135), Vector2(800, -2160)])
	else:
		for island in ISLANDS:
			_build_island(island[0], island[1], island[2], island[3])
		_build_buoys()
	for node in get_children().slice(first):
		location_nodes.append(node)


func _build_horizon() -> void:
	# Surround the moving nine-tile ocean with inexpensive distant water.
	# This is only visible with the Broadwater's longer viewing distance.
	var inner := OCEAN_TILE_SIZE * 1.5
	var outer := 4800.0
	var edge := (outer + inner) * 0.5
	for entry in [[Vector2(outer * 2.0, outer - inner), Vector2(0, edge)], [Vector2(outer * 2.0, outer - inner), Vector2(0, -edge)], [Vector2(outer - inner, inner * 2.0), Vector2(edge, 0)], [Vector2(outer - inner, inner * 2.0), Vector2(-edge, 0)]]:
		var mesh := PlaneMesh.new()
		mesh.size = entry[0]
		mesh.subdivide_width = 31
		mesh.subdivide_depth = 31
		var instance := Geometry.add_mesh(horizon, mesh, ocean_material, Vector3(entry[1].x, Water.SEA_LEVEL, entry[1].y))
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.extra_cull_margin = 8.0
	add_child(horizon)
	horizon.hide()


func _build_sky() -> void:
	sky_material = ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("4da8dc")
	sky_material.sky_horizon_color = Color("d6f3ef")
	sky_material.ground_bottom_color = Color("4ea4b8")
	sky_material.ground_horizon_color = Color("d6f3ef")
	sky_material.sun_angle_max = 6.0
	var sky := Sky.new()
	sky.sky_material = sky_material
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("dcebf5")
	environment.ambient_light_energy = 0.72
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -36.0, 0.0)
	sun.light_color = Color("fff2d9")
	sun.light_energy = 1.3
	sun.light_angular_distance = 0.53
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	add_child(sun)
	sun_direction = sun.global_transform.basis.z.normalized()
	cloud_material = Geometry.material(Color("f5f9f3"), true)
	for center in [Vector3(125, 46, -220), Vector3(-230, 54, -130), Vector3(230, 58, 120), Vector3(-85, 56, 260)]:
		for i in range(4):
			var at: Vector3 = center + Vector3(float(i) * 10.0 - 15.0, sin(float(i) * 1.2) * 2.8, 0.0)
			Geometry.ellipsoid(self, at, Vector3(24.0, 8.0, 12.0), cloud_material)


func set_sun(direction: Vector3) -> void:
	sun_direction = direction.normalized()
	var elevation := rad_to_deg(asin(clampf(sun_direction.y, -1.0, 1.0)))
	var daylight := smoothstep(-9.0, 20.0, elevation)
	var twilight := smoothstep(-12.0, -2.0, elevation) * (1.0 - smoothstep(5.0, 25.0, elevation))
	var direct := smoothstep(-0.27, 15.0, elevation)
	var up := Vector3.UP if absf(sun_direction.y) < 0.9999 else Vector3.FORWARD
	sun.look_at(sun.global_position - sun_direction, up)
	sun.light_energy = 1.3 * direct
	sun.visible = elevation > -0.27
	sun.shadow_enabled = elevation > 0.0
	sun.light_color = Color("ffc080").lerp(Color("fff2d9"), smoothstep(0.0, 30.0, elevation))
	sky_material.sky_top_color = Color("09162c").lerp(Color("4da8dc"), daylight)
	sky_material.sky_horizon_color = Color("14263b").lerp(Color("d6f3ef"), daylight).lerp(Color("efaa83"), twilight * 0.85)
	sky_material.ground_bottom_color = Color("071725").lerp(Color("4ea4b8"), daylight)
	sky_material.ground_horizon_color = sky_material.sky_horizon_color
	environment.ambient_light_color = Color("829abf").lerp(Color("dcebf5"), daylight)
	environment.ambient_light_energy = lerpf(0.07, 0.72, daylight)
	var brightness := lerpf(0.09, 1.0, maxf(daylight, direct * 0.8))
	water_light = Color("91b2e0").lerp(Color.WHITE, daylight) * brightness
	water_light.a = 1.0
	cloud_material.albedo_color = Color("f5f9f3") * water_light
	cloud_material.albedo_color.a = 1.0
	ocean_material.set_shader_parameter("sun_direction", sun_direction)
	ocean_material.set_shader_parameter("sun_strength", direct)
	ocean_material.set_shader_parameter("sun_tint", Vector3(sun.light_color.r, sun.light_color.g, sun.light_color.b))
	ocean_material.set_shader_parameter("water_light", Vector3(water_light.r, water_light.g, water_light.b))
	ocean_material.set_shader_parameter("sky_reflection_top", Vector3(0.30, 0.57, 0.78).lerp(Vector3(0.09, 0.15, 0.26), 1.0 - daylight))
	var horizon_color := Color(0.69, 0.89, 0.91).lerp(Color("233a50"), 1.0 - daylight).lerp(Color("efaa83"), twilight * 0.85)
	ocean_material.set_shader_parameter("sky_reflection_horizon", Vector3(horizon_color.r, horizon_color.g, horizon_color.b))


func _build_ocean() -> void:
	ocean_material.shader = preload("res://shaders/ocean.gdshader")
	refresh_water()
	ocean_material.set_shader_parameter("sun_direction", sun_direction)
	ocean_material.set_shader_parameter("ocean_detail_half_width", OCEAN_DETAIL_TILE_SIZE * 0.5)
	ocean_material.set_shader_parameter("ocean_outer_spacing", OCEAN_OUTER_TILE_SIZE / 70.0)
	# Keep the dense central tile around the rider, with coarser outer ocean.
	# All nine tiles share world-space waves and are reused as we sail away.
	ocean_tiles.name = "OceanTiles"
	add_child(ocean_tiles)
	var outer_center := (OCEAN_OUTER_TILE_SIZE + OCEAN_DETAIL_TILE_SIZE) * 0.5
	var centers := [-outer_center, 0.0, outer_center]
	var sizes := [OCEAN_OUTER_TILE_SIZE, OCEAN_DETAIL_TILE_SIZE, OCEAN_OUTER_TILE_SIZE]
	var subdivisions := [69, OCEAN_DETAIL_SUBDIVISIONS, 69]
	for x in range(3):
		for z in range(3):
			var ocean := PlaneMesh.new()
			ocean.size = Vector2(sizes[x], sizes[z])
			ocean.subdivide_width = subdivisions[x]
			ocean.subdivide_depth = subdivisions[z]
			var instance := Geometry.add_mesh(ocean_tiles, ocean, ocean_material, Vector3(centers[x], Water.SEA_LEVEL, centers[z]))
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			instance.extra_cull_margin = 8.0
	_build_horizon()


func refresh_barrels(_time: float) -> void:
	var field := Water.barrel_field
	if barrel_revision != field.revision:
		barrel_revision = field.revision
		field.apply(ocean_material)
	var energy := Water.break_energy
	if break_energy_revision != energy.revision:
		break_energy_revision = energy.revision
		energy.apply(ocean_material)


func follow_ocean(at: Vector2) -> void:
	var center := at.snapped(Vector2.ONE * OCEAN_RECENTER_STEP)
	var target := Vector3(center.x, 0.0, center.y)
	if ocean_tiles.position != target:
		ocean_tiles.position = target
		horizon.position = target
		ocean_material.set_shader_parameter("ocean_grid_center", center)


func refresh_water() -> void:
	Water.configure_surface_material(ocean_material)
	ocean_material.set_shader_parameter("shore_breakers", Water.shore_breakers)
	ocean_material.set_shader_parameter("wind_flow", Water.wind_flow)
	ocean_material.set_shader_parameter("swell_flow", Water.nominal_swell_velocity.normalized())
	ocean_material.set_shader_parameter("ripple_strength", Water.surface_roughness)
	ocean_material.set_shader_parameter("whitecap_activity", Water.whitecap_activity)
	refresh_barrels(0.0)


func _shape(angle: float, phase: float) -> float:
	return Bathymetry.island_shape(angle, phase)


func _ring_point(center: Vector2, radius: Vector2, level: float, height: float, angle: float, phase: float) -> Vector3:
	var edge := _shape(angle, phase) * level
	return Vector3(center.x + cos(angle) * radius.x * edge, height, center.y + sin(angle) * radius.y * edge)


func _seabed_ring_point(center: Vector2, radius: Vector2, level: float, angle: float, phase: float) -> Vector3:
	var point := _ring_point(center, radius, level, 0.0, angle, phase)
	point.y = Water.SEA_LEVEL - Bathymetry.seabed_depth(Vector2(point.x, point.z))
	return point


func _build_island(center: Vector2, radius: Vector2, phase: float, height: float) -> void:
	var first_mesh := get_child_count()
	var rings := [Vector2(1.06, -0.45), Vector2(0.99, 0.08), Vector2(0.84, 0.75), Vector2(0.70, 2.0), Vector2(0.46, height * 0.55), Vector2(0.20, height), Vector2(0.0, height * 0.82)]
	var materials := [sand, sand, grass_edge, grass, grass, grass]
	var count := 48
	# Extend the sand mesh across the shallow tidal shelf so a low tide
	# exposes seabed at its actual elevation.
	var shelf := PackedVector3Array()
	for i in range(count):
		var a := TAU * float(i) / count
		var b := TAU * float(i + 1) / count
		var p := _seabed_ring_point(center, radius, 1.4, a, phase)
		var q := _seabed_ring_point(center, radius, 1.4, b, phase)
		var r := _seabed_ring_point(center, radius, 1.06, b, phase)
		var s := _seabed_ring_point(center, radius, 1.06, a, phase)
		shelf.append_array(PackedVector3Array([p, q, r, p, r, s]))
	Geometry.triangles(self, shelf, sand)
	for band in range(rings.size() - 1):
		var vertices := PackedVector3Array()
		for i in range(count):
			var a := TAU * float(i) / count
			var b := TAU * float(i + 1) / count
			var outside: Vector2 = rings[band]
			var inside: Vector2 = rings[band + 1]
			var p := _ring_point(center, radius, outside.x, outside.y + (sin(a * 6.0 + phase) * 0.18 if band > 2 else 0.0), a, phase)
			var q := _ring_point(center, radius, outside.x, outside.y + (sin(b * 6.0 + phase) * 0.18 if band > 2 else 0.0), b, phase)
			var r := _ring_point(center, radius, inside.x, inside.y + (sin(b * 6.0 + phase) * 0.18 if band >= 2 else 0.0), b, phase)
			var s := _ring_point(center, radius, inside.x, inside.y + (sin(a * 6.0 + phase) * 0.18 if band >= 2 else 0.0), a, phase)
			if band == 0:
				p = _seabed_ring_point(center, radius, outside.x, a, phase)
				q = _seabed_ring_point(center, radius, outside.x, b, phase)
			vertices.append_array(PackedVector3Array([p, q, r, p, r, s]))
		Geometry.triangles(self, vertices, materials[band])
	for i in range(17):
		var angle := float(i) * TAU / 17.0 + phase
		var at := _ring_point(center, radius, 0.77 + sin(angle * 5.0) * 0.045, 1.1, angle, phase)
		_build_palm(at, angle)
	for i in range(12):
		var angle := float(i) * TAU / 12.0 + phase
		var at := _ring_point(center, radius, 0.94, 0.32, angle, phase)
		Geometry.ellipsoid(self, at, Vector3(1.9, 1.25, 1.3), rock)
	_batch_island_meshes(first_mesh)


func _batch_island_meshes(first_mesh: int) -> void:
	# Terrain, palms and rocks stay static. Combine each island's geometry
	# by material so the renderer submits far fewer draw and shadow calls.
	var batches := {}
	var original_meshes := get_children().slice(first_mesh)
	for node in original_meshes:
		var instance := node as MeshInstance3D
		if instance == null:
			continue
		var material := instance.material_override
		if not batches.has(material):
			batches[material] = {"positions": PackedVector3Array(), "normals": PackedVector3Array(), "uvs": PackedVector2Array(), "indices": PackedInt32Array()}
		var batch: Dictionary = batches[material]
		var normal_basis := instance.transform.basis.inverse().transposed()
		for surface_index in range(instance.mesh.get_surface_count()):
			var source := instance.mesh.surface_get_arrays(surface_index)
			var positions: PackedVector3Array = batch.positions
			var normals: PackedVector3Array = batch.normals
			var uvs: PackedVector2Array = batch.uvs
			var indices: PackedInt32Array = batch.indices
			var vertices: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
			var source_normals: PackedVector3Array = source[Mesh.ARRAY_NORMAL]
			var source_uvs: PackedVector2Array = source[Mesh.ARRAY_TEX_UV] if source[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
			var start := positions.size()
			for i in range(vertices.size()):
				positions.append(instance.transform * vertices[i])
				# Nonuniformly scaled palms and rocks need inverse-transpose
				# normal transforms to keep their original lighting.
				normals.append((normal_basis * source_normals[i]).normalized())
				uvs.append(source_uvs[i] if not source_uvs.is_empty() else Vector2.ZERO)
			var source_indices: PackedInt32Array = source[Mesh.ARRAY_INDEX] if source[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			if source_indices.is_empty():
				for i in range(vertices.size()):
					indices.append(start + i)
			else:
				for index in source_indices:
					indices.append(start + index)
			batch.positions = positions
			batch.normals = normals
			batch.uvs = uvs
			batch.indices = indices
	for material in batches:
		var batch: Dictionary = batches[material]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = batch.positions
		arrays[Mesh.ARRAY_NORMAL] = batch.normals
		arrays[Mesh.ARRAY_TEX_UV] = batch.uvs
		arrays[Mesh.ARRAY_INDEX] = batch.indices
		var batch_mesh := ArrayMesh.new()
		batch_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var instance := Geometry.add_mesh(self, batch_mesh, material, Vector3.ZERO)
		instance.name = "IslandSurface"
	for node in original_meshes:
		if node is MeshInstance3D:
			remove_child(node)
			node.queue_free()


func _build_palm(at: Vector3, angle: float) -> void:
	var bend := Vector3(cos(angle), 0, sin(angle))
	var middle := at + bend * 0.35 + Vector3.UP * 2.4
	var top := at + bend * 0.85 + Vector3.UP * (4.7 + sin(angle * 5.0) * 0.6)
	Geometry.segment(self, at, middle, 0.21, tree_trunk)
	Geometry.segment(self, middle, top, 0.15, tree_trunk)
	var leaves := PackedVector3Array()
	for i in range(7):
		var radial := angle + TAU * float(i) / 7.0
		var direction := Vector3(cos(radial), 0, sin(radial))
		var side := Vector3(-direction.z, 0, direction.x)
		var crown := top + direction * 1.25 + Vector3.UP * 0.5
		var tip := top + direction * 2.8 - Vector3.UP * 0.52
		leaves.append_array(PackedVector3Array([top, crown + side * 0.52, tip, top, tip, crown - side * 0.52]))
	Geometry.triangles(self, leaves, leaf_light)
	Geometry.ellipsoid(self, top, Vector3(0.74, 0.52, 0.74), leaf_dark)


func _build_buoys(locations: Array = [Vector2(23, 24), Vector2(74, -36), Vector2(7, -76), Vector2(-58, -34), Vector2(-68, 47), Vector2(42, 74)]) -> void:
	var red := Geometry.material(Color("ed6741"))
	var yellow := Geometry.material(Color("ffd166"))
	var white := Geometry.material(Color("fff5dd"))
	for i in range(locations.size()):
		var at: Vector2 = locations[i]
		if real_coast and Water.depth(at) < 1.0:
			continue
		var buoy := Node3D.new()
		buoy.position = Vector3(at.x, 0, at.y)
		add_child(buoy)
		var color := red if i % 2 == 0 else yellow
		Geometry.ellipsoid(buoy, Vector3(0, 0.26, 0), Vector3(1.65, 1.25, 1.65), color)
		Geometry.cylinder(buoy, Vector3(0, 0.55, 0), 0.65, 0.22, white)
		Geometry.cylinder(buoy, Vector3(0, 1.03, 0), 0.11, 0.8, white)
		Geometry.ellipsoid(buoy, Vector3(0, 1.47, 0), Vector3(0.38, 0.38, 0.38), color)
		buoy_nodes.append(buoy)


func animate(time: float) -> void:
	ocean_material.set_shader_parameter("wave_time", time)
	ocean_material.set_shader_parameter("tidal_displacement", Water.tidal_offset(time))
	ocean_material.set_shader_parameter("tidal_velocity", Water.tidal_velocity)
	for buoy in buoy_nodes:
		var at := Vector2(buoy.position.x, buoy.position.z)
		buoy.position.y = Water.height(at, time) + 0.08
		buoy.rotation.x = -Water.tilt(at, Vector2(0, 1), 0.5, time) * 0.75
		buoy.rotation.z = Water.tilt(at, Vector2(1, 0), 0.5, time) * 0.75


func hits_land(at: Vector2) -> bool:
	return Water.seabed.depth_at(at) + Water.sea_level - Water.SEA_LEVEL < 0.0


func shore_sample(at: Vector2) -> Dictionary:
	if real_coast:
		return Broadwater.shore_sample(at, Water.sea_level - Water.SEA_LEVEL)
	# Use the same irregular shoreline as the island collision boundary.
	# Depth comes from the shared offshore reef and island shelf field.
	var closest := INF
	var shore := Vector2.ZERO
	var seaward := Vector2.ZERO
	for island in ISLANDS:
		var center: Vector2 = island[0]
		var radius: Vector2 = island[1]
		var phase: float = island[2]
		var normalized := (at - center) / radius
		var angle := normalized.angle()
		var edge := _shape(angle, phase) * 0.985
		var point := center + Vector2(cos(angle), sin(angle)) * radius * edge
		var distance := at.distance_to(point)
		if normalized.length() < edge:
			distance = -distance
		if absf(distance) >= absf(closest):
			continue
		closest = distance
		shore = point
		var a := angle - 0.01
		var b := angle + 0.01
		var before := center + Vector2(cos(a), sin(a)) * radius * _shape(a, phase) * 0.985
		var after := center + Vector2(cos(b), sin(b)) * radius * _shape(b, phase) * 0.985
		var tangent := (after - before).normalized()
		seaward = Vector2(tangent.y, -tangent.x)
		if seaward.dot(point - center) < 0.0:
			seaward = -seaward
	return {"point": shore, "seaward": seaward, "distance": closest, "depth": Water.depth(at)}
