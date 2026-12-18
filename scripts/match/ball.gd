class_name Ball
extends CharacterBody2D

## 球场上的球。
## 行为：按固定减速度减速；撞墙或球门沿法线完全反弹（不损失速度）。
## 撞到球门时通知球门扣血。
## 对外接口：redirect() 供调试指令或其他物体重定向球；respawn() 回到重生点。

## 每物理帧最多处理的连续碰撞次数，避免墙角处死循环。
const MAX_COLLISIONS_PER_FRAME := 4

## 球被一次攻击重定向时发出；attacker 为攻击者，可能为空（调试或其他非攻击重定向）。
signal attacked(attacker: Node)

## 固定减速度，单位：像素/秒²。
@export var deceleration: float = 25.0

## 撞到弹力墙并完成反射后，在球速上增加的固定速度，单位：像素/秒。
@export var bounce_wall_speed_bonus: float = 50.0

## 当前重生点；由 BallSpawn 在生成球后绑定。
var spawn_point: Node2D

@onready var body_shape: CollisionShape2D = $CollisionShape2D


func _physics_process(delta: float) -> void:
	_slow_down(delta)
	if velocity.is_zero_approx():
		return
	_move_and_bounce(delta)


## 按固定减速度降低速度，速度降到 0 时停住。
func _slow_down(delta: float) -> void:
	var speed := velocity.length()
	if speed <= 0.0:
		velocity = Vector2.ZERO
		return

	speed = maxf(speed - deceleration * delta, 0.0)
	if speed <= 0.0:
		velocity = Vector2.ZERO
	else:
		velocity = velocity.normalized() * speed


## 移动并按碰撞法线反弹；remainder 继续参与本帧剩余位移。
func _move_and_bounce(delta: float) -> void:
	var motion := velocity * delta
	for _collision_index in range(MAX_COLLISIONS_PER_FRAME):
		var collision := move_and_collide(motion)
		if collision == null:
			return

		var collider := collision.get_collider()
		if collider is Goal:
			# 击破球门的那一下：球门暂时不再阻挡，球保持速度继续前进，不反弹。
			if (collider as Goal).take_hit():
				return

		var normal := collision.get_normal()
		velocity = velocity.bounce(normal)
		motion = collision.get_remainder().bounce(normal)
		if _is_bounce_wall(collider):
			_apply_bounce_wall_bonus()


## 碰撞体是否属于弹力墙（只影响球的碰撞层）；由 MapTerrain 在弹力墙碰撞体上标记。
func _is_bounce_wall(collider: Object) -> bool:
	return collider != null and collider.has_meta("bounce_wall") and bool(collider.get_meta("bounce_wall"))


## 反射后按固定值增加球速，方向保持反射后的方向。
func _apply_bounce_wall_bonus() -> void:
	var speed := velocity.length()
	if speed <= 0.0:
		return
	velocity = velocity.normalized() * (speed + maxf(bounce_wall_speed_bonus, 0.0))


## 重定向球：速度设为 speed，方向设为 direction。
## speed <= 0 或 direction 为零向量时停球。
## 传入 attacker 时发出 attacked 信号，供球场结算攻击命中球的经验（D-070）。
func redirect(speed: float, direction: Vector2, attacker: Node = null) -> void:
	if speed <= 0.0 or direction.is_zero_approx():
		velocity = Vector2.ZERO
	else:
		velocity = direction.normalized() * speed

	if attacker != null and is_instance_valid(attacker):
		attacked.emit(attacker)


## 当前碰撞半径；供 AI 判断有效击打距离。
func get_radius() -> float:
	var circle := body_shape.shape as CircleShape2D
	return circle.radius if circle != null else 0.0


## 由球重生点绑定重生位置。
func set_spawn_point(point: Node2D) -> void:
	spawn_point = point


## 回到重生点并清空速度；未配置重生点时只清空速度。
func respawn() -> void:
	velocity = Vector2.ZERO
	if is_instance_valid(spawn_point):
		global_position = spawn_point.global_position
