class_name MapPreset
extends Resource

## 地图预设：每张地图独立定义场地尺寸与内部墙/屏障/斜面墙布局。
## 不同预设的尺寸、墙/屏障/斜面格和障碍布局都是各自独立的，不做尺寸与障碍的组合。

## 场地格子的像素边长。
const CELL_SIZE := 32.0
## 球门开口占用的格子数（左右墙中央开口高度）。
const GOAL_OPENING_CELLS := 5

## 斜面墙朝向：按墙在格内占据的角区分；三角形直角位于对应角落。
enum SlopeOrientation { TOP_LEFT, TOP_RIGHT, BOTTOM_LEFT, BOTTOM_RIGHT }

const SLOPE_ORIENTATIONS := [
	SlopeOrientation.TOP_LEFT,
	SlopeOrientation.TOP_RIGHT,
	SlopeOrientation.BOTTOM_LEFT,
	SlopeOrientation.BOTTOM_RIGHT,
]

## 稳定引用标识；选定地图与测试引用使用该 id。
@export var id: StringName = &""

## 准备阶段显示的地图名称。
@export var display_name: String = ""

## 场地内部宽度（格数）；高度须为不小于球门开口格数的奇数。
@export var width_cells: int = 15

## 场地内部高度（格数）；当前球门开口按中央居中计算，预设应使用奇数高度。
@export var height_cells: int = 9

## 内部墙格：同时阻挡球员与球。
@export var wall_cells: Array[Vector2i] = []

## 内部屏障格：只阻挡球，不阻挡球员。
@export var barrier_cells: Array[Vector2i] = []

## 四向斜面墙格：与墙同类，同时阻挡球员与球；格内只有三角形斜面参与物理碰撞。
@export var slope_top_left_cells: Array[Vector2i] = []
@export var slope_top_right_cells: Array[Vector2i] = []
@export var slope_bottom_left_cells: Array[Vector2i] = []
@export var slope_bottom_right_cells: Array[Vector2i] = []


## 返回指定朝向的斜面墙格数组；数组是预设内部数组的引用。
func get_slope_cells(orientation: int) -> Array[Vector2i]:
	match orientation:
		SlopeOrientation.TOP_LEFT:
			return slope_top_left_cells
		SlopeOrientation.TOP_RIGHT:
			return slope_top_right_cells
		SlopeOrientation.BOTTOM_LEFT:
			return slope_bottom_left_cells
		SlopeOrientation.BOTTOM_RIGHT:
			return slope_bottom_right_cells
	var empty: Array[Vector2i] = []
	return empty


## 返回斜面墙在格子矩形内的三角形顶点；orientation 为墙占据的角落。
static func slope_triangle_points(cell_rect: Rect2, orientation: int) -> PackedVector2Array:
	var top_left := cell_rect.position
	var top_right := Vector2(cell_rect.end.x, cell_rect.position.y)
	var bottom_left := Vector2(cell_rect.position.x, cell_rect.end.y)
	var bottom_right := cell_rect.end

	match orientation:
		SlopeOrientation.TOP_LEFT:
			return PackedVector2Array([top_left, top_right, bottom_left])
		SlopeOrientation.TOP_RIGHT:
			return PackedVector2Array([top_left, top_right, bottom_right])
		SlopeOrientation.BOTTOM_LEFT:
			return PackedVector2Array([top_left, bottom_left, bottom_right])
		SlopeOrientation.BOTTOM_RIGHT:
			return PackedVector2Array([top_right, bottom_left, bottom_right])
	return PackedVector2Array()


## 点是否位于斜面墙三角形内（含边界）。
static func point_in_slope_triangle(point: Vector2, cell_rect: Rect2, orientation: int) -> bool:
	var points := slope_triangle_points(cell_rect, orientation)
	if points.size() != 3:
		return false
	return _point_in_triangle(point, points[0], points[1], points[2])


static func _point_in_triangle(point: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	var side_ab := (b - a).cross(point - a)
	var side_bc := (c - b).cross(point - b)
	var side_ca := (a - c).cross(point - c)
	var has_negative := side_ab < 0.0 or side_bc < 0.0 or side_ca < 0.0
	var has_positive := side_ab > 0.0 or side_bc > 0.0 or side_ca > 0.0
	return not (has_negative and has_positive)
