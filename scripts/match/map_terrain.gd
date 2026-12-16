class_name MapTerrain
extends Node2D

## 根据地图预设构建内部墙与屏障的视觉和碰撞。
## 墙在碰撞层 1（与外墙相同），同时阻挡球员与球；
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
	if map_preset == null:
		return

	for cell in map_preset.wall_cells:
		draw_rect(_cell_rect(cell), WALL_COLOR)

	for cell in map_preset.barrier_cells:
		var rect := _cell_rect(cell)
		draw_rect(rect, BARRIER_FILL_COLOR)
		draw_rect(rect, BARRIER_OUTLINE_COLOR, false, 1.0)


func _build_collision() -> void:
	if map_preset == null:
		return
	if map_preset.wall_cells.is_empty() and map_preset.barrier_cells.is_empty():
		return

	var cell_width := field_bounds.size.x / float(MapPreset.GRID_SIZE.x)
	var cell_shape := RectangleShape2D.new()
	cell_shape.size = Vector2(cell_width, cell_width)

	if not map_preset.wall_cells.is_empty():
		var wall_body := StaticBody2D.new()
		wall_body.name = "WallColliders"
		wall_body.collision_layer = WALL_LAYER
		wall_body.collision_mask = 0
		add_child(wall_body)
		_add_cell_shapes(wall_body, map_preset.wall_cells, cell_shape, cell_width)

	if not map_preset.barrier_cells.is_empty():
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


func _cell_rect(cell: Vector2i) -> Rect2:
	var cell_width := field_bounds.size.x / float(MapPreset.GRID_SIZE.x)
	var origin := field_bounds.position + Vector2(cell) * cell_width
	return Rect2(origin, Vector2(cell_width, cell_width))
