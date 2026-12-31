class_name SkillWindBlade
extends Area2D

## 风刃：可穿透多个敌方角色与球的轻攻击射弹，对每个目标只结算一次。
## 命中球时沿飞行方向把球击飞，风刃继续飞行；队友与跳跃空中单位不被命中；
## 墙、球门或临时屏障会使其消失。透视表现使用与技能预览相同的月牙形，而非矩形。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"
const BODY_COLOR := Color(0.55, 0.95, 0.78, 0.9)
const OUTLINE_COLOR := Color(0.86, 1.0, 0.93, 0.95)
## 宽月牙的几何常量：外弧半径、内凹弧半径与圆心后移量；单位为局部像素。
const CRESCENT_OUTER_RADIUS := 24.0
const CRESCENT_INNER_RADIUS := 20.0
const CRESCENT_INNER_OFFSET := -8.0
const CRESCENT_ARC_HALF_ANGLE := 1.15
const CRESCENT_SEGMENTS := 14

var owner_unit: Unit
var source_slot := -1
var direction := Vector2.RIGHT
var speed := 360.0
var max_distance := 380.0
var radius := 7.0
var damage := 16.0
var knockback_speed := 190.0
## 命中球时赋予球的击飞速度；轻攻击只击飞球，不消耗风刃。
var ball_kick_speed := 0.0

var _travelled := 0.0
var _hit_targets := {}
var _consumed := false


func _ready() -> void:
	add_to_group(EFFECT_GROUP_NAME)
	add_to_group(Skill.REFLECTABLE_PROJECTILE_GROUP)
	collision_layer = 0
	collision_mask = 15
	monitoring = true
	rotation = direction.angle()
	var shape_node := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = maxf(radius, 1.0)
	shape_node.shape = circle
	add_child(shape_node)
	body_entered.connect(_on_body_entered)

func _physics_process(delta: float) -> void:
	if _consumed:
		return
	var step := maxf(speed, 0.0) * delta
	global_position += direction * step
	_travelled += step
	if max_distance > 0.0 and _travelled >= max_distance:
		_consume()


func _on_body_entered(body: Node) -> void:
	if _consumed or body == null or body == owner_unit:
		return
	if body is Unit:
		var target := body as Unit
		if target.is_frozen_state():
			if _hit_targets.has(target.get_instance_id()):
				return
			_hit_targets[target.get_instance_id()] = true
			target.redirect_as_ball(maxf(ball_kick_speed, 0.0), direction, owner_unit)
			return
		if owner_unit == null or target.team == owner_unit.team or target.is_invulnerable():
			return
		if _hit_targets.has(target.get_instance_id()):
			return
		_hit_targets[target.get_instance_id()] = true
		target.take_light_hit(damage, direction, knockback_speed, owner_unit)
		return
	if body is SkillTurret:
		var turret := body as SkillTurret
		if owner_unit == null or turret.team == owner_unit.team or not turret.is_alive():
			return
		if _hit_targets.has(turret.get_instance_id()):
			return
		_hit_targets[turret.get_instance_id()] = true
		turret.take_light_hit(damage, direction, knockback_speed)
		return
	# 球不阻挡可穿透的风刃，但会被轻攻击沿飞行方向击飞一次；墙、球门与屏障会消耗风刃。
	if body is Ball:
		var ball := body as Ball
		if _hit_targets.has(ball.get_instance_id()):
			return
		_hit_targets[ball.get_instance_id()] = true
		ball.redirect(maxf(ball_kick_speed, 0.0), direction, owner_unit)
		return
	_consume()


## 反射力场判定力场范围时附加的投射物半径。
func get_reflect_radius() -> float:
	return maxf(radius, 1.0)


## 被反射力场反弹（D-250）：沿原路反向、改为新施放者的投射物，并重置飞行与命中记录。
func reflect_projectile(new_owner: Unit) -> void:
	if _consumed or new_owner == null or not is_instance_valid(new_owner):
		return
	owner_unit = new_owner
	source_slot = -1
	direction = -direction if not direction.is_zero_approx() else Vector2.RIGHT
	_travelled = 0.0
	_hit_targets.clear()
	rotation = direction.angle()


func _consume() -> void:
	if _consumed:
		return
	_consumed = true
	set_deferred("monitoring", false)
	queue_free()


## 重新开球或调试替换技能栏位时立即清理。
func dismiss() -> void:
	if _consumed:
		return
	_consumed = true
	set_physics_process(false)
	set_deferred("monitoring", false)
	queue_free()


func get_perspective_visual_state() -> Dictionary:
	return {
		"kind": "crescent",
		"body_color": BODY_COLOR,
		"outline_color": OUTLINE_COLOR,
		"direction": direction,
	}



## 在任意画布上绘制宽月牙：外凸圆弧与后移的内凹圆弧围成刀身，默认朝 +x。
static func draw_crescent(
	canvas: CanvasItem, center: Vector2, angle: float, fill: Color,
	outline: Color, line_width: float = 1.5
) -> void:
	if canvas == null:
		return
	var points := PackedVector2Array()
	for index in range(CRESCENT_SEGMENTS + 1):
		var a := lerpf(-CRESCENT_ARC_HALF_ANGLE, CRESCENT_ARC_HALF_ANGLE, float(index) / float(CRESCENT_SEGMENTS))
		points.append(center + Vector2(cos(a) * CRESCENT_OUTER_RADIUS, sin(a) * CRESCENT_OUTER_RADIUS).rotated(angle))
	for index in range(CRESCENT_SEGMENTS, -1, -1):
		var a := lerpf(-CRESCENT_ARC_HALF_ANGLE, CRESCENT_ARC_HALF_ANGLE, float(index) / float(CRESCENT_SEGMENTS))
		points.append(center + Vector2(
			CRESCENT_INNER_OFFSET + cos(a) * CRESCENT_INNER_RADIUS,
			sin(a) * CRESCENT_INNER_RADIUS).rotated(angle))
	PitchDraw.colored_polygon(canvas, points, fill)
	var outline_points := PackedVector2Array(points)
	outline_points.append(points[0])
	PitchDraw.polyline(canvas, outline_points, outline, line_width, true)
