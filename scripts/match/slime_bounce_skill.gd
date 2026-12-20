class_name SlimeBounceSkill
extends JumpSkill

## 史莱姆弹跳：沿用跳跃的射程内落点、越过墙体、空中免伤与恒定滞空时间规则；
## 成功起跳时在起跳原点留下一个史莱姆召唤物，与史莱姆弹射共用同一份召唤物配置。

@export_group("史莱姆弹跳召唤物")
## 共享的史莱姆召唤物定义；与史莱姆弹射引用同一实例。
@export var summon_profile: SlimeSummonProfile


func _init() -> void:
	if summon_profile == null:
		summon_profile = SlimeSummonProfile.new()


## 先起跳，成功后在起跳前的原点生成召唤物并继承来源栏位；起跳失败时不生成也不进入冷却。
func activate(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false
	var field := unit.get_parent()
	if field == null:
		return false
	var origin := unit.global_position
	if not super.activate(caster, slot, direction):
		return false
	SlimeSummonFactory.spawn(
		field, unit, slot, unit.team, unit.get_body_color(), origin,
		summon_profile if summon_profile != null else SlimeSummonProfile.new())
	return true
