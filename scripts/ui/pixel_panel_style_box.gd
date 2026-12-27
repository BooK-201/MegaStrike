class_name PixelPanelStyleBox
extends StyleBoxTexture

## 像素风九宫格面板样式：把源贴图按当前像素网格最近邻预放大，再作为 StyleBoxTexture 的九宫格贴图。
## 像素倍率固定按 PitchView 基准逻辑视口高度与 DEFAULT_PIXEL_RENDER_HEIGHT 换算，与 PixelArtTextureRect 一致；
## 整体缩放由窗口 canvas_items 内容缩放统一放大。控件本体需设为 Nearest 过滤，内部文字根节点应保持线性过滤。
## content_margin 直接沿用回退样式的实际内容边距，保证接入后内容位置与最小尺寸不变；
## 贴图未配置、缺失或无法读取时由 create_or_fallback 返回原回退样式。

var _source_texture: Texture2D
var _source_margin := 0.0
var _control_ref: WeakRef
var _viewport_ref: WeakRef
var _pixel_scale := -1.0
var _scale_applied := false


## 创建像素九宫格面板样式；贴图不可用时原样返回 fallback。
static func create_or_fallback(
		control: Control,
		texture_path: String,
		source_margin: float,
		fallback: StyleBox,
		stretch_horizontal: int = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH,
		stretch_vertical: int = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH) -> StyleBox:
	if control == null or fallback == null or texture_path.is_empty():
		return fallback
	if not ResourceLoader.exists(texture_path):
		return fallback
	var source := load(texture_path) as Texture2D
	if source == null or source.get_image() == null:
		return fallback
	var box := PixelPanelStyleBox.new()
	if not box._setup(control, source, source_margin, fallback, stretch_horizontal, stretch_vertical):
		return fallback
	return box


## 当前 UI 像素网格倍率：1 个源像素对应多少逻辑 UI 单位；与 PixelArtTextureRect 使用同一换算。
## 固定按基准逻辑高度计算，窗口单方向扩宽/扩高不会改变像素颗粒；整体缩放由窗口内容缩放统一处理。
static func compute_pixel_scale(_control: Control) -> float:
	return PitchView.get_ui_pixel_scale()


func _setup(
		control: Control,
		source: Texture2D,
		source_margin: float,
		fallback: StyleBox,
		stretch_horizontal: int,
		stretch_vertical: int) -> bool:
	_source_texture = source
	_source_margin = source_margin
	_control_ref = weakref(control)
	content_margin_left = fallback.get_margin(SIDE_LEFT)
	content_margin_top = fallback.get_margin(SIDE_TOP)
	content_margin_right = fallback.get_margin(SIDE_RIGHT)
	content_margin_bottom = fallback.get_margin(SIDE_BOTTOM)
	axis_stretch_horizontal = stretch_horizontal
	axis_stretch_vertical = stretch_vertical
	if not _apply_pixel_scale(compute_pixel_scale(control)):
		return false
	control.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	control.tree_entered.connect(_on_control_tree_entered)
	control.tree_exited.connect(_on_control_tree_exited)
	if control.is_inside_tree():
		_bind_viewport()
	return true


func _apply_pixel_scale(pixel_scale: float) -> bool:
	var scaled := _build_scaled_texture(_source_texture, pixel_scale)
	if scaled == null:
		return false
	var source_size := _source_texture.get_size()
	var scaled_size := scaled.get_size()
	var margin_x := _source_margin
	var margin_y := _source_margin
	if _source_margin > 0.0 and source_size.x > 0.0:
		margin_x = maxf(1.0, roundf(_source_margin * scaled_size.x / source_size.x))
	if _source_margin > 0.0 and source_size.y > 0.0:
		margin_y = maxf(1.0, roundf(_source_margin * scaled_size.y / source_size.y))
	texture = scaled
	texture_margin_left = margin_x
	texture_margin_top = margin_y
	texture_margin_right = margin_x
	texture_margin_bottom = margin_y
	_pixel_scale = pixel_scale
	_scale_applied = true
	return true


func _bind_viewport() -> void:
	var control := _get_control()
	if control == null:
		return
	_unbind_viewport()
	var viewport := control.get_viewport()
	if viewport == null:
		return
	_viewport_ref = weakref(viewport)
	if not viewport.size_changed.is_connected(_on_viewport_size_changed):
		viewport.size_changed.connect(_on_viewport_size_changed)
	_refresh_scale()


func _unbind_viewport() -> void:
	if _viewport_ref == null:
		return
	var viewport := _viewport_ref.get_ref() as Viewport
	_viewport_ref = null
	if viewport != null and viewport.size_changed.is_connected(_on_viewport_size_changed):
		viewport.size_changed.disconnect(_on_viewport_size_changed)


func _on_control_tree_entered() -> void:
	_bind_viewport()


func _on_control_tree_exited() -> void:
	_unbind_viewport()


func _on_viewport_size_changed() -> void:
	_refresh_scale()


func _refresh_scale() -> void:
	var control := _get_control()
	if control == null:
		return
	var pixel_scale := compute_pixel_scale(control)
	if _scale_applied and is_equal_approx(pixel_scale, _pixel_scale):
		return
	if _apply_pixel_scale(pixel_scale):
		control.queue_redraw()


func _get_control() -> Control:
	if _control_ref == null:
		return null
	return _control_ref.get_ref() as Control


static func _build_scaled_texture(source: Texture2D, pixel_scale: float) -> Texture2D:
	if source == null:
		return null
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
