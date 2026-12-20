extends RefCounted
## Trace actual breaking crests across adjacent transects and loft the rolling lip.

const Water = preload("res://scripts/water_surface.gd")
const HALF_WIDTH := 45.0
const HALF_LENGTH := 55.0
const LANE_STEP := 2.5
const SCAN_INTERVAL := 0.18
const MESH_INTERVAL := 0.045
const ROWS := 12
const LANES_PER_FRAME := 6

var columns: Array[Dictionary] = []
var links: Array[Vector2i] = []
var profiles: Array[PackedVector3Array] = []
var scan_time := -INF
var mesh_time := -INF
var longest_line := 0.0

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
		longest_line = pending_longest
		scan_time = pending_time
		scan_ready = false
	mesh.clear_surfaces()
	profiles.clear()
	if links.is_empty():
		return
	# Each crest-column vertex is generated once and reused by the adjacent
	# triangles. The indexed mesh avoids thousands of per-vertex API calls.
	var points := PackedVector3Array()
	var colours := PackedColorArray()
	var uvs := PackedVector2Array()
	var velocities := PackedVector2Array()
	var strengths := PackedFloat32Array()
	for column in columns:
		var at: Vector2 = column.at + column.velocity * (time - scan_time)
		at = Water.nearby_crest(at, time)
		var velocity := Water.local_swell_velocity(at)
		var strength := Water.breaking_strength(at, time, coast_amount, offshore_amount, velocity)
		strengths.append(strength)
		var profile := _profile(at, velocity.normalized(), time, strength)
		profiles.append(profile)
		points.append_array(profile)
		for row in range(ROWS):
			var arc := float(row) / (ROWS - 1)
			var foam := smoothstep(0.23, 0.62, arc)
			var shade := Color(0.21, 0.65, 0.66).lerp(Color(0.99, 1.0, 0.98), foam)
			shade.a = smoothstep(0.0, 0.32, strength) * smoothstep(0.0, 0.25, arc)
			colours.append(shade)
			uvs.append(Vector2(float(profiles.size() - 1), arc))
			velocities.append(velocity)
	var indices := PackedInt32Array()
	indices.resize(links.size() * (ROWS - 1) * 6)
	var cursor := 0
	for link in links:
		if maxf(strengths[link.x], strengths[link.y]) < 0.04:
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
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = velocities
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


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
			var nearest_distance := 5.1
			for candidate in pending_previous:
				var distance := at.distance_to(pending_columns[candidate].at)
				if distance < nearest_distance:
					nearest = candidate
					nearest_distance = distance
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


func _profile(at: Vector2, flow: Vector2, time: float, strength: float) -> PackedVector3Array:
	var result := PackedVector3Array()
	var crest := Water.height(at, time)
	var radius := clampf(Water.raw_swell_height(at, time) * 0.6, 0.24, 1.5) * strength
	var rear_height := Water.height(at - flow * radius * 1.9, time)
	var front_height := Water.height(at + flow * radius * 1.4, time)
	# The rear joins the actual water surface. The lip rolls forward, then
	# curls back underneath itself before merging with the descending face.
	for row in range(ROWS):
		var offset := 0.0
		var y := crest
		if row < 3:
			var blend := float(row) / 3.0
			offset = lerpf(-1.9, 0.35, blend) * radius
			y = lerpf(rear_height, crest + radius * 0.38, blend)
		else:
			var arc := float(row - 3) / (ROWS - 4)
			var angle := lerpf(PI * 0.5, lerpf(0.40, -1.10, strength), arc)
			offset = radius * (0.35 + 1.05 * cos(angle))
			y = crest + radius * (-0.28 + 0.92 * sin(angle))
			# Keep the visible foam tongue just above the actual falling face.
			var surface_y := lerpf(crest, front_height, pow(clampf(offset / maxf(radius * 1.4, 0.001), 0.0, 1.0), 2.0))
			y = maxf(y, surface_y + 0.025)
		var p := at + flow * offset
		result.append(Vector3(p.x, y + 0.035, p.y))
	return result

