extends RefCounted
## Survey-derived metric terrain. X points east, Z points south.

const HEIGHT_TEXTURE = preload("res://assets/maps/broadwater-height.png")
const SHEARWATER_TEXTURE = preload("res://assets/maps/shearwater-height.png")
const GRID_WIDTH := 885
const GRID_HEIGHT := 943
const STEP := 10.04086761914
const ORIGIN := Vector2(-4438.06348766, -4729.24864962)
const SIZE := Vector2((GRID_WIDTH - 1) * STEP, (GRID_HEIGHT - 1) * STEP)
const START := Vector2(-1610.0, 565.0)
const SHEARWATER_GRID_HEIGHT := 1000
const SHEARWATER_ORIGIN := ORIGIN - Vector2(0.0, STEP * 400.0)
const SHEARWATER_START := Vector2(-2060.0, -4625.0)
const OFFSHORE_DEPTH := 22.0

static var location_index := 1
static var grid_height := GRID_HEIGHT
static var origin := ORIGIN
static var size := SIZE
static var start_position := START
static var heights := PackedFloat32Array()
static var texture: ImageTexture


static func set_location(index: int) -> void:
	if location_index != index:
		location_index = index
		grid_height = SHEARWATER_GRID_HEIGHT if index == 2 else GRID_HEIGHT
		origin = SHEARWATER_ORIGIN if index == 2 else ORIGIN
		size = Vector2((GRID_WIDTH - 1) * STEP, (grid_height - 1) * STEP)
		start_position = SHEARWATER_START if index == 2 else START
		texture = null
	load_terrain()


static func load_terrain() -> void:
	if texture != null:
		return
	var source := SHEARWATER_TEXTURE if location_index == 2 else HEIGHT_TEXTURE
	var image := source.get_image()
	image.convert(Image.FORMAT_RGB8)
	var bytes := image.get_data()
	heights.resize(GRID_WIDTH * grid_height)
	for i in range(heights.size()):
		heights[i] = float(int(bytes[i * 3]) * 256 + int(bytes[i * 3 + 1])) * 0.01 - 32.0
	var float_image := Image.create_from_data(GRID_WIDTH, grid_height, false, Image.FORMAT_RF, heights.to_byte_array())
	texture = ImageTexture.create_from_image(float_image)


static func contains(at: Vector2, margin: float = 0.0) -> bool:
	return Rect2(origin, size).grow(-margin).has_point(at)


static func elevation_at_grid(x: int, z: int) -> float:
	return heights[clampi(z, 0, grid_height - 1) * GRID_WIDTH + clampi(x, 0, GRID_WIDTH - 1)]


static func elevation(at: Vector2) -> float:
	if not contains(at):
		return -OFFSHORE_DEPTH
	var grid := (at - origin) / STEP
	var x := mini(int(grid.x), GRID_WIDTH - 2)
	var z := mini(int(grid.y), grid_height - 2)
	var fraction := grid - Vector2(x, z)
	var i := z * GRID_WIDTH + x
	# Same interpolation as the RF elevation texture in the water shader.
	return lerpf(lerpf(heights[i], heights[i + 1], fraction.x), lerpf(heights[i + GRID_WIDTH], heights[i + GRID_WIDTH + 1], fraction.x), fraction.y)


static func shore_sample(at: Vector2, tide: float) -> Dictionary:
	var depth := tide - elevation(at)
	var gradient := Vector2(elevation(at - Vector2(STEP, 0)) - elevation(at + Vector2(STEP, 0)), elevation(at - Vector2(0, STEP)) - elevation(at + Vector2(0, STEP))) / (2.0 * STEP)
	var slope := gradient.length()
	if slope < 0.001:
		return {"point": at, "seaward": Vector2.ZERO, "distance": INF if depth >= 0 else -INF, "depth": maxf(depth, 0.0)}
	var normal := gradient / slope
	var distance := depth / slope
	return {"point": at - normal * distance, "seaward": normal, "distance": distance, "depth": maxf(depth, 0.0)}
