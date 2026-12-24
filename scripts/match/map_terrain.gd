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
	var layout := get_shape_layout()
	var cell_width: float = layout["cell_width"]
	var cell_shape := RectangleShape2D.new()
	cell_shape.size = Vector2(cell_width, cell_width)
	var cylinder_shape := CircleShape2D.new()
	cylinder_shape.radius = cell_width * 0.5

	var wall_body := StaticBody2D.new()
	wall_body.name = "WallColliders"
	wall_body.collision_layer = WALL_LAYER
	wall_body.collision_mask = 0
	add_child(wall_body)
	var wall_layout: Dictionary = layout["wall"]
	_add_layout_shapes(wall_body, wall_layout, cell_shape, cylinder_shape, cell_width)

	if layout.has("barrier"):
		var barrier_body := StaticBody2D.new()
		barrier_body.name = "BarrierColliders"
		barrier_body.collision_layer = BARRIER_LAYER
		barrier_body.collision_mask = 0
		add_child(barrier_body)
		var barrier_layout: Dictionary = layout["barrier"]
		_add_layout_shapes(barrier_body, barrier_layout, cell_shape, cylinder_shape, cell_width)

	if layout.has("bounce"):
		var bounce_body := StaticBody2D.new()
		bounce_body.name = "BounceColliders"
		bounce_body.collision_layer = BOUNCE_WALL_LAYER
		bounce_body.collision_mask = 0
		bounce_body.set_meta("bounce_wall", true)
		add_child(bounce_body)
		var bounce_layout: Dictionary = layout["bounce"]
		_add_layout_shapes(bounce_body, bounce_layout, cell_shape, cylinder_shape, cell_width)


## 由当前地图预设生成碰撞与 3D 地形表现共用的形状布局；不缓存，预设变化后可重新读取。
func get_shape_layout() -> Dictionary:
	var cell_width := _cell_width()
	var layout: Dictionary = {
		"cell_width": cell_width,
		"field_bounds": field_bounds,
	}
	var slope_getter := Callable()
	var round_getter := Callable()
	var cylinder_cells: Array[Vector2i] = []
	if map_preset != null:
		slope_getter = Callable(map_preset, "get_slope_cells")
		round_getter = Callable(map_preset, "get_round_wall_cells")
		cylinder_cells = map_preset.cylinder_cells
	layout["wall"] = _build_category_layout(
		_wall_cells(), slope_getter, round_getter, cylinder_cells, "wall")
	if map_preset != null and _has_barrier_shapes(cell_width):
		layout["barrier"] = _build_category_layout(
			map_preset.barrier_cells,
			Callable(map_preset, "get_barrier_slope_cells"),
			Callable(map_preset, "get_barrier_round_wall_cells"),
			map_preset.barrier_cylinder_cells,
			"barrier")
	if map_preset != null and _has_bounce_shapes():
		layout["bounce"] = _build_category_layout(
			map_preset.bounce_wall_cells,
			Callable(map_preset, "get_bounce_slope_cells"),
			Callable(map_preset, "get_bounce_round_wall_cells"),
			map_preset.bounce_cylinder_cells,
			"bounce")
	return layout


func _build_category_layout(
	cells: Array,
	slope_getter: Callable,
	round_getter: Callable,
	cylinder_cells: Array,
	shape_key_prefix: String
) -> Dictionary:
	var cell_width := _cell_width()
	var cell_rect := Rect2(0.0, 0.0, cell_width, cell_width)
	var cell_list: Array[Vector2i] = []
	for cell in cells:
		cell_list.append(Vector2i(cell))
	var cylinder_list: Array[Vector2i] = []
	for cell in cylinder_cells:
		cylinder_list.append(Vector2i(cell))
	var polygons: Array[Dictionary] = []
	_append_polygon_layout(
		polygons, slope_getter, cell_rect, false, "%s_slope" % shape_key_prefix)
	_append_polygon_layout(
		polygons, round_getter, cell_rect, true, "%s_round" % shape_key_prefix)
	return {
		"cells": cell_list,
		"polygons": polygons,
		"cylinders": cylinder_list,
	}


func _append_polygon_layout(
	polygons: Array[Dictionary],
	getter: Callable,
	cell_rect: Rect2,
	is_round_wall: bool,
	key_prefix: String
) -> void:
	if not getter.is_valid():
		return
	for orientation in MapPreset.SLOPE_ORIENTATIONS:
		var cells: Array = getter.call(orientation)
		if cells.is_empty():
			continue
		var local_points: PackedVector2Array
		if is_round_wall:
			local_points = MapPreset.round_wall_polygon_points(cell_rect, orientation)
		else:
			local_points = MapPreset.slope_triangle_points(cell_rect, orientation)
		var shape_key := "%s_%d" % [key_prefix, orientation]
		for cell in cells:
			polygons.append({
				"cell": Vector2i(cell),
				"local_points": local_points,
				"shape_key": shape_key,
			})


## 按布局数据添加格子中心、按格子角落定位的多边形与圆柱碰撞，确保与 2D 绘制同源。
func _add_layout_shapes(
	body: StaticBody2D,
	category: Dictionary,
	cell_shape: Shape2D,
	cylinder_shape: Shape2D,
	cell_width: float
) -> void:
	var cells: Array = category["cells"]
	_add_cell_shapes(body, cells, cell_shape, cell_width)
	var polygon_shapes := {}
	var entries: Array = category["polygons"]
	for item in entries:
		var data: Dictionary = item
		var shape_key: String = data["shape_key"]
		var shape := polygon_shapes.get(shape_key) as ConvexPolygonShape2D
		if shape == null:
			shape = ConvexPolygonShape2D.new()
			var points: PackedVector2Array = data["local_points"]
			shape.set_point_cloud(points)
			polygon_shapes[shape_key] = shape
		var cell: Vector2i = data["cell"]
		var collision := CollisionShape2D.new()
		collision.shape = shape
		collision.position = field_bounds.position + Vector2(cell) * cell_width
		body.add_child(collision)
	var cylinders: Array = category["cylinders"]
	_add_cylinder_shapes(body, cylinders, cylinder_shape, cell_width)


func _add_cell_shapes(body: StaticBody2D, cells: Array, shape: Shape2D, cell_width: float) -> void:
	for cell in cells:
		var collision := CollisionShape2D.new()
		collision.shape = shape
		collision.position = field_bounds.position + (Vector2(cell) + Vector2(0.5, 0.5)) * cell_width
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
	var size := _grid_size()
	var cells: Array[Vector2i]
	if map_preset != null:
		cells = map_preset.get_perimeter_wall_cells()
	else:
		cells = MapPreset.perimeter_wall_cells(size)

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
