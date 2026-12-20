class_name SlimeSummonFactory
extends RefCounted

## 史莱姆召唤物的共用生成入口：史莱姆弹射的投射物与史莱姆弹跳都在这里创建召唤物，
## 统一写入来源、队伍配色和踢球参数，并登记到召唤者，供替换栏位与 AI 观测使用。

const SUMMON_SCENE: PackedScene = preload("res://scenes/match/skill_slime_summon.tscn")


## 在指定世界位置生成一个史莱姆召唤物；field 不可用或场景实例化失败时返回 null。
static func spawn(
	field: Node,
	owner_unit: Unit,
	source_slot: int,
	team: int,
	body_color: Color,
	position: Vector2,
	profile: SlimeSummonProfile
) -> SlimeSummon:
	if field == null:
		return null
	if profile == null:
		profile = SlimeSummonProfile.new()
	var summon := SUMMON_SCENE.instantiate() as SlimeSummon
	if summon == null:
		return null
	summon.owner_unit = owner_unit
	summon.source_slot = source_slot
	summon.team = team
	summon.body_color = body_color
	summon.max_health = maxf(profile.max_health, 1.0)
	summon.health_decay_per_second = maxf(profile.health_decay_per_second, 0.0)
	summon.kick_cooldown = maxf(profile.kick_cooldown, 0.01)
	summon.hold_duration = maxf(profile.hold_duration, 0.0)
	summon.shot_speed = maxf(profile.shot_speed, 0.0)
	summon.pass_speed = maxf(profile.pass_speed, 0.0)
	summon.clear_speed = maxf(profile.clear_speed, 0.0)
	field.add_child(summon)
	summon.global_position = position
	if owner_unit != null and is_instance_valid(owner_unit):
		owner_unit.register_turret(summon)
	return summon
