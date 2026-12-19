class_name MapPreview
extends Control

## 比赛准备阶段的地图略缩图：按 MapPreset 绘制地形、球门与双方角色重生点。
## 重生点显示当前分配的角色名字，可点击并发出 spawn_pressed；
## 我方前锋标记可拖动，也可接收队友拖动：拖到另一前锋位换位、拖到空白处下场、从名单拖入上场。
## 重生点位置与 Pitch 的规则一致：手动格优先，不足时使用默认槽位。

signal spawn_pressed(is_own: bool, slot: int)
signal member_dropped(profile_id: StringName, from_slot: int, target_slot: int)

const DRAG_KIND := &"prepare_member"
const DRAG_AVATAR := preload("res://scripts/flow/prepare_drag_avatar.gd")

const BACKGROUND_COLOR := Color(0.08, 0.095, 0.125, 1.0)
const FIELD_COLOR := Color(0.11, 0.19, 0.15, 1.0)
const FIELD_LINE_COLOR := Color(0.32, 0.45, 0.38, 0.8)
const WALL_COLOR := Color(0, 0, 0, 1)
const BARRIER_FILL_COLOR := Color(0.5, 0.55, 0.62, 0.45)
const BARRIER_OUTLINE_COLOR := Color(0.78, 0.84, 0.92, 0.9)
const BOUNCE_WALL_COLOR := Color(1.0, 0.45, 0.72, 1.0)
const GOAL_COLOR := Color(0.95, 0.8, 0.35, 1.0)
const OWN_SPAWN_COLOR := Color(0.35, 0.65, 1.0, 1.0)
const ENEMY_SPAWN_COLOR := Color(1.0, 0.4, 0.4, 1.0)
const EMPTY_SPAWN_COLOR := Color(0.6, 0.66, 0.74, 0.8)
const DROP_TARGET_RING_COLOR := Color(0.55, 1.0, 0.62, 1.0)
const BALL_SPAWN_COLOR := Color(1, 1, 1, 1)
const LABEL_COLOR := Color(0.94, 0.97, 1.0, 1.0)
const LABEL_BG_COLOR := Color(0.04, 0.05, 0.07, 0.85)

## 每方角色重生点槽位数；与 RunState 的上场位置数量一致。
const SPAWN_SLOT_COUNT := 3
## 默认重生点相对场地半宽/半高的比例；与 Pitch 保持一致。
const KEEPER_SPAWN_X_FRACTION := 0.8
const FORWARD_SPAWN_X_FRACTION := 4.0 / 15.0
const FORWARD_SPAWN_Y_FRACTION := 2.0 / 3.0

## 当前显示的地图预设；为空时只画背景。
var _map: MapPreset
## 我方/敌方各槽位显示的角色名字；空字符串显示为“空”。
var _own_names: Array[String] = ["", "", ""]
var _enemy_names: Array[String] = ["", "", ""]
## 我方各槽位的队员 profile id，供地图上的己方前锋标记作为拖动来源。
var _own_ids: Array[StringName] = [&"", &"", &""]
## 当前拖动悬停的我方前锋位置；-1 表示没有有效落点。
var _drop_target_slot := -1
## 最近一次绘制得到的可点击重生点：position、radius、is_own、slot。
var _spawn_markers: Array[Dictionary] = []


func _ready() -> void:
	resized.connect(queue_redraw)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_exited.connect(_on_mouse_exited)
	queue_redraw()


## 由比赛准备界面传入当前场地图并重绘。
func show_map(map_preset: MapPreset) -> void:
	_map = map_preset
	queue_redraw()


## 更新双方重生点上方显示的角色名字与我方槽位队员 id；由比赛准备界面在选人变化后调用。
func set_roster_names(
	own_names: Array[String],
	enemy_names: Array[String],
	own_ids: Array[StringName] = []
) -> void:
	_own_names = _names_of_size(own_names)
	_enemy_names = _names_of_size(enemy_names)
	_own_ids = _ids_of_size(own_ids)
	queue_redraw()


## 从我方前锋标记开始拖动：只有已上场队友可拖动，玩家门将位不可拖动。
func _get_drag_data(at_position: Vector2) -> Variant:
	var slot := _own_forward_slot_at(at_position)
	if slot < 0 or _own_ids[slot] == &"":
		return null
	set_drag_preview(DRAG_AVATAR.create(_own_names[slot], OWN_SPAWN_COLOR))
	return {"kind": DRAG_KIND, "profile_id": _own_ids[slot], "from_slot": slot}


## 拖动悬停在地图上时判定落点：名单拖入只能放到空/已有前锋位；
## 场上队友可拖到另一前锋位换位或上场；拖到无任何重生点标记的空白处表示下场。
func _can_drop_data(at_position: Vector2, data: Variant) -> bool:
	if not _is_member_drag(data):
		_set_drop_target_slot(-1)
		return false
	var payload: Dictionary = data
	var target_slot := _own_forward_slot_at(at_position)
	var from_slot := int(payload.get("from_slot", -1))
	var accepted := false
	if from_slot >= 0:
		accepted = _can_drop_from_map(payload, from_slot, target_slot, at_position)
	else:
		accepted = target_slot >= 0
	_set_drop_target_slot(target_slot if accepted else -1)
	return accepted


func _drop_data(at_position: Vector2, data: Variant) -> void:
	var accepted := _can_drop_data(at_position, data)
	_set_drop_target_slot(-1)
	if not accepted:
		return
	var payload: Dictionary = data
	var slot := _own_forward_slot_at(at_position)
	member_dropped.emit(
		StringName(payload.get("profile_id", &"")),
		int(payload.get("from_slot", -1)),
		slot
	)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		_set_drop_target_slot(-1)


func _on_mouse_exited() -> void:
	_set_drop_target_slot(-1)


func _set_drop_target_slot(slot: int) -> void:
	if _drop_target_slot == slot:
		return
	_drop_target_slot = slot
	queue_redraw()


func _is_member_drag(data: Variant) -> bool:
	if not (data is Dictionary):
		return false
	var payload: Dictionary = data
	return (
		payload.get("kind", &"") == DRAG_KIND
		and StringName(payload.get("profile_id", &"")) != &""
	)


func _can_drop_from_map(
	payload: Dictionary,
	from_slot: int,
	target_slot: int,
	at_position: Vector2
) -> bool:
	if from_slot <= 0 or from_slot >= SPAWN_SLOT_COUNT:
		return false
	if _own_ids[from_slot] == &"":
		return false
	if StringName(payload.get("profile_id", &"")) != _own_ids[from_slot]:
		return false
	if target_slot >= 0:
		return target_slot != from_slot
	return _marker_at(at_position).is_empty()


## 找到鼠标位置对应的我方前锋落点；门将位与敌方位置均不是落点。
func _own_forward_slot_at(at_position: Vector2) -> int:
	var marker := _marker_at(at_position)
	if marker.is_empty() or not bool(marker.get("is_own", false)):
		return -1
	var slot := int(marker.get("slot", -1))
	return slot if slot > 0 else -1


## 找到鼠标位置下任意一方的重生点标记；空白处返回空字典。
func _marker_at(at_position: Vector2) -> Dictionary:
	for marker in _spawn_markers:
		var center: Vector2 = marker.get("position", Vector2.ZERO)
		var radius: float = marker.get("radius", 0.0)
		if at_position.distance_to(center) <= radius + 10.0:
			return marker
	return {}


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mouse_event := event as InputEventMouseButton
	if mouse_event.button_index != MOUSE_BUTTON_LEFT or not mouse_event.pressed:
		return

	for marker in _spawn_markers:
		var center: Vector2 = marker.get("position", Vector2.ZERO)
		var radius: float = marker.get("radius", 0.0)
		if mouse_event.position.distance_to(center) > radius + 6.0:
			continue
		spawn_pressed.emit(bool(marker.get("is_own", false)), int(marker.get("slot", 0)))
		accept_event()
		return


func _names_of_size(source: Array[String]) -> Array[String]:
	var result: Array[String] = []
	for index in range(SPAWN_SLOT_COUNT):
		result.append(source[index] if index < source.size() else "")
	return result


func _ids_of_size(source: Array[StringName]) -> Array[StringName]:
	var result: Array[StringName] = []
	for index in range(SPAWN_SLOT_COUNT):
		result.append(source[index] if index < source.size() else &"")
	return result


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACKGROUND_COLOR)
	_spawn_markers.clear()
	if _map == null:
		return

	var grid := _grid_size()
	var outer := grid + Vector2i(2, 2)
	var cell := minf(size.x / float(outer.x), size.y / float(outer.y))
	if cell <= 0.0:
		return

	var origin := Vector2(
		(size.x - cell * float(outer.x)) * 0.5,
		(size.y - cell * float(outer.y)) * 0.5
	)
	var field_rect := Rect2(origin + Vector2(cell, cell), Vector2(grid) * cell)
	draw_rect(field_rect, FIELD_COLOR)
	_draw_center_line(field_rect)

	_draw_outer_walls(grid, origin, cell)
	_draw_goals(grid, origin, cell)
	_draw_walls(grid, origin, cell)
	_draw_barriers(grid, origin, cell)
	_draw_bounce_walls(grid, origin, cell)
	_draw_ball_spawn(grid, origin, cell, field_rect)
	_draw_spawns(grid, field_rect, cell)


func _grid_size() -> Vector2i:
	return Vector2i(maxi(_map.width_cells, 1), maxi(_map.height_cells, 1))


func _draw_center_line(field_rect: Rect2) -> void:
	var center_y := field_rect.position.y + field_rect.size.y * 0.5
	draw_line(
		Vector2(field_rect.position.x, center_y),
		Vector2(field_rect.end.x, center_y),
		FIELD_LINE_COLOR,
		1.0
	)


## 外围墙环：四周各一格，左右墙按当前地图的球门长度与上下偏移留出球门开口。
func _draw_outer_walls(grid: Vector2i, origin: Vector2, cell: float) -> void:
	for cell_coord in _map.get_perimeter_wall_cells():
		draw_rect(_cell_rect(cell_coord, origin, cell), WALL_COLOR)


## 球门：左右各一个 1 格宽、长度由地图预设决定的矩形，直接占据外围墙环的开口格并按预设上下偏移。
func _draw_goals(grid: Vector2i, origin: Vector2, cell: float) -> void:
	var opening_start := _map.get_goal_opening_start()
	var goal_length := float(_map.get_goal_length_cells())
	for x in [-1, grid.x]:
		var rect := Rect2(
			origin + Vector2(x + 1, opening_start + 1) * cell,
			Vector2(cell, cell * goal_length)
		)
		draw_rect(rect, GOAL_COLOR, false, 2.0)


func _draw_walls(grid: Vector2i, origin: Vector2, cell: float) -> void:
	for cell_coord in _map.wall_cells:
		if _in_bounds(cell_coord, grid):
			draw_rect(_cell_rect(cell_coord, origin, cell), WALL_COLOR)

	for orientation in MapPreset.SLOPE_ORIENTATIONS:
		for cell_coord in _map.get_slope_cells(orientation):
			if not _in_bounds(cell_coord, grid):
				continue
			draw_colored_polygon(
				MapPreset.slope_triangle_points(_cell_rect(cell_coord, origin, cell), orientation),
				WALL_COLOR
			)
		for cell_coord in _map.get_round_wall_cells(orientation):
			if not _in_bounds(cell_coord, grid):
				continue
			draw_colored_polygon(
				MapPreset.round_wall_polygon_points(_cell_rect(cell_coord, origin, cell), orientation),
				WALL_COLOR
			)

	for cell_coord in _map.cylinder_cells:
		if not _in_bounds(cell_coord, grid):
			continue
		draw_circle(_cell_rect(cell_coord, origin, cell).get_center(), cell * 0.5, WALL_COLOR)


func _draw_barriers(grid: Vector2i, origin: Vector2, cell: float) -> void:
	for cell_coord in _map.barrier_cells:
		if not _in_bounds(cell_coord, grid):
			continue
		var rect := _cell_rect(cell_coord, origin, cell)
		draw_rect(rect, BARRIER_FILL_COLOR)
		draw_rect(rect, BARRIER_OUTLINE_COLOR, false, 1.0)

	for orientation in MapPreset.SLOPE_ORIENTATIONS:
		for cell_coord in _map.get_barrier_slope_cells(orientation):
			if not _in_bounds(cell_coord, grid):
				continue
			_draw_polygon_outline(
				MapPreset.slope_triangle_points(_cell_rect(cell_coord, origin, cell), orientation)
			)
		for cell_coord in _map.get_barrier_round_wall_cells(orientation):
			if not _in_bounds(cell_coord, grid):
				continue
			_draw_polygon_outline(
				MapPreset.round_wall_polygon_points(_cell_rect(cell_coord, origin, cell), orientation)
			)

	for cell_coord in _map.barrier_cylinder_cells:
		if not _in_bounds(cell_coord, grid):
			continue
		var center := _cell_rect(cell_coord, origin, cell).get_center()
		draw_circle(center, cell * 0.5, BARRIER_FILL_COLOR)
		draw_arc(center, cell * 0.5, 0.0, TAU, 24, BARRIER_OUTLINE_COLOR, 1.0)


func _draw_bounce_walls(grid: Vector2i, origin: Vector2, cell: float) -> void:
	for cell_coord in _map.bounce_wall_cells:
		if _in_bounds(cell_coord, grid):
			draw_rect(_cell_rect(cell_coord, origin, cell), BOUNCE_WALL_COLOR)

	for orientation in MapPreset.SLOPE_ORIENTATIONS:
		for cell_coord in _map.get_bounce_slope_cells(orientation):
			if not _in_bounds(cell_coord, grid):
				continue
			draw_colored_polygon(
				MapPreset.slope_triangle_points(_cell_rect(cell_coord, origin, cell), orientation),
				BOUNCE_WALL_COLOR
			)
		for cell_coord in _map.get_bounce_round_wall_cells(orientation):
			if not _in_bounds(cell_coord, grid):
				continue
			draw_colored_polygon(
				MapPreset.round_wall_polygon_points(_cell_rect(cell_coord, origin, cell), orientation),
				BOUNCE_WALL_COLOR
			)

	for cell_coord in _map.bounce_cylinder_cells:
		if not _in_bounds(cell_coord, grid):
			continue
		draw_circle(_cell_rect(cell_coord, origin, cell).get_center(), cell * 0.5, BOUNCE_WALL_COLOR)


func _draw_polygon_outline(points: PackedVector2Array) -> void:
	draw_colored_polygon(points, BARRIER_FILL_COLOR)
	for index in range(points.size()):
		draw_line(
			points[index],
			points[(index + 1) % points.size()],
			BARRIER_OUTLINE_COLOR,
			1.0
		)


## 球重生点：有手动格时画手动格，否则画场地中心。
func _draw_ball_spawn(grid: Vector2i, origin: Vector2, cell: float, field_rect: Rect2) -> void:
	var has_ball_spawn := false
	for cell_coord in _map.ball_spawn_cells:
		if not _in_bounds(cell_coord, grid):
			continue
		has_ball_spawn = true
		draw_circle(_cell_rect(cell_coord, origin, cell).get_center(), cell * 0.16, BALL_SPAWN_COLOR)
	if not has_ball_spawn:
		draw_circle(field_rect.get_center(), cell * 0.16, BALL_SPAWN_COLOR)


## 双方 3 个角色重生点：显示角色名字，拖动悬停在我方前锋位时画落点高亮环。
func _draw_spawns(grid: Vector2i, field_rect: Rect2, cell: float) -> void:
	var positions := _spawn_world_positions(grid)
	var radius := maxf(cell * 0.32, 6.0)

	for side in range(2):
		var is_own := side == 0
		var side_positions: Array[Vector2] = positions["own"] if is_own else positions["enemy"]
		for slot in range(mini(SPAWN_SLOT_COUNT, side_positions.size())):
			var screen_position := _world_to_preview(side_positions[slot], grid, field_rect, cell)
			_spawn_markers.append({
				"position": screen_position,
				"radius": radius,
				"is_own": is_own,
				"slot": slot,
			})

			var name_text: String = _own_names[slot] if is_own else _enemy_names[slot]
			var has_player := not name_text.is_empty()
			var marker_color := OWN_SPAWN_COLOR if is_own else ENEMY_SPAWN_COLOR
			if has_player:
				draw_circle(screen_position, radius, marker_color)
				draw_arc(screen_position, radius, 0.0, TAU, 24, Color(0, 0, 0, 0.7), 1.5)
			else:
				draw_arc(screen_position, radius, 0.0, TAU, 24, EMPTY_SPAWN_COLOR, 2.0)

			if is_own and slot == _drop_target_slot:
				draw_arc(screen_position, radius + 4.0, 0.0, TAU, 28, DROP_TARGET_RING_COLOR, 3.0)

			_draw_spawn_name(screen_position, radius, name_text if has_player else "空", cell)


## 重生点上方的名字：深色底 + 浅色字，避免与地形混在一起。
func _draw_spawn_name(center: Vector2, radius: float, text: String, cell: float) -> void:
	var font := get_theme_default_font()
	if font == null:
		return
	var font_size := clampi(int(cell * 0.72), 9, 16)
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var baseline := Vector2(center.x - text_size.x * 0.5, center.y - radius - 4.0)
	var background := Rect2(
		baseline.x - 2.0,
		baseline.y - text_size.y + 2.0,
		text_size.x + 4.0,
		text_size.y + 2.0
	)
	draw_rect(background, LABEL_BG_COLOR)
	draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, LABEL_COLOR)


## 计算双方 3 个槽位的世界坐标；规则与 Pitch._apply_map_geometry() 保持一致。
func _spawn_world_positions(grid: Vector2i) -> Dictionary:
	var half := Vector2(grid) * MapPreset.CELL_SIZE * 0.5
	var forward_x := half.x * FORWARD_SPAWN_X_FRACTION
	var forward_y := half.y * FORWARD_SPAWN_Y_FRACTION

	var default_own: Array[Vector2] = [
		Vector2(-half.x * KEEPER_SPAWN_X_FRACTION, 0.0),
		Vector2(-forward_x, -forward_y),
		Vector2(-forward_x, forward_y),
	]
	var default_enemy: Array[Vector2] = [
		Vector2(half.x * KEEPER_SPAWN_X_FRACTION, 0.0),
		Vector2(forward_x, -forward_y),
		Vector2(forward_x, forward_y),
	]

	var own_positions := _merge_spawn_positions(
		default_own,
		_manual_character_spawn_positions(true, grid, half)
	)
	var enemy_positions := _merge_spawn_positions(
		default_enemy,
		_manual_character_spawn_positions(false, grid, half)
	)
	return {"own": own_positions, "enemy": enemy_positions}


## 手动角色重生点：左半场给我方、右半场给敌方，按槽位顺序排序。
func _manual_character_spawn_positions(
	is_own: bool,
	grid: Vector2i,
	half: Vector2
) -> Array[Vector2]:
	var positions: Array[Vector2] = []
	for cell_coord in _map.character_spawn_cells:
		if not _in_bounds(cell_coord, grid):
			continue
		var is_left_half := cell_coord.x * 2 < grid.x
		if is_left_half != is_own:
			continue
		positions.append(
			(Vector2(cell_coord) + Vector2(0.5, 0.5)) * MapPreset.CELL_SIZE - half
		)
	if is_own:
		positions.sort_custom(_compare_own_spawn_positions)
	else:
		positions.sort_custom(_compare_enemy_spawn_positions)
	return positions


func _merge_spawn_positions(defaults: Array[Vector2], manual: Array[Vector2]) -> Array[Vector2]:
	var positions: Array[Vector2] = []
	for index in range(defaults.size()):
		positions.append(defaults[index])
	for index in range(mini(manual.size(), positions.size())):
		positions[index] = manual[index]
	return positions


func _compare_own_spawn_positions(left: Vector2, right: Vector2) -> bool:
	if not is_equal_approx(left.x, right.x):
		return left.x < right.x
	return left.y < right.y


func _compare_enemy_spawn_positions(left: Vector2, right: Vector2) -> bool:
	if not is_equal_approx(left.x, right.x):
		return left.x > right.x
	return left.y < right.y


func _world_to_preview(world: Vector2, grid: Vector2i, field_rect: Rect2, cell: float) -> Vector2:
	return field_rect.position + (world / MapPreset.CELL_SIZE + Vector2(grid) * 0.5) * cell


func _in_bounds(cell_coord: Vector2i, grid: Vector2i) -> bool:
	return (
		cell_coord.x >= 0 and cell_coord.y >= 0
		and cell_coord.x < grid.x and cell_coord.y < grid.y
	)


## 地图格在略缩图里的矩形；origin 对应外围墙环左上角（格坐标 -1,-1）。
func _cell_rect(cell_coord: Vector2i, origin: Vector2, cell: float) -> Rect2:
	return Rect2(origin + Vector2(cell_coord + Vector2i(1, 1)) * cell, Vector2(cell, cell))
