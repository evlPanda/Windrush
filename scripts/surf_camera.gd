extends RefCounted
## Select a view from the front of the wave while riding its moving face.

const Sailing = preload("res://scripts/sailing.gd")
const Controls = preload("res://scripts/control_settings.gd")

var active := false
var blend := 0.0
var flow := Vector2.UP
var along_side := 1.0
var entry_time := 0.0
var exit_time := 0.0


func reset() -> void:
	active = false
	blend = 0.0
	entry_time = 0.0
	exit_time = 0.0
	flow = Vector2.UP
	along_side = 1.0


func riding_face(state: Sailing, gradient: Vector2, velocity: Vector2, options: Dictionary) -> bool:
	if state.airborne or state.wipeout_time > 0.0 or state.speed * Sailing.KNOTS_PER_MPS < float(options.min_speed) or velocity.length_squared() < 0.01:
		return false
	if state.barreling:
		return true
	var travel := velocity.normalized()
	var face_angle := rad_to_deg(atan(-gradient.dot(travel)))
	var rider_travel := state.speed * state.forward().dot(travel)
	var mismatch := absf(rider_travel - velocity.length()) * Sailing.KNOTS_PER_MPS
	# A crossing of the crest alone is not enough: the board must stay on
	# the descending face and travel with it at a comparable speed.
	return face_angle >= float(options.face_angle) and rider_travel > 0.35 and mismatch <= float(options.speed_match)


func update(state: Sailing, gradient: Vector2, velocity: Vector2, controls: Controls, delta: float) -> void:
	var options := controls.surf_camera_values
	var candidate := controls.surf_camera_enabled and riding_face(state, gradient, velocity, options)
	if not controls.surf_camera_enabled or state.wipeout_time > 0.0:
		active = false
		entry_time = 0.0
		exit_time = 0.0
	elif candidate:
		entry_time += delta
		exit_time = 0.0
		if entry_time >= float(options.engage_delay):
			active = true
	else:
		entry_time = 0.0
		if active:
			exit_time += delta
			if exit_time >= float(options.release_delay):
				active = false
	if candidate:
		var next_flow := velocity.normalized()
		flow = next_flow if blend < 0.01 else flow.slerp(next_flow, 1.0 - exp(-delta * 4.0)).normalized()
		var along := Vector2(-flow.y, flow.x)
		var direction := state.forward().dot(along)
		if absf(direction) > 0.18:
			along_side = signf(direction)
	blend = move_toward(blend, 1.0 if active else 0.0, delta / float(options.transition_time))


func direction(angle: float) -> Vector2:
	var radians := deg_to_rad(angle)
	var along := Vector2(-flow.y, flow.x) * along_side
	# 90 degrees sits directly ahead of the wave, regardless of tack.
	# Smaller or larger angles offset the view along the rider's travel.
	return flow * sin(radians) - along * cos(radians)
