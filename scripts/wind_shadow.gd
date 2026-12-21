extends RefCounted
## Stationary terrain shelter, marched downwind once per map/bearing change.
## Recovery lengths scale with effective obstacle height. CPU and GPU sample
## the same field, so wind shadows are visible before the sailor enters them.

const Bathymetry = preload("res://scripts/bathymetry.gd")
const Terrain = preload("res://scripts/broadwater_terrain.gd")
const CRAB_ISLAND := Rect2(-2110, -6070, 620, 1130)
const STRADBROKE := Rect2(-1300, -8700, 1450, 6500)
const BAYVIEW := Rect2(-2580, -3360, 300, 300)
const TOWERS := [
	Vector3(-2400, 105, -3145), Vector3(-2510, 82, -3200),
	Vector3(-2420, 62, -3285), Vector3(-2375, 57, -3245)
]

var texture: ImageTexture
var field := PackedFloat32Array()
var center := Vector2.ZERO
var flow := Vector2.DOWN
var across := Vector2.RIGHT
var extent := 800.0
var grid_size := 257
var grid_step := 6.25
var location := -1


func configure(index: int, downwind: Vector2) -> void:
	if texture != null and location == index and flow.is_equal_approx(downwind):
		return
	location = index
	flow = downwind
	across = Vector2(flow.y, -flow.x)
	if index > 0:
		Terrain.set_location(index)
		center = Terrain.origin + Terrain.size * 0.5
		extent = Terrain.size.length() * 0.5 + 1500.0
		grid_size = 513
	else:
		center = Vector2.ZERO
		extent = 800.0
		grid_size = 257
	grid_step = extent * 2.0 / (grid_size - 1)
	_bake()


func _obstacle_height(at: Vector2) -> float:
	var ground := -Bathymetry.seabed_depth(at) if location == 0 else Terrain.elevation(at)
	if location == 2 and CRAB_ISLAND.has_point(at) and ground >= -0.28:
		return maxf(0.0, ground) + 5.0
	if ground < 0.35:
		return 0.0
	var canopy := 3.5 if location == 0 else 5.0
	if location == 2 and STRADBROKE.has_point(at):
		canopy = 7.0 if ground > 1.8 else 2.0
	var height := ground + canopy * smoothstep(0.35, 1.8, ground)
	if location == 2 and BAYVIEW.has_point(at):
		for tower in TOWERS:
			if at.distance_squared_to(Vector2(tower.x, tower.z)) < 42.0 * 42.0:
				height = maxf(height, tower.y)
	return height


func _bake() -> void:
	field.resize(grid_size * grid_size)
	var previous := PackedFloat32Array()
	var recovery := PackedFloat32Array()
	previous.resize(grid_size)
	recovery.resize(grid_size)
	var next := previous.duplicate()
	var next_recovery := recovery.duplicate()
	for y in range(grid_size):
		var row := center + flow * (y * grid_step - extent)
		for x in range(grid_size):
			var value := 0.0
			var length := grid_step
			# Lateral wake spreading lets wind gradually mix back around
			# the sides of a peninsula or island.
			for offset in [-1, 0, 1]:
				var neighbour := clampi(x + offset, 0, grid_size - 1)
				var incoming := previous[neighbour] * exp(-grid_step / maxf(recovery[neighbour], grid_step))
				incoming *= 0.80 if offset != 0 else 1.0
				if incoming > value:
					value = incoming
					length = recovery[neighbour]
			var at := row + across * (x * grid_step - extent)
			var height := _obstacle_height(at)
			var shelter := 0.82 * smoothstep(0.5, 8.0, height)
			if shelter > value:
				value = shelter
				length = maxf(grid_step, height * 6.0)
			next[x] = value
			next_recovery[x] = length
			field[y * grid_size + x] = value
		var swap := previous
		previous = next
		next = swap
		swap = recovery
		recovery = next_recovery
		next_recovery = swap
	texture = ImageTexture.create_from_image(Image.create_from_data(grid_size, grid_size, false, Image.FORMAT_RF, field.to_byte_array()))


func sample(at: Vector2) -> float:
	if texture == null:
		return 0.0
	var offset := at - center
	var grid := (Vector2(offset.dot(across), offset.dot(flow)) + Vector2.ONE * extent) / grid_step
	if grid.x < 0.0 or grid.y < 0.0 or grid.x >= grid_size - 1 or grid.y >= grid_size - 1:
		return 0.0
	var x := floori(grid.x)
	var y := floori(grid.y)
	var blend := grid - Vector2(x, y)
	var i := y * grid_size + x
	return lerpf(lerpf(field[i], field[i + 1], blend.x), lerpf(field[i + grid_size], field[i + grid_size + 1], blend.x), blend.y)


func apply_material(material: ShaderMaterial, enabled: bool, strength: float) -> void:
	material.set_shader_parameter("wind_shadows_enabled", enabled)
	material.set_shader_parameter("wind_shadow_strength", strength)
	if not enabled:
		return
	material.set_shader_parameter("wind_shadow_field", texture)
	material.set_shader_parameter("wind_shadow_center", center)
	material.set_shader_parameter("wind_shadow_flow", flow)
	material.set_shader_parameter("wind_shadow_across", across)
	material.set_shader_parameter("wind_shadow_extent", extent)
	material.set_shader_parameter("wind_shadow_grid_step", grid_step)
	material.set_shader_parameter("wind_shadow_grid_size", float(grid_size))
