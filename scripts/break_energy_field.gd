extends RefCounted
## Track energy lost by individual breaking crest sections, advected with
## the crest rather than leaving a permanent hole in world-space water.

const SIZE := 128
const STEP := 1.5
const EXTENT := SIZE * STEP
const INTERVAL := 0.10
const MAX_PATCHES := 160
const COLLAPSE_TIME := 0.70

var patches: Array[Dictionary] = []
var values := PackedFloat32Array()
var texture: ImageTexture
var origin := Vector2.ZERO
var velocity := Vector2.ZERO
var stamp_time := -INF
var active := false
var revision := 0


func clear() -> void:
	patches.clear()
	stamp_time = -INF
	if active:
		active = false
		revision += 1


func begin_update(center: Vector2, time: float, travel: Vector2, velocity_at: Callable, hits_land: Callable) -> bool:
	if time < stamp_time:
		clear()
	if time - stamp_time < INTERVAL - 0.0001:
		return false
	var delta := time - stamp_time if is_finite(stamp_time) else 0.0
	stamp_time = time
	origin = center.snapped(Vector2.ONE * STEP) - Vector2.ONE * EXTENT * 0.5
	velocity = travel
	for i in range(patches.size() - 1, -1, -1):
		var patch := patches[i]
		patch.at += patch.velocity * delta
		if patch.at.distance_squared_to(center) > 110.0 * 110.0 or hits_land.call(patch.at):
			patches.remove_at(i)
			continue
		patch.velocity = velocity_at.call(patch.at)
	return true


func record(at: Vector2, travel: Vector2, wavelength: float, width: float, loss: float) -> void:
	if loss <= 0.01 or travel.length_squared() < 0.01:
		return
	var flow := travel.normalized()
	var across := Vector2(-flow.y, flow.x)
	var half_length := clampf(wavelength * 0.40, 1.5, 14.0)
	var half_width := maxf(2.8, width * 0.5)
	# Repeated observations of a moving broken crest update its existing
	# patch, without refreshing its collapse clock or affecting the next wave.
	for patch in patches:
		var offset: Vector2 = at - patch.at
		if flow.dot(Vector2(patch.velocity).normalized()) < 0.75:
			continue
		if absf(offset.dot(flow)) > maxf(0.75, half_length * 0.40) or absf(offset.dot(across)) > 2.4:
			continue
		patch.at = Vector2(patch.at).lerp(at, 0.25)
		patch.velocity = travel
		patch.loss = maxf(patch.loss, loss)
		patch.width = maxf(patch.width, half_width)
		return
	if patches.size() >= MAX_PATCHES:
		# Prefer the active surfing area if the local budget fills.
		var center := origin + Vector2.ONE * EXTENT * 0.5
		var farthest := at.distance_squared_to(center)
		var replace := -1
		for i in range(patches.size()):
			var distance := Vector2(patches[i].at).distance_squared_to(center)
			if distance > farthest:
				farthest = distance
				replace = i
		if replace < 0:
			return
		patches.remove_at(replace)
	patches.append({"at": at, "velocity": travel, "length": half_length,
		"width": half_width, "loss": loss, "born": stamp_time})


func publish() -> void:
	if patches.is_empty():
		if active:
			active = false
			revision += 1
		return
	values.resize(SIZE * SIZE)
	values.fill(0.0)
	var previous_active := active
	active = false
	for patch in patches:
		var loss := float(patch.loss) * smoothstep(0.0, COLLAPSE_TIME, stamp_time - float(patch.born))
		if loss > 0.005:
			_stamp(patch, loss)
	if not active and not previous_active:
		return
	revision += 1
	if active:
		var image := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, values.to_byte_array())
		if texture == null:
			texture = ImageTexture.create_from_image(image)
		else:
			texture.update(image)


func _stamp(patch: Dictionary, loss: float) -> void:
	var at: Vector2 = patch.at
	var flow: Vector2 = patch.velocity.normalized()
	var across := Vector2(-flow.y, flow.x)
	var length: float = patch.length
	var width: float = patch.width
	var extent := flow.abs() * length + across.abs() * width
	var lo := ((at - extent - origin) / STEP).floor().clamp(Vector2.ZERO, Vector2.ONE * (SIZE - 1))
	var hi := ((at + extent - origin) / STEP).ceil().clamp(Vector2.ZERO, Vector2.ONE * (SIZE - 1))
	var first := origin + (lo + Vector2(0.5, 0.5)) * STEP - at
	var along_step := flow * STEP / length
	var cross_step := across * STEP / width
	for y in range(int(lo.y), int(hi.y) + 1):
		var along := first.dot(flow) / length + (y - lo.y) * along_step.y
		var cross := first.dot(across) / width + (y - lo.y) * cross_step.y
		for x in range(int(lo.x), int(hi.x) + 1):
			var weight := (1.0 - smoothstep(0.45, 1.0, absf(along))) * (1.0 - smoothstep(0.45, 1.0, absf(cross)))
			if weight > 0.0:
				var i := y * SIZE + x
				values[i] = maxf(values[i], loss * weight)
				active = true
			along += along_step.x
			cross += cross_step.x


func sample(at: Vector2, time: float) -> float:
	if not active:
		return 0.0
	var texel := (at - origin - velocity * clampf(time - stamp_time, 0.0, INTERVAL)) / STEP - Vector2(0.5, 0.5)
	if texel.x < 0.0 or texel.y < 0.0 or texel.x >= SIZE - 1 or texel.y >= SIZE - 1:
		return 0.0
	var x := floori(texel.x)
	var y := floori(texel.y)
	var f := texel - Vector2(x, y)
	var i := y * SIZE + x
	return lerpf(lerpf(values[i], values[i + 1], f.x), lerpf(values[i + SIZE], values[i + SIZE + 1], f.x), f.y)


func amplitude(at: Vector2, time: float) -> float:
	# Wave energy scales approximately with height squared.
	return sqrt(maxf(0.0, 1.0 - sample(at, time)))


func apply(material: ShaderMaterial) -> void:
	material.set_shader_parameter("break_energy_enabled", active)
	if active:
		material.set_shader_parameter("break_energy_field", texture)
		material.set_shader_parameter("break_energy_origin", origin)
		material.set_shader_parameter("break_energy_velocity", velocity)
		material.set_shader_parameter("break_energy_time", stamp_time)
		material.set_shader_parameter("break_energy_extent", EXTENT)
		material.set_shader_parameter("break_energy_resolution", float(SIZE))
