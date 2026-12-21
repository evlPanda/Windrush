extends RefCounted
## True wind bearings measured clockwise from geographic north.

const PATH := "user://windrush_wind.cfg"
const DEFAULT_BEARING := 315.0
const BROADWATER_BEARING := 45.0
const SHEARWATER_BEARING := 180.0
const SHEARWATER_SPEED_KNOTS := 20.0
const KNOTS_PER_MPS := 1.94384
const DEFAULT_SPEED_MPS := 9.0
const DEFAULT_SPEED_KNOTS := DEFAULT_SPEED_MPS * KNOTS_PER_MPS
const BROADWATER_SPEED_KNOTS := 17.0
const PRESETS: Array[String] = [
	"Offshore", "Port cross-offshore", "Port side-shore", "Port cross-onshore",
	"Onshore", "Starboard cross-onshore", "Starboard side-shore", "Starboard cross-offshore",
]
const BEARING_OPTION := {"label": "Wind from (bearing)", "min": 0.0, "max": 359.0, "step": 1.0}

const SPEED_OPTION := {"label": "Mean wind speed", "min": 10.0, "max": 50.0, "step": 1.0}
const SHADOW_OPTION := {"label": "Wind shadow strength", "min": 0.0, "max": 100.0, "step": 5.0}
const GUST_OPTIONS := {
	"strength": {"label": "Peak gust above mean", "default": 30.0, "min": 0.0, "max": 60.0, "step": 1.0, "unit": "%"},
	"lull": {"label": "Lull below mean", "default": 18.0, "min": 0.0, "max": 50.0, "step": 1.0, "unit": "%"},
	"duration": {"label": "Typical gust duration", "default": 4.0, "min": 2.0, "max": 12.0, "step": 0.5, "unit": "s"},
	"spacing": {"label": "Typical gust spacing", "default": 14.0, "min": 8.0, "max": 35.0, "step": 1.0, "unit": "s"},
	"shift": {"label": "Direction variation", "default": 8.0, "min": 0.0, "max": 20.0, "step": 1.0, "unit": "°"},
}

var bearing := DEFAULT_BEARING
var speed_knots := DEFAULT_SPEED_KNOTS
var gusts_enabled := true
var wind_shadows_enabled := true
var shadow_strength := 85.0
var gust_values := default_gusts()
var location_index := 0
var coast_rotation := 0.0
var preference_path := PATH


static func direction_for_bearing(degrees: float) -> Vector2:
	return Vector2.UP.rotated(deg_to_rad(degrees))


func direction() -> Vector2:
	return direction_for_bearing(bearing)


func nearest_preset() -> int:
	return posmod(roundi((bearing - coast_rotation) / 45.0), PRESETS.size())


func select_preset(index: int) -> void:
	if index >= 0 and index < PRESETS.size():
		set_bearing(float(index) * 45.0 + coast_rotation)


func set_bearing(value: float) -> void:
	if is_finite(value):
		bearing = fposmod(value, 360.0)


func set_speed(value: float) -> void:
	if is_finite(value):
		speed_knots = clampf(value, SPEED_OPTION.min, SPEED_OPTION.max)


func speed_mps() -> float:
	return speed_knots / KNOTS_PER_MPS


static func default_gusts() -> Dictionary:
	var values := {}
	for key in GUST_OPTIONS:
		values[key] = GUST_OPTIONS[key].default
	return values


func set_gust(key: String, value: float) -> void:
	if GUST_OPTIONS.has(key) and is_finite(value):
		var option: Dictionary = GUST_OPTIONS[key]
		gust_values[key] = clampf(value, option.min, option.max)


func set_shadow_strength(value: float) -> void:
	if is_finite(value):
		shadow_strength = clampf(value, 0.0, 100.0)


func set_location(index: int) -> void:
	location_index = index
	coast_rotation = -90.0 if index > 0 else 0.0
	load_preferences()


func _section() -> String:
	return ["wind", "broadwater_wind", "shearwater_wind"][location_index]


func restore_defaults() -> void:
	bearing = [DEFAULT_BEARING, BROADWATER_BEARING, SHEARWATER_BEARING][location_index]
	speed_knots = [DEFAULT_SPEED_KNOTS, BROADWATER_SPEED_KNOTS, SHEARWATER_SPEED_KNOTS][location_index]
	gusts_enabled = true
	wind_shadows_enabled = true
	shadow_strength = 85.0
	gust_values = default_gusts()


func load_preferences() -> void:
	restore_defaults()
	var config := ConfigFile.new()
	if config.load(preference_path) != OK:
		return
	var saved: Variant = config.get_value(_section(), "bearing", bearing)
	if saved is float or saved is int:
		set_bearing(float(saved))
	var saved_speed: Variant = config.get_value(_section(), "speed_knots", speed_knots)
	if saved_speed is float or saved_speed is int:
		set_speed(float(saved_speed))
	gusts_enabled = bool(config.get_value(_section(), "gusts_enabled", true))
	wind_shadows_enabled = bool(config.get_value(_section(), "wind_shadows_enabled", true))
	set_shadow_strength(float(config.get_value(_section(), "shadow_strength", 85.0)))
	for key in GUST_OPTIONS:
		var saved_gust: Variant = config.get_value(_section(), "gust_" + key, gust_values[key])
		if saved_gust is float or saved_gust is int:
			set_gust(key, float(saved_gust))


func save_preferences() -> Error:
	var config := ConfigFile.new()
	config.load(preference_path)
	config.set_value(_section(), "bearing", bearing)
	config.set_value(_section(), "speed_knots", speed_knots)
	config.set_value(_section(), "gusts_enabled", gusts_enabled)
	config.set_value(_section(), "wind_shadows_enabled", wind_shadows_enabled)
	config.set_value(_section(), "shadow_strength", shadow_strength)
	for key in GUST_OPTIONS:
		config.set_value(_section(), "gust_" + key, gust_values[key])
	return config.save(preference_path)
