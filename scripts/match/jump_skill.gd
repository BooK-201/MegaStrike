class_name JumpSkill
extends Skill

## 跳跃：沿瞄准方向位移；空中阶段不会受到攻击，期间无法移动或使用其他技能，但仍可普通击打。

@export_group("跳跃")
## 跳跃位移速度，单位：像素/秒。
@export var jump_speed: float = 400.0
## 跳跃位移持续时间，单位：秒。
@export var jump_duration: float = 0.325


## 开始跳跃并立即开始冷却。
func activate(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false

	var jump_direction := direction.normalized() if not direction.is_zero_approx() else unit.facing.normalized()
	if not unit.start_jump(jump_direction, jump_speed, jump_duration, slot):
		return false

	unit.start_skill_cooldown(slot, cooldown)
	return true
