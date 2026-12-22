class_name RollingAttackSkill
extends Skill

## 滚动出击：朝瞄准方向缓慢滚动，方向锁定；碰到敌人、球或墙时立刻停下，
## 对周围一圈结算重攻击（并显示攻击范围）且把范围内的球直接停住，随后进入短暂后摇。
## 时间结束时也会停下，但不触发范围攻击，也没有后摇。

@export_group("滚动出击")
## 滚动速度，单位：像素/秒。
@export var roll_speed: float = 110.0
## 最长滚动时间，单位：秒。
@export var roll_duration: float = 2.0
## 接触触发后，以自身为中心结算重攻击、停球的圆形半径。
@export var attack_radius: float = 48.0
## 接触触发后对敌方角色与炮台造成的伤害。
@export var damage: float = 42.0
## 重攻击击退初速度，单位：像素/秒。
@export var knockback_speed: float = 260.0
## 重攻击击退持续时间，单位：秒。
@export var knockback_duration: float = 0.3
## 接触触发（含撞墙）后的技能后摇时间，期间无法移动或使用技能；单位：秒。
@export var recovery_duration: float = 0.5
## 接触触发时攻击范围可视化效果的持续时间，单位：秒。
@export var hit_visual_duration: float = 0.2


## 朝指定方向开始滚动并立即开始冷却；方向在本次滚动中不可改变。
func activate(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false
	var roll_direction := direction.normalized() if not direction.is_zero_approx() else unit.facing.normalized()
	if roll_direction.is_zero_approx():
		return false
	var started := unit.start_roll_attack(
		roll_direction, maxf(roll_speed, 0.0), maxf(roll_duration, 0.0), maxf(damage, 0.0),
		maxf(attack_radius, 0.0), maxf(knockback_speed, 0.0), maxf(knockback_duration, 0.0),
		maxf(recovery_duration, 0.0), maxf(hit_visual_duration, 0.0), slot)
	if not started:
		return false
	unit.start_skill_cooldown(slot, cooldown)
	return true


## 未触发接触时最多能滚出的距离；供 AI 与预览判断。
func get_max_distance() -> float:
	return maxf(roll_speed, 0.0) * maxf(roll_duration, 0.0)
