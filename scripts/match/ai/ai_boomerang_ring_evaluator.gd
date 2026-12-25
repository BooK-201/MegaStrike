extends AiSkillEvaluator

## 回旋彩圈 AI：寻找球或敌人位于去程/回程共用走廊内的方向；两者在同一线段上来回都会经过。
## 贴墙时去程会立刻折返，因此要求前方有足够的去程空间后才提交候选。

func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "回旋彩圈"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无回旋彩圈栏位"
	for slot in range(self_state.skills.size()):
		var ring := self_state.skills[slot] as BoomerangRingSkill
		if ring == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_ring_option(world, self_state, ring)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "去程与回程走廊上没有目标"))
			continue
		var heading: Vector2 = ai._apply_aim_error(world, option["direction"], 0.85)
		var ball_contact := ai._line_ball_contact(
			world, self_state.position, heading, float(option.get("travel", 0.0)),
			ring.ring_radius, ring.get_ball_kick_speed(self_state.unit), 0.0, 1.0,
			(ActualBallContact.Kind.INCIDENTAL if bool(option.get("enemy_hit", false))
				else ActualBallContact.Kind.PRIMARY),
			bool(option.get("ball_on_line", false)))
		if ball_contact != null:
			# 去回两段的击球目的单独记录，不占用候选的敌人主目的。
			ball_contact.purpose = String(option.get("ball_purpose", ""))
		ai._offer_skill(
			slot, heading, skill_name,
			String(option.get("target_label", "走廊目标")), String(option.get("purpose", "来回干扰")),
			float(option["score"]),
			"回旋彩圈·%s(%.2f)" % [String(option.get("purpose", "来回干扰")), float(option["score"])],
			float(option.get("floor", AiController.SKILL_MIN_ADVANTAGE)),
			false, false, ball_contact)
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


func _choose_ring_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, ring: BoomerangRingSkill
) -> Dictionary:
	var max_distance := maxf(ring.max_distance, 0.0)
	var radius := maxf(ring.ring_radius, 0.0)
	if max_distance <= 0.0 or radius <= 0.0:
		return {"reason_code": "no_range", "reason_text": "回旋彩圈没有有效范围"}
	var best := {}
	var best_value := -INF
	var anchors: Array[Vector2] = [world.ball_position]
	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
			continue
		anchors.append(other.position)
	for anchor in anchors:
		var offset := anchor - self_state.position
		var distance := offset.length()
		if distance <= 1.0:
			continue
		var direction := offset / distance
		var clearance := _clear_distance(world, self_state.position, direction, max_distance)
		# 贴墙时折返极早，技能几乎只打自己脚下；直接放弃这个方向。
		if clearance < maxf(radius * 1.8, max_distance * 0.32):
			continue
		var travel := minf(max_distance, maxf(clearance - radius, 0.0))
		if travel < maxf(radius * 1.2, max_distance * 0.25):
			continue
		var end := self_state.position + direction * travel
		var value := 0.0
		var hit_count := 0
		var purpose := "来回干扰"
		var ball_purpose := ""
		for other in world.units:
			if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
				continue
			if ai._distance_point_to_segment(other.position, self_state.position, end) > radius + other.body_radius:
				continue
			var advantage := ai._evaluate_enemy_skill_advantage(
				world, other, ring.get_damage(self_state.unit), false, ai.heavy_punch_ball_range)
			value += maxf(float(advantage["value"]), 0.25) * (1.0 if hit_count == 0 else 0.7)
			if hit_count == 0:
				purpose = String(advantage["purpose"])
			hit_count += 1
		var enemy_hit := hit_count > 0
		var ball_on_line := ai._distance_point_to_segment(
			world.ball_position, self_state.position, end) <= radius + world.ball_radius
		if ball_on_line:
			# 去程和回程方向相反，两次击球更可能用来搅乱球路；把击球当作附加收益。
			var field_width := maxf(world.field_bounds.size.x, 1.0)
			var progress := clampf(
				(end.x - world.ball_position.x) * ai._attack_sign() / field_width, -1.0, 1.0)
			value += 0.55 + progress * 0.25
			ball_purpose = "球路干扰" if progress >= 0.0 else "回收球权"
			if hit_count == 0:
				purpose = ball_purpose
			hit_count += 1
		# 目标在去程与回程都会再被命中一次，两段总收益高于单次轻攻击，但风险也高，统一折扣。
		var score := value * 0.82
		if hit_count <= 0 or score < AiController.SKILL_MIN_ADVANTAGE or score <= best_value:
			continue
		best = {
			"direction": direction,
			"score": score,
			"purpose": purpose,
			"target_label": "去回走廊",
			"floor": AiController.SKILL_MIN_ADVANTAGE,
			"travel": travel,
			"enemy_hit": enemy_hit,
			"ball_on_line": ball_on_line,
			"ball_purpose": ball_purpose,
		}
		best_value = score
	if best.is_empty():
		return {"reason_code": "low_value", "reason_text": "去程回程走廊收益不足"}
	return best


## 沿 direction 的球路可通行距离；地形、屏障与球门阻挡时二分查找首个阻挡距离。
func _clear_distance(world: WorldView, origin: Vector2, direction: Vector2, max_distance: float) -> float:
	if max_distance <= 0.0:
		return 0.0
	if world.has_ball_line(origin, origin + direction * max_distance):
		return max_distance
	var low := 0.0
	var high := max_distance
	for _iteration in range(12):
		var mid := (low + high) * 0.5
		if world.has_ball_line(origin, origin + direction * mid):
			low = mid
		else:
			high = mid
	return low
