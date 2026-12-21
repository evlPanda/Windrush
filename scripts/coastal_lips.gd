extends RefCounted
## Trace actual breaking crests across adjacent transects and loft the rolling lip.

const Water = preload("res://scripts/water_surface.gd")
const HALF_WIDTH := 32.5
const HALF_LENGTH := 40.0
const LANE_STEP := 2.5
const SCAN_INTERVAL := 0.18
const MESH_INTERVAL := 0.055
const ROWS := 29
const ROOF_FIRST := 6
const OUTER_LAST := 15
const ROOF_LAST := 22
const WALL_LAST := 26
const LIP_DETAIL_STEP := 1.05
const LIP_DETAIL_RADIUS := 28.0
const PEEL_TAPER_LENGTH := 4.0
const LANES_PER_FRAME := 6

var columns: Array[Dictionary] = []
var links: Array[Vector2i] = []
var profiles: Array[PackedVector3Array] = []
# The roof sampler follows the subdivided, actually rendered surface.
var mesh_profiles: Array[PackedVector3Array] = []
var mesh_columns: Array[Dictionary] = []
var mesh_links: Array[Vector2i] = []
var previous_columns := PackedInt32Array()
var next_columns := PackedInt32Array()
var scan_time := -INF
var mesh_time := -INF
var longest_line := 0.0
var live_columns: Array[Dictionary] = []
var longest_barrel := 0.0

# Build the next crest trace over several physics frames, while the previous
# completed trace continues moving with the swell.
var pending_columns: Array[Dictionary] = []
var pending_links: Array[Vector2i] = []
var pending_previous: Array[int] = []
var pending_time := -INF
var pending_longest := 0.0
var pending_lane := 0
var pending_start := Vector2.ZERO
var pending_flow := Vector2.ZERO
var pending_across := Vector2.ZERO
var pending_step := 1.0
var pending_count := 0
var scanning := false
var scan_ready := false


func reset() -> void:
	columns.clear()
	links.clear()
	profiles.clear()
	mesh_profiles.clear()
	mesh_columns.clear()
	mesh_links.clear()
	previous_columns.clear()
	next_columns.clear()
	live_columns.clear()
	longest_barrel = 0.0
	Water.barrel_field.clear()
	scan_time = -INF
	mesh_time = -INF
	longest_line = 0.0
	pending_columns.clear()
	pending_links.clear()
	pending_previous.clear()
	scanning = false
	scan_ready = false
	pending_time = -INF


func update(mesh: ArrayMesh, origin: Vector2, time: float, coast_amount: float, offshore_amount: float) -> void:
	if coast_amount <= 0.0 and offshore_amount <= 0.0:
		if mesh.get_surface_count() > 0:
			mesh.clear_surfaces()
		reset()
		return
	if time < scan_time or time < pending_time:
		reset()
	if not scanning and not scan_ready and time - scan_time >= SCAN_INTERVAL:
		_begin_scan(origin, time)
	if scanning:
		_scan_lanes(coast_amount, offshore_amount)
	if time >= mesh_time and time - mesh_time < MESH_INTERVAL:
		return
	mesh_time = time
	if scan_ready:
		# Publish the new topology only when its corresponding mesh and
		# profiles are rebuilt; readers never see mismatched column indices.
		columns = pending_columns
		links = pending_links
		_build_neighbours()
		longest_line = pending_longest
		scan_time = pending_time
		scan_ready = false
	mesh.clear_surfaces()
	profiles.clear()
	if links.is_empty():
		live_columns.clear()
		mesh_profiles.clear()
		mesh_columns.clear()
		mesh_links.clear()
		longest_barrel = 0.0
		Water.barrel_field.clear()
		return
	_update_columns(origin, time, coast_amount, offshore_amount)
	_build_mesh(mesh, origin, time)


func _build_neighbours() -> void:
	previous_columns.resize(columns.size())
	next_columns.resize(columns.size())
	previous_columns.fill(-1)
	next_columns.fill(-1)
	for link in links:
		previous_columns[link.y] = link.x
		next_columns[link.x] = link.y


func _build_mesh(mesh: ArrayMesh, origin: Vector2, time: float) -> void:
	for column in live_columns:
		profiles.append(_profile(column, time))
	_subdivide_lip(origin)

	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var uvs := PackedVector2Array()
	var velocities := PackedVector2Array()
	var before := PackedInt32Array()
	var after := PackedInt32Array()
	before.resize(mesh_columns.size())
	after.resize(mesh_columns.size())
	before.fill(-1)
	after.fill(-1)
	for link in mesh_links:
		before[link.y] = link.x
		after[link.x] = link.y
	for index in range(mesh_columns.size()):
		var column := mesh_columns[index]
		var profile := mesh_profiles[index]
		var prev := before[index]
		var following := after[index]
		var strength: float = column.strength
		points.append_array(profile)
		for row in range(ROWS):
			var arc := float(row) / (ROWS - 1)
			var opacity := smoothstep(0.01, 0.22, strength) * smoothstep(0.0, 0.11, arc) * (1.0 - smoothstep(0.91, 1.0, arc))
			var across := _longitudinal_tangent(index, row, prev, following)
			var section := profile[mini(row + 1, ROWS - 1)] - profile[maxi(row - 1, 0)]
			var normal := across.cross(section)
			normals.append(normal.normalized() if normal.length_squared() > 0.0000001 else Vector3.UP)
			colours.append(Color(column.plunge, column.stage, strength, opacity))
			uvs.append(Vector2(-1.0, arc))
			velocities.append(column.velocity)
	var indices := PackedInt32Array()
	indices.resize(mesh_links.size() * (ROWS - 1) * 6)
	var cursor := 0
	for link in mesh_links:
		if maxf(mesh_columns[link.x].strength, mesh_columns[link.y].strength) < 0.025:
			continue
		for row in range(ROWS - 1):
			var left := link.x * ROWS + row
			var right := link.y * ROWS + row
			indices[cursor] = left
			indices[cursor + 1] = right
			indices[cursor + 2] = right + 1
			indices[cursor + 3] = left
			indices[cursor + 4] = right + 1
			indices[cursor + 5] = left + 1
			cursor += 6
	if cursor == 0:
		return
	indices.resize(cursor)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = velocities
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


func _longitudinal_tangent(index: int, row: int, prev: int, following: int) -> Vector3:
	var point := mesh_profiles[index][row]
	var along := Vector3.ZERO
	if prev >= 0 and following >= 0:
		along = mesh_profiles[following][row] - mesh_profiles[prev][row]
	elif prev >= 0:
		along = point - mesh_profiles[prev][row]
	elif following >= 0:
		along = mesh_profiles[following][row] - point
	if along.length_squared() < 0.00001:
		var velocity: Vector2 = mesh_columns[index].velocity.normalized()
		return Vector3(-velocity.y, 0.0, velocity.x)
	return along


func _subdivide_lip(origin: Vector2) -> void:
	mesh_profiles = profiles.duplicate()
	mesh_columns = live_columns.duplicate()
	mesh_links.clear()
	for link in links:
		var a := live_columns[link.x]
		var b := live_columns[link.y]
		var pre_index := previous_columns[link.x]
		var post_index := next_columns[link.y]
		var distance: float = a.at.distance_to(b.at)
		var divisions := 1
		var nearby: bool = a.at.distance_squared_to(origin) < LIP_DETAIL_RADIUS * LIP_DETAIL_RADIUS
		var plunge := maxf(a.plunge, b.plunge)
		if nearby and plunge > 0.12:
			var detail := LIP_DETAIL_STEP if plunge > 0.5 else LIP_DETAIL_STEP * 1.6
			divisions = clampi(ceili(distance / detail), 1, 4)
		var last := link.x
		for step in range(1, divisions):
			var weight := float(step) / divisions
			var column := {"at": a.at.lerp(b.at, weight), "velocity": a.velocity.lerp(b.velocity, weight),
				"strength": lerpf(a.strength, b.strength, weight), "plunge": lerpf(a.plunge, b.plunge, weight),
				"stage": lerpf(a.stage, b.stage, weight)}
			var profile := PackedVector3Array()
			profile.resize(ROWS)
			for row in range(ROWS):
				var start := profiles[link.x][row]
				var finish := profiles[link.y][row]
				var pre := profiles[pre_index][row] if pre_index >= 0 else start * 2.0 - finish
				var post := profiles[post_index][row] if post_index >= 0 else finish * 2.0 - start
				# Limit interpolation at sharp bends; the profile should not
				# overshoot its two physical neighbours into an adjacent crest.
				var linear := start.lerp(finish, weight)
				var curved := start.cubic_interpolate(finish, pre, post, weight)
				var displacement := curved - linear
				profile[row] = linear + displacement.limit_length(distance * 0.24)
			var index := mesh_profiles.size()
			mesh_profiles.append(profile)
			mesh_columns.append(column)
			mesh_links.append(Vector2i(last, index))
			last = index
		mesh_links.append(Vector2i(last, link.y))


func _begin_scan(origin: Vector2, time: float) -> void:
	pending_columns = []
	pending_links = []
	pending_previous = []
	pending_longest = 0.0
	pending_time = time
	pending_lane = 0
	scanning = true
	pending_flow = Water.nominal_swell_velocity.normalized()
	pending_across = Vector2(-pending_flow.y, pending_flow.x)
	pending_step = clampf(TAU / Water.wave_vectors[0].z / 14.0, 0.9, 2.4)
	var cx := snappedf(origin.dot(pending_across), LANE_STEP)
	var cy := snappedf(origin.dot(pending_flow), pending_step)
	pending_start = pending_across * (cx - HALF_WIDTH) + pending_flow * (cy - HALF_LENGTH)
	pending_count = int(2.0 * HALF_LENGTH / pending_step) + 1


func _scan_lanes(coast_amount: float, offshore_amount: float) -> void:
	var lanes := int(2.0 * HALF_WIDTH / LANE_STEP) + 1
	var stop := mini(pending_lane + LANES_PER_FRAME, lanes)
	for lane in range(pending_lane, stop):
		var start := pending_start + pending_across * lane * LANE_STEP
		var samples := PackedFloat32Array()
		for index in range(pending_count):
			samples.append(Water.raw_swell_height(start + pending_flow * index * pending_step, pending_time))
		var current: Array[int] = []
		var previous_start := 0
		for index in range(1, pending_count - 1):
			var crest := samples[index]
			if crest < 0.16 or crest < samples[index - 1] or crest <= samples[index + 1]:
				continue
			var curvature := 2.0 * crest - samples[index - 1] - samples[index + 1]
			if curvature < 0.001:
				continue
			var offset := clampf((samples[index + 1] - samples[index - 1]) / (2.0 * curvature), -0.5, 0.5)
			var at := start + pending_flow * (index + offset) * pending_step
			var velocity := Water.local_swell_velocity(at)
			var strength := Water.breaking_strength(at, pending_time, coast_amount, offshore_amount, velocity)
			if strength < 0.04:
				continue
			var nearest := -1
			var nearest_slot := -1
			var nearest_distance := 5.1
			for slot in range(previous_start, pending_previous.size()):
				var candidate := pending_previous[slot]
				var distance := at.distance_to(pending_columns[candidate].at)
				if distance < nearest_distance:
					nearest = candidate
					nearest_slot = slot
					nearest_distance = distance
			if nearest_slot >= 0:
				previous_start = nearest_slot + 1
			var column_index := pending_columns.size()
			var line_length := 0.0
			if nearest >= 0:
				pending_links.append(Vector2i(nearest, column_index))
				line_length = float(pending_columns[nearest].line_length) + nearest_distance
				pending_longest = maxf(pending_longest, line_length)
			pending_columns.append({"at": at, "velocity": velocity, "line_length": line_length})
			current.append(column_index)
		pending_previous = current
	pending_lane = stop
	if pending_lane >= lanes:
		scanning = false
		scan_ready = true


func _update_columns(origin: Vector2, time: float, coast_amount: float, offshore_amount: float) -> void:
	live_columns.clear()
	longest_barrel = 0.0
	var connected := PackedByteArray()
	connected.resize(columns.size())
	for link in links:
		connected[link.x] = 1
		connected[link.y] = 1
	var active := false
	for i in range(columns.size()):
		var column := columns[i]
		var at: Vector2 = Water.nearby_crest(column.at + column.velocity * (time - scan_time), time)
		var velocity := Water.local_swell_velocity(at)
		var raw := Water.raw_swell_height(at, time)
		var strength := Water.breaking_strength(at, time, coast_amount, offshore_amount, velocity, raw)
		var state := _breaking_state(at, velocity, time, raw, strength, coast_amount)
		if connected[i] == 0:
			state.plunge = 0.0
		live_columns.append(state)
	_smooth_breaking_line()
	for column in live_columns:
		active = active or float(column.plunge) > 0.14
	if not active:
		Water.barrel_field.clear()
		return
	Water.barrel_field.begin(origin, time, Water.local_swell_velocity(origin))
	for column in live_columns:
		if column.plunge < 0.10:
			continue
		var drawdown: float = column.height * 0.92 * column.plunge * (1.0 - smoothstep(0.82, 1.0, column.stage))
		Water.barrel_field.stamp(column.at, column.velocity.normalized(), column.span, drawdown)
	Water.barrel_field.publish()
	var lengths := PackedFloat32Array()
	lengths.resize(live_columns.size())
	for link in links:
		var a := live_columns[link.x]
		var b := live_columns[link.y]
		if minf(a.plunge, b.plunge) < 0.28 or maxf(a.stage, b.stage) > 0.95:
			continue
		lengths[link.y] = maxf(lengths[link.y], lengths[link.x] + a.at.distance_to(b.at))
		longest_barrel = maxf(longest_barrel, lengths[link.y])


func _smooth_breaking_line() -> void:
	# Keep the raw trace for wave propagation while smoothing the amount
	# of overturning along each unique crest. Feather line ends into the
	# still-unbroken shoulder, rather than leaving a vertical cut edge.
	var from_start := PackedFloat32Array()
	var from_end := PackedFloat32Array()
	from_start.resize(live_columns.size())
	from_end.resize(live_columns.size())
	for link in links:
		var distance: float = live_columns[link.x].at.distance_to(live_columns[link.y].at)
		from_start[link.y] = from_start[link.x] + distance
	for index in range(links.size() - 1, -1, -1):
		var link := links[index]
		var distance: float = live_columns[link.x].at.distance_to(live_columns[link.y].at)
		from_end[link.x] = from_end[link.y] + distance
	var plunge := PackedFloat32Array()
	var strength := PackedFloat32Array()
	var stage := PackedFloat32Array()
	for column in live_columns:
		plunge.append(column.plunge)
		strength.append(column.strength)
		stage.append(column.stage)
	for index in range(live_columns.size()):
		var prev := previous_columns[index]
		var following := next_columns[index]
		var column := live_columns[index]
		if prev >= 0 and following >= 0:
			column.plunge = plunge[index] * 0.60 + (plunge[prev] + plunge[following]) * 0.20
			column.strength = strength[index] * 0.70 + (strength[prev] + strength[following]) * 0.15
			column.stage = stage[index] * 0.70 + (stage[prev] + stage[following]) * 0.15
		var length_to_end := minf(from_start[index], from_end[index])
		var taper := smoothstep(0.0, PEEL_TAPER_LENGTH, length_to_end)
		column.strength *= taper
		column.plunge *= taper


func barrel_sample(at: Vector2, time: float) -> Vector2:
	# Return roof clearance and closing stage at the actual rendered lip.
	# A vertical ray intersects the same indexed triangles used by the mesh.
	if Water.barrel_field.sample(at, time) < 0.06:
		return Vector2(INF, 0.0)
	var clearance := INF
	var stage := 0.0
	var floor_height := Water.height(at, time)
	var travel_time := clampf(time - mesh_time, 0.0, 0.08)
	for link in mesh_links:
		var left := mesh_columns[link.x]
		var right := mesh_columns[link.y]
		if maxf(left.plunge, right.plunge) < 0.28 or left.at.distance_to(at) > 12.0:
			continue
		var left_profile := mesh_profiles[link.x]
		var right_profile := mesh_profiles[link.y]
		var left_offset := Vector3(left.velocity.x, 0.0, left.velocity.y) * travel_time
		var right_offset := Vector3(right.velocity.x, 0.0, right.velocity.y) * travel_time
		for row in range(ROOF_FIRST, ROOF_LAST):
			var a := left_profile[row] + left_offset
			var b := right_profile[row] + right_offset
			var c := right_profile[row + 1] + right_offset
			var d := left_profile[row + 1] + left_offset
			var roof := minf(_triangle_height(at, a, b, c, floor_height), _triangle_height(at, a, c, d, floor_height))
			if roof - floor_height < clearance:
				clearance = roof - floor_height
				stage = maxf(left.stage, right.stage)
	return Vector2(clearance, stage)


func _triangle_height(at: Vector2, a: Vector3, b: Vector3, c: Vector3, floor_height: float) -> float:
	var av := Vector2(a.x, a.z)
	var ab := Vector2(b.x, b.z) - av
	var ac := Vector2(c.x, c.z) - av
	var area := ab.cross(ac)
	if absf(area) < 0.0001:
		return INF
	var relative := at - av
	var u := relative.cross(ac) / area
	var v := ab.cross(relative) / area
	if u < 0.0 or v < 0.0 or u + v > 1.0:
		return INF
	var height := a.y + u * (b.y - a.y) + v * (c.y - a.y)
	return height if height > floor_height else INF


func _breaking_state(at: Vector2, velocity: Vector2, time: float, raw_crest: float, strength: float, coast_amount: float) -> Dictionary:
	var raw := maxf(0.0, raw_crest)
	var flow := velocity.normalized()
	var local_wavelength := Water.local_swell_wavelength(at)
	var face_length := clampf(local_wavelength * 0.34, 2.5, 18.0)
	var crest_y := Water.base_height(at, time)
	var front_y := Water.base_height(at + flow * face_length, time)
	# Size the curl against the actual crest-to-trough face, not just the
	# tallest Fourier component. Long swell needs a wider pitching section.
	var height := maxf(crest_y - front_y, clampf(raw * 1.6, 0.40, 3.5) * strength)
	var span := clampf(maxf(height * 1.18, face_length * 0.57), 0.65, minf(7.5, maxf(1.0, local_wavelength * 0.29)))
	var plunge := 0.0
	var stage := 0.0
	if coast_amount > 0.0 and Water.barrel_amount > 0.0 and Water.swell_reference_height >= 1.1 and raw > 0.38 and strength > 0.12:
		var depth := Water.depth(at)
		var probe := clampf(span * 2.0, 2.5, 7.0)
		var slope := maxf(0.0, (Water.depth(at - flow * probe) - Water.depth(at + flow * probe)) / (2.0 * probe))
		var offshore_length := TAU / Water.wave_vectors[0].z
		# Surf similarity: steeper shelves and longer swell favor plunging.
		var similarity := slope / sqrt(maxf(Water.swell_reference_height / offshore_length, 0.004))
		var ratio := 2.0 * raw / maxf(depth, 0.1)
		var shift := -0.09 * Water.swell_wind_bias
		stage = smoothstep(0.62 + shift, 1.80 + shift, ratio)
		var opening := smoothstep(0.08, 0.34, stage) * (1.0 - smoothstep(0.86, 1.0, stage))
		var potential := smoothstep(0.10, 0.36, similarity) * smoothstep(0.38, 1.0, raw) * smoothstep(0.55, 1.05, depth) * opening * strength * coast_amount * Water.barrel_amount
		plunge = smoothstep(0.06, 0.65, potential * (1.0 - 0.30 * Water.swell_wind_bias))
		if plunge > 0.0:
			# The raw swell already includes the local shoaling gain.
			# Measure the deepening front trough before depth-limited breaking
			# flattens the surface, then scale the roof to the breaking face.
			var raw_trough := INF
			var surface_trough := INF
			for fraction in [0.7, 1.0, 1.3]:
				var sample_at := at + flow * face_length * float(fraction)
				raw_trough = minf(raw_trough, Water.raw_swell_height(sample_at, time))
				surface_trough = minf(surface_trough, Water.base_height(sample_at, time))
			var visible_height := maxf(height, crest_y - surface_trough)
			var shoaled_height := minf(raw - raw_trough, maxf(visible_height * 1.5, depth * 1.4))
			height = lerpf(height, maxf(visible_height, shoaled_height), plunge)
			span = clampf(maxf(height * 1.28, face_length * 0.57) * (1.0 - 0.12 * Water.swell_wind_bias), 0.65, minf(7.5, maxf(1.0, local_wavelength * 0.29)))
	return {"at": at, "velocity": velocity, "strength": strength, "plunge": plunge, "stage": stage, "height": height, "span": span, "face_length": face_length, "crest_y": crest_y}


func _profile(column: Dictionary, time: float) -> PackedVector3Array:
	var at: Vector2 = column.at
	var flow: Vector2 = column.velocity.normalized()
	var strength: float = column.strength
	var plunge: float = column.plunge
	var span: float = column.span
	var height: float = column.height
	var crest_y: float = column.crest_y
	var full_face: float = maxf(column.face_length, 1.65 * span)
	var face_length := lerpf(clampf(height * 1.3, 1.0, 3.0), full_face, plunge)
	var back_length := face_length * 0.62
	# Spill is a low turnover attached to the real wave face. As the
	# breaker plunges, its entire upper face pitches over into a deeper,
	# wider arch, then returns along the inner face to the trough.
	var pitch := lerpf(clampf(height * 0.25, 0.15, 0.85) * strength, span, plunge)
	var lift := lerpf(height * 0.10 * strength, height * 0.22, plunge)
	var top := Vector2(0.0, crest_y + lift)
	var back_y := Water.base_height(at - flow * back_length, time)
	var collapse := smoothstep(0.62, 0.96, float(column.stage))
	var tip_x := pitch * 1.25
	var tip_floor := Water.height(at + flow * tip_x, time)
	var tip_y := lerpf(crest_y - height * 0.60, tip_floor + 0.03, collapse)
	tip_y = lerpf(crest_y + lift * 0.15, maxf(tip_y, tip_floor + 0.035), plunge)
	var tip := Vector2(tip_x, tip_y)
	var inner_x := pitch * 0.20
	var inner_floor := Water.height(at + flow * inner_x, time)
	var inner := Vector2(inner_x, maxf(crest_y - height * 0.30 * plunge, inner_floor + 0.025))
	var join_x := maxf(pitch * 0.65, face_length * 0.24)
	var join := Vector2(join_x, Water.height(at + flow * join_x, time) + 0.025)
	var result := PackedVector3Array()
	for row in range(ROWS):
		var point := Vector2.ZERO
		if row < ROOF_FIRST:
			var blend := float(row) / ROOF_FIRST
			var offset := lerpf(-back_length, top.x, blend)
			# The broad back shoulder retains its existing natural profile.
			var surface_y := lerpf(back_y, crest_y, smoothstep(0.0, 1.0, blend))
			if plunge > 0.1:
				surface_y = Water.base_height(at + flow * offset, time)
			point = Vector2(offset, lerpf(surface_y, top.y, smoothstep(0.66, 1.0, blend)))
		elif row <= OUTER_LAST:
			var arc := float(row - ROOF_FIRST) / (OUTER_LAST - ROOF_FIRST)
			point = _bezier(top, top + Vector2(pitch * 0.52, lift), Vector2(pitch * 1.57, crest_y + lift * 0.48), tip, arc)
		elif row <= ROOF_LAST:
			var arc := float(row - OUTER_LAST) / (ROOF_LAST - OUTER_LAST)
			point = _bezier(tip, Vector2(pitch * 1.22, tip_y - lift * 0.35), Vector2(pitch * 0.53, crest_y - height * 0.16), inner, arc)
		elif row <= WALL_LAST:
			var blend := float(row - ROOF_LAST) / (WALL_LAST - ROOF_LAST)
			point = _bezier(inner, inner + Vector2(pitch * 0.01, -height * 0.18 * plunge), Vector2(join.x - pitch * 0.20, join.y), join, blend)
		else:
			var blend := float(row - WALL_LAST) / (ROWS - 1 - WALL_LAST)
			var offset := lerpf(join.x, face_length, blend)
			point = Vector2(offset, Water.height(at + flow * offset, time))
		var world := at + flow * point.x
		result.append(Vector3(world.x, point.y + 0.025, world.y))
	return result


func _bezier(a: Vector2, b: Vector2, c: Vector2, d: Vector2, t: float) -> Vector2:
	var ab := a.lerp(b, t)
	var bc := b.lerp(c, t)
	var cd := c.lerp(d, t)
	return ab.lerp(bc, t).lerp(bc.lerp(cd, t), t)
