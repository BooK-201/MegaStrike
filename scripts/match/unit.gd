class_name Unit
extends CharacterBody2D

## 比赛中所有踢球单位的基础模板（球员）。
## 行为：八方向移动；朝任意方向击球；击球初速与攻击力正相关。
## 本脚本不读取输入、不判断比赛状态：移动与击打由外部控制器调用。

## 生命值变化时发出；生命值归零不自动触发离场或比赛结果，由后续规则决定。
signal health_changed(current_health: float, max_health: float)

## 单位尝试击打后发出；hit_ball 表示本次按下当帧是否击中了球。
signal struck(striker: Unit, hit_ball: bool)
## 玩家宽容窗口内延迟命中球时发出；按下当帧已命中时只发 struck(true)，不重复发本信号。
signal strike_grace_hit(striker: Unit)

## 实际扣除生命值时发出；source 为造成这次伤害的单位，可能为空（无来源扣血）。
signal damaged(amount: float, source: Unit)

## 技能成功释放时发出；只读表现层用来播放通用施放动作，不参与技能结算。
signal skill_released(slot: int, skill: Skill)

## 火箭冲撞撞到墙体时发出；carried_target 表示是否顶着敌方目标撞墙。供球场播放镜头震动。
signal rocket_charge_wall_hit(striker: Unit, carried_target: bool)

## 火箭冲撞的惯性减速结束时发出；供前摇技能在减速结束后再结算。
signal rocket_charge_deceleration_finished

## 等级或经验进度变化时发出；供我方成员列表刷新。
signal experience_changed(level: int, experience: int, experience_to_next_level: int)

## 每个角色的技能栏位数：第一技能与第二技能。
const SKILL_SLOT_COUNT: int = 2

## 球员统一加入的分组；技能通过该分组查找可命中的角色。
const GROUP_NAME: StringName = &"units"

## 加速生效时体型外占位环的颜色。
const SPEED_BOOST_RING_COLOR := Color(0.35, 0.95, 0.55, 0.85)
## 跳跃空中起点到当前位置轨迹的占位颜色。
const JUMP_TRAIL_COLOR := Color(0.55, 0.8, 1.0, 0.5)
## 跳跃空中落点圈的占位颜色。
const JUMP_LANDING_RING_COLOR := Color(0.55, 0.8, 1.0, 0.8)
## 飞踢冲刺起点到当前位置的轨迹颜色。
const FLY_KICK_TRAIL_COLOR := Color(1.0, 0.65, 0.35, 0.55)
## 飞踢命中矩形区域的描边颜色。
const FLY_KICK_AREA_COLOR := Color(1.0, 0.65, 0.35, 0.7)
## 过载热量条的填充色与底色。
const OVERDRIVE_HEAT_COLOR := Color(1.0, 0.68, 0.2, 0.95)
const OVERDRIVE_HEAT_BACK_COLOR := Color(0.25, 0.2, 0.12, 0.85)
const CHILL_STATUS_COLOR := Color(0.55, 0.88, 1.0, 0.95)
const FROZEN_STATUS_COLOR := Color(0.82, 0.96, 1.0, 0.95)
const BURN_STATUS_COLOR := Color(1.0, 0.48, 0.16, 0.95)
## 寒冷剩余时长上限（秒）：达到该值时寒冷条填满，角色陷入冰冻状态。
const MAX_CHILL_DURATION: float = 15.0
## 寒冷状态统一的移动减速比例。
const CHILL_SLOW_FRACTION: float = 0.35
## 冰冻状态下寒冷条的自然下降倍率；在寒冰环或暴风雪范围内不自然下降。
const FROZEN_CHILL_DECAY_MULTIPLIER: float = 3.0
## 寒冷条：位于血条下方，比血条更窄；填充按剩余寒冷时长占上限的比例显示。
const CHILL_BAR_HEIGHT: float = 2.0
const CHILL_BAR_GAP: float = 1.0
const CHILL_BAR_BACK_COLOR := Color(0.08, 0.14, 0.22, 0.9)
## 冰冻状态作为球滑行时，场地球体不可用时的固定减速度回退值。
const FROZEN_FALLBACK_DECELERATION: float = 50.0
## 冰冻状态作为球时的碰撞层与碰撞掩码（与 Ball 相同）：被球类查询命中，并与墙、球门和屏障碰撞。
const FROZEN_BALL_COLLISION_LAYER: int = 2
const FROZEN_BALL_COLLISION_MASK: int = 9
## 冰冻球状滑行每物理帧最多处理的连续碰撞次数，避免墙角处死循环。
const FROZEN_BALL_MAX_COLLISIONS_PER_FRAME: int = 4

## 临时技能效果分组；调试切换技能时按来源栏位清理对应飞弹与屏障。
const SKILL_EFFECT_GROUP: StringName = &"skill_effects"

const OVERHEAD_NAME_FONT_SIZE := 12
const OVERHEAD_NAME_GAP := 4.0
const OVERHEAD_NAME_COLOR := Color(0.94, 0.97, 1.0, 1.0)
const OVERHEAD_NAME_BG_COLOR := Color(0.04, 0.05, 0.07, 0.85)

## 队伍标识；由 Pitch 在生成单位前写入，技能据此跳过队友。
const TEAM_OWN: int = 0
const TEAM_ENEMY: int = 1

## 基础最大生命值；角色模板用 `CharacterTemplate.max_health` 覆盖，角色默认血量为该值（D-022 修订）。
const BASE_MAX_HEALTH: float = 250.0

## 当前队伍；默认我方，Pitch 生成敌方单位时会改为 TEAM_ENEMY。
var team: int = TEAM_OWN

## 当前比赛地形；由 Pitch 在生成单位前注入，供跳跃落点校验使用。
var terrain_map: TerrainMap

## 显示名；由生成方写入（我方取个体快照，敌方取角色模板）。
@export var display_name: String = ""

## 角色职业；由生成方从个体快照或角色模板写入，仅供界面展示。
var tag: StringName = &""

## 正式比赛是否由状态条通道显示名字；准备阶段由 MapPreview 单独绘制，避免重复。
var show_overhead_name := false

## 最大生命值。
@export var max_health: float = BASE_MAX_HEALTH

## 未失衡时，受击后经过多长时间没有再次扣血才开始缓慢恢复。
@export var health_regen_delay: float = 5.0

## 未失衡时的缓慢恢复速率，单位：生命值/秒。
@export var health_regen_per_second: float = 2.0

## 满血时受击击退初速度的倍率。
@export var full_health_knockback_multiplier: float = 1.0

## 空血（生命值为 0）时受击击退初速度的倍率。
@export var empty_health_knockback_multiplier: float = 2.0

## 失衡状态下受击时的击退初速度倍率；覆盖按当前生命值换算出的倍率。
@export var imbalance_knockback_multiplier: float = 4.0

## 失衡状态下经过多长时间没有再次受击才退出失衡。
@export var imbalance_recovery_delay: float = 8.0

## 退出失衡后的快速恢复速率，单位：生命值/秒。
@export var imbalance_recovery_per_second: float = 8.0

## 生命值为 0 时被击退撞到墙体或球门后施加的硬直（眩晕）时长；0 表示不触发。
@export var knockback_wall_stun_duration: float = 0.8

## 眩晕、硬直或被火箭冲撞顶住等强控状态下，外观向灰色偏移的比例；0 表示不变灰，1 表示完全灰化。
@export_range(0.0, 1.0, 0.05) var hard_control_gray_strength: float = 0.6

## 头顶血条颜色；默认蓝色，玩家场景与敌方生成处会覆盖。
@export var health_bar_color: Color = Color(0.2, 0.7, 1, 1):
	set(value):
		health_bar_color = value
		queue_redraw()

## 头顶血条相对自身中心的位置。
@export var health_bar_offset: Vector2 = Vector2(0, -25)

## 头顶血条的宽高。
@export var health_bar_size: Vector2 = Vector2(28, 5)

## 移动速度，单位：像素/秒。
@export var move_speed: float = 90.0

## 攻击力：决定技能伤害与击球初速，数值越大伤害越高、球速越快。
@export var attack_power: float = 50.0

## 攻击力基准值；攻击力等于该值时击球初速为 base_kick_speed。
@export var base_attack_power: float = 50.0

## 攻击力对击球速度的影响系数：0 表示忽略攻击力差异，1 表示完全按攻击力比例换算；
## 取值介于 0 与 1 时把攻击力相对基准的比例向 1 收缩，使高低攻击力的球速更接近。
@export_range(0.0, 1.0, 0.01) var attack_power_speed_influence: float = 0.5

## 基础击退参数：把“技能伤害 × 击退倍率”换算为击退初速度（像素/秒）的公共系数。
@export var base_knockback_strength: float = 1.0

## 击退衰减时间，单位：秒；击退速度按指数衰减（时间常数），越大滑行越久。
@export var knockback_decay_time: float = 0.15

## 击退停止速度，单位：像素/秒；速度降到该值及以下立即停止击退并恢复行动。
@export var knockback_stop_speed: float = 30.0

## 体型倍率：缩放角色外观与碰撞体；攻击范围由体型决定，随体型同步。
@export var body_scale: float = 1.0

## 攻击范围相对体型半径的默认倍率；召唤物沿用同一换算规则。
const DEFAULT_ATTACK_RANGE_SCALE: float = 1.6

## 攻击范围 = 体型（碰撞半径） × 该倍率。
@export var attack_range_scale: float = DEFAULT_ATTACK_RANGE_SCALE

## 击打冷却，单位：秒；所有角色统一为 0.7 秒，不随角色浮动（D-072）。
@export var strike_cooldown: float = 0.7

## 各技能栏位的强化倍率（1.0 表示无对应加成）；由比赛按球员快照写入（D-212）。
var skill_cooldown_multipliers: PackedFloat32Array = PackedFloat32Array()
var skill_base_damage_multipliers: PackedFloat32Array = PackedFloat32Array()
var skill_attack_multipliers: PackedFloat32Array = PackedFloat32Array()

## 普通击打对范围内敌方炮台造成的伤害；炮台不承受击退。
@export var turret_strike_damage: float = 8.0

## 攻击力等于基准值时的击球初速；攻击力部分按基准比例经 attack_power_speed_influence 收缩后换算。
@export var base_kick_speed: float = 200.0

## 普通击打最终初速的绝对下限；只约束球速，不读取角色移动速度或加速倍率；0 表示不设下限。
@export var min_kick_speed: float = 200.0

## 当前移动方向；由外部每帧设置，零向量表示停下。
var move_direction := Vector2.ZERO

## 最近一次非零移动方向；球与自身中心重合时用作击球方向。
var facing := Vector2.RIGHT
## 只读表现朝向辅助：最近一次主动攻击/技能期望面对的朝向；不参与玩法判定与 AI。
var _visual_action_direction := Vector2.ZERO
## 只读表现朝向辅助：静止时保持的最近一次攻击/技能朝向；移动或位移状态会清除，非零时优先于“最后移动方向”的 facing。仅影响 3D 外观，不写回逻辑 facing。
var _visual_stationary_facing := Vector2.ZERO
## 只读表现朝向辅助：玩家按住技能键瞄准期间的实时方向；不参与玩法判定与 AI。
var _visual_aim_direction := Vector2.ZERO

## 当前等级与当前等级内的经验；正式流程由 Run 的 UnitProfile 同步，用于 HUD 显示（D-070）。
var level: int = 1
var experience: int = 0
var experience_to_next_level: int = 100

var _strike_cooldown_left := 0.0

## 玩家普攻宽容窗口剩余时间；>0 时本次挥击仍可命中进入扩大判定圈的球，命中一批后立即结束，保证一次普攻不重复击球。
var _strike_grace_left := 0.0
## 宽容窗口内延迟击球沿用的按下方向与力量倍率。
var _strike_grace_direction := Vector2.ZERO
var _strike_grace_power_scale := 1.0

## 加速效果的专属运行时；有时限加速与热量维持的过载加速都在其中。
var _speed_boost: SpeedBoostRuntime

## 下一次普通击球强化的待发标记与参数；由震荡附魔写入，命中球后消耗。
var _strike_enchant_active := false
var _strike_enchant_slot := -1
var _strike_enchant_kick_speed_multiplier := 1.0
var _strike_enchant_shock_radius := 0.0
var _strike_enchant_shock_damage := 0.0
var _strike_enchant_shock_knockback_speed := 0.0
var _strike_enchant_shock_visual_duration := 0.0

## 当前击退速度；按指数衰减，降到停止速度及以下时清零并由普通移动接管。
var _knockback_velocity := Vector2.ZERO

## 眩晕剩余时间；期间不能主动移动、击打或使用技能，仍可受击并被击退。
var _stun_remaining := 0.0

## 跳跃的专属运行时；空中位移、落点、碰撞掩码与无敌状态都在其中。
var _jump: JumpRuntime
## AI 在弹簧连跳空中时给出的下一跳目标向量；为空时由连跳运行时沿用上一跳向量。
var _chained_jump_ai_offset := Vector2.ZERO

## 飞踢冲刺的专属运行时；位移、逐目标命中记录与结算都在其中。
var _fly_kick: FlyKickRuntime

## 火箭冲撞的专属运行时；冲撞、惯性、撞人和被顶住的状态都在其中。
var _rocket_charge: RocketChargeRuntime

## 滚动出击的专属运行时；固定方向滚动、接触与范围重攻击都在其中。
var _roll_attack: RollingAttackRuntime

## 盾击等短距离突进的专属运行时。
var _dash: DashRuntime

## 吞噬的专属运行时；冲刺、接触吞入、包球与吞敌的持续状态都在其中。
var _devour: DevourRuntime

## 被吞噬吞下期间的状态：隐藏、关闭碰撞并不可行动/受伤；由持有者运行时释放。
var _devour_held := false
var _devour_holder: Unit = null
var _devour_saved_collision_layer := 4

## 技能动作的专属运行时；行动锁、蓄力、按住与松开、延迟释放都在其中。
var _skill_action: SkillActionRuntime

## 技能栏位运行时：技能引用、冷却、生效标记、热量与炮台登记都在其中。
var _skill_loadout: SkillLoadoutRuntime

## 角色特质的专属运行时：特质配置副本与皇帝减伤等临时状态都在其中。
var _trait: TraitRuntime

## 场景里配置的体型基础半径；用于按体型倍率换算，不随倍率变化。
var _base_body_radius := 0.0

## 角色正常状态下的外观颜色；攻击闪白结束后渐变回该颜色。
var _body_color := Color(0.2, 0.7, 1, 1)

## 当前外观是否已按强控状态灰显；用于只在状态切换时更新外观颜色。
var _visual_grayed := false

## 攻击闪白的渐变补间；再次攻击或重置状态时会重新开始。
var _flash_tween: Tween

## 当前生命值；初始与重新开球后的值由 reset_health() 设为 max_health。
var health: float = 0.0

## 比赛调试作弊：为 true 时不受攻击、击退、眩晕、冰冻与灼伤影响；不影响跳跃自带的空中无敌。
var debug_invulnerable := false
## 比赛调试作弊：为 true 时技能与普通击打不进入冷却，每帧清零剩余冷却。
var debug_zero_cooldown := false

## 距离上一次受击的累计时间；用于缓慢恢复与解除失衡。
var _time_since_last_hit := 0.0

## 生命值归零后进入的失衡状态；期间受击击退增强，且不进行缓慢恢复。
var _imbalanced := false

## 退出失衡后的快速恢复阶段；回满或再次受击时结束。
var _fast_recovering := false
## 冷热抵消值：正数为剩余寒冷时长（秒），负数为剩余灼伤时长（秒）；两种效果按时长互相抵消。
var _thermal_offset := 0.0
## 灼伤：按固定间隔扣血并禁止自动恢复；与寒冷共用 _thermal_offset（负值一侧）。
var _burn_visual_total := 0.0
var _burn_tick_interval := 0.5
var _burn_tick_timer := 0.0
var _burn_damage := 0.0
var _burn_source: Unit
## 冰冻状态：寒冷条填满后进入，无法行动并作为球滑动、反弹、破门；寒冷归零时解除。
var _frozen_solid := false
var _frozen_saved_layer := 4
var _frozen_saved_mask := 1
var _frozen_last_attacker: Unit

@onready var body_shape: CollisionShape2D = $CollisionShape2D
@onready var visual: Polygon2D = $Visual
@onready var attack_range: Area2D = $AttackRange
@onready var attack_shape: CollisionShape2D = $AttackRange/CollisionShape2D

func _init() -> void:
	_rocket_charge = RocketChargeRuntime.new()
	_rocket_charge.bind(self)
	_roll_attack = RollingAttackRuntime.new()
	_roll_attack.bind(self)
	_jump = JumpRuntime.new()
	_jump.bind(self)
	_dash = DashRuntime.new()
	_dash.bind(self)
	_devour = DevourRuntime.new()
	_devour.bind(self)
	_fly_kick = FlyKickRuntime.new()
	_fly_kick.bind(self)
	_speed_boost = SpeedBoostRuntime.new()
	_speed_boost.bind(self)
	_skill_action = SkillActionRuntime.new()
	_skill_action.bind(self)
	_skill_loadout = SkillLoadoutRuntime.new()
	_skill_loadout.bind(self)
	_trait = TraitRuntime.new()
	_trait.bind(self)

func _ready() -> void:
	PitchDraw.register(self)
	add_to_group(GROUP_NAME)
	_sync_body_scale()
	_body_color = visual.color
	_sync_attack_range()
	reset_health()


## 离开场景树时释放被本单位吞下的敌人或包住的球，避免残留隐藏或失去碰撞的单位。
func _exit_tree() -> void:
	if _devour != null:
		_devour.finish_all()
	if _devour_held:
		end_devour_hold(_devour_holder)

## 普通 2D 模式下依次绘制地面反馈与头顶状态；透视模式由覆盖层分别重放。
func _draw() -> void:
	_draw_ground_feedback()
	_draw_status_bars()


func _draw_ground_feedback() -> void:
	_draw_attack_range()
	_draw_speed_boost_indicator()
	_draw_strike_enchant_indicator()
	_draw_status_feedback()
	_draw_jump_feedback()
	_draw_fly_kick_feedback()
	_draw_roll_attack_feedback()


func _draw_status_bars() -> void:
	_draw_overdrive_heat()

	var bar_rect := Rect2(health_bar_offset - health_bar_size * 0.5, health_bar_size)
	PitchDraw.rect(self, bar_rect.grow(1.0), Color(0.02, 0.03, 0.05, 0.9))
	PitchDraw.rect(self, bar_rect, Color(0.15, 0.18, 0.22, 0.85))

	if show_overhead_name:
		_draw_overhead_name()

	if max_health <= 0.0:
		return

	var ratio := clampf(health / max_health, 0.0, 1.0)
	if ratio > 0.0:
		PitchDraw.rect(self, Rect2(bar_rect.position, Vector2(bar_rect.size.x * ratio, bar_rect.size.y)), health_bar_color)
	if is_chilled():
		_draw_chill_bar()


## 正式比赛名字与准备页使用同样的深色底白字，并跟随血条的屏幕锚点与跳跃高度。
func _draw_overhead_name() -> void:
	if display_name.is_empty():
		return
	var font := ThemeDB.fallback_font
	if font == null:
		return
	var text_size := font.get_string_size(
		display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, OVERHEAD_NAME_FONT_SIZE)
	var bar_top := health_bar_offset.y - health_bar_size.y * 0.5
	var baseline := Vector2(
		health_bar_offset.x - text_size.x * 0.5,
		bar_top - OVERHEAD_NAME_GAP)
	var background := Rect2(
		baseline.x - 2.0,
		baseline.y - text_size.y + 2.0,
		text_size.x + 4.0,
		text_size.y + 2.0)
	PitchDraw.rect(self, background, OVERHEAD_NAME_BG_COLOR)
	PitchDraw.string(
		self, font, baseline, display_name,
		HORIZONTAL_ALIGNMENT_LEFT, -1.0,
		OVERHEAD_NAME_FONT_SIZE, OVERHEAD_NAME_COLOR)


## 寒冷期间在血条下方画一条更窄的寒冷条，填充比例按剩余寒冷时长占上限的比例；条满即进入冰冻状态。
func _draw_chill_bar() -> void:
	var width := health_bar_size.x
	var top := health_bar_offset.y + health_bar_size.y * 0.5 + CHILL_BAR_GAP
	var rect := Rect2(Vector2(health_bar_offset.x - width * 0.5, top), Vector2(width, CHILL_BAR_HEIGHT))
	PitchDraw.rect(self, rect, CHILL_BAR_BACK_COLOR)
	var ratio := clampf(_thermal_offset / MAX_CHILL_DURATION, 0.0, 1.0)
	if ratio > 0.0:
		var color := FROZEN_STATUS_COLOR if is_frozen_state() else CHILL_STATUS_COLOR
		PitchDraw.rect(self, Rect2(rect.position, Vector2(rect.size.x * ratio, rect.size.y)), color)

## 在角色周围绘制攻击范围：半透明填充加一圈描边，半径与实际攻击范围一致。
## 透视模式下改由 PitchView 生成贴地 3D 贴花（地面之上、角色之下，角色与墙体按深度遮挡），覆盖层录制时跳过 2D 圆。
func _draw_attack_range() -> void:
	if PitchDraw.is_recording(self):
		return
	var radius := get_attack_radius()
	if radius <= 0.0:
		return

	var fill_color := health_bar_color
	fill_color.a *= 0.15
	PitchDraw.circle(self, Vector2.ZERO, radius, fill_color)

	var outline_color := health_bar_color
	outline_color.a = 0.7
	PitchDraw.arc(self, Vector2.ZERO, radius, 0.0, TAU, 48, outline_color, 1.0, true)

## 加速生效期间在体型外画一圈占位环；仅表现，不参与判定。
func _draw_speed_boost_indicator() -> void:
	if not _speed_boost.is_active():
		return
	PitchDraw.arc(self, Vector2.ZERO, get_body_radius() + 5.0, 0.0, TAU, 32, SPEED_BOOST_RING_COLOR, 2.0, true)

## 震荡附魔待发期间在体型外画一圈震荡环与三枚小点；仅表现，不参与判定。
func _draw_strike_enchant_indicator() -> void:
	if not _strike_enchant_active:
		return
	var ring_radius := get_body_radius() + 6.5
	var color := ShockStatus.SHOCK_COLOR
	PitchDraw.arc(self, Vector2.ZERO, ring_radius, 0.0, TAU, 32, color, 2.0, true)
	for index in range(3):
		var angle := -PI * 0.5 + TAU * float(index) / 3.0
		var point := Vector2(cos(angle), sin(angle)) * (ring_radius + 2.5)
		PitchDraw.circle(self, point, 1.6, color)

## 在体型外绘制当前寒冷/冰冻状态或灼伤剩余时间；只作状态提示，不参与判定。
func _draw_status_feedback() -> void:
	var ring_radius := get_body_radius() + 8.5
	if is_burning():
		var ratio := clampf(-_thermal_offset / maxf(_burn_visual_total, 0.001), 0.0, 1.0)
		PitchDraw.arc(self,
			Vector2.ZERO, ring_radius, -PI * 0.5, -PI * 0.5 + TAU * ratio,
			32, BURN_STATUS_COLOR, 2.5, true)
		for index in range(3):
			var angle := -PI * 0.5 + TAU * float(index) / 3.0
			var point := Vector2(cos(angle), sin(angle)) * (ring_radius + 3.0)
			PitchDraw.circle(self, point, 2.2, BURN_STATUS_COLOR)
		return
	if not is_chilled():
		return
	if is_frozen_state():
		PitchDraw.arc(self, Vector2.ZERO, ring_radius, 0.0, TAU, 32, FROZEN_STATUS_COLOR, 2.8, true)
		for index in range(3):
			var angle := -PI * 0.5 + TAU * float(index) / 3.0
			var point := Vector2(cos(angle), sin(angle)) * (ring_radius + 3.0)
			PitchDraw.circle(self, point, 2.6, FROZEN_STATUS_COLOR)
		return
	PitchDraw.arc(self, Vector2.ZERO, ring_radius, 0.0, TAU, 32, Color(CHILL_STATUS_COLOR, 0.45), 2.0, true)
	PitchDraw.circle(self, Vector2(0.0, -(ring_radius + 3.0)), 2.6, CHILL_STATUS_COLOR)

## 跳跃空中画起点到当前位置的轨迹与落点圈；仅占位表现，不参与判定。
func _draw_jump_feedback() -> void:
	if not _jump.is_active():
		return
	PitchDraw.line(self, _jump.get_start_position() - global_position, Vector2.ZERO, JUMP_TRAIL_COLOR, 2.0, true)
	PitchDraw.arc(self, _jump.get_target_position() - global_position, get_body_radius() + 3.0, 0.0, TAU, 24, JUMP_LANDING_RING_COLOR, 1.5, true)

## 飞踢冲刺期间画出起点到当前位置的轨迹与已覆盖的矩形命中区域；仅占位表现，不参与判定。
func _draw_fly_kick_feedback() -> void:
	if not _fly_kick.is_active():
		return
	var start_local := _fly_kick.get_start_position() - global_position
	var kick_direction := _fly_kick.get_direction()
	PitchDraw.line(self, start_local, Vector2.ZERO, FLY_KICK_TRAIL_COLOR, 2.0, true)
	var travelled := maxf(-start_local.dot(kick_direction), 0.0)
	if travelled <= 0.0:
		return
	var half_width := get_body_radius() + _fly_kick.get_hit_radius_padding()
	PitchDraw.set_transform(self, start_local, kick_direction.angle(), Vector2.ONE)
	PitchDraw.rect(self, Rect2(0.0, -half_width, travelled, half_width * 2.0), FLY_KICK_AREA_COLOR, false, 1.5, true)
	PitchDraw.set_transform(self, Vector2.ZERO, 0.0, Vector2.ONE)

## 装备过载类技能时在血条下方画一条热量条；未装备时不绘制。
func _draw_overdrive_heat() -> void:
	var ratio := get_overdrive_heat_ratio()
	if ratio < 0.0:
		return
	var rect := Rect2(
		Vector2(health_bar_offset.x - health_bar_size.x * 0.5, health_bar_offset.y + health_bar_size.y * 0.5 + 4.0),
		Vector2(health_bar_size.x, 3.0))
	PitchDraw.rect(self, rect, OVERDRIVE_HEAT_BACK_COLOR)
	if ratio > 0.0:
		PitchDraw.rect(self, Rect2(rect.position, Vector2(rect.size.x * ratio, rect.size.y)), OVERDRIVE_HEAT_COLOR)

func _physics_process(delta: float) -> void:
	_trait.tick(delta)
	if debug_zero_cooldown:
		_strike_cooldown_left = 0.0
	else:
		_strike_cooldown_left = maxf(_strike_cooldown_left - delta, 0.0)
	_tick_strike_grace(delta)
	_tick_skill_cooldowns(delta)
	_tick_skill_heat(delta)
	_tick_speed_boosts(delta)
	_tick_knockback_state(delta)
	_tick_stun_state(delta)
	_sync_hard_control_visual()
	_tick_skill_charge(delta)
	_tick_status_effects(delta)
	_tick_health_recovery(delta)
	_devour.tick(delta)

	if is_frozen_state():
		_update_frozen_ball_motion(delta)
		return
	if _rocket_charge.is_carried():
		velocity = Vector2.ZERO
		return
	if is_invulnerable():
		_update_jump(delta)
		return
	if is_stunned():
		velocity = _knockback_velocity
		move_and_slide()
		_check_knockback_wall_impact()
		return
	if _fly_kick.is_active():
		_update_fly_kick(delta)
		return
	if is_rocket_charge_active():
		_update_rocket_charge(delta)
		return
	if is_roll_attack_active():
		_roll_attack.update(delta)
		return
	if is_dashing():
		_update_dash(delta)
		return
	if _devour.is_dashing():
		_devour.update_dash(delta)
		return
	if is_knocked_back():
		velocity = _knockback_velocity
		move_and_slide()
		_check_knockback_wall_impact()
		return
	if _skill_action.has_action_lock():
		var action_move_multiplier := _skill_action.get_action_lock_move_multiplier()
		if action_move_multiplier > 0.0:
			velocity = move_direction * move_speed * get_move_speed_multiplier() * action_move_multiplier
		else:
			velocity = Vector2.ZERO
		move_and_slide()
		return

	velocity = move_direction * move_speed * get_move_speed_multiplier()
	move_and_slide()

## 推进火箭冲撞或惯性减速；具体状态与撞人结算由专属运行时负责。
func _update_rocket_charge(delta: float) -> void:
	_rocket_charge.update(delta)

## 因使用其他技能、蓄力或普通攻击而手动停下冲撞；顶着目标时对其施加提前停止击退。
func _start_rocket_deceleration(deal_carry_knockback: bool = true) -> void:
	_rocket_charge.start_deceleration(deal_carry_knockback)

## 滚动出击期间在体型外画出本次攻击范围；仅占位表现，不参与判定。
func _draw_roll_attack_feedback() -> void:
	if not _roll_attack.is_active():
		return
	var radius := maxf(_roll_attack.get_attack_radius(), get_body_radius())
	PitchDraw.arc(self, Vector2.ZERO, radius, 0.0, TAU, 40, Color(0.95, 0.68, 0.34, 0.75), 2.0, true)

## 开始一段固定方向的滚动出击；启动前会清除跳跃、飞踢、冲撞与其他突进状态。
func start_roll_attack(
	direction: Vector2,
	speed: float,
	duration: float,
	damage: float,
	attack_radius: float,
	knockback_speed: float,
	recovery_duration: float = 0.0,
	hit_visual_duration: float = 0.0,
	slot: int = -1
) -> bool:
	return _roll_attack.start(
		direction, speed, duration, damage, attack_radius,
		knockback_speed, recovery_duration, hit_visual_duration, slot)

## 结束滚动出击并立即停止位移。
func _finish_roll_attack() -> void:
	_roll_attack.finish()

## 是否正在滚动出击。
func is_roll_attack_active() -> bool:
	return _roll_attack.is_active()

## 开始一段固定方向的火箭冲撞；启动前会清除跳跃、飞踢、击退与其他冲刺状态。
func start_rocket_charge(
	direction: Vector2,
	speed: float,
	duration: float,
	stop_time: float,
	slot: int = -1,
	acceleration_time: float = 0.0,
	wall_slam_damage: float = 0.0,
	capture_area_scale: float = 1.0,
	stop_knockback_speed: float = 0.0,
	wall_slam_stun_duration: float = 0.0,
	wall_slam_knockback_speed: float = 0.0
) -> bool:
	return _rocket_charge.start(
		direction, speed, duration, stop_time, slot,
		acceleration_time, wall_slam_damage, capture_area_scale,
		stop_knockback_speed, wall_slam_stun_duration, wall_slam_knockback_speed)

## 主动停止火箭冲撞：保留当前方向并进入快速惯性减速。
func request_stop_rocket_charge() -> bool:
	return _rocket_charge.request_stop()

## 结束火箭冲撞与惯性状态，放开顶住的目标并立即停止位移。
func _finish_rocket_charge() -> void:
	_rocket_charge.finish()

## 是否正在火箭冲撞（不含惯性减速阶段）。
func is_rocket_charging() -> bool:
	return _rocket_charge.is_charging()

## 是否已经完成逐渐加速、处于可以撞人带人移动的全速阶段。
func is_rocket_charge_full_speed() -> bool:
	return _rocket_charge.is_full_speed()

## 是否处于火箭冲撞或其后惯性减速阶段。
func is_rocket_charge_active() -> bool:
	return _rocket_charge.is_active()

## 是否正处于火箭冲撞被打断后的惯性减速阶段。
func is_rocket_charge_decelerating() -> bool:
	return _rocket_charge.is_decelerating()

## 火箭冲撞的固定方向；未冲撞时返回最近朝向。
func get_rocket_charge_direction() -> Vector2:
	return _rocket_charge.get_direction()

## 火箭冲撞的撞人判定矩形（以自身中心与朝向为基准的局部坐标）。
func get_rocket_charge_capture_rect() -> Rect2:
	return _rocket_charge.get_capture_rect()

## 火箭冲撞技能的前摇（含等待减速的衔接阶段）是否正在进行。
func is_rocket_charge_windup_active() -> bool:
	return _rocket_charge.is_windup_active()

## 是否已经在火箭冲撞中顶住了一个有效目标。
func is_rocket_charge_carrying() -> bool:
	return _rocket_charge.is_carrying()

## 全速撞人阶段开始时的预计位置。
func get_rocket_charge_capture_start_position() -> Vector2:
	return _rocket_charge.get_capture_start_position()

## 从全速撞人阶段开始后还剩多少可撞人的全速路程。
func get_rocket_charge_capture_remaining_distance() -> float:
	return _rocket_charge.get_capture_remaining_distance()

## 是否正被其他单位的火箭冲撞顶在面前强制移动。
func is_rocket_carried() -> bool:
	return _rocket_charge.is_carried()

## 被火箭冲撞捕获：打断自身位移与前摇，进入无法主动行动的状态。
func begin_rocket_carry(carrier: Unit) -> bool:
	if debug_invulnerable:
		return false
	return _rocket_charge.begin_carry(carrier)

## 由冲撞者解除自己的捕获关系。
func release_rocket_carry(carrier: Unit) -> void:
	_rocket_charge.release_carry(carrier)

## 推进盾击等技能的短距离突进；撞墙或时间结束后停止。
func _update_dash(delta: float) -> void:
	_dash.update(delta)


## 技能冷却只在单位物理处理运行时推进；开球/进球冻结期间暂停，但剩余时间保留。
func _tick_skill_cooldowns(delta: float) -> void:
	if debug_zero_cooldown:
		_skill_loadout.clear_cooldowns()
	else:
		_skill_loadout.tick_cooldowns(delta)


## 推进过载类技能的热量；具体栏位热量与加速状态由运行时代为管理。
func _tick_skill_heat(delta: float) -> void:
	_skill_loadout.tick_heat(delta)

## 推进有时限的加速效果；具体增益列表与到期冷却由专属运行时负责。
func _tick_speed_boosts(delta: float) -> void:
	_speed_boost.tick(delta)

## 结束全部加速效果；重新开球时调用，冷却按“效果已结束”开始且不会被清空。
func _finish_all_speed_boosts() -> void:
	_speed_boost.finish_all()

## 指定栏位由热量维持的过载加速的每秒消耗量；没有这种加速时返回 -1。
func _get_heat_driven_drain_rate(slot: int) -> float:
	return _speed_boost.get_heat_driven_drain_rate(slot)

## 热量耗尽时移除指定栏位由热量维持的加速，并按规则开始该栏位冷却。
func _finish_heat_driven_boost(slot: int) -> void:
	_speed_boost.finish_heat_driven_boost(slot)


## 登记一个由本单位召唤的炮台；供数量限制与 AI 观测使用。
func register_turret(turret: Node) -> void:
	_skill_loadout.register_turret(turret)


## 移除已消失的炮台引用。
func unregister_turret(turret: Node) -> void:
	_skill_loadout.unregister_turret(turret)


## 当前仍存活的己方炮台数量。
func get_active_turret_count() -> int:
	return _skill_loadout.get_active_turret_count()

## 当前是否处于受击击退滑行中。
func is_knocked_back() -> bool:
	return not _knockback_velocity.is_zero_approx()


## 推进击退：速度按指数衰减，降到停止速度及以下立即清零并由普通移动接管。
func _tick_knockback_state(delta: float) -> void:
	if _knockback_velocity.is_zero_approx():
		return
	var decay_time := maxf(knockback_decay_time, 0.0)
	if decay_time <= 0.0:
		_clear_knockback_state()
		return
	_knockback_velocity *= exp(-maxf(delta, 0.0) / decay_time)
	if _knockback_velocity.length() <= _get_knockback_stop_speed():
		_knockback_velocity = Vector2.ZERO


## 推进眩晕剩余时间；到点后由普通移动与行动判定接管。
func _tick_stun_state(delta: float) -> void:
	if _stun_remaining > 0.0:
		_stun_remaining = maxf(_stun_remaining - delta, 0.0)


## 清空当前击退状态；不改变其他行动状态。
func _clear_knockback_state() -> void:
	_knockback_velocity = Vector2.ZERO


## 击退停止速度下限；保证速度最终一定能截止并恢复行动。
func _get_knockback_stop_speed() -> float:
	return maxf(knockback_stop_speed, 1.0)


## 生命值为 0 时被击退撞到墙体或球门：停止击退并施加硬直（眩晕）。
func _check_knockback_wall_impact() -> void:
	if not is_knocked_back() or health > 0.0:
		return
	if get_slide_collision_count() <= 0:
		return
	var stun_duration := maxf(knockback_wall_stun_duration, 0.0)
	if stun_duration <= 0.0:
		return
	_clear_knockback_state()
	apply_stun(stun_duration)

## 推进跳跃位移；期间碰撞掩码为 0，可直接越过墙体，到点后精确落到已校验的落点。
func _update_jump(delta: float) -> void:
	_jump.update(delta)

## 结束跳跃：清除位移状态并恢复跳跃前的碰撞掩码。
func _finish_jump() -> void:
	_jump.finish()

## 若正在跳跃，先落到目标点再结束；供其他位移开始前收尾。
func _settle_jump_at_landing() -> void:
	_jump.settle_and_finish()

## 推进飞踢冲刺；具体位移、逐目标命中与结束条件由专属运行时负责。
func _update_fly_kick(delta: float) -> void:
	_fly_kick.update(delta)

## 结束飞踢冲刺并清理命中记录。
func _finish_fly_kick() -> void:
	_fly_kick.finish()

## 开始一次飞踢冲刺：沿指定方向快速移动，途中对碰到的目标各攻击一次。
func start_fly_kick(
	direction: Vector2,
	speed: float,
	duration: float,
	damage: float,
	knockback_speed: float,
	ball_kick_speed: float,
	hit_radius_padding: float,
	slot: int = -1
) -> bool:
	return _fly_kick.start(
		direction, speed, duration, damage, knockback_speed,
		ball_kick_speed, hit_radius_padding, slot)

## 开始一段固定方向的短距离突进；不携带攻击，撞墙或时间结束后停止。
func start_dash(direction: Vector2, speed: float, duration: float, slot: int = -1) -> bool:
	return _dash.start(direction, speed, duration, slot)

## 结束短距离突进并清除位移状态。
func _finish_dash() -> void:
	_dash.finish()

## 开始吞噬冲刺：沿指定方向移动，碰到首个敌人或球后停下并吞入（D-255）。
func start_devour(
	direction: Vector2, speed: float, duration: float, skill_slot: int,
	light_damage: float, light_knockback: float, size_scale: float, drain_attack_multiplier: float,
	spit_range: float, spit_duration: float, ball_hold_duration: float,
	shot_speed: float, pass_speed: float, clear_speed: float
) -> bool:
	return _devour.start(
		direction, speed, duration, skill_slot,
		light_damage, light_knockback, size_scale, drain_attack_multiplier,
		spit_range, spit_duration, ball_hold_duration,
		shot_speed, pass_speed, clear_speed)

## 只结束吞噬冲刺位移，不影响已包住的球或吞下的敌人。
func _finish_devour_dash() -> void:
	_devour.finish_dash()

## 是否正处于吞噬冲刺中。
func is_devour_dashing() -> bool:
	return _devour.is_dashing()

## 是否处于吞噬冲刺或吞入后的持续状态；期间不能再次施放吞噬。
func is_devour_busy() -> bool:
	return _devour.is_busy()

## 被吞噬吞下：清理行动与状态、关闭碰撞并隐藏，期间无法行动且不受伤害。
func begin_devour_hold(holder: Unit) -> bool:
	if _devour_held or holder == null or not is_instance_valid(holder):
		return false
	_devour.finish_all()
	clear_status_effects()
	_cancel_skill_action()
	_clear_knockback_state()
	_stun_remaining = 0.0
	_finish_jump()
	_finish_fly_kick()
	_finish_roll_attack()
	_finish_dash()
	_finish_rocket_charge()
	_rocket_charge.clear_carrier()
	move_direction = Vector2.ZERO
	velocity = Vector2.ZERO
	_devour_held = true
	_devour_holder = holder
	_devour_saved_collision_layer = collision_layer
	collision_layer = 0
	visible = false
	queue_redraw()
	return true

## 解除被吞噬状态：恢复显示与碰撞层；holder 为空表示强制释放。
func end_devour_hold(holder: Unit = null) -> void:
	if not _devour_held:
		return
	if holder != null and _devour_holder != holder:
		return
	_devour_held = false
	_devour_holder = null
	collision_layer = _devour_saved_collision_layer
	visible = true
	queue_redraw()

## 当前是否被吞噬吞下；被吞下的单位不可行动也不受伤害。
func is_devour_held() -> bool:
	return _devour_held

## 当前是否由指定持有者吞下。
func is_devour_held_by(holder: Unit) -> bool:
	return _devour_held and _devour_holder == holder

## 吞噬吐出包住的球时是否改用当前瞄准方向；玩家键鼠操控时由 Player 覆盖为真。
func uses_aimed_devour_spit() -> bool:
	return false

## 持续效果读取的当前瞄准方向；默认沿用朝向，玩家覆盖为指向鼠标的方向。
func get_current_aim_direction() -> Vector2:
	return facing.normalized() if not facing.is_zero_approx() else Vector2.RIGHT

## 位置交换前清理当前位移、击退与行动锁，避免交换后继续残余运动。
func clear_motion_for_swap() -> void:
	move_direction = Vector2.ZERO
	velocity = Vector2.ZERO
	_cancel_skill_action()
	_clear_knockback_state()
	_finish_jump()
	_finish_fly_kick()
	_finish_roll_attack()
	_finish_dash()
	_finish_devour_dash()
	_finish_rocket_charge()

## 当前是否处于盾击等技能的短距离突进中。
func is_dashing() -> bool:
	return _dash.is_active()

## 设置移动方向；方向长度不超过 1 时保留长度作为速度倍率（AI 可在接近目标时减速），
## 超过 1 时截断，保证斜向移动不加速。玩家键盘输入与原先一样为满速。
## 击退、跳跃与站定前摇期间无视移动输入；带移动倍率的行动锁期间仍可输入。
func move_in_direction(direction: Vector2) -> void:
	if is_action_locked() and not _allows_action_lock_movement():
		return
	if direction.is_zero_approx():
		move_direction = Vector2.ZERO
		return
	move_direction = direction.limit_length(1.0)
	facing = move_direction.normalized()
	# 重新移动后以移动方向为准，不再保持上一次攻击/技能的静止朝向。
	_visual_stationary_facing = Vector2.ZERO

## 行动锁是否是当前唯一的限制且允许按倍率移动；其他位移或强控状态仍阻止移动输入。
func _allows_action_lock_movement() -> bool:
	if not _skill_action.has_action_lock() or _skill_action.get_action_lock_move_multiplier() <= 0.0:
		return false
	return not (
		is_stunned()
		or is_invulnerable()
		or is_rocket_carried()
		or is_knocked_back()
		or _fly_kick.is_active()
		or is_dashing()
		or _devour.is_dashing()
		or is_roll_attack_active()
		or is_rocket_charge_active()
		or is_frozen_state()
	)

## 碰撞体是否属于敌方且仍存活的炮台；用分组与公开方法判断，避免与炮台脚本形成类型循环依赖。
func _is_enemy_turret(body: Object) -> bool:
	if body == null or not (body is Node):
		return false
	var node := body as Node
	if not node.is_in_group(&"turrets"):
		return false
	if int(node.get("team")) == team:
		return false
	return bool(node.call("is_alive"))

## 开始按住蓄力：具体行动锁、冷却门槛与技能回调由动作运行时负责。
func begin_skill_hold(slot: int, direction: Vector2 = Vector2.ZERO) -> bool:
	var previous_action_direction := _visual_action_direction
	var previous_stationary_facing := _visual_stationary_facing
	_record_visual_action_direction(direction)
	var accepted := _skill_action.begin_hold(slot, direction)
	if not accepted:
		_visual_action_direction = previous_action_direction
		_visual_stationary_facing = previous_stationary_facing
	return accepted

## 松开蓄力技能：按已蓄力时间交给技能结算，并结束本次行动锁。
func release_skill_hold(slot: int, direction: Vector2 = Vector2.ZERO) -> bool:
	var feedback_direction := direction
	if feedback_direction.is_zero_approx():
		feedback_direction = get_skill_charge_direction(slot)
	var previous_action_direction := _visual_action_direction
	var previous_stationary_facing := _visual_stationary_facing
	_record_visual_action_direction(feedback_direction)
	var released := _skill_action.release_hold(slot, direction)
	if not released:
		_visual_action_direction = previous_action_direction
		_visual_stationary_facing = previous_stationary_facing
	return released


## 取消当前按住蓄力的技能与对应预览；不释放技能、不开始冷却，也不改动生命、冷却或其他状态。
func cancel_held_skill_charge() -> void:
	if _skill_action.has_charge():
		_skill_action.cancel()

## 指定栏位当前是否正在蓄力。
func is_skill_charging(slot: int) -> bool:
	return _skill_action.is_charging(slot)

## 指定栏位已蓄力的时间，单位：秒；未在蓄力时返回 0。
func get_skill_charge_elapsed(slot: int) -> float:
	return _skill_action.get_charge_elapsed(slot)


## 设置 AI 蓄力期间的瞄准目标：由运行时按技能角速度逐步转向，不直接改写当前方向。
func set_skill_charge_aim(direction: Vector2) -> void:
	_skill_action.set_charge_aim(direction)
	if not direction.is_zero_approx():
		_visual_action_direction = direction.normalized()
		_visual_stationary_facing = _visual_action_direction


## 指定蓄力栏位当前实际瞄准方向；未蓄力时返回零向量。
func get_skill_charge_direction(slot: int) -> Vector2:
	return _skill_action.get_charge_direction(slot)


## 由蓄力技能在进入行动锁后调用，登记本次蓄力状态。
func start_skill_charge(slot: int, token: int, direction: Vector2) -> void:
	_skill_action.start_charge(slot, token, direction)

## 推进蓄力时间；蓄力时长本身由具体技能按参数换算范围。
func _tick_skill_charge(delta: float) -> void:
	_skill_action.tick(delta)

## 火箭冲撞减速结束时结算先前松开的蓄力技能。
func _finish_pending_hold_release() -> void:
	_skill_action.finish_pending_release()

## 进入前摇等行动锁定状态；成功返回非零 token，失败返回 0。
## move_speed_multiplier 为行动锁期间允许的移动速度倍率，默认 0 表示站定。
func begin_skill_action(slot: int = -1, move_speed_multiplier: float = 0.0) -> int:
	return _skill_action.begin_action(slot, move_speed_multiplier)

## 结束指定 token 的行动锁定；token 已失效时忽略。
func end_skill_action(token: int) -> void:
	_skill_action.end_action(token)

## 指定 token 的行动锁定是否仍然有效。
func is_skill_action_active(token: int) -> bool:
	return _skill_action.is_action_active(token)

## 让当前行动锁定失效；被打断或重新开球时调用。
func _cancel_skill_action() -> void:
	_skill_action.cancel()

## 角色当前是否无法主动移动或释放技能（站定前摇、击退、跳跃或飞踢中）。
func is_action_locked() -> bool:
	return (
		is_strike_locked()
		or is_stunned()
		or is_invulnerable()
		or is_frozen_state()
		or is_rocket_carried()
		or is_roll_attack_active()
	)

## 是否因其他行动锁或正在蓄力而暂时不能使用其他技能；火箭冲撞可被其他技能打断，因此不计入。
func is_skill_use_locked() -> bool:
	return (
		_skill_action.has_action_lock()
		or _skill_action.has_charge()
		or is_knocked_back()
		or _fly_kick.is_active()
		or is_dashing()
		or _devour.is_dashing()
		or is_roll_attack_active()
		or is_invulnerable()
		or is_stunned()
		or is_frozen_state()
		or is_rocket_carried()
	)

## 角色当前是否无法击打；跳跃空中仍可击打，因此不包含跳跃状态。
func is_strike_locked() -> bool:
	return (
		_skill_action.has_action_lock()
		or is_knocked_back()
		or _fly_kick.is_active()
		or is_dashing()
		or _devour.is_dashing()
		or is_roll_attack_active()
		or is_rocket_charge_active()
		or is_stunned()
		or is_frozen_state()
		or is_rocket_carried()
		or _devour_held
	)


## 当前是否处于眩晕；期间不能主动移动、击打或使用技能，仍可正常受击并被击退。
func is_stunned() -> bool:
	return _stun_remaining > 0.0


## 当前是否处于眩晕、硬直、冰冻或被火箭冲撞顶住等强控状态；外观在这些状态下灰显。
func is_hard_controlled() -> bool:
	return is_stunned() or is_rocket_carried() or is_frozen_state()

## 当前是否处于不会受到攻击的跳跃空中阶段，或被吞噬吞下期间。
func is_invulnerable() -> bool:
	return _jump.is_active() or _devour_held

## 向射程内的指定落点开始一次跳跃；期间无法移动或释放其他技能、不会受到攻击、仍可击打，并可越过墙体。
## target_offset 是相对起点的落点向量；地形修正不会超出 cast_range，滞空时间恒为 duration。
## slot 记录来源技能栏位。
func start_jump(
	target_offset: Vector2, cast_range: float, duration: float, slot: int = -1
) -> bool:
	return _jump.start(target_offset, cast_range, duration, slot)

## 弹簧跳跃的连跳入口：每次落地经 landing_owner.on_hop_landed 结算，
## 被击退、重置或重新开球会取消尚未进行的跳跃。
func start_spring_jump(
	target_offset: Vector2, cast_range: float, duration: float,
	hop_count: int, slot: int, landing_owner: Object
) -> bool:
	_chained_jump_ai_offset = Vector2.ZERO
	return _jump.start_chained(target_offset, cast_range, duration, hop_count, slot, landing_owner)

## 当前是否正处于弹簧跳跃的连跳链中（包括最后一跳）。
func is_chained_jump_active() -> bool:
	return _jump.is_chained()

## 当前弹簧连跳链还剩几次后续跳跃。
func get_chained_jump_hops_left() -> int:
	return _jump.get_chain_left()

## AI 控制器在连跳空中时写入下一跳目标向量；每跳落地时由弹簧跳跃读取。
func set_chained_jump_ai_offset(offset: Vector2) -> void:
	_chained_jump_ai_offset = offset

## 弹簧连跳在本次落地时读取下一跳目标；玩家由 Player 覆盖为实时鼠标位置。
func get_chained_jump_hop_offset(_hops_left: int, _cast_range: float) -> Vector2:
	return _chained_jump_ai_offset

## 弹簧连跳的飞行预览：从预计落点提前读取下一跳的瞄准向量。
## 默认返回 AI 控制器写入的下一跳向量；玩家由 Player 覆盖为“该落点指向鼠标”的向量。
func get_chained_jump_preview_offset(_from_position: Vector2) -> Vector2:
	return _chained_jump_ai_offset

## 受到一次重攻击：跳跃空中阶段不生效；否则扣血并被击退，同时打断站定前摇。
## 重攻击同时造成伤害与击退；击退期间角色无法行动，但仍可继续受击；返回本次是否命中。
func take_heavy_hit(
	damage: float,
	direction: Vector2,
	knockback_speed: float,
	source: Unit = null
) -> bool:
	if is_invulnerable() or debug_invulnerable:
		return false

	if _devour.is_holding():
		_devour.on_caster_heavy_hit()
	if damage > 0.0:
		take_damage(damage, source)
	# 即使伤害为 0，这次重攻击仍算“受到攻击”，会打断恢复与解除失衡的等待。
	_register_hit()
	_apply_hit_knockback(direction, knockback_speed, source)
	_notify_source_attack_landed(source, true)
	return true


## 受到一次轻攻击：跳跃空中阶段不生效；否则扣血。轻攻击只在目标没有生命值时击退，
## 包括这一下把生命值打到 0 的情况；受击后生命值仍大于 0 时只扣血，不打断行动。
func take_light_hit(
	damage: float,
	direction: Vector2,
	knockback_speed: float,
	source: Unit = null
) -> bool:
	if is_invulnerable() or debug_invulnerable or damage <= 0.0:
		return false

	take_damage(damage, source)
	if health > 0.0:
		_notify_source_attack_landed(source, false)
		return true
	_apply_hit_knockback(direction, knockback_speed, source)
	_notify_source_attack_landed(source, false)
	return true


## 确认命中后通知攻击者特质（如打火机附加灼伤）；空来源或自身不触发。
func _notify_source_attack_landed(source: Unit, is_heavy: bool) -> void:
	if source == null or source == self:
		return
	source.notify_attack_landed(self, is_heavy)


## 重攻击与“目标没有生命值时的轻攻击”共用的击退流程：火箭冲撞的前摇、冲撞与惯性阶段
## 以及被顶住的目标都不会被击退打断；其余情况打断当前行动并进入击退。
## 击退初速度按当前生命值倍率放大（失衡时取失衡倍率），之后按全局指数衰减与停止速度结束。
func _apply_hit_knockback(direction: Vector2, knockback_speed: float, source: Unit = null) -> void:
	if (
		is_rocket_charge_windup_active()
		or is_rocket_charge_active()
		or is_rocket_carried()
	):
		return

	# 使生命值归零的那次攻击已经在调用前结算过，因此这里能同时覆盖“进入失衡的那一下”。
	var effective_knockback_speed := knockback_speed * get_hit_knockback_multiplier()
	if is_frozen_state():
		# 冰冻状态被视为球：受到的击退改写为球状速度，并记录来源用于破门归属。
		redirect_as_ball(effective_knockback_speed, direction, source)
		return

	_cancel_skill_action()
	_finish_jump()
	_finish_fly_kick()
	_finish_roll_attack()
	_finish_dash()
	_finish_devour_dash()
	move_direction = Vector2.ZERO
	_start_knockback(direction, effective_knockback_speed)


## 施加一次不扣血的击退：初速度取 direction * speed，按全局指数衰减与停止速度结束。
## 用于火箭冲撞提前停止时把顶住的目标沿冲撞方向甩出；不造成伤害，也不属于重攻击或轻攻击，
## 不套用生命值或失衡带来的击退初速度倍率。
func apply_knockback(direction: Vector2, speed: float) -> bool:
	if is_invulnerable() or debug_invulnerable:
		return false
	if direction.is_zero_approx() or speed <= 0.0:
		return false
	if is_frozen_state():
		redirect_as_ball(speed, direction)
		return true

	_cancel_skill_action()
	_finish_jump()
	_finish_fly_kick()
	_finish_dash()
	_finish_devour_dash()
	move_direction = Vector2.ZERO
	return _start_knockback(direction, speed)


## 进入击退：初速度必须高于停止速度才会锁定滑行，否则清除击退并立即恢复行动。
func _start_knockback(direction: Vector2, speed: float) -> bool:
	if (
		direction.is_zero_approx()
		or speed <= 0.0
		or maxf(knockback_decay_time, 0.0) <= 0.0
		or speed <= _get_knockback_stop_speed()
	):
		_clear_knockback_state()
		return false
	_knockback_velocity = direction.normalized() * speed
	return true


## 施加眩晕：期间停止当前移动并进入行动锁；重复施加取较长剩余时间。
func apply_stun(duration: float) -> void:
	if duration <= 0.0 or debug_invulnerable:
		return
	_stun_remaining = maxf(_stun_remaining, duration)
	if is_frozen_state():
		# 冰冻状态按球状滑行；眩晕只记录剩余时间，不打断滑行。
		return
	move_direction = Vector2.ZERO
	velocity = Vector2.ZERO
	_cancel_skill_action()
	_sync_hard_control_visual()


## 施加寒冷：与灼伤共用同一个按时长抵消的冷热值；先抵消现有灼伤时长，剩余部分累加为寒冷时长，
## 寒冷时长不超过 MAX_CHILL_DURATION；达到上限（寒冷条填满）时进入冰冻状态。
## 寒冷期间统一减速 35%；返回是否施加。
func apply_chill(duration: float) -> bool:
	if duration <= 0.0 or is_invulnerable() or debug_invulnerable:
		return false
	var remaining := duration
	if _thermal_offset < 0.0:
		var burn_left := -_thermal_offset
		var cancelled := minf(remaining, burn_left)
		_thermal_offset += cancelled
		remaining -= cancelled
		_burn_visual_total = maxf(burn_left - cancelled, 0.0)
		if _thermal_offset >= 0.0:
			_thermal_offset = 0.0
			_reset_burn_params()
	if remaining > 0.0:
		_thermal_offset = minf(_thermal_offset + remaining, MAX_CHILL_DURATION)
		if _thermal_offset >= MAX_CHILL_DURATION:
			_enter_frozen_state()
	queue_redraw()
	return true


## 施加灼伤：先抵消现有寒冷时长，剩余部分累加为灼伤时长；灼伤期间按固定间隔小额扣血，
## 并禁止呼吸回血与失衡后的自动恢复。返回是否施加。
func apply_burn(
	duration: float, tick_interval: float, tick_damage: float, source: Unit = null
) -> bool:
	if duration <= 0.0 or tick_damage <= 0.0 or is_invulnerable() or debug_invulnerable:
		return false
	var remaining := duration
	if _thermal_offset > 0.0:
		var chill_left := _thermal_offset
		var cancelled := minf(remaining, chill_left)
		_thermal_offset -= cancelled
		remaining -= cancelled
		if _thermal_offset <= 0.0:
			_thermal_offset = 0.0
			_exit_frozen_state()
	if remaining > 0.0:
		var burn_left := -_thermal_offset + remaining
		_thermal_offset = -burn_left
		_burn_visual_total = burn_left
		_burn_tick_interval = maxf(tick_interval, 0.05)
		_burn_tick_timer = minf(_burn_tick_interval, burn_left)
		_burn_damage = maxf(tick_damage, 0.0)
		_burn_source = source
	queue_redraw()
	return true


## 当前是否处于寒冷状态（含冰冻状态）；寒冷期间移动速度统一降低 35%。
func is_chilled() -> bool:
	return _thermal_offset > 0.0


## 当前是否已陷入冰冻状态（寒冷条填满）；冰冻状态无法行动并被视为球。
func is_frozen_state() -> bool:
	return _frozen_solid


func is_burning() -> bool:
	return _thermal_offset < 0.0


## 当前剩余寒冷时长（秒）；没有寒冷时返回 0。
func get_chill_time_left() -> float:
	return maxf(_thermal_offset, 0.0)


## 当前寒冷导致的移动速度倍率：寒冷期间统一为 1 - CHILL_SLOW_FRACTION。
func get_chill_multiplier() -> float:
	if not is_chilled():
		return 1.0
	return 1.0 - CHILL_SLOW_FRACTION


func get_burn_time_left() -> float:
	return maxf(-_thermal_offset, 0.0)


## 当前冷热抵消值：正数为寒冷剩余时长，负数为灼伤剩余时长，0 表示两者均无。
func get_thermal_offset() -> float:
	return _thermal_offset


## 推进冷热抵消值：寒冷到点解除并退出冰冻；灼伤到点结算持续伤害。
## 停留在已落地的寒冰环或暴风雪内时，寒冷剩余时间暂停自然减少；
## 否则普通寒冷按正常速度下降，冰冻状态下寒冷条以 FROZEN_CHILL_DECAY_MULTIPLIER 倍速度下降。
func _tick_status_effects(delta: float) -> void:
	if _thermal_offset > 0.0:
		if not _is_in_freeze_field() and not _is_in_blizzard_field():
			var decay_scale := FROZEN_CHILL_DECAY_MULTIPLIER if _frozen_solid else 1.0
			_thermal_offset = maxf(_thermal_offset - delta * decay_scale, 0.0)
			if _thermal_offset <= 0.0:
				_thermal_offset = 0.0
				_exit_frozen_state()
			queue_redraw()
		return
	if _thermal_offset >= 0.0:
		return
	_thermal_offset = minf(_thermal_offset + delta, 0.0)
	_burn_tick_timer -= delta
	while _thermal_offset < 0.0 and _burn_tick_timer <= 0.0 and _burn_damage > 0.0:
		_burn_tick_timer += maxf(_burn_tick_interval, 0.05)
		take_damage(_burn_damage, _burn_source)
	if _thermal_offset >= 0.0:
		_thermal_offset = 0.0
		_reset_burn_params()
	queue_redraw()


## 当前位置是否处于仍存在的寒冰环内；只读查询，不改变状态。
func _is_in_freeze_field() -> bool:
	if get_tree() == null:
		return false
	for node in get_tree().get_nodes_in_group(SkillIceRing.FREEZE_FIELD_GROUP):
		var ring := node as SkillIceRing
		if ring != null and ring.is_freeze_holding(global_position, get_body_radius()):
			return true
	return false


## 当前位置是否处于仍存在的暴风雪范围内；只读查询，暴风雪内寒冷值不会自然下降。
func _is_in_blizzard_field() -> bool:
	if get_tree() == null:
		return false
	for node in get_tree().get_nodes_in_group(SkillBlizzard.BLIZZARD_FIELD_GROUP):
		var blizzard := node as SkillBlizzard
		if blizzard != null and blizzard.is_chill_holding(global_position, get_body_radius()):
			return true
	return false


## 清空灼伤计时参数；不改变冷热抵消值正负。
func _reset_burn_params() -> void:
	_burn_visual_total = 0.0
	_burn_tick_interval = 0.5
	_burn_tick_timer = 0.0
	_burn_damage = 0.0
	_burn_source = null


## 寒冷条填满时进入冰冻状态：继承进入瞬间的移动/击退速度作为球状滑行初速（走路被冻住时从走路速度开始），
## 打断并清空当前行动，切换为与球相同的碰撞层/掩码并开始球状滑行。
func _enter_frozen_state() -> void:
	if _frozen_solid:
		return
	var carry_velocity := _resolve_pre_freeze_velocity()
	_frozen_solid = true
	_cancel_skill_action()
	_finish_jump()
	_finish_fly_kick()
	_finish_roll_attack()
	_finish_dash()
	_finish_rocket_charge()
	_rocket_charge.clear_carrier()
	move_direction = Vector2.ZERO
	_clear_knockback_state()
	_frozen_saved_layer = collision_layer
	_frozen_saved_mask = collision_mask
	# 状态可能在技能碰撞信号中切换，延迟改层避免在物理查询刷新期间直接改碰撞属性。
	set_deferred("collision_layer", FROZEN_BALL_COLLISION_LAYER)
	set_deferred("collision_mask", FROZEN_BALL_COLLISION_MASK)
	velocity = carry_velocity
	_frozen_last_attacker = null
	_sync_hard_control_visual()
	queue_redraw()


## 进入冰冻前一刻的实际移动速度：优先取当前物理速度与击退速度中的较快者；
## 物理帧尚未写入速度但正处于普通行走时按当前行走速度（含寒冷减速与加速倍率）补齐。
func _resolve_pre_freeze_velocity() -> Vector2:
	var carry := velocity
	if not _knockback_velocity.is_zero_approx() and (
		carry.is_zero_approx()
		or _knockback_velocity.length_squared() >= carry.length_squared()
	):
		carry = _knockback_velocity
	if (
		carry.is_zero_approx()
		and not move_direction.is_zero_approx()
		and not is_action_locked()
		and not is_stunned()
		and not is_invulnerable()
		and not _rocket_charge.is_carried()
	):
		carry = move_direction * move_speed * get_move_speed_multiplier()
	return carry


## 寒冷归零或重新开球时退出冰冻状态：恢复原碰撞层/掩码并停止球状速度。
func _exit_frozen_state() -> void:
	if not _frozen_solid:
		return
	_frozen_solid = false
	set_deferred("collision_layer", _frozen_saved_layer)
	set_deferred("collision_mask", _frozen_saved_mask)
	velocity = Vector2.ZERO
	_frozen_last_attacker = null
	_sync_hard_control_visual()
	queue_redraw()


## 冰冻状态作为球被攻击重定向：设置球状速度并记录最后攻击者，供破门归属；普通击打与技能共用。
func redirect_as_ball(
	speed: float, direction: Vector2, attacker: Unit = null, _normal_strike: bool = false
) -> void:
	if not _frozen_solid:
		return
	if attacker != null and is_instance_valid(attacker):
		_frozen_last_attacker = attacker
	var resolved_speed := maxf(speed, 0.0)
	if resolved_speed > 0.0 and attacker != null:
		var ball_ref := _get_ball_reference()
		if ball_ref != null:
			resolved_speed *= maxf(ball_ref.attack_speed_multiplier, 0.0)
	if resolved_speed <= 0.0 or direction.is_zero_approx():
		velocity = Vector2.ZERO
	else:
		velocity = direction.normalized() * resolved_speed
	queue_redraw()


## 冰冻状态作为球时的最后攻击者；没有时返回 null。
func get_frozen_last_attacker() -> Unit:
	if _frozen_last_attacker != null and is_instance_valid(_frozen_last_attacker):
		return _frozen_last_attacker
	return null


## 场地球体；用于沿用球的高速减速度、弹力墙加速与加时赛倍率。找不到时返回 null。
func _get_ball_reference() -> Ball:
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group(Ball.GROUP_NAME) as Ball


## 冰冻状态的球状物理：按球的减速规则滑行，撞墙/屏障按法线反弹，撞球门按当前球门规则结算破门。
func _update_frozen_ball_motion(delta: float) -> void:
	var speed := velocity.length()
	if speed <= 0.0:
		velocity = Vector2.ZERO
		return
	var ball_ref := _get_ball_reference()
	var deceleration := FROZEN_FALLBACK_DECELERATION
	if ball_ref != null:
		deceleration = ball_ref.get_deceleration_for_speed(speed)
	speed = maxf(speed - maxf(deceleration, 0.0) * delta, 0.0)
	if speed <= 0.0:
		velocity = Vector2.ZERO
		return
	velocity = velocity.normalized() * speed
	var motion := velocity * delta
	for _collision_index in range(FROZEN_BALL_MAX_COLLISIONS_PER_FRAME):
		if motion.is_zero_approx():
			return
		var collision := move_and_collide(motion)
		if collision == null:
			return
		var collider := collision.get_collider()
		if collider is Goal:
			# 破门那一下球门不再阻挡，冰冻角色保持速度继续前进，不反弹。
			if (collider as Goal).take_hit(false, _frozen_last_attacker):
				return
		if collider is SkillBarrier:
			var speed_before := velocity.length()
			if _receive_frozen_barrier_push((collider as SkillBarrier).get_push_velocity()):
				# 被运动屏障推着走：用推动后的速度走完本帧剩余位移，不再按慢速反射。
				var remaining_time := collision.get_remainder().length() / maxf(speed_before, 0.001)
				motion = velocity * remaining_time
				continue
		var normal := collision.get_normal()
		velocity = velocity.bounce(normal)
		motion = collision.get_remainder().bounce(normal)
		if _is_frozen_bounce_wall(collider):
			var reflected_speed := velocity.length()
			if reflected_speed > 0.0:
				var bonus := ball_ref.bounce_wall_speed_bonus if ball_ref != null else 0.0
				velocity = velocity.normalized() * (reflected_speed + maxf(bonus, 0.0))


## 运动屏障推挤冰冻球：与球相同，冰冻球速度低于屏障推动速度时直接取推动速度，否则按反射处理。
func _receive_frozen_barrier_push(push_velocity: Vector2) -> bool:
	var push_speed := push_velocity.length()
	if push_speed <= 0.0 or velocity.length() >= push_speed:
		return false
	velocity = push_velocity
	return true


## 碰撞体是否属于弹力墙；由 MapTerrain 在弹力墙碰撞体上标记。
func _is_frozen_bounce_wall(collider: Object) -> bool:
	return collider != null and collider.has_meta("bounce_wall") and bool(collider.get_meta("bounce_wall"))


## 清除全部寒冷、冰冻与灼伤状态；重新开球时调用，不触发抵消结算。
func clear_status_effects() -> void:
	_exit_frozen_state()
	_thermal_offset = 0.0
	_reset_burn_params()
	queue_redraw()


## 按角色快照配置两个技能栏位；技能引用与栏位状态由运行时保存。
func configure_skill_slots(skill_ids: Array[StringName], table: SkillTable) -> void:
	_skill_loadout.configure(skill_ids, table)


## 按球员快照配置各栏位的基础伤害、攻击倍率与冷却强化（D-212）。
func configure_skill_enhancements(levels: Array[int]) -> void:
	skill_cooldown_multipliers = PackedFloat32Array()
	skill_base_damage_multipliers = PackedFloat32Array()
	skill_attack_multipliers = PackedFloat32Array()
	for level in levels:
		skill_cooldown_multipliers.append(UnitProfile.get_skill_cooldown_multiplier(level))
		skill_base_damage_multipliers.append(UnitProfile.get_skill_base_damage_multiplier(level))
		skill_attack_multipliers.append(UnitProfile.get_skill_attack_multiplier(level))


## 找到技能当前装备的栏位；同一技能占用多个栏位时取第一个，未装备返回 -1。
func find_skill_slot(skill: Skill) -> int:
	if skill == null:
		return -1
	for slot in range(2):
		if get_skill(slot) == skill:
			return slot
	return -1


## 按角色快照配置本单位的特质；null 表示没有特质效果。运行时只保存配置副本。
func configure_trait(config: TraitConfig) -> void:
	_trait.configure(config)


## 查询本次生成的屏障应使用的持续时间；只影响本次实例，不改技能共享定义。
func query_barrier_duration(base_duration: float, skill: Skill = null) -> float:
	return _trait.modify_barrier_duration(base_duration, skill)


## 技能成功释放后通知特质（皇帝仅对位移词条触发或刷新临时减伤）。
func _on_skill_release_succeeded(slot: int, skill: Skill) -> void:
	_trait.notify_skill_released(skill)
	skill_released.emit(slot, skill)


## 本单位确认轻/重攻击命中目标后，由目标回调通知特质（打火机附加灼伤）。
func notify_attack_landed(target: Unit, is_heavy: bool) -> void:
	_trait.apply_hit_burn(target, is_heavy)


## 本单位真实击球后由球场或技能试验场经 Ball.attacked 转发通知（钻石减少当前剩余冷却）。
func notify_ball_attacked() -> void:
	_trait.notify_ball_attacked()


## 减少所有技能栏位当前剩余冷却；不影响基础冷却、生效状态或热量。
func reduce_skill_cooldowns(seconds: float) -> void:
	_skill_loadout.reduce_cooldowns(seconds)


## 尝试释放指定栏位的技能：空栏位、冷却中、持续生效中或行动被锁定时返回 false。
## direction 对普通方向技能是瞄准方向；对指定落点技能是施放者指向落点的相对向量，长度表示距离。
## 火箭冲撞期间：无位移词条的近战技能直接释放且不停止冲撞；近战且带位移词条的技能返回 false；
## 其他技能仍先进入惯性减速并继续尝试释放。
func try_use_skill(slot: int, direction: Vector2 = Vector2.ZERO) -> bool:
	if slot < 0 or slot >= _skill_loadout.slot_count() or is_skill_use_locked():
		return false
	var skill := get_skill(slot)
	if skill == null or get_skill_cooldown_left(slot) > 0.0 or is_skill_active(slot):
		return false
	if is_rocket_charge_active():
		if slot == _rocket_charge.slot:
			return false
		if skill.has_tag(Skill.TAG_MELEE):
			if skill.has_tag(Skill.TAG_MOVEMENT):
				return false
		else:
			_start_rocket_deceleration()

	if direction.is_zero_approx():
		direction = facing
	if skill.uses_hold():
		return begin_skill_hold(slot, direction)
	var previous_action_direction := _visual_action_direction
	var previous_stationary_facing := _visual_stationary_facing
	_record_visual_action_direction(direction)
	if skill.activate(self, slot, direction):
		_on_skill_release_succeeded(slot, skill)
		return true
	_visual_action_direction = previous_action_direction
	_visual_stationary_facing = previous_stationary_facing
	return false


## 技能栏位总数。
func get_skill_slot_count() -> int:
	return _skill_loadout.slot_count()


## 指定栏位解析出的技能；空栏位或越界时返回 null。
func get_skill(slot: int) -> Skill:
	return _skill_loadout.get_skill(slot)


## 指定栏位的剩余冷却；0 表示没有冷却（仍可能因持续生效或行动锁定而不可用）。
func get_skill_cooldown_left(slot: int) -> float:
	return _skill_loadout.get_cooldown(slot)


## 指定栏位是否仍在持续生效；越界时返回 false。
func is_skill_active(slot: int) -> bool:
	return _skill_loadout.is_active(slot)


## 供专属运行时设置栏位的持续生效标记。
func set_skill_active(slot: int, value: bool) -> void:
	_skill_loadout.set_active(slot, value)


## 开始指定栏位的冷却；由具体技能在释放时或效果结束时调用。
func start_skill_cooldown(slot: int, seconds: float) -> void:
	if debug_zero_cooldown:
		return
	var duration := _trait.modify_skill_cooldown(get_skill(slot), maxf(seconds, 0.0))
	if duration > 0.0 and slot >= 0 and slot < skill_cooldown_multipliers.size():
		duration *= skill_cooldown_multipliers[slot]
	_skill_loadout.start_cooldown(slot, duration)


## 指定栏位的当前热量；没有热量机制或越界时返回 0。
func get_skill_heat(slot: int) -> float:
	return _skill_loadout.get_heat(slot)


## 指定栏位的热量上限；没有热量机制时返回 0。
func get_skill_max_heat(slot: int) -> float:
	return _skill_loadout.get_max_heat(slot)


## 指定栏位热量占上限的比例；未装备热量技能时返回 -1，供 HUD 判断是否显示热量条。
func get_overdrive_heat_ratio() -> float:
	return _skill_loadout.get_heat_ratio()


## 增加指定栏位的热量并夹在上限内；供击球命中与技能自身调用。
func add_skill_heat(slot: int, amount: float) -> float:
	return _skill_loadout.add_heat(slot, amount)


## 消耗指定栏位的热量；不足时不消耗并返回 false。
func consume_skill_heat(slot: int, amount: float) -> bool:
	return _skill_loadout.consume_heat(slot, amount)


## 开始“下一次普通击球强化”：记录球速倍率与击球时的震荡冲击参数，并标记该技能栏位生效中。
## 已有强化或栏位无效时返回 false；冷却由技能自身在施放时启动。
func start_strike_enchant(
	slot: int,
	kick_speed_multiplier: float,
	shock_radius: float,
	shock_damage: float,
	shock_knockback_speed: float,
	shock_visual_duration: float
) -> bool:
	if slot < 0 or slot >= get_skill_slot_count() or _strike_enchant_active or is_skill_active(slot):
		return false
	_strike_enchant_active = true
	_strike_enchant_slot = slot
	_strike_enchant_kick_speed_multiplier = maxf(kick_speed_multiplier, 0.0)
	_strike_enchant_shock_radius = maxf(shock_radius, 0.0)
	_strike_enchant_shock_damage = maxf(shock_damage, 0.0)
	_strike_enchant_shock_knockback_speed = maxf(shock_knockback_speed, 0.0)
	_strike_enchant_shock_visual_duration = maxf(shock_visual_duration, 0.0)
	set_skill_active(slot, true)
	queue_redraw()
	return true


## 是否仍有待消耗的下一次普通击球强化。
func has_strike_enchant() -> bool:
	return _strike_enchant_active


## 清除尚未消耗的强化并解除栏位生效标记；不开始冷却（冷却在施放时已开始）。
func _finish_strike_enchant() -> void:
	if not _strike_enchant_active:
		return
	var slot := _strike_enchant_slot
	_strike_enchant_active = false
	_strike_enchant_slot = -1
	_strike_enchant_kick_speed_multiplier = 1.0
	_strike_enchant_shock_radius = 0.0
	_strike_enchant_shock_damage = 0.0
	_strike_enchant_shock_knockback_speed = 0.0
	_strike_enchant_shock_visual_duration = 0.0
	if slot >= 0:
		set_skill_active(slot, false)
	queue_redraw()


## 开始一项加速效果；结束时由运行时清除生效标记并开始该栏位冷却。
func start_speed_boost(multiplier: float, duration: float, slot: int, cooldown_after: float) -> bool:
	return _speed_boost.start_timed(multiplier, duration, slot, cooldown_after)

## 开始不绑定技能栏位的外部加速（例如队友的蝶舞）；不会改变任何栏位生效状态或触发其冷却。
func start_external_speed_boost(multiplier: float, duration: float) -> bool:
	return _speed_boost.start_external(multiplier, duration)

## 开始由热量维持的过载加速：没有固定时长，热量耗尽时结束并开始该栏位冷却。
func start_overdrive_speed_boost(
	multiplier: float, drain_per_second: float, slot: int, cooldown_after: float
) -> bool:
	return _speed_boost.start_overdrive(multiplier, drain_per_second, slot, cooldown_after)

## 当前移动速度倍率：加速效果、寒冷减速与失衡特质实时共同生效；多个加速取最大值，寒冷统一减速 35%。
func get_move_speed_multiplier() -> float:
	return _speed_boost.get_multiplier() * get_chill_multiplier() * _trait.get_move_speed_multiplier(is_imbalanced())

## 当前体型碰撞半径；供技能按体型判断矩形命中范围。
func get_body_radius() -> float:
	var body_circle := body_shape.shape as CircleShape2D
	return body_circle.radius if body_circle != null else _base_body_radius

## 作者设计试验场用：修改 body_scale 后立即按新体型同步碰撞体、外观与攻击范围。
func refresh_body_scale() -> void:
	_sync_body_scale()
	_sync_attack_range()
	queue_redraw()

## 调试用：替换指定栏位的技能并立即使其就绪，同时清空该栏位旧冷却与正在生效的状态。
## 第二栏位不受影响；已放出的飞弹/屏障仅清理来源为该栏位的效果。
func replace_skill_slot(slot: int, skill: Skill) -> void:
	if slot < 0 or slot >= _skill_loadout.slot_count():
		return

	_skill_action.cancel_for_slot(slot)
	_jump.finish_for_slot(slot)
	_chained_jump_ai_offset = Vector2.ZERO
	_fly_kick.finish_for_slot(slot)
	_roll_attack.finish_for_slot(slot)
	if is_rocket_charge_active() and _rocket_charge.slot == slot:
		_finish_rocket_charge()
	_dash.finish_for_slot(slot)
	_devour.finish_for_slot(slot)

	_remove_speed_boosts_for_slot(slot)
	if _strike_enchant_active and _strike_enchant_slot == slot:
		_finish_strike_enchant()
	_skill_loadout.replace_slot(slot, skill)
	_dismiss_skill_effects_from_slot(slot)

## 移除指定栏位正在生效的加速，不开始冷却。
func _remove_speed_boosts_for_slot(slot: int) -> void:
	_speed_boost.remove_for_slot(slot)

## 清理由指定栏位放出的飞弹、屏障与球状态；只处理属于本单位的临时技能效果。
func _dismiss_skill_effects_from_slot(slot: int) -> void:
	if not is_inside_tree():
		return
	for effect in get_tree().get_nodes_in_group(SKILL_EFFECT_GROUP):
		if effect == null or effect.get("owner_unit") != self:
			continue
		if int(effect.get("source_slot")) != slot:
			continue
		if effect.has_method("dismiss"):
			effect.call("dismiss")
	for node in get_tree().get_nodes_in_group(Ball.GROUP_NAME):
		var ball := node as Ball
		if ball != null:
			ball.notify_owner_slot_replaced(self, slot)

## 尝试击打：冷却中或前摇/击退/飞踢中返回 false；否则进入冷却，并击打攻击范围内所有球。
## 跳跃空中仍可击打，且不会打断跳跃位移。
## direction 为零向量时沿用 _get_kick_direction()（玩家仍指向鼠标，AI 可显式指定瞄准方向）。
## power_scale 缩放由攻击力换算的击球初速，供 AI 表现触球质量；最终初速仍受绝对球速下限约束，默认 1 不改变玩家手感。
## 没有球在范围内也会进入冷却；返回本次按下当帧是否击中了球。
## AI 队友与敌人走本方法：只在按下当帧按显示攻击范围判定，没有宽容窗口或额外半径。
func try_strike(direction: Vector2 = Vector2.ZERO, power_scale: float = 1.0) -> bool:
	return _begin_strike(direction, power_scale, false)


## 本机玩家输入的普攻：在普通击打结算上启用仅玩家生效的宽松判定——
## 实际查球半径比显示攻击圈略大，且按下后的短窗口内进入范围的球仍算本次击球；
## 窗口内一旦命中立即关闭，同一次普攻不会对同一颗球重复结算。
func try_player_strike(direction: Vector2 = Vector2.ZERO, power_scale: float = 1.0) -> bool:
	return _begin_strike(direction, power_scale, true)


## 当前按住技能是否可被普通攻击打断（D-252，当前为牵引光束）。
func can_strike_interrupt_charge() -> bool:
	if not _skill_action.has_charge():
		return false
	for index in range(get_skill_slot_count()):
		if is_skill_charging(index):
			var skill := get_skill(index)
			return skill != null and skill.can_be_interrupted_by_strike()
	return false


## 普通攻击按下时取消可打断的按住技能（不释放、不开始冷却）；返回是否执行了打断。
func _interrupt_charge_for_strike() -> bool:
	if not can_strike_interrupt_charge():
		return false
	_skill_action.cancel()
	return true


## 普攻共用入口；player_lenient 为真时（仅 Player 的键鼠输入）启用额外半径与宽容补判窗口。
func _begin_strike(direction: Vector2, power_scale: float, player_lenient: bool) -> bool:
	if is_stunned() or is_frozen_state():
		return false
	# 可移动蓄力仍占用攻击动作：可走位，但蓄力完成前不能普通击打；
	# 可被普通攻击打断的按住技能（牵引光束）先取消蓄力与效果，本次普攻照常结算（D-252）。
	if _skill_action.has_charge() and not _interrupt_charge_for_strike():
		return false
	# 冲锋中普通攻击：先主动停止冲锋（进入惯性减速），本次不进行击打。
	if is_rocket_charge_active():
		request_stop_rocket_charge()
		return false
	if _strike_cooldown_left > 0.0 or is_strike_locked():
		return false

	_record_visual_action_direction(direction)
	_strike_cooldown_left = 0.0 if debug_zero_cooldown else strike_cooldown
	_play_strike_flash()

	var radius_bonus := _get_player_strike_radius_bonus() if player_lenient else 0.0
	var hit_balls := _collect_strike_balls(radius_bonus)
	var hit_ball := not hit_balls.is_empty()
	if hit_ball:
		_resolve_strike_ball_hits(hit_balls, direction, power_scale)
	elif player_lenient and _get_player_strike_grace_duration() > 0.0:
		# 按下当帧空挥：保留本次挥击参数，随后几帧由 _tick_strike_grace() 扩大范围补判。
		_strike_grace_left = _get_player_strike_grace_duration()
		_strike_grace_direction = direction
		_strike_grace_power_scale = power_scale
	_damage_enemy_turrets_in_range()
	struck.emit(self, hit_ball)
	return hit_ball


## 收集本次普攻可踢的球：先取 AttackRange 当前重叠体（显示半径内，AI 与旧行为走这里）；
## 冰冻状态的角色被视为球，与球一样可被普通击打踢飞。
func _is_strike_ball_target(body: Object) -> bool:
	if body is Ball:
		return not (body as Ball).is_attack_protected()
	if body is Unit:
		var unit := body as Unit
		return unit != self and unit.is_frozen_state()
	return false


## 冰冻状态角色与球共用普攻收集；radius_bonus > 0 时再以“显示攻击半径 + 额外外扩”做圆形物理查询（仅玩家宽松判定），不改变显示圈。
## 外扩量按目标当前速度取连续宽松系数（0..1）：低速或静止目标系数为 0，严格按显示攻击圈判定，避免静止时看出实际范围比显示圈大。
func _collect_strike_balls(radius_bonus: float) -> Array[Node2D]:
	var balls: Array[Node2D] = []
	var base_overlap_ids: Dictionary = {}
	for body in attack_range.get_overlapping_bodies():
		var overlap_ball := body as Node2D
		if overlap_ball == null or not _is_strike_ball_target(overlap_ball):
			continue
		balls.append(overlap_ball)
		base_overlap_ids[overlap_ball.get_instance_id()] = true
	if radius_bonus <= 0.0:
		return balls

	var world := get_world_2d()
	if world == null:
		return balls
	var query_circle := CircleShape2D.new()
	query_circle.radius = get_attack_radius() + radius_bonus
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = query_circle
	query.transform = Transform2D(0.0, global_position)
	query.collision_mask = attack_range.collision_mask
	query.collide_with_bodies = true
	query.collide_with_areas = false
	query.exclude = [get_rid()]
	for result in world.direct_space_state.intersect_shape(query, 32):
		var ball := result.get("collider") as Node2D
		if ball == null or not _is_strike_ball_target(ball) or balls.has(ball):
			continue
		if base_overlap_ids.has(ball.get_instance_id()):
			continue
		var leniency := _get_player_strike_leniency(_get_strike_target_speed(ball))
		if leniency <= 0.0:
			continue
		# 外扩圈只是粗筛；实际命中半径按目标当前速度折算后的外扩量，保持“圆心距 ≤ 攻击半径 + 目标半径”的圆重叠口径。
		var reach := get_attack_radius() + _get_strike_target_radius(ball) + radius_bonus * leniency
		if global_position.distance_squared_to(ball.global_position) > reach * reach:
			continue
		balls.append(ball)
	return balls


## 普攻可击目标（球或冰冻角色）当前速度大小，用于计算连续宽松系数。
func _get_strike_target_speed(target: Node2D) -> float:
	if target is Ball:
		return (target as Ball).velocity.length()
	if target is Unit:
		return (target as Unit).velocity.length()
	return 0.0


## 普攻可击目标（球或冰冻角色）自身碰撞半径，与圆心距一起组成圆重叠判定。
func _get_strike_target_radius(target: Node2D) -> float:
	if target is Ball:
		return (target as Ball).get_radius()
	if target is Unit:
		return (target as Unit).get_body_radius()
	return 0.0


## 结算一次普攻实际踢中的一批球/冰冻角色：逐个踢出、积攒热量并在附魔待发时消耗一次震荡附魔。
func _resolve_strike_ball_hits(
	hit_balls: Array[Node2D], direction: Vector2, power_scale: float
) -> void:
	if hit_balls.is_empty():
		return
	var enchanted := _strike_enchant_active
	var kick_speed_multiplier := (
		maxf(_strike_enchant_kick_speed_multiplier, 0.0) if enchanted else 1.0)
	for ball in hit_balls:
		if ball == null or not is_instance_valid(ball):
			continue
		_kick(ball, direction, power_scale, kick_speed_multiplier)
	_gain_heat_from_ball_hit()
	if enchanted:
		_apply_strike_enchant_to_balls(hit_balls)


## 推进玩家普攻宽容窗口：窗口内每帧用扩大后的实际判定圈补判一次；
## 命中任意球立即结算并关闭窗口，因此同一次普攻对同一颗球最多踢一次。
func _tick_strike_grace(delta: float) -> void:
	if _strike_grace_left <= 0.0:
		return
	var hit_balls := _collect_strike_balls(_get_player_strike_radius_bonus())
	if not hit_balls.is_empty():
		_strike_grace_left = 0.0
		var direction := _strike_grace_direction
		var power_scale := _strike_grace_power_scale
		_strike_grace_direction = Vector2.ZERO
		_resolve_strike_ball_hits(hit_balls, direction, power_scale)
		strike_grace_hit.emit(self)
		return
	_strike_grace_left = maxf(_strike_grace_left - delta, 0.0)
	if _strike_grace_left <= 0.0:
		_strike_grace_direction = Vector2.ZERO


## 玩家普攻实际查球半径相对显示攻击圈的额外外扩距离（像素）；基类与 AI 为 0，由 Player 覆盖。
func _get_player_strike_radius_bonus() -> float:
	return 0.0


## 玩家普攻外扩的连续宽松系数（0..1）：由 Player 按目标当前速度线性映射；基类与 AI 恒为 0。
func _get_player_strike_leniency(target_speed: float) -> float:
	return 0.0


## 玩家普攻空挥后的宽容补判时长（秒）；基类与 AI 为 0，由 Player 覆盖为“前几帧”窗口。
func _get_player_strike_grace_duration() -> float:
	return 0.0


## 强化击球命中球后：先按施放者队伍结算一次球心重攻击冲击（不算球的震荡冲击），再给球叠一层震荡状态。
func _apply_strike_enchant_to_balls(struck_balls: Array[Node2D]) -> void:
	if not _strike_enchant_active:
		return
	var slot := _strike_enchant_slot
	var radius := _strike_enchant_shock_radius
	var damage := _strike_enchant_shock_damage
	var knockback_speed := _strike_enchant_shock_knockback_speed
	var visual_duration := _strike_enchant_shock_visual_duration
	_finish_strike_enchant()
	for ball in struck_balls:
		if ball == null or not is_instance_valid(ball) or not (ball is Ball):
			continue
		var real_ball := ball as Ball
		ShockStatus.resolve_shock(
			real_ball, radius, damage, knockback_speed, team, self,
			visual_duration, self, slot)
		var status := real_ball.get_status(ShockStatus.STATUS_ID) as ShockStatus
		if status == null:
			status = ShockStatus.new()
			real_ball.add_status(status)
		status.add_stack({
			"damage": damage,
			"knockback_speed": knockback_speed,
			"radius": radius,
			"visual_duration": visual_duration,
			"owner_ref": weakref(self),
			"source_slot": slot,
			"source_team": team,
		})
		real_ball.notify_status_changed()


## 普通击打命中球时为已装备且未生效的过载类技能积攒热量。
func _gain_heat_from_ball_hit() -> void:
	_skill_loadout.gain_ball_hit_heat()

## 普通击打范围内有敌方炮台时对其造成一次不吃击退的伤害；炮台不阻挡球，因此可与击球同时发生。
func _damage_enemy_turrets_in_range() -> void:
	if turret_strike_damage <= 0.0 or not is_inside_tree():
		return
	var world := get_world_2d()
	if world == null:
		return
	var circle := CircleShape2D.new()
	circle.radius = get_attack_radius()
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = circle
	query.transform = Transform2D(0.0, global_position)
	query.collision_mask = 4
	query.collide_with_bodies = true
	var excluded: Array[RID] = [get_rid()]
	query.exclude = excluded
	for result in world.direct_space_state.intersect_shape(query, 16):
		var turret: Object = result.get("collider")
		if not _is_enemy_turret(turret):
			continue
		(turret as Node).call("take_damage", turret_strike_damage)

## 攻击时外观闪白，并在击打冷却时长内渐变恢复为当前底色（强控状态下为灰色）。
func _play_strike_flash() -> void:
	if visual == null:
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()

	visual.color = Color.WHITE
	var base_color := _get_visual_base_color()
	if strike_cooldown <= 0.0:
		visual.color = base_color
		return

	_flash_tween = create_tween()
	_flash_tween.tween_property(visual, "color", base_color, strike_cooldown)

## 停止攻击闪白并立即恢复为当前底色；由重置状态与重新着色调用。
func _stop_strike_flash() -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = null
	if visual != null:
		visual.color = _get_visual_base_color()

## 当前外观底色：强控状态下由队伍本色向灰色偏移，否则为队伍本色。
func _get_visual_base_color() -> Color:
	if not is_hard_controlled():
		return _body_color
	var gray := _body_color.get_luminance()
	var gray_color := Color(gray, gray, gray, _body_color.a)
	return _body_color.lerp(gray_color, clampf(hard_control_gray_strength, 0.0, 1.0))

## 强控状态切换时同步外观灰显；攻击闪白补间进行中则按剩余时间继续过渡到新底色。
func _sync_hard_control_visual() -> void:
	var grayed := is_hard_controlled()
	if grayed == _visual_grayed:
		return
	_visual_grayed = grayed
	_refresh_visual_color()

## 按当前底色刷新外观；若闪白补间仍在进行，重新接续剩余时间。
func _refresh_visual_color() -> void:
	if visual == null:
		return
	var target := _get_visual_base_color()
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
		_flash_tween = null
		var remaining := maxf(_strike_cooldown_left, 0.0)
		if remaining > 0.0:
			_flash_tween = create_tween()
			_flash_tween.tween_property(visual, "color", target, remaining)
			return
	visual.color = target

## 当前普通状态下的外观主色；同队召唤物据此同步队伍配色。
func get_body_color() -> Color:
	return _body_color

## 当前实际外观颜色（含闪白、强控灰显等）；3D 表现层只读同步用。
func get_visual_color() -> Color:
	if visual != null:
		return visual.color
	return _body_color


## 由表现层读取的当前朝向：击退时背对击退方向，优先使用玩家实时瞄准，再使用蓄力方向与实际朝向。
## 该结果只供 3D 转身使用，不写回 `facing`，不参与判定、AI 或技能结算。
func get_visual_facing_direction() -> Vector2:
	if is_knocked_back() and _knockback_velocity.length_squared() > 0.000001:
		return -_knockback_velocity.normalized()
	var live_aim := get_visual_live_aim_direction()
	if not live_aim.is_zero_approx():
		return live_aim
	if (
		_skill_action != null
		and _skill_action.has_action_lock()
		and not _visual_action_direction.is_zero_approx()
	):
		return _visual_action_direction
	# 普通攻击或定向技能释放后，若尚未重新移动，则保持该次攻击/技能朝向，而不是回到最后移动方向。
	if not _visual_stationary_facing.is_zero_approx():
		return _visual_stationary_facing
	return facing.normalized() if not facing.is_zero_approx() else Vector2.RIGHT


## 玩家实时瞄准或正在蓄力的方向；没有这样的方向时返回零向量。
func get_visual_live_aim_direction() -> Vector2:
	if not _visual_aim_direction.is_zero_approx():
		return _visual_aim_direction
	if _skill_loadout != null:
		for slot in get_skill_slot_count():
			if is_skill_charging(slot):
				var charge_direction := get_skill_charge_direction(slot)
				if not charge_direction.is_zero_approx():
					return charge_direction.normalized()
	return Vector2.ZERO


## 最近一次主动攻击或技能结算时记录的期望朝向；供一次性动作在播放期间保持面向。
func get_visual_action_direction() -> Vector2:
	return _visual_action_direction


## 玩家瞄准预览期间实时写入表现朝向；仅影响 3D 外观，不改变逻辑 facing。
func set_visual_aim_direction(direction: Vector2) -> void:
	_visual_aim_direction = direction.normalized() if not direction.is_zero_approx() else Vector2.ZERO


func clear_visual_aim_direction() -> void:
	_visual_aim_direction = Vector2.ZERO


## 零方向动作沿用单位默认瞄准；玩家可在子类中给出鼠标方向，AI/普通单位使用逻辑 facing。
func _get_visual_default_aim_direction() -> Vector2:
	return facing


func _resolve_visual_action_direction(direction: Vector2) -> Vector2:
	var resolved := direction
	if resolved.is_zero_approx():
		resolved = _get_visual_default_aim_direction()
	if resolved.is_zero_approx():
		resolved = facing
	return resolved.normalized() if not resolved.is_zero_approx() else Vector2.RIGHT


func _record_visual_action_direction(direction: Vector2) -> void:
	var resolved := _resolve_visual_action_direction(direction)
	_visual_action_direction = resolved
	_visual_stationary_facing = resolved


## 跳跃、冲刺、冲撞、滚动等位移状态更新前进方向时调用：同步逻辑朝向并清除静止保持的攻击朝向，静止后按位移方向显示。
func set_motion_facing(direction: Vector2) -> void:
	if direction.is_zero_approx():
		return
	facing = direction
	_visual_stationary_facing = Vector2.ZERO


## 定向技能在释放或飞行期间持续调整攻击朝向时调用：同步逻辑朝向与该次攻击朝向（含静止保持），不改变判定或其他状态。
func set_attack_facing(direction: Vector2) -> void:
	if direction.is_zero_approx():
		return
	var resolved := direction.normalized()
	facing = resolved
	_visual_action_direction = resolved
	_visual_stationary_facing = resolved


## 当前是否处于跳跃滞空；只读供 3D 表现层计算模型抬升。
func is_jump_active() -> bool:
	return _jump != null and _jump.is_active()

## 跳跃起点（世界坐标）；未跳跃时返回当前位置。
func get_jump_start_position() -> Vector2:
	if _jump != null and _jump.is_active():
		return _jump.get_start_position()
	return global_position

## 跳跃落点（世界坐标）；未跳跃时返回当前位置。
func get_jump_target_position() -> Vector2:
	if _jump != null and _jump.is_active():
		return _jump.get_target_position()
	return global_position

## 设置角色正常外观颜色（用于敌我着色）；同时结束正在进行的闪白。
func set_body_color(color: Color) -> void:
	_body_color = color
	_stop_strike_flash()

## 同步等级与经验进度；溢出经验原样保留，数值未变化时不重复发信号。重新开球不会清空这些数据。
func set_level_progress(new_level: int, new_experience: int, new_experience_to_next_level: int) -> void:
	var clamped_level := maxi(new_level, 1)
	var clamped_next := maxi(new_experience_to_next_level, 1)
	var clamped_experience := maxi(new_experience, 0)
	if level == clamped_level and experience == clamped_experience and experience_to_next_level == clamped_next:
		return

	level = clamped_level
	experience = clamped_experience
	experience_to_next_level = clamped_next
	experience_changed.emit(level, experience, experience_to_next_level)

## 攻击范围内当前是否有球；供外部控制器判断是否击打，避免空挥进入冷却。
func has_ball_in_attack_range() -> bool:
	for body in attack_range.get_overlapping_bodies():
		if _is_strike_ball_target(body):
			return true
	return false

## 当前攻击范围半径；由 _sync_attack_range() 同步后的攻击范围形状给出。
func get_attack_radius() -> float:
	var attack_circle := attack_shape.shape as CircleShape2D
	return attack_circle.radius if attack_circle != null else 0.0

## 距离冷却结束还有多久；0 表示可以立即击打。
func get_strike_cooldown_left() -> float:
	return _strike_cooldown_left

## 当前生命值。
func get_health() -> float:
	return health

## 当前是否处于生命值归零后的失衡状态。
func is_imbalanced() -> bool:
	return _imbalanced

## 当前生命值对应的受击击退初速度倍率：满血到空血按生命比例插值；失衡时取失衡倍率。
func get_hit_knockback_multiplier() -> float:
	if _imbalanced:
		return maxf(imbalance_knockback_multiplier, 0.0)
	var health_ratio := 0.0
	if max_health > 0.0:
		health_ratio = clampf(health / max_health, 0.0, 1.0)
	return lerpf(
		maxf(empty_health_knockback_multiplier, 0.0),
		maxf(full_health_knockback_multiplier, 0.0),
		health_ratio)


## 按当前全局击退参数估算给定击退初速度的总滑行距离，单位：像素；供 AI 评估击退位移。
func get_knockback_distance(speed: float) -> float:
	var decay_time := maxf(knockback_decay_time, 0.0)
	var stop_speed := _get_knockback_stop_speed()
	if decay_time <= 0.0 or speed <= stop_speed:
		return 0.0
	return decay_time * (speed - stop_speed)


## 按当前全局击退参数估算给定击退初速度造成的控制时长，单位：秒；供 AI 评估击退时机。
func get_knockback_control_time(speed: float) -> float:
	var decay_time := maxf(knockback_decay_time, 0.0)
	var stop_speed := _get_knockback_stop_speed()
	if decay_time <= 0.0 or speed <= stop_speed:
		return 0.0
	return decay_time * log(speed / stop_speed)

## 推进生命自动恢复：未失衡时延迟后缓慢恢复；失衡时先等待解除，再快速恢复。
func _tick_health_recovery(delta: float) -> void:
	# 灼伤会阻止呼吸回血，也阻止失衡后的快速自动恢复；治疗弹等主动治疗不受影响。
	if is_burning():
		return
	_time_since_last_hit += delta

	if _imbalanced:
		if _time_since_last_hit < maxf(imbalance_recovery_delay, 0.0):
			return
		_imbalanced = false
		_fast_recovering = true

	if _fast_recovering:
		if health >= max_health:
			_fast_recovering = false
			return
		heal(maxf(imbalance_recovery_per_second, 0.0) * delta)
		if health >= max_health:
			_fast_recovering = false
		return

	if _time_since_last_hit >= maxf(health_regen_delay, 0.0):
		heal(maxf(health_regen_per_second, 0.0) * delta)

## 记录一次受击：重置恢复等待，并结束可能正在进行的快速恢复。
func _register_hit() -> void:
	_time_since_last_hit = 0.0
	_fast_recovering = false

## 设置生命值并夹在 0 与 max_health 之间；值变化时通知 UI 并重绘血条。
func set_health(value: float) -> void:
	var clamped := clampf(value, 0.0, max_health)
	if is_equal_approx(health, clamped):
		return
	health = clamped
	health_changed.emit(health, max_health)
	queue_redraw()

## 扣除生命值；负数或零不生效，生命值不会低于 0；归零时进入失衡。
## source 只用于受击归属与统计；实际扣血时发出 damaged（不含被生命值下限截掉的溢出部分）。
func take_damage(amount: float, source: Unit = null) -> void:
	if amount <= 0.0 or debug_invulnerable or _devour_held:
		return
	_register_hit()
	var final_amount := amount * _trait.get_damage_taken_multiplier()
	var health_before := health
	set_health(health - final_amount)
	var actual_damage := health_before - health
	if actual_damage > 0.0:
		damaged.emit(actual_damage, source)
	if health <= 0.0:
		_imbalanced = true
		_devour.on_caster_health_empty()

## 持续生命流失（吞噬吞敌期间）：只扣血并重置恢复等待，不发出受击信号、不播放受击动画、不计入受击统计；
## 生命归零时同样先吐出吞下的敌人再进入失衡。
func apply_health_drain(amount: float) -> void:
	if amount <= 0.0 or debug_invulnerable or _devour_held:
		return
	_register_hit()
	set_health(health - amount)
	if health <= 0.0:
		_imbalanced = true
		_devour.on_caster_health_empty()

## 恢复生命值；负数或零不生效，生命值不会超过 max_health。
func heal(amount: float) -> void:
	if amount <= 0.0:
		return
	set_health(health + amount)

## 恢复满血并清除失衡与恢复进度；初始化与重新开球时调用。
func reset_health() -> void:
	health = max_health
	_imbalanced = false
	_fast_recovering = false
	_time_since_last_hit = 0.0
	health_changed.emit(health, max_health)
	queue_redraw()

## 调试用：强制进入失衡（生命值归零、清除快速恢复并重置受击计时）或恢复满血并退出失衡；只给作者工具调用。
func set_debug_imbalanced(enabled: bool) -> void:
	if enabled:
		if _imbalanced and health <= 0.0 and not _fast_recovering:
			return
		_register_hit()
		_imbalanced = true
		set_health(0.0)
	else:
		reset_health()

## 清空移动、速度、击打冷却与临时行动状态；由球场控制器在重新开球时调用。
## 技能冷却不在此处重置，开球或进球不会清掉它；正在生效的加速会结束并按规则开始冷却。
func reset_state() -> void:
	if _devour_held:
		end_devour_hold(_devour_holder)
	_devour.finish_all()
	move_direction = Vector2.ZERO
	velocity = Vector2.ZERO
	_visual_aim_direction = Vector2.ZERO
	_visual_action_direction = Vector2.ZERO
	_visual_stationary_facing = Vector2.ZERO
	_strike_cooldown_left = 0.0
	_strike_grace_left = 0.0
	_strike_grace_direction = Vector2.ZERO
	_cancel_skill_action()
	_clear_knockback_state()
	_stun_remaining = 0.0
	_finish_jump()
	_chained_jump_ai_offset = Vector2.ZERO
	_finish_fly_kick()
	_finish_roll_attack()
	_finish_dash()
	_finish_rocket_charge()
	_rocket_charge.clear_carrier()
	_finish_all_speed_boosts()
	_finish_strike_enchant()
	_skill_loadout.clear_turrets()
	_skill_loadout.clear_active()
	_trait.reset()
	clear_status_effects()
	_stop_strike_flash()
	_sync_hard_control_visual()

## 按体型倍率同步碰撞体与外观尺寸；基础半径取场景里配置的碰撞半径。
func _sync_body_scale() -> void:
	var body_circle := body_shape.shape as CircleShape2D
	if body_circle == null:
		return

	if _base_body_radius <= 0.0:
		_base_body_radius = body_circle.radius

	var scaled_body := body_circle.duplicate() as CircleShape2D
	scaled_body.radius = _base_body_radius * maxf(body_scale, 0.01)
	body_shape.shape = scaled_body
	if visual != null:
		visual.scale = Vector2.ONE * maxf(body_scale, 0.01)

## 按体型（碰撞半径）与倍率同步攻击范围半径，避免场景里重复配置。
func _sync_attack_range() -> void:
	var attack_circle := attack_shape.shape as CircleShape2D
	if attack_circle == null or _base_body_radius <= 0.0:
		return

	var scaled := attack_circle.duplicate() as CircleShape2D
	scaled.radius = _base_body_radius * maxf(body_scale, 0.01) * attack_range_scale
	attack_shape.shape = scaled

## 把球沿击球方向踢出；初速由攻击力、触球力量倍率与绝对球速下限共同决定。显式传入的方向优先于模板默认方向。
## speed_multiplier 供强化击球放大换算后的初速；普通击球保持 1。
func _kick(
	ball: Node2D, direction: Vector2 = Vector2.ZERO, power_scale: float = 1.0,
	speed_multiplier: float = 1.0
) -> void:
	var kick_direction := direction
	if kick_direction.is_zero_approx():
		kick_direction = _get_kick_direction(ball)
	if kick_direction.is_zero_approx():
		kick_direction = facing
	var kick_speed := get_kick_speed(power_scale) * maxf(speed_multiplier, 0.0)
	if ball is Ball:
		(ball as Ball).redirect(kick_speed, kick_direction, self, true)
	elif ball is Unit:
		(ball as Unit).redirect_as_ball(kick_speed, kick_direction, self, true)

## 把指定攻击力按当前攻击力—球速规则换算为击球初速；普通击打与技能对球共用。
## 攻击力相对 base_attack_power 的比例先按 attack_power_speed_influence 向 1 收缩，
## 再乘以 base_kick_speed 与 power_scale，最后与绝对球速下限取较大值；不关联移动速度。
func get_kick_speed_for_attack_power(effective_attack_power: float, power_scale: float = 1.0) -> float:
	var attack_speed := 0.0
	if base_attack_power > 0.0:
		var ratio := maxf(effective_attack_power, 0.0) / base_attack_power
		var softened_ratio := 1.0 + (ratio - 1.0) * clampf(attack_power_speed_influence, 0.0, 1.0)
		attack_speed = base_kick_speed * maxf(softened_ratio, 0.0)
		attack_speed *= maxf(power_scale, 0.0)
	return maxf(attack_speed, maxf(min_kick_speed, 0.0))

## 换算普通击打初速：攻击力部分按 power_scale 缩放，再与绝对球速下限取较大值，不关联移动速度。
func get_kick_speed(power_scale: float = 1.0) -> float:
	return get_kick_speed_for_attack_power(attack_power, power_scale)

## 技能伤害 = 强化后的基础伤害 + 攻击力 × 强化后的技能倍率；对角色、炮台与球统一按此计算。
func get_skill_damage(
	base_damage: float = 0.0, multiplier: float = 1.0, slot: int = -1
) -> float:
	var base_multiplier := _enhancement_multiplier(skill_base_damage_multipliers, slot)
	var attack_multiplier := _enhancement_multiplier(skill_attack_multipliers, slot)
	return maxf(base_damage, 0.0) * base_multiplier \
		+ maxf(attack_power, 0.0) * maxf(multiplier, 0.0) * attack_multiplier


## 技能对球初速：把最终技能伤害作为有效攻击力，按与普通击打相同的规则换算。
func get_skill_ball_kick_speed(
	base_damage: float = 0.0, multiplier: float = 1.0, slot: int = -1
) -> float:
	return get_kick_speed_for_attack_power(get_skill_damage(base_damage, multiplier, slot))

## 技能击退初速 = 技能伤害 × 击退倍率 × 基础击退参数。
func get_skill_knockback_speed(
		base_damage: float = 0.0,
		multiplier: float = 1.0,
		knockback_multiplier: float = 1.0,
		slot: int = -1) -> float:
	return get_skill_damage(base_damage, multiplier, slot) * maxf(knockback_multiplier, 0.0) \
		* maxf(base_knockback_strength, 0.0)


func _enhancement_multiplier(multipliers: PackedFloat32Array, slot: int) -> float:
	if slot < 0 or slot >= multipliers.size():
		return 1.0
	return maxf(multipliers[slot], 0.0)

## 击球方向；默认从自身指向球，子类可覆盖（如玩家改为指向鼠标）。
func _get_kick_direction(ball: Node2D) -> Vector2:
	return ball.global_position - global_position
