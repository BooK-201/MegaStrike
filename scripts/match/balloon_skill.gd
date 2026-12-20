class_name BalloonSkill
extends Skill

## 礼花气球：朝瞄准方向放出一只缓慢飘行的气球召唤物，只在墙上反弹，可越过屏障，会被弹力墙加速。
## 气球随时间变大，自然到时爆炸；爆炸范围等于当前气球大小，越大伤害越高；不伤害队友。
## 作为召唤物拥有可被攻击的生命值并随时间衰减；生命值归零时提前消失，不触发爆炸。

@export_group("礼花气球")
## 气球飘行速度、自然爆炸前的存在时间与碰撞半径增长区间。
@export var flight_speed: float = 95.0
@export var lifetime: float = 3.2
@export var start_radius: float = 10.0
@export var max_radius: float = 30.0
## 爆炸伤害随气球长大幅度线性增长：刚放出时为 start_damage，最大时接近 max_damage。
@export var start_damage: float = 12.0
@export var max_damage: float = 28.0
## 爆炸命中敌人的轻攻击击退参数，以及命中球时沿远离爆心方向的击球速度。
@export var knockback_speed: float = 180.0
@export var knockback_duration: float = 0.2
@export var ball_kick_speed: float = 220.0
## 撞到弹力墙反射后增加的固定速度。
@export var bounce_wall_speed_bonus: float = 60.0

@export_group("礼花气球召唤物")
## 气球召唤物的生命上限与每秒自然生命衰减。
@export var max_health: float = 55.0
@export var health_decay_per_second: float = 10.0


func activate(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null or lifetime <= 0.0 or flight_speed <= 0.0 or max_health <= 0.0:
		return false
	var launch_direction := direction.normalized() if not direction.is_zero_approx() else unit.facing.normalized()
	if launch_direction.is_zero_approx():
		return false
	var field := unit.get_parent()
	if field == null:
		return false
	var balloon := SkillBalloon.new()
	balloon.name = "SkillBalloon"
	balloon.owner_unit = unit
	balloon.source_slot = slot
	balloon.team = unit.team
	balloon.body_color = unit.get_body_color()
	balloon.direction = launch_direction
	balloon.speed = maxf(flight_speed, 0.0)
	balloon.lifetime = maxf(lifetime, 0.0)
	balloon.start_radius = maxf(start_radius, 1.0)
	balloon.max_radius = maxf(max_radius, balloon.start_radius)
	balloon.start_damage = maxf(start_damage, 0.0)
	balloon.max_damage = maxf(max_damage, balloon.start_damage)
	balloon.knockback_speed = maxf(knockback_speed, 0.0)
	balloon.knockback_duration = maxf(knockback_duration, 0.0)
	balloon.ball_kick_speed = maxf(ball_kick_speed, 0.0)
	balloon.bounce_wall_speed_bonus = maxf(bounce_wall_speed_bonus, 0.0)
	balloon.max_health = maxf(max_health, 1.0)
	balloon.health_decay_per_second = maxf(health_decay_per_second, 0.0)
	# 召唤物碰撞体需要在入树前存在，供生命值以外的普通攻击与技能按层 4 命中。
	var shape := CircleShape2D.new()
	shape.radius = balloon.start_radius
	var shape_node := CollisionShape2D.new()
	shape_node.name = "CollisionShape2D"
	shape_node.shape = shape
	balloon.add_child(shape_node)
	field.add_child(balloon)
	# 贴墙释放时从施放者周围寻找不压墙的位置，避免出生就卡进墙体。
	balloon.place_at_safe_spawn(unit.global_position, launch_direction, unit.get_body_radius())
	if unit != null and is_instance_valid(unit):
		unit.register_turret(balloon)
	unit.start_skill_cooldown(slot, cooldown)
	return true
