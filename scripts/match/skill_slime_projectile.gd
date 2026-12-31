class_name SkillSlimeProjectile
extends Area2D

## 史莱姆弹射的直线投射物：首次碰到敌方单位、敌方召唤物或球时先按重攻击结算伤害、击退或击球，
## 随后在自身当前位置生成一个史莱姆召唤物；碰到墙壁、屏障、友方或跳跃空中的角色时只生成召唤物。
## 碰到己方召唤物时直接穿过，不造成伤害也不生成召唤物。
## 飞完最大射程仍未碰到任何物体时，在最大射程末端生成召唤物；由首次碰撞或射程末端决定落点。

## 临时技能效果分组；重新开球时由球场统一清理。
const EFFECT_GROUP_NAME: StringName = &"skill_effects"

## 施放者与来源技能栏位；用于跳过施放者自身、继承配色并在替换栏位时清理。
var owner_unit: Unit
var source_slot := -1
var team: int = Unit.TEAM_OWN
var body_color: Color = Color(0.45, 0.82, 0.45, 1.0)
var direction := Vector2.RIGHT
var speed := 0.0
var max_distance := 0.0
var projectile_radius := 8.0
var damage := 0.0
var knockback_speed := 0.0
var ball_kick_speed := 0.0
var summon_profile: SlimeSummonProfile

var _travelled := 0.0
var _consumed := false

@onready var collision_shape: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	add_to_group(EFFECT_GROUP_NAME)
	add_to_group(Skill.REFLECTABLE_PROJECTILE_GROUP)
	var circle := collision_shape.shape.duplicate() as CircleShape2D
	if circle != null:
		circle.radius = maxf(projectile_radius, 1.0)
		collision_shape.shape = circle
	body_entered.connect(_on_body_entered)

func _physics_process(delta: float) -> void:
	if _consumed:
		return
	var remaining := maxf(max_distance - _travelled, 0.0)
	var step := minf(maxf(speed, 0.0) * delta, remaining)
	global_position += direction * step
	_travelled += step
	if max_distance > 0.0 and _travelled >= max_distance - 0.0001:
		_consume(true)


func _on_body_entered(body: Node) -> void:
	if _consumed or body == null or body == owner_unit:
		return
	if body is Unit:
		var target := body as Unit
		if target.is_frozen_state():
			BallLike.redirect(target, maxf(ball_kick_speed, 0.0), direction, owner_unit)
			_consume(true)
			return
		if (
			owner_unit != null
			and target.team != owner_unit.team
			and not target.is_invulnerable()
		):
			target.take_heavy_hit(damage, direction, knockback_speed, owner_unit)
		_consume(true)
		return
	if body is SkillTurret:
		var turret := body as SkillTurret
		if not turret.is_alive():
			return
		if turret.team == team:
			return
		turret.take_heavy_hit(damage, direction, knockback_speed)
		_consume(true)
		return
	if body is Ball:
		var ball := body as Ball
		if not ball.is_attack_protected():
			ball.redirect(maxf(ball_kick_speed, 0.0), direction, owner_unit)
		_consume(true)
		return
	_consume(true)


## 命中或达到最大射程后结束；hit 为真时先在当前位置生成史莱姆召唤物。
func _consume(hit: bool) -> void:
	if _consumed:
		return
	_consumed = true
	set_physics_process(false)
	set_deferred("monitoring", false)
	if hit:
		# 命中信号在物理查询刷新期间发出，延迟到本帧末尾再添加带碰撞体的召唤物。
		call_deferred("_finish_hit")
	else:
		queue_free()


## 在物理查询刷新结束后生成当前落点处的召唤物，并清理投射物自身。
func _finish_hit() -> void:
	_spawn_summon()
	queue_free()


## 在投射物的当前位置生成召唤物，并把技能中配置的数值与配色交给它。
func _spawn_summon() -> void:
	var field: Node = null
	if owner_unit != null and is_instance_valid(owner_unit):
		field = owner_unit.get_parent()
	if field == null:
		field = get_parent()
	if field == null:
		return

	SlimeSummonFactory.spawn(
		field, owner_unit, source_slot, team, body_color, global_position, summon_profile)


## 反射力场判定力场范围时附加的投射物半径。
func get_reflect_radius() -> float:
	return maxf(projectile_radius, 1.0)


## 被反射力场反弹（D-250）：沿原路反向、改为新施放者的队伍与投射物，并重置已飞行距离。
func reflect_projectile(new_owner: Unit) -> void:
	if _consumed or new_owner == null or not is_instance_valid(new_owner):
		return
	owner_unit = new_owner
	team = new_owner.team
	source_slot = -1
	direction = -direction if not direction.is_zero_approx() else Vector2.RIGHT
	_travelled = 0.0


## 由球场在重新开球或替换来源技能栏位时调用：立即停止并消失。
func dismiss() -> void:
	if _consumed:
		return
	_consumed = true
	set_physics_process(false)
	set_deferred("monitoring", false)
	queue_free()



## 透视表现只读状态；落点生成与命中仍由原 2D 实体负责。
func get_perspective_visual_state() -> Dictionary:
	return {
		"kind": "slime",
		"radius": maxf(projectile_radius, 1.0),
		"body_color": body_color,
		"trail_color": Color(body_color.r, body_color.g, body_color.b, 0.45),
		"trail_length": 14.0,
		"trail_width": 4.0,
		"direction": direction,
		"highlight_color": Color(1.0, 1.0, 1.0, 0.55),
	}
