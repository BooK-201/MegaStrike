class_name PixelArtTextureRect
extends TextureRect

## 像素风 UI 贴图层：源贴图不压缩、不重采样，每个源像素对应一个球场低分辨率像素。
## 父级头像/技能框的最小尺寸按源图像素与当前 UI 网格放大；窗口和项目视口设置不变。

const FALLBACK_LAYOUT_SIZE := Vector2i(32, 32)
## 技能图标的统一源图画布规格；头像等其他像素 UI 继续使用 FALLBACK_LAYOUT_SIZE。
const SKILL_SOURCE_SIZE := Vector2i(20, 20)

## 无贴图时用于占位排版的源图规格；技能图标入口会显式改用技能图标规格。
var fallback_layout_size := FALLBACK_LAYOUT_SIZE

var _source_texture: Texture2D
var _parent_control: Control
var _observed_viewport: Viewport
var _refresh_pending := false
var _base_minimum_size := Vector2.ZERO
var _has_base_minimum_size := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


## 设置原始贴图；空贴图也按统一的源图画布规格保留栏位尺寸与文字回退。
func set_pixel_texture(value: Texture2D) -> void:
	if _source_texture == value:
		return
	_source_texture = value
	if value == null:
		texture = null
		visible = false
	else:
		visible = true
	_queue_refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PARENTED:
		_observe_parent()
	elif what == NOTIFICATION_ENTER_TREE:
		_observe_parent()
		_observed_viewport = get_viewport()
		if _observed_viewport != null and not _observed_viewport.size_changed.is_connected(_queue_refresh):
			_observed_viewport.size_changed.connect(_queue_refresh)
		_queue_refresh()
	elif what == NOTIFICATION_EXIT_TREE:
		if _parent_control != null and _parent_control.resized.is_connected(_queue_refresh):
			_parent_control.resized.disconnect(_queue_refresh)
		_parent_control = null
		if _observed_viewport != null and _observed_viewport.size_changed.is_connected(_queue_refresh):
			_observed_viewport.size_changed.disconnect(_queue_refresh)
		_observed_viewport = null


func _observe_parent() -> void:
	if _parent_control != null and _parent_control.resized.is_connected(_queue_refresh):
		_parent_control.resized.disconnect(_queue_refresh)
	_parent_control = get_parent() as Control
	if _parent_control != null and not _parent_control.resized.is_connected(_queue_refresh):
		_parent_control.resized.connect(_queue_refresh)


func _queue_refresh() -> void:
	if _refresh_pending or not is_inside_tree():
		return
	_refresh_pending = true
	call_deferred("_refresh")


func _refresh() -> void:
	_refresh_pending = false
	if not is_inside_tree():
		return
	var pixel_scale := PitchView.get_ui_pixel_scale()
	if pixel_scale <= 0.0:
		return

	# 固定按基准逻辑高度换算；窗口单方向扩宽/扩高只扩展可见范围，不改变单像素逻辑大小。
	var source_size := fallback_layout_size
	if _source_texture != null:
		var texture_size := _source_texture.get_size()
		if texture_size.x > 0.0 and texture_size.y > 0.0:
			source_size = Vector2i(roundi(texture_size.x), roundi(texture_size.y))
	var display_size := Vector2(source_size) * pixel_scale

	if _parent_control != null:
		if not _has_base_minimum_size:
			_base_minimum_size = _parent_control.custom_minimum_size
			_has_base_minimum_size = true
		_parent_control.custom_minimum_size = Vector2(
			maxf(_base_minimum_size.x, display_size.x),
			maxf(_base_minimum_size.y, display_size.y))

	if _source_texture == null:
		return

	# 贴图层本身恰好为“源像素数 × 网格倍率”，居中放在放大的底色框内。
	anchor_left = 0.5
	anchor_top = 0.5
	anchor_right = 0.5
	anchor_bottom = 0.5
	offset_left = -display_size.x * 0.5
	offset_top = -display_size.y * 0.5
	offset_right = display_size.x * 0.5
	offset_bottom = display_size.y * 0.5
	texture = _source_texture
