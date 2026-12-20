class_name JumpSkill
extends Skill

## 跳跃：向射程内的指定落点位移；空中阶段不会受到攻击，期间无法移动或使用其他技能，但仍可普通击打。
## 落点距离可近可远，滞空时间始终取 jump_duration，与实际位移距离无关。

@export_group("跳跃")
## 落点距离施放者的最大距离，单位：像素。
@export var cast_range: float = 125.0
## 跳跃滞空时间，单位：秒；不随落点远近变化。
@export var jump_duration: float = 0.625


## 开始跳跃并立即开始冷却。
## direction 是施放者指向目标落点的向量，长度表示落点距离；超过 cast_range 时夹在射程边缘。
func activate(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false

	var target_offset := direction if not direction.is_zero_approx() else unit.facing.normalized()
	if cast_range <= 0.0 or not unit.start_jump(target_offset, cast_range, jump_duration, slot):
		return false

	unit.start_skill_cooldown(slot, cooldown)
	return true
