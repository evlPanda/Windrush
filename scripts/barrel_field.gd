extends RefCounted
## Local deformation of the lower face beneath overturning crests.
## Sampled in world space by the board and water shader.

const SIZE := 192
const STEP := 0.80
const EXTENT := SIZE * STEP

var values := PackedFloat32Array()
var texture: ImageTexture
var origin := Vector2.ZERO
var velocity := Vector2.ZERO
var stamp_time := 0.0
var active := false
var revision := 0


func begin(center: Vector2, time: float, travel: Vector2) -> void:
	origin = center.snapped(Vector2.ONE * STEP) - Vector2.ONE * EXTENT * 0.5
	velocity = travel
	stamp_time = time
	values.resize(SIZE * SIZE)
	values.fill(0.0)
	active = false


func stamp(crest: Vector2, flow: Vector2, span: float, depression: float) -> void:
	if depression < 0.015:
		return
	var across := Vector2(-flow.y, flow.x)
	var end := crest + flow * span * 2.1
	var start := crest - flow * span * 0.35
	var margin := Vector2.ONE * 2.9
	var lo := ((start.min(end) - margin - origin) / STEP).floor().clamp(Vector2.ZERO, Vector2.ONE * (SIZE - 1))
	var hi := ((start.max(end) + margin - origin) / STEP).ceil().clamp(Vector2.ZERO, Vector2.ONE * (SIZE - 1))
	var along_step := flow * STEP / span
	var cross_step := across * STEP
	var first := origin + (lo + Vector2(0.5, 0.5)) * STEP - crest
	var first_along := first.dot(flow) / span
	var first_lateral := first.dot(across)
	for y in range(int(lo.y), int(hi.y) + 1):
		var along := first_along + (y - lo.y) * along_step.y - along_step.x
		var cross := first_lateral + (y - lo.y) * cross_step.y - cross_step.x
		for x in range(int(lo.x), int(hi.x) + 1):
			along += along_step.x
			cross += cross_step.x
			if along <= -0.35 or along >= 2.1:
				continue
			var lateral := absf(cross)
			if lateral >= 2.9:
				continue
			# Rapid drawdown on the front face, then a smooth return to the
			# unbroken water. Overlapping columns form one continuous pocket.
			var strength := smoothstep(-0.35, 0.38, along) * (1.0 - smoothstep(1.10, 2.1, along))
			strength *= 1.0 - smoothstep(1.35, 2.9, lateral)
			var index := y * SIZE + x
			values[index] = maxf(values[index], depression * strength)
			active = true


func publish() -> void:
	revision += 1
	if not active:
		return
	var image := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, values.to_byte_array())
	if texture == null:
		texture = ImageTexture.create_from_image(image)
	else:
		texture.update(image)


func clear() -> void:
	if active:
		active = false
		revision += 1


func sample(at: Vector2, time: float) -> float:
	if not active:
		return 0.0
	var texel := (at - origin - velocity * clampf(time - stamp_time, 0.0, 0.08)) / STEP - Vector2(0.5, 0.5)
	if texel.x < 0.0 or texel.y < 0.0 or texel.x >= SIZE - 1 or texel.y >= SIZE - 1:
		return 0.0
	var x := floori(texel.x)
	var y := floori(texel.y)
	var f := texel - Vector2(x, y)
	var i := y * SIZE + x
	return lerpf(lerpf(values[i], values[i + 1], f.x), lerpf(values[i + SIZE], values[i + SIZE + 1], f.x), f.y)


func apply(material: ShaderMaterial) -> void:
	material.set_shader_parameter("barrel_enabled", active)
	if active:
		material.set_shader_parameter("barrel_field", texture)
		material.set_shader_parameter("barrel_origin", origin)
		material.set_shader_parameter("barrel_extent", EXTENT)
		material.set_shader_parameter("barrel_resolution", float(SIZE))
		material.set_shader_parameter("barrel_velocity", velocity)
		material.set_shader_parameter("barrel_time", stamp_time)
