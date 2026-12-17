class_name SpeedBoostSkill
extends Skill

## 加速：立即获得持续数秒的移动速度增益；增益期间不能再次释放，结束后才开始冷却。

@export_group("加速")
## 移动速度倍率；实际移动速度 = 当前移动速度 × 该倍率。
@export var speed_multiplier: float = 1.5
## 增益持续时间，单位：秒。
@export var duration: float = 3.0


## 开始加速效果；冷却由 Unit 在效果结束时按本技能的 cooldown 启动。
func activate(caster: Node2D, slot: int, _direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false
	return unit.start_speed_boost(speed_multiplier, duration, slot, cooldown)
