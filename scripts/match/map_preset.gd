class_name MapPreset
extends Resource

## 地图预设：每张地图独立定义场地尺寸与墙/屏障/弹力墙及其形状布局。
## 不同预设的尺寸、各方块/斜面/圆柱/圆角格和障碍布局都是各自独立的，不做尺寸与障碍的组合。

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

## 圆角墙碰撞与绘制用的圆弧分段数。
const ROUND_WALL_SEGMENTS := 16

## 稳定引用标识；选定地图与测试引用使用该 id。
@export var id: StringName = &""

## 准备阶段显示的地图名称。
@export var display_name: String = ""

## 地图标签：用于组成地图池，同一地图可以填写多个标签、属于多个池。
@export var tags: Array[StringName] = []

## 场地内部宽度（格数）；高度须为不小于球门开口格数的奇数。
@export var width_cells: int = 15

## 场地内部高度（格数）；当前球门开口按中央居中计算，预设应使用奇数高度。
@export var height_cells: int = 9

## 内部墙格：同时阻挡球员与球。
@export var wall_cells: Array[Vector2i] = []

## 内部屏障格：只阻挡球，不阻挡球员。
@export var barrier_cells: Array[Vector2i] = []

## 屏障斜面格：只阻挡球，不阻挡球员。
@export var barrier_slope_top_left_cells: Array[Vector2i] = []
@export var barrier_slope_top_right_cells: Array[Vector2i] = []
@export var barrier_slope_bottom_left_cells: Array[Vector2i] = []
@export var barrier_slope_bottom_right_cells: Array[Vector2i] = []

## 屏障圆柱格：只阻挡球，不阻挡球员。
@export var barrier_cylinder_cells: Array[Vector2i] = []

## 屏障圆角墙格：只阻挡球，不阻挡球员；格内四分之一圆，半径 1 格。
@export var barrier_round_wall_top_left_cells: Array[Vector2i] = []
@export var barrier_round_wall_top_right_cells: Array[Vector2i] = []
@export var barrier_round_wall_bottom_left_cells: Array[Vector2i] = []
@export var barrier_round_wall_bottom_right_cells: Array[Vector2i] = []

## 四向斜面墙格：与墙同类，同时阻挡球员与球；格内只有三角形斜面参与物理碰撞。
@export var slope_top_left_cells: Array[Vector2i] = []
@export var slope_top_right_cells: Array[Vector2i] = []
@export var slope_bottom_left_cells: Array[Vector2i] = []
@export var slope_bottom_right_cells: Array[Vector2i] = []

## 圆柱墙格：1 格直径的圆形墙，同时阻挡球员与球。
@export var cylinder_cells: Array[Vector2i] = []

## 四向圆角墙格：格内四分之一圆实心墙，半径 1 格，同时阻挡球员与球。
@export var round_wall_top_left_cells: Array[Vector2i] = []
@export var round_wall_top_right_cells: Array[Vector2i] = []
@export var round_wall_bottom_left_cells: Array[Vector2i] = []
@export var round_wall_bottom_right_cells: Array[Vector2i] = []

## 弹力墙格：只阻挡球，不阻挡球员；球撞上后反射并按固定值增加球速。
@export var bounce_wall_cells: Array[Vector2i] = []

## 四向斜面弹力墙格：只阻挡球，不阻挡球员；球按三角形斜面反射并加速。
@export var bounce_slope_top_left_cells: Array[Vector2i] = []
@export var bounce_slope_top_right_cells: Array[Vector2i] = []
@export var bounce_slope_bottom_left_cells: Array[Vector2i] = []
@export var bounce_slope_bottom_right_cells: Array[Vector2i] = []

## 弹力圆柱格：只阻挡球，不阻挡球员。
@export var bounce_cylinder_cells: Array[Vector2i] = []

## 弹力圆角墙格：只阻挡球，不阻挡球员；格内四分之一圆，半径 1 格。
@export var bounce_round_wall_top_left_cells: Array[Vector2i] = []
@export var bounce_round_wall_top_right_cells: Array[Vector2i] = []
@export var bounce_round_wall_bottom_left_cells: Array[Vector2i] = []
@export var bounce_round_wall_bottom_right_cells: Array[Vector2i] = []

## 手动球重生点格：为空时使用场地中心；多个时每次开球随机选一个。
@export var ball_spawn_cells: Array[Vector2i] = []

## 手动角色重生点格：按格子所在半场分配，左半场给我方、右半场给敌方；
## 为空或槽位不足时对应槽位使用默认位置。
@export var character_spawn_cells: Array[Vector2i] = []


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


## 返回指定朝向的斜面弹力墙格数组；数组是预设内部数组的引用。
func get_bounce_slope_cells(orientation: int) -> Array[Vector2i]:
	match orientation:
		SlopeOrientation.TOP_LEFT:
			return bounce_slope_top_left_cells
		SlopeOrientation.TOP_RIGHT:
			return bounce_slope_top_right_cells
		SlopeOrientation.BOTTOM_LEFT:
			return bounce_slope_bottom_left_cells
		SlopeOrientation.BOTTOM_RIGHT:
			return bounce_slope_bottom_right_cells
	var empty: Array[Vector2i] = []
	return empty


## 返回指定朝向的屏障斜面格数组；数组是预设内部数组的引用。
func get_barrier_slope_cells(orientation: int) -> Array[Vector2i]:
	match orientation:
		SlopeOrientation.TOP_LEFT:
			return barrier_slope_top_left_cells
		SlopeOrientation.TOP_RIGHT:
			return barrier_slope_top_right_cells
		SlopeOrientation.BOTTOM_LEFT:
			return barrier_slope_bottom_left_cells
		SlopeOrientation.BOTTOM_RIGHT:
			return barrier_slope_bottom_right_cells
	var empty: Array[Vector2i] = []
	return empty


## 返回指定朝向的圆角墙格数组；数组是预设内部数组的引用。
func get_round_wall_cells(orientation: int) -> Array[Vector2i]:
	match orientation:
		SlopeOrientation.TOP_LEFT:
			return round_wall_top_left_cells
		SlopeOrientation.TOP_RIGHT:
			return round_wall_top_right_cells
		SlopeOrientation.BOTTOM_LEFT:
			return round_wall_bottom_left_cells
		SlopeOrientation.BOTTOM_RIGHT:
			return round_wall_bottom_right_cells
	var empty: Array[Vector2i] = []
	return empty


## 返回指定朝向的弹力圆角墙格数组；数组是预设内部数组的引用。
func get_bounce_round_wall_cells(orientation: int) -> Array[Vector2i]:
	match orientation:
		SlopeOrientation.TOP_LEFT:
			return bounce_round_wall_top_left_cells
		SlopeOrientation.TOP_RIGHT:
			return bounce_round_wall_top_right_cells
		SlopeOrientation.BOTTOM_LEFT:
			return bounce_round_wall_bottom_left_cells
		SlopeOrientation.BOTTOM_RIGHT:
			return bounce_round_wall_bottom_right_cells
	var empty: Array[Vector2i] = []
	return empty


## 返回指定朝向的屏障圆角墙格数组；数组是预设内部数组的引用。
func get_barrier_round_wall_cells(orientation: int) -> Array[Vector2i]:
	match orientation:
		SlopeOrientation.TOP_LEFT:
			return barrier_round_wall_top_left_cells
		SlopeOrientation.TOP_RIGHT:
			return barrier_round_wall_top_right_cells
		SlopeOrientation.BOTTOM_LEFT:
			return barrier_round_wall_bottom_left_cells
		SlopeOrientation.BOTTOM_RIGHT:
			return barrier_round_wall_bottom_right_cells
	var empty: Array[Vector2i] = []
	return empty


## 格子绕地图中心旋转 180° 后的对应格（中心对称镜像）。
static func mirror_cell(cell: Vector2i, grid_size: Vector2i) -> Vector2i:
	return Vector2i(grid_size.x - 1 - cell.x, grid_size.y - 1 - cell.y)


## 斜面经中心对称镜像后的朝向。
static func mirror_slope_orientation(orientation: int) -> int:
	match orientation:
		SlopeOrientation.TOP_LEFT:
			return SlopeOrientation.BOTTOM_RIGHT
		SlopeOrientation.TOP_RIGHT:
			return SlopeOrientation.BOTTOM_LEFT
		SlopeOrientation.BOTTOM_LEFT:
			return SlopeOrientation.TOP_RIGHT
		SlopeOrientation.BOTTOM_RIGHT:
			return SlopeOrientation.TOP_LEFT
	return orientation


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


## 圆角墙在格子矩形内的多边形：圆心在对应角落，再加一条半径 1 格的圆弧。
static func round_wall_polygon_points(
	cell_rect: Rect2,
	orientation: int,
	segments: int = ROUND_WALL_SEGMENTS
) -> PackedVector2Array:
	var center := _round_wall_center(cell_rect, orientation)
	var direction_a := Vector2.RIGHT
	var direction_b := Vector2.DOWN
	match orientation:
		SlopeOrientation.TOP_LEFT:
			direction_a = Vector2.RIGHT
			direction_b = Vector2.DOWN
		SlopeOrientation.TOP_RIGHT:
			direction_a = Vector2.LEFT
			direction_b = Vector2.DOWN
		SlopeOrientation.BOTTOM_LEFT:
			direction_a = Vector2.RIGHT
			direction_b = Vector2.UP
		SlopeOrientation.BOTTOM_RIGHT:
			direction_a = Vector2.LEFT
			direction_b = Vector2.UP

	var radius := minf(cell_rect.size.x, cell_rect.size.y)
	var points := PackedVector2Array()
	points.append(center)
	var step_count := maxi(segments, 1)
	for index in range(step_count + 1):
		var angle := (PI * 0.5) * float(index) / float(step_count)
		var offset := direction_a * cos(angle) + direction_b * sin(angle)
		points.append(center + offset * radius)
	return points


## 点是否位于圆角墙的四分之一圆实心区域内。
static func point_in_round_wall(point: Vector2, cell_rect: Rect2, orientation: int) -> bool:
	var center := _round_wall_center(cell_rect, orientation)
	var offset := point - center
	match orientation:
		SlopeOrientation.TOP_LEFT:
			if offset.x < -0.001 or offset.y < -0.001:
				return false
		SlopeOrientation.TOP_RIGHT:
			if offset.x > 0.001 or offset.y < -0.001:
				return false
		SlopeOrientation.BOTTOM_LEFT:
			if offset.x < -0.001 or offset.y > 0.001:
				return false
		SlopeOrientation.BOTTOM_RIGHT:
			if offset.x > 0.001 or offset.y > 0.001:
				return false
	var radius := minf(cell_rect.size.x, cell_rect.size.y)
	return offset.length_squared() <= radius * radius + 0.001


static func _round_wall_center(cell_rect: Rect2, orientation: int) -> Vector2:
	match orientation:
		SlopeOrientation.TOP_LEFT:
			return cell_rect.position
		SlopeOrientation.TOP_RIGHT:
			return Vector2(cell_rect.end.x, cell_rect.position.y)
		SlopeOrientation.BOTTOM_LEFT:
			return Vector2(cell_rect.position.x, cell_rect.end.y)
		SlopeOrientation.BOTTOM_RIGHT:
			return cell_rect.end
	return cell_rect.position
