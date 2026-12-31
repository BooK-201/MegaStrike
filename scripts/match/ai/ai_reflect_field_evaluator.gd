extends AiSkillEvaluator

## 反射力场（D-250，屏障词条）：读取世界快照里的投射物，估计力场持续期间会进入力场的
## 敌方投射物，并按“消除威胁 + 反弹后可能命中的敌方目标”计收益。候选恒为一个、不枚举方向；
## 扫描成本 O(敌方投射物数 × 敌方角色数)，不做逐帧弹道推演。

const SKILL_NAME := "反射力场"
const BASE_VALUE := 0.6
const APPROACH_BONUS := 0.25
const RETURN_HIT_VALUE := 0.35
const EXTRA_PROJECTILE_WEIGHT := 0.55
const RETURN_PATH_LENGTH := 150.0


func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无反射力场栏位"
	for slot in range(self_state.skills.size()):
		var field_skill := self_state.skills[slot] as ReflectFieldSkill
		if field_skill == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_reflect_option(world, self_state, field_skill)
		if not option.has("value"):
			reason_code = String(option.get("reason_code", "no_threat"))
			reason_text = String(option.get("reason_text", "力场范围内没有敌方投射物"))
			continue
		var value := float(option["value"])
		var count := int(option["count"])
		ai._offer_skill(
			slot, Vector2.ZERO, SKILL_NAME, "投射物×%d" % count,
			"挡球保护", value, "反射力场·挡球保护·投射物×%d(%.2f)" % [count, value])
		return
	if not has_slot:
		ai._clear_skill_decision(SKILL_NAME)
		return
	ai._report_skill_decision(world, SKILL_NAME, false, "", 0.0, 0.0, reason_code, reason_text)


## 枚举快照里的敌方投射物，筛出会在力场持续期间进入力场的那些并累加收益。
func _choose_reflect_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, field_skill: ReflectFieldSkill
) -> Dictionary:
	var radius := maxf(field_skill.radius, 0.0)
	var duration := maxf(field_skill.duration, 0.0)
	if radius <= 0.0 or duration <= 0.0:
		return {"reason_code": "no_range", "reason_text": "反射力场没有有效范围"}
	var enemy_team := 1 - ai.team
	var total := 0.0
	var count := 0
	for projectile in world.projectiles:
		if projectile.team != enemy_team:
			continue
		var reach := radius + projectile.radius
		if not _projectile_enters_circle(
			projectile.position - self_state.position, projectile.direction, projectile.speed,
			reach, duration):
			continue
		var contribution := BASE_VALUE
		var to_self := self_state.position - projectile.position
		if not to_self.is_zero_approx() and to_self.normalized().dot(projectile.direction) > 0.0:
			contribution += APPROACH_BONUS
		var reverse_start := projectile.position
		var reverse_end := projectile.position - projectile.direction * RETURN_PATH_LENGTH
		var hit_count := 0
		for other in world.units:
			if other.team == ai.team or other.invulnerable:
				continue
			if ai._segment_hits_circle(
				reverse_start, reverse_end, other.position, other.body_radius + projectile.radius):
				hit_count += 1
		if hit_count > 0:
			var return_value := RETURN_HIT_VALUE * float(mini(hit_count, 2))
			if hit_count > 1:
				return_value *= 0.6
			contribution += return_value
		if count > 0:
			contribution *= EXTRA_PROJECTILE_WEIGHT
		total += contribution
		count += 1
	if count <= 0:
		return {"reason_code": "no_threat", "reason_text": "力场范围内没有敌方投射物"}
	if total < maxf(AiController.SKILL_MIN_ADVANTAGE, 0.0):
		return {"reason_code": "low_value", "reason_text": "反射收益不足"}
	return {"value": total, "count": count}


## 投射物按直线匀速运动，是否会在 max_time 内进入以原点为圆心、半径为 reach 的圆。
func _projectile_enters_circle(
	relative_start: Vector2, direction: Vector2, speed: float, reach: float, max_time: float
) -> bool:
	if relative_start.length_squared() <= reach * reach:
		return true
	if speed <= 0.001 or max_time <= 0.0:
		return false
	var velocity := direction * speed
	var b := relative_start.dot(velocity)
	if b >= 0.0:
		return false
	var c := relative_start.length_squared() - reach * reach
	var a := velocity.length_squared()
	var discriminant := b * b - a * c
	if discriminant < 0.0:
		return false
	var enter_time := (-b - sqrt(discriminant)) / a
	return enter_time <= max_time


func has_skill(self_state: WorldView.UnitSnapshot) -> bool:
	for skill in self_state.skills:
		if skill is ReflectFieldSkill:
			return true
	return false
