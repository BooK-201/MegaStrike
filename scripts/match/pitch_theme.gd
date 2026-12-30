class_name PitchTheme
extends Resource

## 球场外观主题（共享只读定义数据）：集中保存地面、墙、弹力墙、屏障、球门与背景的贴图和配色。
## 只由 PitchView 读取生成 3D 表现，不参与玩法、碰撞、AI 或任何数值语义（D-180～D-184）。
## 贴图留空时回退到对应纯色/占位外观；换主题只替换外观资源，不改地图数据与逻辑。

@export var id: StringName = &""
@export var display_name: String = ""

@export_group("地面")
@export var ground_texture: Texture2D
@export var ground_color: Color = Color(0.3, 0.3, 0.3, 1.0)
## 地面贴图一次平铺覆盖的格数。
@export var ground_tile_cells: float = 2.0

@export_group("墙")
@export var wall_top_texture: Texture2D
@export var wall_side_texture: Texture2D
@export var wall_color: Color = Color(0, 0, 0, 1)

@export_group("弹力墙")
@export var bounce_top_texture: Texture2D
@export var bounce_side_texture: Texture2D
@export var bounce_color: Color = Color(1.0, 0.45, 0.72, 1.0)

@export_group("屏障")
## 竖直渐变外轮廓贴图：图片顶部全透明、底部最亮，采样最近邻保持像素阶梯。
@export var barrier_outline_texture: Texture2D
@export var barrier_color: Color = Color(0.6, 0.85, 1.0, 1.0)

@export_group("球门")
@export var goal_top_texture: Texture2D
@export var goal_side_texture: Texture2D
@export var goal_color: Color = Color(0.6, 0.6, 0.6, 1.0)

@export_group("背景")
@export var background_texture: Texture2D
@export var background_color: Color = Color(0.047, 0.055, 0.078, 1.0)
## 背景贴图一次平铺覆盖的格数。
@export var background_tile_cells: float = 4.0
@export var apron_texture: Texture2D
@export var apron_tint: Color = Color(0.85, 0.82, 0.8, 1.0)
## 场地外围围边宽度（格）；不大于 0 时不生成围边。
@export var apron_width_cells: float = 1.5
