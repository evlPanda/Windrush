extends RefCounted
## Small mesh-building tools for the original low-poly prototype assets.


static func material(color: Color, unshaded: bool = false) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.roughness = 0.82
	result.cull_mode = BaseMaterial3D.CULL_DISABLED
	if unshaded:
		result.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if color.a < 1.0:
		result.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return result


static func add_mesh(parent: Node3D, mesh: Mesh, mat: Material, at: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = mat
	instance.position = at
	parent.add_child(instance)
	return instance


static func ellipsoid(parent: Node3D, at: Vector3, size: Vector3, mat: Material, segments: int = 10, rings: int = 5) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = segments
	mesh.rings = rings
	var instance := add_mesh(parent, mesh, mat, at)
	instance.scale = size
	return instance


static func cylinder(parent: Node3D, at: Vector3, radius: float, height: float, mat: Material, sides: int = 10) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	return add_mesh(parent, mesh, mat, at)


static func segment(parent: Node3D, start: Vector3, finish: Vector3, radius: float, mat: Material) -> MeshInstance3D:
	var node := cylinder(parent, Vector3.ZERO, 1.0, 1.0, mat, 8)
	set_segment(node, start, finish, radius)
	return node


static func set_segment(node: MeshInstance3D, start: Vector3, finish: Vector3, radius: float) -> void:
	var difference := finish - start
	var length := maxf(difference.length(), 0.001)
	var direction := difference / length
	if difference.length_squared() < 0.000001:
		direction = Vector3.UP
	var rotation_basis := Basis(Quaternion(Vector3.UP, direction))
	node.transform = Transform3D(rotation_basis.scaled_local(Vector3(radius, length, radius)), (start + finish) * 0.5)


static func triangles(parent: Node3D, vertices: PackedVector3Array, mat: Material) -> MeshInstance3D:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for vertex in vertices:
		surface.add_vertex(vertex)
	surface.generate_normals()
	return add_mesh(parent, surface.commit(), mat)
