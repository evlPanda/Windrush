extends RefCounted
## Coherent wind patches advected downwind. The CPU and water shader sample
## the same repeating raster, so the rider can see the gust before meeting it.

const WindSettings = preload("res://scripts/wind_settings.gd")
const WindShadow = preload("res://scripts/wind_shadow.gd")
const CELLS := 16
const CELL_PIXELS := 24
const SIZE := CELLS * CELL_PIXELS

var enabled := false
var shadows_enabled := false
var shadow_strength := 0.0
var shadow := WindShadow.new()
var mean_from := Vector2.UP
var mean_speed := WindSettings.DEFAULT_SPEED_MPS
var flow := Vector2.DOWN
var across := Vector2.RIGHT
var period := Vector2.ONE
var time_scale := 1.0
var strength := 0.0
var lull_depth := 0.0
var shift := 0.0
var texture: ImageTexture
var pixels := PackedByteArray()
var bake_key := Vector2.ZERO


func configure(settings: WindSettings) -> void:
	enabled = settings.gusts_enabled
	mean_from = settings.direction()
	mean_speed = settings.speed_mps()
	flow = -mean_from
	across = Vector2(flow.y, -flow.x)
	shadows_enabled = settings.wind_shadows_enabled and settings.shadow_strength > 0.0
	shadow_strength = settings.shadow_strength / 100.0
	if shadows_enabled:
		shadow.configure(settings.location_index, flow)
	strength = float(settings.gust_values.strength) / 100.0
	lull_depth = float(settings.gust_values.lull) / 100.0
	shift = deg_to_rad(float(settings.gust_values.shift))
	var spacing: float = settings.gust_values.spacing
	period = Vector2(mean_speed * spacing, maxf(35.0, mean_speed * spacing * 0.74)) * CELLS
	time_scale = 1.0 / (spacing * CELLS)
	var key := Vector2(settings.gust_values.duration, spacing)
	if enabled and (texture == null or not bake_key.is_equal_approx(key)):
		_bake(key.x / key.y)
		bake_key = key


func _bake(duration_ratio: float) -> void:
	var gust := PackedFloat32Array()
	var lull := PackedFloat32Array()
	var turn := PackedFloat32Array()
	gust.resize(SIZE * SIZE)
	lull.resize(gust.size())
	turn.resize(gust.size())
	var random := RandomNumberGenerator.new()
	random.seed = 273171
	# A jittered collection of puffs creates irregular spacing across the
	# wind. Gusts occupy smaller cells than the broader, slower lulls.
	for y in range(CELLS):
		for x in range(CELLS):
			var center := Vector2(x + random.randf_range(0.11, 0.89), y + random.randf_range(0.10, 0.90)) * CELL_PIXELS
			if random.randf() < 0.90:
				var radius := Vector2(CELL_PIXELS * duration_ratio * random.randf_range(0.65, 0.95), CELL_PIXELS * random.randf_range(0.48, 0.90))
				_puff(gust, turn, center, radius, random.randf_range(0.6, 1.0), random.randf_range(-1.0, 1.0))
			if random.randf() < 0.85:
				var lull_center := center + Vector2(CELL_PIXELS * random.randf_range(0.30, 0.75), CELL_PIXELS * random.randf_range(-0.4, 0.4))
				var radius := Vector2(CELL_PIXELS * maxf(0.30, duration_ratio * 1.20), CELL_PIXELS * random.randf_range(0.6, 1.15))
				_puff(lull, PackedFloat32Array(), lull_center, radius, random.randf_range(0.45, 1.0), 0.0)
	pixels.resize(gust.size() * 4)
	for i in range(gust.size()):
		pixels[i * 4] = roundi(gust[i] * 255.0)
		pixels[i * 4 + 1] = roundi(lull[i] * 255.0)
		pixels[i * 4 + 2] = roundi((turn[i] * 0.5 + 0.5) * 255.0)
		pixels[i * 4 + 3] = 255
	texture = ImageTexture.create_from_image(Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, pixels))


func _puff(field: PackedFloat32Array, turn: PackedFloat32Array, center: Vector2, radius: Vector2, intensity: float, direction_shift: float) -> void:
	# The leading (downwind-facing) edge rises quickly and its trailing
	# edge decays more gradually. Smooth falloff prevents frame-wise jolts.
	var min_x := floori(center.x - radius.x * 1.25)
	var max_x := ceili(center.x + radius.x)
	var min_y := floori(center.y - radius.y)
	var max_y := ceili(center.y + radius.y)
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			var relative := Vector2(float(x) + 0.5, float(y) + 0.5) - center
			relative.x /= radius.x * (1.25 if relative.x < 0.0 else 0.78)
			relative.y /= radius.y
			var distance := relative.length()
			if distance >= 1.0:
				continue
			var value := intensity * (1.0 - smoothstep(0.12, 1.0, distance))
			var i := posmod(y, SIZE) * SIZE + posmod(x, SIZE)
			if value > field[i]:
				field[i] = value
				if not turn.is_empty():
					turn[i] = value * direction_shift


func _texel(x: int, y: int) -> Vector3:
	var i := (posmod(y, SIZE) * SIZE + posmod(x, SIZE)) * 4
	return Vector3(pixels[i], pixels[i + 1], pixels[i + 2]) / 255.0


func patch(at: Vector2, time: float) -> Vector3:
	if not enabled or pixels.is_empty():
		return Vector3(0.0, 0.0, 0.5)
	var uv := Vector2(at.dot(flow), at.dot(across)) / period - Vector2(time * time_scale, 0.0)
	var texel := uv * SIZE - Vector2(0.5, 0.5)
	var x := floori(texel.x)
	var y := floori(texel.y)
	var blend := texel - Vector2(x, y)
	return _texel(x, y).lerp(_texel(x + 1, y), blend.x).lerp(_texel(x, y + 1).lerp(_texel(x + 1, y + 1), blend.x), blend.y)


func shelter_at(at: Vector2) -> float:
	return shadow.sample(at) * shadow_strength if shadows_enabled else 0.0


func sample(at: Vector2, time: float) -> Vector2:
	var shelter := shelter_at(at)
	if not enabled:
		return mean_from * mean_speed * (1.0 - shelter)
	var value := patch(at, time)
	var multiplier := 1.0 + strength * value.x - lull_depth * value.y * (1.0 - value.x)
	var angle := clampf((value.z * 255.0 - 128.0) / 127.0, -1.0, 1.0) * shift
	return mean_from.rotated(angle) * mean_speed * multiplier * (1.0 - shelter)


func apply_material(material: ShaderMaterial) -> void:
	material.set_shader_parameter("gusts_enabled", enabled)
	material.set_shader_parameter("gust_mean_knots", mean_speed * WindSettings.KNOTS_PER_MPS)
	shadow.apply_material(material, shadows_enabled, shadow_strength)
	if enabled:
		material.set_shader_parameter("gust_field", texture)
		material.set_shader_parameter("gust_period", period)
		material.set_shader_parameter("gust_time_scale", time_scale)
		material.set_shader_parameter("gust_amounts", Vector2(strength, lull_depth))
