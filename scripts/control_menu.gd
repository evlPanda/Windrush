extends Control

const Settings = preload("res://scripts/control_settings.gd")
const SwellSettings = preload("res://scripts/swell_settings.gd")
const Sailing = preload("res://scripts/sailing.gd")
const WindSettings = preload("res://scripts/wind_settings.gd")
const Bathymetry = preload("res://scripts/bathymetry.gd")

signal resume_requested
signal swell_changed
signal wind_changed
signal auto_trim_toggled(enabled: bool)
signal rider_changed
signal rig_changed

var settings: Settings
var swell_settings: SwellSettings
var wind_settings: WindSettings
var wind_picker: OptionButton
var wind_slider: HSlider
var wind_readout: Label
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
	var controls_page := VBoxContainer.new()
	controls_page.name = "Controls"
	controls_page.add_theme_constant_override("separation", 7)
	tabs.add_child(controls_page)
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
	var wind_page := VBoxContainer.new()
	wind_page.name = "Wind"
	wind_page.add_theme_constant_override("separation", 10)
	tabs.add_child(wind_page)
	_build_wind_page(wind_page)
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
	var labels := {"steer_left": "Steer left", "steer_right": "Steer right", "sheet_in": "Sheet in", "sheet_out": "Sheet out", "auto_trim": "Toggle auto trim", "jump": "Jump / pop", "restart": "Reset rider"}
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
	for key in ["swell_height", "swell_length", "swell_direction", "swell_spread", "swell_sets", "crest_sharpness", "breaking_crests", "shore_breakers", "tide"]:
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
	var note := _label("Directions are relative to the main beach. Port and starboard refer to the tack sailing out to sea.", 14)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 520
	note.modulate = Color("bdd9d9")
	layout.add_child(note)
	var compass := _label("0° offshore   ·   90° east   ·   180° onshore   ·   270° west", 14)
	compass.modulate = Color("bdd9d9")
	layout.add_child(compass)


func _refresh_wind() -> void:
	wind_picker.select(wind_settings.nearest_preset())
	wind_slider.set_value_no_signal(wind_settings.bearing)
	wind_readout.text = "%03.0f°" % wind_settings.bearing


func _change_wind_preset(index: int) -> void:
	wind_settings.select_preset(index)
	_save_wind()


func _change_wind_bearing(value: float) -> void:
	wind_settings.set_bearing(value)
	_save_wind()


func _save_wind() -> void:
	_refresh_wind()
	wind_changed.emit()
	status.text = "Wind saved" if wind_settings.save_preferences() == OK else "Wind updated for this session"


func _add_swell_slider(parent: VBoxContainer, key: String) -> void:
	var row := _tuning_slider(parent, SwellSettings.OPTIONS[key], _change_swell.bind(key))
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


func _refresh_swell() -> void:
	for key in swell_sliders:
		swell_sliders[key].set_value_no_signal(swell_settings.values[key])
		swell_readouts[key].text = swell_settings.formatted(key)
	var wave_number := TAU / float(swell_settings.values.swell_length)
	var frequency := sqrt(Sailing.GRAVITY * wave_number)
	var reef_depth := maxf(0.35, Bathymetry.seabed_depth(Bathymetry.REEF_CENTER) + float(swell_settings.values.tide))
	var reef_wavelength := TAU / Bathymetry.dispersion_number(wave_number, reef_depth)
	swell_summary.text = "Offshore: %.1f s period · %.1f kn · Over reef: ~%.0f m wavelength" % [TAU / frequency, frequency / wave_number * Sailing.KNOTS_PER_MPS, reef_wavelength]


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


func _change_swell(value: float, key: String) -> void:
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
