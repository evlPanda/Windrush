extends RefCounted
## Shared seabed and a baked, directional coastal-wave propagation field.

const Broadwater = preload("res://scripts/broadwater_terrain.gd")

const BAY_ISLANDS := [
	[Vector2(-166.0, -24.0), Vector2(67.0, 119.0), 0.3, 18.0],
	[Vector2(169.0, -26.0), Vector2(65.0, 123.0), 1.9, 15.0],
	[Vector2(0.0, -165.0), Vector2(166.0, 58.0), 2.7, 21.0],
]
# Distinct, reachable offshore islands. Keep an open sailing lane directly
# south of the bay and use narrower shelves than the inshore learning reef.
const OFFSHORE_ISLANDS := [
	[Vector2(-490.0, 270.0), Vector2(51.0, 75.0), 4.2, 12.0],
	[Vector2(505.0, 230.0), Vector2(46.0, 36.0), 0.8, 9.0],
	[Vector2(245.0, 540.0), Vector2(68.0, 48.0), 5.1, 16.0],
]
const ISLANDS := BAY_ISLANDS + OFFSHORE_ISLANDS
const REEF_CENTER := Vector2(0.0, -8.0)
const REEF_AXIS := Vector2(0.8, -0.6)
const REEF_NORMAL := Vector2(0.6, 0.8)
const REEF_SEAWARD_WIDTH := 32.0
const REEF_LAGOON_WIDTH := 18.0
const OCEAN_DEPTH := 12.0
const SHELF_GRADIENT := 0.035
const OFFSHORE_SHELF_GRADIENT := 0.12
const LAND_GRADIENT := 0.12
const GRID_SIZE := 481
const GRID_STEP := 3.0
const EXTENT := 720.0

var real_coast := false
var location_index := 0
var center := Vector2.ZERO
var grid_size := GRID_SIZE
var grid_step := GRID_STEP
var extent := EXTENT
var flow := Vector2.UP
var across := Vector2.RIGHT
var field := PackedFloat32Array()
var texture: ImageTexture
var tide := 0.0
var bake_key := Vector4.ZERO


static func island_shape(angle: float, phase: float) -> float:
	return 1.0 + sin(angle * 3.0 + phase) * 0.055 + sin(angle * 7.0 - phase) * 0.026


static func seabed_depth(at: Vector2) -> float:
	var nearest_shore := INF
	for island in BAY_ISLANDS:
		var center: Vector2 = island[0]
		var radius: Vector2 = island[1]
		var radial := (at - center) / radius
		var angle := radial.angle()
		var edge := island_shape(angle, island[2]) * 0.985
		var distance := (radial.length() - edge) * (Vector2(cos(angle), sin(angle)) * radius).length()
		nearest_shore = minf(nearest_shore, distance)
	if nearest_shore < 0.0:
		return nearest_shore * LAND_GRADIENT
	# A broad 1:29 coastal shelf replaces the steep beach drop. Water a
	# hundred metres from land is only around 3.5 m deep.
	var depth := minf(OCEAN_DEPTH, nearest_shore * SHELF_GRADIENT)
	# A modest channel on the east side of the ridge gives a clear exit.
	# Its tapered relief vanishes near all three beaches.
	var channel := exp(-pow((at.x - 48.0) / 19.0, 2.0))
	channel *= smoothstep(18.0, 55.0, nearest_shore)
	channel *= 1.0 - smoothstep(70.0, 120.0, absf(at.y))
	depth = minf(OCEAN_DEPTH, depth + channel * 1.6)
	# The reef is a low ridge rising out of the shelf rather than an
	# isolated shallow mound surrounded by much deeper water.
	var relative := at - REEF_CENTER
	var along := relative.dot(REEF_AXIS)
	var cross := relative.dot(REEF_NORMAL)
	var shoulder := 1.0 - smoothstep(29.0, 58.0, absf(along))
	var width := REEF_SEAWARD_WIDTH if cross >= 0.0 else REEF_LAGOON_WIDTH
	var bank := shoulder * (1.0 - smoothstep(3.0, width, absf(cross)))
	var crest_depth := lerpf(0.9, 1.8, smoothstep(-40.0, 40.0, along))
	depth = lerpf(depth, minf(depth, crest_depth), bank)
	for island in OFFSHORE_ISLANDS:
		var center: Vector2 = island[0]
		var radius: Vector2 = island[1]
		var offset := at - center
		# Beyond the island shelf the water is already full ocean depth.
		if offset.length_squared() > pow(maxf(radius.x, radius.y) * 1.12 + OCEAN_DEPTH / OFFSHORE_SHELF_GRADIENT, 2.0):
			continue
		var radial := offset / radius
		var angle := radial.angle()
		var edge := island_shape(angle, island[2]) * 0.985
		var distance := (radial.length() - edge) * (Vector2(cos(angle), sin(angle)) * radius).length()
		if distance < 0.0:
			return distance * LAND_GRADIENT
		depth = minf(depth, distance * OFFSHORE_SHELF_GRADIENT)
	return depth


func set_location(index: int) -> void:
	if location_index == index:
		return
	location_index = index
	real_coast = index > 0
	grid_size = 257 if real_coast else GRID_SIZE
	extent = 7200.0 if real_coast else EXTENT
	grid_step = 2.0 * extent / (grid_size - 1)
	if real_coast:
		Broadwater.set_location(index)
	center = Broadwater.origin + Broadwater.size * 0.5 if index == 2 else Vector2.ZERO
	texture = null


func depth_at(at: Vector2) -> float:
	return -Broadwater.elevation(at) if real_coast else seabed_depth(at)


static func dispersion_number(deep_number: float, depth: float) -> float:
	# Solve k*tanh(k*h) = k_deep at fixed angular frequency.
	var k := maxf(deep_number, sqrt(deep_number / depth))
	for i in range(5):
		var t := tanh(k * depth)
		k -= (k * t - deep_number) / (t + k * depth * (1.0 - t * t))
	return k


func rebuild(direction: Vector2, wavelength: float, tidal_height: float) -> void:
	var key := Vector4(direction.x, direction.y, wavelength, tidal_height)
	if texture != null and bake_key == key:
		return
	bake_key = key
	flow = direction
	across = Vector2(-flow.y, flow.x)
	tide = tidal_height
	field.resize(grid_size * grid_size * 4)
	var previous := PackedFloat32Array()
	previous.resize(grid_size)
	var current := previous.duplicate()
	var previous_limit := PackedFloat32Array()
	previous_limit.resize(grid_size)
	previous_limit.fill(OCEAN_DEPTH)
	var current_limit := previous_limit.duplicate()
	var deep_number := TAU / wavelength
	# A directional marching approximation to the eikonal equation. Each
	# row chooses the earliest arriving wavefront from upstream neighbours.
	# This bends phase fronts across the actual seabed without resetting phase.
	for y in range(grid_size):
		for x in range(grid_size):
			var at := center + across * (x * grid_step - extent) + flow * (y * grid_step - extent)
			var depth := depth_at(at) + tide
			var h := maxf(depth, 0.35)
			var k := dispersion_number(deep_number, h)
			var index := (y * grid_size + x) * 4
			var slowness := k / deep_number
			var travel := 0.0
			var limit := OCEAN_DEPTH
			if y > 0:
				limit = previous_limit[x]
				travel = previous[x] + grid_step * slowness
				for side in [-1, 1]:
					var neighbour := clampi(x + side, 0, grid_size - 1)
					var offset := previous[neighbour] - previous[x]
					# Half-cell interpolation allows shallower refraction angles.
					var half := previous[x] + offset * 0.5 + grid_step * slowness * 1.118034
					if half < travel:
						travel = half
						limit = lerpf(previous_limit[x], previous_limit[neighbour], 0.5)
					var diagonal := previous[neighbour] + grid_step * slowness * 1.414214
					if diagonal < travel:
						travel = diagonal
						limit = previous_limit[neighbour]
			current[x] = travel
			var kh := k * h
			var group_factor := 0.5 * (1.0 + 2.0 * kh / sinh(minf(2.0 * kh, 60.0)))
			var shoal := clampf(sqrt(0.5 * k / (deep_number * group_factor)), 0.85, 1.65)
			# Save unbroken shoaling gain; the shared surface applies the
			# amplitude/depth limit using the currently selected swell height.
			var edge := 1.0 - smoothstep(extent - (500.0 if real_coast else 48.0), extent, maxf(absf(x * grid_step - extent), absf(y * grid_step - extent)))
			# Accumulated travel delay is a continuous phase coordinate.
			# Fading its absolute value out at the boundary compresses or
			# reverses wavefronts. The clamped samples beyond the field
			# retain the exit phase while depth and amplitude blend offshore.
			field[index] = travel - y * grid_step
			field[index + 1] = lerpf(1.0, shoal, edge)
			field[index + 2] = lerpf(OCEAN_DEPTH, depth, edge)
			# Breaking dissipates energy along the incoming path. Retain a
			# depth-limited offshore amplitude even after crossing the reef.
			# Phase fronts can bend around a reef more quickly than energy
			# fills its sheltered side. Retain the direct incoming column's
			# breaking loss as well as the refracted path's transmission.
			var transmission := minf(limit, previous_limit[x])
			# The Shearwater southerly produces wind swell over the lagoon;
			# allow the wave field to recover as fetch opens after a sandbank.
			if location_index == 2:
				transmission = minf(OCEAN_DEPTH, transmission + grid_step * 0.012)
			current_limit[x] = minf(transmission, maxf(depth, 0.0) / shoal)
			field[index + 3] = lerpf(OCEAN_DEPTH, current_limit[x], edge)
		var swap := previous
		previous = current
		current = swap
		var limit_swap := previous_limit
		previous_limit = current_limit
		current_limit = limit_swap
	var image := Image.create_from_data(grid_size, grid_size, false, Image.FORMAT_RGBAF, field.to_byte_array())
	texture = ImageTexture.create_from_image(image)


func sample(at: Vector2) -> Vector4:
	var grid := (Vector2((at - center).dot(across), (at - center).dot(flow)) + Vector2(extent, extent)) / grid_step
	grid = grid.clamp(Vector2.ZERO, Vector2.ONE * (grid_size - 1))
	var x := mini(int(grid.x), grid_size - 2)
	var y := mini(int(grid.y), grid_size - 2)
	var f := grid - Vector2(x, y)
	var i := (y * grid_size + x) * 4
	var j := i + grid_size * 4
	var a := Vector4(field[i], field[i + 1], field[i + 2], field[i + 3])
	var b := Vector4(field[i + 4], field[i + 5], field[i + 6], field[i + 7])
	var c := Vector4(field[j], field[j + 1], field[j + 2], field[j + 3])
	var d := Vector4(field[j + 4], field[j + 5], field[j + 6], field[j + 7])
	var result := a.lerp(b, f.x).lerp(c.lerp(d, f.x), f.y)
	if real_coast:
		result.z = depth_at(at) + tide
	return result


func phase_delay(at: Vector2) -> float:
	# The velocity gradient only needs the phase channel, so avoid building
	# four complete RGBA samples for every derivative evaluation.
	var grid := (Vector2((at - center).dot(across), (at - center).dot(flow)) + Vector2(extent, extent)) / grid_step
	grid = grid.clamp(Vector2.ZERO, Vector2.ONE * (grid_size - 1))
	var x := mini(int(grid.x), grid_size - 2)
	var y := mini(int(grid.y), grid_size - 2)
	var f := grid - Vector2(x, y)
	var i := (y * grid_size + x) * 4
	var j := i + grid_size * 4
	return lerpf(lerpf(field[i], field[i + 4], f.x), lerpf(field[j], field[j + 4], f.x), f.y)
