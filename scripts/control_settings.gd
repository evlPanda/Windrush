extends RefCounted

const DEFAULT_OTHER_SAILORS := 4
const MAX_OTHER_SAILORS := 12

const PATH := "user://windrush_controls.cfg"
const DEFAULT_KEYS := {
	"steer_left": KEY_LEFT,
	"steer_right": KEY_RIGHT,
	"sheet_in": KEY_S,
	"sheet_out": KEY_W,
	"restart": KEY_R,
	"auto_trim": KEY_A,
	"jump": KEY_SPACE,
	"zoom_in": KEY_Z,
	"zoom_out": KEY_X,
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

const SURF_CAMERA_OPTIONS := {
	"angle": {"label": "Shore-side angle", "default": 90.0, "min": 30.0, "max": 150.0, "step": 1.0, "unit": "°"},
	"distance": {"label": "Distance", "default": 12.0, "min": 5.0, "max": 25.0, "step": 0.5, "unit": "m"},
	"height": {"label": "Height", "default": 4.0, "min": 0.8, "max": 12.0, "step": 0.2, "unit": "m"},
	"fov": {"label": "Field of view", "default": 52.0, "min": 35.0, "max": 75.0, "step": 1.0, "unit": "°"},
	"look_ahead": {"label": "Look ahead", "default": 1.5, "min": 0.0, "max": 5.0, "step": 0.25, "unit": "m"},
	"face_angle": {"label": "Minimum face slope", "default": 4.0, "min": 1.0, "max": 18.0, "step": 0.5, "unit": "°"},
	"speed_match": {"label": "Wave speed tolerance", "default": 7.0, "min": 1.0, "max": 15.0, "step": 0.5, "unit": "kn"},
	"min_speed": {"label": "Minimum board speed", "default": 7.0, "min": 3.0, "max": 20.0, "step": 0.5, "unit": "kn"},
	"engage_delay": {"label": "Engage delay", "default": 0.35, "min": 0.05, "max": 1.5, "step": 0.05, "unit": "s"},
	"release_delay": {"label": "Release delay", "default": 1.0, "min": 0.2, "max": 3.0, "step": 0.1, "unit": "s"},
	"transition_time": {"label": "Camera transition", "default": 0.65, "min": 0.15, "max": 2.0, "step": 0.05, "unit": "s"},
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
var other_sailors := DEFAULT_OTHER_SAILORS
var render_scale := 1.0
var surf_camera_enabled := true
var surf_camera_values: Dictionary = default_surf_camera_values()
var preference_path := PATH


static func default_surf_camera_values() -> Dictionary:
	var defaults := {}
	for key in SURF_CAMERA_OPTIONS:
		defaults[key] = SURF_CAMERA_OPTIONS[key].default
	return defaults


func set_surf_camera_value(key: String, value: float) -> void:
	if SURF_CAMERA_OPTIONS.has(key) and is_finite(value):
		var option: Dictionary = SURF_CAMERA_OPTIONS[key]
		surf_camera_values[key] = clampf(value, option.min, option.max)


func set_other_sailors(count: int) -> void:
	other_sailors = clampi(count, 0, MAX_OTHER_SAILORS)


func set_render_scale(value: float) -> void:
	if is_finite(value):
		render_scale = clampf(value, 0.5, 1.0)


func restore_surf_camera_defaults() -> void:
	surf_camera_enabled = true
	surf_camera_values = default_surf_camera_values()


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
	restore_surf_camera_defaults()
	other_sailors = DEFAULT_OTHER_SAILORS
	render_scale = 1.0
	var config := ConfigFile.new()
	if config.load(preference_path if path.is_empty() else path) == OK:
		_prepare_zoom_bindings(config)
		var legacy := not config.has_section_key("keyboard", "auto_trim")
		var legacy_default_steering := legacy and int(config.get_value("keyboard", "steer_left", KEY_A)) == KEY_A and int(config.get_value("keyboard", "steer_right", KEY_D)) == KEY_D
		for action in DEFAULT_KEYS:
			if action in ["zoom_in", "zoom_out"] and not config.has_section_key("keyboard", action):
				continue
			var code := int(config.get_value("keyboard", action, DEFAULT_KEYS[action]))
			if legacy and action != "auto_trim" and (code == KEY_A or (legacy_default_steering and action in ["steer_left", "steer_right"])):
				continue
			assign_key(action, code)
		auto_trim_enabled = bool(config.get_value("gameplay", "auto_trim", false))
		set_other_sailors(int(config.get_value("gameplay", "other_sailors", DEFAULT_OTHER_SAILORS)))
		set_render_scale(float(config.get_value("graphics", "render_scale", 1.0)))
		surf_camera_enabled = bool(config.get_value("surf_camera", "enabled", true))
		for key in SURF_CAMERA_OPTIONS:
			var value: Variant = config.get_value("surf_camera", key, SURF_CAMERA_OPTIONS[key].default)
			if value is float or value is int:
				set_surf_camera_value(key, float(value))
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


func _prepare_zoom_bindings(config: ConfigFile) -> void:
	# A pre-zoom configuration may already use Z or X for sailing. Keep
	# those saved controls and pick a free default for the new camera action.
	var saved_sailing_keys: Array[int] = []
	for action in DEFAULT_KEYS:
		if action not in ["zoom_in", "zoom_out"]:
			saved_sailing_keys.append(int(config.get_value("keyboard", action, DEFAULT_KEYS[action])))
	for action in ["zoom_in", "zoom_out"]:
		if keys[action] not in saved_sailing_keys:
			continue
		for candidate in [KEY_C, KEY_V, KEY_B, KEY_N, KEY_M, KEY_J, KEY_K, KEY_L]:
			if candidate not in saved_sailing_keys and candidate not in keys.values():
				keys[action] = candidate
				break


func save_preferences(path: String = "") -> Error:
	var config := ConfigFile.new()
	for action in keys:
		config.set_value("keyboard", action, keys[action])
	config.set_value("gamepad", "steer_axis", steer_axis)
	config.set_value("gamepad", "trim_axis", trim_axis)
	config.set_value("gameplay", "auto_trim", auto_trim_enabled)
	config.set_value("gameplay", "other_sailors", other_sailors)
	config.set_value("graphics", "render_scale", render_scale)
	config.set_value("surf_camera", "enabled", surf_camera_enabled)
	for key in surf_camera_values:
		config.set_value("surf_camera", key, surf_camera_values[key])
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
