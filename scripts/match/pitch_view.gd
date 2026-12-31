class_name PitchView
extends Node3D

## 透视 3D 表现执行层：持有透视 Camera3D，并提供逻辑平面、视觉高度与 3D 地面坐标之间的映射；
## 由 Pitch 的导出配置写入参数，按 2D 逻辑状态与 MapTerrain 的共享布局只读生成与同步 3D 最小可玩表现。
## 相机姿态由自动取景基线与导演状态（逻辑焦点偏移、相对取景距离的缩放倍率、屏幕像素震动）合成；
## 镜头节奏由 Pitch 统一调度，本节点只执行姿态合成，不决定镜头何时推近、拉远或震动。
## 本节点只读取逻辑状态，不反向驱动物理、AI、判定或流程；2D 路径保留为临时回退。

## 透视相机子节点名；场景预置或运行时创建在 Pitch/PitchView 下。
const CAMERA_NODE_NAME: StringName = &"PerspectiveCamera"
## 由 MapPreset 布局生成的静态地形视觉根节点名。
const TERRAIN_ROOT_NAME: StringName = &"TerrainVisual"
## 单位、球与地面提示等动态视觉根节点名。
const DYNAMIC_ROOT_NAME: StringName = &"DynamicVisuals"
## 低分辨率 3D 渲染视口节点名；透视相机、静态地形、动态视觉与地面投影提示都在其内渲染。
const PIXEL_VIEWPORT_NAME: StringName = &"PixelRenderViewport"
## 低分辨率画面显示层与显示节点名；位于根视口 UI 层之下、HUD 与清晰文字层之下。
const PIXEL_OUTPUT_LAYER_NAME: StringName = &"PixelOutputLayer"
const PIXEL_OUTPUT_NODE_NAME: StringName = &"PixelOutput"
## 低分辨率画面显示层在根视口的 CanvasLayer 层级（低于球场 UILayer 与作者工具面板）。
const PIXEL_OUTPUT_LAYER := 0
## 低分辨率渲染视口的最小像素边长。
const PIXEL_RENDER_MIN_SIZE := 1
## 当前标准低分辨率输出高度；UI 像素贴图共用这一网格基准，场景导出仍可单独覆盖。
## 按用户确认的 1:2 像素颗粒口径调整（基准逻辑高度 / 该高度 = 2）。
const DEFAULT_PIXEL_RENDER_HEIGHT := 320
## 读取项目基准视口尺寸失败时的兜底值；像素网格与居中的基准视场都按基准逻辑视口计算。
const BASE_UI_SIZE_FALLBACK := Vector2(960, 640)

## 地面盒体厚度，3D 世界单位。
const GROUND_THICKNESS := 0.25
## 地面阴影圆盘相对实体半径的放大比例。
const SHADOW_DISC_RADIUS_SCALE := 1.08
## 地面贴花的基础渲染优先级。
const SHADOW_RENDER_PRIORITY := 0
## 球拖尾：高于地面阴影、低于范围圈，保留深度测试由角色与墙体的不透明深度遮挡。
const BALL_TRAIL_RENDER_PRIORITY := 1
## 单位攻击范围与球判定圈贴地贴花：高于阴影与拖尾、低于弹簧跳跃/预警等地面提示；保留深度测试，由角色与墙体的不透明深度遮挡。
const GROUND_UNDER_ENTITY_FILL_RENDER_PRIORITY := 2
const GROUND_UNDER_ENTITY_OUTLINE_RENDER_PRIORITY := 3
const GROUND_HINT_FILL_RENDER_PRIORITY := 5
const GROUND_HINT_OUTLINE_RENDER_PRIORITY := 6

## 贴地层高度偏移，避免与地面共面闪烁；阴影圆盘抬高到低分辨率深度缓冲也能稳定区分的高度。
const SHADOW_DECAL_Y := 0.008
const BALL_TRAIL_Y := 0.010
const GROUND_UNDER_ENTITY_FILL_Y := 0.012
const GROUND_UNDER_ENTITY_OUTLINE_Y := 0.015
const JUMP_RING_Y := 0.018
const PREVIEW_FILL_Y := 0.021
const PREVIEW_OUTLINE_Y := 0.024
## 共享材质缓存与动态视觉条目池的上限，防止长时间对局无限增长。
const MATERIAL_CACHE_LIMIT := 256
const VISUAL_POOL_LIMIT := 16

## 环形贴花内圈比例与圆盘细分段数。
const DECAL_RING_INNER_SCALE := 0.94
## 球判定圈环带内径比例：球半径较小，比通用贴花环更宽以维持约 1 个显示像素的圈线。
const BALL_CONTACT_RING_INNER_SCALE := 0.85
const DISC_SEGMENTS := 48
## 地面线段盒体的厚度，3D 世界单位。
const TRAIL_THICKNESS := 0.012
## 血条底部与模型顶部之间的视觉间隙。
const HEALTH_BAR_VERTICAL_GAP := 12.0
## 弹簧跳跃预览连线宽度（逻辑单位，与 2D 线宽一致）。
const SPRING_PREVIEW_TRAIL_WIDTH := 1.6
## 弹簧跳跃预览垫底中心点相对单位本体半径的最小逻辑半径（与 2D 提示一致）。
const SPRING_PREVIEW_CENTER_MIN_RADIUS := 3.0

## 弹簧跳跃预览中心小圆透明度（浅色描边色再乘该比例，与 2D 提示一致）。
const PREVIEW_TARGET_ALPHA := 0.55
## 场地地面默认颜色。
const DEFAULT_FIELD_GROUND_COLOR := Color(0.3, 0.3, 0.3, 1.0)
## 背景地面占位颜色（与界面底色一致）；可在节点导出调整，正式背景美术另行替换。
const DEFAULT_BACKGROUND_COLOR := Color(0.047, 0.055, 0.078, 1.0)
## 外围背景地面的水平尺寸与相对球场地面的下沉量（世界单位，避免低分辨率深度缓冲下与球场地面共面）。
const BACKGROUND_GROUND_EXTENT := 800.0
const BACKGROUND_GROUND_DROP := 0.1
## 背景地面棋盘格尺寸（世界单位）与浅色格子的提亮比例；占位背景纹理，与界面底色同色系。
const BACKGROUND_GROUND_CELL_SIZE := 2.5
const BACKGROUND_CHECKER_LIGHTEN := 0.06
## 球场外观主题表默认路径；未在节点上指定 theme_table 时按此加载，缺失则回退纯色外观。
const PITCH_THEME_TABLE_PATH := "res://scenes/match/pitch_theme_table.tres"
## 球场外观层卡通渲染与后处理描边着色器（只用于 3D 表现层）。
const PITCH_TOON_SHADER: Shader = preload("res://scripts/match/shaders/pitch_toon.gdshader")
const PITCH_POST_OUTLINE_SHADER: Shader = preload("res://scripts/match/shaders/pitch_post_outline.gdshader")
## 后处理描边全屏四边形节点名（挂在透视相机下）与渲染优先级（透明阶段最先，先于屏障/阴影/技能特效）。
const OUTLINE_POST_NODE_NAME := &"OutlinePostProcess"
const POST_OUTLINE_COLOR := Color(0.16, 0.1, 0.07, 1.0)
const POST_OUTLINE_RENDER_PRIORITY := -100
## 场地外围围边的世界偏移（略低于地面顶面）。
const APRON_GROUND_OFFSET := -0.02
## 围边贴图一次平铺覆盖的格数。
const APRON_TILE_CELLS := 2.0
## 圆柱格 3D 表现的环绕分段数，与默认圆柱网格一致。
const CYLINDER_VISUAL_SEGMENTS := 16
## 屏障轮廓无贴图时的程序渐隐带数。
const BARRIER_FALLBACK_GRADIENT_STEPS := 16
## 自动取景求解的数值容差与迭代上限。
const FIT_EPSILON := 0.00001
const FIT_CENTER_TOLERANCE := 0.002
const FIT_MAX_ITERATIONS := 8
const FIT_DERIVATIVE_GUARD := 0.000001
## 导演相对缩放倍率的下限，避免除零与相机距离无穷大。
const DIRECTOR_MIN_ZOOM_FACTOR := 0.0001

## 透视相机姿态（位置/朝向）或投影映射发生变化时发出；供 Pitch 转发给准备交互层刷新投影与点击区。
signal camera_pose_changed

## 透视地面底色；可在节点导出调整。
@export var field_ground_color: Color = DEFAULT_FIELD_GROUND_COLOR
## 视场外背景地面与环境底色；可在节点导出调整。
@export var background_color: Color = DEFAULT_BACKGROUND_COLOR
## 墙体与球门的视觉高度（逻辑单位，经独立视觉高度比例换算）。
@export var wall_visual_height: float = 36.0
## 角色胶囊体的视觉高度（逻辑单位）。
@export var unit_visual_height: float = 50.0
## 跳跃时模型相对地面的最大视觉抬升（逻辑单位）。
@export var jump_visual_height: float = 40.0
## 地面阴影的不透明度比例。
@export var shadow_opacity: float = 0.28
## 流程/观察/准备指定取景区域时，在目标区域四周保留的内缩比例。
@export var view_fit_margin_ratio: float = 0.05
## 全视口自动取景的默认横向/纵向留边比例；调试面板的“重置视角参数”也回到这两个默认值。
const DEFAULT_VIEW_FIT_HORIZONTAL_MARGIN_RATIO := 0.01
const DEFAULT_VIEW_FIT_VERTICAL_MARGIN_RATIO := 0.05
## 全视口自动取景的横向留边比例（相对目标区域短边）；比纵向留边更小，使球场在完整入镜的前提下横向填得更满。
@export var view_fit_horizontal_margin_ratio: float = DEFAULT_VIEW_FIT_HORIZONTAL_MARGIN_RATIO
## 全视口自动取景的纵向留边比例（相对目标区域短边）。
@export var view_fit_vertical_margin_ratio: float = DEFAULT_VIEW_FIT_VERTICAL_MARGIN_RATIO
## 是否启用透视 3D 统一像素化输出（低分辨率 SubViewport + 最近邻放大铺满 UI）；关闭时直接渲染到根视口。
@export var pixel_output_enabled: bool = true
## 低分辨率渲染视口的竖直像素数；宽度按当前根视口 UI 可见区域宽高比自动换算。
@export var pixel_render_height: int = DEFAULT_PIXEL_RENDER_HEIGHT
## 调试一键对比循环的各档低分辨率高度（竖直像素数，宽度按 UI 宽高比换算）；0 或非正值忽略。
@export var pixel_debug_height_presets: PackedInt32Array = PackedInt32Array([320, 256, 213, 160])
## 球场外观主题表；为空时按 PITCH_THEME_TABLE_PATH 加载，解析到主题才启用贴图外观，否则保留纯色回退。
@export var theme_table: PitchThemeTable
## 静态屏障外轮廓的可见高度相对墙高的比例；轮廓从地面起向上渐隐。
@export_range(0.05, 1.5, 0.05) var barrier_outline_height_ratio: float = 1.0

## 逻辑平面单位到 3D 世界单位的换算比例。
var logic_to_world_scale: float = 1.0
## 逻辑原点对应的 3D 地面偏移；Y 分量即逻辑地面高度。
var logic_plane_offset: Vector3 = Vector3.ZERO
## 独立视觉高度到 3D 垂直轴的换算比例。
var vertical_offset_scale: float = 1.0
## 透视相机垂直视野角，单位：度。
var field_of_view: float = 75.0
## 相机向下俯视的俯角，单位：度。
var pitch_angle: float = 60.0
## 相机绕 3D 竖轴的偏航角，单位：度；0 时沿 -Z 方向看向逻辑原点。
var yaw_angle: float = 0.0
## 自动取景的最近距离，3D 世界单位；球场完整入镜需要更远时按取景结果放大。
var view_distance: float = 10.0
## 近裁剪面距离。
var near_clip_distance: float = 0.1
## 远裁剪面距离。
var far_clip_distance: float = 200.0

var _perspective_camera: Camera3D
var _active := false
var _map_terrain: MapTerrain
var _terrain_root: Node3D
var _dynamic_root: Node3D

## 低分辨率渲染视口与根视口最近邻显示层；未启用像素化输出时保持为 null。
var _pixel_viewport: SubViewport
var _pixel_output_layer: CanvasLayer
var _pixel_output_rect: TextureRect
var _pixel_render_size := Vector2i.ZERO
## 当前生效的低分辨率渲染高度（竖直像素数）；0 表示调试对比的全分辨率（按 UI 尺寸渲染）。
## 初始取导出 pixel_render_height；调试循环可在全分辨率与各档高度间切换。
var _pixel_render_height_now := 0
## 由 Pitch 写入的局部投影适配层；用于自动取景目标区域从 UI 坐标换算到渲染视口坐标。
var _projection: PitchProjection

var _unit_box_mesh: BoxMesh
var _background_ground_mesh: PlaneMesh
var _unit_cylinder_mesh: CylinderMesh
var _unit_sphere_mesh: SphereMesh
var _unit_disc_mesh: ArrayMesh
var _unit_ring_mesh: ArrayMesh
var _ball_ring_mesh: ArrayMesh
var _unit_crescent_mesh: ArrayMesh

var _ground_material: StandardMaterial3D
var _background_material: StandardMaterial3D
var _background_environment: Environment
var _background_texture_color := Color.WHITE
var _has_background_texture := false
var _wall_material: StandardMaterial3D
var _barrier_material: StandardMaterial3D
var _bounce_material: StandardMaterial3D
var _goal_material: StandardMaterial3D
var _wall_top_material: ShaderMaterial
var _wall_side_material: ShaderMaterial
var _bounce_top_material: ShaderMaterial
var _bounce_side_material: ShaderMaterial
var _goal_top_material: ShaderMaterial
var _goal_side_material: ShaderMaterial
var _apron_material: StandardMaterial3D
var _post_outline_material: ShaderMaterial
var _post_outline_quad: MeshInstance3D
var _white_texture: Texture2D
var _shadow_material: StandardMaterial3D
var _active_theme: PitchTheme
var _theme_table_loaded: PitchThemeTable
var _theme_table_load_attempted := false
## 开发期美术重载记录的原始贴图源路径（主题 id → {字段: 源 PNG 路径}），重复重载时不再依赖已被替换贴图的 resource_path。
var _theme_texture_source_paths := {}
## 按颜色/渲染优先级/深度测试缓存共享的无光照材质；动态变色实体保留自有材质。
var _shared_materials := {}
## 动态视觉条目池：按产物种类复用根节点与子网格，减少高频生成/销毁的节点分配。
var _visual_pools := {}
## 最近一次构建静态地形的 MapTerrain，同一实例重复绑定时跳过重建。
var _built_terrain: MapTerrain

var _unit_visuals := {}
var _ball_visuals := {}
var _barrier_visuals := {}
var _summon_visuals := {}
var _projectile_visuals := {}
var _preview_visuals := {}
var _telegraph_visuals := {}

var _viewport: Viewport
var _fit_plane_bounds := Rect2()
var _has_fit_bounds := false
var _fit_top_height := 0.0
var _fit_view_area := Rect2()
var _has_fit_view_area := false
var _fit_focus_plane := Vector2.ZERO
var _fit_camera_distance := 10.0
var _fit_valid := false
## 当前自动取景与相机姿态使用的俯角；负值表示尚未由流程覆盖，沿用 pitch_angle。
var _camera_pitch_angle := -1.0

## 导演状态：逻辑平面焦点偏移（相对自动取景基线焦点）。
var _director_focus_offset := Vector2.ZERO
## 导演状态：相对自动取景基线的缩放倍率；1 为取景基准距离，越大距离越近。
var _director_zoom_factor := 1.0
## 导演状态：屏幕像素震动偏移（+X 向右、+Y 向下）。
var _director_shake_px := Vector2.ZERO
## 调试用额外取景拉近倍率；1 为自动取景基线，大于 1 时更近并可能裁切球场；只由调试面板写入。
var debug_view_zoom: float = 1.0
## 最近一次写入相机的变换；用于只在姿态或映射实际变化时发出通知。
var _last_applied_transform := Transform3D()
var _has_last_applied_transform := false


func _ready() -> void:
	_viewport = get_viewport()
	if _viewport != null and not _viewport.size_changed.is_connected(_on_viewport_size_changed):
		_viewport.size_changed.connect(_on_viewport_size_changed)
	_pixel_render_height_now = pixel_render_height if pixel_output_enabled else 0
	_ensure_render_surface()
	refresh_camera()
	_ensure_visual_roots()
	_ensure_visual_resources()
	visible = false
	_active = false
	set_process(false)
	_update_pixel_output_state()


func _exit_tree() -> void:
	if _viewport != null and is_instance_valid(_viewport):
		if _viewport.size_changed.is_connected(_on_viewport_size_changed):
			_viewport.size_changed.disconnect(_on_viewport_size_changed)
	_viewport = null
	_pixel_viewport = null
	_pixel_output_layer = null
	_pixel_output_rect = null
	_visual_pools.clear()


func _process(_delta: float) -> void:
	if not _active:
		return
	_sync_all()


## 立即同步一次只读 3D 表现；供阵容变化等需要在当帧显示新单位时调用。
func sync_now() -> void:
	if not _active or not is_inside_tree():
		return
	_sync_all()


## 返回透视相机；尚未创建时返回 null。
func get_perspective_camera() -> Camera3D:
	return _perspective_camera


## 由 Pitch 写入局部投影适配层；自动取景区域换算复用同一坐标桥接。
func set_projection(projection: PitchProjection) -> void:
	_projection = projection


## 返回当前 3D 渲染所在视口：启用像素化输出时为低分辨率 SubViewport，否则为根视口。
func get_render_viewport() -> Viewport:
	if _pixel_viewport != null and is_instance_valid(_pixel_viewport):
		return _pixel_viewport
	return _viewport


## 当前是否启用低分辨率像素化渲染；关闭时（调试对比）按 UI 全分辨率渲染到同一视口。
func is_pixel_output_enabled() -> bool:
	return (
		_pixel_viewport != null
		and is_instance_valid(_pixel_viewport)
		and _pixel_render_height_now > 0)


## 当前低分辨率渲染视口像素尺寸；全分辨率对比档返回 UI 尺寸，未启用像素化输出时返回 ZERO。
func get_pixel_render_size() -> Vector2i:
	if _pixel_viewport == null or not is_instance_valid(_pixel_viewport):
		return Vector2i.ZERO
	return _pixel_render_size


## 调试对比开关：在默认低分辨率像素化与 UI 全分辨率之间切换；不改变相机姿态、逻辑或输入映射。
func set_pixel_output_enabled(enabled: bool) -> void:
	if _pixel_viewport == null or not is_instance_valid(_pixel_viewport):
		pixel_output_enabled = enabled
		_pixel_render_height_now = pixel_render_height if enabled else 0
		return
	_apply_pixel_render_height(pixel_render_height if enabled else 0)


## 调试一键对比：按导出档位循环切换 UI 全分辨率与各档低分辨率渲染尺寸；不改相机姿态、逻辑或输入映射。
func cycle_pixel_output_debug() -> void:
	if _pixel_viewport == null or not is_instance_valid(_pixel_viewport):
		return
	var modes: Array[int] = [0]
	for preset in pixel_debug_height_presets:
		if preset > 0 and not modes.has(preset):
			modes.append(preset)
	var current_index := modes.find(_pixel_render_height_now)
	var next_index := 0
	if current_index >= 0:
		next_index = (current_index + 1) % modes.size()
	_apply_pixel_render_height(modes[next_index])


func _apply_pixel_render_height(height: int) -> void:
	var normalized := maxi(height, 0)
	if _pixel_render_height_now == normalized:
		return
	_pixel_render_height_now = normalized
	_update_pixel_render_size()
	refresh_view_mapping()


## 由 Pitch 控制激活状态：开启时显示并每帧只读同步 3D 表现，关闭时隐藏并停止同步（临时回退到 2D）。
func set_active(active: bool) -> void:
	_active = active
	visible = active
	set_process(active)
	if not is_inside_tree():
		return
	_ensure_render_surface()
	_ensure_visual_roots()
	_ensure_visual_resources()
	if active:
		refresh_camera()
		_sync_all()
	_update_pixel_output_state()


## 首次启用像素化输出时创建低分辨率 SubViewport 与根视口最近邻显示层；关闭该导出时保持旧直接渲染路径。
func _ensure_render_surface() -> void:
	if not pixel_output_enabled:
		return
	if _pixel_viewport == null or not is_instance_valid(_pixel_viewport):
		_pixel_viewport = SubViewport.new()
		_pixel_viewport.name = PIXEL_VIEWPORT_NAME
		# 共享根视口 World3D，3D 子节点仍由透视相机在同一世界内渲染；不改变项目渲染器或环境。
		_pixel_viewport.own_world_3d = false
		_pixel_viewport.transparent_bg = false
		_pixel_viewport.gui_disable_input = true
		_pixel_viewport.handle_input_locally = false
		_pixel_viewport.msaa_3d = Viewport.MSAA_DISABLED
		_pixel_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		_pixel_viewport.use_taa = false
		_pixel_viewport.use_debanding = false
		_pixel_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
		_pixel_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(_pixel_viewport)
	if _pixel_output_layer == null or not is_instance_valid(_pixel_output_layer):
		_pixel_output_layer = CanvasLayer.new()
		_pixel_output_layer.name = PIXEL_OUTPUT_LAYER_NAME
		_pixel_output_layer.layer = PIXEL_OUTPUT_LAYER
		_pixel_output_layer.visible = false
		add_child(_pixel_output_layer)
		_pixel_output_rect = TextureRect.new()
		_pixel_output_rect.name = PIXEL_OUTPUT_NODE_NAME
		_pixel_output_rect.texture = _pixel_viewport.get_texture()
		_pixel_output_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_pixel_output_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_pixel_output_rect.stretch_mode = TextureRect.STRETCH_SCALE
		_pixel_output_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pixel_output_layer.add_child(_pixel_output_rect)
		_pixel_output_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## 按基准逻辑像素大小与根视口 UI 可见区域换算低分辨率渲染尺寸；关闭像素化对比时按 UI 全分辨率渲染到同一视口。
func _update_pixel_render_size() -> void:
	if _pixel_viewport == null or not is_instance_valid(_pixel_viewport):
		return
	var ui_size := _get_ui_viewport_size()
	if ui_size.x <= 0.0 or ui_size.y <= 0.0:
		return
	var target := Vector2i.ZERO
	if _pixel_render_height_now > 0:
		# 固定单像素的逻辑大小：只扩宽/扩高时增加低分辨率像素数，不放大像素颗粒。
		var base_height := get_base_ui_height()
		var height := maxi(
			roundi(float(_pixel_render_height_now) * ui_size.y / base_height),
			PIXEL_RENDER_MIN_SIZE)
		var width := maxi(roundi(float(height) * ui_size.x / ui_size.y), PIXEL_RENDER_MIN_SIZE)
		target = Vector2i(width, height)
	else:
		target = Vector2i(
			maxi(roundi(ui_size.x), PIXEL_RENDER_MIN_SIZE),
			maxi(roundi(ui_size.y), PIXEL_RENDER_MIN_SIZE))
	if _pixel_render_size == target:
		return
	_pixel_render_size = target
	_pixel_viewport.size = target
	_update_post_outline_params()


## 基准逻辑视口尺寸（项目视口尺寸）；窗口扩宽/扩高时逻辑可见区域变大，但基准视场与像素网格逻辑尺寸保持不变。
static func get_base_ui_size() -> Vector2:
	var width: Variant = ProjectSettings.get_setting(
		"display/window/size/viewport_width", BASE_UI_SIZE_FALLBACK.x)
	var height: Variant = ProjectSettings.get_setting(
		"display/window/size/viewport_height", BASE_UI_SIZE_FALLBACK.y)
	var size_x := float(BASE_UI_SIZE_FALLBACK.x) if width == null else maxf(float(width), 1.0)
	var size_y := float(BASE_UI_SIZE_FALLBACK.y) if height == null else maxf(float(height), 1.0)
	return Vector2(size_x, size_y)


static func get_base_ui_height() -> float:
	return get_base_ui_size().y


## UI 像素贴图每 1 个源像素对应的逻辑 UI 单位；与低分辨率 3D 像素网格共用基准逻辑高度。
static func get_ui_pixel_scale() -> float:
	if DEFAULT_PIXEL_RENDER_HEIGHT <= 0:
		return 1.0
	return get_base_ui_height() / float(DEFAULT_PIXEL_RENDER_HEIGHT)


## 根视口 UI 可见区域尺寸（内容缩放后的 Canvas 坐标；未启用内容缩放时即窗口客户区逻辑尺寸）。
func _get_ui_viewport_size() -> Vector2:
	var viewport: Viewport = null
	if _viewport != null and is_instance_valid(_viewport):
		viewport = _viewport
	elif is_inside_tree():
		viewport = get_viewport()
	if viewport == null:
		return Vector2.ZERO
	return viewport.get_visible_rect().size


## 同步低分辨率画面显示层与渲染视口更新模式；停用或回退 2D 时停止离屏渲染并隐藏显示层。
func _update_pixel_output_state() -> void:
	if _pixel_viewport == null or not is_instance_valid(_pixel_viewport):
		return
	if _pixel_output_layer != null and is_instance_valid(_pixel_output_layer):
		_pixel_output_layer.visible = _active
	if _pixel_output_rect != null and is_instance_valid(_pixel_output_rect):
		_pixel_output_rect.visible = _active
	_pixel_viewport.render_target_update_mode = (
		SubViewport.UPDATE_ALWAYS if _active else SubViewport.UPDATE_DISABLED)
	_update_post_outline_params()


## 绑定由 MapPreset 与碰撞共用的 MapTerrain；布局只从这里读取，不复制地图数据。
func set_map_terrain(terrain: MapTerrain) -> void:
	if (
		terrain != null
		and terrain == _built_terrain
		and _terrain_root != null
		and is_instance_valid(_terrain_root)
		and _terrain_root.get_child_count() > 0
	):
		_map_terrain = terrain
		return
	_map_terrain = terrain
	if not is_inside_tree():
		return
	_ensure_visual_roots()
	_ensure_visual_resources()
	_rebuild_terrain()


## 由流程层指定透视取景的目标区域（根视口逻辑坐标）；无效区域回退全视口。
## target_pitch_angle 小于 0 时回到节点导出的正常比赛俯角。
func set_fit_view_area(area: Rect2, target_pitch_angle: float = -1.0) -> void:
	var angle_changed := _set_fit_target_pitch_angle(target_pitch_angle)
	var valid := (
		area.size.x > 0.0 and area.size.y > 0.0
		and area.position.is_finite() and area.size.is_finite())
	if (
		not angle_changed
		and valid and _has_fit_view_area and _fit_view_area.is_equal_approx(area)
	):
		return
	_fit_view_area = area
	_has_fit_view_area = valid
	_update_pixel_render_size()
	_update_fit_view()
	_apply_camera_pose()


## 清除流程层指定的取景目标区域，恢复全视口自动取景与正常比赛俯角。
func clear_fit_view_area(target_pitch_angle: float = -1.0) -> void:
	var angle_changed := _set_fit_target_pitch_angle(target_pitch_angle)
	if not _has_fit_view_area and not angle_changed:
		return
	_has_fit_view_area = false
	_fit_view_area = Rect2()
	_update_pixel_render_size()
	_update_fit_view()
	_apply_camera_pose()


## 同时设置导演的焦点偏移与相对缩放倍率并立即应用（由 Pitch 在镜头开始时写入）。
func set_director_framing(focus_offset: Vector2, zoom_factor: float) -> void:
	if focus_offset.is_finite():
		_director_focus_offset = focus_offset
	if not (is_nan(zoom_factor) or is_inf(zoom_factor)):
		_director_zoom_factor = maxf(zoom_factor, DIRECTOR_MIN_ZOOM_FACTOR)
	_apply_camera_pose()


## 设置导演的逻辑平面焦点偏移并立即应用；镜头补间每步直接调用，不依赖节点 _process。
func set_director_focus_offset(focus_offset: Vector2) -> void:
	if not focus_offset.is_finite():
		return
	_director_focus_offset = focus_offset
	_apply_camera_pose()


## 设置导演相对取景基线的缩放倍率并立即应用；镜头补间每步直接调用，不依赖节点 _process。
func set_director_zoom_factor(zoom_factor: float) -> void:
	if is_nan(zoom_factor) or is_inf(zoom_factor):
		return
	_director_zoom_factor = maxf(zoom_factor, DIRECTOR_MIN_ZOOM_FACTOR)
	_apply_camera_pose()


## 镜头补间中的当前俯角；只改变姿态，不按过渡中的角度反复重算自动取景基线。
func set_director_pitch_angle(value: float) -> void:
	if is_nan(value) or is_inf(value):
		return
	_camera_pitch_angle = clampf(value, 0.0, 90.0)
	_apply_camera_pose()


## 当前相机俯角；供 Pitch 读取补间起点。
func get_camera_pitch_angle() -> float:
	return _get_camera_pitch_angle()


## 设置导演屏幕像素震动偏移并立即应用；0 时回到无震动姿态。
func set_director_shake_offset(shake_px: Vector2) -> void:
	_director_shake_px = shake_px if shake_px.is_finite() else Vector2.ZERO
	_apply_camera_pose()


## 清空全部导演状态（焦点偏移归零、倍率回到 1、震动归零）并立即应用取景基准。
func reset_director_state() -> void:
	_director_focus_offset = Vector2.ZERO
	_director_zoom_factor = 1.0
	_director_shake_px = Vector2.ZERO
	_apply_camera_pose()


## 调试：设置俯角与视野角并立即重算自动取景；只改本场表现，不写回任何导出默认值。
func set_debug_view_angles(pitch_angle_deg: float, fov_deg: float) -> void:
	pitch_angle = clampf(pitch_angle_deg, 0.0, 90.0)
	_camera_pitch_angle = pitch_angle
	field_of_view = clampf(fov_deg, 1.0, 179.0)
	refresh_camera()


## 调试：设置全视口取景的横/纵留边比例与额外拉近倍率并立即重算；大于 1 的拉近倍率可能裁切球场。
func set_debug_fit_settings(
	horizontal_margin_ratio: float,
	vertical_margin_ratio: float,
	zoom_factor: float
) -> void:
	view_fit_horizontal_margin_ratio = clampf(horizontal_margin_ratio, 0.0, 0.45)
	view_fit_vertical_margin_ratio = clampf(vertical_margin_ratio, 0.0, 0.45)
	debug_view_zoom = clampf(zoom_factor, DIRECTOR_MIN_ZOOM_FACTOR, 10.0)
	refresh_camera()


## 当前视角参数快照；供调试面板初始化滑块与重置。
func get_debug_view_settings() -> Dictionary:
	return {
		"pitch_angle": pitch_angle,
		"field_of_view": field_of_view,
		"horizontal_margin_ratio": view_fit_horizontal_margin_ratio,
		"vertical_margin_ratio": view_fit_vertical_margin_ratio,
		"zoom_factor": debug_view_zoom,
	}


## 当前导演状态快照，供 Pitch 作为补间起点。
func get_director_state() -> Dictionary:
	return {
		"focus_offset": _director_focus_offset,
		"zoom_factor": _director_zoom_factor,
		"shake_px": _director_shake_px,
	}


## 当前自动取景基线（不含导演状态）的焦点平面与相机距离。
func get_fit_pose() -> Dictionary:
	return _resolve_fit_pose()


## 当前合成后的相机位姿参数（焦点平面、相机距离、是否取景有效及导演状态）。
func get_camera_pose() -> Dictionary:
	var base := _resolve_fit_pose()
	var base_focus: Vector2 = base["focus_plane"]
	var base_distance: float = base["distance"]
	var zoom_factor := maxf(_director_zoom_factor, DIRECTOR_MIN_ZOOM_FACTOR)
	var distance := maxf(base_distance / zoom_factor, near_clip_distance + 0.01)
	return {
		"focus_plane": base_focus + _director_focus_offset,
		"distance": distance,
		"fit_valid": bool(base["fit_valid"]),
		"focus_offset": _director_focus_offset,
		"zoom_factor": zoom_factor,
		"shake_px": _director_shake_px,
	}


## 切换到新的取景目标区域（或全视口）并保留当前画面姿态：以旧姿态相对新取景基线重算导演偏移，
## 返回可供 Pitch 补间归零的偏移字典；不改变相机当前画面。
func switch_fit_view_area(
	area: Rect2,
	use_area: bool,
	target_pitch_angle: float = -1.0
) -> Dictionary:
	var before := get_camera_pose()
	var before_focus: Vector2 = before["focus_plane"]
	var before_distance: float = before["distance"]
	var previous_pitch := _get_camera_pitch_angle()
	var desired_pitch := _resolve_fit_target_pitch_angle(target_pitch_angle)
	var area_valid := (
		use_area
		and area.size.x > 0.0 and area.size.y > 0.0
		and area.position.is_finite() and area.size.is_finite())
	_fit_view_area = area if area_valid else Rect2()
	_has_fit_view_area = area_valid
	# 自动取景直接按目标俯角求基线；随后恢复旧俯角，保证切换瞬间画面姿态不变。
	_camera_pitch_angle = desired_pitch
	_update_pixel_render_size()
	_update_fit_view()
	var base := _resolve_fit_pose()
	var base_focus: Vector2 = base["focus_plane"]
	var base_distance: float = base["distance"]
	_director_focus_offset = before_focus - base_focus
	_director_zoom_factor = maxf(
		base_distance / maxf(before_distance, DIRECTOR_MIN_ZOOM_FACTOR),
		DIRECTOR_MIN_ZOOM_FACTOR)
	_camera_pitch_angle = previous_pitch
	_apply_camera_pose()
	return {
		"focus_offset": _director_focus_offset,
		"zoom_factor": _director_zoom_factor,
		"pitch_angle": previous_pitch,
		"target_pitch_angle": desired_pitch,
	}


## 刷新投影映射：同步低分辨率渲染尺寸、重算自动取景并按当前导演状态重应用姿态；即使相机变换不变也通知映射已刷新。
func refresh_view_mapping() -> void:
	_ensure_render_surface()
	_ensure_camera()
	_update_pixel_render_size()
	_update_pixel_output_state()
	_update_fit_view()
	_apply_camera_pose(true)


func _get_camera_pitch_angle() -> float:
	return _camera_pitch_angle if _camera_pitch_angle >= 0.0 else pitch_angle


func _resolve_fit_target_pitch_angle(value: float) -> float:
	var resolved := pitch_angle
	if not is_nan(value) and not is_inf(value) and value >= 0.0:
		resolved = value
	return clampf(resolved, 0.0, 90.0)


func _set_fit_target_pitch_angle(value: float) -> bool:
	var previous := _get_camera_pitch_angle()
	_camera_pitch_angle = _resolve_fit_target_pitch_angle(value)
	return not is_equal_approx(previous, _camera_pitch_angle)


func _resolve_fit_pose() -> Dictionary:
	var zoom := maxf(debug_view_zoom, DIRECTOR_MIN_ZOOM_FACTOR)
	if _fit_valid:
		return {
			"focus_plane": _fit_focus_plane,
			"distance": _fit_camera_distance / zoom,
			"fit_valid": true,
		}
	return {
		"focus_plane": Vector2.ZERO,
		"distance": maxf(view_distance, near_clip_distance + 0.01) / zoom,
		"fit_valid": false,
	}


## 逻辑平面坐标 → 3D 地面坐标；+X→3D X、+Y→3D Z，地面高度取 logic_plane_offset.y。
func plane_to_ground(plane_position: Vector2) -> Vector3:
	return logic_plane_offset + Vector3(
		plane_position.x * logic_to_world_scale,
		0.0,
		plane_position.y * logic_to_world_scale)


## 3D 地面坐标 → 逻辑平面坐标；只取 XZ 平面分量。
func ground_to_plane(ground_position: Vector3) -> Vector2:
	if is_zero_approx(logic_to_world_scale):
		return Vector2.ZERO
	var local := ground_position - logic_plane_offset
	return Vector2(local.x / logic_to_world_scale, local.z / logic_to_world_scale)


## 逻辑地面所在的 3D 水平面高度（Y 坐标）。
func get_ground_height() -> float:
	return logic_plane_offset.y


## 独立视觉高度（逻辑单位）→ 3D 垂直轴上的高度偏移（3D 世界单位）。
func visual_height_to_vertical(visual_height: float) -> float:
	return visual_height * vertical_offset_scale


## 独立视觉高度 → 3D 垂直轴偏移向量。
func visual_height_to_world_offset(visual_height: float) -> Vector3:
	return Vector3(0.0, visual_height_to_vertical(visual_height), 0.0)


## 逻辑平面位置叠加独立视觉高度后的 3D 表现坐标。
func plane_and_height_to_world(plane_position: Vector2, visual_height: float) -> Vector3:
	return plane_to_ground(plane_position) + visual_height_to_world_offset(visual_height)


## 返回球门数字在球门盒体中心的世界锚点；只供屏幕空间表现使用。
func get_goal_anchor_world(goal: Goal) -> Variant:
	if goal == null:
		return null
	var wall_height := maxf(visual_height_to_vertical(wall_visual_height), 0.001)
	return plane_to_ground(goal.global_position) + Vector3(0.0, wall_height * 0.5, 0.0)


## 确保透视相机存在并应用全部相机参数与静态姿态；禁止使用正交投影。
func refresh_camera() -> void:
	_ensure_render_surface()
	_ensure_camera()
	if _perspective_camera == null:
		return
	# D-181：表现相机固定为透视投影，不提供正交切换。
	_perspective_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	_perspective_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_perspective_camera.fov = _get_camera_field_of_view()
	_perspective_camera.near = near_clip_distance
	_perspective_camera.far = far_clip_distance
	_update_pixel_render_size()
	_update_fit_view()
	_apply_camera_pose()


func _apply_camera_pose(force_notify: bool = false) -> void:
	if _perspective_camera == null:
		return
	var camera_fov := _get_camera_field_of_view()
	if not is_equal_approx(_perspective_camera.fov, camera_fov):
		_perspective_camera.fov = camera_fov
	var forward := _get_camera_forward()
	var pose := get_camera_pose()
	var focus_plane: Vector2 = pose["focus_plane"]
	var distance: float = pose["distance"]
	var focus := plane_to_ground(focus_plane)
	var basis := _get_camera_basis(forward)
	var camera_position := focus - forward * distance
	var shake_px: Vector2 = pose["shake_px"]
	if not shake_px.is_zero_approx():
		# 震动幅度按 UI 屏幕像素换算，保持与 D-186 相同的屏幕位移；低分辨率渲染不改变镜头节奏。
		var viewport_size := _get_ui_viewport_size()
		if viewport_size.y > 0.0:
			# 屏幕像素震动换算为相机局部右/上轴的世界位移；正值向右/向下对应内容偏移方向与 2D 一致。
			var world_per_pixel := (
				2.0 * distance * tan(deg_to_rad(camera_fov) * 0.5) / viewport_size.y)
			camera_position += basis.x * (shake_px.x * world_per_pixel)
			camera_position -= basis.y * (shake_px.y * world_per_pixel)
	var new_transform := Transform3D(basis, camera_position)
	_perspective_camera.transform = new_transform
	if (
		force_notify
		or not _has_last_applied_transform
		or not _is_transform_approx_equal(_last_applied_transform, new_transform)
	):
		_last_applied_transform = new_transform
		_has_last_applied_transform = true
		camera_pose_changed.emit()


func _is_transform_approx_equal(left: Transform3D, right: Transform3D) -> bool:
	return (
		left.origin.is_equal_approx(right.origin)
		and left.basis.x.is_equal_approx(right.basis.x)
		and left.basis.y.is_equal_approx(right.basis.y)
		and left.basis.z.is_equal_approx(right.basis.z))


func _get_camera_forward() -> Vector3:
	var pitch_radians := deg_to_rad(_get_camera_pitch_angle())
	var yaw_radians := deg_to_rad(yaw_angle)
	return Vector3(
		-sin(yaw_radians) * cos(pitch_radians),
		-sin(pitch_radians),
		-cos(yaw_radians) * cos(pitch_radians)).normalized()


## 直接由偏航与俯角构造正交基；正俯视时 up 仍由偏航确定，避免与 Vector3.UP 平行导致退化。
func _get_camera_basis(forward: Vector3) -> Basis:
	var pitch_radians := deg_to_rad(_get_camera_pitch_angle())
	var yaw_radians := deg_to_rad(yaw_angle)
	var right := Vector3(cos(yaw_radians), 0.0, -sin(yaw_radians))
	var up := Vector3(
		-sin(yaw_radians) * sin(pitch_radians),
		cos(pitch_radians),
		-cos(yaw_radians) * sin(pitch_radians))
	return Basis(right, up, -forward)


func _on_viewport_size_changed() -> void:
	refresh_view_mapping()
	_update_post_outline_params()


## 重算自动取景：在既定俯角、偏航与视野角下，求使适配包围盒完整落入目标区域且居中的最小相机距离与焦点。
func _update_fit_view() -> void:
	_fit_valid = false
	_fit_focus_plane = Vector2.ZERO
	_fit_camera_distance = maxf(view_distance, near_clip_distance + 0.01)
	if not _has_fit_bounds:
		return
	if _fit_plane_bounds.size.x <= 0.0 or _fit_plane_bounds.size.y <= 0.0:
		return
	if is_zero_approx(logic_to_world_scale):
		return
	var camera_fov := _get_camera_field_of_view()
	if camera_fov <= 0.0 or camera_fov >= 179.0:
		return
	var tan_h := tan(deg_to_rad(camera_fov) * 0.5)
	if tan_h <= 0.0:
		return
	var viewport_size := _get_fit_viewport_size()
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	var aspect := viewport_size.x / viewport_size.y
	if aspect <= 0.0:
		return
	var inner := _fit_target_rect_local(viewport_size)
	if inner.size.x <= 1.0 or inner.size.y <= 1.0:
		return
	var target_ndc := _fit_rect_to_ndc(inner, viewport_size)
	var corners := _fit_corners_world()
	if corners.is_empty():
		return
	var forward := _get_camera_forward()
	if not forward.is_finite() or forward.length_squared() <= 0.0:
		return
	var basis := _get_camera_basis(forward)
	var right := basis.x
	var up := basis.y
	var target_center := target_ndc.get_center()
	var best_focus := Vector2.ZERO
	var best := _evaluate_fit(
		best_focus, corners, right, up, forward, tan_h, aspect, target_ndc)
	if best.x <= 0.0:
		return
	var best_error := Vector2(best.y, best.z).distance_to(target_center)
	var probe_step := 0.5
	var max_delta := maxf(maxf(_fit_plane_bounds.size.x, _fit_plane_bounds.size.y), 1.0) * 0.25
	for _iteration in range(FIT_MAX_ITERATIONS):
		if best_error <= FIT_CENTER_TOLERANCE:
			break
		var error := Vector2(best.y, best.z) - target_center
		var eval_x := _evaluate_fit(
			best_focus + Vector2(probe_step, 0.0),
			corners, right, up, forward, tan_h, aspect, target_ndc)
		var eval_z := _evaluate_fit(
			best_focus + Vector2(0.0, probe_step),
			corners, right, up, forward, tan_h, aspect, target_ndc)
		if eval_x.x <= 0.0 or eval_z.x <= 0.0:
			break
		var current_center := Vector2(best.y, best.z)
		var jac_x := (Vector2(eval_x.y, eval_x.z) - current_center) / probe_step
		var jac_z := (Vector2(eval_z.y, eval_z.z) - current_center) / probe_step
		var det := jac_x.x * jac_z.y - jac_z.x * jac_x.y
		if absf(det) <= FIT_DERIVATIVE_GUARD:
			break
		var delta := Vector2(
			(jac_z.y * error.x - jac_z.x * error.y) / det,
			(jac_x.x * error.y - jac_x.y * error.x) / det)
		if not delta.is_finite() or delta.length_squared() <= FIT_EPSILON * FIT_EPSILON:
			break
		if delta.length() > max_delta:
			delta = delta.normalized() * max_delta
		var next_focus := best_focus + delta
		var next := _evaluate_fit(
			next_focus, corners, right, up, forward, tan_h, aspect, target_ndc)
		if next.x <= 0.0:
			break
		var next_error := Vector2(next.y, next.z).distance_to(target_center)
		if next_error >= best_error - FIT_EPSILON:
			break
		best_focus = next_focus
		best = next
		best_error = next_error
	_fit_focus_plane = best_focus
	_fit_camera_distance = best.x
	_fit_valid = true


func _get_fit_viewport_size() -> Vector2:
	if (
		_pixel_viewport != null
		and is_instance_valid(_pixel_viewport)
		and _pixel_viewport.size.x > 0
		and _pixel_viewport.size.y > 0
	):
		return Vector2(_pixel_viewport.size)
	var viewport: Viewport = null
	if _viewport != null and is_instance_valid(_viewport):
		viewport = _viewport
	elif is_inside_tree():
		viewport = get_viewport()
	if viewport == null:
		return Vector2.ZERO
	return viewport.get_visible_rect().size


## 相机垂直视野：按基准逻辑高度归一化，使每个逻辑像素对应的视角恒定；窗口扩高时扩大视野而不是放大像素颗粒，
## 窗口变宽时保持视野不变、横向渲染更多背景。所有取景模式共用同一缩放基准，切换取景区域不会改变视野。
func _get_camera_field_of_view() -> float:
	if field_of_view <= 0.0 or field_of_view >= 180.0:
		return field_of_view
	var ui_size := _get_ui_viewport_size()
	var base_size := get_base_ui_size()
	if ui_size.y <= 0.0 or base_size.y <= 0.0:
		return field_of_view
	var tan_half := tan(deg_to_rad(field_of_view) * 0.5) * ui_size.y / base_size.y
	if not is_finite(tan_half) or tan_half <= 0.0:
		return field_of_view
	return rad_to_deg(2.0 * atan(tan_half))


## 全窗口模式下居中的基准比例视场（根视口逻辑坐标 → 渲染视口坐标）；窗口比例变化时额外区域只展示周边背景。
func _reference_view_rect_local(viewport_size: Vector2) -> Rect2:
	var ui_size := _get_ui_viewport_size()
	var base_size := get_base_ui_size()
	if ui_size.x <= 0.0 or ui_size.y <= 0.0 or base_size.x <= 0.0 or base_size.y <= 0.0:
		return Rect2()
	var visible_ui := Rect2(Vector2.ZERO, ui_size)
	var reference_ui := Rect2((ui_size - base_size) * 0.5, base_size).intersection(visible_ui)
	if reference_ui.size.x <= 1.0 or reference_ui.size.y <= 1.0:
		return Rect2()
	if _projection != null:
		return _projection.ui_to_render_viewport_rect(reference_ui)
	var scale := Vector2(viewport_size.x / ui_size.x, viewport_size.y / ui_size.y)
	return Rect2(reference_ui.position * scale, reference_ui.size * scale)


## 目标取景矩形：全窗口时取居中的基准比例视场，流程层指定子区域时取该区域，再按比例内缩留边。
## 全窗口取景分别使用横向与纵向留边比例（横向更紧，仍完整装下球场）；指定子区域继续沿用统一的 view_fit_margin_ratio。
func _fit_target_rect_local(viewport_size: Vector2) -> Rect2:
	var full := Rect2(Vector2.ZERO, viewport_size)
	var area := full
	if _has_fit_view_area:
		# 流程层传入的取景区域是根视口 UI 坐标，经投影适配层换算到渲染视口坐标。
		var render_area := _fit_view_area
		if _projection != null:
			render_area = _projection.ui_to_render_viewport_rect(_fit_view_area)
		var clipped := render_area.intersection(full)
		if clipped.size.x > 0.0 and clipped.size.y > 0.0:
			area = clipped
	else:
		var reference := _reference_view_rect_local(viewport_size)
		if reference.size.x > 1.0 and reference.size.y > 1.0:
			area = reference
	var short_side := minf(area.size.x, area.size.y)
	var horizontal_margin := clampf(view_fit_margin_ratio, 0.0, 0.45) * short_side
	var vertical_margin := horizontal_margin
	if not _has_fit_view_area:
		horizontal_margin = clampf(view_fit_horizontal_margin_ratio, 0.0, 0.45) * short_side
		vertical_margin = clampf(view_fit_vertical_margin_ratio, 0.0, 0.45) * short_side
	var inner := area.grow_individual(
		-horizontal_margin, -vertical_margin, -horizontal_margin, -vertical_margin)
	if inner.size.x <= 1.0 or inner.size.y <= 1.0:
		return area
	return inner


## 根视口逻辑坐标矩形 → NDC（[-1,1]，Y 向上）。
func _fit_rect_to_ndc(rect: Rect2, viewport_size: Vector2) -> Rect2:
	var half_width := viewport_size.x * 0.5
	var half_height := viewport_size.y * 0.5
	var min_x := rect.position.x / half_width - 1.0
	var max_x := rect.end.x / half_width - 1.0
	var max_y := 1.0 - rect.position.y / half_height
	var min_y := 1.0 - rect.end.y / half_height
	return Rect2(min_x, min_y, max_x - min_x, max_y - min_y)


## 适配包围盒（逻辑平面矩形四角 × 地面与顶高）对应的 3D 世界角点。
func _fit_corners_world() -> PackedVector3Array:
	var corners := PackedVector3Array()
	var bounds := _fit_plane_bounds
	var xs: Array[float] = [bounds.position.x, bounds.end.x]
	var zs: Array[float] = [bounds.position.y, bounds.end.y]
	var heights: Array[float] = [0.0, maxf(_fit_top_height, 0.0)]
	for x in xs:
		for z in zs:
			for height in heights:
				corners.append(plane_to_ground(Vector2(x, z)) + Vector3(0.0, height, 0.0))
	return corners


## 求指定焦点下使全部角点落入 NDC 目标矩形的最小相机距离；不可行时返回 -1。
func _solve_fit_distance(
	focus_plane: Vector2,
	corners: PackedVector3Array,
	right: Vector3,
	up: Vector3,
	forward: Vector3,
	tan_h: float,
	aspect: float,
	ndc_rect: Rect2
) -> float:
	var focus_ground := plane_to_ground(focus_plane)
	var min_depth := maxf(near_clip_distance, 0.0) + 0.01
	var x_scale := tan_h * aspect
	if x_scale <= 0.0:
		return -1.0
	var lo_x := ndc_rect.position.x
	var hi_x := ndc_rect.end.x
	var lo_y := ndc_rect.position.y
	var hi_y := ndc_rect.end.y
	var lower := -INF
	var upper := INF
	for corner_item in corners:
		var corner: Vector3 = corner_item
		var offset := corner - focus_ground
		var q := forward.dot(offset)
		var ax := right.dot(offset) / x_scale
		var ay := up.dot(offset) / tan_h
		var x_bounds := _fit_axis_distance_bounds(ax, q, lo_x, hi_x)
		if x_bounds.x > x_bounds.y:
			return -1.0
		lower = maxf(lower, x_bounds.x)
		upper = minf(upper, x_bounds.y)
		var y_bounds := _fit_axis_distance_bounds(ay, q, lo_y, hi_y)
		if y_bounds.x > y_bounds.y:
			return -1.0
		lower = maxf(lower, y_bounds.x)
		upper = minf(upper, y_bounds.y)
		lower = maxf(lower, min_depth - q)
	var distance := maxf(view_distance, lower)
	if distance > upper + 0.0001:
		return -1.0
	return distance


## 单轴约束 lo ≤ a / (D + q) ≤ hi 给出的距离上下界；不可行时返回下界大于上界的标记值。
func _fit_axis_distance_bounds(a: float, q: float, lo: float, hi: float) -> Vector2:
	var lower := -INF
	var upper := INF
	if a > FIT_EPSILON:
		if hi <= 0.0:
			return Vector2(1.0, -1.0)
		lower = a / hi - q
		if lo > 0.0:
			upper = a / lo - q
	elif a < -FIT_EPSILON:
		if lo >= 0.0:
			return Vector2(1.0, -1.0)
		lower = a / lo - q
		if hi < 0.0:
			upper = a / hi - q
	elif lo > 0.0 or hi < 0.0:
		return Vector2(1.0, -1.0)
	return Vector2(lower, upper)


## 全部角点在指定距离下的 NDC 包围盒；任一角点位于相机后方时返回负尺寸标记。
func _fit_ndc_bounds(
	focus_plane: Vector2,
	corners: PackedVector3Array,
	right: Vector3,
	up: Vector3,
	forward: Vector3,
	tan_h: float,
	aspect: float,
	distance: float
) -> Rect2:
	var focus_ground := plane_to_ground(focus_plane)
	var x_scale := tan_h * aspect
	var min_x := INF
	var max_x := -INF
	var min_y := INF
	var max_y := -INF
	for corner_item in corners:
		var corner: Vector3 = corner_item
		var offset := corner - focus_ground
		var depth: float = distance + forward.dot(offset)
		if depth <= 0.0001:
			return Rect2(1.0, 1.0, -1.0, -1.0)
		var x_ndc := right.dot(offset) / (depth * x_scale)
		var y_ndc := up.dot(offset) / (depth * tan_h)
		min_x = minf(min_x, x_ndc)
		max_x = maxf(max_x, x_ndc)
		min_y = minf(min_y, y_ndc)
		max_y = maxf(max_y, y_ndc)
	return Rect2(min_x, min_y, max_x - min_x, max_y - min_y)


## 评估指定焦点：返回 (最小可行距离, NDC 包围盒中心 x, y)；不可行时距离分量为 -1。
func _evaluate_fit(
	focus_plane: Vector2,
	corners: PackedVector3Array,
	right: Vector3,
	up: Vector3,
	forward: Vector3,
	tan_h: float,
	aspect: float,
	target_ndc: Rect2
) -> Vector3:
	var distance := _solve_fit_distance(
		focus_plane, corners, right, up, forward, tan_h, aspect, target_ndc)
	if distance <= 0.0:
		return Vector3(-1.0, 0.0, 0.0)
	var ndc_bounds := _fit_ndc_bounds(
		focus_plane, corners, right, up, forward, tan_h, aspect, distance)
	if ndc_bounds.size.x < 0.0 or ndc_bounds.size.y < 0.0:
		return Vector3(-1.0, 0.0, 0.0)
	var center := ndc_bounds.get_center()
	return Vector3(distance, center.x, center.y)


func _ensure_camera() -> void:
	var camera_parent := _render_content_parent()
	if _perspective_camera != null and is_instance_valid(_perspective_camera):
		if _perspective_camera.get_parent() != camera_parent:
			_perspective_camera.reparent(camera_parent, false)
		_ensure_background_environment()
		_ensure_post_outline_quad()
		return
	_perspective_camera = get_node_or_null(String(CAMERA_NODE_NAME)) as Camera3D
	if _perspective_camera == null and _pixel_viewport != null and is_instance_valid(_pixel_viewport):
		_perspective_camera = _pixel_viewport.get_node_or_null(String(CAMERA_NODE_NAME)) as Camera3D
	if _perspective_camera == null:
		_perspective_camera = Camera3D.new()
		_perspective_camera.name = CAMERA_NODE_NAME
		_perspective_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		_perspective_camera.current = false
		camera_parent.add_child(_perspective_camera)
	elif _perspective_camera.get_parent() != camera_parent:
		_perspective_camera.reparent(camera_parent, false)
	# 激活与停用由 Pitch 决定，这里不修改 current。
	_perspective_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	_ensure_background_environment()
	_ensure_post_outline_quad()


## 背景环境底色：让视场外天空/地平线方向也显示同一背景色，而不是视口默认清屏色。
func _ensure_background_environment() -> void:
	if _background_environment == null:
		_background_environment = Environment.new()
		_background_environment.background_mode = Environment.BG_COLOR
		_background_environment.background_color = background_color
	if _perspective_camera != null and _perspective_camera.environment != _background_environment:
		_perspective_camera.environment = _background_environment


## 3D 内容（相机、地形、动态视觉）所在的父节点：像素化时移入低分辨率 SubViewport，否则留在本节点。
func _render_content_parent() -> Node:
	if _pixel_viewport != null and is_instance_valid(_pixel_viewport):
		return _pixel_viewport
	return self


func _ensure_visual_roots() -> void:
	var content_parent := _render_content_parent()
	if _terrain_root == null or not is_instance_valid(_terrain_root):
		_terrain_root = Node3D.new()
		_terrain_root.name = TERRAIN_ROOT_NAME
		content_parent.add_child(_terrain_root)
	elif _terrain_root.get_parent() != content_parent:
		_terrain_root.reparent(content_parent, false)
	if _dynamic_root == null or not is_instance_valid(_dynamic_root):
		_dynamic_root = Node3D.new()
		_dynamic_root.name = DYNAMIC_ROOT_NAME
		content_parent.add_child(_dynamic_root)
	elif _dynamic_root.get_parent() != content_parent:
		_dynamic_root.reparent(content_parent, false)


func _ensure_visual_resources() -> void:
	if _unit_box_mesh != null:
		return
	_unit_box_mesh = BoxMesh.new()
	_unit_box_mesh.size = Vector3.ONE
	_unit_cylinder_mesh = CylinderMesh.new()
	_unit_cylinder_mesh.top_radius = 0.5
	_unit_cylinder_mesh.bottom_radius = 0.5
	_unit_cylinder_mesh.height = 1.0
	_unit_cylinder_mesh.radial_segments = 16
	_unit_sphere_mesh = SphereMesh.new()
	_unit_sphere_mesh.radius = 0.5
	_unit_sphere_mesh.height = 1.0
	_unit_sphere_mesh.radial_segments = 16
	_unit_sphere_mesh.rings = 8
	_unit_disc_mesh = _build_disc_mesh(DISC_SEGMENTS)
	_unit_ring_mesh = _build_ring_mesh(DISC_SEGMENTS, DECAL_RING_INNER_SCALE)
	_ball_ring_mesh = _build_ring_mesh(DISC_SEGMENTS, BALL_CONTACT_RING_INNER_SCALE)
	_unit_crescent_mesh = _build_crescent_mesh()
	_background_ground_mesh = PlaneMesh.new()
	_background_ground_mesh.orientation = PlaneMesh.FACE_Y
	_background_ground_mesh.size = Vector2(BACKGROUND_GROUND_EXTENT, BACKGROUND_GROUND_EXTENT)

	_ground_material = _make_material(field_ground_color)
	_background_material = _make_material(Color.WHITE)
	_apply_background_texture()
	_wall_material = _make_material(MapTerrain.WALL_COLOR)
	_barrier_material = _make_material(MapTerrain.BARRIER_FILL_COLOR)
	_bounce_material = _make_material(MapTerrain.BOUNCE_WALL_COLOR)
	_goal_material = _make_material(Goal.GOAL_COLOR)
	_wall_top_material = _make_toon_material()
	_wall_side_material = _make_toon_material()
	_bounce_top_material = _make_toon_material()
	_bounce_side_material = _make_toon_material()
	_goal_top_material = _make_toon_material()
	_goal_side_material = _make_toon_material()
	_apron_material = _make_material(Color.WHITE)
	_shadow_material = _make_material(
		Color(0.0, 0.0, 0.0, clampf(shadow_opacity, 0.0, 1.0)),
		SHADOW_RENDER_PRIORITY)


func _make_material(color: Color, priority: int = 0, depth_test: bool = true) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.transparency = (
		BaseMaterial3D.TRANSPARENCY_ALPHA if color.a < 0.999
		else BaseMaterial3D.TRANSPARENCY_DISABLED)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.no_depth_test = not depth_test
	material.render_priority = priority
	# 像素风格：3D 贴图采样统一最近邻，避免像素贴图在透视运动中被线性过滤模糊。
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return material


## 共享材质：相同颜色、渲染优先级与深度测试复用一个无光照材质；达到上限后新建但不缓存。
func _shared_material(color: Color, priority: int = 0, depth_test: bool = true) -> StandardMaterial3D:
	var key := "%s|%d|%d" % [color.to_html(true), priority, 1 if depth_test else 0]
	var cached: StandardMaterial3D = _shared_materials.get(key)
	if cached != null:
		return cached
	var material := _make_material(color, priority, depth_test)
	if _shared_materials.size() < MATERIAL_CACHE_LIMIT:
		_shared_materials[key] = material
	return material


## 给使用共享材质的实例按当前颜色换用缓存材质；颜色与优先级未变时不重复赋值。
func _assign_shared_material(
	entry: Dictionary,
	key: StringName,
	instance: MeshInstance3D,
	color: Color,
	priority: int = 0,
	depth_test: bool = true
) -> StandardMaterial3D:
	var current := entry.get(key) as StandardMaterial3D
	if (
		current == null
		or not current.albedo_color.is_equal_approx(color)
		or current.render_priority != priority
		or current.no_depth_test != (not depth_test)
	):
		current = _shared_material(color, priority, depth_test)
		entry[key] = current
	if instance != null and instance.material_override != current:
		instance.material_override = current
	return current


func _set_material_color(material: StandardMaterial3D, color: Color) -> void:
	if material == null:
		return
	if material.albedo_color.is_equal_approx(color):
		return
	material.albedo_color = color
	material.transparency = (
		BaseMaterial3D.TRANSPARENCY_ALPHA if color.a < 0.999
		else BaseMaterial3D.TRANSPARENCY_DISABLED)


func _make_mesh_instance(mesh: Mesh, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


func _build_disc_mesh(segments: int) -> ArrayMesh:
	var segment_count: int = maxi(segments, 3)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	vertices.append(Vector3.ZERO)
	normals.append(Vector3.UP)
	for i in range(segment_count):
		var angle := TAU * float(i) / float(segment_count)
		vertices.append(Vector3(cos(angle), 0.0, sin(angle)))
		normals.append(Vector3.UP)
	for i in range(segment_count):
		var next := (i + 1) % segment_count
		indices.append(0)
		indices.append(1 + next)
		indices.append(1 + i)
	return _arrays_to_mesh(vertices, normals, indices)


func _build_ring_mesh(segments: int, inner_scale: float) -> ArrayMesh:
	var segment_count: int = maxi(segments, 3)
	var inner: float = clampf(inner_scale, 0.01, 0.99)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for i in range(segment_count):
		var angle := TAU * float(i) / float(segment_count)
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		vertices.append(direction)
		normals.append(Vector3.UP)
		vertices.append(direction * inner)
		normals.append(Vector3.UP)
	for i in range(segment_count):
		var next := (i + 1) % segment_count
		var outer_a := i * 2
		var inner_a := i * 2 + 1
		var outer_b := next * 2
		var inner_b := next * 2 + 1
		indices.append(outer_a)
		indices.append(outer_b)
		indices.append(inner_b)
		indices.append(outer_a)
		indices.append(inner_b)
		indices.append(inner_a)
	return _arrays_to_mesh(vertices, normals, indices)


func _arrays_to_mesh(
	vertices: PackedVector3Array,
	normals: PackedVector3Array,
	indices: PackedInt32Array
) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## 风刃月牙网格：与 SkillWindBlade.draw_crescent 使用同一组几何常量，平铺在逻辑地面 XZ 平面上，+X 为前进方向。
func _build_crescent_mesh() -> ArrayMesh:
	var half_angle := SkillWindBlade.CRESCENT_ARC_HALF_ANGLE
	var segments := maxi(SkillWindBlade.CRESCENT_SEGMENTS, 2)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for index in range(segments + 1):
		var angle := lerpf(-half_angle, half_angle, float(index) / float(segments))
		var outer := Vector2(
			cos(angle) * SkillWindBlade.CRESCENT_OUTER_RADIUS,
			sin(angle) * SkillWindBlade.CRESCENT_OUTER_RADIUS)
		var inner := Vector2(
			SkillWindBlade.CRESCENT_INNER_OFFSET + cos(angle) * SkillWindBlade.CRESCENT_INNER_RADIUS,
			sin(angle) * SkillWindBlade.CRESCENT_INNER_RADIUS)
		vertices.append(Vector3(outer.x, 0.0, outer.y))
		normals.append(Vector3.UP)
		vertices.append(Vector3(inner.x, 0.0, inner.y))
		normals.append(Vector3.UP)
	for index in range(segments):
		var outer_a := index * 2
		var inner_a := index * 2 + 1
		var outer_b := (index + 1) * 2
		var inner_b := (index + 1) * 2 + 1
		indices.append(outer_a)
		indices.append(inner_b)
		indices.append(outer_b)
		indices.append(outer_a)
		indices.append(inner_a)
		indices.append(inner_b)
	return _arrays_to_mesh(vertices, normals, indices)


func _build_prism_mesh(cell_points: PackedVector2Array, height: float) -> ArrayMesh:
	var count: int = cell_points.size()
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	vertices.resize(count * 2)
	normals.resize(count * 2)
	for i in range(count):
		var base := plane_to_ground(cell_points[i])
		vertices[i] = base
		vertices[count + i] = base + Vector3(0.0, height, 0.0)
		normals[i] = Vector3.UP
		normals[count + i] = Vector3.UP
	for i in range(count):
		var next := (i + 1) % count
		indices.append(i)
		indices.append(next)
		indices.append(count + next)
		indices.append(i)
		indices.append(count + next)
		indices.append(count + i)
	var top_indices := Geometry2D.triangulate_polygon(cell_points)
	if top_indices.size() >= 3:
		for index in top_indices:
			indices.append(count + index)
	return _arrays_to_mesh(vertices, normals, indices)


func _clear_children(node: Node) -> void:
	if node == null:
		return
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


## 由 MapPreset 同源布局重建静态 3D 地形与球门；2D 碰撞与 3D 地形读取同一份 MapTerrain.get_shape_layout()。
## 静态地形只在绑定地图时构建一次（同一 MapTerrain 实例重复绑定直接跳过），不随帧同步重建；
## 同类重复格合并为每类几何一个网格实例（盒体/圆柱一个、棱柱一个），球门盒体也合并为一个网格。
func _rebuild_terrain() -> void:
	if _terrain_root == null:
		return
	_clear_children(_terrain_root)
	_built_terrain = _map_terrain
	_has_fit_bounds = false
	_fit_plane_bounds = Rect2()
	_fit_top_height = 0.0
	_active_theme = _resolve_theme()
	_apply_theme_materials()
	_build_background_ground()
	if _map_terrain == null:
		_update_fit_view()
		_apply_camera_pose()
		return
	var layout: Dictionary = _map_terrain.get_shape_layout()
	var bounds: Rect2 = layout["field_bounds"]
	var cell_width: float = layout["cell_width"]
	var wall_height: float = maxf(visual_height_to_vertical(wall_visual_height), 0.001)
	if _active_theme != null:
		_apply_theme_ground_material(bounds, cell_width)
	_build_ground(bounds)
	for category_name in ["wall", "barrier", "bounce"]:
		if not layout.has(category_name):
			continue
		var category: Dictionary = layout[category_name]
		if _active_theme == null:
			_build_terrain_category(
				category,
				_terrain_material(String(category_name)),
				String(category_name),
				bounds,
				cell_width,
				wall_height)
		elif String(category_name) == "barrier":
			_build_barrier_outline(category, bounds, cell_width, wall_height)
		else:
			_build_textured_terrain_category(
				category,
				String(category_name),
				bounds,
				cell_width,
				wall_height)
	if _active_theme != null:
		_build_apron(bounds, cell_width)
	var fit_bounds := bounds
	for goal_rect in _build_goals(wall_height):
		fit_bounds = fit_bounds.merge(goal_rect)
	_fit_plane_bounds = fit_bounds
	_fit_top_height = maxf(
		wall_height,
		maxf(visual_height_to_vertical(unit_visual_height + jump_visual_height), 0.0))
	_has_fit_bounds = _fit_plane_bounds.size.x > 0.0 and _fit_plane_bounds.size.y > 0.0
	_update_fit_view()
	_apply_camera_pose()


func _terrain_material(category_name: String) -> Material:
	if category_name == "barrier":
		return _barrier_material
	if category_name == "bounce":
		return _bounce_material
	return _wall_material


## 构建覆盖视场外区域的外围背景地面，使窗口扩展出的区域继续显示场景背景而不是空白。
func _build_background_ground() -> void:
	if _background_material == null or _background_ground_mesh == null or _terrain_root == null:
		return
	var instance := _make_mesh_instance(_background_ground_mesh, _background_material)
	instance.name = "BackgroundGround"
	instance.position = Vector3(
		logic_plane_offset.x,
		logic_plane_offset.y - GROUND_THICKNESS - BACKGROUND_GROUND_DROP,
		logic_plane_offset.z)
	_terrain_root.add_child(instance)


## 生成与背景色同色系的棋盘格占位纹理，让视场外区域可见连续地面而不是单一空白色块。
func _apply_background_texture() -> void:
	if _background_material == null:
		return
	var base_color := _resolve_background_color()
	if _active_theme != null and _active_theme.background_texture != null:
		var tile_world := (
			maxf(_active_theme.background_tile_cells, 0.01)
			* MapPreset.CELL_SIZE
			* maxf(logic_to_world_scale, 0.0001))
		var theme_repeat := maxf(BACKGROUND_GROUND_EXTENT / tile_world, 1.0)
		_background_material.albedo_texture = _active_theme.background_texture
		_background_material.uv1_scale = Vector3(theme_repeat, theme_repeat, 1.0)
		_background_material.albedo_color = Color.WHITE
		_background_material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		_background_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		_background_texture_color = base_color
		_has_background_texture = true
		return
	var image := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	var light := base_color.lightened(BACKGROUND_CHECKER_LIGHTEN)
	image.set_pixel(0, 0, light)
	image.set_pixel(1, 1, light)
	image.set_pixel(1, 0, base_color)
	image.set_pixel(0, 1, base_color)
	_background_material.albedo_texture = ImageTexture.create_from_image(image)
	var repeat := maxf(
		BACKGROUND_GROUND_EXTENT / maxf(BACKGROUND_GROUND_CELL_SIZE * 2.0, 0.001), 1.0)
	_background_material.uv1_scale = Vector3(repeat, repeat, 1.0)
	_background_material.albedo_color = Color.WHITE
	_background_material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	_background_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_background_texture_color = base_color
	_has_background_texture = true


## 解析当前地图的外观主题：主题表未在节点上指定时按默认路径加载；缺失时返回 null 走纯色回退。
func _resolve_theme() -> PitchTheme:
	var table: PitchThemeTable = theme_table
	if table == null:
		if not _theme_table_load_attempted:
			_theme_table_load_attempted = true
			if ResourceLoader.exists(PITCH_THEME_TABLE_PATH):
				_theme_table_loaded = load(PITCH_THEME_TABLE_PATH) as PitchThemeTable
		table = _theme_table_loaded
	if table == null:
		return null
	var map_id: StringName = &""
	if _map_terrain != null and _map_terrain.map_preset != null:
		map_id = _map_terrain.map_preset.id
	return table.resolve_theme(map_id)


func _resolve_background_color() -> Color:
	if _active_theme != null:
		return _active_theme.background_color
	return background_color


## 配置主题材质：有贴图时按贴图原色（或指定色调）显示，无贴图时回退纯色；主题为空时全部回到原纯色外观。
func _apply_theme_materials() -> void:
	if _background_environment != null:
		_background_environment.background_color = _resolve_background_color()
	_apply_background_texture()
	var theme := _active_theme
	if theme == null:
		_configure_theme_material(_ground_material, null, field_ground_color)
		_configure_theme_material(_wall_top_material, null, MapTerrain.WALL_COLOR)
		_configure_theme_material(_wall_side_material, null, MapTerrain.WALL_COLOR)
		_configure_theme_material(_bounce_top_material, null, MapTerrain.BOUNCE_WALL_COLOR)
		_configure_theme_material(_bounce_side_material, null, MapTerrain.BOUNCE_WALL_COLOR)
		_configure_theme_material(_goal_top_material, null, Goal.GOAL_COLOR)
		_configure_theme_material(_goal_side_material, null, Goal.GOAL_COLOR)
		_configure_theme_material(_apron_material, null, Color.WHITE)
		_configure_theme_material(_barrier_material, null, MapTerrain.BARRIER_FILL_COLOR)
		_update_post_outline_params()
		return
	_configure_theme_material(_ground_material, theme.ground_texture, theme.ground_color)
	_configure_theme_material(
		_wall_top_material, theme.wall_top_texture, theme.wall_color, Color.WHITE, true)
	_configure_theme_material(
		_wall_side_material, theme.wall_side_texture, theme.wall_color, Color.WHITE, true)
	_configure_theme_material(
		_bounce_top_material, theme.bounce_top_texture, theme.bounce_color, Color.WHITE, true)
	_configure_theme_material(
		_bounce_side_material, theme.bounce_side_texture, theme.bounce_color, Color.WHITE, true)
	_configure_theme_material(
		_goal_top_material, theme.goal_top_texture, theme.goal_color, Color.WHITE, true)
	_configure_theme_material(
		_goal_side_material, theme.goal_side_texture, theme.goal_color, Color.WHITE, true)
	var apron_texture: Texture2D = theme.apron_texture
	if apron_texture == null:
		apron_texture = theme.background_texture
	_configure_theme_material(_apron_material, apron_texture, theme.apron_tint, theme.apron_tint)
	_configure_barrier_outline_material(theme)
	_update_post_outline_params()


## 创建卡通渲染材质（只做着色分档；地形轮廓描边走整体边线带，不用硬边网格的反向外壳）。
func _make_toon_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = PITCH_TOON_SHADER
	return material


func _get_white_texture() -> Texture2D:
	if _white_texture == null:
		var image := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		image.set_pixel(0, 0, Color.WHITE)
		_white_texture = ImageTexture.create_from_image(image)
	return _white_texture


## 后处理描边材质参数：低分辨率渲染视口像素尺寸决定 1 个渲染像素（=1 个显示颗粒）的足迹；主题缺失时关闭描边强度。
func _update_post_outline_params() -> void:
	if _post_outline_material == null:
		return
	var pixel_size := _pixel_render_size
	if not pixel_output_enabled or pixel_size.x <= 0 or pixel_size.y <= 0:
		var ui_size := _get_ui_viewport_size()
		pixel_size = Vector2i(
			maxi(roundi(ui_size.x), 1),
			maxi(roundi(ui_size.y), 1))
	_post_outline_material.set_shader_parameter("viewport_pixel_size", Vector2(pixel_size))
	_post_outline_material.set_shader_parameter(
		"outline_strength", 1.0 if _active_theme != null else 0.0)
	_post_outline_material.set_shader_parameter("terrain_roughness_tag", 0.25)
	_post_outline_material.set_shader_parameter("top_face_up_dot_min", 0.7)


## 在透视相机下挂全屏后处理四边形；着色器直接输出裁剪空间坐标铺满整个低分辨率渲染视口。
func _ensure_post_outline_quad() -> void:
	if _perspective_camera == null:
		return
	if _post_outline_material == null:
		_post_outline_material = ShaderMaterial.new()
		_post_outline_material.shader = PITCH_POST_OUTLINE_SHADER
		_post_outline_material.render_priority = POST_OUTLINE_RENDER_PRIORITY
		_post_outline_material.set_shader_parameter("outline_color", POST_OUTLINE_COLOR)
	var existing := _perspective_camera.get_node_or_null(
		NodePath(String(OUTLINE_POST_NODE_NAME))) as MeshInstance3D
	if existing != null and is_instance_valid(existing):
		_post_outline_quad = existing
		if existing.material_override != _post_outline_material:
			existing.material_override = _post_outline_material
		_update_post_outline_params()
		return
	var quad_mesh := QuadMesh.new()
	quad_mesh.size = Vector2(2.0, 2.0)
	var quad := MeshInstance3D.new()
	quad.name = OUTLINE_POST_NODE_NAME
	quad.mesh = quad_mesh
	quad.material_override = _post_outline_material
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	quad.extra_cull_margin = 16384.0
	quad.position = Vector3(0.0, 0.0, -maxf(near_clip_distance * 0.5, 0.001))
	_perspective_camera.add_child(quad)
	_post_outline_quad = quad
	_update_post_outline_params()


func _configure_theme_material(
	material: Material,
	texture: Texture2D,
	fallback_color: Color,
	tint: Color = Color.WHITE,
	toon_enabled: bool = false
) -> void:
	if material == null:
		return
	if material is ShaderMaterial:
		var shader_material := material as ShaderMaterial
		shader_material.set_shader_parameter(
			"albedo_tex", texture if texture != null else _get_white_texture())
		shader_material.set_shader_parameter(
			"tint", tint if texture != null else fallback_color)
		shader_material.set_shader_parameter("toon_strength", 1.0 if toon_enabled else 0.0)
		return
	var standard := material as StandardMaterial3D
	if standard == null:
		return
	standard.albedo_texture = texture
	standard.albedo_color = tint if texture != null else fallback_color
	standard.transparency = (
		BaseMaterial3D.TRANSPARENCY_ALPHA
		if texture == null and fallback_color.a < 0.999
		else BaseMaterial3D.TRANSPARENCY_DISABLED)
	standard.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	standard.cull_mode = BaseMaterial3D.CULL_DISABLED
	standard.no_depth_test = false
	standard.uv1_scale = Vector3.ONE


## 静态屏障外轮廓材质：竖直渐变贴图（顶部透明、底部最亮），贴图缺失时按主题色程序生成同向渐变。
func _configure_barrier_outline_material(theme: PitchTheme) -> void:
	var texture: Texture2D = theme.barrier_outline_texture
	if texture == null:
		texture = _make_barrier_fallback_gradient(theme.barrier_color)
	_barrier_material.albedo_texture = texture
	_barrier_material.albedo_color = Color.WHITE
	_barrier_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_barrier_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_barrier_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_barrier_material.no_depth_test = false
	_barrier_material.uv1_scale = Vector3.ONE


func _make_barrier_fallback_gradient(color: Color) -> Texture2D:
	var steps := BARRIER_FALLBACK_GRADIENT_STEPS
	var image := Image.create(1, steps, false, Image.FORMAT_RGBA8)
	for index in range(steps):
		var ratio := float(index) / float(maxi(steps - 1, 1))
		image.set_pixel(0, index, Color(color.r, color.g, color.b, color.a * ratio))
	return ImageTexture.create_from_image(image)


## 地面贴图按场地格数与主题的平铺格数换算重复次数；未配置贴图时重置缩放退回纯色。
func _apply_theme_ground_material(bounds: Rect2, cell_width: float) -> void:
	if _ground_material == null or _active_theme == null:
		return
	if _active_theme.ground_texture == null:
		_ground_material.uv1_scale = Vector3.ONE
		return
	var tile_span := maxf(_active_theme.ground_tile_cells, 0.01) * maxf(cell_width, 0.001)
	_ground_material.uv1_scale = Vector3(
		bounds.size.x / tile_span,
		bounds.size.y / tile_span,
		1.0)


## 开发期美术重载：直接读取磁盘源图片生成新贴图，绕过已导入资源缓存与导入步骤；失败返回 null（调用方保留原贴图）。
static func load_texture_from_source_image(source_path: String) -> Texture2D:
	if source_path.is_empty():
		return null
	var absolute := ProjectSettings.globalize_path(source_path)
	if absolute.is_empty() or not FileAccess.file_exists(absolute):
		return null
	var image := Image.load_from_file(absolute)
	if image == null or image.is_empty():
		return null
	return ImageTexture.create_from_image(image)


## 开发期调试用：按磁盘源 PNG 重新生成主题表中全部球场主题的贴图，并重配当前主题的材质、背景与地面平铺；不改主题指派与地形布局。
func reload_theme_textures() -> bool:
	var themes: Dictionary = {}
	for table_item in [theme_table, _theme_table_loaded]:
		var table := table_item as PitchThemeTable
		if table == null:
			continue
		if table.default_theme != null:
			themes[table.default_theme.get_instance_id()] = table.default_theme
		for key in table.map_themes.keys():
			var assigned: Variant = table.map_themes[key]
			if assigned is PitchTheme:
				var mapped_theme := assigned as PitchTheme
				themes[mapped_theme.get_instance_id()] = mapped_theme
	if _active_theme != null:
		themes[_active_theme.get_instance_id()] = _active_theme
	var changed := false
	for theme_item in themes.values():
		var theme := theme_item as PitchTheme
		if _reload_theme_texture_fields(theme):
			changed = true
	_apply_theme_materials()
	if _active_theme != null and _built_terrain != null:
		var layout: Dictionary = _built_terrain.get_shape_layout()
		var bounds: Variant = layout.get("field_bounds")
		if bounds is Rect2:
			_apply_theme_ground_material(bounds as Rect2, float(layout.get("cell_width", 1.0)))
	return changed


## 重载一个主题资源的全部贴图字段：按各贴图源 PNG 重新生成；缺失或读取失败的字段保留原贴图。
func _reload_theme_texture_fields(theme: PitchTheme) -> bool:
	if theme == null:
		return false
	var theme_id := theme.get_instance_id()
	var paths: Dictionary = _theme_texture_source_paths.get(theme_id, {})
	var changed := false
	var texture_fields: Array[StringName] = [
		&"ground_texture", &"wall_top_texture", &"wall_side_texture",
		&"bounce_top_texture", &"bounce_side_texture", &"barrier_outline_texture",
		&"goal_top_texture", &"goal_side_texture", &"background_texture", &"apron_texture",
	]
	for field in texture_fields:
		var texture := theme.get(field) as Texture2D
		var source_path := String(paths.get(field, ""))
		if source_path.is_empty() and texture != null:
			source_path = texture.resource_path
		if source_path.is_empty():
			continue
		paths[field] = source_path
		var reloaded := load_texture_from_source_image(source_path)
		if reloaded != null:
			theme.set(field, reloaded)
			changed = true
	_theme_texture_source_paths[theme_id] = paths
	return changed


## 开发期美术重载：用已重新载入的模型资源重建场上全部史莱姆单位视觉，返回成功重建数量（胶囊回退单位不在此列）。
func reload_character_models() -> int:
	var rebuilt := 0
	for entry_item in _unit_visuals.values():
		var entry := entry_item as Dictionary
		if entry == null:
			continue
		var slime_model := entry.get("slime_model") as SlimeUnitVisual
		if slime_model == null or not is_instance_valid(slime_model):
			continue
		if slime_model.reload_model():
			rebuilt += 1
	return rebuilt


## 地面：顶面 UV 按逻辑平面显式展开（u 沿 3D X、v 沿 3D Z），由地面材质按主题平铺格数重复，
## 使每块地面贴图在场地平面上保持正方形、贴图尺寸与墙面贴图同比例（1 个贴图像素对应的逻辑距离与墙顶贴图一致），不依赖盒体默认 UV 朝向。
func _build_ground(bounds: Rect2) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p00 := bounds.position
	var p10 := Vector2(bounds.end.x, bounds.position.y)
	var p11 := bounds.end
	var p01 := Vector2(bounds.position.x, bounds.end.y)
	_append_uv_quad(
		tool,
		Vector3.UP,
		plane_to_ground(p00),
		plane_to_ground(p10),
		plane_to_ground(p11),
		plane_to_ground(p01),
		Vector2(0.0, 0.0),
		Vector2(1.0, 0.0),
		Vector2(1.0, 1.0),
		Vector2(0.0, 1.0))
	# 四边侧面向下延伸 GROUND_THICKNESS 保底厚度，主要被围边遮挡，仅用于无主题回退与边缘过渡。
	var drop := Vector3(0.0, -GROUND_THICKNESS, 0.0)
	var sides := [
		[p00, p10, Vector3(0.0, 0.0, -1.0)],
		[p10, p11, Vector3(1.0, 0.0, 0.0)],
		[p11, p01, Vector3(0.0, 0.0, 1.0)],
		[p01, p00, Vector3(-1.0, 0.0, 0.0)],
	]
	for side in sides:
		var a: Vector2 = side[0]
		var b: Vector2 = side[1]
		var normal: Vector3 = side[2]
		_append_uv_quad(
			tool,
			normal,
			plane_to_ground(a),
			plane_to_ground(b),
			plane_to_ground(b) + drop,
			plane_to_ground(a) + drop,
			Vector2(0.0, 0.0),
			Vector2(1.0, 0.0),
			Vector2(1.0, 1.0),
			Vector2(0.0, 1.0))
	var mesh := tool.commit()
	if mesh == null:
		return
	var instance := _make_mesh_instance(mesh, _ground_material)
	instance.name = "Ground"
	_terrain_root.add_child(instance)


## 构建单个地形分类：盒体格与圆柱格合批为一个网格，斜面/圆角棱柱合批为另一个网格；布局与碰撞共用同源数据。
func _build_terrain_category(
	category: Dictionary,
	material: Material,
	category_name: String,
	bounds: Rect2,
	cell_width: float,
	wall_height: float
) -> void:
	var box_scale := Vector3(
		cell_width * logic_to_world_scale,
		wall_height,
		cell_width * logic_to_world_scale)
	var boxes_tool := SurfaceTool.new()
	boxes_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_boxes := false
	var cells: Array = category["cells"]
	for cell_item in cells:
		var cell: Vector2i = cell_item
		var center := bounds.position + (Vector2(cell) + Vector2(0.5, 0.5)) * cell_width
		var origin := plane_to_ground(center) + Vector3(0.0, wall_height * 0.5, 0.0)
		boxes_tool.append_from(
			_unit_box_mesh, 0, Transform3D(Basis.IDENTITY.scaled(box_scale), origin))
		has_boxes = true
	var cylinders: Array = category["cylinders"]
	for cell_item in cylinders:
		var cell: Vector2i = cell_item
		var center := bounds.position + (Vector2(cell) + Vector2(0.5, 0.5)) * cell_width
		var origin := plane_to_ground(center) + Vector3(0.0, wall_height * 0.5, 0.0)
		boxes_tool.append_from(
			_unit_cylinder_mesh, 0, Transform3D(Basis.IDENTITY.scaled(box_scale), origin))
		has_boxes = true
	if has_boxes:
		var merged_mesh := boxes_tool.commit()
		if merged_mesh != null:
			var instance := _make_mesh_instance(merged_mesh, material)
			instance.name = "Terrain_%s" % category_name
			_terrain_root.add_child(instance)
	var polygon_entries: Array = category["polygons"]
	var prism_tool := SurfaceTool.new()
	prism_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_prisms := false
	for item in polygon_entries:
		var data: Dictionary = item
		var cell: Vector2i = data["cell"]
		var local_points: PackedVector2Array = data["local_points"]
		if local_points.size() < 3:
			continue
		var origin := bounds.position + Vector2(cell) * cell_width
		var world_points := PackedVector2Array()
		world_points.resize(local_points.size())
		for i in range(local_points.size()):
			world_points[i] = origin + local_points[i]
		var mesh := _build_prism_mesh(world_points, wall_height)
		prism_tool.append_from(mesh, 0, Transform3D.IDENTITY)
		has_prisms = true
	if has_prisms:
		var prism_mesh := prism_tool.commit()
		if prism_mesh != null:
			var prism := _make_mesh_instance(prism_mesh, material)
			prism.name = "Terrain_%s_polygons" % category_name
			_terrain_root.add_child(prism)


func _append_uv_quad(
	tool: SurfaceTool,
	normal: Vector3,
	corner_a: Vector3,
	corner_b: Vector3,
	corner_c: Vector3,
	corner_d: Vector3,
	uv_a: Vector2,
	uv_b: Vector2,
	uv_c: Vector2,
	uv_d: Vector2
) -> void:
	tool.set_normal(normal)
	tool.set_uv(uv_a)
	tool.add_vertex(corner_a)
	tool.set_normal(normal)
	tool.set_uv(uv_b)
	tool.add_vertex(corner_b)
	tool.set_normal(normal)
	tool.set_uv(uv_c)
	tool.add_vertex(corner_c)
	tool.set_normal(normal)
	tool.set_uv(uv_a)
	tool.add_vertex(corner_a)
	tool.set_normal(normal)
	tool.set_uv(uv_c)
	tool.add_vertex(corner_c)
	tool.set_normal(normal)
	tool.set_uv(uv_d)
	tool.add_vertex(corner_d)


## 竖直墙面四边形：上沿 v=0 对应贴图顶部、下沿 v=1 对应贴图底部，u 沿逻辑边长展开；normal 指向墙体外侧。
func _append_vertical_wall(
	tool: SurfaceTool,
	a: Vector2,
	b: Vector2,
	height: float,
	u_len: float,
	normal: Vector3
) -> void:
	var base_a := plane_to_ground(a)
	var base_b := plane_to_ground(b)
	var lift := Vector3(0.0, height, 0.0)
	_append_uv_quad(
		tool,
		normal,
		base_a + lift,
		base_b + lift,
		base_b,
		base_a,
		Vector2(0.0, 0.0),
		Vector2(u_len, 0.0),
		Vector2(u_len, 1.0),
		Vector2(0.0, 1.0))


## 主题贴图外观的盒体：顶面按 top_uv_scale 平铺顶面贴图，四个侧面按边长平铺侧面贴图；
## skip_sides 位掩码跳过与同类整格相邻的内侧面（1 顶边、2 右边、4 底边、8 左边），避免隐藏面参与描边。
func _append_textured_box(
	top_tool: SurfaceTool,
	side_tool: SurfaceTool,
	rect: Rect2,
	height: float,
	top_uv_scale: Vector2,
	side_u_unit: float,
	skip_sides: int = 0
) -> void:
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := rect.end.x
	var y1 := rect.end.y
	var p00 := Vector2(x0, y0)
	var p10 := Vector2(x1, y0)
	var p11 := Vector2(x1, y1)
	var p01 := Vector2(x0, y1)
	var lift := Vector3(0.0, height, 0.0)
	_append_uv_quad(
		top_tool,
		Vector3.UP,
		plane_to_ground(p00) + lift,
		plane_to_ground(p10) + lift,
		plane_to_ground(p11) + lift,
		plane_to_ground(p01) + lift,
		Vector2(0.0, 0.0),
		Vector2(top_uv_scale.x, 0.0),
		Vector2(top_uv_scale.x, top_uv_scale.y),
		Vector2(0.0, top_uv_scale.y))
	var edges := [
		[p00, p10, Vector2(0.0, -1.0), 1],
		[p10, p11, Vector2(1.0, 0.0), 2],
		[p11, p01, Vector2(0.0, 1.0), 4],
		[p01, p00, Vector2(-1.0, 0.0), 8],
	]
	var side_unit := maxf(side_u_unit, 0.001)
	for edge in edges:
		if (skip_sides & int(edge[3])) != 0:
			continue
		var a: Vector2 = edge[0]
		var b: Vector2 = edge[1]
		var normal_2d: Vector2 = edge[2]
		var normal := Vector3(normal_2d.x, 0.0, normal_2d.y)
		_append_vertical_wall(side_tool, a, b, height, a.distance_to(b) / side_unit, normal)


## 主题贴图外观的圆柱格：顶面用顶面贴图平铺，侧面沿圆周平铺侧面贴图。
func _append_textured_cylinder(
	top_tool: SurfaceTool,
	side_tool: SurfaceTool,
	cell_origin: Vector2,
	cell_width: float,
	height: float
) -> void:
	var center := cell_origin + Vector2(cell_width, cell_width) * 0.5
	var radius := cell_width * 0.5
	var segments := CYLINDER_VISUAL_SEGMENTS
	var lift := Vector3(0.0, height, 0.0)
	var center_top := plane_to_ground(center) + lift
	var boundary := PackedVector2Array()
	for index in range(segments):
		var angle := TAU * float(index) / float(segments)
		boundary.append(center + Vector2(cos(angle), sin(angle)) * radius)
	var safe_cell := maxf(cell_width, 0.001)
	for index in range(segments):
		var next := (index + 1) % segments
		var p0 := boundary[index]
		var p1 := boundary[next]
		top_tool.set_normal(Vector3.UP)
		top_tool.set_uv(Vector2(0.5, 0.5))
		top_tool.add_vertex(center_top)
		top_tool.set_normal(Vector3.UP)
		top_tool.set_uv((p0 - cell_origin) / safe_cell)
		top_tool.add_vertex(plane_to_ground(p0) + lift)
		top_tool.set_normal(Vector3.UP)
		top_tool.set_uv((p1 - cell_origin) / safe_cell)
		top_tool.add_vertex(plane_to_ground(p1) + lift)
		var mid_angle := TAU * (float(index) + 0.5) / float(segments)
		_append_vertical_wall(
			side_tool, p0, p1, height, 4.0 / float(segments),
			Vector3(cos(mid_angle), 0.0, sin(mid_angle)))


## 主题贴图外观的斜面/圆角棱柱：顶面平面投影平铺顶面贴图，周边立面平铺侧面贴图。
func _append_textured_prism(
	top_tool: SurfaceTool,
	side_tool: SurfaceTool,
	cell_origin: Vector2,
	local_points: PackedVector2Array,
	cell_width: float,
	height: float
) -> void:
	var lift := Vector3(0.0, height, 0.0)
	var count := local_points.size()
	var safe_cell := maxf(cell_width, 0.001)
	var world_points := PackedVector2Array()
	world_points.resize(count)
	for index in range(count):
		world_points[index] = cell_origin + local_points[index]
	var top_indices := Geometry2D.triangulate_polygon(local_points)
	for index in top_indices:
		top_tool.set_normal(Vector3.UP)
		top_tool.set_uv(local_points[index] / safe_cell)
		top_tool.add_vertex(plane_to_ground(world_points[index]) + lift)
	var area := 0.0
	for index in range(count):
		var next_index := (index + 1) % count
		area += (
			world_points[index].x * world_points[next_index].y
			- world_points[next_index].x * world_points[index].y)
	var winding_sign := 1.0 if area > 0.0 else -1.0
	var cumulative := 0.0
	for index in range(count):
		var next := (index + 1) % count
		var a := world_points[index]
		var b := world_points[next]
		var u0 := cumulative / safe_cell
		cumulative += a.distance_to(b)
		var u1 := cumulative / safe_cell
		var base_a := plane_to_ground(a)
		var base_b := plane_to_ground(b)
		var edge_dir := b - a
		var normal_2d := Vector2(edge_dir.y, -edge_dir.x) * winding_sign
		var normal := Vector3(normal_2d.x, 0.0, normal_2d.y).normalized()
		_append_uv_quad(
			side_tool,
			normal,
			base_a + lift,
			base_b + lift,
			base_b,
			base_a,
			Vector2(u0, 0.0),
			Vector2(u1, 0.0),
			Vector2(u1, 1.0),
			Vector2(u0, 1.0))


## 按主题贴图构建墙/弹力墙类地形（盒体、圆柱、斜面/圆角棱柱），顶面与侧面分开合批。
func _build_textured_terrain_category(
	category: Dictionary,
	category_name: String,
	bounds: Rect2,
	cell_width: float,
	wall_height: float
) -> void:
	var is_bounce := category_name == "bounce"
	var top_material: Material = _bounce_top_material if is_bounce else _wall_top_material
	var side_material: Material = _bounce_side_material if is_bounce else _wall_side_material
	var top_tool := SurfaceTool.new()
	top_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side_tool := SurfaceTool.new()
	side_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_shapes := false
	var occupied: Dictionary = {}
	for cell_item in category["cells"]:
		occupied[Vector2i(cell_item)] = true
	for cell_item in category["cells"]:
		var cell: Vector2i = cell_item
		var origin := bounds.position + Vector2(cell) * cell_width
		var skip_sides := 0
		if occupied.has(cell + Vector2i(0, -1)):
			skip_sides |= 1
		if occupied.has(cell + Vector2i(1, 0)):
			skip_sides |= 2
		if occupied.has(cell + Vector2i(0, 1)):
			skip_sides |= 4
		if occupied.has(cell + Vector2i(-1, 0)):
			skip_sides |= 8
		_append_textured_box(
			top_tool, side_tool, Rect2(origin, Vector2(cell_width, cell_width)),
			wall_height, Vector2.ONE, cell_width, skip_sides)
		has_shapes = true
	for cell_item in category["cylinders"]:
		var cell: Vector2i = cell_item
		var origin := bounds.position + Vector2(cell) * cell_width
		_append_textured_cylinder(top_tool, side_tool, origin, cell_width, wall_height)
		has_shapes = true
	for item in category["polygons"]:
		var data: Dictionary = item
		var cell: Vector2i = data["cell"]
		var local_points: PackedVector2Array = data["local_points"]
		if local_points.size() < 3:
			continue
		var origin := bounds.position + Vector2(cell) * cell_width
		_append_textured_prism(
			top_tool, side_tool, origin, local_points, cell_width, wall_height)
		has_shapes = true
	if not has_shapes:
		return
	var top_mesh := top_tool.commit()
	if top_mesh != null:
		var top_instance := _make_mesh_instance(top_mesh, top_material)
		top_instance.name = "Terrain_%s_top" % category_name
		_terrain_root.add_child(top_instance)
	var side_mesh := side_tool.commit()
	if side_mesh != null:
		var side_instance := _make_mesh_instance(side_mesh, side_material)
		side_instance.name = "Terrain_%s_sides" % category_name
		_terrain_root.add_child(side_instance)


## 抵消共享边界段：同一线段出现两次（相邻形状贴合）即从边集合移除；量化键容忍浮点误差。
func _toggle_boundary_segment(pending: Dictionary, a: Vector2, b: Vector2) -> void:
	if a.distance_squared_to(b) <= 0.000001:
		return
	var quant_a := Vector2i(roundi(a.x * 1000.0), roundi(a.y * 1000.0))
	var quant_b := Vector2i(roundi(b.x * 1000.0), roundi(b.y * 1000.0))
	if quant_b.x < quant_a.x or (quant_b.x == quant_a.x and quant_b.y < quant_a.y):
		var carried := quant_a
		quant_a = quant_b
		quant_b = carried
	var key := "%d,%d|%d,%d" % [quant_a.x, quant_a.y, quant_b.x, quant_b.y]
	if pending.has(key):
		pending.erase(key)
	else:
		pending[key] = [a, b]


## 汇总形状分类的连通外边界段（方块、斜面/圆角、圆柱）：相邻形状贴合的公共边被抵消，只保留连通外轮廓。
func _collect_boundary_segments(category: Dictionary, bounds: Rect2, cell_width: float) -> Array:
	var pending: Dictionary = {}
	for cell_item in category["cells"]:
		var cell: Vector2i = cell_item
		var origin := bounds.position + Vector2(cell) * cell_width
		var p00 := origin
		var p10 := origin + Vector2(cell_width, 0.0)
		var p11 := origin + Vector2(cell_width, cell_width)
		var p01 := origin + Vector2(0.0, cell_width)
		_toggle_boundary_segment(pending, p00, p10)
		_toggle_boundary_segment(pending, p10, p11)
		_toggle_boundary_segment(pending, p11, p01)
		_toggle_boundary_segment(pending, p01, p00)
	for item in category["polygons"]:
		var data: Dictionary = item
		var cell: Vector2i = data["cell"]
		var local_points: PackedVector2Array = data["local_points"]
		if local_points.size() < 3:
			continue
		var origin := bounds.position + Vector2(cell) * cell_width
		for index in range(local_points.size()):
			var a := origin + local_points[index]
			var b := origin + local_points[(index + 1) % local_points.size()]
			_toggle_boundary_segment(pending, a, b)
	for cell_item in category["cylinders"]:
		var cell: Vector2i = cell_item
		var center := bounds.position + (Vector2(cell) + Vector2(0.5, 0.5)) * cell_width
		var radius := cell_width * 0.5
		var segments := CYLINDER_VISUAL_SEGMENTS
		for index in range(segments):
			var angle_a := TAU * float(index) / float(segments)
			var angle_b := TAU * float(index + 1) / float(segments)
			var a := center + Vector2(cos(angle_a), sin(angle_a)) * radius
			var b := center + Vector2(cos(angle_b), sin(angle_b)) * radius
			_toggle_boundary_segment(pending, a, b)
	var result: Array = []
	for key in pending.keys():
		result.append(pending[key])
	return result


## 静态地图屏障的外观：只沿屏障连通区域的外轮廓生成半透明竖直面，不画顶面与相邻格之间的内部贴合面；
## 贴图自下而上阶梯渐隐。仅用于地图预设里的静态屏障，技能生成的临时屏障保持原盒体外观。
func _build_barrier_outline(
	category: Dictionary,
	bounds: Rect2,
	cell_width: float,
	wall_height: float
) -> void:
	var ratio := clampf(barrier_outline_height_ratio, 0.0, 2.0)
	if ratio <= 0.0:
		return
	var fade_height := maxf(wall_height * ratio, 0.001)
	var segments := _collect_boundary_segments(category, bounds, cell_width)
	if segments.is_empty():
		return
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lift := Vector3(0.0, fade_height, 0.0)
	var safe_cell := maxf(cell_width, 0.001)
	for segment in segments:
		var a: Vector2 = segment[0]
		var b: Vector2 = segment[1]
		var base_a := plane_to_ground(a)
		var base_b := plane_to_ground(b)
		var u_len := a.distance_to(b) / safe_cell
		_append_uv_quad(
			tool,
			Vector3.UP,
			base_a + lift,
			base_b + lift,
			base_b,
			base_a,
			Vector2(0.0, 0.0),
			Vector2(u_len, 0.0),
			Vector2(u_len, 1.0),
			Vector2(0.0, 1.0))
	var mesh := tool.commit()
	if mesh == null:
		return
	var instance := _make_mesh_instance(mesh, _barrier_material)
	instance.name = "Terrain_barrier_outline"
	_terrain_root.add_child(instance)


## 场地外围围边：沿场地四边向外铺一圈贴图围边，只做外观过渡，不参与碰撞与取景范围。
func _build_apron(bounds: Rect2, cell_width: float) -> void:
	if _active_theme == null or _apron_material == null:
		return
	var has_texture := (
		_active_theme.apron_texture != null or _active_theme.background_texture != null)
	if not has_texture or _active_theme.apron_width_cells <= 0.0:
		return
	var width := _active_theme.apron_width_cells * cell_width
	var outer := bounds.grow(width)
	var lift := Vector3(0.0, APRON_GROUND_OFFSET, 0.0)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var strips: Array[Rect2] = [
		Rect2(outer.position.x, outer.position.y, outer.size.x, width),
		Rect2(outer.position.x, bounds.end.y, outer.size.x, width),
		Rect2(outer.position.x, bounds.position.y, width, bounds.size.y),
		Rect2(bounds.end.x, bounds.position.y, width, bounds.size.y),
	]
	var uv_unit := maxf(cell_width * APRON_TILE_CELLS, 0.001)
	for rect in strips:
		var p00 := rect.position
		var p10 := Vector2(rect.end.x, rect.position.y)
		var p11 := rect.end
		var p01 := Vector2(rect.position.x, rect.end.y)
		_append_uv_quad(
			tool,
			Vector3.UP,
			plane_to_ground(p00) + lift,
			plane_to_ground(p10) + lift,
			plane_to_ground(p11) + lift,
			plane_to_ground(p01) + lift,
			(p00 - outer.position) / uv_unit,
			(p10 - outer.position) / uv_unit,
			(p11 - outer.position) / uv_unit,
			(p01 - outer.position) / uv_unit)
	var mesh := tool.commit()
	if mesh == null:
		return
	var instance := _make_mesh_instance(mesh, _apron_material)
	instance.name = "Apron"
	_terrain_root.add_child(instance)


## 创建球门 3D 盒体（合并为一个网格），并返回各球门在逻辑平面上的占地矩形（供自动取景）。
func _build_goals(wall_height: float) -> Array[Rect2]:
	var goal_rects: Array[Rect2] = []
	if not is_inside_tree():
		return goal_rects
	var goals := get_tree().get_nodes_in_group(Goal.GROUP_NAME)
	if _active_theme != null:
		return _build_textured_goals(goals, wall_height)
	var goal_tool := SurfaceTool.new()
	goal_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_goals := false
	for item in goals:
		var goal := item as Goal
		if goal == null:
			continue
		var half_length: float = maxf(goal.get_half_length(), 0.0)
		var size := Vector3(
			MapPreset.CELL_SIZE * logic_to_world_scale,
			wall_height,
			half_length * 2.0 * logic_to_world_scale)
		var origin := plane_to_ground(goal.global_position) + Vector3(0.0, wall_height * 0.5, 0.0)
		goal_tool.append_from(
			_unit_box_mesh, 0, Transform3D(Basis.IDENTITY.scaled(size), origin))
		has_goals = true
		var half_thickness: float = MapPreset.CELL_SIZE * 0.5
		goal_rects.append(Rect2(
			goal.global_position - Vector2(half_thickness, half_length),
			Vector2(half_thickness * 2.0, half_length * 2.0)))
	if has_goals:
		var goal_mesh := goal_tool.commit()
		if goal_mesh != null:
			var instance := _make_mesh_instance(goal_mesh, _goal_material)
			instance.name = "Goals"
			_terrain_root.add_child(instance)
	return goal_rects


## 主题贴图外观的球门：顶面与侧面分开合批，侧面沿长度按格平铺贴图。
func _build_textured_goals(goals: Array, wall_height: float) -> Array[Rect2]:
	var goal_rects: Array[Rect2] = []
	var top_tool := SurfaceTool.new()
	top_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side_tool := SurfaceTool.new()
	side_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_goals := false
	for item in goals:
		var goal := item as Goal
		if goal == null:
			continue
		var half_length: float = maxf(goal.get_half_length(), 0.0)
		var pos := goal.global_position
		var half_thickness: float = MapPreset.CELL_SIZE * 0.5
		var rect := Rect2(
			pos - Vector2(half_thickness, half_length),
			Vector2(half_thickness * 2.0, half_length * 2.0))
		goal_rects.append(rect)
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			continue
		_append_textured_box(
			top_tool,
			side_tool,
			rect,
			wall_height,
			Vector2(1.0, rect.size.y / MapPreset.CELL_SIZE),
			MapPreset.CELL_SIZE)
		has_goals = true
	if has_goals:
		var top_mesh := top_tool.commit()
		if top_mesh != null:
			var top_instance := _make_mesh_instance(top_mesh, _goal_top_material)
			top_instance.name = "Goals_top"
			_terrain_root.add_child(top_instance)
		var side_mesh := side_tool.commit()
		if side_mesh != null:
			var side_instance := _make_mesh_instance(side_mesh, _goal_side_material)
			side_instance.name = "Goals_sides"
			_terrain_root.add_child(side_instance)
	return goal_rects


func _sync_all() -> void:
	_ensure_visual_roots()
	_ensure_visual_resources()
	if _active_theme == null:
		_set_material_color(_ground_material, field_ground_color)
		if (
			_background_material != null
			and (not _has_background_texture or not _background_texture_color.is_equal_approx(background_color))
		):
			_apply_background_texture()
	if _background_environment != null:
		_background_environment.background_color = _resolve_background_color()
	_set_material_color(
		_shadow_material,
		Color(0.0, 0.0, 0.0, clampf(shadow_opacity, 0.0, 1.0)))
	_sync_units()
	_sync_balls()
	_sync_barriers()
	_sync_summons()
	_sync_projectiles()
	_sync_previews()
	_sync_telegraphs()


func _prune_visuals(visuals: Dictionary, active_ids: Dictionary) -> void:
	for visual_id in visuals.keys():
		if active_ids.has(visual_id):
			continue
		var entry: Dictionary = visuals[visual_id]
		visuals.erase(visual_id)
		_release_visual(entry)


## 回收不再活跃的动态视觉条目：按种类放入条目池复用，池满或无池键时释放节点。
func _release_visual(entry: Dictionary) -> void:
	var root := entry.get("root") as Node3D
	if root == null or not is_instance_valid(root):
		return
	root.visible = false
	var pool_key := StringName(entry.get("pool_key", &""))
	if pool_key == &"":
		if root.get_parent() != null:
			root.get_parent().remove_child(root)
		root.queue_free()
		return
	var pool: Array = _visual_pools.get(pool_key, [])
	if pool.size() >= VISUAL_POOL_LIMIT:
		if root.get_parent() != null:
			root.get_parent().remove_child(root)
		root.queue_free()
		return
	pool.append(entry)
	_visual_pools[pool_key] = pool


## 从条目池取出同种可复用条目并复位根节点变换；无可用条目时返回空字典，由调用方新建。
func _take_pooled_visual(pool_key: StringName) -> Dictionary:
	var pool: Array = _visual_pools.get(pool_key, [])
	while not pool.is_empty():
		var entry: Dictionary = pool.pop_back()
		var root := entry.get("root") as Node3D
		if root == null or not is_instance_valid(root):
			continue
		root.visible = true
		root.position = Vector3.ZERO
		root.rotation = Vector3.ZERO
		root.scale = Vector3.ONE
		return entry
	return {}


func _sync_units() -> void:
	if not is_inside_tree():
		return
	var active_ids: Dictionary = {}
	var units := get_tree().get_nodes_in_group(Unit.GROUP_NAME)
	for item in units:
		var unit := item as Unit
		if unit == null:
			continue
		var unit_id: int = unit.get_instance_id()
		active_ids[unit_id] = true
		var entry: Dictionary = _unit_visuals.get(unit_id, {})
		if entry.is_empty():
			entry = _create_unit_visual(unit)
			_unit_visuals[unit_id] = entry
		_update_unit_visual(unit, entry)
	_prune_visuals(_unit_visuals, active_ids)


func _create_unit_visual(unit: Unit) -> Dictionary:
	var root := Node3D.new()
	root.name = "UnitVisual"
	_dynamic_root.add_child(root)

	var entry: Dictionary = {}
	var slime_model := SlimeUnitVisual.new()
	slime_model.name = "SlimeModel"
	root.add_child(slime_model)
	if slime_model.setup(unit):
		entry["slime_model"] = slime_model
	else:
		# 模型或导入资源缺失时保留原胶囊占位，不影响比赛启动。
		root.remove_child(slime_model)
		slime_model.queue_free()
		var body_material := _make_material(unit.get_visual_color())
		body_material.roughness = 0.5
		var body_mesh := CapsuleMesh.new()
		body_mesh.radial_segments = 12
		body_mesh.rings = 4
		var body := _make_mesh_instance(body_mesh, body_material)
		body.name = "Body"
		root.add_child(body)
		entry["body"] = body
		entry["body_mesh"] = body_mesh
		entry["body_material"] = body_material

	var shadow := _make_mesh_instance(_unit_disc_mesh, _shadow_material)
	shadow.name = "Shadow"
	shadow.position = Vector3(0.0, SHADOW_DECAL_Y, 0.0)
	root.add_child(shadow)

	# 攻击范围贴地贴花：位于地面之上、角色之下；角色与墙体为写深度的不透明几何，贴花保留深度测试即被其遮挡。
	var attack_fill := _make_mesh_instance(
		_unit_disc_mesh,
		_shared_material(Color(1.0, 1.0, 1.0, 0.0), GROUND_UNDER_ENTITY_FILL_RENDER_PRIORITY))
	attack_fill.name = "AttackRangeFill"
	attack_fill.position = Vector3(0.0, GROUND_UNDER_ENTITY_FILL_Y, 0.0)
	root.add_child(attack_fill)
	var attack_outline := _make_mesh_instance(
		_unit_ring_mesh,
		_shared_material(Color(1.0, 1.0, 1.0, 0.0), GROUND_UNDER_ENTITY_OUTLINE_RENDER_PRIORITY))
	attack_outline.name = "AttackRangeOutline"
	attack_outline.position = Vector3(0.0, GROUND_UNDER_ENTITY_OUTLINE_Y, 0.0)
	root.add_child(attack_outline)

	# 血条与热量改由投影覆盖层绘制；该节点只提供包含角色/跳跃高度的世界锚点。
	var bar_root := Node3D.new()
	bar_root.name = "StatusBarAnchor"
	root.add_child(bar_root)

	entry["root"] = root
	entry["shadow"] = shadow
	entry["attack_range_fill"] = attack_fill
	entry["attack_range_outline"] = attack_outline
	entry["bar_root"] = bar_root
	return entry


func _update_unit_visual(unit: Unit, entry: Dictionary) -> void:
	var root := entry["root"] as Node3D
	var ground := plane_to_ground(unit.global_position)
	root.position = ground
	var slime_model := entry.get("slime_model") as SlimeUnitVisual

	var radius_world: float = maxf(unit.get_body_radius(), 0.0) * logic_to_world_scale
	var jumping: bool = unit.is_jump_active()
	var jump_start: Vector2 = unit.get_jump_start_position()
	var jump_target: Vector2 = unit.get_jump_target_position()
	var jump_lift: float = 0.0
	if jumping:
		var span: float = jump_start.distance_to(jump_target)
		var progress: float = 0.0
		if span > 0.001:
			progress = clampf(jump_start.distance_to(unit.global_position) / span, 0.0, 1.0)
		# 跳跃高度只驱动模型升降；逻辑地面位置与落点保持 2D 权威值。
		jump_lift = maxf(visual_height_to_vertical(jump_visual_height), 0.0) * sin(progress * PI)
	# 透视模式会隐藏球场的 2D 根节点；只能检查单位自身是否被预览临时隐藏。
	var unit_visible := radius_world > 0.0 and unit.visible
	var visual_height := 0.0
	if slime_model != null:
		slime_model.set_body_radius_world(radius_world)
		slime_model.position = Vector3(0.0, jump_lift, 0.0)
		slime_model.sync(unit)
		slime_model.visible = unit_visible
		visual_height = slime_model.get_visual_height()
	else:
		var mesh_radius: float = maxf(radius_world, 0.001)
		var capsule_height: float = maxf(
			visual_height_to_vertical(unit_visual_height),
			mesh_radius * 2.0 + 0.001)
		var body_mesh := entry["body_mesh"] as CapsuleMesh
		if not is_equal_approx(body_mesh.radius, mesh_radius):
			body_mesh.radius = mesh_radius
		if not is_equal_approx(body_mesh.height, capsule_height):
			body_mesh.height = capsule_height
		_set_material_color(
			entry["body_material"] as StandardMaterial3D, unit.get_visual_color())
		var body := entry["body"] as MeshInstance3D
		body.position = Vector3(0.0, capsule_height * 0.5 + jump_lift, 0.0)
		body.visible = unit_visible
		visual_height = capsule_height

	# 史莱姆跟随动作瞄准/蓄力/击退/静止保持朝向；回退胶囊同样读取只读表现朝向。
	var facing_direction := unit.get_visual_facing_direction()
	if slime_model != null:
		var slime_facing := slime_model.get_facing_direction()
		if not slime_facing.is_zero_approx():
			facing_direction = slime_facing
	if not facing_direction.is_zero_approx():
		root.rotation.y = -facing_direction.angle()

	var shadow := entry["shadow"] as MeshInstance3D
	shadow.visible = unit_visible
	var shadow_radius := radius_world
	if slime_model != null:
		shadow_radius = SlimeUnitVisual.get_visual_footprint_radius_world(radius_world)
	var shadow_scale: float = shadow_radius * SHADOW_DISC_RADIUS_SCALE
	shadow.scale = Vector3(shadow_scale, 1.0, shadow_scale)

	# 攻击范围贴花只读逻辑攻击半径与血条颜色，绘制在地面与角色之间（透视模式下 2D 攻击圈被覆盖层跳过）。
	var attack_range_world: float = maxf(unit.get_attack_radius(), 0.0) * logic_to_world_scale
	var show_attack_range := unit_visible and attack_range_world > 0.0
	var attack_fill := entry["attack_range_fill"] as MeshInstance3D
	var attack_outline := entry["attack_range_outline"] as MeshInstance3D
	attack_fill.visible = show_attack_range
	attack_outline.visible = show_attack_range
	if show_attack_range:
		var base_color: Color = unit.health_bar_color
		var fill_color := base_color
		fill_color.a *= 0.15
		var outline_color := base_color
		outline_color.a = 0.7
		var attack_scale := Vector3(attack_range_world, 1.0, attack_range_world)
		attack_fill.scale = attack_scale
		attack_outline.scale = attack_scale
		_assign_shared_material(
			entry, &"attack_range_fill_material", attack_fill, fill_color,
			GROUND_UNDER_ENTITY_FILL_RENDER_PRIORITY)
		_assign_shared_material(
			entry, &"attack_range_outline_material", attack_outline, outline_color,
			GROUND_UNDER_ENTITY_OUTLINE_RENDER_PRIORITY)

	_update_unit_status_anchor(unit, entry, visual_height, jump_lift)


## 返回单位头顶状态条的 3D 锚点；没有对应表现节点时返回 null。
func get_unit_bar_anchor_world(unit: Unit) -> Variant:
	if unit == null:
		return null
	var entry: Dictionary = _unit_visuals.get(unit.get_instance_id(), {})
	var bar_root := entry.get("bar_root") as Node3D
	if bar_root == null or not is_instance_valid(bar_root):
		return null
	return bar_root.global_position


func _update_unit_status_anchor(
	unit: Unit,
	entry: Dictionary,
	visual_height: float,
	jump_lift: float
) -> void:
	var bar_root := entry["bar_root"] as Node3D
	var bar_height: float = maxf(unit.health_bar_size.y, 0.0) * logic_to_world_scale
	var gap: float = maxf(visual_height_to_vertical(HEALTH_BAR_VERTICAL_GAP), 0.0)
	bar_root.position = Vector3(
		unit.health_bar_offset.x * logic_to_world_scale,
		visual_height + jump_lift + bar_height * 0.5 + gap,
		0.0)


## 当前单位的视觉顶部高度（逻辑视觉单位）：有史莱姆模型时按实际模型等比换算，
## 无模型时沿用胶囊视觉高度。供头顶名字、拖拽预览等共享取景使用。
func get_unit_visual_logical_height_for_radius(radius_world: float) -> float:
	var vertical_scale := maxf(vertical_offset_scale, 0.0001)
	if SlimeUnitVisual.is_model_available():
		var slime_height := SlimeUnitVisual.get_visual_height_for_radius_world(radius_world)
		if slime_height > 0.0:
			return slime_height / vertical_scale
	return maxf(unit_visual_height, radius_world * 2.0 / vertical_scale)


func _sync_balls() -> void:
	if not is_inside_tree():
		return
	var active_ids: Dictionary = {}
	var balls := get_tree().get_nodes_in_group(Ball.GROUP_NAME)
	for item in balls:
		var ball := item as Ball
		if ball == null:
			continue
		var ball_id: int = ball.get_instance_id()
		active_ids[ball_id] = true
		var entry: Dictionary = _ball_visuals.get(ball_id, {})
		if entry.is_empty():
			entry = _create_ball_visual(ball)
			_ball_visuals[ball_id] = entry
		_update_ball_visual(ball, entry)
	_prune_visuals(_ball_visuals, active_ids)


func _create_ball_visual(ball: Ball) -> Dictionary:
	var root := Node3D.new()
	root.name = "BallVisual"
	_dynamic_root.add_child(root)

	var body_material := _make_material(ball.get_body_color())
	body_material.roughness = 0.5
	var body := _make_mesh_instance(_unit_sphere_mesh, body_material)
	body.name = "Body"
	root.add_child(body)

	var shadow := _make_mesh_instance(_unit_disc_mesh, _shadow_material)
	shadow.name = "Shadow"
	shadow.position = Vector3(0.0, SHADOW_DECAL_Y, 0.0)
	root.add_child(shadow)

	# 球判定圈贴地贴花：位于地面之上、球与角色之下，保留深度测试按不透明深度遮挡。
	var contact_fill := _make_mesh_instance(
		_unit_disc_mesh,
		_shared_material(Color(1.0, 1.0, 1.0, 0.0), GROUND_UNDER_ENTITY_FILL_RENDER_PRIORITY))
	contact_fill.name = "ContactRangeFill"
	contact_fill.position = Vector3(0.0, GROUND_UNDER_ENTITY_FILL_Y, 0.0)
	root.add_child(contact_fill)
	var contact_outline := _make_mesh_instance(
		_ball_ring_mesh,
		_shared_material(Color(1.0, 1.0, 1.0, 0.0), GROUND_UNDER_ENTITY_OUTLINE_RENDER_PRIORITY))
	contact_outline.name = "ContactRangeOutline"
	contact_outline.position = Vector3(0.0, GROUND_UNDER_ENTITY_OUTLINE_Y, 0.0)
	root.add_child(contact_outline)

	# 球拖尾：贴地 3D 网格（顶点色渐细渐淡），保留深度测试由角色与墙体遮挡；每帧按拖尾采样重建表面。
	var trail_material := _make_material(Color.WHITE, BALL_TRAIL_RENDER_PRIORITY)
	trail_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_material.vertex_color_use_as_albedo = true
	var trail := MeshInstance3D.new()
	trail.name = "Trail"
	trail.material_override = trail_material
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.visible = false
	root.add_child(trail)

	return {
		"root": root,
		"body": body,
		"body_material": body_material,
		"shadow": shadow,
		"contact_fill": contact_fill,
		"contact_outline": contact_outline,
		"trail": trail,
	}


func _update_ball_visual(ball: Ball, entry: Dictionary) -> void:
	var root := entry["root"] as Node3D
	root.position = plane_to_ground(ball.global_position)
	var radius_world: float = maxf(ball.get_radius(), 0.0) * logic_to_world_scale
	var body := entry["body"] as MeshInstance3D
	var shadow := entry["shadow"] as MeshInstance3D
	var show_body: bool = radius_world > 0.0
	body.visible = show_body
	shadow.visible = show_body
	_update_ball_contact_range(entry, show_body, radius_world)
	_update_ball_trail(ball, entry, show_body)
	if not show_body:
		return
	var diameter: float = radius_world * 2.0
	body.position = Vector3(0.0, radius_world, 0.0)
	body.scale = Vector3(diameter, diameter, diameter)
	_set_material_color(
		entry["body_material"] as StandardMaterial3D, ball.get_body_color())
	var shadow_scale: float = radius_world * SHADOW_DISC_RADIUS_SCALE
	shadow.scale = Vector3(shadow_scale, 1.0, shadow_scale)


## 球判定圈只读贴地贴花：颜色与不透明度沿用 Ball 的判定圈常量，半径取球逻辑碰撞半径。
func _update_ball_contact_range(entry: Dictionary, show_body: bool, radius_world: float) -> void:
	var contact_fill := entry["contact_fill"] as MeshInstance3D
	var contact_outline := entry["contact_outline"] as MeshInstance3D
	contact_fill.visible = show_body
	contact_outline.visible = show_body
	if not show_body:
		return
	var ring_scale := Vector3(radius_world, 1.0, radius_world)
	contact_fill.scale = ring_scale
	contact_outline.scale = ring_scale
	_assign_shared_material(
		entry, &"contact_fill_material", contact_fill,
		Color(Ball.CONTACT_RANGE_COLOR, Ball.CONTACT_RANGE_FILL_ALPHA),
		GROUND_UNDER_ENTITY_FILL_RENDER_PRIORITY)
	_assign_shared_material(
		entry, &"contact_range_outline_material", contact_outline,
		Color(Ball.CONTACT_RANGE_COLOR, Ball.CONTACT_RANGE_OUTLINE_ALPHA),
		GROUND_UNDER_ENTITY_OUTLINE_RENDER_PRIORITY)


## 球拖尾只读贴地网格：按 Ball 的拖尾采样逐段取方向生成带顶点色渐细渐淡的带状面，局部坐标相对球视觉根节点。
func _update_ball_trail(ball: Ball, entry: Dictionary, show_body: bool) -> void:
	var trail := entry["trail"] as MeshInstance3D
	if not show_body:
		trail.visible = false
		return
	var state: Dictionary = ball.get_trail_visual_state()
	var positions: Array = state.get("positions", [])
	var ages: Array = state.get("ages", [])
	if not bool(state.get("enabled", false)) or positions.size() < 2 or ages.size() < positions.size():
		trail.visible = false
		return
	var duration: float = maxf(float(state.get("duration", 0.001)), 0.001)
	var max_width: float = maxf(float(state.get("max_width", 0.0)), 0.0)
	var trail_color: Color = state.get("color", Color.WHITE)
	var half_width_factor := max_width * 0.5 * logic_to_world_scale
	var ball_position := ball.global_position
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var factors: Array[float] = []
	for index in range(positions.size()):
		factors.append(clampf(1.0 - float(ages[index]) / duration, 0.0, 1.0))
	for index in range(positions.size() - 1):
		var start_point: Vector2 = positions[index]
		var end_point: Vector2 = positions[index + 1]
		var delta := end_point - start_point
		if delta.is_zero_approx():
			continue
		var tangent := delta.normalized()
		var normal := Vector2(-tangent.y, tangent.x)
		var start_fade := factors[index]
		var end_fade := factors[index + 1]
		var start_half := half_width_factor * lerpf(0.12, 1.0, start_fade)
		var end_half := half_width_factor * lerpf(0.12, 1.0, end_fade)
		var start_local := (start_point - ball_position) * logic_to_world_scale
		var end_local := (end_point - ball_position) * logic_to_world_scale
		var start_left := Vector3(
			start_local.x + normal.x * start_half, BALL_TRAIL_Y,
			start_local.y + normal.y * start_half)
		var start_right := Vector3(
			start_local.x - normal.x * start_half, BALL_TRAIL_Y,
			start_local.y - normal.y * start_half)
		var end_left := Vector3(
			end_local.x + normal.x * end_half, BALL_TRAIL_Y,
			end_local.y + normal.y * end_half)
		var end_right := Vector3(
			end_local.x - normal.x * end_half, BALL_TRAIL_Y,
			end_local.y - normal.y * end_half)
		var start_color := Color(
			trail_color.r, trail_color.g, trail_color.b,
			trail_color.a * pow(start_fade, 1.6))
		var end_color := Color(
			trail_color.r, trail_color.g, trail_color.b,
			trail_color.a * pow(end_fade, 1.6))
		var base := vertices.size()
		vertices.append(start_left)
		vertices.append(start_right)
		vertices.append(end_right)
		vertices.append(end_left)
		for _normal_index in range(4):
			normals.append(Vector3.UP)
		colors.append(start_color)
		colors.append(start_color)
		colors.append(end_color)
		colors.append(end_color)
		indices.append(base)
		indices.append(base + 1)
		indices.append(base + 2)
		indices.append(base)
		indices.append(base + 2)
		indices.append(base + 3)
	if vertices.is_empty():
		trail.visible = false
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := trail.mesh as ArrayMesh
	if mesh == null:
		mesh = ArrayMesh.new()
		trail.mesh = mesh
	mesh.clear_surfaces()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	trail.visible = true


func _sync_barriers() -> void:
	if not is_inside_tree():
		return
	var active_ids: Dictionary = {}
	for item in get_tree().get_nodes_in_group(SkillBarrier.EFFECT_GROUP_NAME):
		var barrier := item as SkillBarrier
		if barrier == null:
			continue
		var barrier_id: int = barrier.get_instance_id()
		active_ids[barrier_id] = true
		var entry: Dictionary = _barrier_visuals.get(barrier_id, {})
		if entry.is_empty():
			entry = _take_pooled_visual(&"barrier")
			if entry.is_empty():
				entry = _create_barrier_visual()
			_barrier_visuals[barrier_id] = entry
		_update_barrier_visual(barrier, entry)
	_prune_visuals(_barrier_visuals, active_ids)


func _create_barrier_visual() -> Dictionary:
	var root := Node3D.new()
	root.name = "SkillBarrierVisual"
	_dynamic_root.add_child(root)
	var fill_material := _shared_material(SkillBarrier.FILL_COLOR)
	var outline_material := _shared_material(SkillBarrier.OUTLINE_COLOR)
	var body := _make_mesh_instance(_unit_box_mesh, fill_material)
	body.name = "Fill"
	root.add_child(body)
	var edges: Array[MeshInstance3D] = []
	for index in range(4):
		var edge := _make_mesh_instance(_unit_box_mesh, outline_material)
		edge.name = "Outline%d" % index
		root.add_child(edge)
		edges.append(edge)
	return {
		"root": root,
		"pool_key": &"barrier",
		"body": body,
		"edges": edges,
	}


func _update_barrier_visual(barrier: SkillBarrier, entry: Dictionary) -> void:
	var root := entry["root"] as Node3D
	root.position = plane_to_ground(barrier.global_position)
	root.rotation.y = -barrier.rotation
	root.visible = barrier.visible
	var thickness: float = maxf(barrier.barrier_size.x, 0.0) * logic_to_world_scale
	var length: float = maxf(barrier.barrier_size.y, 0.0) * logic_to_world_scale
	var height: float = maxf(visual_height_to_vertical(wall_visual_height), thickness)
	var body := entry["body"] as MeshInstance3D
	body.position = Vector3(0.0, height * 0.5, 0.0)
	body.scale = Vector3(thickness, height, length)
	body.visible = thickness > 0.0 and length > 0.0
	var edge_width: float = maxf(1.0 * logic_to_world_scale, 0.001)
	var half_thickness := thickness * 0.5
	var half_length := length * 0.5
	var edges: Array = entry["edges"]
	for index in range(edges.size()):
		var edge := edges[index] as MeshInstance3D
		edge.visible = thickness > 0.0 and length > 0.0
		edge.position.y = height
		match index:
			0:
				edge.position.x = -half_thickness
				edge.position.z = 0.0
				edge.scale = Vector3(edge_width, edge_width, length + edge_width)
			1:
				edge.position.x = half_thickness
				edge.position.z = 0.0
				edge.scale = Vector3(edge_width, edge_width, length + edge_width)
			2:
				edge.position.x = 0.0
				edge.position.z = -half_length
				edge.scale = Vector3(thickness + edge_width, edge_width, edge_width)
			_:
				edge.position.x = 0.0
				edge.position.z = half_length
				edge.scale = Vector3(thickness + edge_width, edge_width, edge_width)


func _sync_summons() -> void:
	if not is_inside_tree():
		return
	var active_ids: Dictionary = {}
	for item in get_tree().get_nodes_in_group(SkillTurret.GROUP_NAME):
		var turret := item as SkillTurret
		if turret == null:
			continue
		var turret_id: int = turret.get_instance_id()
		active_ids[turret_id] = true
		var entry: Dictionary = _summon_visuals.get(turret_id, {})
		if turret is SlimeSummon:
			var summon := turret as SlimeSummon
			if entry.is_empty():
				entry = _take_pooled_visual(&"slime_summon")
				if entry.is_empty():
					entry = _create_summon_visual(summon)
				_summon_visuals[turret_id] = entry
			_update_summon_visual(summon, entry)
		else:
			if entry.is_empty():
				var kind := String(turret.get_turret_visual_state().get("kind", "turret"))
				entry = _take_pooled_visual(StringName("turret:" + kind))
				if entry.is_empty():
					entry = _create_turret_visual(turret)
				_summon_visuals[turret_id] = entry
			_update_turret_visual(turret, entry)
	_prune_visuals(_summon_visuals, active_ids)


func _create_turret_visual(turret: SkillTurret) -> Dictionary:
	var state := turret.get_turret_visual_state()
	var kind := String(state["kind"])
	var root := Node3D.new()
	root.name = "BalloonVisual" if kind == "balloon" else "TurretVisual"
	_dynamic_root.add_child(root)
	var body_material := _shared_material(state["body_color"])
	var body := _make_mesh_instance(
		_unit_sphere_mesh if kind == "balloon" else _unit_cylinder_mesh,
		body_material)
	body.name = "Body"
	root.add_child(body)
	var inner_material := _shared_material(state["inner_color"])
	var inner := _make_mesh_instance(_unit_disc_mesh, inner_material)
	inner.name = "InnerMark"
	root.add_child(inner)
	var outline_material := _shared_material(state["outline_color"])
	var outline := _make_mesh_instance(_unit_ring_mesh, outline_material)
	outline.name = "Outline"
	outline.position.y = PREVIEW_OUTLINE_Y
	root.add_child(outline)
	var aim_root := Node3D.new()
	aim_root.name = "AimRoot"
	root.add_child(aim_root)
	var barrel := _make_mesh_instance(_unit_box_mesh, outline_material)
	barrel.name = "Barrel"
	aim_root.add_child(barrel)
	var highlight := _make_mesh_instance(_unit_disc_mesh, inner_material)
	highlight.name = "Highlight"
	root.add_child(highlight)
	var knot := _make_mesh_instance(_unit_box_mesh, outline_material)
	knot.name = "Knot"
	root.add_child(knot)
	var string := _make_mesh_instance(_unit_box_mesh, outline_material)
	string.name = "String"
	root.add_child(string)
	var bar_root := Node3D.new()
	bar_root.name = "StatusBarAnchor"
	root.add_child(bar_root)
	return {
		"root": root,
		"pool_key": StringName("turret:" + kind),
		"kind": kind,
		"body": body,
		"body_material": body_material,
		"inner": inner,
		"inner_material": inner_material,
		"outline": outline,
		"outline_material": outline_material,
		"aim_root": aim_root,
		"barrel": barrel,
		"highlight": highlight,
		"knot": knot,
		"string": string,
		"bar_root": bar_root,
	}


func _update_turret_visual(turret: SkillTurret, entry: Dictionary) -> void:
	var root := entry["root"] as Node3D
	var state := turret.get_turret_visual_state()
	var removed := bool(state.get("removed", false))
	root.visible = turret.visible and not removed
	root.position = plane_to_ground(turret.global_position)
	var logical_radius: float = state["radius"]
	var radius := maxf(logical_radius, 0.0) * logic_to_world_scale
	var diameter := radius * 2.0
	var kind := String(entry["kind"])
	var body := entry["body"] as MeshInstance3D
	body.visible = radius > 0.0
	var inner := entry["inner"] as MeshInstance3D
	var outline := entry["outline"] as MeshInstance3D
	_assign_shared_material(entry, &"body_material", body, state["body_color"])
	_assign_shared_material(entry, &"inner_material", inner, state["inner_color"])
	_assign_shared_material(entry, &"outline_material", outline, state["outline_color"])
	inner.visible = radius > 0.0
	outline.visible = radius > 0.0
	outline.scale = Vector3(radius, 1.0, radius)

	var body_top := diameter
	if kind == "balloon":
		body.position.y = radius
		body.scale = Vector3(diameter, diameter, diameter)
		inner.visible = false
		var highlight := entry["highlight"] as MeshInstance3D
		var highlight_x := logical_radius * -0.3 * logic_to_world_scale
		var highlight_z := logical_radius * -0.32 * logic_to_world_scale
		var surface := sqrt(maxf(radius * radius - highlight_x * highlight_x - highlight_z * highlight_z, 0.0))
		highlight.visible = radius > 0.0
		highlight.position = Vector3(highlight_x, radius + surface + 0.004, highlight_z)
		var highlight_diameter := logical_radius * 0.44 * logic_to_world_scale
		highlight.scale = Vector3(highlight_diameter, 1.0, highlight_diameter)
		var knot := entry["knot"] as MeshInstance3D
		knot.visible = radius > 0.0
		knot.position = Vector3(0.0, radius * 0.35, (logical_radius + 3.0) * logic_to_world_scale)
		knot.scale = Vector3(
			8.0 * logic_to_world_scale,
			5.0 * logic_to_world_scale,
			6.0 * logic_to_world_scale)
		var string_mesh := entry["string"] as MeshInstance3D
		string_mesh.visible = radius > 0.0
		string_mesh.position = Vector3(0.0, radius * 0.25, (logical_radius + 12.5) * logic_to_world_scale)
		string_mesh.scale = Vector3(
			1.2 * logic_to_world_scale,
			1.2 * logic_to_world_scale,
			7.0 * logic_to_world_scale)
		entry["aim_root"].visible = false
	else:
		body_top = radius * 1.2
		body.position.y = body_top * 0.5
		body.scale = Vector3(diameter, body_top, diameter)
		inner.position.y = body_top + 0.005
		inner.scale = Vector3(radius * 0.52, 1.0, radius * 0.52)
		var aim_root := entry["aim_root"] as Node3D
		aim_root.visible = radius > 0.0
		aim_root.rotation.y = -float(state["aim_angle"])
		var barrel := entry["barrel"] as MeshInstance3D
		barrel.position = Vector3((logical_radius * 0.675 + 2.5) * logic_to_world_scale, body_top * 0.72, 0.0)
		barrel.scale = Vector3(
			(logical_radius * 0.65 + 5.0) * logic_to_world_scale,
			3.0 * logic_to_world_scale,
			3.0 * logic_to_world_scale)
		entry["highlight"].visible = false
		entry["knot"].visible = false
		entry["string"].visible = false

	var bar_center: Vector2 = state["bar_center"]
	var bar_gap: float = state["bar_gap"]
	var bar_root := entry["bar_root"] as Node3D
	bar_root.position = Vector3(
		bar_center.x * logic_to_world_scale,
		body_top + visual_height_to_vertical(bar_gap),
		0.0)


func _create_summon_visual(summon: SlimeSummon) -> Dictionary:
	var root := Node3D.new()
	root.name = "SlimeSummonVisual"
	_dynamic_root.add_child(root)
	var squash_root := Node3D.new()
	squash_root.name = "SquashRoot"
	root.add_child(squash_root)

	var body_material := _make_material(summon.body_color)
	var body := _make_mesh_instance(_unit_sphere_mesh, body_material)
	body.name = "Body"
	squash_root.add_child(body)
	var outline_material := _shared_material(summon.body_color.darkened(0.62))
	var outline := _make_mesh_instance(_unit_ring_mesh, outline_material)
	outline.name = "Outline"
	outline.position.y = PREVIEW_OUTLINE_Y
	squash_root.add_child(outline)
	var holding_material := _shared_material(Color(
		summon.body_color.r, summon.body_color.g, summon.body_color.b, 0.5))
	var holding := _make_mesh_instance(_unit_disc_mesh, holding_material)
	holding.name = "HoldingGlow"
	holding.position.y = PREVIEW_FILL_Y
	squash_root.add_child(holding)
	var eye_material := _shared_material(summon.body_color.darkened(0.62))
	var left_eye := _make_mesh_instance(_unit_disc_mesh, eye_material)
	var right_eye := _make_mesh_instance(_unit_disc_mesh, eye_material)
	left_eye.name = "LeftEye"
	right_eye.name = "RightEye"
	squash_root.add_child(left_eye)
	squash_root.add_child(right_eye)
	var highlight_material := _shared_material(Color(1.0, 1.0, 1.0, 0.45))
	var highlight := _make_mesh_instance(_unit_disc_mesh, highlight_material)
	highlight.name = "Highlight"
	squash_root.add_child(highlight)

	var shadow := _make_mesh_instance(_unit_disc_mesh, _shadow_material)
	shadow.name = "Shadow"
	shadow.position.y = SHADOW_DECAL_Y
	root.add_child(shadow)
	var bar_root := Node3D.new()
	bar_root.name = "StatusBarAnchor"
	root.add_child(bar_root)
	return {
		"root": root,
		"pool_key": &"slime_summon",
		"squash_root": squash_root,
		"body": body,
		"body_material": body_material,
		"outline": outline,
		"outline_material": outline_material,
		"holding": holding,
		"holding_material": holding_material,
		"left_eye": left_eye,
		"right_eye": right_eye,
		"eye_material": eye_material,
		"highlight": highlight,
		"shadow": shadow,
		"bar_root": bar_root,
	}


func _update_summon_visual(summon: SlimeSummon, entry: Dictionary) -> void:
	var root := entry["root"] as Node3D
	root.position = plane_to_ground(summon.global_position)
	root.visible = summon.visible
	var state := summon.get_visual_state()
	var logical_radius: float = state["radius"]
	var radius := maxf(logical_radius, 0.0) * logic_to_world_scale
	var diameter := radius * 2.0
	var show_body := radius > 0.0
	var body := entry["body"] as MeshInstance3D
	body.visible = show_body
	body.position.y = radius
	body.scale = Vector3(diameter, diameter, diameter)
	_set_material_color(entry["body_material"] as StandardMaterial3D, state["body_color"])

	var squash: float = state["squash"]
	var squash_root := entry["squash_root"] as Node3D
	squash_root.scale = Vector3(1.0 + squash, 1.0, 1.0 - squash)
	var outline := entry["outline"] as MeshInstance3D
	outline.visible = show_body
	outline.scale = Vector3(radius, 1.0, radius)
	var outline_color: Color = state["outline_color"]
	_assign_shared_material(entry, &"outline_material", outline, outline_color)
	var left_eye := entry["left_eye"] as MeshInstance3D
	var right_eye := entry["right_eye"] as MeshInstance3D
	var eye_material := _assign_shared_material(
		entry, &"eye_material", left_eye, outline_color)
	if right_eye.material_override != eye_material:
		right_eye.material_override = eye_material
	var holding := entry["holding"] as MeshInstance3D
	holding.visible = show_body and bool(state["holding"])
	var holding_radius: float = (logical_radius + 2.5) * logic_to_world_scale
	holding.scale = Vector3(holding_radius, 1.0, holding_radius)
	_assign_shared_material(
		entry,
		&"holding_material",
		holding,
		Color(summon.body_color.r, summon.body_color.g, summon.body_color.b, 0.5))

	var eye_radius := maxf(logical_radius * 0.12, 1.0)
	_place_summon_face_decal(
		entry["left_eye"] as MeshInstance3D,
		logical_radius * -0.25, 0.0, eye_radius, radius)
	_place_summon_face_decal(
		entry["right_eye"] as MeshInstance3D,
		logical_radius * 0.25, 0.0, eye_radius, radius)
	_place_summon_face_decal(
		entry["highlight"] as MeshInstance3D,
		logical_radius * -0.28, logical_radius * -0.32,
		logical_radius * 0.24, radius)

	var shadow := entry["shadow"] as MeshInstance3D
	shadow.visible = show_body
	var shadow_scale := radius * SHADOW_DISC_RADIUS_SCALE
	shadow.scale = Vector3(shadow_scale, 1.0, shadow_scale)

	var bar_center: Vector2 = state["bar_center"]
	var above_top := maxf(-bar_center.y - logical_radius, 0.0)
	var bar_root := entry["bar_root"] as Node3D
	bar_root.position = Vector3(
		bar_center.x * logic_to_world_scale,
		diameter + visual_height_to_vertical(above_top),
		0.0)


func _place_summon_face_decal(
	decal: MeshInstance3D,
	logical_x: float,
	logical_y: float,
	logical_radius: float,
	body_radius: float
) -> void:
	decal.visible = body_radius > 0.0 and logical_radius > 0.0
	if not decal.visible:
		return
	var x := logical_x * logic_to_world_scale
	var z := logical_y * logic_to_world_scale
	var surface_height := sqrt(maxf(body_radius * body_radius - x * x - z * z, 0.0))
	decal.position = Vector3(x, body_radius + surface_height + 0.004, z)
	var diameter := logical_radius * 2.0 * logic_to_world_scale
	decal.scale = Vector3(diameter, 1.0, diameter)


## 返回史莱姆召唤物血条的 3D 锚点；没有对应表现节点时返回 null。
func get_summon_bar_anchor_world(summon: SlimeSummon) -> Variant:
	if summon == null:
		return null
	var entry: Dictionary = _summon_visuals.get(summon.get_instance_id(), {})
	var bar_root := entry.get("bar_root") as Node3D
	if bar_root == null or not is_instance_valid(bar_root):
		return null
	return bar_root.global_position


## 返回普通炮台或气球血条的 3D 锚点；没有对应表现节点时返回 null。
func get_turret_bar_anchor_world(turret: SkillTurret) -> Variant:
	if turret == null:
		return null
	var entry: Dictionary = _summon_visuals.get(turret.get_instance_id(), {})
	var bar_root := entry.get("bar_root") as Node3D
	if bar_root == null or not is_instance_valid(bar_root):
		return null
	return bar_root.global_position


func _sync_projectiles() -> void:
	if not is_inside_tree():
		return
	var active_ids: Dictionary = {}
	for item in get_tree().get_nodes_in_group(&"skill_effects"):
		if not item.has_method("get_perspective_visual_state"):
			continue
		var projectile_id: int = item.get_instance_id()
		active_ids[projectile_id] = true
		var entry: Dictionary = _projectile_visuals.get(projectile_id, {})
		if entry.is_empty():
			var kind := String(item.get_perspective_visual_state().get("kind", "orb"))
			entry = _take_pooled_visual(StringName("projectile:" + kind))
			if entry.is_empty():
				entry = _create_projectile_visual(item.get_perspective_visual_state())
			_projectile_visuals[projectile_id] = entry
		_update_projectile_visual(item, entry)
	_prune_visuals(_projectile_visuals, active_ids)


func _create_projectile_visual(state: Dictionary) -> Dictionary:
	var kind := String(state.get("kind", "orb"))
	# 点火会按淡出进度连续改变透明度，保留自有材质；其余投射物颜色为常量，复用共享材质缓存。
	var dynamic_materials := kind == "ignite"
	var root := Node3D.new()
	root.name = "TofuBarrierVisual" if kind == "tofu" else "ProjectileVisual"
	_dynamic_root.add_child(root)
	var body_material := (
		_make_material(state.get("body_color", Color.WHITE)) if dynamic_materials
		else _shared_material(state.get("body_color", Color.WHITE)))
	var body_mesh: Mesh = _unit_sphere_mesh
	if kind == "tofu":
		body_mesh = _unit_cylinder_mesh
	elif kind == "boomerang":
		body_mesh = _unit_disc_mesh
	elif kind == "box":
		body_mesh = _unit_box_mesh
	elif kind == "crescent":
		body_mesh = _unit_crescent_mesh
	var body := _make_mesh_instance(body_mesh, body_material)
	root.add_child(body)
	var trail_material := (
		_make_material(state.get("trail_color", Color.TRANSPARENT)) if dynamic_materials
		else _shared_material(state.get("trail_color", Color.TRANSPARENT)))
	var trail := _make_mesh_instance(_unit_box_mesh, trail_material)
	root.add_child(trail)
	var inner_material := (
		_make_material(state.get("inner_color", Color.TRANSPARENT)) if dynamic_materials
		else _shared_material(state.get("inner_color", Color.TRANSPARENT)))
	var inner := _make_mesh_instance(_unit_disc_mesh, inner_material)
	root.add_child(inner)
	var outline_color: Color = state.get("outline_color", Color.TRANSPARENT)
	var outline_material := (
		_make_material(outline_color) if dynamic_materials
		else _shared_material(outline_color))
	var outline_mesh: Mesh = _unit_ring_mesh
	if kind == "heal_bomb":
		outline_mesh = _unit_box_mesh
	elif kind == "crescent":
		outline_mesh = _unit_crescent_mesh
	var outline := _make_mesh_instance(outline_mesh, outline_material)
	root.add_child(outline)
	var highlight_color: Color = state.get("highlight_color", Color.TRANSPARENT)
	var highlight_material := (
		_make_material(highlight_color) if dynamic_materials
		else _shared_material(highlight_color))
	var highlight_mesh: Mesh = _unit_disc_mesh
	if kind == "ignite":
		highlight_mesh = _unit_sphere_mesh
	elif kind == "heal_bomb":
		highlight_mesh = _unit_box_mesh
	var highlight := _make_mesh_instance(highlight_mesh, highlight_material)
	root.add_child(highlight)
	var arc_segments: Array[MeshInstance3D] = []
	var arc_dots: Array[MeshInstance3D] = []
	if kind == "boomerang":
		var colors: Array = state.get("colors", [])
		for index in range(4):
			var color := Color.WHITE
			if index < colors.size():
				color = colors[index]
			var material := _shared_material(color)
			var segment := _make_mesh_instance(_unit_box_mesh, material)
			root.add_child(segment)
			arc_segments.append(segment)
			var dot := _make_mesh_instance(_unit_sphere_mesh, material)
			root.add_child(dot)
			arc_dots.append(dot)
	var shadow := _make_mesh_instance(_unit_disc_mesh, _shadow_material)
	shadow.name = "Shadow"
	shadow.position = Vector3(0.0, SHADOW_DECAL_Y, 0.0)
	root.add_child(shadow)
	return {
		"root": root,
		"pool_key": StringName("projectile:" + kind),
		"shared_materials": not dynamic_materials,
		"kind": kind,
		"body": body,
		"body_material": body_material,
		"trail": trail,
		"trail_material": trail_material,
		"inner": inner,
		"inner_material": inner_material,
		"outline": outline,
		"outline_material": outline_material,
		"highlight": highlight,
		"highlight_material": highlight_material,
		"arc_segments": arc_segments,
		"arc_dots": arc_dots,
		"shadow": shadow,
	}


func _update_projectile_visual(projectile: Node2D, entry: Dictionary) -> void:
	var state: Dictionary = projectile.get_perspective_visual_state()
	var root := entry["root"] as Node3D
	root.visible = projectile.visible and bool(state.get("body_visible", true))
	var root_position := plane_to_ground(projectile.global_position)
	# 投掷类 3D 圆球（D-257）：按飞行进度叠加抛物线视觉高度，只改 3D 表现，不写回逻辑位置。
	var arc_height := maxf(float(state.get("arc_height", 0.0)), 0.0) * logic_to_world_scale
	var arc_offset := 0.0
	if arc_height > 0.0 and state.has("flight_progress"):
		var flight_progress := clampf(float(state.get("flight_progress", 0.0)), 0.0, 1.0)
		arc_offset = arc_height * 4.0 * flight_progress * (1.0 - flight_progress)
		root_position.y += arc_offset
	root.position = root_position
	var direction: Vector2 = state.get("direction", Vector2.RIGHT)
	var kind := String(entry["kind"])
	if kind == "boomerang":
		root.rotation.y = -float(state.get("spin", 0.0))
	elif direction.length_squared() > 0.0001:
		root.rotation.y = -direction.angle()
	var body := entry["body"] as MeshInstance3D
	var trail := entry["trail"] as MeshInstance3D
	var inner := entry["inner"] as MeshInstance3D
	var outline := entry["outline"] as MeshInstance3D
	var highlight := entry["highlight"] as MeshInstance3D
	var shared_materials := bool(entry.get("shared_materials", false))
	if shared_materials:
		_assign_shared_material(entry, &"body_material", body, state["body_color"])
	else:
		_set_material_color(entry["body_material"] as StandardMaterial3D, state["body_color"])
	var radius := maxf(float(state.get("radius", 1.0)), 0.0) * logic_to_world_scale
	var shadow := entry.get("shadow") as MeshInstance3D
	if shadow != null:
		# 投掷物地面影子（D-260）：留在逻辑位置的地面投影处，不随抛物线抬升。
		shadow.visible = root.visible and kind == "orb" and state.has("flight_progress") and radius > 0.0
		shadow.position = Vector3(0.0, SHADOW_DECAL_Y - arc_offset, 0.0)
		var shadow_scale := radius * SHADOW_DISC_RADIUS_SCALE
		shadow.scale = Vector3(shadow_scale, 1.0, shadow_scale)
	var body_top := radius * 2.0
	if kind == "boomerang":
		var ring_y := radius * 0.35
		body.visible = radius > 0.0
		body.position.y = ring_y
		body.scale = Vector3(radius * 2.0, 1.0, radius * 2.0)
		inner.visible = radius > 0.0
		inner.position.y = ring_y + 0.004
		inner.scale = Vector3(radius * 0.62, 1.0, radius * 0.62)
		outline.visible = false
		highlight.visible = false
		trail.visible = false
		var arc_segments: Array = entry["arc_segments"]
		var arc_dots: Array = entry["arc_dots"]
		for index in range(arc_segments.size()):
			var start_angle := TAU * float(index) / float(arc_segments.size())
			var arc_span := TAU / float(arc_segments.size()) * 0.78
			var mid_angle := start_angle + arc_span * 0.5
			var segment := arc_segments[index] as MeshInstance3D
			segment.visible = radius > 0.0
			segment.position = Vector3(cos(mid_angle) * radius, ring_y + 0.006, sin(mid_angle) * radius)
			segment.rotation.y = -mid_angle - PI * 0.5
			segment.scale = Vector3(
				radius * arc_span,
				0.025,
				4.2 * logic_to_world_scale)
			var dot_angle := start_angle + PI / float(arc_segments.size())
			var dot := arc_dots[index] as MeshInstance3D
			var dot_diameter := 5.2 * logic_to_world_scale
			dot.visible = radius > 0.0
			dot.position = Vector3(cos(dot_angle) * radius, ring_y + 0.01, sin(dot_angle) * radius)
			dot.scale = Vector3(dot_diameter, dot_diameter, dot_diameter)
	elif kind == "box":
		var length := maxf(float(state.get("length", 1.0)), 0.0) * logic_to_world_scale
		var width := maxf(float(state.get("width", 1.0)), 0.0) * logic_to_world_scale
		var height := maxf(float(state.get("height", 1.0)), 0.0) * logic_to_world_scale
		body.visible = length > 0.0 and width > 0.0 and height > 0.0
		body.position.y = height * 0.5
		body.scale = Vector3(length, height, width)
		body_top = height
		trail.visible = false
		inner.visible = false
		outline.visible = false
		highlight.visible = false
	elif kind == "crescent":
		# 风刃：与技能预览相同的平铺月牙，按逻辑像素尺寸缩放，略高于地面避免与地面重叠。
		var crescent_scale := maxf(logic_to_world_scale, 0.0)
		var thickness := 1.5 * crescent_scale
		body.visible = crescent_scale > 0.0
		body.position.y = thickness * 0.5
		body.scale = Vector3.ONE * crescent_scale
		body_top = thickness
		trail.visible = false
		inner.visible = false
		highlight.visible = false
		outline.visible = crescent_scale > 0.0
		outline.position.y = thickness * 0.5 - 0.002
		outline.scale = Vector3.ONE * crescent_scale * 1.12
	elif kind == "hook" or kind == "spike":
		var length := maxf(float(state.get("length", 1.0)), 0.0) * logic_to_world_scale
		var width := maxf(float(state.get("width", 1.0)), 0.0) * logic_to_world_scale
		body.visible = length > 0.0 and width > 0.0
		body.position.y = width * 0.5
		body.scale = Vector3(length, width, width)
		body_top = width
		trail.visible = false
		inner.visible = false
		outline.visible = false
		highlight.visible = false
	elif kind == "tofu":
		body_top = radius * 0.45
		body.position.y = body_top * 0.5
		body.scale = Vector3(radius * 2.0, body_top, radius * 2.0)
		inner.visible = radius > 0.0
		inner.position.y = body_top + 0.005
		inner.scale = Vector3(radius * 0.58, 1.0, radius * 0.58)
		outline.visible = radius > 0.0
		outline.position.y = body_top + 0.007
		outline.scale = Vector3(radius, 1.0, radius)
		highlight.visible = false
		var show_trail := bool(state.get("show_trail", true))
		var trail_length := float(state.get("trail_length", 0.0)) * logic_to_world_scale
		var trail_width := float(state.get("trail_width", 1.0)) * logic_to_world_scale
		var trail_offset := float(state.get("trail_offset", 0.0)) * logic_to_world_scale
		trail.visible = show_trail and trail_length > 0.0
		trail.position = Vector3(-trail_offset - trail_length * 0.5, body_top * 0.5, 0.0)
		trail.scale = Vector3(trail_length, trail_width, trail_width)
	else:
		body.visible = radius > 0.0
		body.position.y = radius
		body.scale = Vector3(radius * 2.0, radius * 2.0, radius * 2.0)
		inner.visible = false
		outline.visible = false
		var trail_length := float(state.get("trail_length", 0.0)) * logic_to_world_scale
		var trail_width := float(state.get("trail_width", 1.0)) * logic_to_world_scale
		var trail_offset := float(state.get("trail_offset", 0.0)) * logic_to_world_scale
		trail.visible = trail_length > 0.0
		trail.position = Vector3(-trail_offset - trail_length * 0.5, radius, 0.0)
		trail.scale = Vector3(trail_length, trail_width, trail_width)
		if kind == "slime":
			var highlight_x := 0.0
			var highlight_z := radius * 0.32
			var surface := sqrt(maxf(radius * radius - highlight_z * highlight_z, 0.0))
			highlight.visible = radius > 0.0
			highlight.position = Vector3(highlight_x, radius + surface + 0.004, highlight_z)
			var highlight_diameter := radius * 0.56
			highlight.scale = Vector3(highlight_diameter, 1.0, highlight_diameter)
		elif kind == "ignite":
			highlight.visible = radius > 0.0
			highlight.position = Vector3(0.0, radius, 0.0)
			var core_diameter := radius * 1.1
			highlight.scale = Vector3(core_diameter, core_diameter, core_diameter)
		elif kind == "heal_bomb":
			var cross_length := 7.0 * logic_to_world_scale
			var cross_width := 1.6 * logic_to_world_scale
			highlight.visible = radius > 0.0
			highlight.position = Vector3(0.0, radius * 2.0 + 0.006, 0.0)
			highlight.rotation.y = 0.0
			highlight.scale = Vector3(cross_length, 0.02, cross_width)
			outline.visible = radius > 0.0
			outline.position = highlight.position + Vector3(0.0, 0.002, 0.0)
			outline.rotation.y = PI * 0.5
			outline.scale = Vector3(cross_length, 0.02, cross_width)
		else:
			highlight.visible = false
	if shared_materials:
		_assign_shared_material(entry, &"trail_material", trail, state.get("trail_color", Color.TRANSPARENT))
		_assign_shared_material(entry, &"inner_material", inner, state.get("inner_color", Color.TRANSPARENT))
		_assign_shared_material(entry, &"outline_material", outline, state.get("outline_color", Color.TRANSPARENT))
		_assign_shared_material(entry, &"highlight_material", highlight, state.get("highlight_color", Color.TRANSPARENT))
	else:
		_set_material_color(entry["trail_material"] as StandardMaterial3D, state.get("trail_color", Color.TRANSPARENT))
		_set_material_color(entry["inner_material"] as StandardMaterial3D, state.get("inner_color", Color.TRANSPARENT))
		_set_material_color(entry["outline_material"] as StandardMaterial3D, state.get("outline_color", Color.TRANSPARENT))
		_set_material_color(entry["highlight_material"] as StandardMaterial3D, state.get("highlight_color", Color.TRANSPARENT))


func _ground_decal_position(plane_position: Vector2, height: float) -> Vector3:
	return plane_to_ground(plane_position) + Vector3(0.0, height, 0.0)


func _sync_previews() -> void:
	if not is_inside_tree():
		return
	var active_ids: Dictionary = {}
	var previews := get_tree().get_nodes_in_group(SkillSpringJumpPreview.GROUP_NAME)
	for item in previews:
		var preview := item as SkillSpringJumpPreview
		if preview == null:
			continue
		var preview_id: int = preview.get_instance_id()
		active_ids[preview_id] = true
		var entry: Dictionary = _preview_visuals.get(preview_id, {})
		if entry.is_empty():
			entry = _take_pooled_visual(&"preview")
			if entry.is_empty():
				entry = _create_preview_visual()
			_preview_visuals[preview_id] = entry
		_update_preview_visual(preview, entry)
	_prune_visuals(_preview_visuals, active_ids)


func _create_preview_visual() -> Dictionary:
	var root := Node3D.new()
	root.name = "SpringJumpPreviewVisual"
	_dynamic_root.add_child(root)

	var hop_material := _shared_material(
		Color(1.0, 1.0, 1.0, 0.0), GROUND_HINT_OUTLINE_RENDER_PRIORITY)
	var hop_ring := _make_mesh_instance(_unit_ring_mesh, hop_material)
	hop_ring.name = "HopRangeRing"
	root.add_child(hop_ring)

	var trail_material := _shared_material(
		Color(1.0, 1.0, 1.0, 0.0), GROUND_HINT_OUTLINE_RENDER_PRIORITY)
	var trail := _make_mesh_instance(_unit_box_mesh, trail_material)
	trail.name = "Trail"
	root.add_child(trail)

	var fill_material := _shared_material(
		Color(1.0, 1.0, 1.0, 0.0), GROUND_HINT_FILL_RENDER_PRIORITY)
	var landing_fill := _make_mesh_instance(_unit_disc_mesh, fill_material)
	landing_fill.name = "LandingFill"
	root.add_child(landing_fill)

	var outline_material := _shared_material(
		Color(1.0, 1.0, 1.0, 0.0), GROUND_HINT_OUTLINE_RENDER_PRIORITY)
	var landing_outline := _make_mesh_instance(_unit_ring_mesh, outline_material)
	landing_outline.name = "LandingOutline"
	root.add_child(landing_outline)

	var center_material := _shared_material(
		Color(1.0, 1.0, 1.0, 0.0), GROUND_HINT_OUTLINE_RENDER_PRIORITY)
	var landing_center := _make_mesh_instance(_unit_disc_mesh, center_material)
	landing_center.name = "LandingCenter"
	root.add_child(landing_center)

	return {
		"root": root,
		"pool_key": &"preview",
		"hop_ring": hop_ring,
		"hop_material": hop_material,
		"trail": trail,
		"trail_material": trail_material,
		"landing_fill": landing_fill,
		"fill_material": fill_material,
		"landing_outline": landing_outline,
		"outline_material": outline_material,
		"landing_center": landing_center,
		"center_material": center_material,
	}


func _update_preview_visual(preview: SkillSpringJumpPreview, entry: Dictionary) -> void:
	var root := entry["root"] as Node3D
	var owner_unit: Unit = preview.owner_unit
	if owner_unit == null or not is_instance_valid(owner_unit) or preview.hop_range <= 0.0:
		root.visible = false
		return
	root.visible = true
	var color: Color = SkillSpringJumpPreview.PREVIEW_COLOR
	var fill_color := Color(color, SkillSpringJumpPreview.PREVIEW_FILL_ALPHA)
	var outline_color := Color(color.lightened(0.35), SkillSpringJumpPreview.PREVIEW_LINE_ALPHA)
	var target_color := Color(outline_color, PREVIEW_TARGET_ALPHA)

	var hop_range_world: float = maxf(preview.hop_range, 0.0) * logic_to_world_scale
	var hop_ring := entry["hop_ring"] as MeshInstance3D
	hop_ring.position = _ground_decal_position(preview.origin_position, JUMP_RING_Y)
	hop_ring.scale = Vector3(hop_range_world, 1.0, hop_range_world)
	_assign_shared_material(
		entry, &"hop_material", hop_ring, target_color, GROUND_HINT_OUTLINE_RENDER_PRIORITY)

	var origin_ground := plane_to_ground(preview.origin_position)
	var landing_ground := plane_to_ground(preview.landing_position)
	var direction := landing_ground - origin_ground
	var trail_length: float = direction.length()
	var trail := entry["trail"] as MeshInstance3D
	if trail_length > 0.0001:
		trail.visible = true
		trail.position = origin_ground + direction * 0.5 + Vector3(0.0, PREVIEW_OUTLINE_Y, 0.0)
		trail.rotation = Vector3(0.0, atan2(direction.x, direction.z), 0.0)
		trail.scale = Vector3(
			maxf(SPRING_PREVIEW_TRAIL_WIDTH * logic_to_world_scale, 0.0001),
			TRAIL_THICKNESS,
			trail_length)
		_assign_shared_material(
			entry, &"trail_material", trail, outline_color, GROUND_HINT_OUTLINE_RENDER_PRIORITY)
	else:
		trail.visible = false

	var landing_radius: float = maxf(
		maxf(preview.attack_radius, 1.0) * logic_to_world_scale, 0.0001)
	var landing_fill := entry["landing_fill"] as MeshInstance3D
	landing_fill.position = _ground_decal_position(preview.landing_position, PREVIEW_FILL_Y)
	landing_fill.scale = Vector3(landing_radius, 1.0, landing_radius)
	_assign_shared_material(
		entry, &"fill_material", landing_fill, fill_color, GROUND_HINT_FILL_RENDER_PRIORITY)
	var landing_outline := entry["landing_outline"] as MeshInstance3D
	landing_outline.position = _ground_decal_position(preview.landing_position, PREVIEW_OUTLINE_Y)
	landing_outline.scale = Vector3(landing_radius, 1.0, landing_radius)
	_assign_shared_material(
		entry, &"outline_material", landing_outline, outline_color, GROUND_HINT_OUTLINE_RENDER_PRIORITY)
	var center_radius: float = maxf(
		maxf(owner_unit.get_body_radius(), SPRING_PREVIEW_CENTER_MIN_RADIUS) * logic_to_world_scale,
		0.0001)
	var landing_center := entry["landing_center"] as MeshInstance3D
	landing_center.position = _ground_decal_position(preview.landing_position, PREVIEW_OUTLINE_Y)
	landing_center.scale = Vector3(center_radius, 1.0, center_radius)
	_assign_shared_material(
		entry, &"center_material", landing_center, target_color, GROUND_HINT_OUTLINE_RENDER_PRIORITY)


func _sync_telegraphs() -> void:
	if not is_inside_tree():
		return
	var active_ids: Dictionary = {}
	var telegraphs := get_tree().get_nodes_in_group(SkillSpringJumpPreview.GROUP_NAME)
	for item in telegraphs:
		var telegraph := item as SkillSpringJumpDamageTelegraph
		if telegraph == null:
			continue
		var telegraph_id: int = telegraph.get_instance_id()
		active_ids[telegraph_id] = true
		var entry: Dictionary = _telegraph_visuals.get(telegraph_id, {})
		if entry.is_empty():
			entry = _take_pooled_visual(&"telegraph")
			if entry.is_empty():
				entry = _create_telegraph_visual()
			_telegraph_visuals[telegraph_id] = entry
		_update_telegraph_visual(telegraph, entry)
	_prune_visuals(_telegraph_visuals, active_ids)


func _create_telegraph_visual() -> Dictionary:
	var root := Node3D.new()
	root.name = "SpringJumpTelegraphVisual"
	_dynamic_root.add_child(root)

	var fill_material := _shared_material(
		Color(1.0, 1.0, 1.0, 0.0), GROUND_HINT_FILL_RENDER_PRIORITY)
	var fill := _make_mesh_instance(_unit_disc_mesh, fill_material)
	fill.name = "Fill"
	root.add_child(fill)

	var outline_material := _shared_material(
		Color(1.0, 1.0, 1.0, 0.0), GROUND_HINT_OUTLINE_RENDER_PRIORITY)
	var outline := _make_mesh_instance(_unit_ring_mesh, outline_material)
	outline.name = "Outline"
	root.add_child(outline)

	return {
		"root": root,
		"pool_key": &"telegraph",
		"fill": fill,
		"fill_material": fill_material,
		"outline": outline,
		"outline_material": outline_material,
	}


func _update_telegraph_visual(
	telegraph: SkillSpringJumpDamageTelegraph,
	entry: Dictionary
) -> void:
	var root := entry["root"] as Node3D
	var owner_unit: Unit = telegraph.owner_unit
	if owner_unit == null or not is_instance_valid(owner_unit):
		root.visible = false
		return
	root.visible = true
	var team: int = owner_unit.team
	var color: Color = SkillTelegraphVisual.get_team_range_color(team)
	var fill_color := Color(color, SkillTelegraphVisual.get_windup_fill_alpha(team))
	var outline_color := Color(color, SkillTelegraphVisual.get_outline_alpha(team))
	var radius: float = maxf(
		maxf(telegraph.attack_radius, 1.0) * logic_to_world_scale, 0.0001)
	var fill := entry["fill"] as MeshInstance3D
	fill.position = _ground_decal_position(telegraph.global_position, PREVIEW_FILL_Y)
	fill.scale = Vector3(radius, 1.0, radius)
	_assign_shared_material(
		entry, &"fill_material", fill, fill_color, GROUND_HINT_FILL_RENDER_PRIORITY)
	var outline := entry["outline"] as MeshInstance3D
	outline.position = _ground_decal_position(telegraph.global_position, PREVIEW_OUTLINE_Y)
	outline.scale = Vector3(radius, 1.0, radius)
	_assign_shared_material(
		entry, &"outline_material", outline, outline_color, GROUND_HINT_OUTLINE_RENDER_PRIORITY)
