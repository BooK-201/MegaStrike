class_name SkillTooltipPanel
extends PanelContainer

## 页面级技能悬浮窗：由 SkillRow 的 mouse_entered/exited 驱动。
## 作为页面根节点的最后一个子控件创建，避免被候选滚动区或详情滚动容器裁剪。

const MIN_WIDTH := 300.0
const OFFSET := Vector2(18.0, 18.0)
const SCREEN_MARGIN := 8.0
## 面板左右内容边距之和（style.content_margin_left + right）；文本换行宽度按面板宽度扣除它计算。
const CONTENT_MARGIN_HORIZONTAL := 20.0

var _label: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	custom_minimum_size.x = MIN_WIDTH
	visible = false

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.07, 0.095, 0.98)
	style.border_color = Color(0.55, 0.68, 0.85, 0.95)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	add_theme_stylebox_override("panel", style)

	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 12)
	_label.add_theme_color_override("font_color", Color(0.86, 0.91, 0.98, 1.0))
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_label)
	_fit_label_width()


## 自动换行 Label 在首次显示前宽度为 0，直接 reset_size() 会按极窄宽度换行而把面板拉得很高；
## 先给 Label 写入固定换行宽度，再让容器按该宽度下的实际高度收缩（D-223）。
func _fit_label_width() -> void:
	var content_width := maxf(MIN_WIDTH - CONTENT_MARGIN_HORIZONTAL, 1.0)
	_label.custom_minimum_size.x = content_width
	_label.size = Vector2(content_width, _label.size.y)


func show_skill(skill: Skill, skill_id: StringName, display_name: String) -> void:
	_label.text = SkillRow.format_tooltip(skill, skill_id, display_name)
	_fit_label_width()
	visible = true
	reset_size()
	_update_position()
	call_deferred("_refresh_layout")


## 布局稳定后再按最终最小尺寸收缩并重新定位，兜底首次显示时的换行高度。
func _refresh_layout() -> void:
	if not visible:
		return
	reset_size()
	_update_position()


func hide_tooltip() -> void:
	visible = false


func _process(_delta: float) -> void:
	if visible:
		_update_position()


func _update_position() -> void:
	var parent_control := get_parent() as Control
	if parent_control == null:
		return
	var mouse_position := parent_control.get_local_mouse_position()
	var tooltip_size := size
	if tooltip_size == Vector2.ZERO:
		tooltip_size = get_combined_minimum_size()
	var bounds_size := parent_control.size
	if bounds_size.x <= 0.0 or bounds_size.y <= 0.0:
		bounds_size = get_viewport().get_visible_rect().size

	var target := mouse_position + OFFSET
	if target.x + tooltip_size.x > bounds_size.x - SCREEN_MARGIN:
		target.x = mouse_position.x - tooltip_size.x - OFFSET.x
	if target.y + tooltip_size.y > bounds_size.y - SCREEN_MARGIN:
		target.y = mouse_position.y - tooltip_size.y - OFFSET.y
	target.x = clampf(target.x, SCREEN_MARGIN, maxf(SCREEN_MARGIN, bounds_size.x - tooltip_size.x - SCREEN_MARGIN))
	target.y = clampf(target.y, SCREEN_MARGIN, maxf(SCREEN_MARGIN, bounds_size.y - tooltip_size.y - SCREEN_MARGIN))
	position = target
