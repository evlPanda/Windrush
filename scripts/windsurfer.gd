extends Node3D

const Geometry = preload("res://scripts/geometry.gd")
const Sailing = preload("res://scripts/sailing.gd")
const Stance = preload("res://scripts/rider_stance.gd")
const Water = preload("res://scripts/water_surface.gd")
const Settings = preload("res://scripts/control_settings.gd")
const SailCloth = preload("res://shaders/sail_cloth.gdshader")

var settings := Settings.new()
var visual := Node3D.new()
var rig := Node3D.new()
var rider := Node3D.new()
var hip: MeshInstance3D
var torso := Node3D.new()
var torso_body: MeshInstance3D
var rashguard_graphics := Node3D.new()
var wetsuit_graphics := Node3D.new()
var short_legs: Array[MeshInstance3D] = []
var short_cuffs: Array[MeshInstance3D] = []
var surf_cap := Node3D.new()
var uncovered_hair: MeshInstance3D
var head := Node3D.new()
var arm_segments: Array[MeshInstance3D] = []
var leg_segments: Array[MeshInstance3D] = []
var elbows: Array[MeshInstance3D] = []
var knees: Array[MeshInstance3D] = []
var hands: Array[MeshInstance3D] = []
var feet: Array[MeshInstance3D] = []
var spray := CPUParticles3D.new()
var side := 1.0
var running_progress := 0.0
var carve_progress := 0.0
var planing_blend := 0.0
var harness_blend := 0.0
var contact_bounce := 0.0
var sail_twist := 0.0
var sail_draft := 0.0
var cloth_materials: Dictionary = {}
var harness := Node3D.new()
var harness_lines: Array[MeshInstance3D] = []
const DISPLACEMENT_RIDE_HEIGHT := -0.025
const PLANING_RIDE_HEIGHT := 0.145
const BOARD_STERN := 1.28
const RIG_PALETTES := {
	"blue": [Color("2673f0"), Color("7ce4f7"), Color("163b80")],
	"green": [Color("24ae63"), Color("d6f54d"), Color("16573c")],
	"yellow": [Color("f7c624"), Color("fff4a3"), Color("987124")],
	"red": [Color("f04442"), Color("ffae70"), Color("852935")],
}
const FREERIDE_BATTENS := 6

var deck_material := Geometry.material(Color("f5f7f1"))
var hull_material := Geometry.material(Color("fe5835"))
var stripe_material := Geometry.material(Color("273649"))
var mast_material := Geometry.material(Color("223b46"))
var equipment_blue := Geometry.material(Color("204a92"))
var equipment_lime := Geometry.material(Color("daff4e"))
var rig_primary := Geometry.material(Color("2673f0"))
var rig_accent := Geometry.material(Color("7ce4f7"))
var rig_sleeve := Geometry.material(Color("163b80"))
var sail_window := Geometry.material(Color(0.81, 0.93, 0.98, 0.25))
var sail_scrim := Geometry.material(Color(0.56, 0.74, 0.88, 0.62))
var wetsuit := Geometry.material(Color("263f58"))
var rashguard := Geometry.material(Color("26c5b7"))
var skin := Geometry.material(Color("c58a54"))
var shorts := Geometry.material(Color("f16f52"))
var cap_material := Geometry.material(Color("ffcf58"))
var hair_material := Geometry.material(Color("674334"))
var face_dark := Geometry.material(Color("362b33"))
var cheeks := Geometry.material(Color("d98c70"))
var cream := Geometry.material(Color("fff2d4"))
var hook_material := Geometry.material(Color("b8cbd4"))


func _ready() -> void:
	add_child(visual)
	_build_board()
	visual.add_child(rig)
	rig.position = Vector3(0.0, 0.12, -0.50)
	_build_sail()
	refresh_rig()
	visual.add_child(rider)
	_build_rider()
	_build_spray()


func _build_board() -> void:
	# Compact freestyle-wave outline, scaled for the toy rider and tack footwork.
	# Each profile row is (lengthwise position, rocker, half-width).
	var profile := [
		Vector3(-1.48, 0.12, 0.04), Vector3(-1.38, 0.08, 0.17),
		Vector3(-1.22, 0.035, 0.265), Vector3(-0.95, 0.005, 0.33),
		Vector3(-0.60, -0.015, 0.365), Vector3(-0.22, -0.02, 0.37),
		Vector3(0.24, -0.02, 0.365), Vector3(0.66, -0.018, 0.34),
		Vector3(0.96, -0.012, 0.30), Vector3(1.17, 0.0, 0.245),
		Vector3(BOARD_STERN, 0.015, 0.17)
	]
	var sections: Array[PackedVector3Array] = []
	for row: Vector3 in profile:
		var z := row.x
		var y := row.y
		var w := row.z
		sections.append(PackedVector3Array([
			Vector3(-w * 0.81, y + 0.16, z), Vector3(w * 0.81, y + 0.16, z),
			Vector3(w, y + 0.085, z), Vector3(w * 0.91, y + 0.023, z),
			Vector3(0, y, z), Vector3(-w * 0.91, y + 0.023, z),
			Vector3(-w, y + 0.085, z)
		]))
	var deck := PackedVector3Array()
	var rails := PackedVector3Array()
	var underside := PackedVector3Array()
	var graphic := PackedVector3Array()
	var accent := PackedVector3Array()
	for i in range(sections.size() - 1):
		var a := sections[i]
		var b := sections[i + 1]
		_quad(deck, a[0], a[1], b[1], b[0])
		for edge in range(1, 7):
			var next := (edge + 1) % 7
			if edge == 3 or edge == 4:
				_quad(underside, a[edge], a[next], b[next], b[edge])
			else:
				_quad(rails, a[edge], a[next], b[next], b[edge])
		# Offset angular deck graphics follow the board's rocker.
		var shift_a := lerpf(0.15, 0.70, float(i) / (sections.size() - 1))
		var shift_b := lerpf(0.15, 0.70, float(i + 1) / (sections.size() - 1))
		_deck_band(graphic, a, b, shift_a, shift_a + 0.23, shift_b, shift_b + 0.23)
		_deck_band(accent, a, b, shift_a - 0.065, shift_a, shift_b - 0.065, shift_b)
	# Close both ends of the hull.
	var bow := sections[0]
	var stern := sections[-1]
	for i in range(1, bow.size() - 1):
		rails.append_array(PackedVector3Array([bow[0], bow[i + 1], bow[i]]))
		rails.append_array(PackedVector3Array([stern[0], stern[i], stern[i + 1]]))
	Geometry.triangles(visual, deck, deck_material)
	Geometry.triangles(visual, underside, equipment_blue)
	Geometry.triangles(visual, rails, hull_material)
	Geometry.triangles(visual, graphic, equipment_blue)
	Geometry.triangles(visual, accent, equipment_lime)
	# Textured-looking split EVA pads and the four-strap freeride stance.
	for board_side in [-1.0, 1.0]:
		for at in [Vector2(0.12, -0.12), Vector2(0.19, 0.62)]:
			var x: float = board_side * at.x
			Geometry.ellipsoid(visual, Vector3(x, 0.151, at.y), Vector3(0.23, 0.035, 0.43), stripe_material, 16, 6)
			_build_footstrap(x, at.y)
	Geometry.cylinder(visual, Vector3(0, 0.15, -0.50), 0.082, 0.035, stripe_material)
	# A central swept fin and two short side fins (thruster setup).
	_build_fin(0.0, 0.79, 0.29, 0.25)
	_build_fin(-0.20, 0.48, 0.14, 0.13)
	_build_fin(0.20, 0.48, 0.14, 0.13)


func _quad(vertices: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	vertices.append_array(PackedVector3Array([a, b, c, a, c, d]))


func _deck_band(vertices: PackedVector3Array, a: PackedVector3Array, b: PackedVector3Array, start_a: float, end_a: float, start_b: float, end_b: float) -> void:
	var offset := Vector3.UP * 0.002
	_quad(vertices, a[0].lerp(a[1], start_a) + offset, a[0].lerp(a[1], end_a) + offset,
		b[0].lerp(b[1], end_b) + offset, b[0].lerp(b[1], start_b) + offset)


func _build_footstrap(x: float, z: float) -> void:
	var arch := PackedVector3Array()
	for i in range(7):
		var t := float(i) / 6.0
		var center := Vector3(x, 0.165 + sin(t * PI) * 0.12, z + lerpf(-0.13, 0.13, t))
		arch.append(center)
	var fabric := PackedVector3Array()
	var half_width := Vector3(0.055, 0, 0)
	for i in range(arch.size() - 1):
		_quad(fabric, arch[i] - half_width, arch[i] + half_width,
			arch[i + 1] + half_width, arch[i + 1] - half_width)
	Geometry.triangles(visual, fabric, mast_material)


func _build_fin(x: float, z: float, depth: float, base: float) -> void:
	var leading := Vector3(x, 0.005, z)
	var trailing := Vector3(x, 0.005, z + base)
	var tip := Vector3(x, -depth, z + base * 0.88)
	var mid := Vector3(x, -depth * 0.55, z + base * 0.30)
	Geometry.triangles(visual, PackedVector3Array([leading, trailing, mid, mid, trailing, tip]), stripe_material)


func _build_sail() -> void:
	# Six-batten no-cam freeride outline: a fuller foot, broad head,
	# and a larger clear window for open-water blasting.
	var luff := PackedVector3Array([
		Vector3(0, 0.18, 0), Vector3(0, 0.46, 0.015),
		Vector3(0, 1.08, 0.035), Vector3(0, 1.72, 0.065),
		Vector3(0, 2.38, 0.10), Vector3(0, 3.04, 0.14),
		Vector3(0, 3.70, 0.18), Vector3(0, 4.37, 0.23)
	])
	var leech := PackedVector3Array([
		Vector3(0, 0.27, 1.23), Vector3(0, 0.52, 1.86),
		Vector3(0, 1.08, 2.08), Vector3(0, 1.78, 1.82),
		Vector3(0, 2.44, 1.48), Vector3(0, 3.10, 1.14),
		Vector3(0, 3.76, 0.78), Vector3(0, 4.29, 0.58)
	])
	var sleeve := PackedVector3Array()
	var window := PackedVector3Array()
	var scrim := PackedVector3Array()
	var color_panels := PackedVector3Array()
	var tips := PackedVector3Array()
	var edge := PackedVector3Array()
	for i in range(luff.size() - 1):
		_sail_band(sleeve, luff, leech, i, 0.0, 0.12)
		_sail_band(edge, luff, leech, i, 0.93, 1.0)
		if i == 0 or i >= 5:
			_sail_band(color_panels, luff, leech, i, 0.12, 0.78)
			_sail_band(tips, luff, leech, i, 0.78, 0.93)
		elif i == 1 or i == 4:
			_sail_band(color_panels, luff, leech, i, 0.12, 0.24)
			_sail_band(scrim, luff, leech, i, 0.24, 0.81)
			_sail_band(tips, luff, leech, i, 0.81, 0.93)
		else:
			_sail_band(tips, luff, leech, i, 0.12, 0.20)
			_sail_band(window, luff, leech, i, 0.20, 0.93)
	_cloth_mesh(sleeve, rig_sleeve)
	_cloth_mesh(color_panels, rig_primary)
	_cloth_mesh(tips, rig_accent)
	_cloth_mesh(window, sail_window)
	_cloth_mesh(scrim, sail_scrim)
	_cloth_mesh(edge, rig_primary)
	# Carbon mast, six batten pockets and radial clew reinforcement.
	Geometry.segment(rig, Vector3.ZERO, luff[0], 0.036, mast_material)
	for i in range(luff.size() - 1):
		Geometry.segment(rig, luff[i], luff[i + 1], 0.035 - i * 0.003, mast_material)
		_cloth_segment(leech[i], leech[i + 1], 0.014, mast_material)
	_cloth_segment(luff[0], leech[0], 0.018, mast_material)
	_cloth_segment(luff[-1], leech[-1], 0.018, mast_material)
	for i in range(1, FREERIDE_BATTENS + 1):
		var batten := _cloth_segment(luff[i], leech[i], 0.017, mast_material)
		batten.name = "Batten%d" % i
	var clew := leech[2]
	# Thin, visible diagonal fibres follow load paths through the laminated panels.
	var fibre := Geometry.material(Color("87a8bb"))
	for row in [1, 4]:
		var low_left := luff[row].lerp(leech[row], 0.14)
		var low_right := luff[row].lerp(leech[row], 0.90)
		var high_left := luff[row + 1].lerp(leech[row + 1], 0.14)
		var high_right := luff[row + 1].lerp(leech[row + 1], 0.90)
		_cloth_segment(low_left, high_right, 0.004, fibre)
		_cloth_segment(low_right, high_left, 0.004, fibre)
	_cloth_segment(clew, luff[3].lerp(leech[3], 0.22), 0.008, rig_sleeve)
	var clew_patch := PackedVector3Array([clew, leech[1].lerp(clew, 0.65), luff[2].lerp(clew, 0.72),
		clew, luff[2].lerp(clew, 0.72), leech[3].lerp(clew, 0.65)])
	# Offset the load patch on both faces so it stays visible through the window.
	for face in [-1.0, 1.0]:
		var patch := PackedVector3Array()
		for point in clew_patch:
			patch.append(point + Vector3(face * 0.003, 0, 0))
		_cloth_mesh(patch, rig_sleeve)
	for boom_side in [-1.0, 1.0]:
		var front := Vector3(0, 1.36, 0.03)
		var grip_start := Vector3(0.13 * boom_side, 1.32, 0.45)
		var grip_end := Vector3(0.15 * boom_side, 1.24, 1.10)
		Geometry.segment(rig, front, grip_start, 0.034, mast_material)
		Geometry.segment(rig, grip_start, grip_end, 0.034, rig_sleeve)
		Geometry.segment(rig, grip_end, clew, 0.032, mast_material)


func refresh_rig() -> void:
	# These are rig-specific materials; the board graphics keep their own palette.
	var palette: Array = RIG_PALETTES[settings.rig_colour]
	var sources := [rig_primary, rig_accent, rig_sleeve]
	for i in range(sources.size()):
		var source: StandardMaterial3D = sources[i]
		source.albedo_color = palette[i]
		_cloth_material(source).set_shader_parameter("sail_color", palette[i])


func _cloth_material(source: StandardMaterial3D) -> ShaderMaterial:
	if not cloth_materials.has(source):
		var material := ShaderMaterial.new()
		material.shader = SailCloth
		material.set_shader_parameter("sail_color", source.albedo_color)
		cloth_materials[source] = material
	return cloth_materials[source]


func _cloth_mesh(vertices: PackedVector3Array, material: StandardMaterial3D) -> void:
	var instance := Geometry.triangles(rig, vertices, _cloth_material(material))
	instance.extra_cull_margin = 0.6


func _cloth_segment(start: Vector3, finish: Vector3, radius: float, material: StandardMaterial3D) -> MeshInstance3D:
	# Bake the reinforcing rods into rig space, so the cloth shader bends
	# their vertices together with the sail panels.
	var instance := Geometry.segment(rig, start, finish, radius, material)
	var rod := instance.mesh as CylinderMesh
	rod.rings = 12
	var arrays := rod.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var normal_basis := instance.transform.basis.inverse().transposed()
	for i in range(vertices.size()):
		vertices[i] = instance.transform * vertices[i]
		normals[i] = (normal_basis * normals[i]).normalized()
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	var baked := ArrayMesh.new()
	baked.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	instance.mesh = baked
	instance.transform = Transform3D.IDENTITY
	instance.material_override = _cloth_material(material)
	instance.extra_cull_margin = 0.6
	return instance


func _sail_band(vertices: PackedVector3Array, luff: PackedVector3Array, leech: PackedVector3Array, i: int, start: float, finish: float) -> void:
	# A subdivided panel can curve across its chord instead of folding as one triangle.
	const STEPS := 6
	for row in range(STEPS):
		var a := float(row) / STEPS
		var b := float(row + 1) / STEPS
		var luff_a := luff[i].lerp(luff[i + 1], a)
		var luff_b := luff[i].lerp(luff[i + 1], b)
		var leech_a := leech[i].lerp(leech[i + 1], a)
		var leech_b := leech[i].lerp(leech[i + 1], b)
		for column in range(STEPS):
			var u := lerpf(start, finish, float(column) / STEPS)
			var v := lerpf(start, finish, float(column + 1) / STEPS)
			_quad(vertices, luff_a.lerp(leech_a, u), luff_a.lerp(leech_a, v),
				luff_b.lerp(leech_b, v), luff_b.lerp(leech_b, u))


func _animate_cloth(state: Sailing, time: float, delta: float, manoeuvring: bool) -> void:
	var airflow := smoothstep(3.0, 22.0, state.apparent_wind_speed)
	var load_factor := (0.30 if manoeuvring else 1.0) * (0.0 if state.wipeout_time > 0.0 else 1.0)
	var twist_target := side * airflow * lerpf(0.17, 0.50, airflow) * load_factor
	var draft_target := side * airflow * lerpf(0.035, 0.11, state.sail_power) * load_factor
	var response := 1.0 - exp(-delta * 8.0)
	sail_twist = lerpf(sail_twist, twist_target, response)
	sail_draft = lerpf(sail_draft, draft_target, response)
	for material: ShaderMaterial in cloth_materials.values():
		material.set_shader_parameter("twist", sail_twist)
		material.set_shader_parameter("draft", sail_draft)
		material.set_shader_parameter("sail_time", time)


func _build_rider() -> void:
	hip = Geometry.ellipsoid(rider, Vector3.ZERO, Vector3(0.36, 0.32, 0.30), shorts, 14, 7)
	rider.add_child(torso)
	torso_body = Geometry.ellipsoid(torso, Vector3.ZERO, Vector3(0.45, 0.55, 0.31), rashguard, 16, 8)
	# Outfit-specific graphics attach to the same animated torso.
	torso.add_child(rashguard_graphics)
	Geometry.ellipsoid(rashguard_graphics, Vector3(0, 0.055, 0.145), Vector3(0.29, 0.065, 0.025), cream)
	Geometry.ellipsoid(rashguard_graphics, Vector3(0, -0.01, 0.151), Vector3(0.26, 0.045, 0.025), cap_material)
	Geometry.ellipsoid(rashguard_graphics, Vector3(0.08, 0.075, -0.145), Vector3(0.105, 0.105, 0.025), cream)
	torso.add_child(wetsuit_graphics)
	for shoulder_side in [-1.0, 1.0]:
		Geometry.ellipsoid(wetsuit_graphics, Vector3(shoulder_side * 0.132, 0.14, 0.0), Vector3(0.18, 0.22, 0.28), rashguard)
	Geometry.segment(wetsuit_graphics, Vector3(0, 0.22, -0.085), Vector3(0, -0.17, -0.15), 0.012, stripe_material)
	rider.add_child(head)
	_build_face()
	_build_harness()
	for i in range(4):
		arm_segments.append(Geometry.segment(rider, Vector3.ZERO, Vector3.UP, 0.055, skin))
		leg_segments.append(Geometry.segment(rider, Vector3.ZERO, Vector3.UP, 0.082, wetsuit))
	for i in range(2):
		elbows.append(Geometry.ellipsoid(rider, Vector3.ZERO, Vector3(0.125, 0.125, 0.125), skin))
		knees.append(Geometry.ellipsoid(rider, Vector3.ZERO, Vector3(0.16, 0.16, 0.16), wetsuit))
		short_legs.append(Geometry.segment(rider, Vector3.ZERO, Vector3.UP, 0.106, shorts))
		short_cuffs.append(Geometry.segment(rider, Vector3.ZERO, Vector3.UP, 0.107, cream))
		hands.append(Geometry.ellipsoid(rider, Vector3.ZERO, Vector3(0.145, 0.14, 0.145), skin))
		feet.append(Geometry.ellipsoid(rider, Vector3.ZERO, Vector3(0.18, 0.12, 0.31), skin))
		hands[i].name = "LeftHand" if i == 0 else "RightHand"
		feet[i].name = "LeftFoot" if i == 0 else "RightFoot"
	refresh_appearance()


func refresh_appearance() -> void:
	var outfit := settings.rider_outfit
	var full_suit := outfit == "wetsuit"
	var bare_chest := outfit == "boardshorts"
	var covered_legs := full_suit or outfit == "rashguard_leggings"
	torso_body.material_override = skin if bare_chest else (wetsuit if full_suit else rashguard)
	hip.material_override = wetsuit if full_suit else shorts
	rashguard_graphics.visible = not bare_chest and not full_suit
	wetsuit_graphics.visible = full_suit
	for segment in arm_segments:
		segment.material_override = wetsuit if full_suit else skin
	for elbow in elbows:
		elbow.material_override = wetsuit if full_suit else skin
	for segment in leg_segments:
		segment.material_override = wetsuit if covered_legs else skin
	for knee in knees:
		knee.material_override = wetsuit if covered_legs else skin
	for i in range(short_legs.size()):
		short_legs[i].visible = not full_suit
		short_cuffs[i].visible = not full_suit
	surf_cap.visible = settings.rider_cap
	uncovered_hair.visible = not settings.rider_cap


func _build_harness() -> void:
	rider.add_child(harness)
	Geometry.ellipsoid(harness, Vector3.ZERO, Vector3(0.45, 0.17, 0.37), stripe_material, 16, 6)
	Geometry.ellipsoid(harness, Vector3(0, 0.025, 0.11), Vector3(0.43, 0.22, 0.17), wetsuit, 16, 6)
	Geometry.ellipsoid(harness, Vector3(0, 0.0, -0.17), Vector3(0.29, 0.085, 0.06), hook_material)
	Geometry.segment(harness, Vector3(0, 0, -0.18), Vector3(0, -0.045, -0.255), 0.027, hook_material)
	Geometry.segment(harness, Vector3(0, -0.045, -0.255), Vector3(0, 0.045, -0.265), 0.027, hook_material)
	for i in range(4):
		harness_lines.append(Geometry.segment(rider, Vector3.ZERO, Vector3.UP, 0.016, stripe_material))


func _pose_harness(hips: Vector3, body_yaw: float) -> void:
	harness.position = hips + Vector3.UP * 0.13
	harness.rotation.y = body_yaw
	var hook := harness.transform * Vector3(0, -0.015, -0.265)
	for i in range(2):
		var boom_side := -1.0 if i == 0 else 1.0
		var front := rig.transform * Vector3(boom_side * 0.14, 1.30, 0.62)
		var rear := rig.transform * Vector3(boom_side * 0.15, 1.26, 0.96)
		var hanging := (front + rear) * 0.5 - Vector3.UP * 0.43
		var attached := harness_blend > 0.55 and boom_side * side < -0.5
		var end := hook if attached else hanging
		Geometry.set_segment(harness_lines[i * 2], front, end, 0.016)
		Geometry.set_segment(harness_lines[i * 2 + 1], rear, end, 0.016)


func _build_face() -> void:
	# Face and cap are local to the animated head, whose forward axis is -Z.
	Geometry.ellipsoid(head, Vector3.ZERO, Vector3(0.42, 0.43, 0.39), skin, 18, 9)
	Geometry.ellipsoid(head, Vector3(0, 0.075, 0.075), Vector3(0.43, 0.31, 0.33), hair_material, 14, 7)
	uncovered_hair = Geometry.ellipsoid(head, Vector3(0, 0.13, 0.012), Vector3(0.43, 0.25, 0.39), hair_material, 18, 8)
	head.add_child(surf_cap)
	Geometry.ellipsoid(surf_cap, Vector3(0, 0.168, 0.018), Vector3(0.46, 0.24, 0.43), cap_material, 18, 8)
	Geometry.ellipsoid(surf_cap, Vector3(0, 0.112, -0.17), Vector3(0.43, 0.055, 0.25), cap_material, 16, 6)
	Geometry.ellipsoid(surf_cap, Vector3(0, 0.28, 0.005), Vector3(0.07, 0.045, 0.07), cream)
	for face_side in [-1.0, 1.0]:
		Geometry.ellipsoid(head, Vector3(face_side * 0.207, -0.026, 0.002), Vector3(0.085, 0.115, 0.08), skin, 14, 6)
		Geometry.ellipsoid(head, Vector3(face_side * 0.092, 0.035, -0.173), Vector3(0.060, 0.080, 0.028), face_dark, 14, 6)
		Geometry.ellipsoid(head, Vector3(face_side * 0.092 - 0.010, 0.049, -0.188), Vector3(0.018, 0.022, 0.011), cream, 10, 5)
		Geometry.ellipsoid(head, Vector3(face_side * 0.137, -0.036, -0.148), Vector3(0.070, 0.037, 0.024), cheeks)
		Geometry.ellipsoid(head, Vector3(face_side * 0.171, 0.082, -0.035), Vector3(0.080, 0.11, 0.12), hair_material)
	Geometry.ellipsoid(head, Vector3(0, -0.008, -0.194), Vector3(0.053, 0.047, 0.044), skin)
	var smile := [Vector3(-0.049, -0.071, -0.181), Vector3(-0.025, -0.087, -0.178), Vector3(0.025, -0.087, -0.178), Vector3(0.049, -0.071, -0.181)]
	for i in range(smile.size() - 1):
		Geometry.segment(head, smile[i], smile[i + 1], 0.008, face_dark)


func _build_spray() -> void:
	var droplet := SphereMesh.new()
	droplet.radius = 0.065
	droplet.height = 0.13
	droplet.radial_segments = 5
	droplet.rings = 2
	droplet.material = Geometry.material(Color("d9f9f3"), true)
	spray.mesh = droplet
	spray.amount = 90
	spray.lifetime = 0.55
	spray.local_coords = false
	spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	spray.emission_box_extents = Vector3(0.25, 0.06, 0.19)
	spray.direction = Vector3(0, 0.63, 0.85)
	spray.spread = 44.0
	spray.gravity = Vector3(0, -7.5, 0)
	spray.initial_velocity_min = 1.5
	spray.initial_velocity_max = 4.5
	spray.scale_amount_min = 0.35
	spray.scale_amount_max = 0.90
	spray.position = Vector3(0, 0.08, BOARD_STERN - 0.15)
	spray.emitting = false
	visual.add_child(spray)


func animate(state: Sailing, time: float, delta: float) -> void:
	planing_blend = move_toward(planing_blend, 1.0 if state.planing or state.airborne else 0.0, delta * (7.0 if state.planing else 4.0))
	var board_lift := lerpf(DISPLACEMENT_RIDE_HEIGHT, PLANING_RIDE_HEIGHT, planing_blend)
	var tuck := state.jump_tuck()
	var jump_pose := 1.0 if state.airborne else smoothstep(0.0, 0.65, state.landing_time)
	var water_y := state.air_y if state.airborne else Water.height(state.position, time)
	position = Vector3(state.position.x, water_y + board_lift, state.position.y)
	rotation.y = state.heading
	var tacking := state.manoeuvre == "TACK" and state.manoeuvre_time > 0.0 and state.wipeout_time == 0.0
	var gybing := state.manoeuvre == "GYBE" and state.manoeuvre_time > 0.0 and state.wipeout_time == 0.0
	var tack_progress := 1.0 - state.manoeuvre_time / Sailing.TACK_DURATION if tacking else 0.0
	var gybe_progress := 1.0 - state.manoeuvre_time / Sailing.GYBE_DURATION if gybing else 0.0
	# A fast board can still feel wind from ahead on a broad reach. Keep the
	# sheeted-in sailing stance until the apparent wind is aft or it is time
	# to prepare the assisted foot change near dead downwind.
	var preparing_run := state.point_of_sail >= 145.0 and (state.apparent_wind_angle >= 100.0 or state.point_of_sail >= 165.0)
	var running_target := 1.0 if preparing_run and not state.airborne and not tacking and state.wipeout_time == 0.0 else 0.0
	running_progress = move_toward(running_progress, running_target, delta * 3.0)
	# Wait for a committed turn towards dead downwind before releasing the rear strap.
	# Normal steering on a reach keeps both feet in their sailing positions.
	var entering_carve: bool = state.planing and state.point_of_sail >= settings.gybe_values.entry_angle and state.turn_rate * state.sail_side < -settings.gybe_values.turn_rate
	var carve_target := 1.0 if entering_carve and not tacking and not gybing and state.wipeout_time == 0.0 else 0.0
	carve_progress = move_toward(carve_progress, carve_target, delta * 3.4)
	if state.airborne:
		running_progress = 0.0
		carve_progress = 0.0
	if tacking:
		side = lerpf(-state.sail_side, state.sail_side, smoothstep(0.30, 0.74, tack_progress))
	elif gybing:
		side = lerpf(-state.sail_side, state.sail_side, smoothstep(0.43, 0.75, gybe_progress))
	else:
		side = move_toward(side, state.sail_side, delta * 2.8)
	var speed_ratio := clampf(state.speed / 14.0, 0.0, 1.0)
	var harness_target := 0.0
	if state.planing and state.landing_time <= 0.0 and not tacking and not gybing and state.wipeout_time == 0.0:
		harness_target = smoothstep(0.20, 0.70, state.sail_power) * smoothstep(5.0, 10.0, state.speed) * (1.0 - carve_progress) * (1.0 - running_progress)
	harness_blend = move_toward(harness_blend, harness_target, delta * 5.0)
	if tacking or gybing or state.airborne or state.wipeout_time > 0.0:
		harness_blend = 0.0
	_animate_cloth(state, time, delta, tacking or gybing)
	var fallen := state.wipeout_time > 0.0
	# Positive yaw turns toward the left rail, which a positive roll lowers.
	var banking := state.turn_rate * lerpf(0.21, 0.52, carve_progress)
	banking += side * state.sail_power * 0.06 * (1.0 - carve_progress)
	var wave_roll := Water.tilt(state.position, state.right(), 0.42, time)
	var wave_pitch := Water.tilt(state.position, state.forward(), 1.25, time)
	var roll := state.sail_side * 1.35 if fallen else banking + wave_roll
	var displacement_pitch := 0.015 + state.displacement_hump() * 0.07
	contact_bounce = move_toward(contact_bounce, 0.0, delta * 0.65)
	visual.position.y = contact_bounce
	var pitch := wave_pitch + lerpf(displacement_pitch, 0.065, planing_blend) + contact_bounce * 0.85
	if state.airborne:
		# Pop the nose first, draw the tail up in the tuck, then bring the
		# tail down on approach to the water. The raised windward rail
		# exposes the bottom of the board to the wind.
		var extension_pitch := 0.19 if state.vertical_speed < 0.0 else clampf(atan2(state.vertical_speed, maxf(state.speed, 0.1)) + 0.23, 0.35, 0.78)
		var tail_lift := tuck if state.vertical_speed < 0.0 else smoothstep(0.05, 0.32, state.jump_time)
		pitch = lerpf(extension_pitch, 0.15, tail_lift)
		roll = state.jump_bank() + state.turn_rate * 0.12
		visual.position.y = 0.0
	var board_response := 1.0 - exp(-delta * (18.0 if state.airborne else 8.0))
	visual.rotation.z = lerpf(visual.rotation.z, roll, board_response)
	visual.rotation.x = lerpf(visual.rotation.x, pitch, board_response)
	var sail_opening := lerpf(1.13, 0.15, state.trim)
	# A planing rig presents its foil at an angle to the apparent airflow.
	var apparent_opening := clampf(deg_to_rad(state.apparent_wind_angle - 17.0) + (state.ideal_trim - state.trim) * 0.90, 0.12, 1.48)
	sail_opening = lerpf(sail_opening, apparent_opening, planing_blend)
	if tacking:
		sail_opening = lerpf(sail_opening, 0.10, sin(tack_progress * PI))
	sail_opening = lerpf(sail_opening, PI * 0.5, running_progress)
	# The back hand draws in the clew through the float. A little easing
	# and a gradual blend back to sailing avoid a thrown-open rig on landing.
	var release_opening := 0.29 if state.airborne and state.vertical_speed >= 0.0 else 0.40
	var jump_opening := lerpf(release_opening, 0.13, tuck)
	sail_opening = lerpf(sail_opening, jump_opening, jump_pose)
	var run_support := running_progress
	if gybing:
		run_support = lerpf(1.0, running_progress, smoothstep(0.70, 1.0, gybe_progress))
	var sailing_rake := lerpf(0.20 * harness_blend, 0.23, run_support)
	var rig_lean := lerpf(-side * (0.08 + state.trim * 0.075), side * 0.30, harness_blend)
	var sailing_lean := lerpf(rig_lean, side * 0.08, run_support)
	if jump_pose > 0.0:
		# The universal joint lets the rig lay over toward the hanging rider,
		# independently of the bank and pitch of the hull.
		var sailing_basis := Basis.from_euler(Vector3(sailing_rake, sail_opening * side, sailing_lean))
		var mast_rake := lerpf(0.08, 0.16, tuck)
		var mast_lean := state.jump_rig_lean()
		var tilted_rig := Basis.from_euler(Vector3(mast_rake, sail_opening * side, mast_lean))
		var local_rig := visual.basis.inverse() * tilted_rig
		var target := sailing_basis.slerp(local_rig, jump_pose)
		var rig_response := 1.0 - exp(-delta * 15.0)
		if state.airborne and state.jump_time <= 0.06:
			# Sheet in briskly at release, before the body starts folding up.
			rig_response = 1.0 if state.jump_time <= delta * 1.5 else 1.0 - exp(-delta * 48.0)
		rig.basis = rig.basis.slerp(target, rig_response)
	else:
		if gybing:
			# Use the full forward sweep around the mast rather than the shortest arc.
			rig.rotation.y = Stance.gybe_sail_yaw(-state.sail_side, gybe_progress, sail_opening)
		else:
			rig.rotation.y = lerp_angle(rig.rotation.y, sail_opening * side, 1.0 - exp(-delta * 7.0))
		rig.rotation.x = sailing_rake
		rig.rotation.z = sailing_lean
	_pose_rider(state, tacking, tack_progress, gybing, gybe_progress, run_support, delta)
	spray.emitting = state.speed > 2.0 and not fallen and not state.airborne
	spray.speed_scale = lerpf(0.45, 1.20, speed_ratio) + planing_blend * 0.20
	var spray_intensity := lerpf(speed_ratio * 0.28, 0.42 + speed_ratio * 0.58, planing_blend)
	spray.scale_amount_max = lerpf(0.32, 0.98, spray_intensity)
	if state.landing_time > 0.0:
		spray.scale_amount_max += state.landing_time * 0.9
		spray.speed_scale += state.landing_time * 0.8


func _pose_rider(state: Sailing, tacking: bool, tack_progress: float, gybing: bool, gybe_progress: float, run_support: float, delta: float) -> void:
	var aerial_pose := 1.0 if state.airborne else smoothstep(0.0, 0.65, state.landing_time)
	var body_yaw := Stance.yaw(side) * (1.0 - running_progress) * (1.0 - 0.13 * harness_blend)
	body_yaw = lerpf(body_yaw, Stance.yaw(side) * 0.82, aerial_pose)
	var foot_targets := Stance.running_feet(side, running_progress, carve_progress)
	var hand_targets := Stance.running_grips(side, running_progress, rig.transform)
	if tacking:
		var from_side := -state.sail_side
		body_yaw = Stance.tack_yaw(from_side, tack_progress)
		foot_targets = Stance.tack_feet(from_side, tack_progress)
		hand_targets = Stance.tack_grips(from_side, tack_progress, rig.transform)
	elif gybing:
		var from_side := -state.sail_side
		body_yaw = Stance.gybe_yaw(from_side, gybe_progress, running_progress)
		foot_targets = Stance.gybe_feet(from_side, gybe_progress, running_progress)
	var facing := Vector3(-sin(body_yaw), 0.0, -cos(body_yaw))
	var body_right := Vector3(cos(body_yaw), 0.0, -sin(body_yaw))
	var center := (foot_targets[0] + foot_targets[1]) * 0.5
	var stance_width := foot_targets[0].distance_to(foot_targets[1])
	var hip_height := 0.66 - clampf((stance_width - 0.70) * 0.23, 0.0, 0.18) - run_support * 0.08
	var tuck := state.jump_tuck()
	if state.airborne:
		# Bring the grip a little closer together along the existing boom so
		# both arms can hang from the raised rig with softly bent elbows.
		var left_grip := hand_targets[0]
		var right_grip := hand_targets[1]
		hand_targets[0] = left_grip.lerp(right_grip, 0.18 * tuck)
		hand_targets[1] = right_grip.lerp(left_grip, 0.18 * tuck)
	var landing_crouch := smoothstep(0.24, 0.65, state.landing_time)
	hip_height -= 0.10 * landing_crouch
	center.y = Stance.DECK_Y
	var lean := 0.13 + state.sail_power * 0.23
	if tacking:
		lean *= 1.0 - 0.85 * sin(tack_progress * PI)
	lean = lerpf(lean, -0.17, run_support)
	# Hang the whole body away from the mast on the harness line. The hips
	# move beyond the windward rail and the front leg takes a straighter stance.
	var steering_lean := -state.turn_rate * 0.16 * harness_blend
	var weight_shift := Vector3(steering_lean, -0.16 * harness_blend, -0.06 * carve_progress)
	var hips := center + Vector3.UP * hip_height - facing * (0.04 + 0.50 * harness_blend) + weight_shift
	lean = lerpf(lean, 0.40, harness_blend)
	var shoulder_height := lerpf(0.44, 0.40, harness_blend)
	var body_up := Vector3.UP
	if aerial_pose > 0.0:
		# Hang further outside the windward rail and lift the board alongside
		# the hips. Unfold into a taller stance before the tail touches down.
		var deck_center := visual.basis * center
		var air_hips := Vector3(-side * lerpf(0.65, 0.63, tuck), deck_center.y + lerpf(0.50, -0.12, tuck), deck_center.z + lerpf(0.06, -0.13, tuck))
		hips = hips.lerp(visual.basis.inverse() * air_hips, aerial_pose)
		# Recline underneath the boom as the rig lays over. An upright torso
		# would put the rider's large toy head through the sail at full tuck.
		var recline := deg_to_rad(62.0) * tuck
		var hanging_up := Vector3(-side * sin(recline), cos(recline), 0.0)
		body_up = Vector3.UP.lerp(visual.basis.inverse() * hanging_up, aerial_pose).normalized()
		lean = lerpf(lean, 0.035 * tuck, aerial_pose)
		body_right = body_right.slide(body_up).normalized()
	var shoulders := hips + body_up * shoulder_height - facing * lean
	if aerial_pose > 0.0:
		# Ease the change from hanging outboard to the seated tuck, so the
		# body follows the rising board instead of switching poses in one frame.
		var previous_hips := hip.position
		var previous_shoulders := torso.position * 2.0 - previous_hips
		var response := 1.0 - exp(-delta * (32.0 if state.airborne and state.jump_time <= 0.06 else 15.0))
		hips = previous_hips.lerp(hips, response)
		shoulders = previous_shoulders.lerp(shoulders, response)
		# Keep both hands within reach as the mast pivots. The sailor's
		# center of mass follows the boom rather than stretching the arms.
		var reach_budget := 0.16 * aerial_pose
		for _pass_index in range(2):
			for i in range(2):
				var offset := -0.16 if i == 0 else 0.16
				var reach := hand_targets[i] - (shoulders + body_right * offset)
				var excess := maxf(0.0, reach.length() - 0.615)
				var direction := reach.normalized()
				var correction_length := minf(excess, reach_budget)
				for leg in range(2):
					var hip_offset := -0.115 if leg == 0 else 0.115
					var leg_vector := hips + body_right * hip_offset - foot_targets[leg]
					var leg_limit := maxf(0.72, leg_vector.length())
					var projection := leg_vector.dot(direction)
					var available := -projection + sqrt(maxf(0.0, projection * projection + leg_limit * leg_limit - leg_vector.length_squared()))
					correction_length = minf(correction_length, maxf(0.0, available))
				var correction := direction * correction_length
				reach_budget -= correction_length
				hips += correction
				shoulders += correction
	_pose_harness(hips, body_yaw)
	if gybing:
		var from_side := -state.sail_side
		var free_hand := shoulders + body_right * from_side * 0.23 + facing * 0.26 - Vector3.UP * 0.17
		hand_targets = Stance.gybe_grips(from_side, gybe_progress, rig.transform, free_hand, running_progress)
	var neck_up := body_up
	if aerial_pose > 0.0:
		neck_up = (shoulders - hips).normalized()
	var head_at := shoulders + neck_up * 0.29 + facing * 0.02
	hip.position = hips
	hip.rotation.y = body_yaw
	torso.position = (hips + shoulders) * 0.5
	if aerial_pose > 0.0:
		var torso_up := (shoulders - hips).normalized()
		var torso_forward := facing.slide(torso_up).normalized()
		torso.basis = Basis(torso_forward.cross(torso_up).normalized(), torso_up, -torso_forward)
	else:
		torso.rotation = Vector3(atan2(lean, shoulder_height), body_yaw, 0.0)
	head.position = head_at
	# Look toward the bow while keeping the neck within a natural turning range.
	var head_yaw := body_yaw + clampf(angle_difference(body_yaw, 0.0), -PI * 0.5, PI * 0.5)
	var head_basis := Basis.from_euler(Vector3(0.0, head_yaw, 0.0))
	head.basis = head_basis
	if aerial_pose > 0.0:
		var head_up := neck_up.lerp(visual.basis.inverse() * Vector3.UP, 0.35).normalized()
		var head_forward := (visual.basis.inverse() * -head_basis.z).slide(head_up).normalized()
		var aerial_head := Basis(head_forward.cross(head_up).normalized(), head_up, -head_forward)
		head.basis = head_basis.slerp(aerial_head, aerial_pose)
	for i in range(2):
		var offset := -1.0 if i == 0 else 1.0
		var foot: Vector3 = foot_targets[i]
		var hip_joint := hips + body_right * offset * 0.115
		var knee := (hips + foot) * 0.5 + facing * 0.11 + Vector3.UP * 0.035
		var front_foot := (i == 0 and side > 0.0) or (i == 1 and side < 0.0)
		var bend := 0.025 if front_foot else 0.13
		var loaded_knee := (hip_joint + foot) * 0.5 + facing * bend + Vector3.UP * (0.025 if front_foot else 0.06)
		knee = knee.lerp(loaded_knee, harness_blend)
		if aerial_pose > 0.0:
			var knee_direction := facing + body_up * (0.35 if front_foot else 0.70)
			var bent_knee := _bent_joint(hip_joint, foot, 0.36, 0.34, knee_direction)
			knee = knee.lerp(bent_knee, aerial_pose)
		Geometry.set_segment(leg_segments[i * 2], hip_joint, knee, 0.089)
		Geometry.set_segment(leg_segments[i * 2 + 1], knee, foot, 0.067)
		# Shorts move with the thigh, including through each tack and gybe.
		Geometry.set_segment(short_legs[i], hip_joint, hip_joint.lerp(knee, 0.67), 0.106)
		Geometry.set_segment(short_cuffs[i], hip_joint.lerp(knee, 0.60), hip_joint.lerp(knee, 0.67), 0.107)
		knees[i].position = knee
		feet[i].position = foot
		feet[i].rotation.y = lerp_angle(body_yaw, Stance.yaw(side), harness_blend)
		var shoulder := shoulders + body_right * offset * 0.16
		var grip: Vector3 = hand_targets[i] + rig.transform.basis.y * 0.035 * harness_blend
		var elbow := (shoulder + grip) * 0.5 - facing * lerpf(0.08, 0.015, harness_blend) - Vector3.UP * lerpf(0.10, 0.055, harness_blend)
		if aerial_pose > 0.0:
			var elbow_direction := -body_up - facing * (0.15 if front_foot else 0.65)
			var bent_elbow := _bent_joint(shoulder, grip, 0.32, 0.30, elbow_direction)
			elbow = elbow.lerp(bent_elbow, aerial_pose)
		Geometry.set_segment(arm_segments[i * 2], shoulder, elbow, 0.066)
		Geometry.set_segment(arm_segments[i * 2 + 1], elbow, grip, 0.048)
		elbows[i].position = elbow
		hands[i].position = grip
		# Flat, lightly resting palms while the harness supports the rig.
		hands[i].scale = Vector3(0.145, lerpf(0.14, 0.095, harness_blend), 0.145)


func _bent_joint(start: Vector3, end: Vector3, upper: float, lower: float, bend_direction: Vector3) -> Vector3:
	# Two-bone geometry keeps the knee/elbow bends consistent as the board
	# moves underneath the rider. Scale only if a stylised grip is out of reach.
	var separation := end - start
	var distance := maxf(0.001, separation.length())
	var axis := separation / distance
	var extension := maxf(1.0, distance / (upper + lower - 0.002))
	upper *= extension
	lower *= extension
	var along := (upper * upper - lower * lower + distance * distance) / (2.0 * distance)
	var bend := sqrt(maxf(0.0, upper * upper - along * along))
	var perpendicular := bend_direction.slide(axis).normalized()
	return start + axis * along + perpendicular * bend
