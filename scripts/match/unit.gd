class_name Unit
extends CharacterBody2D

## 比赛中所有踢球单位的基础模板（球员）。
## 行为：八方向移动；朝任意方向击球；击球初速与攻击力正相关。
## 本脚本不读取输入、不判断比赛状态：移动与击打由外部控制器调用。

## 生命值变化时发出；生命值归零不自动触发离场或比赛结果，由后续规则决定。
signal health_changed(current_health: float, max_health: float)

## 单位尝试击打后发出；hit_ball 表示本次是否真正击中了球。
signal struck(striker: Unit, hit_ball: bool)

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
## 飞踢命中范围的占位圈颜色。
const FLY_KICK_RING_COLOR := Color(1.0, 0.65, 0.35, 0.7)
## 过载热量条的填充色与底色。
const OVERDRIVE_HEAT_COLOR := Color(1.0, 0.68, 0.2, 0.95)
const OVERDRIVE_HEAT_BACK_COLOR := Color(0.25, 0.2, 0.12, 0.85)

## 临时技能效果分组；调试切换技能时按来源栏位清理对应飞弹与屏障。
const SKILL_EFFECT_GROUP: StringName = &"skill_effects"

## 队伍标识；由 Pitch 在生成单位前写入，技能据此跳过队友。
const TEAM_OWN: int = 0
const TEAM_ENEMY: int = 1

## 基础最大生命值；当前角色模板不覆盖该值，赛前详情也读取此常量（D-022）。
const BASE_MAX_HEALTH: float = 100.0

## 当前队伍；默认我方，Pitch 生成敌方单位时会改为 TEAM_ENEMY。
var team: int = TEAM_OWN

## 当前比赛地形；由 Pitch 在生成单位前注入，供跳跃落点校验使用。
var terrain_map: TerrainMap

## 显示名；由生成方写入（我方取个体快照，敌方取角色模板）。
@export var display_name: String = ""

## 最大生命值。
@export var max_health: float = BASE_MAX_HEALTH

## 未失衡时，受击后经过多长时间没有再次扣血才开始缓慢恢复。
@export var health_regen_delay: float = 3.0

## 未失衡时的缓慢恢复速率，单位：生命值/秒。
@export var health_regen_per_second: float = 5.0

## 失衡状态下受击时的击退速度倍率；击退时长不变，因此击退距离同比例增加。
@export var imbalance_knockback_multiplier: float = 2.0

## 失衡状态下经过多长时间没有再次受击才退出失衡。
@export var imbalance_recovery_delay: float = 5.0

## 退出失衡后的快速恢复速率，单位：生命值/秒。
@export var imbalance_recovery_per_second: float = 25.0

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

## 攻击力：决定击球初速，数值越大球速越快。
@export var attack_power: float = 50.0

## 攻击力基准值；攻击力等于该值时击球初速为 base_kick_speed。
@export var base_attack_power: float = 50.0

## 体型倍率：缩放角色外观与碰撞体；攻击范围由体型决定，随体型同步。
@export var body_scale: float = 1.0

## 攻击范围 = 体型（碰撞半径） × 该倍率。
@export var attack_range_scale: float = 1.6

## 击打冷却，单位：秒；所有角色统一为 0.7 秒，不随角色浮动（D-072）。
@export var strike_cooldown: float = 0.7

## 普通击打对范围内敌方炮台造成的伤害；炮台不承受击退。
@export var turret_strike_damage: float = 8.0

## 攻击力等于基准值时的击球初速；实际初速 = base_kick_speed × attack_power / base_attack_power。
@export var base_kick_speed: float = 200.0

## 当前移动方向；由外部每帧设置，零向量表示停下。
var move_direction := Vector2.ZERO

## 最近一次非零移动方向；球与自身中心重合时用作击球方向。
var facing := Vector2.RIGHT

## 当前等级与当前等级内的经验；正式流程由 Run 的 UnitProfile 同步，用于 HUD 显示（D-070）。
var level: int = 1
var experience: int = 0
var experience_to_next_level: int = 100

var _strike_cooldown_left := 0.0

## 两个技能栏位解析出的技能；null 表示空栏位或找不到对应技能。
var _skill_slots: Array[Skill] = [null, null]

## 各技能栏位的剩余冷却；不随开球或进球重置。
var _skill_cooldown_left: Array[float] = [0.0, 0.0]

## 各技能栏位是否正在持续生效（如加速）；生效期间不能再次释放该栏位。
var _skill_active: Array[bool] = [false, false]

## 正在生效的移动速度增益；每项包含倍率、剩余时长、栏位与结束后开始的冷却。
var _speed_boosts: Array[Dictionary] = []

## 重攻击造成的击退位移；速度在持续时间内从初始值线性降到零。
var _knockback_velocity := Vector2.ZERO
var _knockback_start_velocity := Vector2.ZERO
var _knockback_duration := 0.0
var _knockback_remaining := 0.0

## 跳跃产生的快速位移；期间不会被攻击命中、可击打并可越过墙体。
var _jump_velocity := Vector2.ZERO
var _jump_start_position := Vector2.ZERO
var _jump_target := Vector2.ZERO
var _jump_remaining := 0.0
## 当前跳跃来自哪个技能栏位；调试替换该栏位技能时用于取消跳跃。
var _jump_slot := -1
## 跳跃期间临时关闭墙体碰撞，结束或取消时恢复。
var _jump_saved_collision_mask := 0
var _jump_mask_disabled := false

## 飞踢产生的冲刺位移；期间每个目标只受一次攻击，撞墙或时间结束后停止。
var _fly_kick_remaining := 0.0
var _fly_kick_velocity := Vector2.ZERO
var _fly_kick_direction := Vector2.RIGHT
var _fly_kick_start_position := Vector2.ZERO
var _fly_kick_slot := -1
var _fly_kick_damage := 0.0
var _fly_kick_knockback_speed := 0.0
var _fly_kick_knockback_duration := 0.0
var _fly_kick_ball_kick_speed := 0.0
var _fly_kick_hit_radius_padding := 0.0
var _fly_kick_hit_ids: Dictionary = {}

## 火箭冲锋：前摇结束后沿固定方向高速移动；撞墙立即停止，主动停止时按减速度保留惯性。
## 冲锋期间不受击退影响，但仍会受到伤害。
var _rocket_charge_remaining := 0.0
var _rocket_charge_direction := Vector2.RIGHT
var _rocket_charge_speed := 0.0
var _rocket_charge_stop_time := 0.0
var _rocket_charge_slot := -1
var _rocket_charge_stopping := false
var _rocket_stop_speed := 0.0
var _rocket_stop_deceleration := 0.0

## 盾击等技能的短距离突进；期间不能移动或使用其他技能。
var _dash_remaining := 0.0
var _dash_velocity := Vector2.ZERO
var _dash_direction := Vector2.RIGHT
var _dash_slot := -1

## 每个技能栏位独立的热量值；只有装备过载类技能的栏位会积攒与消耗。
var _skill_heat: Array[float] = [0.0, 0.0]

## 当前由本单位召唤且仍存活的炮台；用于限制同时存在数量与 AI 观测。
var _active_turrets: Array[Node] = []

## 站定类技能（如重拳前摇）的行动锁；token 用于在被打断或重置后识别失效。
var _action_lock_active := false
var _action_lock_token := 0
## 当前行动锁来自哪个技能栏位；调试替换该栏位技能时用于取消前摇。
var _action_lock_slot := -1

## 按住蓄力技能（如超新星）的当前状态；蓄力期间同样处于行动锁中。
var _charge_active := false
var _charge_slot := -1
var _charge_token := 0
var _charge_direction := Vector2.RIGHT
var _charge_elapsed := 0.0

## 场景里配置的体型基础半径；用于按体型倍率换算，不随倍率变化。
var _base_body_radius := 0.0

## 角色正常状态下的外观颜色；攻击闪白结束后渐变回该颜色。
var _body_color := Color(0.2, 0.7, 1, 1)

## 攻击闪白的渐变补间；再次攻击或重置状态时会重新开始。
var _flash_tween: Tween

## 当前生命值；初始与重新开球后的值由 reset_health() 设为 max_health。
var health: float = 0.0

## 距离上一次受击的累计时间；用于缓慢恢复与解除失衡。
var _time_since_last_hit := 0.0

## 生命值归零后进入的失衡状态；期间受击击退增强，且不进行缓慢恢复。
var _imbalanced := false

## 退出失衡后的快速恢复阶段；回满或再次受击时结束。
var _fast_recovering := false

@onready var body_shape: CollisionShape2D = $CollisionShape2D
@onready var visual: Polygon2D = $Visual
@onready var attack_range: Area2D = $AttackRange
@onready var attack_shape: CollisionShape2D = $AttackRange/CollisionShape2D


func _ready() -> void:
	add_to_group(GROUP_NAME)
	_sync_body_scale()
	_body_color = visual.color
	_sync_attack_range()
	reset_health()


## 绘制攻击范围、技能占位反馈与头顶血条；攻击范围按实际半径画在角色周围。
func _draw() -> void:
	_draw_attack_range()
	_draw_speed_boost_indicator()
	_draw_jump_feedback()
	_draw_fly_kick_feedback()
	_draw_overdrive_heat()

	var bar_rect := Rect2(health_bar_offset - health_bar_size * 0.5, health_bar_size)
	draw_rect(bar_rect.grow(1.0), Color(0.02, 0.03, 0.05, 0.9))
	draw_rect(bar_rect, Color(0.15, 0.18, 0.22, 0.85))

	if max_health <= 0.0:
		return

	var ratio := clampf(health / max_health, 0.0, 1.0)
	if ratio > 0.0:
		draw_rect(Rect2(bar_rect.position, Vector2(bar_rect.size.x * ratio, bar_rect.size.y)), health_bar_color)


## 在角色周围绘制攻击范围：半透明填充加一圈描边，半径与实际攻击范围一致。
func _draw_attack_range() -> void:
	var radius := get_attack_radius()
	if radius <= 0.0:
		return

	var fill_color := health_bar_color
	fill_color.a *= 0.15
	draw_circle(Vector2.ZERO, radius, fill_color)

	var outline_color := health_bar_color
	outline_color.a = 0.7
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, outline_color, 1.0, true)


## 加速生效期间在体型外画一圈占位环；仅表现，不参与判定。
func _draw_speed_boost_indicator() -> void:
	if _speed_boosts.is_empty():
		return
	draw_arc(Vector2.ZERO, get_body_radius() + 5.0, 0.0, TAU, 32, SPEED_BOOST_RING_COLOR, 2.0, true)


## 跳跃空中画起点到当前位置的轨迹与落点圈；仅占位表现，不参与判定。
func _draw_jump_feedback() -> void:
	if _jump_remaining <= 0.0:
		return
	draw_line(_jump_start_position - global_position, Vector2.ZERO, JUMP_TRAIL_COLOR, 2.0, true)
	draw_arc(_jump_target - global_position, get_body_radius() + 3.0, 0.0, TAU, 24, JUMP_LANDING_RING_COLOR, 1.5, true)


## 飞踢冲刺期间画出起点到当前位置的轨迹与命中范围圈；仅占位表现，不参与判定。
func _draw_fly_kick_feedback() -> void:
	if _fly_kick_remaining <= 0.0:
		return
	draw_line(_fly_kick_start_position - global_position, Vector2.ZERO, FLY_KICK_TRAIL_COLOR, 2.0, true)
	draw_arc(Vector2.ZERO, get_body_radius() + _fly_kick_hit_radius_padding, 0.0, TAU, 24, FLY_KICK_RING_COLOR, 1.5, true)


## 装备过载类技能时在血条下方画一条热量条；未装备时不绘制。
func _draw_overdrive_heat() -> void:
	var ratio := get_overdrive_heat_ratio()
	if ratio < 0.0:
		return
	var rect := Rect2(
		Vector2(health_bar_offset.x - health_bar_size.x * 0.5, health_bar_offset.y + health_bar_size.y * 0.5 + 4.0),
		Vector2(health_bar_size.x, 3.0))
	draw_rect(rect, OVERDRIVE_HEAT_BACK_COLOR)
	if ratio > 0.0:
		draw_rect(Rect2(rect.position, Vector2(rect.size.x * ratio, rect.size.y)), OVERDRIVE_HEAT_COLOR)


func _physics_process(delta: float) -> void:
	_strike_cooldown_left = maxf(_strike_cooldown_left - delta, 0.0)
	_tick_skill_cooldowns(delta)
	_tick_skill_heat(delta)
	_tick_speed_boosts(delta)
	_tick_knockback_state(delta)
	_tick_skill_charge(delta)
	_tick_health_recovery(delta)

	if _jump_remaining > 0.0:
		_update_jump(delta)
		return
	if _fly_kick_remaining > 0.0:
		_update_fly_kick(delta)
		return
	if is_rocket_charge_active():
		_update_rocket_charge(delta)
		return
	if _dash_remaining > 0.0:
		_update_dash(delta)
		return
	if _knockback_remaining > 0.0:
		velocity = _knockback_velocity
		move_and_slide()
		return
	if _action_lock_active:
		velocity = Vector2.ZERO
		move_and_slide()
		return

	velocity = move_direction * move_speed * get_move_speed_multiplier()
	move_and_slide()


## 技能冷却只在单位物理处理运行时推进；开球/进球冻结期间暂停，但剩余时间保留。
func _tick_skill_cooldowns(delta: float) -> void:
	for index in range(_skill_cooldown_left.size()):
		_skill_cooldown_left[index] = maxf(_skill_cooldown_left[index] - delta, 0.0)


## 随时间积攒过载类技能的热量；只处理装备了对应技能的栏位，达到上限后不再增加。
func _tick_skill_heat(delta: float) -> void:
	for slot in range(_skill_slots.size()):
		var skill := _skill_slots[slot] as OverdriveSkill
		if skill == null or slot >= _skill_heat.size():
			continue
		var maximum := maxf(skill.max_heat, 0.0)
		if maximum <= 0.0:
			_skill_heat[slot] = 0.0
			continue
		var previous := _skill_heat[slot]
		_skill_heat[slot] = minf(_skill_heat[slot] + maxf(skill.heat_gain_per_second, 0.0) * delta, maximum)
		if not is_equal_approx(previous, _skill_heat[slot]):
			queue_redraw()


## 推进火箭冲锋移动：撞击墙体立刻停下；持续时间结束后转成惯性减速。
func _update_rocket_charge(delta: float) -> void:
	if _rocket_charge_stopping:
		_rocket_stop_speed = maxf(_rocket_stop_speed - maxf(_rocket_stop_deceleration, 0.0) * delta, 0.0)
		velocity = _rocket_charge_direction * _rocket_stop_speed
		move_and_slide()
		if _rocket_stop_speed <= 0.0 or get_slide_collision_count() > 0:
			_finish_rocket_charge()
		return

	_rocket_charge_remaining = maxf(_rocket_charge_remaining - delta, 0.0)
	velocity = _rocket_charge_direction * _rocket_charge_speed
	move_and_slide()
	if get_slide_collision_count() > 0:
		_finish_rocket_charge()
		return
	if _rocket_charge_remaining <= 0.0:
		_start_rocket_deceleration()


## 冲锋自然结束或主动停止时开始惯性减速；减速度由技能参数与初始冲锋速度换算。
func _start_rocket_deceleration() -> void:
	if not is_rocket_charge_active() or _rocket_charge_stopping:
		return
	_rocket_charge_stopping = true
	_rocket_charge_remaining = 0.0
	_rocket_stop_speed = _rocket_charge_speed
	if _rocket_charge_stop_time > 0.0:
		_rocket_stop_deceleration = _rocket_charge_speed / _rocket_charge_stop_time
	else:
		_rocket_stop_deceleration = _rocket_charge_speed + 1.0


## 推进盾击等技能的短距离突进；撞墙或时间结束后停止。
func _update_dash(delta: float) -> void:
	_dash_remaining = maxf(_dash_remaining - delta, 0.0)
	velocity = _dash_velocity
	move_and_slide()
	if _dash_remaining <= 0.0 or get_slide_collision_count() > 0:
		_finish_dash()


## 推进击退的剩余时间；速度随剩余时间线性衰减到零，到点后由普通移动接管。
func _tick_knockback_state(delta: float) -> void:
	if _knockback_remaining > 0.0:
		_knockback_remaining = maxf(_knockback_remaining - delta, 0.0)
		if _knockback_remaining <= 0.0:
			_knockback_velocity = Vector2.ZERO
		elif _knockback_duration > 0.0:
			_knockback_velocity = _knockback_start_velocity * (_knockback_remaining / _knockback_duration)


## 推进跳跃位移；期间碰撞掩码为 0，可直接越过墙体，到点后精确落到已校验的落点。
func _update_jump(delta: float) -> void:
	_jump_remaining -= delta
	if _jump_remaining <= 0.0:
		global_position = _jump_target
		_finish_jump()
		velocity = Vector2.ZERO
		return
	velocity = _jump_velocity
	move_and_slide()
	queue_redraw()


## 结束跳跃：清除位移状态并恢复跳跃前的碰撞掩码。
func _finish_jump() -> void:
	_jump_remaining = 0.0
	_jump_velocity = Vector2.ZERO
	_jump_slot = -1
	if _jump_mask_disabled:
		collision_mask = _jump_saved_collision_mask
		_jump_mask_disabled = false
	queue_redraw()


## 推进飞踢冲刺：沿固定方向移动并逐帧结算命中；撞墙或时间结束后停止。
func _update_fly_kick(delta: float) -> void:
	_fly_kick_remaining -= delta
	velocity = _fly_kick_velocity
	move_and_slide()
	_apply_fly_kick_hits()
	var hit_wall := get_slide_collision_count() > 0
	if _fly_kick_remaining <= 0.0 or hit_wall:
		_finish_fly_kick()
		velocity = Vector2.ZERO
	queue_redraw()


## 对飞踢命中范围内尚未命中的球与敌方角色各施加一次攻击；队友与跳跃空中角色不受影响。
func _apply_fly_kick_hits() -> void:
	var world := get_world_2d()
	if world == null:
		return
	var circle := CircleShape2D.new()
	circle.radius = get_body_radius() + _fly_kick_hit_radius_padding
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = circle
	query.transform = Transform2D(0.0, global_position)
	query.collision_mask = 2 | 4
	query.collide_with_bodies = true
	var excluded: Array[RID] = [get_rid()]
	query.exclude = excluded

	for result in world.direct_space_state.intersect_shape(query, 32):
		var body: Object = result.get("collider")
		if body == null or body == self:
			continue
		var target_id := body.get_instance_id()
		if _fly_kick_hit_ids.has(target_id):
			continue

		if body is Ball:
			_fly_kick_hit_ids[target_id] = true
			(body as Ball).redirect(_fly_kick_ball_kick_speed, _fly_kick_direction, self)
			continue

		if _is_enemy_turret(body):
			_fly_kick_hit_ids[target_id] = true
			body.call(
				"take_heavy_hit", _fly_kick_damage, _fly_kick_direction,
				_fly_kick_knockback_speed, _fly_kick_knockback_duration)
			continue

		var target := body as Unit
		if target == null or target.team == team or target.is_invulnerable():
			continue
		_fly_kick_hit_ids[target_id] = true
		target.take_heavy_hit(
			_fly_kick_damage, _fly_kick_direction, _fly_kick_knockback_speed, _fly_kick_knockback_duration)


## 结束飞踢冲刺并清理命中记录；由正常结束、被重攻击打断或重新开球调用。
func _finish_fly_kick() -> void:
	_fly_kick_remaining = 0.0
	_fly_kick_velocity = Vector2.ZERO
	_fly_kick_slot = -1
	_fly_kick_hit_ids.clear()
	queue_redraw()


## 开始一次飞踢冲刺：沿指定方向快速移动，途中对碰到的球与敌方角色各攻击一次。
func start_fly_kick(
	direction: Vector2,
	speed: float,
	duration: float,
	damage: float,
	knockback_speed: float,
	knockback_duration: float,
	ball_kick_speed: float,
	hit_radius_padding: float,
	slot: int = -1
) -> bool:
	if direction.is_zero_approx() or speed <= 0.0 or duration <= 0.0:
		return false

	if _jump_remaining > 0.0:
		global_position = _jump_target
	_finish_jump()
	_finish_fly_kick()
	_finish_dash()
	_finish_rocket_charge()
	_cancel_skill_action()
	_knockback_start_velocity = Vector2.ZERO
	_knockback_velocity = Vector2.ZERO
	_knockback_duration = 0.0
	_knockback_remaining = 0.0

	var kick_direction := direction.normalized()
	_fly_kick_direction = kick_direction
	_fly_kick_start_position = global_position
	_fly_kick_velocity = kick_direction * speed
	_fly_kick_remaining = duration
	_fly_kick_slot = slot
	_fly_kick_damage = maxf(damage, 0.0)
	_fly_kick_knockback_speed = maxf(knockback_speed, 0.0)
	_fly_kick_knockback_duration = maxf(knockback_duration, 0.0)
	_fly_kick_ball_kick_speed = maxf(ball_kick_speed, 0.0)
	_fly_kick_hit_radius_padding = maxf(hit_radius_padding, 0.0)
	_fly_kick_hit_ids.clear()
	move_direction = Vector2.ZERO
	facing = kick_direction
	queue_redraw()
	return true


## 开始一段固定方向的火箭冲锋；启动前会清除跳跃、飞踢、击退与其他冲刺状态。
## stop_time 是主动停止或自然结束后的惯性减速时长；slot 记录来源技能栏位。
func start_rocket_charge(
	direction: Vector2, speed: float, duration: float, stop_time: float, slot: int = -1
) -> bool:
	if direction.is_zero_approx() or speed <= 0.0 or duration <= 0.0:
		return false

	if _jump_remaining > 0.0:
		global_position = _jump_target
	_finish_jump()
	_finish_fly_kick()
	_finish_dash()
	_finish_rocket_charge()
	_cancel_skill_action()
	_knockback_start_velocity = Vector2.ZERO
	_knockback_velocity = Vector2.ZERO
	_knockback_duration = 0.0
	_knockback_remaining = 0.0

	_rocket_charge_direction = direction.normalized()
	_rocket_charge_speed = speed
	_rocket_charge_remaining = duration
	_rocket_charge_stop_time = maxf(stop_time, 0.0)
	_rocket_charge_slot = slot
	_rocket_charge_stopping = false
	_rocket_stop_speed = 0.0
	_rocket_stop_deceleration = 0.0
	move_direction = Vector2.ZERO
	facing = _rocket_charge_direction
	velocity = _rocket_charge_direction * _rocket_charge_speed
	queue_redraw()
	return true


## 主动停止火箭冲锋：保留当前方向并进入快速惯性减速；未在冲锋时返回 false。
func request_stop_rocket_charge() -> bool:
	if not is_rocket_charge_active() or _rocket_charge_stopping:
		return false
	_start_rocket_deceleration()
	return true


## 结束火箭冲锋与惯性状态，立即停止位移。
func _finish_rocket_charge() -> void:
	_rocket_charge_remaining = 0.0
	_rocket_charge_speed = 0.0
	_rocket_charge_stop_time = 0.0
	_rocket_charge_slot = -1
	_rocket_charge_stopping = false
	_rocket_stop_speed = 0.0
	_rocket_stop_deceleration = 0.0
	queue_redraw()


## 是否正在火箭冲锋（不含惯性减速阶段）。
func is_rocket_charging() -> bool:
	return _rocket_charge_remaining > 0.0 and not _rocket_charge_stopping


## 是否处于火箭冲锋或其后惯性减速阶段；用于受击不击退、行动锁定与调试观测。
func is_rocket_charge_active() -> bool:
	return _rocket_charge_remaining > 0.0 or _rocket_charge_stopping


## 火箭冲锋的固定方向；未冲锋时返回最近朝向。
func get_rocket_charge_direction() -> Vector2:
	if is_rocket_charge_active():
		return _rocket_charge_direction
	return facing


## 开始一段固定方向的短距离突进；不携带攻击，撞墙或时间结束后停止。
func start_dash(direction: Vector2, speed: float, duration: float, slot: int = -1) -> bool:
	if direction.is_zero_approx() or speed <= 0.0 or duration <= 0.0:
		return false

	if _jump_remaining > 0.0:
		global_position = _jump_target
	_finish_jump()
	_finish_fly_kick()
	_finish_rocket_charge()
	_finish_dash()
	_cancel_skill_action()
	_knockback_start_velocity = Vector2.ZERO
	_knockback_velocity = Vector2.ZERO
	_knockback_duration = 0.0
	_knockback_remaining = 0.0

	_dash_direction = direction.normalized()
	_dash_velocity = _dash_direction * speed
	_dash_remaining = duration
	_dash_slot = slot
	move_direction = Vector2.ZERO
	facing = _dash_direction
	velocity = _dash_velocity
	return true


## 结束短距离突进并清除位移状态。
func _finish_dash() -> void:
	_dash_remaining = 0.0
	_dash_velocity = Vector2.ZERO
	_dash_slot = -1


## 当前是否处于盾击等技能的短距离突进中。
func is_dashing() -> bool:
	return _dash_remaining > 0.0


## 推进加速效果的剩余时间；效果结束（自然到期或重新开球被清除）时开始对应栏位冷却。
func _tick_speed_boosts(delta: float) -> void:
	for index in range(_speed_boosts.size() - 1, -1, -1):
		var boost: Dictionary = _speed_boosts[index]
		boost["remaining"] = float(boost["remaining"]) - delta
		if float(boost["remaining"]) > 0.0:
			continue
		_speed_boosts.remove_at(index)
		_finish_speed_boost(boost)


## 结束一项加速效果：清除生效标记并开始该栏位的技能冷却。
func _finish_speed_boost(boost: Dictionary) -> void:
	var slot := int(boost["slot"])
	if slot >= 0 and slot < _skill_active.size():
		_skill_active[slot] = false
	start_skill_cooldown(slot, float(boost["cooldown"]))
	queue_redraw()


## 结束全部加速效果；重新开球时调用，冷却按“效果已结束”开始且不会被清空。
func _finish_all_speed_boosts() -> void:
	while not _speed_boosts.is_empty():
		var boost: Dictionary = _speed_boosts.pop_back()
		_finish_speed_boost(boost)


## 设置移动方向；方向长度不超过 1 时保留长度作为速度倍率（AI 可在接近目标时减速），
## 超过 1 时截断，保证斜向移动不加速。玩家键盘输入与原先一样为满速。
## 击退、跳跃与站定前摇期间无视移动输入。
func move_in_direction(direction: Vector2) -> void:
	if is_action_locked():
		return
	if direction.is_zero_approx():
		move_direction = Vector2.ZERO
		return
	move_direction = direction.limit_length(1.0)
	facing = move_direction.normalized()


## 按角色快照配置两个技能栏位；必须在 add_child 前调用。
## 技能 id 从共享技能表解析，空 id 或找不到定义时该栏位保持为空。
func configure_skill_slots(skill_ids: Array[StringName], table: SkillTable) -> void:
	for index in range(SKILL_SLOT_COUNT):
		var skill_id := &""
		if index < skill_ids.size():
			skill_id = skill_ids[index]
		_skill_slots[index] = null
		if table != null and skill_id != &"":
			_skill_slots[index] = table.get_by_id(skill_id)
		_skill_cooldown_left[index] = 0.0
		_skill_active[index] = false
		_skill_heat[index] = 0.0


## 尝试释放指定栏位的技能：空栏位、冷却中、持续生效中或行动被锁定时返回 false。
## direction 为零向量时沿用最近一次非零移动方向；冷却由具体技能决定何时开始。
func try_use_skill(slot: int, direction: Vector2 = Vector2.ZERO) -> bool:
	# 冲锋中按下技能键：先主动停止冲锋（惯性减速），本次不释放技能。
	if is_rocket_charge_active():
		request_stop_rocket_charge()
		return false
	if slot < 0 or slot >= _skill_slots.size() or is_action_locked():
		return false
	var skill := _skill_slots[slot]
	if skill == null or _skill_cooldown_left[slot] > 0.0 or _skill_active[slot]:
		return false

	if direction.is_zero_approx():
		direction = facing
	if skill.uses_hold():
		return begin_skill_hold(slot, direction)
	return skill.activate(self, slot, direction)


## 技能栏位总数。
func get_skill_slot_count() -> int:
	return SKILL_SLOT_COUNT


## 指定栏位解析出的技能；空栏位或越界时返回 null。
func get_skill(slot: int) -> Skill:
	if slot < 0 or slot >= _skill_slots.size():
		return null
	return _skill_slots[slot]


## 指定栏位的剩余冷却；0 表示没有冷却（仍可能因持续生效或行动锁定而不可用）。
func get_skill_cooldown_left(slot: int) -> float:
	if slot < 0 or slot >= _skill_cooldown_left.size():
		return 0.0
	return _skill_cooldown_left[slot]


## 指定栏位是否仍在持续生效（例如加速）；越界时返回 false。
func is_skill_active(slot: int) -> bool:
	if slot < 0 or slot >= _skill_active.size():
		return false
	return _skill_active[slot]


## 开始指定栏位的冷却；由具体技能在释放时或效果结束时调用。
func start_skill_cooldown(slot: int, seconds: float) -> void:
	if slot < 0 or slot >= _skill_cooldown_left.size():
		return
	_skill_cooldown_left[slot] = maxf(seconds, 0.0)


## 指定栏位的当前热量；没有热量机制或越界时返回 0。
func get_skill_heat(slot: int) -> float:
	if slot < 0 or slot >= _skill_heat.size():
		return 0.0
	return _skill_heat[slot]


## 指定栏位的热量上限；没有热量机制时返回 0。
func get_skill_max_heat(slot: int) -> float:
	var skill := get_skill(slot) as OverdriveSkill
	if skill == null:
		return 0.0
	return maxf(skill.max_heat, 0.0)


## 指定栏位的热量比例 0..1；未装备热量技能时返回 -1，供 HUD 判断是否显示热量条。
func get_overdrive_heat_ratio() -> float:
	for slot in range(_skill_slots.size()):
		var skill := _skill_slots[slot] as OverdriveSkill
		if skill == null:
			continue
		var maximum := maxf(skill.max_heat, 0.0)
		if maximum <= 0.0:
			return 0.0
		return clampf(get_skill_heat(slot) / maximum, 0.0, 1.0)
	return -1.0


## 增加指定栏位的热量并夹在上限内；供击球命中与技能自身调用。
func add_skill_heat(slot: int, amount: float) -> float:
	if slot < 0 or slot >= _skill_heat.size() or amount <= 0.0:
		return get_skill_heat(slot)
	var maximum := get_skill_max_heat(slot)
	if maximum <= 0.0:
		return 0.0
	_skill_heat[slot] = minf(_skill_heat[slot] + amount, maximum)
	queue_redraw()
	return _skill_heat[slot]


## 消耗指定栏位的热量；不足时不消耗并返回 false。
func consume_skill_heat(slot: int, amount: float) -> bool:
	if slot < 0 or slot >= _skill_heat.size() or amount < 0.0:
		return false
	if _skill_heat[slot] + 0.0001 < amount:
		return false
	_skill_heat[slot] = maxf(_skill_heat[slot] - amount, 0.0)
	queue_redraw()
	return true


## 登记一个由本单位召唤的炮台；供数量限制与 AI 观测使用。
func register_turret(turret: Node) -> void:
	if turret == null:
		return
	if not _active_turrets.has(turret):
		_active_turrets.append(turret)


## 移除已消失的炮台引用。
func unregister_turret(turret: Node) -> void:
	_active_turrets.erase(turret)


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


## 当前仍存活的己方炮台数量。
func get_active_turret_count() -> int:
	for index in range(_active_turrets.size() - 1, -1, -1):
		if not is_instance_valid(_active_turrets[index]):
			_active_turrets.remove_at(index)
	return _active_turrets.size()


## 开始按住蓄力：仅对需要按住语义的技能生效；通过硬门槛后交给技能开始蓄力。
func begin_skill_hold(slot: int, direction: Vector2 = Vector2.ZERO) -> bool:
	if is_rocket_charge_active():
		request_stop_rocket_charge()
		return false
	if slot < 0 or slot >= _skill_slots.size() or is_action_locked():
		return false
	var skill := _skill_slots[slot]
	if skill == null or not skill.uses_hold():
		return false
	if _skill_cooldown_left[slot] > 0.0 or _skill_active[slot]:
		return false

	var hold_direction := direction.normalized() if not direction.is_zero_approx() else facing.normalized()
	if hold_direction.is_zero_approx():
		hold_direction = Vector2.RIGHT
	return skill.begin_hold(self, slot, hold_direction)


## 松开蓄力技能：按已蓄力时间交给技能结算，并结束本次行动锁。
func release_skill_hold(slot: int, direction: Vector2 = Vector2.ZERO) -> bool:
	if not _charge_active or _charge_slot != slot:
		return false
	if slot < 0 or slot >= _skill_slots.size():
		_clear_skill_charge()
		return false
	var skill := _skill_slots[slot]
	if skill == null:
		_clear_skill_charge()
		return false

	var elapsed := _charge_elapsed
	var token := _charge_token
	var release_direction := direction.normalized() if not direction.is_zero_approx() else _charge_direction
	_clear_skill_charge()
	var released := skill.release_hold(self, slot, release_direction, elapsed)
	if is_skill_action_active(token):
		end_skill_action(token)
	return released


## 指定栏位当前是否正在蓄力。
func is_skill_charging(slot: int) -> bool:
	return _charge_active and _charge_slot == slot


## 指定栏位已蓄力的时间，单位：秒；未在蓄力时返回 0。
func get_skill_charge_elapsed(slot: int) -> float:
	if not is_skill_charging(slot):
		return 0.0
	return _charge_elapsed


## 由蓄力技能在进入行动锁后调用，登记本次蓄力状态。
func start_skill_charge(slot: int, token: int, direction: Vector2) -> void:
	_charge_active = true
	_charge_slot = slot
	_charge_token = token
	_charge_direction = direction
	_charge_elapsed = 0.0
	if slot >= 0 and slot < _skill_active.size():
		_skill_active[slot] = true


## 推进蓄力时间；蓄力时长本身由具体技能按参数换算范围。
func _tick_skill_charge(delta: float) -> void:
	if _charge_active:
		_charge_elapsed += delta


## 清除蓄力登记与对应栏位的生效标记；不改变冷却。
func _clear_skill_charge() -> void:
	if _charge_active and _charge_slot >= 0 and _charge_slot < _skill_active.size():
		_skill_active[_charge_slot] = false
	_charge_active = false
	_charge_slot = -1
	_charge_token = 0
	_charge_direction = Vector2.RIGHT
	_charge_elapsed = 0.0


## 进入站定前摇等行动锁定状态；成功返回非零 token，失败返回 0。slot 记录来源技能栏位。
func begin_skill_action(slot: int = -1) -> int:
	if is_action_locked():
		return 0
	_action_lock_slot = slot
	_action_lock_token += 1
	_action_lock_active = true
	move_direction = Vector2.ZERO
	velocity = Vector2.ZERO
	return _action_lock_token


## 结束指定 token 的行动锁定；token 已失效时忽略。
func end_skill_action(token: int) -> void:
	if is_skill_action_active(token):
		_action_lock_active = false
		_action_lock_slot = -1


## 指定 token 的行动锁定是否仍然有效。
func is_skill_action_active(token: int) -> bool:
	return _action_lock_active and token == _action_lock_token


## 角色当前是否无法主动移动或释放技能（站定前摇、击退、跳跃或飞踢中）。
func is_action_locked() -> bool:
	return (
		is_strike_locked()
		or _jump_remaining > 0.0
	)


## 角色当前是否无法击打；跳跃空中仍可击打，因此不包含跳跃状态。
func is_strike_locked() -> bool:
	return (
		_action_lock_active
		or _knockback_remaining > 0.0
		or _fly_kick_remaining > 0.0
		or _dash_remaining > 0.0
		or is_rocket_charge_active()
	)


## 当前是否处于不会受到攻击的跳跃空中阶段。
func is_invulnerable() -> bool:
	return _jump_remaining > 0.0


## 向指定方向开始一次快速跳跃；期间无法移动或释放其他技能、不会受到攻击、仍可击打，并可越过墙体。
## 落点会交给地形查询；若目标在墙内，沿跳跃方向就近调整到可站立位置。slot 记录来源技能栏位。
func start_jump(direction: Vector2, speed: float, duration: float, slot: int = -1) -> bool:
	if direction.is_zero_approx() or speed <= 0.0 or duration <= 0.0:
		return false

	# 上一次跳跃若尚未结束，先落到它的目标点，避免从半空继续起跳。
	if _jump_remaining > 0.0:
		global_position = _jump_target
	_finish_jump()
	_finish_fly_kick()
	_finish_dash()
	_finish_rocket_charge()

	var jump_direction := direction.normalized()
	var jump_distance := speed * duration
	var target := global_position + jump_direction * jump_distance
	if terrain_map != null:
		target = terrain_map.find_jump_landing(global_position, jump_direction, jump_distance, get_body_radius())

	_cancel_skill_action()
	_knockback_start_velocity = Vector2.ZERO
	_knockback_velocity = Vector2.ZERO
	_knockback_duration = 0.0
	_knockback_remaining = 0.0
	_jump_target = target
	_jump_start_position = global_position
	_jump_velocity = (target - global_position) / duration
	_jump_remaining = duration
	_jump_slot = slot
	_jump_saved_collision_mask = collision_mask
	collision_mask = 0
	_jump_mask_disabled = true
	move_direction = Vector2.ZERO
	facing = jump_direction
	queue_redraw()
	return true


## 受到一次重攻击：跳跃空中阶段不生效；否则扣血并被击退，同时打断站定前摇。
## 击退期间角色无法行动，但仍可继续受到重攻击；返回本次是否命中。
func take_heavy_hit(
	damage: float,
	direction: Vector2,
	knockback_speed: float,
	knockback_duration: float
) -> bool:
	if is_invulnerable():
		return false

	if damage > 0.0:
		take_damage(damage)
	# 即使伤害为 0，这次重攻击仍算“受到攻击”，会打断恢复与解除失衡的等待。
	_register_hit()

	# 火箭冲锋及惯性阶段不会被击退，也不会因此打断冲锋；伤害仍然正常结算。
	if is_rocket_charge_active():
		return true

	_cancel_skill_action()
	_finish_jump()
	_finish_fly_kick()
	_finish_dash()
	move_direction = Vector2.ZERO

	# 使生命值归零的那次攻击已经在上面结算过，因此这里能同时覆盖“进入失衡的那一下”。
	var effective_knockback_speed := knockback_speed
	if _imbalanced:
		effective_knockback_speed *= maxf(imbalance_knockback_multiplier, 1.0)

	if (
		not direction.is_zero_approx()
		and effective_knockback_speed > 0.0
		and knockback_duration > 0.0
	):
		_knockback_start_velocity = direction.normalized() * effective_knockback_speed
		_knockback_velocity = _knockback_start_velocity
		_knockback_duration = knockback_duration
		_knockback_remaining = knockback_duration
	else:
		_knockback_start_velocity = Vector2.ZERO
		_knockback_velocity = Vector2.ZERO
		_knockback_duration = 0.0
		_knockback_remaining = 0.0
	return true


## 开始一项加速效果；结束时由 Unit 清除生效标记并开始该栏位冷却。
func start_speed_boost(multiplier: float, duration: float, slot: int, cooldown_after: float) -> bool:
	if slot < 0 or slot >= _skill_active.size() or _skill_active[slot] or duration <= 0.0:
		return false
	_skill_active[slot] = true
	_speed_boosts.append({
		"multiplier": maxf(multiplier, 0.01),
		"remaining": duration,
		"slot": slot,
		"cooldown": maxf(cooldown_after, 0.0),
	})
	queue_redraw()
	return true


## 当前移动速度倍率；多个加速效果同时存在时取最大值。
func get_move_speed_multiplier() -> float:
	var multiplier := 1.0
	for boost in _speed_boosts:
		multiplier = maxf(multiplier, float(boost["multiplier"]))
	return multiplier


## 当前体型碰撞半径；供技能按体型判断矩形命中范围。
func get_body_radius() -> float:
	var body_circle := body_shape.shape as CircleShape2D
	return body_circle.radius if body_circle != null else _base_body_radius


## 让当前行动锁定失效；被打断或重新开球时调用，之后的延迟效果会据此取消。
## 若正在蓄力，同时取消蓄力并通知技能（不会开始冷却）。
func _cancel_skill_action() -> void:
	if _charge_active:
		var slot := _charge_slot
		var skill: Skill = null
		if slot >= 0 and slot < _skill_slots.size():
			skill = _skill_slots[slot]
		_clear_skill_charge()
		if skill != null:
			skill.cancel_hold(self, slot)
	_action_lock_active = false
	_action_lock_slot = -1
	_action_lock_token += 1


## 调试用：替换指定栏位的技能并立即使其就绪，同时清空该栏位旧冷却与正在生效的状态。
## 第二栏位不受影响；已放出的飞弹/屏障仅清理来源为该栏位的效果。
func replace_skill_slot(slot: int, skill: Skill) -> void:
	if slot < 0 or slot >= _skill_slots.size():
		return

	if _action_lock_active and _action_lock_slot == slot:
		_cancel_skill_action()
	if _jump_remaining > 0.0 and _jump_slot == slot:
		global_position = _jump_target
		_finish_jump()
	if _fly_kick_remaining > 0.0 and _fly_kick_slot == slot:
		_finish_fly_kick()
	if is_rocket_charge_active() and _rocket_charge_slot == slot:
		_finish_rocket_charge()
	if _dash_remaining > 0.0 and _dash_slot == slot:
		_finish_dash()

	_remove_speed_boosts_for_slot(slot)
	_skill_active[slot] = false
	_skill_cooldown_left[slot] = 0.0
	_skill_heat[slot] = 0.0
	_skill_slots[slot] = skill
	_dismiss_skill_effects_from_slot(slot)


## 移除指定栏位正在生效的加速，不开始冷却。
func _remove_speed_boosts_for_slot(slot: int) -> void:
	for index in range(_speed_boosts.size() - 1, -1, -1):
		if int(_speed_boosts[index]["slot"]) == slot:
			_speed_boosts.remove_at(index)
	queue_redraw()


## 清理由指定栏位放出的飞弹与屏障；只处理属于本单位的临时技能效果。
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


## 尝试击打：冷却中或前摇/击退/飞踢中返回 false；否则进入冷却，并击打攻击范围内所有球。
## 跳跃空中仍可击打，且不会打断跳跃位移。
## direction 为零向量时沿用 _get_kick_direction()（玩家仍指向鼠标，AI 可显式指定瞄准方向）。
## power_scale 缩放击球初速，供 AI 表现触球质量；默认 1 不改变玩家手感。
## 没有球在范围内也会进入冷却；返回本次是否击中了球。
func try_strike(direction: Vector2 = Vector2.ZERO, power_scale: float = 1.0) -> bool:
	# 冲锋中普通攻击：先主动停止冲锋（进入惯性减速），本次不进行击打。
	if is_rocket_charge_active():
		request_stop_rocket_charge()
		return false
	if _strike_cooldown_left > 0.0 or is_strike_locked():
		return false

	_strike_cooldown_left = strike_cooldown
	_play_strike_flash()

	var hit_ball := false
	for body in attack_range.get_overlapping_bodies():
		var ball := body as Ball
		if ball == null:
			continue
		_kick(ball, direction, power_scale)
		hit_ball = true
	if hit_ball:
		_gain_heat_from_ball_hit()
	_damage_enemy_turrets_in_range()
	struck.emit(self, hit_ball)
	return hit_ball


## 普通击打命中球时为所有已装备的过载类技能积攒热量；未装备时不产生热量。
func _gain_heat_from_ball_hit() -> void:
	for slot in range(_skill_slots.size()):
		var skill := _skill_slots[slot] as OverdriveSkill
		if skill == null:
			continue
		add_skill_heat(slot, skill.heat_gain_on_ball_hit)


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


## 攻击时外观闪白，并在击打冷却时长内渐变恢复为正常颜色。
func _play_strike_flash() -> void:
	if visual == null:
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()

	visual.color = Color.WHITE
	if strike_cooldown <= 0.0:
		visual.color = _body_color
		return

	_flash_tween = create_tween()
	_flash_tween.tween_property(visual, "color", _body_color, strike_cooldown)


## 停止攻击闪白并立即恢复为正常颜色；由重置状态与重新着色调用。
func _stop_strike_flash() -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = null
	if visual != null:
		visual.color = _body_color


## 设置角色正常外观颜色（用于敌我着色）；同时结束正在进行的闪白。
func set_body_color(color: Color) -> void:
	_body_color = color
	_stop_strike_flash()


## 同步等级与经验进度；数值未变化时不重复发信号。重新开球不会清空这些数据。
func set_level_progress(new_level: int, new_experience: int, new_experience_to_next_level: int) -> void:
	var clamped_level := maxi(new_level, 1)
	var clamped_next := maxi(new_experience_to_next_level, 1)
	var clamped_experience := clampi(new_experience, 0, clamped_next - 1)
	if level == clamped_level and experience == clamped_experience and experience_to_next_level == clamped_next:
		return

	level = clamped_level
	experience = clamped_experience
	experience_to_next_level = clamped_next
	experience_changed.emit(level, experience, experience_to_next_level)


## 攻击范围内当前是否有球；供外部控制器判断是否击打，避免空挥进入冷却。
func has_ball_in_attack_range() -> bool:
	for body in attack_range.get_overlapping_bodies():
		if body is Ball:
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


## 推进生命自动恢复：未失衡时延迟后缓慢恢复；失衡时先等待解除，再快速恢复。
func _tick_health_recovery(delta: float) -> void:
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
func take_damage(amount: float) -> void:
	if amount <= 0.0:
		return
	_register_hit()
	set_health(health - amount)
	if health <= 0.0:
		_imbalanced = true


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


## 清空移动、速度、击打冷却与临时行动状态；由球场控制器在重新开球时调用。
## 技能冷却不在此处重置，开球或进球不会清掉它；正在生效的加速会结束并按规则开始冷却。
func reset_state() -> void:
	move_direction = Vector2.ZERO
	velocity = Vector2.ZERO
	_strike_cooldown_left = 0.0
	_cancel_skill_action()
	_knockback_start_velocity = Vector2.ZERO
	_knockback_velocity = Vector2.ZERO
	_knockback_duration = 0.0
	_knockback_remaining = 0.0
	_finish_jump()
	_finish_fly_kick()
	_finish_dash()
	_finish_rocket_charge()
	_finish_all_speed_boosts()
	_active_turrets.clear()
	for index in range(_skill_active.size()):
		_skill_active[index] = false
	_stop_strike_flash()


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


## 把球沿击球方向踢出；初速由攻击力决定。显式传入的方向优先于模板默认方向。
func _kick(ball: Ball, direction: Vector2 = Vector2.ZERO, power_scale: float = 1.0) -> void:
	var kick_direction := direction
	if kick_direction.is_zero_approx():
		kick_direction = _get_kick_direction(ball)
	if kick_direction.is_zero_approx():
		kick_direction = facing
	ball.redirect(get_kick_speed() * maxf(power_scale, 0.0), kick_direction, self)


## 按攻击力换算击球初速：攻击力越大球速越快；基准值非正时不产生球速。
func get_kick_speed() -> float:
	if base_attack_power <= 0.0:
		return 0.0
	return base_kick_speed * maxf(attack_power, 0.0) / base_attack_power


## 击球方向；默认从自身指向球，子类可覆盖（如玩家改为指向鼠标）。
func _get_kick_direction(ball: Ball) -> Vector2:
	return ball.global_position - global_position
