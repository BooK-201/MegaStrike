class_name AiKickPolicy
extends RefCounted

## AI 的普通击球策略：等待触球时机、按局面选择踢球方向与力量。
## 只写入控制器的普通击球意图与观测文本；不决定职责走位，也不释放技能。

enum KickKind { SHOT, PASS, SPACE, BREAKTHROUGH }
enum Role { GOALKEEPER, FORWARD }

var _ai_ref: WeakRef
var ai: AiController:
	get:
		return _ai_ref.get_ref() if _ai_ref != null else null

var _contact_elapsed := 0.0
## 本帧所选普通击打路线方案的收益；供统一择优读取，执行仍使用同一份意图。
var _last_payoff := 0.0


func bind(controller) -> void:
	_ai_ref = weakref(controller)


## 返回本帧普通击打方案的实际路线收益；没有合法方案时为 0。
func get_strike_payoff() -> float:
	return _last_payoff


func reset() -> void:
	_contact_elapsed = 0.0
	_last_payoff = 0.0

## 攻击范围内有球时先等待合适击球时机，再按本帧触球质量选择方向与力量并击打。
## allowed 为 false 表示本帧让给更合适的主追球者：球在范围内也不出脚并清空等待计时。
func strike_if_possible(
	world: WorldView, self_state: WorldView.UnitSnapshot, delta: float, allowed: bool = true
) -> void:
	_last_payoff = 0.0
	if not self_state.ball_in_range:
		_contact_elapsed = 0.0
		return
	if not allowed:
		_contact_elapsed = 0.0
		ai.debug_state = "让球"
		return
	# 与 Unit.try_strike 的执行条件一致：冷却结束且未被击打类行动锁禁止（跳跃空中不锁）。
	if not self_state.can_strike_normal:
		ai.debug_state = "冷却" if not self_state.strike_ready else "锁定"
		return

	_contact_elapsed += maxf(delta, 0.0)
	if _contact_elapsed < maxf(ai.contact_min_time, 0.0):
		ai.debug_state = "等球"
		return

	var quality := _contact_quality(world, self_state)
	if _contact_elapsed < maxf(ai.contact_max_time, ai.contact_min_time):
		var radius := maxf(self_state.attack_radius, 0.001)
		var in_core := self_state.position.distance_to(world.ball_position) <= radius * clampf(ai.contact_core_ratio, 0.0, 1.0)
		var stable_ready := world.ball_path_stability >= clampf(ai.contact_stability_threshold, 0.0, 1.0)
		var moving_away := (world.ball_position - self_state.position).dot(world.ball_velocity) > 0.0
		if not moving_away and not (in_core and stable_ready):
			ai.debug_state = "等击球点"
			return

	var option := _choose_kick_option(world)
	if option.is_empty():
		ai.debug_state = "无合法方向"
		return
	var target: Vector2 = option["target"]
	if not _can_kick_toward(world, target):
		# 出脚前重新校验：没有合法方向时绝不产生普通击打意图。
		ai.debug_state = "方向失效"
		return
	var kind: int = option["kind"]
	var aim := target - world.ball_position
	if aim.is_zero_approx():
		return

	_last_payoff = float(option.get("payoff", 0.0))
	ai.intent.strike = true
	ai.intent.strike_direction = ai._apply_aim_error(world, aim.normalized(), quality)
	ai.intent.power_scale = lerpf(clampf(ai.contact_quality_power_min, 0.0, 1.0), 1.0, quality)
	ai.debug_state = "%s(质量%d%%)" % [_kick_state_label(kind, world), roundi(quality * 100.0)]


## 触球质量 0..1：球路稳定度、球速与球在攻击范围中的位置共同决定。
## 只描述本次出脚的执行质量，不读取或推算对手的攻击冷却。
func _contact_quality(world: WorldView, self_state: WorldView.UnitSnapshot) -> float:
	var speed := world.ball_velocity.length()
	var speed_factor := 1.0 - 0.5 * clampf(speed / maxf(ai.ball_speed_reference, 0.001), 0.0, 1.0)
	var stability := clampf(world.ball_path_stability, 0.0, 1.0)
	var radius := maxf(self_state.attack_radius, 0.001)
	var centrality := 1.0 - clampf(self_state.position.distance_to(world.ball_position) / radius, 0.0, 1.0)
	var position_factor := 0.5 + 0.5 * centrality
	return clampf(stability * speed_factor * position_factor, 0.0, 1.0)


## 生成候选踢球目标并评分：射门、传球、边路空当与强突；守门员不选择射门候选。
## 每个候选都先通过方向合法性检查，选择结果带上实际路线收益 payoff，供统一择优使用。
func _choose_kick_option(world: WorldView) -> Dictionary:
	var options: Array[Dictionary] = []
	var ball := world.ball_position

	var space_targets := _keeper_space_targets(world) if ai.role == Role.GOALKEEPER else _space_targets(world)
	for target in space_targets:
		if _can_kick_toward(world, target):
			options.append({"target": target, "kind": KickKind.SPACE})

	if ai.role != Role.GOALKEEPER:
		# 射门不再只瞄球门中心：加入近柱/远柱采样，由评分按门将触球时机择优。
		var attack_goal := ai._attack_goal_position(world)
		var post_offset := world.goal_half_height * 0.55
		var shots: Array[Vector2] = [
			attack_goal,
			attack_goal + Vector2(0.0, post_offset),
			attack_goal + Vector2(0.0, -post_offset),
		]
		if ball.distance_to(attack_goal) <= maxf(ai.shot_range, 0.0):
			for target in shots:
				if _can_kick_toward(world, target):
					options.append({"target": target, "kind": KickKind.SHOT})

	for other in world.units:
		if other.team == ai.team:
			continue
		# 强突按“球到达对手触球区时对手是否已恢复普通击打”计入风险；
		# 对手冷却中、眩晕或行动锁期间是真实突破窗口。
		if (other.position.x - ball.x) * ai._attack_sign() <= 0.0:
			continue
		if _can_kick_toward(world, other.position):
			options.append({"target": other.position, "kind": KickKind.BREAKTHROUGH, "enemy": other})

	for other in world.units:
		if other.team != ai.team or other.unit == ai.unit:
			continue
		# 传球落点按球到达时间给出有限提前量，不再机械瞄准接球人的当前位置。
		var pass_target := _pass_lead_target(world, other)
		if ball.distance_to(pass_target) <= 1.0 or ball.distance_to(pass_target) > maxf(ai.pass_range, 0.0):
			continue
		if _can_kick_toward(world, pass_target):
			options.append({"target": pass_target, "kind": KickKind.PASS, "receiver": other})

	if options.is_empty():
		# 没有通过合法性校验的方向：不生成普通击打意图，交由等待或技能选择处理。
		return {}

	var best: Dictionary = options[0]
	var best_score := -INF
	for option in options:
		var score := _score_kick_option(world, option)
		# 由同一评分换算出的实际路线收益；基准 1.0 对应旧固定基线，保留相近量级。
		option["payoff"] = clampf(1.0 + score, 0.25, 2.2)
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
	if _aims_at_goal(world, target, ai._own_goal_position(world)):
		return false
	return true


## 候选方向评分：前进收益、远离本方球门、线路与落点周围对手密度，再按踢球类型加分。
func _score_kick_option(world: WorldView, option: Dictionary) -> float:
	var target: Vector2 = option["target"]
	var kind: int = option["kind"]
	var score := ai._score_ball_route(world, world.ball_position, target)

	match kind:
		KickKind.SHOT:
			var goal_distance := world.ball_position.distance_to(ai._attack_goal_position(world))
			var proximity := 1.0 - clampf(goal_distance / maxf(ai.shot_range, 0.001), 0.0, 1.0)
			score += 1.2 + proximity * maxf(ai.shot_proximity_bonus, 0.0)
			score += _shot_openness(world, target)
		KickKind.PASS:
			# 进攻优先：传出球权不再给基础加分，只有明显向前、接球人可处理且更安全的线路才可能压过空当推进。
			score -= 0.15
			var receiver: WorldView.UnitSnapshot = option.get("receiver")
			score += _pass_receiver_adjustment(world, receiver, target)
		KickKind.SPACE:
			score += 0.05
		KickKind.BREAKTHROUGH:
			# 强突仍受线路与落点安全度惩罚；对手是否已恢复普通击打决定风险高低。
			var enemy: WorldView.UnitSnapshot = option.get("enemy")
			score += 0.15 + _breakthrough_risk(world, enemy)
	score += _personality_kick_bias(world, kind)
	return score


## 踢球路线的性格偏好：只改变合法路线之间的倾向，不改方向合法性、射程或触球判定。
func _personality_kick_bias(world: WorldView, kind: int) -> float:
	var show := ai.get_personality_unit("showmanship")
	var aggr := ai.get_personality_unit("aggression")
	var team := ai.get_personality_unit("teamwork")
	var calm := ai.get_personality_unit("composure")
	var init := ai.get_personality_unit("initiative")
	match kind:
		KickKind.SHOT:
			return show * 0.55 + aggr * 0.25
		KickKind.PASS:
			return team * 0.45 + calm * 0.15 - show * 0.15
		KickKind.SPACE:
			if ai.role == Role.GOALKEEPER or world.ball_position.x * ai._attack_sign() < 0.0:
				return team * 0.45 + calm * 0.25 - show * 0.20
			return init * 0.35 + team * 0.20 + calm * 0.15
		KickKind.BREAKTHROUGH:
			return aggr * 0.55 + show * 0.15 + init * 0.15
	return 0.0


## 边路空当目标：前后两档、上下两侧；供没有合适传球时推进或解围。
func _space_targets(world: WorldView) -> Array[Vector2]:
	var field := world.field_bounds
	var center := field.position + field.size * 0.5
	var half_width := field.size.x * 0.5
	var half_height := field.size.y * 0.5
	var attack_sign := ai._attack_sign()
	var side_offset := half_height * 0.65
	var targets: Array[Vector2] = []
	var x_fractions: Array[float] = [0.4, 0.8]
	for x_fraction in x_fractions:
		var x := center.x + attack_sign * half_width * x_fraction
		targets.append(world.clamp_to_field(Vector2(x, center.y - side_offset), ai.EDGE_MARGIN))
		targets.append(world.clamp_to_field(Vector2(x, center.y + side_offset), ai.EDGE_MARGIN))
	return targets


## 门将出球空当：上下侧向、向前斜向、深斜向与回撤斜向四个纵深，优先安全线路。
func _keeper_space_targets(world: WorldView) -> Array[Vector2]:
	var field := world.field_bounds
	var center := field.position + field.size * 0.5
	var half_width := field.size.x * 0.5
	var half_height := field.size.y * 0.5
	var attack_sign := ai._attack_sign()
	var side_offset := half_height * 0.65
	var targets: Array[Vector2] = []
	var x_values: Array[float] = [
		world.ball_position.x,
		world.ball_position.x + attack_sign * half_width * 0.25,
		world.ball_position.x + attack_sign * half_width * 0.45,
		world.ball_position.x - attack_sign * half_width * 0.15,
	]
	for x in x_values:
		targets.append(world.clamp_to_field(Vector2(x, center.y - side_offset), ai.EDGE_MARGIN))
		targets.append(world.clamp_to_field(Vector2(x, center.y + side_offset), ai.EDGE_MARGIN))
	return targets


## 传球提前量：按球到达接球人当前距离所需时间，给出有限提前量（速度 × 时间 × 0.6）。
## 这是有意的近似：只按当前速度直线外推，不做队友路径规划，仍保留后续瞄准误差。
func _pass_lead_target(world: WorldView, receiver: WorldView.UnitSnapshot) -> Vector2:
	var travel := _pass_travel_time(world, receiver.position)
	var lead := receiver.velocity * travel * 0.6
	return world.clamp_to_field(receiver.position + lead, ai.EDGE_MARGIN)


## 球以当前速度（不低于参考速度一半）到达目标所需的近似时间。
func _pass_travel_time(world: WorldView, target: Vector2) -> float:
	var ball_speed := maxf(world.ball_velocity.length(), maxf(ai.ball_speed_reference * 0.5, 1.0))
	return world.ball_position.distance_to(target) / maxf(ball_speed, 0.001)


## 传球接球人的可处理性：眩晕/行动锁不能立即接球，冷却未结束需要等待；再与最近对手到落点的触球时间比较。
func _pass_receiver_adjustment(
	world: WorldView, receiver: WorldView.UnitSnapshot, target: Vector2
) -> float:
	if receiver == null:
		return -0.3
	var travel := _pass_travel_time(world, target)
	var adjustment := 0.0
	if receiver.stunned or receiver.strike_locked or receiver.action_locked:
		adjustment -= 0.35
	elif receiver.strike_cooldown_left > travel:
		adjustment -= 0.18
	var nearest_threat := INF
	for other in world.units:
		if other.team == ai.team:
			continue
		if other.stunned or other.strike_locked:
			continue
		var threat := maxf(
			other.strike_cooldown_left,
			other.position.distance_to(target) / maxf(other.move_speed, 0.001))
		nearest_threat = minf(nearest_threat, threat)
	if nearest_threat <= travel + 0.1:
		adjustment -= 0.25
	return adjustment


## 强突风险：球到达对手触球区时，对手若已恢复普通击打则风险显著提高；
## 冷却中、眩晕或行动锁期间是真实突破窗口。只读快照，不改动实际击打规则。
func _breakthrough_risk(world: WorldView, enemy: WorldView.UnitSnapshot) -> float:
	if enemy == null:
		return 0.0
	if enemy.stunned or enemy.strike_locked:
		return 0.25
	var arrival := _pass_travel_time(world, enemy.position)
	var ready_left := maxf(enemy.strike_cooldown_left, 0.0)
	if ready_left <= arrival:
		return -0.45
	# 冷却只差一点：仍给部分风险折扣，避免把“马上能出脚”当成安全窗口。
	return 0.25 * clampf(1.0 - (ready_left - arrival) / 0.7, 0.2, 1.0)


## 射门覆盖判断：门将到落点的时间不慢于球速到达时视为被覆盖；线路畅通的前方第二落点略增补射价值。
func _shot_openness(world: WorldView, target: Vector2) -> float:
	var keeper := _enemy_goalkeeper(world)
	if keeper == null:
		return 0.1
	var travel := world.ball_position.distance_to(target) / maxf(world.ball_velocity.length(), 1.0)
	var keeper_travel := keeper.position.distance_to(target) / maxf(keeper.move_speed, 0.001)
	var value := 0.15
	if keeper_travel <= travel + 0.1:
		value = -0.35
	var rebound := world.clamp_to_field(
		target + Vector2(ai._attack_sign(), 0.0) * minf(world.field_bounds.size.x * 0.2, 120.0),
		ai.EDGE_MARGIN)
	if world.has_ball_line(target, rebound):
		value += 0.08
	return value


## 敌方门将快照；不存在时返回 null。
func _enemy_goalkeeper(world: WorldView) -> WorldView.UnitSnapshot:
	for unit_state in world.units:
		if unit_state.team != ai.team and unit_state.role == Role.GOALKEEPER:
			return unit_state
	return null


## 判断从球出发、朝目标延伸的射线是否会穿过指定球门开口。
func _aims_at_goal(world: WorldView, target: Vector2, goal_position: Vector2) -> bool:
	return ai._direction_aims_at_goal(
		world.ball_position, target - world.ball_position, goal_position, world.goal_half_height
	)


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
			if ai.role == Role.GOALKEEPER or world.ball_position.x * ai._attack_sign() < 0.0:
				return "解围"
			return "推进"
