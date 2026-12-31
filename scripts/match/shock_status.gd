class_name ShockStatus
extends BallStatus

## 球的震荡状态：以层为单位叠放，每层记录施加时固定下来的冲击参数与来源。
## 只在 Ball 的普通击球与撞墙反弹事件上被调用，不逐帧轮询；
## 每次触发消耗一层，并以球为圆心结算一次重攻击冲击（不作用于球自身）。

const STATUS_ID: StringName = &"shock"
## 震荡状态与冲击的占位色。
const SHOCK_COLOR := Color(0.72, 0.48, 1.0, 1.0)

## 各层参数：damage、knockback_speed、radius、visual_duration、owner_ref（施加者弱引用）、
## source_slot 与 source_team；后加的先消耗。
var _stacks: Array[Dictionary] = []


func get_status_id() -> StringName:
	return STATUS_ID


## 增加一层震荡；layer 的字段由施加方（震荡附魔）提供。
func add_stack(layer: Dictionary) -> void:
	_stacks.append(layer)


func get_stack_count() -> int:
	return _stacks.size()


func is_empty() -> bool:
	return _stacks.is_empty()


## 普通击球命中带震荡的球：消耗一层，效果算作击球者的另一方，攻击击球者队伍。
func on_normal_struck(ball: Ball, striker: Unit) -> void:
	if _stacks.is_empty() or striker == null:
		return
	var layer: Dictionary = _stacks.pop_back()
	var attacker_team := _other_team(striker.team)
	var owner_unit := _get_layer_owner(layer)
	var source: Unit = null
	if owner_unit != null and owner_unit.team == attacker_team:
		source = owner_unit
	resolve_and_spawn(ball, layer, attacker_team, source)


## 球撞墙反弹：消耗一层，效果算作最后一次击球球的一方，攻击对方队伍。
func on_wall_bounce(ball: Ball) -> void:
	if _stacks.is_empty():
		return
	var layer: Dictionary = _stacks.pop_back()
	var last_attacker := ball.get_last_attacker()
	var attacker_team := -1
	var source: Unit = null
	if last_attacker != null:
		attacker_team = last_attacker.team
		source = last_attacker
	else:
		var owner_unit := _get_layer_owner(layer)
		if owner_unit != null:
			attacker_team = owner_unit.team
			source = owner_unit
	if attacker_team < 0:
		return
	resolve_and_spawn(ball, layer, attacker_team, source)


## 施加该层的技能栏位被替换时移除这些层；不触发冲击。
func on_owner_slot_replaced(_ball: Ball, owner_unit: Unit, slot: int) -> void:
	for index in range(_stacks.size() - 1, -1, -1):
		var layer: Dictionary = _stacks[index]
		if _get_layer_owner(layer) == owner_unit and int(layer.get("source_slot", -1)) == slot:
			_stacks.remove_at(index)


func on_reset(_ball: Ball) -> void:
	_stacks.clear()


## 取出一层记录并结算冲击与地面视觉。
func resolve_and_spawn(ball: Ball, layer: Dictionary, attacker_team: int, source: Unit) -> void:
	var radius := maxf(float(layer.get("radius", 0.0)), 0.0)
	var damage := maxf(float(layer.get("damage", 0.0)), 0.0)
	var knockback_speed := maxf(float(layer.get("knockback_speed", 0.0)), 0.0)
	var visual_duration := maxf(float(layer.get("visual_duration", 0.0)), 0.0)
	var visual_owner := _get_layer_owner(layer)
	resolve_shock(
		ball, radius, damage, knockback_speed, attacker_team, source,
		visual_duration, visual_owner, int(layer.get("source_slot", -1)))
	if ball != null and is_instance_valid(ball):
		ball.notify_status_changed()


## 以球当前位置为圆心结算一次重攻击冲击：攻击所有不属于 attacker_team 的角色与炮台，
## 受击方向从球心指向目标；球自身不参与，不重定向也不受伤。
## 返回命中的角色与炮台数量；视觉挂在球场上，owner 只用于按栏位清理。
static func resolve_shock(
	ball: Ball,
	radius: float,
	damage: float,
	knockback_speed: float,
	attacker_team: int,
	source: Unit,
	visual_duration: float = 0.0,
	visual_owner: Unit = null,
	visual_slot: int = -1
) -> int:
	if ball == null or not is_instance_valid(ball) or not ball.is_inside_tree():
		return 0
	var tree := ball.get_tree()
	if tree == null:
		return 0
	var center := ball.global_position
	var blast_radius := maxf(radius, 0.0)
	var fallback_direction := (
		ball.velocity.normalized() if not ball.velocity.is_zero_approx() else Vector2.RIGHT)
	var hits := 0
	if blast_radius > 0.0:
		for node in tree.get_nodes_in_group(Unit.GROUP_NAME):
			var target := node as Unit
			if target == null or target.team == attacker_team or target.is_invulnerable():
				continue
			if target.is_frozen_state():
				continue
			var offset := target.global_position - center
			if offset.length() > blast_radius + target.get_body_radius():
				continue
			var direction := offset.normalized() if not offset.is_zero_approx() else fallback_direction
			if target.take_heavy_hit(damage, direction, knockback_speed, source):
				hits += 1
		for node in tree.get_nodes_in_group(SkillTurret.GROUP_NAME):
			var turret := node as SkillTurret
			if turret == null or turret.team == attacker_team or not turret.is_alive():
				continue
			var offset := turret.global_position - center
			if offset.length() > blast_radius + turret.get_body_radius():
				continue
			var direction := offset.normalized() if not offset.is_zero_approx() else fallback_direction
			if turret.take_heavy_hit(damage, direction, knockback_speed):
				hits += 1
	if visual_duration > 0.0 and blast_radius > 0.0:
		var host := ball.get_parent()
		if host != null:
			var resolved_owner: Unit = null
			if visual_owner != null and is_instance_valid(visual_owner):
				resolved_owner = visual_owner
			elif source != null and is_instance_valid(source):
				resolved_owner = source
			var visual := SkillShockPulse.new()
			visual.name = "SkillShockPulse"
			visual.owner_unit = resolved_owner
			visual.source_slot = visual_slot
			visual.radius = blast_radius
			visual.duration = visual_duration
			host.add_child(visual)
			visual.global_position = center
	return hits


## 施加该层的单位；已被释放时返回 null。
func _get_layer_owner(layer: Dictionary) -> Unit:
	var ref: Variant = layer.get("owner_ref")
	if ref is WeakRef:
		var resolved := (ref as WeakRef).get_ref() as Unit
		if resolved != null and is_instance_valid(resolved):
			return resolved
	return null


## 与指定队伍对立的队伍；本项目只有我方与敌方两队。
func _other_team(team: int) -> int:
	return Unit.TEAM_ENEMY if team == Unit.TEAM_OWN else Unit.TEAM_OWN
