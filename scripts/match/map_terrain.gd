class_name MapTerrain
extends Node2D

## 根据地图预设构建外围墙、内部墙、斜面墙、圆角墙、圆柱、屏障与弹力墙的视觉和碰撞。
## 墙、斜面墙、圆角墙与圆柱在碰撞层 1，同时阻挡球员与球；
## 屏障在碰撞层 4（掩码值 8），只被球的掩码包含，不阻挡球员；
## 弹力墙同时位于层 1 与层 4，既阻挡球员也阻挡球并在球反射后加速。

const WALL_COLOR := Color(0, 0, 0, 1)
const BARRIER_FILL_COLOR := Color(0.5, 0.55, 0.62, 0.45)
const BARRIER_OUTLINE_COLOR := Color(0.78, 0.84, 0.92, 0.9)
const BOUNCE_WALL_COLOR := Color(1.0, 0.45, 0.72, 1.0)
const WALL_LAYER := 1
const BARRIER_LAYER := 8
const BOUNCE_WALL_LAYER := WALL_LAYER | BARRIER_LAYER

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

	_draw_wall_shapes()
	_draw_barrier_shapes()
	_draw_bounce_shapes()


func _draw_wall_shapes() -> void:
	for orientation in MapPreset.SLOPE_ORIENTATIONS:
		for cell in map_preset.get_slope_cells(orientation):
			draw_colored_polygon(MapPreset.slope_triangle_points(_cell_rect(cell), orientation), WALL_COLOR)
		for cell in map_preset.get_round_wall_cells(orientation):
			draw_colored_polygon(MapPreset.round_wall_polygon_points(_cell_rect(cell), orientation), WALL_COLOR)

	var radius := _cell_width() * 0.5
	for cell in map_preset.cylinder_cells:
		draw_circle(_cell_rect(cell).get_center(), radius, WALL_COLOR)


func _draw_barrier_shapes() -> void:
	for cell in map_preset.barrier_cells:
		var rect := _cell_rect(cell)
		draw_rect(rect, BARRIER_FILL_COLOR)
		draw_rect(rect, BARRIER_OUTLINE_COLOR, false, 1.0)

	for orientation in MapPreset.SLOPE_ORIENTATIONS:
		for cell in map_preset.get_barrier_slope_cells(orientation):
			_draw_barrier_polygon(MapPreset.slope_triangle_points(_cell_rect(cell), orientation))
		for cell in map_preset.get_barrier_round_wall_cells(orientation):
			_draw_barrier_polygon(MapPreset.round_wall_polygon_points(_cell_rect(cell), orientation))

	var radius := _cell_width() * 0.5
	for cell in map_preset.barrier_cylinder_cells:
		var center := _cell_rect(cell).get_center()
		draw_circle(center, radius, BARRIER_FILL_COLOR)
		draw_arc(center, radius, 0.0, TAU, 24, BARRIER_OUTLINE_COLOR, 1.0)


func _draw_bounce_shapes() -> void:
	for cell in map_preset.bounce_wall_cells:
		draw_rect(_cell_rect(cell), BOUNCE_WALL_COLOR)

	for orientation in MapPreset.SLOPE_ORIENTATIONS:
		for cell in map_preset.get_bounce_slope_cells(orientation):
			draw_colored_polygon(MapPreset.slope_triangle_points(_cell_rect(cell), orientation), BOUNCE_WALL_COLOR)
		for cell in map_preset.get_bounce_round_wall_cells(orientation):
			draw_colored_polygon(
				MapPreset.round_wall_polygon_points(_cell_rect(cell), orientation),
				BOUNCE_WALL_COLOR
			)

	var radius := _cell_width() * 0.5
	for cell in map_preset.bounce_cylinder_cells:
		draw_circle(_cell_rect(cell).get_center(), radius, BOUNCE_WALL_COLOR)


func _draw_barrier_polygon(points: PackedVector2Array) -> void:
	draw_colored_polygon(points, BARRIER_FILL_COLOR)
	for index in range(points.size()):
		draw_line(
			points[index],
			points[(index + 1) % points.size()],
			BARRIER_OUTLINE_COLOR,
			1.0
		)


func _build_collision() -> void:
	var cell_width := _cell_width()
	var cell_shape := RectangleShape2D.new()
	cell_shape.size = Vector2(cell_width, cell_width)
	var cylinder_shape := CircleShape2D.new()
	cylinder_shape.radius = cell_width * 0.5

	var wall_body := StaticBody2D.new()
	wall_body.name = "WallColliders"
	wall_body.collision_layer = WALL_LAYER
	wall_body.collision_mask = 0
	add_child(wall_body)
	_add_cell_shapes(wall_body, _wall_cells(), cell_shape, cell_width)
	if map_preset != null:
		_add_polygon_shapes(wall_body, Callable(map_preset, "get_slope_cells"), cell_width, false)
		_add_polygon_shapes(wall_body, Callable(map_preset, "get_round_wall_cells"), cell_width, true)
		_add_cylinder_shapes(wall_body, map_preset.cylinder_cells, cylinder_shape, cell_width)

	if map_preset != null and _has_barrier_shapes(cell_width):
		var barrier_body := StaticBody2D.new()
		barrier_body.name = "BarrierColliders"
		barrier_body.collision_layer = BARRIER_LAYER
		barrier_body.collision_mask = 0
		add_child(barrier_body)
		_add_cell_shapes(barrier_body, map_preset.barrier_cells, cell_shape, cell_width)
		_add_polygon_shapes(barrier_body, Callable(map_preset, "get_barrier_slope_cells"), cell_width, false)
		_add_polygon_shapes(barrier_body, Callable(map_preset, "get_barrier_round_wall_cells"), cell_width, true)
		_add_cylinder_shapes(barrier_body, map_preset.barrier_cylinder_cells, cylinder_shape, cell_width)

	if map_preset != null and _has_bounce_shapes():
		var bounce_body := StaticBody2D.new()
		bounce_body.name = "BounceColliders"
		bounce_body.collision_layer = BOUNCE_WALL_LAYER
		bounce_body.collision_mask = 0
		bounce_body.set_meta("bounce_wall", true)
		add_child(bounce_body)
		_add_cell_shapes(bounce_body, map_preset.bounce_wall_cells, cell_shape, cell_width)
		_add_polygon_shapes(bounce_body, Callable(map_preset, "get_bounce_slope_cells"), cell_width, false)
		_add_polygon_shapes(bounce_body, Callable(map_preset, "get_bounce_round_wall_cells"), cell_width, true)
		_add_cylinder_shapes(bounce_body, map_preset.bounce_cylinder_cells, cylinder_shape, cell_width)


func _add_cell_shapes(body: StaticBody2D, cells: Array, shape: Shape2D, cell_width: float) -> void:
	for cell in cells:
		var collision := CollisionShape2D.new()
		collision.shape = shape
		collision.position = field_bounds.position + (Vector2(cell) + Vector2(0.5, 0.5)) * cell_width
		body.add_child(collision)


## 添加按格子角落定位的三角斜面或圆角墙碰撞。
func _add_polygon_shapes(
	body: StaticBody2D,
	getter: Callable,
	cell_width: float,
	is_round_wall: bool
) -> void:
	for orientation in MapPreset.SLOPE_ORIENTATIONS:
		var cells: Array = getter.call(orientation)
		if cells.is_empty():
			continue
		var local_points: PackedVector2Array
		if is_round_wall:
			local_points = MapPreset.round_wall_polygon_points(
				Rect2(0.0, 0.0, cell_width, cell_width),
				orientation
			)
		else:
			local_points = MapPreset.slope_triangle_points(
				Rect2(0.0, 0.0, cell_width, cell_width),
				orientation
			)
		var shape := ConvexPolygonShape2D.new()
		shape.set_point_cloud(local_points)
		for cell in cells:
			var collision := CollisionShape2D.new()
			collision.shape = shape
			collision.position = field_bounds.position + Vector2(cell) * cell_width
			body.add_child(collision)


func _add_cylinder_shapes(
	body: StaticBody2D,
	cells: Array,
	shape: Shape2D,
	cell_width: float
) -> void:
	for cell in cells:
		var collision := CollisionShape2D.new()
		collision.shape = shape
		collision.position = field_bounds.position + (Vector2(cell) + Vector2(0.5, 0.5)) * cell_width
		body.add_child(collision)


func _has_barrier_shapes(_cell_width: float) -> bool:
	if map_preset == null:
		return false
	if not map_preset.barrier_cells.is_empty() or not map_preset.barrier_cylinder_cells.is_empty():
		return true
	for orientation in MapPreset.SLOPE_ORIENTATIONS:
		if not map_preset.get_barrier_slope_cells(orientation).is_empty():
			return true
		if not map_preset.get_barrier_round_wall_cells(orientation).is_empty():
			return true
	return false


func _has_bounce_shapes() -> bool:
	if map_preset == null:
		return false
	if not map_preset.bounce_wall_cells.is_empty() or not map_preset.bounce_cylinder_cells.is_empty():
		return true
	for orientation in MapPreset.SLOPE_ORIENTATIONS:
		if not map_preset.get_bounce_slope_cells(orientation).is_empty():
			return true
		if not map_preset.get_bounce_round_wall_cells(orientation).is_empty():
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
