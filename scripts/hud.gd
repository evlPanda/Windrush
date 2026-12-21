extends Control

const Sailing = preload("res://scripts/sailing.gd")
const Settings = preload("res://scripts/control_settings.gd")
const WindSettings = preload("res://scripts/wind_settings.gd")
const INK := Color(0.015, 0.12, 0.16, 0.88)
const BORDER := Color(0.87, 0.99, 0.98, 0.22)
const WHITE := Color("f4fcf9")
const MUTED := Color("b7d8d8")
const GOLD := Color("ffd16e")
const AQUA := Color("6ee7d5")

var location := "W I N D R U S H"
var state: Sailing
var controls: Settings
var wind_settings: WindSettings
var wind_shelter := 0.0
var paused := false
var controller := false
var font := ThemeDB.fallback_font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _panel(rect: Rect2, background: Color = INK) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = BORDER
	style.set_border_width_all(1)
	style.set_corner_radius_all(15)
	draw_style_box(style, rect)


func _text(at: Vector2, text: String, size_px: int, color: Color = WHITE) -> void:
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size_px, color)


func _draw() -> void:
	if state == null or size.x < 300:
		return
	var left := 26.0
	var top := 23.0
	var mode := "AIRBORNE" if state.airborne else ("PLANING" if state.planing else "DISPLACEMENT")
	var detail := state.status()
	if detail == mode:
		detail = "Lift-off at %.1f kn" % (state.planing_speed() * Sailing.KNOTS_PER_MPS) if not state.planing else ""
	var speed_rect := Rect2(left, top, 226, 119 if detail.is_empty() else 143)
	_panel(speed_rect)
	_text(Vector2(left + 16, top + 24), location, 14 if location != "W I N D R U S H" else 15, AQUA)
	_text(Vector2(left + 14, top + 76), "%04.1f" % (state.ground_velocity().length() * Sailing.KNOTS_PER_MPS), 47)
	_text(Vector2(left + 151, top + 75), "kn", 20, MUTED)
	var mode_color := GOLD if state.airborne or state.planing_pop_time > 0.0 else (AQUA if state.planing else MUTED)
	_text(Vector2(left + 16, top + 102), mode, 19, mode_color)
	var status_color := AQUA if state.surfing or state.barreling else MUTED
	if state.wipeout_time > 0:
		status_color = GOLD
	if state.airborne or state.planing_pop_time > 0.0:
		status_color = GOLD
	if not detail.is_empty():
		_text(Vector2(left + 16, top + 127), detail, 15, status_color)
	_draw_wind()
	_draw_current()
	_draw_trim()
	_draw_controls()
	if not paused and state.wipeout_time > 0.0:
		var message := Rect2(size * 0.5 - Vector2(172, 64), Vector2(344, 86))
		_panel(message)
		draw_string(font, message.position + Vector2(0, 34), "WIPEOUT!", HORIZONTAL_ALIGNMENT_CENTER, message.size.x, 24, GOLD)
		draw_string(font, message.position + Vector2(0, 63), state.wipeout_reason, HORIZONTAL_ALIGNMENT_CENTER, message.size.x, 18, WHITE)


func _draw_wind() -> void:
	var rect := Rect2(size.x - 271, 23, 245, 140)
	_panel(rect)
	_text(rect.position + Vector2(15, 24), "WIND FROM", 14, MUTED)
	if wind_shelter >= 0.08:
		_text(rect.position + Vector2(127, 24), "LEE −%.0f%%" % (wind_shelter * 100.0), 13, MUTED)
	elif wind_settings != null and wind_settings.gusts_enabled:
		var change := state.wind_speed * Sailing.KNOTS_PER_MPS - wind_settings.speed_knots
		if change >= 1.0:
			_text(rect.position + Vector2(127, 24), "GUST +%.0f kn" % change, 13, GOLD)
		elif change <= -1.0:
			_text(rect.position + Vector2(127, 24), "LULL %.0f kn" % change, 13, MUTED)
	var center := rect.position + Vector2(55, 82)
	draw_arc(center, 36, 0, TAU, 48, BORDER, 2.0, true)
	draw_line(center - Vector2(0, 38), center - Vector2(0, 31), WHITE, 2.0, true)
	var true_direction := Vector2(state.wind_from.dot(state.right()), -state.wind_from.dot(state.forward()))
	_draw_wind_arrow(center, true_direction, 33.0, AQUA)
	var apparent_direction := Vector2(state.apparent_wind.dot(state.right()), -state.apparent_wind.dot(state.forward()))
	if state.apparent_wind_speed > 0.05:
		_draw_wind_arrow(center, apparent_direction.normalized(), 25.0, GOLD)
	_text(rect.position + Vector2(108, 48), "TRUE", 13, AQUA)
	_text(rect.position + Vector2(108, 70), "%0.0f kn  ·  %0.0f°" % [state.wind_speed * Sailing.KNOTS_PER_MPS, rad_to_deg(acos(clampf(state.forward().dot(state.wind_from), -1.0, 1.0)))], 19)
	_text(rect.position + Vector2(108, 94), "APPARENT", 13, GOLD)
	var angle := "%0.0f°" % state.apparent_wind_angle if state.apparent_wind_speed > 0.05 else "—"
	_text(rect.position + Vector2(108, 116), "%0.0f kn  ·  %s" % [state.apparent_wind_speed * Sailing.KNOTS_PER_MPS, angle], 19)


func _draw_wind_arrow(center: Vector2, direction: Vector2, length: float, color: Color) -> void:
	var perpendicular := Vector2(-direction.y, direction.x)
	draw_line(center, center + direction * (length - 10.0), color, 3.5, true)
	draw_colored_polygon(PackedVector2Array([center + direction * length, center + direction * (length - 13.0) + perpendicular * 6.0, center + direction * (length - 13.0) - perpendicular * 6.0]), color)


func _draw_current() -> void:
	var knots := state.water_current.length() * Sailing.KNOTS_PER_MPS
	if knots < 0.05:
		return
	var rect := Rect2(size.x - 271, 172, 245, 63)
	_panel(rect)
	var headings := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	var bearing := fposmod(rad_to_deg(atan2(state.water_current.x, -state.water_current.y)), 360.0)
	var compass: String = headings[posmod(roundi(bearing / 45.0), 8)]
	_text(rect.position + Vector2(15, 23), "TIDAL FLOW", 14, AQUA)
	_text(rect.position + Vector2(127, 23), "%.1f kn %s" % [knots, compass], 15)
	_text(rect.position + Vector2(15, 45), "Through water %.1f kn" % (state.speed * Sailing.KNOTS_PER_MPS), 15, MUTED)


func _draw_trim() -> void:
	var rect := Rect2(size.x - 304, size.y - 124, 278, 98)
	_panel(rect)
	_text(rect.position + Vector2(16, 24), "SAIL TRIM", 14, MUTED)
	var auto_key := "X" if controller else controls.key_label("auto_trim")
	_text(rect.position + Vector2(155, 24), "%s  AUTO %s" % [auto_key, "ON" if controls.auto_trim_enabled else "OFF"], 13, AQUA if controls.auto_trim_enabled else MUTED)
	var meter := Rect2(rect.position + Vector2(17, 36), Vector2(244, 16))
	draw_rect(meter, Color(0.38, 0.57, 0.60, 0.32))
	var target_trim := state.jump_trim_target() if state.airborne else state.ideal_trim
	var band_min := maxf(target_trim - 0.075, 0.0)
	var band_max := minf(target_trim + 0.075, 1.0)
	draw_rect(Rect2(meter.position + Vector2(meter.size.x * band_min, 0), Vector2(meter.size.x * (band_max - band_min), 16)), Color(0.47, 0.85, 0.60, 0.65))
	draw_rect(Rect2(meter.position, Vector2(meter.size.x * state.trim, 16)), Color(0.62, 0.87, 0.86, 0.29))
	var marker_x := meter.position.x + meter.size.x * state.trim
	draw_line(Vector2(marker_x, meter.position.y - 5), Vector2(marker_x, meter.end.y + 5), GOLD, 3, true)
	var advice := "Good trim"
	var advice_color := WHITE
	if state.airborne:
		advice = "Tuck · sheet in"
		advice_color = AQUA
	elif controls.auto_trim_enabled:
		advice = "Automatic trim"
		advice_color = AQUA
	elif state.trim < state.ideal_trim - 0.10:
		advice = "Sheet in"
	elif state.trim > state.ideal_trim + 0.10:
		advice = "Oversheeted · ease out"
		advice_color = GOLD
	_text(rect.position + Vector2(17, 79), advice, 17, advice_color)
	_text(rect.position + Vector2(196, 79), "%d%%" % roundi(state.trim * 100), 17, MUTED)


func _draw_controls() -> void:
	var rect := Rect2(26, size.y - 98, 510, 72)
	_panel(rect)
	_text(rect.position + Vector2(15, 24), "TRADEWIND BAY  /  FREE RIDE", 15, AQUA)
	_text(rect.position + Vector2(258, 24), "%s / %s  Zoom" % [controls.key_label("zoom_in"), controls.key_label("zoom_out")], 13, MUTED)
	_text(rect.position + Vector2(375, 24), "OPTIONS" if controller else "ESC  Options", 13, MUTED)
	var instructions := "%s  Steer    %s  Trim    Circle  Pop    Triangle  Reset" % [controls.stick_label(), controls.trigger_label()]
	if not controller:
		instructions = "%s / %s  Steer    %s / %s  Trim    %s  Pop    %s  Reset" % [controls.key_label("steer_left"), controls.key_label("steer_right"), controls.key_label("sheet_in"), controls.key_label("sheet_out"), controls.key_label("jump"), controls.key_label("restart")]
	_text(rect.position + Vector2(15, 51), instructions, 16, WHITE)
