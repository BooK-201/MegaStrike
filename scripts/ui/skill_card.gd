class_name SkillCard
extends VBoxContainer

## 玩家可见的技能详情卡（只读）：图标与名称、稀有度徽章、技能等级、关键数值、简介、词条及释义、强化预告。
## 悬浮窗（SkillTooltipPanel）与基地升级页共用，数值统一由 SkillInfo 按当前查看角色实时计算。

const COLOR_TITLE := Color(0.95, 0.97, 1.0, 1.0)
const COLOR_TEXT := Color(0.88, 0.92, 0.98, 1.0)
const COLOR_DIM := Color(0.58, 0.65, 0.76, 1.0)
const COLOR_DESC := Color(0.82, 0.88, 0.96, 1.0)
const COLOR_ACCENT := Color(0.48, 0.78, 1.0, 1.0)
const COLOR_ENHANCE := Color(1.0, 0.84, 0.35, 0.95)
const COLOR_EMPTY := Color(0.14, 0.17, 0.22, 0.95)
const ICON_SIZE := 30.0

var _base_font_size: int = 12


func _init(base_font_size: int = 12) -> void:
	_base_font_size = base_font_size
	add_theme_constant_override("separation", 5)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## 重建为指定技能的详情；skill 为空时只显示占位文案。profile 为空时伤害只计基础伤害部分。
func set_skill(
	skill: Skill,
	skill_id: StringName,
	display_name: String,
	profile: UnitProfile = null,
	enhancement_level: int = 0,
	show_enhancement: bool = true
) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	if skill == null:
		var fallback_text := "未装备技能" if skill_id == &"" else "未找到技能定义：%s" % String(skill_id)
		add_child(_make_label(fallback_text, _base_font_size, COLOR_DIM, true))
		return

	add_child(_build_header(skill, display_name, enhancement_level))

	var stats_box := VBoxContainer.new()
	stats_box.add_theme_constant_override("separation", 2)
	stats_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stats_box)
	var rows := SkillInfo.get_rows(skill, profile, enhancement_level)
	for row in rows:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 6)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stats_box.add_child(line)
		var key_label := _make_label(String(row.get("label", "")), _base_font_size - 1, COLOR_DIM, false)
		key_label.custom_minimum_size.x = 76.0
		line.add_child(key_label)
		var value_label := _make_label(
			String(row.get("value", "")), _base_font_size + 1, COLOR_TEXT, false
		)
		value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(value_label)

	var description := skill.description.strip_edges()
	if not description.is_empty():
		add_child(_make_label(description, _base_font_size, COLOR_DESC, true))

	if not skill.tags.is_empty():
		add_child(_make_label("词条：%s" % skill.get_tags_text(), _base_font_size - 1, COLOR_ACCENT, true))
		for tag in skill.tags:
			var glossary := Skill.get_tag_description(tag)
			if glossary.is_empty():
				continue
			add_child(_make_label(
				"%s：%s" % [String(tag), glossary], _base_font_size - 2, COLOR_DIM, true
			))

	if show_enhancement:
		var enhancement_text := SkillInfo.get_next_enhancement_text(skill, profile, enhancement_level)
		if not enhancement_text.is_empty():
			add_child(_make_label(enhancement_text, _base_font_size - 1, COLOR_ENHANCE, true))


## 头部：技能图标 + 名称 + 稀有度徽章 + 技能等级。
func _build_header(skill: Skill, display_name: String, enhancement_level: int) -> HBoxContainer:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var icon_box := ColorRect.new()
	icon_box.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	icon_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon_box.color = skill.icon_color
	icon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(icon_box)

	var texture := skill.get_icon_texture()
	if texture != null:
		var texture_rect := PixelArtTextureRect.new()
		texture_rect.fallback_layout_size = PixelArtTextureRect.SKILL_SOURCE_SIZE
		texture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_rect.set_pixel_texture(texture)
		icon_box.add_child(texture_rect)
		texture_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	else:
		var caption := _make_label(
			display_name.substr(0, 1) if not display_name.is_empty() else "—",
			int(ICON_SIZE * 0.5), Color.WHITE, false
		)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		caption.add_theme_color_override("font_outline_color", Color.BLACK)
		caption.add_theme_constant_override("outline_size", 2)
		icon_box.add_child(caption)
		caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var name_label := _make_label(display_name, _base_font_size + 3, COLOR_TITLE, true)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(name_label)

	var badge := make_rarity_badge(skill, _base_font_size - 2)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(badge)

	var level_label := _make_label(
		"Lv.%d" % UnitProfile.get_skill_display_level(enhancement_level),
		_base_font_size - 1, COLOR_ENHANCE, false
	)
	level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(level_label)
	return header


## 稀有度徽章：底色与描边取技能稀有度颜色；供详情卡与技术列表共用。
static func make_rarity_badge(skill: Skill, font_size: int = 11) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", maxi(font_size, 9))
	if skill == null:
		label.visible = false
		return label
	var color := skill.get_rarity_color()
	label.text = skill.get_rarity_name()
	label.add_theme_color_override("font_color", color)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(color.r, color.g, color.b, 0.16)
	style.border_color = Color(color.r, color.g, color.b, 0.75)
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.content_margin_left = 5.0
	style.content_margin_right = 5.0
	style.content_margin_top = 1.0
	style.content_margin_bottom = 1.0
	label.add_theme_stylebox_override("normal", style)
	return label


func _make_label(text: String, font_size: int, color: Color, wrap: bool) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", maxi(font_size, 9))
	label.add_theme_color_override("font_color", color)
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label
