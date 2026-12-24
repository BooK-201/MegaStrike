class_name SkillTurret
extends StaticBody2D

## 召唤炮台：部署后先完成一段启动时间，启动期间不索敌、不转动、不射击；
## 启动完成后持续向范围内最近的敌方单位或球转向并发射慢速射弹（轻攻击）。
## 炮台有独立生命值与头顶血条，生命值随时间衰减，也会被角色普通击打与其他技能攻击命中。
## 重新开球或调试切换来源技能栏位时，由球场/单位通过 dismiss() 清理。

## 炮台分组；范围技能与 AI 可通过该分组找到可攻击的炮台。
const GROUP_NAME: StringName = &"turrets"
## 临时技能效果分组；重新开球时由球场统一清理。
const EFFECT_GROUP_NAME: StringName = &"skill_effects"

const PROJECTILE_SCENE: PackedScene = preload("res://scenes/match/skill_turret_projectile.tscn")
const HEALTH_BAR_BACK_COLOR := Color(0.08, 0.06, 0.04, 0.9)

## 召唤者与来源技能栏位；用于跳过己方单位与按栏位清理。
var owner_unit: Unit
var source_slot := -1
## 所属队伍；与召唤者一致。
var team: int = Unit.TEAM_OWN
## 炮台本体与血条的主色；部署前由 DeployTurretSkill 同步为召唤者的队伍主色。
@export var body_color: Color = Color(0.2, 0.7, 1, 1)

## 炮台数值；由 DeployTurretSkill 在加入场景前写入。
@export var max_health: float = 80.0
@export var health_decay_per_second: float = 4.0
## 部署后的启动时间，单位：秒；期间不索敌、不转向也不射击。
@export var startup_time: float = 1.0
@export var fire_interval: float = 0.9
@export var fire_range: float = 260.0
@export var projectile_speed: float = 170.0
@export var projectile_max_distance: float = 300.0
@export var projectile_damage: float = 6.0
## 射弹轻攻击在目标没有生命值（含这一下打到 0）时的击退初速度，单位：像素/秒。
@export var projectile_knockback_speed: float = 160.0
## 射弹轻攻击击退的持续时间，单位：秒。
@export var projectile_knockback_duration: float = 0.18
@export var ball_kick_speed: float = 150.0
## 炮台本体与射弹发射点相对中心的偏移；仅表现与弹道起点。
@export var projectile_spawn_padding: float = 12.0

var health: float = 0.0
var _shot_timer := 0.0
var _startup_remaining := 0.0
var _aim_direction := Vector2.RIGHT
var _removed := false

@onready var body_shape: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	health = maxf(max_health, 0.0)
	_startup_remaining = maxf(startup_time, 0.0)
	_shot_timer = 0.0
	_aim_direction = _get_default_aim_direction()
	add_to_group(GROUP_NAME)
	add_to_group(EFFECT_GROUP_NAME)
	PitchDraw.register(self)
	queue_redraw()


func _exit_tree() -> void:
	_notify_removed()


func _physics_process(delta: float) -> void:
	if _removed:
		return

	if health_decay_per_second > 0.0:
		health = maxf(health - health_decay_per_second * delta, 0.0)
		if health <= 0.0:
			dismiss()
			return

	# 启动期间只保留生命自然衰减与受击，不进行索敌、转向或射击。
	if _startup_remaining > 0.0:
		_startup_remaining = maxf(_startup_remaining - delta, 0.0)
		if _startup_remaining > 0.0:
			queue_redraw()
			return

	# 启动完成后每帧跟随当前目标转向；开火与炮台图片使用同一方向。
	_aim_direction = _choose_aim_direction()
	_shot_timer -= delta
	while _shot_timer <= 0.0:
		_fire()
		_shot_timer += maxf(fire_interval, 0.01)
	queue_redraw()


## 发射一枚慢速射弹；范围内没有敌方单位时转向球，仍没有目标时朝对方半场发射。
func _fire() -> void:
	var field := get_parent()
	if field == null:
		return
	var projectile := PROJECTILE_SCENE.instantiate() as SkillTurretProjectile
	if projectile == null:
		return

	var direction := _aim_direction
	if direction.is_zero_approx():
		direction = _get_default_aim_direction()
	projectile.owner_unit = owner_unit
	projectile.source_slot = source_slot
	projectile.team = team
	projectile.direction = direction
	projectile.speed = maxf(projectile_speed, 0.0)
	projectile.max_distance = maxf(projectile_max_distance, 0.0)
	projectile.damage = maxf(projectile_damage, 0.0)
	projectile.knockback_speed = maxf(projectile_knockback_speed, 0.0)
	projectile.knockback_duration = maxf(projectile_knockback_duration, 0.0)
	projectile.ball_kick_speed = maxf(ball_kick_speed, 0.0)
	field.add_child(projectile)
	projectile.global_position = global_position + direction * maxf(projectile_spawn_padding, 0.0)


## 选择本次射击方向：优先最近的敌方单位，其次范围内离炮台最近的球，最后沿进攻方向。
func _choose_aim_direction() -> Vector2:
	var target := _nearest_enemy_in_range()
	if target != null:
		var offset := target.global_position - global_position
		if not offset.is_zero_approx():
			return offset.normalized()
	var ball := _nearest_ball_in_range()
	if ball != null:
		var ball_offset := ball.global_position - global_position
		if not ball_offset.is_zero_approx():
			return ball_offset.normalized()
	return _get_default_aim_direction()


## 没有可瞄准目标时的默认朝向：我方朝右，敌方朝左。
func _get_default_aim_direction() -> Vector2:
	return Vector2.RIGHT if team == Unit.TEAM_OWN else Vector2.LEFT


## 是否仍处于启动阶段；启动中不会索敌或发射射弹。
func is_starting_up() -> bool:
	return not _removed and _startup_remaining > 0.0


## 射程内最近的敌方角色；跳跃空中与已失效单位不作为目标。
func _nearest_enemy_in_range() -> Unit:
	var best: Unit = null
	var best_distance := maxf(fire_range, 0.0)
	for node in get_tree().get_nodes_in_group(Unit.GROUP_NAME):
		var candidate := node as Unit
		if candidate == null or candidate.team == team or candidate.is_invulnerable():
			continue
		var distance := candidate.global_position.distance_to(global_position)
		if distance <= best_distance:
			best = candidate
			best_distance = distance
	return best


## 射程内最近的球；没有时返回 null。
func _nearest_ball_in_range() -> Ball:
	if fire_range <= 0.0:
		return null
	var world := get_world_2d()
	if world == null:
		return null
	var shape := CircleShape2D.new()
	shape.radius = maxf(fire_range, 0.0)
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, global_position)
	query.collision_mask = 2
	query.collide_with_bodies = true
	var best: Ball = null
	var best_distance := INF
	for result in world.direct_space_state.intersect_shape(query, 16):
		var ball := result.get("collider") as Ball
		if ball == null:
			continue
		var distance := ball.global_position.distance_to(global_position)
		if distance < best_distance:
			best = ball
			best_distance = distance
	return best


## 受到普通攻击或其他伤害；生命值归零时消失。
func take_damage(amount: float) -> void:
	if _removed or amount <= 0.0:
		return
	health = maxf(health - amount, 0.0)
	queue_redraw()
	if health <= 0.0:
		dismiss()


## 受到重攻击：承受伤害但不移动，也不触发失衡；接口与 Unit 保持一致。
func take_heavy_hit(
	damage: float, _direction: Vector2, _knockback_speed: float, _knockback_duration: float
) -> bool:
	if _removed:
		return false
	take_damage(damage)
	return true


## 受到轻攻击：承受伤害但不移动，也不触发失衡；接口与 Unit 保持一致。
func take_light_hit(
	damage: float, _direction: Vector2, _knockback_speed: float, _knockback_duration: float
) -> bool:
	if _removed:
		return false
	take_damage(damage)
	return true


## 炮台当前是否仍可被攻击与选中。
func is_alive() -> bool:
	return not _removed and health > 0.0


## 炮台不会被跳跃空中机制保护，始终可被攻击。
func is_invulnerable() -> bool:
	return false


## 炮台碰撞半径；供范围判定使用。
func get_body_radius() -> float:
	var circle := body_shape.shape as CircleShape2D if body_shape != null else null
	return circle.radius if circle != null else 10.0


## 由球场、调试切换或生命值归零触发：停止射击并从召唤者记录中移除。
func dismiss() -> void:
	if _removed:
		return
	_removed = true
	set_physics_process(false)
	set_deferred("collision_layer", 0)
	_notify_removed()
	queue_free()


## 只通知一次召唤者，避免重复移除与 _exit_tree 二次调用。
func _notify_removed() -> void:
	if _removed and owner_unit == null:
		return
	if owner_unit != null and is_instance_valid(owner_unit):
		owner_unit.unregister_turret(self)
	owner_unit = null


func _draw() -> void:
	_draw_body()
	_draw_status_bars()


func _draw_body() -> void:
	var radius := get_body_radius()
	var inner_color := body_color.lightened(0.28)
	var outline_color := body_color.darkened(0.65)
	# 仅旋转炮台本体图案；血条保持水平，不随炮口方向旋转。
	draw_set_transform(Vector2.ZERO, _aim_direction.angle(), Vector2.ONE)
	draw_circle(Vector2.ZERO, radius, body_color)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 24, outline_color, 1.5, true)
	draw_circle(Vector2.ZERO, radius * 0.52, inner_color)
	draw_line(Vector2(radius * 0.35, 0.0), Vector2(radius + 5.0, 0.0), outline_color, 3.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_status_bars() -> void:
	var radius := get_body_radius()
	var width := radius * 2.4
	var bar := Rect2(Vector2(-width * 0.5, -radius - 12.0), Vector2(width, 4.0))
	PitchDraw.rect(self, bar.grow(1.0), Color(0.02, 0.03, 0.05, 0.9))
	PitchDraw.rect(self, bar, HEALTH_BAR_BACK_COLOR)
	var ratio := 0.0
	if max_health > 0.0:
		ratio = clampf(health / max_health, 0.0, 1.0)
	if ratio > 0.0:
		PitchDraw.rect(self, Rect2(bar.position, Vector2(bar.size.x * ratio, bar.size.y)), body_color)


## 供透视表现层只读取样；不参与索敌、射击或伤害。
func get_turret_visual_state() -> Dictionary:
	var radius := get_body_radius()
	return {
		"kind": "turret",
		"radius": radius,
		"bar_center": Vector2(0.0, -radius - 10.0),
		"bar_gap": 10.0,
		"body_color": body_color,
		"inner_color": body_color.lightened(0.28),
		"outline_color": body_color.darkened(0.65),
		"bar_color": body_color,
		"aim_angle": _aim_direction.angle(),
		"removed": false,
	}
