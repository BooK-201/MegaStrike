class_name BlizzardSkill
extends Skill

## 暴风雪（D-251，词条“减益”）：瞬发后以施放者为中心生成持续跟随的圆形暴风雪；
## 按间隔对范围内所有敌方角色与施放者自己反复施加寒冷（D-244 冷热值）。
## 不造成伤害，不影响队友、召唤物与球。

## 技能试验场“数值”页的参数中文显示名（D-236）。
const PARAM_LABELS := {
	"radius": "暴风雪半径",
	"duration": "持续时间",
	"tick_interval": "寒冷间隔",
	"chill_per_tick": "每次寒冷时长",
}

@export_group("暴风雪")
## 以施放者为中心的暴风雪半径，单位：像素。
@export var radius: float = 170.0
## 暴风雪持续时间，单位：秒。
@export var duration: float = 3.0
## 相邻两次施加寒冷的间隔，单位：秒。
@export var tick_interval: float = 0.5
## 每次施加的寒冷时长，单位：秒。
@export var chill_per_tick: float = 0.8


## 展开跟随自身的暴风雪并立即开始冷却。
func activate(caster: Node2D, slot: int, _direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false
	var field := unit.get_parent()
	if field == null:
		return false
	var effect_radius := maxf(radius, 0.0)
	var effect_duration := maxf(duration, 0.0)
	var chill := maxf(chill_per_tick, 0.0)
	if effect_radius <= 0.0 or effect_duration <= 0.0 or chill <= 0.0:
		return false
	var blizzard := SkillBlizzard.new()
	blizzard.name = "SkillBlizzard"
	blizzard.owner_unit = unit
	blizzard.source_slot = slot
	blizzard.radius = effect_radius
	blizzard.duration = effect_duration
	blizzard.tick_interval = maxf(tick_interval, 0.05)
	blizzard.chill_per_tick = chill
	field.add_child(blizzard)
	blizzard.global_position = unit.global_position
	unit.start_skill_cooldown(slot, cooldown)
	return true
