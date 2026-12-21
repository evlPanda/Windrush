extends RefCounted
## Directional coastal swell and wind chop shared by rendering and gameplay.

const Sailing = preload("res://scripts/sailing.gd")
const SwellSettings = preload("res://scripts/swell_settings.gd")
const Bathymetry = preload("res://scripts/bathymetry.gd")
const BarrelField = preload("res://scripts/barrel_field.gd")
const BreakEnergyField = preload("res://scripts/break_energy_field.gd")
const WHITEWATER_PATTERN = preload("res://assets/textures/whitewater.png")
const SEA_LEVEL := -0.08
const WindSettings = preload("res://scripts/wind_settings.gd")
const SWELL_FLOW := Vector2.UP
const SWELL_COUNT := 6
const WAVE_COUNT := 10

# Direction offset (degrees), wavelength (m), amplitude (m), phase, crest shape.
# Neighbouring long wavelengths interfere to create moving sets. Shorter
# components add irregular wind chop without an artificial repeating pattern.
const WAVE_SPECS := [
	[0.0, 20.0, 0.46, 0.0, 0.19],
	[-1.5, 24.0, 0.27, 1.2, 0.12],
	[1.0, 17.0, 0.22, 2.4, 0.15],
	[-2.5, 31.0, 0.18, 4.1, 0.10],
	[2.5, 13.0, 0.14, 5.1, 0.16],
	[0.5, 22.5, 0.17, 0.7, 0.12],
	[-2.0, 8.5, 0.075, 1.5, 0.08],
	[2.0, 6.7, 0.050, 3.5, 0.08],
	[-3.0, 5.1, 0.035, 5.2, 0.06],
	[3.5, 3.9, 0.020, 0.4, 0.05],
]

# Each vector contains direction X/Z, wave number, and angular frequency.
# Each shape contains amplitude, phase offset, crest sharpness and swell flag.
static var wind_flow := -WindSettings.direction_for_bearing(WindSettings.DEFAULT_BEARING)
static var seabed := Bathymetry.new()
static var barrel_field := BarrelField.new()
static var break_energy := BreakEnergyField.new()
static var break_energy_loss := 0.90
static var barrel_amount := 1.0
static var sea_level := SEA_LEVEL
static var swell_reference_height := 0.92
static var shore_breakers := 1.0
static var revision := 0
static var wave_vectors := PackedVector4Array()
static var wave_shapes := PackedVector4Array()
static var nominal_swell_velocity := Vector2.ZERO
static var whitecap_activity := 0.0
static var surface_roughness := 1.0
# Positive: wind travels with swell. Negative: wind opposes swell.
static var swell_wind_bias := 0.0
static var swell_profile_extras := Vector2.ZERO
static var tidal_velocity := Vector2.ZERO
static var tidal_displacement := Vector2.ZERO
static var tidal_time := 0.0


static func _static_init() -> void:
	rebuild(SwellSettings.default_values())


static func rebuild(settings: Dictionary, wind_from: Vector2 = Vector2.ZERO, wind_speed: float = Sailing.WIND_SPEED) -> void:
	if not wind_from.is_zero_approx():
		wind_flow = -wind_from.normalized()
	barrel_field.clear()
	break_energy.clear()
	break_energy_loss = float(settings.get("break_energy_loss", 90.0)) / 100.0
	barrel_amount = float(settings.get("plunging_breakers", 1.0))
	wave_vectors.clear()
	wave_shapes.clear()
	nominal_swell_velocity = Vector2.ZERO
	whitecap_activity = wind_whitecap_activity(wind_speed * Sailing.KNOTS_PER_MPS, settings.chop_height, settings.whitecap_density)
	surface_roughness = sqrt(maxf(settings.chop_height, 0.0) / 0.15) * settings.surface_roughness
	var swell_weight := 0.0
	var swell_flow := Vector2.LEFT if seabed.location_index == 1 else SWELL_FLOW
	var primary_direction := swell_flow.rotated(deg_to_rad(float(settings.swell_direction)))
	var phase_speed := sqrt(Sailing.GRAVITY * float(settings.swell_length) / TAU)
	# Scale the along-swell wind component by the swell's phase speed.
	# Following wind pitches the crest forward; opposing wind holds it up.
	swell_wind_bias = clampf(wind_flow.dot(primary_direction) * wind_speed / maxf(phase_speed, 0.1) * 0.65, -1.0, 1.0)
	var crest_control: float = settings.crest_sharpness
	swell_profile_extras = Vector2(0.045 - 0.025 * swell_wind_bias, -0.045 * swell_wind_bias) * crest_control
	for i in range(WAVE_COUNT):
		var spec: Array = WAVE_SPECS[i]
		var long_wave := i < SWELL_COUNT
		var spread: float = settings.swell_spread / 2.5 if long_wave else settings.chop_spread / 3.5
		var direction_offset: float = settings.swell_direction if long_wave else 0.0
		var base_direction := swell_flow if long_wave else wind_flow
		var direction := base_direction.rotated(deg_to_rad(float(spec[0]) * spread + direction_offset))
		var length_scale: float = settings.swell_length / 20.0 if long_wave else settings.chop_length / 8.5
		var wave_number := TAU / (float(spec[1]) * length_scale)
		# Deep-water gravity-wave dispersion: longer waves travel faster.
		var frequency := sqrt(Sailing.GRAVITY * wave_number)
		var height_scale: float = settings.swell_height / 0.92 if long_wave else settings.chop_height / 0.15
		var amplitude := float(spec[2]) * height_scale
		if long_wave and i > 0:
			amplitude *= float(settings.swell_sets)
		var sharpen := 0.025 - 0.035 * swell_wind_bias if long_wave else 0.0
		var sharpness := clampf((float(spec[4]) + sharpen) * crest_control, 0.0, 0.24)
		wave_vectors.append(Vector4(direction.x, direction.y, wave_number, frequency))
		wave_shapes.append(Vector4(amplitude, spec[3], sharpness, 1.0 if long_wave else 0.0))
		if long_wave:
			var weight := amplitude * amplitude
			nominal_swell_velocity += direction * frequency / wave_number * weight
			swell_weight += weight
	if swell_weight > 0.0001:
		nominal_swell_velocity /= swell_weight
	else:
		var primary := wave_vectors[0]
		nominal_swell_velocity = Vector2(primary.x, primary.y) * primary.w / primary.z


	sea_level = SEA_LEVEL + float(settings.get("tide", 0.0))
	swell_reference_height = float(settings.swell_height)
	shore_breakers = float(settings.shore_breakers)
	var primary := wave_vectors[0]
	seabed.rebuild(Vector2(primary.x, primary.y), settings.swell_length, sea_level - SEA_LEVEL)
	revision += 1


static func tidal_offset(time: float) -> Vector2:
	return tidal_displacement + tidal_velocity * (time - tidal_time)


static func set_tidal_flow(current: Vector2, time: float) -> void:
	tidal_displacement = tidal_offset(time)
	tidal_time = time
	tidal_velocity = current


static func reset_tidal_flow(time: float) -> void:
	tidal_displacement = Vector2.ZERO
	tidal_time = time
	tidal_velocity = Vector2.ZERO


static func configure_surface_material(material: ShaderMaterial) -> void:
	material.set_shader_parameter("tidal_displacement", tidal_displacement)
	material.set_shader_parameter("tidal_velocity", tidal_velocity)
	material.set_shader_parameter("whitewater_pattern", WHITEWATER_PATTERN)
	material.set_shader_parameter("swell_wind_bias", swell_wind_bias)
	material.set_shader_parameter("swell_profile_extras", swell_profile_extras)
	material.set_shader_parameter("coastal_field", seabed.texture)
	material.set_shader_parameter("coastal_flow", seabed.flow)
	material.set_shader_parameter("coastal_across", seabed.across)
	material.set_shader_parameter("coastal_grid_size", float(seabed.grid_size))
	material.set_shader_parameter("coastal_grid_step", seabed.grid_step)
	material.set_shader_parameter("coastal_extent", seabed.extent)
	material.set_shader_parameter("coastal_center", seabed.center)
	material.set_shader_parameter("real_coast", seabed.real_coast)
	if seabed.real_coast:
		var terrain = Bathymetry.Broadwater
		material.set_shader_parameter("terrain_field", terrain.texture)
		material.set_shader_parameter("terrain_origin", terrain.origin)
		material.set_shader_parameter("terrain_step", terrain.STEP)
		material.set_shader_parameter("terrain_grid_size", Vector2(terrain.GRID_WIDTH, terrain.grid_height))
	material.set_shader_parameter("swell_reference_height", swell_reference_height)
	material.set_shader_parameter("tide", sea_level - SEA_LEVEL)
	material.set_shader_parameter("wave_vectors", wave_vectors)
	material.set_shader_parameter("wave_shapes", wave_shapes)
	barrel_field.apply(material)
	break_energy.apply(material)


static func depth(at: Vector2) -> float:
	return maxf(0.0, seabed.sample(at).z)


static func swell_gain(coast: Vector4) -> float:
	return coast.y * minf(1.0, coast.w * 0.95 / maxf(swell_reference_height, 0.05))


static func component_phase(at: Vector2, time: float, index: int) -> float:
	return _phase(at, time, index, seabed.sample(at).x)


static func _phase(at: Vector2, time: float, index: int, phase_delay: float) -> float:
	var wave := wave_vectors[index]
	return ((at - tidal_offset(time)).dot(Vector2(wave.x, wave.y)) + (phase_delay if index < SWELL_COUNT else 0.0)) * wave.z - time * wave.w + wave_shapes[index].y


static func wave_profile(wave_phase: float, crest_sharpness: float, extras: Vector2 = Vector2.ZERO) -> float:
	# Bound harmonics narrow the crest and change the relative steepness
	# of the front and back faces without changing the travelling phase.
	var sine := sin(wave_phase)
	var cosine := cos(wave_phase)
	return sine + crest_sharpness * (2.0 * sine * sine - 1.0) + extras.x * (4.0 * sine * sine * sine - 3.0 * sine) + extras.y * 2.0 * sine * cosine


static func wave_profile_slope(wave_phase: float, sharpness: float, extras: Vector2) -> float:
	var sine := sin(wave_phase)
	var cosine := cos(wave_phase)
	return cosine * (1.0 + 4.0 * sharpness * sine + extras.x * (12.0 * sine * sine - 3.0)) + 2.0 * extras.y * (cosine * cosine - sine * sine)


static func depth_break_factor(ratio: float, upper: float = 0.9) -> float:
	var shift := -0.09 * swell_wind_bias
	return smoothstep(0.55 + shift, upper + shift, ratio)


static func tidal_wave_gain(wave: Vector4) -> float:
	# A bounded arcade approximation of the wave-action response: waves
	# become higher against the current and lower with a following current.
	var opposing_ratio := Vector2(wave.x, wave.y).dot(tidal_velocity) * wave.z / wave.w
	return clampf(1.0 - 0.35 * opposing_ratio, 0.85, 1.30)


static func _unbroken_swell(at: Vector2, time: float, coast: Vector4) -> float:
	var result := 0.0
	for i in range(SWELL_COUNT):
		var shape := wave_shapes[i]
		result += shape.x * tidal_wave_gain(wave_vectors[i]) * wave_profile(_phase(at, time, i, coast.x), shape.z, swell_profile_extras)
	return result * swell_gain(coast)


static func _raw_swell(at: Vector2, time: float, coast: Vector4) -> float:
	var raw := _unbroken_swell(at, time, coast)
	return raw * break_energy.amplitude(at, time) if break_energy.active else raw


static func raw_swell_height(at: Vector2, time: float) -> float:
	return _raw_swell(at, time, seabed.sample(at))


static func limit_swell(elevation: float, local_depth: float) -> float:
	# The depth limit applies to the actual combined wave, including large
	# sets. Smooth saturation retains a curved crest and a wet trough.
	var h := maxf(local_depth, 0.0)
	var knee := h * (0.44 - 0.035 * swell_wind_bias if elevation >= 0.0 else 0.38)
	var span := h * (0.68 if elevation >= 0.0 else 0.58) - knee
	var excess := maxf(absf(elevation) - knee, 0.0)
	if excess <= 0.0:
		return elevation
	return signf(elevation) * (knee + span * excess / maxf(span + excess, 0.001))


static func base_height(at: Vector2, time: float) -> float:
	var coast := seabed.sample(at)
	var chop := 0.0
	for i in range(SWELL_COUNT, WAVE_COUNT):
		var shape := wave_shapes[i]
		chop += shape.x * tidal_wave_gain(wave_vectors[i]) * wave_profile(_phase(at, time, i, coast.x), shape.z)
	return sea_level + limit_swell(_raw_swell(at, time, coast), coast.z) + chop * smoothstep(0.0, 0.6, coast.z)


static func height(at: Vector2, time: float) -> float:
	return base_height(at, time) - barrel_drawdown(at, time)


static func barrel_drawdown(at: Vector2, time: float) -> float:
	var drawdown := barrel_field.sample(at, time)
	if drawdown <= 0.0:
		return 0.0
	var coast := seabed.sample(at)
	var swell := limit_swell(_raw_swell(at, time, coast), coast.z)
	return minf(drawdown, maxf(0.0, swell + maxf(0.0, coast.z) * 0.58))


static func swell_height(at: Vector2, time: float) -> float:
	var coast := seabed.sample(at)
	var swell := limit_swell(_raw_swell(at, time, coast), coast.z)
	return swell - minf(barrel_field.sample(at, time), maxf(0.0, swell + maxf(0.0, coast.z) * 0.58))


static func breaking_strength(at: Vector2, time: float, coast_amount: float, offshore_amount: float, velocity: Vector2 = Vector2.ZERO, raw_crest: float = INF) -> float:
	var coast := seabed.sample(at)
	var h := maxf(coast.z, 0.0)
	var crest := raw_crest if is_finite(raw_crest) else _raw_swell(at, time, coast)
	if h < 0.25 or crest < 0.16:
		return 0.0
	if velocity.is_zero_approx():
		velocity = local_swell_velocity(at)
	var wavelength := local_swell_wavelength(at)
	var ahead := raw_swell_height(at + velocity.normalized() * wavelength * 0.36, time)
	var wave_height := maxf(2.0 * crest, crest - ahead)
	var depth_break := depth_break_factor(wave_height / h) * coast_amount
	var steep_break := smoothstep(0.10, 0.16, wave_height / maxf(wavelength, 0.1)) * offshore_amount
	return clampf(maxf(depth_break, steep_break) * smoothstep(0.16, 0.45, crest), 0.0, 1.0)


static func local_swell_velocity(at: Vector2) -> Vector2:
	var wave := wave_vectors[0]
	var wave_gradient := Vector2(wave.x, wave.y) + _phase_gradient(at)
	return wave_gradient * (wave.w / wave.z + Vector2(wave.x, wave.y).dot(tidal_velocity)) / maxf(wave_gradient.length_squared(), 0.1)


static func local_swell_wavelength(at: Vector2) -> float:
	var wave := wave_vectors[0]
	var wave_gradient := Vector2(wave.x, wave.y) + _phase_gradient(at)
	return TAU / (wave.z * maxf(0.1, wave_gradient.length()))


static func _phase_gradient(at: Vector2) -> Vector2:
	const SPAN := 0.1
	return Vector2(
		seabed.phase_delay(at + Vector2(SPAN, 0)) - seabed.phase_delay(at - Vector2(SPAN, 0)),
		seabed.phase_delay(at + Vector2(0, SPAN)) - seabed.phase_delay(at - Vector2(0, SPAN))
	) / (2.0 * SPAN)


static func swell_sample(at: Vector2, time: float) -> Dictionary:
	const SPAN := 0.01
	# Differentiate the actual shared surface, including shoaling and refraction.
	var gradient := Vector2(
		swell_height(at + Vector2(SPAN, 0), time) - swell_height(at - Vector2(SPAN, 0), time),
		swell_height(at + Vector2(0, SPAN), time) - swell_height(at - Vector2(0, SPAN), time)
	) / (2.0 * SPAN)
	var coast := seabed.sample(at)
	var delay_gradient := _phase_gradient(at)
	var velocity := Vector2.ZERO
	var weight_sum := 0.0
	for i in range(SWELL_COUNT):
		var wave := wave_vectors[i]
		var shape := wave_shapes[i]
		var phase := _phase(at, time, i, coast.x)
		var direction := Vector2(wave.x, wave.y) + delay_gradient
		var slope := shape.x * tidal_wave_gain(wave) * wave.z * wave_profile_slope(phase, shape.z, swell_profile_extras)
		var weight := maxf(-slope, 0.0)
		velocity += direction * (wave.w / wave.z + Vector2(wave.x, wave.y).dot(tidal_velocity)) / maxf(direction.length_squared(), 0.1) * weight
		weight_sum += weight
	if weight_sum > 0.0001:
		velocity /= weight_sum
	else:
		velocity = local_swell_velocity(at)
	return {"gradient": gradient, "velocity": velocity}


static func tilt(at: Vector2, direction: Vector2, half_span: float, time: float) -> float:
	var high := height(at + direction * half_span, time)
	var low := height(at - direction * half_span, time)
	return atan2(high - low, 2.0 * half_span)


static func spilling_strength(at: Vector2, time: float) -> float:
	# A visual onset proxy: local crest height, curvature and the steepness
	# of the advancing face. Broad gentle swells and small chop stay unbroken.
	var flow := local_swell_velocity(at).normalized()
	var wavelength := TAU / wave_vectors[0].z
	var span := wavelength * 0.045
	var crest := swell_height(at, time)
	if crest < 0.65:
		return 0.0
	var ahead := swell_height(at + flow * span, time)
	var behind := swell_height(at - flow * span, time)
	var slope := (ahead - behind) / (2.0 * span)
	var curvature := (2.0 * crest - ahead - behind) / (span * span)
	var face_span := span * 2.45
	var face_slope := (crest - swell_height(at + flow * face_span, time)) / face_span
	var height_factor := smoothstep(0.65, 1.45, crest)
	var steep_factor := smoothstep(0.085, 0.26, face_slope)
	var curvature_factor := smoothstep(0.05, 0.17, curvature * wavelength / 20.0)
	var crest_factor := 1.0 - smoothstep(0.045, 0.14, absf(slope))
	return height_factor * steep_factor * curvature_factor * crest_factor


static func nearby_crest(at: Vector2, time: float) -> Vector2:
	# One local quadratic estimate keeps the effect near the actual crest.
	var velocity := local_swell_velocity(at)
	var flow := velocity.normalized()
	var span := clampf(local_swell_wavelength(at) * 0.045, 0.22, 1.25)
	var center := _unbroken_swell(at, time, seabed.sample(at))
	var ahead := _unbroken_swell(at + flow * span, time, seabed.sample(at + flow * span))
	var behind := _unbroken_swell(at - flow * span, time, seabed.sample(at - flow * span))
	var curvature := 2.0 * center - ahead - behind
	if curvature <= 0.012:
		return at
	var correction := clampf((ahead - behind) * span / (2.0 * curvature), -span, span)
	return at + flow * correction


static func wind_whitecap_activity(wind_knots: float, chop_height: float, density: float) -> float:
	# Beaufort-inspired visual tuning: scattered caps in a gentle breeze,
	# frequent at 11–16 knots and numerous around 17–21 knots.
	var breeze := smoothstep(7.0, 17.0, wind_knots)
	breeze += 0.45 * smoothstep(17.0, 30.0, wind_knots)
	return clampf(breeze * sqrt(maxf(chop_height, 0.0) / 0.15) * maxf(density, 0.0), 0.0, 2.5)
