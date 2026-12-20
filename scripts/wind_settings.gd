extends RefCounted
## True wind bearings measured clockwise from north (the bay's main shore).

const PATH := "user://windrush_wind.cfg"
const DEFAULT_BEARING := 315.0
const PRESETS: Array[String] = [
	"Offshore", "Port cross-offshore", "Port side-shore", "Port cross-onshore",
	"Onshore", "Starboard cross-onshore", "Starboard side-shore", "Starboard cross-offshore",
]
const BEARING_OPTION := {"label": "Wind from (bearing)", "min": 0.0, "max": 359.0, "step": 1.0}

var bearing := DEFAULT_BEARING
var preference_path := PATH


static func direction_for_bearing(degrees: float) -> Vector2:
	return Vector2.UP.rotated(deg_to_rad(degrees))


func direction() -> Vector2:
	return direction_for_bearing(bearing)


func nearest_preset() -> int:
	return posmod(roundi(bearing / 45.0), PRESETS.size())


func select_preset(index: int) -> void:
	if index >= 0 and index < PRESETS.size():
		bearing = float(index) * 45.0


func set_bearing(value: float) -> void:
	if is_finite(value):
		bearing = fposmod(value, 360.0)


func restore_defaults() -> void:
	bearing = DEFAULT_BEARING


func load_preferences() -> void:
	restore_defaults()
	var config := ConfigFile.new()
	if config.load(preference_path) != OK:
		return
	var saved: Variant = config.get_value("wind", "bearing", DEFAULT_BEARING)
	if saved is float or saved is int:
		set_bearing(float(saved))


func save_preferences() -> Error:
	var config := ConfigFile.new()
	config.set_value("wind", "bearing", bearing)
	return config.save(preference_path)
