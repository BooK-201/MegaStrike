class_name FlyKickRuntime
extends RefCounted

## 飞踢冲刺的每单位运行时：管理固定方向位移、矩形命中区域的逐目标记录与撞墙/超时结束。
## 只修改所属单位的位置、速度与朝向，并对命中的球、敌方角色与敌方炮台结算一次攻击。

var _unit_ref: WeakRef
var unit:
	get:
		return _unit_ref.get_ref() if _unit_ref != null else null

var _remaining := 0.0
var _velocity := Vector2.ZERO
var _direction := Vector2.RIGHT
var _start_position := Vector2.ZERO
var _slot := -1
var _damage := 0.0
var _knockback_speed := 0.0
var _knockback_duration := 0.0
var _ball_kick_speed := 0.0
var _hit_radius_padding := 0.0
var _hit_ids: Dictionary = {}


## 由所属 Unit 创建时绑定。
func bind(owner) -> void:
	_unit_ref = weakref(owner)


## 推进飞踢冲刺：沿固定方向移动并逐帧结算命中；撞墙或时间结束后停止。
func update(delta: float) -> void:
	var owner = unit
	if owner == null or not is_active():
		return
	_remaining -= delta
	owner.velocity = _velocity
	owner.move_and_slide()
	_apply_hits()
	var hit_wall: bool = owner.get_slide_collision_count() > 0
	if _remaining <= 0.0 or hit_wall:
		finish()
		owner.velocity = Vector2.ZERO
	owner.queue_redraw()


## 对飞踢已覆盖的矩形命中区域内尚未命中的球与敌方目标各施加一次攻击；队友与跳跃空中角色不受影响。
func _apply_hits() -> void:
	var owner = unit
	var world: World2D = owner.get_world_2d()
	if world == null:
		return
	var travel := maxf((owner.global_position - _start_position).dot(_direction), 0.0)
	if travel <= 0.0:
		return
	var half_width: float = owner.get_body_radius() + _hit_radius_padding
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(travel, half_width * 2.0)
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = rectangle
	query.transform = Transform2D(
		_direction.angle(), _start_position + _direction * (travel * 0.5))
	query.collision_mask = 2 | 4
	query.collide_with_bodies = true
	var excluded: Array[RID] = [owner.get_rid()]
	query.exclude = excluded

	for result in world.direct_space_state.intersect_shape(query, 32):
		var body: Object = result.get("collider")
		if body == null or body == owner:
			continue
		var target_id := body.get_instance_id()
		if _hit_ids.has(target_id):
			continue

		if body is Ball:
			_hit_ids[target_id] = true
			(body as Ball).redirect(_ball_kick_speed, _direction, owner)
			continue

		if owner._is_enemy_turret(body):
			_hit_ids[target_id] = true
			body.call(
				"take_heavy_hit", _damage, _direction,
				_knockback_speed, _knockback_duration)
			continue

		var target = body
		if target == null or target.team == owner.team or target.is_invulnerable():
			continue
		_hit_ids[target_id] = true
		target.take_heavy_hit(
			_damage, _direction, _knockback_speed, _knockback_duration, owner)


## 结束飞踢冲刺并清理命中记录；由正常结束、被重攻击打断或重新开球调用。
func finish() -> void:
	_remaining = 0.0
	_velocity = Vector2.ZERO
	_slot = -1
	_hit_ids.clear()
	if unit != null:
		unit.queue_redraw()


## 调试替换技能栏位时取消来自该栏位的飞踢。
func finish_for_slot(skill_slot: int) -> bool:
	if not is_active() or _slot != skill_slot:
		return false
	finish()
	return true


## 是否处于飞踢冲刺中。
func is_active() -> bool:
	return _remaining > 0.0


## 本次飞踢的起点、冲刺方向、命中矩形半宽附加量与来源栏位；供占位表现与调试替换读取。
func get_start_position() -> Vector2:
	return _start_position


func get_direction() -> Vector2:
	return _direction


func get_hit_radius_padding() -> float:
	return _hit_radius_padding


## 开始一次飞踢冲刺：沿指定方向快速移动，途中对碰到的球与敌方目标各攻击一次。
func start(
	direction: Vector2,
	speed: float,
	duration: float,
	damage: float,
	knockback_speed: float,
	knockback_duration: float,
	ball_kick_speed: float,
	hit_radius_padding: float,
	skill_slot: int = -1
) -> bool:
	var owner = unit
	if owner == null or direction.is_zero_approx() or speed <= 0.0 or duration <= 0.0:
		return false

	owner._settle_jump_at_landing()
	finish()
	owner._finish_dash()
	owner._finish_rocket_charge()
	owner._cancel_skill_action()
	owner._knockback_start_velocity = Vector2.ZERO
	owner._knockback_velocity = Vector2.ZERO
	owner._knockback_duration = 0.0
	owner._knockback_remaining = 0.0

	var kick_direction := direction.normalized()
	_direction = kick_direction
	_start_position = owner.global_position
	_velocity = kick_direction * speed
	_remaining = duration
	_slot = skill_slot
	_damage = maxf(damage, 0.0)
	_knockback_speed = maxf(knockback_speed, 0.0)
	_knockback_duration = maxf(knockback_duration, 0.0)
	_ball_kick_speed = maxf(ball_kick_speed, 0.0)
	_hit_radius_padding = maxf(hit_radius_padding, 0.0)
	_hit_ids.clear()
	owner.move_direction = Vector2.ZERO
	owner.facing = kick_direction
	owner.queue_redraw()
	return true
