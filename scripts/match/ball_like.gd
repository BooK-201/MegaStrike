class_name BallLike
extends RefCounted

## 球类目标的统一入口：实际球体 Ball 与处于冰冻状态的角色 Unit 都按球的方式被查询、击飞与推动。
## 冰冻角色通过切换球碰撞层进入球类查询；本类只做类型判断与转发，不修改状态。


## 把碰撞体/节点识别为球类目标：Ball，或处于冰冻状态的 Unit；其他返回 null。
static func from_collider(collider: Object) -> Node2D:
	if collider == null:
		return null
	if collider is Ball:
		return collider as Ball
	var unit := collider as Unit
	if unit != null and unit.is_frozen_state():
		return unit
	return null


static func is_ball_like(node: Object) -> bool:
	return from_collider(node) != null


## 球被包裹保护时忽略攻击；冰冻角色作为球时仅无敌状态不可碰。
static func is_attack_protected(target: Node2D) -> bool:
	if target is Ball:
		return (target as Ball).is_attack_protected()
	if target is Unit:
		return (target as Unit).is_invulnerable() or (target as Unit).debug_invulnerable
	return true


## 球类目标的碰撞半径：球取球半径，冰冻角色取体型半径。
static func get_radius(target: Node2D) -> float:
	if target is Ball:
		return (target as Ball).get_radius()
	if target is Unit:
		return (target as Unit).get_body_radius()
	return 0.0


## 球类目标的当前速度。
static func get_velocity(target: Node2D) -> Vector2:
	if target is Ball:
		return (target as Ball).velocity
	if target is Unit:
		return (target as Unit).velocity
	return Vector2.ZERO


## 直接累加球类目标速度；供牵引/排斥等持续“偏移”效果逐帧改变球速使用。
static func add_velocity(target: Node2D, delta_velocity: Vector2) -> void:
	if target is Ball:
		(target as Ball).velocity += delta_velocity
	elif target is Unit:
		(target as Unit).velocity += delta_velocity


## 以攻击方式重定向球类目标；冰冻角色会被赋予球状速度并记录攻击者。
static func redirect(
	target: Node2D, speed: float, direction: Vector2, attacker: Node = null,
	normal_strike: bool = false
) -> void:
	if target is Ball:
		(target as Ball).redirect(speed, direction, attacker, normal_strike)
	elif target is Unit:
		(target as Unit).redirect_as_ball(speed, direction, attacker as Unit, normal_strike)


## 当前场景里全部可被球类攻击影响的目标：未被保护的球 + 冰冻角色。
static func collect(tree: SceneTree) -> Array[Node2D]:
	var targets: Array[Node2D] = []
	if tree == null:
		return targets
	for node in tree.get_nodes_in_group(Ball.GROUP_NAME):
		var ball := node as Ball
		if ball != null and not ball.is_attack_protected():
			targets.append(ball)
	for node in tree.get_nodes_in_group(Unit.GROUP_NAME):
		var unit := node as Unit
		if unit != null and unit.is_frozen_state():
			targets.append(unit)
	return targets
