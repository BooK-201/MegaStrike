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


func bind(controller) -> void:
	_ai_ref = weakref(controller)


func reset() -> void:
	_contact_elapsed = 0.0

## 攻击范围内有球时先等待合适击球时机，再按本帧触球质量选择方向与力量并击打。
## allowed 为 false 表示本帧让给更合适的主追球者：球在范围内也不出脚并清空等待计时。
func strike_if_possible(
	world: WorldView, self_state: WorldView.UnitSnapshot, delta: float, allowed: bool = true
) -> void:
	if not self_state.ball_in_range:
		_contact_elapsed = 0.0
		return
	if not allowed:
		_contact_elapsed = 0.0
		ai.debug_state = "让球"
		return
	if not self_state.strike_ready:
		ai.debug_state = "冷却"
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
	var target: Vector2 = option["target"]
	var kind: int = option["kind"]
	var aim := target - world.ball_position
	if aim.is_zero_approx():
		return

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
func _choose_kick_option(world: WorldView) -> Dictionary:
	var options: Array[Dictionary] = []
	var ball := world.ball_position

	var space_targets := _keeper_space_targets(world) if ai.role == Role.GOALKEEPER else _space_targets(world)
	for target in space_targets:
		if _can_kick_toward(world, target):
			options.append({"target": target, "kind": KickKind.SPACE})

	if ai.role != Role.GOALKEEPER:
		var attack_goal := ai._attack_goal_position(world)
		if ball.distance_to(attack_goal) <= maxf(ai.shot_range, 0.0) and _can_kick_toward(world, attack_goal):
			options.append({"target": attack_goal, "kind": KickKind.SHOT})

	for other in world.units:
		if other.team == ai.team:
			continue
		# 允许把球踢向能挡住线路的对手，赌对方击球冷却或失误形成强行突破；
		# 这里只按位置与线路风险评分，不读取或推算对手的攻击冷却。
		if (other.position.x - ball.x) * ai._attack_sign() <= 0.0:
			continue
		if _can_kick_toward(world, other.position):
			options.append({"target": other.position, "kind": KickKind.BREAKTHROUGH})

	for other in world.units:
		if other.team != ai.team or other.unit == ai.unit:
			continue
		var pass_target := other.position
		if ball.distance_to(pass_target) <= 1.0 or ball.distance_to(pass_target) > maxf(ai.pass_range, 0.0):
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
	if _aims_at_goal(world, target, ai._own_goal_position(world)):
		return false
	return true


## 候选方向评分：前进收益、远离本方球门、线路与落点周围对手密度，再按踢球类型加分。
func _score_kick_option(world: WorldView, target: Vector2, kind: int) -> float:
	var score := ai._score_ball_route(world, world.ball_position, target)

	match kind:
		KickKind.SHOT:
			var goal_distance := world.ball_position.distance_to(ai._attack_goal_position(world))
			var proximity := 1.0 - clampf(goal_distance / maxf(ai.shot_range, 0.001), 0.0, 1.0)
			score += 1.2 + proximity * maxf(ai.shot_proximity_bonus, 0.0)
		KickKind.PASS:
			# 进攻优先：传出球权不再给基础加分，只有明显向前且更安全的线路才可能压过空当推进。
			score -= 0.15
		KickKind.SPACE:
			score += 0.05
		KickKind.BREAKTHROUGH:
			# 强突仍受线路与落点安全度惩罚，只在没有更好角度时作为有风险的向前选择。
			score += 0.15
	return score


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


## 所有空当目标都不可用时的兜底：优先合法边路目标，再绕球一圈找可通方向。
func _fallback_space_target(world: WorldView) -> Vector2:
	var targets := _keeper_space_targets(world) if ai.role == Role.GOALKEEPER else _space_targets(world)
	for target in targets:
		if _can_kick_toward(world, target):
			return target

	var ball := world.ball_position
	var attack_axis := Vector2(ai._attack_sign(), 0.0)
	var probe_length := world.field_bounds.size.x * 0.5
	var angles: Array[float] = [
		0.0, 0.35, -0.35, 0.7, -0.7, 1.05, -1.05, 1.4, -1.4,
		1.75, -1.75, 2.1, -2.1, PI * 0.5, -PI * 0.5, 2.6, -2.6, PI]
	for angle in angles:
		var target := world.clamp_to_field(ball + attack_axis.rotated(angle) * probe_length, ai.EDGE_MARGIN)
		if target.distance_to(ball) > 1.0 and _can_kick_toward(world, target):
			return target

	if not targets.is_empty():
		return targets[0]
	return ball + attack_axis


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
