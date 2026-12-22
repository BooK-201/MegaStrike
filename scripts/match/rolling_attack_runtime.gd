class_name RollingAttackRuntime
extends RefCounted

## 滚动出击的每单位运行时：管理固定方向滚动、接触判定、范围重攻击与命中后摇。
## 只修改所属单位的位置、速度、朝向，并对接触（含撞墙）触发后的周围目标结算一次攻击，
## 命中后在命中点显示攻击范围，并让所属单位进入短暂行动锁定作为后摇。

## 命中可视化颜色：与滚动期间的单位范围提示一致。
const HIT_VISUAL_COLOR := Color(0.95, 0.68, 0.34, 1.0)

var _unit_ref: WeakRef
var unit:
	get:
		return _unit_ref.get_ref() if _unit_ref != null else null

var _remaining := 0.0
var _direction := Vector2.RIGHT
var _speed := 0.0
var _slot := -1
var _damage := 0.0
var _attack_radius := 0.0
var _knockback_speed := 0.0
var _knockback_duration := 0.0
var _recovery_duration := 0.0
var _hit_visual_duration := 0.0


## 由所属 Unit 创建时绑定。
func bind(owner) -> void:
	_unit_ref = weakref(owner)


## 推进滚动：朝锁定方向移动；撞墙、碰到敌人或球都会先停下再结算范围攻击，时间结束则直接停下。
func update(delta: float) -> void:
	var owner = unit
	if owner == null or not is_active():
		return
	_remaining = maxf(_remaining - delta, 0.0)
	var previous_position: Vector2 = owner.global_position
	owner.velocity = _direction * _speed
	owner.move_and_slide()
	var hit_wall: bool = owner.get_slide_collision_count() > 0

	if hit_wall or _has_contact(previous_position, owner.global_position):
		_resolve_impact()
		return
	if _remaining <= 0.0:
		finish()
		return
	owner.queue_redraw()


## 检查本次移动路径是否已碰到可触发攻击的敌方角色、敌方炮台或球。
func _has_contact(from_position: Vector2, to_position: Vector2) -> bool:
	var owner = unit
	if owner == null or not owner.is_inside_tree():
		return false

	for node in owner.get_tree().get_nodes_in_group(Unit.GROUP_NAME):
		var target := node as Unit
		if target == null or target == owner or target.team == owner.team or target.is_invulnerable():
			continue
		var contact_radius: float = owner.get_body_radius() + target.get_body_radius()
		if _segment_distance(target.global_position, from_position, to_position) <= contact_radius:
			return true

	for node in owner.get_tree().get_nodes_in_group(SkillTurret.GROUP_NAME):
		var turret := node as SkillTurret
		if turret == null or turret.team == owner.team or not turret.is_alive():
			continue
		var contact_radius: float = owner.get_body_radius() + turret.get_body_radius()
		if _segment_distance(turret.global_position, from_position, to_position) <= contact_radius:
			return true

	for node in owner.get_tree().get_nodes_in_group(Ball.GROUP_NAME):
		var ball := node as Ball
		if ball == null or ball.is_attack_protected():
			continue
		var contact_radius: float = owner.get_body_radius() + ball.get_radius()
		if _segment_distance(ball.global_position, from_position, to_position) <= contact_radius:
			return true
	return false


## 接触目标或撞墙后立即停下，对周围一圈的敌方角色、敌方炮台结算重攻击，并把范围内的球直接停住；
## 随后显示攻击范围并进入命中后摇。
func _resolve_impact() -> void:
	var owner = unit
	if owner == null or not owner.is_inside_tree():
		finish()
		return
	var center: Vector2 = owner.global_position
	var fallback_direction := _direction
	var attack_radius := _attack_radius
	var damage := _damage
	var knockback_speed := _knockback_speed
	var knockback_duration := _knockback_duration
	var slot := _slot
	var recovery_duration := _recovery_duration
	var hit_visual_duration := _hit_visual_duration
	finish()

	for node in owner.get_tree().get_nodes_in_group(Unit.GROUP_NAME):
		var target := node as Unit
		if target == null or target == owner or target.team == owner.team or target.is_invulnerable():
			continue
		var offset: Vector2 = target.global_position - center
		if offset.length() > attack_radius + target.get_body_radius():
			continue
		var knockback_direction := offset.normalized() if not offset.is_zero_approx() else fallback_direction
		target.take_heavy_hit(
			damage, knockback_direction, knockback_speed, knockback_duration, owner)

	for node in owner.get_tree().get_nodes_in_group(SkillTurret.GROUP_NAME):
		var turret := node as SkillTurret
		if turret == null or turret.team == owner.team or not turret.is_alive():
			continue
		var offset: Vector2 = turret.global_position - center
		if offset.length() > attack_radius + turret.get_body_radius():
			continue
		var knockback_direction := offset.normalized() if not offset.is_zero_approx() else fallback_direction
		turret.take_heavy_hit(
			damage, knockback_direction, knockback_speed, knockback_duration)

	for node in owner.get_tree().get_nodes_in_group(Ball.GROUP_NAME):
		var ball := node as Ball
		if ball == null or ball.is_attack_protected():
			continue
		if ball.global_position.distance_to(center) > attack_radius + ball.get_radius():
			continue
		# redirect() 的速度为零时直接停球；仍记为施放者命中球，不按重攻击的球速击飞。
		ball.redirect(0.0, Vector2.ZERO, owner)

	_spawn_hit_visual(owner, center, attack_radius, hit_visual_duration, slot)
	_start_recovery(owner, slot, recovery_duration)


## 在命中点显示本次范围攻击的圆形范围；仅表现，不参与判定。
func _spawn_hit_visual(owner: Unit, center: Vector2, radius: float, duration: float, slot: int) -> void:
	if duration <= 0.0 or radius <= 0.0:
		return
	var field := owner.get_parent()
	if field == null:
		return
	var visual := SkillAreaVisual.new()
	visual.owner_unit = owner
	visual.source_slot = slot
	visual.radius = radius
	visual.duration = duration
	visual.color = HIT_VISUAL_COLOR
	field.add_child(visual)
	visual.global_position = center


## 命中后摇：以行动锁定冻结所属单位，计时结束后解锁；被击退、眩晕或重新释放时会提前失效。
func _start_recovery(owner: Unit, slot: int, duration: float) -> void:
	if duration <= 0.0:
		return
	var token := owner.begin_skill_action(slot)
	if token <= 0:
		return
	var tree := owner.get_tree()
	if tree == null:
		owner.end_skill_action(token)
		return
	await tree.create_timer(duration).timeout
	if is_instance_valid(owner) and owner.is_skill_action_active(token):
		owner.end_skill_action(token)


## 点到移动线段的最近距离；用于检测低速滚动时走过的接触路径。
func _segment_distance(point: Vector2, from_position: Vector2, to_position: Vector2) -> float:
	var segment := to_position - from_position
	var length_squared := segment.length_squared()
	if length_squared <= 0.000001:
		return point.distance_to(to_position)
	var weight := clampf((point - from_position).dot(segment) / length_squared, 0.0, 1.0)
	return point.distance_to(from_position + segment * weight)


## 开始一次固定方向的滚动；启动前会清除跳跃、飞踢、冲撞与其他突进状态。
func start(
	direction: Vector2,
	speed: float,
	duration: float,
	damage: float,
	attack_radius: float,
	knockback_speed: float,
	knockback_duration: float,
	recovery_duration: float = 0.0,
	hit_visual_duration: float = 0.0,
	skill_slot: int = -1
) -> bool:
	var owner = unit
	if owner == null or direction.is_zero_approx() or speed <= 0.0 or duration <= 0.0:
		return false

	owner._settle_jump_at_landing()
	owner._finish_fly_kick()
	owner._finish_dash()
	owner._finish_rocket_charge()
	finish()
	owner._cancel_skill_action()
	owner._knockback_start_velocity = Vector2.ZERO
	owner._knockback_velocity = Vector2.ZERO
	owner._knockback_duration = 0.0
	owner._knockback_remaining = 0.0

	_direction = direction.normalized()
	_speed = speed
	_remaining = duration
	_slot = skill_slot
	_damage = maxf(damage, 0.0)
	_attack_radius = maxf(attack_radius, 0.0)
	_knockback_speed = maxf(knockback_speed, 0.0)
	_knockback_duration = maxf(knockback_duration, 0.0)
	_recovery_duration = maxf(recovery_duration, 0.0)
	_hit_visual_duration = maxf(hit_visual_duration, 0.0)
	owner.move_direction = Vector2.ZERO
	owner.facing = _direction
	owner.velocity = _direction * speed
	owner.queue_redraw()
	return true


## 结束滚动并停止位移；被击退、重新开球或调试替换时也会调用。命中后摇由行动锁定单独管理。
func finish() -> void:
	_remaining = 0.0
	_speed = 0.0
	_slot = -1
	_damage = 0.0
	_attack_radius = 0.0
	_knockback_speed = 0.0
	_knockback_duration = 0.0
	_recovery_duration = 0.0
	_hit_visual_duration = 0.0
	var owner = unit
	if owner != null:
		owner.velocity = Vector2.ZERO
		owner.queue_redraw()


## 调试替换技能栏位时取消来自该栏位的滚动。
func finish_for_slot(skill_slot: int) -> bool:
	if not is_active() or _slot != skill_slot:
		return false
	finish()
	return true


## 是否正在滚动出击。
func is_active() -> bool:
	return _remaining > 0.0


## 本次接触触发时生效的范围攻击半径。
func get_attack_radius() -> float:
	return _attack_radius


## 当前滚动方向；未滚动时返回单位朝向。
func get_direction() -> Vector2:
	if is_active():
		return _direction
	return unit.facing if unit != null else Vector2.RIGHT
