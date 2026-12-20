extends RefCounted

const PATH := "user://windrush_controls.cfg"
const DEFAULT_KEYS := {
	"steer_left": KEY_LEFT,
	"steer_right": KEY_RIGHT,
	"sheet_in": KEY_S,
	"sheet_out": KEY_W,
	"restart": KEY_R,
	"auto_trim": KEY_A,
	"jump": KEY_SPACE,
}
const ARROW_KEYS := {
	"steer_left": KEY_LEFT,
	"steer_right": KEY_RIGHT,
	"sheet_in": KEY_DOWN,
	"sheet_out": KEY_UP,
}

const GYBE_OPTIONS := {
	"entry_angle": {"label": "Gybe entry angle", "default": 150.0, "min": 90.0, "max": 165.0, "step": 1.0},
	"turn_rate": {"label": "Minimum turn rate", "default": 0.45, "min": 0.05, "max": 1.10, "step": 0.05},
}

const AUDIO_STYLES := {
	"open_water": "Open water",
	"onboard": "Onboard",
	"board_spray": "Board & spray",
}
const AUDIO_OPTIONS := {
	"wind_volume": {"label": "Wind", "default": 1.0, "min": 0.0, "max": 1.5, "step": 0.05},
	"water_volume": {"label": "Water and spray", "default": 1.0, "min": 0.0, "max": 1.5, "step": 0.05},
	"impact_volume": {"label": "Board impacts", "default": 1.0, "min": 0.0, "max": 1.5, "step": 0.05},
}
const DEFAULT_AUDIO_STYLE := "open_water"
const RIDER_OUTFITS := {
	"rashguard_leggings": "Rashguard & leggings",
	"boardshorts": "Boardshorts",
	"rashguard_shorts": "Rashguard & boardshorts",
	"wetsuit": "Full wetsuit",
}
const DEFAULT_RIDER_OUTFIT := "rashguard_leggings"
const RIG_TYPES := {"freeride": "Freeride"}
const RIG_COLOURS := {
	"blue": "Blue",
	"green": "Green",
	"yellow": "Yellow",
	"red": "Red",
}
const DEFAULT_RIG_TYPE := "freeride"
const DEFAULT_RIG_COLOUR := "blue"

var rig_type := DEFAULT_RIG_TYPE
var rig_colour := DEFAULT_RIG_COLOUR

var rider_outfit := DEFAULT_RIDER_OUTFIT
var rider_cap := true

var audio_style := DEFAULT_AUDIO_STYLE
var audio_values: Dictionary = default_audio_values()
var gybe_values: Dictionary = default_gybe_values()
var keys: Dictionary = DEFAULT_KEYS.duplicate()
var steer_axis := JOY_AXIS_LEFT_X
var trim_axis := JOY_AXIS_TRIGGER_RIGHT
var auto_trim_enabled := false
var preference_path := PATH


static func default_gybe_values() -> Dictionary:
	var defaults := {}
	for key in GYBE_OPTIONS:
		defaults[key] = GYBE_OPTIONS[key].default
	return defaults


func set_gybe_value(key: String, value: float) -> void:
	if not GYBE_OPTIONS.has(key) or not is_finite(value):
		return
	var option: Dictionary = GYBE_OPTIONS[key]
	gybe_values[key] = clampf(value, option.min, option.max)


func restore_gybe_defaults() -> void:
	gybe_values = default_gybe_values()


static func default_audio_values() -> Dictionary:
	var defaults := {}
	for key in AUDIO_OPTIONS:
		defaults[key] = AUDIO_OPTIONS[key].default
	return defaults


func set_audio_style(style: String) -> void:
	if AUDIO_STYLES.has(style):
		audio_style = style


func set_audio_value(key: String, value: float) -> void:
	if not AUDIO_OPTIONS.has(key) or not is_finite(value):
		return
	var option: Dictionary = AUDIO_OPTIONS[key]
	audio_values[key] = clampf(value, option.min, option.max)


func restore_audio_defaults() -> void:
	audio_style = DEFAULT_AUDIO_STYLE
	audio_values = default_audio_values()


func set_rider_outfit(outfit: String) -> void:
	if RIDER_OUTFITS.has(outfit):
		rider_outfit = outfit


func restore_rider_defaults() -> void:
	rider_outfit = DEFAULT_RIDER_OUTFIT
	rider_cap = true


func set_rig_type(type: String) -> void:
	if RIG_TYPES.has(type):
		rig_type = type


func set_rig_colour(colour: String) -> void:
	if RIG_COLOURS.has(colour):
		rig_colour = colour


func restore_rig_defaults() -> void:
	rig_type = DEFAULT_RIG_TYPE
	rig_colour = DEFAULT_RIG_COLOUR


func restore_defaults() -> void:
	keys = DEFAULT_KEYS.duplicate()
	steer_axis = JOY_AXIS_LEFT_X
	trim_axis = JOY_AXIS_TRIGGER_RIGHT
	auto_trim_enabled = false
	apply()


func load_preferences(path: String = "") -> void:
	restore_gybe_defaults()
	restore_audio_defaults()
	restore_rider_defaults()
	restore_rig_defaults()
	var config := ConfigFile.new()
	if config.load(preference_path if path.is_empty() else path) == OK:
		var legacy := not config.has_section_key("keyboard", "auto_trim")
		var legacy_default_steering := legacy and int(config.get_value("keyboard", "steer_left", KEY_A)) == KEY_A and int(config.get_value("keyboard", "steer_right", KEY_D)) == KEY_D
		for action in DEFAULT_KEYS:
			var code := int(config.get_value("keyboard", action, DEFAULT_KEYS[action]))
			if legacy and action != "auto_trim" and (code == KEY_A or (legacy_default_steering and action in ["steer_left", "steer_right"])):
				continue
			assign_key(action, code)
		auto_trim_enabled = bool(config.get_value("gameplay", "auto_trim", false))
		for key in GYBE_OPTIONS:
			var value: Variant = config.get_value("gybe", key, GYBE_OPTIONS[key].default)
			if value is float or value is int:
				set_gybe_value(key, float(value))
		set_audio_style(str(config.get_value("audio", "style", DEFAULT_AUDIO_STYLE)))
		for key in AUDIO_OPTIONS:
			var value: Variant = config.get_value("audio", key, AUDIO_OPTIONS[key].default)
			if value is float or value is int:
				set_audio_value(key, float(value))
		set_rider_outfit(str(config.get_value("rider", "outfit", DEFAULT_RIDER_OUTFIT)))
		rider_cap = bool(config.get_value("rider", "cap", true))
		set_rig_type(str(config.get_value("rig", "type", DEFAULT_RIG_TYPE)))
		set_rig_colour(str(config.get_value("rig", "colour", DEFAULT_RIG_COLOUR)))
		var saved_steer := int(config.get_value("gamepad", "steer_axis", JOY_AXIS_LEFT_X))
		var saved_trim := int(config.get_value("gamepad", "trim_axis", JOY_AXIS_TRIGGER_RIGHT))
		if saved_steer in [JOY_AXIS_LEFT_X, JOY_AXIS_RIGHT_X]:
			steer_axis = saved_steer
		if saved_trim in [JOY_AXIS_TRIGGER_RIGHT, JOY_AXIS_TRIGGER_LEFT]:
			trim_axis = saved_trim
	apply()


func save_preferences(path: String = "") -> Error:
	var config := ConfigFile.new()
	for action in keys:
		config.set_value("keyboard", action, keys[action])
	config.set_value("gamepad", "steer_axis", steer_axis)
	config.set_value("gamepad", "trim_axis", trim_axis)
	config.set_value("gameplay", "auto_trim", auto_trim_enabled)
	for key in gybe_values:
		config.set_value("gybe", key, gybe_values[key])
	config.set_value("audio", "style", audio_style)
	for key in audio_values:
		config.set_value("audio", key, audio_values[key])
	config.set_value("rider", "outfit", rider_outfit)
	config.set_value("rider", "cap", rider_cap)
	config.set_value("rig", "type", rig_type)
	config.set_value("rig", "colour", rig_colour)
	return config.save(preference_path if path.is_empty() else path)


func assign_key(action: String, code: Key) -> bool:
	if not keys.has(action) or code in [KEY_NONE, KEY_ESCAPE, KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META, KEY_TAB, KEY_ENTER]:
		return false
	if code == KEY_SPACE and action != "jump":
		return false
	# The arrow keys are permanent accessible alternatives to the primary keys.
	if code in ARROW_KEYS.values() and code != ARROW_KEYS.get(action, KEY_NONE):
		return false
	for other in keys:
		if other != action and keys[other] == code:
			var old_key: Key = keys[action]
			if old_key == KEY_SPACE and other != "jump":
				return false
			if old_key in ARROW_KEYS.values() and old_key != ARROW_KEYS.get(other, KEY_NONE):
				return false
			keys[other] = old_key
			break
	keys[action] = code
	return true


func apply() -> void:
	for action in keys:
		Input.action_release(action)
		for event in InputMap.action_get_events(action):
			if event is InputEventKey or event is InputEventJoypadMotion:
				InputMap.action_erase_event(action, event)
		_add_key(action, keys[action])
		if ARROW_KEYS.has(action) and ARROW_KEYS[action] != keys[action]:
			_add_key(action, ARROW_KEYS[action])
		if action == "steer_left" or action == "steer_right":
			var stick := InputEventJoypadMotion.new()
			stick.axis = steer_axis
			stick.axis_value = -1.0 if action == "steer_left" else 1.0
			InputMap.action_add_event(action, stick)


func _add_key(action: String, code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	InputMap.action_add_event(action, event)


func key_label(action: String) -> String:
	return OS.get_keycode_string(keys[action])


func stick_label() -> String:
	return "Left stick" if steer_axis == JOY_AXIS_LEFT_X else "Right stick"


func trigger_label() -> String:
	return "R2" if trim_axis == JOY_AXIS_TRIGGER_RIGHT else "L2"
