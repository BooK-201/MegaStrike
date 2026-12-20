class_name FlyingKickSkill
extends Skill

## 飞踢：沿瞄准方向冲刺一段距离；冲刺路径形成的矩形区域内的球与敌方角色各受到一次攻击。
## 冲刺期间无法行动；撞墙或冲刺时间结束后停止。

@export_group("飞踢")
## 冲刺速度，单位：像素/秒。
@export var kick_speed: float = 520.0
## 冲刺持续时间，单位：秒。
@export var kick_duration: float = 0.18
## 命中角色时造成的伤害。
@export var damage: float = 18.0
## 命中角色时的击退速度，单位：像素/秒。
@export var knockback_speed: float = 260.0
## 命中角色时的击退持续时间，单位：秒。
@export var knockback_duration: float = 0.25
## 命中球时赋予球的击飞速度，单位：像素/秒。
@export var ball_kick_speed: float = 280.0
## 命中矩形在角色体型半径之外额外增加的半宽，单位：像素。
@export var hit_radius_padding: float = 10.0


## 开始飞踢冲刺并立即开始冷却。
func activate(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false

	var kick_direction := direction.normalized() if not direction.is_zero_approx() else unit.facing.normalized()
	if kick_direction.is_zero_approx():
		return false

	var started := unit.start_fly_kick(
		kick_direction, maxf(kick_speed, 0.0), maxf(kick_duration, 0.0),
		maxf(damage, 0.0), maxf(knockback_speed, 0.0), maxf(knockback_duration, 0.0),
		maxf(ball_kick_speed, 0.0), maxf(hit_radius_padding, 0.0), slot)
	if not started:
		return false

	unit.start_skill_cooldown(slot, cooldown)
	return true


## 冲刺距离；供预览与 AI 判断。
func get_dash_distance() -> float:
	return maxf(kick_speed, 0.0) * maxf(kick_duration, 0.0)
