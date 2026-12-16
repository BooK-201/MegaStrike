extends Control

## 作者用地图编辑工具：在项目内直接绘制地图预设的内部墙/屏障/四向斜面墙并写回 .tres。
## 只用于开发编辑，不参与比赛运行；运行时仍读取原 MapPreset 数据。

const MAP_TABLE_PATH := "res://scenes/match/map_table.tres"
const CELL_SIZE := 32.0
const GRID_MARGIN := 24.0
const TOP_BAR_HEIGHT := 132.0
const MIN_FIELD_CELLS := 5
const MAX_FIELD_CELLS := 40

const BACKGROUND_COLOR := Color(0.16, 0.18, 0.22, 1.0)
const FIELD_COLOR := Color(0.93, 0.95, 0.98, 1.0)
const GRID_LINE_COLOR := Color(0.66, 0.70, 0.76, 0.85)
const GRID_BORDER_COLOR := Color(0.20, 0.23, 0.28, 1.0)
const GOAL_MARKER_COLOR := Color(0.25, 0.70, 0.45, 0.95)
const WALL_COLOR := Color(0, 0, 0, 1)
const BARRIER_FILL_COLOR := Color(0.5, 0.55, 0.62, 0.45)
const BARRIER_OUTLINE_COLOR := Color(0.78, 0.84, 0.92, 0.9)

enum Brush {
	WALL,
	BARRIER,
	ERASE,
	SLOPE_TOP_LEFT,
	SLOPE_TOP_RIGHT,
	SLOPE_BOTTOM_LEFT,
	SLOPE_BOTTOM_RIGHT,
}

var _map_paths: Array[String] = []
var _current_index := -1
var _source_path := ""
var _working_map: MapPreset
var _brush := Brush.WALL
var _dirty := false
var _notice := ""
var _pending_action := Callable()
var _pending_selection := -1

var _map_option: OptionButton
var _width_spin: SpinBox
var _height_spin: SpinBox
var _status_label: Label
var _confirm_dialog: ConfirmationDialog


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_toolbar()
	_build_confirm_dialog()
	resized.connect(queue_redraw)
	_load_map_table()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACKGROUND_COLOR)

	if _working_map != null:
		var grid := _grid_rect()
		if grid.size.x > 0.0 and grid.size.y > 0.0:
			var cell_size := _cell_pixel_size()
			draw_rect(grid, FIELD_COLOR)

			for cell in _working_map.wall_cells:
				draw_rect(_cell_rect(cell, grid, cell_size), WALL_COLOR)

			for orientation in MapPreset.SLOPE_ORIENTATIONS:
				for cell in _working_map.get_slope_cells(orientation):
					var slope_rect := _cell_rect(cell, grid, cell_size)
					var slope_points := MapPreset.slope_triangle_points(slope_rect, orientation)
					draw_colored_polygon(slope_points, WALL_COLOR)

			for cell in _working_map.barrier_cells:
				var barrier_rect := _cell_rect(cell, grid, cell_size)
				draw_rect(barrier_rect, BARRIER_FILL_COLOR)
				draw_rect(barrier_rect, BARRIER_OUTLINE_COLOR, false, 1.0)

			for x in range(_working_map.width_cells + 1):
				var line_x := grid.position.x + float(x) * cell_size.x
				draw_line(
					Vector2(line_x, grid.position.y),
					Vector2(line_x, grid.position.y + grid.size.y),
					GRID_LINE_COLOR,
					1.0
				)
			for y in range(_working_map.height_cells + 1):
				var line_y := grid.position.y + float(y) * cell_size.y
				draw_line(
					Vector2(grid.position.x, line_y),
					Vector2(grid.position.x + grid.size.x, line_y),
					GRID_LINE_COLOR,
					1.0
				)

			draw_rect(grid, GRID_BORDER_COLOR, false, 2.0)

			var opening_start := maxi((_working_map.height_cells - MapPreset.GOAL_OPENING_CELLS) / 2, 0)
			var marker_height := float(MapPreset.GOAL_OPENING_CELLS) * cell_size.y
			var marker_top := grid.position.y + float(opening_start) * cell_size.y
			draw_line(
				Vector2(grid.position.x, marker_top),
				Vector2(grid.position.x, marker_top + marker_height),
				GOAL_MARKER_COLOR,
				5.0
			)
			draw_line(
				Vector2(grid.position.x + grid.size.x, marker_top),
				Vector2(grid.position.x + grid.size.x, marker_top + marker_height),
				GOAL_MARKER_COLOR,
				5.0
			)

	draw_string(
		ThemeDB.fallback_font,
		Vector2(GRID_MARGIN, size.y - 8.0),
		"左键绘制 · 右键擦除 · 斜面是三角墙（AI 按整格阻挡）",
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		14,
		Color(0.80, 0.84, 0.90, 0.85)
	)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_button := event as InputEventMouseButton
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
	row_one.add_child(_width_spin)

	row_one.add_child(_make_label("高度"))
	_height_spin = _make_spin_box()
	row_one.add_child(_height_spin)

	var apply_size_button := Button.new()
	apply_size_button.text = "应用尺寸"
	apply_size_button.pressed.connect(_on_apply_size_pressed)
	row_one.add_child(apply_size_button)

	var row_two := HBoxContainer.new()
	row_two.add_theme_constant_override("separation", 8)
	rows.add_child(row_two)

	row_two.add_child(_make_label("笔刷"))
	var brush_group := ButtonGroup.new()
	row_two.add_child(_make_brush_button("墙", Brush.WALL, brush_group, "墙：同时阻挡球员与球"))
	row_two.add_child(_make_brush_button("屏障", Brush.BARRIER, brush_group, "屏障：只阻挡球，不阻挡球员"))
	row_two.add_child(_make_brush_button("擦除", Brush.ERASE, brush_group, "擦除该格的所有墙、屏障与斜面"))

	var save_button := Button.new()
	save_button.text = "保存"
	save_button.pressed.connect(_on_save_pressed)
	row_two.add_child(save_button)

	var reload_button := Button.new()
	reload_button.text = "重载"
	reload_button.pressed.connect(_on_reload_pressed)
	row_two.add_child(reload_button)

	_status_label = Label.new()
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status_label.clip_text = true
	row_two.add_child(_status_label)

	var row_three := HBoxContainer.new()
	row_three.add_theme_constant_override("separation", 8)
	rows.add_child(row_three)

	row_three.add_child(_make_label("斜面"))
	row_three.add_child(_make_brush_button("左上", Brush.SLOPE_TOP_LEFT, brush_group, "墙占据格子左上三角，斜边朝右下"))
	row_three.add_child(_make_brush_button("右上", Brush.SLOPE_TOP_RIGHT, brush_group, "墙占据格子右上三角，斜边朝左下"))
	row_three.add_child(_make_brush_button("左下", Brush.SLOPE_BOTTOM_LEFT, brush_group, "墙占据格子左下三角，斜边朝右上"))
	row_three.add_child(_make_brush_button("右下", Brush.SLOPE_BOTTOM_RIGHT, brush_group, "墙占据格子右下三角，斜边朝左上"))


func _build_confirm_dialog() -> void:
	_confirm_dialog = ConfirmationDialog.new()
	_confirm_dialog.title = "丢弃未保存修改"
	_confirm_dialog.ok_button_text = "丢弃修改"
	_confirm_dialog.cancel_button_text = "取消"
	_confirm_dialog.exclusive = true
	_confirm_dialog.confirmed.connect(_on_discard_confirmed)
	_confirm_dialog.canceled.connect(_on_discard_canceled)
	add_child(_confirm_dialog)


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


func _make_brush_button(text: String, brush: int, group: ButtonGroup, tooltip: String = "") -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tooltip
	button.toggle_mode = true
	button.button_group = group
	button.button_pressed = brush == Brush.WALL
	button.pressed.connect(_on_brush_pressed.bind(brush))
	return button


func _load_map_table() -> void:
	var table := load(MAP_TABLE_PATH) as MapTable
	if table == null:
		_notice = "无法加载地图表"
		_refresh_status()
		return

	for map in table.maps:
		if map == null or map.resource_path.is_empty():
			continue
		_map_paths.append(map.resource_path)
		var item_name := map.display_name
		if item_name.is_empty():
			item_name = String(map.id)
		_map_option.add_item(item_name)

	if _map_paths.is_empty():
		_notice = "地图表中没有可编辑的地图"
		_refresh_status()
		return

	_map_option.select(0)
	_load_map(0)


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
		_refresh_status()
		queue_redraw()
		return

	_current_index = map_index
	_source_path = path
	_working_map = fresh_map
	_dirty = false
	_notice = ""
	if _map_option.selected != map_index:
		_map_option.select(map_index)
	_update_size_controls()
	_refresh_status()
	queue_redraw()


func _update_size_controls() -> void:
	if _working_map == null:
		return
	_width_spin.max_value = maxf(MAX_FIELD_CELLS, float(_working_map.width_cells))
	_height_spin.max_value = maxf(MAX_FIELD_CELLS, float(_working_map.height_cells))
	_width_spin.set_value_no_signal(float(_working_map.width_cells))
	_height_spin.set_value_no_signal(float(_working_map.height_cells))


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
	if _working_map == null:
		return Rect2()

	var area := Rect2(
		GRID_MARGIN,
		TOP_BAR_HEIGHT + GRID_MARGIN,
		maxf(size.x - GRID_MARGIN * 2.0, 1.0),
		maxf(size.y - TOP_BAR_HEIGHT - GRID_MARGIN * 2.0, 1.0)
	)
	var grid_size := Vector2(_working_map.width_cells, _working_map.height_cells) * CELL_SIZE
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
	if _working_map == null:
		return Vector2.ZERO
	var grid := _grid_rect()
	return Vector2(
		grid.size.x / float(maxi(_working_map.width_cells, 1)),
		grid.size.y / float(maxi(_working_map.height_cells, 1))
	)


func _cell_rect(cell: Vector2i, grid: Rect2, cell_size: Vector2) -> Rect2:
	return Rect2(grid.position + Vector2(cell) * cell_size, cell_size)


func _cell_from_position(local_position: Vector2) -> Vector2i:
	if _working_map == null:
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
	if cell_x < 0 or cell_y < 0 or cell_x >= _working_map.width_cells or cell_y >= _working_map.height_cells:
		return Vector2i(-1, -1)
	return Vector2i(cell_x, cell_y)


func _paint_at(local_position: Vector2, brush: int) -> void:
	var cell := _cell_from_position(local_position)
	if cell.x < 0:
		return
	if _set_cell(cell, brush):
		_notice = ""
		_dirty = true
		_refresh_status()
		queue_redraw()


func _set_cell(cell: Vector2i, brush: int) -> bool:
	if _working_map == null:
		return false
	if brush == Brush.ERASE:
		return _remove_cell_from_all_layers(cell)
	if brush < Brush.WALL or brush > Brush.SLOPE_BOTTOM_RIGHT:
		return false

	var target_cells := _cells_for_brush(brush)
	if target_cells.has(cell):
		return false
	_remove_cell_from_all_layers(cell)
	target_cells.append(cell)
	return true


func _cells_for_brush(brush: int) -> Array[Vector2i]:
	match brush:
		Brush.WALL:
			return _working_map.wall_cells
		Brush.BARRIER:
			return _working_map.barrier_cells
		Brush.SLOPE_TOP_LEFT:
			return _working_map.get_slope_cells(MapPreset.SlopeOrientation.TOP_LEFT)
		Brush.SLOPE_TOP_RIGHT:
			return _working_map.get_slope_cells(MapPreset.SlopeOrientation.TOP_RIGHT)
		Brush.SLOPE_BOTTOM_LEFT:
			return _working_map.get_slope_cells(MapPreset.SlopeOrientation.BOTTOM_LEFT)
		Brush.SLOPE_BOTTOM_RIGHT:
			return _working_map.get_slope_cells(MapPreset.SlopeOrientation.BOTTOM_RIGHT)
	var empty: Array[Vector2i] = []
	return empty


func _remove_cell_from_all_layers(cell: Vector2i) -> bool:
	var changed := false
	if _working_map.wall_cells.has(cell):
		_working_map.wall_cells.erase(cell)
		changed = true
	if _working_map.barrier_cells.has(cell):
		_working_map.barrier_cells.erase(cell)
		changed = true
	for orientation in MapPreset.SLOPE_ORIENTATIONS:
		var slope_cells := _working_map.get_slope_cells(orientation)
		if slope_cells.has(cell):
			slope_cells.erase(cell)
			changed = true
	return changed


func _on_brush_pressed(brush: int) -> void:
	_brush = brush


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


func _on_apply_size_pressed() -> void:
	if _working_map == null:
		return

	var new_width := int(round(_width_spin.value))
	var new_height := int(round(_height_spin.value))
	if new_width < MIN_FIELD_CELLS or new_height < MapPreset.GOAL_OPENING_CELLS or new_height % 2 == 0:
		_notice = "宽度至少 %d 格，高度须为不小于 %d 的奇数" % [
			MIN_FIELD_CELLS,
			MapPreset.GOAL_OPENING_CELLS
		]
		_refresh_status()
		return

	if new_width == _working_map.width_cells and new_height == _working_map.height_cells:
		_notice = "尺寸未变化"
		_refresh_status()
		return

	_working_map.width_cells = new_width
	_working_map.height_cells = new_height
	var grid_size := Vector2i(new_width, new_height)
	var removed := _clamp_cells(_working_map.wall_cells, grid_size)
	removed += _clamp_cells(_working_map.barrier_cells, grid_size)
	for orientation in MapPreset.SLOPE_ORIENTATIONS:
		removed += _clamp_cells(_working_map.get_slope_cells(orientation), grid_size)
	_dirty = true
	if removed > 0:
		_notice = "尺寸已应用，移除了 %d 个越界格" % removed
	else:
		_notice = "尺寸已应用"
	_update_size_controls()
	_refresh_status()
	queue_redraw()


func _clamp_cells(cells: Array[Vector2i], grid_size: Vector2i) -> int:
	var removed := 0
	for index in range(cells.size() - 1, -1, -1):
		var cell := cells[index]
		if cell.x < 0 or cell.y < 0 or cell.x >= grid_size.x or cell.y >= grid_size.y:
			cells.remove_at(index)
			removed += 1
	return removed


func _on_save_pressed() -> void:
	if _working_map == null:
		return

	_sort_cells()
	var err := ResourceSaver.save(_working_map, _source_path)
	if err != OK:
		_notice = "保存失败（错误 %d）" % err
		_refresh_status()
		return

	_dirty = false
	_notice = "已写入文件"
	_refresh_status()


func _sort_cells() -> void:
	if _working_map == null:
		return
	_working_map.wall_cells.sort_custom(_compare_cells)
	_working_map.barrier_cells.sort_custom(_compare_cells)
	for orientation in MapPreset.SLOPE_ORIENTATIONS:
		_working_map.get_slope_cells(orientation).sort_custom(_compare_cells)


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
