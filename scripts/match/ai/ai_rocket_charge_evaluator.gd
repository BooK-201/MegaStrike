extends AiSkillEvaluator

## 由 AiController 拆出的独立技能决策器；参数、状态与日志仍由控制器统一持有。
## 尝试用火箭冲撞：优先预判并撞向敌方角色；没有可撞到的目标时，才退回朝移动目标接近的位移用法。

## 起手预判的定点迭代次数。
const HIT_AIM_ITERATIONS := 6
## 冲撞中判断剩余路程能否撞到移动目标的定点迭代次数。
const ACTIVE_AIM_ITERATIONS := 4


## 评估本帧是否释放火箭冲撞，并写入技能栏位、方向与调试摘要。
func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	if self_state.rocket_charge_active:
		return
	var skill_name := "火箭冲撞"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无火箭冲撞栏位"
	for slot in range(self_state.skills.size()):
		var charge := self_state.skills[slot] as RocketChargeSkill
		if charge == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_rocket_charge_option(world, self_state, charge)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_use"))
			reason_text = String(option.get("reason_text", "不适合冲锋"))
			continue
		var score: float = option["score"]
		var target_label := String(option.get("target_label", "接近"))
		var report_target := target_label
		var target_name := String(option.get("target_name", ""))
		if not target_name.is_empty():
			report_target = "敌·%s" % target_name
		var purpose := String(option.get("purpose", "撞击"))
		ai._offer_skill(
			slot, option["direction"], skill_name, report_target, purpose, score,
			"火箭冲撞·%s(%.2f)" % [purpose, score])
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 火箭冲撞同时带近战与位移词条，冲撞中的持续判断由 update_active 负责。
func has_melee_skill(_self_state: WorldView.UnitSnapshot) -> bool:
	return false


## 选择本次火箭冲撞的用法：先找能撞到人的方向；一个都撞不到时再判断是否值得用来接近移动目标。
func _choose_rocket_charge_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, charge: RocketChargeSkill
) -> Dictionary:
	var hit_option := _choose_rocket_charge_hit_option(world, self_state, charge)
	if hit_option.has("direction"):
		return hit_option
	var reposition_option := _choose_rocket_charge_reposition_option(world, self_state, charge)
	if reposition_option.has("direction"):
		return reposition_option
	if hit_option.has("reason_code"):
		return hit_option
	return reposition_option


## 预判目标在“前摇 + 加速 + 全速接近”后的位置，寻找撞人矩形能覆盖移动目标的方向。
## 判定几何与实际撞人矩形一致：宽度为体型半径乘倍率，长度为宽度两倍，只计全速阶段。
func _choose_rocket_charge_hit_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, charge: RocketChargeSkill
) -> Dictionary:
	var speed := maxf(charge.charge_speed, 0.0)
	var full_duration := maxf(charge.charge_duration, 0.0)
	var full_distance := speed * full_duration
	if speed <= 0.0 or full_distance <= 0.0:
		return {"reason_code": "no_range", "reason_text": "火箭冲撞没有有效范围"}
	var windup := maxf(charge.windup_time, 0.0)
	var acceleration_time := maxf(charge.acceleration_time, 0.0)
	var acceleration_distance := 0.5 * speed * acceleration_time
	var capture_scale := maxf(charge.capture_area_scale, 0.01)
	var half_width := maxf(self_state.body_radius, 0.0) * capture_scale
	var capture_length := half_width * 2.0
	var velocity_scale := clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var best := {}
	var best_score := -INF
	var reason_code := "no_enemy_target"
	var reason_text := "没有可冲撞的敌方目标"

	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit:
			continue
		if other.invulnerable:
			reason_code = "target_invulnerable"
			reason_text = "目标处于跳跃空中"
			continue
		var start_offset := other.position - self_state.position
		if start_offset.length_squared() <= 0.000001:
			continue
		var target_radius := maxf(other.body_radius, 0.0)
		var target_velocity: Vector2 = other.velocity * velocity_scale
		var direction := start_offset.normalized()
		var contact_travel := 0.0
		var target_at_contact := other.position

		for _iteration in range(HIT_AIM_ITERATIONS):
			var contact_time := windup + acceleration_time + contact_travel / speed
			target_at_contact = other.position + target_velocity * contact_time
			var aim_offset := target_at_contact - self_state.position
			if aim_offset.length_squared() <= 0.000001:
				break
			direction = aim_offset.normalized()
			var projected_capture_start := self_state.position + direction * acceleration_distance
			var projected_forward := (target_at_contact - projected_capture_start).dot(direction)
			contact_travel = clampf(
				projected_forward - target_radius - capture_length, 0.0, full_distance)

		var total_time := windup + acceleration_time + contact_travel / speed
		target_at_contact = other.position + target_velocity * total_time
		var final_aim := target_at_contact - self_state.position
		if final_aim.length_squared() <= 0.000001:
			continue
		direction = final_aim.normalized()
		var capture_start := self_state.position + direction * acceleration_distance
		var offset := target_at_contact - capture_start
		var forward := offset.dot(direction)
		var lateral := absf(offset.dot(direction.orthogonal()))
		if forward + target_radius < -0.001:
			continue
		if forward - target_radius > full_distance + capture_length + 0.001:
			continue
		if lateral - target_radius > half_width + 0.001:
			continue
		var capture_path_end := capture_start + direction * contact_travel
		if world.terrain != null and not world.terrain.has_walkable_line(self_state.position, capture_path_end):
			reason_code = "blocked"
			reason_text = "冲锋路线被地形挡住"
			continue

		var advantage := ai._evaluate_enemy_skill_advantage(
			world, other, charge.get_damage(self_state.unit), true, ai.heavy_punch_ball_range)
		var score := float(advantage["value"])
		score += 0.25 * (1.0 - clampf(contact_travel / maxf(full_distance, 0.001), 0.0, 1.0))
		if score <= best_score:
			continue
		best = {
			"direction": direction,
			"score": score,
			"target_label": "撞敌",
			"purpose": String(advantage["purpose"]),
			"target_name": other.unit.display_name if other.unit != null else "",
		}
		best_score = score

	if best.is_empty():
		return {"reason_code": reason_code, "reason_text": reason_text}
	return best


## 没有可撞到的敌人时保留旧的接近用法：目标在可冲锋距离内、直线可通、明显拉近且不背向进攻方向。
func _choose_rocket_charge_reposition_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, charge: RocketChargeSkill
) -> Dictionary:
	var max_distance := maxf(charge.get_charge_distance(), 0.0)
	var target := ai.target_position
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
	if direction.x * ai._attack_sign() < -0.25:
		return {"reason_code": "wrong_way", "reason_text": "方向背向进攻"}
	if world.terrain != null and not world.terrain.has_walkable_line(self_state.position, target):
		return {"reason_code": "blocked", "reason_text": "冲锋路线被地形挡住"}
	var travel := minf(max_distance, distance)
	var stop_position := self_state.position + direction * travel
	var gain := distance - stop_position.distance_to(target)
	if gain < 24.0:
		return {"reason_code": "low_gain", "reason_text": "冲锋收益不足"}
	var advantage := ai._evaluate_positional_advantage(world, self_state, target, gain)
	return {
		"direction": direction,
		"score": float(advantage["value"]),
		"target_label": "接近",
		"purpose": String(advantage["purpose"]),
	}


## 火箭冲撞中的 AI：能撞到人时保持冲撞；否则接近球、越过球所在横向通道或球已进入攻击范围时停止。
## 返回 true 表示本次冲撞要优先撞人，本帧不再评估其他技能。
func update_active(world: WorldView, self_state: WorldView.UnitSnapshot) -> bool:
	ai.target_position = world.ball_position
	if not self_state.rocket_charging:
		ai.debug_state = "冲锋减速"
		return false
	if _can_rocket_charge_hit_enemy(world, self_state):
		ai.debug_state = "火箭冲撞·锁定撞人"
		ai._report_skill_decision(
			world, "火箭冲撞", false, "", 0.0, 0.0, "target_priority", "可以撞到人，继续冲撞")
		return true
	ai.debug_state = "火箭冲撞"

	var should_stop := _should_stop_rocket_charge(world, self_state)
	ai.intent.stop_charge = should_stop
	if should_stop:
		ai.debug_skill_action = "火箭冲撞·主动停止"
		ai._report_skill_decision(world, "火箭冲撞", true, "停止", 0.0, 0.0, "", "")
	else:
		ai._report_skill_decision(world, "火箭冲撞", false, "", 0.0, 0.0, "charging", "冲锋中")
	return false


## 本次冲撞是否还能撞到至少一个敌方角色：已顶住目标，或按目标当前速度预判后
## 全速阶段仍可扫到有效目标且路线可通。判定几何与起手瞄准、实际撞人共用。
func _can_rocket_charge_hit_enemy(world: WorldView, self_state: WorldView.UnitSnapshot) -> bool:
	if self_state.rocket_charge_carrying:
		return true
	if not self_state.rocket_charging:
		return false
	var charge_direction := self_state.rocket_charge_direction
	if charge_direction.is_zero_approx():
		return false
	charge_direction = charge_direction.normalized()
	var remaining := maxf(self_state.rocket_charge_capture_distance, 0.0)
	if remaining <= 0.0:
		return false
	var capture_start := self_state.rocket_charge_capture_start
	if (
		world.terrain != null
		and not world.terrain.has_walkable_line(self_state.position, capture_start)
	):
		return false
	var half_width := maxf(self_state.rocket_charge_capture_half_width, 0.0)
	var capture_length := maxf(self_state.rocket_charge_capture_length, 0.0)
	var side := charge_direction.orthogonal()
	var charge := _get_rocket_charge_skill(self_state)
	var capture_speed := maxf(charge.charge_speed, 0.001) if charge != null else 0.001
	var capture_delay := _get_capture_delay(self_state, charge_direction, capture_speed)
	var velocity_scale := clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
			continue
		var target_radius := maxf(other.body_radius, 0.0)
		var target_velocity: Vector2 = other.velocity * velocity_scale
		var travel_time := 0.0
		for _iteration in range(ACTIVE_AIM_ITERATIONS):
			var predicted := other.position + target_velocity * (capture_delay + travel_time)
			var predicted_forward := (predicted - capture_start).dot(charge_direction)
			travel_time = clampf(
				predicted_forward - target_radius - capture_length, 0.0, remaining) / capture_speed
		var predicted_target := other.position + target_velocity * (capture_delay + travel_time)
		var offset := predicted_target - capture_start
		var forward := offset.dot(charge_direction)
		var lateral := offset.dot(side)
		if forward + target_radius < -0.001 or forward - target_radius > remaining + capture_length + 0.001:
			continue
		if absf(lateral) - target_radius > half_width + 0.001:
			continue
		if world.terrain != null:
			var probe_distance := clampf(forward, 0.0, remaining)
			if not world.terrain.has_walkable_line(
				capture_start, capture_start + charge_direction * probe_distance):
				continue
		return true
	return false


## 全速撞人阶段开始前仍要等待的时间：由预计加速距离与当前速度按线性加速反推。
func _get_capture_delay(
	self_state: WorldView.UnitSnapshot, direction: Vector2, capture_speed: float
) -> float:
	var ramp_distance := maxf(
		(self_state.rocket_charge_capture_start - self_state.position).dot(direction), 0.0)
	if ramp_distance <= 0.0001:
		return 0.0
	var current_speed := clampf(self_state.velocity.dot(direction), 0.0, capture_speed)
	var speed_sum := current_speed + capture_speed
	if speed_sum <= 0.001:
		return 0.0
	return 2.0 * ramp_distance / speed_sum


## 找到当前单位装备的火箭冲撞技能定义，读取冲锋速度用于预判。
func _get_rocket_charge_skill(self_state: WorldView.UnitSnapshot) -> RocketChargeSkill:
	for skill in self_state.skills:
		if skill is RocketChargeSkill:
			return skill as RocketChargeSkill
	return null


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
