extends Node3D
## Autonomous freeride sailor. Steering and sail trim feed the player's sailing model.

const Sailing = preload("res://scripts/sailing.gd")
const Geometry = preload("res://scripts/geometry.gd")
const Water = preload("res://scripts/water_surface.gd")
const Windsurfer = preload("res://scripts/windsurfer.gd")
const Wake = preload("res://scripts/wake.gd")
const Settings = preload("res://scripts/control_settings.gd")
const MIN_LEG_DISTANCE := 200.0
const MAX_LEG_DISTANCE := 300.0
const DETAIL_RANGE := 30.0
const WAKE_RANGE := 22.0

var state := Sailing.new()
var rider := Windsurfer.new()
var wake := Wake.new()
var random := RandomNumberGenerator.new()
var anchor := Vector2.ZERO
var spawned := false
var leg_side := 1.0
var leg_angle := 115.0
var leg_distance := 0.0
var leg_target := MIN_LEG_DISTANCE
var changing_leg := false
var navigation_remaining := 0.0
var wake_elapsed := 0.0
var update_phase := 0.0
var detailed := true
var simple_visual := Node3D.new()
var simple_rig := Node3D.new()
var simple_body := Node3D.new()
var simple_legs: Array[MeshInstance3D] = []
var safe_heading := Vector2.UP
var returning := false
var trim_skill := 0.98


func configure(index: int, player_colour: String) -> void:
	random.seed = 4919 + index * 7919
	update_phase = fposmod(index * 0.61803398875, 1.0)
	var colours := Settings.RIG_COLOURS.keys()
	colours.erase(player_colour)
	rider.settings.rig_colour = colours[index % colours.size()]
	var outfits := Settings.RIDER_OUTFITS.keys()
	rider.settings.rider_outfit = outfits[index % outfits.size()]
	rider.settings.rider_cap = index % 2 == 0
	trim_skill = random.randf_range(0.94, 1.0)


func _ready() -> void:
	add_child(rider)
	add_child(wake)
	rider.spray.amount = 12
	_build_simple_visual()
	hide()


func spawn_at(at: Vector2, direction: Vector2, wind: Vector2, wind_speed: float, wave_time: float) -> void:
	anchor = at
	state.set_wind_from(wind)
	state.set_wind_speed(wind_speed)
	state.reset()
	state.position = at
	state.heading = atan2(-direction.x, -direction.y)
	state.set_wind_from(wind)
	# Start already moving, so the bay feels like an ongoing session.
	state.speed = state.planing_speed() * 1.25
	state.apply_local_wind(wind * wind_speed)
	state.trim = state.ideal_trim
	state.planing = true
	leg_side = 1.0 if wind.cross(direction) >= 0.0 else -1.0
	leg_angle = random.randf_range(105.0, 125.0)
	leg_distance = 0.0
	leg_target = random.randf_range(MIN_LEG_DISTANCE, MAX_LEG_DISTANCE)
	changing_leg = false
	navigation_remaining = update_phase * 0.45
	safe_heading = direction
	returning = false
	spawned = true
	wake.reset()
	wake_elapsed = update_phase * 0.15
	rider.side = state.sail_side
	rider.animate(state, wave_time, 1.0)
	show()


func _next_leg() -> void:
	leg_side = -state.sail_side
	changing_leg = true
	var variation := random.randf()
	if variation < 0.12:
		leg_angle = random.randf_range(60.0, 72.0)
	elif variation < 0.24:
		leg_angle = random.randf_range(142.0, 157.0)
	else:
		leg_angle = random.randf_range(105.0, 125.0)


func _clear_distance(direction: Vector2, distance: float, water: Callable) -> float:
	var course := (direction * maxf(state.speed, 3.0) + state.water_current).normalized()
	if course.is_zero_approx():
		return 0.0
	var samples := maxi(1, ceili(distance / 8.0))
	for i in range(1, samples + 1):
		var ahead := distance * float(i) / samples
		if not water.call(state.position + course * ahead):
			return distance * float(i - 1) / samples
	return distance


func _choose_heading(wind: Vector2, water: Callable) -> Vector2:
	var distance := maxf(35.0, state.speed * 3.5)
	var displacement := anchor - state.position
	if displacement.length() > 330.0:
		returning = true
	elif displacement.length() < 100.0:
		returning = false
	var preferred_angle := leg_angle
	if returning:
		# Adjust the angle towards the sailing area without changing sides
		# mid-leg. The next scheduled turn provides the other tack.
		preferred_angle = clampf(absf(rad_to_deg(wind.angle_to(displacement))), 65.0, 155.0)
	var preferred := wind.rotated(deg_to_rad(leg_side * preferred_angle))
	if _clear_distance(preferred, distance, water) >= distance:
		return preferred
	# Pick a navigable point of sail. Prefer the intended leg when possible,
	# while giving the shoreline and room for the gybe priority.
	var best := state.forward()
	var best_score := -INF
	for side in [-1.0, 1.0]:
		for angle in [60.0, 75.0, 90.0, 110.0, 125.0, 145.0, 165.0]:
			var candidate := wind.rotated(deg_to_rad(float(side) * float(angle)))
			var clearance := _clear_distance(candidate, distance, water) / distance
			var score := clearance * 4.0 + candidate.dot(preferred) * 1.7 + candidate.dot(safe_heading) * 0.25
			if returning:
				score += candidate.dot(displacement.normalized()) * 1.4
			if score > best_score:
				best = candidate
				best_score = score
	return best


func sail(delta: float, wave_time: float, mean_wind: Vector2, local_wind: Vector2, water: Callable, player_at: Vector2, surf_effect: float) -> void:
	if not spawned:
		return
	state.apply_local_wind(local_wind)
	state.surf_effect_multiplier = surf_effect
	navigation_remaining -= delta
	if leg_distance >= leg_target and not changing_leg:
		_next_leg()
		navigation_remaining = 0.0
	if navigation_remaining <= 0.0:
		safe_heading = _choose_heading(mean_wind, water)
		navigation_remaining = 0.45
	var target := atan2(-safe_heading.x, -safe_heading.y)
	var error := angle_difference(state.heading, target)
	var steer := -clampf(error * 1.9 - state.turn_rate * 0.4, -1.0, 1.0)
	var trim := state.ideal_trim * trim_skill
	# Ease off if we're headed toward land while carving away from it.
	if not water.call(state.position + (state.forward() * maxf(state.speed, 3.0) + state.water_current).normalized() * maxf(9.0, state.speed * 1.25)):
		trim = 0.12
	var previous := state.position
	var previous_side := state.sail_side
	var swell := Water.swell_sample(state.position, wave_time)
	state.step(delta, steer, trim, swell.gradient, swell.velocity)
	if not water.call(state.position):
		state.position = previous
		state.speed = 0.0
		state.wipeout("Hit the shoreline")
		navigation_remaining = 0.0
	if state.sail_side != previous_side:
		# Measure the next minimum run from the actual rig change. A
		# shoreline avoidance turn can shorten the previous leg.
		leg_side = state.sail_side
		leg_distance = 0.0
		leg_target = random.randf_range(MIN_LEG_DISTANCE, MAX_LEG_DISTANCE)
		changing_leg = false
		navigation_remaining = 0.0
	else:
		leg_distance += previous.distance_to(state.position)
	rider.animate(state, wave_time, delta)
	var distance := state.position.distance_to(player_at)
	_set_detail(distance < DETAIL_RANGE + (5.0 if detailed else 0.0))
	if not detailed:
		_update_simple_visual()
	rider.spray.emitting = rider.spray.emitting and distance < WAKE_RANGE
	if distance < WAKE_RANGE:
		wake_elapsed += delta
		if wake_elapsed >= 0.15:
			wake.update_wake(state, wake_elapsed, wave_time)
			wake_elapsed = 0.0
	else:
		if not wake.samples.is_empty():
			wake.reset()
		wake_elapsed = update_phase * 0.15


func _build_simple_visual() -> void:
	rider.visual.add_child(simple_visual)
	simple_visual.add_child(simple_rig)
	simple_visual.add_child(simple_body)
	var board := Geometry.ellipsoid(simple_visual, Vector3(0, 0.08, -0.06), Vector3(0.72, 0.14, 2.7), rider.deck_material, 8, 2)
	board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var palette: Array = Windsurfer.RIG_PALETTES[rider.settings.rig_colour]
	var sail := Geometry.triangles(simple_rig, PackedVector3Array([
		Vector3(0, 0.18, 0), Vector3(0, 0.52, 1.86), Vector3(0, 1.08, 2.08),
		Vector3(0, 0.18, 0), Vector3(0, 1.08, 2.08), Vector3(0, 2.44, 1.48),
		Vector3(0, 0.18, 0), Vector3(0, 2.44, 1.48), Vector3(0, 4.37, 0.23),
		Vector3(0, 2.44, 1.48), Vector3(0, 4.29, 0.58), Vector3(0, 4.37, 0.23)
	]), Geometry.material(palette[0]))
	sail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var window := Geometry.triangles(simple_rig, PackedVector3Array([
		Vector3(-0.009, 0.65, 0.23), Vector3(-0.009, 1.08, 1.66), Vector3(-0.009, 2.3, 0.23),
		Vector3(0.009, 0.65, 0.23), Vector3(0.009, 2.3, 0.23), Vector3(0.009, 1.08, 1.66)
	]), Geometry.material(palette[1]))
	window.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Geometry.ellipsoid(simple_body, Vector3(0, 0.0, 0), Vector3(0.40, 0.55, 0.32), rider.rashguard, 6, 2)
	Geometry.ellipsoid(simple_body, Vector3(0, 0.42, 0), Vector3(0.30, 0.32, 0.30), rider.skin, 6, 2)
	for i in range(4):
		simple_legs.append(Geometry.segment(simple_visual, Vector3.ZERO, Vector3.UP, 0.08, rider.wetsuit))
	for child in simple_visual.find_children("*", "GeometryInstance3D", true, false):
		child.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in rider.visual.find_children("*", "GeometryInstance3D", true, false):
		child.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	simple_visual.hide()


func _set_detail(value: bool) -> void:
	if detailed == value:
		return
	detailed = value
	for child in rider.visual.get_children():
		if child != simple_visual and child != rider.spray and child is Node3D:
			child.visible = detailed
	simple_visual.visible = not detailed


func _update_simple_visual() -> void:
	simple_rig.transform = rider.rig.transform
	simple_body.transform = rider.rider.transform * rider.torso.transform
	for i in range(simple_legs.size()):
		simple_legs[i].transform = rider.rider.transform * rider.leg_segments[i].transform


func illuminate(colour: Color) -> void:
	wake.foam_material.albedo_color = colour
	var spray_mesh := rider.spray.mesh as PrimitiveMesh
	var spray_material := spray_mesh.material as StandardMaterial3D
	spray_material.albedo_color = Color("d9f9f3") * colour
