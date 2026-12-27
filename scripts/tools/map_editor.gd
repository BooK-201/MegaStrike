extends Control

## 作者用地图编辑与地图池分配工具：在地图编辑模式绘制地图预设的墙/屏障/弹力墙（方块/斜面/圆柱/圆角）与重生点并写回 .tres；
## 在地图池分配模式维护地图池成员与权重，并用同一套地图绘制只读预览选中地图。
## 只用于开发编辑，不参与比赛运行；运行时仍读取原 MapPreset 与 MapPoolTable 数据。

const MAP_TABLE_PATH := "res://scenes/match/map_table.tres"
const MAP_POOL_TABLE_PATH := "res://scenes/match/map_pool_table.tres"
const MAPS_DIR := "res://scenes/match/maps"
const CELL_SIZE := 32.0
const GRID_MARGIN := 24.0
## 网格左右为球门本体预留的一格宽度，保证画在边界外的球门完整可见。
const GOAL_RING_WIDTH := MapPreset.CELL_SIZE
const TOP_BAR_HEIGHT := 264.0
const MIN_FIELD_CELLS := 5
const MAX_FIELD_CELLS := 40
## 地图池分配模式右侧成员面板宽度；左侧预览区域相应让出这块宽度。
const POOL_PANEL_WIDTH := 560.0

const BACKGROUND_COLOR := Color(0.16, 0.18, 0.22, 1.0)
const FIELD_COLOR := Color(0.93, 0.95, 0.98, 1.0)
const GRID_LINE_COLOR := Color(0.66, 0.70, 0.76, 0.85)
const GRID_BORDER_COLOR := Color(0.20, 0.23, 0.28, 1.0)
const GOAL_MARKER_COLOR := Color(0.25, 0.70, 0.45, 0.95)
const WALL_COLOR := Color(0, 0, 0, 1)
const BARRIER_FILL_COLOR := Color(0.5, 0.55, 0.62, 0.45)
const BARRIER_OUTLINE_COLOR := Color(0.78, 0.84, 0.92, 0.9)
const BOUNCE_WALL_COLOR := Color(1.0, 0.45, 0.72, 1.0)
const BALL_SPAWN_FILL_COLOR := Color(1.0, 1.0, 1.0, 1.0)
const BALL_SPAWN_OUTLINE_COLOR := Color(0.12, 0.35, 0.80, 1.0)
const OWN_SPAWN_COLOR := Color(0.18, 0.52, 1.0, 1.0)
const ENEMY_SPAWN_COLOR := Color(1.0, 0.30, 0.30, 1.0)
const WALL_PREVIEW_COLOR := Color(0.0, 0.0, 0.0, 0.35)
const BARRIER_PREVIEW_COLOR := Color(0.5, 0.55, 0.62, 0.55)
const BOUNCE_PREVIEW_COLOR := Color(1.0, 0.45, 0.72, 0.45)
const ERASE_PREVIEW_COLOR := Color(1.0, 0.25, 0.25, 0.30)

enum Brush {
	WALL,
	BARRIER,
	ERASE,
	SLOPE_TOP_LEFT,
	SLOPE_TOP_RIGHT,
	SLOPE_BOTTOM_LEFT,
	SLOPE_BOTTOM_RIGHT,
	CYLINDER,
	ROUND_WALL_TOP_LEFT,
	ROUND_WALL_TOP_RIGHT,
	ROUND_WALL_BOTTOM_LEFT,
	ROUND_WALL_BOTTOM_RIGHT,
	BOUNCE_WALL,
	BOUNCE_SLOPE_TOP_LEFT,
	BOUNCE_SLOPE_TOP_RIGHT,
	BOUNCE_SLOPE_BOTTOM_LEFT,
	BOUNCE_SLOPE_BOTTOM_RIGHT,
	BOUNCE_CYLINDER,
	BOUNCE_ROUND_WALL_TOP_LEFT,
	BOUNCE_ROUND_WALL_TOP_RIGHT,
	BOUNCE_ROUND_WALL_BOTTOM_LEFT,
	BOUNCE_ROUND_WALL_BOTTOM_RIGHT,
	BARRIER_SLOPE_TOP_LEFT,
	BARRIER_SLOPE_TOP_RIGHT,
	BARRIER_SLOPE_BOTTOM_LEFT,
	BARRIER_SLOPE_BOTTOM_RIGHT,
	BARRIER_CYLINDER,
	BARRIER_ROUND_WALL_TOP_LEFT,
	BARRIER_ROUND_WALL_TOP_RIGHT,
	BARRIER_ROUND_WALL_BOTTOM_LEFT,
	BARRIER_ROUND_WALL_BOTTOM_RIGHT,
	BALL_SPAWN,
	GOALKEEPER_SPAWN,
	FORWARD_SPAWN,
}

enum BrushShape {
	BLOCK,
	SLOPE,
	CYLINDER,
	ROUND_WALL,
}

enum ToolMode {
	EDIT,
	POOL,
}

const ORIENTATION_NAMES := ["左上", "右上", "左下", "右下"]

var _map_paths: Array[String] = []
var _current_index := -1
var _source_path := ""
var _working_map: MapPreset
var _map_table: MapTable
var _brush := Brush.WALL
var _material := Brush.WALL
var _shape := BrushShape.BLOCK
var _special_brush := -1
var _slope_orientation := MapPreset.SlopeOrientation.TOP_LEFT
var _block_shape_button: Button
var _slope_shape_button: Button
var _cylinder_shape_button: Button
var _round_shape_button: Button
var _special_buttons: Array[Button] = []
var _orientation_label: Label
var _hover_cell := Vector2i(-1, -1)
var _mirror_enabled := true
var _dirty := false
var _notice := ""
var _pending_action := Callable()
var _pending_selection := -1

var _map_option: OptionButton
var _width_spin: SpinBox
var _height_spin: SpinBox
var _goal_length_spin: SpinBox
var _goal_offset_spin: SpinBox
var _goal_health_spin: SpinBox
var _goal_controls_syncing := false
var _size_controls_syncing := false
var _status_label: Label
var _map_id_edit: LineEdit
var _map_name_edit: LineEdit
var _map_tags_button: Button
var _map_info_syncing := false
var _confirm_dialog: ConfirmationDialog
var _delete_map_dialog: ConfirmationDialog
var _tag_dialog: ConfirmationDialog
var _tag_input: LineEdit
var _tag_list: ItemList

var _tool_mode := ToolMode.EDIT
var _pool_table: MapPoolTable
var _selected_pool: MapPool
var _preview_map: MapPreset
var _pool_dirty := false
var _pool_notice := ""
var _pool_building := false
var _pool_mode_active := false
var _edit_mode_button: Button
var _pool_mode_button: Button
var _edit_rows_box: VBoxContainer
var _pool_rows_box: VBoxContainer
var _pool_panel: PanelContainer
var _pool_option: OptionButton
var _pool_id_edit: LineEdit
var _pool_name_edit: LineEdit
var _pool_search: LineEdit
var _pool_entries_scroll: ScrollContainer
var _pool_entries_box: VBoxContainer
var _pool_status_label: Label
var _pool_issue_text: TextEdit
var _delete_pool_dialog: ConfirmationDialog


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_toolbar()
	_update_active_brush()
	_build_confirm_dialog()
	_build_delete_map_dialog()
	_build_delete_pool_dialog()
	_build_tag_dialog()
	resized.connect(queue_redraw)
	_load_map_table()
	_load_pool_table()
	_apply_tool_mode()


## 当前画面绘制的预览地图：编辑模式为正在编辑的地图，地图池分配模式为选中的预览地图。
func _displayed_map() -> MapPreset:
	if _tool_mode == ToolMode.POOL:
		return _preview_map
	return _working_map


## 跟踪鼠标所在格，用于半透明绘制预览；鼠标离开网格或处于地图池分配模式时清空。
func _process(_delta: float) -> void:
	if _tool_mode != ToolMode.EDIT or _working_map == null:
		if _hover_cell != Vector2i(-1, -1):
			_hover_cell = Vector2i(-1, -1)
			queue_redraw()
		return
	var cell := _cell_from_position(get_local_mouse_position())
	if cell != _hover_cell:
		_hover_cell = cell
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACKGROUND_COLOR)

	var map := _displayed_map()
	if map != null:
		var grid := _grid_rect()
		if grid.size.x > 0.0 and grid.size.y > 0.0:
			var cell_size := _cell_pixel_size()
			draw_rect(grid, FIELD_COLOR)

			for cell in map.wall_cells:
				draw_rect(_cell_rect(cell, grid, cell_size), WALL_COLOR)

			for orientation in MapPreset.SLOPE_ORIENTATIONS:
				for cell in map.get_slope_cells(orientation):
					var slope_rect := _cell_rect(cell, grid, cell_size)
					var slope_points := MapPreset.slope_triangle_points(slope_rect, orientation)
					draw_colored_polygon(slope_points, WALL_COLOR)
				for cell in map.get_round_wall_cells(orientation):
					draw_colored_polygon(
						MapPreset.round_wall_polygon_points(_cell_rect(cell, grid, cell_size), orientation),
						WALL_COLOR
					)
			var wall_radius := minf(cell_size.x, cell_size.y) * 0.5
			for cell in map.cylinder_cells:
				draw_circle(_cell_center(cell, grid, cell_size), wall_radius, WALL_COLOR)

			for cell in map.barrier_cells:
				var barrier_rect := _cell_rect(cell, grid, cell_size)
				draw_rect(barrier_rect, BARRIER_FILL_COLOR)
				draw_rect(barrier_rect, BARRIER_OUTLINE_COLOR, false, 1.0)
			for orientation in MapPreset.SLOPE_ORIENTATIONS:
				for cell in map.get_barrier_slope_cells(orientation):
					_draw_barrier_polygon(
						MapPreset.slope_triangle_points(_cell_rect(cell, grid, cell_size), orientation)
					)
				for cell in map.get_barrier_round_wall_cells(orientation):
					_draw_barrier_polygon(
						MapPreset.round_wall_polygon_points(_cell_rect(cell, grid, cell_size), orientation)
					)
			for cell in map.barrier_cylinder_cells:
				var barrier_center := _cell_center(cell, grid, cell_size)
				draw_circle(barrier_center, wall_radius, BARRIER_FILL_COLOR)
				draw_arc(barrier_center, wall_radius, 0.0, TAU, 24, BARRIER_OUTLINE_COLOR, 1.0)

			for cell in map.bounce_wall_cells:
				draw_rect(_cell_rect(cell, grid, cell_size), BOUNCE_WALL_COLOR)

			for orientation in MapPreset.SLOPE_ORIENTATIONS:
				for cell in map.get_bounce_slope_cells(orientation):
					var bounce_slope_rect := _cell_rect(cell, grid, cell_size)
					var bounce_slope_points := MapPreset.slope_triangle_points(bounce_slope_rect, orientation)
					draw_colored_polygon(bounce_slope_points, BOUNCE_WALL_COLOR)
				for cell in map.get_bounce_round_wall_cells(orientation):
					draw_colored_polygon(
						MapPreset.round_wall_polygon_points(_cell_rect(cell, grid, cell_size), orientation),
						BOUNCE_WALL_COLOR
					)
			for cell in map.bounce_cylinder_cells:
				draw_circle(_cell_center(cell, grid, cell_size), wall_radius, BOUNCE_WALL_COLOR)

			for x in range(map.width_cells + 1):
				var line_x := grid.position.x + float(x) * cell_size.x
				draw_line(
					Vector2(line_x, grid.position.y),
					Vector2(line_x, grid.position.y + grid.size.y),
					GRID_LINE_COLOR,
					1.0
				)
			for y in range(map.height_cells + 1):
				var line_y := grid.position.y + float(y) * cell_size.y
				draw_line(
					Vector2(grid.position.x, line_y),
					Vector2(grid.position.x + grid.size.x, line_y),
					GRID_LINE_COLOR,
					1.0
				)

			draw_rect(grid, GRID_BORDER_COLOR, false, 2.0)

			var left_opening_start := map.get_goal_opening_start()
			var right_opening_start := map.get_right_goal_opening_start()
			var goal_height := float(map.get_goal_length_cells()) * cell_size.y
			var left_goal_top := grid.position.y + float(left_opening_start) * cell_size.y
			var right_goal_top := grid.position.y + float(right_opening_start) * cell_size.y
			var goal_health_text := str(map.get_goal_health())
			for goal_rect in [
				Rect2(Vector2(grid.position.x - cell_size.x, left_goal_top), Vector2(cell_size.x, goal_height)),
				Rect2(Vector2(grid.position.x + grid.size.x, right_goal_top), Vector2(cell_size.x, goal_height)),
			]:
				draw_rect(goal_rect, GOAL_MARKER_COLOR)
				draw_rect(goal_rect, GRID_BORDER_COLOR, false, 2.0)
				_draw_goal_health_number(goal_rect, goal_health_text)

			var spawn_radius := minf(cell_size.x, cell_size.y) * 0.24
			for cell in map.ball_spawn_cells:
				var ball_center := _cell_center(cell, grid, cell_size)
				draw_circle(ball_center, spawn_radius, BALL_SPAWN_FILL_COLOR)
				draw_arc(ball_center, spawn_radius, 0.0, TAU, 20, BALL_SPAWN_OUTLINE_COLOR, 2.0)

			var character_labels := _character_spawn_slot_numbers()
			for cell in map.goalkeeper_spawn_cells:
				_draw_character_spawn_marker(
					cell, true, grid, cell_size, spawn_radius, character_labels
				)
			for cell in map.forward_spawn_cells:
				_draw_character_spawn_marker(
					cell, false, grid, cell_size, spawn_radius, character_labels
				)

			if _tool_mode == ToolMode.EDIT:
				_draw_brush_preview(grid, cell_size)

	var hint_text := (
		"左键绘制 · 右键擦除 · 滚轮切换斜面/圆角方向 · 角色点编号 1=门将（我方为玩家）"
		if _tool_mode == ToolMode.EDIT
		else "地图池分配 · 点击右侧地图名在左侧预览（只读）"
	)
	draw_string(
		ThemeDB.fallback_font,
		Vector2(GRID_MARGIN, size.y - 8.0),
		hint_text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		14,
		Color(0.80, 0.84, 0.90, 0.85)
	)


func _draw_barrier_polygon(points: PackedVector2Array) -> void:
	draw_colored_polygon(points, BARRIER_FILL_COLOR)
	_draw_polygon_outline(points, BARRIER_OUTLINE_COLOR)


## 在地图编辑器的球门格中央绘制该地图的球门血量，与游戏内球门显示一致。
func _draw_goal_health_number(goal_rect: Rect2, text: String) -> void:
	var font := ThemeDB.fallback_font
	if font == null:
		return
	var font_size := clampi(int(goal_rect.size.x * 0.66), 9, 22)
	var available_width := goal_rect.size.x - 4.0
	var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	if text_width > available_width and text_width > 0.0:
		font_size = maxi(8, int(floor(float(font_size) * available_width / text_width)))
	var baseline_y := goal_rect.get_center().y + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	draw_string(
		font,
		Vector2(goal_rect.position.x, baseline_y),
		text,
		HORIZONTAL_ALIGNMENT_CENTER,
		goal_rect.size.x,
		font_size,
		Color(0.03, 0.08, 0.05, 0.95)
	)


## 绘制角色重生点标记：门将带内圈白环，前锋带单圈白环，中央显示槽位编号。
func _draw_character_spawn_marker(
	cell: Vector2i,
	is_goalkeeper: bool,
	grid: Rect2,
	cell_size: Vector2,
	spawn_radius: float,
	labels: Dictionary
) -> void:
	var character_center := _cell_center(cell, grid, cell_size)
	var displayed_map := _displayed_map()
	var map_width := displayed_map.width_cells if displayed_map != null else 0
	var character_color := (
		OWN_SPAWN_COLOR if _is_left_half_cell(cell, map_width) else ENEMY_SPAWN_COLOR
	)
	draw_circle(character_center, spawn_radius, character_color)
	draw_arc(character_center, spawn_radius, 0.0, TAU, 20, Color.WHITE, 2.0 if is_goalkeeper else 1.5)
	if is_goalkeeper:
		draw_arc(character_center, spawn_radius * 0.55, 0.0, TAU, 16, Color.WHITE, 1.5)
	var slot_number: int = int(labels.get(cell, 0))
	if slot_number > 0:
		var font_size := clampi(int(spawn_radius * 1.5), 8, 18)
		var text_width := minf(cell_size.x, 48.0)
		draw_string(
			ThemeDB.fallback_font,
			Vector2(character_center.x - text_width * 0.5, character_center.y + font_size * 0.35),
			str(slot_number),
			HORIZONTAL_ALIGNMENT_CENTER,
			text_width,
			font_size,
			Color.WHITE
		)


func _draw_polygon_outline(points: PackedVector2Array, color: Color) -> void:
	for index in range(points.size()):
		draw_line(
			points[index],
			points[(index + 1) % points.size()],
			color,
			1.0
		)


func _draw_brush_preview(grid: Rect2, cell_size: Vector2) -> void:
	if _working_map == null or _hover_cell.x < 0:
		return

	_draw_preview_cell(_hover_cell, _brush, _slope_orientation, grid, cell_size)
	if not _mirror_enabled:
		return

	var grid_size := Vector2i(_working_map.width_cells, _working_map.height_cells)
	var mirrored_cell := MapPreset.mirror_cell(_hover_cell, grid_size)
	if mirrored_cell != _hover_cell:
		_draw_preview_cell(
			mirrored_cell,
			_mirror_brush(_brush),
			MapPreset.mirror_slope_orientation(_slope_orientation),
			grid,
			cell_size
		)


func _draw_preview_cell(
	cell: Vector2i,
	brush: int,
	orientation: int,
	grid: Rect2,
	cell_size: Vector2
) -> void:
	var rect := _cell_rect(cell, grid, cell_size)
	var center := _cell_center(cell, grid, cell_size)
	var radius := minf(cell_size.x, cell_size.y) * 0.24

	if brush == Brush.ERASE:
		draw_rect(rect, ERASE_PREVIEW_COLOR)
		draw_line(rect.position, rect.end, ERASE_PREVIEW_COLOR, 2.0)
		draw_line(
			Vector2(rect.end.x, rect.position.y),
			Vector2(rect.position.x, rect.end.y),
			ERASE_PREVIEW_COLOR,
			2.0
		)
		return

	if brush == Brush.BALL_SPAWN:
		var ball_outline := BALL_SPAWN_OUTLINE_COLOR
		ball_outline.a = 0.65
		draw_circle(center, radius, Color(1.0, 1.0, 1.0, 0.55))
		draw_arc(center, radius, 0.0, TAU, 20, ball_outline, 2.0)
		return

	if brush == Brush.GOALKEEPER_SPAWN or brush == Brush.FORWARD_SPAWN:
		var spawn_color := (
			OWN_SPAWN_COLOR if _is_left_half_cell(cell, _working_map.width_cells) else ENEMY_SPAWN_COLOR
		)
		spawn_color.a = 0.55
		draw_circle(center, radius, spawn_color)
		draw_arc(center, radius, 0.0, TAU, 20, Color.WHITE, 1.5)
		if brush == Brush.GOALKEEPER_SPAWN:
			draw_arc(center, radius * 0.55, 0.0, TAU, 16, Color.WHITE, 1.5)
		return

	var preview_color := WALL_PREVIEW_COLOR
	if _material == Brush.BARRIER:
		preview_color = BARRIER_PREVIEW_COLOR
	elif _material == Brush.BOUNCE_WALL:
		preview_color = BOUNCE_PREVIEW_COLOR

	match _shape:
		BrushShape.BLOCK:
			draw_rect(rect, preview_color)
		BrushShape.SLOPE:
			draw_colored_polygon(MapPreset.slope_triangle_points(rect, orientation), preview_color)
		BrushShape.CYLINDER:
			draw_circle(center, minf(cell_size.x, cell_size.y) * 0.5, preview_color)
		BrushShape.ROUND_WALL:
			draw_colored_polygon(MapPreset.round_wall_polygon_points(rect, orientation), preview_color)


func _gui_input(event: InputEvent) -> void:
	if _tool_mode != ToolMode.EDIT:
		return
	if event is InputEventMouseButton:
		var mouse_button := event as InputEventMouseButton
		if mouse_button.pressed and mouse_button.button_index == MOUSE_BUTTON_WHEEL_UP:
			if _cycle_slope_orientation(-1):
				get_viewport().set_input_as_handled()
			return
		if mouse_button.pressed and mouse_button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if _cycle_slope_orientation(1):
				get_viewport().set_input_as_handled()
			return
		if mouse_button.button_index == MOUSE_BUTTON_LEFT and mouse_button.pressed:
			_paint_at(mouse_button.position, _brush)
		elif mouse_button.button_index == MOUSE_BUTTON_RIGHT and mouse_button.pressed:
			_paint_at(mouse_button.position, Brush.ERASE)
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if (motion.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_paint_at(motion.position, _brush)
		elif (motion.button_mask & MOUSE_BUTTON_MASK_RIGHT) != 0:
			_paint_at(motion.position, Brush.ERASE)


func _build_toolbar() -> void:
	var top_bar := PanelContainer.new()
	top_bar.name = "Toolbar"
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_left = 0.0
	top_bar.offset_top = 0.0
	top_bar.offset_right = 0.0
	top_bar.offset_bottom = TOP_BAR_HEIGHT
	add_child(top_bar)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	top_bar.add_child(margin)

	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 4)
	margin.add_child(rows)

	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 8)
	rows.add_child(mode_row)
	mode_row.add_child(_make_label("模式 |"))
	var mode_group := ButtonGroup.new()
	_edit_mode_button = _make_toggle_button("地图编辑", mode_group, "编辑地图预设：地形、球门、重生点与标签")
	_edit_mode_button.button_pressed = true
	_edit_mode_button.pressed.connect(_on_mode_pressed.bind(ToolMode.EDIT))
	mode_row.add_child(_edit_mode_button)
	_pool_mode_button = _make_toggle_button("地图池分配", mode_group, "分配地图池成员与权重，并在左侧预览选中地图")
	_pool_mode_button.pressed.connect(_on_mode_pressed.bind(ToolMode.POOL))
	mode_row.add_child(_pool_mode_button)

	_edit_rows_box = VBoxContainer.new()
	_edit_rows_box.add_theme_constant_override("separation", 4)
	rows.add_child(_edit_rows_box)

	_pool_rows_box = VBoxContainer.new()
	_pool_rows_box.add_theme_constant_override("separation", 4)
	rows.add_child(_pool_rows_box)
	_build_pool_toolbar_rows(_pool_rows_box)

	var row_one := HBoxContainer.new()
	row_one.add_theme_constant_override("separation", 8)
	rows.add_child(row_one)

	row_one.add_child(_make_label("地图"))
	_map_option = OptionButton.new()
	_map_option.custom_minimum_size.x = 160.0
	_map_option.item_selected.connect(_on_map_selected)
	row_one.add_child(_map_option)

	row_one.add_child(_make_label("宽度"))
	_width_spin = _make_spin_box()
	_width_spin.tooltip_text = "场地宽度（格）；箭头每次改 2 格"
	_width_spin.custom_arrow_step = 2.0
	_width_spin.value_changed.connect(_on_size_spin_changed)
	row_one.add_child(_width_spin)

	row_one.add_child(_make_label("高度"))
	_height_spin = _make_spin_box()
	_height_spin.tooltip_text = "场地高度（格，须为奇数）；箭头每次改 2 格"
	_height_spin.custom_arrow_step = 2.0
	_height_spin.value_changed.connect(_on_size_spin_changed)
	row_one.add_child(_height_spin)

	var mirror_check := CheckBox.new()
	mirror_check.name = "MirrorCheck"
	mirror_check.text = "中心对称镜像"
	mirror_check.tooltip_text = "开启后，绘制或擦除时同时作用于绕地图中心旋转 180° 的对应格；修改尺寸时以左半边为准重建镜像"
	mirror_check.button_pressed = _mirror_enabled
	mirror_check.toggled.connect(_on_mirror_toggled)
	row_one.add_child(mirror_check)

	var row_goal := HBoxContainer.new()
	row_goal.add_theme_constant_override("separation", 8)
	_edit_rows_box.add_child(row_goal)

	row_goal.add_child(_make_label("球门"))
	row_goal.add_child(_make_label("长度（格）"))
	_goal_length_spin = _make_spin_box()
	_goal_length_spin.tooltip_text = "球门开口与球门本体的纵向长度（格）；不能超过场地高度"
	_goal_length_spin.value_changed.connect(_on_goal_length_changed)
	row_goal.add_child(_goal_length_spin)

	row_goal.add_child(_make_label("上下偏移（格）"))
	_goal_offset_spin = _make_spin_box()
	_goal_offset_spin.tooltip_text = "左侧球门中心相对场地中心的上下偏移：正值向下、负值向上；右侧球门按中心对称反向偏移，范围随高度与长度变化"
	_goal_offset_spin.value_changed.connect(_on_goal_offset_changed)
	row_goal.add_child(_goal_offset_spin)

	row_goal.add_child(_make_label("血量"))
	_goal_health_spin = _make_spin_box()
	_goal_health_spin.min_value = 1.0
	_goal_health_spin.max_value = 99.0
	_goal_health_spin.tooltip_text = "球门最大生命值；每次开球恢复，球门中央显示剩余血量数字"
	_goal_health_spin.value_changed.connect(_on_goal_health_changed)
	row_goal.add_child(_goal_health_spin)

	var row_two := HBoxContainer.new()
	row_two.add_theme_constant_override("separation", 8)
	_edit_rows_box.add_child(row_two)

	row_two.add_child(_make_label("类型 |"))
	var material_group := ButtonGroup.new()
	row_two.add_child(_make_material_button("墙", Brush.WALL, material_group, "墙：同时阻挡球员与球"))
	row_two.add_child(_make_material_button("弹力墙", Brush.BOUNCE_WALL, material_group, "弹力墙：阻挡球员与球，球撞上后反射并加速"))
	row_two.add_child(_make_material_button("屏障", Brush.BARRIER, material_group, "屏障：只阻挡球，不阻挡球员"))

	var row_three := HBoxContainer.new()
	row_three.add_theme_constant_override("separation", 8)
	_edit_rows_box.add_child(row_three)

	row_three.add_child(_make_label("形状 |"))
	var shape_group := ButtonGroup.new()
	_block_shape_button = _make_toggle_button("方块", shape_group, "整格方块")
	_block_shape_button.button_pressed = true
	_block_shape_button.pressed.connect(_on_shape_pressed.bind(BrushShape.BLOCK))
	row_three.add_child(_block_shape_button)
	_slope_shape_button = _make_toggle_button("斜面", shape_group, "三角形斜面；选中后滚轮切换方向")
	_slope_shape_button.pressed.connect(_on_shape_pressed.bind(BrushShape.SLOPE))
	row_three.add_child(_slope_shape_button)
	_cylinder_shape_button = _make_toggle_button("圆柱", shape_group, "1 格直径的圆形墙")
	_cylinder_shape_button.pressed.connect(_on_shape_pressed.bind(BrushShape.CYLINDER))
	row_three.add_child(_cylinder_shape_button)
	_round_shape_button = _make_toggle_button("圆角", shape_group, "格内四分之一圆墙，半径 1 格；选中后滚轮切换方向")
	_round_shape_button.pressed.connect(_on_shape_pressed.bind(BrushShape.ROUND_WALL))
	row_three.add_child(_round_shape_button)

	_orientation_label = _make_label("")
	_orientation_label.modulate = Color(0.82, 0.86, 0.92, 0.9)
	row_three.add_child(_orientation_label)

	var row_four := HBoxContainer.new()
	row_four.add_theme_constant_override("separation", 8)
	_edit_rows_box.add_child(row_four)

	row_four.add_child(_make_label("工具 |"))
	var special_group := ButtonGroup.new()
	special_group.allow_unpress = true
	row_four.add_child(_make_special_button("擦除", Brush.ERASE, special_group, "擦除该格的所有墙、屏障、弹力墙、斜面、圆角、圆柱与重生点"))
	row_four.add_child(_make_special_button("球重生点", Brush.BALL_SPAWN, special_group, "手动球重生点：可放置多个，每次开球随机选一个；未放置时使用场地中心"))
	row_four.add_child(_make_special_button("门将重生点", Brush.GOALKEEPER_SPAWN, special_group, "门将重生点：每方 1 个，左半场给我方、右半场给敌方；编号 1（我方为玩家），未放置时使用默认位置"))
	row_four.add_child(_make_special_button("前锋重生点", Brush.FORWARD_SPAWN, special_group, "前锋重生点：每方最多 2 个，左半场给我方、右半场给敌方；按槽位排序编号 2、3，未放置的槽位使用默认位置"))

	var save_button := Button.new()
	save_button.text = "保存"
	save_button.tooltip_text = "保存 ID、名称、标签、尺寸、球门与全部格子、重生点设置"
	save_button.pressed.connect(_on_save_pressed)
	row_four.add_child(save_button)

	var reload_button := Button.new()
	reload_button.text = "重载"
	reload_button.pressed.connect(_on_reload_pressed)
	row_four.add_child(reload_button)

	_status_label = Label.new()
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status_label.clip_text = true
	row_four.add_child(_status_label)

	var row_five := HBoxContainer.new()
	row_five.add_theme_constant_override("separation", 8)
	_edit_rows_box.add_child(row_five)

	row_five.add_child(_make_label("地图信息"))
	row_five.add_child(_make_label("ID"))
	_map_id_edit = LineEdit.new()
	_map_id_edit.custom_minimum_size.x = 110.0
	_map_id_edit.tooltip_text = "地图 ID；保存在地图资源内，不改变文件名"
	_map_id_edit.text_changed.connect(_on_map_info_changed)
	row_five.add_child(_map_id_edit)

	row_five.add_child(_make_label("名称"))
	_map_name_edit = LineEdit.new()
	_map_name_edit.custom_minimum_size.x = 120.0
	_map_name_edit.text_changed.connect(_on_map_info_changed)
	row_five.add_child(_map_name_edit)

	row_five.add_child(_make_label("标签"))
	_map_tags_button = Button.new()
	_map_tags_button.custom_minimum_size.x = 180.0
	_map_tags_button.text = "编辑标签（0）"
	_map_tags_button.tooltip_text = "打开标签编辑：可添加多个标签，每个标签就是一个标签地图池；显式地图池在地图池编辑器中维护"
	_map_tags_button.pressed.connect(_on_tags_button_pressed)
	row_five.add_child(_map_tags_button)

	var add_map_button := Button.new()
	add_map_button.text = "新增地图"
	add_map_button.pressed.connect(_on_add_map_pressed)
	row_five.add_child(add_map_button)

	var delete_map_button := Button.new()
	delete_map_button.text = "删除地图"
	delete_map_button.pressed.connect(_on_delete_map_pressed)
	row_five.add_child(delete_map_button)

	# 地图信息行置顶，工具行在类型/形状之上；类型与形状放到最下方常用位。
	_edit_rows_box.move_child(row_five, 0)
	_edit_rows_box.move_child(row_four, 3)
	_build_pool_panel()


func _build_pool_toolbar_rows(parent: VBoxContainer) -> void:
	var row_one := HBoxContainer.new()
	row_one.add_theme_constant_override("separation", 8)
	parent.add_child(row_one)

	row_one.add_child(_make_label("地图池"))
	_pool_option = OptionButton.new()
	_pool_option.custom_minimum_size.x = 180.0
	_pool_option.item_selected.connect(_on_pool_option_selected)
	row_one.add_child(_pool_option)

	var new_pool_button := Button.new()
	new_pool_button.text = "新建池"
	new_pool_button.pressed.connect(_on_new_pool_pressed)
	row_one.add_child(new_pool_button)

	var delete_pool_button := Button.new()
	delete_pool_button.text = "删除池"
	delete_pool_button.pressed.connect(_on_delete_pool_pressed)
	row_one.add_child(delete_pool_button)

	var validate_button := Button.new()
	validate_button.text = "校验"
	validate_button.pressed.connect(_on_pool_validate_pressed)
	row_one.add_child(validate_button)

	var save_pool_button := Button.new()
	save_pool_button.text = "保存池表"
	save_pool_button.tooltip_text = "只保存地图池表；地图本身仍用“地图编辑”模式的保存按钮"
	save_pool_button.pressed.connect(_on_save_pool_pressed)
	row_one.add_child(save_pool_button)

	_pool_status_label = _make_label("")
	_pool_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pool_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pool_status_label.clip_text = true
	row_one.add_child(_pool_status_label)

	var row_two := HBoxContainer.new()
	row_two.add_theme_constant_override("separation", 8)
	parent.add_child(row_two)

	row_two.add_child(_make_label("池 ID"))
	_pool_id_edit = LineEdit.new()
	_pool_id_edit.custom_minimum_size.x = 150.0
	_pool_id_edit.tooltip_text = "稳定引用 id；比赛按轮次使用 pool_1～pool_4。"
	_pool_id_edit.text_changed.connect(_on_pool_id_changed)
	row_two.add_child(_pool_id_edit)

	row_two.add_child(_make_label("显示名称"))
	_pool_name_edit = LineEdit.new()
	_pool_name_edit.custom_minimum_size.x = 170.0
	_pool_name_edit.text_changed.connect(_on_pool_name_changed)
	row_two.add_child(_pool_name_edit)

	row_two.add_child(_make_label("搜索地图"))
	_pool_search = LineEdit.new()
	_pool_search.custom_minimum_size.x = 180.0
	_pool_search.placeholder_text = "地图名、id 或标签"
	_pool_search.text_changed.connect(_on_pool_search_changed)
	row_two.add_child(_pool_search)

	var row_three := HBoxContainer.new()
	row_three.add_theme_constant_override("separation", 8)
	parent.add_child(row_three)
	var hint := _make_label("勾选右侧地图加入当前池；未勾选的“单独权重”不生效；点击地图名在左侧预览；标签在地图编辑模式编辑。")
	hint.modulate = Color(0.82, 0.86, 0.92, 0.9)
	row_three.add_child(hint)


func _build_pool_panel() -> void:
	_pool_panel = PanelContainer.new()
	_pool_panel.name = "PoolPanel"
	_pool_panel.anchor_left = 1.0
	_pool_panel.anchor_right = 1.0
	_pool_panel.anchor_top = 0.0
	_pool_panel.anchor_bottom = 1.0
	_pool_panel.offset_left = -POOL_PANEL_WIDTH
	_pool_panel.offset_right = -8.0
	_pool_panel.offset_top = TOP_BAR_HEIGHT + 8.0
	_pool_panel.offset_bottom = -8.0
	add_child(_pool_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	_pool_panel.add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	margin.add_child(box)
	box.add_child(_make_label("当前池地图成员（点击地图名预览）"))

	_pool_entries_scroll = ScrollContainer.new()
	_pool_entries_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pool_entries_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pool_entries_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(_pool_entries_scroll)

	_pool_entries_box = VBoxContainer.new()
	_pool_entries_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pool_entries_box.add_theme_constant_override("separation", 4)
	_pool_entries_scroll.add_child(_pool_entries_box)

	box.add_child(_make_label("校验结果"))
	_pool_issue_text = TextEdit.new()
	_pool_issue_text.editable = false
	_pool_issue_text.custom_minimum_size = Vector2(0, 84)
	box.add_child(_pool_issue_text)


func _build_confirm_dialog() -> void:
	_confirm_dialog = ConfirmationDialog.new()
	_confirm_dialog.title = "丢弃未保存修改"
	_confirm_dialog.ok_button_text = "丢弃修改"
	_confirm_dialog.cancel_button_text = "取消"
	_confirm_dialog.exclusive = true
	_confirm_dialog.confirmed.connect(_on_discard_confirmed)
	_confirm_dialog.canceled.connect(_on_discard_canceled)
	add_child(_confirm_dialog)


func _build_delete_map_dialog() -> void:
	_delete_map_dialog = ConfirmationDialog.new()
	_delete_map_dialog.title = "删除地图"
	_delete_map_dialog.ok_button_text = "删除"
	_delete_map_dialog.cancel_button_text = "取消"
	_delete_map_dialog.exclusive = true
	_delete_map_dialog.confirmed.connect(_on_delete_map_confirmed)
	add_child(_delete_map_dialog)


func _build_tag_dialog() -> void:
	_tag_dialog = ConfirmationDialog.new()
	_tag_dialog.title = "编辑地图标签"
	_tag_dialog.ok_button_text = "应用"
	_tag_dialog.cancel_button_text = "取消"
	_tag_dialog.exclusive = true
	_tag_dialog.confirmed.connect(_on_tag_dialog_confirmed)
	add_child(_tag_dialog)

	var container := VBoxContainer.new()
	container.add_theme_constant_override("separation", 8)
	_tag_dialog.add_child(container)

	container.add_child(_make_label("每个标签就是一个标签地图池；同一地图可添加多个标签。显式地图池在地图池编辑器中维护。"))

	var add_row := HBoxContainer.new()
	add_row.add_theme_constant_override("separation", 8)
	container.add_child(add_row)

	_tag_input = LineEdit.new()
	_tag_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tag_input.placeholder_text = "输入标签后点添加，可一次用逗号分隔多个"
	_tag_input.text_submitted.connect(_on_tag_input_submitted)
	add_row.add_child(_tag_input)

	var add_button := Button.new()
	add_button.text = "添加"
	add_button.pressed.connect(_on_tag_add_pressed)
	add_row.add_child(add_button)

	_tag_list = ItemList.new()
	_tag_list.custom_minimum_size = Vector2(360.0, 180.0)
	container.add_child(_tag_list)

	var remove_button := Button.new()
	remove_button.text = "删除选中标签"
	remove_button.pressed.connect(_on_tag_remove_pressed)
	container.add_child(remove_button)
	_tag_dialog.min_size = Vector2i(420, 320)


func _build_delete_pool_dialog() -> void:
	_delete_pool_dialog = ConfirmationDialog.new()
	_delete_pool_dialog.title = "删除地图池"
	_delete_pool_dialog.ok_button_text = "删除"
	_delete_pool_dialog.cancel_button_text = "取消"
	_delete_pool_dialog.exclusive = true
	_delete_pool_dialog.confirmed.connect(_on_delete_pool_confirmed)
	add_child(_delete_pool_dialog)


# ---------------------------------------------------------------------------
# 地图池分配
# ---------------------------------------------------------------------------

func _load_pool_table() -> void:
	if not FileAccess.file_exists(MAP_POOL_TABLE_PATH):
		_pool_table = MapPoolTable.new()
		_pool_dirty = true
		_pool_notice = "池表不存在，已新建内存数据；保存后写入目标路径。"
	else:
		_pool_table = load(MAP_POOL_TABLE_PATH) as MapPoolTable
		if _pool_table == null:
			_pool_table = MapPoolTable.new()
			_pool_dirty = true
			_pool_notice = "池表读取失败，已新建内存数据；保存后写入目标路径。"
	_selected_pool = null
	if _pool_table.pools.size() > 0:
		_selected_pool = _pool_table.pools[0]
	_refresh_pool_ui()


func _on_mode_pressed(mode: int) -> void:
	_tool_mode = mode
	_apply_tool_mode()


func _apply_tool_mode() -> void:
	var pool_mode := _tool_mode == ToolMode.POOL
	if pool_mode and not _pool_mode_active:
		_refresh_pool_preview_maps()
	_pool_mode_active = pool_mode
	if _edit_rows_box != null:
		_edit_rows_box.visible = not pool_mode
	if _pool_rows_box != null:
		_pool_rows_box.visible = pool_mode
	if _pool_panel != null:
		_pool_panel.visible = pool_mode
	if _edit_mode_button != null:
		_edit_mode_button.set_pressed_no_signal(not pool_mode)
	if _pool_mode_button != null:
		_pool_mode_button.set_pressed_no_signal(pool_mode)
	if pool_mode:
		if _preview_map == null:
			_preview_map = _pick_initial_preview_map()
		_refresh_pool_ui()
	_hover_cell = Vector2i(-1, -1)
	queue_redraw()


## 进入地图池分配模式时从磁盘刷新地图实例，保证预览与已保存的地图一致。
func _refresh_pool_preview_maps() -> void:
	if _map_table == null:
		return
	var preview_id := _preview_map.id if _preview_map != null else &""
	for index in range(_map_table.maps.size()):
		var map := _map_table.maps[index]
		if map == null or map.resource_path.is_empty():
			continue
		var fresh_map := ResourceLoader.load(map.resource_path, "", ResourceLoader.CACHE_MODE_REPLACE) as MapPreset
		if fresh_map != null:
			_map_table.maps[index] = fresh_map
	_preview_map = null
	if preview_id != &"":
		_preview_map = _map_table.get_by_id(preview_id)


func _pick_initial_preview_map() -> MapPreset:
	if _selected_pool != null and _map_table != null:
		for map_id in _selected_pool.get_map_ids():
			var map := _map_table.get_by_id(map_id)
			if map != null:
				return map
	if _working_map != null:
		return _working_map
	if _map_table != null:
		for map in _map_table.maps:
			if map != null:
				return map
	return null


func _refresh_pool_ui() -> void:
	if _pool_option == null:
		return
	if _preview_map != null and _map_table != null and _map_table.get_by_id(_preview_map.id) == null:
		_preview_map = null
	if _preview_map == null and _tool_mode == ToolMode.POOL:
		_preview_map = _pick_initial_preview_map()
	_refresh_pool_option()
	_refresh_pool_detail()
	_update_pool_status()
	_validate_pool()


func _refresh_pool_option() -> void:
	_pool_building = true
	_pool_option.clear()
	var selected_index := -1
	if _pool_table != null:
		for pool in _pool_table.pools:
			if pool == null:
				continue
			var index := _pool_option.item_count
			_pool_option.add_item(_pool_display_name(pool))
			_pool_option.set_item_metadata(index, pool)
			if pool == _selected_pool:
				selected_index = index
	if selected_index < 0 and _pool_option.item_count > 0:
		selected_index = 0
		_selected_pool = _pool_option.get_item_metadata(0) as MapPool
	elif _pool_option.item_count == 0:
		_selected_pool = null
	if selected_index >= 0:
		_pool_option.select(selected_index)
	_pool_building = false


func _refresh_pool_option_text() -> void:
	if _pool_option == null or _selected_pool == null:
		return
	var index := _pool_option.selected
	if index >= 0 and index < _pool_option.item_count:
		_pool_option.set_item_text(index, _pool_display_name(_selected_pool))


func _refresh_pool_detail() -> void:
	if _pool_id_edit == null:
		return
	var has_pool := _selected_pool != null
	_pool_building = true
	_pool_id_edit.editable = has_pool
	_pool_name_edit.editable = has_pool
	_pool_id_edit.text = String(_selected_pool.id) if has_pool else ""
	_pool_name_edit.text = _selected_pool.display_name if has_pool else ""
	_pool_building = false
	_rebuild_pool_entries()


func _rebuild_pool_entries() -> void:
	if _pool_entries_box == null:
		return
	var old_scroll := _pool_entries_scroll.scroll_vertical
	_clear_children(_pool_entries_box)
	if _selected_pool == null or _map_table == null:
		var hint := _make_label("请选择或新建地图池。")
		hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_pool_entries_box.add_child(hint)
		return
	var filter := _pool_search.text if _pool_search != null else ""
	for map in _map_table.maps:
		if map == null or not _matches_pool_map_filter(map, filter):
			continue
		var entry := _selected_pool.get_entry(map.id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_pool_entries_box.add_child(row)

		var member_check := CheckBox.new()
		member_check.text = "加入"
		member_check.button_pressed = entry != null
		member_check.toggled.connect(_on_pool_member_toggled.bind(map.id))
		row.add_child(member_check)

		var preview_button := Button.new()
		var name_text := _map_display_name(map)
		if map == _preview_map:
			name_text = "▶ " + name_text
		preview_button.text = "%s · %s" % [name_text, String(map.id)]
		preview_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		preview_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		preview_button.clip_text = true
		preview_button.tooltip_text = "在左侧预览该地图"
		preview_button.pressed.connect(_on_pool_preview_map_pressed.bind(map))
		row.add_child(preview_button)

		var tags_label := _make_label(_map_tags_text(map))
		tags_label.custom_minimum_size = Vector2(80, 0)
		tags_label.clip_text = true
		row.add_child(tags_label)

		var override_check := CheckBox.new()
		override_check.text = "单独权重"
		override_check.button_pressed = entry != null and entry.has_weight_override
		override_check.disabled = entry == null
		override_check.toggled.connect(_on_pool_override_toggled.bind(map.id))
		row.add_child(override_check)

		var displayed_weight := MapPoolTable.DEFAULT_ENTRY_WEIGHT
		if entry != null:
			displayed_weight = _pool_table.get_entry_weight(entry)
		var weight_spin := _make_pool_weight_spin(displayed_weight)
		weight_spin.editable = entry != null and entry.has_weight_override
		weight_spin.value_changed.connect(_on_pool_weight_changed.bind(map.id))
		row.add_child(weight_spin)
	_pool_entries_scroll.scroll_vertical = old_scroll


func _make_pool_weight_spin(value: float) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = 0.0
	spin.max_value = 1000000.0
	spin.step = 0.05
	spin.value = value
	spin.custom_minimum_size.x = 96.0
	spin.update_on_text_changed = true
	spin.tooltip_text = "抽取时使用的绝对权重；0 表示保留在池中但不会被抽中。"
	return spin


func _on_pool_option_selected(index: int) -> void:
	if _pool_building or index < 0:
		return
	var pool = _pool_option.get_item_metadata(index)
	if pool is MapPool:
		_selected_pool = pool
		_refresh_pool_detail()
		_update_pool_status()
		_validate_pool()


func _on_pool_id_changed(new_text: String) -> void:
	if _pool_building or _selected_pool == null:
		return
	_selected_pool.id = StringName(new_text)
	_mark_pool_dirty()
	_refresh_pool_option_text()


func _on_pool_name_changed(new_text: String) -> void:
	if _pool_building or _selected_pool == null:
		return
	_selected_pool.display_name = new_text
	_mark_pool_dirty()
	_refresh_pool_option_text()


func _on_pool_search_changed(_new_text: String) -> void:
	_rebuild_pool_entries()


func _on_pool_preview_map_pressed(map: MapPreset) -> void:
	if map == null:
		return
	_preview_map = map
	_rebuild_pool_entries()
	queue_redraw()


func _on_pool_member_toggled(pressed: bool, map_id: StringName) -> void:
	if _selected_pool == null:
		return
	if pressed:
		_selected_pool.add_map(map_id)
	else:
		_selected_pool.remove_map(map_id)
	_mark_pool_dirty()
	if _preview_map == null and _map_table != null:
		_preview_map = _map_table.get_by_id(map_id)
	_rebuild_pool_entries()
	_validate_pool()
	queue_redraw()


func _on_pool_override_toggled(pressed: bool, map_id: StringName) -> void:
	if _selected_pool == null or _pool_table == null:
		return
	var entry := _selected_pool.get_entry(map_id)
	if entry == null:
		return
	if pressed and not entry.has_weight_override:
		entry.weight_override = _pool_table.get_entry_weight(entry)
	entry.has_weight_override = pressed
	_mark_pool_dirty()
	_rebuild_pool_entries()


func _on_pool_weight_changed(value: float, map_id: StringName) -> void:
	if _selected_pool == null:
		return
	var entry := _selected_pool.get_entry(map_id)
	if entry == null or not entry.has_weight_override:
		return
	entry.weight_override = value
	_mark_pool_dirty()


func _on_new_pool_pressed() -> void:
	if _pool_table == null:
		return
	var index := 1
	var candidate := StringName("pool_%d" % index)
	while _pool_table.get_pool(candidate) != null:
		index += 1
		candidate = StringName("pool_%d" % index)
	var pool := MapPool.new()
	pool.id = candidate
	pool.display_name = "新地图池"
	_pool_table.pools.append(pool)
	_selected_pool = pool
	_mark_pool_dirty()
	_refresh_pool_ui()
	_pool_id_edit.grab_focus()
	_pool_id_edit.select_all()


func _on_delete_pool_pressed() -> void:
	if _selected_pool == null or _delete_pool_dialog == null:
		return
	_delete_pool_dialog.dialog_text = (
		"确定删除地图池「%s」？只删除池定义，不删除地图，也不影响地图标签。"
		% _pool_display_name(_selected_pool)
	)
	_delete_pool_dialog.popup_centered()


func _on_delete_pool_confirmed() -> void:
	if _pool_table == null or _selected_pool == null:
		return
	for index in range(_pool_table.pools.size()):
		if _pool_table.pools[index] == _selected_pool:
			_pool_table.pools.remove_at(index)
			break
	_selected_pool = null
	_mark_pool_dirty()
	_refresh_pool_ui()


func _on_pool_validate_pressed() -> void:
	var problems := _validate_pool()
	_pool_notice = "校验发现 %d 条提示" % problems.size() if not problems.is_empty() else "校验通过"
	_update_pool_status()


func _validate_pool() -> PackedStringArray:
	var problems := PackedStringArray()
	if _pool_table == null:
		problems.append("地图池表未载入。")
	else:
		problems = _pool_table.validate(_map_table)
		if _map_table == null:
			problems.append("地图表未载入，无法校验地图引用。")
	if _pool_issue_text != null:
		if problems.is_empty():
			_pool_issue_text.text = "校验通过：未发现问题。"
		else:
			_pool_issue_text.text = "\n".join(problems)
	return problems


func _on_save_pool_pressed() -> void:
	if _pool_table == null:
		_pool_notice = "保存失败：地图池表未正确载入。"
		_update_pool_status()
		return
	_validate_pool()
	if not _pool_dirty:
		_pool_notice = "没有需要保存的修改"
		_update_pool_status()
		return
	var err := ResourceSaver.save(_pool_table, MAP_POOL_TABLE_PATH)
	if err == OK:
		_pool_dirty = false
		_pool_notice = "池表已写入文件"
	else:
		_pool_notice = "池表保存失败（错误 %d）" % err
	_update_pool_status()


func _mark_pool_dirty() -> void:
	_pool_dirty = true
	_pool_notice = ""
	_update_pool_status()


func _update_pool_status() -> void:
	if _pool_status_label == null:
		return
	var text := "池表已保存" if not _pool_dirty else "池表有未保存修改"
	if not _pool_notice.is_empty():
		text += " · " + _pool_notice
	_pool_status_label.text = text


func _matches_pool_map_filter(map: MapPreset, filter: String) -> bool:
	if filter.is_empty():
		return true
	var tag_text := PackedStringArray()
	for tag in map.tags:
		tag_text.append(String(tag))
	var haystack := "%s %s %s" % [String(map.id), map.display_name, " ".join(tag_text)]
	return haystack.to_lower().contains(filter.to_lower())


func _map_tags_text(map: MapPreset) -> String:
	if map == null or map.tags.is_empty():
		return "—"
	var names := PackedStringArray()
	for tag in map.tags:
		names.append(String(tag))
	return "、".join(names)


func _pool_display_name(pool: MapPool) -> String:
	if pool == null:
		return "（空池）"
	return pool.display_name if not pool.display_name.is_empty() else String(pool.id)


func _clear_children(box: Node) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _make_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


func _make_spin_box() -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = MIN_FIELD_CELLS
	spin.max_value = MAX_FIELD_CELLS
	spin.step = 1.0
	spin.rounded = true
	spin.custom_minimum_size.x = 64.0
	return spin


func _make_toggle_button(text: String, group: ButtonGroup, tooltip: String = "") -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tooltip
	button.toggle_mode = true
	button.button_group = group
	return button


func _make_material_button(text: String, material: int, group: ButtonGroup, tooltip: String = "") -> Button:
	var button := _make_toggle_button(text, group, tooltip)
	button.button_pressed = material == Brush.WALL
	button.pressed.connect(_on_material_pressed.bind(material))
	return button


func _make_special_button(text: String, brush: int, group: ButtonGroup, tooltip: String = "") -> Button:
	var button := _make_toggle_button(text, group, tooltip)
	button.toggled.connect(_on_special_toggled.bind(brush))
	_special_buttons.append(button)
	return button


func _load_map_table(select_path: String = "") -> void:
	_map_table = load(MAP_TABLE_PATH) as MapTable
	_map_paths.clear()
	_map_option.clear()
	_current_index = -1
	_source_path = ""

	if _map_table == null:
		_working_map = null
		_dirty = false
		_notice = "无法加载地图表"
		_update_map_info_controls()
		_update_goal_controls()
		_refresh_status()
		_refresh_pool_ui()
		queue_redraw()
		return

	var preferred_index := -1
	for map in _map_table.maps:
		if map == null or map.resource_path.is_empty():
			continue
		var path := map.resource_path
		_map_paths.append(path)
		_map_option.add_item(_map_display_name(map))
		if path == select_path:
			preferred_index = _map_paths.size() - 1

	_update_tags_tooltip()
	if _map_paths.is_empty():
		_working_map = null
		_dirty = false
		_notice = "地图表中没有可编辑的地图"
		_update_map_info_controls()
		_update_goal_controls()
		_refresh_status()
		_refresh_pool_ui()
		queue_redraw()
		return

	var target_index := preferred_index if preferred_index >= 0 else 0
	_map_option.select(target_index)
	_load_map(target_index)
	_refresh_pool_ui()


func _load_map(map_index: int) -> void:
	if map_index < 0 or map_index >= _map_paths.size():
		return

	var path := _map_paths[map_index]
	var fresh_map := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as MapPreset
	if fresh_map == null:
		_current_index = map_index
		_source_path = path
		_working_map = null
		_dirty = false
		_notice = "无法读取地图文件：" + path.get_file()
		_update_map_info_controls()
		_update_goal_controls()
		_refresh_status()
		queue_redraw()
		return

	_current_index = map_index
	_source_path = path
	_working_map = fresh_map
	var goal_adjusted := fresh_map.clamp_goal_settings()
	_notice = "球门参数已按场地高度修正" if goal_adjusted else ""
	if _map_option.selected != map_index:
		_map_option.select(map_index)
	_update_size_controls()
	_update_goal_controls()
	_update_map_info_controls()
	_dirty = goal_adjusted
	_refresh_status()
	queue_redraw()


func _map_display_name(map: MapPreset) -> String:
	if map == null:
		return "—"
	var map_name := map.display_name
	if map_name.is_empty():
		map_name = String(map.id)
	return map_name


func _update_map_info_controls() -> void:
	if _map_id_edit == null:
		return
	_map_info_syncing = true
	if _working_map == null:
		_map_id_edit.text = ""
		_map_name_edit.text = ""
	else:
		_map_id_edit.text = String(_working_map.id)
		_map_name_edit.text = _working_map.display_name
	_map_info_syncing = false
	_update_map_tags_button()
	_update_tags_tooltip()


func _update_map_tags_button() -> void:
	if _map_tags_button == null:
		return
	var tag_count := _working_map.tags.size() if _working_map != null else 0
	_map_tags_button.text = "编辑标签（%d）" % tag_count


func _on_map_info_changed(_text: String) -> void:
	if _map_info_syncing:
		return
	_dirty = true
	_notice = ""
	_refresh_status()


func _update_tags_tooltip() -> void:
	if _map_tags_button == null:
		return
	var tooltip := "打开标签编辑：可添加多个标签，每个标签就是一个标签地图池；显式地图池在地图池编辑器中维护"
	if _working_map != null and not _working_map.tags.is_empty():
		var current := PackedStringArray()
		for tag in _working_map.tags:
			current.append(String(tag))
		tooltip += "；当前：%s" % "、".join(current)
	if _map_table != null:
		var existing := _map_table.get_all_tags()
		if not existing.is_empty():
			var names := PackedStringArray()
			for tag in existing:
				names.append(String(tag))
			tooltip += "；已有：%s" % "、".join(names)
	_map_tags_button.tooltip_text = tooltip


## 把 ID、名称输入写回当前地图；由保存按钮统一调用，标签由标签编辑窗口单独应用。
func _apply_map_info_from_fields() -> bool:
	if _working_map == null:
		return false

	var new_id := StringName(_map_id_edit.text.strip_edges())
	if new_id.is_empty():
		_notice = "地图 ID 不能为空"
		_refresh_status()
		return false
	if _is_map_id_used(new_id, _working_map):
		_notice = "地图 ID 已存在：%s" % String(new_id)
		_refresh_status()
		return false

	var new_name := _map_name_edit.text.strip_edges()
	var changed := false
	if _working_map.id != new_id:
		_working_map.id = new_id
		changed = true
	if _working_map.display_name != new_name:
		_working_map.display_name = new_name
		changed = true

	if changed:
		_dirty = true
		_update_map_option_text()
	return true


func _update_map_option_text() -> void:
	if _map_option == null or _working_map == null:
		return
	if _current_index < 0 or _current_index >= _map_option.item_count:
		return
	_map_option.set_item_text(_current_index, _map_display_name(_working_map))


func _is_map_id_used(map_id: StringName, current_map: MapPreset) -> bool:
	if _map_table == null:
		return false
	for map in _map_table.maps:
		if map == null or map == current_map:
			continue
		if map.id == map_id:
			return true
	return false


func _parse_tags(text: String) -> Array[StringName]:
	var result: Array[StringName] = []
	var normalized := text.replace("，", ",").replace("；", ",").replace(";", ",")
	for part in normalized.split(",", false):
		var tag_text := part.strip_edges()
		if tag_text.is_empty():
			continue
		var tag := StringName(tag_text)
		if not result.has(tag):
			result.append(tag)
	return result


func _tags_equal(left: Array[StringName], right: Array[StringName]) -> bool:
	if left.size() != right.size():
		return false
	for index in range(left.size()):
		if left[index] != right[index]:
			return false
	return true


func _on_tags_button_pressed() -> void:
	if _working_map == null or _tag_dialog == null:
		return
	_tag_list.clear()
	for tag in _working_map.tags:
		_tag_list.add_item(String(tag))
	_tag_input.text = ""
	_tag_dialog.popup_centered()
	_tag_input.call_deferred("grab_focus")


func _on_tag_input_submitted(_text: String) -> void:
	_on_tag_add_pressed()


func _on_tag_add_pressed() -> void:
	if _tag_list == null:
		return
	for tag in _parse_tags(_tag_input.text):
		if not _tag_list_has_text(String(tag)):
			_tag_list.add_item(String(tag))
	_tag_input.text = ""


func _on_tag_remove_pressed() -> void:
	if _tag_list == null:
		return
	var selected := _tag_list.get_selected_items()
	for index in range(selected.size() - 1, -1, -1):
		_tag_list.remove_item(selected[index])


func _tag_list_has_text(text: String) -> bool:
	for index in range(_tag_list.item_count):
		if _tag_list.get_item_text(index) == text:
			return true
	return false


func _on_tag_dialog_confirmed() -> void:
	if _working_map == null:
		return

	if _tag_input != null and not _tag_input.text.strip_edges().is_empty():
		for tag in _parse_tags(_tag_input.text):
			if not _tag_list_has_text(String(tag)):
				_tag_list.add_item(String(tag))

	var new_tags: Array[StringName] = []
	for index in range(_tag_list.item_count):
		var tag_text := _tag_list.get_item_text(index).strip_edges()
		if tag_text.is_empty():
			continue
		var tag := StringName(tag_text)
		if not new_tags.has(tag):
			new_tags.append(tag)
	if _tags_equal(_working_map.tags, new_tags):
		return

	_working_map.tags = new_tags
	_dirty = true
	_notice = "地图标签已更新，保存后写入文件"
	_update_map_tags_button()
	_update_tags_tooltip()
	_refresh_status()


func _update_size_controls() -> void:
	if _working_map == null:
		return
	var height_max := MAX_FIELD_CELLS if MAX_FIELD_CELLS % 2 == 1 else MAX_FIELD_CELLS - 1
	height_max = maxi(height_max, _working_map.height_cells)
	_size_controls_syncing = true
	_width_spin.max_value = maxf(MAX_FIELD_CELLS, float(_working_map.width_cells))
	_height_spin.max_value = float(height_max)
	_width_spin.set_value_no_signal(float(_working_map.width_cells))
	_height_spin.set_value_no_signal(float(_working_map.height_cells))
	_size_controls_syncing = false


func _update_goal_controls() -> void:
	if _goal_length_spin == null:
		return
	_goal_controls_syncing = true
	if _working_map == null:
		_goal_length_spin.min_value = 1.0
		_goal_length_spin.max_value = 1.0
		_goal_length_spin.set_value_no_signal(1.0)
		_goal_offset_spin.min_value = 0.0
		_goal_offset_spin.max_value = 0.0
		_goal_offset_spin.set_value_no_signal(0.0)
		_goal_health_spin.set_value_no_signal(1.0)
	else:
		_goal_length_spin.min_value = 1.0
		_goal_length_spin.max_value = float(maxi(_working_map.height_cells, 1))
		_goal_length_spin.set_value_no_signal(float(_working_map.goal_length_cells))
		var bounds := _working_map.get_goal_offset_bounds()
		_goal_offset_spin.min_value = float(bounds.x)
		_goal_offset_spin.max_value = float(bounds.y)
		_goal_offset_spin.set_value_no_signal(float(_working_map.goal_offset_cells))
		_goal_health_spin.set_value_no_signal(float(_working_map.goal_health))
	_goal_controls_syncing = false


func _on_goal_length_changed(value: float) -> void:
	if _goal_controls_syncing or _working_map == null:
		return
	_working_map.goal_length_cells = int(round(value))
	_apply_goal_setting_change("球门长度已更新")


func _on_goal_offset_changed(value: float) -> void:
	if _goal_controls_syncing or _working_map == null:
		return
	_working_map.goal_offset_cells = int(round(value))
	_apply_goal_setting_change("球门上下偏移已更新（两侧中心对称）")


func _on_goal_health_changed(value: float) -> void:
	if _goal_controls_syncing or _working_map == null:
		return
	_working_map.goal_health = int(round(value))
	_apply_goal_setting_change("球门血量已更新")


## 球门参数改动只修改当前地图资源；长度变化导致偏移越界时自动修正到允许范围。
func _apply_goal_setting_change(message: String) -> void:
	var adjusted := _working_map.clamp_goal_settings()
	_notice = message + ("；已按场地高度修正到合法范围" if adjusted else "")
	_dirty = true
	_update_goal_controls()
	_refresh_status()
	queue_redraw()


func _refresh_status() -> void:
	if _status_label == null:
		return
	if _working_map == null:
		_status_label.text = _notice
		return

	var map_name := _working_map.display_name
	if map_name.is_empty():
		map_name = String(_working_map.id)
	var state_text := "有未保存修改" if _dirty else "已保存"
	_status_label.text = "%s · %d×%d · %s" % [
		map_name,
		_working_map.width_cells,
		_working_map.height_cells,
		state_text
	]
	if not _notice.is_empty():
		_status_label.text += " · " + _notice


func _grid_rect() -> Rect2:
	var map := _displayed_map()
	if map == null:
		return Rect2()

	var horizontal_margin := GRID_MARGIN + GOAL_RING_WIDTH
	var right_inset := POOL_PANEL_WIDTH + GRID_MARGIN if _tool_mode == ToolMode.POOL else 0.0
	var area := Rect2(
		horizontal_margin,
		TOP_BAR_HEIGHT + GRID_MARGIN,
		maxf(size.x - horizontal_margin * 2.0 - right_inset, 1.0),
		maxf(size.y - TOP_BAR_HEIGHT - GRID_MARGIN * 2.0, 1.0)
	)
	var grid_size := Vector2(map.width_cells, map.height_cells) * CELL_SIZE
	var scale_factor := minf(
		1.0,
		minf(
			area.size.x / maxf(grid_size.x, 1.0),
			area.size.y / maxf(grid_size.y, 1.0)
		)
	)
	grid_size *= scale_factor
	return Rect2(area.position + (area.size - grid_size) * 0.5, grid_size)


func _cell_pixel_size() -> Vector2:
	var map := _displayed_map()
	if map == null:
		return Vector2.ZERO
	var grid := _grid_rect()
	return Vector2(
		grid.size.x / float(maxi(map.width_cells, 1)),
		grid.size.y / float(maxi(map.height_cells, 1))
	)


func _cell_rect(cell: Vector2i, grid: Rect2, cell_size: Vector2) -> Rect2:
	return Rect2(grid.position + Vector2(cell) * cell_size, cell_size)


func _cell_center(cell: Vector2i, grid: Rect2, cell_size: Vector2) -> Vector2:
	return grid.position + (Vector2(cell) + Vector2(0.5, 0.5)) * cell_size


## 角色重生点槽位编号：每方独立编号，门将为 1（我方 1 为玩家），前锋按排序从 2 开始。
func _character_spawn_slot_numbers() -> Dictionary:
	var labels := {}
	var map := _displayed_map()
	if map == null:
		return labels

	for cell in map.goalkeeper_spawn_cells:
		labels[cell] = 1

	var own_forwards: Array[Vector2i] = []
	var enemy_forwards: Array[Vector2i] = []
	for cell in map.forward_spawn_cells:
		if _is_left_half_cell(cell, map.width_cells):
			own_forwards.append(cell)
		else:
			enemy_forwards.append(cell)

	own_forwards.sort_custom(_compare_own_spawn_cells)
	enemy_forwards.sort_custom(_compare_enemy_spawn_cells)
	for index in range(own_forwards.size()):
		labels[own_forwards[index]] = index + 2
	for index in range(enemy_forwards.size()):
		labels[enemy_forwards[index]] = index + 2
	return labels


## 格子是否位于地图左半场；奇数宽度的中列为我方，与运行时按半场分配一致。
func _is_left_half_cell(cell: Vector2i, width_cells: int) -> bool:
	return cell.x * 2 <= width_cells - 1


func _compare_own_spawn_cells(left: Vector2i, right: Vector2i) -> bool:
	if left.x != right.x:
		return left.x < right.x
	return left.y < right.y


func _compare_enemy_spawn_cells(left: Vector2i, right: Vector2i) -> bool:
	if left.x != right.x:
		return left.x > right.x
	return left.y < right.y


func _cell_from_position(local_position: Vector2) -> Vector2i:
	var map := _displayed_map()
	if map == null:
		return Vector2i(-1, -1)
	var grid := _grid_rect()
	if not grid.has_point(local_position):
		return Vector2i(-1, -1)

	var cell_size := _cell_pixel_size()
	if cell_size.x <= 0.0 or cell_size.y <= 0.0:
		return Vector2i(-1, -1)

	var local_offset := local_position - grid.position
	var cell_x := int(floor(local_offset.x / cell_size.x))
	var cell_y := int(floor(local_offset.y / cell_size.y))
	if cell_x < 0 or cell_y < 0 or cell_x >= map.width_cells or cell_y >= map.height_cells:
		return Vector2i(-1, -1)
	return Vector2i(cell_x, cell_y)


func _paint_at(local_position: Vector2, brush: int) -> void:
	var cell := _cell_from_position(local_position)
	if cell.x < 0:
		return

	var changed := _set_cell(cell, brush)
	if _mirror_enabled:
		var grid_size := Vector2i(_working_map.width_cells, _working_map.height_cells)
		var mirrored_cell := MapPreset.mirror_cell(cell, grid_size)
		if mirrored_cell != cell:
			changed = _set_cell(mirrored_cell, _mirror_brush(brush)) or changed

	if changed:
		_notice = ""
		_dirty = true
		_refresh_status()
		queue_redraw()


## 中心对称镜像时，斜面与圆角墙的朝向随之翻转；其他笔刷保持不变。
func _mirror_brush(brush: int) -> int:
	if (
		brush == Brush.ERASE
		or brush == Brush.BALL_SPAWN
		or brush == Brush.GOALKEEPER_SPAWN
		or brush == Brush.FORWARD_SPAWN
	):
		return brush
	if _shape == BrushShape.SLOPE or _shape == BrushShape.ROUND_WALL:
		var mirror_orientation := MapPreset.mirror_slope_orientation(_slope_orientation)
		return _brush_for(_material, _shape, mirror_orientation)
	return brush


func _set_cell(cell: Vector2i, brush: int) -> bool:
	if _working_map == null:
		return false
	if brush == Brush.ERASE:
		return _remove_cell_from_all_layers(cell)
	if brush < Brush.WALL or brush > Brush.FORWARD_SPAWN:
		return false

	var target_cells := _cells_for_brush(brush)
	if target_cells.has(cell):
		return false
	_remove_cell_from_all_layers(cell)
	if brush == Brush.GOALKEEPER_SPAWN:
		_remove_keeper_cells_on_side(cell)
	target_cells.append(cell)
	return true


## 门将每方只保留一个：在同半场放置新门将点时移除原有门将点。
func _remove_keeper_cells_on_side(cell: Vector2i) -> void:
	var is_own := _is_left_half_cell(cell, _working_map.width_cells)
	var keeper_cells := _working_map.goalkeeper_spawn_cells
	for index in range(keeper_cells.size() - 1, -1, -1):
		var other := keeper_cells[index]
		if _is_left_half_cell(other, _working_map.width_cells) == is_own:
			keeper_cells.remove_at(index)


func _cells_for_brush(brush: int) -> Array[Vector2i]:
	if brush >= Brush.SLOPE_TOP_LEFT and brush <= Brush.SLOPE_BOTTOM_RIGHT:
		return _working_map.get_slope_cells(brush - Brush.SLOPE_TOP_LEFT)
	if brush >= Brush.ROUND_WALL_TOP_LEFT and brush <= Brush.ROUND_WALL_BOTTOM_RIGHT:
		return _working_map.get_round_wall_cells(brush - Brush.ROUND_WALL_TOP_LEFT)
	if brush >= Brush.BOUNCE_SLOPE_TOP_LEFT and brush <= Brush.BOUNCE_SLOPE_BOTTOM_RIGHT:
		return _working_map.get_bounce_slope_cells(brush - Brush.BOUNCE_SLOPE_TOP_LEFT)
	if brush >= Brush.BOUNCE_ROUND_WALL_TOP_LEFT and brush <= Brush.BOUNCE_ROUND_WALL_BOTTOM_RIGHT:
		return _working_map.get_bounce_round_wall_cells(brush - Brush.BOUNCE_ROUND_WALL_TOP_LEFT)
	if brush >= Brush.BARRIER_SLOPE_TOP_LEFT and brush <= Brush.BARRIER_SLOPE_BOTTOM_RIGHT:
		return _working_map.get_barrier_slope_cells(brush - Brush.BARRIER_SLOPE_TOP_LEFT)
	if brush >= Brush.BARRIER_ROUND_WALL_TOP_LEFT and brush <= Brush.BARRIER_ROUND_WALL_BOTTOM_RIGHT:
		return _working_map.get_barrier_round_wall_cells(brush - Brush.BARRIER_ROUND_WALL_TOP_LEFT)

	match brush:
		Brush.WALL:
			return _working_map.wall_cells
		Brush.BARRIER:
			return _working_map.barrier_cells
		Brush.BOUNCE_WALL:
			return _working_map.bounce_wall_cells
		Brush.CYLINDER:
			return _working_map.cylinder_cells
		Brush.BOUNCE_CYLINDER:
			return _working_map.bounce_cylinder_cells
		Brush.BARRIER_CYLINDER:
			return _working_map.barrier_cylinder_cells
		Brush.BALL_SPAWN:
			return _working_map.ball_spawn_cells
		Brush.GOALKEEPER_SPAWN:
			return _working_map.goalkeeper_spawn_cells
		Brush.FORWARD_SPAWN:
			return _working_map.forward_spawn_cells
	var empty: Array[Vector2i] = []
	return empty


func _remove_cell_from_all_layers(cell: Vector2i) -> bool:
	var changed := false
	for cells in _all_cell_arrays():
		if cells.has(cell):
			cells.erase(cell)
			changed = true
	return changed


## 编辑器中所有可被“擦除”清理的格子数组。
func _all_cell_arrays() -> Array:
	return [
		_working_map.wall_cells,
		_working_map.barrier_cells,
		_working_map.bounce_wall_cells,
		_working_map.cylinder_cells,
		_working_map.bounce_cylinder_cells,
		_working_map.barrier_cylinder_cells,
		_working_map.ball_spawn_cells,
		_working_map.goalkeeper_spawn_cells,
		_working_map.forward_spawn_cells,
		_working_map.get_slope_cells(MapPreset.SlopeOrientation.TOP_LEFT),
		_working_map.get_slope_cells(MapPreset.SlopeOrientation.TOP_RIGHT),
		_working_map.get_slope_cells(MapPreset.SlopeOrientation.BOTTOM_LEFT),
		_working_map.get_slope_cells(MapPreset.SlopeOrientation.BOTTOM_RIGHT),
		_working_map.get_bounce_slope_cells(MapPreset.SlopeOrientation.TOP_LEFT),
		_working_map.get_bounce_slope_cells(MapPreset.SlopeOrientation.TOP_RIGHT),
		_working_map.get_bounce_slope_cells(MapPreset.SlopeOrientation.BOTTOM_LEFT),
		_working_map.get_bounce_slope_cells(MapPreset.SlopeOrientation.BOTTOM_RIGHT),
		_working_map.get_barrier_slope_cells(MapPreset.SlopeOrientation.TOP_LEFT),
		_working_map.get_barrier_slope_cells(MapPreset.SlopeOrientation.TOP_RIGHT),
		_working_map.get_barrier_slope_cells(MapPreset.SlopeOrientation.BOTTOM_LEFT),
		_working_map.get_barrier_slope_cells(MapPreset.SlopeOrientation.BOTTOM_RIGHT),
		_working_map.get_round_wall_cells(MapPreset.SlopeOrientation.TOP_LEFT),
		_working_map.get_round_wall_cells(MapPreset.SlopeOrientation.TOP_RIGHT),
		_working_map.get_round_wall_cells(MapPreset.SlopeOrientation.BOTTOM_LEFT),
		_working_map.get_round_wall_cells(MapPreset.SlopeOrientation.BOTTOM_RIGHT),
		_working_map.get_bounce_round_wall_cells(MapPreset.SlopeOrientation.TOP_LEFT),
		_working_map.get_bounce_round_wall_cells(MapPreset.SlopeOrientation.TOP_RIGHT),
		_working_map.get_bounce_round_wall_cells(MapPreset.SlopeOrientation.BOTTOM_LEFT),
		_working_map.get_bounce_round_wall_cells(MapPreset.SlopeOrientation.BOTTOM_RIGHT),
		_working_map.get_barrier_round_wall_cells(MapPreset.SlopeOrientation.TOP_LEFT),
		_working_map.get_barrier_round_wall_cells(MapPreset.SlopeOrientation.TOP_RIGHT),
		_working_map.get_barrier_round_wall_cells(MapPreset.SlopeOrientation.BOTTOM_LEFT),
		_working_map.get_barrier_round_wall_cells(MapPreset.SlopeOrientation.BOTTOM_RIGHT),
	]


## 只由单格数组组成的形状与重生点层；用于镜像重建。
func _single_cell_arrays() -> Array:
	return [
		_working_map.wall_cells,
		_working_map.barrier_cells,
		_working_map.bounce_wall_cells,
		_working_map.cylinder_cells,
		_working_map.bounce_cylinder_cells,
		_working_map.barrier_cylinder_cells,
		_working_map.ball_spawn_cells,
		_working_map.goalkeeper_spawn_cells,
		_working_map.forward_spawn_cells,
	]


func _on_material_pressed(material: int) -> void:
	_material = material
	_special_brush = -1
	_clear_special_buttons()
	_update_active_brush()


func _on_shape_pressed(shape: int) -> void:
	_shape = shape
	_special_brush = -1
	_clear_special_buttons()
	_update_active_brush()


func _on_special_toggled(pressed: bool, brush: int) -> void:
	if pressed:
		_special_brush = brush
	elif _special_brush == brush:
		_special_brush = -1
	_update_active_brush()


func _clear_special_buttons() -> void:
	for button in _special_buttons:
		if button.button_pressed:
			button.button_pressed = false


## 由“类型 + 形状 + 朝向”与特殊工具得到当前实际笔刷。
func _update_active_brush() -> void:
	if _special_brush >= 0:
		_brush = _special_brush
	else:
		_brush = _brush_for(_material, _shape, _slope_orientation)
	_update_orientation_label()
	queue_redraw()


## 形状按类型映射到对应的笔刷；方块直接使用类型笔刷，圆柱与斜角使用各自枚举组。
func _brush_for(material: int, shape: int, orientation: int) -> int:
	match shape:
		BrushShape.BLOCK:
			return material
		BrushShape.CYLINDER:
			match material:
				Brush.BOUNCE_WALL:
					return Brush.BOUNCE_CYLINDER
				Brush.BARRIER:
					return Brush.BARRIER_CYLINDER
				_:
					return Brush.CYLINDER
		BrushShape.SLOPE:
			match material:
				Brush.BOUNCE_WALL:
					return Brush.BOUNCE_SLOPE_TOP_LEFT + orientation
				Brush.BARRIER:
					return Brush.BARRIER_SLOPE_TOP_LEFT + orientation
				_:
					return Brush.SLOPE_TOP_LEFT + orientation
		BrushShape.ROUND_WALL:
			match material:
				Brush.BOUNCE_WALL:
					return Brush.BOUNCE_ROUND_WALL_TOP_LEFT + orientation
				Brush.BARRIER:
					return Brush.BARRIER_ROUND_WALL_TOP_LEFT + orientation
				_:
					return Brush.ROUND_WALL_TOP_LEFT + orientation
	return material


func _update_orientation_label() -> void:
	if _orientation_label == null:
		return
	if _special_brush < 0 and (_shape == BrushShape.SLOPE or _shape == BrushShape.ROUND_WALL):
		_orientation_label.text = "方向：%s（滚轮切换）" % ORIENTATION_NAMES[_slope_orientation]
	else:
		_orientation_label.text = ""


func _cycle_slope_orientation(step: int) -> bool:
	if _special_brush >= 0 or (_shape != BrushShape.SLOPE and _shape != BrushShape.ROUND_WALL):
		return false
	_slope_orientation = posmod(_slope_orientation + step, MapPreset.SLOPE_ORIENTATIONS.size())
	_update_active_brush()
	return true


func _on_mirror_toggled(enabled: bool) -> void:
	_mirror_enabled = enabled
	queue_redraw()


func _on_map_selected(map_index: int) -> void:
	if map_index == _current_index or map_index < 0:
		return
	if _dirty:
		_pending_action = _load_map.bind(map_index)
		_pending_selection = _current_index
		_confirm_dialog.dialog_text = "当前地图有未保存修改。切换地图将丢弃这些修改，是否继续？"
		_confirm_dialog.popup_centered()
		return
	_load_map(map_index)


func _on_add_map_pressed() -> void:
	if _working_map != null and _dirty:
		_pending_action = Callable(self, "_create_new_map")
		_pending_selection = _current_index
		_confirm_dialog.dialog_text = "当前地图有未保存修改。新增地图将丢弃这些修改，是否继续？"
		_confirm_dialog.popup_centered()
		return
	_create_new_map()


## 新增一张空白地图，保存到 maps 目录并追加到地图表末尾后打开。
func _create_new_map() -> void:
	if _map_table == null:
		_load_map_table()
		if _map_table == null:
			return

	var suffix := 1
	while (
		_is_map_id_used(StringName("map_custom_%d" % suffix), null)
		or FileAccess.file_exists("%s/map_custom_%d.tres" % [MAPS_DIR, suffix])
	):
		suffix += 1

	var new_id := StringName("map_custom_%d" % suffix)
	var new_name := "新地图 %d" % suffix
	var path := "%s/%s.tres" % [MAPS_DIR, String(new_id)]
	var new_map := MapPreset.new()
	new_map.id = new_id
	new_map.display_name = new_name

	var err := ResourceSaver.save(new_map, path)
	if err != OK:
		_notice = "新增地图失败（错误 %d）" % err
		_refresh_status()
		return

	var saved_map := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as MapPreset
	if saved_map == null:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		_notice = "新增地图失败：无法读取新文件"
		_refresh_status()
		return

	_map_table.maps.append(saved_map)
	err = ResourceSaver.save(_map_table, MAP_TABLE_PATH)
	if err != OK:
		_map_table.maps.erase(saved_map)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		_notice = "新增地图失败：无法写入地图表（错误 %d）" % err
		_refresh_status()
		return

	_load_map_table(path)
	_notice = "已新增地图：%s" % new_name
	_refresh_status()


func _on_delete_map_pressed() -> void:
	if _working_map == null:
		return
	if _map_table == null or _map_table.maps.size() <= 1:
		_notice = "至少保留一张地图"
		_refresh_status()
		return
	_delete_map_dialog.dialog_text = (
		"确定删除地图“%s”？\n该地图文件会从磁盘移除，且无法撤销；未保存修改也会丢失。"
		% _map_display_name(_working_map)
	)
	_delete_map_dialog.popup_centered()


func _on_delete_map_confirmed() -> void:
	if _working_map == null or _map_table == null:
		return

	var map_name := _map_display_name(_working_map)
	var deleted_map_id := _working_map.id
	var path := _working_map.resource_path
	var index := _map_table.maps.find(_working_map)
	if index < 0:
		_notice = "删除失败：地图不在当前地图表中"
		_refresh_status()
		return

	var fallback_path := ""
	if _map_table.maps.size() > 1:
		var fallback_index := index if index < _map_table.maps.size() - 1 else index - 1
		var fallback_map: MapPreset = _map_table.maps[fallback_index]
		if fallback_map != null:
			fallback_path = fallback_map.resource_path

	_map_table.maps.remove_at(index)
	var err := ResourceSaver.save(_map_table, MAP_TABLE_PATH)
	if err != OK:
		_map_table.maps.insert(index, _working_map)
		_notice = "删除失败：无法写入地图表（错误 %d）" % err
		_refresh_status()
		return

	var delete_notice := "已删除地图：%s" % map_name
	if not path.is_empty():
		err = DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		if err != OK:
			delete_notice += "（文件删除失败，错误 %d）" % err
	var pool_notice := _remove_map_pool_references(deleted_map_id)
	if not pool_notice.is_empty():
		delete_notice += "；" + pool_notice

	_load_map_table(fallback_path)
	_notice = delete_notice
	_refresh_status()


func _on_size_spin_changed(_value: float) -> void:
	if _size_controls_syncing or _working_map == null:
		return
	var new_width := int(round(_width_spin.value))
	var new_height := int(round(_height_spin.value))
	new_width = maxi(new_width, MIN_FIELD_CELLS)
	new_height = maxi(new_height, MapPreset.GOAL_OPENING_CELLS)
	if new_height % 2 == 0:
		var height_max := int(round(_height_spin.max_value))
		new_height = new_height - 1 if new_height >= height_max else new_height + 1
	_size_controls_syncing = true
	_width_spin.set_value_no_signal(float(new_width))
	_height_spin.set_value_no_signal(float(new_height))
	_size_controls_syncing = false
	if new_width == _working_map.width_cells and new_height == _working_map.height_cells:
		return
	_apply_size_change(new_width, new_height)


## 尺寸立即作用到当前编辑地图：上/左半场贴边不动，下/右半场贴边跟随，中心行列居中移动；
## 角落与边缘格优先保留，越界或重叠的格子丢弃；镜像开启时再按左半边重建。
func _apply_size_change(new_width: int, new_height: int) -> void:
	if _working_map == null:
		return
	var old_size := Vector2i(_working_map.width_cells, _working_map.height_cells)
	var new_size := Vector2i(new_width, new_height)
	_working_map.width_cells = new_width
	_working_map.height_cells = new_height
	var goal_adjusted := _working_map.clamp_goal_settings()
	var removed := _remap_all_cells(old_size, new_size)
	if _mirror_enabled:
		_rebuild_mirror_from_left_half(new_size)
	_dirty = true
	_notice = "尺寸已调整"
	if removed > 0:
		_notice += "，移除了 %d 个越界或重叠格" % removed
	if _mirror_enabled:
		_notice += "，镜像已按左半边重建"
	if goal_adjusted:
		_notice += "，球门参数已按新高度修正"
	_update_size_controls()
	_update_goal_controls()
	_refresh_status()
	queue_redraw()


func _remap_all_cells(old_size: Vector2i, new_size: Vector2i) -> int:
	var arrays := _all_cell_arrays()
	var entries: Array[Dictionary] = []
	var total := 0
	var order := 0
	for array_index in range(arrays.size()):
		var cells: Array = arrays[array_index]
		for cell in cells:
			total += 1
			var mapped := Vector2i(
				_remap_axis(cell.x, old_size.x, new_size.x),
				_remap_axis(cell.y, old_size.y, new_size.y)
			)
			if (
				mapped.x < 0
				or mapped.y < 0
				or mapped.x >= new_size.x
				or mapped.y >= new_size.y
			):
				order += 1
				continue
			entries.append({
				"mapped": mapped,
				"priority": _cell_edge_priority(cell, old_size),
				"order": order,
				"array": array_index,
			})
			order += 1
	entries.sort_custom(_compare_remap_entries)

	var occupied := {}
	var new_arrays: Array = []
	for _index in range(arrays.size()):
		var new_cells: Array[Vector2i] = []
		new_arrays.append(new_cells)
	for entry in entries:
		var mapped: Vector2i = entry["mapped"]
		if occupied.has(mapped):
			continue
		occupied[mapped] = true
		var target: Array = new_arrays[int(entry["array"])]
		target.append(mapped)
	for array_index in range(arrays.size()):
		var cells: Array = arrays[array_index]
		var new_cells: Array = new_arrays[array_index]
		cells.clear()
		cells.assign(new_cells)
	return total - occupied.size()


## 单轴重映射：严格位于前半轴的格不动，后半轴的格随末端移动，正中格随中心移动。
func _remap_axis(position: int, old_size: int, new_size: int) -> int:
	if old_size <= 1 or new_size == old_size:
		return position
	var doubled := position * 2
	var delta := new_size - old_size
	if doubled < old_size - 1:
		return position
	if doubled > old_size - 1:
		return position + delta
	return position + int(floor(float(delta) * 0.5))


## 越靠角落优先级越高，尺寸缩小造成重叠时优先保留角落与边缘格。
func _cell_edge_priority(cell: Vector2i, grid_size: Vector2i) -> int:
	var priority := 0
	if cell.x == 0 or cell.x == grid_size.x - 1:
		priority += 2
	if cell.y == 0 or cell.y == grid_size.y - 1:
		priority += 2
	return priority


func _compare_remap_entries(left: Dictionary, right: Dictionary) -> bool:
	var left_priority := int(left["priority"])
	var right_priority := int(right["priority"])
	if left_priority != right_priority:
		return left_priority > right_priority
	return int(left["order"]) < int(right["order"])


## 尺寸变化且镜像开启时，以左半边为准重建右半边；中心列按自身镜像补齐。
func _rebuild_mirror_from_left_half(grid_size: Vector2i) -> void:
	for cells in _single_cell_arrays():
		_symmetrize_cells(cells, grid_size)
	_symmetrize_orientation_group(grid_size, Callable(_working_map, "get_slope_cells"))
	_symmetrize_orientation_group(grid_size, Callable(_working_map, "get_bounce_slope_cells"))
	_symmetrize_orientation_group(grid_size, Callable(_working_map, "get_barrier_slope_cells"))
	_symmetrize_orientation_group(grid_size, Callable(_working_map, "get_round_wall_cells"))
	_symmetrize_orientation_group(grid_size, Callable(_working_map, "get_bounce_round_wall_cells"))
	_symmetrize_orientation_group(grid_size, Callable(_working_map, "get_barrier_round_wall_cells"))


func _symmetrize_cells(cells: Array, grid_size: Vector2i) -> void:
	var kept: Array[Vector2i] = []
	for cell in cells:
		if _is_left_half_cell(cell, grid_size.x):
			kept.append(cell)
	cells.clear()
	for cell in kept:
		if not cells.has(cell):
			cells.append(cell)
	for cell in kept:
		var mirrored := MapPreset.mirror_cell(cell, grid_size)
		if mirrored != cell and not cells.has(mirrored):
			cells.append(mirrored)


func _symmetrize_orientation_group(grid_size: Vector2i, getter: Callable) -> void:
	var kept: Dictionary = {}
	for orientation in MapPreset.SLOPE_ORIENTATIONS:
		var kept_cells: Array[Vector2i] = []
		var cells: Array = getter.call(orientation)
		for cell in cells:
			if _is_left_half_cell(cell, grid_size.x):
				kept_cells.append(cell)
		kept[orientation] = kept_cells

	for orientation in MapPreset.SLOPE_ORIENTATIONS:
		var cells: Array = getter.call(orientation)
		cells.clear()
	for orientation in MapPreset.SLOPE_ORIENTATIONS:
		var target_cells: Array = getter.call(orientation)
		var kept_cells: Array[Vector2i] = kept[orientation]
		for cell in kept_cells:
			if not target_cells.has(cell):
				target_cells.append(cell)

	for orientation in MapPreset.SLOPE_ORIENTATIONS:
		var kept_cells: Array[Vector2i] = kept[orientation]
		for cell in kept_cells:
			var mirrored := MapPreset.mirror_cell(cell, grid_size)
			if mirrored == cell or _has_corner_cell(getter, mirrored):
				continue
			var mirror_orientation := MapPreset.mirror_slope_orientation(orientation)
			var target_cells: Array = getter.call(mirror_orientation)
			if not target_cells.has(mirrored):
				target_cells.append(mirrored)


func _has_corner_cell(getter: Callable, cell: Vector2i) -> bool:
	for orientation in MapPreset.SLOPE_ORIENTATIONS:
		var cells: Array = getter.call(orientation)
		if cells.has(cell):
			return true
	return false


func _on_save_pressed() -> void:
	if _working_map == null:
		return
	var previous_id := _working_map.id
	if not _apply_map_info_from_fields():
		return

	var ignored_spawns := _trim_character_spawn_cells()
	_sort_cells()
	var err := ResourceSaver.save(_working_map, _source_path)
	if err != OK:
		_notice = "保存失败（错误 %d）" % err
		_refresh_status()
		return

	_dirty = false
	_notice = "已写入文件"
	if ignored_spawns > 0:
		_notice += "（忽略 %d 个多余重生点）" % ignored_spawns
	if previous_id != _working_map.id:
		var pool_notice := _migrate_map_pool_references(previous_id, _working_map.id)
		if not pool_notice.is_empty():
			_notice += "；" + pool_notice
	_refresh_status()
	queue_redraw()


## 地图 id 改名后同步迁移地图池表中的成员引用并写回；返回附加提示，无需迁移时返回空字符串。
func _migrate_map_pool_references(old_id: StringName, new_id: StringName) -> String:
	if old_id == new_id:
		return ""
	if _pool_table == null:
		_pool_table = _load_map_pool_table()
	if _pool_table == null:
		return "地图池表读取失败，未迁移池成员引用"
	var changed := _pool_table.rename_map_id(old_id, new_id)
	if changed <= 0:
		return ""
	var err := ResourceSaver.save(_pool_table, MAP_POOL_TABLE_PATH)
	if err != OK:
		return "地图池表写入失败（错误 %d），请在地图池分配中校验" % err
	_pool_dirty = false
	_refresh_pool_ui()
	return "已迁移 %d 处地图池成员引用" % changed


## 地图删除后从地图池表中移除它的成员条目并写回；返回附加提示，无需处理时返回空字符串。
func _remove_map_pool_references(map_id: StringName) -> String:
	if map_id == &"":
		return ""
	if _pool_table == null:
		_pool_table = _load_map_pool_table()
	if _pool_table == null:
		return ""
	var removed := _pool_table.remove_map_id(map_id)
	if removed <= 0:
		return ""
	var err := ResourceSaver.save(_pool_table, MAP_POOL_TABLE_PATH)
	if err != OK:
		return "地图池表写入失败（错误 %d），请在地图池分配中校验" % err
	_pool_dirty = false
	if _preview_map != null and _preview_map.id == map_id:
		_preview_map = null
	_refresh_pool_ui()
	return "已从地图池移除 %d 处成员引用" % removed


func _load_map_pool_table() -> MapPoolTable:
	if not FileAccess.file_exists(MAP_POOL_TABLE_PATH):
		return null
	return load(MAP_POOL_TABLE_PATH) as MapPoolTable


## 保存时裁剪角色重生点：门将每方只保留排序后第 1 个，前锋每方只保留前 2 个；返回被丢弃的数量。
func _trim_character_spawn_cells() -> int:
	if _working_map == null:
		return 0
	var removed := _trim_spawn_cells(_working_map.goalkeeper_spawn_cells, 1)
	removed += _trim_spawn_cells(_working_map.forward_spawn_cells, 2)
	return removed


func _trim_spawn_cells(cells: Array[Vector2i], max_per_side: int) -> int:
	if _working_map == null:
		return 0
	var own_cells: Array[Vector2i] = []
	var enemy_cells: Array[Vector2i] = []
	for cell in cells:
		if _is_left_half_cell(cell, _working_map.width_cells):
			own_cells.append(cell)
		else:
			enemy_cells.append(cell)
	own_cells.sort_custom(_compare_own_spawn_cells)
	enemy_cells.sort_custom(_compare_enemy_spawn_cells)

	var kept: Array[Vector2i] = []
	for index in range(mini(own_cells.size(), max_per_side)):
		kept.append(own_cells[index])
	for index in range(mini(enemy_cells.size(), max_per_side)):
		kept.append(enemy_cells[index])

	var removed := cells.size() - kept.size()
	cells.clear()
	cells.assign(kept)
	return removed


func _sort_cells() -> void:
	if _working_map == null:
		return
	for cells in _all_cell_arrays():
		cells.sort_custom(_compare_cells)


func _compare_cells(left: Vector2i, right: Vector2i) -> bool:
	if left.y != right.y:
		return left.y < right.y
	return left.x < right.x


func _on_reload_pressed() -> void:
	if _working_map == null:
		return
	if _dirty:
		_pending_action = _load_map.bind(_current_index)
		_pending_selection = -1
		_confirm_dialog.dialog_text = "当前地图有未保存修改。重新读取文件将丢弃这些修改，是否继续？"
		_confirm_dialog.popup_centered()
		return
	_load_map(_current_index)


func _on_discard_confirmed() -> void:
	var action := _pending_action
	_pending_action = Callable()
	_pending_selection = -1
	if action.is_valid():
		action.call()


func _on_discard_canceled() -> void:
	_pending_action = Callable()
	if _pending_selection >= 0:
		_map_option.select(_pending_selection)
	_pending_selection = -1
