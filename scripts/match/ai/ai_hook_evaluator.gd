extends AiSkillEvaluator

## 钩子的 AI 评估：把球钩回身前形成射门/推进，或把敌方角色拉离球门方向并造成伤害。
## 两种用途分别按“击球路线收益”与“对敌收益”评分，不再因为目标贴近球或仅仅够得着而出手。
## 钩子是远程拉拽技能：按钩子自身减速飞行的用时预判目标命中点，且命中点必须处在有效射程的外半段；
## 内圈属于贴脸距离（目标刚擦身而过时钩子必然已经贴脸），应交给走位或普通击打，不再在贴脸时释放。

## 有效射程内圈不释放钩子的分界比例：预判命中点到施放者的距离须至少达到“有效射程 × 该比例”。
const MIN_RANGE_RATIO := 0.5


func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "钩子"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无钩子栏位"
	for slot in range(self_state.skills.size()):
		var hook := self_state.skills[slot] as HookSkill
		if hook == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_hook_option(world, self_state, hook)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "没有可勾目标"))
			continue
		var value := float(option["score"])
		var purpose := String(option.get("purpose", "拉拽干扰"))
		var target_label := String(option.get("target_label", "目标"))
		var action_text := "钩子·%s·%s(%.2f)" % [purpose, target_label, value]
		ai._offer_skill(
			slot, ai._apply_aim_error(world, option["direction"], 1.0), skill_name,
			target_label, purpose, value, action_text, float(option["floor"]),
			bool(option.get("ball_contact", false)), false,
			option.get("actual_ball_contact") as ActualBallContact)
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 选择钩子目标：球（把球拉向前场并形成射门/推进）或敌方角色（拉离球门方向并伤害/干扰）。
func _choose_hook_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, hook: HookSkill
) -> Dictionary:
	var reach := hook.get_max_reach()
	if reach <= 0.0:
		return {"reason_code": "no_range", "reason_text": "钩子没有有效射程"}
	var min_distance := reach * MIN_RANGE_RATIO
	var trigger_radius := maxf(hook.projectile_width, 1.0) * 0.5
	var attack_sign := ai._attack_sign()
	var ball_floor := maxf(AiController.SKILL_MIN_ADVANTAGE, maxf(ai.missile_min_ball_score, 0.0))
	var best := {}
	var best_value := -INF
	var reason_code := "no_target"
	var reason_text := "没有可勾目标"
	var saw_target := false
	var saw_too_close := false

	# 球：预判钩子飞行时间后的命中点，再从命中点把球拉向自己（球会沿连线继续向前场滚动）。
	var ball_distance := self_state.position.distance_to(world.ball_position)
	if ball_distance > 0.001 and ball_distance <= reach:
		var ball_hit := _predict_ball_hit(
			world, self_state, hook, world.ball_radius + trigger_radius)
		if not ball_hit.is_empty():
			var hit_point: Vector2 = ball_hit["position"]
			var hit_distance := float(ball_hit["distance"])
			if hit_distance > reach:
				reason_code = "no_intercept"
				reason_text = "钩子飞行时间内追不上球"
			elif hit_distance < min_distance:
				saw_too_close = true
			elif (self_state.position.x - hit_point.x) * attack_sign <= 0.0:
				reason_code = "behind_ball"
				reason_text = "自己不在球的前方"
			elif not world.has_ball_line(self_state.position, hit_point):
				reason_code = "blocked"
				reason_text = "线路被地形挡住"
			elif ai._projectile_path_blocked(
				world, self_state.position, hit_point, null, true, trigger_radius):
				reason_code = "blocked"
				reason_text = "线路被敌方角色挡住"
			else:
				var ball_direction := (self_state.position - hit_point).normalized()
				var route := ai._evaluate_ball_skill_route(world, hit_point, ball_direction)
				var route_value := float(route["value"])
				saw_target = true
				if not String(route["purpose"]).is_empty():
					if route_value >= ball_floor:
						best = {
							"direction": (hit_point - self_state.position) / hit_distance,
							"score": route_value,
							"purpose": String(route["purpose"]),
							"target_label": "球",
							"floor": ball_floor,
							"ball_contact": true,
							"actual_ball_contact": _primary_contact(
								hit_point, ball_direction,
								hook.get_ball_kick_speed(self_state.unit), route),
						}
						best_value = route_value
				else:
					reason_code = "no_route"
					reason_text = "拉球方向没有形成射门、推进或解围"

	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
			continue
		var distance := other.position.distance_to(self_state.position)
		if distance <= 0.001 or distance > reach:
			continue
		var unit_hit := _predict_unit_hit(
			self_state, other, hook, other.body_radius + trigger_radius)
		if unit_hit.is_empty():
			continue
		var hit_point: Vector2 = unit_hit["position"]
		var hit_distance := float(unit_hit["distance"])
		if hit_distance > reach:
			continue
		if hit_distance < min_distance:
			saw_too_close = true
			continue
		# 自己比目标更靠近对方球门时，把目标拉回来才会使其远离本方球门、破坏其进攻位置。
		if (self_state.position.x - hit_point.x) * attack_sign <= 0.0:
			continue
		if not world.has_ball_line(self_state.position, hit_point):
			continue
		if ai._projectile_path_blocked(
			world, self_state.position, hit_point, other.unit, false, trigger_radius):
			continue
		# 钩子撞到球会立即停下：球若在敌人之前被撞到，这个方向实际不会命中敌人，不能计打人收益。
		var ball_at := world.predict_ball_position(
			float(unit_hit["time"]), clampf(1.0 - ai.prediction_error, 0.0, 1.0))
		var forward := (ball_at - self_state.position).dot((hit_point - self_state.position) / hit_distance)
		var lateral := absf((ball_at - self_state.position).cross((hit_point - self_state.position) / hit_distance))
		if (not world.ball_attack_protected
			and forward >= 0.0 and forward < hit_distance
			and lateral <= trigger_radius + world.ball_radius):
			continue
		saw_target = true
		var advantage := ai._evaluate_enemy_skill_advantage(
			world, other, hook.get_damage(self_state.unit), true, ai.missile_enemy_ball_range)
		var value := float(advantage["value"])
		if value < AiController.SKILL_MIN_ADVANTAGE or value <= best_value:
			continue
		best = {
			"direction": (hit_point - self_state.position) / hit_distance,
			"score": value,
			"purpose": String(advantage["purpose"]),
			"target_label": "敌",
			"floor": AiController.SKILL_MIN_ADVANTAGE,
			"ball_contact": false,
		}
		best_value = value

	if best.is_empty():
		if saw_target:
			return {"reason_code": "low_value", "reason_text": "拉拽目标收益不足"}
		if saw_too_close and reason_code == "no_target":
			return {"reason_code": "too_close", "reason_text": "目标太近，不贴脸放钩"}
		return {"reason_code": reason_code, "reason_text": reason_text}
	return best


## 按钩子自身减速飞行的用时预判球的命中点；最大飞行距离或存在时间内追不上时返回空字典。
func _predict_ball_hit(
	world: WorldView, self_state: WorldView.UnitSnapshot, hook: HookSkill, hit_radius: float
) -> Dictionary:
	var velocity_scale := clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var predicted := world.ball_position
	var time := 0.0
	for _iteration in range(AiController.MISSILE_AIM_ITERATIONS):
		var travel := maxf(self_state.position.distance_to(predicted) - hit_radius, 0.0)
		time = hook.get_travel_time(travel)
		if is_inf(time):
			return {}
		predicted = world.predict_ball_position(time, velocity_scale)
	var distance := self_state.position.distance_to(predicted)
	if distance <= 0.001:
		return {}
	return {"position": predicted, "distance": distance, "time": time}


## 按钩子自身减速飞行的用时预判敌方角色的命中点；最大飞行距离或存在时间内追不上时返回空字典。
func _predict_unit_hit(
	self_state: WorldView.UnitSnapshot, other: WorldView.UnitSnapshot, hook: HookSkill, hit_radius: float
) -> Dictionary:
	var velocity_scale := clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var target_velocity := other.velocity * velocity_scale
	var predicted := other.position
	var time := 0.0
	for _iteration in range(AiController.MISSILE_AIM_ITERATIONS):
		var travel := maxf(self_state.position.distance_to(predicted) - hit_radius, 0.0)
		time = hook.get_travel_time(travel)
		if is_inf(time):
			return {}
		predicted = other.position + target_velocity * time
	var distance := self_state.position.distance_to(predicted)
	if distance <= 0.001:
		return {}
	return {"position": predicted, "distance": distance, "time": time}


## 拉球主目的的接触描述：球被沿“球→施放者”方向拉回，目的取自同一次球路结算。
func _primary_contact(
	hit_point: Vector2, ball_direction: Vector2, pull_speed: float, route: Dictionary
) -> ActualBallContact:
	var contact := ActualBallContact.make(
		true, 0.85, hit_point, ball_direction,
		pull_speed, ActualBallContact.Kind.PRIMARY,
		ActualBallContact.Source.DIRECT_PATH, true)
	contact.purpose = String(route.get("purpose", ""))
	return contact
