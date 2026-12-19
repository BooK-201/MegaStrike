class_name FlailSmashSkill
extends Skill

## 摆锤击：短暂前摇后，在指定方向上的固定距离处生成圆形重攻击范围，
## 并由一条连接角色与圆形的细长条覆盖两者之间的路径。
## 圆形按定向重攻击结算（角色、炮台与球的受击方向统一为施放时指定的方向）；
## 长条是轻攻击，只造成低伤害；目标有生命值时不击退，没有生命值（含这一下打到 0）时才击退。
## 长条命中球时只给较低的球速。
## 同时落在圆形与长条内的目标只按圆形结算一次。

@export_group("摆锤击")
## 前摇时长，单位：秒；期间角色站定且无法行动。
@export var windup_time: float = 0.3
## 圆形范围中心距自身的距离，单位：像素。
@export var offset_distance: float = 70.0
## 圆形范围半径，单位：像素。
@export var radius: float = 15.0
## 命中角色或炮台造成的伤害。
@export var damage: float = 26.0
## 重攻击的击退速度，单位：像素/秒。
@export var knockback_speed: float = 330.0
## 重攻击的击退持续时间，单位：秒。
@export var knockback_duration: float = 0.3
## 命中球时赋予球的击飞速度，单位：像素/秒。
@export var ball_kick_speed: float = 300.0
## 命中生效后范围覆盖层继续显示的时长，单位：秒。
@export var hit_visual_duration: float = 0.14
## 连接角色与圆形的长条宽度，单位：像素；长条从角色中心沿指定方向延伸到圆形中心。
@export var strip_width: float = 8.0
## 长条轻攻击的伤害；目标有生命值时只扣血不击退。
@export var strip_damage: float = 6.0
## 长条轻攻击在目标没有生命值（含这一下打到 0）时的击退初速度，单位：像素/秒。
@export var strip_knockback_speed: float = 200.0
## 长条轻攻击击退的持续时间，单位：秒。
@export var strip_knockback_duration: float = 0.2
## 长条命中球时赋予球的击飞速度，单位：像素/秒；低于圆形的重攻击球速。
@export var strip_ball_kick_speed: float = 100.0


## 进入前摇并立即开始冷却；前摇结束后在锁定的圆形与长条复合范围结算。
func activate(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false

	var attack_direction := direction.normalized() if not direction.is_zero_approx() else unit.facing.normalized()
	if attack_direction.is_zero_approx():
		return false

	var token := unit.begin_skill_action(slot)
	if token == 0:
		return false

	unit.start_skill_cooldown(slot, cooldown)
	_spawn_range_visual(unit, slot, token, attack_direction)
	_resolve_after_windup(unit, token, attack_direction)
	return true


## 生成挂在施放者身上的前摇复合范围与方向指示；圆形与长条按同一方向绘制并随角色移动，视觉与判定一致。
func _spawn_range_visual(unit: Unit, slot: int, token: int, attack_direction: Vector2) -> void:
	var visual := SkillTelegraphVisual.new()
	visual.owner_unit = unit
	visual.source_slot = slot
	visual.caster = unit
	visual.action_token = token
	visual.shape = SkillTelegraphVisual.Shape.FLAIL
	visual.offset_distance = maxf(offset_distance, 0.0)
	visual.radius = maxf(radius, 0.0)
	visual.strip_width = maxf(strip_width, 0.0)
	visual.windup_time = maxf(windup_time, 0.0)
	visual.impact_duration = maxf(hit_visual_duration, 0.0)
	unit.add_child(visual)
	visual.position = Vector2.ZERO
	visual.rotation = attack_direction.angle()


## 等待前摇结束；行动锁被打断或重新开球取消时不结算。
func _resolve_after_windup(unit: Unit, token: int, attack_direction: Vector2) -> void:
	var tree := unit.get_tree()
	if tree == null:
		return
	await tree.create_timer(maxf(windup_time, 0.0)).timeout
	if not is_instance_valid(unit) or not unit.is_skill_action_active(token):
		return

	unit.end_skill_action(token)
	SkillArea.apply_directional_flail(
		unit, unit.global_position, attack_direction, maxf(offset_distance, 0.0), maxf(radius, 0.0),
		maxf(strip_width, 0.0), damage, knockback_speed, knockback_duration, ball_kick_speed,
		strip_damage, maxf(strip_knockback_speed, 0.0), maxf(strip_knockback_duration, 0.0),
		strip_ball_kick_speed)


## 圆形范围中心；与预览、AI 预估共用。
func get_hit_center(origin: Vector2, direction: Vector2) -> Vector2:
	var resolved := direction.normalized() if not direction.is_zero_approx() else Vector2.RIGHT
	return origin + resolved * maxf(offset_distance, 0.0)
