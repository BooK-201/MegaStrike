class_name CharacterChoiceGrid
extends HBoxContainer

## 开局与淘汰招募共用的三选一角色卡区域：正面 3D 预览、名字、等级/职业小字、
## 基础属性、左右横排的两个技能与角色简介。只负责展示和返回当前选择，
## 不创建 Run、不处理招募费用或阵容。

signal selection_changed(character_id: StringName)
signal skill_hover_started(row: SkillRow)
signal skill_hover_exited(row: SkillRow)

const COLOR_PANEL := Color(0.075, 0.09, 0.125, 1.0)
const COLOR_BORDER := Color(0.24, 0.31, 0.42, 1.0)
const COLOR_SELECTED := Color(0.95, 0.78, 0.32, 1.0)
const COLOR_TEXT := Color(0.76, 0.83, 0.92, 1.0)
const COLOR_DIM := Color(0.55, 0.63, 0.74, 1.0)
## 每张卡先按原布局构建，再整体缩放；外层占位同步缩放，避免只缩视觉而保留原布局空间。
## 在 D-214 的基础上继续放大，三张卡仍能完整放进 960×640 基准视口。
const CARD_SCALE := 0.95
const BASE_CARD_SIZE := Vector2(248, 400)
## 角色 3D 预览在卡内的固定最小高度；所有卡共用同一尺寸并适当缩小预览（D-213）。
const CARD_PREVIEW_HEIGHT := 112.0
const CARD_DESCRIPTION_HEIGHT := 42.0

var _skill_table: SkillTable
var _cards: Array[PanelContainer] = []
var _choice_buttons: Dictionary = {}
var _choice_action_texts: Dictionary = {}
var _selected_id: StringName = &""


func _init() -> void:
	add_theme_constant_override("separation", 8)
	alignment = ALIGNMENT_CENTER


## 重建候选卡；候选不足三张时按实际数量显示，为空时不创建卡片。默认选中第一张。
## levels 与 characters 按索引对应，缺省时按初始等级显示；卡内属性按该等级重算。
func configure(
	characters: Array[CharacterTemplate],
	skill_table: SkillTable,
	action_text: String = "选择",
	levels: Array[int] = []
) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_cards.clear()
	_choice_buttons.clear()
	_choice_action_texts.clear()
	_skill_table = skill_table
	_selected_id = characters[0].id if not characters.is_empty() and characters[0] != null else &""

	for index in range(characters.size()):
		var character := characters[index]
		if character == null:
			continue
		var level := levels[index] if index < levels.size() else UnitProfile.INITIAL_LEVEL
		_build_card(character, action_text, level)
	_apply_shared_card_size()
	_apply_selection()


func get_selected_character_id() -> StringName:
	return _selected_id


func _build_card(character: CharacterTemplate, action_text: String, level: int) -> void:
	var card_slot := Control.new()
	card_slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	card_slot.custom_minimum_size = BASE_CARD_SIZE * CARD_SCALE
	add_child(card_slot)

	var panel := PanelContainer.new()
	panel.set_meta("character_id", character.id)
	panel.custom_minimum_size = BASE_CARD_SIZE
	panel.size = BASE_CARD_SIZE
	panel.pivot_offset = Vector2.ZERO
	panel.scale = Vector2.ONE * CARD_SCALE
	panel.add_theme_stylebox_override("panel", _make_panel_style(COLOR_BORDER))
	card_slot.add_child(panel)
	_cards.append(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	panel.add_child(column)

	# 角色名固定在卡片最顶部：纯白、单行、省略超长文本，并保留明确行高避免被预览区挤没。
	var name_label := _make_label(character.name, 24, Color.WHITE)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.custom_minimum_size = Vector2(0, 32)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.tooltip_text = character.name
	column.add_child(name_label)

	var resolved_level := maxi(level, UnitProfile.INITIAL_LEVEL)
	var profile := UnitProfile.from_template(character, false)
	profile.set_level(resolved_level)

	var identity_parts := PackedStringArray(["Lv.%d" % resolved_level])
	var profession := String(character.tag).strip_edges()
	if not profession.is_empty():
		identity_parts.append(profession)
	var identity_label := _make_label(" · ".join(identity_parts), 12, COLOR_DIM)
	identity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	identity_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	identity_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(identity_label)

	var preview := CharacterPreview.new()
	preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview.custom_minimum_size = Vector2(0, CARD_PREVIEW_HEIGHT)
	column.add_child(preview)
	preview.show_profile(profile)

	var stats := _make_label(
		"生命 %.0f    速度 %.0f\n攻击 %.0f    体型 %.2f" % [
			profile.max_health,
			profile.move_speed,
			profile.attack_power,
			profile.body_scale,
		],
		12,
		COLOR_TEXT
	)
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(stats)

	column.add_child(HSeparator.new())
	var skills_row := HBoxContainer.new()
	skills_row.add_theme_constant_override("separation", 0)
	skills_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(skills_row)
	for slot in range(character.skill_ids.size()):
		var skill_id: StringName = character.skill_ids[slot]
		var skill := _skill_table.get_by_id(skill_id) if _skill_table != null and skill_id != &"" else null
		var skill_row := SkillRow.new(32, 12)
		skill_row.profile = profile
		skill_row.set_skill(skill, skill_id)
		skill_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		skill_row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		skill_row.name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		skill_row.name_label.clip_text = true
		skill_row.name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		skill_row.hover_started.connect(skill_hover_started.emit)
		skill_row.hover_exited.connect(skill_hover_exited.emit)
		skills_row.add_child(skill_row)

	var description := character.description.strip_edges()
	var description_label := _make_label(
		description if not description.is_empty() else "暂无简介",
		11,
		COLOR_DIM
	)
	description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description_label.max_lines_visible = 3
	description_label.clip_text = true
	description_label.tooltip_text = description
	description_label.custom_minimum_size = Vector2(0, CARD_DESCRIPTION_HEIGHT)
	column.add_child(description_label)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(spacer)

	var select_button := Button.new()
	select_button.text = action_text
	select_button.custom_minimum_size = Vector2(0, 32)
	select_button.pressed.connect(_on_card_selected.bind(character.id))
	column.add_child(select_button)
	_choice_buttons[character.id] = select_button
	_choice_action_texts[character.id] = action_text


## 所有候选卡统一宽高：按原卡基础尺寸与各卡内容最小需求取共同尺寸，再同步外层占位（D-213）。
func _apply_shared_card_size() -> void:
	var shared_size := BASE_CARD_SIZE
	for panel in _cards:
		var minimum := panel.get_combined_minimum_size()
		shared_size.x = maxf(shared_size.x, minimum.x)
		shared_size.y = maxf(shared_size.y, minimum.y)
	for panel in _cards:
		panel.custom_minimum_size = shared_size
		panel.size = shared_size
		var card_slot := panel.get_parent() as Control
		if card_slot != null:
			card_slot.custom_minimum_size = shared_size * CARD_SCALE


func _on_card_selected(character_id: StringName) -> void:
	if _selected_id == character_id:
		return
	_selected_id = character_id
	_apply_selection()
	selection_changed.emit(character_id)


func _apply_selection() -> void:
	for panel in _cards:
		var style := panel.get_theme_stylebox("panel") as StyleBoxFlat
		if style != null:
			var is_selected: bool = panel.get_meta("character_id", &"") == _selected_id
			style.border_color = COLOR_SELECTED if is_selected else COLOR_BORDER
	for character_id in _choice_buttons.keys():
		var button := _choice_buttons[character_id] as Button
		if button != null:
			var is_selected: bool = character_id == _selected_id
			button.text = "已选择" if is_selected else String(_choice_action_texts.get(character_id, "选择"))


func _make_panel_style(border_color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_PANEL
	style.border_color = border_color
	style.set_border_width_all(2)
	style.set_corner_radius_all(5)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	return style


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
