class_name AiController
extends RefCounted

## 单个 AI 球员的控制器：读取 WorldView，输出 AiIntent。
## 只做决策，不直接移动单位或踢球；由 Pitch 每物理帧读取意图并施加到 Unit 上。

enum Team { OWN, ENEMY }
enum Role { GOALKEEPER, FORWARD }
enum KickKind { SHOT, PASS, SPACE, BREAKTHROUGH }
enum SupportMode { RUN, REBOUND, COVER }

## 追球/接应时距目标点小于该值就不再主动移动。
const STOP_DISTANCE := 2.0
## 目标点离场地内框的最小边距，避免把单位指挥进墙体。
const EDGE_MARGIN := 12.0
## 球在进攻方向上越过该进度阈值且已被对手控制时，副前锋转入回收。
const SUPPORT_COVER_PROGRESS := 0.15
## 球越过该进度阈值后，副前锋开始考虑抢二点/抢点。
const SUPPORT_REBOUND_PROGRESS := 0.5
## 球越过该进度阈值时无论球速都考虑抢点。
const SUPPORT_REBOUND_DEEP_PROGRESS := 0.7
## 球速达到参考球速的该比例时，视为快速运动中的二点球。
const SUPPORT_REBOUND_SPEED_RATIO := 0.3
## 门将接近目标点时的减速半径：越接近目标移动越慢，避免在慢速目标附近反复起步与停步。
const KEEPER_ARRIVE_RADIUS := 8.0

## 所属单位；由 Pitch 在生成单位时注入。
var unit: Unit

## 所属队伍与职责；由 Pitch 按重生点槽位注入。
var team: int = Team.OWN
var role: int = Role.FORWARD

## 该单位的初始重生点，用作回位/接应的基准位置。
var home_position := Vector2.ZERO

## 本帧是否被 TeamAI 选为主追球者。
var is_primary_chaser := false

## 本帧输出的行动意图。
var intent := AiIntent.new()

## 最近一次决策选择的目标点；供调试显示使用。
var target_position := Vector2.ZERO

## 当前决策状态的中文描述；供调试显示使用。
var debug_state := "待机"

## 当前技能栏位的可用性描述（就绪或不可用原因）；供调试显示使用。
var debug_skill_state := "待机"

## 最近一次技能决策的描述；不随每帧刷新，重新开球时清空，供调试显示使用。
var debug_skill_action := ""

## 当前帧技能决策的文本摘要；供观察面板与调试显示使用。
var debug_skill_decision := ""

## 每个技能的最近一次决策分类键；按技能名索引，只在结果或原因变化时追加事件。
var _last_skill_decision_keys: Dictionary = {}

## 每个技能的当前决策摘要；按技能名索引，用于拼出 debug_skill_decision。
var _skill_decision_texts: Dictionary = {}

## 待 Pitch 取走的技能决策事件。
var _pending_skill_events: Array[Dictionary] = []

## AI 调参；由 Pitch 的 AI 分组参数注入。
var separation_distance := 36.0
var keeper_lane_limit := 72.0
var keeper_advance_limit := 48.0
## 门将站位纵深占“球到本方球门线距离”的比例。
var keeper_depth_ratio := 0.55
## 球朝本方球门运动时，门将纵深向门线回收的比例；只在球未到最大前压边界时生效。
var keeper_threat_depth_scale := 0.7
## 门将主动接球时，最多从当前位置移动的距离，单位：像素。
var keeper_challenge_range := 96.0
## 门将主动接球时允许离开本方球门线的最大纵深，单位：像素。
var keeper_challenge_depth := 160.0
## 门将出球时对线路与落点安全度的额外权重；越大越谨慎。
var keeper_route_safety_weight := 1.4
var support_advance := 80.0
## 前插深度按场地宽度取的比例；与 support_advance 取较大值。
var support_depth_fraction := 0.18
## 副前锋横向拉开的比例，按半场高度计算。
var support_width_fraction := 0.55
## 回收时从球到本方球门方向取点的比例。
var support_cover_fraction := 0.35
## 抢点时副前锋站在对方球门前的深度，按场地宽度比例计算。
var support_rebound_depth_fraction := 0.18
## 副前锋选位的最短保持时间，单位：秒。
var support_hold_time := 0.35
## 预测球速时按比例低估的幅度；0 表示完全准确。
var prediction_error := 0.0
## 瞄准方向上的摆动误差，单位：弧度；0 表示无误差。
var aim_error_radians := 0.0
## 射门判定的最大球到对方球门距离，单位：像素。
var shot_range := 220.0
## 射门评分中，越靠近对方球门越增加的比例权重。
var shot_proximity_bonus := 1.4
## 飞弹击球所需的最低球路评分；低于该值不发射。
var missile_min_ball_score := 1.0
## 飞弹攻击敌方角色时，目标与球的最大距离；0 表示不主动攻击角色。
var missile_enemy_ball_range := 96.0
## 重拳攻击敌方角色时，目标与球的最大距离；超过后不视为争球，0 表示不使用重拳。
var heavy_punch_ball_range := 96.0
## 加速的使用门槛：到当前移动目标的距离不小于该值时才释放，单位：像素。
var speed_boost_min_distance := 120.0
## 跳跃必须至少缩短到目标的距离多少才值得使用，单位：像素。
var jump_min_gain := 24.0
## 屏障只在球距本方球门不超过该距离时考虑，单位：像素。
var barrier_threat_distance := 260.0
## 屏障要求球朝本方球门运动的最小速度，单位：像素/秒。
var barrier_min_ball_speed := 20.0
## 传球判定的最大球到队友距离，单位：像素。
var pass_range := 260.0
## 判定踢球线路通畅所需的最小对手间距，单位：像素。
var kick_lane_clearance := 48.0
## 球进入攻击范围后至少等待多久再出脚，避免碰球瞬间就完成击球。
var contact_min_time := 0.08
## 球进入攻击范围后最多等待多久，超过后按当前触球质量强行出脚。
var contact_max_time := 0.25
## 攻击范围内视为“舒适击球点”的核心半径比例；球进入核心后不再等待。
var contact_core_ratio := 0.65
## 出脚所需的最低球路稳定度；球刚变向时会先等稳定度恢复。
var contact_stability_threshold := 0.85
## 触球质量最差时附加的最大方向误差，单位：弧度。
var contact_quality_error_radians := 0.6
## 触球质量最差时的击球力量倍率。
var contact_quality_power_min := 0.55
## 计算球速难度时的参考球速，单位：像素/秒。
var ball_speed_reference := 200.0
## 响应一次球被踢出事件的基础反应延迟，单位：秒。
var reaction_time := 0.08
## 按单位确定性错开的反应延迟范围，单位：秒；不引入随机数。
var reaction_spread := 0.08


## 瞄准误差的确定性摆动频率；不引入随机数，保证同一参数下可复现。
const AIM_ERROR_FREQUENCY := 2.3
## 触球质量误差的确定性摆动频率；与敌方难度误差错开。
const CONTACT_ERROR_FREQUENCY := 3.7
## 飞弹瞄准固定点迭代次数；少量迭代即可覆盖常见球速与目标移动。
const MISSILE_AIM_ITERATIONS := 6

## 本段连续控球时间；球离开攻击范围后清零。
var _contact_elapsed := 0.0
## 副前锋当前职责状态与目标；目标按 support_hold_time 保持，避免每帧抖动。
var _support_mode := SupportMode.RUN
var _support_target := Vector2.ZERO
var _support_hold_left := 0.0
## 门将当前目标与调试状态；目标每帧按球位重算，不额外保持。
var _keeper_target := Vector2.ZERO
var _keeper_debug := "守位"
## 球被踢出后的个人反应计时。
var _reaction_left := 0.0
## 已响应的最近一次球事件序号，以及每个单位确定性的反应错开量。
var _last_ball_event_id := 0
var _reaction_offset := 0.0
## 反应期间沿用上一帧的移动方向，避免突然停住。
var _last_move_direction := Vector2.ZERO


## 重新开球/冻结时清空控制状态，单位由 Pitch 复位。
func reset() -> void:
	intent.reset()
	is_primary_chaser = false
	debug_state = "待机"
	debug_skill_state = "待机"
	debug_skill_action = ""
	debug_skill_decision = ""
	_last_skill_decision_keys.clear()
	_skill_decision_texts.clear()
	_pending_skill_events.clear()
	_contact_elapsed = 0.0
	_support_mode = SupportMode.RUN
	_support_hold_left = 0.0
	_keeper_debug = "守位"
	_reaction_left = 0.0
	_last_ball_event_id = 0
	_last_move_direction = Vector2.ZERO
	_reaction_offset = _compute_reaction_offset()
	if unit != null:
		target_position = unit.global_position
		_support_target = unit.global_position
		_keeper_target = unit.global_position


## 按出生点槽位、职责与队伍生成确定性的反应错开量，让各 AI 不在同一帧响应。
func _compute_reaction_offset() -> float:
	if reaction_spread <= 0.0:
		return 0.0
	var seed_value := absf(home_position.x * 0.0137 + home_position.y * 0.0289 + float(team) * 0.173 + float(role) * 0.097)
	return fposmod(seed_value, 1.0) * reaction_spread


## 每物理帧决策一次：门将、主追球者和接应前锋分别处理移动，再在攻击范围内选择踢球方向。
func update(world: WorldView, delta: float) -> void:
	intent.reset()
	var self_state := world.find_unit(unit)
	if self_state == null:
		debug_state = "无快照"
		return

	_refresh_skill_debug(self_state)
	target_position = self_state.position

	# 冲锋中不能转向或使用其他技能；AI 只判断何时主动停止，停止后进入惯性减速。
	# 冲锋优先于反应延迟处理，避免新球路引起的反应让冲锋错过停止时机。
	if self_state.rocket_charge_active:
		_update_rocket_charge_ai(world, self_state)
		_last_move_direction = Vector2.ZERO
		return

	_update_reaction(world, delta)
	if _reaction_left > 0.0:
		intent.move_direction = _last_move_direction
		debug_state = "反应中"
		if _has_missile_skill(self_state):
			_report_skill_decision(world, "飞弹", false, "", 0.0, 0.0, "reaction", "反应中")
		return

	if role == Role.GOALKEEPER:
		_update_goalkeeper(world, self_state)
	elif is_primary_chaser:
		_update_chaser(world, self_state)
	else:
		_update_support(world, self_state, delta)

	_strike_if_possible(world, self_state, delta)
	_try_use_skills(world, self_state)
	_last_move_direction = intent.move_direction


## 刷新技能栏位的调试描述：列出每个已装备栏位是否就绪，或当前不可用的原因。
## 只用于观测，不写入技能意图。
func _refresh_skill_debug(self_state: WorldView.UnitSnapshot) -> void:
	var parts := PackedStringArray()
	for slot in range(self_state.skill_ids.size()):
		if self_state.skill_ids[slot] == &"":
			continue
		var skill_name := String(self_state.skill_ids[slot])
		if slot < self_state.skill_names.size() and not self_state.skill_names[slot].is_empty():
			skill_name = self_state.skill_names[slot]
		var reason := _skill_block_reason(self_state, slot)
		parts.append("%s:%s" % [skill_name, "就绪" if reason.is_empty() else reason])
	debug_skill_state = "无技能" if parts.is_empty() else " / ".join(parts)


## 技能栏位的硬门槛：返回空字符串表示当前可用，否则返回不可用原因。
## 只检查单位自身状态；目标、方向、地形与队伍机会由各技能的具体策略继续检查。
func _skill_block_reason(self_state: WorldView.UnitSnapshot, slot: int) -> String:
	if slot < 0 or slot >= self_state.skill_ids.size() or slot >= self_state.skill_active.size() or slot >= self_state.skill_cooldown_left.size():
		return "无栏位"
	if slot < self_state.skill_charging.size() and self_state.skill_charging[slot]:
		return "蓄力中"
	if self_state.action_locked:
		return "跳跃中" if self_state.invulnerable else "行动锁定"
	if self_state.skill_ids[slot] == &"":
		return "空栏位"
	if self_state.skill_active[slot]:
		return "生效中"
	if self_state.skill_cooldown_left[slot] > 0.0:
		return "冷却%.1fs" % self_state.skill_cooldown_left[slot]

	var skill := self_state.skills[slot] if slot < self_state.skills.size() else null
	if skill is OverdriveSkill and slot < self_state.skill_heat.size():
		var overdrive := skill as OverdriveSkill
		if self_state.skill_heat[slot] + 0.0001 < maxf(overdrive.activation_cost, 0.0):
			return "热量%.0f/%.0f" % [self_state.skill_heat[slot], maxf(overdrive.max_heat, 0.0)]
	if skill is DeployTurretSkill:
		var max_turrets := (skill as DeployTurretSkill).max_active_turrets
		if max_turrets > 0 and self_state.active_turret_count >= max_turrets:
			return "已有炮台"
	return ""


## 更新个人反应：球被踢出后，其他 AI 按自己的延迟响应新球路；
## 踢球者本人知道自己的出球方向，不进入反应延迟，下一帧即可继续按新球路行动。
func _update_reaction(world: WorldView, delta: float) -> void:
	var step := maxf(delta, 0.0)
	_reaction_left = maxf(_reaction_left - step, 0.0)

	if world.ball_event_id == _last_ball_event_id:
		return
	_last_ball_event_id = world.ball_event_id
	if world.ball_last_kicker == unit:
		_reaction_left = 0.0
		return
	_reaction_left = maxf(_reaction_left, maxf(reaction_time, 0.0) + _reaction_offset)


## 门将：按球距本方球门的距离选择纵深，站在球门到球的连线上；球到身后或朝球门飞来时回收封门。
## 目标每帧重算并平滑接近，避免球离得远时在最大前压边界附近反复起步、停步。
func _update_goalkeeper(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var attack_sign := _attack_sign()
	var goal_x := _own_goal_line_x(world, attack_sign)
	_keeper_target = _choose_keeper_target(world, self_state, goal_x)

	debug_state = _keeper_debug
	# 只在常规站位时平滑接近；接球与退到门线拦截点时要保持全速。
	var arrival_radius := KEEPER_ARRIVE_RADIUS if _keeper_debug == "出击" or _keeper_debug == "守位" else 0.0
	_set_move_target(world, self_state, _keeper_target, 0.7, arrival_radius)


## 门将选点：纵深由球到门线的距离决定；横向取球门到球连线在当前纵深的交点。
## 球已远离球门、纵深被限制在最大前压边界时，不按球速向门线回收，避免在边界来回抽动。
## 能提前接到球时优先去接球，而不是先退到门线沿球路后退。
func _choose_keeper_target(world: WorldView, self_state: WorldView.UnitSnapshot, goal_x: float) -> Vector2:
	var attack_sign := _attack_sign()
	var goal := _own_goal_position(world)
	var min_depth := EDGE_MARGIN
	var home_depth := maxf((home_position.x - goal_x) * attack_sign, min_depth)
	var max_depth := home_depth + maxf(keeper_advance_limit, 0.0)
	var ball_from_goal := maxf((world.ball_position.x - goal_x) * attack_sign, 0.0)
	var base_depth := ball_from_goal * clampf(keeper_depth_ratio, 0.0, 1.0)
	var depth := clampf(base_depth, min_depth, max_depth)

	if base_depth < max_depth:
		var toward_goal_speed := -world.ball_velocity.x * attack_sign
		var threat := clampf(toward_goal_speed / maxf(ball_speed_reference, 0.001), 0.0, 1.0)
		depth = clampf(depth * lerpf(1.0, clampf(keeper_threat_depth_scale, 0.0, 1.0), threat), min_depth, max_depth)

	var ball_behind := (self_state.position.x - world.ball_position.x) * attack_sign > 0.0
	_keeper_debug = "出击" if depth > home_depth + 1.0 else "守位"

	var challenge_target := _keeper_challenge_target(world, self_state, goal_x)
	if challenge_target != Vector2.INF:
		_keeper_debug = "接球"
		return world.clamp_to_field(challenge_target, EDGE_MARGIN)

	if ball_behind:
		depth = min_depth
		_keeper_debug = "退防"

	var shot_y := _predict_goal_line_shot_y(world, goal_x)
	var target_y: float
	if not is_nan(shot_y):
		depth = min_depth
		target_y = shot_y
		_keeper_debug = "退防"
	else:
		target_y = _keeper_line_y(world, goal_x + attack_sign * depth, goal)

	target_y = clampf(target_y, goal.y - keeper_lane_limit, goal.y + keeper_lane_limit)
	return world.clamp_to_field(Vector2(goal_x + attack_sign * depth, target_y), EDGE_MARGIN)


## 门将短距离可接的球：预测能赶到、且不会离开球门太远时，直接去接球位置。
## 球朝本方球门运动时，接球点必须比当前位置更远离球门；接不到就交给门线退防，不沿球路倒追。
func _keeper_challenge_target(world: WorldView, self_state: WorldView.UnitSnapshot, goal_x: float) -> Vector2:
	var reach := self_state.attack_radius + world.ball_radius
	var velocity_scale := clampf(1.0 - prediction_error, 0.0, 1.0)
	var intercept := world.find_intercept_position(self_state.position, self_state.move_speed, reach, velocity_scale)
	if intercept.distance_to(self_state.position) > maxf(keeper_challenge_range, 0.0):
		return Vector2.INF
	var attack_sign := _attack_sign()
	var depth := (intercept.x - goal_x) * attack_sign
	if depth < 0.0 or depth > maxf(keeper_challenge_depth, 0.0):
		return Vector2.INF
	var toward_goal_speed := -world.ball_velocity.x * attack_sign
	var keeper_depth := (self_state.position.x - goal_x) * attack_sign
	if toward_goal_speed > 0.0 and depth < keeper_depth:
		return Vector2.INF
	return intercept


## 本方球门线所在的 x：我方进攻向右时是场地左边界，敌方进攻向左时是场地右边界。
func _own_goal_line_x(world: WorldView, attack_sign: float) -> float:
	return world.field_bounds.position.x if attack_sign > 0.0 else world.field_bounds.end.x


## 球门到球的连线在指定 x 上的 y 坐标。
func _keeper_line_y(world: WorldView, target_x: float, goal: Vector2) -> float:
	var denominator := world.ball_position.x - goal.x
	if absf(denominator) <= 0.001:
		return world.ball_position.y
	var ratio := (target_x - goal.x) / denominator
	return goal.y + (world.ball_position.y - goal.y) * ratio


## 预测球按当前速度与减速到达门线时的 y；不构成射向球门开口的轨迹时返回 NAN。
func _predict_goal_line_shot_y(world: WorldView, goal_x: float) -> float:
	var attack_sign := _attack_sign()
	var velocity := world.ball_velocity
	var toward_goal_speed := -velocity.x * attack_sign
	if toward_goal_speed <= 0.001:
		return NAN

	var distance := (world.ball_position.x - goal_x) * attack_sign
	if distance <= 0.0:
		return NAN

	var speed := velocity.length()
	if speed <= 0.001:
		return NAN
	var deceleration := maxf(world.ball_deceleration, 0.0)
	var accel := deceleration * toward_goal_speed / speed
	var time := 0.0
	if accel <= 0.0001:
		time = distance / toward_goal_speed
	else:
		var discriminant := toward_goal_speed * toward_goal_speed - 2.0 * accel * distance
		if discriminant < 0.0:
			return NAN
		time = (toward_goal_speed - sqrt(discriminant)) / accel
	if time < 0.0 or time > world.prediction_horizon:
		return NAN

	var accel_y := -deceleration * velocity.y / speed
	var y_at_goal := world.ball_position.y + velocity.y * time + 0.5 * accel_y * time * time
	var mouth_half_height := MapPreset.CELL_SIZE * MapPreset.GOAL_OPENING_CELLS * 0.5
	if absf(y_at_goal) > mouth_half_height:
		return NAN

	var goal := _own_goal_position(world)
	var goal_outset := absf(goal.x - goal_x)
	var outside_point := Vector2(goal_x - attack_sign * maxf(goal_outset, 1.0), y_at_goal)
	if not world.has_ball_line(world.ball_position, outside_point):
		return NAN
	return y_at_goal


## 主追球者：按球路预测选拦截点并移动，进入攻击范围后按局面选择踢球方向。
func _update_chaser(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var reach := self_state.attack_radius + world.ball_radius
	var velocity_scale := clampf(1.0 - prediction_error, 0.0, 1.0)
	var target := world.find_intercept_position(self_state.position, self_state.move_speed, reach, velocity_scale)
	debug_state = "追球"
	_set_move_target(world, self_state, target, 0.35)


## 非主追球者前锋：按局面在前插接应、抢二点/抢点、回收保护之间切换选位。
func _update_support(world: WorldView, self_state: WorldView.UnitSnapshot, delta: float) -> void:
	_support_hold_left = maxf(_support_hold_left - maxf(delta, 0.0), 0.0)
	if _support_hold_left <= 0.0:
		_choose_support_target(world, self_state)
		_support_hold_left = maxf(support_hold_time, 0.0)

	debug_state = _support_mode_label(_support_mode)
	_set_move_target(world, self_state, _support_target, 0.8)


## 重新评估副前锋职责并选择目标点；目标保持由 _update_support 控制。
func _choose_support_target(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	_support_mode = _support_mode_for(world)
	match _support_mode:
		SupportMode.COVER:
			_support_target = _support_cover_target(world)
		SupportMode.REBOUND:
			_support_target = _support_rebound_target(world)
		_:
			_support_target = _choose_support_run_target(world, self_state)


## 副前锋职责判断：对手在本方半场控球时回收；进攻半场出现快速球或深球时抢二点；其余前插。
func _support_mode_for(world: WorldView) -> int:
	var half_width := maxf(world.field_bounds.size.x * 0.5, 1.0)
	var progress := world.ball_position.x * _attack_sign() / half_width
	var own_distance := _nearest_team_ball_distance(world, team)
	var enemy_distance := _nearest_team_ball_distance(world, 1 - team)
	if enemy_distance < own_distance and progress < SUPPORT_COVER_PROGRESS:
		return SupportMode.COVER

	var ball_speed := world.ball_velocity.length()
	if progress > SUPPORT_REBOUND_PROGRESS and (ball_speed >= ball_speed_reference * SUPPORT_REBOUND_SPEED_RATIO or progress > SUPPORT_REBOUND_DEEP_PROGRESS):
		return SupportMode.REBOUND
	return SupportMode.RUN


## 前插：在球前方生成两档深度、三个横向通道的候选点，按空当与线路评分选择。
func _choose_support_run_target(world: WorldView, self_state: WorldView.UnitSnapshot) -> Vector2:
	var field := world.field_bounds
	var center := field.position + field.size * 0.5
	var half_height := maxf(field.size.y * 0.5, 1.0)
	var attack_sign := _attack_sign()
	var depth := maxf(support_advance, field.size.x * clampf(support_depth_fraction, 0.0, 1.0))
	var lane := half_height * clampf(support_width_fraction, 0.0, 1.0)

	var best := world.ball_position
	var best_score := -INF
	for depth_scale: float in [0.75, 1.0]:
		var x: float = world.ball_position.x + attack_sign * depth * depth_scale
		for y_offset: float in [-lane, 0.0, lane]:
			var candidate := world.clamp_to_field(Vector2(x, center.y + y_offset), EDGE_MARGIN)
			var score := _score_support_run_target(world, self_state, candidate)
			if score > best_score:
				best_score = score
				best = candidate
	return best


## 前插候选点评分：前进收益、与队友间距、落点空当、传球线路、远离本方球门与保持原位边路。
func _score_support_run_target(world: WorldView, self_state: WorldView.UnitSnapshot, target: Vector2) -> float:
	var field := world.field_bounds
	var field_width := maxf(field.size.x, 1.0)
	var half_width := maxf(field.size.x * 0.5, 1.0)
	var center := field.position + field.size * 0.5
	var attack_sign := _attack_sign()
	var progress := clampf(target.x * attack_sign / half_width, -1.0, 1.0)
	var depth := clampf((target.x - world.ball_position.x) * attack_sign / field_width, -1.0, 1.0)
	var spacing := clampf(_nearest_teammate_distance(world, self_state, target) / maxf(field_width * 0.25, 1.0), 0.0, 1.0)
	var openness := _point_clearance_ratio(world, target)
	var lane := _lane_clearance_ratio(world, world.ball_position, target)
	var safety := clampf(target.distance_to(_own_goal_position(world)) / field_width, 0.0, 1.0)

	var home_side_bonus := 0.0
	var home_side := signf(home_position.y - center.y)
	if absf(home_side) > 0.01 and signf(target.y - center.y) == home_side:
		home_side_bonus = 0.15

	return progress * 0.7 + depth * 0.5 + spacing * 0.4 + openness * 0.5 + lane * 0.4 + safety * 0.2 + home_side_bonus


## 抢二点/抢点：站到对方球门前的空当区域，纵向跟随球的位置。
func _support_rebound_target(world: WorldView) -> Vector2:
	var field := world.field_bounds
	var center := field.position + field.size * 0.5
	var field_width := maxf(field.size.x, 1.0)
	var attack_goal := _attack_goal_position(world)
	var target_x := attack_goal.x - _attack_sign() * field_width * clampf(support_rebound_depth_fraction, 0.0, 1.0)
	var target_y := lerpf(center.y, world.ball_position.y, 0.5)
	return world.clamp_to_field(Vector2(target_x, target_y), EDGE_MARGIN)


## 回收：退到球与本方球门之间，并向中路靠拢保护。
func _support_cover_target(world: WorldView) -> Vector2:
	var field := world.field_bounds
	var center := field.position + field.size * 0.5
	var own_goal := _own_goal_position(world)
	var target := world.ball_position.lerp(own_goal, clampf(support_cover_fraction, 0.0, 1.0))
	target.y = lerpf(target.y, center.y, 0.5)
	return world.clamp_to_field(target, EDGE_MARGIN)


## 某一队距离球最近的单位与球的距离；用于判断球权倾向。
func _nearest_team_ball_distance(world: WorldView, team_id: int) -> float:
	var nearest := INF
	for other in world.units:
		if other.team != team_id:
			continue
		nearest = minf(nearest, other.position.distance_to(world.ball_position))
	return nearest


## 目标点与其他队友的最近距离；用于让副前锋找到空当，避免和主追球者挤在一起。
func _nearest_teammate_distance(world: WorldView, self_state: WorldView.UnitSnapshot, point: Vector2) -> float:
	var nearest := INF
	for other in world.units:
		if other.team != team or other.unit == self_state.unit:
			continue
		nearest = minf(nearest, other.position.distance_to(point))
	return nearest


func _support_mode_label(mode: int) -> String:
	match mode:
		SupportMode.REBOUND:
			return "抢二点"
		SupportMode.COVER:
			return "回收"
		_:
			return "前插"


## 我方进攻方向为右（+1），敌方为左（-1）。
func _attack_sign() -> float:
	return 1.0 if team == Team.OWN else -1.0


## 设置移动目标：把目标约束到场地内，叠加队友/对手避让后输出意图。
## arrival_radius 大于 0 时按距离比例降低移动速度，用于门将平滑接近会缓慢移动的目标。
func _set_move_target(
	world: WorldView,
	self_state: WorldView.UnitSnapshot,
	target: Vector2,
	separation_weight: float,
	arrival_radius: float = 0.0
) -> void:
	var clamped := world.clamp_to_field(target, EDGE_MARGIN)
	target_position = clamped

	var move_target := world.find_next_move_target(self_state.position, clamped)
	var to_target := move_target - self_state.position
	var distance := to_target.length()
	var desired := Vector2.ZERO
	if arrival_radius > 0.0:
		if distance > 0.01:
			desired = to_target / distance * clampf(distance / arrival_radius, 0.0, 1.0)
	elif distance > STOP_DISTANCE:
		desired = to_target / distance

	var steering := desired + _separation(world, self_state) * separation_weight
	if steering.length() > 0.01:
		if arrival_radius > 0.0:
			intent.move_direction = steering.limit_length(1.0)
		else:
			intent.move_direction = steering.normalized()
	else:
		intent.move_direction = Vector2.ZERO


## 与附近单位保持间距；单位之间没有实体碰撞，由 AI 自己避让。
func _separation(world: WorldView, self_state: WorldView.UnitSnapshot) -> Vector2:
	var result := Vector2.ZERO
	for other in world.units:
		if other.unit == self_state.unit:
			continue
		var offset := self_state.position - other.position
		var distance := offset.length()
		if distance > 0.001 and distance < separation_distance:
			result += offset / distance * (1.0 - distance / separation_distance)
	return result


## 攻击范围内有球时先等待合适击球时机，再按本帧触球质量选择方向与力量并击打。
func _strike_if_possible(world: WorldView, self_state: WorldView.UnitSnapshot, delta: float) -> void:
	if not self_state.ball_in_range:
		_contact_elapsed = 0.0
		return
	if not self_state.strike_ready:
		debug_state = "冷却"
		return

	_contact_elapsed += maxf(delta, 0.0)
	if _contact_elapsed < maxf(contact_min_time, 0.0):
		debug_state = "等球"
		return

	var quality := _contact_quality(world, self_state)
	if _contact_elapsed < maxf(contact_max_time, contact_min_time):
		var radius := maxf(self_state.attack_radius, 0.001)
		var in_core := self_state.position.distance_to(world.ball_position) <= radius * clampf(contact_core_ratio, 0.0, 1.0)
		var stable_ready := world.ball_path_stability >= clampf(contact_stability_threshold, 0.0, 1.0)
		var moving_away := (world.ball_position - self_state.position).dot(world.ball_velocity) > 0.0
		if not moving_away and not (in_core and stable_ready):
			debug_state = "等击球点"
			return

	var option := _choose_kick_option(world)
	var target: Vector2 = option["target"]
	var kind: int = option["kind"]
	var aim := target - world.ball_position
	if aim.is_zero_approx():
		return

	intent.strike = true
	intent.strike_direction = _apply_aim_error(world, aim.normalized(), quality)
	intent.power_scale = lerpf(clampf(contact_quality_power_min, 0.0, 1.0), 1.0, quality)
	debug_state = "%s(质量%d%%)" % [_kick_state_label(kind, world), roundi(quality * 100.0)]


## 触球质量 0..1：球路稳定度、球速与球在攻击范围中的位置共同决定。
## 只描述本次出脚的执行质量，不读取或推算对手的攻击冷却。
func _contact_quality(world: WorldView, self_state: WorldView.UnitSnapshot) -> float:
	var speed := world.ball_velocity.length()
	var speed_factor := 1.0 - 0.5 * clampf(speed / maxf(ball_speed_reference, 0.001), 0.0, 1.0)
	var stability := clampf(world.ball_path_stability, 0.0, 1.0)
	var radius := maxf(self_state.attack_radius, 0.001)
	var centrality := 1.0 - clampf(self_state.position.distance_to(world.ball_position) / radius, 0.0, 1.0)
	var position_factor := 0.5 + 0.5 * centrality
	return clampf(stability * speed_factor * position_factor, 0.0, 1.0)


## 依次评估所有技能：每帧最多写入一个技能意图，其余技能只记录未发原因。
## 飞弹沿用 S1 的既有优先级；其后依次为屏障、重拳、跳跃、加速。
func _try_use_skills(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	_try_use_missile(world, self_state)
	_try_use_barrier(world, self_state)
	_try_use_heavy_punch(world, self_state)
	_try_use_jump(world, self_state)
	_try_use_speed_boost(world, self_state)
	_try_use_supernova(world, self_state)
	_try_use_burst_missile(world, self_state)
	_try_use_hook(world, self_state)
	_try_use_volley(world, self_state)
	_try_use_flying_kick(world, self_state)
	_try_use_hammer_swing(world, self_state)
	_try_use_flail_smash(world, self_state)
	_try_use_rocket_charge(world, self_state)
	_try_use_overdrive(world, self_state)
	_try_use_deploy_turret(world, self_state)
	_try_use_shield_bash(world, self_state)


## 火箭冲锋中的 AI：朝球所在方向冲锋，接近球、越过球所在横向通道或球已进入攻击范围时主动停止。
func _update_rocket_charge_ai(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	target_position = world.ball_position
	debug_state = "冲锋减速" if not self_state.rocket_charging else "火箭冲锋"
	if not self_state.rocket_charging:
		return

	var should_stop := _should_stop_rocket_charge(world, self_state)
	intent.stop_charge = should_stop
	if should_stop:
		debug_skill_action = "火箭冲锋·主动停止"
		_report_skill_decision(world, "火箭冲锋", true, "停止", 0.0, 0.0, "", "")
	else:
		_report_skill_decision(world, "火箭冲锋", false, "", 0.0, 0.0, "charging", "冲锋中")


## 判断是否应主动停止冲锋：球进入攻击范围、已越过球或即将越过后方的球路通道。
func _should_stop_rocket_charge(world: WorldView, self_state: WorldView.UnitSnapshot) -> bool:
	if self_state.ball_in_range:
		return true
	var charge_direction := self_state.rocket_charge_direction
	if charge_direction.is_zero_approx():
		return true
	var to_ball := world.ball_position - self_state.position
	var stop_reach := maxf(self_state.attack_radius, 0.0) + 6.0
	if to_ball.length() <= stop_reach:
		return true
	var forward := to_ball.dot(charge_direction)
	var lateral := absf(to_ball.dot(charge_direction.orthogonal()))
	return forward <= stop_reach and lateral <= maxf(self_state.attack_radius, 0.0) + 18.0


## 尝试用飞弹技能：本机没有可直接击打的球、且队友没有在击球范围内时，
## 优先评估“飞弹命中球”的球路价值，其次评估能否击中贴近球的敌方角色。
## 只在快照硬门槛通过、预测线路畅通且收益达到阈值时写入技能意图。
## 每次评估都会更新当前决策摘要，并在结果或原因变化时追加一条事件。
func _try_use_missile(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	if not _has_missile_skill(self_state):
		_clear_skill_decision("飞弹")
		return

	if self_state.ball_in_range:
		_report_skill_decision(world, "飞弹", false, "", 0.0, 0.0, "ball_in_range", "球在攻击范围")
		return
	if _teammate_has_ball_in_range(world):
		_report_skill_decision(world, "飞弹", false, "", 0.0, 0.0, "teammate_in_range", "队友在击球范围")
		return

	var threshold := maxf(missile_min_ball_score, 0.0)
	var ball_option := _choose_missile_ball_option(world, self_state)
	if ball_option.has("slot"):
		_emit_missile_intent(world, ball_option)
		var ball_score: float = ball_option["score"]
		debug_skill_action = "飞弹·球(%.2f)" % ball_score
		debug_state = debug_skill_action
		_report_skill_decision(world, "飞弹", true, "球", ball_score, threshold, "", "")
		return

	var enemy_option := _choose_missile_enemy_option(world, self_state)
	if enemy_option.has("slot"):
		_emit_missile_intent(world, enemy_option)
		var enemy_score: float = enemy_option["score"]
		var target_name := String(enemy_option.get("target_name", ""))
		var target_label := "敌" if target_name.is_empty() else "敌·%s" % target_name
		debug_skill_action = "飞弹·敌(%.2f)" % enemy_score
		debug_state = debug_skill_action
		_report_skill_decision(world, "飞弹", true, target_label, enemy_score, 0.0, "", "")
		return

	var ball_reason_code := String(ball_option.get("reason_code", "unknown"))
	var ball_reason_text := String(ball_option.get("reason_text", "未知原因"))
	var enemy_reason_code := String(enemy_option.get("reason_code", "unknown"))
	var enemy_reason_text := String(enemy_option.get("reason_text", "未知原因"))
	_report_skill_decision(
		world, "飞弹", false, "", 0.0, threshold,
		"%s;%s" % [ball_reason_code, enemy_reason_code],
		"球:%s / 敌:%s" % [ball_reason_text, enemy_reason_text])


## 尝试用屏障挡球：球朝本方球门运动，且屏障能落在来球线路、球会在屏障存在期间到达时施放。
func _try_use_barrier(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "屏障"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无屏障栏位"
	for slot in range(self_state.skills.size()):
		var barrier := self_state.skills[slot] as BarrierSkill
		if barrier == null:
			continue
		has_slot = true
		var block_reason := _skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var shared := _skill_shared_skip(self_state)
		if not shared.is_empty():
			_report_skill_decision(world, skill_name, false, "", 0.0, 0.0,
				String(shared["reason_code"]), String(shared["reason_text"]))
			return
		var option := _choose_barrier_option(world, self_state, barrier)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_threat"))
			reason_text = String(option.get("reason_text", "球没有威胁"))
			continue
		intent.skill_slot = slot
		intent.skill_direction = _apply_aim_error(world, option["direction"], 1.0)
		var score: float = option["score"]
		debug_skill_action = "屏障·挡球(%.2f)" % score
		debug_state = debug_skill_action
		_report_skill_decision(world, skill_name, true, "挡球", score, 0.0, "", "")
		return
	if not has_slot:
		_clear_skill_decision(skill_name)
		return
	_report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 选择一次屏障施放：返回旋转朝向或失败原因。
func _choose_barrier_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, barrier: BarrierSkill
) -> Dictionary:
	var speed := world.ball_velocity.length()
	if speed <= 0.001 or speed < maxf(barrier_min_ball_speed, 0.0):
		return {"reason_code": "ball_slow", "reason_text": "球速不足"}
	if -world.ball_velocity.x * _attack_sign() <= 0.0:
		return {"reason_code": "not_toward_goal", "reason_text": "球未朝本方球门"}
	var own_goal := _own_goal_position(world)
	if world.ball_position.distance_to(own_goal) > maxf(barrier_threat_distance, 0.0):
		return {"reason_code": "far_from_goal", "reason_text": "球离本方球门较远"}

	var velocity_dir := world.ball_velocity / speed
	var incoming := -velocity_dir
	var spawn_distance := maxf(barrier.spawn_distance, 0.0)
	var center := self_state.position + incoming * spawn_distance
	var relative := center - world.ball_position
	var along := relative.dot(velocity_dir)
	if along <= 0.0:
		return {"reason_code": "behind_ball", "reason_text": "屏障不在来球前方"}
	var half_length := maxf(barrier.barrier_length, 0.0) * 0.5
	var perpendicular := (relative - velocity_dir * along).length()
	if perpendicular > half_length + world.ball_radius:
		return {"reason_code": "miss_line", "reason_text": "屏障挡不到来球线路"}
	var time_to_barrier := along / speed
	if time_to_barrier > maxf(barrier.duration, 0.0):
		return {"reason_code": "too_slow", "reason_text": "球到达前屏障会消失"}
	return {"direction": incoming, "score": time_to_barrier}


## 尝试用重拳：敌方目标在重拳范围内且贴近球时，朝预判位置出拳。
func _try_use_heavy_punch(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "重拳"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无重拳栏位"
	for slot in range(self_state.skills.size()):
		var punch := self_state.skills[slot] as HeavyPunchSkill
		if punch == null:
			continue
		has_slot = true
		var block_reason := _skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var shared := _skill_shared_skip(self_state)
		if not shared.is_empty():
			_report_skill_decision(world, skill_name, false, "", 0.0, 0.0,
				String(shared["reason_code"]), String(shared["reason_text"]))
			return
		var option := _choose_heavy_punch_target(world, self_state, punch)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "重拳范围内没有争球敌人"))
			continue
		intent.skill_slot = slot
		intent.skill_direction = _apply_aim_error(world, option["direction"], 1.0)
		var score: float = option["score"]
		var target_name := String(option.get("target_name", ""))
		var target_label := "敌" if target_name.is_empty() else "敌·%s" % target_name
		debug_skill_action = "重拳·敌(%.2f)" % score
		debug_state = debug_skill_action
		_report_skill_decision(world, skill_name, true, target_label, score, 0.0, "", "")
		return
	if not has_slot:
		_clear_skill_decision(skill_name)
		return
	_report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 在敌方单位中选择贴近球、且按前摇预判位置落在重拳矩形内、评分最高的目标。
func _choose_heavy_punch_target(
	world: WorldView, self_state: WorldView.UnitSnapshot, punch: HeavyPunchSkill
) -> Dictionary:
	var range_limit := maxf(heavy_punch_ball_range, 0.0)
	if range_limit <= 0.0:
		return {"reason_code": "disabled", "reason_text": "未启用重拳攻击"}
	var lead := maxf(punch.windup_time, 0.0) * clampf(1.0 - prediction_error, 0.0, 1.0)
	var best := {}
	var best_score := -INF
	var reason_code := "no_target"
	var reason_text := "重拳范围内没有争球敌人"
	for other in world.units:
		if other.team == team or other.unit == unit:
			continue
		var ball_distance := other.position.distance_to(world.ball_position)
		if ball_distance > range_limit:
			continue
		if other.invulnerable:
			reason_code = "target_invulnerable"
			reason_text = "目标处于跳跃空中"
			continue
		var predicted := other.position + other.velocity * lead
		var direction := predicted - self_state.position
		if direction.is_zero_approx():
			continue
		direction = direction.normalized()
		if not _point_in_punch_rect(self_state.position, direction, predicted, other.body_radius, punch.reach, punch.width):
			continue
		var score := 1.0 - clampf(ball_distance / maxf(range_limit, 0.001), 0.0, 1.0)
		if score <= best_score:
			continue
		best = {
			"direction": direction,
			"score": score,
			"target_name": other.unit.display_name if other.unit != null else "",
		}
		best_score = score
	if best.is_empty():
		return {"reason_code": reason_code, "reason_text": reason_text}
	return best


## 目标圆是否落在以 origin 为起点、朝 direction 的重拳矩形内；与重拳命中判定一致。
func _point_in_punch_rect(
	origin: Vector2, direction: Vector2, target_position: Vector2,
	target_radius: float, reach: float, width: float
) -> bool:
	var offset := target_position - origin
	var forward_distance := offset.dot(direction)
	if forward_distance + target_radius < 0.0 or forward_distance - target_radius > maxf(reach, 0.0):
		return false
	return absf(offset.dot(direction.orthogonal())) - target_radius <= maxf(width, 0.0) * 0.5


## 尝试用跳跃越过阻挡：步行路线不可直达、且跳跃落点能明显缩短到目标距离时使用。
func _try_use_jump(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "跳跃"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无跳跃栏位"
	for slot in range(self_state.skills.size()):
		var jump := self_state.skills[slot] as JumpSkill
		if jump == null:
			continue
		has_slot = true
		var block_reason := _skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var shared := _skill_shared_skip(self_state)
		if not shared.is_empty():
			_report_skill_decision(world, skill_name, false, "", 0.0, 0.0,
				String(shared["reason_code"]), String(shared["reason_text"]))
			return
		var option := _choose_jump_option(world, self_state, jump)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_jump"))
			reason_text = String(option.get("reason_text", "跳跃收益不足"))
			continue
		intent.skill_slot = slot
		intent.skill_direction = option["direction"]
		var gain: float = option["score"]
		debug_skill_action = "跳跃·越墙(%.0f)" % gain
		debug_state = debug_skill_action
		_report_skill_decision(world, skill_name, true, "越墙", gain, 0.0, "", "")
		return
	if not has_slot:
		_clear_skill_decision(skill_name)
		return
	_report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 选择一次越墙跳跃：返回朝目标的方向或失败原因。
func _choose_jump_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, jump: JumpSkill
) -> Dictionary:
	if world.terrain == null:
		return {"reason_code": "no_terrain", "reason_text": "没有地形数据"}
	var target := target_position
	var offset := target - self_state.position
	var current_distance := offset.length()
	var min_gain := maxf(jump_min_gain, 0.0)
	if current_distance <= min_gain:
		return {"reason_code": "near_target", "reason_text": "离目标已经很近"}
	if world.terrain.has_walkable_line(self_state.position, target):
		return {"reason_code": "path_clear", "reason_text": "步行路线可达"}
	var jump_distance := maxf(jump.jump_speed, 0.0) * maxf(jump.jump_duration, 0.0)
	if jump_distance <= 0.0:
		return {"reason_code": "no_distance", "reason_text": "跳跃距离为零"}
	var direction := offset / current_distance
	var landing := world.terrain.find_jump_landing(
		self_state.position, direction, jump_distance, self_state.body_radius)
	if landing.distance_to(self_state.position) <= 0.001:
		return {"reason_code": "no_landing", "reason_text": "找不到可站立落点"}
	var gain := current_distance - landing.distance_to(target)
	if gain < min_gain:
		return {"reason_code": "low_gain", "reason_text": "跳跃收益不足"}
	return {"direction": direction, "score": gain}


## 尝试用加速：到当前移动目标的距离达到门槛时使用，效果结束后由 Unit 开始冷却。
func _try_use_speed_boost(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "加速"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无加速栏位"
	for slot in range(self_state.skills.size()):
		var boost := self_state.skills[slot] as SpeedBoostSkill
		if boost == null:
			continue
		has_slot = true
		var block_reason := _skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var shared := _skill_shared_skip(self_state)
		if not shared.is_empty():
			_report_skill_decision(world, skill_name, false, "", 0.0, 0.0,
				String(shared["reason_code"]), String(shared["reason_text"]))
			return
		if intent.move_direction.is_zero_approx():
			reason_code = "standing"
			reason_text = "当前没有移动方向"
			continue
		var target_distance := self_state.position.distance_to(target_position)
		if target_distance < maxf(speed_boost_min_distance, 0.0):
			reason_code = "near_target"
			reason_text = "离目标较近"
			continue
		intent.skill_slot = slot
		intent.skill_direction = Vector2.ZERO
		debug_skill_action = "加速"
		debug_state = debug_skill_action
		_report_skill_decision(world, skill_name, true, "移动", target_distance, 0.0, "", "")
		return
	if not has_slot:
		_clear_skill_decision(skill_name)
		return
	_report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 尝试用超新星：开始蓄力后，等范围覆盖目标或蓄满时松开释放。
## 蓄力期间保持行动锁，其他技能与击打都会因行动锁不可用。
func _try_use_supernova(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "超新星"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无超新星栏位"
	for slot in range(self_state.skills.size()):
		var nova := self_state.skills[slot] as SupernovaSkill
		if nova == null:
			continue
		has_slot = true

		if slot < self_state.skill_charging.size() and self_state.skill_charging[slot]:
			var elapsed := 0.0
			if slot < self_state.skill_charge_elapsed.size():
				elapsed = self_state.skill_charge_elapsed[slot]
			var radius := nova.get_radius(elapsed)
			var charge_target := _choose_supernova_target(world, self_state, nova)
			var should_release := elapsed >= nova.get_charge_time() or radius >= maxf(nova.max_radius, 0.0)
			if not charge_target.is_empty() and radius >= float(charge_target["distance"]) + float(charge_target["radius"]):
				should_release = true
			if should_release:
				intent.skill_slot = slot
				intent.skill_direction = Vector2.ZERO
				intent.skill_release = true
				debug_skill_action = "超新星·炸开(%.0f)" % radius
				debug_state = debug_skill_action
				_report_skill_decision(world, skill_name, true, "炸开", radius, 0.0, "", "")
			else:
				_report_skill_decision(world, skill_name, false, "", radius, 0.0, "charging", "蓄力中")
			return

		var block_reason := _skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var shared := _skill_shared_skip(self_state)
		if not shared.is_empty():
			_report_skill_decision(world, skill_name, false, "", 0.0, 0.0,
				String(shared["reason_code"]), String(shared["reason_text"]))
			return
		var target := _choose_supernova_target(world, self_state, nova)
		if target.is_empty():
			reason_code = "no_target"
			reason_text = "范围内没有可炸目标"
			continue
		intent.skill_slot = slot
		intent.skill_direction = Vector2.ZERO
		intent.skill_release = false
		debug_skill_action = "超新星·蓄力"
		debug_state = debug_skill_action
		_report_skill_decision(world, skill_name, true, "蓄力", 0.0, 0.0, "", "")
		return
	if not has_slot:
		_clear_skill_decision(skill_name)
		return
	_report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 在超新星最大范围内选择最近的有效目标（球或敌方角色），返回距离与目标半径。
func _choose_supernova_target(
	world: WorldView, self_state: WorldView.UnitSnapshot, nova: SupernovaSkill
) -> Dictionary:
	var max_radius := maxf(nova.max_radius, 0.0)
	if max_radius <= 0.0:
		return {}
	var best := {}
	var best_distance := INF

	if not self_state.ball_in_range:
		var ball_distance := self_state.position.distance_to(world.ball_position)
		if ball_distance <= max_radius:
			best = {"distance": ball_distance, "radius": world.ball_radius, "name": "球"}
			best_distance = ball_distance

	for other in world.units:
		if other.team == team or other.unit == unit or other.invulnerable:
			continue
		var distance := other.position.distance_to(self_state.position)
		if distance > max_radius or distance >= best_distance:
			continue
		best = {
			"distance": distance,
			"radius": other.body_radius,
			"name": other.unit.display_name if other.unit != null else "敌",
		}
		best_distance = distance
	return best


## 尝试用爆裂飞弹：优先命中球，其次攻击贴近球的敌方角色；参数取技能自身数值。
func _try_use_burst_missile(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "爆裂飞弹"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无爆裂飞弹栏位"
	for slot in range(self_state.skills.size()):
		var burst := self_state.skills[slot] as BurstMissileSkill
		if burst == null:
			continue
		has_slot = true
		var block_reason := _skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var shared := _skill_shared_skip(self_state)
		if not shared.is_empty():
			_report_skill_decision(world, skill_name, false, "", 0.0, 0.0,
				String(shared["reason_code"]), String(shared["reason_text"]))
			return
		var option := _choose_projectile_target(
			world, self_state, burst.projectile_speed, burst.max_distance, SkillBurstMissile.RADIUS)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "没有合适目标"))
			continue
		intent.skill_slot = slot
		intent.skill_direction = _apply_aim_error(world, option["direction"], 1.0)
		var score: float = option["score"]
		var target_label := String(option.get("target_label", "目标"))
		debug_skill_action = "爆裂飞弹·%s(%.2f)" % [target_label, score]
		debug_state = debug_skill_action
		_report_skill_decision(world, skill_name, true, target_label, score, 0.0, "", "")
		return
	if not has_slot:
		_clear_skill_decision(skill_name)
		return
	_report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 尝试用钩子：把球或靠近球的敌方角色拉向自己；球被拉向前场或敌人被拉离球门方向时使用。
func _try_use_hook(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "钩子"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无钩子栏位"
	for slot in range(self_state.skills.size()):
		var hook := self_state.skills[slot] as HookSkill
		if hook == null:
			continue
		has_slot = true
		var block_reason := _skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var shared := _skill_shared_skip(self_state)
		if not shared.is_empty():
			_report_skill_decision(world, skill_name, false, "", 0.0, 0.0,
				String(shared["reason_code"]), String(shared["reason_text"]))
			return
		var option := _choose_hook_option(world, self_state, hook)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "没有可勾目标"))
			continue
		intent.skill_slot = slot
		intent.skill_direction = _apply_aim_error(world, option["direction"], 1.0)
		var score: float = option["score"]
		var target_label := String(option.get("target_label", "目标"))
		debug_skill_action = "钩子·%s(%.2f)" % [target_label, score]
		debug_state = debug_skill_action
		_report_skill_decision(world, skill_name, true, target_label, score, 0.0, "", "")
		return
	if not has_slot:
		_clear_skill_decision(skill_name)
		return
	_report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 选择钩子目标：优先球（自己位于球的前方时把球拉向前场），其次靠近球的敌方角色。
func _choose_hook_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, hook: HookSkill
) -> Dictionary:
	var reach := hook.get_max_reach()
	if reach <= 0.0:
		return {"reason_code": "no_range", "reason_text": "钩子没有有效射程"}
	var attack_sign := _attack_sign()
	var best := {}
	var best_score := -INF
	var reason_code := "no_target"
	var reason_text := "没有可勾目标"

	if not self_state.ball_in_range:
		var ball_offset := world.ball_position - self_state.position
		var ball_distance := ball_offset.length()
		if ball_distance > 0.001 and ball_distance <= reach:
			if (self_state.position.x - world.ball_position.x) * attack_sign > 0.0:
				if world.has_ball_line(self_state.position, world.ball_position):
					best = {
						"direction": ball_offset / ball_distance,
						"score": 1.0 - clampf(ball_distance / maxf(reach, 0.001), 0.0, 1.0),
						"target_label": "球",
					}
					best_score = float(best["score"])
				else:
					reason_code = "blocked"
					reason_text = "线路被地形挡住"
			else:
				reason_code = "behind_ball"
				reason_text = "自己不在球的前方"

	var enemy_range := maxf(missile_enemy_ball_range, 0.0)
	if enemy_range > 0.0:
		for other in world.units:
			if other.team == team or other.unit == unit or other.invulnerable:
				continue
			if other.position.distance_to(world.ball_position) > enemy_range:
				continue
			var offset := other.position - self_state.position
			var distance := offset.length()
			if distance <= 0.001 or distance > reach:
				continue
			# 自己比目标更靠近对方球门时，拉回目标等于把目标拉离本方球门方向。
			if (self_state.position.x - other.position.x) * attack_sign <= 0.0:
				continue
			if not world.has_ball_line(self_state.position, other.position):
				continue
			var score := 0.6 * (1.0 - clampf(distance / maxf(reach, 0.001), 0.0, 1.0))
			if score <= best_score:
				continue
			best = {
				"direction": offset / distance,
				"score": score,
				"target_label": "敌",
			}
			best_score = score
	if best.is_empty():
		return {"reason_code": reason_code, "reason_text": reason_text}
	return best


## 尝试用连射：按固定方向连续发射小飞弹；与爆裂飞弹共用目标评估但使用自身飞弹参数。
func _try_use_volley(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "连射"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无连射栏位"
	for slot in range(self_state.skills.size()):
		var volley := self_state.skills[slot] as VolleySkill
		if volley == null:
			continue
		has_slot = true
		var block_reason := _skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var shared := _skill_shared_skip(self_state)
		if not shared.is_empty():
			_report_skill_decision(world, skill_name, false, "", 0.0, 0.0,
				String(shared["reason_code"]), String(shared["reason_text"]))
			return
		var option := _choose_projectile_target(
			world, self_state, volley.projectile_speed, volley.max_distance, SkillMissile.RADIUS)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "没有合适目标"))
			continue
		intent.skill_slot = slot
		intent.skill_direction = _apply_aim_error(world, option["direction"], 1.0)
		var score: float = option["score"]
		var target_label := String(option.get("target_label", "目标"))
		debug_skill_action = "连射·%s(%.2f)" % [target_label, score]
		debug_state = debug_skill_action
		_report_skill_decision(world, skill_name, true, target_label, score, 0.0, "", "")
		return
	if not has_slot:
		_clear_skill_decision(skill_name)
		return
	_report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 尝试用飞踢：目标在冲刺距离内、直线可通且不在普通攻击范围时冲向目标。
func _try_use_flying_kick(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "飞踢"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无飞踢栏位"
	for slot in range(self_state.skills.size()):
		var kick := self_state.skills[slot] as FlyingKickSkill
		if kick == null:
			continue
		has_slot = true
		var block_reason := _skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var shared := _skill_shared_skip(self_state)
		if not shared.is_empty():
			_report_skill_decision(world, skill_name, false, "", 0.0, 0.0,
				String(shared["reason_code"]), String(shared["reason_text"]))
			return
		var option := _choose_flying_kick_option(world, self_state, kick)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "没有合适目标"))
			continue
		intent.skill_slot = slot
		intent.skill_direction = option["direction"]
		var distance: float = option["score"]
		var target_label := String(option.get("target_label", "目标"))
		debug_skill_action = "飞踢·%s(%.0f)" % [target_label, distance]
		debug_state = debug_skill_action
		_report_skill_decision(world, skill_name, true, target_label, distance, 0.0, "", "")
		return
	if not has_slot:
		_clear_skill_decision(skill_name)
		return
	_report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 选择飞踢目标：球或贴近球的敌方角色，需在冲刺距离内且直线可通。
func _choose_flying_kick_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, kick: FlyingKickSkill
) -> Dictionary:
	var dash := kick.get_dash_distance()
	if dash <= 0.0:
		return {"reason_code": "no_range", "reason_text": "飞踢距离为零"}
	var min_distance := maxf(self_state.attack_radius, 0.0)
	var best := {}
	var best_score := -INF
	var reason_code := "no_target"
	var reason_text := "没有可飞踢目标"

	if not self_state.ball_in_range:
		var ball_offset := world.ball_position - self_state.position
		var ball_distance := ball_offset.length()
		if ball_distance > min_distance and ball_distance <= dash:
			if _can_fly_kick_line(world, self_state.position, world.ball_position):
				best = {
					"direction": ball_offset / ball_distance,
					"score": ball_distance,
					"target_label": "球",
				}
				best_score = 1.0 - clampf(ball_distance / maxf(dash, 0.001), 0.0, 1.0)
			else:
				reason_code = "blocked"
				reason_text = "线路被地形挡住"

	var enemy_range := maxf(missile_enemy_ball_range, 0.0)
	if enemy_range > 0.0:
		for other in world.units:
			if other.team == team or other.unit == unit or other.invulnerable:
				continue
			if other.position.distance_to(world.ball_position) > enemy_range:
				continue
			var offset := other.position - self_state.position
			var distance := offset.length()
			if distance <= min_distance or distance > dash:
				continue
			if not _can_fly_kick_line(world, self_state.position, other.position):
				continue
			var score := 0.8 * (1.0 - clampf(distance / maxf(dash, 0.001), 0.0, 1.0))
			if score <= best_score:
				continue
			best = {
				"direction": offset / distance,
				"score": distance,
				"target_label": "敌",
			}
			best_score = score
	if best.is_empty():
		return {"reason_code": reason_code, "reason_text": reason_text}
	return best


## 飞踢直线是否可通：有地形时要求步行直线可通。
func _can_fly_kick_line(world: WorldView, from: Vector2, to: Vector2) -> bool:
	if world.terrain == null:
		return true
	return world.terrain.has_walkable_line(from, to)


## 尝试用重锤挥击：球或贴近球的敌方单位落在扇形内时，朝预判位置挥击。
func _try_use_hammer_swing(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "重锤挥击"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无重锤挥击栏位"
	for slot in range(self_state.skills.size()):
		var swing := self_state.skills[slot] as HammerSwingSkill
		if swing == null:
			continue
		has_slot = true
		var block_reason := _skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var shared := _skill_shared_skip(self_state)
		if not shared.is_empty():
			_report_skill_decision(world, skill_name, false, "", 0.0, 0.0,
				String(shared["reason_code"]), String(shared["reason_text"]))
			return
		var option := _choose_hammer_swing_option(world, self_state, swing)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "扇形内没有可攻击目标"))
			continue
		intent.skill_slot = slot
		intent.skill_direction = _apply_aim_error(world, option["direction"], 1.0)
		var score: float = option["score"]
		var target_label := String(option.get("target_label", "目标"))
		debug_skill_action = "重锤挥击·%s(%.2f)" % [target_label, score]
		debug_state = debug_skill_action
		_report_skill_decision(world, skill_name, true, target_label, score, 0.0, "", "")
		return
	if not has_slot:
		_clear_skill_decision(skill_name)
		return
	_report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 选择重锤挥击方向：优先命中球，其次命中贴近球的敌方单位；两者都需落在扇形判定内。
func _choose_hammer_swing_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, swing: HammerSwingSkill
) -> Dictionary:
	var reach := maxf(swing.reach, 0.0)
	var half_angle := swing.get_half_angle()
	if reach <= 0.0 or half_angle <= 0.0:
		return {"reason_code": "no_range", "reason_text": "重锤挥击没有有效范围"}
	var lead := maxf(swing.windup_time, 0.0) * clampf(1.0 - prediction_error, 0.0, 1.0)
	var velocity_scale := clampf(1.0 - prediction_error, 0.0, 1.0)
	var best := {}
	var best_score := -INF

	if not self_state.ball_in_range:
		var predicted := world.predict_ball_position(lead, velocity_scale)
		var offset := predicted - self_state.position
		if offset.length() > 0.001 and offset.length() <= reach + world.ball_radius:
			var direction := offset.normalized()
			if _point_in_fan(offset, world.ball_radius, reach, direction, half_angle):
				best = {
					"direction": direction,
					"score": 1.0 + 0.3 * (1.0 - clampf(offset.length() / maxf(reach, 0.001), 0.0, 1.0)),
					"target_label": "球",
				}
				best_score = float(best["score"])

	var enemy_range := maxf(heavy_punch_ball_range, 0.0)
	if enemy_range > 0.0:
		for other in world.units:
			if other.team == team or other.unit == unit or other.invulnerable:
				continue
			var ball_distance := other.position.distance_to(world.ball_position)
			if ball_distance > enemy_range:
				continue
			var predicted := other.position + other.velocity * lead
			var offset := predicted - self_state.position
			if offset.length() <= 0.001:
				continue
			var direction := offset.normalized()
			if not _point_in_fan(offset, other.body_radius, reach, direction, half_angle):
				continue
			var score := 0.7 * (1.0 - clampf(ball_distance / maxf(enemy_range, 0.001), 0.0, 1.0))
			if score <= best_score:
				continue
			best = {
				"direction": direction,
				"score": score,
				"target_label": "敌",
			}
			best_score = score
	if best.is_empty():
		return {"reason_code": "no_target", "reason_text": "扇形内没有可攻击目标"}
	return best


## 目标圆是否落在以 origin 为顶点、朝 direction 的扇形内；与 SkillArea 的扇形判定一致。
func _point_in_fan(
	offset: Vector2, target_radius: float, reach: float, direction: Vector2, half_angle: float
) -> bool:
	var distance := offset.length()
	if distance - maxf(target_radius, 0.0) > reach:
		return false
	if distance <= maxf(target_radius, 0.0) + 0.001:
		return true
	if half_angle >= PI:
		return true
	var angular_margin := asin(clampf(maxf(target_radius, 0.0) / distance, 0.0, 1.0))
	return offset.dot(direction) / distance >= cos(half_angle + angular_margin)


## 尝试用摆锤击：球或贴近球的敌方单位位于指定方向前的圆形范围内时施放。
func _try_use_flail_smash(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "摆锤击"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无摆锤击栏位"
	for slot in range(self_state.skills.size()):
		var flail := self_state.skills[slot] as FlailSmashSkill
		if flail == null:
			continue
		has_slot = true
		var block_reason := _skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var shared := _skill_shared_skip(self_state)
		if not shared.is_empty():
			_report_skill_decision(world, skill_name, false, "", 0.0, 0.0,
				String(shared["reason_code"]), String(shared["reason_text"]))
			return
		var option := _choose_flail_smash_option(world, self_state, flail)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "摆锤范围内没有可攻击目标"))
			continue
		intent.skill_slot = slot
		intent.skill_direction = _apply_aim_error(world, option["direction"], 1.0)
		var score: float = option["score"]
		var target_label := String(option.get("target_label", "目标"))
		debug_skill_action = "摆锤击·%s(%.2f)" % [target_label, score]
		debug_state = debug_skill_action
		_report_skill_decision(world, skill_name, true, target_label, score, 0.0, "", "")
		return
	if not has_slot:
		_clear_skill_decision(skill_name)
		return
	_report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 选择摆锤击方向：圆形中心固定在自身前方 offset_distance 处，优先让球、其次让贴近球的敌人落入圆内。
func _choose_flail_smash_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, flail: FlailSmashSkill
) -> Dictionary:
	var hit_radius := maxf(flail.radius, 0.0)
	if hit_radius <= 0.0:
		return {"reason_code": "no_range", "reason_text": "摆锤击没有有效范围"}
	var lead := maxf(flail.windup_time, 0.0) * clampf(1.0 - prediction_error, 0.0, 1.0)
	var velocity_scale := clampf(1.0 - prediction_error, 0.0, 1.0)
	var best := {}
	var best_score := -INF

	if not self_state.ball_in_range:
		var predicted := world.predict_ball_position(lead, velocity_scale)
		var offset := predicted - self_state.position
		if offset.length() > 0.001:
			var direction := offset.normalized()
			var center := flail.get_hit_center(self_state.position, direction)
			if predicted.distance_to(center) <= hit_radius + world.ball_radius:
				var score := 1.0 + 0.3 * (1.0 - clampf(offset.length() / maxf(flail.offset_distance + hit_radius, 0.001), 0.0, 1.0))
				best = {"direction": direction, "score": score, "target_label": "球"}
				best_score = score

	var enemy_range := maxf(heavy_punch_ball_range, 0.0)
	if enemy_range > 0.0:
		for other in world.units:
			if other.team == team or other.unit == unit or other.invulnerable:
				continue
			var ball_distance := other.position.distance_to(world.ball_position)
			if ball_distance > enemy_range:
				continue
			var predicted := other.position + other.velocity * lead
			var offset := predicted - self_state.position
			if offset.length() <= 0.001:
				continue
			var direction := offset.normalized()
			var center := flail.get_hit_center(self_state.position, direction)
			if predicted.distance_to(center) > hit_radius + other.body_radius:
				continue
			var score := 0.7 * (1.0 - clampf(ball_distance / maxf(enemy_range, 0.001), 0.0, 1.0))
			if score <= best_score:
				continue
			best = {"direction": direction, "score": score, "target_label": "敌"}
			best_score = score
	if best.is_empty():
		return {"reason_code": "no_target", "reason_text": "摆锤范围内没有可攻击目标"}
	return best


## 尝试用火箭冲锋：当前移动目标较远、直线可通且冲锋能明显拉近距离时使用。
func _try_use_rocket_charge(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "火箭冲锋"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无火箭冲锋栏位"
	for slot in range(self_state.skills.size()):
		var charge := self_state.skills[slot] as RocketChargeSkill
		if charge == null:
			continue
		has_slot = true
		var block_reason := _skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var shared := _skill_shared_skip(self_state)
		if not shared.is_empty():
			_report_skill_decision(world, skill_name, false, "", 0.0, 0.0,
				String(shared["reason_code"]), String(shared["reason_text"]))
			return
		var option := _choose_rocket_charge_option(world, self_state, charge)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_use"))
			reason_text = String(option.get("reason_text", "不适合冲锋"))
			continue
		intent.skill_slot = slot
		intent.skill_direction = option["direction"]
		var score: float = option["score"]
		debug_skill_action = "火箭冲锋·接近(%.0f)" % score
		debug_state = debug_skill_action
		_report_skill_decision(world, skill_name, true, "接近", score, 0.0, "", "")
		return
	if not has_slot:
		_clear_skill_decision(skill_name)
		return
	_report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 判断一次火箭冲锋是否值得：目标在可冲锋距离内、直线可通、明显拉近且不背向进攻方向。
func _choose_rocket_charge_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, charge: RocketChargeSkill
) -> Dictionary:
	var max_distance := maxf(charge.get_charge_distance(), 0.0)
	var target := target_position
	var offset := target - self_state.position
	var distance := offset.length()
	var min_distance := maxf(self_state.attack_radius * 3.0, 72.0)
	if distance < min_distance:
		return {"reason_code": "too_close", "reason_text": "目标距离太近"}
	if distance > max_distance:
		return {"reason_code": "too_far", "reason_text": "目标超出冲锋距离"}
	if distance <= 0.001:
		return {"reason_code": "no_target", "reason_text": "没有冲锋目标"}
	var direction := offset / distance
	if direction.x * _attack_sign() < -0.25:
		return {"reason_code": "wrong_way", "reason_text": "方向背向进攻"}
	if world.terrain != null and not world.terrain.has_walkable_line(self_state.position, target):
		return {"reason_code": "blocked", "reason_text": "冲锋路线被地形挡住"}
	var travel := minf(max_distance, distance)
	var stop_position := self_state.position + direction * travel
	var gain := distance - stop_position.distance_to(target)
	if gain < 24.0:
		return {"reason_code": "low_gain", "reason_text": "冲锋收益不足"}
	return {"direction": direction, "score": distance}


## 尝试用过载加速：热量足够、当前正在移动且目标较远时使用；效果结束后由 Unit 开始冷却。
func _try_use_overdrive(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "过载加速"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无过载加速栏位"
	for slot in range(self_state.skills.size()):
		var overdrive := self_state.skills[slot] as OverdriveSkill
		if overdrive == null:
			continue
		has_slot = true
		var block_reason := _skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var shared := _skill_shared_skip(self_state)
		if not shared.is_empty():
			_report_skill_decision(world, skill_name, false, "", 0.0, 0.0,
				String(shared["reason_code"]), String(shared["reason_text"]))
			return
		if intent.move_direction.is_zero_approx():
			reason_code = "standing"
			reason_text = "当前没有移动方向"
			continue
		var target_distance := self_state.position.distance_to(target_position)
		if target_distance < maxf(speed_boost_min_distance, 0.0):
			reason_code = "near_target"
			reason_text = "离目标较近"
			continue
		intent.skill_slot = slot
		intent.skill_direction = Vector2.ZERO
		var heat := 0.0
		if slot < self_state.skill_heat.size():
			heat = self_state.skill_heat[slot]
		debug_skill_action = "过载加速(热量%.0f)" % heat
		debug_state = debug_skill_action
		_report_skill_decision(world, skill_name, true, "移动", heat, 0.0, "", "")
		return
	if not has_slot:
		_clear_skill_decision(skill_name)
		return
	_report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 尝试召唤炮台：没有达到同时存在上限、且在当前移动目标方向上有合法落点时布置。
func _try_use_deploy_turret(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "召唤炮台"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无召唤炮台栏位"
	for slot in range(self_state.skills.size()):
		var deploy := self_state.skills[slot] as DeployTurretSkill
		if deploy == null:
			continue
		has_slot = true
		var block_reason := _skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var shared := _skill_shared_skip(self_state)
		if not shared.is_empty():
			_report_skill_decision(world, skill_name, false, "", 0.0, 0.0,
				String(shared["reason_code"]), String(shared["reason_text"]))
			return
		var direction := target_position - self_state.position
		if direction.is_zero_approx():
			direction = Vector2(_attack_sign(), 0.0)
		var placement := deploy.find_deploy_position(unit, direction)
		if placement.is_empty():
			reason_code = "no_space"
			reason_text = "召唤方向上没有可站立位置"
			continue
		var distance: float = placement["distance"]
		intent.skill_slot = slot
		intent.skill_direction = placement["direction"]
		debug_skill_action = "召唤炮台·布置(%.0f)" % distance
		debug_state = debug_skill_action
		_report_skill_decision(world, skill_name, true, "布置", distance, 0.0, "", "")
		return
	if not has_slot:
		_clear_skill_decision(skill_name)
		return
	_report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 尝试用盾击：球在冲刺距离附近且直线可通时，朝球短距离突进并用屏障挡球。
func _try_use_shield_bash(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "盾击"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无盾击栏位"
	for slot in range(self_state.skills.size()):
		var bash := self_state.skills[slot] as ShieldBashSkill
		if bash == null:
			continue
		has_slot = true
		var block_reason := _skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var shared := _skill_shared_skip(self_state)
		if not shared.is_empty():
			_report_skill_decision(world, skill_name, false, "", 0.0, 0.0,
				String(shared["reason_code"]), String(shared["reason_text"]))
			return
		var option := _choose_shield_bash_option(world, self_state, bash)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "没有可盾击接近的目标"))
			continue
		intent.skill_slot = slot
		intent.skill_direction = option["direction"]
		var distance: float = option["score"]
		debug_skill_action = "盾击·挡球(%.0f)" % distance
		debug_state = debug_skill_action
		_report_skill_decision(world, skill_name, true, "挡球", distance, 0.0, "", "")
		return
	if not has_slot:
		_clear_skill_decision(skill_name)
		return
	_report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 选择盾击方向：球在冲刺距离内且未被普通攻击覆盖时朝球冲刺。
func _choose_shield_bash_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, bash: ShieldBashSkill
) -> Dictionary:
	var dash := bash.get_dash_distance()
	if dash <= 0.0:
		return {"reason_code": "no_range", "reason_text": "盾击距离为零"}
	var offset := world.ball_position - self_state.position
	var distance := offset.length()
	if distance <= maxf(self_state.attack_radius, 0.0):
		return {"reason_code": "too_close", "reason_text": "球已在攻击范围"}
	if distance > dash + maxf(self_state.attack_radius, 0.0):
		return {"reason_code": "too_far", "reason_text": "球超出盾击距离"}
	if not _can_fly_kick_line(world, self_state.position, world.ball_position):
		return {"reason_code": "blocked", "reason_text": "盾击路线被地形挡住"}
	return {"direction": offset / distance, "score": distance}


## 弹道类技能（爆裂飞弹/连射）的通用目标评估：优先球路，其次贴近球的敌方角色。
func _choose_projectile_target(
	world: WorldView, self_state: WorldView.UnitSnapshot,
	projectile_speed: float, max_distance: float, projectile_radius: float
) -> Dictionary:
	var speed := maxf(projectile_speed, 0.0)
	var distance_limit := maxf(max_distance, 0.0)
	if speed <= 0.0 or distance_limit <= 0.0:
		return {"reason_code": "no_range", "reason_text": "弹道技能没有有效射程"}
	var threshold := maxf(missile_min_ball_score, 0.0)
	var reason_code := "no_target"
	var reason_text := "没有合适目标"

	var ball_aim := _find_projectile_ball_aim(
		world, self_state.position, speed, distance_limit, projectile_radius)
	if not ball_aim.is_empty():
		var hit_point: Vector2 = ball_aim["position"]
		var ball_direction: Vector2 = ball_aim["direction"]
		if _projectile_path_blocked(
			world, self_state.position, hit_point, null, true, projectile_radius):
			reason_code = "blocked"
			reason_text = "线路被敌方角色挡住"
		elif _direction_aims_at_goal(hit_point, ball_direction, _own_goal_position(world)):
			reason_code = "own_goal"
			reason_text = "回球方向指向本方球门"
		else:
			var ball_score := _score_missile_ball_aim(world, hit_point, ball_direction)
			if ball_score >= threshold:
				return {
					"direction": ball_direction,
					"score": ball_score,
					"target_label": "球",
				}
			reason_code = "low_ball_score"
			reason_text = "评分%.2f<阈值%.2f" % [ball_score, threshold]

	var enemy_aim := _find_projectile_enemy_aim(
		world, self_state.position, speed, distance_limit, projectile_radius,
		maxf(missile_enemy_ball_range, 0.0))
	if enemy_aim.has("direction"):
		var target_name := String(enemy_aim.get("target_name", ""))
		var enemy_label := "敌" if target_name.is_empty() else "敌·%s" % target_name
		return {
			"direction": enemy_aim["direction"],
			"score": enemy_aim["score"],
			"target_label": enemy_label,
		}
	if reason_code == "no_target":
		reason_code = String(enemy_aim.get("reason_code", "no_target"))
		reason_text = String(enemy_aim.get("reason_text", "没有合适目标"))
	return {"reason_code": reason_code, "reason_text": reason_text}


## 本帧是否已经不能再评估技能：已写入技能意图，或球在攻击范围会优先击打。
## 返回空字典表示可以继续；否则包含 reason_code / reason_text。
func _skill_shared_skip(self_state: WorldView.UnitSnapshot) -> Dictionary:
	if intent.skill_slot >= 0:
		return {"reason_code": "occupied", "reason_text": "本帧已用其它技能"}
	if self_state.ball_in_range:
		return {"reason_code": "ball_in_range", "reason_text": "球在攻击范围"}
	return {}


## 当前单位是否装备了至少一个飞弹栏位。
func _has_missile_skill(self_state: WorldView.UnitSnapshot) -> bool:
	for skill in self_state.skills:
		if skill is MissileSkill:
			return true
	return false


## 记录一次技能决策：更新该技能的实时摘要；结果/原因分类变化或成功释放时追加事件。
## 同一单位的多个技能各自去重，debug_skill_decision 按技能栏位顺序拼接当前摘要。
func _report_skill_decision(
	world: WorldView, skill_name: String, fired: bool, target: String, score: float, threshold: float,
	reason_code: String, reason_text: String
) -> void:
	var key := ""
	if fired:
		key = "fired|%s" % target
		_skill_decision_texts[skill_name] = "%s 已发:%s(%.2f)" % [skill_name, target, score]
	else:
		key = "skip|%s" % reason_code
		_skill_decision_texts[skill_name] = "%s 未发(%s)" % [skill_name, reason_text]
	_refresh_skill_decision_text()

	if not fired and String(_last_skill_decision_keys.get(skill_name, "")) == key:
		return
	_last_skill_decision_keys[skill_name] = key

	var event := {
		"time": world.elapsed_time,
		"unit": unit.display_name if unit != null else "",
		"team": team,
		"role": role,
		"skill": skill_name,
		"fired": fired,
		"target": target,
		"score": score,
		"threshold": threshold,
		"reason_code": reason_code,
		"reason_text": reason_text,
	}
	_pending_skill_events.append(event)


## 清除某个技能的当前决策摘要与去重键（该技能不再装备时调用）。
func _clear_skill_decision(skill_name: String) -> void:
	_last_skill_decision_keys.erase(skill_name)
	_skill_decision_texts.erase(skill_name)
	_refresh_skill_decision_text()


## 按技能栏位顺序拼接各技能当前决策摘要，空栏位与无摘要技能跳过。
func _refresh_skill_decision_text() -> void:
	var parts := PackedStringArray()
	if unit == null:
		debug_skill_decision = ""
		return
	for slot in range(unit.get_skill_slot_count()):
		var skill := unit.get_skill(slot)
		if skill == null:
			continue
		var text := String(_skill_decision_texts.get(skill.name, ""))
		if not text.is_empty():
			parts.append(text)
	debug_skill_decision = " / ".join(parts)


## 取走并清空本控制器累积的技能决策事件；由 Pitch 每帧收集并保留最近若干条。
func take_skill_events() -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	events.assign(_pending_skill_events)
	_pending_skill_events.clear()
	return events


## 本队有单位（含玩家）在当前帧可以击打这个球时，不抢先用飞弹处理。
func _teammate_has_ball_in_range(world: WorldView) -> bool:
	for other in world.units:
		if other.team != team or other.unit == unit:
			continue
		if other.ball_in_range:
			return true
	return false


## 在可用飞弹栏位中选择球路评分最高且达到阈值的球目标；失败时返回原因。
func _choose_missile_ball_option(world: WorldView, self_state: WorldView.UnitSnapshot) -> Dictionary:
	var reason_code := "no_slot"
	var reason_text := "无飞弹栏位"
	var threshold := maxf(missile_min_ball_score, 0.0)
	for slot in range(self_state.skills.size()):
		var missile := self_state.skills[slot] as MissileSkill
		if missile == null:
			continue
		var block_reason := _skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var aim := _find_missile_ball_aim(world, self_state.position, missile)
		if aim.is_empty():
			reason_code = "no_ball_intercept"
			reason_text = "无法预判球路落点"
			continue
		var hit_point: Vector2 = aim["position"]
		var direction: Vector2 = aim["direction"]
		if _missile_path_blocked(world, self_state.position, hit_point, null, true):
			reason_code = "blocked"
			reason_text = "线路被敌方角色挡住"
			continue
		if _direction_aims_at_goal(hit_point, direction, _own_goal_position(world)):
			reason_code = "own_goal"
			reason_text = "回球方向指向本方球门"
			continue
		var score := _score_missile_ball_aim(world, hit_point, direction)
		if score < threshold:
			reason_code = "low_ball_score"
			reason_text = "评分%.2f<阈值%.2f" % [score, threshold]
			continue
		return {"slot": slot, "direction": direction, "score": score}
	return {"reason_code": reason_code, "reason_text": reason_text}


## 在可用飞弹栏位中选择位置最合适的敌方目标；失败时返回原因。
func _choose_missile_enemy_option(world: WorldView, self_state: WorldView.UnitSnapshot) -> Dictionary:
	var reason_code := "no_slot"
	var reason_text := "无飞弹栏位"
	for slot in range(self_state.skills.size()):
		var missile := self_state.skills[slot] as MissileSkill
		if missile == null:
			continue
		var block_reason := _skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		if missile_enemy_ball_range <= 0.0:
			reason_code = "enemy_disabled"
			reason_text = "未启用敌方目标"
			continue
		var aim := _find_missile_enemy_aim(world, self_state.position, missile)
		if not aim.has("direction"):
			reason_code = String(aim.get("reason_code", "no_enemy_target"))
			reason_text = String(aim.get("reason_text", "球附近没有可命中的敌方目标"))
			continue
		return {
			"slot": slot,
			"direction": aim["direction"],
			"score": aim["score"],
			"target_name": aim.get("target_name", ""),
		}
	return {"reason_code": reason_code, "reason_text": reason_text}


## 写入飞弹意图，并按敌方难度参数给发射方向叠加确定性瞄准误差。
func _emit_missile_intent(world: WorldView, option: Dictionary) -> void:
	intent.skill_slot = int(option["slot"])
	intent.skill_direction = _apply_aim_error(world, option["direction"], 1.0)


## 求飞弹命中球的最早相遇点与方向；用固定点迭代预判球的减速与反弹，找不到返回空字典。
func _find_missile_ball_aim(world: WorldView, origin: Vector2, missile: MissileSkill) -> Dictionary:
	return _find_projectile_ball_aim(
		world, origin, missile.projectile_speed, missile.max_distance, SkillMissile.RADIUS)


## 通用弹道求交：按给定速度、最大距离与投射物半径预判球的最早相遇点。
func _find_projectile_ball_aim(
	world: WorldView, origin: Vector2, projectile_speed: float,
	max_distance_limit: float, projectile_radius: float
) -> Dictionary:
	var speed := maxf(projectile_speed, 0.001)
	var max_distance := maxf(max_distance_limit, 0.0)
	if max_distance <= 0.0:
		return {}
	var max_time := minf(world.prediction_horizon, max_distance / speed)
	if max_time <= 0.0:
		return {}
	var velocity_scale := clampf(1.0 - prediction_error, 0.0, 1.0)
	var time := clampf(origin.distance_to(world.ball_position) / speed, 0.0, max_time)
	for _iteration in range(MISSILE_AIM_ITERATIONS):
		var predicted := world.predict_ball_position(time, velocity_scale)
		time = clampf(origin.distance_to(predicted) / speed, 0.0, max_time)
	var hit_point := world.predict_ball_position(time, velocity_scale)
	var distance := origin.distance_to(hit_point)
	if distance > max_distance or distance <= 0.001:
		return {}
	if absf(distance - speed * time) > world.ball_radius + projectile_radius:
		return {}
	if not world.has_ball_line(origin, hit_point):
		return {}
	return {"position": hit_point, "direction": (hit_point - origin) / distance, "time": time}


## 预判敌方移动并寻找线路可通、位于球附近的可命中目标；评分越高表示越接近球。
## 失败时返回原因码与原因文本。
func _find_missile_enemy_aim(world: WorldView, origin: Vector2, missile: MissileSkill) -> Dictionary:
	return _find_projectile_enemy_aim(
		world, origin, missile.projectile_speed, missile.max_distance,
		SkillMissile.RADIUS, maxf(missile_enemy_ball_range, 0.0))


## 通用弹道对敌求交：预判敌方移动并寻找线路可通、位于球附近的可命中目标。
func _find_projectile_enemy_aim(
	world: WorldView, origin: Vector2, projectile_speed: float, max_distance_limit: float,
	projectile_radius: float, range_limit: float
) -> Dictionary:
	var speed := maxf(projectile_speed, 0.001)
	var max_distance := maxf(max_distance_limit, 0.0)
	if max_distance <= 0.0 or range_limit <= 0.0:
		return {"reason_code": "enemy_disabled", "reason_text": "未启用敌方目标"}
	var max_time := minf(world.prediction_horizon, max_distance / speed)
	if max_time <= 0.0:
		return {"reason_code": "no_enemy_target", "reason_text": "球附近没有敌方目标"}
	var velocity_scale := clampf(1.0 - prediction_error, 0.0, 1.0)
	var best := {}
	var best_score := -INF
	var reason_code := "no_enemy_target"
	var reason_text := "球附近没有敌方目标"
	for other in world.units:
		if other.team == team or other.unit == unit:
			continue
		var ball_distance := other.position.distance_to(world.ball_position)
		if ball_distance > range_limit:
			continue
		if other.invulnerable:
			reason_code = "target_invulnerable"
			reason_text = "目标处于跳跃空中"
			continue
		var target_velocity := other.velocity * velocity_scale
		var time := clampf(origin.distance_to(other.position) / speed, 0.0, max_time)
		for _iteration in range(MISSILE_AIM_ITERATIONS):
			var predicted_target := other.position + target_velocity * time
			time = clampf(origin.distance_to(predicted_target) / speed, 0.0, max_time)
		var hit_point := other.position + target_velocity * time
		var distance := origin.distance_to(hit_point)
		if distance > max_distance or distance <= 0.001:
			reason_code = "no_target_intercept"
			reason_text = "无法预判敌方移动"
			continue
		if absf(distance - speed * time) > other.body_radius + projectile_radius:
			reason_code = "no_target_intercept"
			reason_text = "无法预判敌方移动"
			continue
		if not world.has_ball_line(origin, hit_point):
			reason_code = "blocked"
			reason_text = "线路被地形挡住"
			continue
		if _projectile_path_blocked(world, origin, hit_point, other.unit, false, projectile_radius):
			reason_code = "blocked"
			reason_text = "线路被其他角色或球挡住"
			continue
		var score := 1.0 - clampf(ball_distance / range_limit, 0.0, 1.0)
		if score <= best_score:
			continue
		best = {
			"direction": (hit_point - origin) / distance,
			"score": score,
			"target_name": other.unit.display_name if other.unit != null else "",
		}
		best_score = score
	if not best.is_empty():
		return best
	return {"reason_code": reason_code, "reason_text": reason_text}


## 飞弹从 from 到 to 的直线是否会被其他敌方角色或（未忽略时）球挡住。
func _missile_path_blocked(world: WorldView, from: Vector2, to: Vector2, ignore_unit: Unit, ignore_ball: bool) -> bool:
	return _projectile_path_blocked(world, from, to, ignore_unit, ignore_ball, SkillMissile.RADIUS)


## 通用弹道路径遮挡：其他敌方角色，以及未忽略时的球。
func _projectile_path_blocked(
	world: WorldView, from: Vector2, to: Vector2, ignore_unit: Unit,
	ignore_ball: bool, projectile_radius: float
) -> bool:
	for other in world.units:
		if other.team == team or other.unit == unit or other.unit == ignore_unit:
			continue
		if _segment_hits_circle(from, to, other.position, other.body_radius + projectile_radius):
			return true
	if not ignore_ball and _segment_hits_circle(
		from, to, world.ball_position, world.ball_radius + projectile_radius):
		return true
	return false


## 线段与圆是否相交；用于飞弹线路上的角色与球遮挡判断。
func _segment_hits_circle(from: Vector2, to: Vector2, center: Vector2, radius: float) -> bool:
	var segment := to - from
	var length_sq := segment.length_squared()
	if length_sq <= 0.000001:
		return from.distance_to(center) <= radius
	var t := clampf((center - from).dot(segment) / length_sq, 0.0, 1.0)
	return (from + segment * t).distance_to(center) <= radius


## 飞弹命中球后的球路评分：把命中点与飞弹方向当作一次远程击球，按基础路线评分比较。
func _score_missile_ball_aim(world: WorldView, hit_point: Vector2, direction: Vector2) -> float:
	var target := world.clamp_to_field(hit_point + direction * maxf(world.field_bounds.size.x, 1.0) * 0.5, EDGE_MARGIN)
	return _score_ball_route(world, hit_point, target)


## 生成候选踢球目标并评分：射门、传球、边路空当与强突；守门员不选择射门候选。
func _choose_kick_option(world: WorldView) -> Dictionary:
	var options: Array[Dictionary] = []
	var ball := world.ball_position

	var space_targets := _keeper_space_targets(world) if role == Role.GOALKEEPER else _space_targets(world)
	for target in space_targets:
		if _can_kick_toward(world, target):
			options.append({"target": target, "kind": KickKind.SPACE})

	if role != Role.GOALKEEPER:
		var attack_goal := _attack_goal_position(world)
		if ball.distance_to(attack_goal) <= maxf(shot_range, 0.0) and _can_kick_toward(world, attack_goal):
			options.append({"target": attack_goal, "kind": KickKind.SHOT})

	for other in world.units:
		if other.team == team:
			continue
		# 允许把球踢向能挡住线路的对手，赌对方击球冷却或失误形成强行突破；
		# 这里只按位置与线路风险评分，不读取或推算对手的攻击冷却。
		if (other.position.x - ball.x) * _attack_sign() <= 0.0:
			continue
		if _can_kick_toward(world, other.position):
			options.append({"target": other.position, "kind": KickKind.BREAKTHROUGH})

	for other in world.units:
		if other.team != team or other.unit == unit:
			continue
		var pass_target := other.position
		if ball.distance_to(pass_target) <= 1.0 or ball.distance_to(pass_target) > maxf(pass_range, 0.0):
			continue
		if _can_kick_toward(world, pass_target):
			options.append({"target": pass_target, "kind": KickKind.PASS})

	if options.is_empty():
		return {"target": _fallback_space_target(world), "kind": KickKind.SPACE}

	var best: Dictionary = options[0]
	var best_score := -INF
	for option in options:
		var option_target: Vector2 = option["target"]
		var option_kind: int = option["kind"]
		var score := _score_kick_option(world, option_target, option_kind)
		if score > best_score:
			best_score = score
			best = option
	return best


## 候选方向的合法性：球路线不被墙/屏障阻挡，且不能直指本方球门；守门员与其他 AI 使用同一方向规则。
func _can_kick_toward(world: WorldView, target: Vector2) -> bool:
	if target.distance_to(world.ball_position) <= 0.001:
		return false
	if not world.has_ball_line(world.ball_position, target):
		return false
	if _aims_at_goal(world, target, _own_goal_position(world)):
		return false
	return true


## 候选方向评分：前进收益、远离本方球门、线路与落点周围对手密度，再按踢球类型加分。
func _score_kick_option(world: WorldView, target: Vector2, kind: int) -> float:
	var score := _score_ball_route(world, world.ball_position, target)

	match kind:
		KickKind.SHOT:
			var goal_distance := world.ball_position.distance_to(_attack_goal_position(world))
			var proximity := 1.0 - clampf(goal_distance / maxf(shot_range, 0.001), 0.0, 1.0)
			score += 1.2 + proximity * maxf(shot_proximity_bonus, 0.0)
		KickKind.PASS:
			# 进攻优先：传出球权不再给基础加分，只有明显向前且更安全的线路才可能压过空当推进。
			score -= 0.15
		KickKind.SPACE:
			score += 0.05
		KickKind.BREAKTHROUGH:
			# 强突仍受线路与落点安全度惩罚，只在没有更好角度时作为有风险的向前选择。
			score += 0.15
	return score


## 从 from 把球送往 target 的基础路线评分：前进收益、远离本方球门、线路与落点周围对手密度。
## 普通踢球与飞弹击球共用同一套权重，飞弹不叠加踢球类型加成。
func _score_ball_route(world: WorldView, from: Vector2, target: Vector2) -> float:
	var field_width := maxf(world.field_bounds.size.x, 1.0)
	var progress := clampf((target.x - from.x) * _attack_sign() / field_width, -1.0, 1.0)
	var own_goal_safety := clampf(target.distance_to(_own_goal_position(world)) / field_width, 0.0, 1.0)
	var lane := _lane_clearance_ratio(world, from, target)
	var target_open := _point_clearance_ratio(world, target)
	var lane_weight := 0.55
	var open_weight := 0.4
	if role == Role.GOALKEEPER:
		lane_weight *= maxf(keeper_route_safety_weight, 0.0)
		open_weight *= maxf(keeper_route_safety_weight, 0.0)
	return progress + own_goal_safety * 0.4 + lane * lane_weight + target_open * open_weight


## 边路空当目标：前后两档、上下两侧；供没有合适传球时推进或解围。
func _space_targets(world: WorldView) -> Array[Vector2]:
	var field := world.field_bounds
	var center := field.position + field.size * 0.5
	var half_width := field.size.x * 0.5
	var half_height := field.size.y * 0.5
	var attack_sign := _attack_sign()
	var side_offset := half_height * 0.65
	var targets: Array[Vector2] = []
	var x_fractions: Array[float] = [0.4, 0.8]
	for x_fraction in x_fractions:
		var x := center.x + attack_sign * half_width * x_fraction
		targets.append(world.clamp_to_field(Vector2(x, center.y - side_offset), EDGE_MARGIN))
		targets.append(world.clamp_to_field(Vector2(x, center.y + side_offset), EDGE_MARGIN))
	return targets


## 门将出球空当：上下侧向、向前斜向、深斜向与回撤斜向四个纵深，优先安全线路。
func _keeper_space_targets(world: WorldView) -> Array[Vector2]:
	var field := world.field_bounds
	var center := field.position + field.size * 0.5
	var half_width := field.size.x * 0.5
	var half_height := field.size.y * 0.5
	var attack_sign := _attack_sign()
	var side_offset := half_height * 0.65
	var targets: Array[Vector2] = []
	var x_values: Array[float] = [
		world.ball_position.x,
		world.ball_position.x + attack_sign * half_width * 0.25,
		world.ball_position.x + attack_sign * half_width * 0.45,
		world.ball_position.x - attack_sign * half_width * 0.15,
	]
	for x in x_values:
		targets.append(world.clamp_to_field(Vector2(x, center.y - side_offset), EDGE_MARGIN))
		targets.append(world.clamp_to_field(Vector2(x, center.y + side_offset), EDGE_MARGIN))
	return targets


## 所有空当目标都不可用时的兜底：优先合法边路目标，再绕球一圈找可通方向。
func _fallback_space_target(world: WorldView) -> Vector2:
	var targets := _keeper_space_targets(world) if role == Role.GOALKEEPER else _space_targets(world)
	for target in targets:
		if _can_kick_toward(world, target):
			return target

	var ball := world.ball_position
	var attack_axis := Vector2(_attack_sign(), 0.0)
	var probe_length := world.field_bounds.size.x * 0.5
	var angles: Array[float] = [
		0.0, 0.35, -0.35, 0.7, -0.7, 1.05, -1.05, 1.4, -1.4,
		1.75, -1.75, 2.1, -2.1, PI * 0.5, -PI * 0.5, 2.6, -2.6, PI]
	for angle in angles:
		var target := world.clamp_to_field(ball + attack_axis.rotated(angle) * probe_length, EDGE_MARGIN)
		if target.distance_to(ball) > 1.0 and _can_kick_toward(world, target):
			return target

	if not targets.is_empty():
		return targets[0]
	return ball + attack_axis


## 判断从球出发、朝目标延伸的射线是否会穿过指定球门开口。
func _aims_at_goal(world: WorldView, target: Vector2, goal_position: Vector2) -> bool:
	return _direction_aims_at_goal(world.ball_position, target - world.ball_position, goal_position)


## 判断从 origin 沿 direction 的射线是否会穿过指定球门开口。
func _direction_aims_at_goal(origin: Vector2, direction: Vector2, goal_position: Vector2) -> bool:
	if absf(direction.x) <= 0.001:
		return false
	var scale := (goal_position.x - origin.x) / direction.x
	if scale <= 0.0:
		return false
	var mouth_half_height := MapPreset.CELL_SIZE * MapPreset.GOAL_OPENING_CELLS * 0.5
	var y_at_goal := origin.y + direction.y * scale
	return absf(y_at_goal) <= mouth_half_height


## 踢球线路周围最近对手与安全间距的比值，范围 0..1。
func _lane_clearance_ratio(world: WorldView, from: Vector2, to: Vector2) -> float:
	var nearest := INF
	for other in world.units:
		if other.team == team:
			continue
		nearest = minf(nearest, _distance_point_to_segment(other.position, from, to))
	if nearest == INF:
		return 1.0
	return clampf(nearest / maxf(kick_lane_clearance, 0.001), 0.0, 1.0)


## 落点周围最近对手与安全间距的比值，范围 0..1。
func _point_clearance_ratio(world: WorldView, point: Vector2) -> float:
	var nearest := INF
	for other in world.units:
		if other.team == team:
			continue
		nearest = minf(nearest, other.position.distance_to(point))
	if nearest == INF:
		return 1.0
	return clampf(nearest / maxf(kick_lane_clearance, 0.001), 0.0, 1.0)


func _distance_point_to_segment(point: Vector2, from: Vector2, to: Vector2) -> float:
	var segment := to - from
	var length_sq := segment.length_squared()
	if length_sq <= 0.000001:
		return point.distance_to(from)
	var t := clampf((point - from).dot(segment) / length_sq, 0.0, 1.0)
	return point.distance_to(from + segment * t)


func _attack_goal_position(world: WorldView) -> Vector2:
	return world.right_goal_position if team == Team.OWN else world.left_goal_position


func _own_goal_position(world: WorldView) -> Vector2:
	return world.left_goal_position if team == Team.OWN else world.right_goal_position


## 踢球决策的调试文字：射门 / 传球 / 解围 / 推进。
func _kick_state_label(kind: int, world: WorldView) -> String:
	match kind:
		KickKind.SHOT:
			return "射门"
		KickKind.PASS:
			return "传球"
		KickKind.BREAKTHROUGH:
			return "强突"
		_:
			if role == Role.GOALKEEPER or world.ball_position.x * _attack_sign() < 0.0:
				return "解围"
			return "推进"


## 按确定性摆动给踢球方向叠加敌方难度误差与触球质量误差；两者都为 0 时原样返回。
func _apply_aim_error(world: WorldView, direction: Vector2, quality: float) -> Vector2:
	var contact_error := contact_quality_error_radians * (1.0 - clampf(quality, 0.0, 1.0))
	if aim_error_radians <= 0.0 and contact_error <= 0.0:
		return direction

	var phase := home_position.x * 0.031 + home_position.y * 0.017 + float(team) * 1.3 + float(role) * 0.9
	var enemy_error_angle := sin(world.elapsed_time * AIM_ERROR_FREQUENCY + phase) * aim_error_radians
	var contact_error_angle := sin(world.elapsed_time * CONTACT_ERROR_FREQUENCY + phase * 1.7) * contact_error
	return direction.rotated(enemy_error_angle + contact_error_angle)
