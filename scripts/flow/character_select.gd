extends Control

## 开局角色选择：从 initial 初始池加权抽取三名候选，以与淘汰招募相同的角色卡展示。
## 只负责收集选择，不创建 Run 数据；确认后把角色 id 与种子文本交给流程层。

signal confirmed(player_character_id: StringName, seed_text: String)

const CHARACTER_TABLE: CharacterTable = preload("res://scenes/match/character_table.tres")
const CHARACTER_POOL_TABLE: CharacterPoolTable = preload("res://scenes/match/character_pool_table.tres")
const SKILL_TABLE: SkillTable = preload("res://scenes/match/skill_table.tres")

const COLOR_BACKGROUND := Color(0.047, 0.055, 0.078, 1.0)
const COLOR_TITLE := Color(0.95, 0.97, 1.0, 1.0)
const COLOR_DIM := Color(0.58, 0.65, 0.76, 1.0)
const COLOR_ERROR := Color(1.0, 0.62, 0.55, 1.0)

var _seed_input: LineEdit
var _confirm_button: Button
var _status_label: Label
var _choice_grid: CharacterChoiceGrid
var _skill_tooltip: SkillTooltipPanel


func _ready() -> void:
	_build_ui()
	_skill_tooltip = SkillTooltipPanel.new()
	add_child(_skill_tooltip)
	_roll_initial_candidates()


## 流程层创建 Run 失败时保留选角界面并显示原因。
func show_error(message: String) -> void:
	_status_label.text = message
	_status_label.add_theme_color_override("font_color", COLOR_ERROR)
	_confirm_button.disabled = _choice_grid.get_selected_character_id() == &""


func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = COLOR_BACKGROUND
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	margin.add_child(root)

	var title := Label.new()
	title.text = "选择你的角色"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", COLOR_TITLE)
	root.add_child(title)

	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 13)
	_status_label.add_theme_color_override("font_color", COLOR_DIM)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_status_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	_choice_grid = CharacterChoiceGrid.new()
	_choice_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_choice_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_choice_grid.selection_changed.connect(_on_selection_changed)
	_choice_grid.skill_hover_started.connect(_on_skill_hover_started)
	_choice_grid.skill_hover_exited.connect(_on_skill_hover_exited)
	scroll.add_child(_choice_grid)

	var bottom_bar := HBoxContainer.new()
	bottom_bar.add_theme_constant_override("separation", 10)
	root.add_child(bottom_bar)

	var seed_label := Label.new()
	seed_label.text = "随机种子"
	seed_label.add_theme_font_size_override("font_size", 14)
	bottom_bar.add_child(seed_label)

	_seed_input = LineEdit.new()
	_seed_input.custom_minimum_size = Vector2(190, 34)
	_seed_input.placeholder_text = "留空则自动生成"
	bottom_bar.add_child(_seed_input)

	var hint := Label.new()
	hint.text = "确认后从同一初始池生成三名不同队友，玩家固定为门将。"
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", COLOR_DIM)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_bar.add_child(hint)

	_confirm_button = Button.new()
	_confirm_button.text = "确认选择"
	_confirm_button.custom_minimum_size = Vector2(140, 38)
	_confirm_button.disabled = true
	_confirm_button.pressed.connect(_on_confirm_pressed)
	bottom_bar.add_child(_confirm_button)


func _roll_initial_candidates() -> void:
	_skill_tooltip.hide_tooltip()
	var pool_error := RunState.get_initial_pool_error(CHARACTER_POOL_TABLE, CHARACTER_TABLE)
	if not pool_error.is_empty():
		_status_label.text = "%s 请先在角色池编辑器的 initial（初始角色池）中配置角色。" % pool_error
		_status_label.add_theme_color_override("font_color", COLOR_ERROR)
		_confirm_button.disabled = true
		return

	var candidates := RunState.roll_initial_player_candidates(CHARACTER_POOL_TABLE, CHARACTER_TABLE)
	_choice_grid.configure(candidates, SKILL_TABLE, "选择此角色")
	_confirm_button.disabled = candidates.is_empty()
	if candidates.is_empty():
		_status_label.text = "初始角色池没有可抽取的候选，请检查成员引用与权重。"
		_status_label.add_theme_color_override("font_color", COLOR_ERROR)
		return
	_status_label.text = "从初始角色池随机抽取三名候选；点击角色卡下方按钮选择，再确认开局。"


func _on_selection_changed(_character_id: StringName) -> void:
	_confirm_button.disabled = _choice_grid.get_selected_character_id() == &""


func _on_skill_hover_started(row: SkillRow) -> void:
	_skill_tooltip.show_skill(
		row.current_skill, row.skill_id, row.display_name(), row.profile, row.enhancement_level
	)


func _on_skill_hover_exited(_row: SkillRow) -> void:
	_skill_tooltip.hide_tooltip()


func _on_confirm_pressed() -> void:
	var character_id := _choice_grid.get_selected_character_id()
	if character_id == &"":
		return
	confirmed.emit(character_id, _seed_input.text.strip_edges())
