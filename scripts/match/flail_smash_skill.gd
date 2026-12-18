class_name FlailSmashSkill
extends Skill

## 摆锤击：短暂前摇后，在指定方向上的固定距离处生成圆形重攻击范围。
## 命中范围以圆心判定，但角色、炮台与球的受击方向统一为施放时指定的方向，而不是从圆心向外。

@export_group("摆锤击")
## 前摇时长，单位：秒；期间角色站定且无法行动。
@export var windup_time: float = 0.3
## 圆形范围中心距自身的距离，单位：像素。
@export var offset_distance: float = 70.0
## 圆形范围半径，单位：像素。
@export var radius: float = 46.0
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


## 进入前摇并立即开始冷却；前摇结束后在锁定的圆形范围结算定向重攻击。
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


## 生成前摇圆形范围与方向指示；圆形中心固定在施放位置前方，视觉与判定一致。
func _spawn_range_visual(unit: Unit, slot: int, token: int, attack_direction: Vector2) -> void:
	var field := unit.get_parent()
	if field == null:
		return
	var visual := SkillTelegraphVisual.new()
	visual.owner_unit = unit
	visual.source_slot = slot
	visual.caster = unit
	visual.action_token = token
	visual.shape = SkillTelegraphVisual.Shape.CIRCLE
	visual.offset_distance = maxf(offset_distance, 0.0)
	visual.radius = maxf(radius, 0.0)
	visual.windup_time = maxf(windup_time, 0.0)
	visual.impact_duration = maxf(hit_visual_duration, 0.0)
	visual.color = icon_color
	field.add_child(visual)
	visual.global_position = unit.global_position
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
	var center := get_hit_center(unit.global_position, attack_direction)
	SkillArea.apply_directional_circle(
		unit, center, maxf(radius, 0.0), attack_direction, damage,
		knockback_speed, knockback_duration, ball_kick_speed)


## 圆形范围中心；与预览、AI 预估共用。
func get_hit_center(origin: Vector2, direction: Vector2) -> Vector2:
	var resolved := direction.normalized() if not direction.is_zero_approx() else Vector2.RIGHT
	return origin + resolved * maxf(offset_distance, 0.0)
