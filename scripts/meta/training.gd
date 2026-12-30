extends Control

## 基地“升级”子界面（原训练）：左侧为队伍全部队员的头像列表，左下角为返回按钮；
## 中间为选中队员的 3D 角色正面站立预览；右侧为选中队员详情与现有训练操作。
## 等级行提供经验条、升级按钮与递增奖金费用；升级成长按 D-211 计算。
## 提供两个技能栏与技能库的拖拽装备/卸下/交换、学习新技能（种子固定的下一个技能）与强化技能。
## 只通过 RunState 接口读写状态，不缓存金币与阵容副本，每次操作后重新从 Run 读取并刷新。

signal back_requested
signal run_changed

const COLOR_TITLE := Color(0.95, 0.97, 1.0, 1.0)
const COLOR_TEXT := Color(0.88, 0.92, 0.98, 1.0)
const COLOR_DIM := Color(0.58, 0.65, 0.76, 1.0)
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

## 详情面板像素九宫格试点：测试占位贴图路径与源图切边（源图像素）；正式美术就位后替换资源或路径。
const DETAIL_PANEL_TEXTURE_PATH := "res://assets/ui/panels/test_panel.png"
const DETAIL_PANEL_SLICE_MARGIN := 8.0

var _run: RunState
var _character_table: CharacterTable
var _skill_table: SkillTable

## 以下均为界面本地选择状态，不保存任何 Run 数据副本。
var _selected_profile_id: StringName = &""
var _learn_skill_id: StringName = &""
var _feedback_text: String = ""
var _feedback_ok: bool = true

var _feedback_label: Label
var _roster_list: VBoxContainer
var _roster_group: ButtonGroup
var _back_button: Button
var _character_preview: CharacterPreview

var _detail_avatar: Label
var _detail_name: Label
var _detail_profession: Label
var _detail_level: Label
var _detail_experience_bar: ProgressBar
var _level_up_button: Button
var _level_up_cost: Label
var _detail_stats: Label
var _detail_description_section: VBoxContainer
var _detail_description: Label
var _slot_name_labels: Array[Label] = []
var _slot_enhance_labels: Array[Label] = []
var _slot_drop_nodes: Array[PanelContainer] = []
var _upgrade_buttons: Array[Button] = []
var _upgrade_reason_labels: Array[Label] = []
var _training_scroll: ScrollContainer
var _detail_section: VBoxContainer
var _skill_card: SkillCard
var _detail_actions: HBoxContainer
var _detail_reason: Label
var _library_list: VBoxContainer
var _learn_skill_row: SkillLearnRow
var _learn_skill_label: Label
var _learn_badge_host: HBoxContainer
var _learn_preview: Label
var _learn_next_label: Label
var _learn_button: Button
var _learn_reason: Label
## 技能详情当前查看对象：&"slot"（_detail_slot）、&"library"（_detail_skill_id）或 &"learn"；只影响界面本地状态。
var _detail_kind: StringName = &""
var _detail_slot: int = 0
var _detail_skill_id: StringName = &""

## 头像行及其内部边距/内容容器；按钮本身不是容器，需要显式同步最小尺寸。
var _member_row_layouts: Array[Dictionary] = []
func _ready() -> void:
	_build_ui()


## 由基地在打开训练子界面时调用；只保存 Run 与只读表的引用，界面数据每次都从 Run 重新读取。
func show_run(run: RunState, character_table: CharacterTable, skill_table: SkillTable) -> void:
	_run = run
	_character_table = character_table
	_skill_table = skill_table
	_feedback_text = ""
	_learn_skill_id = &""
	_selected_profile_id = &""
	_detail_kind = &""
	_detail_slot = 0
	_detail_skill_id = &""
	if _run != null and not _run.roster.is_empty():
		_selected_profile_id = _run.roster[0].id
	_refresh()


func _build_ui() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 6)
	add_child(root)

	_feedback_label = _make_label("", 13, COLOR_OK)
	_feedback_label.custom_minimum_size = Vector2(0, 18)
	_feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_feedback_label)

	var columns := HBoxContainer.new()
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 10)
	root.add_child(columns)

	columns.add_child(_build_roster_panel())
	columns.add_child(_build_preview_panel())
	columns.add_child(_build_detail_panel())

	resized.connect(_on_root_resized)


## 左栏：全体队员头像列表，底部左下角为返回按钮。
func _build_roster_panel() -> Control:
	# 外层 Control 固定左栏对 HBox 的最小宽度；名单内容与滚动条变化只在内部重排。
	var roster_slot := Control.new()
	roster_slot.custom_minimum_size = Vector2(210, 0)
	roster_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var roster_panel := PanelContainer.new()
	roster_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	roster_panel.add_theme_stylebox_override("panel", _make_box(COLOR_COLUMN_BG, COLOR_COLUMN_BORDER))
	roster_slot.add_child(roster_panel)

	var roster_margin := _make_margin(8)
	roster_panel.add_child(roster_margin)

	var roster_column := VBoxContainer.new()
	roster_column.add_theme_constant_override("separation", 6)
	roster_margin.add_child(roster_column)

	roster_column.add_child(_make_label("队伍成员", 16, COLOR_TEXT))

	var roster_scroll := ScrollContainer.new()
	roster_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roster_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	roster_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roster_column.add_child(roster_scroll)

	_roster_group = ButtonGroup.new()
	_roster_list = VBoxContainer.new()
	_roster_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roster_list.add_theme_constant_override("separation", 4)
	roster_scroll.add_child(_roster_list)

	_back_button = Button.new()
	_back_button.text = "返回"
	_back_button.custom_minimum_size = Vector2(0, 34)
	_back_button.pressed.connect(_on_back_pressed)
	roster_column.add_child(_back_button)

	return roster_slot


## 中栏：选中队员的 3D 角色正面站立预览。
func _build_preview_panel() -> Control:
	var preview_panel := PanelContainer.new()
	preview_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_panel.add_theme_stylebox_override("panel", _make_box(COLOR_COLUMN_BG, COLOR_COLUMN_BORDER))

	var preview_margin := _make_margin(8)
	preview_panel.add_child(preview_margin)

	_character_preview = CharacterPreview.new()
	_character_preview.name = "CharacterPreview"
	_character_preview.model_scale = 2.0 / 3.0
	_character_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_character_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_margin.add_child(_character_preview)
	return preview_panel


## 右栏：选中队员详情与训练操作（隐藏锻炼升级入口）。
func _build_detail_panel() -> Control:
	# 固定右栏对外的最小宽度；内部技能文本和按钮文案变化不会挤压中央预览。
	var detail_slot := Control.new()
	detail_slot.custom_minimum_size = Vector2(380, 0)
	detail_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var detail_panel := PanelContainer.new()
	detail_panel.clip_contents = true
	detail_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 详情面板试点像素九宫格：贴图缺失时回退原 StyleBoxFlat；内容边距沿用回退样式，布局不变。
	detail_panel.add_theme_stylebox_override("panel", PixelPanelStyleBox.create_or_fallback(
		detail_panel,
		DETAIL_PANEL_TEXTURE_PATH,
		DETAIL_PANEL_SLICE_MARGIN,
		_make_box(COLOR_PANEL_BG, COLOR_PANEL_BORDER)
	))
	detail_slot.add_child(detail_panel)

	var detail_margin := _make_margin(10)
	# 面板贴图控件使用 Nearest 过滤；内容根节点保持线性，避免文字继承最近邻。
	detail_margin.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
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
	var name_row := HBoxContainer.new()
	name_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_theme_constant_override("separation", 6)
	header_row.add_child(name_row)
	_detail_name = _make_label("", 22, COLOR_TITLE)
	_detail_name.size_flags_horizontal = Control.SIZE_FILL
	_detail_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_detail_name.clip_text = true
	_detail_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_row.add_child(_detail_name)
	_detail_profession = _make_label("", 12, COLOR_DIM)
	_detail_profession.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_row.add_child(_detail_profession)
	var name_spacer := Control.new()
	name_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_row.add_child(name_spacer)

	# 第二行：等级与经验数值、经验条、升级按钮及当前等级的递增费用。
	var experience_row := HBoxContainer.new()
	experience_row.add_theme_constant_override("separation", 6)
	detail.add_child(experience_row)
	_detail_level = _make_label("", 13, COLOR_TEXT)
	_detail_level.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	experience_row.add_child(_detail_level)
	_detail_experience_bar = ProgressBar.new()
	_detail_experience_bar.min_value = 0.0
	_detail_experience_bar.max_value = 1.0
	_detail_experience_bar.value = 0.0
	_detail_experience_bar.show_percentage = false
	_detail_experience_bar.custom_minimum_size = Vector2(70, 24)
	_detail_experience_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	experience_row.add_child(_detail_experience_bar)
	_level_up_button = Button.new()
	_level_up_button.text = "升级"
	_level_up_button.custom_minimum_size = Vector2(48, 28)
	_level_up_button.pressed.connect(_on_level_up_pressed)
	experience_row.add_child(_level_up_button)
	_level_up_cost = _make_label("", 12, COLOR_PLAYER)
	_level_up_cost.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	experience_row.add_child(_level_up_cost)

	# 再下面：速度、力量、稳定（稳定显示最大生命值）。
	_detail_stats = _make_label("", 14, COLOR_TEXT)
	_detail_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(_detail_stats)

	_detail_description_section = VBoxContainer.new()
	_detail_description_section.add_theme_constant_override("separation", 2)
	detail.add_child(_detail_description_section)
	_detail_description_section.add_child(_make_label("角色简介", 15, COLOR_PLAYER))
	_detail_description = _make_label("", 13, COLOR_DIM)
	_detail_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_description_section.add_child(_detail_description)

	var separator := HSeparator.new()
	detail.add_child(separator)

	_training_scroll = ScrollContainer.new()
	_training_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_training_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail.add_child(_training_scroll)

	var training := VBoxContainer.new()
	training.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	training.add_theme_constant_override("separation", 8)
	_training_scroll.add_child(training)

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
		_slot_drop_nodes.append(slot_drop)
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

	# 技能详情：点击技能栏、技能库条目或可学习技能后，在此显示完整数值、词条释义与可执行操作。
	_detail_section = VBoxContainer.new()
	_detail_section.add_theme_constant_override("separation", 4)
	training.add_child(_detail_section)
	_detail_section.add_child(_make_label("技能详情", 15, COLOR_PLAYER))
	var detail_host := PanelContainer.new()
	detail_host.add_theme_stylebox_override("panel", _make_box(COLOR_PANEL_BG, COLOR_PANEL_BORDER))
	_detail_section.add_child(detail_host)
	var detail_card_margin := _make_margin(8)
	detail_host.add_child(detail_card_margin)
	var detail_column := VBoxContainer.new()
	detail_column.add_theme_constant_override("separation", 6)
	detail_card_margin.add_child(detail_column)
	_skill_card = SkillCard.new(12)
	detail_column.add_child(_skill_card)
	_detail_actions = HBoxContainer.new()
	_detail_actions.add_theme_constant_override("separation", 6)
	detail_column.add_child(_detail_actions)
	_detail_reason = _make_label("", 12, COLOR_WARN)
	_detail_reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_column.add_child(_detail_reason)

	# 技能库：列出已学会的全部技能，点击查看详情并装备，也可拖到技能栏；技能栏中的技能可拖回此处卸下。
	var library_section := VBoxContainer.new()
	library_section.add_theme_constant_override("separation", 4)
	training.add_child(library_section)
	library_section.add_child(_make_label("技能库（点击查看与装备，也可拖拽到上方栏位）", 15, COLOR_PLAYER))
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

	# 学习新技能：每个角色的下一个技能由 Run 种子固定决定，这里只读展示（D-211）。
	var learn_section := VBoxContainer.new()
	learn_section.add_theme_constant_override("separation", 3)
	training.add_child(learn_section)
	learn_section.add_child(_make_label("学习新技能", 15, COLOR_PLAYER))
	_learn_skill_row = SkillLearnRow.new()
	_learn_skill_row.host = self
	_learn_skill_row.mouse_filter = Control.MOUSE_FILTER_STOP
	_learn_skill_row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_learn_skill_row.add_theme_stylebox_override(
		"panel", _make_box(COLOR_PANEL_BG, COLOR_PANEL_BORDER)
	)
	learn_section.add_child(_learn_skill_row)
	var learn_margin := _make_margin(6)
	learn_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_learn_skill_row.add_child(learn_margin)
	var learn_content := HBoxContainer.new()
	learn_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	learn_content.add_theme_constant_override("separation", 8)
	learn_margin.add_child(learn_content)
	_learn_skill_label = _make_label("", 14, COLOR_TEXT)
	_learn_skill_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_learn_skill_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_learn_skill_label.clip_text = true
	learn_content.add_child(_learn_skill_label)
	_learn_badge_host = HBoxContainer.new()
	_learn_badge_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_learn_badge_host.add_theme_constant_override("separation", 0)
	learn_content.add_child(_learn_badge_host)
	_learn_preview = _make_label("", 12, COLOR_DIM)
	_learn_preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	learn_section.add_child(_learn_preview)
	_learn_next_label = _make_label("", 12, COLOR_DIM)
	_learn_next_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	learn_section.add_child(_learn_next_label)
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

	return detail_slot


func _on_root_resized() -> void:
	call_deferred("_fit_member_rows")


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
	if _roster_list == null:
		return
	if _run != null and _run.get_profile_by_id(_selected_profile_id) == null:
		_selected_profile_id = _run.roster[0].id if not _run.roster.is_empty() else &""
	_rebuild_roster()
	var profile := _get_selected_profile()
	_character_preview.show_profile(profile)
	_refresh_feedback()
	if profile == null:
		_update_detail_avatar(null)
		_detail_name.text = "暂无队员"
		_detail_name.add_theme_color_override("font_color", COLOR_TITLE)
		_detail_profession.text = ""
		_detail_profession.visible = false
		_detail_level.text = ""
		_detail_experience_bar.visible = false
		_level_up_button.disabled = true
		_level_up_button.tooltip_text = ""
		_level_up_cost.text = ""
		_detail_stats.text = ""
		_detail_description_section.visible = false
		_detail_description.text = ""
		for slot in range(_upgrade_buttons.size()):
			_slot_name_labels[slot].text = "技能栏 %d 空" % (slot + 1)
			_slot_enhance_labels[slot].text = "未装备"
			_upgrade_buttons[slot].text = "强化"
			_upgrade_buttons[slot].disabled = true
			_upgrade_reason_labels[slot].text = ""
		_rebuild_skill_library(null)
		_learn_skill_id = &""
		_learn_skill_label.text = "无可学习技能"
		_learn_preview.text = ""
		_clear_learn_badge()
		_learn_next_label.text = ""
		_learn_button.text = "学习"
		_learn_button.disabled = true
		_learn_reason.text = ""
		_detail_section.visible = false
		return

	_normalize_detail_selection(profile)
	_update_detail_avatar(profile)
	_detail_name.text = profile.display_name
	_detail_name.add_theme_color_override("font_color", COLOR_PLAYER if profile.is_user else COLOR_TITLE)
	var profession := String(profile.tag).strip_edges()
	_detail_profession.text = profession
	_detail_profession.visible = not profession.is_empty()
	var experience_to_next := profile.get_experience_to_next_level()
	_detail_level.text = "Lv.%d  %d/%d" % [
		profile.level,
		profile.experience,
		experience_to_next,
	]
	_detail_experience_bar.visible = true
	_detail_experience_bar.max_value = float(maxi(experience_to_next, 1))
	_detail_experience_bar.value = float(clampi(profile.experience, 0, experience_to_next))
	var level_up_cost := _run.get_level_up_cost(profile.id)
	_level_up_cost.text = "%d 奖金" % level_up_cost if level_up_cost >= 0 else ""
	var level_up_block := _run.get_level_up_block_reason(profile.id)
	_level_up_button.disabled = not level_up_block.is_empty()
	_level_up_button.tooltip_text = level_up_block
	_detail_stats.text = "速度 %s    力量 %s    稳定 %s" % [
		_format_number(profile.move_speed),
		_format_number(profile.attack_power),
		_format_number(profile.max_health),
	]
	var template := _character_table.get_by_id(profile.preset_id) if _character_table != null else null
	var description := template.description.strip_edges() if template != null else ""
	_detail_description_section.visible = true
	_detail_description.text = description if not description.is_empty() else "暂无简介"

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
		var skill_level := UnitProfile.get_skill_display_level(enhancement_level)
		var slot_skill := _skill_table.get_by_id(skill_id) if _skill_table != null else null
		var rarity_text := (
			" · %s" % slot_skill.get_rarity_name() if slot_skill != null else ""
		)
		_slot_name_labels[slot].text = "技能栏 %d  %s%s" % [
			slot + 1, _get_skill_name(skill_id), rarity_text
		]
		_slot_enhance_labels[slot].text = "技能等级 %d/%d    %s" % [
			skill_level,
			UnitProfile.SKILL_MAX_LEVEL,
			SkillInfo.get_next_enhancement_text(slot_skill, profile, enhancement_level),
		]
		var upgrade_cost := _run.get_skill_upgrade_cost(profile.id, slot)
		_upgrade_buttons[slot].text = (
			"花费 %d 奖金强化" % upgrade_cost if upgrade_cost >= 0 else "强化"
		)
		var upgrade_reason := _run.get_skill_upgrade_block_reason(profile.id, slot)
		_upgrade_buttons[slot].disabled = not upgrade_reason.is_empty()
		_upgrade_reason_labels[slot].text = upgrade_reason

	# 技能库。
	_rebuild_skill_library(profile)

	# 学习新技能：下一个可学技能由 Run 种子固定决定，不能自选（D-211）。
	_learn_skill_id = _run.get_next_learnable_skill(profile.id, _skill_table)
	_learn_skill_label.text = (
		_get_skill_name(_learn_skill_id) if _learn_skill_id != &"" else "无可学习技能"
	)
	_refresh_learn_badge()
	_learn_preview.text = _describe_learn_preview()
	_refresh_upcoming_learnable(profile)
	var learn_reason := ""
	if _learn_skill_id != &"":
		learn_reason = _run.get_learn_skill_block_reason(profile.id, _learn_skill_id, _skill_table)
	_learn_button.text = "花费 %d 奖金学习" % RunState.LEARN_SKILL_COST
	_learn_button.disabled = _learn_skill_id == &"" or not learn_reason.is_empty()
	_learn_reason.text = learn_reason
	_refresh_selection_highlights()
	_refresh_skill_detail(profile)


func _refresh_feedback() -> void:
	_feedback_label.text = _feedback_text
	_feedback_label.add_theme_color_override(
		"font_color", COLOR_OK if _feedback_ok else COLOR_WARN
	)


## 左栏：建立“头像 + 名字”的队员行，顺序与 run.roster 一致；名字过长只省略显示，不撑开左栏。
func _rebuild_roster() -> void:
	for child in _roster_list.get_children():
		_roster_list.remove_child(child)
		child.queue_free()
	_member_row_layouts.clear()
	if _run == null:
		return
	for profile in _run.roster:
		if profile == null:
			continue
		var avatar_color := COLOR_AVATAR_USER if profile.is_user else COLOR_AVATAR_TEAMMATE
		var row := Button.new()
		row.toggle_mode = true
		row.button_group = _roster_group
		row.focus_mode = Control.FOCUS_NONE
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.custom_minimum_size = Vector2(0, 44)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.clip_contents = true
		row.tooltip_text = profile.display_name
		row.pressed.connect(_on_roster_selected.bind(profile.id))

		var margin := MarginContainer.new()
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_theme_constant_override("margin_left", 8)
		margin.add_theme_constant_override("margin_top", 5)
		margin.add_theme_constant_override("margin_right", 8)
		margin.add_theme_constant_override("margin_bottom", 5)
		row.add_child(margin)
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

		var content := HBoxContainer.new()
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_theme_constant_override("separation", 10)
		margin.add_child(content)

		var template := _character_table.get_by_id(profile.preset_id) if _character_table != null else null
		var portrait: Texture2D = template.get_portrait_texture() if template != null else null
		var initial := profile.display_name.substr(0, 1) if not profile.display_name.is_empty() else "?"
		var avatar := Label.new()
		avatar.text = "" if portrait != null else initial
		avatar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		avatar.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		avatar.custom_minimum_size = Vector2(32, 32)
		avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		avatar.add_theme_font_size_override("font_size", 16)
		avatar.add_theme_color_override("font_color", Color.WHITE)
		var avatar_style := StyleBoxFlat.new()
		avatar_style.bg_color = avatar_color
		avatar_style.set_corner_radius_all(4)
		avatar.add_theme_stylebox_override("normal", avatar_style)
		if portrait != null:
			var portrait_rect := PixelArtTextureRect.new()
			portrait_rect.name = "PortraitTexture"
			avatar.add_child(portrait_rect)
			portrait_rect.set_pixel_texture(portrait)
		content.add_child(avatar)

		# 名字放在独立裁剪框里：名字再长也不会改变行宽或左栏宽度，只会省略显示。
		var name_box := Control.new()
		name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_box.clip_contents = true
		name_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(name_box)

		var name_label := Label.new()
		name_label.text = profile.display_name
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_label.clip_text = true
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_box.add_child(name_label)
		name_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

		_member_row_layouts.append({
			"row": row,
			"margin": margin,
			"content": content,
			"base_height": row.custom_minimum_size.y,
		})
		_roster_list.add_child(row)
		if profile.id == _selected_profile_id:
			row.set_pressed_no_signal(true)
	call_deferred("_fit_member_rows")


## 把每个按钮的最小高度同步为内部内容与边距所需大小；左栏对外宽度保持固定。
func _fit_member_rows() -> void:
	if not is_inside_tree():
		return
	for layout in _member_row_layouts:
		var row := layout["row"] as Button
		var margin := layout["margin"] as MarginContainer
		var content := layout["content"] as HBoxContainer
		if (
			row == null or margin == null or content == null
			or not is_instance_valid(row) or not is_instance_valid(margin)
			or not is_instance_valid(content)
		):
			continue
		var base_height := float(layout["base_height"])
		var required_size := content.get_combined_minimum_size()
		required_size.x += margin.get_theme_constant("margin_left") + margin.get_theme_constant("margin_right")
		required_size.y += margin.get_theme_constant("margin_top") + margin.get_theme_constant("margin_bottom")
		row.custom_minimum_size = Vector2(required_size.x, maxf(base_height, required_size.y))


func _describe_learn_preview() -> String:
	if _learn_skill_id == &"" or _skill_table == null:
		return "已学会全部技能。"
	var skill := _skill_table.get_by_id(_learn_skill_id)
	if skill == null:
		return ""
	return skill.description.strip_edges()


## 学习区徽章：按下一个可学技能的稀有度显示（无可学技能时清空）。
func _refresh_learn_badge() -> void:
	_clear_learn_badge()
	if _learn_skill_id == &"" or _skill_table == null:
		return
	var skill := _skill_table.get_by_id(_learn_skill_id)
	if skill == null:
		return
	_learn_badge_host.add_child(SkillCard.make_rarity_badge(skill, 11))


func _clear_learn_badge() -> void:
	if _learn_badge_host == null:
		return
	for child in _learn_badge_host.get_children():
		_learn_badge_host.remove_child(child)
		child.queue_free()


## 学习区后续预览：只读展示固定顺序里之后最多两个可学技能，帮助玩家规划；不改学习顺序。
func _refresh_upcoming_learnable(profile: UnitProfile) -> void:
	if profile == null or _run == null:
		_learn_next_label.text = ""
		return
	var upcoming := _run.get_upcoming_learnable_skills(profile.id, _skill_table, 2)
	if upcoming.is_empty():
		_learn_next_label.text = ""
		return
	var names := PackedStringArray()
	for skill_id in upcoming:
		names.append(_get_skill_name(skill_id))
	_learn_next_label.text = "之后可学：%s" % "、".join(names)


## 更新详情顶部头像：优先按角色 id 显示贴图，无贴图时显示首字；无队员时显示问号。
func _update_detail_avatar(profile: UnitProfile) -> void:
	var initial := "?"
	var bg_color := COLOR_COLUMN_BORDER
	var portrait: Texture2D = null
	if profile != null:
		var first := profile.display_name.substr(0, 1)
		if not first.is_empty():
			initial = first
		bg_color = COLOR_AVATAR_USER if profile.is_user else COLOR_AVATAR_TEAMMATE
		if _character_table != null:
			var template := _character_table.get_by_id(profile.preset_id)
			if template != null:
				portrait = template.get_portrait_texture()

	var portrait_rect := _detail_avatar.get_node_or_null("PortraitTexture") as PixelArtTextureRect
	if portrait_rect == null:
		portrait_rect = PixelArtTextureRect.new()
		portrait_rect.name = "PortraitTexture"
		portrait_rect.visible = false
		_detail_avatar.add_child(portrait_rect)
	portrait_rect.set_pixel_texture(portrait)
	_detail_avatar.text = "" if portrait != null else initial
	var box := StyleBoxFlat.new()
	box.bg_color = bg_color
	box.set_corner_radius_all(6)
	_detail_avatar.add_theme_stylebox_override("normal", box)


## 重建技能库列表：列出队员已学会的全部技能，显示稀有度与已装备栏位；点击查看详情并装备，也可拖拽。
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
		var skill := _skill_table.get_by_id(skill_id) if _skill_table != null else null
		var selected := _detail_kind == &"library" and _detail_skill_id == skill_id
		var handle := SkillDragHandle.new()
		handle.host = self
		handle.skill_id = skill_id
		handle.custom_minimum_size = Vector2(0, 32)
		handle.mouse_filter = Control.MOUSE_FILTER_STOP
		handle.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		handle.add_theme_stylebox_override(
			"panel",
			_make_box(
				COLOR_PANEL_BG,
				COLOR_PLAYER_MATCH_BORDER if selected else COLOR_PANEL_BORDER
			)
		)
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
		row_content.add_child(SkillCard.make_rarity_badge(skill, 11))
		var equipped_slot := profile.skill_ids.find(skill_id)
		if equipped_slot >= 0:
			row_content.add_child(
				_make_label("已装备 栏位 %d" % (equipped_slot + 1), 12, COLOR_OK)
			)
	if not has_skill:
		_library_list.add_child(_make_label("技能库为空", 13, COLOR_DIM))


## 修正详情查看目标：目标失效（技能被卸下、栏位变空等）时回退到第一个已装备技能，否则回退到可学习技能。
func _normalize_detail_selection(profile: UnitProfile) -> void:
	if profile == null:
		_detail_kind = &""
		return
	if _detail_kind == &"slot":
		if (
			_detail_slot < 0
			or _detail_slot >= profile.skill_ids.size()
			or profile.skill_ids[_detail_slot] == &""
		):
			_detail_kind = &""
	elif _detail_kind == &"library":
		if _detail_skill_id == &"" or not profile.learned_skill_ids.has(_detail_skill_id):
			_detail_kind = &""
	elif _detail_kind == &"learn":
		if _run.get_next_learnable_skill(profile.id, _skill_table) == &"":
			_detail_kind = &""
	else:
		_detail_kind = &""
	if _detail_kind != &"":
		return
	for slot in range(profile.skill_ids.size()):
		if profile.skill_ids[slot] != &"":
			_detail_kind = &"slot"
			_detail_slot = slot
			_detail_skill_id = &""
			return
	if _run.get_next_learnable_skill(profile.id, _skill_table) != &"":
		_detail_kind = &"learn"
		_detail_skill_id = &""


## 选择详情查看对象并刷新；只改界面本地状态，不改 Run。
func _select_detail(kind: StringName, value: Variant) -> void:
	if kind == &"slot":
		_detail_kind = &"slot"
		_detail_slot = int(value)
		_detail_skill_id = &""
	elif kind == &"library":
		_detail_kind = &"library"
		_detail_skill_id = StringName(String(value))
		_detail_slot = -1
	else:
		_detail_kind = &"learn"
		_detail_skill_id = &""
		_detail_slot = -1
	_clear_feedback()
	_refresh()
	_scroll_to_detail()


## 高亮当前查看对象：技能栏边框与学习区条目。
func _refresh_selection_highlights() -> void:
	for slot in range(_slot_drop_nodes.size()):
		var selected := _detail_kind == &"slot" and _detail_slot == slot
		_slot_drop_nodes[slot].add_theme_stylebox_override(
			"panel",
			_make_box(
				COLOR_COLUMN_BG,
				COLOR_PLAYER_MATCH_BORDER if selected else COLOR_COLUMN_BORDER
			)
		)
	if _learn_skill_row != null:
		_learn_skill_row.add_theme_stylebox_override(
			"panel",
			_make_box(
				COLOR_PANEL_BG,
				COLOR_PLAYER_MATCH_BORDER if _detail_kind == &"learn" else COLOR_PANEL_BORDER
			)
		)


## 刷新技能详情卡与可执行操作：技能栏可卸下，技能库可装备到任一栏位，可学技能提示在下方学习。
func _refresh_skill_detail(profile: UnitProfile) -> void:
	if _detail_actions == null:
		return
	for child in _detail_actions.get_children():
		_detail_actions.remove_child(child)
		child.queue_free()
	_detail_reason.text = ""
	if profile == null or _detail_kind == &"":
		_detail_section.visible = false
		return
	_detail_section.visible = true
	var skill_id := &""
	var enhancement_level := 0
	match _detail_kind:
		&"slot":
			skill_id = profile.skill_ids[_detail_slot]
			if _detail_slot < profile.skill_enhancement_levels.size():
				enhancement_level = profile.skill_enhancement_levels[_detail_slot]
		&"library":
			skill_id = _detail_skill_id
			var equipped_slot := profile.skill_ids.find(skill_id)
			if equipped_slot >= 0 and equipped_slot < profile.skill_enhancement_levels.size():
				enhancement_level = profile.skill_enhancement_levels[equipped_slot]
		&"learn":
			skill_id = _run.get_next_learnable_skill(profile.id, _skill_table)
	var skill: Skill = (
		_skill_table.get_by_id(skill_id) if _skill_table != null and skill_id != &"" else null
	)
	_skill_card.set_skill(skill, skill_id, _get_skill_name(skill_id), profile, enhancement_level)
	if skill == null:
		_detail_reason.text = "未找到技能定义。"
		return
	match _detail_kind:
		&"slot":
			var unequip_block := _run.get_unequip_skill_block_reason(profile.id, _detail_slot)
			var unequip_button := Button.new()
			unequip_button.text = "卸下"
			unequip_button.custom_minimum_size = Vector2(104, 30)
			unequip_button.disabled = not unequip_block.is_empty()
			unequip_button.tooltip_text = unequip_block
			unequip_button.pressed.connect(_on_detail_unequip_pressed.bind(_detail_slot))
			_detail_actions.add_child(unequip_button)
			_detail_reason.text = unequip_block
		&"library":
			var drag_data := {"kind": &"meta_skill", "skill_id": skill_id, "from_slot": -1}
			for slot in range(profile.skill_ids.size()):
				var can_drop := _can_drop_skill_on_slot(slot, drag_data)
				var equip_button := Button.new()
				equip_button.text = "装备到栏位 %d" % (slot + 1)
				equip_button.custom_minimum_size = Vector2(0, 30)
				equip_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				equip_button.disabled = not can_drop
				if profile.skill_ids[slot] == skill_id:
					equip_button.tooltip_text = "已装备在栏位 %d" % (slot + 1)
				elif profile.skill_ids[slot] != &"":
					equip_button.tooltip_text = "将替换 %s" % _get_skill_name(profile.skill_ids[slot])
				equip_button.pressed.connect(_on_detail_equip_pressed.bind(slot, skill_id))
				_detail_actions.add_child(equip_button)
		&"learn":
			var learn_hint := _make_label("点击下方“学习新技能”中的学习按钮学会此技能", 12, COLOR_DIM)
			learn_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_detail_actions.add_child(learn_hint)


func _on_detail_equip_pressed(slot: int, skill_id: StringName) -> void:
	_drop_skill_on_slot(slot, {"kind": &"meta_skill", "skill_id": skill_id, "from_slot": -1})
	_scroll_to_detail()


func _on_detail_unequip_pressed(slot: int) -> void:
	_drop_skill_on_library({"kind": &"meta_skill", "from_slot": slot})


func _scroll_to_detail() -> void:
	call_deferred("_deferred_scroll_to_detail")


func _deferred_scroll_to_detail() -> void:
	if _training_scroll == null or _detail_section == null or not is_instance_valid(_detail_section):
		return
	if not _detail_section.visible:
		return
	_training_scroll.ensure_control_visible(_detail_section)


## 拖拽宿主：从技能栏开始拖拽时返回拖拽数据。
func _begin_slot_drag(slot: int) -> Variant:
	if _run == null:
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
	if _run == null:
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
	if _run == null or not (data is Dictionary):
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
	if _run == null or not (data is Dictionary):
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
		_notify_run_changed()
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
		_notify_run_changed()
	else:
		_set_feedback(_run.get_unequip_skill_block_reason(profile.id, from_slot), false)
		_refresh()


func _get_selected_profile() -> UnitProfile:
	if _run == null or _selected_profile_id == &"":
		return null
	return _run.get_profile_by_id(_selected_profile_id)


func _get_skill_name(skill_id: StringName) -> String:
	if skill_id == &"":
		return "空"
	if _skill_table != null:
		var skill := _skill_table.get_by_id(skill_id)
		if skill != null:
			return skill.name if not skill.name.is_empty() else String(skill_id)
	return String(skill_id)


func _format_number(value: float) -> String:
	var rounded := roundf(value)
	if is_equal_approx(value, rounded):
		return str(int(rounded))
	return "%.1f" % value


func _set_feedback(text: String, ok: bool) -> void:
	_feedback_text = text
	_feedback_ok = ok


func _clear_feedback() -> void:
	_feedback_text = ""


## 操作成功并修改 Run 后统一刷新界面并通知基地刷新金币。
func _notify_run_changed() -> void:
	_refresh()
	run_changed.emit()


func _on_back_pressed() -> void:
	_clear_feedback()
	back_requested.emit()


func _on_roster_selected(profile_id: StringName) -> void:
	_selected_profile_id = profile_id
	_clear_feedback()
	_refresh()


## 升级只调用 RunState 的唯一入口；经验、奖金不足时不改变任何状态。
func _on_level_up_pressed() -> void:
	if _run == null:
		return
	var profile := _get_selected_profile()
	if profile == null:
		return
	var profile_name := profile.display_name
	var cost := _run.get_level_up_cost(profile.id)
	if _run.train_level_up(profile.id):
		_set_feedback(
			"%s 升到 Lv.%d，花费 %d 奖金。" % [profile_name, profile.level, cost], true)
		_notify_run_changed()
	else:
		_set_feedback(_run.get_level_up_block_reason(profile.id), false)
		_refresh()


func _on_learn_pressed() -> void:
	if _run == null:
		return
	var profile := _get_selected_profile()
	if profile == null:
		return
	var profile_name := profile.display_name
	var skill_id := _learn_skill_id
	var skill_name := _get_skill_name(skill_id)
	if _run.train_learn_skill(profile.id, skill_id, _skill_table):
		# 学习后直接把详情切到新技能，方便在当前面板里立即选择栏位装备。
		_detail_kind = &"library"
		_detail_skill_id = skill_id
		_set_feedback(
			"%s 学会了 %s，已加入技能库，可在技能详情中直接装备，花费 %d 奖金。" % [
				profile_name, skill_name, RunState.LEARN_SKILL_COST
			],
			true,
		)
		_notify_run_changed()
		_scroll_to_detail()
	else:
		_set_feedback(
			_run.get_learn_skill_block_reason(profile.id, skill_id, _skill_table), false
		)
		_refresh()


func _on_upgrade_pressed(slot: int) -> void:
	if _run == null:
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
		_notify_run_changed()
	else:
		_set_feedback(_run.get_skill_upgrade_block_reason(profile.id, slot), false)
		_refresh()


## 技能库条目：点击查看详情并装备，也可拖拽到技能栏；同时作为技能库的放置目标接收从技能栏拖回的技能。
class SkillDragHandle extends PanelContainer:
	var host: Control
	var skill_id: StringName = &""
	var _dragging := false

	## 松开时才算点击；开始拖拽后不触发查看详情，避免刷新列表中断拖拽。
	func _gui_input(event: InputEvent) -> void:
		if not (event is InputEventMouseButton) or event.button_index != MOUSE_BUTTON_LEFT:
			return
		if event.pressed:
			_dragging = false
		elif not _dragging and host != null:
			host.call("_select_detail", &"library", skill_id)

	func _get_drag_data(_at_position: Vector2) -> Variant:
		if host == null:
			return null
		var data: Variant = host.call("_begin_skill_drag", skill_id, -1)
		if data is Dictionary:
			_dragging = true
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


## 技能栏放置区：点击查看详情，已装备的技能可拖出，也可接收从技能库或另一技能栏拖来的技能。
class SkillSlotDrop extends PanelContainer:
	var host: Control
	var slot: int = 0
	var _dragging := false

	## 松开时才算点击；开始拖拽后不触发查看详情。
	func _gui_input(event: InputEvent) -> void:
		if not (event is InputEventMouseButton) or event.button_index != MOUSE_BUTTON_LEFT:
			return
		if event.pressed:
			_dragging = false
		elif not _dragging and host != null:
			host.call("_select_detail", &"slot", slot)

	func _get_drag_data(_at_position: Vector2) -> Variant:
		if host == null:
			return null
		var data: Variant = host.call("_begin_slot_drag", slot)
		if data is Dictionary:
			_dragging = true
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


## 学习区条目：点击查看下一个可学技能的完整详情。
class SkillLearnRow extends PanelContainer:
	var host: Control

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
				and event.pressed:
			if host != null:
				host.call("_select_detail", &"learn", &"")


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
