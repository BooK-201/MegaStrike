class_name FlailSmashSkill
extends Skill

## 摆锤击：短暂前摇后，在指定方向上生成圆形重攻击范围，
## 并由一条连接角色与圆形的细长条覆盖两者之间的路径。
## 圆形按定向重攻击结算（角色、炮台与球的受击方向统一为施放时指定的方向）；
## 长条是轻攻击，只造成低伤害；目标有生命值时不击退，没有生命值（含这一下打到 0）时才击退。
## 长条命中球时只给较低的球速。
## 同时落在圆形与长条内的目标只按圆形结算一次。
## 带“近战”词条：圆形距离、圆形半径与长条宽度都随施放者体型半径缩放。

@export_group("摆锤击")
## 前摇时长，单位：秒；期间角色站定且无法行动。
@export var windup_time: float = 0.3
## 圆形范围中心距自身的距离相对施放者体型半径的倍率。
@export var offset_multiplier: float = 6.4
## 圆形范围半径相对施放者体型半径的倍率。
@export var radius_multiplier: float = 1.44
## 命中生效后范围覆盖层继续显示的时长，单位：秒。
@export var hit_visual_duration: float = 0.14
## 连接角色与圆形的长条宽度相对施放者体型半径的倍率；长条从角色中心沿指定方向延伸到圆形中心。
@export var strip_width_multiplier: float = 0.8


func _init() -> void:
	knockback_multiplier = 2.86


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
	var body_radius := unit.get_body_radius()
	var attack_offset := get_offset(body_radius)
	var hit_radius := get_hit_radius(body_radius)
	var strip_width := get_strip_width(body_radius)
	_spawn_range_visual(unit, slot, token, attack_direction, attack_offset, hit_radius, strip_width)
	_resolve_after_windup(unit, token, attack_direction, attack_offset, hit_radius, strip_width)
	return true


## 圆形中心距施放者的距离 = 施放者体型半径 × 体型距离倍率；供运行时、预览与 AI 共用。
func get_offset(body_radius: float) -> float:
	return maxf(body_radius, 0.0) * maxf(offset_multiplier, 0.0)


## 圆形范围半径 = 施放者体型半径 × 体型半径倍率；供运行时、预览与 AI 共用。
func get_hit_radius(body_radius: float) -> float:
	return maxf(body_radius, 0.0) * maxf(radius_multiplier, 0.0)


## 连接长条宽度 = 施放者体型半径 × 体型宽度倍率；供运行时与预览共用。
func get_strip_width(body_radius: float) -> float:
	return maxf(body_radius, 0.0) * maxf(strip_width_multiplier, 0.0)


## 生成挂在施放者身上的前摇复合范围与方向指示；圆形与长条按同一方向绘制并随角色移动，视觉与判定一致。
func _spawn_range_visual(
	unit: Unit, slot: int, token: int, attack_direction: Vector2,
	attack_offset: float, hit_radius: float, strip_width: float
) -> void:
	var visual := SkillTelegraphVisual.new()
	visual.owner_unit = unit
	visual.source_slot = slot
	visual.caster = unit
	visual.action_token = token
	visual.shape = SkillTelegraphVisual.Shape.FLAIL
	visual.offset_distance = maxf(attack_offset, 0.0)
	visual.radius = maxf(hit_radius, 0.0)
	visual.strip_width = maxf(strip_width, 0.0)
	visual.windup_time = maxf(windup_time, 0.0)
	visual.impact_duration = maxf(hit_visual_duration, 0.0)
	unit.add_child(visual)
	visual.position = Vector2.ZERO
	visual.rotation = attack_direction.angle()


## 等待前摇结束；行动锁被打断或重新开球取消时不结算。
func _resolve_after_windup(
	unit: Unit, token: int, attack_direction: Vector2,
	attack_offset: float, hit_radius: float, strip_width: float
) -> void:
	var tree := unit.get_tree()
	if tree == null:
		return
	await tree.create_timer(maxf(windup_time, 0.0)).timeout
	if not is_instance_valid(unit) or not unit.is_skill_action_active(token):
		return

	unit.end_skill_action(token)
	var skill_damage := maxf(get_damage(unit), 0.0)
	var skill_knockback := maxf(get_knockback_speed(unit), 0.0)
	var skill_ball_speed := maxf(get_ball_kick_speed(unit), 0.0)
	SkillArea.apply_directional_flail(
		unit, unit.global_position, attack_direction, maxf(attack_offset, 0.0), maxf(hit_radius, 0.0),
		maxf(strip_width, 0.0), skill_damage, skill_knockback, skill_ball_speed,
		skill_damage, skill_knockback, skill_ball_speed)


## 圆形范围中心；与预览、AI 预估共用。
func get_hit_center(origin: Vector2, direction: Vector2, body_radius: float) -> Vector2:
	var resolved := direction.normalized() if not direction.is_zero_approx() else Vector2.RIGHT
	return origin + resolved * get_offset(body_radius)
