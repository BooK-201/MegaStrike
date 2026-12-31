extends AiSkillEvaluator

## 吞噬（D-255，位移/近战/增益）的 AI 评估：在冲刺距离内比较“吞球后按史莱姆方案吐出”的球路收益
## 与“吞下较小敌人 / 轻攻击较大敌人”的对敌收益，取加权后最高且过线的一项。
## 不枚举方向，候选来自球与当前敌方角色各一次扫描；复杂度随双方人数线性增长。

const SKILL_NAME := "吞噬"
## 吞下敌人时额外计入的控制收益（使敌人无法行动并暂时移除）；自身已损失生命越多扣减越多。
const SWALLOW_CONTROL_VALUE := 0.5
const SWALLOW_HEALTH_PENALTY := 0.5
## 接触判定的保守容差，单位：像素。
const REACH_PADDING := 2.0


func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无吞噬栏位"
	for slot in range(self_state.skills.size()):
		var skill := self_state.skills[slot] as DevourSkill
		if skill == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		if self_state.devour_busy:
			reason_code = "busy"
			reason_text = "正在吞噬"
			continue
		var option := _choose_option(world, self_state, skill)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "没有可吞噬的目标"))
			continue
		var direction: Vector2 = option["direction"]
		var value := float(option["score"])
		var purpose := String(option["purpose"])
		var target_label := String(option.get("target_label", "目标"))
		var contributions: Array = option.get("contributions", [])
		ai._offer_skill(
			slot, direction, SKILL_NAME, target_label, purpose, value,
			"吞噬·%s·%s(%.2f)" % [purpose, target_label, value],
			AiController.SKILL_MIN_ADVANTAGE, false, false, null, contributions)
		return
	if not has_slot:
		ai._clear_skill_decision(SKILL_NAME)
		return
	ai._report_skill_decision(world, SKILL_NAME, false, "", 0.0, 0.0, reason_code, reason_text)


## 比较球与敌方角色候选；返回空字典之外的选项时包含 direction / score / purpose。
func _choose_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, skill: DevourSkill
) -> Dictionary:
	var dash_distance := maxf(skill.dash_speed, 0.0) * maxf(skill.dash_duration, 0.0)
	if dash_distance <= 0.0:
		return {"reason_code": "no_range", "reason_text": "冲刺距离为零"}
	var best := {}
	var best_weighted := -INF
	var saw_target := false

	if not world.ball_attack_protected:
		var ball_offset := world.ball_position - self_state.position
		var ball_distance := ball_offset.length()
		if ball_distance > 0.001:
			var contact_radius := self_state.body_radius + world.ball_radius
			if ball_distance - contact_radius <= dash_distance + REACH_PADDING:
				saw_target = true
				var ball_direction := ball_offset / ball_distance
				var travel := clampf(maxf(ball_distance - contact_radius, 0.0) + 1.0, 0.0, dash_distance)
				if _dash_line_clear(world, self_state.position, self_state.position + ball_direction * travel):
					var attack_goal := (
						world.right_goal_position if ai.team == AiController.Team.OWN
						else world.left_goal_position)
					var aim := attack_goal - world.ball_position
					if aim.is_zero_approx():
						aim = Vector2(ai._attack_sign(), 0.0)
					var route := ai._evaluate_ball_skill_route(
						world, world.ball_position, aim.normalized())
					var route_purpose := String(route["purpose"])
					var route_value := float(route["value"])
					if not route_purpose.is_empty() and route_value > 0.0:
						var route_contributions: Array = [{
							"purpose": route_purpose, "value": route_value}]
						var route_weighted := ai.get_personality_weighted_value(
							route_purpose, SKILL_NAME, route_value, route_contributions)
						if route_weighted > best_weighted:
							best_weighted = route_weighted
							best = {
								"direction": ball_direction,
								"score": route_value,
								"purpose": route_purpose,
								"target_label": "球",
								"contributions": route_contributions,
							}

	var light_damage := maxf(skill.get_damage(self_state.unit), 0.0)
	var health_ratio := clampf(self_state.health / maxf(self_state.max_health, 1.0), 0.0, 1.0)
	var ball_focus_range := maxf(self_state.body_radius * 4.0, 64.0)
	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
			continue
		var offset := other.position - self_state.position
		var distance := offset.length()
		if distance <= 0.001:
			continue
		var contact_radius := self_state.body_radius + other.body_radius
		if distance - contact_radius > dash_distance + REACH_PADDING:
			continue
		saw_target = true
		var direction := offset / distance
		var travel := clampf(maxf(distance - contact_radius, 0.0) + 1.0, 0.0, dash_distance)
		if not _dash_line_clear(world, self_state.position, self_state.position + direction * travel):
			continue
		var can_swallow := other.body_radius <= self_state.body_radius + 0.001
		var advantage := ai._evaluate_enemy_skill_advantage(
			world, other, 0.0 if can_swallow else light_damage, can_swallow, ball_focus_range)
		var purpose := String(advantage["purpose"])
		var value := float(advantage["value"])
		if can_swallow:
			value += SWALLOW_CONTROL_VALUE - SWALLOW_HEALTH_PENALTY * (1.0 - health_ratio)
		if value < AiController.SKILL_MIN_ADVANTAGE:
			continue
		var weighted := ai.get_personality_weighted_value(purpose, SKILL_NAME, value, [])
		if weighted <= best_weighted:
			continue
		best_weighted = weighted
		best = {
			"direction": direction,
			"score": value,
			"purpose": purpose,
			"target_label": "吞下敌人" if can_swallow else "轻攻击敌人",
			"contributions": [],
		}

	if best.is_empty():
		if saw_target:
			return {"reason_code": "low_value", "reason_text": "吞噬收益不足"}
		return {"reason_code": "no_target", "reason_text": "冲刺范围内没有球或敌人"}
	return best


## 冲刺路线在接触点前是否未被地形与屏障阻挡。
func _dash_line_clear(world: WorldView, from_position: Vector2, to_position: Vector2) -> bool:
	if from_position.distance_squared_to(to_position) <= 0.000001:
		return true
	if world.terrain == null:
		return true
	return world.has_ball_line(from_position, to_position)


func has_skill(self_state: WorldView.UnitSnapshot) -> bool:
	for skill in self_state.skills:
		if skill is DevourSkill:
			return true
	return false
