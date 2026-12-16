class_name MapTerrain
extends Node2D

## 根据地图预设构建外围墙、内部墙、斜面墙与屏障的视觉和碰撞。
## 墙与斜面墙在碰撞层 1（与旧外墙相同），同时阻挡球员与球；
## 屏障在碰撞层 4（掩码值 8），只被球的掩码包含，不阻挡球员。

const WALL_COLOR := Color(0, 0, 0, 1)
const BARRIER_FILL_COLOR := Color(0.5, 0.55, 0.62, 0.45)
const BARRIER_OUTLINE_COLOR := Color(0.78, 0.84, 0.92, 0.9)
const WALL_LAYER := 1
const BARRIER_LAYER := 8

var field_bounds := Rect2(-240, -144, 480, 288)
var map_preset: MapPreset


func _ready() -> void:
	_build_collision()
	queue_redraw()


func _draw() -> void:
	for cell in _wall_cells():
		draw_rect(_cell_rect(cell), WALL_COLOR)

	if map_preset == null:
		return

	for orientation in MapPreset.SLOPE_ORIENTATIONS:
		for cell in map_preset.get_slope_cells(orientation):
			var points := MapPreset.slope_triangle_points(_cell_rect(cell), orientation)
			draw_colored_polygon(points, WALL_COLOR)

	for cell in map_preset.barrier_cells:
		var rect := _cell_rect(cell)
		draw_rect(rect, BARRIER_FILL_COLOR)
		draw_rect(rect, BARRIER_OUTLINE_COLOR, false, 1.0)


func _build_collision() -> void:
	var cell_width := _cell_width()
	var cell_shape := RectangleShape2D.new()
	cell_shape.size = Vector2(cell_width, cell_width)

	var wall_cells := _wall_cells()
	var has_slopes := _has_slope_cells()
	if not wall_cells.is_empty() or has_slopes:
		var wall_body := StaticBody2D.new()
		wall_body.name = "WallColliders"
		wall_body.collision_layer = WALL_LAYER
		wall_body.collision_mask = 0
		add_child(wall_body)
		if not wall_cells.is_empty():
			_add_cell_shapes(wall_body, wall_cells, cell_shape, cell_width)
		if has_slopes:
			_add_slope_shapes(wall_body, cell_width)

	if map_preset != null and not map_preset.barrier_cells.is_empty():
		var barrier_body := StaticBody2D.new()
		barrier_body.name = "BarrierColliders"
		barrier_body.collision_layer = BARRIER_LAYER
		barrier_body.collision_mask = 0
		add_child(barrier_body)
		_add_cell_shapes(barrier_body, map_preset.barrier_cells, cell_shape, cell_width)


func _add_cell_shapes(body: StaticBody2D, cells: Array[Vector2i], shape: Shape2D, cell_width: float) -> void:
	for cell in cells:
		var collision := CollisionShape2D.new()
		collision.shape = shape
		collision.position = field_bounds.position + (Vector2(cell) + Vector2(0.5, 0.5)) * cell_width
		body.add_child(collision)


func _add_slope_shapes(body: StaticBody2D, cell_width: float) -> void:
	for orientation in MapPreset.SLOPE_ORIENTATIONS:
		var cells := map_preset.get_slope_cells(orientation)
		if cells.is_empty():
			continue

		var shape := ConvexPolygonShape2D.new()
		shape.set_point_cloud(
			MapPreset.slope_triangle_points(Rect2(0.0, 0.0, cell_width, cell_width), orientation)
		)
		for cell in cells:
			var collision := CollisionShape2D.new()
			collision.shape = shape
			collision.position = field_bounds.position + Vector2(cell) * cell_width
			body.add_child(collision)


func _has_slope_cells() -> bool:
	if map_preset == null:
		return false
	for orientation in MapPreset.SLOPE_ORIENTATIONS:
		if not map_preset.get_slope_cells(orientation).is_empty():
			return true
	return false


## 外围墙环与内部墙格（外围墙的格子坐标以内部网格为基准，向外多出一圈）。
func _wall_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var size := _grid_size()
	var opening_start := maxi((size.y - MapPreset.GOAL_OPENING_CELLS) / 2, 0)
	var opening_end := opening_start + MapPreset.GOAL_OPENING_CELLS

	for x in range(-1, size.x + 1):
		cells.append(Vector2i(x, -1))
		cells.append(Vector2i(x, size.y))

	for y in range(0, size.y):
		if y >= opening_start and y < opening_end:
			continue
		cells.append(Vector2i(-1, y))
		cells.append(Vector2i(size.x, y))

	if map_preset != null:
		for cell in map_preset.wall_cells:
			cells.append(cell)
	return cells


func _grid_size() -> Vector2i:
	if map_preset == null:
		return Vector2i(15, 9)
	return Vector2i(maxi(map_preset.width_cells, 1), maxi(map_preset.height_cells, 1))


func _cell_width() -> float:
	return field_bounds.size.x / float(_grid_size().x)


func _cell_rect(cell: Vector2i) -> Rect2:
	var cell_width := _cell_width()
	var origin := field_bounds.position + Vector2(cell) * cell_width
	return Rect2(origin, Vector2(cell_width, cell_width))
