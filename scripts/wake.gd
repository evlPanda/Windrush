extends MeshInstance3D

const Geometry = preload("res://scripts/geometry.gd")
const Sailing = preload("res://scripts/sailing.gd")
const Windsurfer = preload("res://scripts/windsurfer.gd")
const Water = preload("res://scripts/water_surface.gd")
const LIFETIME := 1.25

var trail := ImmediateMesh.new()
var samples: Array[Dictionary] = []
var elapsed := 0.0
var sample_timer := 0.0
var gap_pending := false
var height_cache: Dictionary = {}
var foam_material := Geometry.material(Color.WHITE, true)


func _ready() -> void:
	mesh = trail
	foam_material.vertex_color_use_as_albedo = true
	foam_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func reset() -> void:
	samples.clear()
	trail.clear_surfaces()
	sample_timer = 0.0
	gap_pending = false


func update_wake(state: Sailing, delta: float, wave_time: float) -> void:
	elapsed += delta
	sample_timer += delta
	while not samples.is_empty() and elapsed - float(samples[0].time) > LIFETIME:
		samples.pop_front()
	if state.airborne:
		gap_pending = true
	if not state.airborne and state.speed > 1.2 and sample_timer >= 0.085:
		sample_timer = 0.0
		if not gap_pending and not samples.is_empty() and elapsed - float(samples[-1].time) > 0.3:
			samples.clear()
		var stern := state.position - state.forward() * (Windsurfer.BOARD_STERN - 0.10)
		var power := clampf(state.speed / 12.0, 0.16, 1.0)
		if state.planing:
			power = maxf(power, 0.55)
		samples.append({"position": stern, "right": state.right(), "time": elapsed, "power": power, "current": state.water_current, "break_before": gap_pending})
		gap_pending = false
	trail.clear_surfaces()
	height_cache.clear()
	if samples.size() < 2:
		return
	var has_surface := false
	for i in range(samples.size() - 1):
		var a: Dictionary = samples[i]
		var b: Dictionary = samples[i + 1]
		if b.get("break_before", false) or float(b.time) - float(a.time) > 0.3:
			continue
		if not has_surface:
			trail.surface_begin(Mesh.PRIMITIVE_TRIANGLES, foam_material)
			has_surface = true
		for side in [-1.0, 1.0]:
			_add_vertex(a, side, -1.0, wave_time)
			_add_vertex(a, side, 1.0, wave_time)
			_add_vertex(b, side, 1.0, wave_time)
			_add_vertex(a, side, -1.0, wave_time)
			_add_vertex(b, side, 1.0, wave_time)
			_add_vertex(b, side, -1.0, wave_time)
	if has_surface:
		trail.surface_end()


func _add_vertex(sample: Dictionary, side: float, edge: float, wave_time: float) -> void:
	var t := clampf((elapsed - float(sample.time)) / LIFETIME, 0.0, 1.0)
	var power: float = sample.power
	var center: Vector2 = sample.position + Vector2(sample.get("current", Vector2.ZERO)) * (elapsed - float(sample.time))
	var right: Vector2 = sample.right
	var spread := 0.19 + t * 2.3 * power
	var width := 0.09 + t * 0.31 * power
	var at := center + right * (spread * side + width * edge)
	trail.surface_set_color(Color(0.90, 1.0, 0.95, (1.0 - t) * power * 0.58))
	if not height_cache.has(at):
		height_cache[at] = Water.height(at, wave_time) + 0.07
	trail.surface_add_vertex(Vector3(at.x, height_cache[at], at.y))
