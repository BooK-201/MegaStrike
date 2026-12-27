extends AiSkillEvaluator

## 超新星：先评估一次范围爆发能同时命中的敌人/球带来的总收益，值得才站定蓄力；
## 蓄力后等当前爆炸圈覆盖仍有效的目标，或蓄满后立即松开。蓄力期间保持行动锁。
func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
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
			var full_charge := elapsed >= nova.get_charge_time() or radius >= maxf(nova.max_radius, 0.0)
			var should_release := full_charge
			# 伤害随蓄力比例增长：目标仍在最大范围内时尽量蓄满再放；
			# 只有目标在当前范围内且预计会在蓄满前离开最大范围时才提前松开。
			if not full_charge and not charge_target.is_empty() \
					and radius >= float(charge_target["distance"]) + float(charge_target["radius"]) \
					and _target_escapes_before_full_charge(world, self_state, nova, elapsed, charge_target):
				should_release = true
			if should_release:
				# 松开即爆炸：按当帧球位与当前半径提交实际球接触，方向沿用运行时“爆炸中心→球”的径向规则。
				ai._offer_skill(
					slot, Vector2.ZERO, skill_name, "炸开", "范围爆发", 10.0,
					"超新星·炸开(%.0f)" % radius, 0.0, false, true,
					_release_ball_contact(world, self_state, nova, radius, elapsed))
			else:
				ai._report_skill_decision(world, skill_name, false, "", radius, 0.0, "charging", "蓄力中")
			return

		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var target := _evaluate_supernova_charge(world, self_state, nova)
		if float(target.get("value", 0.0)) <= 0.0:
			reason_code = "no_target"
			reason_text = "范围内没有值得蓄力的目标"
			continue
		var value := float(target["value"])
		var purpose := String(target["purpose"])
		ai._offer_skill(
			slot, Vector2.ZERO, skill_name, "蓄力", purpose, value,
			"超新星·蓄力·%s(%.2f)" % [purpose, value], float(target["floor"]),
			bool(target.get("ball_contact", false)), false,
			target.get("actual_ball_contact") as ActualBallContact)
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 超新星带近战词条，冲撞期间仍可评估、蓄力并按正常时机释放。
func has_melee_skill(self_state: WorldView.UnitSnapshot) -> bool:
	for skill in self_state.skills:
		if skill is SupernovaSkill:
			return true
	return false


## 评估在最大爆炸范围内起手蓄力的总收益：多个敌人收益叠加（后续目标打折），球路收益另外累加。
func _evaluate_supernova_charge(
	world: WorldView, self_state: WorldView.UnitSnapshot, nova: SupernovaSkill
) -> Dictionary:
	var max_radius := maxf(nova.max_radius, 0.0)
	if max_radius <= 0.0:
		return {}
	var value := 0.0
	var enemy_count := 0
	var purpose := ""
	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
			continue
		var distance := self_state.position.distance_to(other.position)
		if distance > max_radius + other.body_radius:
			continue
		var advantage := ai._evaluate_enemy_skill_advantage(
			world, other, nova.get_damage(self_state.unit), true, ai.heavy_punch_ball_range)
		value += float(advantage["value"]) * (1.0 if enemy_count == 0 else 0.6)
		if enemy_count == 0:
			purpose = String(advantage["purpose"])
		enemy_count += 1

	var ball_hit := false
	var ball_contact: ActualBallContact = null
	var ball_offset := world.ball_position - self_state.position
	var ball_distance := ball_offset.length()
	if not world.ball_attack_protected and ball_distance > 0.001 \
			and ball_distance <= max_radius + world.ball_radius:
		var ball_direction := ball_offset / ball_distance
		var route := ai._evaluate_ball_skill_route(world, world.ball_position, ball_direction)
		if not String(route["purpose"]).is_empty():
			ball_hit = true
			value += float(route["value"]) * (0.8 if enemy_count > 0 else 1.0)
			if enemy_count == 0:
				purpose = String(route["purpose"])
			# 爆炸按“施放者位置→球”径向出球；球路收益已算入 value，交给共享风险只扣分。
			ball_contact = ai._projectile_ball_contact(
				world, self_state.position, world.ball_position, Vector2.ZERO, 1.0,
				nova.get_ball_kick_speed(self_state.unit), true,
				(ActualBallContact.Kind.INCIDENTAL if enemy_count > 0
					else ActualBallContact.Kind.PRIMARY), true)
			if ball_contact != null:
				ball_contact.purpose = String(route["purpose"])
	if enemy_count == 0 and not ball_hit:
		return {}
	if enemy_count > 0 and ball_hit:
		purpose = "范围爆发"

	var ball_floor := maxf(AiController.SKILL_MIN_ADVANTAGE, maxf(ai.missile_min_ball_score, 0.0))
	var floor := AiController.SKILL_MIN_ADVANTAGE if enemy_count > 0 else ball_floor
	return {
		"value": value,
		"purpose": purpose,
		"floor": floor,
		"ball_contact": enemy_count == 0 and ball_hit,
		"enemy_count": enemy_count,
		"actual_ball_contact": ball_contact,
	}


## 松开时的实际球接触：球在当前爆炸半径内才成立，出球方向按运行时“爆炸中心→球”径向换算。
## 球速按当前蓄力比例缩放；松开已无法撤回，风险交给共享判断：硬风险时本帧不松手，等球离开危险径向再释放。
func _release_ball_contact(
	world: WorldView, self_state: WorldView.UnitSnapshot, nova: SupernovaSkill,
	radius: float, elapsed: float
) -> ActualBallContact:
	if world.ball_attack_protected:
		return null
	if self_state.position.distance_to(world.ball_position) > radius + world.ball_radius:
		return null
	var kind := ActualBallContact.Kind.PRIMARY
	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
			continue
		if self_state.position.distance_to(other.position) <= radius + other.body_radius:
			kind = ActualBallContact.Kind.INCIDENTAL
			break
	return ai._projectile_ball_contact(
		world, self_state.position, world.ball_position, Vector2.ZERO, 1.0,
		nova.get_ball_kick_speed_at_charge(self_state.unit, elapsed), true, kind, false)


## 当前锁定的最近目标按速度直线预测，在蓄满前是否会离开最大爆炸范围；静止或仍会留在范围内返回 false。
func _target_escapes_before_full_charge(
	world: WorldView, self_state: WorldView.UnitSnapshot, nova: SupernovaSkill,
	elapsed: float, charge_target: Dictionary
) -> bool:
	var remaining := maxf(nova.get_charge_time() - elapsed, 0.0)
	if remaining <= 0.0:
		return false
	var position: Vector2 = charge_target.get("position", self_state.position)
	var velocity: Vector2 = charge_target.get("velocity", Vector2.ZERO)
	var velocity_scale := clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var predicted := position + velocity * remaining * velocity_scale
	var max_radius := maxf(nova.max_radius, 0.0)
	return predicted.distance_to(self_state.position) > max_radius + float(charge_target.get("radius", 0.0))


## 在超新星最大范围内选择最近的有效目标（球或敌方角色），返回距离与目标半径；用于判断能否提前松开。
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
			best = {
				"distance": ball_distance,
				"radius": world.ball_radius,
				"position": world.ball_position,
				"velocity": world.ball_velocity,
				"name": "球",
			}
			best_distance = ball_distance

	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
			continue
		var distance := other.position.distance_to(self_state.position)
		if distance > max_radius or distance >= best_distance:
			continue
		best = {
			"distance": distance,
			"radius": other.body_radius,
			"position": other.position,
			"velocity": other.velocity,
			"name": other.unit.display_name if other.unit != null else "敌",
		}
		best_distance = distance
	return best
