extends Control

## 16 队淘汰赛对阵表：按四列展示全部签位、胜者与玩家当前轮次或终局。
## 只读取 TournamentState，不修改赛事数据；按钮由 flow 决定进入准备或开始新赛事。

signal advanced

const COLOR_TEXT := Color(0.88, 0.92, 0.98, 1.0)
const COLOR_DIM := Color(0.46, 0.52, 0.62, 1.0)
const COLOR_WINNER := Color(1.0, 0.84, 0.35, 1.0)
const COLOR_PLAYER := Color(0.48, 0.78, 1.0, 1.0)
const COLOR_PANEL_BG := Color(0.075, 0.09, 0.125, 1.0)
const COLOR_COLUMN_BG := Color(0.055, 0.068, 0.095, 0.9)
const COLOR_PANEL_BORDER := Color(0.18, 0.22, 0.3, 1.0)
const COLOR_COLUMN_BORDER := Color(0.13, 0.17, 0.24, 1.0)
const COLOR_PLAYER_MATCH_BORDER := Color(0.25, 0.55, 0.9, 1.0)

@onready var status_label: Label = %StatusLabel
@onready var rounds_box: HBoxContainer = %Rounds
@onready var button: Button = %Button

var _tournament: TournamentState


func _ready() -> void:
	button.pressed.connect(_on_button_pressed)


func _on_button_pressed() -> void:
	advanced.emit()


## 由流程层在挂载后调用；只显示当前届赛事的快照。
func show_tournament(tournament: TournamentState) -> void:
	_tournament = tournament
	_refresh()


func _refresh() -> void:
	_clear_rounds()
	if _tournament == null or _tournament.entrants.is_empty():
		status_label.text = "对阵表尚未生成。"
		button.text = "返回"
		button.disabled = true
		return

	button.disabled = false
	status_label.text = _tournament.get_status_text()
	if _tournament.is_finished:
		button.text = "开始新赛事"
	else:
		button.text = "进入%s准备" % _tournament.get_current_round_name()

	for round_index in range(TournamentState.ROUND_COUNT):
		rounds_box.add_child(_build_round_column(round_index))


func _clear_rounds() -> void:
	for child in rounds_box.get_children():
		rounds_box.remove_child(child)
		child.queue_free()


func _build_round_column(round_index: int) -> Control:
	var column := PanelContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_theme_stylebox_override(
		"panel", _make_box(COLOR_COLUMN_BG, COLOR_COLUMN_BORDER)
	)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	column.add_child(margin)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 7)
	margin.add_child(content)

	var title := Label.new()
	title.text = TournamentState.ROUND_COLUMN_NAMES[round_index]
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", COLOR_TEXT)
	content.add_child(title)

	var matches_box := VBoxContainer.new()
	matches_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	matches_box.add_theme_constant_override("separation", 5)
	content.add_child(matches_box)

	var match_count := _tournament.get_match_count(round_index)
	if round_index > 0:
		_add_spacer(matches_box, 1)
	for match_index in range(match_count):
		matches_box.add_child(_build_match_panel(round_index, match_index, round_index == 0))
		if round_index > 0:
			_add_spacer(matches_box, 1 if match_index == match_count - 1 else 2)
	return column


func _build_match_panel(round_index: int, match_index: int, expand_vertically: bool) -> Control:
	var bracket_match := _tournament.get_match(round_index, match_index)
	var slot_a := int(bracket_match.get("a", -1))
	var slot_b := int(bracket_match.get("b", -1))
	var winner_slot := int(bracket_match.get("winner", -1))

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(0, 42)
	if expand_vertically:
		panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var contains_player := _is_player_slot(slot_a) or _is_player_slot(slot_b)
	var border_color := COLOR_PLAYER_MATCH_BORDER if contains_player else COLOR_PANEL_BORDER
	panel.add_theme_stylebox_override("panel", _make_box(COLOR_PANEL_BG, border_color))

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_top", 2)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_bottom", 2)
	panel.add_child(margin)

	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 0)
	margin.add_child(rows)
	rows.add_child(_build_team_row(slot_a, winner_slot))
	rows.add_child(_build_team_row(slot_b, winner_slot))
	return panel


func _build_team_row(slot: int, winner_slot: int) -> Control:
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 3)

	var marker := Label.new()
	marker.custom_minimum_size = Vector2(14, 0)
	marker.text = "✓" if slot >= 0 and slot == winner_slot else " "
	marker.add_theme_font_size_override("font_size", 13)
	marker.add_theme_color_override("font_color", COLOR_WINNER)
	row.add_child(marker)

	var name_label := Label.new()
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.text = _tournament.get_entrant_label(slot)
	name_label.add_theme_font_size_override("font_size", 13)
	name_label.add_theme_color_override("font_color", _team_text_color(slot, winner_slot))
	row.add_child(name_label)
	return row


func _team_text_color(slot: int, winner_slot: int) -> Color:
	if slot < 0 or slot >= _tournament.entrants.size():
		return COLOR_DIM
	if slot == winner_slot:
		return COLOR_WINNER
	if winner_slot >= 0:
		return COLOR_DIM
	if _tournament.entrants[slot].is_player:
		return COLOR_PLAYER
	return COLOR_TEXT


func _is_player_slot(slot: int) -> bool:
	return (
		slot >= 0
		and slot < _tournament.entrants.size()
		and _tournament.entrants[slot].is_player
	)


func _add_spacer(box: VBoxContainer, stretch: int) -> void:
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.size_flags_stretch_ratio = float(stretch)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(spacer)


func _make_box(bg_color: Color, border_color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg_color
	box.border_color = border_color
	box.set_border_width_all(1)
	box.set_corner_radius_all(5)
	return box
