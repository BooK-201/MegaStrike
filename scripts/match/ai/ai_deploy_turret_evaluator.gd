extends AiSkillEvaluator

## 由 AiController 拆出的独立技能决策器；参数、状态与日志仍由控制器统一持有。
## 尝试召唤炮台：没有达到同时存在上限、且在当前移动目标方向上有合法落点时布置。
## 收益按炮台技能自身的最大生命/衰减/启动/射速/伤害/射程与射弹距离实时估算，调参后下一次评估即生效。
## 与默认炮台“16 发 × 6 点伤害”同量级的参考输出，只用于把估算输出映射到原有收益量级。
const TURRET_REFERENCE_OUTPUT := 96.0
## 炮台不衰减生命时，用于估算输出时长的上限。
const TURRET_UNBOUNDED_LIFETIME_ESTIMATE := 30.0

func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "召唤炮台"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无召唤炮台栏位"
	for slot in range(self_state.skills.size()):
		var deploy := self_state.skills[slot] as DeployTurretSkill
		if deploy == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		if deploy.max_active_turrets > 0 and self_state.active_turret_count >= deploy.max_active_turrets:
			reason_code = "at_cap"
			reason_text = "炮台数量已达上限"
			continue
		var direction := ai.target_position - self_state.position
		if direction.is_zero_approx():
			direction = Vector2(ai._attack_sign(), 0.0)
		var placement := deploy.find_deploy_position(ai.unit, direction)
		if placement.is_empty():
			reason_code = "no_space"
			reason_text = "召唤方向上没有可站立位置"
			continue
		var placement_position: Vector2 = placement["position"]
		var effective_range := _effective_range(deploy)
		if effective_range <= 0.0:
			reason_code = "no_range"
			reason_text = "炮台射程或射弹最大飞行距离为零"
			continue
		var expected_output := _expected_output(deploy, self_state.unit)
		if expected_output <= 0.0:
			reason_code = "no_output"
			reason_text = "炮台在存在期间没有有效伤害输出"
			continue
		if not _has_target_in_range(world, placement_position, effective_range):
			reason_code = "no_target_in_range"
			reason_text = "炮台有效射程内没有可攻击目标"
			continue
		var field_width := maxf(world.field_bounds.size.x, 1.0)
		var ball_distance := placement_position.distance_to(world.ball_position)
		var attack_distance := placement_position.distance_to(ai._attack_goal_position(world))
		var own_distance := placement_position.distance_to(ai._own_goal_position(world))
		var base_value := 0.55
		base_value += clampf(1.0 - ball_distance / maxf(field_width * 0.25, 1.0), 0.0, 1.0) * 0.35
		base_value += clampf(1.0 - attack_distance / maxf(field_width * 0.5, 1.0), 0.0, 1.0) * 0.35
		var purpose := "布置火力"
		if ball_distance <= field_width * 0.25:
			purpose = "封锁球路"
		elif attack_distance <= field_width * 0.5:
			purpose = "压制防线"
		if ai.role == AiController.Role.GOALKEEPER and own_distance <= field_width * 0.35:
			base_value += clampf(1.0 - own_distance / maxf(field_width * 0.35, 1.0), 0.0, 1.0) * 0.3
			purpose = "保护球门"
		var value := base_value * clampf(expected_output / TURRET_REFERENCE_OUTPUT, 0.05, 3.0)
		ai._offer_skill(
			slot, placement["direction"], skill_name, "布置", purpose, value,
			"召唤炮台·%s(%.2f)" % [purpose, value])
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 炮台同时受索敌射程与射弹最大飞行距离限制，只有两者都覆盖得到的范围才有机会命中。
func _effective_range(deploy: DeployTurretSkill) -> float:
	var fire_range := maxf(deploy.turret_fire_range, 0.0)
	var projectile_range := maxf(deploy.turret_projectile_max_distance, 0.0)
	if fire_range <= 0.0 or projectile_range <= 0.0:
		return 0.0
	return minf(fire_range, projectile_range)


## 估算一个炮台从启动到因生命衰减消失前，按伤害与射速能打出的总伤害量。
func _expected_output(deploy: DeployTurretSkill, caster: Unit) -> float:
	var decay := maxf(deploy.turret_health_decay_per_second, 0.0)
	var lifetime := TURRET_UNBOUNDED_LIFETIME_ESTIMATE
	if decay > 0.0:
		lifetime = minf(maxf(deploy.turret_max_health, 0.0) / decay, TURRET_UNBOUNDED_LIFETIME_ESTIMATE)
	var active_time := maxf(lifetime - maxf(deploy.turret_startup_time, 0.0), 0.0)
	if active_time <= 0.0:
		return 0.0
	var shots := active_time / maxf(deploy.turret_fire_interval, 0.01)
	return shots * maxf(deploy.get_damage(caster), 0.0)


## 有效射程内是否至少有一个可攻击目标（敌方角色或球）。
func _has_target_in_range(world: WorldView, placement_position: Vector2, effective_range: float) -> bool:
	if world.ball_position.distance_to(placement_position) <= effective_range + world.ball_radius:
		return true
	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
			continue
		if other.position.distance_to(placement_position) <= effective_range + other.body_radius:
			return true
	return false
