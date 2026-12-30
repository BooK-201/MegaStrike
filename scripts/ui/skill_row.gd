class_name SkillRow
extends HBoxContainer

## 只读技能展示行：方形技能图标 + 技能名称，每行一个。
## 悬停信号交给页面级 SkillTooltipPanel，避免 ScrollContainer 裁剪，也不依赖原生 tooltip。

signal hover_started(row: SkillRow)
signal hover_exited(row: SkillRow)

const EMPTY_COLOR := Color(0.14, 0.17, 0.22, 0.95)

var current_skill: Skill
var skill_id: StringName = &""
## 悬浮详情计算数值时使用的查看角色与技能等级；由页面在构建技能行时填入，不参与逻辑。
var profile: UnitProfile = null
var enhancement_level: int = 0

var icon_rect: ColorRect
var name_label: Label
var level_label: Label
var _texture_rect: PixelArtTextureRect
var _caption: Label


func _init(icon_size: float = 40.0, name_font_size: int = -1) -> void:
	add_theme_constant_override("separation", 8)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_HELP
	custom_minimum_size.y = icon_size
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)

	icon_rect = ColorRect.new()
	icon_rect.custom_minimum_size = Vector2(icon_size, icon_size)
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(icon_rect)

	_texture_rect = PixelArtTextureRect.new()
	_texture_rect.fallback_layout_size = PixelArtTextureRect.SKILL_SOURCE_SIZE
	_texture_rect.visible = false
	icon_rect.add_child(_texture_rect)

	_caption = Label.new()
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.add_theme_color_override("font_color", Color.WHITE)
	_caption.add_theme_color_override("font_outline_color", Color.BLACK)
	_caption.add_theme_constant_override("outline_size", 2)
	_caption.add_theme_font_size_override("font_size", int(icon_size * 0.5))
	_caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon_rect.add_child(_caption)

	name_label = Label.new()
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if name_font_size > 0:
		name_label.add_theme_font_size_override("font_size", name_font_size)
	add_child(name_label)

	# 可选技能等级（lv.X）；未调用 set_skill_level 时保持隐藏，不影响其他界面。
	level_label = Label.new()
	level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	level_label.size_flags_horizontal = Control.SIZE_SHRINK_END
	level_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	level_label.add_theme_font_size_override(
		"font_size", maxi(name_font_size - 2, 10) if name_font_size > 0 else 14)
	level_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.35, 0.95))
	level_label.visible = false
	add_child(level_label)

	set_skill(null)


## fallback_id 用于技能表缺行时仍显示稳定 id；正常情况下由技能资源提供名称与图标。
func set_skill(new_skill: Skill, fallback_id: StringName = &"") -> void:
	current_skill = new_skill
	skill_id = new_skill.id if new_skill != null else fallback_id

	var texture: Texture2D = new_skill.get_icon_texture() if new_skill != null else null
	_texture_rect.set_pixel_texture(texture)
	icon_rect.color = new_skill.icon_color if new_skill != null else EMPTY_COLOR
	_caption.text = _skill_initial(new_skill, skill_id) if texture == null else ""
	name_label.text = display_name()
	set_skill_level(0)


## 设置技能等级显示（lv.X）；0 或负数隐藏等级标签。
func set_skill_level(display_level: int) -> void:
	if level_label == null:
		return
	if display_level <= 0:
		level_label.text = ""
		level_label.visible = false
		return
	level_label.text = "lv.%d" % display_level
	level_label.visible = true


func display_name() -> String:
	if current_skill != null:
		return current_skill.name if not current_skill.name.is_empty() else String(current_skill.id)
	if skill_id != &"":
		return String(skill_id)
	return "未装备技能"


static func format_tooltip(skill: Skill, id: StringName, display_name: String) -> String:
	if skill == null:
		return "未装备技能" if id == &"" else "未找到技能定义：%s" % String(id)
	var tag_text := skill.get_tags_text()
	if tag_text.is_empty():
		tag_text = "无"
	var description := skill.description.strip_edges()
	if description.is_empty():
		description = "暂无简介"
	return "%s\n词条：%s\n简介：%s" % [display_name, tag_text, description]


func _on_mouse_entered() -> void:
	hover_started.emit(self)


func _on_mouse_exited() -> void:
	hover_exited.emit(self)


func _skill_initial(skill: Skill, id: StringName) -> String:
	if skill != null and not skill.name.is_empty():
		return skill.name.substr(0, 1)
	if skill != null:
		id = skill.id
	var skill_id_text := String(id)
	if not skill_id_text.is_empty():
		return skill_id_text.substr(0, 1).to_upper()
	return "—"
