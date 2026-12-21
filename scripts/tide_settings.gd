extends RefCounted
## Approximate tidal stream through the Broadwater's north/south channels.

const PATH := "user://windrush_tide.cfg"
const KNOTS_PER_MPS := 1.94384
const MODES: Array[String] = ["Slack water", "Flood (incoming)", "Ebb (outgoing)", "Automatic cycle"]
const PEAK_OPTION := {"label": "Peak channel flow", "min": 0.0, "max": 6.0, "step": 0.1}
const PHASE_OPTION := {"label": "Tide cycle phase", "min": 0.0, "max": 359.0, "step": 1.0}
const PERIOD_OPTION := {"label": "Cycle duration", "min": 5.0, "max": 745.0, "step": 5.0}
const SECTIONS := ["island_tide", "broadwater_tide", "shearwater_tide"]

var location_index := 0
var mode := 0
var peak_knots := 3.0
var phase := 0.0
var period_minutes := 745.0
var saved_locations: Dictionary = {}
var preference_path := PATH


func restore_defaults() -> void:
	mode = 2 if location_index == 2 else 0
	peak_knots = 3.0 if location_index == 2 else 2.0
	phase = 270.0 if mode == 2 else 0.0
	period_minutes = 745.0


func advance(delta: float) -> void:
	if mode == 3:
		phase = fposmod(phase + delta * 360.0 / (period_minutes * 60.0), 360.0)


func flow_fraction() -> float:
	match mode:
		1:
			return 1.0
		2:
			return -1.0
		3:
			return sin(deg_to_rad(phase))
		_:
			return 0.0


func flood_direction(at: Vector2) -> Vector2:
	if location_index == 0:
		return Vector2.UP
	# The Seaway feeds the northern and southern arms of the lagoon.
	# Away from the inlet these run approximately north/south, including
	# the Shearwater channel around Crab Island.
	var southward := smoothstep(-2450.0, -1800.0, at.y)
	var along := Vector2.UP.lerp(Vector2.DOWN, southward)
	var inlet := (1.0 - smoothstep(100.0, 600.0, absf(at.y + 2125.0))) * smoothstep(-1150.0, -350.0, at.x)
	var direction := along.lerp(Vector2.LEFT, inlet)
	return direction.normalized() if direction.length_squared() > 0.01 else Vector2.LEFT


func velocity_at(at: Vector2, depth: float) -> Vector2:
	var fraction := flow_fraction()
	if is_zero_approx(fraction) or is_zero_approx(peak_knots):
		return Vector2.ZERO
	# Slow over exposed shoals and shallow margins. The open ocean east
	# of the barrier island has much weaker lagoon-driven tidal flow.
	var channel := smoothstep(0.12, 2.5, depth)
	var lagoon := 1.0
	if location_index > 0:
		var inlet := 1.0 - smoothstep(100.0, 550.0, absf(at.y + 2125.0))
		lagoon = maxf(1.0 - smoothstep(-650.0, 250.0, at.x), inlet * (1.0 - smoothstep(300.0, 1400.0, at.x)))
	return flood_direction(at) * (peak_knots / KNOTS_PER_MPS * fraction * channel * lagoon)


func set_location(index: int) -> void:
	saved_locations[location_index] = _values()
	location_index = clampi(index, 0, SECTIONS.size() - 1)
	if saved_locations.has(location_index):
		_apply(saved_locations[location_index])
	else:
		load_preferences()


func _values() -> Dictionary:
	return {"mode": mode, "peak": peak_knots, "phase": phase, "period": period_minutes}


func _apply(values: Dictionary) -> void:
	mode = clampi(int(values.get("mode", mode)), 0, MODES.size() - 1)
	peak_knots = clampf(float(values.get("peak", peak_knots)), PEAK_OPTION.min, PEAK_OPTION.max)
	phase = fposmod(float(values.get("phase", phase)), 360.0)
	period_minutes = clampf(float(values.get("period", period_minutes)), PERIOD_OPTION.min, PERIOD_OPTION.max)


func load_preferences() -> void:
	restore_defaults()
	var config := ConfigFile.new()
	if config.load(preference_path) == OK:
		var values := _values()
		for key in values:
			var saved: Variant = config.get_value(SECTIONS[location_index], key, values[key])
			if (saved is int or saved is float) and is_finite(float(saved)):
				values[key] = saved
		_apply(values)


func save_preferences() -> Error:
	var config := ConfigFile.new()
	config.load(preference_path)
	var values := _values()
	for key in values:
		config.set_value(SECTIONS[location_index], key, values[key])
	return config.save(preference_path)
