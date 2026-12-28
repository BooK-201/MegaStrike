class_name TerrainMap
extends RefCounted

## 当前比赛地形的只读查询层：整格块、斜面、圆角墙、圆柱的几何查询、球员寻路与球路线检查。
## 由 Pitch 按选中的地图预设构建一次；AI 通过 WorldView 读取它，不直接访问节点。

## 球员路径规划考虑墙类与弹力墙（整格、斜面、圆角、圆柱）；屏障对球员可通行。
## 球路线检查同时考虑墙、屏障与弹力墙的所有形状。
## 球员寻路使用静态细分网格 A*；含墙类曲面/斜面时使用细分导航网格，奇数细分让格中心也是导航节点。
const NAV_SUBDIVISIONS := 5
## 跳跃落点卡墙时，沿跳跃方向向前/向后搜索可站立位置的步长（像素）。
const JUMP_LANDING_SEARCH_STEP := 1.0
## 接触容差：让贴着墙面的角色仍可站立与起步，不改变角色碰撞尺寸。
const CONTACT_EPSILON := 0.01

## 静态导航网格的八方向邻接；前四项为直线，后四项为斜向。反向下标成对。
const _NAV_DIRS: Array[Vector2i] = [
	Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1),
	Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1),
]
const _NAV_DIR_COSTS: Array[float] = [
	1.0, 1.0, 1.0, 1.0, 1.41421356, 1.41421356, 1.41421356, 1.41421356,
]
const _NAV_DIR_OPPOSITE: Array[int] = [1, 0, 3, 2, 7, 6, 5, 4]

## 高频地形查询的批量采样槽位；每帧由 Pitch 提交一次。
const _PERF_KEYS := [
	"terrain_walk_line", "terrain_ball_line", "terrain_shape", "terrain_path",
	"terrain_walk_cost", "terrain_walk_cost_hit",
]
## 步行成本路径查询的跨帧缓存上限；超出时整体清空，避免长期运行无限增长。
const WALK_COST_CACHE_LIMIT := 2048
const GRID_PATH_CACHE_LIMIT := 2048

## 单个半径对应的惰性导航数据：节点通行状态、连通分量、边校验缓存与 A* 搜索缓冲。
class NavData extends RefCounted:
	var radius := 0.0
	var subdivisions := 1
	var size := Vector2i.ZERO
	var subcell_size := 0.0
	## 节点状态：0 未知，1 可通行，2 阻挡。
	var node_state := PackedByteArray()
	## 乐观连通分量编号（仅按自由节点八邻接，不含边胶囊校验）；0 未标记。
	var components := PackedInt32Array()
	var next_component := 1
	## 相邻节点边状态：0 未知，1 可通行，2 阻挡；按 node*8+方向存储。
	var edge_state := PackedByteArray()
	var g_score := PackedFloat32Array()
	var parent := PackedInt32Array()
	var stamp := PackedInt32Array()
	var closed_stamp := PackedInt32Array()
	var search_id := 0
	var heap_nodes := PackedInt32Array()
	var heap_f := PackedFloat32Array()
	## 障碍内目标的投影结果缓存：键为 (目标格.x, 目标格.y, 起点分量)，避免重复逐圈扫描。
	var projection_cache := {}
	## 同半径导航网格上起点/终点节点间的 A* 路线缓存，避免同一网格起终点重复搜索。
	var grid_path_cache := {}

	func node_count() -> int:
		return size.x * size.y

var field_bounds := Rect2(-240, -144, 480, 288)
## 球员可活动的场地边界；外围墙环与球门本体都紧贴这条边界，球门正面与场地内侧边缘齐平。
var outer_bounds := Rect2(-240, -144, 480, 288)
var cell_size := MapPreset.CELL_SIZE
var grid_size := Vector2i(15, 9)

## 作者性能采样器；仅 AI 决策帧内记录查询耗时，正式比赛为 null。
var perf: AiPerfSampler
var _perf_us := PackedInt64Array([0, 0, 0, 0])
var _perf_calls := PackedInt64Array([0, 0, 0, 0])
var _perf_max_us := PackedInt64Array([0, 0, 0, 0])
## 每次调用耗时样本（普通 Array 确保引用追加生效），帧末转交采样器。
var _perf_samples: Array = []

## 整格形状：内部墙、外围墙、屏障、弹力墙。外围墙格坐标位于内部网格之外，并保留球门开口。
var walls := {}
var barriers := {}
var bounce_walls := {}

## 斜面与圆角墙：按材质分组的格子 -> 朝向。
var slopes := {}
var bounce_slopes := {}
var barrier_slopes := {}
var round_walls := {}
var bounce_round_walls := {}
var barrier_round_walls := {}

## 圆柱：按材质分组的格子集合。
var cylinders := {}
var bounce_cylinders := {}
var barrier_cylinders := {}

## 预编译的球与球员几何碰撞形状；顺序与地图来源、格子遍历顺序一致。
var _player_polygon_shapes: Array = []
var _ball_polygon_shapes: Array = []
var _player_cylinder_shapes: Array = []
var _ball_cylinder_shapes: Array = []
## 球员阻挡形状按格子索引，供带半径的圆/胶囊通行查询做局部宽相剔除。
var _player_poly_cells := {}
var _player_cyl_cells := {}
## 球阻挡形状按格子索引，供球路形状求交按线段覆盖的格子取候选形状。
var _ball_poly_cells := {}
var _ball_cyl_cells := {}
## 带体型的球员直线查询按格合并的阻挡标记：1 整格墙，2 整格弹力墙，4 多边形形状，8 圆柱形状。
var _player_blocked_cells := {}
var _player_shape_count := 0
var _ball_shape_count := 0
## 是否存在需要几何求交的形状；没有时直线/球路查询可直接跳过形状包装。
var _has_player_shapes := false
var _has_ball_shapes := false
## 内部网格内是否有整格墙或整格弹力墙；外围墙环在内部网格之外，不参与带体型直线查询。
var _has_internal_walls := false
## 形状求交的当前最优结果暂存，避免在热路径里为每个候选形状分配结果字典。
var _collision_best_distance := INF
var _collision_best_point := Vector2.ZERO
var _collision_best_normal := Vector2.ZERO
var _collision_best_bounce := false

## 按实际半径惰性生成并缓存的导航数据；键为精确半径，同体型共享，不同体型分开。
var _nav_data_cache := {}
var _nav_subdivisions := 1
var _nav_size := Vector2i.ZERO
## 地形版本：地图静态构建后固定；缓存键显式携带，未来若地形可变需递增。
var revision := 1
## 步行到达成本缓存：键覆盖地形版本、精确半径、起终导航网格格与位置量化值。
var _walk_cost_cache := {}


func _init(preset: MapPreset = null, bounds: Rect2 = Rect2(-240, -144, 480, 288)) -> void:
	_perf_us.resize(_PERF_KEYS.size())
	_perf_calls.resize(_PERF_KEYS.size())
	_perf_max_us.resize(_PERF_KEYS.size())
	for index in range(_PERF_KEYS.size()):
		_perf_samples.append([])
	field_bounds = bounds
	if preset != null:
		grid_size = Vector2i(maxi(preset.width_cells, 1), maxi(preset.height_cells, 1))
		for cell in preset.wall_cells:
			walls[cell] = true
		for cell in preset.barrier_cells:
			barriers[cell] = true
		for cell in preset.bounce_wall_cells:
			bounce_walls[cell] = true
		for cell in preset.cylinder_cells:
			cylinders[cell] = true
		for cell in preset.bounce_cylinder_cells:
			bounce_cylinders[cell] = true
		for cell in preset.barrier_cylinder_cells:
			barrier_cylinders[cell] = true
		for orientation in MapPreset.SLOPE_ORIENTATIONS:
			for cell in preset.get_slope_cells(orientation):
				slopes[cell] = orientation
			for cell in preset.get_bounce_slope_cells(orientation):
				bounce_slopes[cell] = orientation
			for cell in preset.get_barrier_slope_cells(orientation):
				barrier_slopes[cell] = orientation
			for cell in preset.get_round_wall_cells(orientation):
				round_walls[cell] = orientation
			for cell in preset.get_bounce_round_wall_cells(orientation):
				bounce_round_walls[cell] = orientation
			for cell in preset.get_barrier_round_wall_cells(orientation):
				barrier_round_walls[cell] = orientation

	if preset != null:
		for cell in preset.get_perimeter_wall_cells():
			walls[cell] = true
	else:
		for cell in MapPreset.perimeter_wall_cells(grid_size):
			walls[cell] = true
	cell_size = field_bounds.size.x / float(grid_size.x)
	outer_bounds = field_bounds
	_nav_subdivisions = (
		NAV_SUBDIVISIONS
		if (
			not slopes.is_empty() or not round_walls.is_empty() or not cylinders.is_empty()
			or not bounce_slopes.is_empty() or not bounce_round_walls.is_empty()
			or not bounce_cylinders.is_empty()
		)
		else 1
	)
	_nav_size = Vector2i(grid_size.x * _nav_subdivisions, grid_size.y * _nav_subdivisions)
	_build_shape_sources()


func _build_shape_sources() -> void:
	_append_polygon_source(_player_polygon_shapes, slopes, false, false, _player_poly_cells)
	_append_polygon_source(_player_polygon_shapes, bounce_slopes, false, true, _player_poly_cells)
	_append_polygon_source(_player_polygon_shapes, round_walls, true, false, _player_poly_cells)
	_append_polygon_source(_player_polygon_shapes, bounce_round_walls, true, true, _player_poly_cells)

	_append_polygon_source(_ball_polygon_shapes, slopes, false, false, _ball_poly_cells)
	_append_polygon_source(_ball_polygon_shapes, bounce_slopes, false, true, _ball_poly_cells)
	_append_polygon_source(_ball_polygon_shapes, barrier_slopes, false, false, _ball_poly_cells)
	_append_polygon_source(_ball_polygon_shapes, round_walls, true, false, _ball_poly_cells)
	_append_polygon_source(_ball_polygon_shapes, bounce_round_walls, true, true, _ball_poly_cells)
	_append_polygon_source(_ball_polygon_shapes, barrier_round_walls, true, false, _ball_poly_cells)

	_append_cylinder_source(_player_cylinder_shapes, cylinders, false, _player_cyl_cells)
	_append_cylinder_source(_player_cylinder_shapes, bounce_cylinders, true, _player_cyl_cells)

	_append_cylinder_source(_ball_cylinder_shapes, cylinders, false, _ball_cyl_cells)
	_append_cylinder_source(_ball_cylinder_shapes, bounce_cylinders, true, _ball_cyl_cells)
	_append_cylinder_source(_ball_cylinder_shapes, barrier_cylinders, false, _ball_cyl_cells)

	_has_player_shapes = (
		not _player_polygon_shapes.is_empty() or not _player_cylinder_shapes.is_empty())
	_has_ball_shapes = (
		not _ball_polygon_shapes.is_empty() or not _ball_cylinder_shapes.is_empty())
	_player_shape_count = _player_polygon_shapes.size() + _player_cylinder_shapes.size()
	_ball_shape_count = _ball_polygon_shapes.size() + _ball_cylinder_shapes.size()
	_player_blocked_cells.clear()
	for cell in walls:
		if is_inside(cell):
			_player_blocked_cells[cell] = int(_player_blocked_cells.get(cell, 0)) | 1
	for cell in bounce_walls:
		if is_inside(cell):
			_player_blocked_cells[cell] = int(_player_blocked_cells.get(cell, 0)) | 2
	for cell in _player_poly_cells:
		_player_blocked_cells[cell] = int(_player_blocked_cells.get(cell, 0)) | 4
	for cell in _player_cyl_cells:
		_player_blocked_cells[cell] = int(_player_blocked_cells.get(cell, 0)) | 8
	_has_internal_walls = false
	for cell in walls:
		if is_inside(cell):
			_has_internal_walls = true
			break
	if not _has_internal_walls:
		for cell in bounce_walls:
			if is_inside(cell):
				_has_internal_walls = true
				break


## 当前地图是否存在需要几何求交的球阻挡形状（斜面、圆角墙、圆柱）。
func has_ball_shapes() -> bool:
	return _has_ball_shapes


func _append_polygon_source(
	target: Array, cells: Dictionary, is_round: bool, is_bounce: bool,
	index_cells: Dictionary = {}
) -> void:
	for cell in cells:
		var cell_rect := _cell_rect_world(Vector2i(cell))
		var orientation := int(cells[cell])
		var points: PackedVector2Array
		if is_round:
			points = MapPreset.round_wall_polygon_points(cell_rect, orientation)
		else:
			points = MapPreset.slope_triangle_points(cell_rect, orientation)
		if points.is_empty():
			continue
		var inside_center: Vector2 = points[0]
		if not is_round:
			inside_center = (points[0] + points[1] + points[2]) / 3.0
		var shape := {
			"cell": Vector2i(cell),
			"rect": cell_rect,
			"points": points,
			"orientation": orientation,
			"round": is_round,
			"bounce": is_bounce,
			"inside_center": inside_center,
		}
		target.append(shape)
		if not index_cells.is_empty():
			var key := Vector2i(cell)
			if not index_cells.has(key):
				index_cells[key] = []
			index_cells[key].append(shape)


func _append_cylinder_source(
	target: Array, cells: Dictionary, is_bounce: bool, index_cells: Dictionary = {}
) -> void:
	for cell in cells:
		var cell_rect := _cell_rect_world(Vector2i(cell))
		var shape := {
			"cell": Vector2i(cell),
			"rect": cell_rect,
			"center": cell_rect.get_center(),
			"radius": cell_size * 0.5,
			"bounce": is_bounce,
		}
		target.append(shape)
		if not index_cells.is_empty():
			var key := Vector2i(cell)
			if not index_cells.has(key):
				index_cells[key] = []
			index_cells[key].append(shape)


## 格子是否在当前地图的内部网格内。
func is_inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < grid_size.x and cell.y < grid_size.y


## 世界坐标所在的格子；场地外的点会夹到边缘格。
func world_to_cell(position: Vector2) -> Vector2i:
	var local := position - field_bounds.position
	var cell := Vector2i(int(floor(local.x / cell_size)), int(floor(local.y / cell_size)))
	return Vector2i(clampi(cell.x, 0, grid_size.x - 1), clampi(cell.y, 0, grid_size.y - 1))


## 格子中心的世界坐标。
func cell_to_world(cell: Vector2i) -> Vector2:
	return field_bounds.position + (Vector2(cell) + Vector2(0.5, 0.5)) * cell_size


## 该格是否不存在整格墙类或整格弹力墙；斜面/圆角/圆柱格是否能走需按几何判断，不能只看该函数。
func is_walkable_cell(cell: Vector2i) -> bool:
	return is_inside(cell) and not walls.has(cell) and not bounce_walls.has(cell)


## 该格是否被整格墙、屏障或整格弹力墙阻挡；其他形状需按几何判断。
func is_ball_blocked_cell(cell: Vector2i) -> bool:
	return walls.has(cell) or barriers.has(cell) or bounce_walls.has(cell)


## 该格是否是整格弹力墙（阻挡球员与球，球撞上后加速）。
func is_bounce_wall_cell(cell: Vector2i) -> bool:
	return bounce_walls.has(cell)


## 半径为 radius 的球员圆是否位于外围边界以内，且不与墙类或弹力墙形状相交；屏障不参与判断。
## 与移动线路查询共用同一套胶囊通行口径（同一半径、同一形状、同一接触容差）。
func is_standable_circle(position: Vector2, radius: float) -> bool:
	return _has_walkable_clear_line(position, position, radius)


## 半径为 radius 的球员从 from 到 to 的胶囊（圆心扫过的线段）是否全程可通行。
func has_walkable_clear_line(from: Vector2, to: Vector2, radius: float) -> bool:
	var started_us := _perf_start()
	var clear := _has_walkable_clear_line(from, to, radius)
	_perf_stop(0, started_us)
	return clear


func _effective_radius(radius: float) -> float:
	return maxf(radius - CONTACT_EPSILON, 0.0)


func _circle_in_outer_bounds(position: Vector2, safe_radius: float) -> bool:
	return (
		position.x - safe_radius >= outer_bounds.position.x
		and position.x + safe_radius <= outer_bounds.end.x
		and position.y - safe_radius >= outer_bounds.position.y
		and position.y + safe_radius <= outer_bounds.end.y
	)


func _has_walkable_clear_line(from: Vector2, to: Vector2, radius: float) -> bool:
	var safe_radius := _effective_radius(radius)
	if not _circle_in_outer_bounds(from, safe_radius):
		return false
	if not _circle_in_outer_bounds(to, safe_radius):
		return false
	return not _segment_hits_player_shapes(from, to, safe_radius)


## 线段（含两端半径 safe_radius 的圆）是否与任何墙类或弹力墙形状相交；屏障不参与。
func _segment_hits_player_shapes(from: Vector2, to: Vector2, safe_radius: float) -> bool:
	if _player_blocked_cells.is_empty():
		return false
	var aabb_min := Vector2(minf(from.x, to.x), minf(from.y, to.y)) - Vector2(safe_radius, safe_radius)
	var aabb_max := Vector2(maxf(from.x, to.x), maxf(from.y, to.y)) + Vector2(safe_radius, safe_radius)
	var min_cell := _point_to_cell(aabb_min)
	var max_cell := _point_to_cell(aabb_max)
	var max_x := grid_size.x - 1
	var max_y := grid_size.y - 1
	var x0 := clampi(min_cell.x, 0, max_x)
	var x1 := clampi(max_cell.x, 0, max_x)
	var y0 := clampi(min_cell.y, 0, max_y)
	var y1 := clampi(max_cell.y, 0, max_y)
	var safe_radius_sq := safe_radius * safe_radius
	var blocked := _player_blocked_cells
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var cell := Vector2i(x, y)
			var flags := int(blocked.get(cell, 0))
			if flags == 0:
				continue
			if flags & 3:
				if _segment_rect_distance_sq(from, to, _cell_rect_world(cell)) <= safe_radius_sq:
					return true
			if flags & 4:
				for shape in _player_poly_cells[cell]:
					if _segment_polygon_blocked(from, to, safe_radius, safe_radius_sq, shape):
						return true
			if flags & 8:
				for shape in _player_cyl_cells[cell]:
					var radius_sum: float = safe_radius + float(shape["radius"])
					if _point_segment_distance_sq(
						shape["center"], from, to
					) <= radius_sum * radius_sum:
						return true
	return false


func _segment_polygon_blocked(
	from: Vector2, to: Vector2, safe_radius: float, safe_radius_sq: float, shape: Dictionary
) -> bool:
	var cell_rect: Rect2 = shape["rect"]
	var orientation := int(shape["orientation"])
	var points: PackedVector2Array = shape["points"]
	var point_inside := false
	if bool(shape["round"]):
		point_inside = (
			MapPreset.point_in_round_wall(from, cell_rect, orientation)
			or MapPreset.point_in_round_wall(to, cell_rect, orientation)
		)
	else:
		point_inside = (
			MapPreset.point_in_slope_triangle_points(from, points)
			or MapPreset.point_in_slope_triangle_points(to, points)
		)
	if point_inside:
		return true
	for index in range(points.size()):
		var edge_start: Vector2 = points[index]
		var edge_end: Vector2 = points[(index + 1) % points.size()]
		if Geometry2D.segment_intersects_segment(from, to, edge_start, edge_end) != null:
			return true
		if _point_segment_distance_sq(edge_start, from, to) <= safe_radius_sq:
			return true
		if _point_segment_distance_sq(edge_end, from, to) <= safe_radius_sq:
			return true
		if _point_segment_distance_sq(from, edge_start, edge_end) <= safe_radius_sq:
			return true
		if _point_segment_distance_sq(to, edge_start, edge_end) <= safe_radius_sq:
			return true
	return false


## 线段与轴对齐矩形的最近距离平方；相交或在内部时为 0。
func _segment_rect_distance_sq(from: Vector2, to: Vector2, rect: Rect2) -> float:
	if _point_in_rect_inclusive(from, rect) or _point_in_rect_inclusive(to, rect):
		return 0.0
	var px := rect.position.x
	var py := rect.position.y
	var ex := rect.end.x
	var ey := rect.end.y
	var c0 := Vector2(px, py)
	var c1 := Vector2(ex, py)
	var c2 := Vector2(ex, ey)
	var c3 := Vector2(px, ey)
	if Geometry2D.segment_intersects_segment(from, to, c0, c1) != null:
		return 0.0
	if Geometry2D.segment_intersects_segment(from, to, c1, c2) != null:
		return 0.0
	if Geometry2D.segment_intersects_segment(from, to, c2, c3) != null:
		return 0.0
	if Geometry2D.segment_intersects_segment(from, to, c3, c0) != null:
		return 0.0
	var best := _point_segment_distance_sq(c0, from, to)
	best = minf(best, _point_segment_distance_sq(c1, from, to))
	best = minf(best, _point_segment_distance_sq(c2, from, to))
	best = minf(best, _point_segment_distance_sq(c3, from, to))
	var closest := Vector2(clampf(from.x, px, ex), clampf(from.y, py, ey))
	best = minf(best, from.distance_squared_to(closest))
	closest = Vector2(clampf(to.x, px, ex), clampf(to.y, py, ey))
	best = minf(best, to.distance_squared_to(closest))
	return best


func _point_in_rect_inclusive(point: Vector2, rect: Rect2) -> bool:
	return (
		point.x >= rect.position.x and point.x <= rect.end.x
		and point.y >= rect.position.y and point.y <= rect.end.y
	)


## 点到线段的最短距离平方；退化线段退化为点到点。
func _point_segment_distance_sq(point: Vector2, segment_start: Vector2, segment_end: Vector2) -> float:
	var segment := segment_end - segment_start
	var length_squared := segment.length_squared()
	if length_squared <= 0.000001:
		return point.distance_squared_to(segment_start)
	var t := clampf((point - segment_start).dot(segment) / length_squared, 0.0, 1.0)
	return point.distance_squared_to(segment_start + segment * t)


## 计算跳跃落点：目标可站立时直接使用；否则沿跳跃方向向前或向后搜索最近的可站立位置。
## max_landing_distance 不小于 0 时，修正后的落点距起点不能超过它，向前搜索只使用剩余射程；
## 未提供时保持原行为：向前最多搜索一个场地对角线，向后最多搜索本次目标距离；找不到时退回起点。
func find_jump_landing(
	start: Vector2,
	direction: Vector2,
	distance: float,
	radius: float,
	max_landing_distance: float = -1.0
) -> Vector2:
	if direction.is_zero_approx():
		return start

	var jump_direction := direction.normalized()
	var safe_distance := maxf(distance, 0.0)
	var target := start + jump_direction * safe_distance
	if is_standable_circle(target, radius):
		return target

	var max_forward := field_bounds.size.length()
	if max_landing_distance >= 0.0:
		max_forward = maxf(max_landing_distance - safe_distance, 0.0)
	var max_backward := safe_distance
	var max_search := maxf(max_forward, max_backward)
	var offset := JUMP_LANDING_SEARCH_STEP
	while offset <= max_search:
		if offset <= max_forward:
			var forward := target + jump_direction * offset
			if is_standable_circle(forward, radius):
				return forward
		if offset <= max_backward:
			var backward := target - jump_direction * offset
			if is_standable_circle(backward, radius):
				return backward
		offset += JUMP_LANDING_SEARCH_STEP

	if is_standable_circle(start, radius):
		return start
	return target


## 从起点到终点是否存在直线通路；for_ball 为真时额外检查屏障。
## 两类检查都包含墙类与弹力墙的所有形状。
## 整格形状按格采样，斜面/圆角/圆柱按几何求交。
## 球员路线还必须在 outer_bounds 内：外围墙环与球门本体都位于这条边界之外；
## 球路线允许把球门中心作为终点，用于判断射门线路是否穿过球门开口。
func _perf_start() -> int:
	if perf == null or not perf.is_in_tick():
		return 0
	return Time.get_ticks_usec()


func _perf_stop(index: int, started_us: int) -> void:
	if started_us <= 0:
		return
	var elapsed_us := maxi(Time.get_ticks_usec() - started_us, 0)
	_perf_us[index] += elapsed_us
	_perf_calls[index] += 1
	_perf_max_us[index] = maxi(int(_perf_max_us[index]), elapsed_us)
	_perf_samples[index].append(elapsed_us)


## 记录一次缓存命中计数（耗时为 0），用于观察路径成本缓存效果。
func _perf_hit(index: int) -> void:
	if perf == null or not perf.is_in_tick():
		return
	_perf_calls[index] += 1
	_perf_samples[index].append(0)


## 在 AI 帧结束前一次性提交本地累计值；即使采样器已关闭也清空待提交数据。
func flush_perf() -> void:
	for index in range(_PERF_KEYS.size()):
		var calls := int(_perf_calls[index])
		var raw_samples: Array = _perf_samples[index]
		_perf_samples[index] = []
		if calls > 0 and perf != null:
			var samples := PackedInt64Array(raw_samples)
			perf.record_batch_samples(
				_PERF_KEYS[index], int(_perf_us[index]), calls,
				int(_perf_max_us[index]), samples)
		_perf_us[index] = 0
		_perf_calls[index] = 0
		_perf_max_us[index] = 0


func has_clear_line(from: Vector2, to: Vector2, for_ball: bool) -> bool:
	var perf_index := 1 if for_ball else 0
	var started_us := _perf_start()
	var clear := _has_clear_line(from, to, for_ball)
	_perf_stop(perf_index, started_us)
	return clear


func _has_clear_line(from: Vector2, to: Vector2, for_ball: bool) -> bool:
	var delta := to - from
	var distance := delta.length()
	if distance <= 0.001:
		return true

	var has_shapes := _has_ball_shapes if for_ball else _has_player_shapes
	if has_shapes and not find_shape_collision(from, to, for_ball).is_empty():
		return false
	if not for_ball and (not _is_point_in_outer_bounds(from) or not _is_point_in_outer_bounds(to)):
		return false

	var sample_step := cell_size * 0.25
	var samples := maxi(1, int(ceil(distance / sample_step)))
	var inv_samples := float(samples)
	var origin := field_bounds.position
	for index in range(samples + 1):
		var point := from + delta * (float(index) / inv_samples)
		var local := point - origin
		var cell := Vector2i(int(floor(local.x / cell_size)), int(floor(local.y / cell_size)))
		if for_ball:
			if walls.has(cell) or bounce_walls.has(cell) or barriers.has(cell):
				return false
		elif walls.has(cell) or bounce_walls.has(cell):
			return false
	return true


## 直线恒速步行从 start 沿 direction 以 speed 移动、每步时长 step_seconds，返回最早不可通行的步号（从 1 起）；
## 全程可通行返回 0。判定与逐步调用 has_walkable_line(from, center) 等价，但跳过逐次性能计时与重复函数开销，
## 供滚动出击这类恒向直线位移的逐帧推演一次算完撞墙时刻。
func first_walk_blocked_step(
	start: Vector2, direction: Vector2, speed: float, step_seconds: float, steps: int
) -> int:
	var use_shapes := _has_player_shapes
	var sample_step := cell_size * 0.25
	var origin := field_bounds.position
	var from := start
	var from_checked := false
	# 直线位移与形状的最早交点整条线只求一次，再换算成首次被挡的步号。
	var shape_hit_step := 0
	if use_shapes:
		var segment_length := speed * step_seconds
		if segment_length > 0.001:
			var total_end := start + direction * speed * (float(steps) * step_seconds)
			var hit := _find_shape_collision(start, total_end, false)
			if not hit.is_empty():
				var hit_point: Vector2 = hit["point"]
				var hit_distance := start.distance_to(hit_point)
				shape_hit_step = clampi(
					int(ceil(hit_distance / segment_length - 0.000001)), 1, steps)
	for step_index in range(1, steps + 1):
		var center := start + direction * speed * (float(step_index) * step_seconds)
		var delta := center - from
		var distance := delta.length()
		if distance <= 0.001:
			from = center
			from_checked = false
			continue
		if step_index == shape_hit_step:
			return step_index
		if not from_checked and not _is_point_in_outer_bounds(from):
			return step_index
		if not _is_point_in_outer_bounds(center):
			return step_index
		var samples := maxi(1, int(ceil(distance / sample_step)))
		if samples == 1:
			# 单采样段只需检查起点（上一步终点已查过）与终点两个格子。
			if not from_checked:
				var local_from := from - origin
				var from_cell := Vector2i(
					int(floor(local_from.x / cell_size)), int(floor(local_from.y / cell_size)))
				if walls.has(from_cell) or bounce_walls.has(from_cell):
					return step_index
			var point := from + delta
			var local_to := point - origin
			var to_cell := Vector2i(
				int(floor(local_to.x / cell_size)), int(floor(local_to.y / cell_size)))
			if walls.has(to_cell) or bounce_walls.has(to_cell):
				return step_index
		else:
			var inv_samples := float(samples)
			for index in range(samples + 1):
				var point := from + delta * (float(index) / inv_samples)
				var local := point - origin
				var cell := Vector2i(int(floor(local.x / cell_size)), int(floor(local.y / cell_size)))
				if walls.has(cell) or bounce_walls.has(cell):
					return step_index
		from = center
		from_checked = true
	return 0


## 球员直线可达检查（只忽略屏障）。
func has_walkable_line(from: Vector2, to: Vector2) -> bool:
	return has_clear_line(from, to, false)


## 球直线可达检查（墙、屏障与弹力墙的所有形状都检查）。
func has_ball_line(from: Vector2, to: Vector2) -> bool:
	return has_clear_line(from, to, true)


## 带实际体型的路径规划。返回字典：ok、path（平滑路点，不含起点）、
## raw_path（原始网格路线，含起点）、goal（实际终点）、projected（目标是否被投影）、
## reason / reason_text（失败原因或 ok）与 radius。
## 直线胶囊可达时直接返回直达路径；否则按该半径惰性生成/复用导航数据，
## 用带边胶囊校验的静态细分网格 A* 寻路，再按同一半径做视线捷径平滑。
func find_walk_path(from_world: Vector2, to_world: Vector2, radius: float) -> Dictionary:
	var started_us := _perf_start()
	var result := _find_walk_path(from_world, to_world, radius)
	_perf_stop(3, started_us)
	return result


func _find_walk_path(
	from_world: Vector2, to_world: Vector2, radius: float, skip_direct: bool = false
) -> Dictionary:
	if not skip_direct and _has_walkable_clear_line(from_world, to_world, radius):
		return {
			"ok": true,
			"path": PackedVector2Array([to_world]),
			"raw_path": PackedVector2Array([from_world, to_world]),
			"goal": to_world,
			"projected": false,
			"reason": "ok",
			"reason_text": "",
			"radius": radius,
			"direct": true,
			"path_length": from_world.distance_to(to_world),
			"used_astar": false,
		}
	if not is_standable_circle(from_world, radius):
		return _walk_path_failure("start_blocked", "起点被墙体阻挡", radius)

	var data := _get_nav_data(radius)
	var start_index := _find_start_nav_node(data, from_world, radius)
	if start_index < 0:
		return _walk_path_failure("start_blocked", "起点附近没有可接入的导航节点", radius)
	var goal_result := _select_goal_nav_node(data, start_index, to_world, radius)
	if not bool(goal_result.get("ok", false)):
		return _walk_path_failure(
			String(goal_result.get("reason", "goal_blocked")),
			String(goal_result.get("reason_text", "没有可达终点")),
			radius)
	var goal_index: int = int(goal_result["node"])
	var indices := _find_grid_path(data, start_index, goal_index)
	if indices.is_empty():
		return _walk_path_failure("no_path", "起点与目标之间没有满足体型的通路", radius)

	var final_goal: Vector2 = goal_result["goal"]
	var projected: bool = bool(goal_result["projected"])
	var route: Array[Vector2] = [from_world]
	for node_index in indices:
		var point := _nav_index_to_world(data, node_index)
		if route[route.size() - 1].distance_to(point) > 0.001:
			route.append(point)
	if route[route.size() - 1].distance_to(final_goal) > 0.001:
		route.append(final_goal)
	var path := _smooth_walk_route(route, radius)
	var raw := PackedVector2Array()
	raw.resize(route.size())
	for index in range(route.size()):
		raw[index] = route[index]
	var path_length := 0.0
	var previous := from_world
	for point in path:
		path_length += previous.distance_to(point)
		previous = point
	return {
		"ok": true,
		"path": path,
		"raw_path": raw,
		"goal": final_goal,
		"projected": projected,
		"reason": "ok",
		"reason_text": "",
		"radius": radius,
		"direct": false,
		"path_length": path_length,
		"used_astar": true,
	}


func _walk_path_failure(reason: String, reason_text: String, radius: float) -> Dictionary:
	return {
		"ok": false,
		"path": PackedVector2Array(),
		"raw_path": PackedVector2Array(),
		"goal": Vector2.ZERO,
		"projected": false,
		"reason": reason,
		"reason_text": reason_text,
		"radius": radius,
		"direct": false,
		"path_length": INF,
		"used_astar": false,
	}


## 步行到达成本查询：直线胶囊可通时返回直达距离；被挡时用同一半径的路径长度。
## 结果字典字段：ok、distance / path_length、direct、projected、goal、goal_gap、reason、used_astar。
## 被挡查询按地形版本、精确半径、起终导航网格格与量化位置缓存，跨帧/跨调用共享。
func find_walk_cost(
	from_world: Vector2, to_world: Vector2, radius: float, assume_blocked: bool = false
) -> Dictionary:
	var key := _walk_cost_cache_key(from_world, to_world, radius)
	if _walk_cost_cache.has(key):
		_perf_hit(5)
		return _walk_cost_cache[key]
	var started_us := _perf_start()
	var result := _compute_walk_cost(from_world, to_world, radius, assume_blocked)
	_perf_stop(4, started_us)
	if _walk_cost_cache.size() >= WALK_COST_CACHE_LIMIT:
		_walk_cost_cache.clear()
	_walk_cost_cache[key] = result
	return result


## 导航网格格坐标；供缓存键与调用方标识起终网格。
func nav_cell_at(position: Vector2) -> Vector2i:
	var subcell_size := cell_size / float(_nav_subdivisions)
	var local := position - field_bounds.position
	var cell := Vector2i(
		int(floor(local.x / subcell_size)),
		int(floor(local.y / subcell_size)))
	return Vector2i(
		clampi(cell.x, 0, _nav_size.x - 1),
		clampi(cell.y, 0, _nav_size.y - 1))


func _walk_cost_cache_key(from_world: Vector2, to_world: Vector2, radius: float) -> String:
	var start_cell := nav_cell_at(from_world)
	var goal_cell := nav_cell_at(to_world)
	return "v%d|r%s|s%d,%d|e%d,%d|f%.2f,%.2f|t%.2f,%.2f" % [
		revision, var_to_str(radius), start_cell.x, start_cell.y, goal_cell.x, goal_cell.y,
		snappedf(from_world.x, 0.01), snappedf(from_world.y, 0.01),
		snappedf(to_world.x, 0.01), snappedf(to_world.y, 0.01)]


func _compute_walk_cost(
	from_world: Vector2, to_world: Vector2, radius: float, assume_blocked: bool
) -> Dictionary:
	var path_result := _find_walk_path(from_world, to_world, radius, assume_blocked)
	if not bool(path_result.get("ok", false)):
		return {
			"ok": false,
			"distance": INF,
			"path_length": INF,
			"direct": false,
			"projected": false,
			"goal": from_world,
			"goal_gap": INF,
			"reason": String(path_result.get("reason", "no_path")),
			"reason_text": String(path_result.get("reason_text", "没有可达路径")),
			"used_astar": false,
		}
	var goal: Vector2 = path_result["goal"]
	var path_length := float(path_result.get("path_length", INF))
	return {
		"ok": true,
		"distance": path_length,
		"path_length": path_length,
		"direct": bool(path_result.get("direct", false)),
		"projected": bool(path_result.get("projected", false)),
		"goal": goal,
		"goal_gap": goal.distance_to(to_world),
		"reason": "ok",
		"reason_text": "",
		"used_astar": bool(path_result.get("used_astar", false)),
	}


## 按同一半径对原始路线做贪心视线捷径平滑；每段捷径都用胶囊通行查询验证。
func _smooth_walk_route(route: Array[Vector2], radius: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	if route.size() <= 1:
		return result
	var last := route.size() - 1
	var anchor := 0
	while anchor < last:
		var next := anchor + 1
		for candidate in range(last, anchor, -1):
			if _has_walkable_clear_line(route[anchor], route[candidate], radius):
				next = candidate
				break
		result.append(route[next])
		anchor = next
	return result


## 预先生成指定半径的导航节点状态与主连通分量；在单位登记（比赛准备阶段）调用，
## 避免首次被挡步行查询把整图节点状态计算放进 AI 帧造成单帧尖峰。可重复调用，已预热时直接返回。
func prewarm_nav(radius: float) -> void:
	var data := _get_nav_data(radius)
	if data.size.x <= 0 or data.size.y <= 0:
		return
	var center_index := _nav_index(data, Vector2i(data.size.x / 2, data.size.y / 2))
	if _ensure_nav_component(data, center_index) > 0:
		return
	var count := data.node_count()
	for index in range(count):
		if _ensure_nav_component(data, index) > 0:
			return


## 按精确半径取导航数据；首次使用时只建立空的节点/边缓存，节点状态与连通分量继续按需计算。
func _get_nav_data(radius: float) -> NavData:
	var key := radius
	if _nav_data_cache.has(key):
		return _nav_data_cache[key]
	var data := NavData.new()
	data.radius = radius
	data.subdivisions = _nav_subdivisions
	data.size = _nav_size
	data.subcell_size = cell_size / float(_nav_subdivisions)
	var count := data.node_count()
	data.node_state.resize(count)
	data.components.resize(count)
	data.edge_state.resize(count * 8)
	data.g_score.resize(count)
	data.parent.resize(count)
	data.stamp.resize(count)
	data.closed_stamp.resize(count)
	_nav_data_cache[key] = data
	return data


func _nav_index(data: NavData, cell: Vector2i) -> int:
	return cell.y * data.size.x + cell.x


func _nav_index_to_cell(data: NavData, index: int) -> Vector2i:
	return Vector2i(index % data.size.x, index / data.size.x)


func _nav_index_to_world(data: NavData, index: int) -> Vector2:
	return _nav_cell_to_world(data, _nav_index_to_cell(data, index))


func _nav_cell_to_world(data: NavData, cell: Vector2i) -> Vector2:
	return field_bounds.position + (Vector2(cell) + Vector2(0.5, 0.5)) * data.subcell_size


func _world_to_nav_cell(data: NavData, position: Vector2) -> Vector2i:
	var local := position - field_bounds.position
	var cell := Vector2i(
		int(floor(local.x / data.subcell_size)),
		int(floor(local.y / data.subcell_size)))
	return Vector2i(
		clampi(cell.x, 0, data.size.x - 1),
		clampi(cell.y, 0, data.size.y - 1))


func _nav_cell_in_bounds(data: NavData, cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < data.size.x and cell.y < data.size.y


func _nav_node_state(data: NavData, index: int) -> int:
	var state := int(data.node_state[index])
	if state != 0:
		return state
	var cell := _nav_index_to_cell(data, index)
	var blocked := not _has_walkable_clear_line(
		_nav_cell_to_world(data, cell), _nav_cell_to_world(data, cell), data.radius)
	state = 2 if blocked else 1
	data.node_state[index] = state
	return state


## 乐观连通分量：只按自由节点八邻接标记，不校验边胶囊；用于在 A* 前尽早拒绝分属不同自由区域的查询。
func _ensure_nav_component(data: NavData, index: int) -> int:
	if int(data.components[index]) > 0:
		return int(data.components[index])
	if _nav_node_state(data, index) != 1:
		return 0
	var component := data.next_component
	data.next_component += 1
	data.components[index] = component
	var stack: Array[int] = [index]
	while not stack.is_empty():
		var current: int = stack.pop_back()
		var cell := _nav_index_to_cell(data, current)
		for dir in _NAV_DIRS:
			var neighbor_cell := cell + dir
			if not _nav_cell_in_bounds(data, neighbor_cell):
				continue
			var neighbor := _nav_index(data, neighbor_cell)
			if int(data.components[neighbor]) != 0:
				continue
			if _nav_node_state(data, neighbor) != 1:
				continue
			data.components[neighbor] = component
			stack.append(neighbor)
	return component


## 以中心格向外逐圈枚举格子；同一圈内不再全图线性扫描。
func _ring_cells(center: Vector2i, ring: int, size: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if ring == 0:
		if center.x >= 0 and center.y >= 0 and center.x < size.x and center.y < size.y:
			cells.append(center)
		return cells
	for x in range(center.x - ring, center.x + ring + 1):
		var top := Vector2i(x, center.y - ring)
		if top.x >= 0 and top.y >= 0 and top.x < size.x and top.y < size.y:
			cells.append(top)
		var bottom := Vector2i(x, center.y + ring)
		if bottom.x >= 0 and bottom.y >= 0 and bottom.x < size.x and bottom.y < size.y:
			cells.append(bottom)
	for y in range(center.y - ring + 1, center.y + ring):
		var left := Vector2i(center.x - ring, y)
		if left.x >= 0 and left.y >= 0 and left.x < size.x and left.y < size.y:
			cells.append(left)
		var right := Vector2i(center.x + ring, y)
		if right.x >= 0 and right.y >= 0 and right.x < size.x and right.y < size.y:
			cells.append(right)
	return cells


func _max_ring_around(center: Vector2i, size: Vector2i) -> int:
	return maxi(
		maxi(center.x, size.x - 1 - center.x),
		maxi(center.y, size.y - 1 - center.y))


## 找到能从实际位置直接（胶囊）接入且可通行的最近导航节点；不盲目退回起点格中心。
func _find_start_nav_node(data: NavData, from_world: Vector2, radius: float) -> int:
	var center := _world_to_nav_cell(data, from_world)
	var max_ring := _max_ring_around(center, data.size)
	for ring in range(0, max_ring + 1):
		var best_index := -1
		var best_distance := INF
		for cell in _ring_cells(center, ring, data.size):
			var index := _nav_index(data, cell)
			if _nav_node_state(data, index) != 1:
				continue
			var node_world := _nav_cell_to_world(data, cell)
			var distance := node_world.distance_squared_to(from_world)
			if distance >= best_distance:
				continue
			if not _has_walkable_clear_line(from_world, node_world, radius):
				continue
			best_distance = distance
			best_index = index
		if best_index >= 0:
			return best_index
	return -1


## 选择终点导航节点：目标可站立时尽量保留精确终点；目标在障碍内时投影到与起点同分量的最近可用节点。
func _select_goal_nav_node(
	data: NavData, start_index: int, target_world: Vector2, radius: float
) -> Dictionary:
	var start_component := _ensure_nav_component(data, start_index)
	var center := _world_to_nav_cell(data, target_world)
	var target_standable := is_standable_circle(target_world, radius)
	var projection_key := Vector3i(center.x, center.y, start_component)
	if not target_standable and data.projection_cache.has(projection_key):
		return data.projection_cache[projection_key]
	if target_standable:
		var center_index := _nav_index(data, center)
		if _nav_node_state(data, center_index) == 1:
			var center_component := _ensure_nav_component(data, center_index)
			if center_component != start_component:
				return {
					"ok": false,
					"reason": "disconnected",
					"reason_text": "目标所在区域与起点不连通",
				}
			if _has_walkable_clear_line(
				_nav_cell_to_world(data, center), target_world, radius):
				return {"ok": true, "node": center_index, "goal": target_world, "projected": false}

	var max_ring := _max_ring_around(center, data.size)
	var saw_free := false
	var fallback_index := -1
	var fallback_distance := INF
	for ring in range(0, max_ring + 1):
		for cell in _ring_cells(center, ring, data.size):
			var index := _nav_index(data, cell)
			if _nav_node_state(data, index) != 1:
				continue
			saw_free = true
			if _ensure_nav_component(data, index) != start_component:
				continue
			var node_world := _nav_cell_to_world(data, cell)
			if not target_standable:
				var projected_result := {
					"ok": true, "node": index, "goal": node_world, "projected": true,
				}
				data.projection_cache[projection_key] = projected_result
				return projected_result
			if _has_walkable_clear_line(node_world, target_world, radius):
				return {"ok": true, "node": index, "goal": target_world, "projected": false}
			var distance := node_world.distance_squared_to(target_world)
			if distance < fallback_distance:
				fallback_distance = distance
				fallback_index = index
	if target_standable and fallback_index >= 0:
		return {
			"ok": true,
			"node": fallback_index,
			"goal": _nav_index_to_world(data, fallback_index),
			"projected": true,
		}
	if not saw_free:
		var blocked_result := {
			"ok": false,
			"reason": "goal_blocked",
			"reason_text": "目标位于障碍内且附近没有可站立位置",
		}
		if not target_standable:
			data.projection_cache[projection_key] = blocked_result
		return blocked_result
	var disconnected_result := {
		"ok": false,
		"reason": "disconnected",
		"reason_text": "目标所在区域与起点不连通",
	}
	if not target_standable:
		data.projection_cache[projection_key] = disconnected_result
	return disconnected_result


func _nav_heuristic(data: NavData, index: int, goal_index: int) -> float:
	var cell := _nav_index_to_cell(data, index)
	var goal := _nav_index_to_cell(data, goal_index)
	var dx := absi(cell.x - goal.x)
	var dy := absi(cell.y - goal.y)
	return float(dx + dy) + (1.41421356 - 2.0) * float(mini(dx, dy))


func _heap_push_nav(data: NavData, node: int, score: float) -> void:
	data.heap_nodes.append(node)
	data.heap_f.append(score)
	var index := data.heap_nodes.size() - 1
	while index > 0:
		var parent_index := (index - 1) / 2
		if data.heap_f[parent_index] <= score:
			break
		data.heap_nodes[index] = data.heap_nodes[parent_index]
		data.heap_f[index] = data.heap_f[parent_index]
		index = parent_index
	data.heap_nodes[index] = node
	data.heap_f[index] = score


func _heap_pop_nav(data: NavData) -> int:
	var count := data.heap_nodes.size()
	var top := int(data.heap_nodes[0])
	var last_node := int(data.heap_nodes[count - 1])
	var last_score := data.heap_f[count - 1]
	data.heap_nodes.resize(count - 1)
	data.heap_f.resize(count - 1)
	count -= 1
	if count > 0:
		var index := 0
		while true:
			var left := index * 2 + 1
			if left >= count:
				break
			var right := left + 1
			var child := left
			if right < count and data.heap_f[right] < data.heap_f[left]:
				child = right
			if data.heap_f[child] >= last_score:
				break
			data.heap_nodes[index] = data.heap_nodes[child]
			data.heap_f[index] = data.heap_f[child]
			index = child
		data.heap_nodes[index] = last_node
		data.heap_f[index] = last_score
	return top


func _nav_edge_clear(
	data: NavData, from_index: int, to_index: int, from_cell: Vector2i, dir_index: int
) -> bool:
	var key := from_index * 8 + dir_index
	var state := int(data.edge_state[key])
	if state == 0:
		var to_cell := from_cell + _NAV_DIRS[dir_index]
		var clear := _has_walkable_clear_line(
			_nav_cell_to_world(data, from_cell), _nav_cell_to_world(data, to_cell), data.radius)
		state = 1 if clear else 2
		data.edge_state[key] = state
		data.edge_state[to_index * 8 + _NAV_DIR_OPPOSITE[dir_index]] = state
	return state == 1


func _find_grid_path(data: NavData, start_index: int, goal_index: int) -> PackedInt32Array:
	if start_index == goal_index:
		return PackedInt32Array([start_index])
	var cache_key := start_index * data.node_count() + goal_index
	if data.grid_path_cache.has(cache_key):
		return data.grid_path_cache[cache_key]
	data.search_id += 1
	var search_id := data.search_id
	data.heap_nodes.resize(0)
	data.heap_f.resize(0)
	data.stamp[start_index] = search_id
	data.g_score[start_index] = 0.0
	data.parent[start_index] = -1
	_heap_push_nav(data, start_index, _nav_heuristic(data, start_index, goal_index))
	while data.heap_nodes.size() > 0:
		var current := _heap_pop_nav(data)
		if int(data.closed_stamp[current]) == search_id:
			continue
		data.closed_stamp[current] = search_id
		if current == goal_index:
			var result := PackedInt32Array()
			var back := current
			while back >= 0:
				result.append(back)
				back = int(data.parent[back])
			result.reverse()
			if data.grid_path_cache.size() >= GRID_PATH_CACHE_LIMIT:
				data.grid_path_cache.clear()
			data.grid_path_cache[cache_key] = result
			return result
		var cell := _nav_index_to_cell(data, current)
		for dir_index in range(_NAV_DIRS.size()):
			var dir := _NAV_DIRS[dir_index]
			var next_cell := cell + dir
			if not _nav_cell_in_bounds(data, next_cell):
				continue
			var next_index := _nav_index(data, next_cell)
			if _nav_node_state(data, next_index) != 1:
				continue
			if dir.x != 0 and dir.y != 0:
				var side_a_cell := Vector2i(cell.x + dir.x, cell.y)
				var side_b_cell := Vector2i(cell.x, cell.y + dir.y)
				if not _nav_cell_in_bounds(data, side_a_cell) or not _nav_cell_in_bounds(data, side_b_cell):
					continue
				if _nav_node_state(data, _nav_index(data, side_a_cell)) != 1:
					continue
				if _nav_node_state(data, _nav_index(data, side_b_cell)) != 1:
					continue
			if not _nav_edge_clear(data, current, next_index, cell, dir_index):
				continue
			var tentative := data.g_score[current] + float(_NAV_DIR_COSTS[dir_index])
			if int(data.stamp[next_index]) != search_id or tentative + 0.0001 < data.g_score[next_index]:
				data.stamp[next_index] = search_id
				data.g_score[next_index] = tentative
				data.parent[next_index] = current
				_heap_push_nav(
					data, next_index, tentative + _nav_heuristic(data, next_index, goal_index))
	var empty_path := PackedInt32Array()
	if data.grid_path_cache.size() >= GRID_PATH_CACHE_LIMIT:
		data.grid_path_cache.clear()
	data.grid_path_cache[cache_key] = empty_path
	return empty_path


## 找到线段与墙类或弹力墙形状的最早碰撞；没有碰撞时返回空字典。
## for_ball 为真时额外检查屏障；bounce 表示碰撞的是弹力墙类形状。
## 返回值的 point 为碰撞点，normal 为指向来球一侧的碰撞法线。
func find_shape_collision(from: Vector2, to: Vector2, for_ball: bool) -> Dictionary:
	var started_us := _perf_start()
	var collision := _find_shape_collision(from, to, for_ball)
	_perf_stop(2, started_us)
	return collision


func _find_shape_collision(from: Vector2, to: Vector2, for_ball: bool) -> Dictionary:
	if (to - from).length_squared() <= 0.000001:
		return {}

	var polygon_shapes: Array = _ball_polygon_shapes if for_ball else _player_polygon_shapes
	var cylinder_shapes: Array = _ball_cylinder_shapes if for_ball else _player_cylinder_shapes
	var shape_count := _ball_shape_count if for_ball else _player_shape_count
	if shape_count == 0:
		return {}

	var segment_min := Vector2(minf(from.x, to.x), minf(from.y, to.y))
	var segment_max := Vector2(maxf(from.x, to.x), maxf(from.y, to.y))
	_collision_best_distance = INF
	_collision_best_point = Vector2.ZERO
	_collision_best_normal = Vector2.ZERO
	_collision_best_bounce = false
	# 线段跨过的格子不多时按格取候选形状；长线段跨格数多于形状总数时直接线性扫描形状。
	var min_cell := _point_to_cell(segment_min)
	var max_cell := _point_to_cell(segment_max)
	var x0 := clampi(min_cell.x, 0, grid_size.x - 1)
	var x1 := clampi(max_cell.x, 0, grid_size.x - 1)
	var y0 := clampi(min_cell.y, 0, grid_size.y - 1)
	var y1 := clampi(max_cell.y, 0, grid_size.y - 1)
	var cell_count := (x1 - x0 + 1) * (y1 - y0 + 1)
	if cell_count > shape_count:
		for shape in polygon_shapes:
			var cell_rect: Rect2 = shape["rect"]
			if (
				segment_max.x < cell_rect.position.x
				or segment_min.x > cell_rect.end.x
				or segment_max.y < cell_rect.position.y
				or segment_min.y > cell_rect.end.y
			):
				continue
			_consider_polygon_shape(from, to, shape)
		for shape in cylinder_shapes:
			var cell_rect: Rect2 = shape["rect"]
			if (
				segment_max.x < cell_rect.position.x
				or segment_min.x > cell_rect.end.x
				or segment_max.y < cell_rect.position.y
				or segment_min.y > cell_rect.end.y
			):
				continue
			_consider_cylinder_shape(from, to, shape)
	else:
		var poly_index := _ball_poly_cells if for_ball else _player_poly_cells
		var cyl_index := _ball_cyl_cells if for_ball else _player_cyl_cells
		for cy in range(y0, y1 + 1):
			for cx in range(x0, x1 + 1):
				var cell := Vector2i(cx, cy)
				var cell_poly: Variant = poly_index.get(cell)
				if cell_poly != null:
					for shape in cell_poly:
						_consider_polygon_shape(from, to, shape)
				var cell_cyl: Variant = cyl_index.get(cell)
				if cell_cyl != null:
					for shape in cell_cyl:
						_consider_cylinder_shape(from, to, shape)

	if _collision_best_distance == INF:
		return {}
	return {
		"point": _collision_best_point,
		"normal": _collision_best_normal,
		"bounce": _collision_best_bounce,
	}


## 单个多边形/圆角形状与线段的求交，更新当前最优结果。
func _consider_polygon_shape(from: Vector2, to: Vector2, shape: Dictionary) -> void:
	var cell_rect: Rect2 = shape["rect"]
	if (
		maxf(from.x, to.x) < cell_rect.position.x
		or minf(from.x, to.x) > cell_rect.end.x
		or maxf(from.y, to.y) < cell_rect.position.y
		or minf(from.y, to.y) > cell_rect.end.y
	):
		return
	var points: PackedVector2Array = shape["points"]
	var is_round: bool = shape["round"]
	var point_inside := false
	if is_round:
		point_inside = MapPreset.point_in_round_wall(
			from, cell_rect, int(shape["orientation"]))
	else:
		point_inside = MapPreset.point_in_slope_triangle_points(from, points)
	if point_inside:
		var inside_normal := from - Vector2(shape["inside_center"])
		if inside_normal.is_zero_approx():
			inside_normal = Vector2.RIGHT
		if _collision_best_distance > 0.0:
			_collision_best_distance = 0.0
			_collision_best_point = from
			_collision_best_normal = inside_normal.normalized()
			_collision_best_bounce = bool(shape["bounce"])
		return
	var polygon_hit := _segment_polygon_collision(from, to, points)
	if polygon_hit.is_empty():
		return
	var hit_point: Vector2 = polygon_hit["point"]
	var hit_distance := from.distance_to(hit_point)
	if hit_distance >= _collision_best_distance:
		return
	_collision_best_distance = hit_distance
	_collision_best_point = hit_point
	_collision_best_normal = polygon_hit["normal"]
	_collision_best_bounce = bool(shape["bounce"])


## 单个圆柱形状与线段的求交，更新当前最优结果。
func _consider_cylinder_shape(from: Vector2, to: Vector2, shape: Dictionary) -> void:
	var cell_rect: Rect2 = shape["rect"]
	if (
		maxf(from.x, to.x) < cell_rect.position.x
		or minf(from.x, to.x) > cell_rect.end.x
		or maxf(from.y, to.y) < cell_rect.position.y
		or minf(from.y, to.y) > cell_rect.end.y
	):
		return
	var circle_hit := _segment_circle_collision(
		from, to, Vector2(shape["center"]), float(shape["radius"]))
	if circle_hit.is_empty():
		return
	var hit_point: Vector2 = circle_hit["point"]
	var hit_distance := from.distance_to(hit_point)
	if hit_distance >= _collision_best_distance:
		return
	_collision_best_distance = hit_distance
	_collision_best_point = hit_point
	_collision_best_normal = circle_hit["normal"]
	_collision_best_bounce = bool(shape["bounce"])


## 线段与多边形边的最早碰撞；用于三角斜面与圆角墙。
func _segment_polygon_collision(
	from: Vector2,
	to: Vector2,
	points: PackedVector2Array
) -> Dictionary:
	var best_distance := INF
	var best_point := Vector2.ZERO
	var best_normal := Vector2.ZERO
	for index in range(points.size()):
		var edge_a: Vector2 = points[index]
		var edge_b: Vector2 = points[(index + 1) % points.size()]
		var hit = Geometry2D.segment_intersects_segment(from, to, edge_a, edge_b)
		if hit == null:
			continue
		var hit_point: Vector2 = hit
		var hit_distance := from.distance_to(hit_point)
		if hit_distance >= best_distance:
			continue
		var edge := edge_b - edge_a
		var normal := Vector2(-edge.y, edge.x).normalized()
		if normal.dot(from - hit_point) < 0.0:
			normal = -normal
		best_distance = hit_distance
		best_point = hit_point
		best_normal = normal
	if best_distance == INF:
		return {}
	return {"point": best_point, "normal": best_normal}


## 圆是否与矩形相交（含相切）；用于跳跃落点的整格墙校验。
func _circle_intersects_rect(position: Vector2, radius: float, rect: Rect2) -> bool:
	var closest := Vector2(
		clampf(position.x, rect.position.x, rect.end.x),
		clampf(position.y, rect.position.y, rect.end.y)
	)
	return position.distance_squared_to(closest) <= radius * radius


## 圆是否与三角斜面或圆角墙相交（含相切）；用于跳跃落点校验。
func _circle_intersects_corner_shape(
	position: Vector2,
	radius: float,
	cell: Vector2i,
	orientation: int,
	is_round: bool
) -> bool:
	var cell_rect := _cell_rect_world(cell)
	if is_round:
		if MapPreset.point_in_round_wall(position, cell_rect, orientation):
			return true
	else:
		if MapPreset.point_in_slope_triangle(position, cell_rect, orientation):
			return true

	var points: PackedVector2Array
	if is_round:
		points = MapPreset.round_wall_polygon_points(cell_rect, orientation)
	else:
		points = MapPreset.slope_triangle_points(cell_rect, orientation)
	for index in range(points.size()):
		var edge_start: Vector2 = points[index]
		var edge_end: Vector2 = points[(index + 1) % points.size()]
		if _distance_point_to_segment(position, edge_start, edge_end) <= radius:
			return true
	return false


func _circle_intersects_circle(
	position: Vector2,
	radius: float,
	center: Vector2,
	other_radius: float
) -> bool:
	var radius_sum := radius + other_radius
	return position.distance_squared_to(center) <= radius_sum * radius_sum


## 线段与圆的碰撞：返回 point 与 normal；不相交时返回空字典。
func _segment_circle_collision(
	from: Vector2,
	to: Vector2,
	center: Vector2,
	radius: float
) -> Dictionary:
	var offset_from := from - center
	var radius_squared := radius * radius
	if offset_from.length_squared() <= radius_squared:
		var inside_normal := offset_from
		if inside_normal.is_zero_approx():
			inside_normal = Vector2.RIGHT
		return {"point": from, "normal": inside_normal.normalized()}

	var direction := to - from
	var a := direction.length_squared()
	if a <= 0.000001:
		return {}
	var b := 2.0 * offset_from.dot(direction)
	var c := offset_from.length_squared() - radius_squared
	var discriminant := b * b - 4.0 * a * c
	if discriminant < 0.0:
		return {}

	var sqrt_discriminant := sqrt(maxf(discriminant, 0.0))
	var t := -1.0
	var t_one := (-b - sqrt_discriminant) / (2.0 * a)
	var t_two := (-b + sqrt_discriminant) / (2.0 * a)
	if t_one >= 0.0 and t_one <= 1.0:
		t = t_one
	elif t_two >= 0.0 and t_two <= 1.0:
		t = t_two
	if t < 0.0:
		return {}

	var point := from + direction * t
	var normal := point - center
	if normal.is_zero_approx():
		normal = Vector2.RIGHT
	return {"point": point, "normal": normal.normalized()}


## 点到线段的最短距离。
func _distance_point_to_segment(point: Vector2, segment_start: Vector2, segment_end: Vector2) -> float:
	var segment := segment_end - segment_start
	var length_squared := segment.length_squared()
	if length_squared <= 0.000001:
		return point.distance_to(segment_start)
	var t := clampf((point - segment_start).dot(segment) / length_squared, 0.0, 1.0)
	return point.distance_to(segment_start + segment * t)


func _point_to_cell(point: Vector2) -> Vector2i:
	var local := point - field_bounds.position
	return Vector2i(int(floor(local.x / cell_size)), int(floor(local.y / cell_size)))


func _is_point_in_outer_bounds(point: Vector2) -> bool:
	return (
		point.x >= outer_bounds.position.x
		and point.x <= outer_bounds.end.x
		and point.y >= outer_bounds.position.y
		and point.y <= outer_bounds.end.y
	)


func _cell_rect_world(cell: Vector2i) -> Rect2:
	var origin := field_bounds.position + Vector2(cell) * cell_size
	return Rect2(origin, Vector2(cell_size, cell_size))
