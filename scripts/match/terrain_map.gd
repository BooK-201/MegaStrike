class_name TerrainMap
extends RefCounted

## 当前比赛地形的只读查询层：格子阻挡、球员寻路、球路线检查。
## 由 Pitch 按选中的地图预设构建一次；AI 通过 WorldView 读取它，不直接访问节点。

## 球员路径规划只考虑墙；屏障对球员可通行。
## 球路线检查同时考虑墙与屏障。
## AStarGrid2D 只用于球员寻路。

var field_bounds := Rect2(-240, -144, 480, 288)
var cell_size := MapPreset.CELL_SIZE
var grid_size := Vector2i(15, 9)
var walls := {}
var barriers := {}

var _astar := AStarGrid2D.new()


func _init(preset: MapPreset = null, bounds: Rect2 = Rect2(-240, -144, 480, 288)) -> void:
	field_bounds = bounds
	if preset != null:
		grid_size = Vector2i(maxi(preset.width_cells, 1), maxi(preset.height_cells, 1))
		for cell in preset.wall_cells:
			walls[cell] = true
		for cell in preset.barrier_cells:
			barriers[cell] = true

	cell_size = field_bounds.size.x / float(grid_size.x)
	_astar.region = Rect2i(0, 0, grid_size.x, grid_size.y)
	_astar.cell_size = Vector2.ONE
	_astar.offset = Vector2.ZERO
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.update()

	for cell in walls:
		if is_inside(cell):
			_astar.set_point_solid(cell, true)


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


## 球员能否走过该格；屏障可通过。
func is_walkable_cell(cell: Vector2i) -> bool:
	return is_inside(cell) and not walls.has(cell)


## 球是否会被该格阻挡；墙与屏障都会阻挡球。
func is_ball_blocked_cell(cell: Vector2i) -> bool:
	return walls.has(cell) or barriers.has(cell)


## 从起点到终点是否存在直线通路；for_ball 为真时同时检查屏障。
func has_clear_line(from: Vector2, to: Vector2, for_ball: bool) -> bool:
	var delta := to - from
	var distance := delta.length()
	if distance <= 0.001:
		return true

	var sample_step := cell_size * 0.25
	var samples := maxi(1, int(ceil(distance / sample_step)))
	for index in range(samples + 1):
		var point := from + delta * (float(index) / float(samples))
		if not _is_point_in_grid(point):
			continue
		var cell := _point_to_cell(point)
		if for_ball:
			if is_ball_blocked_cell(cell):
				return false
		elif walls.has(cell):
			return false
	return true


## 球员直线可达检查（忽略屏障）。
func has_walkable_line(from: Vector2, to: Vector2) -> bool:
	return has_clear_line(from, to, false)


## 球直线可达检查（墙与屏障都检查）。
func has_ball_line(from: Vector2, to: Vector2) -> bool:
	return has_clear_line(from, to, true)


## 返回从起点到终点的球员寻路点（世界坐标，包含起点格中心与终点格中心）。
## 终点在墙格内时会改去最近的可走格；不可达时返回空数组。
func find_path(from_world: Vector2, to_world: Vector2) -> PackedVector2Array:
	var start := world_to_cell(from_world)
	var goal := world_to_cell(to_world)
	if walls.has(start):
		start = _nearest_walkable(start)
	if walls.has(goal):
		goal = _nearest_walkable(goal)

	if start == goal:
		return PackedVector2Array([cell_to_world(goal)])

	var grid_path := _astar.get_point_path(start, goal)
	if grid_path.is_empty():
		return PackedVector2Array()

	var result := PackedVector2Array()
	for point in grid_path:
		result.append(cell_to_world(Vector2i(roundi(point.x), roundi(point.y))))
	return result


func _point_to_cell(point: Vector2) -> Vector2i:
	var local := point - field_bounds.position
	return Vector2i(int(floor(local.x / cell_size)), int(floor(local.y / cell_size)))


func _is_point_in_grid(point: Vector2) -> bool:
	return field_bounds.has_point(point)


func _nearest_walkable(cell: Vector2i) -> Vector2i:
	var best := cell
	var best_distance := INF
	for y in range(grid_size.y):
		for x in range(grid_size.x):
			var candidate := Vector2i(x, y)
			if walls.has(candidate):
				continue
			var distance := Vector2(cell - candidate).length_squared()
			if distance < best_distance:
				best_distance = distance
				best = candidate
	return best
