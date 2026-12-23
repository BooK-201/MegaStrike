extends Control

## 基地界面（meta）：面板式系统，含“队伍”与“赛程表”两个面板。
## 队伍面板查看 Run 全体队员：头像与名字、等级与经验、速度/力量/稳定（最大生命值）、
## 两个技能栏与技能库，可用经验与奖金训练升级、用奖金学习新技能、强化技能，
## 并把技能库中的技能拖到技能栏装备、把技能栏中的技能拖回技能库卸下；
## 赛程表面板展示淘汰赛对阵表，可点击任意队伍查看其他队伍信息，并请求开始当前轮比赛或新赛事。
## 只通过 RunState 接口读写状态，不缓存金币与阵容副本，每次操作后重新从 Run 读取并刷新。

signal start_match_requested
signal new_tournament_requested

const COLOR_TITLE := Color(0.95, 0.97, 1.0, 1.0)
const COLOR_TEXT := Color(0.88, 0.92, 0.98, 1.0)
const COLOR_DIM := Color(0.58, 0.65, 0.76, 1.0)
const COLOR_WINNER := Color(1.0, 0.84, 0.35, 1.0)
const COLOR_PLAYER := Color(0.48, 0.78, 1.0, 1.0)
const COLOR_OK := Color(0.55, 0.9, 0.65, 1.0)
const COLOR_WARN := Color(1.0, 0.58, 0.48, 1.0)
const COLOR_PANEL_BG := Color(0.075, 0.09, 0.125, 1.0)
const COLOR_COLUMN_BG := Color(0.055, 0.068, 0.095, 0.9)
const COLOR_PANEL_BORDER := Color(0.18, 0.22, 0.3, 1.0)
const COLOR_COLUMN_BORDER := Color(0.13, 0.17, 0.24, 1.0)
const COLOR_PLAYER_MATCH_BORDER := Color(0.25, 0.55, 0.9, 1.0)
const COLOR_AVATAR_USER := Color(0.35, 1.0, 0.55, 1.0)
const COLOR_AVATAR_TEAMMATE := Color(0.35, 0.65, 1.0, 1.0)

var _run: RunState
var _character_table: CharacterTable
var _skill_table: SkillTable

## 以下均为界面本地选择状态，不保存任何 Run 数据副本。
var _active_panel: StringName = &"team"
var _selected_profile_id: StringName = &""
var _selected_entrant_slot: int = 0
var _learn_skill_id: StringName = &""
var _learn_skill_ids: Array[StringName] = []
var _feedback_text: String = ""
var _feedback_ok: bool = true
var _locked: bool = false

var _coins_label: Label
var _status_label: Label
var _feedback_label: Label
var _team_tab_button: Button
var _schedule_tab_button: Button
var _tab_group: ButtonGroup
var _team_panel: Control
var _schedule_panel: Control

var _roster_list: VBoxContainer
var _roster_group: ButtonGroup

var _detail_avatar: Label
var _detail_name: Label
var _detail_level: Label
var _detail_stats: Label
var _level_button: Button
var _level_reason: Label
var _slot_name_labels: Array[Label] = []
var _slot_enhance_labels: Array[Label] = []
var _upgrade_buttons: Array[Button] = []
var _upgrade_reason_labels: Array[Label] = []
var _library_list: VBoxContainer
var _learn_skill_option: OptionButton
var _learn_preview: Label
var _learn_button: Button
var _learn_reason: Label

var _rounds_box: HBoxContainer
var _entrant_group: ButtonGroup
var _team_info_title: Label
var _team_info_label: Label
var _action_button: Button


func _ready() -> void:
	_build_ui()


## 由流程层在挂载后调用；只保存 Run 与只读表的引用，界面数据每次都从 Run 重新读取。
func show_run(run: RunState, character_table: CharacterTable, skill_table: SkillTable) -> void:
	_run = run
	_character_table = character_table
	_skill_table = skill_table
	_locked = false
	_feedback_text = ""
	_active_panel = &"team"
	_selected_profile_id = &""
	if _run != null and not _run.roster.is_empty():
		_selected_profile_id = _run.roster[0].id
	_selected_entrant_slot = 0
	_learn_skill_id = &""
	_refresh()


func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = Color(0.047, 0.055, 0.078, 1.0)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_bottom", 12)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	margin.add_child(root)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	root.add_child(top_bar)

	var title := Label.new()
	title.text = "基地"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", COLOR_TITLE)
	top_bar.add_child(title)

	var top_spacer := Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(top_spacer)

	_coins_label = Label.new()
	_coins_label.add_theme_font_size_override("font_size", 18)
	_coins_label.add_theme_color_override("font_color", COLOR_WINNER)
	top_bar.add_child(_coins_label)

	_tab_group = ButtonGroup.new()
	_team_tab_button = _make_tab_button("队伍", &"team")
	_schedule_tab_button = _make_tab_button("赛程表", &"schedule")
	top_bar.add_child(_team_tab_button)
	top_bar.add_child(_schedule_tab_button)

	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 13)
	_status_label.add_theme_color_override("font_color", COLOR_DIM)
	root.add_child(_status_label)

	_feedback_label = Label.new()
	_feedback_label.custom_minimum_size = Vector2(0, 18)
	_feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback_label.add_theme_font_size_override("font_size", 13)
	root.add_child(_feedback_label)

	_team_panel = _build_team_panel()
	root.add_child(_team_panel)
	_schedule_panel = _build_schedule_panel()
	root.add_child(_schedule_panel)


func _make_tab_button(text: String, panel: StringName) -> Button:
	var button := Button.new()
	button.text = text
	button.toggle_mode = true
	button.button_group = _tab_group
	button.custom_minimum_size = Vector2(88, 30)
	button.pressed.connect(_on_tab_pressed.bind(panel))
	return button


func _build_team_panel() -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _make_box(COLOR_COLUMN_BG, COLOR_COLUMN_BORDER))

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	panel.add_child(margin)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 10)
	margin.add_child(columns)

	# 左列：全体队员列表。
	var roster_panel := PanelContainer.new()
	roster_panel.custom_minimum_size = Vector2(248, 0)
	roster_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	roster_panel.add_theme_stylebox_override("panel", _make_box(COLOR_COLUMN_BG, COLOR_COLUMN_BORDER))
	columns.add_child(roster_panel)

	var roster_margin := _make_margin(8)
	roster_panel.add_child(roster_margin)

	var roster_column := VBoxContainer.new()
	roster_column.add_theme_constant_override("separation", 6)
	roster_margin.add_child(roster_column)

	roster_column.add_child(_make_label("队伍成员", 16, COLOR_TEXT))

	var roster_scroll := ScrollContainer.new()
	roster_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	roster_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roster_column.add_child(roster_scroll)

	_roster_group = ButtonGroup.new()
	_roster_list = VBoxContainer.new()
	_roster_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roster_list.add_theme_constant_override("separation", 4)
	roster_scroll.add_child(_roster_list)

	# 右列：选中队员的详情与锻炼操作。
	var detail_panel := PanelContainer.new()
	detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_panel.add_theme_stylebox_override("panel", _make_box(COLOR_PANEL_BG, COLOR_PANEL_BORDER))
	columns.add_child(detail_panel)

	var detail_margin := _make_margin(10)
	detail_panel.add_child(detail_margin)

	var detail := VBoxContainer.new()
	detail.add_theme_constant_override("separation", 4)
	detail_margin.add_child(detail)

	# 最上方：头像加名字。
	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 10)
	detail.add_child(header_row)
	_detail_avatar = _make_label("?", 24, Color(1.0, 1.0, 1.0, 1.0))
	_detail_avatar.custom_minimum_size = Vector2(48, 48)
	_detail_avatar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail_avatar.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_row.add_child(_detail_avatar)
	_detail_name = _make_label("", 22, COLOR_TITLE)
	_detail_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_row.add_child(_detail_name)

	# 第二行：等级加经验值。
	_detail_level = _make_label("", 15, COLOR_TEXT)
	detail.add_child(_detail_level)

	# 再下面：速度、力量、稳定（稳定显示最大生命值）。
	_detail_stats = _make_label("", 14, COLOR_TEXT)
	_detail_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(_detail_stats)

	var level_row := HBoxContainer.new()
	level_row.add_theme_constant_override("separation", 8)
	detail.add_child(level_row)
	_level_button = Button.new()
	_level_button.custom_minimum_size = Vector2(170, 30)
	_level_button.pressed.connect(_on_level_up_pressed)
	level_row.add_child(_level_button)
	_level_reason = _make_label("", 12, COLOR_WARN)
	_level_reason.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_level_reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	level_row.add_child(_level_reason)

	var separator := HSeparator.new()
	detail.add_child(separator)

	var training_scroll := ScrollContainer.new()
	training_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	training_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail.add_child(training_scroll)

	var training := VBoxContainer.new()
	training.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	training.add_theme_constant_override("separation", 8)
	training_scroll.add_child(training)

	# 技能栏：两个技能栏；强化按钮放在拖放区域下方，避免拦截拖放。
	var slots_section := VBoxContainer.new()
	slots_section.add_theme_constant_override("separation", 4)
	training.add_child(slots_section)
	slots_section.add_child(_make_label("技能栏", 15, COLOR_PLAYER))
	for slot in range(CharacterTemplate.SKILL_SLOT_COUNT):
		var slot_box := VBoxContainer.new()
		slot_box.add_theme_constant_override("separation", 3)
		slots_section.add_child(slot_box)
		var slot_drop := SkillSlotDrop.new()
		slot_drop.host = self
		slot_drop.slot = slot
		slot_drop.custom_minimum_size = Vector2(0, 44)
		slot_drop.mouse_filter = Control.MOUSE_FILTER_STOP
		slot_drop.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		slot_drop.add_theme_stylebox_override(
			"panel", _make_box(COLOR_COLUMN_BG, COLOR_COLUMN_BORDER)
		)
		slot_box.add_child(slot_drop)
		var slot_margin := _make_margin(6)
		slot_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_drop.add_child(slot_margin)
		var slot_content := VBoxContainer.new()
		slot_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_content.add_theme_constant_override("separation", 1)
		slot_margin.add_child(slot_content)
		var name_label := _make_label("", 13, COLOR_TEXT)
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		slot_content.add_child(name_label)
		var enhance_label := _make_label("", 12, COLOR_DIM)
		slot_content.add_child(enhance_label)
		_slot_name_labels.append(name_label)
		_slot_enhance_labels.append(enhance_label)
		var upgrade_row := HBoxContainer.new()
		upgrade_row.add_theme_constant_override("separation", 8)
		slot_box.add_child(upgrade_row)
		var upgrade_button := Button.new()
		upgrade_button.custom_minimum_size = Vector2(170, 30)
		upgrade_button.pressed.connect(_on_upgrade_pressed.bind(slot))
		upgrade_row.add_child(upgrade_button)
		var reason_label := _make_label("", 12, COLOR_WARN)
		reason_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		reason_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		upgrade_row.add_child(reason_label)
		_upgrade_buttons.append(upgrade_button)
		_upgrade_reason_labels.append(reason_label)

	# 技能库：列出已学会的全部技能，可拖到技能栏装备；技能栏中的技能可拖回此处卸下。
	var library_section := VBoxContainer.new()
	library_section.add_theme_constant_override("separation", 4)
	training.add_child(library_section)
	library_section.add_child(_make_label("技能库", 15, COLOR_PLAYER))
	var library_drop := SkillLibraryDrop.new()
	library_drop.host = self
	library_drop.custom_minimum_size = Vector2(0, 40)
	library_drop.mouse_filter = Control.MOUSE_FILTER_STOP
	library_drop.add_theme_stylebox_override(
		"panel", _make_box(COLOR_COLUMN_BG, COLOR_COLUMN_BORDER)
	)
	library_section.add_child(library_drop)
	var library_margin := _make_margin(6)
	library_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	library_drop.add_child(library_margin)
	_library_list = VBoxContainer.new()
	_library_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_library_list.add_theme_constant_override("separation", 4)
	library_margin.add_child(_library_list)

	# 学习新技能：花费奖金学会后加入技能库，不自动装备。
	var learn_section := VBoxContainer.new()
	learn_section.add_theme_constant_override("separation", 3)
	training.add_child(learn_section)
	learn_section.add_child(_make_label("学习新技能", 15, COLOR_PLAYER))
	_learn_skill_option = OptionButton.new()
	_learn_skill_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_learn_skill_option.custom_minimum_size = Vector2(0, 30)
	_learn_skill_option.clip_text = true
	_learn_skill_option.item_selected.connect(_on_learn_skill_selected)
	learn_section.add_child(_learn_skill_option)
	_learn_preview = _make_label("", 12, COLOR_DIM)
	_learn_preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	learn_section.add_child(_learn_preview)
	var learn_row := HBoxContainer.new()
	learn_row.add_theme_constant_override("separation", 8)
	learn_section.add_child(learn_row)
	_learn_button = Button.new()
	_learn_button.custom_minimum_size = Vector2(170, 30)
	_learn_button.pressed.connect(_on_learn_pressed)
	learn_row.add_child(_learn_button)
	_learn_reason = _make_label("", 12, COLOR_WARN)
	_learn_reason.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_learn_reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	learn_row.add_child(_learn_reason)

	return panel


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
	var legend := _make_label("点击任意队伍查看信息 ｜ ✓ 已晋级 ｜ 蓝字为本队", 11, COLOR_DIM)
	bracket_header.add_child(legend)

	_entrant_group = ButtonGroup.new()
	_rounds_box = HBoxContainer.new()
	_rounds_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rounds_box.add_theme_constant_override("separation", 6)
	bracket_column.add_child(_rounds_box)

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


func _refresh() -> void:
	if _team_panel == null:
		return
	_refresh_header()
	_team_panel.visible = _active_panel == &"team"
	_schedule_panel.visible = _active_panel == &"schedule"
	_refresh_team_panel()
	_refresh_schedule_panel()


func _refresh_header() -> void:
	_team_tab_button.set_pressed_no_signal(_active_panel == &"team")
	_schedule_tab_button.set_pressed_no_signal(_active_panel == &"schedule")
	_team_tab_button.disabled = _locked
	_schedule_tab_button.disabled = _locked
	if _run == null:
		_coins_label.text = "奖金：—"
		_status_label.text = "尚未创建 Run。"
	else:
		_coins_label.text = "奖金：%d" % _run.coins
		if _run.tournament == null:
			_status_label.text = "尚未创建赛事。"
		else:
			_status_label.text = _run.tournament.get_status_text()
	_feedback_label.text = _feedback_text
	_feedback_label.add_theme_color_override(
		"font_color", COLOR_OK if _feedback_ok else COLOR_WARN
	)


func _refresh_team_panel() -> void:
	if _run != null and _run.get_profile_by_id(_selected_profile_id) == null:
		_selected_profile_id = _run.roster[0].id if not _run.roster.is_empty() else &""
	_rebuild_roster()
	var profile := _get_selected_profile()
	if profile == null:
		_update_detail_avatar(null)
		_detail_name.text = "暂无队员"
		_detail_level.text = ""
		_detail_stats.text = ""
		_level_button.text = "升级"
		_level_button.disabled = true
		_level_reason.text = ""
		for slot in range(_upgrade_buttons.size()):
			_slot_name_labels[slot].text = "技能栏 %d 空" % (slot + 1)
			_slot_enhance_labels[slot].text = "未装备"
			_upgrade_buttons[slot].text = "强化"
			_upgrade_buttons[slot].disabled = true
			_upgrade_reason_labels[slot].text = ""
		_rebuild_skill_library(null)
		_rebuild_learn_skill_options(null)
		_learn_skill_id = &""
		_learn_skill_option.disabled = true
		_learn_preview.text = ""
		_learn_button.text = "学习"
		_learn_button.disabled = true
		_learn_reason.text = ""
		return

	_update_detail_avatar(profile)
	_detail_name.text = profile.display_name
	_detail_name.add_theme_color_override("font_color", COLOR_PLAYER if profile.is_user else COLOR_TITLE)
	_detail_level.text = "Lv.%d    经验 %d/%d" % [
		profile.level,
		profile.experience,
		profile.get_experience_to_next_level(),
	]
	_detail_stats.text = "速度 %s    力量 %s    稳定 %s" % [
		_format_number(profile.move_speed),
		_format_number(profile.attack_power),
		_format_number(profile.max_health),
	]

	# 锻炼升级：消耗当前升级阈值经验与奖金，提升速度、力量、稳定。
	var level_cost := _run.get_level_up_cost(profile.id)
	var level_reason := _run.get_level_up_block_reason(profile.id)
	_level_button.text = "升级 花费 %d 奖金" % level_cost if level_cost >= 0 else "升级"
	_level_button.disabled = _locked or not level_reason.is_empty()
	_level_reason.text = level_reason

	# 技能栏与强化。
	for slot in range(_upgrade_buttons.size()):
		var skill_id: StringName = profile.skill_ids[slot] if slot < profile.skill_ids.size() else &""
		var enhancement_level: int = (
			profile.skill_enhancement_levels[slot]
			if slot < profile.skill_enhancement_levels.size()
			else 0
		)
		if skill_id == &"":
			_slot_name_labels[slot].text = "技能栏 %d 空" % (slot + 1)
			_slot_enhance_labels[slot].text = "未装备"
			_upgrade_buttons[slot].text = "强化"
			_upgrade_buttons[slot].disabled = true
			_upgrade_reason_labels[slot].text = ""
			continue
		var reduction := _get_enhancement_reduction(enhancement_level)
		_slot_name_labels[slot].text = "技能栏 %d  %s" % [slot + 1, _get_skill_name(skill_id)]
		_slot_enhance_labels[slot].text = "强化 +%d/%d    冷却 -%d%%" % [
			enhancement_level,
			RunState.MAX_SKILL_ENHANCEMENT_LEVEL,
			int(roundf(reduction * 100.0)),
		]
		var upgrade_cost := _run.get_skill_upgrade_cost(profile.id, slot)
		_upgrade_buttons[slot].text = (
			"花费 %d 奖金强化" % upgrade_cost if upgrade_cost >= 0 else "强化"
		)
		var upgrade_reason := _run.get_skill_upgrade_block_reason(profile.id, slot)
		_upgrade_buttons[slot].disabled = _locked or not upgrade_reason.is_empty()
		_upgrade_reason_labels[slot].text = upgrade_reason

	# 技能库。
	_rebuild_skill_library(profile)

	# 学习新技能：学会后加入技能库。
	_rebuild_learn_skill_options(profile)
	_ensure_learn_skill_selection()
	var skill_option_index := _learn_skill_ids.find(_learn_skill_id)
	if skill_option_index >= 0:
		_learn_skill_option.select(skill_option_index)
	_learn_skill_option.disabled = _locked or _learn_skill_ids.is_empty()
	_learn_preview.text = _describe_learn_preview()
	var learn_reason := ""
	if not _learn_skill_ids.is_empty():
		learn_reason = _run.get_learn_skill_block_reason(profile.id, _learn_skill_id, _skill_table)
	_learn_button.text = "花费 %d 奖金学习" % RunState.LEARN_SKILL_COST
	_learn_button.disabled = _locked or _learn_skill_ids.is_empty() or not learn_reason.is_empty()
	_learn_reason.text = learn_reason


func _rebuild_roster() -> void:
	for child in _roster_list.get_children():
		_roster_list.remove_child(child)
		child.queue_free()
	if _run == null:
		return
	for profile in _run.roster:
		if profile == null:
			continue
		var row_button := Button.new()
		row_button.toggle_mode = true
		row_button.button_group = _roster_group
		row_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row_button.custom_minimum_size = Vector2(0, 44)
		row_button.clip_text = true
		row_button.disabled = _locked
		var identity := "玩家" if profile.is_user else "队友"
		row_button.text = "%s · Lv.%d · %s\n%s ｜ %s" % [
			profile.display_name,
			profile.level,
			identity,
			_get_lineup_position_text(profile.id),
			_describe_profile_skills(profile),
		]
		row_button.pressed.connect(_on_roster_selected.bind(profile.id))
		if profile.id == _selected_profile_id:
			row_button.set_pressed_no_signal(true)
		_roster_list.add_child(row_button)


func _refresh_schedule_panel() -> void:
	_clear_rounds()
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
	if _locked:
		_action_button.disabled = true
	elif tournament.is_finished:
		_action_button.text = "开始新赛事"
		_action_button.disabled = false
	else:
		_action_button.text = "进入%s准备" % tournament.get_current_round_name()
		_action_button.disabled = tournament.current_round < 0


func _clear_rounds() -> void:
	for child in _rounds_box.get_children():
		_rounds_box.remove_child(child)
		child.queue_free()


func _build_round_column(round_index: int) -> Control:
	var tournament := _run.tournament
	var column := PanelContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_theme_stylebox_override("panel", _make_box(COLOR_COLUMN_BG, COLOR_COLUMN_BORDER))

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
	return column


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
	rows.add_child(_build_team_row(slot_a, winner_slot))
	rows.add_child(_build_team_row(slot_b, winner_slot))
	return panel


func _build_team_row(slot: int, winner_slot: int) -> Control:
	var tournament := _run.tournament
	if slot < 0 or slot >= tournament.entrants.size():
		var placeholder := _make_label("待定", 11, COLOR_DIM)
		placeholder.size_flags_vertical = Control.SIZE_EXPAND_FILL
		return placeholder

	var label_text := ""
	if slot == winner_slot:
		label_text = "✓ "
	if tournament.entrants[slot].is_player:
		label_text += "◆ "
	label_text += tournament.get_entrant_label(slot)

	var button := Button.new()
	button.text = label_text
	button.tooltip_text = tournament.get_entrant_label(slot)
	button.toggle_mode = true
	button.button_group = _entrant_group
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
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
	return button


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
		for profile in _run.roster:
			if profile == null:
				continue
			var identity := "玩家" if profile.is_user else "队友"
			lines.append("【%s】%s · Lv.%d ｜ %s" % [
				identity,
				profile.display_name,
				profile.level,
				_get_lineup_position_text(profile.id),
			])
			lines.append("  速度 %s ｜ 攻击 %s ｜ 技能：%s" % [
				_format_number(profile.move_speed),
				_format_number(profile.attack_power),
				_describe_profile_skills(profile),
			])
		_team_info_label.text = "\n".join(lines)
		return

	var title := "%s（%d号种子）" % [entrant.display_name, entrant.seed]
	if tournament.get_player_opponent_slot() == _selected_entrant_slot:
		title += " ｜ 本轮对手"
	_team_info_title.text = title
	if entrant.team == null:
		_team_info_label.text = "该队伍信息暂不可用。"
		return
	var opponent_lines := PackedStringArray()
	for character_id in entrant.team.character_ids:
		var template: CharacterTemplate = (
			_character_table.get_by_id(character_id) if _character_table != null else null
		)
		if template == null:
			opponent_lines.append("未知角色（%s）" % String(character_id))
			continue
		var tag_text := String(template.tag)
		var heading := "【%s】%s" % [tag_text, template.name] if not tag_text.is_empty() else "【角色】%s" % template.name
		opponent_lines.append(heading)
		if not template.description.is_empty():
			opponent_lines.append("  %s" % template.description)
		opponent_lines.append("  速度 %s ｜ 攻击 %s ｜ 体型 %s" % [
			_format_number(template.move_speed),
			_format_number(template.attack_power),
			_format_number(template.body_scale),
		])
		var skill_names := PackedStringArray()
		for skill_id in template.skill_ids:
			skill_names.append("空" if skill_id == &"" else _get_skill_name(skill_id))
		opponent_lines.append("  技能：%s" % " / ".join(skill_names))
	_team_info_label.text = "\n".join(opponent_lines)


func _describe_profile_skills(profile: UnitProfile) -> String:
	var skill_names := PackedStringArray()
	for skill_id in profile.skill_ids:
		skill_names.append("空" if skill_id == &"" else _get_skill_name(skill_id))
	return " / ".join(skill_names)


func _describe_learn_preview() -> String:
	if _learn_skill_ids.is_empty() or _skill_table == null:
		return "已学会全部技能。"
	var skill := _skill_table.get_by_id(_learn_skill_id)
	if skill == null:
		return ""
	var lines := PackedStringArray()
	var header := "冷却 %s 秒" % _format_number(skill.cooldown)
	var tag_text := skill.get_tags_text()
	if not tag_text.is_empty():
		header += " ｜ 词条：%s" % tag_text
	lines.append(header)
	if not skill.description.is_empty():
		lines.append(skill.description)
	return "\n".join(lines)


## 更新详情顶部的首字头像：玩家为绿色、队友为蓝色；无队员时显示问号。
func _update_detail_avatar(profile: UnitProfile) -> void:
	var initial := "?"
	var bg_color := COLOR_COLUMN_BORDER
	if profile != null:
		var first := profile.display_name.substr(0, 1)
		if not first.is_empty():
			initial = first
		bg_color = COLOR_AVATAR_USER if profile.is_user else COLOR_AVATAR_TEAMMATE
	_detail_avatar.text = initial
	var box := StyleBoxFlat.new()
	box.bg_color = bg_color
	box.set_corner_radius_all(6)
	_detail_avatar.add_theme_stylebox_override("normal", box)


## 重建技能库列表：列出队员已学会的全部技能，已装备的技能附带标记。
func _rebuild_skill_library(profile: UnitProfile) -> void:
	for child in _library_list.get_children():
		_library_list.remove_child(child)
		child.queue_free()
	if profile == null:
		return
	var has_skill := false
	for skill_id in profile.learned_skill_ids:
		if skill_id == &"":
			continue
		has_skill = true
		var handle := SkillDragHandle.new()
		handle.host = self
		handle.skill_id = skill_id
		handle.custom_minimum_size = Vector2(0, 32)
		handle.mouse_filter = Control.MOUSE_FILTER_STOP
		handle.mouse_default_cursor_shape = Control.CURSOR_DRAG
		handle.add_theme_stylebox_override("panel", _make_box(COLOR_PANEL_BG, COLOR_PANEL_BORDER))
		_library_list.add_child(handle)
		var row_margin := _make_margin(5)
		row_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		handle.add_child(row_margin)
		var row_content := HBoxContainer.new()
		row_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row_content.add_theme_constant_override("separation", 8)
		row_margin.add_child(row_content)
		var name_label := _make_label(_get_skill_name(skill_id), 13, COLOR_TEXT)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_content.add_child(name_label)
		if profile.skill_ids.has(skill_id):
			row_content.add_child(_make_label("已装备", 12, COLOR_OK))
	if not has_skill:
		_library_list.add_child(_make_label("技能库为空", 13, COLOR_DIM))


## 拖拽宿主：从技能栏开始拖拽时返回拖拽数据。
func _begin_slot_drag(slot: int) -> Variant:
	if _run == null or _locked:
		return null
	var profile := _get_selected_profile()
	if profile == null or slot < 0 or slot >= profile.skill_ids.size():
		return null
	var skill_id: StringName = profile.skill_ids[slot]
	if skill_id == &"" or not profile.learned_skill_ids.has(skill_id):
		return null
	return {"kind": &"meta_skill", "skill_id": skill_id, "from_slot": slot}


## 拖拽宿主：从技能库开始拖拽时返回拖拽数据。
func _begin_skill_drag(skill_id: StringName, from_slot: int) -> Variant:
	if _run == null or _locked:
		return null
	var profile := _get_selected_profile()
	if profile == null:
		return null
	if skill_id == &"" or not profile.learned_skill_ids.has(skill_id):
		return null
	return {"kind": &"meta_skill", "skill_id": skill_id, "from_slot": from_slot}


## 构建跟随鼠标的技能拖拽预览控件。
func _build_skill_drag_preview(skill_id: StringName) -> Control:
	var preview := PanelContainer.new()
	preview.add_theme_stylebox_override("panel", _make_box(COLOR_PANEL_BG, COLOR_PLAYER_MATCH_BORDER))
	var preview_margin := _make_margin(6)
	preview.add_child(preview_margin)
	preview_margin.add_child(_make_label(_get_skill_name(skill_id), 13, COLOR_TITLE))
	return preview


## 技能能否放入指定技能栏：必须来自已学会的技能，且不是拖回原栏或已在目标栏的技能。
func _can_drop_skill_on_slot(slot: int, data: Variant) -> bool:
	if _run == null or _locked or not (data is Dictionary):
		return false
	var dict: Dictionary = data
	if dict.get("kind", &"") != &"meta_skill":
		return false
	var skill_id := StringName(String(dict.get("skill_id", "")))
	if int(dict.get("from_slot", -1)) == slot:
		return false
	var profile := _get_selected_profile()
	if profile == null or slot < 0 or slot >= profile.skill_ids.size():
		return false
	if skill_id == &"" or not profile.learned_skill_ids.has(skill_id):
		return false
	return profile.skill_ids[slot] != skill_id


## 技能能否放回技能库：只能从已装备的技能栏拖出。
func _can_drop_skill_on_library(data: Variant) -> bool:
	if _run == null or _locked or not (data is Dictionary):
		return false
	var dict: Dictionary = data
	if dict.get("kind", &"") != &"meta_skill":
		return false
	var profile := _get_selected_profile()
	if profile == null:
		return false
	var from_slot := int(dict.get("from_slot", -1))
	return from_slot >= 0 and from_slot < profile.skill_ids.size()


## 把拖拽的技能放入技能栏：空目标栏直接装备或移动，已有技能的栏位与来源栏交换。
func _drop_skill_on_slot(slot: int, data: Variant) -> void:
	if not _can_drop_skill_on_slot(slot, data):
		return
	var dict: Dictionary = data
	var skill_id := StringName(String(dict.get("skill_id", "")))
	var from_slot := int(dict.get("from_slot", -1))
	var profile := _get_selected_profile()
	if profile == null:
		return
	var profile_name := profile.display_name
	var skill_name := _get_skill_name(skill_id)
	var existing_slot := profile.skill_ids.find(skill_id)
	var target_empty: bool = profile.skill_ids[slot] == &""
	var blocked := _run.get_equip_skill_block_reason(profile.id, skill_id, slot)
	if not blocked.is_empty():
		_set_feedback(blocked, false)
		_refresh()
		return
	if _run.train_equip_skill(profile.id, skill_id, slot):
		if existing_slot >= 0 and existing_slot != slot and target_empty:
			_set_feedback(
				"%s 把 %s 移到技能栏 %d。" % [profile_name, skill_name, slot + 1], true
			)
		elif existing_slot >= 0 and existing_slot != slot:
			_set_feedback(
				"%s 交换了技能栏 %d 与技能栏 %d。" % [profile_name, existing_slot + 1, slot + 1], true
			)
		else:
			_set_feedback(
				"%s 装备了 %s 到技能栏 %d。" % [profile_name, skill_name, slot + 1], true
			)
	else:
		_set_feedback(_run.get_equip_skill_block_reason(profile.id, skill_id, slot), false)
	_refresh()


## 把技能栏中的技能拖回技能库：卸下该技能并清零该栏强化等级。
func _drop_skill_on_library(data: Variant) -> void:
	if not _can_drop_skill_on_library(data):
		return
	var dict: Dictionary = data
	var from_slot := int(dict.get("from_slot", -1))
	var profile := _get_selected_profile()
	if profile == null:
		return
	var profile_name := profile.display_name
	var skill_name := _get_skill_name(profile.skill_ids[from_slot])
	var blocked := _run.get_unequip_skill_block_reason(profile.id, from_slot)
	if not blocked.is_empty():
		_set_feedback(blocked, false)
		_refresh()
		return
	if _run.train_unequip_skill(profile.id, from_slot):
		_set_feedback("%s 卸下了 %s。" % [profile_name, skill_name], true)
	else:
		_set_feedback(_run.get_unequip_skill_block_reason(profile.id, from_slot), false)
	_refresh()


func _get_enhancement_reduction(enhancement_level: int) -> float:
	return clampf(
		UnitProfile.SKILL_ENHANCEMENT_COOLDOWN_REDUCTION_PER_LEVEL
		* float(maxi(enhancement_level, 0)),
		0.0,
		0.9,
	)


func _get_selected_profile() -> UnitProfile:
	if _run == null or _selected_profile_id == &"":
		return null
	return _run.get_profile_by_id(_selected_profile_id)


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


## 按队员已学会的技能重建可学习技能选项；已学会的技能不再列出（D-179）。
func _rebuild_learn_skill_options(profile: UnitProfile) -> void:
	_learn_skill_ids.clear()
	_learn_skill_option.clear()
	if profile == null or _skill_table == null:
		_learn_skill_option.add_item("无可学习技能")
		return
	for skill in _skill_table.skills:
		if skill == null or skill.id == &"":
			continue
		if profile.learned_skill_ids.has(skill.id):
			continue
		_learn_skill_ids.append(skill.id)
		_learn_skill_option.add_item(skill.name if not skill.name.is_empty() else String(skill.id))
	if _learn_skill_ids.is_empty():
		_learn_skill_option.add_item("无可学习技能")


func _ensure_learn_skill_selection() -> void:
	if _learn_skill_ids.is_empty():
		_learn_skill_id = &""
		return
	if not _learn_skill_ids.has(_learn_skill_id):
		_learn_skill_id = _learn_skill_ids[0]


func _format_number(value: float) -> String:
	var rounded := roundf(value)
	if is_equal_approx(value, rounded):
		return str(int(rounded))
	return "%.1f" % value


func _add_spacer(box: VBoxContainer, stretch: int) -> void:
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.size_flags_stretch_ratio = float(stretch)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(spacer)


func _set_feedback(text: String, ok: bool) -> void:
	_feedback_text = text
	_feedback_ok = ok


func _clear_feedback() -> void:
	_feedback_text = ""


func _on_tab_pressed(panel: StringName) -> void:
	if _locked:
		return
	_active_panel = panel
	_clear_feedback()
	_refresh()


func _on_roster_selected(profile_id: StringName) -> void:
	if _locked:
		return
	_selected_profile_id = profile_id
	_clear_feedback()
	_refresh()


func _on_learn_skill_selected(index: int) -> void:
	if _locked:
		return
	if index < 0 or index >= _learn_skill_ids.size():
		return
	_learn_skill_id = _learn_skill_ids[index]
	_clear_feedback()
	_refresh()


func _on_level_up_pressed() -> void:
	if _run == null or _locked:
		return
	var profile := _get_selected_profile()
	if profile == null:
		return
	var profile_name := profile.display_name
	var cost := _run.get_level_up_cost(profile.id)
	if _run.train_level_up(profile.id):
		_set_feedback(
			"%s 锻炼升级成功：Lv.%d，花费 %d 奖金。" % [profile_name, profile.level, cost], true
		)
	else:
		_set_feedback(_run.get_level_up_block_reason(profile.id), false)
	_refresh()


func _on_learn_pressed() -> void:
	if _run == null or _locked:
		return
	var profile := _get_selected_profile()
	if profile == null:
		return
	var profile_name := profile.display_name
	var skill_id := _learn_skill_id
	var skill_name := _get_skill_name(skill_id)
	if _run.train_learn_skill(profile.id, skill_id, _skill_table):
		_set_feedback(
			"%s 学会了 %s，已加入技能库，花费 %d 奖金。" % [
				profile_name, skill_name, RunState.LEARN_SKILL_COST
			],
			true,
		)
	else:
		_set_feedback(
			_run.get_learn_skill_block_reason(profile.id, skill_id, _skill_table), false
		)
	_refresh()


func _on_upgrade_pressed(slot: int) -> void:
	if _run == null or _locked:
		return
	var profile := _get_selected_profile()
	if profile == null:
		return
	var profile_name := profile.display_name
	var skill_name := (
		_get_skill_name(profile.skill_ids[slot]) if slot < profile.skill_ids.size() else "技能"
	)
	var cost := _run.get_skill_upgrade_cost(profile.id, slot)
	if _run.train_upgrade_skill(profile.id, slot):
		var new_level: int = (
			profile.skill_enhancement_levels[slot]
			if slot < profile.skill_enhancement_levels.size()
			else 0
		)
		_set_feedback(
			"%s 的 %s 强化至 +%d，花费 %d 奖金。" % [profile_name, skill_name, new_level, cost],
			true,
		)
	else:
		_set_feedback(_run.get_skill_upgrade_block_reason(profile.id, slot), false)
	_refresh()


func _on_entrant_selected(slot: int) -> void:
	if _locked:
		return
	_selected_entrant_slot = slot
	_clear_feedback()
	_refresh()


func _on_action_pressed() -> void:
	if _locked or _run == null or _run.tournament == null:
		return
	_locked = true
	_refresh()
	if _run.tournament.is_finished:
		new_tournament_requested.emit()
	else:
		start_match_requested.emit()


## 技能库条目：可拖拽到技能栏装备，也作为技能库的放置目标接收从技能栏拖回的技能。
class SkillDragHandle extends PanelContainer:
	var host: Control
	var skill_id: StringName = &""

	func _get_drag_data(_at_position: Vector2) -> Variant:
		if host == null:
			return null
		var data: Variant = host.call("_begin_skill_drag", skill_id, -1)
		if data is Dictionary:
			var preview: Control = host.call("_build_skill_drag_preview", skill_id)
			if preview != null:
				set_drag_preview(preview)
		return data

	func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
		if host == null:
			return false
		return bool(host.call("_can_drop_skill_on_library", data))

	func _drop_data(_at_position: Vector2, data: Variant) -> void:
		if host == null:
			return
		host.call("_drop_skill_on_library", data)


## 技能栏放置区：已装备的技能可拖出，也可接收从技能库或另一技能栏拖来的技能。
class SkillSlotDrop extends PanelContainer:
	var host: Control
	var slot: int = 0

	func _get_drag_data(_at_position: Vector2) -> Variant:
		if host == null:
			return null
		var data: Variant = host.call("_begin_slot_drag", slot)
		if data is Dictionary:
			var preview: Control = host.call(
				"_build_skill_drag_preview", StringName(String(data.get("skill_id", "")))
			)
			if preview != null:
				set_drag_preview(preview)
		return data

	func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
		if host == null:
			return false
		return bool(host.call("_can_drop_skill_on_slot", slot, data))

	func _drop_data(_at_position: Vector2, data: Variant) -> void:
		if host == null:
			return
		host.call("_drop_skill_on_slot", slot, data)


## 技能库放置区：接收从技能栏拖回的技能并卸下。
class SkillLibraryDrop extends PanelContainer:
	var host: Control

	func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
		if host == null:
			return false
		return bool(host.call("_can_drop_skill_on_library", data))

	func _drop_data(_at_position: Vector2, data: Variant) -> void:
		if host == null:
			return
		host.call("_drop_skill_on_library", data)
