class_name TerrainMap
extends RefCounted

## 当前比赛地形的只读查询层：整格块、斜面、圆角墙、圆柱的几何查询、球员寻路与球路线检查。
## 由 Pitch 按选中的地图预设构建一次；AI 通过 WorldView 读取它，不直接访问节点。

## 球员路径规划考虑墙类与弹力墙（整格、斜面、圆角、圆柱）；屏障对球员可通行。
## 球路线检查同时考虑墙、屏障与弹力墙的所有形状。
## AStarGrid2D 只用于球员寻路；含墙类曲面/斜面时使用细分导航网格。
const NAV_SUBDIVISIONS := 4
## 跳跃落点卡墙时，沿跳跃方向向前/向后搜索可站立位置的步长（像素）。
const JUMP_LANDING_SEARCH_STEP := 1.0

## 高频地形查询的批量采样槽位；每帧由 Pitch 提交一次。
const _PERF_KEYS := [
	"terrain_walk_line", "terrain_ball_line", "terrain_shape", "terrain_path",
]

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

var _astar := AStarGrid2D.new()
var _nav_subdivisions := 1
var _nav_size := Vector2i.ZERO


func _init(preset: MapPreset = null, bounds: Rect2 = Rect2(-240, -144, 480, 288)) -> void:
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
	_astar.region = Rect2i(Vector2i.ZERO, _nav_size)
	_astar.cell_size = Vector2.ONE
	_astar.offset = Vector2.ZERO
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.update()

	for y in range(_nav_size.y):
		for x in range(_nav_size.x):
			var nav_cell := Vector2i(x, y)
			if _is_nav_point_blocked(nav_cell):
				_astar.set_point_solid(nav_cell, true)


func _build_shape_sources() -> void:
	_append_polygon_source(_player_polygon_shapes, slopes, false, false)
	_append_polygon_source(_player_polygon_shapes, bounce_slopes, false, true)
	_append_polygon_source(_player_polygon_shapes, round_walls, true, false)
	_append_polygon_source(_player_polygon_shapes, bounce_round_walls, true, true)

	_append_polygon_source(_ball_polygon_shapes, slopes, false, false)
	_append_polygon_source(_ball_polygon_shapes, bounce_slopes, false, true)
	_append_polygon_source(_ball_polygon_shapes, barrier_slopes, false, false)
	_append_polygon_source(_ball_polygon_shapes, round_walls, true, false)
	_append_polygon_source(_ball_polygon_shapes, bounce_round_walls, true, true)
	_append_polygon_source(_ball_polygon_shapes, barrier_round_walls, true, false)

	_append_cylinder_source(_player_cylinder_shapes, cylinders, false)
	_append_cylinder_source(_player_cylinder_shapes, bounce_cylinders, true)

	_append_cylinder_source(_ball_cylinder_shapes, cylinders, false)
	_append_cylinder_source(_ball_cylinder_shapes, bounce_cylinders, true)
	_append_cylinder_source(_ball_cylinder_shapes, barrier_cylinders, false)


func _append_polygon_source(
	target: Array, cells: Dictionary, is_round: bool, is_bounce: bool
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
		target.append({
			"rect": cell_rect,
			"points": points,
			"orientation": orientation,
			"round": is_round,
			"bounce": is_bounce,
			"inside_center": inside_center,
		})


func _append_cylinder_source(target: Array, cells: Dictionary, is_bounce: bool) -> void:
	for cell in cells:
		var cell_rect := _cell_rect_world(Vector2i(cell))
		target.append({
			"rect": cell_rect,
			"center": cell_rect.get_center(),
			"radius": cell_size * 0.5,
			"bounce": is_bounce,
		})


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
## 球门本体占据外围墙环的开口格，球门正面与 outer_bounds 齐平。
func is_standable_circle(position: Vector2, radius: float) -> bool:
	var safe_radius := maxf(radius, 0.0)
	if (
		position.x - safe_radius < outer_bounds.position.x
		or position.x + safe_radius > outer_bounds.end.x
		or position.y - safe_radius < outer_bounds.position.y
		or position.y + safe_radius > outer_bounds.end.y
	):
		return false

	var min_cell := _point_to_cell(position - Vector2(safe_radius, safe_radius))
	var max_cell := _point_to_cell(position + Vector2(safe_radius, safe_radius))
	for y in range(min_cell.y, max_cell.y + 1):
		for x in range(min_cell.x, max_cell.x + 1):
			var cell := Vector2i(x, y)
			if walls.has(cell):
				if _circle_intersects_rect(position, safe_radius, _cell_rect_world(cell)):
					return false
			if bounce_walls.has(cell):
				if _circle_intersects_rect(position, safe_radius, _cell_rect_world(cell)):
					return false
			if slopes.has(cell) and _circle_intersects_corner_shape(
				position,
				safe_radius,
				cell,
				int(slopes[cell]),
				false
			):
				return false
			if bounce_slopes.has(cell) and _circle_intersects_corner_shape(
				position,
				safe_radius,
				cell,
				int(bounce_slopes[cell]),
				false
			):
				return false
			if round_walls.has(cell) and _circle_intersects_corner_shape(
				position,
				safe_radius,
				cell,
				int(round_walls[cell]),
				true
			):
				return false
			if bounce_round_walls.has(cell) and _circle_intersects_corner_shape(
				position,
				safe_radius,
				cell,
				int(bounce_round_walls[cell]),
				true
			):
				return false
			if cylinders.has(cell) and _circle_intersects_circle(
				position,
				safe_radius,
				_cell_rect_world(cell).get_center(),
				cell_size * 0.5
			):
				return false
			if bounce_cylinders.has(cell) and _circle_intersects_circle(
				position,
				safe_radius,
				_cell_rect_world(cell).get_center(),
				cell_size * 0.5
			):
				return false
	return true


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


## 在 AI 帧结束前一次性提交本地累计值；即使采样器已关闭也清空待提交数据。
func flush_perf() -> void:
	for index in range(_PERF_KEYS.size()):
		var calls := int(_perf_calls[index])
		if calls > 0 and perf != null:
			perf.record_batch(
				_PERF_KEYS[index], int(_perf_us[index]), calls, int(_perf_max_us[index]))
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

	if not find_shape_collision(from, to, for_ball).is_empty():
		return false
	if not for_ball and (not _is_point_in_outer_bounds(from) or not _is_point_in_outer_bounds(to)):
		return false

	var sample_step := cell_size * 0.25
	var samples := maxi(1, int(ceil(distance / sample_step)))
	for index in range(samples + 1):
		var point := from + delta * (float(index) / float(samples))
		var cell := _point_to_cell(point)
		if for_ball:
			if is_ball_blocked_cell(cell):
				return false
		elif walls.has(cell) or bounce_walls.has(cell):
			return false
	return true


## 球员直线可达检查（只忽略屏障）。
func has_walkable_line(from: Vector2, to: Vector2) -> bool:
	return has_clear_line(from, to, false)


## 球直线可达检查（墙、屏障与弹力墙的所有形状都检查）。
func has_ball_line(from: Vector2, to: Vector2) -> bool:
	return has_clear_line(from, to, true)


## 返回从起点到终点的球员寻路点（世界坐标，包含起点格中心与终点格中心）。
## 含墙类曲面/斜面的地图使用细分导航网格；终点在阻挡子格内时会改去最近的可走子格；
## 不可达时返回空数组。
func find_path(from_world: Vector2, to_world: Vector2) -> PackedVector2Array:
	var started_us := _perf_start()
	var path := _find_path(from_world, to_world)
	_perf_stop(3, started_us)
	return path


func _find_path(from_world: Vector2, to_world: Vector2) -> PackedVector2Array:
	var start := _world_to_nav(from_world)
	var goal := _world_to_nav(to_world)
	if _is_nav_point_blocked(start):
		start = _nearest_walkable_nav(start)
	if _is_nav_point_blocked(goal):
		goal = _nearest_walkable_nav(goal)

	if start == goal:
		return PackedVector2Array([_nav_to_world(goal)])

	var grid_path := _astar.get_point_path(start, goal)
	if grid_path.is_empty():
		return PackedVector2Array()

	var result := PackedVector2Array()
	for point in grid_path:
		var nav_cell := Vector2i(roundi(point.x), roundi(point.y))
		result.append(_nav_to_world(nav_cell))
	return result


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
	if polygon_shapes.is_empty() and cylinder_shapes.is_empty():
		return {}

	var segment_min := Vector2(minf(from.x, to.x), minf(from.y, to.y))
	var segment_max := Vector2(maxf(from.x, to.x), maxf(from.y, to.y))
	var best_distance := INF
	var best_point := Vector2.ZERO
	var best_normal := Vector2.ZERO
	var best_bounce := false

	for shape in polygon_shapes:
		var cell_rect: Rect2 = shape["rect"]
		if (
			segment_max.x < cell_rect.position.x
			or segment_min.x > cell_rect.end.x
			or segment_max.y < cell_rect.position.y
			or segment_min.y > cell_rect.end.y
		):
			continue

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
			if best_distance > 0.0:
				best_distance = 0.0
				best_point = from
				best_normal = inside_normal.normalized()
				best_bounce = bool(shape["bounce"])
			continue

		var polygon_hit := _segment_polygon_collision(from, to, points)
		if polygon_hit.is_empty():
			continue
		var hit_point: Vector2 = polygon_hit["point"]
		var hit_distance := from.distance_to(hit_point)
		if hit_distance >= best_distance:
			continue
		best_distance = hit_distance
		best_point = hit_point
		best_normal = polygon_hit["normal"]
		best_bounce = bool(shape["bounce"])

	for shape in cylinder_shapes:
		var cell_rect: Rect2 = shape["rect"]
		if (
			segment_max.x < cell_rect.position.x
			or segment_min.x > cell_rect.end.x
			or segment_max.y < cell_rect.position.y
			or segment_min.y > cell_rect.end.y
		):
			continue
		var circle_hit := _segment_circle_collision(
			from, to, Vector2(shape["center"]), float(shape["radius"]))
		if circle_hit.is_empty():
			continue
		var hit_point: Vector2 = circle_hit["point"]
		var hit_distance := from.distance_to(hit_point)
		if hit_distance >= best_distance:
			continue
		best_distance = hit_distance
		best_point = hit_point
		best_normal = circle_hit["normal"]
		best_bounce = bool(shape["bounce"])

	if best_distance == INF:
		return {}
	return {"point": best_point, "normal": best_normal, "bounce": best_bounce}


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


func _world_to_nav(position: Vector2) -> Vector2i:
	var subcell_size := cell_size / float(_nav_subdivisions)
	var local := position - field_bounds.position
	var nav_cell := Vector2i(
		int(floor(local.x / subcell_size)),
		int(floor(local.y / subcell_size))
	)
	return Vector2i(
		clampi(nav_cell.x, 0, _nav_size.x - 1),
		clampi(nav_cell.y, 0, _nav_size.y - 1)
	)


func _nav_to_world(nav_cell: Vector2i) -> Vector2:
	var subcell_size := cell_size / float(_nav_subdivisions)
	return field_bounds.position + (Vector2(nav_cell) + Vector2(0.5, 0.5)) * subcell_size


func _is_nav_point_blocked(nav_cell: Vector2i) -> bool:
	if (
		nav_cell.x < 0
		or nav_cell.y < 0
		or nav_cell.x >= _nav_size.x
		or nav_cell.y >= _nav_size.y
	):
		return true

	var subcell_size := cell_size / float(_nav_subdivisions)
	var local_center := (Vector2(nav_cell) + Vector2(0.5, 0.5)) * subcell_size
	var cell := Vector2i(
		int(floor(local_center.x / cell_size)),
		int(floor(local_center.y / cell_size))
	)
	if walls.has(cell) or bounce_walls.has(cell):
		return true
	var cell_rect := Rect2(Vector2(cell) * cell_size, Vector2(cell_size, cell_size))
	if slopes.has(cell) and MapPreset.point_in_slope_triangle(
		local_center,
		cell_rect,
		int(slopes[cell])
	):
		return true
	if bounce_slopes.has(cell) and MapPreset.point_in_slope_triangle(
		local_center,
		cell_rect,
		int(bounce_slopes[cell])
	):
		return true
	if round_walls.has(cell) and MapPreset.point_in_round_wall(
		local_center,
		cell_rect,
		int(round_walls[cell])
	):
		return true
	if bounce_round_walls.has(cell) and MapPreset.point_in_round_wall(
		local_center,
		cell_rect,
		int(bounce_round_walls[cell])
	):
		return true
	if cylinders.has(cell) and local_center.distance_squared_to(cell_rect.get_center()) <= (
		cell_size * 0.5 * cell_size * 0.5
	):
		return true
	if bounce_cylinders.has(cell) and local_center.distance_squared_to(cell_rect.get_center()) <= (
		cell_size * 0.5 * cell_size * 0.5
	):
		return true
	return false


func _nearest_walkable_nav(nav_cell: Vector2i) -> Vector2i:
	var best := nav_cell
	var best_distance := INF
	for y in range(_nav_size.y):
		for x in range(_nav_size.x):
			var candidate := Vector2i(x, y)
			if _is_nav_point_blocked(candidate):
				continue
			var distance := Vector2(candidate - nav_cell).length_squared()
			if distance < best_distance:
				best_distance = distance
				best = candidate
	return best
