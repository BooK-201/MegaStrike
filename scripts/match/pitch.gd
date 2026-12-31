class_name Pitch
extends Node2D

## 基础球场场景控制器：比分、球门命中、双方生成、重新开球与比赛结束判定。
## 只负责本场景的编排；完整比赛状态机、AI 与结算仍不在这里。

## 任一方比分达到该值后比赛立即结束。
@export var score_to_win: int = 3

## 进球破门时的慢动作时长，使用真实时间；球与角色的复位动作也在此时长内完成。
@export var goal_slow_motion_duration: float = 1.5

## 进球慢动作开始时的时间倍率，越小越慢。
@export var goal_slow_motion_scale_start: float = 0.3

## 进球慢动作结束时的时间倍率；在慢动作时长内由起始值逐渐变化到该值。
@export var goal_slow_motion_scale_end: float = 0.05

## 慢动作期间镜头推近球门时的缩放值。
@export var goal_camera_zoom: float = 1.6

## 慢动作结束后镜头回到正常取景的时长，单位：秒。
@export var goal_camera_return_duration: float = 0.25

## 球门每次被球击中时的镜头震动幅度，单位：像素。
@export var goal_hit_shake_strength: float = 4.0

## 球门每次被球击中时的镜头震动时长，使用真实时间。
@export var goal_hit_shake_duration: float = 0.25

## 开球倒计时每个数字显示的时长，单位：秒。
@export var countdown_step: float = 1.0

## 每次开球后累计的比赛时间达到该值即进入一次加时赛，单位：秒。
@export var overtime_threshold: float = 60.0

## 加时赛期间攻击踢球的初速倍率；只在攻击者踢出球时应用。
@export var overtime_speed_multiplier: float = 1.25

## 每场开场倒计时期间镜头缩放的起始值；结束值固定为正常取景。
@export var intro_zoom_start: float = 0.8

## 正式流程暂停时镜头拉远到赛前概览取景、继续时回到正常取景的过渡时长，单位：秒。
@export var pause_camera_transition_duration: float = 0.35

## 敌方生成使用的角色模板表；预设队伍的角色 id 由它解析；为空时不生成敌方单位。
@export var enemy_table: CharacterTable

## 敌方单位的占位颜色，用于和队友区分。
@export var enemy_color: Color = Color(1, 0.35, 0.35, 1)

@export_group("透视视图")
## 是否启用透视 Camera3D 执行层；默认关闭，保持现有 Camera2D 路径与表现不变。
@export var use_perspective_view: bool = false
## 逻辑平面单位到 3D 世界单位的换算比例。
@export var logic_to_world_scale: float = 0.05
## 逻辑原点对应的 3D 地面偏移；Y 分量即逻辑地面高度。
@export var logic_plane_offset: Vector3 = Vector3.ZERO
## 独立视觉高度到 3D 垂直轴的换算比例。
@export var vertical_offset_scale: float = 0.05
## 透视相机垂直视野角，单位：度。
@export var field_of_view: float = 45.0
## 透视相机向下俯视的俯角，单位：度。
@export var pitch_angle: float = 60.0
## 透视相机绕 3D 竖轴的偏航角，单位：度；0 时沿 -Z 方向看向逻辑原点。
@export var yaw_angle: float = 0.0
## 透视相机自动取景的最近距离，3D 世界单位；球场完整入镜需要更远时由取景计算放大。
@export var view_distance: float = 22.0
## 透视相机近裁剪面距离，3D 世界单位。
@export var near_clip_distance: float = 0.1
## 透视相机远裁剪面距离，3D 世界单位。
@export var far_clip_distance: float = 200.0

## 当前地图的球场内部可活动矩形（世界坐标，不含墙体）；由地图预设尺寸在运行时计算。
var field_bounds := Rect2(-240, -144, 480, 288)

@export_group("AI")
## 是否启用 AI；关闭后 AI 单位保持静止。
@export var ai_enabled: bool = true
## 作者观察用：开启后玩家单位不读取键鼠输入，并像其他单位一样挂 AI 控制器；默认关闭。
@export var ai_control_player: bool = false
## 主追球者的最短保持时间，单位：秒。
@export var ai_chaser_hold_time: float = 0.8
## 更换主追球者所需的最小评分优势，单位：像素。
@export var ai_chaser_switch_margin: float = 20.0
## 球员之间的避让距离，单位：像素。
@export var ai_separation_distance: float = 36.0
## 门将横向活动范围（距球门中心线的上/下距离），单位：像素。
@export var ai_keeper_lane_limit: float = 72.0
## 门将离开初始站位向场内推进的最大距离，单位：像素。
@export var ai_keeper_advance_limit: float = 48.0
## 门将站位纵深占球到本方球门线距离的比例。
@export var ai_keeper_depth_ratio: float = 0.55
## 球朝本方球门运动时，门将纵深向门线回收的比例。
@export var ai_keeper_threat_depth_scale: float = 0.7
## 门将主动接球时，最多从当前位置移动的距离，单位：像素。
@export var ai_keeper_challenge_range: float = 96.0
## 门将主动接球时允许离开本方球门线的最大纵深，单位：像素。
@export var ai_keeper_challenge_depth: float = 160.0
## 门将出球时对线路与落点安全度的额外权重；越大越谨慎。
@export var ai_keeper_route_safety_weight: float = 1.4
## 副前锋前插时超前球的最小深度，单位：像素；大图由场地比例决定实际深度。
@export var ai_support_advance: float = 80.0
## 副前锋前插深度按场地宽度取的比例。
@export var ai_support_depth_fraction: float = 0.18
## 副前锋横向拉开的比例，按半场高度计算。
@export var ai_support_width_fraction: float = 0.55
## 副前锋回收时从球到本方球门方向取点的比例。
@export var ai_support_cover_fraction: float = 0.35
## 副前锋抢点时站到对方球门前的深度，按场地宽度比例计算。
@export var ai_support_rebound_depth_fraction: float = 0.18
## 副前锋选位的最短保持时间，单位：秒。
@export var ai_support_hold_time: float = 0.35
## 副前锋站位受球位置牵引的最大平移距离，单位：像素。
@export var ai_support_ball_dead_zone: float = 64.0
## 副前锋临时接管普通击球时，允许比主追球者离球更远的容差，单位：像素。
@export var ai_support_takeover_margin: float = 24.0
## 射门判定的最大球到对方球门距离，单位：像素。
@export var ai_shot_range: float = 220.0
## 射门评分中，越靠近对方球门越增加的比例权重。
@export var ai_shot_proximity_bonus: float = 1.4
## AI 用飞弹击球所需的最低球路评分；低于该值不发射。
@export var ai_missile_min_ball_score: float = 1.0
## AI 用飞弹攻击敌方角色时，目标与球的最大距离，单位：像素；0 表示不主动攻击角色。
@export var ai_missile_enemy_ball_range: float = 96.0
## AI 用重拳攻击敌方角色时，目标与球的最大距离，单位：像素；0 表示不使用重拳。
@export var ai_heavy_punch_ball_range: float = 96.0
## AI 使用加速时，到当前移动目标的最小距离，单位：像素。
@export var ai_speed_boost_min_distance: float = 120.0
## AI 使用跳跃时，必须至少缩短到目标的距离，单位：像素。
@export var ai_jump_min_gain: float = 24.0
## AI 只在球距本方球门不超过该距离时考虑施放屏障，单位：像素。
@export var ai_barrier_threat_distance: float = 260.0
## AI 施放屏障时要求球朝本方球门运动的最小速度，单位：像素/秒。
@export var ai_barrier_min_ball_speed: float = 20.0
## 传球判定的最大球到队友距离，单位：像素。
@export var ai_pass_range: float = 260.0
## 判定踢球线路通畅所需的最小对手间距，单位：像素。
@export var ai_kick_lane_clearance: float = 48.0
## 球进入攻击范围后 AI 至少等待多久再出脚，单位：秒。
@export var ai_contact_min_time: float = 0.08
## 球进入攻击范围后 AI 最多等待多久再出脚，单位：秒；不超过该值时 AI 会尽量等更舒适的击球点。
@export var ai_contact_max_time: float = 0.25
## 攻击范围内视为“舒适击球点”的核心半径比例。
@export var ai_contact_core_ratio: float = 0.65
## 出脚所需的最低球路稳定度；球刚变向时会先等稳定度恢复。
@export var ai_contact_stability_threshold: float = 0.85
## 触球质量最差时附加的最大方向误差，单位：弧度。
@export var ai_contact_quality_error_radians: float = 0.6
## 触球质量最差时的击球力量倍率。
@export var ai_contact_quality_power_min: float = 0.55
## 计算球速难度时使用的参考球速，单位：像素/秒。
@export var ai_ball_speed_reference: float = 200.0
## 球路预测的时间范围，单位：秒。
@export var ai_prediction_horizon: float = 1.5
## 球路预测的采样步长，单位：秒。
@export var ai_prediction_step: float = 0.05
## 是否打开比赛调试作弊面板；默认关闭，不属于正式界面设计；运行中按 O 键切换，面板打开时数字键触发作弊。
@export var debug_cheats_enabled: bool = false
## 所有 AI 响应一次球被踢出事件的基础反应延迟，单位：秒。
@export var ai_reaction_time: float = 0.08
## 按单位确定性错开的反应延迟范围，单位：秒；不引入随机数。
@export var ai_reaction_spread: float = 0.08
## 敌方 AI 的决策刷新间隔，单位：秒；0 表示每帧更新。
@export var ai_enemy_reaction_time: float = 0.0
## 敌方 AI 预测球速时的低估比例；0 表示完全准确，越大越低估球速。
@export var ai_enemy_prediction_error: float = 0.0
## 敌方 AI 射击方向的摆动误差幅度，单位：弧度；0 表示无误差。
@export var ai_enemy_aim_error_radians: float = 0.0
## 所有 AI 预判远程投射物目标未来位置时的不确定系数；越大越不信任目标的当前速度。
@export var ai_projectile_uncertainty: float = 0.35
## 所有 AI 发射远程投射物时的基础执行误差标准差，单位：弧度；影响瞄准与决策命中率。
@export var ai_projectile_aim_error_radians: float = 0.025
## 远程投射物技能使用冷却折算的收益成本系数，单位：收益/秒冷却；用于抑制普通机会也立刻消耗冷却。
@export var ai_projectile_cooldown_cost_per_second: float = 0.035
## 敌方单位生成时对移动速度与攻击力的缩放；1 表示按模板原值。
@export var ai_enemy_stat_scale: float = 1.0
## 首轮赛事敌方四项 AI 能力的额外削弱量；只影响反应、预判、决策与执行误差（D-224）。
@export var ai_first_round_ability_penalty: float = 0.08

## AI 能力四轴（反应速度、观察预判、决策能力、执行稳定性）的中性默认值与最终范围。
## 能力只合并进 AI 的反应/预判/决策/执行误差，不读取或修改属性、技能与物理数值。
const AI_ABILITY_NEUTRAL := 0.5
const AI_ABILITY_MIN := 0.12
const AI_ABILITY_MAX := 0.86
## 赛事对手种子强度的两端：种子序号越小越强；修正按这两个端点线性插值。
const AI_ABILITY_STRONG_SEED := 2
const AI_ABILITY_WEAK_SEED := 16
## 弱种子与强种子的四轴修正增量，顺序为反应速度、观察预判、决策能力、执行稳定性。
const AI_SEED_ABILITY_MOD_WEAK := Vector4(-0.30, -0.32, -0.32, -0.32)
const AI_SEED_ABILITY_MOD_STRONG := Vector4(0.24, 0.26, 0.22, 0.24)
## 按重生点槽位（门将、前锋上、前锋下）分配的少量能力倾向，单位为能力值偏移。
const AI_SLOT_ABILITY_BIAS: Array[Vector4] = [
	Vector4(-0.02, 0.05, 0.0, 0.05),
	Vector4(0.04, -0.03, 0.04, -0.02),
	Vector4(-0.02, 0.02, -0.04, 0.03),
]
## 按种子与槽位确定性派生的个体能力差异幅度（四轴各自散列，不使用随机数）。
const AI_ABILITY_INDIVIDUAL_JITTER := 0.09

## 任一方先到 score_to_win 分时发出；由外部流程切换到结算。
signal match_finished
## 正式流程首次开球倒计时结束、比赛真正开始时发出一次。
signal match_started
## 透视相机姿态或投影映射发生变化时发出；供准备交互层刷新投影标记与点击区。
signal camera_view_changed

## 透视自动取景的目标区域：全视口、观察区域或赛前预览区域。
enum PerspectiveFitTarget { FULL_VIEW, OBSERVATION_AREA, PREVIEW_AREA }

## 仅赛前准备使用正上方俯视；暂停概览继续沿用正常比赛俯角。
const PREVIEW_CAMERA_PITCH_ANGLE := 90.0

const PLAYER_SCENE: PackedScene = preload("res://scenes/match/player.tscn")
const UNIT_SCENE: PackedScene = preload("res://scenes/match/unit.tscn")

## 地图预设表；直接打开球场调试时用其中一张作为默认地图。
const MAP_TABLE: MapTable = preload("res://scenes/match/map_table.tres")
const FALLBACK_MAP_ID: StringName = &"wide_court"
## 默认视角数据资源；由调试面板“保存为默认视角”写入，球场启动时读取并应用。
const VIEW_DEFAULTS_PATH := "res://scenes/match/pitch_view_defaults.tres"

## 技能表；角色模板里的技能 id 由它解析成共享技能定义。
const SKILL_TABLE: SkillTable = preload("res://scenes/match/skill_table.tres")
## 临时技能效果（飞弹、屏障等）的分组；开球重置时统一清理。
const SKILL_EFFECT_GROUP: StringName = &"skill_effects"

## 球门中心相对场地内侧边缘的外移距离：半个球门宽度；球门本体直接占据外围墙环的开口格。
const GOAL_OUTSET := MapPreset.CELL_SIZE * 0.5
## 我方门将/前锋槽位相对场地半宽、半高的比例；敌方左右镜像。
const KEEPER_SPAWN_X_FRACTION := 0.8
const FORWARD_SPAWN_X_FRACTION := 4.0 / 15.0
const FORWARD_SPAWN_Y_FRACTION := 2.0 / 3.0
## 准备阶段角色名字相对头顶血条上沿再上移的视觉高度（逻辑视觉单位）。
const SPAWN_NAME_ABOVE_BAR_GAP := 6.0

## 开球倒计时的起始数字，按 3 → 2 → 1 递减。
const COUNTDOWN_START := 3
## 基地训练场使用的基础球场 id。
const TRAINING_GROUND_MAP_ID: StringName = &"standard"
## 球突然变向（反弹/被踢）后，球路稳定度恢复到满值所需的时间。
const BALL_STABILITY_RECOVERY_TIME := 0.2
## AI 技能决策事件在内存中保留的最大条数；供 AI 观察场与调试查看。
const AI_SKILL_EVENT_LIMIT := 32

@onready var left_goal: Goal = $LeftGoal
@onready var right_goal: Goal = $RightGoal
@onready var ball_spawn: BallSpawn = $BallSpawn
@onready var own_goal_spawn: Marker2D = $OwnGoalSpawn
@onready var own_forward_top_spawn: Marker2D = $OwnForwardTopSpawn
@onready var own_forward_bottom_spawn: Marker2D = $OwnForwardBottomSpawn
@onready var enemy_goal_spawn: Marker2D = $EnemyGoalSpawn
@onready var enemy_forward_top_spawn: Marker2D = $EnemyForwardTopSpawn
@onready var enemy_forward_bottom_spawn: Marker2D = $EnemyForwardBottomSpawn
@onready var scoreboard: Label = $UILayer/Scoreboard
@onready var team_list: TeamHud = $UILayer/TeamList
@onready var countdown_label: Label = $UILayer/Countdown
@onready var overtime_timer: Label = $UILayer/OvertimeTimer
@onready var camera: Camera2D = $Camera2D

## 由 BallSpawn 在运行时生成，不是球场场景里的预置节点。
var ball: Ball

## 玩家本人；由 OwnGoalSpawn 在运行时生成。
var player: Player

## 本轮 Run；未由流程层设置时按调试模式只生成玩家本人。
var _run: RunState

## 本场地图预设；由流程层在挂载前传入，未传入时使用调试默认地图。
var _map_preset: MapPreset

## 本场实际使用的地图预设；未传入时由调试默认地图补上，供重生点与地形几何共用。
var _active_map: MapPreset

## 本场可选的球重生点位置（世界坐标）；手动球重生点为空时退化为场地中心。
var _ball_spawn_positions: Array[Vector2] = []

## 本场对手预设队伍；由流程层在挂载前传入，未传入时敌方退回逐个随机抽取。
var _opponent_team: TeamPreset
## 本场对手的赛事种子；由 flow 在挂载前传入，0 表示无赛事来源（使用中性能力）。
var _opponent_seed := 0

## 作者观察用我方队伍；由观察场在挂载前传入，非空时覆盖 Run  roster 生成我方三人。
var _observation_own_team: TeamPreset

## 作者技能试验场：为 true 时只生成施放者与启用的靶子，不启动开球、计分与 AI 行动。
var _skill_lab_enabled := false
## 试验场施放者的角色 id。
var _skill_lab_caster_id: StringName = &""
## 试验场是否生成敌方靶子 / 队友靶子。
var _skill_lab_enemy_enabled := true
var _skill_lab_teammate_enabled := true
## 试验场各单位的重置站位与球的重置站位。
var _skill_lab_homes := {}
var _skill_lab_ball_home := Vector2.ZERO

## 基地训练场：为 true 时只生成玩家本人与球，不计分、不加时、不结束比赛、不写入 Run 经验，
## 进球后自动回到初始位置。
var _training_ground_enabled := false
## 基地训练场无限冷却开关：开启后玩家普通击打与两个技能栏位无冷却。
var _training_ground_infinite_cooldown := false

## 当前地形的只读查询层 / 运行时可见与碰撞节点。
var _terrain_map: TerrainMap
var _map_terrain: MapTerrain

## 球场上由重生点生成的全部单位。
var _units: Array[Unit] = []

## 我方单位（玩家本人 + 队友），按生成顺序显示在左侧成员列表。
var _own_units: Array[Unit] = []

## 准备阶段拖动悬停落点的临时 3D 模型；仅表现，不参与逻辑、统计或 AI（D-213）。
var _preview_drop_ghost: Unit
var _preview_drop_ghost_slot := -1
var _preview_drop_ghost_profile_id: StringName = &""
## 显示幽灵模型时暂时隐藏的目标槽位原有单位；清除后恢复显示。
var _preview_drop_hidden_unit: Unit

## 每个单位对应的重生点；重新开球时用它回到原位。
var _unit_spawns := {}
## 每个单位当前职责（取值与 AiController.Role 一致）及职责对应的基准站位；替身术交换职责时同步更新。
var _unit_roles := {}
var _unit_homes := {}

## 左/右比分分别对应左/右两方；左门被破则右方得分，反之亦然。
var _left_score := 0
var _right_score := 0
var _is_resetting := false
## 本次开球以来累计的比赛时间；进球、开球重置与比赛结束时清零。
var _overtime_elapsed := 0.0
## 当前是否处于加时赛；进入后保持到下一次进球或开球重置。
var _overtime_active := false
## 加时赛 HUD 当前缓存的展示文本；只在变化时刷新。
var _overtime_hud_text_cache := ""
var _is_finished := false
## 球场唯一的镜头/转场补间所有权；预览转场、开场推近、进球推近与回镜共用此引用。
var _camera_tween: Tween
## 局部透视 3D 表现执行层（PitchView）；运行时创建，默认关闭开关时其透视相机保持未激活。
var _perspective_view: PitchView
## 局部投影适配层；由本球场持有，统一逻辑平面与屏幕/3D 表现坐标换算。
var _projection: PitchProjection
## 透视模式下的投影 2D 反馈覆盖层；普通 2D 模式隐藏，不接收输入。
var _feedback_overlay: PitchFeedbackOverlay
var _countdown_tween: Tween
var _shake_tween: Tween
var _is_slow_motion := false
## 进球慢动作当前倍率；正常阶段为 1.0，与观察倍率相乘得到全局时间倍率。
var _slow_motion_time_scale := 1.0
## 作者观察用的整体时间倍率；1.0 为正常速度，默认不影响正式流程。
var _observation_time_scale := 1.0
## 作者观察用的可显示球场区域（视口坐标）；启用后球场画面只占用该区域，不被观察面板遮挡。
var _observation_view_area := Rect2()
var _observation_view_framed := false
## 作者观察用的观察区域缩放倍数；1.0 为默认取景，大于 1 时在观察区域内拉近。
var _observation_view_zoom := 1.0
## 作者观察用的观察区域平移偏移（逻辑平面坐标）；零为默认居中，非零时平移焦点而不旋转镜头。
var _observation_view_pan_offset := Vector2.ZERO
## 正常取景的镜头基准；正式流程为原点与 1 倍，观察场按可用区域重算。
var _base_camera_position := Vector2.ZERO
var _base_camera_zoom := Vector2.ONE
## 正式 flow 预览模式：进入准备时即挂载真实球场，冻结并等待阵容锁定后再开赛。
var _flow_preview_mode := false
var _match_started := false
var _lineup_locked := false
var _is_paused := false
var _match_started_emitted := false
## 进球推近/回镜序列是否正在进行；观察场调整取景时不打断该序列的复位与开球回调。
var _goal_sequence_active := false
## 正式 flow 的赛前预览取景区域（视口坐标）与对应相机基准。
var _preview_view_area := Rect2()
var _preview_camera_position := Vector2.ZERO
var _preview_camera_zoom := Vector2.ONE
## 暂停概览阶段：透视自动取景以赛前预览区域为基线，继续转场时恢复。
var _paused_overview_active := false
## 暂停转场补间进行中预览区域发生变化的延迟标记；补间结束后再按新区重算基线，避免硬重置打断转场。
var _pending_perspective_baseline_sync := false

## 所有 AI 单位的控制器；玩家与门将以外的单位按重生点槽位挂接职责。
var _ai_controllers: Array[AiController] = []
## 最近收集的 AI 技能决策事件；只保留最近若干条，供观察面板显示。
var _ai_skill_events: Array[Dictionary] = []

## 双方队伍级 AI；只管理各自队伍的 AI 控制器，不接管玩家。
var _own_team_ai: TeamAI
var _enemy_team_ai: TeamAI
## 比赛调试作弊面板与其开关状态；仅 debug_cheats_enabled 为 true 时显示并可用。
## 面板放在独立的高层 CanvasLayer 中：不随球场 HUD 显隐，也不被其它界面（准备/暂停/作者工具）遮挡。
var _cheat_layer: CanvasLayer
var _cheat_root: Control
var _cheat_panel: PanelContainer
var _cheat_panel_label: Label
var _cheat_view_status_label: Label
var _cheat_art_status_label: Label
## 调试面板的视角滑块与数值标签：键为 pitch / fov / margin_h / margin_v / zoom。
var _cheat_view_sliders := {}
var _cheat_view_value_labels := {}
## 滑块“重置视角参数”要恢复到的默认视角：启动时读取的已保存默认值，保存成功后同步更新。
var _cheat_view_defaults := {}
var _cheat_view_updating := false
## 鼠标位于调试面板上时是否临时停用了玩家输入；只恢复由调试面板停用的那一次。
var _cheat_panel_input_suppressed := false
var _cheat_invulnerable := false
var _cheat_zero_cooldown := false
var _cheat_stun_enemies := false
## AI 活动累计时间，供瞄准误差做确定性摆动。
var _ai_clock := 0.0
## 作者观察场可选的 AI 性能采样器；为 null 时正式比赛不产生采样开销。
var _ai_perf: AiPerfSampler
## 上一物理帧的球方向；用于识别反弹/被踢导致的突然变向。
var _ball_last_direction := Vector2.ZERO
## 球路不稳定状态的剩余时间；归零时稳定度恢复为 1。
var _ball_unstable_time_left := 0.0
## 球被踢中时递增的事件序号；AI 据此按各自反应延迟响应新球路。
var _ball_event_id := 0
## 最近一次真正踢中球的单位；随球事件写入 WorldView，供 AI 区分踢球者与其他单位。
var _ball_last_kicker: Unit
## 最近一次攻击到球的单位；用于球门命中时结算 +10 经验（D-070）。
var _ball_last_attacker: Unit
## 我方单位到 Run 队员快照的映射；比赛内获得经验时写回对应个体（D-070）。
var _unit_profiles := {}
## 本场开始时每名队员的等级；用于结算界面显示本场升级（D-071）。
var _match_start_levels := {}
## 本场每名队员获得的经验总量；升级会扣除当前等级经验，因此单独记录本场获取量（D-071）。
var _match_experience_gained := {}
## 本场每名上场球员的统计：damage_to_players、ball_hits、goal_damage。
var _match_stats := {}


## 建立局部透视表现执行层与投影适配层；默认关闭时只作为回退占位，不切换现有 Camera2D 路径。
func _setup_perspective_view() -> void:
	_perspective_view = get_node_or_null("PitchView") as PitchView
	if _perspective_view == null:
		_perspective_view = PitchView.new()
		_perspective_view.name = "PitchView"
	_perspective_view.logic_to_world_scale = logic_to_world_scale
	_perspective_view.logic_plane_offset = logic_plane_offset
	_perspective_view.vertical_offset_scale = vertical_offset_scale
	_perspective_view.field_of_view = field_of_view
	_perspective_view.pitch_angle = pitch_angle
	_perspective_view.yaw_angle = yaw_angle
	_perspective_view.view_distance = view_distance
	_perspective_view.near_clip_distance = near_clip_distance
	_perspective_view.far_clip_distance = far_clip_distance
	if not _perspective_view.camera_pose_changed.is_connected(_on_perspective_camera_pose_changed):
		_perspective_view.camera_pose_changed.connect(_on_perspective_camera_pose_changed)
	if _perspective_view.get_parent() != self:
		add_child(_perspective_view)
	_projection = PitchProjection.new()
	_projection.configure(self, _perspective_view)
	_perspective_view.set_projection(_projection)
	_setup_feedback_overlay()
	_apply_perspective_view_mode()


## 反馈层使用独立 CanvasLayer：Pitch 的 2D 层在透视下隐藏，而 HUD 显隐不应连带隐藏地面提示。
func _setup_feedback_overlay() -> void:
	if _feedback_overlay != null and is_instance_valid(_feedback_overlay):
		return
	var ui_layer := get_node_or_null("UILayer") as CanvasLayer
	var feedback_layer := CanvasLayer.new()
	feedback_layer.name = "FeedbackLayer"
	if ui_layer != null:
		feedback_layer.layer = ui_layer.layer
	add_child(feedback_layer)
	_feedback_overlay = PitchFeedbackOverlay.new()
	_feedback_overlay.name = "PitchFeedbackOverlay"
	_feedback_overlay.z_index = -100
	_feedback_overlay.setup(self, _projection)
	feedback_layer.add_child(_feedback_overlay)
	if _perspective_view != null and _projection != null:
		_projection.refresh_render_mapping()
		var render_viewport := _perspective_view.get_render_viewport()
		if render_viewport != null and render_viewport != get_viewport():
			# 低分辨率渲染视口：地面投影提示移入该视口按渲染坐标绘制并像素化，本层仅保留清晰的屏幕空间反馈。
			_feedback_overlay.enable_world_renderer(render_viewport)


## 应用透视开关：关闭时恢复 Camera2D 与 2D 世界视觉（临时回退）；开启时由透视相机接管、隐藏 2D 世界视觉并停用 Camera2D。
func _apply_perspective_view_mode() -> void:
	var perspective_enabled := use_perspective_view
	if _perspective_view != null:
		_perspective_view.refresh_camera()
		_perspective_view.set_active(perspective_enabled)
		var perspective_camera := _perspective_view.get_perspective_camera()
		if perspective_camera != null:
			perspective_camera.current = perspective_enabled
	if camera != null:
		camera.enabled = not perspective_enabled
	visible = not perspective_enabled
	if _projection != null:
		_projection.set_perspective_active(perspective_enabled)
	_sync_perspective_framing_baseline()


## 当前正常比赛阶段的透视取景目标：观察场按可用区域取景，其余为全视口。
func _perspective_base_fit_target() -> int:
	if (
		_observation_view_framed
		and _observation_view_area.size.x > 0.0
		and _observation_view_area.size.y > 0.0
	):
		return PerspectiveFitTarget.OBSERVATION_AREA
	return PerspectiveFitTarget.FULL_VIEW


## 把透视自动取景基线切到指定目标；keep_pose 为 true 时保留当前画面姿态并返回相对新基线的导演偏移。
func _set_perspective_fit_target(target: int, keep_pose: bool = false) -> Dictionary:
	if _perspective_view == null:
		return {"focus_offset": Vector2.ZERO, "zoom_factor": 1.0}
	var area := Rect2()
	match target:
		PerspectiveFitTarget.OBSERVATION_AREA:
			area = _observation_view_area
		PerspectiveFitTarget.PREVIEW_AREA:
			area = _preview_view_area
	var use_area := area.size.x > 0.0 and area.size.y > 0.0
	var top_down_preview := (
		target == PerspectiveFitTarget.PREVIEW_AREA
		and _flow_preview_mode
		and not _match_started
		and not _is_paused
		and not _paused_overview_active)
	var target_pitch_angle := (
		PREVIEW_CAMERA_PITCH_ANGLE if top_down_preview else pitch_angle)
	if keep_pose:
		return _perspective_view.switch_fit_view_area(
			area, use_area, target_pitch_angle)
	if use_area:
		_perspective_view.set_fit_view_area(area, target_pitch_angle)
	else:
		_perspective_view.clear_fit_view_area(target_pitch_angle)
	_perspective_view.reset_director_state()
	return {
		"focus_offset": Vector2.ZERO,
		"zoom_factor": 1.0,
		"pitch_angle": target_pitch_angle,
		"target_pitch_angle": target_pitch_angle,
	}


## 同步透视自动取景基线到当前阶段：暂停概览或赛前预览用预览区域，其余按正常取景目标。
func _sync_perspective_framing_baseline() -> void:
	if _perspective_view == null:
		return
	_pending_perspective_baseline_sync = false
	var target := _perspective_base_fit_target()
	if _paused_overview_active or (
		_flow_preview_mode and not _match_started and not _is_finished
	):
		target = PerspectiveFitTarget.PREVIEW_AREA
	_set_perspective_fit_target(target, false)
	if target == PerspectiveFitTarget.OBSERVATION_AREA and (
		not is_equal_approx(_observation_view_zoom, 1.0)
		or not _observation_view_pan_offset.is_zero_approx()
	):
		_perspective_view.set_director_framing(_observation_view_pan_offset, _observation_view_zoom)


## 切换透视自动取景基线并保留当前画面姿态，供转场补间从返回的偏移平滑过渡到新基线。
func _switch_perspective_fit_target_keep_pose(target: int) -> Dictionary:
	return _set_perspective_fit_target(target, true)


## 为球场镜头补间追加导演状态回到中性的轨道；与 2D 镜头补间同时长、同缓动、同暂停策略。
func _tween_perspective_director_to_neutral(
	tween: Tween,
	from_focus_offset: Vector2,
	from_zoom_factor: float,
	from_pitch_angle: float,
	to_pitch_angle: float,
	duration: float,
	trans: Tween.TransitionType,
	ease_type: Tween.EaseType
) -> void:
	if _perspective_view == null or tween == null:
		return
	var safe_duration := maxf(duration, 0.0)
	if not from_focus_offset.is_equal_approx(Vector2.ZERO):
		tween.tween_method(
			Callable(_perspective_view, "set_director_focus_offset"),
			from_focus_offset,
			Vector2.ZERO,
			safe_duration).set_trans(trans).set_ease(ease_type)
	if not is_equal_approx(from_zoom_factor, 1.0):
		tween.tween_method(
			Callable(_perspective_view, "set_director_zoom_factor"),
			from_zoom_factor,
			1.0,
			safe_duration).set_trans(trans).set_ease(ease_type)
	if not is_equal_approx(from_pitch_angle, to_pitch_angle):
		tween.tween_method(
			Callable(_perspective_view, "set_director_pitch_angle"),
			from_pitch_angle,
			to_pitch_angle,
			safe_duration).set_trans(trans).set_ease(ease_type)


func _on_perspective_camera_pose_changed() -> void:
	camera_view_changed.emit()


## 视口尺寸变化：按当前阶段刷新 2D 与透视取景基准，并通知准备交互层重投影。
func _on_viewport_size_changed() -> void:
	if _is_finished:
		return
	if _flow_preview_mode and not _match_started and not _is_paused:
		_refresh_preview_camera_framing()
		_apply_preview_camera()
		_sync_perspective_framing_baseline()
	elif _observation_view_framed and not _is_slow_motion and not _goal_sequence_active and not _is_paused:
		_refresh_observation_camera_framing()
	elif _perspective_view != null:
		_perspective_view.refresh_view_mapping()
	camera_view_changed.emit()


## UI 缩放或内容映射变化后刷新投影与取景；由 flow 在 content scale 应用或恢复后调用，不打断进行中的镜头补间。
func notify_view_mapping_changed() -> void:
	if _perspective_view != null:
		_perspective_view.refresh_view_mapping()
	if not _is_finished:
		if _flow_preview_mode and not _match_started and not _is_paused:
			_refresh_preview_camera_framing()
			_apply_preview_camera()
			_sync_perspective_framing_baseline()
		elif _observation_view_framed and not _is_slow_motion and not _goal_sequence_active and not _is_paused:
			_refresh_observation_camera_framing()
	camera_view_changed.emit()


func _ready() -> void:
	# AI 决策先于单位物理执行，保证本帧意图在本帧移动中生效。
	process_physics_priority = -10
	_setup_perspective_view()
	_apply_saved_view_defaults()
	_capture_cheat_view_defaults()
	var viewport := get_viewport()
	if viewport != null and not viewport.size_changed.is_connected(_on_viewport_size_changed):
		viewport.size_changed.connect(_on_viewport_size_changed)
	_setup_map_terrain()
	ball = ball_spawn.spawn_ball()
	ball.attacked.connect(_on_ball_attacked)
	_spawn_units()
	if not _flow_preview_mode:
		_capture_match_experience_start()
	_setup_ai_teams()
	_setup_cheat_panel()
	if not _skill_lab_enabled:
		left_goal.hit.connect(_on_goal_hit_scoring.bind(left_goal))
		right_goal.hit.connect(_on_goal_hit_scoring.bind(right_goal))
		left_goal.hit.connect(_on_goal_hit, CONNECT_DEFERRED)
		right_goal.hit.connect(_on_goal_hit, CONNECT_DEFERRED)
		left_goal.depleted.connect(_on_goal_depleted.bind(left_goal), CONNECT_DEFERRED)
		right_goal.depleted.connect(_on_goal_depleted.bind(right_goal), CONNECT_DEFERRED)
	else:
		# 试验场不计分也不让球门被击破：命中后立即恢复，球照常反弹，不进入进球演出。
		left_goal.hit.connect(_on_skill_lab_goal_hit.bind(left_goal))
		right_goal.hit.connect(_on_skill_lab_goal_hit.bind(right_goal))
	_update_scoreboard()
	team_list.show_members(_own_units)
	_update_overtime_timer_hud()
	if _flow_preview_mode:
		_prepare_preview_state()
	elif _skill_lab_enabled:
		# 技能试验场不跑开球倒计时、计分与镜头入场；单位与球直接可操作。
		_skill_lab_ball_home = ball.global_position
		_is_resetting = false
		overtime_timer.visible = false
	elif _training_ground_enabled:
		_prepare_training_ground_state()
	else:
		_start_initial_kickoff()


## 基地训练场：进入后直接可操作，不播开场倒计时，隐藏计分与加时显示；
## 保留与正式比赛相同的我方成员列表（玩家头像、血条与技能）。
func _prepare_training_ground_state() -> void:
	_is_resetting = false
	_match_started = true
	_match_started_emitted = true
	scoreboard.visible = false
	overtime_timer.visible = false
	if _training_ground_infinite_cooldown and player != null and is_instance_valid(player):
		player.debug_zero_cooldown = true
	_hide_countdown()


## 离开场景树时恢复全局时间倍率，避免慢动作或观察倍率泄漏到下一场。
func _exit_tree() -> void:
	if _feedback_overlay != null and is_instance_valid(_feedback_overlay):
		_feedback_overlay.queue_free()
	_feedback_overlay = null
	var viewport := get_viewport()
	if viewport != null and viewport.size_changed.is_connected(_on_viewport_size_changed):
		viewport.size_changed.disconnect(_on_viewport_size_changed)
	_slow_motion_time_scale = 1.0
	_observation_time_scale = 1.0
	_is_slow_motion = false
	Engine.time_scale = 1.0


## 每物理帧驱动 AI：仅在正常比赛阶段构建世界视图、更新双方队伍并施加意图；
## 倒计时、进球演出、结算与 AI 关闭时清空 AI 意图。
func _physics_process(delta: float) -> void:
	if _flow_preview_mode and not _match_started:
		return
	if _cheat_stun_enemies:
		_apply_cheat_enemy_stun()
	_advance_overtime(delta)
	if _ai_controllers.is_empty():
		return

	_update_ball_path_stability(delta)

	if not _can_ai_act():
		_set_ai_idle()
		return

	_ai_clock += delta
	var perf: AiPerfSampler = _ai_perf if _ai_perf != null and _ai_perf.enabled else null
	if perf != null:
		perf.begin_tick(_ai_clock, _units.size(), ball.velocity.length())
	var started_us := Time.get_ticks_usec() if perf != null else 0
	var view := _build_world_view(perf)
	if perf != null:
		perf.record("world_build", Time.get_ticks_usec() - started_us)
	if _own_team_ai != null:
		_own_team_ai.update(view, delta)
	if _enemy_team_ai != null:
		_enemy_team_ai.update(view, delta)
	started_us = Time.get_ticks_usec() if perf != null else 0
	_apply_ai_intents()
	if perf != null:
		perf.record("intents", Time.get_ticks_usec() - started_us)
	started_us = Time.get_ticks_usec() if perf != null else 0
	_collect_ai_skill_events()
	if perf != null:
		perf.record("events", Time.get_ticks_usec() - started_us)
		if _terrain_map != null:
			_terrain_map.flush_perf()
		perf.finish_tick()


## AI 只在正常对局阶段产生意图；冻结/回位/倒计时/慢动作/暂停/结束时暂停。
func _can_ai_act() -> bool:
	return ai_enabled and not _is_resetting and not _is_finished and not _is_slow_motion and not _is_paused


## 清空 AI 意图并让 AI 单位停下；玩家不受影响。
func _set_ai_idle() -> void:
	for controller in _ai_controllers:
		controller.intent.reset()
		controller.unit.move_in_direction(Vector2.ZERO)


## 按双方 AI 控制器的队伍创建队伍协调层。
func _setup_ai_teams() -> void:
	var own_controllers: Array[AiController] = []
	var enemy_controllers: Array[AiController] = []
	for controller in _ai_controllers:
		if controller.team == AiController.Team.OWN:
			own_controllers.append(controller)
		else:
			enemy_controllers.append(controller)

	_own_team_ai = TeamAI.new(own_controllers)
	_enemy_team_ai = TeamAI.new(enemy_controllers)
	_own_team_ai.chaser_hold_time = ai_chaser_hold_time
	_enemy_team_ai.chaser_hold_time = ai_chaser_hold_time
	_own_team_ai.chaser_switch_margin = ai_chaser_switch_margin
	_enemy_team_ai.chaser_switch_margin = ai_chaser_switch_margin
	_own_team_ai.reaction_time = 0.0
	_enemy_team_ai.reaction_time = maxf(ai_enemy_reaction_time, 0.0)

	for controller in _ai_controllers:
		controller.separation_distance = ai_separation_distance
		controller.keeper_lane_limit = ai_keeper_lane_limit
		controller.keeper_advance_limit = ai_keeper_advance_limit
		controller.keeper_depth_ratio = clampf(ai_keeper_depth_ratio, 0.0, 1.0)
		controller.keeper_threat_depth_scale = clampf(ai_keeper_threat_depth_scale, 0.0, 1.0)
		controller.keeper_challenge_range = maxf(ai_keeper_challenge_range, 0.0)
		controller.keeper_challenge_depth = maxf(ai_keeper_challenge_depth, 0.0)
		controller.keeper_route_safety_weight = maxf(ai_keeper_route_safety_weight, 0.0)
		controller.support_advance = ai_support_advance
		controller.support_depth_fraction = clampf(ai_support_depth_fraction, 0.0, 1.0)
		controller.support_width_fraction = clampf(ai_support_width_fraction, 0.0, 1.0)
		controller.support_cover_fraction = clampf(ai_support_cover_fraction, 0.0, 1.0)
		controller.support_rebound_depth_fraction = clampf(ai_support_rebound_depth_fraction, 0.0, 1.0)
		controller.support_hold_time = maxf(ai_support_hold_time, 0.0)
		controller.support_ball_dead_zone = maxf(ai_support_ball_dead_zone, 0.0)
		controller.support_takeover_margin = maxf(ai_support_takeover_margin, 0.0)
		controller.shot_range = maxf(ai_shot_range, 0.0)
		controller.shot_proximity_bonus = maxf(ai_shot_proximity_bonus, 0.0)
		controller.missile_min_ball_score = maxf(ai_missile_min_ball_score, 0.0)
		controller.missile_enemy_ball_range = maxf(ai_missile_enemy_ball_range, 0.0)
		controller.heavy_punch_ball_range = maxf(ai_heavy_punch_ball_range, 0.0)
		controller.speed_boost_min_distance = maxf(ai_speed_boost_min_distance, 0.0)
		controller.jump_min_gain = maxf(ai_jump_min_gain, 0.0)
		controller.barrier_threat_distance = maxf(ai_barrier_threat_distance, 0.0)
		controller.barrier_min_ball_speed = maxf(ai_barrier_min_ball_speed, 0.0)
		controller.pass_range = maxf(ai_pass_range, 0.0)
		controller.kick_lane_clearance = maxf(ai_kick_lane_clearance, 0.001)
		controller.contact_min_time = maxf(ai_contact_min_time, 0.0)
		controller.contact_max_time = maxf(ai_contact_max_time, controller.contact_min_time)
		controller.contact_core_ratio = clampf(ai_contact_core_ratio, 0.0, 1.0)
		controller.contact_stability_threshold = clampf(ai_contact_stability_threshold, 0.0, 1.0)
		controller.contact_quality_error_radians = maxf(ai_contact_quality_error_radians, 0.0)
		controller.contact_quality_power_min = clampf(ai_contact_quality_power_min, 0.0, 1.0)
		controller.ball_speed_reference = maxf(ai_ball_speed_reference, 0.001)
		controller.reaction_time = maxf(ai_reaction_time, 0.0)
		controller.reaction_spread = maxf(ai_reaction_spread, 0.0)
		controller.projectile_uncertainty = maxf(ai_projectile_uncertainty, 0.0)
		controller.projectile_aim_error_radians = maxf(ai_projectile_aim_error_radians, 0.0)
		controller.projectile_cooldown_cost_per_second = maxf(ai_projectile_cooldown_cost_per_second, 0.0)
		var is_enemy := controller.team == AiController.Team.ENEMY
		# 原有敌方难度参数只作为基础误差；能力修正由 refresh_ability_effects 统一合并一次。
		controller.configure_error_bases(
			clampf(ai_enemy_prediction_error, 0.0, 1.0) if is_enemy else 0.0,
			maxf(ai_enemy_aim_error_radians, 0.0) if is_enemy else 0.0)
		var ability_profile := _resolve_ai_abilities(controller, is_enemy)
		controller.configure_abilities(
			float(ability_profile["reaction_speed"]),
			float(ability_profile["observation"]),
			float(ability_profile["decision"]),
			float(ability_profile["execution_stability"]),
			int(ability_profile["opponent_seed"]),
			ability_profile["seed_modifier"],
			ability_profile["individual_offset"])


## 解析某个 AI 控制器的最终四轴能力：中性基底 + 赛事种子修正 + 按种子/槽位确定性派生的个体差异。
## 只有敌方读取对手种子；我方队友与无赛事来源的敌方保持中性默认。控制器本身不接触 Run 或赛事状态。
func _resolve_ai_abilities(controller: AiController, is_enemy: bool) -> Dictionary:
	if not is_enemy or _opponent_seed <= 0:
		return {
			"reaction_speed": AI_ABILITY_NEUTRAL,
			"observation": AI_ABILITY_NEUTRAL,
			"decision": AI_ABILITY_NEUTRAL,
			"execution_stability": AI_ABILITY_NEUTRAL,
			"opponent_seed": 0,
			"seed_modifier": Vector4.ZERO,
			"individual_offset": Vector4.ZERO,
		}

	var slot_index := 0
	if controller.unit != null:
		var spawn := _unit_spawns.get(controller.unit) as Marker2D
		if spawn != null:
			slot_index = maxi(_spawn_slot_index(spawn, false), 0)
		elif controller.role != AiController.Role.GOALKEEPER:
			slot_index = 1
	var strength := clampf(
		float(AI_ABILITY_WEAK_SEED - _opponent_seed) / float(AI_ABILITY_WEAK_SEED - AI_ABILITY_STRONG_SEED),
		0.0, 1.0)
	var seed_modifier := Vector4(
		lerpf(AI_SEED_ABILITY_MOD_WEAK.x, AI_SEED_ABILITY_MOD_STRONG.x, strength),
		lerpf(AI_SEED_ABILITY_MOD_WEAK.y, AI_SEED_ABILITY_MOD_STRONG.y, strength),
		lerpf(AI_SEED_ABILITY_MOD_WEAK.z, AI_SEED_ABILITY_MOD_STRONG.z, strength),
		lerpf(AI_SEED_ABILITY_MOD_WEAK.w, AI_SEED_ABILITY_MOD_STRONG.w, strength))
	var slot_bias := Vector4.ZERO
	if slot_index >= 0 and slot_index < AI_SLOT_ABILITY_BIAS.size():
		slot_bias = AI_SLOT_ABILITY_BIAS[slot_index]
	var individual_offset := slot_bias + Vector4(
		_ability_deterministic_offset(_opponent_seed, slot_index, 0),
		_ability_deterministic_offset(_opponent_seed, slot_index, 1),
		_ability_deterministic_offset(_opponent_seed, slot_index, 2),
		_ability_deterministic_offset(_opponent_seed, slot_index, 3)) * AI_ABILITY_INDIVIDUAL_JITTER
	var round_modifier := Vector4.ZERO
	if _run != null and _run.tournament != null and _run.tournament.current_round == 0:
		var first_round_penalty := -maxf(ai_first_round_ability_penalty, 0.0)
		round_modifier = Vector4(
			first_round_penalty, first_round_penalty, first_round_penalty, first_round_penalty)
	var resolved := Vector4(
		clampf(AI_ABILITY_NEUTRAL + seed_modifier.x + individual_offset.x + round_modifier.x, AI_ABILITY_MIN, AI_ABILITY_MAX),
		clampf(AI_ABILITY_NEUTRAL + seed_modifier.y + individual_offset.y + round_modifier.y, AI_ABILITY_MIN, AI_ABILITY_MAX),
		clampf(AI_ABILITY_NEUTRAL + seed_modifier.z + individual_offset.z + round_modifier.z, AI_ABILITY_MIN, AI_ABILITY_MAX),
		clampf(AI_ABILITY_NEUTRAL + seed_modifier.w + individual_offset.w + round_modifier.w, AI_ABILITY_MIN, AI_ABILITY_MAX))
	return {
		"reaction_speed": resolved.x,
		"observation": resolved.y,
		"decision": resolved.z,
		"execution_stability": resolved.w,
		"opponent_seed": _opponent_seed,
		"seed_modifier": seed_modifier,
		"individual_offset": individual_offset,
	}


## 按对手种子、槽位与能力轴确定性派生 -1..1 的个体差异；只使用字符串散列，不消费全局随机数。
func _ability_deterministic_offset(seed_number: int, slot_index: int, axis: int) -> float:
	var salt := "megastrike_ai_ability|%d|%d|%d" % [seed_number, slot_index, axis]
	var value := (hash(salt) & 0x7fffffff) % 1000003
	return ((float(value) + 0.5) / 1000003.0) * 2.0 - 1.0


## 供召唤物（如狗狗）读取召唤者的反应延迟：AI 单位取该单位控制器当前个人反应延迟，非 AI 单位取基础反应时间。
func get_unit_reaction_time(unit: Unit) -> float:
	if unit != null and is_instance_valid(unit):
		for controller in _ai_controllers:
			if controller.unit == unit:
				return maxf(controller.get_personal_reaction_delay(), 0.0)
	return maxf(ai_reaction_time, 0.0)


## 查询单位当前职责（取值与 AiController.Role 一致）；未知单位回退为前锋。
func get_unit_role(unit: Unit) -> int:
	if unit == null or not is_instance_valid(unit):
		return AiController.Role.FORWARD
	return int(_unit_roles.get(unit, AiController.Role.FORWARD))


## 单位当前职责对应的基准站位；未知单位返回其当前位置。
func get_unit_home(unit: Unit) -> Vector2:
	if unit == null or not is_instance_valid(unit):
		return Vector2.ZERO
	return _unit_homes.get(unit, unit.global_position)


## 设置单位职责并同步其 AI 控制器的职责与基准站位。
func set_unit_role(unit: Unit, role: int) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	_unit_roles[unit] = role
	var home: Vector2 = get_unit_home(unit)
	for controller in _ai_controllers:
		if controller.unit == unit:
			controller.role = role
			controller.home_position = home


## 设置单位职责对应的基准站位并同步其 AI 控制器。
func set_unit_home(unit: Unit, home: Vector2) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	_unit_homes[unit] = home
	for controller in _ai_controllers:
		if controller.unit == unit:
			controller.home_position = home


## 交换两名单位的职责与基准站位，并同步双方的 AI 控制器；由替身术调用。
func swap_unit_roles(first: Unit, second: Unit) -> void:
	if first == null or second == null or not is_instance_valid(first) or not is_instance_valid(second):
		return
	var first_role := get_unit_role(first)
	var second_role := get_unit_role(second)
	var first_home: Vector2 = get_unit_home(first)
	var second_home: Vector2 = get_unit_home(second)
	_unit_roles[first] = second_role
	_unit_roles[second] = first_role
	_unit_homes[first] = second_home
	_unit_homes[second] = first_home
	for controller in _ai_controllers:
		if controller.unit == first:
			controller.role = second_role
			controller.home_position = second_home
		elif controller.unit == second:
			controller.role = first_role
			controller.home_position = first_home


## 构建本帧只读世界快照；AI 不直接读取节点内部状态。
func _build_world_view(perf: AiPerfSampler = null) -> WorldView:
	var view := WorldView.new()
	view.perf = perf
	view.ball_position = ball.global_position
	view.ball_velocity = ball.velocity
	view.ball_deceleration = ball.deceleration
	view.ball_high_speed_threshold = ball.high_speed_threshold
	view.ball_high_speed_deceleration_rate = ball.high_speed_deceleration_rate
	view.ball_high_speed_deceleration_scale = ball.high_speed_deceleration_scale
	view.ball_radius = ball.get_radius()
	view.ball_attack_protected = ball.is_attack_protected()
	view.ball_shock_stacks = ball.get_shock_stack_count()
	view.ball_bounce_wall_speed_bonus = ball.bounce_wall_speed_bonus
	view.ball_path_stability = 1.0 - clampf(_ball_unstable_time_left / BALL_STABILITY_RECOVERY_TIME, 0.0, 1.0)
	view.ball_event_id = _ball_event_id
	view.ball_last_kicker = _ball_last_kicker
	view.field_bounds = field_bounds
	view.left_goal_position = left_goal.global_position
	view.right_goal_position = right_goal.global_position
	view.goal_center_y = right_goal.global_position.y
	view.goal_half_height = left_goal.get_half_length()
	view.prediction_horizon = maxf(ai_prediction_horizon, 0.0)
	view.prediction_step = maxf(ai_prediction_step, 0.001)
	view.elapsed_time = _ai_clock
	view.terrain = _terrain_map
	if _terrain_map != null:
		_terrain_map.perf = view.perf
	var world_2d := get_world_2d()
	view.wall_space = world_2d.direct_space_state if world_2d != null else null

	for unit in _units:
		var snapshot := WorldView.UnitSnapshot.new()
		snapshot.unit = unit
		snapshot.team = AiController.Team.OWN if _own_units.has(unit) else AiController.Team.ENEMY
		var spawn: Marker2D = _unit_spawns[unit]
		snapshot.role = get_unit_role(unit)
		snapshot.position = unit.global_position
		snapshot.velocity = unit.velocity
		snapshot.move_speed = unit.move_speed
		snapshot.body_radius = unit.get_body_radius()
		snapshot.attack_radius = unit.get_attack_radius()
		snapshot.strike_ready = unit.get_strike_cooldown_left() <= 0.0
		snapshot.strike_cooldown_left = maxf(unit.get_strike_cooldown_left(), 0.0)
		# 与 Unit.try_strike 的实际执行条件对齐：冷却之外还受击打类行动锁限制（跳跃空中不锁）。
		snapshot.strike_locked = unit.is_strike_locked()
		snapshot.can_strike_normal = snapshot.strike_ready and not snapshot.strike_locked
		snapshot.ball_in_range = unit.has_ball_in_attack_range()
		snapshot.health = unit.get_health()
		snapshot.max_health = unit.max_health
		snapshot.stunned = unit.is_stunned()
		snapshot.imbalanced = unit.is_imbalanced()
		snapshot.chilled = unit.is_chilled()
		snapshot.frozen = unit.is_frozen_state()
		snapshot.burning = unit.is_burning()
		snapshot.chill_time_left = unit.get_chill_time_left()
		snapshot.burn_time_left = unit.get_burn_time_left()
		snapshot.action_locked = unit.is_action_locked()
		snapshot.skill_use_blocked = unit.is_skill_use_locked()
		snapshot.invulnerable = unit.is_invulnerable()
		snapshot.devour_busy = unit.is_devour_busy()
		snapshot.rocket_charge_active = unit.is_rocket_charge_active()
		snapshot.rocket_charging = unit.is_rocket_charging()
		snapshot.rocket_charge_direction = unit.get_rocket_charge_direction()
		snapshot.rocket_charge_carrying = unit.is_rocket_charge_carrying()
		snapshot.rocket_charge_capture_start = unit.get_rocket_charge_capture_start_position()
		snapshot.rocket_charge_capture_distance = unit.get_rocket_charge_capture_remaining_distance()
		var rocket_capture_rect := unit.get_rocket_charge_capture_rect()
		snapshot.rocket_charge_capture_half_width = rocket_capture_rect.size.y * 0.5
		snapshot.rocket_charge_capture_length = rocket_capture_rect.size.x
		snapshot.active_turret_count = unit.get_active_turret_count()
		snapshot.active_dog_count = SummonDogSkill.get_active_dog_count(unit)
		for slot in range(unit.get_skill_slot_count()):
			var skill := unit.get_skill(slot)
			snapshot.skill_ids.append(skill.id if skill != null else &"")
			snapshot.skill_names.append(skill.name if skill != null else "")
			snapshot.skill_cooldown_left.append(unit.get_skill_cooldown_left(slot))
			snapshot.skill_active.append(unit.is_skill_active(slot))
			snapshot.skill_charging.append(unit.is_skill_charging(slot))
			snapshot.skill_charge_elapsed.append(unit.get_skill_charge_elapsed(slot))
			snapshot.skill_charge_direction.append(unit.get_skill_charge_direction(slot))
			snapshot.skills.append(skill)
			snapshot.skill_heat.append(unit.get_skill_heat(slot))
			snapshot.skill_max_heat.append(unit.get_skill_max_heat(slot))
		view.units.append(snapshot)

	for node in get_tree().get_nodes_in_group(SkillTurret.GROUP_NAME):
		var turret := node as SkillTurret
		if turret == null or not turret.is_alive():
			continue
		var turret_snapshot := WorldView.TurretSnapshot.new()
		turret_snapshot.team = AiController.Team.OWN if turret.team == Unit.TEAM_OWN else AiController.Team.ENEMY
		turret_snapshot.position = turret.global_position
		turret_snapshot.body_radius = turret.get_body_radius()
		view.turrets.append(turret_snapshot)

	for node in get_tree().get_nodes_in_group(Skill.REFLECTABLE_PROJECTILE_GROUP):
		var projectile := node as Node2D
		if projectile == null or not is_instance_valid(projectile) or projectile.is_queued_for_deletion():
			continue
		var projectile_team := -1
		var projectile_owner: Variant = projectile.get("owner_unit")
		if projectile_owner is Unit and is_instance_valid(projectile_owner):
			projectile_team = (
				AiController.Team.OWN if _own_units.has(projectile_owner) else AiController.Team.ENEMY)
		else:
			var team_value: Variant = projectile.get("team")
			if team_value is int:
				projectile_team = (
					AiController.Team.OWN if int(team_value) == Unit.TEAM_OWN else AiController.Team.ENEMY)
		if projectile_team < 0:
			continue
		var projectile_snapshot := WorldView.ProjectileSnapshot.new()
		projectile_snapshot.team = projectile_team
		projectile_snapshot.position = projectile.global_position
		var direction_value: Variant = projectile.get("direction")
		if direction_value is Vector2 and not (direction_value as Vector2).is_zero_approx():
			projectile_snapshot.direction = (direction_value as Vector2).normalized()
		else:
			projectile_snapshot.direction = Vector2.RIGHT
		var speed_value: Variant = projectile.get("speed")
		projectile_snapshot.speed = float(speed_value) if (speed_value is float or speed_value is int) else 0.0
		var radius_value: Variant = null
		if projectile.has_method("get_reflect_radius"):
			radius_value = projectile.call("get_reflect_radius")
		projectile_snapshot.radius = float(radius_value) if (radius_value is float or radius_value is int) else 8.0
		view.projectiles.append(projectile_snapshot)

	return view


## 把本帧 AI 意图施加到对应单位：移动、可选击打与可选技能。
func _apply_ai_intents() -> void:
	for controller in _ai_controllers:
		# 取消按住蓄力必须先于击打结算：球进入攻击范围时当帧即可切回普通击打。
		if controller.intent.cancel_skill_charge:
			controller.unit.cancel_held_skill_charge()
			controller.intent.cancel_skill_charge = false
		if controller.intent.stop_charge:
			controller.unit.request_stop_rocket_charge()
			controller.intent.stop_charge = false
		controller.unit.move_in_direction(controller.intent.move_direction)
		if controller.intent.strike:
			controller.unit.try_strike(controller.intent.strike_direction, controller.intent.power_scale)
			# 反应间隔内重复使用同一意图时，不重复尝试击打。
			controller.intent.strike = false
		if not controller.intent.charge_aim_direction.is_zero_approx():
			controller.unit.set_skill_charge_aim(controller.intent.charge_aim_direction)
		if controller.intent.skill_slot >= 0:
			if controller.intent.skill_release:
				controller.unit.release_skill_hold(
					controller.intent.skill_slot, controller.intent.skill_direction)
			else:
				controller.unit.try_use_skill(
					controller.intent.skill_slot, controller.intent.skill_direction)
			# 与击打相同：无论是否成功释放，本帧意图只尝试一次。
			controller.intent.skill_slot = -1
			controller.intent.skill_direction = Vector2.ZERO
			controller.intent.skill_release = false
		controller.intent.charge_aim_direction = Vector2.ZERO


## 冻结或重新开球时清空 AI 控制器与队伍选择状态。
func _reset_ai_state() -> void:
	for controller in _ai_controllers:
		controller.reset()
	_ball_last_direction = Vector2.ZERO
	_ball_unstable_time_left = 0.0
	_ball_event_id = 0
	_ball_last_kicker = null
	_ball_last_attacker = null
	if ball != null and is_instance_valid(ball):
		ball.clear_statuses()
		ball.clear_last_attacker()
	if _own_team_ai != null:
		_own_team_ai.reset_selection()
	if _enemy_team_ai != null:
		_enemy_team_ai.reset_selection()


## 跟踪球路是否突然变向；刚反弹或被踢后稳定度下降，随后逐渐恢复。
func _update_ball_path_stability(delta: float) -> void:
	if ball == null:
		return

	_ball_unstable_time_left = maxf(_ball_unstable_time_left - maxf(delta, 0.0), 0.0)

	var speed := ball.velocity.length()
	if speed <= 0.001:
		_ball_last_direction = Vector2.ZERO
		return

	var direction := ball.velocity / speed
	if not _ball_last_direction.is_zero_approx() and direction.dot(_ball_last_direction) < 0.999:
		_ball_unstable_time_left = BALL_STABILITY_RECOVERY_TIME
	_ball_last_direction = direction


## 运行中按 O 打开/关闭比赛调试作弊面板；面板打开时按数字键触发对应作弊项，Alt+滚轮切换玩家第一技能栏。
## 使用原始输入事件，不新增输入映射，不改变正式 HUD 布局。
func _unhandled_input(event: InputEvent) -> void:
	if _skill_lab_enabled:
		return
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if not key_event.pressed or key_event.echo:
			return
		if _is_key(key_event, KEY_O):
			debug_cheats_enabled = not debug_cheats_enabled
			_setup_cheat_panel()
			get_viewport().set_input_as_handled()
			return
		if debug_cheats_enabled:
			if _is_key(key_event, KEY_P):
				cycle_pixel_output_debug()
				get_viewport().set_input_as_handled()
				return
			var cheat_index := _cheat_index_for_key(key_event)
			if cheat_index >= 0:
				_run_cheat(cheat_index)
				get_viewport().set_input_as_handled()
				return

	if event is InputEventMouseButton:
		_handle_debug_skill_wheel(event as InputEventMouseButton)


## 按键是否匹配指定键码；同时检查逻辑键码与物理键码，兼容不同键盘布局。
func _is_key(event: InputEventKey, key: Key) -> bool:
	return event.keycode == key or event.physical_keycode == key


## 把数字键（主键盘或小键盘）映射为作弊项下标；不是已支持的数字键时返回 -1。
func _cheat_index_for_key(event: InputEventKey) -> int:
	for key in [event.keycode, event.physical_keycode]:
		match key:
			KEY_1, KEY_KP_1:
				return 0
			KEY_2, KEY_KP_2:
				return 1
			KEY_3, KEY_KP_3:
				return 2
			KEY_4, KEY_KP_4:
				return 3
			KEY_5, KEY_KP_5:
				return 4
	return -1


## 执行一个作弊项并刷新面板；0 无敌、1 零冷却、2 直接得分、3 我方回满、4 定身敌方。
func _run_cheat(index: int) -> void:
	match index:
		0:
			_set_cheat_invulnerable(not _cheat_invulnerable)
		1:
			_set_cheat_zero_cooldown(not _cheat_zero_cooldown)
		2:
			_cheat_direct_score()
		3:
			_cheat_heal_own_team()
		4:
			_cheat_stun_enemies = not _cheat_stun_enemies
	_update_cheat_panel()


## 玩家无敌开关：只改玩家本人，不影响队友与敌方。
func _set_cheat_invulnerable(enabled: bool) -> void:
	_cheat_invulnerable = enabled
	if player != null and is_instance_valid(player):
		player.debug_invulnerable = enabled


## 玩家 0 CD 开关：同时作用于两个技能栏位与普通击打。
func _set_cheat_zero_cooldown(enabled: bool) -> void:
	_cheat_zero_cooldown = enabled
	if player != null and is_instance_valid(player):
		player.debug_zero_cooldown = enabled


## 直接给我方加 1 分；未到结束比分时走正常的进球演出与重新开球。
## 进球演出中或比赛已结束时忽略，避免重复触发。
func _cheat_direct_score() -> void:
	if _is_finished or _is_slow_motion:
		return
	_left_score += 1
	_update_scoreboard()
	var is_final_goal := _left_score >= score_to_win or _right_score >= score_to_win
	_start_goal_reaction(right_goal, is_final_goal)


## 让我方全部单位（玩家与队友）回满生命并解除失衡。
func _cheat_heal_own_team() -> void:
	for unit in _own_units:
		if is_instance_valid(unit):
			unit.reset_health()


## 定身敌方开启时每帧刷新敌方眩晕；跳跃空中阶段不施加，落地后再定身。
func _apply_cheat_enemy_stun() -> void:
	for unit in _units:
		if not is_instance_valid(unit) or unit.team != Unit.TEAM_ENEMY:
			continue
		if unit.is_invulnerable():
			continue
		unit.apply_stun(0.1)


## 作弊面板开启时，Alt+滚轮在玩家第一技能栏中按技能表顺序循环；滚轮下为后、上为前。
func _handle_debug_skill_wheel(event: InputEventMouseButton) -> void:
	if not debug_cheats_enabled or not event.pressed or not event.alt_pressed:
		return
	if player == null or not is_instance_valid(player):
		return

	var step := 0
	if event.button_index == MOUSE_BUTTON_WHEEL_UP:
		step = -1
	elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		step = 1
	else:
		return

	if _cycle_player_debug_skill(step):
		_update_cheat_panel()
		get_viewport().set_input_as_handled()


## 循环玩家第一技能栏（右键）；跳过技能表中的空条目，成功切换返回 true。
func _cycle_player_debug_skill(step: int) -> bool:
	if SKILL_TABLE == null or SKILL_TABLE.skills.is_empty():
		return false

	var current := player.get_skill(0)
	var current_index := -1
	if current != null:
		current_index = SKILL_TABLE.skills.find(current)

	var count := SKILL_TABLE.skills.size()
	var next_index := 0
	if current_index >= 0:
		next_index = current_index + step
	elif step < 0:
		next_index = count - 1

	for _offset in range(count):
		next_index = posmod(next_index, count)
		var candidate := SKILL_TABLE.skills[next_index]
		if candidate != null:
			player.replace_skill_slot(0, candidate)
			return true
		next_index += step
	return false


## 创建并显示/隐藏比赛调试作弊面板；不改变正式 HUD 的节点与布局。
func _setup_cheat_panel() -> void:
	if _cheat_panel == null:
		if not debug_cheats_enabled:
			return
		_build_cheat_panel()
	if _cheat_panel == null:
		return
	_cheat_panel.visible = debug_cheats_enabled
	if not debug_cheats_enabled:
		_set_cheat_panel_player_input_suppressed(false)
	_update_cheat_panel()


## 构建比赛调试面板：作弊快捷键文本 + 视角调试滑块 + 保存/重置按钮；仅调试模式按 O 后创建。
## 面板放在独立的高层 CanvasLayer 中，根控件铺满视口；实际位置由 `_layout_cheat_panel()` 按可见区域显式定位。
func _build_cheat_panel() -> void:
	_cheat_layer = CanvasLayer.new()
	_cheat_layer.name = "CheatOverlayLayer"
	_cheat_layer.layer = 100
	add_child(_cheat_layer)
	_cheat_root = Control.new()
	_cheat_root.name = "CheatOverlayRoot"
	_cheat_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cheat_layer.add_child(_cheat_root)
	_cheat_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cheat_root.resized.connect(_layout_cheat_panel)
	var viewport := get_viewport()
	if viewport != null:
		viewport.size_changed.connect(_layout_cheat_panel)

	_cheat_panel = PanelContainer.new()
	_cheat_panel.name = "CheatPanel"
	_cheat_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_cheat_panel.add_theme_stylebox_override("panel", _make_cheat_panel_style())
	_cheat_panel.mouse_entered.connect(_on_cheat_panel_mouse_entered)
	_cheat_panel.mouse_exited.connect(_on_cheat_panel_mouse_exited)
	_cheat_root.add_child(_cheat_panel)

	var layout := VBoxContainer.new()
	layout.name = "Layout"
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_theme_constant_override("separation", 4)
	_cheat_panel.add_child(layout)

	_cheat_panel_label = Label.new()
	_cheat_panel_label.name = "CheatText"
	_cheat_panel_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cheat_panel_label.add_theme_font_size_override("font_size", 12)
	_cheat_panel_label.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0, 1.0))
	_cheat_panel_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_cheat_panel_label.add_theme_constant_override("outline_size", 4)
	layout.add_child(_cheat_panel_label)

	var separator := HSeparator.new()
	separator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	separator.add_theme_constant_override("separation", 8)
	layout.add_child(separator)

	var view_title := Label.new()
	view_title.name = "CheatViewTitle"
	view_title.text = "视角调试：拖动即时生效（只改本场表现）"
	view_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view_title.add_theme_font_size_override("font_size", 12)
	view_title.add_theme_color_override("font_color", Color(0.75, 0.85, 1.0, 1.0))
	layout.add_child(view_title)

	_add_cheat_view_slider(layout, &"pitch", "俯角", 30.0, 89.0, 1.0)
	_add_cheat_view_slider(layout, &"fov", "视野", 25.0, 80.0, 1.0)
	_add_cheat_view_slider(layout, &"margin_h", "水平留边", 0.0, 12.0, 0.5)
	_add_cheat_view_slider(layout, &"margin_v", "垂直留边", 0.0, 12.0, 0.5)
	_add_cheat_view_slider(layout, &"zoom", "额外拉近", 0.7, 1.3, 0.01)

	var button_row := HBoxContainer.new()
	button_row.name = "CheatViewButtons"
	button_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button_row.add_theme_constant_override("separation", 6)
	layout.add_child(button_row)

	var save_button := Button.new()
	save_button.name = "CheatViewSave"
	save_button.text = "保存为默认视角"
	save_button.focus_mode = Control.FOCUS_NONE
	save_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_button.add_theme_font_size_override("font_size", 12)
	save_button.pressed.connect(_on_cheat_save_view_pressed)
	button_row.add_child(save_button)

	var reset_button := Button.new()
	reset_button.name = "CheatViewReset"
	reset_button.text = "重置视角参数"
	reset_button.focus_mode = Control.FOCUS_NONE
	reset_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	reset_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_button.add_theme_font_size_override("font_size", 12)
	reset_button.pressed.connect(_reset_cheat_view_settings)
	button_row.add_child(reset_button)

	_cheat_view_status_label = Label.new()
	_cheat_view_status_label.name = "CheatViewStatus"
	_cheat_view_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cheat_view_status_label.text = "调好后点“保存为默认视角”，之后每场和训练场都按它取景"
	_cheat_view_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cheat_view_status_label.custom_minimum_size = Vector2(320.0, 0.0)
	_cheat_view_status_label.add_theme_font_size_override("font_size", 11)
	_cheat_view_status_label.add_theme_color_override("font_color", Color(0.66, 0.76, 0.9, 1.0))
	layout.add_child(_cheat_view_status_label)

	var art_row := HBoxContainer.new()
	art_row.name = "CheatArtButtons"
	art_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art_row.add_theme_constant_override("separation", 6)
	layout.add_child(art_row)

	var art_button := Button.new()
	art_button.name = "CheatArtReload"
	art_button.text = "重载美术资源（贴图/动作/模型）"
	art_button.focus_mode = Control.FOCUS_NONE
	art_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	art_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	art_button.add_theme_font_size_override("font_size", 12)
	art_button.pressed.connect(_on_cheat_reload_art_pressed)
	art_row.add_child(art_button)

	_cheat_art_status_label = Label.new()
	_cheat_art_status_label.name = "CheatArtStatus"
	_cheat_art_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cheat_art_status_label.text = "改完美术后点重载：贴图直接读源图，模型与动作需先完成 Godot 导入（--import）"
	_cheat_art_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cheat_art_status_label.custom_minimum_size = Vector2(320.0, 0.0)
	_cheat_art_status_label.add_theme_font_size_override("font_size", 11)
	_cheat_art_status_label.add_theme_color_override("font_color", Color(0.66, 0.76, 0.9, 1.0))
	layout.add_child(_cheat_art_status_label)

	_set_cheat_view_sliders_from(_cheat_view_defaults)
	_update_cheat_view_value_texts()
	_layout_cheat_panel()


## 把调试面板显式贴到视口左下角：按视口可见区域与面板最小尺寸重新定位。
## 不依赖 CanvasLayer 直接子控件的锚点刷新，窗口放大/缩小或宽高比变化后同样命中正确位置。
func _layout_cheat_panel() -> void:
	if _cheat_panel == null or not is_instance_valid(_cheat_panel):
		return
	if not is_inside_tree():
		return
	var viewport := get_viewport()
	if viewport == null:
		return
	var visible_size := viewport.get_visible_rect().size
	if visible_size.x <= 0.0 or visible_size.y <= 0.0:
		return
	var panel_size := _cheat_panel.get_combined_minimum_size()
	if panel_size.x <= 0.0 or panel_size.y <= 0.0:
		return
	if _cheat_panel.size != panel_size:
		_cheat_panel.size = panel_size
	var target_position := Vector2(
		12.0,
		maxf(visible_size.y - panel_size.y - 12.0, 12.0))
	if _cheat_panel.position != target_position:
		_cheat_panel.position = target_position


## 面板可见时每帧校对一次左下角位置：容器子项排完版后最小尺寸才稳定，避免首帧用未稳定尺寸定位后错位。
func _process(_delta: float) -> void:
	if _cheat_panel != null and is_instance_valid(_cheat_panel) and _cheat_panel.visible:
		_layout_cheat_panel()


## 调试面板底板样式；只用于调试菜单，不影响正式 HUD 主题。
func _make_cheat_panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.045, 0.07, 0.9)
	style.border_color = Color(0.32, 0.42, 0.58, 0.9)
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.content_margin_left = 8.0
	style.content_margin_top = 8.0
	style.content_margin_right = 8.0
	style.content_margin_bottom = 8.0
	return style


## 往调试面板追加一行“名称 + 滑块 + 当前值”；滑块拖动即时回调，不写入导出默认值。
func _add_cheat_view_slider(
	parent: Control,
	key: StringName,
	label_text: String,
	min_value: float,
	max_value: float,
	step: float
) -> void:
	var row := HBoxContainer.new()
	row.name = "Row_%s" % String(key)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	var name_label := Label.new()
	name_label.text = label_text
	name_label.custom_minimum_size = Vector2(84.0, 0.0)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.add_theme_font_size_override("font_size", 12)
	row.add_child(name_label)
	var slider := HSlider.new()
	slider.name = "Slider"
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size = Vector2(140.0, 0.0)
	slider.focus_mode = Control.FOCUS_NONE
	slider.value_changed.connect(_on_cheat_view_slider_changed.bind(key))
	row.add_child(slider)
	var value_label := Label.new()
	value_label.name = "Value"
	value_label.custom_minimum_size = Vector2(56.0, 0.0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	value_label.add_theme_font_size_override("font_size", 12)
	row.add_child(value_label)
	parent.add_child(row)
	_cheat_view_sliders[key] = slider
	_cheat_view_value_labels[key] = value_label


## 滑块值变化：应用当前全部滑块并刷新数值文本；初始化滑块期间由 _cheat_view_updating 拦截。
func _on_cheat_view_slider_changed(_value: float, _key: StringName) -> void:
	if _cheat_view_updating:
		return
	_apply_cheat_view_sliders()
	_update_cheat_view_value_texts()
	_set_cheat_view_status("已修改（未保存为默认视角）", false)


## 把视角滑块的值写入 `Pitch` 与 `PitchView` 并立即重算自动取景；只改本场表现，不改玩法与导出默认值。
func _apply_cheat_view_sliders() -> void:
	if _cheat_view_sliders.is_empty():
		return
	var pitch_value := _cheat_view_slider_value(&"pitch")
	var fov_value := _cheat_view_slider_value(&"fov")
	# 同步 Pitch 的导出持有值，使之后切换取景区域（暂停/继续/开赛）沿用调试后的俯角与视野。
	pitch_angle = pitch_value
	field_of_view = fov_value
	if _perspective_view != null and is_instance_valid(_perspective_view):
		_perspective_view.set_debug_view_angles(pitch_value, fov_value)
		_perspective_view.set_debug_fit_settings(
			_cheat_view_slider_value(&"margin_h") / 100.0,
			_cheat_view_slider_value(&"margin_v") / 100.0,
			_cheat_view_slider_value(&"zoom"))


func _cheat_view_slider_value(key: StringName) -> float:
	var slider := _cheat_view_sliders.get(key) as HSlider
	if slider == null:
		return 0.0
	return slider.value


## 刷新每行右侧的当前值文本。
func _update_cheat_view_value_texts() -> void:
	for key in _cheat_view_sliders.keys():
		var slider := _cheat_view_sliders[key] as HSlider
		var value_label := _cheat_view_value_labels.get(key) as Label
		if slider == null or value_label == null:
			continue
		value_label.text = _format_cheat_view_value(key, slider.value)


func _format_cheat_view_value(key: StringName, value: float) -> String:
	match key:
		&"pitch", &"fov":
			return "%d°" % roundi(value)
		&"margin_h", &"margin_v":
			return "%.1f%%" % value
		&"zoom":
			return "×%.2f" % value
	return "%.2f" % value


## 把滑块恢复到给定设置（不触发应用；由调用方决定是否 _apply）。
func _set_cheat_view_sliders_from(settings: Dictionary) -> void:
	_cheat_view_updating = true
	for key in _cheat_view_sliders.keys():
		var slider := _cheat_view_sliders[key] as HSlider
		if slider == null or not settings.has(key):
			continue
		slider.value = float(settings[key])
	_cheat_view_updating = false


## 重置视角滑块回到默认视角（启动时读取的已保存默认值，保存成功后同步更新）并立即重算自动取景。
func _reset_cheat_view_settings() -> void:
	_set_cheat_view_sliders_from(_cheat_view_defaults)
	_apply_cheat_view_sliders()
	_update_cheat_view_value_texts()
	_set_cheat_view_status("已重置为默认视角", false)


## 记录视角滑块可重置到的默认视角：启动时已应用保存的默认值（若有），否则为 `Pitch` 与 `PitchView` 的导出/脚本默认。
func _capture_cheat_view_defaults() -> void:
	_cheat_view_defaults = {
		&"pitch": pitch_angle,
		&"fov": field_of_view,
		&"margin_h": PitchView.DEFAULT_VIEW_FIT_HORIZONTAL_MARGIN_RATIO * 100.0,
		&"margin_v": PitchView.DEFAULT_VIEW_FIT_VERTICAL_MARGIN_RATIO * 100.0,
		&"zoom": 1.0,
	}
	if _perspective_view != null and is_instance_valid(_perspective_view):
		var settings := _perspective_view.get_debug_view_settings()
		_cheat_view_defaults[&"margin_h"] = float(settings.get(
			"horizontal_margin_ratio", PitchView.DEFAULT_VIEW_FIT_HORIZONTAL_MARGIN_RATIO)) * 100.0
		_cheat_view_defaults[&"margin_v"] = float(settings.get(
			"vertical_margin_ratio", PitchView.DEFAULT_VIEW_FIT_VERTICAL_MARGIN_RATIO)) * 100.0
		_cheat_view_defaults[&"zoom"] = float(settings.get("zoom_factor", 1.0))


## 启动时读取项目内保存的默认视角并应用到 `Pitch` / `PitchView`；文件缺失或字段非法时保留导出默认值。
func _apply_saved_view_defaults() -> void:
	if _perspective_view == null or not is_instance_valid(_perspective_view):
		return
	if not ResourceLoader.exists(VIEW_DEFAULTS_PATH):
		return
	var loaded := ResourceLoader.load(VIEW_DEFAULTS_PATH, "", ResourceLoader.CACHE_MODE_REPLACE)
	var defaults := loaded as PitchViewDefaults
	if defaults == null:
		return
	if is_finite(defaults.pitch_angle):
		pitch_angle = clampf(defaults.pitch_angle, 0.0, 90.0)
	if is_finite(defaults.field_of_view):
		field_of_view = clampf(defaults.field_of_view, 1.0, 179.0)
	var horizontal := _perspective_view.view_fit_horizontal_margin_ratio
	var vertical := _perspective_view.view_fit_vertical_margin_ratio
	var zoom := _perspective_view.debug_view_zoom
	if is_finite(defaults.view_fit_horizontal_margin_ratio):
		horizontal = clampf(defaults.view_fit_horizontal_margin_ratio, 0.0, 0.45)
	if is_finite(defaults.view_fit_vertical_margin_ratio):
		vertical = clampf(defaults.view_fit_vertical_margin_ratio, 0.0, 0.45)
	if is_finite(defaults.debug_view_zoom):
		zoom = clampf(defaults.debug_view_zoom, 0.0001, 10.0)
	_perspective_view.set_debug_view_angles(pitch_angle, field_of_view)
	_perspective_view.set_debug_fit_settings(horizontal, vertical, zoom)
	# 俯角/视野/留边变化后按既有取景目标重同步基线，使本场从默认视角开始。
	_apply_perspective_view_mode()


## 把当前调试滑块的视角写入项目默认视角资源（`VIEW_DEFAULTS_PATH`）；成功返回 OK 并更新“重置”基准。
## 只写表现层取景参数，不写回任何玩法、物理或 AI 数据。
func save_current_view_as_default() -> Error:
	if _perspective_view == null or not is_instance_valid(_perspective_view):
		return ERR_UNCONFIGURED
	var settings := _perspective_view.get_debug_view_settings()
	var defaults := PitchViewDefaults.new()
	defaults.pitch_angle = clampf(float(settings.get("pitch_angle", pitch_angle)), 0.0, 90.0)
	defaults.field_of_view = clampf(float(settings.get("field_of_view", field_of_view)), 1.0, 179.0)
	defaults.view_fit_horizontal_margin_ratio = clampf(float(settings.get(
		"horizontal_margin_ratio", PitchView.DEFAULT_VIEW_FIT_HORIZONTAL_MARGIN_RATIO)), 0.0, 0.45)
	defaults.view_fit_vertical_margin_ratio = clampf(float(settings.get(
		"vertical_margin_ratio", PitchView.DEFAULT_VIEW_FIT_VERTICAL_MARGIN_RATIO)), 0.0, 0.45)
	defaults.debug_view_zoom = clampf(float(settings.get("zoom_factor", 1.0)), 0.0001, 10.0)
	var error := ResourceSaver.save(defaults, VIEW_DEFAULTS_PATH)
	if error != OK:
		return error
	_cheat_view_defaults = {
		&"pitch": defaults.pitch_angle,
		&"fov": defaults.field_of_view,
		&"margin_h": defaults.view_fit_horizontal_margin_ratio * 100.0,
		&"margin_v": defaults.view_fit_vertical_margin_ratio * 100.0,
		&"zoom": defaults.debug_view_zoom,
	}
	return OK


## 调试面板“保存为默认视角”按钮：写入默认视角资源并显示结果。
func _on_cheat_save_view_pressed() -> void:
	var error := save_current_view_as_default()
	if error == OK:
		_set_cheat_view_status("已保存为默认视角：之后每场和训练场都按它取景", false)
	else:
		_set_cheat_view_status("保存失败（错误码 %d）" % error, true)
	_layout_cheat_panel()


## 调试面板底部的保存结果提示；失败时用醒目颜色。
func _set_cheat_view_status(text: String, is_error: bool) -> void:
	if _cheat_view_status_label == null or not is_instance_valid(_cheat_view_status_label):
		return
	_cheat_view_status_label.text = text
	_cheat_view_status_label.add_theme_color_override(
		"font_color", Color(1.0, 0.55, 0.5, 1.0) if is_error else Color(0.66, 0.76, 0.9, 1.0))
	_layout_cheat_panel()


## 调试面板“重载美术资源”按钮：重新读取贴图、技能图标、角色头像与角色模型/动作，并刷新本场表现与结果提示。
func _on_cheat_reload_art_pressed() -> void:
	var result := reload_art_assets()
	var parts := PackedStringArray()
	if bool(result.get("theme_textures", false)):
		parts.append("球场贴图")
	if int(result.get("skill_icons", 0)) > 0:
		parts.append("技能图标")
	if int(result.get("portraits", 0)) > 0:
		parts.append("角色头像")
	var model_reloaded := bool(result.get("model", false))
	if model_reloaded:
		parts.append("角色模型与动作")
	if not model_reloaded:
		_set_cheat_art_status("模型重载失败：请先完成 Godot 导入（--import）后再点重载；贴图已读取源文件", true)
	elif parts.is_empty():
		_set_cheat_art_status("模型已重新载入，但没有找到可重载的贴图", false)
	else:
		_set_cheat_art_status("已重载美术资源：%s" % "、".join(parts), false)


func _set_cheat_art_status(text: String, is_error: bool) -> void:
	if _cheat_art_status_label == null or not is_instance_valid(_cheat_art_status_label):
		return
	_cheat_art_status_label.text = text
	_cheat_art_status_label.add_theme_color_override(
		"font_color", Color(1.0, 0.55, 0.5, 1.0) if is_error else Color(0.66, 0.76, 0.9, 1.0))
	_layout_cheat_panel()


## 开发期调试用：重新读取美术资源（球场主题贴图、技能图标、角色头像、史莱姆模型与动作），并刷新本场主题材质与场上角色模型；
## 不重启游戏、不改玩法状态与数值。
func reload_art_assets() -> Dictionary:
	var theme_textures_reloaded := false
	var models_rebuilt := 0
	if _perspective_view != null and is_instance_valid(_perspective_view):
		theme_textures_reloaded = _perspective_view.reload_theme_textures()
	var skill_icons_reloaded := 0
	if SKILL_TABLE != null:
		for skill in SKILL_TABLE.skills:
			if skill != null and skill.reload_fallback_icon_texture():
				skill_icons_reloaded += 1
	var portraits_reloaded := 0
	if enemy_table != null:
		for template in enemy_table.characters:
			if template != null and template.reload_fallback_portrait_texture():
				portraits_reloaded += 1
	var model_reloaded := SlimeUnitVisual.reload_model_resource()
	if model_reloaded and _perspective_view != null and is_instance_valid(_perspective_view):
		models_rebuilt = _perspective_view.reload_character_models()
	return {
		"theme_textures": theme_textures_reloaded,
		"skill_icons": skill_icons_reloaded,
		"portraits": portraits_reloaded,
		"model": model_reloaded,
		"models_rebuilt": models_rebuilt,
	}


func _on_cheat_panel_mouse_entered() -> void:
	_set_cheat_panel_player_input_suppressed(true)


func _on_cheat_panel_mouse_exited() -> void:
	_set_cheat_panel_player_input_suppressed(false)


## 鼠标位于调试面板上时临时停用玩家输入，避免拖动滑块或点击重置时同时触发击打/技能；离开面板或隐藏面板即恢复。
func _set_cheat_panel_player_input_suppressed(suppressed: bool) -> void:
	if player == null or not is_instance_valid(player):
		_cheat_panel_input_suppressed = false
		return
	if suppressed:
		if not _cheat_panel_input_suppressed and player.input_enabled:
			_cheat_panel_input_suppressed = true
			player.input_enabled = false
		return
	if _cheat_panel_input_suppressed:
		_cheat_panel_input_suppressed = false
		player.input_enabled = true


## 刷新作弊面板文本：列出数字快捷键、功能与开关状态。
func _update_cheat_panel() -> void:
	if _cheat_panel_label == null or _cheat_panel == null or not _cheat_panel.visible:
		return

	var lines := PackedStringArray([
		"比赛调试 · 作弊菜单（O 关闭）",
		"1 玩家无敌：%s" % ("开" if _cheat_invulnerable else "关"),
		"2 玩家 0 CD：%s" % ("开" if _cheat_zero_cooldown else "关"),
		"3 直接得分（我方 +1）",
		"4 我方回满生命",
		"5 定身敌方：%s" % ("开" if _cheat_stun_enemies else "关"),
		"P 像素化输出（循环）：%s" % _pixel_output_status_text(),
		"Alt+滚轮：切换右键技能",
	])
	_cheat_panel_label.text = "\n".join(lines)
	_layout_cheat_panel()


## 调试显示使用的技能名；空栏位显示“空”，缺少名称时退回技能 id。
func _debug_skill_name(skill: Skill) -> String:
	if skill == null:
		return "空"
	return skill.name if not skill.name.is_empty() else String(skill.id)


## 作者观察用：开启或暂停 AI 性能采样；正式流程不调用。
func set_ai_perf_sampling_enabled(enabled: bool, detailed: bool = false) -> void:
	if enabled and _ai_perf == null:
		_ai_perf = AiPerfSampler.new()
	if _ai_perf != null:
		_ai_perf.enabled = enabled
		_ai_perf.detailed_evaluators = detailed
	if not enabled and _terrain_map != null:
		_terrain_map.perf = null


## 作者观察用：读取当前采样器；未开启过时为 null。
func get_ai_perf_sampler() -> AiPerfSampler:
	return _ai_perf


## 作者观察用：设置整体时间倍率，与进球慢动作相乘；1.0 为正常速度。
func set_observation_time_scale(scale: float) -> void:
	_observation_time_scale = maxf(scale, 0.0)
	_apply_time_scale()


## 作者观察用：显示或隐藏球场自带 HUD（计分板、成员列表与倒计时）；不改变规则与输入。
func set_observation_hud_visible(visible: bool) -> void:
	_set_match_hud_visible(visible)


## 显示或隐藏球场自带 HUD 层（计分板、成员列表、倒计时与加时计时）。
func _set_match_hud_visible(visible: bool) -> void:
	var ui_layer := get_node_or_null("UILayer") as CanvasLayer
	if ui_layer != null:
		ui_layer.visible = visible


## 作者观察用：只显示或隐藏左上角我方成员列表（头像、血条与技能图标）；不改变记分板与输入。
func set_observation_team_list_visible(visible: bool) -> void:
	if team_list != null:
		team_list.visible = visible


## 作者观察用：把球场画面等比收进指定视口区域，供右侧观察面板占用其余空间；不改变规则与输入。
func set_observation_view_area(area: Rect2) -> void:
	if area.size.x <= 0.0 or area.size.y <= 0.0:
		_observation_view_framed = false
		_observation_view_area = Rect2()
		_base_camera_position = Vector2.ZERO
		_base_camera_zoom = Vector2.ONE
		_apply_observation_camera_framing()
		return
	_observation_view_framed = true
	_observation_view_area = area
	_refresh_observation_camera_framing()


## 作者观察用：在观察区域取景基础上叠加缩放倍数（1.0 为默认取景，大于 1 拉近）；不改变规则与输入。
func set_observation_view_zoom(zoom: float) -> void:
	var safe_zoom := clampf(zoom, 1.0, 8.0)
	if is_equal_approx(safe_zoom, _observation_view_zoom):
		return
	_observation_view_zoom = safe_zoom
	if _observation_view_framed:
		_refresh_observation_camera_framing()


## 作者观察用：在观察区域取景基础上平移观察中心（逻辑平面偏移，零为默认居中）；只改变相机焦点，不旋转镜头，不改变规则与输入。
func set_observation_view_pan_offset(offset: Vector2) -> void:
	if not offset.is_finite() or offset.is_equal_approx(_observation_view_pan_offset):
		return
	_observation_view_pan_offset = offset
	if _observation_view_framed:
		_refresh_observation_camera_framing()


## 按当前场地范围与指定视口区域重算正常取景基准，并立即应用（进球慢动作期间保留动画）。
func _refresh_observation_camera_framing() -> void:
	var framing := _camera_framing_for_area(_observation_view_area, _observation_view_zoom, _observation_view_pan_offset)
	if framing.is_empty():
		return
	_base_camera_zoom = framing["zoom"]
	_base_camera_position = framing["position"]
	_apply_observation_camera_framing()


## 把世界包围盒等比收进指定视口区域，返回相机位置与缩放；zoom_factor 以区域中心为基准放大取景，pan_offset 平移取景中心；区域或视口无效时返回空字典。
func _camera_framing_for_area(area: Rect2, zoom_factor: float = 1.0, pan_offset: Vector2 = Vector2.ZERO) -> Dictionary:
	var viewport_size := get_viewport_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return {}
	if area.size.x <= 0.0 or area.size.y <= 0.0:
		return {}
	var world_bounds := field_bounds.grow(MapPreset.CELL_SIZE * 2.0)
	var fit_area := Rect2(
		area.position - area.size * (zoom_factor - 1.0) * 0.5,
		area.size * zoom_factor)
	var fit_scale := minf(
		fit_area.size.x / maxf(world_bounds.size.x, 1.0),
		fit_area.size.y / maxf(world_bounds.size.y, 1.0)) * 0.96
	fit_scale = clampf(fit_scale, 0.05, 4.0)
	return {
		"zoom": Vector2.ONE * fit_scale,
		"position": world_bounds.get_center() + pan_offset - (area.get_center() - viewport_size * 0.5) / fit_scale,
	}


## 把基准镜头应用到相机；慢动作期间不覆盖当前动画，其余情况统一接管镜头补间。
func _apply_observation_camera_framing() -> void:
	if _is_slow_motion:
		return
	if not _goal_sequence_active:
		_kill_camera_tween()
		_sync_perspective_framing_baseline()
	camera.zoom = _base_camera_zoom
	camera.position = _base_camera_position


## 结束当前镜头/转场补间并释放引用；新的镜头动画开始前统一调用，避免互相覆盖。
func _kill_camera_tween() -> void:
	if _camera_tween != null and _camera_tween.is_valid():
		_camera_tween.kill()
	_camera_tween = null
	_pending_perspective_baseline_sync = false


## 建立球场唯一的镜头/转场补间；仅在暂停转场等需要时允许在场景树暂停期间继续运行。
func _create_camera_tween(process_while_paused: bool = false, ignore_time_scale: bool = false) -> Tween:
	_kill_camera_tween()
	_camera_tween = create_tween()
	if process_while_paused:
		_camera_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	if ignore_time_scale:
		_camera_tween.set_ignore_time_scale(true)
	return _camera_tween


## 从当前相机状态平滑过渡到目标位置与缩放；不预先跳转，回调只在补间完整结束时触发。
func _start_camera_transition(
	target_position: Vector2,
	target_zoom: Vector2,
	duration: float,
	trans: Tween.TransitionType,
	ease_type: Tween.EaseType,
	process_while_paused: bool = false,
	ignore_time_scale: bool = false,
	on_finished: Callable = Callable(),
	perspective_from: Dictionary = {}
) -> Tween:
	var tween := _create_camera_tween(process_while_paused, ignore_time_scale)
	tween.set_parallel(true)
	var safe_duration := maxf(duration, 0.0)
	tween.tween_property(camera, "position", target_position, safe_duration).set_trans(trans).set_ease(ease_type)
	tween.tween_property(camera, "zoom", target_zoom, safe_duration).set_trans(trans).set_ease(ease_type)
	if not perspective_from.is_empty():
		var from_offset: Vector2 = perspective_from.get("focus_offset", Vector2.ZERO)
		var from_zoom := float(perspective_from.get("zoom_factor", 1.0))
		var from_pitch := float(perspective_from.get(
			"pitch_angle", _perspective_view.get_camera_pitch_angle()))
		var to_pitch := float(perspective_from.get(
			"target_pitch_angle", from_pitch))
		_tween_perspective_director_to_neutral(
			tween,
			from_offset,
			from_zoom,
			from_pitch,
			to_pitch,
			safe_duration,
			trans,
			ease_type)
	if on_finished.is_valid():
		tween.chain().tween_callback(on_finished)
	return tween


## 正式流程是否处于尚未开赛的准备阶段；直接打开球场与技能试验场不在此列。
func is_preparing_match() -> bool:
	return _flow_preview_mode and not _match_started


## 正式流程预览模式开关：由 flow 在挂载前调用，进入准备时冻结真实球场而不启动开场倒计时。
func configure_match_preview(enabled: bool = true) -> void:
	_flow_preview_mode = enabled


## 正式流程预览阶段：冻结全部实体、隐藏比赛 HUD、停止球场自身物理驱动，等待阵容锁定。
func _prepare_preview_state() -> void:
	_is_resetting = true
	_is_paused = false
	_match_started = false
	_lineup_locked = false
	_match_started_emitted = false
	_paused_overview_active = false
	if camera != null:
		# 正式流程暂停转场期间仍由相机自身更新画布变换；比赛实体仍随场景树暂停冻结。
		camera.process_mode = Node.PROCESS_MODE_ALWAYS
	_freeze_entities()
	# 准备阶段双方相向站位：我方在左半场朝右面向敌方，敌方在右半场朝左面向我方；开赛后由真实输入/AI 更新朝向。
	for unit in _units:
		if unit != null and is_instance_valid(unit):
			_face_opponent(unit)
	_set_match_hud_visible(false)
	set_physics_process(false)
	# 进入准备界面时立即同步一次 3D 表现，角色当帧出现而不是等下一帧。
	_sync_preview_perspective_now()


## 正式流程开场推近与倒计时共用的时长。
func get_intro_transition_duration() -> float:
	return float(COUNTDOWN_START) * maxf(countdown_step, 0.0)


## 由准备覆盖层传入中央可见区域（视口坐标）；预览阶段立即取景，开赛后只更新暂停概览目标。
func set_preview_view_area(area: Rect2) -> void:
	if not _flow_preview_mode:
		return
	_preview_view_area = area
	_refresh_preview_camera_framing()
	if not _match_started and not _is_finished:
		_apply_preview_camera()
		_sync_perspective_framing_baseline()
	elif _paused_overview_active:
		if _camera_tween != null and _camera_tween.is_valid() and _camera_tween.is_running():
			_pending_perspective_baseline_sync = true
		else:
			_sync_perspective_framing_baseline()


## 按预览区域重算赛前概览相机；区域无效时退回正常取景基准。
func _refresh_preview_camera_framing() -> void:
	var framing := _camera_framing_for_area(_preview_view_area)
	if framing.is_empty():
		_preview_camera_position = _base_camera_position
		_preview_camera_zoom = _base_camera_zoom
		return
	_preview_camera_position = framing["position"]
	_preview_camera_zoom = framing["zoom"]


## 预览阶段直接应用概览取景；不在正式比赛或暂停转场期间覆盖当前动画。
func _apply_preview_camera() -> void:
	_kill_camera_tween()
	camera.position = _preview_camera_position
	camera.zoom = _preview_camera_zoom
	camera.offset = Vector2.ZERO


## 把球场世界坐标投影到视口坐标；供准备交互层对齐真实重生点、单位与点击区。
func world_to_viewport(world_position: Vector2) -> Vector2:
	if _projection == null:
		var viewport := get_viewport()
		if viewport == null:
			return world_position
		return viewport.get_canvas_transform() * world_position
	return plane_to_screen(world_position, PitchProjection.CoordinateSpace.UI)


## 局部投影适配层；统一逻辑平面、3D 表现与渲染视口/窗口/UI 坐标换算。
func get_projection() -> PitchProjection:
	return _projection


## 透视 3D 表现执行层节点；默认关闭时其透视相机保持未激活。
func get_perspective_view() -> PitchView:
	return _perspective_view


## 当前是否由透视 Camera3D 执行层接管表现坐标；默认沿用 Camera2D 路径。
func is_perspective_view_active() -> bool:
	return _projection != null and _projection.is_perspective_active()


## 调试对比：切换透视 3D 画面的低分辨率像素化输出；只改表现渲染尺寸，不改变逻辑、输入或镜头。
func set_pixel_output_enabled(enabled: bool) -> void:
	if _perspective_view != null and is_instance_valid(_perspective_view):
		_perspective_view.set_pixel_output_enabled(enabled)
	_update_cheat_panel()


## 调试一键对比：在 UI 全分辨率与各档低分辨率像素尺寸间循环切换；只改表现渲染尺寸。
func cycle_pixel_output_debug() -> void:
	if _perspective_view != null and is_instance_valid(_perspective_view):
		_perspective_view.cycle_pixel_output_debug()
	_update_cheat_panel()


## 当前是否启用低分辨率像素化输出。
func is_pixel_output_enabled() -> bool:
	if _perspective_view == null or not is_instance_valid(_perspective_view):
		return false
	return _perspective_view.is_pixel_output_enabled()


## 当前渲染视口像素尺寸（像素化档为低分辨率尺寸，全分辨率对比档为 UI 尺寸）。
func get_pixel_render_size() -> Vector2i:
	if _perspective_view == null or not is_instance_valid(_perspective_view):
		return Vector2i.ZERO
	return _perspective_view.get_pixel_render_size()


func _pixel_output_status_text() -> String:
	var size := get_pixel_render_size()
	if not is_pixel_output_enabled():
		if size.x > 0 and size.y > 0:
			return "关（全分辨率 %d×%d）" % [size.x, size.y]
		return "关（全分辨率）"
	return "%d×%d" % [size.x, size.y]


## 当前鼠标位置换算到逻辑平面的坐标；透视路径射线未与地面相交时返回 null。
func get_mouse_plane_position() -> Variant:
	if _projection == null:
		return get_global_mouse_position()
	var viewport := get_viewport()
	if viewport == null:
		return get_global_mouse_position()
	return _projection.screen_to_plane(viewport.get_mouse_position(), PitchProjection.CoordinateSpace.UI)


## 逻辑平面坐标 → 3D 地面坐标；与投影适配层一致。
func plane_to_ground(plane_position: Vector2) -> Vector3:
	if _projection != null:
		return _projection.plane_to_ground(plane_position)
	return logic_plane_offset + Vector3(
		plane_position.x * logic_to_world_scale,
		0.0,
		plane_position.y * logic_to_world_scale)


## 3D 地面坐标 → 逻辑平面坐标。
func ground_to_plane(ground_position: Vector3) -> Vector2:
	if _projection != null:
		return _projection.ground_to_plane(ground_position)
	if is_zero_approx(logic_to_world_scale):
		return Vector2.ZERO
	var local := ground_position - logic_plane_offset
	return Vector2(local.x / logic_to_world_scale, local.z / logic_to_world_scale)


## 独立视觉高度 → 3D 垂直轴高度偏移。
func visual_height_to_vertical(visual_height: float) -> float:
	if _projection != null:
		return _projection.visual_height_to_vertical(visual_height)
	return visual_height * vertical_offset_scale


## 独立视觉高度 → 3D 垂直轴偏移向量。
func visual_height_to_world_offset(visual_height: float) -> Vector3:
	if _projection != null:
		return _projection.visual_height_to_world_offset(visual_height)
	return Vector3(0.0, visual_height_to_vertical(visual_height), 0.0)


## 逻辑平面坐标叠加独立视觉高度后的 3D 表现坐标。
func plane_and_height_to_world(plane_position: Vector2, visual_height: float) -> Vector3:
	if _projection != null:
		return _projection.plane_and_height_to_world(plane_position, visual_height)
	return plane_to_ground(plane_position) + visual_height_to_world_offset(visual_height)


## 逻辑坐标 → 指定坐标空间的屏幕坐标；默认 UI 坐标，显式区分渲染视口/窗口/UI。
func plane_to_screen(
	plane_position: Vector2,
	space: PitchProjection.CoordinateSpace = PitchProjection.CoordinateSpace.UI
) -> Vector2:
	if _projection != null:
		return _projection.plane_to_screen(plane_position, space)
	var viewport := get_viewport()
	if viewport == null:
		return plane_position
	return viewport.get_canvas_transform() * plane_position


## 逻辑平面上某点沿给定方向的屏幕像素比例（UI 像素 / 逻辑像素）；供玩家地面提示按镜头推近/拉远补偿尺寸、保持屏幕大小一致（D-243）。
func get_plane_screen_scale(plane_position: Vector2, direction: Vector2) -> float:
	if _projection != null:
		return _projection.get_plane_screen_scale(plane_position, direction)
	var local_direction := direction.normalized() if not direction.is_zero_approx() else Vector2.RIGHT
	var origin := plane_to_screen(plane_position)
	var offset := plane_to_screen(plane_position + local_direction)
	var scale := origin.distance_to(offset)
	return scale if is_finite(scale) and scale > 0.0 else 1.0


## 逻辑平面坐标叠加独立视觉高度后投影到视口 UI 坐标；2D 回退时忽略视觉高度。
func plane_and_height_to_viewport(plane_position: Vector2, visual_height: float) -> Vector2:
	if _projection != null:
		return _projection.plane_and_height_to_screen(
			plane_position, visual_height, PitchProjection.CoordinateSpace.UI)
	return world_to_viewport(plane_position)


## 屏幕坐标 → 逻辑平面坐标；透视路径经相机射线与逻辑地面求交，未命中返回 null。
func screen_to_plane(
	screen_position: Vector2,
	space: PitchProjection.CoordinateSpace = PitchProjection.CoordinateSpace.UI
) -> Variant:
	if _projection != null:
		return _projection.screen_to_plane(screen_position, space)
	var viewport := get_viewport()
	if viewport == null or space != PitchProjection.CoordinateSpace.UI:
		return screen_position
	return viewport.get_canvas_transform().affine_inverse() * screen_position


## 准备阶段重生点标记的世界半径；交互层按当前相机投影换算为屏幕尺寸。
func get_spawn_marker_world_radius() -> float:
	return MapPreset.CELL_SIZE * 0.32


## 返回双方 3 个真实重生点的世界坐标与槽位，顺序为我方 3 个、敌方 3 个。
## 同时附带该重生点当前单位头顶血条上方的名字锚点，供准备交互层把名字放在血量上面。
func get_spawn_marker_data() -> Array[Dictionary]:
	var markers: Array[Dictionary] = []
	if own_goal_spawn == null or enemy_goal_spawn == null:
		return markers
	var own_spawns: Array[Marker2D] = [own_goal_spawn, own_forward_top_spawn, own_forward_bottom_spawn]
	var enemy_spawns: Array[Marker2D] = [enemy_goal_spawn, enemy_forward_top_spawn, enemy_forward_bottom_spawn]
	var radius := get_spawn_marker_world_radius()
	for slot in range(own_spawns.size()):
		markers.append(_make_spawn_marker(true, slot, own_spawns[slot], radius))
	for slot in range(enemy_spawns.size()):
		markers.append(_make_spawn_marker(false, slot, enemy_spawns[slot], radius))
	return markers


## 构造单个重生点标记：有单位时名字锚点位于头顶血条上方，空位退回重生点地面中心。
func _make_spawn_marker(is_own: bool, slot: int, spawn: Marker2D, radius: float) -> Dictionary:
	var world_position := spawn.global_position
	var unit := _spawn_display_unit(spawn, is_own, slot)
	var marker := {
		"is_own": is_own,
		"slot": slot,
		"world_position": world_position,
		"world_radius": radius,
		"has_unit": unit != null,
		"name_anchor_plane_position": world_position,
		"name_anchor_visual_height": 0.0,
	}
	if unit != null:
		marker["name_anchor_plane_position"] = world_position + Vector2(unit.health_bar_offset.x, 0.0)
		marker["name_anchor_visual_height"] = _spawn_name_anchor_height(unit)
	return marker


## 准备阶段某个重生点上当前显示的单位；拖动落点临时模型优先于被它隐藏的原单位。
func _spawn_display_unit(spawn: Marker2D, is_own: bool, slot: int) -> Unit:
	if (
		is_own
		and _preview_drop_ghost != null
		and is_instance_valid(_preview_drop_ghost)
		and _preview_drop_ghost_slot == slot
	):
		return _preview_drop_ghost
	for unit in _units:
		if unit != null and is_instance_valid(unit) and _unit_spawns.get(unit) == spawn:
			return unit
	return null


## 重生点角色名字锚点相对地面的视觉高度（逻辑视觉单位）：位于单位视觉本体与头顶血条上沿之上。
func _spawn_name_anchor_height(unit: Unit) -> float:
	var radius_world := maxf(unit.get_body_radius(), 0.0) * logic_to_world_scale
	var vertical_scale := maxf(vertical_offset_scale, 0.0001)
	var capsule_height := maxf(50.0, radius_world * 2.0 / vertical_scale)
	if _perspective_view != null and is_instance_valid(_perspective_view):
		capsule_height = _perspective_view.get_unit_visual_logical_height_for_radius(radius_world)
	# 血条高度按逻辑像素绘制，换算成同一视觉高度单位后再叠到胶囊体上方。
	var bar_height_visual := maxf(unit.health_bar_size.y, 0.0) * logic_to_world_scale / vertical_scale
	return (
		capsule_height
		+ bar_height_visual
		+ PitchView.HEALTH_BAR_VERTICAL_GAP
		+ SPAWN_NAME_ABOVE_BAR_GAP
	)


## 返回当前场上真实单位的实时位置与槽位；暂停只读模式下用于点击队员查看详情。
func get_live_unit_marker_data() -> Array[Dictionary]:
	var markers: Array[Dictionary] = []
	for unit in _units:
		if unit == null or not is_instance_valid(unit):
			continue
		var spawn := _unit_spawns.get(unit) as Marker2D
		if spawn == null:
			continue
		var is_own := _own_units.has(unit)
		var slot := _spawn_slot_index(spawn, is_own)
		if slot < 0:
			continue
		markers.append({
			"is_own": is_own,
			"slot": slot,
			"world_position": unit.global_position,
			"world_radius": maxf(unit.get_body_radius(), 1.0),
		})
	return markers


func _spawn_slot_index(spawn: Marker2D, is_own: bool) -> int:
	var spawns: Array[Marker2D]
	if is_own:
		spawns = [own_goal_spawn, own_forward_top_spawn, own_forward_bottom_spawn]
	else:
		spawns = [enemy_goal_spawn, enemy_forward_top_spawn, enemy_forward_bottom_spawn]
	return spawns.find(spawn)


## 准备阶段阵容修改成功后刷新我方预览单位：只重建我方单位，不触碰地形、相机、球与敌方。
func sync_preview_lineup() -> bool:
	if not _flow_preview_mode or _lineup_locked or _match_started:
		return false
	if _run == null or _skill_lab_enabled:
		return false
	clear_preview_drop_ghost()
	var own_spawns: Array[Marker2D] = [own_goal_spawn, own_forward_top_spawn, own_forward_bottom_spawn]
	_clear_own_units()
	_spawn_lineup_units(own_spawns)
	_setup_ai_teams()
	_restore_preview_iteration_order()
	_freeze_preview_units()
	team_list.show_members(_own_units)
	# 立即同步 3D 表现，让落入位置的队员当帧出现在球场上，不等下一帧或开赛（D-213）。
	_sync_preview_perspective_now()
	return true


## 当前预览取景下，给定体型角色站在某逻辑位置时的屏幕高度（UI 像素；按史莱姆模型或胶囊回退的视觉本体计算）。
## 供准备拖动预览按球场角色同比例缩放；非透视或投影不可用时返回 0（D-213）。
func get_preview_unit_screen_height(plane_position: Vector2, body_scale: float = 1.0) -> float:
	if _projection == null or _perspective_view == null or not _projection.is_perspective_active():
		return 0.0
	var base_radius := 0.0
	for unit in _own_units:
		if unit != null and is_instance_valid(unit):
			base_radius = unit.get_body_radius() / maxf(unit.body_scale, 0.01)
			break
	var radius_world := base_radius * maxf(body_scale, 0.01) * logic_to_world_scale
	var capsule_visual_height := _perspective_view.get_unit_visual_logical_height_for_radius(radius_world)
	var ground_screen := _projection.plane_to_screen(plane_position)
	var top_screen := _projection.plane_and_height_to_screen(plane_position, capsule_visual_height)
	return maxf(ground_screen.y - top_screen.y, 0.0)


## 拖动悬停有效前锋位时，在球场内以真实 3D 单位显示落点预览（覆盖原槽位单位，不写 RunState，D-213）。
func show_preview_drop_ghost(slot: int, profile: UnitProfile) -> bool:
	if not _flow_preview_mode or _lineup_locked or _match_started:
		return false
	if profile == null or slot <= 0 or slot >= 3:
		clear_preview_drop_ghost()
		return false
	if (
		_preview_drop_ghost != null
		and is_instance_valid(_preview_drop_ghost)
		and _preview_drop_ghost_slot == slot
		and _preview_drop_ghost_profile_id == profile.id
	):
		return true
	clear_preview_drop_ghost()
	var own_spawns: Array[Marker2D] = [own_goal_spawn, own_forward_top_spawn, own_forward_bottom_spawn]
	var spawn := own_spawns[slot]
	if spawn == null:
		return false
	var existing := _own_unit_at_spawn(spawn)
	if existing != null:
		existing.visible = false
		_preview_drop_hidden_unit = existing
	var instance := UNIT_SCENE.instantiate()
	var unit := instance as Unit
	if unit == null:
		instance.free()
		clear_preview_drop_ghost()
		return false
	_apply_profile(unit, profile)
	unit.team = Unit.TEAM_OWN
	unit.terrain_map = _terrain_map
	unit.position = spawn.position
	add_child(unit)
	unit.reset_state()
	unit.facing = Vector2.RIGHT
	unit.set_physics_process(false)
	_preview_drop_ghost = unit
	_preview_drop_ghost_slot = slot
	_preview_drop_ghost_profile_id = profile.id
	_sync_preview_perspective_now()
	return true


## 清除拖动落点的临时 3D 模型并恢复被覆盖的原单位显示。
func clear_preview_drop_ghost() -> void:
	if _preview_drop_hidden_unit != null and is_instance_valid(_preview_drop_hidden_unit):
		_preview_drop_hidden_unit.visible = true
	_preview_drop_hidden_unit = null
	var ghost := _preview_drop_ghost
	_preview_drop_ghost = null
	_preview_drop_ghost_slot = -1
	_preview_drop_ghost_profile_id = &""
	if ghost != null and is_instance_valid(ghost):
		if ghost.get_parent() == self:
			remove_child(ghost)
		ghost.queue_free()
	if _flow_preview_mode and not _match_started:
		_sync_preview_perspective_now()


func _own_unit_at_spawn(spawn: Marker2D) -> Unit:
	for unit in _own_units:
		if unit != null and is_instance_valid(unit) and _unit_spawns.get(unit) == spawn:
			return unit
	return null


func _sync_preview_perspective_now() -> void:
	if not is_inside_tree():
		return
	if _perspective_view != null and is_instance_valid(_perspective_view):
		_perspective_view.sync_now()


## 重建我方单位后恢复“我方在前、敌方在后”的遍历顺序，保持 AI 与控制器的原有顺序语义。
func _restore_preview_iteration_order() -> void:
	var enemies: Array[Unit] = []
	for unit in _units:
		if unit != null and not _own_units.has(unit):
			enemies.append(unit)
	_units.clear()
	_units.append_array(_own_units)
	_units.append_array(enemies)

	var own_controllers: Array[AiController] = []
	var enemy_controllers: Array[AiController] = []
	for controller in _ai_controllers:
		if controller.team == AiController.Team.OWN:
			own_controllers.append(controller)
		else:
			enemy_controllers.append(controller)
	_ai_controllers.clear()
	_ai_controllers.append_array(own_controllers)
	_ai_controllers.append_array(enemy_controllers)


func _clear_own_units() -> void:
	var old_own: Array[Unit] = []
	old_own.assign(_own_units)
	for unit in old_own:
		if unit == null or not is_instance_valid(unit):
			continue
		_units.erase(unit)
		_unit_spawns.erase(unit)
		_unit_roles.erase(unit)
		_unit_homes.erase(unit)
		_unit_profiles.erase(unit)
		_match_stats.erase(unit)
		for index in range(_ai_controllers.size() - 1, -1, -1):
			if _ai_controllers[index].unit == unit:
				_ai_controllers.remove_at(index)
		if unit == player:
			player = null
		if unit.get_parent() == self:
			remove_child(unit)
		unit.queue_free()
	_own_units.clear()
	player = null


func _freeze_preview_units() -> void:
	if ball != null and is_instance_valid(ball):
		ball.velocity = Vector2.ZERO
		ball.set_physics_process(false)
	for unit in _own_units:
		if unit == null or not is_instance_valid(unit):
			continue
		unit.reset_state()
		# 准备阶段的角色预览按队伍相向站位；开局移动后由真实输入/AI 更新朝向。
		_face_opponent(unit)
		unit.set_physics_process(false)


## 锁定阵容并真正开赛：重置本场统计与经验起始快照，冻结站位后只启动一次开场倒计时与推近。
func start_match_from_preview() -> bool:
	if not _flow_preview_mode or _match_started or _lineup_locked:
		return false
	if _run == null or _skill_lab_enabled:
		return false
	_lineup_locked = true
	_match_started = true
	clear_preview_drop_ghost()
	_prepare_formal_match_state()
	var perspective_from := _switch_perspective_fit_target_keep_pose(_perspective_base_fit_target())
	_is_resetting = true
	_freeze_entities()
	_snap_entities_to_spawns()
	_capture_match_experience_start()
	_reset_match_stats()
	_set_match_hud_visible(true)
	set_physics_process(true)
	_start_countdown()
	_start_camera_transition(
		_base_camera_position,
		_base_camera_zoom,
		get_intro_transition_duration(),
		Tween.TRANS_SINE,
		Tween.EASE_IN_OUT,
		false,
		false,
		Callable(),
		perspective_from)
	return true


func _prepare_formal_match_state() -> void:
	for unit in _units:
		if unit != null and is_instance_valid(unit):
			unit.show_overhead_name = true
	_left_score = 0
	_right_score = 0
	_is_finished = false
	_is_slow_motion = false
	_slow_motion_time_scale = 1.0
	_is_paused = false
	_paused_overview_active = false
	_apply_time_scale()
	_update_scoreboard()
	_reset_overtime()


func _snap_entities_to_spawns() -> void:
	if ball != null and is_instance_valid(ball):
		ball.global_position = ball_spawn.global_position
		ball.velocity = Vector2.ZERO
		ball.clear_trail()
		ball.set_physics_process(false)
	for unit in _units:
		if unit == null or not is_instance_valid(unit):
			continue
		var spawn := _unit_spawns.get(unit) as Marker2D
		if spawn != null:
			unit.global_position = spawn.global_position
		unit.reset_state()
		_face_opponent(unit)
		unit.set_physics_process(false)


func _reset_match_stats() -> void:
	_match_stats.clear()
	for unit in _units:
		if unit == null or not is_instance_valid(unit):
			continue
		_match_stats[unit] = {
			"damage_to_players": 0.0,
			"ball_hits": 0,
			"goal_damage": 0,
		}


## 正式比赛正常进行阶段才允许暂停；开场转场、倒计时、进球演出与结束后均返回 false。
func can_pause() -> bool:
	return (
		_flow_preview_mode
		and _match_started
		and not _is_resetting
		and not _is_finished
		and not _is_slow_motion
		and not _is_paused
		and not _skill_lab_enabled
	)


## 暂停前清理玩家按住输入并隐藏比赛 HUD；不重置任何比赛状态，物理冻结由场景树暂停负责。
func begin_pause_state() -> bool:
	if not can_pause():
		return false
	if player != null and is_instance_valid(player):
		player.cancel_pause_input()
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	_shake_tween = null
	camera.offset = Vector2.ZERO
	if _perspective_view != null:
		_perspective_view.set_director_shake_offset(Vector2.ZERO)
	_set_match_hud_visible(false)
	_is_paused = true
	return true


## 暂停转场：相机从当前取景平滑拉远到赛前概览；补间在场景树暂停期间继续运行。
func play_pause_camera_transition(on_finished: Callable = Callable()) -> void:
	if not _is_paused:
		return
	_refresh_preview_camera_framing()
	_paused_overview_active = true
	var perspective_from := _switch_perspective_fit_target_keep_pose(PerspectiveFitTarget.PREVIEW_AREA)
	var tween := _start_camera_transition(
		_preview_camera_position,
		_preview_camera_zoom,
		pause_camera_transition_duration,
		Tween.TRANS_SINE,
		Tween.EASE_IN_OUT,
		true,
		true,
		on_finished,
		perspective_from)
	if tween != null and tween.is_valid():
		tween.finished.connect(_on_pause_camera_transition_finished)


## 暂停转场补间自然结束时，若期间预览区域变化过，再按最新区域重算概览基线。
func _on_pause_camera_transition_finished() -> void:
	if _pending_perspective_baseline_sync and _paused_overview_active:
		_sync_perspective_framing_baseline()


## 继续转场：比赛 HUD 恢复，相机从赛前概览平滑回到正常取景；不播放倒计时。
func resume_from_pause(on_finished: Callable = Callable()) -> void:
	if not _is_paused:
		return
	_paused_overview_active = false
	_set_match_hud_visible(true)
	var perspective_from := _switch_perspective_fit_target_keep_pose(_perspective_base_fit_target())
	_start_camera_transition(
		_base_camera_position,
		_base_camera_zoom,
		pause_camera_transition_duration,
		Tween.TRANS_SINE,
		Tween.EASE_IN_OUT,
		true,
		true,
		on_finished,
		perspective_from)


## 转场完成后解除暂停标记；由 flow 在场景树取消暂停时调用。
func finish_resume_from_pause() -> void:
	_is_paused = false


## 按“观察倍率 × 进球慢动作倍率”更新全局时间倍率。
func _apply_time_scale() -> void:
	Engine.time_scale = _slow_motion_time_scale * _observation_time_scale


## 作者观察用：返回全部 AI 的只读观测数据快照；观察场按这些字段显示全员与单人数据。
func get_ai_observation_entries() -> Array[Dictionary]:
	var started_us := Time.get_ticks_usec() if _ai_perf != null and _ai_perf.enabled else 0
	var entries: Array[Dictionary] = []
	for controller in _ai_controllers:
		var unit := controller.unit
		if unit == null or not is_instance_valid(unit):
			continue
		var skills: Array[Dictionary] = []
		for slot in range(unit.get_skill_slot_count()):
			var skill := unit.get_skill(slot)
			skills.append({
				"slot": slot,
				"id": skill.id if skill != null else &"",
				"name": _debug_skill_name(skill),
				"cooldown_left": unit.get_skill_cooldown_left(slot),
				"active": unit.is_skill_active(slot),
				"charging": unit.is_skill_charging(slot),
				"charge_elapsed": unit.get_skill_charge_elapsed(slot),
				"heat": unit.get_skill_heat(slot),
				"max_heat": unit.get_skill_max_heat(slot),
			})
		entries.append({
			"name": unit.display_name,
			"team": controller.team,
			"role": controller.role,
			"primary_chaser": controller.is_primary_chaser,
			"target_position": controller.target_position,
			"path": controller.get_path_debug(),
			"state": controller.debug_state,
			"skill_state": controller.debug_skill_state,
			"skill_decision": controller.debug_skill_decision,
			"skill_action": controller.debug_skill_action,
			"decision_temperature": controller.debug_decision_temperature,
			"intent_hold_left": controller.get_intent_hold_left(),
			"intent_purpose": controller.get_intent_purpose(),
			"retaliation_left": controller.get_retaliation_time_left(),
			"opponent_seed": _opponent_seed,
			"abilities": {
				"reaction_speed": controller.ability_reaction_speed,
				"observation": controller.ability_observation,
				"decision": controller.ability_decision,
				"execution_stability": controller.ability_execution_stability,
			},
			"ability_modifiers": {
				"opponent_seed": controller.ability_opponent_seed,
				"seed_modifier": controller.get_ability_seed_modifier_dict(),
				"individual_offset": controller.get_ability_individual_offset_dict(),
			},
			"ability_effects": {
				"personal_reaction_delay": controller.get_personal_reaction_delay(),
				"prediction_error": controller.prediction_error,
				"aim_error_radians": controller.aim_error_radians,
				"contact_error_scale": controller.get_contact_error_scale(),
				"decision_error_sigma": controller.get_decision_error_sigma(),
			},
			"decision_estimate": {
				"sigma": controller.get_decision_error_sigma(),
				"error_ratio": controller.debug_decision_error_ratio,
				"base_score": controller.debug_decision_base_score,
				"estimated_score": controller.debug_decision_estimated_score,
				"weighted_score": controller.debug_decision_weighted_score,
			},
			"personality": {
				"aggression": controller.personality_aggression,
				"showmanship": controller.personality_showmanship,
				"teamwork": controller.personality_teamwork,
				"composure": controller.personality_composure,
				"initiative": controller.personality_initiative,
			},
			"attributes": {
				"health": unit.get_health(),
				"max_health": unit.max_health,
				"move_speed": unit.move_speed,
				"attack_power": unit.attack_power,
				"body_scale": unit.body_scale,
				"strike_cooldown": unit.strike_cooldown,
				"strike_cooldown_left": unit.get_strike_cooldown_left(),
				"body_radius": unit.get_body_radius(),
				"attack_radius": unit.get_attack_radius(),
			},
			"flags": {
				"stunned": unit.is_stunned(),
				"imbalanced": unit.is_imbalanced(),
				"action_locked": unit.is_action_locked(),
				"skill_use_blocked": unit.is_skill_use_locked(),
				"invulnerable": unit.is_invulnerable(),
				"rocket_charge_active": unit.is_rocket_charge_active(),
				"strike_ready": unit.get_strike_cooldown_left() <= 0.0,
				"strike_locked": unit.is_strike_locked(),
				"can_strike_normal": unit.get_strike_cooldown_left() <= 0.0 and not unit.is_strike_locked(),
				"ball_in_range": unit.has_ball_in_attack_range(),
			},
			"skills": skills,
		})
	if started_us > 0:
		_ai_perf.record_external("observation_entries", Time.get_ticks_usec() - started_us)
	return entries


## 作者观察用：按 get_ai_observation_entries() 的同一序号，把一名 AI 的性格五轴临时改到当前控制器。
## 只影响本次观察场这具控制器，不写回角色模板、个体快照或正式数据；重开或应用配置后按模板重新生成。
func set_ai_observation_personality(
	index: int, aggression: float, showmanship: float, teamwork: float,
	composure: float, initiative: float
) -> bool:
	var observation_index := 0
	for controller in _ai_controllers:
		if controller.unit == null or not is_instance_valid(controller.unit):
			continue
		if observation_index == index:
			controller.configure_personality(
				aggression, showmanship, teamwork, composure, initiative)
			return true
		observation_index += 1
	return false


## 作者观察用：返回带技能栏位的 AI 当前决策文本（只读）；没有时返回提示行。
func get_ai_skill_observation_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	for controller in _ai_controllers:
		if not _controller_has_skill(controller):
			continue
		var team_text := "我" if controller.team == AiController.Team.OWN else "敌"
		var role_text := "门将" if controller.role == AiController.Role.GOALKEEPER else "前锋"
		var primary_text := " · 主追" if controller.is_primary_chaser else ""
		var target := controller.target_position
		lines.append("[%s]%s %s · %s%s · 目标(%.0f, %.0f)" % [
			team_text, role_text, controller.unit.display_name,
			controller.debug_state, primary_text, target.x, target.y])
		var action_text := ""
		if not controller.debug_skill_action.is_empty():
			action_text = " · 上次 %s" % controller.debug_skill_action
		lines.append("    技能 %s%s" % [controller.debug_skill_state, action_text])
		var decision_text := controller.debug_skill_decision
		if decision_text.is_empty():
			decision_text = "—"
		lines.append("    判断 %s" % decision_text)
		lines.append("    %s" % controller.get_personality_debug_text())
		lines.append("    %s" % controller.get_ability_debug_text())
	if lines.is_empty():
		lines.append("当前没有带技能的 AI。")
	return lines


## 作者观察用：返回最近的 AI 技能决策事件副本。
func get_ai_skill_events() -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	events.assign(_ai_skill_events)
	return events


## 该 AI 是否装备了至少一个技能栏位。
func _controller_has_skill(controller: AiController) -> bool:
	if controller.unit == null:
		return false
	for slot in range(controller.unit.get_skill_slot_count()):
		if controller.unit.get_skill(slot) != null:
			return true
	return false


## 收集本帧各 AI 控制器产生的技能决策事件，并只保留最近若干条。
func _collect_ai_skill_events() -> void:
	for controller in _ai_controllers:
		for event in controller.take_skill_events():
			_ai_skill_events.append(event)
	while _ai_skill_events.size() > AI_SKILL_EVENT_LIMIT:
		_ai_skill_events.pop_front()


## 每场比赛开场：球与角色已生成在各自重生点，冻结后直接进入开球倒计时，同时镜头由远拉近。
func _start_initial_kickoff() -> void:
	_is_resetting = true
	_freeze_entities()
	_start_countdown()
	_play_intro_zoom()


## 仅直接打开球场、AI 观察场等非正式预览流程使用：倒计时期间镜头从 intro_zoom_start 平滑过渡到正常取景。
func _play_intro_zoom() -> void:
	camera.position = _base_camera_position
	camera.zoom = _base_camera_zoom * intro_zoom_start
	var tween := _create_camera_tween()
	tween.set_parallel(true)
	var duration := COUNTDOWN_START * countdown_step
	tween.tween_property(camera, "zoom", _base_camera_zoom, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if _perspective_view != null:
		_perspective_view.set_director_framing(Vector2.ZERO, intro_zoom_start)
		tween.tween_method(
			Callable(_perspective_view, "set_director_zoom_factor"),
			intro_zoom_start,
			1.0,
			duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## 开赛/开球前双方相向站位：我方在左半场朝右面向敌方，敌方在右半场朝左面向我方。
func _face_opponent(unit: Unit) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	unit.facing = Vector2.RIGHT if unit.team == Unit.TEAM_OWN else Vector2.LEFT


## 冻结球与所有单位：停止物理处理并清空运动状态，开球回位与倒计时期间使用。
func _freeze_entities() -> void:
	ball.velocity = Vector2.ZERO
	ball.set_physics_process(false)

	for unit in _units:
		unit.reset_state()
		_face_opponent(unit)
		unit.set_physics_process(false)
	_clear_skill_effects()
	_reset_ai_state()


## 清理本场的临时技能效果：飞弹与屏障消失，重拳前摇等由 Unit.reset_state() 取消。
func _clear_skill_effects() -> void:
	for effect in get_tree().get_nodes_in_group(SKILL_EFFECT_GROUP):
		if not is_instance_valid(effect) or not is_ancestor_of(effect):
			continue
		if effect.has_method("dismiss"):
			effect.call("dismiss")
		else:
			effect.queue_free()


## 由流程层在挂载球场前调用，传入本轮 Run；玩家与队友按 roster 生成。
func configure_run(run: RunState) -> void:
	_run = run


## 由流程层在挂载球场前调用，传入当前场地图预设。
func configure_map(map_preset: MapPreset) -> void:
	_map_preset = map_preset


## 由流程层在挂载球场前调用，传入当前场对手预设队伍；未调用时按调试方式逐个随机抽取。
func configure_opponent_team(team: TeamPreset) -> void:
	_opponent_team = team


## 由流程层在挂载球场前调用，传入当前赛事对手种子；0 表示无赛事来源，敌方与观察场使用中性默认。
func configure_opponent_seed(seed_number: int) -> void:
	_opponent_seed = maxi(seed_number, 0)


## 作者观察用：传入观察场我方预设队伍；非空时按槽位顺序生成玩家位与前场队友，不使用 Run。
## 正式流程不调用；玩家位仍生成 Player 场景，只是由 ai_control_player 关闭键鼠输入。
func configure_observation_own_team(team: TeamPreset) -> void:
	_observation_own_team = team


## 基地训练场用：挂载前调用，传入 Run 以使用玩家本人当前的养成数据。
## 训练场默认使用基础球场（standard），只生成玩家本人与球；不计分、不加时、不结束比赛，
## 也不写入 Run 经验与战绩；进球后自动回到初始位置。正式比赛不调用。
func configure_training_ground(run: RunState) -> void:
	_training_ground_enabled = true
	_run = run
	ai_enabled = false
	ai_control_player = false
	debug_cheats_enabled = false
	if _map_preset == null and MAP_TABLE != null:
		_map_preset = MAP_TABLE.get_by_id(TRAINING_GROUND_MAP_ID)


## 基地训练场用：切换无限冷却（玩家普通击打与两个技能栏位无冷却）；仅训练场模式生效，不改 Run 与其他单位。
func set_training_ground_infinite_cooldown(enabled: bool) -> void:
	if not _training_ground_enabled:
		return
	_training_ground_infinite_cooldown = enabled
	if player != null and is_instance_valid(player):
		player.debug_zero_cooldown = enabled


## 作者技能试验场用：挂载前调用，声明施放者角色与靶子开关。
## 试验场不启动开球、计分与 AI 行动；沿用同一套 Unit / Skill / 地形规则与正式数值，正式流程不调用。
func configure_skill_lab(
	caster_character_id: StringName,
	enemy_enabled: bool = true,
	teammate_enabled: bool = true
) -> void:
	_skill_lab_enabled = true
	_skill_lab_caster_id = caster_character_id
	_skill_lab_enemy_enabled = enemy_enabled
	_skill_lab_teammate_enabled = teammate_enabled
	ai_enabled = false
	ai_control_player = false
	debug_cheats_enabled = false
	if is_node_ready() and overtime_timer != null:
		overtime_timer.visible = false
	if _map_preset == null and MAP_TABLE != null:
		_map_preset = MAP_TABLE.get_by_id(&"standard")


## 作者技能试验场用：返回本场试验单位（施放者与启用的靶子）的副本。
func get_skill_lab_units() -> Array[Unit]:
	var result: Array[Unit] = []
	if _skill_lab_enabled:
		result.assign(_units)
	return result


## 作者技能试验场用：设置单位或球的重置站位并立即移动；球同时停下并清除拖尾。
## target 必须是本场试验单位或球；不改变生命、冷却或技能选择。
func set_skill_lab_home(target: Node2D, world_position: Vector2) -> void:
	if not _skill_lab_enabled or target == null:
		return
	if target == ball:
		_skill_lab_ball_home = world_position
		ball.global_position = world_position
		ball.velocity = Vector2.ZERO
		ball.clear_trail()
		return
	if target is Unit and _units.has(target):
		_skill_lab_homes[target] = world_position
		(target as Unit).global_position = world_position


## 作者技能试验场用：清除临时效果与全部临时状态，恢复满血与球门生命；靶子与球回到各自站位，施放者保留当前位置，
## 并清空两个技能栏位的冷却、热量与生效标记；不改变已装备的技能。正式流程不调用。
func reset_skill_lab() -> void:
	if not _skill_lab_enabled:
		return
	_clear_skill_effects()
	for unit in _units:
		if unit == null or not is_instance_valid(unit):
			continue
		unit.reset_state()
		unit.reset_health()
		# 以“替换为同一技能”复用现有调试规则：清空该栏位冷却、热量、生效标记与该栏位旧效果。
		for slot in range(unit.get_skill_slot_count()):
			unit.replace_skill_slot(slot, unit.get_skill(slot))
		# 施放者只复位状态与数值，不搬回站位；靶子与球回到各自站位。
		if unit != player and _skill_lab_homes.has(unit):
			unit.global_position = _skill_lab_homes[unit]
	if ball != null:
		ball.global_position = _skill_lab_ball_home
		ball.velocity = Vector2.ZERO
		ball.clear_trail()
		ball.clear_statuses()
		ball.clear_last_attacker()
	_ball_last_attacker = null
	_ball_last_kicker = null
	_ball_event_id = 0
	_ball_last_direction = Vector2.ZERO
	_ball_unstable_time_left = 0.0
	if left_goal != null:
		left_goal.reset_health()
	if right_goal != null:
		right_goal.reset_health()


## 作者技能试验场用：球门每次被击中后立即恢复满血与碰撞，使命中照常反弹且不触发计分、破门与进球演出。
func _on_skill_lab_goal_hit(_by_ball: bool, _attacker: Unit, goal: Goal) -> void:
	if goal != null:
		goal.reset_health()


## 根据当前地图预设构建外围墙/内部墙/屏障、场地尺寸、球门与重生点。
func _setup_map_terrain() -> void:
	var selected_map := _map_preset
	if selected_map == null and MAP_TABLE != null:
		selected_map = MAP_TABLE.get_by_id(FALLBACK_MAP_ID)
	_active_map = selected_map

	if selected_map != null:
		var grid_size := Vector2i(maxi(selected_map.width_cells, 1), maxi(selected_map.height_cells, 1))
		var field_size := Vector2(grid_size) * MapPreset.CELL_SIZE
		field_bounds = Rect2(-field_size * 0.5, field_size)

	_clear_legacy_walls()
	_apply_map_geometry()

	_map_terrain = MapTerrain.new()
	_map_terrain.name = "MapTerrain"
	_map_terrain.field_bounds = field_bounds
	_map_terrain.map_preset = selected_map
	add_child(_map_terrain)
	if _perspective_view != null:
		_perspective_view.set_map_terrain(_map_terrain)

	_terrain_map = TerrainMap.new(selected_map, field_bounds)


## 旧场景里的 15×9 外墙 TileMapLayer 已由 MapTerrain 按当前地图尺寸重建，清掉旧格子避免残留碰撞。
func _clear_legacy_walls() -> void:
	var legacy_walls := get_node_or_null("Walls") as TileMapLayer
	if legacy_walls == null:
		return
	for cell in legacy_walls.get_used_cells():
		legacy_walls.erase_cell(cell)
	legacy_walls.visible = false


## 球门、球重生点与双方重生点跟随当前场地尺寸与中心位置。
func _apply_map_geometry() -> void:
	var half_width := field_bounds.size.x * 0.5
	var half_height := field_bounds.size.y * 0.5
	var goal_length_cells := MapPreset.GOAL_OPENING_CELLS
	var goal_health := MapPreset.GOAL_DEFAULT_HEALTH
	var left_goal_center_offset := 0.0
	var right_goal_center_offset := 0.0
	if _active_map != null:
		goal_length_cells = _active_map.get_goal_length_cells()
		goal_health = _active_map.get_goal_health()
		left_goal_center_offset = _active_map.get_goal_center_offset()
		right_goal_center_offset = _active_map.get_right_goal_center_offset()

	var goal_base_y := field_bounds.position.y + half_height
	left_goal.position = Vector2(
		field_bounds.position.x - GOAL_OUTSET,
		goal_base_y + left_goal_center_offset
	)
	right_goal.position = Vector2(
		field_bounds.end.x + GOAL_OUTSET,
		goal_base_y + right_goal_center_offset
	)
	var goal_length_px := float(goal_length_cells) * MapPreset.CELL_SIZE
	left_goal.configure(goal_health, goal_length_px)
	right_goal.configure(goal_health, goal_length_px)

	_rebuild_ball_spawn_positions()
	_choose_ball_spawn()

	var forward_x := half_width * FORWARD_SPAWN_X_FRACTION
	var forward_y := half_height * FORWARD_SPAWN_Y_FRACTION
	var default_own: Array[Vector2] = [
		Vector2(-half_width * KEEPER_SPAWN_X_FRACTION, 0.0),
		Vector2(-forward_x, -forward_y),
		Vector2(-forward_x, forward_y),
	]
	var default_enemy: Array[Vector2] = [
		Vector2(half_width * KEEPER_SPAWN_X_FRACTION, 0.0),
		Vector2(forward_x, -forward_y),
		Vector2(forward_x, forward_y),
	]

	var own_positions := _merge_character_spawn_positions(true, default_own)
	var enemy_positions := _merge_character_spawn_positions(false, default_enemy)
	own_goal_spawn.position = own_positions[0]
	own_forward_top_spawn.position = own_positions[1]
	own_forward_bottom_spawn.position = own_positions[2]
	enemy_goal_spawn.position = enemy_positions[0]
	enemy_forward_top_spawn.position = enemy_positions[1]
	enemy_forward_bottom_spawn.position = enemy_positions[2]


## 汇总手动球重生点；没有任何有效手动格时退回场地中心。
func _rebuild_ball_spawn_positions() -> void:
	_ball_spawn_positions.clear()
	if _active_map != null:
		for cell in _active_map.ball_spawn_cells:
			if _is_spawn_cell_in_bounds(cell):
				_ball_spawn_positions.append(_spawn_cell_center(cell))
	if _ball_spawn_positions.is_empty():
		_ball_spawn_positions.append(field_bounds.position + field_bounds.size * 0.5)


## 每次开球随机选择一个球重生点；只有一个时直接使用它。
func _choose_ball_spawn() -> void:
	if _ball_spawn_positions.is_empty():
		_rebuild_ball_spawn_positions()
	var index := 0
	if _ball_spawn_positions.size() > 1:
		index = randi_range(0, _ball_spawn_positions.size() - 1)
	ball_spawn.position = _ball_spawn_positions[index]


## 把某一方的手动重生点填入槽位：门将格填槽位 0，前锋格按排序填入槽位 1、2；
## 左半场给我方、右半场给敌方，缺少的槽位保留默认位置。
func _merge_character_spawn_positions(is_own: bool, defaults: Array[Vector2]) -> Array[Vector2]:
	var positions: Array[Vector2] = []
	positions.assign(defaults)
	if _active_map == null:
		return positions

	var keeper_positions: Array[Vector2] = []
	for cell in _active_map.goalkeeper_spawn_cells:
		if _is_spawn_cell_in_bounds(cell) and _is_own_side_spawn_cell(cell) == is_own:
			keeper_positions.append(_spawn_cell_center(cell))
	var forward_positions: Array[Vector2] = []
	for cell in _active_map.forward_spawn_cells:
		if _is_spawn_cell_in_bounds(cell) and _is_own_side_spawn_cell(cell) == is_own:
			forward_positions.append(_spawn_cell_center(cell))

	if is_own:
		keeper_positions.sort_custom(_compare_own_spawn_positions)
		forward_positions.sort_custom(_compare_own_spawn_positions)
	else:
		keeper_positions.sort_custom(_compare_enemy_spawn_positions)
		forward_positions.sort_custom(_compare_enemy_spawn_positions)

	if not keeper_positions.is_empty():
		positions[0] = keeper_positions[0]
	for index in range(mini(forward_positions.size(), positions.size() - 1)):
		positions[index + 1] = forward_positions[index]
	return positions


## 格子是否位于我方半场（左半场）；奇数宽度的中列为我方，与编辑器一致。
func _is_own_side_spawn_cell(cell: Vector2i) -> bool:
	return cell.x * 2 <= maxi(_active_map.width_cells, 1) - 1


## 我方槽位顺序：靠己方球门（x 小）的优先，其余按从上到下排列。
func _compare_own_spawn_positions(left: Vector2, right: Vector2) -> bool:
	if not is_equal_approx(left.x, right.x):
		return left.x < right.x
	return left.y < right.y


## 敌方槽位顺序：靠敌方球门（x 大）的优先，其余按从上到下排列。
func _compare_enemy_spawn_positions(left: Vector2, right: Vector2) -> bool:
	if not is_equal_approx(left.x, right.x):
		return left.x > right.x
	return left.y < right.y


func _is_spawn_cell_in_bounds(cell: Vector2i) -> bool:
	if _active_map == null:
		return false
	return cell.x >= 0 and cell.y >= 0 and cell.x < _active_map.width_cells and cell.y < _active_map.height_cells


func _spawn_cell_center(cell: Vector2i) -> Vector2:
	return field_bounds.position + (Vector2(cell) + Vector2(0.5, 0.5)) * MapPreset.CELL_SIZE


## 按重生点生成双方：正式流程按 Run 的上场阵容生成我方单位，空位置不生成；
## 观察场按观察用队伍生成，未传入 Run 的调试模式只生成默认玩家本人。
func _spawn_units() -> void:
	if _skill_lab_enabled:
		_spawn_skill_lab_units()
		return
	if _training_ground_enabled:
		# 训练场只有玩家本人与球：不生成队友与敌方。
		player = _spawn_player(own_goal_spawn)
		return
	var own_spawns: Array[Marker2D] = [own_goal_spawn, own_forward_top_spawn, own_forward_bottom_spawn]
	var enemy_spawns: Array[Marker2D] = [enemy_goal_spawn, enemy_forward_top_spawn, enemy_forward_bottom_spawn]

	if _observation_own_team != null:
		player = _spawn_player(own_goal_spawn)
		if player != null:
			_spawn_observation_own_team(own_spawns)
	elif _run != null:
		_spawn_lineup_units(own_spawns)
	else:
		player = _spawn_player(own_goal_spawn)

	_spawn_enemies(enemy_spawns)


## 作者技能试验场：只生成施放者与启用的两个靶子；靶子由 AI 控制器接管但 ai_enabled 已关闭，不会主动行动。
func _spawn_skill_lab_units() -> void:
	if enemy_table == null or enemy_table.characters.is_empty():
		push_error("Pitch：技能试验场缺少角色模板表。")
		return
	var caster_template: CharacterTemplate = null
	if _skill_lab_caster_id != &"":
		caster_template = enemy_table.get_by_id(_skill_lab_caster_id)
	if caster_template == null:
		caster_template = enemy_table.characters[0]
		if _skill_lab_caster_id != &"":
			push_error("Pitch：技能试验场找不到施放者角色 %s，改用 %s。" % [
				String(_skill_lab_caster_id), String(caster_template.id)])
	player = _spawn_player_profile(own_goal_spawn, UnitProfile.from_template(caster_template, true))
	if player != null:
		_skill_lab_homes[player] = player.global_position
	if _skill_lab_enemy_enabled:
		_spawn_skill_lab_dummy(enemy_forward_top_spawn, false)
	if _skill_lab_teammate_enabled:
		_spawn_skill_lab_dummy(own_forward_top_spawn, true)


## 生成一个静止靶子：沿用角色模板数值，名字标成靶子；敌方使用球场敌方配色。
func _spawn_skill_lab_dummy(spawn: Marker2D, is_own: bool) -> void:
	var template: CharacterTemplate = null
	for character in enemy_table.characters:
		if character != null:
			template = character
			break
	if template == null:
		push_error("Pitch：技能试验场缺少可用的角色模板，无法生成靶子。")
		return
	var instance := UNIT_SCENE.instantiate()
	var unit := instance as Unit
	if unit == null:
		instance.free()
		push_error("Pitch：unit_scene 根节点不是 Unit。")
		return
	var profile := UnitProfile.from_template(template, false)
	profile.display_name = "队友靶子" if is_own else "敌方靶子"
	_apply_profile(unit, profile)
	_register_unit(unit, spawn, is_own, profile)
	if not is_own:
		_tint(unit, enemy_color)
	_skill_lab_homes[unit] = unit.global_position


## 正式流程：按 RunState.lineup 的 3 个位置槽位生成我方单位；没有分配队员的位置留空。
## 玩家本人的队员由 Player 场景生成并接受键鼠输入，其余队员由 Unit 场景生成并交给 AI。
func _spawn_lineup_units(own_spawns: Array[Marker2D]) -> void:
	for index in range(mini(_run.lineup.size(), own_spawns.size())):
		var profile := _run.get_lineup_profile(index)
		if profile == null:
			continue
		if profile.is_user:
			var unit := _spawn_player_profile(own_spawns[index], profile)
			if unit != null:
				player = unit
		else:
			_spawn_teammate(own_spawns[index], profile)


## 按队员快照生成玩家本人；位置由传入的槽位重生点决定。
func _spawn_player_profile(spawn: Marker2D, profile: UnitProfile) -> Player:
	var instance := PLAYER_SCENE.instantiate()
	var unit := instance as Player
	if unit == null:
		instance.free()
		push_error("Pitch：player_scene 根节点不是 Player。")
		return null

	_apply_profile(unit, profile)
	_unit_profiles[unit] = profile
	unit.input_enabled = not ai_control_player
	_register_unit(unit, spawn, true, profile)
	return unit


## 玩家本人生成在己方球门前的重生点；优先使用观察用我方队伍，其次套用 Run roster。
func _spawn_player(spawn: Marker2D) -> Player:
	var instance := PLAYER_SCENE.instantiate()
	var unit := instance as Player
	if unit == null:
		instance.free()
		push_error("Pitch：player_scene 根节点不是 Player。")
		return null

	var ai_profile: UnitProfile = null
	if _observation_own_team != null:
		var template := _observation_own_template_for_slot(0)
		if template != null:
			ai_profile = UnitProfile.from_template(template, true)
			_apply_profile(unit, ai_profile)
			_unit_profiles[unit] = ai_profile
	elif _run != null and not _run.roster.is_empty():
		ai_profile = _run.roster[0]
		_apply_profile(unit, ai_profile)
		_unit_profiles[unit] = ai_profile

	unit.input_enabled = not ai_control_player
	_register_unit(unit, spawn, true, ai_profile)
	return unit


## 作者观察用：按我方预设队伍的槽位顺序生成玩家位以外的队友。
func _spawn_observation_own_team(own_spawns: Array[Marker2D]) -> void:
	if _observation_own_team == null:
		return
	for index in range(1, mini(_observation_own_team.character_ids.size(), own_spawns.size())):
		var template := _observation_own_template_for_slot(index)
		if template == null:
			continue
		_spawn_teammate(own_spawns[index], UnitProfile.from_template(template, false))


## 取观察用我方队伍某个槽位的角色模板；角色 id 从角色模板表解析。
func _observation_own_template_for_slot(slot_index: int) -> CharacterTemplate:
	if _observation_own_team == null or enemy_table == null:
		return null
	if slot_index < 0 or slot_index >= _observation_own_team.character_ids.size():
		push_error("Pitch：观察用我方队伍缺少第 %d 个槽位的角色。" % (slot_index + 1))
		return null
	var character_id := _observation_own_team.character_ids[slot_index]
	var template := enemy_table.get_by_id(character_id)
	if template == null:
		push_error("Pitch：观察用我方队伍引用了不存在的角色 %s。" % String(character_id))
	return template


## 队友生成在前场重生点，角色与数值由准备阶段的 roster 决定。
func _spawn_teammate(spawn: Marker2D, profile: UnitProfile) -> void:
	var instance := UNIT_SCENE.instantiate()
	var unit := instance as Unit
	if unit == null:
		instance.free()
		push_error("Pitch：unit_scene 根节点不是 Unit。")
		return

	_apply_profile(unit, profile)
	_unit_profiles[unit] = profile
	_register_unit(unit, spawn, true, profile)


## 敌方 3 个重生点按当前场预设队伍的角色顺序生成单位；未传入预设队伍时逐个随机抽取。
func _spawn_enemies(spawns: Array[Marker2D]) -> void:
	if enemy_table == null or enemy_table.characters.is_empty():
		return

	for index in range(spawns.size()):
		var spawn := spawns[index]
		var template := _enemy_template_for_slot(index)
		if template == null:
			continue

		var instance := UNIT_SCENE.instantiate()
		var unit := instance as Unit
		if unit == null:
			instance.free()
			push_error("Pitch：unit_scene 根节点不是 Unit。")
			return

		# 敌方不在 Run 队伍里，只借用个体快照把模板数值拷到单位上；等级随赛事轮次提高（D-211）。
		var profile := UnitProfile.from_template(template, false)
		profile.set_level(_resolve_enemy_level(index))
		for skill_slot in range(profile.skill_enhancement_levels.size()):
			profile.skill_enhancement_levels[skill_slot] = _resolve_enemy_skill_enhancement(
				index, skill_slot)
		var stat_scale := maxf(ai_enemy_stat_scale, 0.0)
		profile.move_speed *= stat_scale
		profile.attack_power *= stat_scale
		_apply_profile(unit, profile)
		_register_unit(unit, spawn, false, profile)
		_tint(unit, enemy_color)


## 本场敌方等级：正式流程读取当前轮与单位槽位的确定性等级；观察场、技能试验场与无 Run 调试为 1 级（D-224）。
func _resolve_enemy_level(unit_slot: int = 0) -> int:
	if _run != null and _run.tournament != null:
		return _run.tournament.get_current_enemy_level(unit_slot)
	return 1


## 敌方技能以当前单位等级为基准，按 Run 种子、对手种子、单位与栏位确定性波动一级。
## 返回内部强化等级（0 为技能 1 级）；观察场、试验场与无 Run 调试不强化（D-212）。
func _resolve_enemy_skill_enhancement(unit_slot: int, skill_slot: int) -> int:
	if _run == null or _run.tournament == null:
		return 0
	var base_level := _resolve_enemy_level(unit_slot)
	return UnitProfile.get_enemy_skill_enhancement_level(
		_run.run_seed, _opponent_seed, base_level, unit_slot, skill_slot
	)


## 取某个敌方重生点槽位使用的角色模板：预设队伍按槽位顺序取角色；
## 调试模式未传入预设队伍时才按角色模板表逐个随机抽取。
func _enemy_template_for_slot(slot_index: int) -> CharacterTemplate:
	if _opponent_team == null:
		return enemy_table.characters[randi_range(0, enemy_table.characters.size() - 1)]

	if slot_index < 0 or slot_index >= _opponent_team.character_ids.size():
		push_error("Pitch：对手队伍 %s 缺少第 %d 个槽位的角色。" % [String(_opponent_team.id), slot_index + 1])
		return null

	var character_id := _opponent_team.character_ids[slot_index]
	var template := enemy_table.get_by_id(character_id)
	if template == null:
		push_error("Pitch：对手队伍 %s 引用了不存在的角色 %s。" % [String(_opponent_team.id), String(character_id)])
	return template


## 把个体快照的数值写到单位上；必须在 add_child 前调用，保证攻击范围按新值同步。
func _apply_profile(unit: Unit, profile: UnitProfile) -> void:
	unit.display_name = profile.display_name
	unit.tag = profile.tag
	unit.move_speed = profile.move_speed
	unit.attack_power = profile.attack_power
	unit.max_health = profile.max_health
	unit.body_scale = profile.body_scale
	unit.strike_cooldown = profile.strike_cooldown
	unit.configure_trait(profile.trait_config)
	unit.configure_skill_slots(profile.skill_ids, SKILL_TABLE)
	unit.configure_skill_enhancements(profile.skill_enhancement_levels)
	unit.set_level_progress(profile.level, profile.experience, profile.get_experience_to_next_level())


## 把单位挂到球场并记住它对应的重生点；位置用局部坐标，与重生点同属球场。
func _register_unit(
	unit: Unit, spawn: Marker2D, is_own: bool = false, profile: UnitProfile = null
) -> void:
	unit.position = spawn.position
	unit.team = Unit.TEAM_OWN if is_own else Unit.TEAM_ENEMY
	# 生成时的初始朝向：我方朝右面向敌方，敌方朝左面向我方。
	unit.facing = Vector2.RIGHT if is_own else Vector2.LEFT
	unit.terrain_map = _terrain_map
	add_child(unit)
	# 在准备阶段预热该体型的导航网格，避免首次被挡步行查询在 AI 帧内触发整图节点状态计算。
	if _terrain_map != null:
		_terrain_map.prewarm_nav(unit.get_body_radius())
	_match_stats[unit] = {
		"damage_to_players": 0.0,
		"ball_hits": 0,
		"goal_damage": 0,
	}
	unit.struck.connect(_on_unit_struck)
	unit.strike_grace_hit.connect(_on_unit_strike_grace_hit)
	unit.damaged.connect(_on_unit_damaged)
	unit.rocket_charge_wall_hit.connect(_on_rocket_charge_wall_hit)
	_units.append(unit)
	if is_own:
		_own_units.append(unit)
	_unit_spawns[unit] = spawn
	_unit_roles[unit] = AiController.Role.GOALKEEPER if spawn == own_goal_spawn or spawn == enemy_goal_spawn else AiController.Role.FORWARD
	_unit_homes[unit] = spawn.position

	# 玩家默认由输入驱动；作者观察模式开启 ai_control_player 时也挂 AI 控制器，其余单位按重生点槽位挂接职责。
	if not (unit is Player) or ai_control_player:
		var controller := AiController.new()
		controller.unit = unit
		controller.team = AiController.Team.OWN if is_own else AiController.Team.ENEMY
		controller.role = AiController.Role.GOALKEEPER if spawn == own_goal_spawn or spawn == enemy_goal_spawn else AiController.Role.FORWARD
		controller.home_position = spawn.position
		if profile != null:
			controller.configure_personality(
				profile.ai_aggression, profile.ai_showmanship,
				profile.ai_teamwork, profile.ai_composure, profile.ai_initiative)
		_ai_controllers.append(controller)


## 记录一次真正踢中球的动作；AI 在下一帧按各自反应延迟响应新的球路，踢球者本人除外。
func _on_unit_struck(striker: Unit, hit_ball: bool) -> void:
	if not hit_ball:
		return
	_ball_event_id += 1
	_ball_last_kicker = striker
	# 只有普通击打命中球才给 +5 经验；技能命中球不获得经验（D-071、D-179）。
	_award_unit_experience(striker, 5)


## 玩家普攻在宽容窗口内延迟命中：与按下当帧命中走同一份击球结算（事件计数、最后踢球者、经验），不重复发 struck。
func _on_unit_strike_grace_hit(striker: Unit) -> void:
	_on_unit_struck(striker, true)


## 任何攻击（击打或技能）命中球时调用：只记录最后攻击者，供球门命中时结算 +50 经验（D-070、D-071、D-179）。
func _on_ball_attacked(attacker: Node) -> void:
	var unit := attacker as Unit
	if unit == null:
		return
	unit.notify_ball_attacked()
	_ball_last_attacker = unit
	if _match_stats.has(unit):
		var stats: Dictionary = _match_stats[unit]
		stats["ball_hits"] = int(stats.get("ball_hits", 0)) + 1


## 记录本场对球员造成的实际扣血；炮台、球门与无来源扣血不经过本信号。
func _on_unit_damaged(amount: float, source: Unit) -> void:
	if amount <= 0.0 or source == null or not is_instance_valid(source):
		return
	if not _match_stats.has(source):
		return
	var stats: Dictionary = _match_stats[source]
	stats["damage_to_players"] = float(stats.get("damage_to_players", 0.0)) + amount


## 给指定我方单位的 Run 个体增加经验；敌方、观察场与未映射单位不累积（D-070）。
func _award_unit_experience(unit: Unit, amount: int) -> void:
	if _training_ground_enabled or _run == null or unit == null or amount <= 0 or not is_instance_valid(unit):
		return
	var profile: UnitProfile = _unit_profiles.get(unit)
	if profile == null or not _run.roster.has(profile):
		return
	_gain_profile_experience(profile, amount)


## 我方进球时给 Run 队伍全体成员增加经验（D-070）。
func _award_team_experience(amount: int) -> void:
	if _training_ground_enabled or _run == null or amount <= 0:
		return
	for profile in _run.roster:
		_gain_profile_experience(profile, amount)


## 记录本场开始时队伍各队员的等级，并清空本场经验累计。
func _capture_match_experience_start() -> void:
	_match_start_levels.clear()
	_match_experience_gained.clear()
	if _run == null:
		return
	for profile in _run.roster:
		if profile != null:
			_match_start_levels[profile] = profile.level


## 给 Run 个体增加经验，并把等级与经验进度同步到场上对应单位。
func _gain_profile_experience(profile: UnitProfile, amount: int) -> void:
	if profile == null or amount <= 0:
		return
	profile.gain_experience(amount)
	_match_experience_gained[profile] = int(_match_experience_gained.get(profile, 0)) + amount
	for unit in _unit_profiles:
		if _unit_profiles[unit] != profile or not is_instance_valid(unit):
			continue
		unit.set_level_progress(profile.level, profile.experience, profile.get_experience_to_next_level())


## 本场结算摘要：按 Run 队伍顺序返回每名队员的本场过程经验、等级与当前经验进度。
## 经验只累加不自动升级，因此 level_before 与 level_after 相同、levels_gained 为 0（D-179）。
## 由 flow 在收到 match_finished 后、释放球场前读取；未传入 Run 时返回空数组。
func get_match_experience_summary() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	if _run == null:
		return entries
	for profile in _run.roster:
		if profile == null:
			continue
		var level_before := int(_match_start_levels.get(profile, profile.level))
		entries.append({
			"display_name": profile.display_name,
			"is_user": profile.is_user,
			"experience_gained": int(_match_experience_gained.get(profile, 0)),
			"level_before": level_before,
			"level_after": profile.level,
			"levels_gained": profile.level - level_before,
			"experience_after": profile.experience,
			"experience_to_next_level": profile.get_experience_to_next_level(),
		})
	return entries


## 本场比分：x 为我方（左门）得分，y 为对手（右门）得分。
func get_match_score() -> Vector2i:
	return Vector2i(_left_score, _right_score)


## 本场选手数据摘要：按我方、对手的出场顺序返回全部上场球员的三项统计与 MVP 标记。
## 由 flow 在收到 match_finished 后、释放球场前读取。
func get_match_player_stats() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var ordered_units: Array[Unit] = []
	ordered_units.append_array(_own_units)
	for unit in _units:
		if unit.team == Unit.TEAM_ENEMY:
			ordered_units.append(unit)
	for unit in ordered_units:
		if unit == null or not is_instance_valid(unit) or not _match_stats.has(unit):
			continue
		var stats: Dictionary = _match_stats[unit]
		var own_profile: UnitProfile = _unit_profiles.get(unit) if unit.team == Unit.TEAM_OWN else null
		var display_name := unit.display_name.strip_edges()
		if display_name.is_empty():
			display_name = "球员"
		entries.append({
			"display_name": display_name,
			"profile_id": own_profile.id if own_profile != null else &"",
			"is_own": unit.team == Unit.TEAM_OWN,
			"is_user": unit is Player,
			"damage_to_players": float(stats.get("damage_to_players", 0.0)),
			"ball_hits": int(stats.get("ball_hits", 0)),
			"goal_damage": int(stats.get("goal_damage", 0)),
			"is_mvp": false,
		})
	var mvp_index := _pick_mvp_index(entries)
	if mvp_index >= 0:
		entries[mvp_index]["is_mvp"] = true
	return entries


## 从胜方（平局时从全体）选出 MVP；全为零时按出场顺序取第一人。
func _pick_mvp_index(entries: Array[Dictionary]) -> int:
	if entries.is_empty():
		return -1
	var winner_team := -1
	if _left_score > _right_score:
		winner_team = Unit.TEAM_OWN
	elif _right_score > _left_score:
		winner_team = Unit.TEAM_ENEMY
	var best_index := -1
	for index in range(entries.size()):
		if winner_team >= 0:
			var entry_team := Unit.TEAM_OWN if bool(entries[index].get("is_own", false)) else Unit.TEAM_ENEMY
			if entry_team != winner_team:
				continue
		if best_index < 0 or _is_better_mvp_entry(entries[index], entries[best_index]):
			best_index = index
	return best_index


## 依次比较破门数、对人伤害与击球数；都相同时保留先出现（出场顺序靠前）的球员。
func _is_better_mvp_entry(candidate: Dictionary, current: Dictionary) -> bool:
	var candidate_goal := int(candidate.get("goal_damage", 0))
	var current_goal := int(current.get("goal_damage", 0))
	if candidate_goal != current_goal:
		return candidate_goal > current_goal
	var candidate_damage := float(candidate.get("damage_to_players", 0.0))
	var current_damage := float(current.get("damage_to_players", 0.0))
	if not is_equal_approx(candidate_damage, current_damage):
		return candidate_damage > current_damage
	var candidate_hits := int(candidate.get("ball_hits", 0))
	var current_hits := int(current.get("ball_hits", 0))
	if candidate_hits != current_hits:
		return candidate_hits > current_hits
	return false


## 用占位颜色区分敌我：身体与头顶血条一起改色，并同步闪白恢复的目标色。
func _tint(unit: Unit, color: Color) -> void:
	unit.set_body_color(color)
	unit.health_bar_color = color


func _on_goal_depleted(goal: Goal) -> void:
	if _is_resetting or _is_finished or _is_paused:
		return

	if _training_ground_enabled:
		# 训练场无比分与胜负：球门被击破后只播进球演出并自动归位。
		if goal == left_goal or goal == right_goal:
			_start_goal_reaction(goal, false)
		return

	if goal == left_goal:
		_right_score += 1
	elif goal == right_goal:
		_left_score += 1
	else:
		return

	_update_scoreboard()

	# 我方（左方）攻破右侧球门时，全队获得 +100 经验（D-070、D-179）。
	if goal == right_goal:
		_award_team_experience(100)

	var is_final_goal := _left_score >= score_to_win or _right_score >= score_to_win
	_start_goal_reaction(goal, is_final_goal)


## 球门命中时同步结算：球撞门给最后攻击球的我方单位 +50 经验（D-070、D-179），
## 并给攻击对方球门的球员记录 1 点破门数据（D-114）。
func _on_goal_hit_scoring(by_ball: bool, attacker: Unit, goal: Goal) -> void:
	if _training_ground_enabled or _is_finished or _is_paused:
		return
	var credited := attacker
	if by_ball:
		credited = _ball_last_attacker
		_award_unit_experience(_ball_last_attacker, 50)
	if credited == null or not is_instance_valid(credited) or not _match_stats.has(credited):
		return
	var goal_team := Unit.TEAM_OWN
	if goal == right_goal:
		goal_team = Unit.TEAM_ENEMY
	elif goal != left_goal:
		return
	# 只有对对方球门造成的伤害才计为破门；攻击本方球门不计。
	if credited.team == goal_team:
		return
	var stats: Dictionary = _match_stats[credited]
	stats["goal_damage"] = int(stats.get("goal_damage", 0)) + 1


## 球门每次被球或火箭冲撞带人击中（包括未击破的命中）：播放镜头震动。
func _on_goal_hit(_by_ball: bool, _attacker: Unit) -> void:
	if _is_finished or _is_paused:
		return
	_play_camera_shake()


## 火箭冲撞顶着目标撞墙或自己撞墙时播放镜头震动；带不带目标都会触发。
func _on_rocket_charge_wall_hit(_striker: Unit, _carried_target: bool) -> void:
	if _is_finished or _is_paused:
		return
	_play_camera_shake()


func _play_camera_shake() -> void:
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()

	camera.offset = Vector2.ZERO
	if _perspective_view != null:
		_perspective_view.set_director_shake_offset(Vector2.ZERO)
	_shake_tween = create_tween()
	_shake_tween.set_ignore_time_scale(true)
	_shake_tween.tween_method(_apply_shake_offset, 0.0, 1.0, goal_hit_shake_duration)


## 按进度生成逐渐衰减的镜头随机偏移；进度到 1 时偏移归零。
func _apply_shake_offset(progress: float) -> void:
	var decay := 1.0 - progress
	var offset := Vector2(sin(progress * 80.0), cos(progress * 63.0)) * goal_hit_shake_strength * decay
	camera.offset = offset
	if _perspective_view != null:
		_perspective_view.set_director_shake_offset(offset)


## 进球：不冻结场内物体，球与所有单位继续按缩放后的时间运动，同时把镜头推向球门；终局球在慢动作结束后直接结束比赛。
func _start_goal_reaction(goal: Goal, finish_match_after_slow_motion: bool = false) -> void:
	_is_resetting = true
	_goal_sequence_active = true
	_reset_overtime()
	_hide_countdown()

	if _countdown_tween != null and _countdown_tween.is_valid():
		_countdown_tween.kill()

	_is_slow_motion = true
	_slow_motion_time_scale = goal_slow_motion_scale_start
	_apply_time_scale()

	var tween := _create_camera_tween(false, true)
	tween.set_parallel(true)
	tween.tween_property(camera, "position", goal.position, goal_slow_motion_duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(camera, "zoom", _base_camera_zoom * goal_camera_zoom, goal_slow_motion_duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if _perspective_view != null:
		var director := _perspective_view.get_director_state()
		var fit_pose := _perspective_view.get_fit_pose()
		var base_focus_plane: Vector2 = fit_pose.get("focus_plane", Vector2.ZERO)
		var start_focus_offset: Vector2 = director.get("focus_offset", Vector2.ZERO)
		var start_zoom_factor := float(director.get("zoom_factor", 1.0))
		tween.tween_method(
			Callable(_perspective_view, "set_director_focus_offset"),
			start_focus_offset,
			goal.position - base_focus_plane,
			goal_slow_motion_duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tween.tween_method(
			Callable(_perspective_view, "set_director_zoom_factor"),
			start_zoom_factor,
			goal_camera_zoom,
			goal_slow_motion_duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_method(_apply_slow_motion_scale, goal_slow_motion_scale_start, goal_slow_motion_scale_end, goal_slow_motion_duration)
	tween.chain().tween_callback(_finish_goal_reaction.bind(finish_match_after_slow_motion))


## 慢动作期间按真实时间推进地调整时间倍率；倍率越小，游戏时间越慢。
func _apply_slow_motion_scale(time_scale: float) -> void:
	_slow_motion_time_scale = time_scale
	_apply_time_scale()


## 慢动作结束：终局球直接结束比赛；其余进球恢复正常时间倍率，冻结并重置实体状态，随后回位并进入开球倒计时。
func _finish_goal_reaction(finish_match_after_slow_motion: bool = false) -> void:
	if _is_slow_motion:
		_slow_motion_time_scale = 1.0
		_apply_time_scale()
		_is_slow_motion = false

	if finish_match_after_slow_motion:
		_camera_tween = null
		_finish_match()
		return

	_freeze_entities()
	# 开球重置时球会被移回重生点，旧位置的拖尾不应继续保留。
	ball.clear_trail()
	# 角色回位开始时立即重置生命、失衡与恢复状态，不再等到开球倒计时结束。
	for unit in _units:
		unit.reset_health()
	_choose_ball_spawn()

	# 进球演出补间已在此回调中结束；清掉引用后再建立回镜补间，避免重复操作刚结束的补间。
	_camera_tween = null
	var tween := _create_camera_tween(false, false)
	tween.set_parallel(true)
	if _perspective_view != null:
		var keep := _set_perspective_fit_target(_perspective_base_fit_target(), true)
		var start_focus_offset: Vector2 = keep.get("focus_offset", Vector2.ZERO)
		var start_zoom_factor := float(keep.get("zoom_factor", 1.0))
		var start_pitch_angle := float(keep.get("pitch_angle", pitch_angle))
		var target_pitch_angle := float(keep.get("target_pitch_angle", pitch_angle))
		_tween_perspective_director_to_neutral(
			tween,
			start_focus_offset,
			start_zoom_factor,
			start_pitch_angle,
			target_pitch_angle,
			goal_camera_return_duration,
			Tween.TRANS_SINE,
			Tween.EASE_IN_OUT)
	tween.tween_property(camera, "position", _base_camera_position, goal_camera_return_duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(camera, "zoom", _base_camera_zoom, goal_camera_return_duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(ball, "global_position", ball_spawn.global_position, goal_camera_return_duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	for unit in _units:
		var spawn: Marker2D = _unit_spawns[unit]
		tween.tween_property(unit, "global_position", spawn.global_position, goal_camera_return_duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# 训练场归位后直接恢复操作，不进入开球倒计时。
	tween.chain().tween_callback(_finish_kickoff if _training_ground_enabled else _start_countdown)


## 任一方达到目标比分：冻结球与所有单位，停止开球流程，发出结束信号。
func _finish_match() -> void:
	_is_finished = true
	_goal_sequence_active = false

	if _is_slow_motion:
		_slow_motion_time_scale = 1.0
		_apply_time_scale()
		_is_slow_motion = false

	_freeze_entities()

	_kill_camera_tween()
	if _countdown_tween != null and _countdown_tween.is_valid():
		_countdown_tween.kill()
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	camera.position = _base_camera_position
	camera.zoom = _base_camera_zoom
	camera.offset = Vector2.ZERO
	_paused_overview_active = false
	_sync_perspective_framing_baseline()

	_hide_countdown()
	match_finished.emit()


## 球与角色都归位后开始倒计时：按 3 → 2 → 1 显示，结束后恢复比赛。
func _start_countdown() -> void:
	_goal_sequence_active = false
	if _countdown_tween != null and _countdown_tween.is_valid():
		_countdown_tween.kill()

	_countdown_tween = create_tween()
	for number in range(COUNTDOWN_START, 0, -1):
		_countdown_tween.tween_callback(_show_countdown_number.bind(number))
		_countdown_tween.tween_interval(countdown_step)
	_countdown_tween.tween_callback(_finish_kickoff)


func _show_countdown_number(number: int) -> void:
	countdown_label.text = str(number)
	countdown_label.visible = true


func _hide_countdown() -> void:
	countdown_label.visible = false
	countdown_label.text = ""


## 倒计时结束：球与角色回到最终站位并恢复物理处理，恢复正常比赛。
func _finish_kickoff() -> void:
	_hide_countdown()
	_reset_overtime()

	ball.global_position = ball_spawn.global_position
	ball.velocity = Vector2.ZERO
	ball.clear_trail()
	ball.set_physics_process(true)

	for unit in _units:
		var spawn: Marker2D = _unit_spawns[unit]
		unit.global_position = spawn.global_position
		unit.reset_state()
		unit.set_physics_process(true)

	left_goal.reset_health()
	right_goal.reset_health()
	_is_resetting = false
	if not _match_started_emitted:
		_match_started_emitted = true
		match_started.emit()


func _update_scoreboard() -> void:
	scoreboard.text = "%d:%d" % [_left_score, _right_score]


## 每物理帧推进加时赛计时：只在正常比赛阶段累计；达到阈值后本次开球内只触发一次。
func _advance_overtime(delta: float) -> void:
	if _overtime_active or _is_resetting or _is_finished or _is_slow_motion or _is_paused or _skill_lab_enabled or _training_ground_enabled:
		return
	_overtime_elapsed += delta
	if _overtime_elapsed >= overtime_threshold:
		_activate_overtime()
		return
	_update_overtime_timer_hud()


## 进入加时赛：球本体与拖尾变红，攻击踢球的初速按倍率加成；保持到下一次进球。
func _activate_overtime() -> void:
	_overtime_active = true
	_overtime_elapsed = overtime_threshold
	if ball != null and is_instance_valid(ball):
		ball.set_overtime_active(true, overtime_speed_multiplier)
	_update_overtime_timer_hud()


## 清零加时赛计时与状态，恢复球的原色与攻击初速；进球与每次开球重置时调用。
func _reset_overtime() -> void:
	_overtime_active = false
	_overtime_elapsed = 0.0
	if ball != null and is_instance_valid(ball):
		ball.set_overtime_active(false, 1.0)
	_update_overtime_timer_hud()


## 刷新比分上方的加时赛倒计时：未进入时显示剩余秒数，进入后显示“加时赛”。
func _update_overtime_timer_hud() -> void:
	if overtime_timer == null:
		return
	var text := "加时赛" if _overtime_active else str(ceili(maxf(overtime_threshold - _overtime_elapsed, 0.0)))
	if text == _overtime_hud_text_cache:
		return
	_overtime_hud_text_cache = text
	overtime_timer.text = text
