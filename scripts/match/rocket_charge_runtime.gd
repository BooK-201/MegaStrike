class_name RocketChargeRuntime
extends RefCounted

## 火箭冲撞的每单位运行时：管理前摇后的冲撞、惯性减速、撞墙与顶人状态。
## 只修改所属单位及其被顶住目标的位置/速度，不读取输入、不参与 AI 决策。

var _unit_ref: WeakRef
var unit:
	get:
		return _unit_ref.get_ref() if _unit_ref != null else null

var _remaining := 0.0
var _direction := Vector2.RIGHT
var _speed := 0.0
var _current_speed := 0.0
var _elapsed := 0.0
var _acceleration_time := 0.0
var _stop_time := 0.0
var _stopping := false
var _stop_speed := 0.0
var _stop_deceleration := 0.0
var _wall_slam_damage := 0.0
var _stop_knockback_duration := 0.0
var _stop_knockback_speed := 0.0
var _wall_slam_stun_duration := 0.0
var _wall_slam_knockback_speed := 0.0
var _wall_slam_knockback_duration := 0.0
var _capture_scale := 1.0
var _carried_unit = null
var _carried_by = null
## 本次冲撞已突破球门：继续顶着当前目标冲出，出界后不再用场地内可站立范围拦截。
var _breaking_through_goal := false

## 当前冲撞来源的技能栏位；未冲撞时为 -1。
var slot := -1


## 由所属 Unit 创建时绑定。
func bind(owner) -> void:
	_unit_ref = weakref(owner)


## 逐物理帧推进冲撞或惯性减速；与 Unit 的其他位移状态互斥使用。
func update(delta: float) -> void:
	var owner = unit
	if owner == null:
		return
	if _stopping:
		_stop_speed = maxf(_stop_speed - maxf(_stop_deceleration, 0.0) * delta, 0.0)
		owner.velocity = _direction * _stop_speed
		owner.move_and_slide()
		var inertia_hit_wall: bool = owner.get_slide_collision_count() > 0
		if inertia_hit_wall:
			owner.rocket_charge_wall_hit.emit(owner, false)
		if _stop_speed <= 0.0 or inertia_hit_wall:
			finish()
		return

	_elapsed += delta
	_remaining = maxf(_remaining - delta, 0.0)
	var speed_ratio := 1.0
	if _acceleration_time > 0.0:
		speed_ratio = clampf(_elapsed / _acceleration_time, 0.0, 1.0)
	_current_speed = _speed * speed_ratio
	var previous_position: Vector2 = owner.global_position
	owner.velocity = _direction * _current_speed
	owner.move_and_slide()
	var hit_wall: bool = owner.get_slide_collision_count() > 0
	if _carried_unit != null:
		if _update_carry():
			return
		if hit_wall:
			owner.rocket_charge_wall_hit.emit(owner, true)
			finish()
			return
	else:
		if hit_wall:
			owner.rocket_charge_wall_hit.emit(owner, false)
			finish()
			return
		if is_full_speed():
			var target = _find_first_target(previous_position, owner.global_position)
			if target != null:
				_capture_target(target)
				if not is_active():
					return
	if _remaining <= 0.0:
		start_deceleration()


## 冲锋自然结束或主动停止时开始惯性减速；减速度由技能参数与初始冲锋速度换算。
## 手动停止传入 deal_carry_knockback 为真时，顶着目标会解除顶撞并对其施加击退：
## 击退初速度取技能击退公式算出的值，不造成伤害。
func start_deceleration(deal_carry_knockback: bool = false) -> void:
	if not is_active() or _stopping:
		return
	_stopping = true
	_remaining = 0.0
	var carried_target = _carried_unit
	_release_carry()
	_breaking_through_goal = false
	if deal_carry_knockback and carried_target != null and is_instance_valid(carried_target):
		carried_target.apply_knockback(_direction, _stop_knockback_speed, _stop_knockback_duration)
	_stop_speed = _current_speed
	if _stop_time > 0.0:
		_stop_deceleration = _stop_speed / _stop_time
	else:
		_stop_deceleration = _stop_speed + 1.0


## 开始一段固定方向的火箭冲撞；启动前清除跳跃、飞踢、击退与其他冲刺状态。
func start(
	direction: Vector2,
	speed: float,
	duration: float,
	stop_time: float,
	skill_slot: int = -1,
	acceleration_time: float = 0.0,
	wall_slam_damage: float = 0.0,
	capture_area_scale: float = 1.0,
	stop_knockback_duration: float = 0.3,
	stop_knockback_speed: float = 0.0,
	wall_slam_stun_duration: float = 0.0,
	wall_slam_knockback_speed: float = 0.0,
	wall_slam_knockback_duration: float = 0.0
) -> bool:
	var owner = unit
	if owner == null or direction.is_zero_approx() or speed <= 0.0 or duration <= 0.0:
		return false

	owner._settle_jump_at_landing()
	owner._finish_fly_kick()
	owner._finish_dash()
	finish()
	_carried_by = null
	_breaking_through_goal = false
	owner._cancel_skill_action()
	owner._knockback_start_velocity = Vector2.ZERO
	owner._knockback_velocity = Vector2.ZERO
	owner._knockback_duration = 0.0
	owner._knockback_remaining = 0.0

	_direction = direction.normalized()
	_speed = speed
	_remaining = duration
	_acceleration_time = clampf(acceleration_time, 0.0, duration)
	_elapsed = 0.0
	_current_speed = 0.0 if _acceleration_time > 0.0 else speed
	_stop_time = maxf(stop_time, 0.0)
	slot = skill_slot
	_stopping = false
	_stop_speed = 0.0
	_stop_deceleration = 0.0
	_wall_slam_damage = maxf(wall_slam_damage, 0.0)
	_stop_knockback_duration = maxf(stop_knockback_duration, 0.0)
	_stop_knockback_speed = maxf(stop_knockback_speed, 0.0)
	_wall_slam_stun_duration = maxf(wall_slam_stun_duration, 0.0)
	_wall_slam_knockback_speed = maxf(wall_slam_knockback_speed, 0.0)
	_wall_slam_knockback_duration = maxf(wall_slam_knockback_duration, 0.0)
	_capture_scale = maxf(capture_area_scale, 0.01)
	owner.move_direction = Vector2.ZERO
	owner.facing = _direction
	owner.velocity = _direction * _current_speed
	owner.queue_redraw()
	return true


## 主动停止火箭冲撞：保留当前方向并进入快速惯性减速；未在冲撞时返回 false。
## 顶着目标时解除顶撞并对目标施加一次方向沿冲撞、初速取技能击退公式的击退，不造成伤害。
func request_stop() -> bool:
	if not is_active() or _stopping:
		return false
	start_deceleration(true)
	return true


## 结束火箭冲撞与惯性状态，放开顶住的目标并立即停止位移。
func finish() -> void:
	var owner = unit
	if owner == null:
		return
	var was_decelerating := is_decelerating()
	_release_carry()
	_remaining = 0.0
	_speed = 0.0
	_current_speed = 0.0
	_elapsed = 0.0
	_acceleration_time = 0.0
	_stop_time = 0.0
	slot = -1
	_stopping = false
	_stop_speed = 0.0
	_stop_deceleration = 0.0
	_wall_slam_damage = 0.0
	_stop_knockback_duration = 0.0
	_stop_knockback_speed = 0.0
	_wall_slam_stun_duration = 0.0
	_wall_slam_knockback_speed = 0.0
	_wall_slam_knockback_duration = 0.0
	_capture_scale = 1.0
	_breaking_through_goal = false
	owner.velocity = Vector2.ZERO
	owner.queue_redraw()
	if was_decelerating:
		owner.rocket_charge_deceleration_finished.emit()
		owner._finish_pending_hold_release()


## 是否正在火箭冲撞（不含惯性减速阶段）。
func is_charging() -> bool:
	return _remaining > 0.0 and not _stopping


## 是否已经完成逐渐加速、处于可以撞人带人移动的全速阶段。
func is_full_speed() -> bool:
	return is_charging() and _elapsed + 0.00001 >= _acceleration_time


## 是否处于火箭冲撞或其后惯性减速阶段。
func is_active() -> bool:
	return _remaining > 0.0 or _stopping


## 是否正处于惯性减速阶段。
func is_decelerating() -> bool:
	return _stopping


## 火箭冲撞的固定方向；未冲撞时返回最近朝向。
func get_direction() -> Vector2:
	if is_active():
		return _direction
	return unit.facing if unit != null else Vector2.RIGHT


## 火箭冲撞的撞人判定矩形（以自身中心与朝向为基准的局部坐标）：从中心向前，宽与长均随体型半径缩放。
func get_capture_rect() -> Rect2:
	var half_size: float = unit.get_body_radius() * _capture_scale
	return Rect2(0.0, -half_size, half_size * 2.0, half_size * 2.0)


## 火箭冲撞技能的前摇（含等待减速的衔接阶段）是否正在进行；该阶段同样不会被攻击击退打断。
func is_windup_active() -> bool:
	var owner = unit
	if owner == null or not owner._skill_action.has_action_lock():
		return false
	var lock_slot: int = owner._skill_action.get_action_lock_slot()
	if lock_slot < 0 or lock_slot >= owner.get_skill_slot_count():
		return false
	return owner.get_skill(lock_slot) is RocketChargeSkill


## 是否已经在火箭冲撞中顶住了一个有效目标。
func is_carrying() -> bool:
	return _carried_unit != null and is_instance_valid(_carried_unit)


## 全速撞人阶段开始时的预计位置；加速阶段会先走完剩余加速距离，供 AI 判断能否撞到人。
func get_capture_start_position() -> Vector2:
	var owner = unit
	if owner == null or not is_charging():
		return owner.global_position if owner != null else Vector2.ZERO
	var ramp_remaining := maxf(_acceleration_time - _elapsed, 0.0)
	if ramp_remaining <= 0.0:
		return owner.global_position
	var ramp_distance := 0.5 * (_current_speed + _speed) * ramp_remaining
	return owner.global_position + _direction * ramp_distance


## 从全速撞人阶段开始后还剩多少可撞人的全速路程；供 AI 判断能否撞到人。
func get_capture_remaining_distance() -> float:
	if not is_charging():
		return 0.0
	var ramp_remaining := maxf(_acceleration_time - _elapsed, 0.0)
	var full_speed_time := maxf(_remaining - ramp_remaining, 0.0)
	return _speed * full_speed_time


## 是否正被其他单位的火箭冲撞顶在面前强制移动。
func is_carried() -> bool:
	if _carried_by != null and not is_instance_valid(_carried_by):
		_carried_by = null
	return _carried_by != null


## 被火箭冲撞捕获：打断自身位移与前摇，进入无法主动行动的状态，位置由冲撞者逐帧设置。
func begin_carry(carrier) -> bool:
	var owner = unit
	if owner == null or carrier == null or carrier == owner or owner.is_invulnerable() or is_carried():
		return false
	owner._finish_jump()
	owner._finish_fly_kick()
	owner._finish_dash()
	finish()
	owner._cancel_skill_action()
	owner._knockback_start_velocity = Vector2.ZERO
	owner._knockback_velocity = Vector2.ZERO
	owner._knockback_duration = 0.0
	owner._knockback_remaining = 0.0
	_carried_by = carrier
	owner.move_direction = Vector2.ZERO
	owner.velocity = Vector2.ZERO
	owner.facing = carrier.get_rocket_charge_direction()
	owner.queue_redraw()
	return true


## 由冲撞者在结束、撞墙或取消顶撞时调用；只解除自己的捕获关系。
func release_carry(carrier) -> void:
	if _carried_by != carrier:
		return
	_carried_by = null
	var owner = unit
	if owner != null:
		owner.velocity = Vector2.ZERO
		owner.queue_redraw()


## 清除“被谁顶着”的关系；用于重新开球和开始新冲撞。
func clear_carrier() -> void:
	_carried_by = null


## 放开当前被本次冲撞顶住的目标；目标恢复主动行动，不受到额外效果。
func _release_carry() -> void:
	var target = _carried_unit
	_carried_unit = null
	if target != null and is_instance_valid(target):
		target.release_rocket_carry(unit)


## 找出本次位移扫过路径上最先碰到的可捕获敌方角色；跳过队友与跳跃空中角色。
func _find_first_target(from_position: Vector2, to_position: Vector2):
	var owner = unit
	if owner == null or not owner.is_inside_tree():
		return null
	var motion := to_position - from_position
	var moved_forward := maxf(motion.dot(_direction), 0.0)
	var capture_rect := get_capture_rect()
	var forward_extent := moved_forward + capture_rect.end.x
	var half_width := capture_rect.size.y * 0.5
	var side := _direction.orthogonal()
	var best = null
	var best_entry := INF
	for node in owner.get_tree().get_nodes_in_group(&"units"):
		var target = node
		if target == null or target == owner or target.team == owner.team:
			continue
		if target.is_invulnerable() or target.is_rocket_carried():
			continue
		var offset: Vector2 = target.global_position - from_position
		var forward := offset.dot(_direction)
		var lateral := offset.dot(side)
		var target_radius: float = target.get_body_radius()
		var nearest := Vector2(
			clampf(forward, capture_rect.position.x, forward_extent),
			clampf(lateral, -half_width, half_width))
		if nearest.distance_squared_to(Vector2(forward, lateral)) > target_radius * target_radius:
			continue
		var entry := forward - target_radius
		if entry < best_entry:
			best = target
			best_entry = entry
	return best


## 捕获第一个目标并立刻更新到面前；若目标正面贴墙则直接结算撞墙。
func _capture_target(target) -> void:
	if target == null or not target.begin_rocket_carry(unit):
		return
	_carried_unit = target
	_update_carry()


## 把顶住的目标放到角色正前方并随冲撞移动；目标前方被墙挡住时返回 true 并结算撞墙伤害。
## 已经破门续冲时忽略场地内的可站立边界，让目标继续被顶在面前一起冲出球门。
func _update_carry() -> bool:
	var owner = unit
	var target = _carried_unit
	if target == null or not is_instance_valid(target):
		_carried_unit = null
		return false
	var carry_offset: float = owner.get_body_radius() + target.get_body_radius() + 1.0
	var target_position: Vector2 = owner.global_position + _direction * carry_offset
	if (
		not _breaking_through_goal
		and owner.terrain_map != null
		and not owner.terrain_map.is_standable_circle(target_position, target.get_body_radius())
	):
		_slam_carry(_find_goal_at_position(target_position, target.get_body_radius()))
		return true
	target.global_position = target_position
	target.velocity = Vector2.ZERO
	return false


## 返回与给定位移落点相叠的球门；用于区分本轮撞墙与撞门。
func _find_goal_at_position(position: Vector2, radius: float) -> Goal:
	var owner = unit
	if owner == null or not owner.is_inside_tree():
		return null
	var world: World2D = owner.get_world_2d()
	if world == null:
		return null
	var circle := CircleShape2D.new()
	circle.radius = maxf(radius, 0.0)
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = circle
	query.transform = Transform2D(0.0, position)
	query.collision_mask = 1
	query.collide_with_bodies = true
	query.collide_with_areas = false
	for result in world.direct_space_state.intersect_shape(query, 8):
		var collider = result.get("collider")
		if collider is Goal:
			return collider
	return null


## 目标被撞到墙上或球门上：照常结算撞墙信号、目标伤害与眩晕。
## 球门因此归零时保持顶撞与冲撞状态，带着目标继续冲出；否则解除顶撞并立即结束冲撞。
func _slam_carry(goal: Goal = null) -> void:
	var owner = unit
	var target = _carried_unit
	var damage := _wall_slam_damage
	var stun_duration := _wall_slam_stun_duration
	var knockback_speed := _wall_slam_knockback_speed
	var knockback_duration := _wall_slam_knockback_duration
	var knockback_direction := -_direction
	if target == null or not is_instance_valid(target):
		finish()
		return
	var broke_goal := false
	if goal != null and is_instance_valid(goal):
		broke_goal = goal.take_hit(false, owner)
	if not broke_goal:
		finish()
	owner.rocket_charge_wall_hit.emit(owner, true)
	if damage > 0.0:
		# 撞墙/撞门伤害是轻攻击：只有目标没有生命值或被这一下打到 0 时才击退，方向离开墙面。
		target.take_light_hit(
			damage, knockback_direction, knockback_speed, knockback_duration, owner)
	if stun_duration > 0.0:
		target.apply_stun(stun_duration)
	if broke_goal:
		_breaking_through_goal = true
