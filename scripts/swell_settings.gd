extends RefCounted
## User-facing sea conditions. Values are stored separately from input bindings.

const PATH := "user://windrush_swell.cfg"
const BEARING_OPTION := {"label": "Swell from (bearing)", "min": 0.0, "max": 359.0, "step": 1.0}
const COMPASS_POINTS: Array[String] = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
const DIRECTION_PRESETS: Array[String] = ["North", "North-east", "East", "South-east", "South", "South-west", "West", "North-west", "Custom"]
const OPTIONS := {
	"swell_height": {"label": "Swell height", "default": 0.92, "min": 0.0, "max": 2.40, "step": 0.02, "unit": "m"},
	"swell_length": {"label": "Offshore wavelength", "default": 20.0, "min": 12.0, "max": 200.0, "step": 1.0, "unit": "m"},
	"swell_direction": {"label": "Swell direction offset", "default": 0.0, "min": -180.0, "max": 180.0, "step": 1.0, "unit": "°"},
	"swell_spread": {"label": "Directional spread", "default": 2.5, "min": 0.0, "max": 20.0, "step": 0.5, "unit": "°"},
	"tide": {"label": "Tidal height", "default": 0.0, "min": -0.6, "max": 1.2, "step": 0.1, "unit": "m"},
	"swell_sets": {"label": "Wave set variation", "default": 1.0, "min": 0.0, "max": 1.50, "step": 0.05, "unit": "×"},
	"crest_sharpness": {"label": "Crest sharpness", "default": 1.0, "min": 0.0, "max": 1.25, "step": 0.05, "unit": "×"},
	"breaking_crests": {"label": "Spilling crests", "default": 1.0, "min": 0.0, "max": 1.5, "step": 0.05, "unit": "×"},
	"plunging_breakers": {"label": "Plunging barrels", "default": 1.0, "min": 0.0, "max": 1.5, "step": 0.05, "unit": "×"},
	"break_energy_loss": {"label": "Breaking energy loss", "default": 90.0, "min": 0.0, "max": 100.0, "step": 5.0, "unit": "%"},
	"shore_breakers": {"label": "Shorebreak", "default": 1.0, "min": 0.0, "max": 1.5, "step": 0.05, "unit": "×"},
	"chop_height": {"label": "Chop height", "default": 0.15, "min": 0.0, "max": 0.45, "step": 0.01, "unit": "m"},
	"chop_length": {"label": "Chop wavelength", "default": 8.5, "min": 6.5, "max": 14.0, "step": 0.5, "unit": "m"},
	"chop_spread": {"label": "Chop spread", "default": 3.5, "min": 0.0, "max": 30.0, "step": 0.5, "unit": "°"},
	"whitecap_density": {"label": "Wind whitecaps", "default": 1.0, "min": 0.0, "max": 2.5, "step": 0.05, "unit": "×"},
	"surface_roughness": {"label": "Surface roughness", "default": 1.0, "min": 0.0, "max": 2.0, "step": 0.05, "unit": "×"},
	"surf_effect": {"label": "Surfing assistance", "default": 2.0, "min": 0.0, "max": 3.0, "step": 0.1, "unit": "×"},
}

var values: Dictionary = default_values()
var shearwater := false
var bay_values: Dictionary = {}
var shearwater_values: Dictionary = {}
var preference_path := PATH


static func default_values() -> Dictionary:
	var defaults := {}
	for key in OPTIONS:
		defaults[key] = OPTIONS[key].default
	return defaults


static func default_from_bearing(location_index: int) -> float:
	return 90.0 if location_index == 1 else 180.0


func direction_bearing(location_index: int) -> float:
	# Saved values use the original map-relative offset. Present a true
	# compass bearing while preserving existing saved sea conditions.
	return fposmod(default_from_bearing(location_index) + float(values.swell_direction), 360.0)


func set_direction_bearing(bearing: float, location_index: int) -> void:
	if is_finite(bearing):
		set_value("swell_direction", wrapf(bearing - default_from_bearing(location_index), -180.0, 180.0))


func set_value(key: String, value: float) -> void:
	if not OPTIONS.has(key) or not is_finite(value):
		return
	var option: Dictionary = OPTIONS[key]
	values[key] = clampf(value, option.min, option.max)


func set_location(index: int) -> void:
	var selected := index == 2
	if shearwater == selected:
		return
	if shearwater:
		shearwater_values = values.duplicate()
	else:
		bay_values = values.duplicate()
	shearwater = selected
	var previous := shearwater_values if shearwater else bay_values
	if previous.is_empty():
		load_preferences()
	else:
		values = previous.duplicate()


func _section() -> String:
	return "shearwater_swell" if shearwater else "swell"


func restore_defaults() -> void:
	values = default_values()
	if shearwater:
		values["swell_height"] = 1.0


func load_preferences(path: String = "") -> void:
	restore_defaults()
	var config := ConfigFile.new()
	if config.load(preference_path if path.is_empty() else path) != OK:
		return
	for key in OPTIONS:
		var value: Variant = config.get_value(_section(), key, values[key])
		if value is float or value is int:
			set_value(key, float(value))


func save_preferences(path: String = "") -> Error:
	var config := ConfigFile.new()
	config.load(preference_path if path.is_empty() else path)
	for key in values:
		config.set_value(_section(), key, values[key])
	return config.save(preference_path if path.is_empty() else path)


func formatted(key: String) -> String:
	var unit: String = OPTIONS[key].unit
	if unit == "°":
		return "%.1f°" % values[key]
	if unit == "m":
		return "%.2f m" % values[key]
	if unit == "%":
		return "%.0f%%" % values[key]
	return "%.2f×" % values[key]
