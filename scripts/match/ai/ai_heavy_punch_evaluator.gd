extends AiSkillEvaluator

## 重拳的 AI 评估：预判出手时能打中的敌人，按伤害、打失衡、争球干扰与球门威胁评收益。
## 目标是否贴着球只影响“争球”收益，不再是把敌人纳入评估的硬条件。
func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "重拳"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无重拳栏位"
	for slot in range(self_state.skills.size()):
		var punch := self_state.skills[slot] as HeavyPunchSkill
		if punch == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_heavy_punch_target(world, self_state, punch)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "重拳范围内没有可攻击的敌人"))
			continue
		var value := float(option["score"])
		var purpose := String(option.get("purpose", "打血量"))
		var target_name := String(option.get("target_name", ""))
		var target_label := "敌" if target_name.is_empty() else "敌·%s" % target_name
		var action_text := "重拳·%s(%.2f)" % [purpose, value]
		ai._offer_skill(
			slot, ai._apply_aim_error(world, option["direction"], 1.0), skill_name,
			target_label, purpose, value, action_text)
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 重拳带近战词条，冲撞期间仍可评估并正常释放。
func has_melee_skill(self_state: WorldView.UnitSnapshot) -> bool:
	for skill in self_state.skills:
		if skill is HeavyPunchSkill:
			return true
	return false


## 在敌方单位中选择按前摇预判位置落在重拳矩形内、收益最高的目标。
func _choose_heavy_punch_target(
	world: WorldView, self_state: WorldView.UnitSnapshot, punch: HeavyPunchSkill
) -> Dictionary:
	var lead := maxf(punch.windup_time, 0.0) * clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var best := {}
	var best_value := -INF
	var reason_code := "no_target"
	var reason_text := "重拳范围内没有可攻击的敌人"
	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit:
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
		var advantage := ai._evaluate_enemy_skill_advantage(
			world, other, punch.damage, true, ai.heavy_punch_ball_range)
		var value := float(advantage["value"])
		if value <= best_value:
			continue
		best = {
			"direction": direction,
			"score": value,
			"purpose": String(advantage["purpose"]),
			"target_name": other.unit.display_name if other.unit != null else "",
		}
		best_value = value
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
