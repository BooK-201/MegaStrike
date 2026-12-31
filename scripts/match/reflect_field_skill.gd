class_name ReflectFieldSkill
extends Skill

## 反射力场（D-250，词条“屏障”）：以施放者为中心展开短时圆形力场并跟随移动；
## 进入力场的敌方投射物沿原路反向并改为施放者的投射物（算作我方，可命中敌方）。
## 不阻挡球，也不影响角色与召唤物；力场持续时间可受守护者类屏障时长加成。

## 技能试验场“数值”页的参数中文显示名（D-236）。
const PARAM_LABELS := {
	"radius": "力场半径",
	"duration": "力场持续时间",
}

@export_group("反射力场")
## 以施放者为中心的力场半径，单位：像素。
@export var radius: float = 85.0
## 力场持续时间，单位：秒。
@export var duration: float = 1.6


## 展开跟随自身的反射力场并立即开始冷却。
func activate(caster: Node2D, slot: int, _direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false
	var field := unit.get_parent()
	if field == null:
		return false
	var field_radius := maxf(radius, 0.0)
	if field_radius <= 0.0 or maxf(duration, 0.0) <= 0.0:
		return false
	var reflect := SkillReflectField.new()
	reflect.name = "SkillReflectField"
	reflect.owner_unit = unit
	reflect.source_slot = slot
	reflect.radius = field_radius
	reflect.duration = unit.query_barrier_duration(maxf(duration, 0.0), self)
	if reflect.duration <= 0.0:
		reflect.free()
		return false
	field.add_child(reflect)
	reflect.global_position = unit.global_position
	unit.start_skill_cooldown(slot, cooldown)
	return true


## 产物属于屏障类，供守护者特质等按产物类别识别。
func produces_barrier() -> bool:
	return true
