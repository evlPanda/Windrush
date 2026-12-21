extends MeshInstance3D
## Local spilling breakers and their drifting foam. The underlying wave field
## supplies the actual crest position and surface for every patch.

const Water = preload("res://scripts/water_surface.gd")
const Bathymetry = preload("res://scripts/bathymetry.gd")
const CoastalLips = preload("res://scripts/coastal_lips.gd")
const MAX_BREAKERS := 4
const MAX_REMNANTS := 22
const BREAK_DURATION := 1.25
const REMNANT_DURATION := 2.15
const SHORE_BREAK_DURATION := 1.65
const FOAM_MESH_INTERVAL := 1.0 / 30.0

var surface := ArrayMesh.new()
var foam_vertices := PackedVector3Array()
var foam_colours := PackedColorArray()
var foam_indices := PackedInt32Array()
var foam_velocities := PackedVector2Array()
var foam_mesh_time := -INF
var foam_revision := -1
var barrel_revision := -1
var energy_revision := -1
var material := ShaderMaterial.new()
var curl_surface := ArrayMesh.new()
var curl_mesh := MeshInstance3D.new()
var coastal_lips := CoastalLips.new()
var curl_material := ShaderMaterial.new()
var breakers: Array[Dictionary] = []
var remnants: Array[Dictionary] = []
var sprays: Array[CPUParticles3D] = []
var random := RandomNumberGenerator.new()
var scan_timer := 0.0


func _ready() -> void:
	random.randomize()
	mesh = surface
	material.shader = preload("res://shaders/spilling_foam.gdshader")
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 8.0
	curl_mesh.mesh = curl_surface
	if curl_material.shader == null:
		curl_material.shader = preload("res://shaders/ocean.gdshader")
		Water.configure_surface_material(curl_material)
	curl_mesh.material_override = curl_material
	curl_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(curl_mesh)
	_build_sprays()


func _build_sprays() -> void:
	var droplet := SphereMesh.new()
	droplet.radius = 0.045
	droplet.height = 0.09
	droplet.radial_segments = 5
	droplet.rings = 2
	var colour := StandardMaterial3D.new()
	colour.albedo_color = Color("effdfa")
	colour.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	droplet.material = colour
	for i in range(MAX_BREAKERS):
		var spray := CPUParticles3D.new()
		spray.mesh = droplet
		spray.amount = 30
		spray.lifetime = 0.50
		spray.local_coords = false
		spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		spray.direction = Vector3(0, 0.52, 1)
		spray.spread = 27.0
		spray.gravity = Vector3(0, -6.0, 0)
		spray.initial_velocity_min = 0.8
		spray.initial_velocity_max = 2.7
		spray.scale_amount_min = 0.45
		spray.scale_amount_max = 1.30
		spray.emitting = false
		add_child(spray)
		sprays.append(spray)


func set_illumination(illumination: Color) -> void:
	var tint := Vector3(illumination.r, illumination.g, illumination.b)
	material.set_shader_parameter("foam_light", tint)
	var spray_mesh := sprays[0].mesh as PrimitiveMesh
	var spray_material := spray_mesh.material as StandardMaterial3D
	spray_material.albedo_color = Color("effdfa") * illumination


func reset() -> void:
	breakers.clear()
	remnants.clear()
	scan_timer = 0.0
	foam_mesh_time = -INF
	surface.clear_surfaces()
	curl_surface.clear_surfaces()
	coastal_lips.reset()
	Water.break_energy.clear()
	Water.break_energy.apply(material)
	Water.break_energy.apply(curl_material)
	Water.barrel_field.apply(material)
	for spray in sprays:
		spray.emitting = false


func update_breakers(origin: Vector2, forward: Vector2, time: float, delta: float, amount: float, hits_land: Callable, shore_amount: float = 0.0, shore_info: Callable = Callable()) -> void:
	if (amount <= 0.0 and shore_amount <= 0.0) or Water.wave_shapes[0].x <= 0.0:
		if not breakers.is_empty() or not remnants.is_empty() or not coastal_lips.links.is_empty() or coastal_lips.scanning or coastal_lips.scan_ready or not Water.break_energy.patches.is_empty():
			reset()
		return
	_update_crests(time, delta, hits_land, shore_info)
	_update_remnants(delta, hits_land)
	scan_timer += delta
	if scan_timer >= 0.32:
		scan_timer = 0.0
		var shore_spawned := false
		if shore_amount > 0.0 and shore_info.is_valid():
			shore_spawned = _try_shore_breaker(origin, time, shore_amount, shore_info)
		if not shore_spawned and amount > 0.0:
			_try_breaker(origin, forward, time, amount, hits_land)
	_draw_foam(time)
	# Continuous crest geometry is deterministic and independent of the
	# small random spray/foam events. Trace only the nearby wave field.
	var coast_nearby := origin.distance_to(Bathymetry.REEF_CENTER) < 110.0 or Water.depth(origin) < maxf(3.0, Water.swell_reference_height * 2.5)
	if shore_info.is_valid():
		coast_nearby = coast_nearby or float(shore_info.call(origin).distance) < 90.0
	var offshore_curl := amount if Water.swell_reference_height >= 1.2 else 0.0
	var coastal_curl := shore_amount if coast_nearby else 0.0
	curl_material.set_shader_parameter("wave_time", time)
	curl_material.set_shader_parameter("tidal_displacement", Water.tidal_offset(time))
	curl_material.set_shader_parameter("tidal_velocity", Water.tidal_velocity)
	coastal_lips.update(curl_surface, origin, time, coastal_curl, offshore_curl)
	_update_break_energy(origin, time, hits_land)
	if barrel_revision != Water.barrel_field.revision:
		barrel_revision = Water.barrel_field.revision
		Water.barrel_field.apply(material)
	if not coastal_lips.links.is_empty():
		curl_material.set_shader_parameter("crest_mesh_time", coastal_lips.mesh_time)


func _update_break_energy(origin: Vector2, time: float, hits_land: Callable) -> void:
	var field := Water.break_energy
	if Water.break_energy_loss <= 0.0:
		return
	if not field.begin_update(origin, time, Water.local_swell_velocity(origin), Water.local_swell_velocity, hits_land):
		return
	# Once a spilling event is well underway, remove the energy of its
	# travelling crest. Its existing spray/remnants carry the whitewater.
	for event in breakers:
		if float(event.age) / float(event.duration) < 0.62:
			continue
		var at: Vector2 = event.center
		field.record(at, Water.local_swell_velocity(at), Water.local_swell_wavelength(at),
			event.width, Water.break_energy_loss * lerpf(0.72, 1.0, event.strength))
	# Continuous reef crests have many adjacent sections. A late plunging
	# lip or substantial spilling section collapses locally while its
	# unbroken shoulder continues peeling.
	for column in coastal_lips.live_columns:
		if column.strength < 0.58 or (column.plunge > 0.12 and column.stage < 0.85):
			continue
		var at: Vector2 = column.at
		field.record(at, column.velocity, Water.local_swell_wavelength(at),
			5.5, Water.break_energy_loss * lerpf(0.72, 1.0, column.strength))
	field.publish()
	if energy_revision != field.revision:
		energy_revision = field.revision
		field.apply(material)
		field.apply(curl_material)


func _try_breaker(origin: Vector2, forward: Vector2, time: float, amount: float, hits_land: Callable) -> void:
	if breakers.size() >= MAX_BREAKERS:
		return
	var across := Vector2(-forward.y, forward.x)
	for attempt in range(24):
		var at := origin + forward * random.randf_range(5.0, 75.0) + across * random.randf_range(-43.0, 43.0)
		at = Water.nearby_crest(at, time)
		var strength := Water.spilling_strength(at, time)
		if strength < 0.16 or random.randf() > minf(strength * amount, 0.95) or hits_land.call(at):
			continue
		if _too_close(at):
			continue
		var slot := _free_slot()
		if slot < 0:
			return
		breakers.append({
			"center": at, "age": 0.0, "strength": strength,
			"width": random.randf_range(3.8, 8.2) * lerpf(0.85, 1.15, strength),
			"seed": random.randf_range(0.0, TAU), "slot": slot, "foam_timer": 0.0,
			"flow": Water.local_swell_velocity(at).normalized(), "shore": false,
			"duration": BREAK_DURATION, "height": 0.0
		})
		return


func shoreline_break_strength(at: Vector2, time: float, shore: Dictionary) -> float:
	# Depth-limited breaking follows the actual crest across the reef or beach.
	var depth: float = shore.depth
	if shore.distance < 1.6 or depth < 0.35 or depth > 4.5:
		return 0.0
	var flow := Water.local_swell_velocity(at).normalized()
	var depth_ahead := Water.depth(at + flow * 2.0)
	var depth_behind := Water.depth(at - flow * 2.0)
	if depth_ahead > depth_behind + 0.15:
		return 0.0
	var crest := Water.raw_swell_height(at, time)
	if crest < 0.16:
		return 0.0
	var slope: float = absf(Water.swell_sample(at, time).gradient.dot(flow))
	var crest_factor := 1.0 - smoothstep(0.045, 0.20, slope)
	var depth_factor := Water.depth_break_factor(2.0 * crest / maxf(depth, 0.1), 0.95)
	return smoothstep(0.25, 0.85, crest) * depth_factor * crest_factor


func _try_shore_breaker(origin: Vector2, time: float, amount: float, shore_info: Callable) -> bool:
	if breakers.size() >= MAX_BREAKERS:
		return false
	var nearest: Dictionary = shore_info.call(origin)
	var near_reef := not Water.seabed.real_coast and origin.distance_to(Bathymetry.REEF_CENTER) < 90.0
	if (nearest.distance > 80.0 and not near_reef) or nearest.distance < -1.0:
		return false
	var normal: Vector2 = nearest.seaward
	var tangent := Vector2(-normal.y, normal.x)
	for attempt in range(24):
		var at: Vector2
		# The offshore bank gets first choice of crest locations. Search
		# the gradual island shelf for the depth appropriate to the swell.
		if near_reef and (attempt < 20 or nearest.distance > 35.0):
			at = Bathymetry.REEF_CENTER + Bathymetry.REEF_AXIS * random.randf_range(-42.0, 42.0) + Bathymetry.REEF_NORMAL * random.randf_range(0.0, Bathymetry.REEF_SEAWARD_WIDTH * 0.7)
		elif nearest.distance <= 35.0:
			var near_edge: Vector2 = nearest.point + tangent * random.randf_range(-40.0, 40.0) + normal * 4.0
			var edge: Dictionary = shore_info.call(near_edge)
			var break_distance := clampf(Water.swell_reference_height * 1.6 / Bathymetry.SHELF_GRADIENT, 28.0, 85.0)
			at = edge.point + edge.seaward * random.randf_range(10.0, break_distance)
		else:
			break
		at = Water.nearby_crest(at, time)
		var beach: Dictionary = shore_info.call(at)
		var strength := shoreline_break_strength(at, time, beach)
		if strength < 0.14 or random.randf() > minf(strength * amount * 1.8, 0.95) or _too_close(at):
			continue
		var slot := _free_slot()
		if slot < 0:
			return false
		var flow := Water.local_swell_velocity(at).normalized()
		breakers.append({
			"center": at, "age": 0.0, "strength": strength,
			"width": random.randf_range(8.0, 15.0), "seed": random.randf_range(0.0, TAU),
			"slot": slot, "foam_timer": 0.0, "flow": flow, "shore": true,
			"duration": SHORE_BREAK_DURATION,
			"height": clampf(Water.swell_height(at, time) * 1.15, 0.40, 1.65)
		})
		return true
	return false


func _too_close(at: Vector2) -> bool:
	for event in breakers:
		if at.distance_to(event.center) < 9.0:
			return true
	return false


func _free_slot() -> int:
	for slot in range(sprays.size()):
		var occupied := false
		for event in breakers:
			if event.slot == slot:
				occupied = true
				break
		if not occupied:
			return slot
	return -1


func _update_crests(time: float, delta: float, hits_land: Callable, shore_info: Callable) -> void:
	for i in range(breakers.size() - 1, -1, -1):
		var event: Dictionary = breakers[i]
		event.age += delta
		var spray := sprays[event.slot]
		if event.age >= event.duration or hits_land.call(event.center):
			spray.emitting = false
			breakers.remove_at(i)
			continue
		var flow: Vector2 = event.flow
		var local_velocity := Water.local_swell_velocity(event.center)
		var celerity := local_velocity.length()
		event.celerity = celerity
		if event.shore and shore_info.is_valid():
			var shore: Dictionary = shore_info.call(event.center)
			if shore.distance < 1.6:
				spray.emitting = false
				breakers.remove_at(i)
				continue
			var refracted := flow.lerp(local_velocity.normalized(), 0.25).normalized()
			event.flow = refracted
			flow = refracted
		var expected: Vector2 = event.center + flow * celerity * delta
		var crest := Water.nearby_crest(expected, time)
		event.center = expected.lerp(crest, 0.07 if event.shore else 0.20)
		var life: float = event.age / event.duration
		var pulse := smoothstep(0.0, 0.18, life) * (1.0 - smoothstep(0.68, 1.0, life))
		var spray_lift: float = 0.16 + (event.height * pulse * 0.55 if event.shore else 0.0)
		spray.position = Vector3(event.center.x, Water.height(event.center, time) + spray_lift, event.center.y)
		spray.rotation.y = atan2(flow.x, flow.y)
		spray.emission_box_extents = Vector3(event.width * 0.46, 0.08, 0.10)
		spray.emitting = pulse > 0.40
		event.foam_timer += delta
		if event.foam_timer >= 0.28 and pulse > 0.35:
			event.foam_timer = 0.0
			remnants.append({
				"center": event.center + flow * 0.45, "age": 0.0,
				"width": event.width * 0.90, "strength": event.strength,
				"seed": event.seed + event.age, "flow": flow
			})
			if remnants.size() > MAX_REMNANTS:
				remnants.pop_front()


func _update_remnants(delta: float, hits_land: Callable) -> void:
	for i in range(remnants.size() - 1, -1, -1):
		var foam: Dictionary = remnants[i]
		foam.age += delta
		if foam.age >= REMNANT_DURATION or hits_land.call(foam.center):
			remnants.remove_at(i)
		else:
			foam.center += (foam.flow * 1.10 + Water.tidal_velocity) * delta


func _draw_foam(time: float) -> void:
	if foam_revision != Water.revision:
		Water.configure_surface_material(material)
		material.set_shader_parameter("mean_sea_level", Water.SEA_LEVEL)
		foam_revision = Water.revision
		foam_mesh_time = -INF
	material.set_shader_parameter("wave_time", time)
	material.set_shader_parameter("tidal_displacement", Water.tidal_offset(time))
	material.set_shader_parameter("tidal_velocity", Water.tidal_velocity)
	if breakers.is_empty() and remnants.is_empty():
		if surface.get_surface_count() > 0:
			surface.clear_surfaces()
		foam_mesh_time = -INF
		return
	# Geometry changes at 30 Hz. The shader advances and conforms it to the
	# live wave field every rendered frame, including between mesh updates.
	if time >= foam_mesh_time and time - foam_mesh_time < FOAM_MESH_INTERVAL - 0.0001:
		return
	foam_mesh_time = time
	material.set_shader_parameter("mesh_time", time)
	surface.clear_surfaces()
	foam_vertices.clear()
	foam_colours.clear()
	foam_indices.clear()
	foam_velocities.clear()
	for foam in remnants:
		var life: float = foam.age / REMNANT_DURATION
		var opacity := (1.0 - life) * (0.20 + 0.55 * float(foam.strength))
		_patch(foam.center, foam.flow, foam.width * (1.0 + life * 0.15), 0.65 + life * 1.15,
			0.0, opacity, foam.seed, time, 6, 1.10)
	for event in breakers:
		var life: float = event.age / event.duration
		var pulse := smoothstep(0.0, 0.13, life) * (1.0 - smoothstep(0.68, 1.0, life))
		var lift: float = (0.15 + 0.28 * event.strength) * pulse
		var flow_speed: float = event.get("celerity", Water.nominal_swell_velocity.length())
		if event.shore:
			_patch(event.center + event.flow * event.height * 0.6, event.flow, event.width,
				0.8 + life * 1.7, 0.0, pulse * smoothstep(0.36, 0.75, life), event.seed, time, 10, flow_speed)
		else:
			_patch(event.center, event.flow, event.width, 0.65 + life * 1.45,
				lift, pulse, event.seed, time, 10, flow_speed)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = foam_vertices
	arrays[Mesh.ARRAY_COLOR] = foam_colours
	arrays[Mesh.ARRAY_TEX_UV2] = foam_velocities
	arrays[Mesh.ARRAY_INDEX] = foam_indices
	if not foam_indices.is_empty():
		surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

func _patch(center: Vector2, flow: Vector2, width: float, length: float, lift: float, opacity: float, seed: float, time: float, columns: int, flow_speed: float) -> void:
	# Four cross-sections make an elevated lip that spills down the face into
	# a tapering white sheet. Old foam lies directly on the moving water.
	var across := Vector2(-flow.y, flow.x)
	var rows := [-0.16, 0.10, 0.44, 1.0]
	var ridge := [0.0, 1.0, 0.25, 0.0]
	var row_alpha := [0.13, 1.0, 0.72, 0.0]
	var start_index := foam_vertices.size()
	for row in range(rows.size()):
		for column in range(columns + 1):
			var u := -1.0 + 2.0 * float(column) / columns
			var taper := sqrt(maxf(0.0, 1.0 - u * u))
			var ragged := sin(u * 8.0 + seed) * 0.12 + sin(u * 16.0 - seed + time * 5.0) * 0.06
			var at := center + across * u * width * 0.5 + flow * (float(rows[row]) * length * (0.45 + taper * 0.55) + ragged)
			var y := 0.085 + lift * float(ridge[row]) * taper
			foam_vertices.append(Vector3(at.x, y, at.y))
			foam_colours.append(Color(1.0, 1.0, 1.0, opacity * taper * float(row_alpha[row])))
			foam_velocities.append(flow * flow_speed)
	for row in range(rows.size() - 1):
		for column in range(columns):
			var a := start_index + row * (columns + 1) + column
			var b := a + 1
			var c := a + columns + 1
			var d := c + 1
			foam_indices.append_array(PackedInt32Array([a, b, d, a, d, c]))
