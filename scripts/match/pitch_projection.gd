class_name PitchProjection
extends RefCounted

## Pitch 持有的局部投影适配层：统一逻辑平面、3D 地面、视口/窗口/UI 坐标与屏幕→逻辑平面的换算。
## 默认走现有 Camera2D 画布变换；启用透视视图后走 PitchView 的透视 Camera3D 投影与射线求交。
## 不新增 Autoload 或全局事件总线；低分辨率 SubViewport 的 UI↔渲染视口换算由本层按相机所在视口与根视口可见区域自动维护。

## 投影接口显式区分的坐标空间。
enum CoordinateSpace {
	## 实际执行 2D 画布绘制或 3D 透视投影的渲染视口坐标；像素化时是低分辨率 SubViewport 坐标。
	RENDER_VIEWPORT,
	## 根窗口客户区坐标；经视口最终变换与 UI/渲染视口坐标互转。
	WINDOW,
	## 2D UI（CanvasLayer）与输入事件使用的根视口坐标。
	UI,
}

## 用于判断透视射线是否与逻辑地面平行的数值误差。
const RAY_PLANE_PARALLEL_EPSILON := 0.000001

var _owner: Node
var _pitch_view: PitchView
var _perspective_active := false
## UI 根视口坐标到 3D 渲染视口坐标的线性换算；无像素化时为单位变换，接入低分辨率 SubViewport 后为等比缩放。
var _ui_to_render_viewport := Transform2D.IDENTITY
## 外部显式写入的换算；写入后不再自动推导，直到 refresh_render_mapping()。
var _manual_render_transform := false
## 上次自动推导时记录的根视口 UI 尺寸与渲染视口像素尺寸。
var _mapped_ui_size := Vector2.ZERO
var _mapped_render_size := Vector2.ZERO
var _has_mapped_sizes := false


func configure(owner_node: Node, pitch_view: PitchView) -> void:
	_owner = owner_node
	_pitch_view = pitch_view
	_perspective_active = false
	_manual_render_transform = false
	_has_mapped_sizes = false


## 切换使用透视 Camera3D 还是现有 Camera2D 路径。
func set_perspective_active(active: bool) -> void:
	_perspective_active = active
	_has_mapped_sizes = false


func is_perspective_active() -> bool:
	return _perspective_active


## 显式设置 UI 坐标到 3D 渲染视口坐标的线性换算；正常工作由 refresh_render_mapping() 自动推导。
func set_ui_to_render_viewport_transform(transform: Transform2D) -> void:
	_ui_to_render_viewport = transform
	_manual_render_transform = true


## 按当前相机所在视口与根视口可见区域重算 UI↔渲染视口换算；无透视相机或未接入低分辨率视口时保持单位变换。
func refresh_render_mapping() -> void:
	_manual_render_transform = false
	_has_mapped_sizes = false
	_ensure_render_mapping()


## 当前 UI 坐标 → 渲染视口坐标的换算。
func get_ui_to_render_viewport_transform() -> Transform2D:
	_ensure_render_mapping()
	return _ui_to_render_viewport


## 当前渲染视口像素尺寸。
func get_render_viewport_size() -> Vector2:
	return _read_render_viewport_size()


## 当前根视口 UI 可见区域尺寸。
func get_ui_viewport_size() -> Vector2:
	return _read_ui_viewport_size()


## 渲染视口相对 UI 的像素缩放比例（渲染像素 / UI 像素）。
func get_render_scale() -> Vector2:
	_ensure_render_mapping()
	var ui_size := _read_ui_viewport_size()
	var render_size := _read_render_viewport_size()
	if ui_size.x <= 0.0 or ui_size.y <= 0.0 or render_size.x <= 0.0 or render_size.y <= 0.0:
		return Vector2.ONE
	return Vector2(render_size.x / ui_size.x, render_size.y / ui_size.y)


## UI 坐标点 → 渲染视口坐标点。
func ui_to_render_viewport_point(point: Vector2) -> Vector2:
	_ensure_render_mapping()
	return _ui_to_render_viewport * point


## 渲染视口坐标点 → UI 坐标点。
func render_viewport_to_ui_point(point: Vector2) -> Vector2:
	_ensure_render_mapping()
	return _ui_to_render_viewport.affine_inverse() * point


## UI 坐标矩形 → 渲染视口坐标矩形。
func ui_to_render_viewport_rect(rect: Rect2) -> Rect2:
	_ensure_render_mapping()
	var top_left := _ui_to_render_viewport * rect.position
	var bottom_right := _ui_to_render_viewport * rect.end
	return Rect2(top_left, bottom_right - top_left).abs()


## 渲染视口坐标矩形 → UI 坐标矩形。
func render_viewport_to_ui_rect(rect: Rect2) -> Rect2:
	_ensure_render_mapping()
	var inverse := _ui_to_render_viewport.affine_inverse()
	var top_left := inverse * rect.position
	var bottom_right := inverse * rect.end
	return Rect2(top_left, bottom_right - top_left).abs()


## 逻辑平面坐标 → 3D 地面坐标。
func plane_to_ground(plane_position: Vector2) -> Vector3:
	if _pitch_view == null:
		return Vector3.ZERO
	return _pitch_view.plane_to_ground(plane_position)


## 3D 地面坐标 → 逻辑平面坐标。
func ground_to_plane(ground_position: Vector3) -> Vector2:
	if _pitch_view == null:
		return Vector2.ZERO
	return _pitch_view.ground_to_plane(ground_position)


## 独立视觉高度 → 3D 垂直轴高度偏移。
func visual_height_to_vertical(visual_height: float) -> float:
	if _pitch_view == null:
		return 0.0
	return _pitch_view.visual_height_to_vertical(visual_height)


## 独立视觉高度 → 3D 垂直轴偏移向量。
func visual_height_to_world_offset(visual_height: float) -> Vector3:
	if _pitch_view == null:
		return Vector3.ZERO
	return _pitch_view.visual_height_to_world_offset(visual_height)


## 逻辑平面位置叠加独立视觉高度后的 3D 表现坐标。
func plane_and_height_to_world(plane_position: Vector2, visual_height: float) -> Vector3:
	if _pitch_view == null:
		return Vector3.ZERO
	return _pitch_view.plane_and_height_to_world(plane_position, visual_height)


## 逻辑坐标 → 指定坐标空间的屏幕坐标；默认 UI 坐标。
func plane_to_screen(plane_position: Vector2, space: CoordinateSpace = CoordinateSpace.UI) -> Vector2:
	var camera := _get_perspective_camera()
	if camera != null:
		var world_position := _pitch_view.plane_to_ground(plane_position)
		return _render_viewport_to_space(camera.unproject_position(world_position), space)
	return _ui_to_space(_plane_to_ui_2d(plane_position), space)


## 逻辑平面上某点沿给定方向的屏幕像素比例（UI 像素 / 逻辑像素）；供地面提示按镜头远近补偿尺寸、屏幕大小保持一致（D-243）。
func get_plane_screen_scale(plane_position: Vector2, direction: Vector2) -> float:
	var local_direction := direction.normalized() if not direction.is_zero_approx() else Vector2.RIGHT
	var origin := plane_to_screen(plane_position)
	var offset := plane_to_screen(plane_position + local_direction)
	var scale := origin.distance_to(offset)
	return scale if is_finite(scale) and scale > 0.0 else 1.0


## 任意已投影 3D 世界坐标 → 指定坐标空间的屏幕坐标。
func world_to_screen(
	world_position: Vector3,
	space: CoordinateSpace = CoordinateSpace.UI
) -> Vector2:
	var camera := _get_perspective_camera()
	if camera != null:
		return _render_viewport_to_space(camera.unproject_position(world_position), space)
	return _ui_to_space(_plane_to_ui_2d(ground_to_plane(world_position)), space)


## 逻辑平面位置叠加独立视觉高度 → 指定坐标空间的屏幕坐标。
func plane_and_height_to_screen(
	plane_position: Vector2,
	visual_height: float,
	space: CoordinateSpace = CoordinateSpace.UI
) -> Vector2:
	return world_to_screen(
		plane_and_height_to_world(plane_position, visual_height), space)


## 屏幕坐标 → 逻辑平面坐标；透视路径经相机射线与逻辑地面求交，未命中返回 null。
func screen_to_plane(screen_position: Vector2, space: CoordinateSpace = CoordinateSpace.UI) -> Variant:
	var camera := _get_perspective_camera()
	if camera != null:
		return _perspective_screen_to_plane(camera, screen_position, space)
	return _screen_to_plane_2d(screen_position, space)


func _get_perspective_camera() -> Camera3D:
	if not _perspective_active or _pitch_view == null:
		return null
	var camera := _pitch_view.get_perspective_camera()
	if camera == null or not is_instance_valid(camera) or not camera.is_inside_tree():
		return null
	return camera


func _perspective_screen_to_plane(
	camera: Camera3D,
	screen_position: Vector2,
	space: CoordinateSpace
) -> Variant:
	var render_point := _space_to_render_viewport_point(screen_position, space)
	var ray_origin := camera.project_ray_origin(render_point)
	var ray_normal := camera.project_ray_normal(render_point)
	if absf(ray_normal.y) <= RAY_PLANE_PARALLEL_EPSILON:
		return null
	var ground_height := _pitch_view.get_ground_height()
	var distance := (ground_height - ray_origin.y) / ray_normal.y
	if distance <= 0.0:
		return null
	var intersection := ray_origin + ray_normal * distance
	return _pitch_view.ground_to_plane(intersection)


func _plane_to_ui_2d(plane_position: Vector2) -> Vector2:
	var viewport := _get_viewport()
	if viewport == null:
		return plane_position
	return viewport.get_canvas_transform() * plane_position


func _screen_to_plane_2d(screen_position: Vector2, space: CoordinateSpace) -> Vector2:
	var ui_point := _space_to_ui_point(screen_position, space)
	var viewport := _get_viewport()
	if viewport == null:
		return ui_point
	return viewport.get_canvas_transform().affine_inverse() * ui_point


func _get_viewport() -> Viewport:
	if _owner == null or not is_instance_valid(_owner):
		return null
	return _owner.get_viewport()


## 透视相机实际渲染到的视口（像素化时为低分辨率 SubViewport）；无透视相机时退回根视口。
func _get_render_viewport() -> Viewport:
	var camera := _get_perspective_camera()
	if camera != null:
		var camera_viewport := camera.get_viewport()
		if camera_viewport != null and is_instance_valid(camera_viewport):
			return camera_viewport
	return _get_viewport()


func _read_ui_viewport_size() -> Vector2:
	var viewport := _get_viewport()
	if viewport == null:
		return Vector2.ZERO
	return viewport.get_visible_rect().size


func _read_render_viewport_size() -> Vector2:
	var viewport := _get_render_viewport()
	if viewport == null:
		return Vector2.ZERO
	return viewport.get_visible_rect().size


## 自动维护 UI↔渲染视口换算：仅在根视口 UI 尺寸或渲染视口像素尺寸变化时重算。
func _ensure_render_mapping() -> void:
	if _manual_render_transform:
		return
	var ui_size := _read_ui_viewport_size()
	var render_size := _read_render_viewport_size()
	if _has_mapped_sizes and ui_size.is_equal_approx(_mapped_ui_size) and render_size.is_equal_approx(_mapped_render_size):
		return
	_has_mapped_sizes = true
	_mapped_ui_size = ui_size
	_mapped_render_size = render_size
	if ui_size.x <= 0.0 or ui_size.y <= 0.0 or render_size.x <= 0.0 or render_size.y <= 0.0:
		_ui_to_render_viewport = Transform2D.IDENTITY
		return
	var scale := Vector2(render_size.x / ui_size.x, render_size.y / ui_size.y)
	_ui_to_render_viewport = Transform2D(Vector2(scale.x, 0.0), Vector2(0.0, scale.y), Vector2.ZERO)


func _ui_to_render_viewport_point(point: Vector2) -> Vector2:
	_ensure_render_mapping()
	return _ui_to_render_viewport * point


func _render_viewport_to_ui_point(point: Vector2) -> Vector2:
	_ensure_render_mapping()
	return _ui_to_render_viewport.affine_inverse() * point


func _ui_to_window_point(point: Vector2) -> Vector2:
	var viewport := _get_viewport()
	if viewport == null:
		return point
	return viewport.get_final_transform() * point


func _window_to_ui_point(point: Vector2) -> Vector2:
	var viewport := _get_viewport()
	if viewport == null:
		return point
	return viewport.get_final_transform().affine_inverse() * point


func _space_to_ui_point(screen_position: Vector2, space: CoordinateSpace) -> Vector2:
	match space:
		CoordinateSpace.WINDOW:
			return _window_to_ui_point(screen_position)
		CoordinateSpace.RENDER_VIEWPORT:
			return _render_viewport_to_ui_point(screen_position)
		_:
			return screen_position


func _ui_to_space(ui_point: Vector2, space: CoordinateSpace) -> Vector2:
	match space:
		CoordinateSpace.WINDOW:
			return _ui_to_window_point(ui_point)
		CoordinateSpace.RENDER_VIEWPORT:
			return _ui_to_render_viewport_point(ui_point)
		_:
			return ui_point


func _space_to_render_viewport_point(screen_position: Vector2, space: CoordinateSpace) -> Vector2:
	match space:
		CoordinateSpace.WINDOW:
			return _ui_to_render_viewport_point(_window_to_ui_point(screen_position))
		CoordinateSpace.UI:
			return _ui_to_render_viewport_point(screen_position)
		_:
			return screen_position


func _render_viewport_to_space(render_point: Vector2, space: CoordinateSpace) -> Vector2:
	match space:
		CoordinateSpace.WINDOW:
			return _ui_to_window_point(_render_viewport_to_ui_point(render_point))
		CoordinateSpace.UI:
			return _render_viewport_to_ui_point(render_point)
		_:
			return render_point
