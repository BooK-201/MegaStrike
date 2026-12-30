extends Control

## 基地招募子界面：从本届已淘汰队伍的角色中免费三选一（D-208）。
## 每轮最多成功招募一次；候选在同一轮固定，进入下一轮后由 RunState 刷新。

signal back_requested
signal run_changed

const CHARACTER_POOL_TABLE: CharacterPoolTable = preload("res://scenes/match/character_pool_table.tres")

const COLOR_BACKGROUND := Color(0.047, 0.055, 0.078, 1.0)
const COLOR_TITLE := Color(0.95, 0.97, 1.0, 1.0)
const COLOR_DIM := Color(0.58, 0.65, 0.76, 1.0)
const COLOR_ERROR := Color(1.0, 0.62, 0.55, 1.0)
const COLOR_SUCCESS := Color(0.55, 0.9, 0.68, 1.0)

var _run: RunState
var _character_table: CharacterTable
var _skill_table: SkillTable

var _status_label: Label
var _feedback_label: Label
var _confirm_button: Button
var _choice_grid: CharacterChoiceGrid
var _skill_tooltip: SkillTooltipPanel


func _ready() -> void:
	_build_ui()
	_skill_tooltip = SkillTooltipPanel.new()
	add_child(_skill_tooltip)


## 每次从基地入口打开时调用；候选与已使用状态均从 RunState 读取。
func show_run(run: RunState, character_table: CharacterTable, skill_table: SkillTable) -> void:
	_run = run
	_character_table = character_table
	_skill_table = skill_table
	_feedback_label.text = ""
	_refresh()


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
	title.text = "招募"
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

	var back_button := Button.new()
	back_button.text = "返回"
	back_button.custom_minimum_size = Vector2(120, 36)
	back_button.pressed.connect(_on_back_pressed)
	bottom_bar.add_child(back_button)

	_feedback_label = Label.new()
	_feedback_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_feedback_label.add_theme_font_size_override("font_size", 13)
	_feedback_label.add_theme_color_override("font_color", COLOR_SUCCESS)
	_feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bottom_bar.add_child(_feedback_label)

	_confirm_button = Button.new()
	_confirm_button.text = "确认招募"
	_confirm_button.custom_minimum_size = Vector2(140, 38)
	_confirm_button.disabled = true
	_confirm_button.pressed.connect(_on_recruit_pressed)
	bottom_bar.add_child(_confirm_button)


func _refresh() -> void:
	_skill_tooltip.hide_tooltip()
	_choice_grid.configure([], _skill_table)
	_confirm_button.disabled = true
	if _run == null or _run.tournament == null:
		_status_label.text = "尚未创建赛事。"
		return
	if _run.tournament.is_finished:
		_status_label.text = "本届赛事已经结束，本届招募机会已关闭。"
		return
	if _run.tournament.current_round <= 0:
		_status_label.text = "首轮还没有被淘汰的队伍；完成首轮后可在这里招募。"
		return
	if _run.has_recruited_this_round():
		_status_label.text = "本轮已招募一名角色；无论是否使用，下一轮都会刷新招募机会。"
		return

	var offer := _run.get_recruit_offer(_character_table, CHARACTER_POOL_TABLE)
	var candidates: Array[CharacterTemplate] = []
	var candidate_levels: Array[int] = []
	for character_id in offer:
		var character := _character_table.get_by_id(character_id) if _character_table != null else null
		if character != null:
			candidates.append(character)
			candidate_levels.append(_run.get_recruit_character_level(character.id))
	if candidates.is_empty():
		_status_label.text = "目前没有可招募的淘汰角色；已拥有角色不会重复出现，下一轮会刷新候选。"
		return

	_choice_grid.configure(candidates, _skill_table, "选择此角色", candidate_levels)
	_confirm_button.disabled = _choice_grid.get_selected_character_id() == &""
	_status_label.text = "从已淘汰的选手中招募一位加入队伍"


func _on_selection_changed(_character_id: StringName) -> void:
	_confirm_button.disabled = _choice_grid.get_selected_character_id() == &""


func _on_skill_hover_started(row: SkillRow) -> void:
	_skill_tooltip.show_skill(
		row.current_skill, row.skill_id, row.display_name(), row.profile, row.enhancement_level
	)


func _on_skill_hover_exited(_row: SkillRow) -> void:
	_skill_tooltip.hide_tooltip()


func _on_recruit_pressed() -> void:
	if _run == null:
		return
	var character_id := _choice_grid.get_selected_character_id()
	if character_id == &"":
		return
	var profile := _run.recruit_character(character_id, _character_table, CHARACTER_POOL_TABLE)
	if profile == null:
		_feedback_label.add_theme_color_override("font_color", COLOR_ERROR)
		_feedback_label.text = "招募失败：该候选已失效、已拥有，或本轮已经招募。"
		_refresh()
		return

	_feedback_label.add_theme_color_override("font_color", COLOR_SUCCESS)
	_feedback_label.text = "%s 已加入队伍，可在升级中查看并在准备阶段安排上场。" % profile.display_name
	run_changed.emit()
	_refresh()


func _on_back_pressed() -> void:
	back_requested.emit()
