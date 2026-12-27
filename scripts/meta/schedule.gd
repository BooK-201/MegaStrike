extends Control

## 基地“比赛”子界面：展示 16 队四轮淘汰赛赛程表，可点击任意队伍查看信息，
## 并发出开始当前轮比赛或开始新赛事的请求（由基地转发给流程层）；左下角返回基地入口。
## 只通过 RunState 接口读取赛事与队伍信息，不缓存金币与阵容副本。

signal start_match_requested
signal new_tournament_requested
signal back_requested


## 赛程表晋级折线图层：覆盖在对阵列上方，从每场双方队伍各自引线汇合后连到下一轮对应席位，
## 已决出的胜者路线另用高亮色叠画，不拦截鼠标。
class BracketLines extends Control:
	const LINE_COLOR := Color(0.42, 0.52, 0.68, 0.92)
	const LINE_WIDTH := 2.0
	const WINNER_LINE_COLOR := Color(1.0, 0.84, 0.35, 0.95)
	const WINNER_LINE_WIDTH := 2.6
	var _lines: Array[PackedVector2Array] = []
	var _winner_lines: Array[PackedVector2Array] = []

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_lines(lines: Array[PackedVector2Array], winner_lines: Array[PackedVector2Array]) -> void:
		_lines = lines
		_winner_lines = winner_lines
		queue_redraw()

	func _draw() -> void:
		for points in _lines:
			if points.size() >= 2:
				draw_polyline(points, LINE_COLOR, LINE_WIDTH, true)
		for points in _winner_lines:
			if points.size() >= 2:
				draw_polyline(points, WINNER_LINE_COLOR, WINNER_LINE_WIDTH, true)

const COLOR_TITLE := Color(0.95, 0.97, 1.0, 1.0)
const COLOR_TEXT := Color(0.88, 0.92, 0.98, 1.0)
const COLOR_DIM := Color(0.58, 0.65, 0.76, 1.0)
const COLOR_WINNER := Color(1.0, 0.84, 0.35, 1.0)
const COLOR_PLAYER := Color(0.48, 0.78, 1.0, 1.0)
const COLOR_PANEL_BG := Color(0.075, 0.09, 0.125, 1.0)
const COLOR_COLUMN_BG := Color(0.055, 0.068, 0.095, 0.9)
const COLOR_PANEL_BORDER := Color(0.18, 0.22, 0.3, 1.0)
const COLOR_COLUMN_BORDER := Color(0.13, 0.17, 0.24, 1.0)
const COLOR_PLAYER_MATCH_BORDER := Color(0.25, 0.55, 0.9, 1.0)

var _run: RunState
var _character_table: CharacterTable
var _skill_table: SkillTable

## 界面本地选择与锁定状态，不保存任何 Run 数据副本。
var _selected_entrant_slot: int = 0
var _locked: bool = false

var _bracket_area: Control
var _rounds_box: HBoxContainer
var _bracket_lines: BracketLines
var _match_panels: Dictionary = {}
var _match_rows: Dictionary = {}
var _lines_refresh_pending: bool = false
var _entrant_group: ButtonGroup
var _team_info_title: Label
var _team_info_label: Label
var _action_button: Button
var _back_button: Button


func _ready() -> void:
	_build_ui()


## 由基地在打开比赛子界面时调用；只保存 Run 与只读表引用。
func show_run(run: RunState, character_table: CharacterTable, skill_table: SkillTable) -> void:
	_run = run
	_character_table = character_table
	_skill_table = skill_table
	_locked = false
	_selected_entrant_slot = 0
	_refresh_schedule_panel()


func _build_ui() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 6)
	add_child(root)

	var columns := _build_schedule_panel()
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(columns)

	var bottom_bar := HBoxContainer.new()
	root.add_child(bottom_bar)
	_back_button = Button.new()
	_back_button.text = "返回"
	_back_button.custom_minimum_size = Vector2(120, 34)
	_back_button.pressed.connect(_on_back_pressed)
	bottom_bar.add_child(_back_button)


func _build_schedule_panel() -> Control:
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 10)

	# 左侧：可点击的 16 队淘汰赛对阵表。
	var bracket_panel := PanelContainer.new()
	bracket_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bracket_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bracket_panel.add_theme_stylebox_override("panel", _make_box(COLOR_COLUMN_BG, COLOR_COLUMN_BORDER))
	columns.add_child(bracket_panel)

	var bracket_margin := _make_margin(8)
	bracket_panel.add_child(bracket_margin)

	var bracket_column := VBoxContainer.new()
	bracket_column.add_theme_constant_override("separation", 6)
	bracket_margin.add_child(bracket_column)

	var bracket_header := HBoxContainer.new()
	bracket_header.add_theme_constant_override("separation", 8)
	bracket_column.add_child(bracket_header)
	bracket_header.add_child(_make_label("赛程表", 16, COLOR_TEXT))
	var legend_spacer := Control.new()
	legend_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	legend_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bracket_header.add_child(legend_spacer)
	var legend := _make_label("点击任意队伍查看信息", 11, COLOR_DIM)
	bracket_header.add_child(legend)

	_entrant_group = ButtonGroup.new()
	_bracket_area = Control.new()
	_bracket_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bracket_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_bracket_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bracket_area.resized.connect(_queue_bracket_lines_refresh)
	bracket_column.add_child(_bracket_area)
	_rounds_box = HBoxContainer.new()
	_rounds_box.add_theme_constant_override("separation", 6)
	_bracket_area.add_child(_rounds_box)
	_rounds_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bracket_lines = BracketLines.new()
	_bracket_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bracket_area.add_child(_bracket_lines)
	_bracket_lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bracket_lines.resized.connect(_queue_bracket_lines_refresh)

	# 右侧：选中队伍信息与开赛按钮。
	var info_panel := PanelContainer.new()
	info_panel.custom_minimum_size = Vector2(286, 0)
	info_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info_panel.add_theme_stylebox_override("panel", _make_box(COLOR_PANEL_BG, COLOR_PANEL_BORDER))
	columns.add_child(info_panel)

	var info_margin := _make_margin(10)
	info_panel.add_child(info_margin)

	var info_column := VBoxContainer.new()
	info_column.add_theme_constant_override("separation", 6)
	info_margin.add_child(info_column)

	_team_info_title = _make_label("", 16, COLOR_TITLE)
	_team_info_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_column.add_child(_team_info_title)

	var info_scroll := ScrollContainer.new()
	info_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	info_column.add_child(info_scroll)

	_team_info_label = _make_label("", 12, COLOR_TEXT)
	_team_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_team_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_scroll.add_child(_team_info_label)

	_action_button = Button.new()
	_action_button.custom_minimum_size = Vector2(0, 36)
	_action_button.pressed.connect(_on_action_pressed)
	info_column.add_child(_action_button)

	return columns


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _make_margin(amount: int) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", amount)
	margin.add_theme_constant_override("margin_top", amount)
	margin.add_theme_constant_override("margin_right", amount)
	margin.add_theme_constant_override("margin_bottom", amount)
	return margin


func _make_box(bg_color: Color, border_color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg_color
	box.border_color = border_color
	box.set_border_width_all(1)
	box.set_corner_radius_all(5)
	return box


func _refresh_schedule_panel() -> void:
	if _rounds_box == null:
		return
	_clear_rounds()
	_back_button.disabled = _locked
	if _run == null or _run.tournament == null or _run.tournament.entrants.is_empty():
		_team_info_title.text = "队伍信息"
		_team_info_label.text = "暂无赛事信息。"
		_action_button.text = "开始比赛"
		_action_button.disabled = true
		return
	var tournament := _run.tournament
	if _selected_entrant_slot < 0 or _selected_entrant_slot >= tournament.entrants.size():
		_selected_entrant_slot = 0
	for round_index in range(TournamentState.ROUND_COUNT):
		_rounds_box.add_child(_build_round_column(round_index))
	_refresh_entrant_info()
	_queue_bracket_lines_refresh()
	if _locked:
		_action_button.disabled = true
	elif tournament.is_finished:
		_action_button.text = "开始新赛事"
		_action_button.disabled = false
	else:
		_action_button.text = "进入%s准备" % tournament.get_current_round_name()
		_action_button.disabled = tournament.current_round < 0


func _clear_rounds() -> void:
	_match_panels.clear()
	_match_rows.clear()
	if _bracket_lines != null:
		_bracket_lines.set_lines([], [])
	for child in _rounds_box.get_children():
		_rounds_box.remove_child(child)
		child.queue_free()


## 布局或面板尺寸变化后合并成一次重绘，保证折线端点跟随当前对局面板位置。
func _queue_bracket_lines_refresh() -> void:
	if _lines_refresh_pending:
		return
	_lines_refresh_pending = true
	call_deferred("_refresh_bracket_lines")


func _refresh_bracket_lines() -> void:
	_lines_refresh_pending = false
	if _bracket_lines == null:
		return
	if _run == null or _run.tournament == null or _run.tournament.entrants.is_empty():
		_bracket_lines.set_lines([], [])
		return
	var origin := _bracket_lines.get_global_rect().position
	var lines: Array[PackedVector2Array] = []
	var winner_lines: Array[PackedVector2Array] = []
	for round_index in range(TournamentState.ROUND_COUNT - 1):
		var match_count := _run.tournament.get_match_count(round_index)
		for match_index in range(match_count):
			var from_panel := _match_panels.get(Vector2i(round_index, match_index)) as Control
			var to_panel := _match_panels.get(Vector2i(round_index + 1, match_index >> 1)) as Control
			var from_rows: Array = _match_rows.get(Vector2i(round_index, match_index), [])
			var to_rows: Array = _match_rows.get(Vector2i(round_index + 1, match_index >> 1), [])
			if from_panel == null or to_panel == null or from_rows.size() < 2 or to_rows.size() < 2:
				continue
			if not is_instance_valid(from_panel) or not is_instance_valid(to_panel):
				continue
			var row_a := from_rows[0] as Control
			var row_b := from_rows[1] as Control
			# 本轮第 i 场的胜者进入下一轮第 i>>1 场的 a（偶数场）或 b（奇数场）席位。
			var target_row := to_rows[match_index & 1] as Control
			if row_a == null or row_b == null or target_row == null:
				continue
			if not is_instance_valid(row_a) or not is_instance_valid(row_b) or not is_instance_valid(target_row):
				continue
			var from_rect := from_panel.get_global_rect()
			var to_rect := to_panel.get_global_rect()
			if from_rect.size.y <= 0.0 or to_rect.size.y <= 0.0:
				continue
			var start_x := from_rect.end.x - origin.x
			var finish_x := to_rect.position.x - origin.x
			var elbow_x := (start_x + finish_x) * 0.5
			var target_y := target_row.get_global_rect().get_center().y - origin.y
			var path_a := _make_route(
				start_x, elbow_x, finish_x,
				row_a.get_global_rect().get_center().y - origin.y, target_y
			)
			var path_b := _make_route(
				start_x, elbow_x, finish_x,
				row_b.get_global_rect().get_center().y - origin.y, target_y
			)
			lines.append(path_a)
			lines.append(path_b)
			var bracket_match := _run.tournament.get_match(round_index, match_index)
			var winner_slot := int(bracket_match.get("winner", -1))
			if winner_slot >= 0 and winner_slot == int(bracket_match.get("a", -1)):
				winner_lines.append(path_a)
			elif winner_slot >= 0 and winner_slot == int(bracket_match.get("b", -1)):
				winner_lines.append(path_b)
	_bracket_lines.set_lines(lines, winner_lines)


func _make_route(start_x: float, elbow_x: float, finish_x: float, start_y: float, target_y: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(start_x, start_y),
		Vector2(elbow_x, start_y),
		Vector2(elbow_x, target_y),
		Vector2(finish_x, target_y),
	])


func _build_round_column(round_index: int) -> Control:
	var tournament := _run.tournament
	# 槽位沿用原来的四等分位置；栏本身居中收窄到槽位一半，给晋级折线留出空间。
	var slot := Control.new()
	slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var column := PanelContainer.new()
	column.anchor_left = 0.25
	column.anchor_top = 0.0
	column.anchor_right = 0.75
	column.anchor_bottom = 1.0
	column.offset_left = 0.0
	column.offset_top = 0.0
	column.offset_right = 0.0
	column.offset_bottom = 0.0
	column.add_theme_stylebox_override("panel", _make_box(COLOR_COLUMN_BG, COLOR_COLUMN_BORDER))
	slot.add_child(column)

	var margin := _make_margin(4)
	column.add_child(margin)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 5)
	margin.add_child(content)

	var title := _make_label(TournamentState.ROUND_COLUMN_NAMES[round_index], 14, COLOR_TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(title)

	var matches_box := VBoxContainer.new()
	matches_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	matches_box.add_theme_constant_override("separation", 4)
	content.add_child(matches_box)

	var match_count := tournament.get_match_count(round_index)
	if round_index > 0:
		_add_spacer(matches_box, 1)
	for match_index in range(match_count):
		matches_box.add_child(_build_match_panel(round_index, match_index, round_index == 0))
		if round_index > 0:
			_add_spacer(matches_box, 1 if match_index == match_count - 1 else 2)
	return slot


func _build_match_panel(round_index: int, match_index: int, expand_vertically: bool) -> Control:
	var tournament := _run.tournament
	var bracket_match := tournament.get_match(round_index, match_index)
	var slot_a := int(bracket_match.get("a", -1))
	var slot_b := int(bracket_match.get("b", -1))
	var winner_slot := int(bracket_match.get("winner", -1))

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(0, 40)
	if expand_vertically:
		panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_match_panels[Vector2i(round_index, match_index)] = panel
	panel.item_rect_changed.connect(_queue_bracket_lines_refresh)
	var contains_player := _is_player_slot(slot_a) or _is_player_slot(slot_b)
	var border_color := COLOR_PLAYER_MATCH_BORDER if contains_player else COLOR_PANEL_BORDER
	panel.add_theme_stylebox_override("panel", _make_box(COLOR_PANEL_BG, border_color))

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 3)
	margin.add_theme_constant_override("margin_top", 2)
	margin.add_theme_constant_override("margin_right", 3)
	margin.add_theme_constant_override("margin_bottom", 2)
	panel.add_child(margin)

	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 0)
	margin.add_child(rows)
	var row_a := _build_team_row(slot_a, winner_slot)
	var row_b := _build_team_row(slot_b, winner_slot)
	_match_rows[Vector2i(round_index, match_index)] = [row_a, row_b]
	row_a.resized.connect(_queue_bracket_lines_refresh)
	row_b.resized.connect(_queue_bracket_lines_refresh)
	rows.add_child(row_a)
	rows.add_child(row_b)
	return panel


func _build_team_row(slot: int, winner_slot: int) -> Control:
	var tournament := _run.tournament
	if slot < 0 or slot >= tournament.entrants.size():
		var placeholder := _make_label("待定", 11, COLOR_DIM)
		placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		placeholder.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		placeholder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		placeholder.size_flags_vertical = Control.SIZE_EXPAND_FILL
		return placeholder

	var button := Button.new()
	button.text = tournament.get_entrant_label(slot)
	button.tooltip_text = tournament.get_entrant_label(slot)
	button.toggle_mode = true
	button.button_group = _entrant_group
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(0, 18)
	button.add_theme_font_size_override("font_size", 11)
	var text_color := _team_text_color(slot, winner_slot)
	button.add_theme_color_override("font_color", text_color)
	button.add_theme_color_override("font_hover_color", COLOR_TITLE)
	button.add_theme_color_override("font_pressed_color", COLOR_TITLE)
	button.add_theme_color_override("font_focus_color", text_color)
	button.disabled = _locked
	button.pressed.connect(_on_entrant_selected.bind(slot))
	if slot == _selected_entrant_slot:
		button.set_pressed_no_signal(true)
	if tournament.entrants[slot].is_player:
		button.add_child(_build_row_marker("◆", text_color, true))
	if slot == winner_slot:
		button.add_child(_build_row_marker("✓", text_color, false))
	return button


## 叠放在队伍按钮边缘的标记：本队标记在左、晋级标记在右，不参与按钮文字排版，
## 使队伍名始终按整行居中。
func _build_row_marker(text: String, color: Color, on_left: bool) -> Label:
	var marker := _make_label(text, 11, color)
	marker.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	marker.anchor_top = 0.0
	marker.anchor_bottom = 1.0
	if on_left:
		marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		marker.anchor_left = 0.0
		marker.anchor_right = 0.0
		marker.offset_left = 3.0
		marker.offset_right = 15.0
	else:
		marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		marker.anchor_left = 1.0
		marker.anchor_right = 1.0
		marker.offset_left = -15.0
		marker.offset_right = -3.0
	marker.offset_top = 0.0
	marker.offset_bottom = 0.0
	return marker


func _team_text_color(slot: int, winner_slot: int) -> Color:
	var tournament := _run.tournament
	if slot < 0 or slot >= tournament.entrants.size():
		return COLOR_DIM
	if slot == winner_slot:
		return COLOR_WINNER
	if winner_slot >= 0:
		return COLOR_DIM
	if tournament.entrants[slot].is_player:
		return COLOR_PLAYER
	return COLOR_TEXT


func _is_player_slot(slot: int) -> bool:
	if _run == null or _run.tournament == null or _run.tournament.entrants.is_empty():
		return false
	return (
		slot >= 0
		and slot < _run.tournament.entrants.size()
		and _run.tournament.entrants[slot].is_player
	)


func _refresh_entrant_info() -> void:
	var tournament := _run.tournament
	if _selected_entrant_slot < 0 or _selected_entrant_slot >= tournament.entrants.size():
		_team_info_title.text = "队伍信息"
		_team_info_label.text = ""
		return
	var entrant := tournament.entrants[_selected_entrant_slot]
	if entrant.is_player:
		_team_info_title.text = "%s（你的队伍）" % entrant.display_name
		var lines := PackedStringArray()
		if _run.roster.is_empty():
			lines.append("队伍中暂无队员。")
		var first_member := true
		for profile in _run.roster:
			if profile == null:
				continue
			if not first_member:
				lines.append("")
			first_member = false
			var own_template: CharacterTemplate = (
				_character_table.get_by_id(profile.preset_id) if _character_table != null else null
			)
			# 玩家保留身份标记；队友显示角色原本的职业（角色模板 tag），缺失时回退为“角色”。
			var identity := "玩家"
			if not profile.is_user:
				var profession := String(own_template.tag).strip_edges() if own_template != null else ""
				identity = profession if not profession.is_empty() else "角色"
			lines.append("【%s】%s · Lv.%d ｜ %s" % [
				identity,
				profile.display_name,
				profile.level,
				_get_lineup_position_text(profile.id),
			])
			lines.append("  技能：%s" % _describe_profile_skills(profile))
			var own_description := own_template.description.strip_edges() if own_template != null else ""
			lines.append("  角色介绍：%s" % (
				own_description if not own_description.is_empty() else "暂无简介"
			))
		_team_info_label.text = "\n".join(lines)
		return

	var title := entrant.display_name
	if tournament.get_player_opponent_slot() == _selected_entrant_slot:
		title += " ｜ 本轮对手"
	_team_info_title.text = title
	if entrant.team == null:
		_team_info_label.text = "该队伍信息暂不可用。"
		return
	var opponent_lines := PackedStringArray()
	var first_opponent := true
	for character_id in entrant.team.character_ids:
		if not first_opponent:
			opponent_lines.append("")
		first_opponent = false
		var template: CharacterTemplate = (
			_character_table.get_by_id(character_id) if _character_table != null else null
		)
		if template == null:
			opponent_lines.append("未知角色（%s）" % String(character_id))
			continue
		var tag_text := String(template.tag)
		var heading := "【%s】%s" % [tag_text, template.name] if not tag_text.is_empty() else "【角色】%s" % template.name
		opponent_lines.append(heading)
		var skill_names := PackedStringArray()
		for skill_id in template.skill_ids:
			skill_names.append("空" if skill_id == &"" else _get_skill_name(skill_id))
		opponent_lines.append("  技能：%s" % " / ".join(skill_names))
		var description := template.description.strip_edges()
		opponent_lines.append("  角色介绍：%s" % (
			description if not description.is_empty() else "暂无简介"
		))
	_team_info_label.text = "\n".join(opponent_lines)


func _describe_profile_skills(profile: UnitProfile) -> String:
	var skill_names := PackedStringArray()
	for skill_id in profile.skill_ids:
		skill_names.append("空" if skill_id == &"" else _get_skill_name(skill_id))
	return " / ".join(skill_names)


func _get_lineup_position_text(profile_id: StringName) -> String:
	if _run != null:
		for position in range(_run.lineup.size()):
			if _run.lineup[position] == profile_id:
				if position < RunState.POSITION_NAMES.size():
					return RunState.POSITION_NAMES[position]
				return "场上"
	return "替补"


func _get_skill_name(skill_id: StringName) -> String:
	if skill_id == &"":
		return "空"
	if _skill_table != null:
		var skill := _skill_table.get_by_id(skill_id)
		if skill != null:
			return skill.name if not skill.name.is_empty() else String(skill_id)
	return String(skill_id)


func _add_spacer(box: VBoxContainer, stretch: int) -> void:
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.size_flags_stretch_ratio = float(stretch)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(spacer)


func _on_back_pressed() -> void:
	if _locked:
		return
	back_requested.emit()


func _on_entrant_selected(slot: int) -> void:
	if _locked:
		return
	_selected_entrant_slot = slot
	_refresh_schedule_panel()


func _on_action_pressed() -> void:
	if _locked or _run == null or _run.tournament == null:
		return
	_locked = true
	_refresh_schedule_panel()
	if _run.tournament.is_finished:
		new_tournament_requested.emit()
	else:
		start_match_requested.emit()
