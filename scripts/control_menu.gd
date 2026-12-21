extends Control

const Settings = preload("res://scripts/control_settings.gd")
const SwellSettings = preload("res://scripts/swell_settings.gd")
const Sailing = preload("res://scripts/sailing.gd")
const WindSettings = preload("res://scripts/wind_settings.gd")
const TideSettings = preload("res://scripts/tide_settings.gd")
const SolarClock = preload("res://scripts/solar_clock.gd")
const Bathymetry = preload("res://scripts/bathymetry.gd")

signal resume_requested
signal swell_changed
signal wind_changed
signal time_changed
signal auto_trim_toggled(enabled: bool)
signal rider_changed
signal rig_changed
signal location_changed(index: int)
signal sailors_changed
signal tide_changed

var settings: Settings
var swell_settings: SwellSettings
var wind_settings: WindSettings
var tide_settings: TideSettings
var tide_mode_picker: OptionButton
var tide_sliders: Dictionary = {}
var tide_readouts: Dictionary = {}
var tide_summary: Label
var solar_clock: SolarClock
var date_fields: Dictionary = {}
var time_slider: HSlider
var time_readout: Label
var clock_rate_picker: OptionButton
var sun_readout: Label
var sailors_slider: HSlider
var sailors_readout: Label
var render_scale_slider: HSlider
var render_scale_readout: Label
var location_picker: OptionButton
var location_preview: TextureRect
var location_map_caption: Label
var location_description: Label
var location_index := 0
var wind_picker: OptionButton
var wind_slider: HSlider
var wind_speed_slider: HSlider
var wind_speed_readout: Label
var gust_toggle: CheckButton
var shadow_toggle: CheckButton
var shadow_slider: HSlider
var shadow_readout: Label
var gust_sliders: Dictionary = {}
var gust_readouts: Dictionary = {}
var wind_readout: Label
var wind_compass: Label
var waiting := ""
var binding_buttons: Dictionary = {}
var stick_picker: OptionButton
var trigger_picker: OptionButton
var status: Label
var resume_button: Button
var tabs: TabContainer
var swell_sliders: Dictionary = {}
var swell_readouts: Dictionary = {}
var swell_summary: Label
var swell_direction_picker: OptionButton
var gybe_sliders: Dictionary = {}
var gybe_readouts: Dictionary = {}
var auto_trim_toggle: CheckButton
var audio_style_picker: OptionButton
var audio_style_note: Label
var audio_sliders: Dictionary = {}
var audio_readouts: Dictionary = {}
var outfit_picker: OptionButton
var cap_toggle: CheckButton
var rig_type_picker: OptionButton
var rig_colour_picker: OptionButton
var surf_camera_toggle: CheckButton
var surf_camera_sliders: Dictionary = {}
var surf_camera_readouts: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.01, 0.09, 0.12, 0.55)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 625
	var background := StyleBoxFlat.new()
	background.bg_color = Color("0b303e")
	background.border_color = Color("458b8e")
	background.set_border_width_all(1)
	background.set_corner_radius_all(18)
	background.content_margin_left = 26
	background.content_margin_right = 26
	background.content_margin_top = 22
	background.content_margin_bottom = 22
	panel.add_theme_stylebox_override("panel", background)
	center.add_child(panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 7)
	panel.add_child(layout)
	var heading := _label("Options", 29)
	layout.add_child(heading)
	tabs = TabContainer.new()
	layout.add_child(tabs)
	var controls_scroll := ScrollContainer.new()
	controls_scroll.name = "Controls"
	controls_scroll.custom_minimum_size.y = 410
	controls_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(controls_scroll)
	var controls_page := VBoxContainer.new()
	controls_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls_page.add_theme_constant_override("separation", 7)
	controls_scroll.add_child(controls_page)
	_build_controls_page(controls_page)
	var swell_scroll := ScrollContainer.new()
	swell_scroll.name = "Swell"
	swell_scroll.custom_minimum_size.y = 410
	swell_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(swell_scroll)
	var swell_page := VBoxContainer.new()
	swell_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	swell_page.add_theme_constant_override("separation", 4)
	swell_scroll.add_child(swell_page)
	_build_swell_page(swell_page)
	var gybe_page := VBoxContainer.new()
	gybe_page.name = "Gybe"
	gybe_page.add_theme_constant_override("separation", 10)
	tabs.add_child(gybe_page)
	_build_gybe_page(gybe_page)
	var audio_page := VBoxContainer.new()
	audio_page.name = "Audio"
	audio_page.add_theme_constant_override("separation", 10)
	tabs.add_child(audio_page)
	_build_audio_page(audio_page)
	var rider_page := VBoxContainer.new()
	rider_page.name = "Rider"
	rider_page.add_theme_constant_override("separation", 10)
	tabs.add_child(rider_page)
	_build_rider_page(rider_page)
	var rig_page := VBoxContainer.new()
	rig_page.name = "Rig"
	rig_page.add_theme_constant_override("separation", 10)
	tabs.add_child(rig_page)
	_build_rig_page(rig_page)
	var wind_scroll := ScrollContainer.new()
	wind_scroll.name = "Wind"
	wind_scroll.custom_minimum_size.y = 410
	wind_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(wind_scroll)
	var wind_page := VBoxContainer.new()
	wind_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wind_page.add_theme_constant_override("separation", 10)
	wind_scroll.add_child(wind_page)
	_build_wind_page(wind_page)
	var location_page := VBoxContainer.new()
	location_page.name = "Location"
	location_page.add_theme_constant_override("separation", 10)
	tabs.add_child(location_page)
	_build_location_page(location_page)
	var time_page := VBoxContainer.new()
	time_page.name = "Time"
	time_page.add_theme_constant_override("separation", 10)
	tabs.add_child(time_page)
	_build_time_page(time_page)
	var camera_scroll := ScrollContainer.new()
	camera_scroll.name = "Camera"
	camera_scroll.custom_minimum_size.y = 410
	camera_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(camera_scroll)
	var camera_page := VBoxContainer.new()
	camera_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	camera_page.add_theme_constant_override("separation", 7)
	camera_scroll.add_child(camera_page)
	_build_camera_page(camera_page)
	var tide_page := VBoxContainer.new()
	tide_page.name = "Tide"
	tide_page.add_theme_constant_override("separation", 10)
	tabs.add_child(tide_page)
	_build_tide_page(tide_page)
	var graphics_page := VBoxContainer.new()
	graphics_page.name = "Graphics"
	graphics_page.add_theme_constant_override("separation", 10)
	tabs.add_child(graphics_page)
	_build_graphics_page(graphics_page)
	status = _label("", 14)
	status.modulate = Color("ffd16e")
	status.custom_minimum_size.y = 22
	layout.add_child(status)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	layout.add_child(footer)
	var defaults := Button.new()
	defaults.text = "Restore defaults"
	defaults.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	defaults.pressed.connect(_restore)
	footer.add_child(defaults)
	resume_button = Button.new()
	resume_button.text = "Resume sailing"
	resume_button.custom_minimum_size = Vector2(160, 39)
	resume_button.pressed.connect(func(): resume_requested.emit())
	footer.add_child(resume_button)
	tabs.tab_changed.connect(_change_page)
	hide()


func _build_controls_page(layout: VBoxContainer) -> void:
	var subtitle := _label("Paused · choose a key to change its binding", 15)
	subtitle.modulate = Color("bdd9d9")
	layout.add_child(subtitle)
	_add_section(layout, "KEYBOARD")
	var labels := {"steer_left": "Steer left", "steer_right": "Steer right", "sheet_in": "Sheet in", "sheet_out": "Sheet out", "auto_trim": "Toggle auto trim", "jump": "Jump / pop", "restart": "Reset rider", "zoom_in": "Camera zoom in", "zoom_out": "Camera zoom out"}
	for action in labels:
		var row := _row(layout, labels[action])
		var button := Button.new()
		button.custom_minimum_size = Vector2(135, 33)
		button.pressed.connect(_begin_binding.bind(action))
		row.add_child(button)
		binding_buttons[action] = button
	var arrow_note := _label("Arrow keys are also available; ↓ sheets in, ↑ sheets out.", 13)
	arrow_note.modulate = Color("bdd9d9")
	layout.add_child(arrow_note)
	_add_section(layout, "GAMEPAD")
	stick_picker = _picker(_row(layout, "Steering stick"), ["Left stick", "Right stick"])
	stick_picker.item_selected.connect(_change_stick)
	trigger_picker = _picker(_row(layout, "Sail trim trigger"), ["R2 / right trigger", "L2 / left trigger"])
	trigger_picker.item_selected.connect(_change_trigger)
	var gamepad_note := _label("Cross (X) auto trim · Circle pop · Triangle reset · Options pause", 13)
	gamepad_note.modulate = Color("bdd9d9")
	layout.add_child(gamepad_note)
	auto_trim_toggle = CheckButton.new()
	auto_trim_toggle.text = "Automatic sail trim"
	auto_trim_toggle.toggled.connect(func(enabled: bool): auto_trim_toggled.emit(enabled))
	layout.add_child(auto_trim_toggle)


func _build_swell_page(layout: VBoxContainer) -> void:
	var subtitle := _label("Tune the sea conditions · changes apply immediately", 15)
	subtitle.modulate = Color("bdd9d9")
	layout.add_child(subtitle)
	_add_section(layout, "SWELL")
	swell_direction_picker = _picker(_row(layout, "Swell direction"), SwellSettings.DIRECTION_PRESETS)
	swell_direction_picker.set_item_disabled(8, true)
	swell_direction_picker.item_selected.connect(_change_swell_preset)
	for key in ["swell_direction", "swell_height", "swell_length", "swell_spread", "swell_sets", "crest_sharpness", "breaking_crests", "shore_breakers", "plunging_breakers", "break_energy_loss", "tide"]:
		_add_swell_slider(layout, key)
	swell_summary = _label("", 13)
	swell_summary.modulate = Color("bdd9d9")
	layout.add_child(swell_summary)
	_add_section(layout, "WIND CHOP")
	for key in ["chop_height", "chop_length", "chop_spread", "whitecap_density", "surface_roughness"]:
		_add_swell_slider(layout, key)
	_add_section(layout, "SURFING")
	_add_swell_slider(layout, "surf_effect")
	var note := _label("Heights describe the dominant waves. Sets can grow higher.", 13)
	note.modulate = Color("bdd9d9")
	layout.add_child(note)


func _build_gybe_page(layout: VBoxContainer) -> void:
	_add_section(layout, "PLANING GYBE ENTRY")
	for key in Settings.GYBE_OPTIONS:
		var row := _tuning_slider(layout, Settings.GYBE_OPTIONS[key], _change_gybe.bind(key))
		gybe_sliders[key] = row[0]
		gybe_readouts[key] = row[1]
		var description := "90° beam reach · 180° dead downwind. Higher means later." if key == "entry_angle" else "Higher requires a more decisive turn before the rear foot crosses."
		var note := _label(description, 13)
		note.modulate = Color("bdd9d9")
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		layout.add_child(note)
	var run_note := _label("The normal downwind stance still engages near dead downwind.", 13)
	run_note.modulate = Color("bdd9d9")
	layout.add_child(run_note)


func _build_audio_page(layout: VBoxContainer) -> void:
	_add_section(layout, "SOUND STYLE")
	var choices: Array[String] = []
	for label in Settings.AUDIO_STYLES.values():
		choices.append(label)
	audio_style_picker = _picker(_row(layout, "Mix"), choices)
	audio_style_picker.item_selected.connect(_change_audio_style)
	audio_style_note = _label("", 15)
	audio_style_note.modulate = Color("bdd9d9")
	audio_style_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(audio_style_note)
	_add_section(layout, "VOLUME")
	for key in Settings.AUDIO_OPTIONS:
		var row := _tuning_slider(layout, Settings.AUDIO_OPTIONS[key], _change_audio_volume.bind(key))
		audio_sliders[key] = row[0]
		audio_readouts[key] = row[1]
	var note := _label("Resume sailing to hear the mix.", 13)
	note.modulate = Color("bdd9d9")
	layout.add_child(note)


func _build_rider_page(layout: VBoxContainer) -> void:
	_add_section(layout, "RIDER APPEARANCE")
	var choices: Array[String] = []
	for label in Settings.RIDER_OUTFITS.values():
		choices.append(label)
	outfit_picker = _picker(_row(layout, "Outfit"), choices)
	outfit_picker.item_selected.connect(_change_outfit)
	cap_toggle = CheckButton.new()
	cap_toggle.text = "Wear surf cap"
	cap_toggle.toggled.connect(_change_cap)
	layout.add_child(cap_toggle)
	var note := _label("All riders wear a waist harness.", 15)
	note.modulate = Color("bdd9d9")
	layout.add_child(note)


func _build_rig_page(layout: VBoxContainer) -> void:
	_add_section(layout, "SAIL")
	var types: Array[String] = []
	for label in Settings.RIG_TYPES.values():
		types.append(label)
	rig_type_picker = _picker(_row(layout, "Sail type"), types)
	rig_type_picker.item_selected.connect(_change_rig_type)
	var colours: Array[String] = []
	for label in Settings.RIG_COLOURS.values():
		colours.append(label)
	rig_colour_picker = _picker(_row(layout, "Colour scheme"), colours)
	rig_colour_picker.item_selected.connect(_change_rig_colour)
	var note := _label("Six-batten freeride rig for powered open-water sailing.", 15)
	note.modulate = Color("bdd9d9")
	layout.add_child(note)


func _build_wind_page(layout: VBoxContainer) -> void:
	_add_section(layout, "TRUE WIND")
	wind_picker = _picker(_row(layout, "Nearest preset"), WindSettings.PRESETS)
	wind_picker.custom_minimum_size.x = 265
	wind_picker.item_selected.connect(_change_wind_preset)
	var controls := _tuning_slider(layout, WindSettings.BEARING_OPTION, _change_wind_bearing)
	wind_slider = controls[0]
	wind_readout = controls[1]
	var speed_controls := _tuning_slider(layout, WindSettings.SPEED_OPTION, _change_wind_speed)
	wind_speed_slider = speed_controls[0]
	wind_speed_readout = speed_controls[1]
	var note := _label("Bearings are measured from north. Port and starboard presets refer to the tack sailing out to sea.", 14)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 520
	note.modulate = Color("bdd9d9")
	layout.add_child(note)
	wind_compass = _label("", 14)
	wind_compass.modulate = Color("bdd9d9")
	layout.add_child(wind_compass)
	_add_section(layout, "GUSTS & LULLS")
	gust_toggle = CheckButton.new()
	gust_toggle.text = "Variable wind"
	gust_toggle.toggled.connect(_change_gust_enabled)
	layout.add_child(gust_toggle)
	for key in WindSettings.GUST_OPTIONS:
		var row := _tuning_slider(layout, WindSettings.GUST_OPTIONS[key], _change_gust.bind(key))
		gust_sliders[key] = row[0]
		gust_readouts[key] = row[1]
	var gust_note := _label("Passing puffs and lulls move downwind. Watch for dark, ruffled patches before the wind reaches you.", 14)
	gust_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gust_note.custom_minimum_size.x = 520
	gust_note.modulate = Color("bdd9d9")
	layout.add_child(gust_note)
	_add_section(layout, "WIND SHADOWS")
	shadow_toggle = CheckButton.new()
	shadow_toggle.text = "Shelter behind terrain and trees"
	shadow_toggle.toggled.connect(_change_shadow_enabled)
	layout.add_child(shadow_toggle)
	var shadow_row := _tuning_slider(layout, WindSettings.SHADOW_OPTION, _change_shadow_strength)
	shadow_slider = shadow_row[0]
	shadow_readout = shadow_row[1]
	var shadow_note := _label("Wind weakens behind obstacles and gradually recovers downwind.", 14)
	shadow_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(shadow_note)


func _build_time_page(layout: VBoxContainer) -> void:
	_add_section(layout, "LOCAL DATE & TIME")
	for key in ["year", "month", "day", "hour", "minute"]:
		var row := _row(layout, key.capitalize())
		var field := SpinBox.new()
		field.min_value = {"year": 1900, "month": 1, "day": 1, "hour": 0, "minute": 0}[key]
		field.max_value = {"year": 2100, "month": 12, "day": 31, "hour": 23, "minute": 59}[key]
		field.custom_minimum_size = Vector2(140, 29)
		row.add_child(field)
		date_fields[key] = field
		field.value_changed.connect(_change_time_part.bind(key))
	var slider_row := _tuning_slider(layout, {"label": "Time of day", "min": 0.0, "max": 1439.0, "step": 1.0}, _change_time_of_day)
	time_slider = slider_row[0]
	time_readout = slider_row[1]
	clock_rate_picker = _picker(_row(layout, "Clock speed"), ["Fixed time", "Real time (1×)", "30×", "120×"])
	clock_rate_picker.item_selected.connect(_change_clock_rate)
	var now := Button.new()
	now.text = "Use current Gold Coast date and time"
	now.pressed.connect(_use_current_time)
	layout.add_child(now)
	sun_readout = _label("", 14)
	sun_readout.modulate = Color("bdd9d9")
	layout.add_child(sun_readout)


func _refresh_time() -> void:
	var civil := solar_clock.date()
	for key in date_fields:
		var field: SpinBox = date_fields[key]
		field.set_block_signals(true)
		if key == "day":
			field.max_value = SolarClock.days_in_month(civil.year, civil.month)
		field.set_value_no_signal(civil[key])
		field.set_block_signals(false)
	time_slider.set_value_no_signal(civil.hour * 60 + civil.minute)
	time_readout.text = "%02d:%02d AEST" % [civil.hour, civil.minute]
	clock_rate_picker.select(solar_clock.rate_index)
	var coordinates: Vector2 = SolarClock.LOCATIONS[location_index]
	var direction := SolarClock.direction_at(solar_clock.local_seconds, coordinates.x, coordinates.y)
	var azimuth := fposmod(rad_to_deg(atan2(direction.x, -direction.z)), 360.0)
	sun_readout.text = "Sun: %.1f° true azimuth · %.1f° elevation · UTC+10" % [azimuth, rad_to_deg(asin(direction.y))]


func _change_time_part(value: float, key: String) -> void:
	solar_clock.set_part(key, int(value))
	_save_time()


func _change_time_of_day(value: float) -> void:
	solar_clock.set_minute_of_day(int(value))
	_save_time()


func _change_clock_rate(index: int) -> void:
	solar_clock.rate_index = index
	_save_time()


func _use_current_time() -> void:
	solar_clock.use_current_time()
	_save_time()


func _save_time() -> void:
	_refresh_time()
	time_changed.emit()
	status.text = "Time saved" if solar_clock.save_preferences() == OK else "Time updated for this session"


func _build_tide_page(layout: VBoxContainer) -> void:
	_add_section(layout, "TIDAL FLOW")
	tide_mode_picker = _picker(_row(layout, "Tidal stream"), TideSettings.MODES)
	tide_mode_picker.item_selected.connect(_change_tide_mode)
	for key in ["peak", "phase", "period"]:
		var options: Dictionary = {"peak": TideSettings.PEAK_OPTION, "phase": TideSettings.PHASE_OPTION, "period": TideSettings.PERIOD_OPTION}[key]
		var slider_row := _tuning_slider(layout, options, _change_tide_value.bind(key))
		tide_sliders[key] = slider_row[0]
		tide_readouts[key] = slider_row[1]
	tide_summary = _label("", 15)
	tide_summary.modulate = Color("bdd9d9")
	tide_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(tide_summary)
	var note := _label("The automatic cycle starts at low slack, floods at 90°, reaches high slack at 180° and ebbs at 270°. Tidal height is adjustable in Swell.", 14)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.modulate = Color("bdd9d9")
	layout.add_child(note)


func _refresh_tide() -> void:
	tide_mode_picker.select(tide_settings.mode)
	tide_sliders["peak"].set_value_no_signal(tide_settings.peak_knots)
	tide_sliders["phase"].set_value_no_signal(tide_settings.phase)
	tide_sliders["period"].set_value_no_signal(tide_settings.period_minutes)
	tide_sliders["phase"].editable = tide_settings.mode == 3
	tide_sliders["period"].editable = tide_settings.mode == 3
	tide_readouts["peak"].text = "%.1f kn" % tide_settings.peak_knots
	tide_readouts["phase"].text = "%.0f°" % tide_settings.phase
	tide_readouts["period"].text = "%.0f min" % tide_settings.period_minutes
	var flow := tide_settings.flow_fraction()
	var label := "Flooding" if flow > 0.01 else ("Ebbing" if flow < -0.01 else "Slack water")
	tide_summary.text = "%s · %.1f kn in the deeper channel" % [label, absf(flow) * tide_settings.peak_knots]


func _change_tide_mode(index: int) -> void:
	tide_settings.mode = index
	_save_tide()


func _change_tide_value(value: float, key: String) -> void:
	match key:
		"peak": tide_settings.peak_knots = value
		"phase": tide_settings.phase = value
		"period": tide_settings.period_minutes = value
	_save_tide()


func _save_tide() -> void:
	_refresh_tide()
	tide_changed.emit()
	status.text = "Tide saved" if tide_settings.save_preferences() == OK else "Tidal flow updated for this session"


func _build_camera_page(layout: VBoxContainer) -> void:
	_add_section(layout, "SURF CAMERA")
	surf_camera_toggle = CheckButton.new()
	surf_camera_toggle.text = "Automatic surf camera"
	surf_camera_toggle.toggled.connect(_change_surf_camera_enabled)
	layout.add_child(surf_camera_toggle)
	var note := _label("90° views the wave face from the shoreward side. Z/X still zoom.", 14)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.modulate = Color("bdd9d9")
	layout.add_child(note)
	for key in Settings.SURF_CAMERA_OPTIONS:
		if key == "face_angle":
			_add_section(layout, "SURF DETECTION & TRANSITION")
		var slider_row := _tuning_slider(layout, Settings.SURF_CAMERA_OPTIONS[key], _change_surf_camera_value.bind(key))
		surf_camera_sliders[key] = slider_row[0]
		surf_camera_readouts[key] = slider_row[1]


func _refresh_camera() -> void:
	surf_camera_toggle.set_pressed_no_signal(settings.surf_camera_enabled)
	for key in surf_camera_sliders:
		var option: Dictionary = Settings.SURF_CAMERA_OPTIONS[key]
		var value: float = settings.surf_camera_values[key]
		surf_camera_sliders[key].set_value_no_signal(value)
		surf_camera_sliders[key].editable = settings.surf_camera_enabled
		var precision := 0 if option.step >= 1.0 else (2 if option.step < 0.5 else 1)
		var format := "%." + str(precision) + "f"
		var suffix := "°" if option.unit == "°" else " " + str(option.unit)
		surf_camera_readouts[key].text = (format % value) + suffix


func _change_surf_camera_enabled(enabled: bool) -> void:
	settings.surf_camera_enabled = enabled
	_save_camera()


func _change_surf_camera_value(value: float, key: String) -> void:
	settings.set_surf_camera_value(key, value)
	_save_camera()


func _save_camera() -> void:
	_refresh_camera()
	status.text = "Camera saved" if settings.save_preferences() == OK else "Camera updated for this session"


func _change_sailor_count(value: float) -> void:
	settings.set_other_sailors(int(value))
	_refresh_sailor_count()
	sailors_changed.emit()
	status.text = "Sailor count saved" if settings.save_preferences() == OK else "Sailor count updated for this session"


func _refresh_sailor_count() -> void:
	sailors_slider.set_value_no_signal(settings.other_sailors)
	sailors_readout.text = str(settings.other_sailors)


func _build_graphics_page(layout: VBoxContainer) -> void:
	_add_section(layout, "RENDERING")
	var row := _tuning_slider(layout, {"label": "3D render resolution", "min": 50.0, "max": 100.0, "step": 5.0}, _change_render_scale)
	render_scale_slider = row[0]
	render_scale_readout = row[1]
	var note := _label("Lower the 3D resolution for smoother sailing. The HUD stays sharp.", 15)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(note)


func _change_render_scale(percent: float) -> void:
	settings.set_render_scale(percent / 100.0)
	get_viewport().scaling_3d_scale = settings.render_scale
	_refresh_render_scale()
	status.text = "Graphics saved" if settings.save_preferences() == OK else "Graphics updated for this session"


func _refresh_render_scale() -> void:
	render_scale_slider.set_value_no_signal(settings.render_scale * 100.0)
	render_scale_readout.text = "%d%%" % roundi(settings.render_scale * 100.0)


func _build_location_page(layout: VBoxContainer) -> void:
	_add_section(layout, "SAILING LOCATION")
	var sailors_row := _tuning_slider(layout, {"label": "Other sailors", "min": 0.0, "max": float(Settings.MAX_OTHER_SAILORS), "step": 1.0}, _change_sailor_count)
	sailors_slider = sailors_row[0]
	sailors_readout = sailors_row[1]
	location_picker = _picker(_row(layout, "Map"), ["Island Bay", "Gold Coast Broadwater", "Shearwater"])
	location_picker.custom_minimum_size.x = 265
	location_picker.item_selected.connect(_change_location)
	location_description = _label("", 15)
	location_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	location_description.custom_minimum_size.x = 520
	location_description.modulate = Color("bdd9d9")
	layout.add_child(location_description)
	location_preview = TextureRect.new()
	location_preview.texture = preload("res://assets/maps/broadwater-preview.png")
	location_preview.custom_minimum_size = Vector2(295, 315)
	location_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	location_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	layout.add_child(location_preview)
	location_map_caption = _label("", 14)
	location_map_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	location_map_caption.modulate = Color("bdd9d9")
	layout.add_child(location_map_caption)
	_refresh_location_preview()


func _refresh_location_preview() -> void:
	location_description.text = ["Sail the original tropical island bay, with its offshore reef and breaking waves.", "Launch from Broadwater Tourist Park and explore Southport and the Seaway.", "Launch off Shearwater Park in Runaway Bay. The northern Broadwater map starts with a 20-knot southerly and a 1 m southerly swell."][location_index]
	location_preview.visible = location_index > 0
	location_map_caption.visible = location_index > 0
	location_preview.texture = preload("res://assets/maps/shearwater-preview.png") if location_index == 2 else preload("res://assets/maps/broadwater-preview.png")
	location_map_caption.text = "North ↑  ·  8.9 × 10.0 km  ·  Orange dot: Shearwater Park" if location_index == 2 else "North ↑  ·  8.9 × 9.5 km  ·  Orange dot: starting position"


func _change_location(index: int) -> void:
	if index == location_index:
		return
	location_index = index
	location_changed.emit(index)
	_refresh_tide()
	_refresh_location_preview()
	_refresh_wind()
	_refresh_swell()
	_refresh_time()
	status.text = "Location selected · Resume sailing"


func _refresh_wind() -> void:
	wind_picker.select(wind_settings.nearest_preset())
	wind_slider.set_value_no_signal(wind_settings.bearing)
	var compass_names := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	wind_readout.text = "%03.0f° %s" % [wind_settings.bearing, compass_names[posmod(roundi(wind_settings.bearing / 45.0), 8)]]
	wind_speed_slider.set_value_no_signal(wind_settings.speed_knots)
	wind_speed_readout.text = "%.0f kn" % wind_settings.speed_knots
	wind_compass.text = "0° N  ·  90° E  ·  180° S  ·  270° W"
	gust_toggle.set_pressed_no_signal(wind_settings.gusts_enabled)
	shadow_toggle.set_pressed_no_signal(wind_settings.wind_shadows_enabled)
	shadow_slider.set_value_no_signal(wind_settings.shadow_strength)
	shadow_slider.editable = wind_settings.wind_shadows_enabled
	shadow_readout.text = "%.0f%%" % wind_settings.shadow_strength
	for key in gust_sliders:
		var slider: HSlider = gust_sliders[key]
		slider.set_value_no_signal(wind_settings.gust_values[key])
		slider.editable = wind_settings.gusts_enabled
		var option: Dictionary = WindSettings.GUST_OPTIONS[key]
		gust_readouts[key].text = ("%.1f %s" if option.unit == "s" else "%.0f%s") % [wind_settings.gust_values[key], option.unit]


func _change_shadow_enabled(enabled: bool) -> void:
	wind_settings.wind_shadows_enabled = enabled
	_save_wind()


func _change_shadow_strength(value: float) -> void:
	wind_settings.set_shadow_strength(value)
	_save_wind()


func _change_wind_preset(index: int) -> void:
	wind_settings.select_preset(index)
	_save_wind()


func _change_wind_bearing(value: float) -> void:
	wind_settings.set_bearing(value)
	_save_wind()


func _change_wind_speed(value: float) -> void:
	wind_settings.set_speed(value)
	_save_wind()


func _change_gust_enabled(value: bool) -> void:
	wind_settings.gusts_enabled = value
	_save_wind()


func _change_gust(value: float, key: String) -> void:
	wind_settings.set_gust(key, value)
	_save_wind()


func _save_wind() -> void:
	_refresh_wind()
	wind_changed.emit()
	status.text = "Wind saved" if wind_settings.save_preferences() == OK else "Wind updated for this session"


func _add_swell_slider(parent: VBoxContainer, key: String) -> void:
	var option: Dictionary = SwellSettings.BEARING_OPTION if key == "swell_direction" else SwellSettings.OPTIONS[key]
	var row := _tuning_slider(parent, option, _change_swell.bind(key))
	swell_sliders[key] = row[0]
	swell_readouts[key] = row[1]


func _tuning_slider(parent: VBoxContainer, option: Dictionary, on_change: Callable) -> Array[Control]:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 25
	var label := _label(option.label, 15)
	label.custom_minimum_size.x = 185
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = option.min
	slider.max_value = option.max
	slider.step = option.step
	slider.custom_minimum_size.x = 230
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(on_change)
	row.add_child(slider)
	var readout := _label("", 15)
	readout.custom_minimum_size.x = 82
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(readout)
	parent.add_child(row)
	return [slider, readout]


func _label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	return label


func _add_section(parent: VBoxContainer, text: String) -> void:
	var label := _label(text, 14)
	label.modulate = Color("6ee7d5")
	parent.add_child(label)


func _row(parent: VBoxContainer, description: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := _label(description, 17)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	parent.add_child(row)
	return row


func _picker(parent: HBoxContainer, choices: Array[String]) -> OptionButton:
	var picker := OptionButton.new()
	picker.custom_minimum_size = Vector2(185, 33)
	for choice in choices:
		picker.add_item(choice)
	parent.add_child(picker)
	return picker


func open() -> void:
	waiting = ""
	status.text = ""
	_refresh()
	show()
	resume_button.grab_focus()


func close() -> void:
	waiting = ""
	hide()


func _refresh() -> void:
	for action in binding_buttons:
		binding_buttons[action].text = "Press key…" if action == waiting else settings.key_label(action)
	stick_picker.select(0 if settings.steer_axis == JOY_AXIS_LEFT_X else 1)
	trigger_picker.select(0 if settings.trim_axis == JOY_AXIS_TRIGGER_RIGHT else 1)
	auto_trim_toggle.set_pressed_no_signal(settings.auto_trim_enabled)
	_refresh_swell()
	_refresh_gybe()
	_refresh_audio()
	_refresh_rider()
	_refresh_rig()
	_refresh_wind()
	_refresh_time()
	_refresh_camera()
	_refresh_tide()
	_refresh_sailor_count()
	_refresh_render_scale()
	location_picker.select(location_index)
	_refresh_location_preview()


func _refresh_swell() -> void:
	for key in swell_sliders:
		swell_sliders[key].set_value_no_signal(swell_settings.values[key] if key != "swell_direction" else swell_settings.direction_bearing(location_index))
		swell_readouts[key].text = swell_settings.formatted(key)
	var bearing := swell_settings.direction_bearing(location_index)
	var compass_index := posmod(roundi(bearing / 45.0), 8)
	swell_readouts["swell_direction"].text = "%03.0f° %s" % [bearing, SwellSettings.COMPASS_POINTS[compass_index]]
	swell_direction_picker.select(compass_index if is_equal_approx(fposmod(bearing, 45.0), 0.0) else 8)
	var wave_number := TAU / float(swell_settings.values.swell_length)
	var frequency := sqrt(Sailing.GRAVITY * wave_number)
	var reference := Bathymetry.Broadwater.start_position if location_index > 0 else Bathymetry.REEF_CENTER
	var depth := -Bathymetry.Broadwater.elevation(reference) if location_index > 0 else Bathymetry.seabed_depth(reference)
	var reef_depth := maxf(0.35, depth + float(swell_settings.values.tide))
	var reef_wavelength := TAU / Bathymetry.dispersion_number(wave_number, reef_depth)
	swell_summary.text = "Offshore: %.1f s period · %.1f kn · %s: ~%.0f m wavelength" % [TAU / frequency, frequency / wave_number * Sailing.KNOTS_PER_MPS, ["Over reef", "Broadwater", "Shearwater"][location_index], reef_wavelength]


func _refresh_gybe() -> void:
	for key in gybe_sliders:
		gybe_sliders[key].set_value_no_signal(settings.gybe_values[key])
	gybe_readouts["entry_angle"].text = "%.0f°" % settings.gybe_values.entry_angle
	gybe_readouts["turn_rate"].text = "%.0f°/s" % rad_to_deg(settings.gybe_values.turn_rate)


func _change_gybe(value: float, key: String) -> void:
	settings.set_gybe_value(key, value)
	_refresh_gybe()
	status.text = "Gybe settings saved" if settings.save_preferences() == OK else "Gybe settings updated for this session"


func _refresh_audio() -> void:
	audio_style_picker.select(Settings.AUDIO_STYLES.keys().find(settings.audio_style))
	var descriptions := {
		"open_water": "Balanced recorded wind, whistle and water hiss.",
		"onboard": "Stronger blowing wind and uneven gusts.",
		"board_spray": "Subdued wind, with brighter spray and prominent board contacts.",
	}
	audio_style_note.text = descriptions[settings.audio_style]
	for key in audio_sliders:
		audio_sliders[key].set_value_no_signal(settings.audio_values[key])
		audio_readouts[key].text = "%.0f%%" % (100.0 * settings.audio_values[key])


func _change_audio_style(index: int) -> void:
	settings.set_audio_style(Settings.AUDIO_STYLES.keys()[index])
	_refresh_audio()
	status.text = "Audio saved" if settings.save_preferences() == OK else "Audio updated for this session"


func _change_audio_volume(value: float, key: String) -> void:
	settings.set_audio_value(key, value)
	_refresh_audio()
	status.text = "Audio saved" if settings.save_preferences() == OK else "Audio updated for this session"


func _refresh_rider() -> void:
	outfit_picker.select(Settings.RIDER_OUTFITS.keys().find(settings.rider_outfit))
	cap_toggle.set_pressed_no_signal(settings.rider_cap)


func _change_outfit(index: int) -> void:
	settings.set_rider_outfit(Settings.RIDER_OUTFITS.keys()[index])
	_save_rider()


func _change_cap(enabled: bool) -> void:
	settings.rider_cap = enabled
	_save_rider()


func _save_rider() -> void:
	_refresh_rider()
	rider_changed.emit()
	status.text = "Rider saved" if settings.save_preferences() == OK else "Rider updated for this session"


func _refresh_rig() -> void:
	rig_type_picker.select(Settings.RIG_TYPES.keys().find(settings.rig_type))
	rig_colour_picker.select(Settings.RIG_COLOURS.keys().find(settings.rig_colour))


func _change_rig_type(index: int) -> void:
	settings.set_rig_type(Settings.RIG_TYPES.keys()[index])
	_save_rig()


func _change_rig_colour(index: int) -> void:
	settings.set_rig_colour(Settings.RIG_COLOURS.keys()[index])
	_save_rig()


func _save_rig() -> void:
	_refresh_rig()
	rig_changed.emit()
	status.text = "Rig saved" if settings.save_preferences() == OK else "Rig updated for this session"


func _change_page(_index: int) -> void:
	waiting = ""
	status.text = ""
	_refresh()


func _change_swell_preset(index: int) -> void:
	if index < 8:
		_change_swell(float(index) * 45.0, "swell_direction")


func _change_swell(value: float, key: String) -> void:
	if key == "swell_direction":
		swell_settings.set_direction_bearing(value, location_index)
	else:
		swell_settings.set_value(key, value)
	_refresh_swell()
	swell_changed.emit()
	status.text = "Swell saved" if swell_settings.save_preferences() == OK else "Swell updated for this session"


func _begin_binding(action: String) -> void:
	waiting = action
	status.text = "Press a new key · Escape cancels"
	_refresh()


func capture_binding(event: InputEvent) -> bool:
	if not visible or waiting.is_empty() or not event is InputEventKey or not event.pressed:
		return false
	if event.echo:
		return true
	var code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	if code == KEY_ESCAPE:
		waiting = ""
		status.text = "Binding cancelled"
	elif settings.assign_key(waiting, code):
		waiting = ""
		_save()
	else:
		status.text = "That key is reserved. Try another."
	_refresh()
	return true


func _change_stick(index: int) -> void:
	settings.steer_axis = JOY_AXIS_LEFT_X if index == 0 else JOY_AXIS_RIGHT_X
	_save()


func _change_trigger(index: int) -> void:
	settings.trim_axis = JOY_AXIS_TRIGGER_RIGHT if index == 0 else JOY_AXIS_TRIGGER_LEFT
	_save()


func _restore() -> void:
	waiting = ""
	if tabs.current_tab == 11:
		_change_render_scale(100.0)
		return
	if tabs.current_tab == 10:
		tide_settings.restore_defaults()
		_save_tide()
		return
	if tabs.current_tab == 9:
		settings.restore_surf_camera_defaults()
		_save_camera()
		return
	if tabs.current_tab == 1:
		swell_settings.restore_defaults()
		_refresh_swell()
		swell_changed.emit()
		status.text = "Swell defaults restored" if swell_settings.save_preferences() == OK else "Swell defaults restored for this session"
		return
	if tabs.current_tab == 2:
		settings.restore_gybe_defaults()
		_refresh_gybe()
		status.text = "Gybe defaults restored" if settings.save_preferences() == OK else "Gybe defaults restored for this session"
		return
	if tabs.current_tab == 3:
		settings.restore_audio_defaults()
		_refresh_audio()
		status.text = "Audio defaults restored" if settings.save_preferences() == OK else "Audio defaults restored for this session"
		return
	if tabs.current_tab == 4:
		settings.restore_rider_defaults()
		_save_rider()
		return
	if tabs.current_tab == 5:
		settings.restore_rig_defaults()
		_save_rig()
		return
	if tabs.current_tab == 8:
		solar_clock.restore_defaults()
		_save_time()
		return
	if tabs.current_tab == 7:
		_change_sailor_count(Settings.DEFAULT_OTHER_SAILORS)
		location_picker.select(0)
		_change_location(0)
		return
	if tabs.current_tab == 6:
		wind_settings.restore_defaults()
		_save_wind()
		return
	settings.restore_defaults()
	auto_trim_toggled.emit(false)
	_save()
	_refresh()


func _save() -> void:
	settings.apply()
	status.text = "Controls saved" if settings.save_preferences() == OK else "Controls updated for this session"
