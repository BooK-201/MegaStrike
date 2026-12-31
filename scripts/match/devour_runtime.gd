class_name DevourRuntime
extends RefCounted

## 吞噬（D-255）的每单位运行时：管理短距离冲刺、首个敌人/球接触判定、包住球与吞下敌人两类持续状态。
## 只修改所属单位与吞下目标的位移、体型、碰撞、显隐，并结算轻攻击、持续掉血与吐出。
## 球被包住时的包裹时长、球速与选向沿用史莱姆召唤物的射门/传球/解围方案。

## 球路探测用的兜底方向长度，单位：像素。
const BALL_KICK_PROBE_LENGTH := 160.0
## 与史莱姆召唤物相同的射门尝试角度比例（相对球门可用半高）。
const SHOT_ANGLE_FRACTIONS := [0.0, -0.45, 0.45, -0.8, 0.8, -1.0, 1.0]
## 与史莱姆召唤物相同的解围尝试角度（弧度）。
const CLEAR_ANGLES := [
	0.0, 0.3, -0.3, 0.6, -0.6, 0.9, -0.9, 1.2, -1.2, PI * 0.5, -PI * 0.5
]
## 吐出敌人随机落点的最小距离占最大距离的比例。
const SPIT_MIN_DISTANCE_RATIO := 0.35

var _unit_ref: WeakRef
var unit:
	get:
		return _unit_ref.get_ref() if _unit_ref != null else null

var _dash_remaining := 0.0
var _dash_velocity := Vector2.ZERO
var _dash_direction := Vector2.RIGHT
var _slot := -1
var _light_damage := 0.0
var _light_knockback := 0.0
var _size_scale := 1.0
var _drain_attack_multiplier := 0.0
var _spit_range := 0.0
var _spit_duration := 0.0
var _ball_hold_duration := 0.0
var _shot_speed := 0.0
var _pass_speed := 0.0
var _clear_speed := 0.0

var _enlarged := false
var _base_body_scale := 1.0

var _held_ball: Ball = null
var _ball_hold_remaining := 0.0
var _pending_kick_target := Vector2.ZERO
var _pending_kick_speed := 0.0

var _held_enemy: Unit = null
var _enemy_min_hold_remaining := 0.0
var _enemy_release_pending := false
## 本次冲刺是否已成功吞入目标；成功吞入后继续冲刺位移且不再判定第二个目标。
var _contact_resolved := false

## 选向时从球场读取的只读局面。
var _ball_position := Vector2.ZERO
var _ball_radius := 0.0
var _field_bounds := Rect2()
var _left_goal_position := Vector2.ZERO
var _right_goal_position := Vector2.ZERO
var _goal_center_y := 0.0
var _goal_half_height := 0.0
var _terrain = null
var _self_position := Vector2.ZERO
var _self_radius := 0.0
var _team := 0


## 由所属 Unit 创建时绑定。
func bind(owner) -> void:
	_unit_ref = weakref(owner)


## 是否正处于冲刺阶段。
func is_dashing() -> bool:
	return _dash_remaining > 0.0


## 是否包着球或吞着敌人。
func is_holding() -> bool:
	return _held_ball != null or _held_enemy != null


## 是否处于冲刺或吞入后的持续状态；期间不能再次施放吞噬。
func is_busy() -> bool:
	return is_dashing() or is_holding()


## 开始一次吞噬冲刺；已有吞噬状态或参数无效时返回 false。
func start(
	direction: Vector2,
	speed: float,
	duration: float,
	skill_slot: int,
	light_damage: float,
	light_knockback: float,
	size_scale: float,
	drain_attack_multiplier: float,
	spit_range: float,
	spit_duration: float,
	ball_hold_duration: float,
	shot_speed: float,
	pass_speed: float,
	clear_speed: float
) -> bool:
	var owner: Unit = unit
	if owner == null or direction.is_zero_approx() or speed <= 0.0 or duration <= 0.0:
		return false
	if is_busy():
		return false

	owner._settle_jump_at_landing()
	owner._finish_fly_kick()
	owner._finish_roll_attack()
	owner._finish_dash()
	owner._finish_rocket_charge()
	owner._cancel_skill_action()
	owner._clear_knockback_state()

	_dash_direction = direction.normalized()
	_dash_velocity = _dash_direction * speed
	_dash_remaining = duration
	_slot = skill_slot
	_contact_resolved = false
	_light_damage = maxf(light_damage, 0.0)
	_light_knockback = maxf(light_knockback, 0.0)
	_size_scale = maxf(size_scale, 0.01)
	_drain_attack_multiplier = maxf(drain_attack_multiplier, 0.0)
	_spit_range = maxf(spit_range, 0.0)
	_spit_duration = maxf(spit_duration, 0.0)
	_ball_hold_duration = maxf(ball_hold_duration, 0.0)
	_shot_speed = maxf(shot_speed, 0.0)
	_pass_speed = maxf(pass_speed, 0.0)
	_clear_speed = maxf(clear_speed, 0.0)
	owner.move_direction = Vector2.ZERO
	owner.set_motion_facing(_dash_direction)
	owner.velocity = _dash_velocity
	owner.queue_redraw()
	return true


## 推进吞噬冲刺：沿固定方向移动，被地形或屏障阻挡即停，碰到首个敌人或球后停下结算。
func update_dash(delta: float) -> void:
	var owner: Unit = unit
	if owner == null or not is_dashing():
		return
	var previous_position: Vector2 = owner.global_position
	var step := minf(maxf(delta, 0.0), _dash_remaining)
	var next_position: Vector2 = previous_position + _dash_velocity * step
	if owner.terrain_map != null and not owner.terrain_map.has_clear_line(
		previous_position, next_position, true
	):
		_stop_dash()
		_clear_slot_if_idle()
		return
	_dash_remaining = maxf(_dash_remaining - maxf(delta, 0.0), 0.0)
	owner.velocity = _dash_velocity
	owner.move_and_slide()
	owner.queue_redraw()
	var current_position: Vector2 = owner.global_position
	if not _contact_resolved:
		var contact := _find_first_contact(previous_position, current_position)
		if not contact.is_empty():
			var swallowed := _resolve_contact(contact)
			if not swallowed:
				_stop_dash()
				_clear_slot_if_idle()
				return
			# 成功吞入球或敌人不打断冲刺位移，继续移动至撞墙或冲刺时长结束。
			_contact_resolved = true
	if owner.get_slide_collision_count() > 0 or _dash_remaining <= 0.0:
		_stop_dash()
		_clear_slot_if_idle()


## 每物理帧推进包球计时与吞敌掉血/跟随；不推进冲刺位移（冲刺由 update_dash 驱动）。
func tick(delta: float) -> void:
	var owner: Unit = unit
	if owner == null:
		return
	if _held_ball != null:
		if (
			not is_instance_valid(_held_ball)
			or _held_ball.is_queued_for_deletion()
			or not _held_ball.is_attack_protected_by(owner)
		):
			_drop_ball_hold()
		else:
			_held_ball.global_position = owner.global_position
			_ball_hold_remaining -= maxf(delta, 0.0)
			if _ball_hold_remaining <= 0.0:
				_spit_ball()
	if _held_enemy != null:
		_tick_held_enemy(maxf(delta, 0.0))


## 所属单位受到重攻击：请求吐出吞下的敌人（正常伤害与击退仍由单位继续结算）。
func on_caster_heavy_hit() -> void:
	if _held_enemy != null:
		_request_enemy_release()


## 所属单位生命归零：请求吐出吞下的敌人，单位再照常进入失衡。
func on_caster_health_empty() -> void:
	if _held_enemy != null:
		_request_enemy_release()


## 吞下敌人后的最短停留时间内只挂起吐出请求，到达最短时间后再由 tick 吐出。
func _request_enemy_release() -> void:
	if _enemy_min_hold_remaining > 0.0:
		_enemy_release_pending = true
	else:
		_spit_enemy()


## 只结束冲刺位移，不影响已包住的球或吞下的敌人。
func finish_dash() -> void:
	if _dash_remaining <= 0.0 and _dash_velocity.is_zero_approx():
		_clear_slot_if_idle()
		return
	_dash_remaining = 0.0
	_dash_velocity = Vector2.ZERO
	_contact_resolved = false
	if unit != null and is_instance_valid(unit):
		unit.velocity = Vector2.ZERO
		unit.queue_redraw()
	_clear_slot_if_idle()


## 调试替换技能栏位时清理来自该栏位的冲刺与吞噬状态；目标是释放而非抛出。
func finish_for_slot(skill_slot: int) -> bool:
	if _slot != skill_slot or not is_busy():
		return false
	finish_all()
	return true


## 结束全部吞噬状态并恢复目标与体型；重新开球、试验场复位、单位销毁时调用。
func finish_all() -> void:
	_dash_remaining = 0.0
	_dash_velocity = Vector2.ZERO
	_contact_resolved = false
	if unit != null and is_instance_valid(unit):
		unit.velocity = Vector2.ZERO
	_drop_ball_hold()
	_drop_enemy_without_throw()
	_set_enlarged(false)
	_slot = -1
	_pending_kick_target = Vector2.ZERO
	_pending_kick_speed = 0.0
	_enemy_min_hold_remaining = 0.0
	_enemy_release_pending = false


func _stop_dash() -> void:
	_dash_remaining = 0.0
	_dash_velocity = Vector2.ZERO
	_contact_resolved = false
	var owner: Unit = unit
	if owner != null and is_instance_valid(owner):
		owner.velocity = Vector2.ZERO
		owner.queue_redraw()


func _clear_slot_if_idle() -> void:
	if not is_busy():
		_slot = -1


## 在当前移动线段上寻找最早接触的球或敌方角色；先碰到谁就只结算谁。
func _find_first_contact(from_position: Vector2, to_position: Vector2) -> Dictionary:
	var owner: Unit = unit
	if owner == null or not owner.is_inside_tree():
		return {}
	var best_time := INF
	var best_forward := INF
	var best := {}
	var tree := owner.get_tree()
	var owner_radius: float = owner.get_body_radius()

	for node in tree.get_nodes_in_group(Ball.GROUP_NAME):
		var ball := node as Ball
		if ball == null or ball.is_queued_for_deletion() or ball.is_attack_protected():
			continue
		var ball_combined_radius: float = owner_radius + ball.get_radius()
		var ball_hit_time := _sweep_contact_time(
			from_position, to_position, ball.global_position, ball_combined_radius)
		if ball_hit_time < 0.0:
			continue
		var ball_forward: float = (ball.global_position - from_position).dot(_dash_direction)
		if _is_better_contact(ball_hit_time, ball_forward, best_time, best_forward):
			best_time = ball_hit_time
			best_forward = ball_forward
			best = {"kind": "ball", "ball": ball}

	for node in tree.get_nodes_in_group(Unit.GROUP_NAME):
		var target := node as Unit
		if target == null or target == owner or target.team == owner.team or target.is_queued_for_deletion():
			continue
		if target.is_invulnerable():
			continue
		var enemy_combined_radius: float = owner_radius + target.get_body_radius()
		var enemy_hit_time := _sweep_contact_time(
			from_position, to_position, target.global_position, enemy_combined_radius)
		if enemy_hit_time < 0.0:
			continue
		var enemy_forward: float = (target.global_position - from_position).dot(_dash_direction)
		if _is_better_contact(enemy_hit_time, enemy_forward, best_time, best_forward):
			best_time = enemy_hit_time
			best_forward = enemy_forward
			best = {"kind": "enemy", "unit": target}
	return best


## 结算首个接触目标：球→包住；敌人体型不大于自己→吞下；更大的敌人→轻攻击。
## 返回是否成功吞入（成功时冲刺继续位移）。
func _resolve_contact(contact: Dictionary) -> bool:
	var owner: Unit = unit
	if owner == null:
		return false
	if String(contact.get("kind", "")) == "ball":
		return _swallow_ball(contact.get("ball") as Ball)
	var target := contact.get("unit") as Unit
	if target == null or not is_instance_valid(target):
		return false
	if target.get_body_radius() <= owner.get_body_radius() + 0.001:
		return _swallow_enemy(target)
	target.take_light_hit(_light_damage, _dash_direction, _light_knockback, owner)
	return false


## 包住球：暂停球的碰撞与受击，体型与攻击范围放大，按捕获时的球位选好吐出方案。
func _swallow_ball(ball: Ball) -> bool:
	var owner: Unit = unit
	if owner == null or ball == null or not is_instance_valid(ball) or ball.is_queued_for_deletion():
		return false
	if ball.is_attack_protected():
		return false
	var original_position := ball.global_position
	if not ball.begin_hold(owner):
		return false
	_held_ball = ball
	ball.global_position = owner.global_position
	_set_enlarged(true)
	_ball_hold_remaining = _ball_hold_duration
	_pending_kick_target = Vector2.ZERO
	_pending_kick_speed = 0.0

	var plan := _choose_ball_kick_plan(owner, owner.global_position, ball.get_radius())
	if plan.is_empty() and _clear_speed > 0.0:
		plan = {
			"target": owner.global_position + _dash_direction * BALL_KICK_PROBE_LENGTH,
			"speed": _clear_speed,
		}
	if plan.is_empty():
		ball.global_position = original_position
		_drop_ball_hold()
		_set_enlarged(false)
		return false
	_pending_kick_target = plan["target"]
	_pending_kick_speed = maxf(float(plan["speed"]), 0.0)
	if _ball_hold_remaining <= 0.0:
		_spit_ball()
	return true


## 吞下敌人：固定并隐藏敌人、放大体型；经过最短停留时间后可由重击或空血吐出。
func _swallow_enemy(target: Unit) -> bool:
	var owner: Unit = unit
	if owner == null or target == null or not is_instance_valid(target):
		return false
	if not target.begin_devour_hold(owner):
		return false
	_held_enemy = target
	_enemy_min_hold_remaining = maxf(_ball_hold_duration, 0.0)
	_enemy_release_pending = false
	target.global_position = owner.global_position
	_set_enlarged(true)
	return true


func _tick_held_enemy(delta: float) -> void:
	var owner: Unit = unit
	var enemy := _held_enemy
	if owner == null:
		return
	if enemy == null or not is_instance_valid(enemy) or enemy.is_queued_for_deletion():
		_held_enemy = null
		_enemy_min_hold_remaining = 0.0
		_enemy_release_pending = false
		_set_enlarged(false)
		_clear_slot_if_idle()
		return
	if not enemy.is_devour_held_by(owner):
		_held_enemy = null
		_enemy_min_hold_remaining = 0.0
		_enemy_release_pending = false
		_set_enlarged(false)
		_clear_slot_if_idle()
		return
	enemy.global_position = owner.global_position
	enemy.velocity = Vector2.ZERO
	if _enemy_min_hold_remaining > 0.0:
		_enemy_min_hold_remaining = maxf(_enemy_min_hold_remaining - delta, 0.0)
	if _drain_attack_multiplier > 0.0 and owner.health > 0.0:
		var drain_amount := maxf(enemy.attack_power, 0.0) * _drain_attack_multiplier * delta
		if drain_amount > 0.0:
			owner.apply_health_drain(drain_amount)
	if (
		_held_enemy != null
		and _enemy_min_hold_remaining <= 0.0
		and (_enemy_release_pending or owner.health <= 0.0)
	):
		_spit_enemy()


## 把包住的球吐出：按捕获时确定的方案解除保护并踢出，随后恢复体型。
func _spit_ball() -> void:
	var owner: Unit = unit
	var ball := _held_ball
	_held_ball = null
	_ball_hold_remaining = 0.0
	var target := _pending_kick_target
	var speed := _pending_kick_speed
	_pending_kick_target = Vector2.ZERO
	_pending_kick_speed = 0.0
	_set_enlarged(false)
	if ball != null and is_instance_valid(ball) and owner != null and is_instance_valid(owner):
		if ball.is_attack_protected_by(owner):
			ball.global_position = owner.global_position
			var kick_direction := target - ball.global_position
			if owner.uses_aimed_devour_spit():
				kick_direction = owner.get_current_aim_direction()
				if _shot_speed > 0.0:
					speed = _shot_speed
				elif _clear_speed > 0.0:
					speed = _clear_speed
				elif _pass_speed > 0.0:
					speed = _pass_speed
			if speed <= 0.0 or kick_direction.is_zero_approx():
				ball.cancel_hold(owner)
			else:
				ball.release_hold_and_kick(speed, kick_direction.normalized(), owner, owner)
	_clear_slot_if_idle()


## 把吞下的敌人吐向空中并随机落到周围合法位置；敌人不受伤，施放者恢复体型。
func _spit_enemy() -> void:
	var owner: Unit = unit
	var enemy := _held_enemy
	if enemy == null:
		return
	_held_enemy = null
	_enemy_min_hold_remaining = 0.0
	_enemy_release_pending = false
	_set_enlarged(false)
	if not is_instance_valid(enemy):
		_clear_slot_if_idle()
		return
	if owner == null or not is_instance_valid(owner):
		if enemy.is_devour_held():
			enemy.end_devour_hold(null)
		_clear_slot_if_idle()
		return
	if not enemy.is_devour_held_by(owner):
		_clear_slot_if_idle()
		return
	enemy.end_devour_hold(owner)
	enemy.global_position = owner.global_position
	if _spit_range > 0.0 and _spit_duration > 0.0 and enemy.is_inside_tree():
		var offset := _pick_spit_offset(owner, enemy)
		if not offset.is_zero_approx():
			enemy.start_jump(offset, offset.length(), _spit_duration, -1)
	_clear_slot_if_idle()


## 随机选一个周围落点并夹在场地内；实际落点仍由跳跃的地形落点规则修正。
func _pick_spit_offset(owner: Unit, enemy: Unit) -> Vector2:
	var max_distance := maxf(_spit_range, 0.0)
	if max_distance <= 0.0:
		return Vector2.ZERO
	var angle := randf() * TAU
	var distance := randf_range(max_distance * SPIT_MIN_DISTANCE_RATIO, max_distance)
	var offset := Vector2(cos(angle), sin(angle)) * distance
	var pitch := owner.get_parent()
	if pitch != null:
		var bounds_value: Variant = pitch.get("field_bounds")
		if bounds_value is Rect2:
			var bounds: Rect2 = bounds_value
			var margin: float = enemy.get_body_radius() + 4.0
			var inner := bounds.grow(-margin)
			if inner.size.x > 0.0 and inner.size.y > 0.0:
				var target := owner.global_position + offset
				target.x = clampf(target.x, inner.position.x, inner.end.x)
				target.y = clampf(target.y, inner.position.y, inner.end.y)
				offset = target - owner.global_position
	if offset.length() < 1.0:
		return Vector2.ZERO
	return offset


func _set_enlarged(enabled: bool) -> void:
	var owner: Unit = unit
	if owner == null or not is_instance_valid(owner):
		return
	if enabled and not _enlarged:
		_base_body_scale = owner.body_scale
		_enlarged = true
		owner.body_scale = maxf(_base_body_scale, 0.01) * _size_scale
		owner.refresh_body_scale()
	elif not enabled and _enlarged:
		_enlarged = false
		owner.body_scale = _base_body_scale
		owner.refresh_body_scale()


func _drop_ball_hold() -> void:
	var owner: Unit = unit
	var ball := _held_ball
	_held_ball = null
	_ball_hold_remaining = 0.0
	_pending_kick_target = Vector2.ZERO
	_pending_kick_speed = 0.0
	if ball != null and is_instance_valid(ball) and owner != null and is_instance_valid(owner):
		if ball.is_attack_protected_by(owner):
			ball.cancel_hold(owner)
	_set_enlarged(false)


func _drop_enemy_without_throw() -> void:
	var owner: Unit = unit
	var enemy := _held_enemy
	_held_enemy = null
	_enemy_min_hold_remaining = 0.0
	_enemy_release_pending = false
	if enemy == null or not is_instance_valid(enemy) or not enemy.is_devour_held():
		_set_enlarged(false)
		return
	if enemy.is_devour_held_by(owner):
		enemy.end_devour_hold(owner)
		if owner != null and is_instance_valid(owner):
			enemy.global_position = owner.global_position
	elif owner == null or not is_instance_valid(owner):
		enemy.end_devour_hold(null)
	_set_enlarged(false)


## 移动圆从 from 到 to 扫过的过程中，与目标圆首次接触的归一化时间 0..1；不相交返回 -1。
static func _sweep_contact_time(
	from_position: Vector2, to_position: Vector2, target_position: Vector2, combined_radius: float
) -> float:
	if combined_radius <= 0.0:
		return -1.0
	var segment := to_position - from_position
	var offset := from_position - target_position
	var c := offset.length_squared() - combined_radius * combined_radius
	if c <= 0.0:
		return 0.0
	var a := segment.length_squared()
	if a <= 0.000001:
		return -1.0
	var b := 2.0 * offset.dot(segment)
	var discriminant := b * b - 4.0 * a * c
	if discriminant < 0.0:
		return -1.0
	var hit_time := (-b - sqrt(discriminant)) / (2.0 * a)
	if hit_time < 0.0 or hit_time > 1.0:
		return -1.0
	return hit_time


static func _is_better_contact(
	hit_time: float, forward: float, best_time: float, best_forward: float
) -> bool:
	if hit_time < best_time - 0.0001:
		return true
	if absf(hit_time - best_time) <= 0.0001 and forward < best_forward:
		return true
	return false


## 读取球场、球门与地形局面，用于按史莱姆召唤物同一规则选择吐球方案。
func _load_kick_context(owner: Unit, ball_position: Vector2, ball_radius: float) -> bool:
	var pitch := owner.get_parent()
	if pitch == null or not is_instance_valid(owner):
		return false
	var bounds_value: Variant = pitch.get("field_bounds")
	if not (bounds_value is Rect2):
		return false
	var left_goal := pitch.get_node_or_null("LeftGoal") as Goal
	var right_goal := pitch.get_node_or_null("RightGoal") as Goal
	if left_goal == null or right_goal == null:
		return false
	_ball_position = ball_position
	_ball_radius = ball_radius
	_field_bounds = bounds_value
	_left_goal_position = left_goal.global_position
	_right_goal_position = right_goal.global_position
	_goal_center_y = right_goal.global_position.y
	_goal_half_height = right_goal.get_half_length()
	_terrain = owner.terrain_map
	if _terrain == null:
		_terrain = pitch.get("_terrain_map")
	_self_position = owner.global_position
	_self_radius = owner.get_body_radius()
	_team = owner.team
	return true


## 依次尝试射门、传球与安全空当解围；都不可用时返回空字典。
func _choose_ball_kick_plan(owner: Unit, ball_position: Vector2, ball_radius: float) -> Dictionary:
	if not _load_kick_context(owner, ball_position, ball_radius):
		return {}
	if _shot_speed > 0.0:
		var shot_target := _find_shot_target()
		if shot_target != Vector2.INF:
			return {"target": shot_target, "speed": _shot_speed}
	if _pass_speed > 0.0:
		var pass_target := _find_pass_target()
		if pass_target != Vector2.INF:
			return {"target": pass_target, "speed": _pass_speed}
	if _clear_speed > 0.0:
		var clear_target := _find_clear_target()
		if clear_target != Vector2.INF:
			return {"target": clear_target, "speed": _clear_speed}
	return {}


## 在对方球门开口内尝试多个落点；首个线路未被地形、屏障、人物或自己本体阻挡的落点即射门目标。
func _find_shot_target() -> Vector2:
	var attack_goal := _attack_goal_position()
	if (attack_goal.x - _ball_position.x) * _attack_sign() <= 0.0:
		return Vector2.INF
	var usable_half_height := maxf(_goal_half_height - _ball_radius, 0.0)
	if usable_half_height <= 0.0:
		return Vector2.INF
	for fraction in SHOT_ANGLE_FRACTIONS:
		var target := Vector2(
			attack_goal.x, _goal_center_y + usable_half_height * float(fraction))
		if _is_ball_path_clear(_ball_position, target, null):
			return target
	return Vector2.INF


## 选择线路最通畅、尽量向前且落点周围对手较少的同队单位作为传球目标。
func _find_pass_target() -> Vector2:
	var owner: Unit = unit
	if owner == null:
		return Vector2.INF
	var best := Vector2.INF
	var best_score := -INF
	for node in owner.get_tree().get_nodes_in_group(Unit.GROUP_NAME):
		var ally := node as Unit
		if ally == null or ally.team != _team or ally.is_invulnerable() or ally == owner:
			continue
		var target := ally.global_position
		if target.distance_to(_ball_position) <= 0.001:
			continue
		if _aims_at_own_goal(target):
			continue
		if not _is_ball_path_clear(_ball_position, target, ally):
			continue
		var score := _score_pass_target(target)
		if score > best_score:
			best_score = score
			best = target
	return best


## 评估一个可用的传球落点：前进距离、线路空旷度与接球点周围空间。
func _score_pass_target(target: Vector2) -> float:
	var owner: Unit = unit
	var field_width := maxf(_field_bounds.size.x, 1.0)
	var forward := clampf(
		(target.x - _ball_position.x) * _attack_sign() / field_width, -1.0, 1.0)
	var lane_clearance := INF
	var target_space := INF
	if owner != null:
		for node in owner.get_tree().get_nodes_in_group(Unit.GROUP_NAME):
			var opponent := node as Unit
			if opponent == null or opponent.team == _team:
				continue
			lane_clearance = minf(
				lane_clearance,
				_distance_point_to_segment(opponent.global_position, _ball_position, target))
			target_space = minf(target_space, opponent.global_position.distance_to(target))
	var lane_ratio := 1.0 if lane_clearance == INF else clampf(lane_clearance / 64.0, 0.0, 1.0)
	var target_ratio := 1.0 if target_space == INF else clampf(target_space / 64.0, 0.0, 1.0)
	return (
		forward * 1.8
		+ lane_ratio * 0.7
		+ target_ratio * 0.4
		- target.distance_to(_ball_position) / field_width * 0.1
	)


## 没有可用射门与传球目标时的兜底：朝对方半场不同角度寻找线路畅通、远离本方球门的空当。
func _find_clear_target() -> Vector2:
	var attack_axis := Vector2(_attack_sign(), 0.0)
	var probe_length := maxf(_field_bounds.size.x * 0.5, 64.0)
	for angle in CLEAR_ANGLES:
		var target := _clamp_to_field(
			_ball_position + attack_axis.rotated(float(angle)) * probe_length,
			_ball_radius + 2.0)
		if target.distance_to(_ball_position) <= 1.0:
			continue
		if _aims_at_own_goal(target):
			continue
		if _is_ball_path_clear(_ball_position, target, null):
			return target
	return Vector2.INF


## 球的直线线路是否没有地形、屏障、自己本体或其他人物阻挡。
func _is_ball_path_clear(from: Vector2, to: Vector2, ignored_unit: Unit) -> bool:
	var owner: Unit = unit
	if owner == null or from.distance_squared_to(to) <= 0.000001:
		return false
	if not _has_ball_line(from, to):
		return false
	var self_radius := _self_radius + _ball_radius
	if _path_hits_circle(from, to, _self_position, self_radius):
		return false
	for node in owner.get_tree().get_nodes_in_group(Unit.GROUP_NAME):
		var other := node as Unit
		if other == null or other == ignored_unit or other == owner:
			continue
		var blocking_radius := _ball_radius + other.get_body_radius()
		if _path_hits_circle(from, to, other.global_position, blocking_radius):
			return false
	return true


## 球的直线线路是否未被地形、屏障或弹力墙阻挡；目标在球门外时还要求从球门开口内通过。
func _has_ball_line(from: Vector2, to: Vector2) -> bool:
	if _terrain != null and not _terrain.has_clear_line(from, to, true):
		return false
	if _field_bounds.size.x <= 0.0 or _field_bounds.size.y <= 0.0:
		return true
	if _field_bounds.has_point(to):
		return true
	if to.x > _field_bounds.end.x:
		return _ball_goal_exit_clear(from, to, _field_bounds.end.x)
	if to.x < _field_bounds.position.x:
		return _ball_goal_exit_clear(from, to, _field_bounds.position.x)
	return true


## 检查球从 from 飞向场外 to 时，到达边界那一刻是否仍处于球门开口内并给球留出半径。
func _ball_goal_exit_clear(from: Vector2, to: Vector2, side_x: float) -> bool:
	var direction_x := to.x - from.x
	if absf(direction_x) <= 0.001:
		return false
	var edge_x := side_x - signf(direction_x) * _ball_radius
	var scale := (edge_x - from.x) / direction_x
	if scale < 0.0:
		return false
	var y_at_edge := from.y + (to.y - from.y) * scale
	return absf(y_at_edge - _goal_center_y) <= _goal_half_height - _ball_radius


## 把目标点夹在场地内部并预留边距。
func _clamp_to_field(position: Vector2, margin: float) -> Vector2:
	var inner := _field_bounds.grow(-margin)
	if inner.size.x <= 0.0 or inner.size.y <= 0.0:
		return position
	return Vector2(
		clampf(position.x, inner.position.x, inner.end.x),
		clampf(position.y, inner.position.y, inner.end.y))


## 从球到目标点的方向是否会越过本方球门开口。
func _aims_at_own_goal(target: Vector2) -> bool:
	var own_goal := _own_goal_position()
	var direction_to_target := target - _ball_position
	if absf(direction_to_target.x) <= 0.001:
		return false
	var scale := (own_goal.x - _ball_position.x) / direction_to_target.x
	if scale <= 0.0:
		return false
	var y_at_goal := _ball_position.y + direction_to_target.y * scale
	return absf(y_at_goal - own_goal.y) <= _goal_half_height


## 我方进攻方向为右（+1），敌方为左（-1）。
func _attack_sign() -> float:
	return 1.0 if _team == Unit.TEAM_OWN else -1.0


func _attack_goal_position() -> Vector2:
	return _right_goal_position if _team == Unit.TEAM_OWN else _left_goal_position


func _own_goal_position() -> Vector2:
	return _left_goal_position if _team == Unit.TEAM_OWN else _right_goal_position


## 点 p 到线段 a-b 的最短距离。
static func _distance_point_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var segment := b - a
	var length_squared := segment.length_squared()
	if length_squared <= 0.000001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(segment) / length_squared, 0.0, 1.0)
	return p.distance_to(a + segment * t)


## 球从 start 沿线段到 end 是否会进入圆形身体；起点已贴着该身体时不算后续阻挡。
static func _path_hits_circle(start: Vector2, end: Vector2, center: Vector2, radius: float) -> bool:
	if radius <= 0.0 or center.distance_to(start) <= radius:
		return false
	var segment := end - start
	var length_squared := segment.length_squared()
	if length_squared <= 0.000001:
		return false
	var t := clampf((center - start).dot(segment) / length_squared, 0.0, 1.0)
	return center.distance_to(start + segment * t) < radius - 0.0001
