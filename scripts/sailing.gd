extends RefCounted
## Arcade sailing model. Distances are metres and speeds are metres per second.

const START_HEADING := -PI / 2.0
const START_POSITION := Vector2(0.0, 30.0)
const WindSettings = preload("res://scripts/wind_settings.gd")
const WIND_SPEED := WindSettings.DEFAULT_SPEED_MPS
const KNOTS_PER_MPS := WindSettings.KNOTS_PER_MPS
const TACK_DURATION := 1.65
const GYBE_DURATION := 1.75
const GRAVITY := 9.81
const WATER_DENSITY := 1025.0
const DEFAULT_BOARD_WIDTH := 0.88
const DEFAULT_SYSTEM_MASS := 90.0
const PLANING_LIFT_COEFFICIENT := 0.10
const PLANING_HYSTERESIS := 0.79
const PLANING_POP_DURATION := 0.70
const SURF_EFFECT_MULTIPLIER := 2.0
const POP_WINDOW := 0.65
const JUMP_COOLDOWN := 0.45
const MIN_JUMP_SPEED := 6.3
const AIR_DENSITY := 1.225
const JUMP_SAIL_AREA := 5.2
const MAX_JUMP_LIFT := 3.0
# Effective sail load (m/s² in the calibrated force model). The rider's
# weight and harness leverage limit how much additional pressure can be used.
const FULL_POWER_LOAD := 8.5
const ADDITIONAL_LOAD_LIMIT := 1.5
const HIGH_SPEED_DRAG_START := 13.0
const HIGH_SPEED_DRAG_COEFFICIENT := 0.040

var position := START_POSITION
var heading := START_HEADING
var speed := 0.0 # Speed through the water.
var water_current := Vector2.ZERO
var air_drift := Vector2.ZERO
var trim := 0.0
var ideal_trim := 0.56
var sail_power := 0.0
var turn_rate := 0.0
var sail_side := 1.0
var planing := false
var board_width := DEFAULT_BOARD_WIDTH
var system_mass := DEFAULT_SYSTEM_MASS
var surf_effect_multiplier := SURF_EFFECT_MULTIPLIER
var planing_pop_time := 0.0
var wipeout_time := 0.0
var wipeout_reason := ""
var point_of_sail := 90.0
var wind_from := WindSettings.direction_for_bearing(WindSettings.DEFAULT_BEARING)
var wind_speed := WIND_SPEED
var apparent_wind := wind_from * wind_speed
var apparent_wind_speed := wind_speed
var apparent_wind_angle := 90.0
var wave_acceleration := 0.0
var surfing := false
var barreling := false
var manoeuvre := ""
var manoeuvre_time := 0.0
var airborne := false
var air_y := 0.0
var vertical_speed := 0.0
var air_lift_acceleration := 0.0
var jump_time := 0.0
var jump_origin_y := 0.0
var jump_height := 0.0
var jump_peak := 0.0
var landing_impact := 0.0
var landing_time := 0.0
var pop_buffer := 0.0
var jump_cooldown := 0.0


func _init() -> void:
	reset()


func set_wind_from(direction: Vector2) -> void:
	wind_from = direction.normalized()
	_update_point_of_sail()
	var crosswind := right().dot(sailing_wind_from())
	if absf(crosswind) > 0.001:
		sail_side = -signf(crosswind)
	manoeuvre = ""
	manoeuvre_time = 0.0
	_update_apparent_wind()


func set_wind_speed(value: float) -> void:
	wind_speed = maxf(value, 0.0)
	_update_point_of_sail()
	_update_apparent_wind()


func apply_local_wind(wind: Vector2) -> void:
	# Wind fluctuations must not restart an in-progress tack or gybe.
	wind_speed = wind.length()
	if wind_speed > 0.001:
		wind_from = wind / wind_speed
	_update_point_of_sail()
	_update_apparent_wind()


func apply_current(current: Vector2) -> void:
	water_current = current
	_update_point_of_sail()
	_update_apparent_wind()


func sailing_wind_from() -> Vector2:
	var flow := wind_from * wind_speed + water_current
	return flow.normalized() if flow.length_squared() > 0.000001 else wind_from


func _update_point_of_sail() -> void:
	point_of_sail = rad_to_deg(acos(clampf(forward().dot(sailing_wind_from()), -1.0, 1.0)))


func ground_velocity() -> Vector2:
	return forward() * speed + (air_drift if airborne else water_current)


func forward() -> Vector2:
	return Vector2(-sin(heading), -cos(heading))


func right() -> Vector2:
	return Vector2(cos(heading), -sin(heading))


static func planing_speed_for_width(width: float, mass: float = DEFAULT_SYSTEM_MASS) -> float:
	# Approximate lift balance: 0.5 * water density * speed² * beam² * C_L = weight.
	# C_L is a calibrated arcade coefficient for the board's tail shape and trim.
	return sqrt(2.0 * mass * GRAVITY / (WATER_DENSITY * width * width * PLANING_LIFT_COEFFICIENT))


func planing_speed() -> float:
	return planing_speed_for_width(board_width, system_mass)


func displacement_hump() -> float:
	return smoothstep(0.60, 1.0, speed / planing_speed()) if not planing else 0.0


func reset() -> void:
	position = START_POSITION
	water_current = Vector2.ZERO
	air_drift = Vector2.ZERO
	# Start across the wind so every preset permits an immediate launch.
	var beam := wind_from.rotated(PI / 2.0)
	if beam.y < -0.001:
		beam = -beam
	heading = atan2(-beam.x, -beam.y)
	speed = 0.0
	trim = 0.0
	ideal_trim = 0.56
	sail_power = 0.0
	turn_rate = 0.0
	sail_side = 1.0
	planing = false
	planing_pop_time = 0.0
	wipeout_time = 0.0
	wipeout_reason = ""
	point_of_sail = 90.0
	apparent_wind = wind_from * wind_speed
	apparent_wind_speed = wind_speed
	apparent_wind_angle = 90.0
	wave_acceleration = 0.0
	surfing = false
	barreling = false
	manoeuvre = ""
	manoeuvre_time = 0.0
	set_wind_from(wind_from)
	_reset_jump()


func step(delta: float, steering: float, requested_trim: float, swell_gradient: Vector2 = Vector2.ZERO, swell_velocity: Vector2 = Vector2.ZERO) -> void:
	manoeuvre_time = maxf(manoeuvre_time - delta, 0.0)
	pop_buffer = maxf(pop_buffer - delta, 0.0)
	jump_cooldown = maxf(jump_cooldown - delta, 0.0)
	landing_time = maxf(landing_time - delta, 0.0)
	landing_impact = 0.0
	planing_pop_time = maxf(planing_pop_time - delta, 0.0)
	if wipeout_time > 0.0:
		wipeout_time = maxf(wipeout_time - delta, 0.0)
		speed = move_toward(speed, 0.0, delta * 10.0)
		sail_power = 0.0
		wave_acceleration = 0.0
		surfing = false
		if wipeout_time == 0.0:
			trim = 0.0
			wipeout_reason = ""
		position += water_current * delta
		_update_apparent_wind()
		return

	var trim_target := clampf(requested_trim, 0.0, 1.0)
	if airborne:
		# Keep the clew drawn in through the tuck and allow a small release
		# approaching touchdown. The rider can always sheet in further.
		trim_target = maxf(trim_target, jump_trim_target())
	trim = move_toward(trim, trim_target, delta * (6.0 if airborne else 2.5))
	var turn_response := lerpf(0.42, 1.12, clampf(speed / 10.0, 0.0, 1.0))
	if airborne:
		turn_response *= 0.32
	turn_rate = move_toward(turn_rate, -steering * turn_response, delta * 3.1)
	heading = wrapf(heading + turn_rate * delta, -PI, PI)
	_update_point_of_sail()
	if airborne:
		_step_airborne(delta)
		return
	_update_sail_side()
	_update_apparent_wind()
	var surf_support := _update_surfing(swell_gradient, swell_velocity)
	_update_speed(delta, surf_support)
	_update_apparent_wind()
	position += ground_velocity() * delta


func queue_pop() -> void:
	if not airborne and wipeout_time <= 0.0:
		pop_buffer = POP_WINDOW


func try_launch(water_y: float, rise_rate: float, following_rate: float, interval: float) -> bool:
	if airborne or not planing or speed < MIN_JUMP_SPEED or manoeuvre_time > 0.0 or wipeout_time > 0.0 or jump_cooldown > 0.0:
		return false
	# A board on a rising face can lose contact when the ramp curves away
	# more rapidly than gravity can keep it attached. A timed pop adds lift.
	var curvature := (following_rate - rise_rate) / maxf(interval, 0.001)
	var popping := pop_buffer > 0.0 and rise_rate > 1.15 and curvature < -1.8
	var natural := rise_rate > 3.0 and curvature < -GRAVITY
	if not popping and not natural:
		return false
	var boost := 0.55
	if popping:
		boost = lerpf(1.7, 2.4, smoothstep(MIN_JUMP_SPEED, 14.0, speed))
	var launch_speed := clampf(rise_rate + boost, 1.8, 8.5)
	if following_rate >= launch_speed - 0.15:
		return false
	air_drift = water_current
	airborne = true
	planing = false
	planing_pop_time = 0.0
	surfing = false
	wave_acceleration = 0.0
	pop_buffer = 0.0
	air_y = water_y
	jump_origin_y = water_y
	vertical_speed = launch_speed
	air_lift_acceleration = 0.0
	jump_time = 0.0
	jump_height = 0.0
	jump_peak = 0.0
	landing_time = 0.0
	return true


func jump_tuck() -> float:
	if not airborne:
		return 0.0
	var tuck := lerpf(0.18, 1.0, smoothstep(0.0, 0.23, jump_time))
	if vertical_speed < 0.0:
		# Hold the board underneath the rider until close to the water,
		# then let the rear leg extend a little for a tail-first landing.
		var time_to_water := jump_height / maxf(-vertical_speed, 0.5)
		tuck *= lerpf(0.18, 1.0, smoothstep(0.04, 0.32, time_to_water))
	return tuck


func jump_trim_target() -> float:
	return lerpf(0.80, 0.98, jump_tuck())


func jump_bank() -> float:
	# Raise the windward rail so airflow meets the underside of the board.
	return -sail_side * lerpf(0.08, 0.48, jump_tuck()) if airborne else 0.0


func jump_rig_lean() -> float:
	# Lay the rig toward the sailor through the tuck, then raise it for landing.
	var release_lean := 0.32 if airborne and vertical_speed >= 0.0 else 0.10
	return sail_side * lerpf(release_lean, deg_to_rad(52.0), jump_tuck())


func _jump_lift() -> float:
	# Aerodynamic approximation: wind pressure on the exposed underside and
	# upward component of the loaded, raked sail support the tucked rider.
	var crosswind := maxf(0.0, -sail_side * apparent_wind.dot(right()))
	var bank := absf(jump_bank())
	var board_area := board_width * 2.4 * 0.68
	var normal_wind := crosswind * sin(bank)
	var board_lift := 0.5 * AIR_DENSITY * normal_wind * normal_wind * board_area * cos(bank)
	var sail_pressure := 0.5 * AIR_DENSITY * apparent_wind_speed * apparent_wind_speed
	# Project the loaded sail's force upward as the rig lays over.
	var upward_fraction := sin(absf(jump_rig_lean()))
	var sail_lift := sail_pressure * JUMP_SAIL_AREA * 0.20 * sail_power * jump_tuck() * upward_fraction
	return clampf((board_lift + sail_lift) / system_mass, 0.0, MAX_JUMP_LIFT)


func _step_airborne(delta: float) -> void:
	# Gravity still acts throughout the jump. The banked board and loaded
	# sail provide a bounded upward aerodynamic force while out of the water.
	_update_apparent_wind()
	var crosswind := maxf(0.0, -sail_side * apparent_wind.dot(right()))
	sail_power = smoothstep(0.20, 0.95, trim) * smoothstep(0.5, 5.0, crosswind)
	air_lift_acceleration = _jump_lift()
	var falling_acceleration := GRAVITY - air_lift_acceleration
	air_y += vertical_speed * delta - 0.5 * falling_acceleration * delta * delta
	vertical_speed -= falling_acceleration * delta
	jump_time += delta
	jump_peak = maxf(jump_peak, air_y - jump_origin_y)
	speed = maxf(0.0, speed - delta * (0.06 + 0.006 * speed * speed))
	_update_apparent_wind()
	position += ground_velocity() * delta


func update_landing(water_y: float, water_rate: float) -> void:
	if not airborne:
		return
	jump_height = maxf(0.0, air_y - water_y)
	if air_y > water_y + 0.015 or (jump_time < 0.08 and air_y >= water_y - 0.03):
		return
	var impact := maxf(0.0, water_rate - vertical_speed)
	var hard_landing := impact > 13.5 and vertical_speed < -6.0
	airborne = false
	air_y = water_y
	vertical_speed = 0.0
	air_lift_acceleration = 0.0
	jump_height = 0.0
	jump_cooldown = JUMP_COOLDOWN
	landing_impact = clampf(impact / 8.0, 0.2, 1.0)
	landing_time = 0.65
	if hard_landing:
		wipeout("Hard landing")
		landing_impact = 1.0
		return
	speed *= lerpf(0.98, 0.82, smoothstep(2.0, 9.0, impact))
	planing = speed > planing_speed() * PLANING_HYSTERESIS
	set_wind_from(wind_from)


func _reset_jump() -> void:
	airborne = false
	air_y = 0.0
	vertical_speed = 0.0
	air_lift_acceleration = 0.0
	jump_time = 0.0
	jump_origin_y = 0.0
	jump_height = 0.0
	jump_peak = 0.0
	landing_time = 0.0
	landing_impact = 0.0
	pop_buffer = 0.0
	jump_cooldown = 0.0


func _update_apparent_wind() -> void:
	# Both wind vectors point toward their source. The board adds a headwind
	# equal to its own velocity, so the apparent wind moves forward as we plane.
	apparent_wind = wind_from * wind_speed + ground_velocity()
	apparent_wind_speed = apparent_wind.length()
	if apparent_wind_speed > 0.001:
		apparent_wind_angle = rad_to_deg(acos(clampf(forward().dot(apparent_wind / apparent_wind_speed), -1.0, 1.0)))
	else:
		apparent_wind_angle = point_of_sail
	# Full sheeting is useful on a fast reach with wind coming about 35 degrees
	# off the bow. Open progressively as the apparent wind moves further aft.
	if apparent_wind_angle <= 90.0:
		ideal_trim = lerpf(1.0, 0.56, clampf((apparent_wind_angle - 35.0) / 55.0, 0.0, 1.0))
	else:
		ideal_trim = lerpf(0.56, 0.18, (apparent_wind_angle - 90.0) / 90.0)


func _update_speed(delta: float, surf_support: float) -> void:
	# Simplified aerodynamic lift/drag and board resistance, with arcade tuning.
	# Available aerodynamic force grows with apparent wind squared; usable
	# force is limited by the rider's righting moment. The forward component
	# drives the board and the fin supplies the opposing lateral force.
	var no_go := smoothstep(35.0, 57.0, point_of_sail)
	var angle := deg_to_rad(apparent_wind_angle)
	var forward_force := maxf(sin(angle) - 0.18 * cos(angle), 0.0)
	var trim_error := (trim - ideal_trim) / 0.32
	# Closing the sail beyond its best angle stalls the flow and depowers it.
	# Unlike hard carving, oversheeting is an effective way to release power.
	var stall := smoothstep(0.06, 0.22, trim - ideal_trim)
	sail_power = exp(-trim_error * trim_error) * smoothstep(0.02, 0.17, trim) * (1.0 - 0.84 * stall)
	var available_load := 0.036 * apparent_wind_speed * apparent_wind_speed
	# Above full power the rig progressively spills excess pressure. Retain
	# some response to gusts and let the rider still depower by easing the sail.
	var excess_load := maxf(available_load - FULL_POWER_LOAD, 0.0)
	var usable_load := minf(available_load, FULL_POWER_LOAD) + excess_load / (1.0 + excess_load / ADDITIONAL_LOAD_LIMIT)
	var drive := usable_load * forward_force * sail_power * no_go
	# Planing releases much of the displacement drag. The broad-reach reduction
	# is a provisional tuning curve for an efficient board and loaded fin.
	var broad_reach := smoothstep(85.0, 118.0, point_of_sail) * (1.0 - smoothstep(125.0, 157.0, point_of_sail))
	var drag_quadratic := lerpf(0.017, 0.011, broad_reach) if planing else 0.040
	var drag_linear := 0.055 if planing else 0.12
	var resistance := drag_quadratic * speed * speed + drag_linear * speed + 0.10
	# At high speed, fin, spray and control losses become more significant.
	# This progressively adds resistance without imposing a speed ceiling.
	var high_speed_excess := maxf(speed - HIGH_SPEED_DRAG_START, 0.0)
	resistance += HIGH_SPEED_DRAG_COEFFICIENT * high_speed_excess * high_speed_excess
	# Wave-making resistance peaks as the board pushes up its own bow wave.
	# This hump disappears when dynamic lift carries the board onto the plane.
	resistance += 0.85 * displacement_hump()
	# When moving with the front face of a swell, hydrodynamic support reduces
	# displacement drag and helps lift the board onto the plane.
	resistance *= 1.0 - surf_support * (0.08 if planing else 0.28) * surf_effect_multiplier
	speed = maxf(speed + (drive - resistance + wave_acceleration) * delta, 0.0)
	var lift_off_speed := planing_speed()
	if planing:
		planing = speed > lift_off_speed * PLANING_HYSTERESIS
		if not planing:
			planing_pop_time = 0.0
	elif speed >= lift_off_speed:
		planing = true
		planing_pop_time = PLANING_POP_DURATION


func _update_surfing(swell_gradient: Vector2, swell_velocity: Vector2) -> float:
	var slope := swell_gradient.dot(forward())
	# Surfing assistance boosts the downhill ride. Climbing costs ordinary
	# gravitational work, based on the board's progress up the travelling face.
	var slope_acceleration := -GRAVITY * slope / sqrt(1.0 + slope * slope)
	wave_acceleration = slope_acceleration * surf_effect_multiplier
	if slope > 0.0:
		var relative_rise := swell_gradient.dot(ground_velocity() - swell_velocity)
		var stationary_rise := slope * maxf(speed, 0.5)
		var climb_fraction := clampf(relative_rise / stationary_rise, 0.0, 1.0)
		wave_acceleration = slope_acceleration * climb_fraction
	var swell_speed := swell_velocity.length()
	var wave_direction_speed := ground_velocity().dot(swell_velocity.normalized())
	var support := 0.0
	if swell_speed > 0.0 and wave_direction_speed > 1.5:
		var matching := 1.0 - smoothstep(0.60, 2.80, absf(wave_direction_speed - swell_speed))
		support = smoothstep(0.15, 0.85, slope_acceleration) * matching
	surfing = support * surf_effect_multiplier > 0.20
	return support


func _update_sail_side() -> void:
	var crosswind := right().dot(sailing_wind_from())
	if absf(crosswind) < 0.12:
		return
	var new_side := -signf(crosswind)
	if new_side != sail_side:
		# The wind crosses the mast. Assist the rig/rider and retain some momentum.
		sail_side = new_side
		manoeuvre = "TACK" if point_of_sail < 90.0 else "GYBE"
		manoeuvre_time = TACK_DURATION if manoeuvre == "TACK" else GYBE_DURATION
		speed *= 0.82 if manoeuvre == "TACK" else 0.93


func wipeout(reason: String) -> void:
	if wipeout_time > 0.0:
		return
	wipeout_reason = reason
	_reset_jump()
	wipeout_time = 1.9
	planing = false
	planing_pop_time = 0.0
	sail_power = 0.0
	turn_rate = 0.0
	manoeuvre_time = 0.0
	surfing = false
	barreling = false
	wave_acceleration = 0.0


func status() -> String:
	if wipeout_time > 0.0:
		return "WIPEOUT"
	if airborne:
		return "%.1f m above water" % jump_height
	if landing_time > 0.0:
		return "LANDED · %.1f m jump" % jump_peak
	if manoeuvre_time > 0.0:
		return manoeuvre
	if point_of_sail < 36.0:
		return "HEAD OFF THE WIND"
	if planing_pop_time > 0.0:
		return "LIFT-OFF!"
	if barreling:
		return "IN THE BARREL"
	if surfing:
		return "SURFING"
	if planing:
		return "PLANING"
	if trim < 0.10:
		return "SHEET IN"
	return "DISPLACEMENT"
