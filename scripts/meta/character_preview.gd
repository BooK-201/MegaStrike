class_name CharacterPreview
extends Control

## 升级界面中央的 3D 角色预览：低分辨率 SubViewport 渲染后最近邻放大，与比赛画面共用像素网格（D-194）。
## 角色为与比赛单位同源的占位 3D 表现（胶囊身体 + 朝向相机的双眼），只读展示选中队员的体色与体型倍率；
## 不承载玩法状态，也不反向驱动任何逻辑。

## 像素化输出沿用 PitchView 的统一像素网格；固定每像素逻辑大小。
## 与比赛单位默认体色一致：玩家同 player.tscn，队友同 unit.tscn。
const BODY_COLOR_USER := Color(0.35, 1.0, 0.55, 1.0)
const BODY_COLOR_TEAMMATE := Color(0.2, 0.7, 1.0, 1.0)
## 与比赛透视单位一致的逻辑尺寸换算后的世界尺寸（视觉高度与碰撞半径）。
const BODY_HEIGHT := 2.5
const BODY_RADIUS := 0.625
## 正面略俯视的相机取景：角色正面朝向相机并保持垂直站立，同时能看到脚下阴影。
const CAMERA_FOV := 30.0
const CAMERA_DISTANCE := 5.4
const CAMERA_HEIGHT := 1.8
const CAMERA_TARGET_HEIGHT := 1.2

## 角色本体显示比例；只影响展示，不改变角色逻辑数值或碰撞。
@export var model_scale := 1.0
## 为 true 时角色正面朝向画面右侧；默认 false 保持正面朝向相机。
@export var face_right := false

var _viewport: SubViewport
var _display: TextureRect
var _world: Node3D
var _character_root: Node3D
var _camera: Camera3D
var _body: MeshInstance3D
var _body_mesh: CapsuleMesh
var _body_material: StandardMaterial3D
var _eye_material: StandardMaterial3D
var _eyes: Array[MeshInstance3D] = []
var _shadow: MeshInstance3D

## 在 _ready() 前调用 show_profile() 时暂存，待渲染节点创建后再应用。
var _pending_profile: UnitProfile


## 预览相机取景下角色本体在控件高度中的占比与中心位置（相对控件顶部的比例），
## 供拖拽预览按球场角色缩放并把角色本体中心对准鼠标（D-213）。
static func get_subject_screen_metrics(body_scale: float) -> Dictionary:
	var radius := BODY_RADIUS * maxf(body_scale, 0.01)
	var height := maxf(BODY_HEIGHT, radius * 2.0 + 0.001)
	var camera_position := Vector3(0.0, CAMERA_HEIGHT, CAMERA_DISTANCE)
	var target := Vector3(0.0, CAMERA_TARGET_HEIGHT, 0.0)
	var forward := (target - camera_position).normalized()
	var right := forward.cross(Vector3.UP).normalized()
	var camera_up := right.cross(forward).normalized()
	var tan_half := tan(deg_to_rad(CAMERA_FOV * 0.5))
	var bottom_ndc := _project_ndc_y(
		Vector3.ZERO, camera_position, forward, camera_up, tan_half)
	var top_ndc := _project_ndc_y(
		Vector3(0.0, height, 0.0), camera_position, forward, camera_up, tan_half)
	return {
		"height_fraction": clampf((top_ndc - bottom_ndc) * 0.5, 0.01, 1.0),
		"center_from_top": clampf(0.5 - (top_ndc + bottom_ndc) * 0.25, 0.0, 1.0),
	}


static func _project_ndc_y(
	point: Vector3, camera_position: Vector3, forward: Vector3, camera_up: Vector3, tan_half: float
) -> float:
	var offset := point - camera_position
	var depth := offset.dot(forward)
	if depth <= 0.001:
		return 0.0
	return offset.dot(camera_up) / (depth * tan_half)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_build_render_surface()
	_build_character()
	resized.connect(_update_viewport_size)
	visibility_changed.connect(_on_visibility_changed)
	_update_viewport_size()
	show_profile(_pending_profile)
	_on_visibility_changed()


## 显示指定队员的 3D 角色；profile 为 null 时隐藏角色。
func show_profile(profile: UnitProfile) -> void:
	_pending_profile = profile
	if _character_root == null:
		return
	if profile == null:
		_character_root.visible = false
		return
	_character_root.visible = true
	var body_color := BODY_COLOR_USER if profile.is_user else BODY_COLOR_TEAMMATE
	_body_material.albedo_color = body_color
	_eye_material.albedo_color = body_color.darkened(0.62)

	var body_scale := maxf(profile.body_scale, 0.01)
	var radius := BODY_RADIUS * body_scale
	var height := maxf(BODY_HEIGHT, radius * 2.0 + 0.001)
	_body_mesh.radius = radius
	_body_mesh.height = height
	_body.position = Vector3(0.0, height * 0.5, 0.0)

	# 双眼贴在朝向相机的正面（+Z）上，用来表明角色正面站位。
	var eye_radius := radius * 0.12
	var eye_x := radius * 0.36
	var eye_y := height * 0.5 + minf(radius * 0.3, maxf((height - radius * 2.0) * 0.25, 0.0))
	var eye_z := sqrt(maxf(radius * radius - eye_x * eye_x, 0.0))
	for index in range(_eyes.size()):
		var eye := _eyes[index]
		eye.scale = Vector3.ONE * (eye_radius * 2.0)
		eye.position = Vector3(-eye_x if index == 0 else eye_x, eye_y, eye_z)

	_shadow.scale = Vector3(radius * 2.3, 1.0, radius * 2.3)
	_shadow.position = Vector3(0.0, 0.012, 0.0)


func _build_render_surface() -> void:
	_viewport = SubViewport.new()
	_viewport.name = "PreviewViewport"
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.gui_disable_input = true
	_viewport.handle_input_locally = false
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_viewport.use_taa = false
	_viewport.use_debanding = false
	_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)

	_display = TextureRect.new()
	_display.name = "PreviewDisplay"
	_display.texture = _viewport.get_texture()
	_display.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_display.stretch_mode = TextureRect.STRETCH_SCALE
	_display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_display)
	_display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _build_character() -> void:
	_world = Node3D.new()
	_world.name = "PreviewWorld"
	_viewport.add_child(_world)

	_camera = Camera3D.new()
	_camera.name = "PreviewCamera"
	_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_camera.fov = CAMERA_FOV
	_camera.near = 0.05
	_camera.far = 50.0
	_world.add_child(_camera)
	_camera.position = Vector3(0.0, CAMERA_HEIGHT, CAMERA_DISTANCE)
	_camera.look_at(Vector3(0.0, CAMERA_TARGET_HEIGHT, 0.0), Vector3.UP)
	_camera.current = true

	_character_root = Node3D.new()
	_character_root.name = "PreviewCharacter"
	_character_root.scale = Vector3.ONE * maxf(model_scale, 0.01)
	if face_right:
		_character_root.rotation.y = PI * 0.5
	_world.add_child(_character_root)

	_body_material = _make_material(BODY_COLOR_TEAMMATE)
	_body_mesh = CapsuleMesh.new()
	_body_mesh.radial_segments = 16
	_body_mesh.rings = 6
	_body = MeshInstance3D.new()
	_body.name = "Body"
	_body.mesh = _body_mesh
	_body.material_override = _body_material
	_character_root.add_child(_body)

	_eye_material = _make_material(BODY_COLOR_TEAMMATE.darkened(0.62))
	var eye_mesh := SphereMesh.new()
	eye_mesh.radius = 0.5
	eye_mesh.height = 1.0
	eye_mesh.radial_segments = 12
	eye_mesh.rings = 6
	for eye_name in ["LeftEye", "RightEye"]:
		var eye := MeshInstance3D.new()
		eye.name = eye_name
		eye.mesh = eye_mesh
		eye.material_override = _eye_material
		_character_root.add_child(eye)
		_eyes.append(eye)

	_shadow = MeshInstance3D.new()
	_shadow.name = "Shadow"
	var shadow_mesh := CylinderMesh.new()
	shadow_mesh.top_radius = 0.5
	shadow_mesh.bottom_radius = 0.5
	shadow_mesh.height = 0.02
	shadow_mesh.radial_segments = 24
	_shadow.mesh = shadow_mesh
	_shadow.material_override = _make_material(Color(0.0, 0.0, 0.0, 0.28), true)
	_shadow.position = Vector3(0.0, 0.012, 0.0)
	_character_root.add_child(_shadow)


func _make_material(color: Color, transparent: bool = false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.transparency = (
		BaseMaterial3D.TRANSPARENCY_ALPHA if transparent
		else BaseMaterial3D.TRANSPARENCY_DISABLED)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return material


## 按显示区域与统一像素网格更新低分辨率渲染视口；固定每像素逻辑大小，窗口单方向拉伸不改变颗粒。
func _update_viewport_size() -> void:
	if _viewport == null or size.x <= 0.0 or size.y <= 0.0:
		return
	var pixel_scale := PitchView.get_ui_pixel_scale()
	if pixel_scale <= 0.0:
		return
	var target := Vector2i(
		maxi(roundi(size.x / pixel_scale), 1),
		maxi(roundi(size.y / pixel_scale), 1))
	if _viewport.size != target:
		_viewport.size = target


## 仅在本节点可见时持续渲染，隐藏后停更以节省开销；再次可见时立即恢复。
func _on_visibility_changed() -> void:
	if _viewport == null:
		return
	_viewport.render_target_update_mode = (
		SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED)
