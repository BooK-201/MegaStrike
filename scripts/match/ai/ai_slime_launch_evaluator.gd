extends AiSkillEvaluator

## 史莱姆弹射 AI 提交两种候选：
## 1) 重攻击投射物：沿用通用弹道评估，比较重攻击击球与攻击敌方目标的期望收益；
## 2) 布置召唤物：瞄准球，预测投射物的碰撞点或未命中时的最大射程末端，判断该处生成的召唤物能否立即踢到球。
## 同一技能栏位的候选都交给 AiController 统一按目的、收益、性格与温度择优。

func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "史莱姆弹射"
	var has_slot := false
	var offered := false
	var reason_code := "no_slot"
	var reason_text := "无史莱姆弹射栏位"
	for slot in range(self_state.skills.size()):
		var launch := self_state.skills[slot] as SlimeLaunchSkill
		if launch == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue

		# 射弹部分的重攻击：球被直接命中时按击球收益评估，敌方目标按伤害/击退/球门威胁评估。
		var heavy := ai._choose_projectile_target(
			world, self_state, launch.projectile_speed, launch.max_distance,
			maxf(launch.projectile_radius, 1.0), launch.get_damage(self_state.unit),
			ai.missile_enemy_ball_range, launch.cooldown, 0.0, 1,
			"史莱姆弹射|%d" % slot, launch.get_ball_kick_speed(self_state.unit))
		if heavy.has("direction"):
			offered = true
			var heavy_value := float(heavy["score"])
			var heavy_purpose := String(heavy["purpose"])
			var heavy_target := String(heavy["target_label"])
			ai._offer_skill(
				slot, heavy["direction"], skill_name, heavy_target, heavy_purpose, heavy_value,
				"%s·%s·%s(%.2f·命中%d%%)" % [
					skill_name, heavy_purpose, heavy_target, heavy_value,
					roundi(float(heavy.get("hit_probability", 1.0)) * 100.0)],
				float(heavy.get("floor", AiController.SKILL_MIN_ADVANTAGE)),
				String(heavy.get("target_kind", "")) == "ball", false,
				heavy.get("actual_ball_contact") as ActualBallContact)
			ai._annotate_last_offer(heavy)
		else:
			reason_code = String(heavy.get("reason_code", "no_target"))
			reason_text = String(heavy.get("reason_text", "没有合适目标"))

		# 召唤物部分：球直接挡住投射物时由重攻击候选处理，其余落点再看召唤物能否踢到球。
		var option := _choose_launch_option(world, self_state, launch)
		if option.has("direction"):
			offered = true
			var value := float(option["score"])
			var purpose := String(option.get("purpose", "推进"))
			ai._offer_skill(
				slot, option["direction"], skill_name, "召唤物落点", purpose, value,
				"史莱姆弹射·召唤·%s(%.2f)" % [purpose, value])
		else:
			reason_code = String(option.get("reason_code", reason_code))
			reason_text = String(option.get("reason_text", reason_text))

	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	if offered:
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 选择方向并预测碰撞点；未碰到任何物体时改用最大射程末端，该落点必须能生成踢到球的召唤物。
## 攻击范围沿用角色规则：召唤物体型半径 × 当前单位 attack_range_scale，再与球半径重叠即可踢到。
func _choose_launch_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, launch: SlimeLaunchSkill
) -> Dictionary:
	if launch.projectile_speed <= 0.0 or launch.max_distance <= 0.0:
		return {"reason_code": "no_projectile", "reason_text": "弹射没有有效射程"}
	var range_scale := Unit.DEFAULT_ATTACK_RANGE_SCALE
	if self_state.unit != null:
		range_scale = self_state.unit.attack_range_scale
	var summon_attack_radius := SlimeSummon.RADIUS * maxf(range_scale, 0.0)
	if summon_attack_radius <= 0.0:
		return {"reason_code": "no_kick_range", "reason_text": "召唤物没有踢球攻击范围"}
	var profile := launch.summon_profile
	if profile == null:
		return {"reason_code": "no_summon", "reason_text": "没有史莱姆召唤物配置"}
	if (
		profile.shot_speed <= 0.0
		and profile.pass_speed <= 0.0
		and profile.clear_speed <= 0.0
	):
		return {"reason_code": "no_kick", "reason_text": "召唤物无法踢球"}
	if profile.max_health <= 0.0 or profile.hold_duration < 0.0:
		return {"reason_code": "no_summon", "reason_text": "召唤物没有有效存在时间"}
	var kick_reach := summon_attack_radius + world.ball_radius

	var ball_offset := world.ball_position - self_state.position
	var ball_distance := ball_offset.length()
	if ball_distance <= 0.001:
		return {"reason_code": "near_ball", "reason_text": "球已在脚下"}
	var direction := ball_offset / ball_distance
	var projectile_radius := maxf(launch.projectile_radius, 1.0)
	var spawn_offset := self_state.body_radius + projectile_radius + 2.0
	if ball_distance <= spawn_offset + 0.001:
		return {"reason_code": "too_close", "reason_text": "球太近，交由普通击打"}

	var spawn_position := self_state.position + direction * spawn_offset
	var hit := _predict_first_hit(
		world, spawn_position, direction, maxf(launch.max_distance, 0.0),
		projectile_radius, self_state.unit)
	if hit.is_empty():
		return {"reason_code": "no_hit", "reason_text": "预测射程内不会命中任何物体"}
	var hit_kind := String(hit.get("kind", ""))
	if hit_kind == "ball" and launch.get_ball_kick_speed(self_state.unit) > 0.0:
		return {"reason_code": "ball_first", "reason_text": "球直接命中由重攻击候选处理"}
	var hit_position: Vector2 = hit["position"]
	if hit_position.distance_to(world.ball_position) > kick_reach + 0.01:
		return {"reason_code": "cannot_kick", "reason_text": "命中点生成的召唤物够不到球"}

	var field_width := maxf(world.field_bounds.size.x, 1.0)
	var field_center_x := world.field_bounds.position.x + world.field_bounds.size.x * 0.5
	var attack_sign := ai._attack_sign()
	var attack_goal := ai._attack_goal_position(world)
	var own_goal := ai._own_goal_position(world)
	var progress := clampf(
		(world.ball_position.x - field_center_x) * attack_sign / maxf(field_width * 0.5, 1.0),
		-1.0, 1.0)
	var goal_proximity := 1.0 - clampf(
		world.ball_position.distance_to(attack_goal) / maxf(field_width * 0.5, 1.0),
		0.0, 1.0)
	var own_goal_danger := 1.0 - clampf(
		world.ball_position.distance_to(own_goal) / maxf(field_width * 0.3, 1.0),
		0.0, 1.0)
	var score := 0.65 + progress * 0.32 + goal_proximity * 0.38 + own_goal_danger * 0.24
	var purpose := "推进"
	if own_goal_danger >= 0.45:
		purpose = "解围"
	elif goal_proximity >= 0.55 and progress >= 0.2:
		purpose = "射门"
	return {
		"direction": direction,
		"score": score,
		"purpose": purpose,
		"hit_position": hit_position,
	}


## 预测投射物沿 direction 飞行的终点：首次碰到地形、球或人物时取碰撞处，未碰撞时取最大射程末端。
## 不包含施放者自身；返回终点位置与碰撞目标种类，未碰撞时 kind 为空字符串。
func _predict_first_hit(
	world: WorldView, origin: Vector2, direction: Vector2, max_distance: float,
	projectile_radius: float, owner_unit: Unit
) -> Dictionary:
	if max_distance <= 0.0:
		return {}
	var farthest := max_distance
	var hit_kind := ""

	# 地形与临时屏障按球的实际碰撞规则处理；被阻挡时用二分查找估出首个阻挡距离。
	if world.terrain != null:
		var terrain_distance := max_distance
		var end := origin + direction * max_distance
		if not world.terrain.has_clear_line(origin, end, true):
			var low := 0.0
			var high := max_distance
			for _iteration in range(12):
				var mid := (low + high) * 0.5
				if world.terrain.has_clear_line(origin, origin + direction * mid, true):
					low = mid
				else:
					high = mid
			terrain_distance = low
		if terrain_distance < farthest:
			farthest = terrain_distance
			hit_kind = "terrain"

	var ball_entry := _segment_circle_entry(
		origin, direction, max_distance, world.ball_position,
		world.ball_radius + projectile_radius)
	if ball_entry >= 0.0 and ball_entry < farthest:
		farthest = ball_entry
		hit_kind = "ball"

	for other in world.units:
		if other.unit == owner_unit:
			continue
		var unit_entry := _segment_circle_entry(
			origin, direction, max_distance, other.position,
			other.body_radius + projectile_radius)
		if unit_entry >= 0.0 and unit_entry < farthest:
			farthest = unit_entry
			hit_kind = "unit"

	return {
		"position": origin + direction * clampf(farthest, 0.0, max_distance),
		"kind": hit_kind,
	}


## 半径为 radius 的圆沿射线的首个进入距离；不相交返回 -1。
func _segment_circle_entry(
	origin: Vector2, direction: Vector2, max_distance: float,
	center: Vector2, radius: float
) -> float:
	if radius <= 0.0:
		return -1.0
	var to_center := center - origin
	var forward := to_center.dot(direction)
	var radius_squared := radius * radius
	if forward <= 0.0:
		return 0.0 if to_center.length_squared() <= radius_squared else -1.0
	var perpendicular_squared := to_center.length_squared() - forward * forward
	if perpendicular_squared > radius_squared:
		return -1.0
	var entry := forward - sqrt(maxf(radius_squared - perpendicular_squared, 0.0))
	entry = maxf(entry, 0.0)
	return entry if entry <= max_distance else -1.0
