class_name BoomerangRingSkill
extends Skill

## 回旋彩圈：朝瞄准方向抛出彩圈，去程碰到墙、屏障或球门会提前折返；
## 去程与回程各有一次轻攻击，攻击方向始终是彩圈当时的运动方向。
## 彩圈回到施放者处才消失；存在期间该技能栏位保持生效，不能再次施放。

@export_group("回旋彩圈")
## 去程速度、回程速度与最远去程距离。
@export var throw_speed: float = 260.0
@export var return_speed: float = 320.0
@export var max_distance: float = 210.0
## 彩圈圆形攻击范围与轻攻击伤害、击退、击球参数。
@export var ring_radius: float = 26.0
@export var damage: float = 12.0
@export var knockback_speed: float = 130.0
@export var knockback_duration: float = 0.16
@export var ball_kick_speed: float = 170.0


func activate(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null or throw_speed <= 0.0 or max_distance <= 0.0 or ring_radius <= 0.0:
		return false
	var launch_direction := direction.normalized() if not direction.is_zero_approx() else unit.facing.normalized()
	if launch_direction.is_zero_approx():
		return false
	var field := unit.get_parent()
	if field == null:
		return false
	var ring := SkillBoomerangRing.new()
	ring.name = "SkillBoomerangRing"
	ring.owner_unit = unit
	ring.source_slot = slot
	ring.source_skill = self
	ring.direction = launch_direction
	ring.outbound_speed = maxf(throw_speed, 0.0)
	ring.return_speed = maxf(return_speed, 0.0)
	ring.max_distance = maxf(max_distance, 0.0)
	ring.ring_radius = maxf(ring_radius, 1.0)
	ring.damage = maxf(damage, 0.0)
	ring.knockback_speed = maxf(knockback_speed, 0.0)
	ring.knockback_duration = maxf(knockback_duration, 0.0)
	ring.ball_kick_speed = maxf(ball_kick_speed, 0.0)
	field.add_child(ring)
	ring.global_position = unit.global_position
	unit.set_skill_active(slot, true)
	unit.start_skill_cooldown(slot, cooldown)
	return true
