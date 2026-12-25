class_name SummonDogSkill
extends Skill

## 召唤狗狗：站定前摇后在原地召唤一只狗狗召唤物，随后进入短暂后摇。
## 狗狗有独立生命值、按体型倍率缩放，只追球跑；进入踢球范围后自行判断射门、传球或解围方向，
## 球被踢出时按与召唤者相同的反应延迟响应。同时存在的狗狗数量受上限限制，不能叠加。

## 角色标准体型半径（与 unit.tscn 的基础碰撞半径一致），狗狗体型按它换算。
const BASE_BODY_RADIUS := 10.0

@export_group("召唤狗狗")
## 前摇时长，单位：秒；期间施放者站定且无法行动。
@export var windup_time: float = 1.0
## 召唤完成后的后摇时长，单位：秒；期间施放者继续无法行动。
@export var recovery_time: float = 0.5
## 同时存在的狗狗数量上限；达到上限时不能再次召唤。
@export var max_active_dogs: int = 1
## 狗狗最大生命值。
@export var dog_max_health: float = 80.0
## 狗狗每秒自然损失的生命值；为 0 时不随时间降低。
@export var dog_health_decay_per_second: float = 0.0
## 狗狗体型倍率（相对角色标准体型）。
@export var dog_body_scale: float = 0.8
## 狗狗追球移动速度，单位：像素/秒。
@export var dog_move_speed: float = 130.0
## 狗狗两次踢球之间的最短间隔，单位：秒。
@export var dog_kick_cooldown: float = 0.45
## 狗狗射门、传球与向安全空当解围时赋予球的初速度，单位：像素/秒。
@export var dog_shot_speed: float = 380.0
@export var dog_pass_speed: float = 290.0
@export var dog_clear_speed: float = 250.0


## 进入站定前摇并立即开始冷却；前摇被打断时不召唤，后摇被打断时已召唤的狗狗保留。
func activate(caster: Node2D, slot: int, _direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false
	var field := unit.get_parent()
	if field == null:
		return false
	if get_active_dog_count(unit) >= maxi(max_active_dogs, 1):
		return false

	var token := unit.begin_skill_action(slot)
	if token == 0:
		return false
	unit.start_skill_cooldown(slot, cooldown)
	_spawn_windup_visual(unit, slot, token)
	_resolve_after_windup(unit, slot, token)
	return true


## 统计该单位当前仍存活的狗狗数量；供数量上限与 AI 快照读取。
static func get_active_dog_count(unit: Unit) -> int:
	if unit == null or not is_instance_valid(unit) or not unit.is_inside_tree():
		return 0
	var count := 0
	for node in unit.get_tree().get_nodes_in_group(SkillTurret.GROUP_NAME):
		var dog := node as SkillDogSummon
		if dog == null or dog.owner_unit != unit or not dog.is_alive():
			continue
		count += 1
	return count


## 前摇期间在施放者身上显示狗狗体型的圆形预告；后摇期间继续保留亮显。
func _spawn_windup_visual(unit: Unit, slot: int, token: int) -> void:
	var visual := SkillTelegraphVisual.new()
	visual.owner_unit = unit
	visual.source_slot = slot
	visual.caster = unit
	visual.action_token = token
	visual.shape = SkillTelegraphVisual.Shape.CIRCLE
	visual.offset_distance = 0.0
	visual.radius = BASE_BODY_RADIUS * maxf(dog_body_scale, 0.01)
	visual.windup_time = maxf(windup_time, 0.0)
	visual.impact_duration = maxf(recovery_time, 0.0)
	unit.add_child(visual)
	visual.position = Vector2.ZERO


## 等待前摇结束：行动锁仍有效时原地召唤狗狗，再等待后摇结束才解除行动锁。
func _resolve_after_windup(unit: Unit, slot: int, token: int) -> void:
	var tree := unit.get_tree()
	if tree == null:
		return
	await tree.create_timer(maxf(windup_time, 0.0)).timeout
	if not is_instance_valid(unit) or not unit.is_skill_action_active(token):
		return
	_summon_dog(unit, slot)
	if recovery_time > 0.0:
		await tree.create_timer(maxf(recovery_time, 0.0)).timeout
	if not is_instance_valid(unit) or not unit.is_skill_action_active(token):
		return
	unit.end_skill_action(token)


## 在施放者当前位置生成狗狗召唤物并登记到召唤者。
func _summon_dog(unit: Unit, slot: int) -> void:
	var field := unit.get_parent()
	if field == null or get_active_dog_count(unit) >= maxi(max_active_dogs, 1):
		return
	var dog := SkillDogSummon.new()
	dog.name = "SkillDogSummon"
	dog.owner_unit = unit
	dog.source_slot = slot
	dog.team = unit.team
	dog.body_color = unit.get_body_color()
	dog.max_health = maxf(dog_max_health, 1.0)
	dog.health_decay_per_second = maxf(dog_health_decay_per_second, 0.0)
	dog.body_scale = maxf(dog_body_scale, 0.01)
	dog.move_speed = maxf(dog_move_speed, 0.0)
	dog.kick_cooldown = maxf(dog_kick_cooldown, 0.01)
	dog.shot_speed = maxf(dog_shot_speed, 0.0)
	dog.pass_speed = maxf(dog_pass_speed, 0.0)
	dog.clear_speed = maxf(dog_clear_speed, 0.0)
	dog.reaction_time = _resolve_reaction_time(unit)
	# 召唤物碰撞体需要在入树前存在，供普通攻击与技能按层 4 命中。
	var shape := CircleShape2D.new()
	shape.radius = BASE_BODY_RADIUS * dog.body_scale
	var shape_node := CollisionShape2D.new()
	shape_node.name = "CollisionShape2D"
	shape_node.shape = shape
	dog.add_child(shape_node)
	field.add_child(dog)
	dog.global_position = unit.global_position
	unit.register_turret(dog)


## 读取召唤者的反应延迟：召唤者有 AI 控制器时取个人反应延迟，否则取球场基础反应时间。
func _resolve_reaction_time(unit: Unit) -> float:
	var field := unit.get_parent()
	if field != null and field.has_method("get_unit_reaction_time"):
		return maxf(float(field.call("get_unit_reaction_time", unit)), 0.0)
	return 0.0
