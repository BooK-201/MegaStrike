extends Control

## 作者用九宫格缩放试验场：用测试占位贴图验证 StyleBoxTexture 的切边、拉伸与内容边距。
## 像素颗粒复用比赛画面与头像/技能图标的像素网格：1 个源像素 = 基准逻辑 UI 高度 / PitchView.DEFAULT_PIXEL_RENDER_HEIGHT 个逻辑 UI 单位；
## 整体放大由窗口内容缩放统一处理。
## 九宫格贴图按当前像素网格用最近邻预放大后再切边，窗口高度变化时与头像一起同步刷新。
## 不参与正式流程，也不修改现有界面样式；仅用于接入正式 UI 前的人工验收。
## 本场景只读贴图与显示对照结果，不保存或写回任何资源。

const PANEL_TEXTURE_PATH := "res://assets/ui/panels/test_panel.png"
## 测试贴图四边切边宽度（源图像素）。
const SLICE_MARGIN := 8.0
## 与现有 StyleBoxFlat（1px 边框）等效的内容边距；保持它才能不改变内容位置与最小尺寸。
const MATCH_LEGACY_CONTENT_MARGIN := 1.0

const COLOR_BACKDROP := Color(0.10, 0.12, 0.15, 1.0)
const COLOR_TITLE := Color(0.95, 0.97, 1.0, 1.0)
const COLOR_TEXT := Color(0.88, 0.92, 0.98, 1.0)
const COLOR_DIM := Color(0.58, 0.65, 0.76, 1.0)
const COLOR_WARN := Color(1.0, 0.58, 0.48, 1.0)
## 对照用旧样式：与 scripts/meta/base.gd、scripts/flow/tournament_bracket.gd 的 _make_box() 当前参数一致，仅作视觉参照。
const LEGACY_PANEL_BG := Color(0.075, 0.09, 0.125, 1.0)
const LEGACY_PANEL_BORDER := Color(0.18, 0.22, 0.3, 1.0)

## 尺寸验证项：标签与控件尺寸（UI 单位）；native 项按源图像素 × 当前像素倍率动态换算；最后一项是小于切边总和的边界情况。
const SIZE_CASES := [
	{"label": "原图", "size": Vector2.ZERO, "native": true},
	{"label": "小 56×40", "size": Vector2(56, 40), "native": false},
	{"label": "中 120×64", "size": Vector2(120, 64), "native": false},
	{"label": "大 240×80", "size": Vector2(240, 80), "native": false},
	{"label": "窄高 40×120", "size": Vector2(40, 120), "native": false},
	{"label": "边界 24×24", "size": Vector2(24, 24), "native": false},
]

## 内容对照面板的统一最小宽度；高度由内容与内容边距自然撑开，以便看出默认内容边距带来的尺寸变化。
const CONTENT_CASE_WIDTH := 260.0
## 中心拉伸模式对照面板的统一最小尺寸。
const STRETCH_CASE_SIZE := Vector2(300, 56)
## 对照面板里的参考文字。
const SAMPLE_TEXT := "内容锚定参考文字\n第二行：同一段文字"

var _panel_texture: Texture2D
## 当前像素网格倍率（1 个源像素对应的 UI 单位数）与按该倍率最近邻放大后的九宫格贴图。
var _pixel_scale := 1.0
var _scaled_texture: Texture2D
var _paint_margin_x := SLICE_MARGIN
var _paint_margin_y := SLICE_MARGIN
## 需要随像素网格倍率同步更新的九宫格样式框与对应控件。
var _texture_boxes: Array[StyleBoxTexture] = []
var _texture_controls: Array[CanvasItem] = []
## 显示 content_margin 与样式最小尺寸的说明标签及其对应样式。
var _style_captions: Array[Dictionary] = []
var _scale_label: Label
var _native_panel: Panel
var _native_case_label: Label


func _ready() -> void:
	_build_ui()
	var viewport := get_viewport()
	if viewport != null and not viewport.size_changed.is_connected(_on_viewport_resized):
		viewport.size_changed.connect(_on_viewport_resized)


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = COLOR_BACKDROP
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	if ResourceLoader.exists(PANEL_TEXTURE_PATH):
		_panel_texture = load(PANEL_TEXTURE_PATH) as Texture2D

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_bottom", 12)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	margin.add_child(scroll)

	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)
	scroll.add_child(column)

	column.add_child(_make_label("九宫格缩放试验场", 20, COLOR_TITLE))
	if _panel_texture == null:
		column.add_child(_make_hint_label("未找到测试贴图 %s；请先准备占位贴图后再打开本试验场。" % PANEL_TEXTURE_PATH, COLOR_WARN))
		return

	_apply_pixel_scale(_compute_pixel_scale())
	if _scaled_texture == null:
		column.add_child(_make_hint_label("无法读取测试贴图 %s 的像素数据。" % PANEL_TEXTURE_PATH, COLOR_WARN))
		return

	_scale_label = _make_hint_label("")
	column.add_child(_scale_label)
	_update_scale_label()

	column.add_child(_build_size_section())
	column.add_child(_build_content_section())
	column.add_child(_build_stretch_section())
	column.add_child(_make_hint_label("提示：正式美术边框若比现有 1px 边框更宽又不想挤动内容，可在保持 content_margin 不变的前提下用 expand_margin 向控件外绘制。"))


func _build_size_section() -> Control:
	var section := VBoxContainer.new()
	section.add_theme_constant_override("separation", 4)
	section.add_child(_make_label("1. 尺寸验证（Panel 背景，无内容）", 15, COLOR_TITLE))
	section.add_child(_make_hint_label("预期：四角保持 8×8 源像素的大小；上下边只横向拉伸，左右边只纵向拉伸；中心纯色无接缝。最小档在当前网格下小于左右/上下切边之和时，四角会挤压变形，属预期边界情况。"))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	section.add_child(row)

	for item in SIZE_CASES:
		var case_size: Vector2 = item["size"]
		var case_label: String = item["label"]
		var is_native: bool = item["native"]
		var case_column := VBoxContainer.new()
		case_column.add_theme_constant_override("separation", 4)
		case_column.size_flags_vertical = Control.SIZE_SHRINK_BEGIN

		var panel := Panel.new()
		panel.custom_minimum_size = _native_display_size() if is_native else case_size
		panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		panel.add_theme_stylebox_override("panel", _make_texture_box(
			StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH,
			StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH,
			MATCH_LEGACY_CONTENT_MARGIN))
		_texture_controls.append(panel)
		case_column.add_child(panel)

		var caption := _make_label(case_label, 12, COLOR_DIM)
		if is_native:
			_native_panel = panel
			_native_case_label = caption
			caption.text = _native_case_caption()
		case_column.add_child(caption)
		row.add_child(case_column)
	return section


func _build_content_section() -> Control:
	var section := VBoxContainer.new()
	section.add_theme_constant_override("separation", 4)
	section.add_child(_make_label("2. 内容位置与最小尺寸对照（PanelContainer + 同一段文字）", 15, COLOR_TITLE))
	section.add_child(_make_hint_label("以现有 StyleBoxFlat（1px 边框）为基准。九宫格贴图必须显式保持相同的 content_margin；若留默认（-1），内容边距会按贴图切边计算（8 源像素 × 当前像素倍率），文字右移/下移且最小尺寸变大。"))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	section.add_child(row)

	row.add_child(_make_content_case(
		"现有 StyleBoxFlat（对照基准）",
		_make_legacy_flat_box(),
		false))
	row.add_child(_make_content_case(
		"九宫格 + content_margin 1px（布局安全）",
		_make_texture_box(
			StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH,
			StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH,
			MATCH_LEGACY_CONTENT_MARGIN),
		false))
	row.add_child(_make_content_case(
		"九宫格 + 默认 content_margin（-1，会改变布局）",
		_make_texture_box(
			StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH,
			StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH,
			-1.0),
		true))
	return section


func _build_stretch_section() -> Control:
	var section := VBoxContainer.new()
	section.add_theme_constant_override("separation", 4)
	section.add_child(_make_label("3. 中心拉伸模式对照（Panel）", 15, COLOR_TITLE))
	section.add_child(_make_hint_label("当前占位贴图中心为纯色，STRETCH 与 TILE_FIT 观感相同；正式美术中心若有纹理或像素图案，再用本区对比拉伸变形与平铺接缝。"))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	section.add_child(row)
	row.add_child(_make_stretch_case(
		"STRETCH / STRETCH",
		StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH,
		StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH))
	row.add_child(_make_stretch_case(
		"TILE_FIT / TILE_FIT",
		StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT,
		StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT))
	return section


func _make_content_case(title: String, box: StyleBox, warn: bool) -> Control:
	var case_column := VBoxContainer.new()
	case_column.add_theme_constant_override("separation", 3)
	case_column.size_flags_vertical = Control.SIZE_SHRINK_BEGIN

	var container := PanelContainer.new()
	container.custom_minimum_size = Vector2(CONTENT_CASE_WIDTH, 0.0)
	container.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	container.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	if box is StyleBoxTexture:
		container.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_texture_controls.append(container)
	container.add_theme_stylebox_override("panel", box)

	# 文字保持原来的线性过滤，避免继承样式控件的 Nearest。
	var sample := Label.new()
	sample.text = SAMPLE_TEXT
	sample.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sample.add_theme_font_size_override("font_size", 13)
	sample.add_theme_color_override("font_color", COLOR_TEXT)
	container.add_child(sample)
	case_column.add_child(container)

	case_column.add_child(_make_label(title, 13, COLOR_WARN if warn else COLOR_TEXT))
	var margin_label := _make_label(_describe_style_margins(box), 12, COLOR_DIM)
	case_column.add_child(margin_label)
	_style_captions.append({"label": margin_label, "box": box})
	return case_column


func _make_stretch_case(title: String, stretch_horizontal: int, stretch_vertical: int) -> Control:
	var case_column := VBoxContainer.new()
	case_column.add_theme_constant_override("separation", 4)
	case_column.size_flags_vertical = Control.SIZE_SHRINK_BEGIN

	var panel := Panel.new()
	panel.custom_minimum_size = STRETCH_CASE_SIZE
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	panel.add_theme_stylebox_override("panel", _make_texture_box(
		stretch_horizontal, stretch_vertical, MATCH_LEGACY_CONTENT_MARGIN))
	_texture_controls.append(panel)
	case_column.add_child(panel)
	case_column.add_child(_make_label(title, 12, COLOR_DIM))
	return case_column


func _make_texture_box(stretch_horizontal: int, stretch_vertical: int, content_margin: float) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = _scaled_texture
	box.texture_margin_left = _paint_margin_x
	box.texture_margin_top = _paint_margin_y
	box.texture_margin_right = _paint_margin_x
	box.texture_margin_bottom = _paint_margin_y
	box.axis_stretch_horizontal = stretch_horizontal
	box.axis_stretch_vertical = stretch_vertical
	if content_margin >= 0.0:
		box.content_margin_left = content_margin
		box.content_margin_top = content_margin
		box.content_margin_right = content_margin
		box.content_margin_bottom = content_margin
	_texture_boxes.append(box)
	return box


func _make_legacy_flat_box() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = LEGACY_PANEL_BG
	box.border_color = LEGACY_PANEL_BORDER
	box.set_border_width_all(1)
	box.set_corner_radius_all(5)
	return box


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _make_hint_label(text: String, color: Color = COLOR_DIM) -> Label:
	var label := _make_label(text, 12, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func _compute_pixel_scale() -> float:
	return PitchView.get_ui_pixel_scale()


func _apply_pixel_scale(pixel_scale: float) -> void:
	_pixel_scale = pixel_scale
	var scaled := _make_scaled_texture(_panel_texture, _pixel_scale)
	if scaled == null:
		scaled = _panel_texture
	_scaled_texture = scaled
	var source_size := _panel_texture.get_size()
	var scaled_size := _scaled_texture.get_size()
	_paint_margin_x = SLICE_MARGIN
	_paint_margin_y = SLICE_MARGIN
	if source_size.x > 0.0:
		_paint_margin_x = maxf(1.0, roundf(SLICE_MARGIN * scaled_size.x / source_size.x))
	if source_size.y > 0.0:
		_paint_margin_y = maxf(1.0, roundf(SLICE_MARGIN * scaled_size.y / source_size.y))


func _make_scaled_texture(source: Texture2D, pixel_scale: float) -> Texture2D:
	var source_image := source.get_image()
	if source_image == null:
		return null
	var scaled_image := source_image.duplicate() as Image
	if scaled_image == null:
		return null
	if scaled_image.is_compressed() and scaled_image.decompress() != OK:
		return null
	var source_size := scaled_image.get_size()
	var target_size := Vector2i(
		maxi(1, roundi(float(source_size.x) * pixel_scale)),
		maxi(1, roundi(float(source_size.y) * pixel_scale)))
	if target_size == source_size:
		return source
	scaled_image.resize(target_size.x, target_size.y, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(scaled_image)


func _on_viewport_resized() -> void:
	if _panel_texture == null:
		return
	var new_scale := _compute_pixel_scale()
	if is_equal_approx(new_scale, _pixel_scale):
		return
	_apply_pixel_scale(new_scale)
	if _scaled_texture == null:
		return
	for box in _texture_boxes:
		box.texture = _scaled_texture
		box.texture_margin_left = _paint_margin_x
		box.texture_margin_top = _paint_margin_y
		box.texture_margin_right = _paint_margin_x
		box.texture_margin_bottom = _paint_margin_y
	for control in _texture_controls:
		if is_instance_valid(control):
			control.queue_redraw()
	if _native_panel != null and is_instance_valid(_native_panel):
		_native_panel.custom_minimum_size = _native_display_size()
	if _native_case_label != null and is_instance_valid(_native_case_label):
		_native_case_label.text = _native_case_caption()
	_update_scale_label()
	for entry in _style_captions:
		var caption: Label = entry["label"]
		var box: StyleBox = entry["box"]
		if is_instance_valid(caption):
			caption.text = _describe_style_margins(box)


func _native_display_size() -> Vector2:
	if _scaled_texture == null:
		return Vector2.ZERO
	return Vector2(_scaled_texture.get_size())


func _native_case_caption() -> String:
	if _panel_texture == null or _scaled_texture == null:
		return "原图"
	var source_size := _panel_texture.get_size()
	var scaled_size := _scaled_texture.get_size()
	return "原图 %d×%d 源像素 → %d×%d" % [
		int(source_size.x), int(source_size.y), int(scaled_size.x), int(scaled_size.y)]


func _update_scale_label() -> void:
	if _scale_label == null or _scaled_texture == null:
		return
	var base_height := int(PitchView.get_base_ui_height())
	var scaled_size := _scaled_texture.get_size()
	_scale_label.text = "当前像素网格：基准逻辑高度 %d → 1 源像素 = %s 逻辑 UI 单位（与比赛像素化画面、头像/技能图标缩放一致；整体放大由窗口内容缩放统一处理）；测试贴图 %d×%d 源像素 → %d×%d。仅九宫格样式控件使用 Nearest 过滤，文字保持线性过滤。" % [
		base_height,
		String.num(_pixel_scale, 3),
		int(_panel_texture.get_size().x), int(_panel_texture.get_size().y),
		int(scaled_size.x), int(scaled_size.y)]


func _describe_style_margins(box: StyleBox) -> String:
	var left := box.get_margin(SIDE_LEFT)
	var top := box.get_margin(SIDE_TOP)
	var right := box.get_margin(SIDE_RIGHT)
	var bottom := box.get_margin(SIDE_BOTTOM)
	var style_min_size := Vector2(left + right, top + bottom)
	return "content_margin=%s  样式最小尺寸=%s" % [_format_px(left), _format_size(style_min_size)]


func _format_px(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return "%dpx" % int(roundf(value))
	return "%.1fpx" % value


func _format_size(size: Vector2) -> String:
	return "(%s, %s)" % [_format_px(size.x), _format_px(size.y)]
