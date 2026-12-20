class_name SkillIceSpikeVolley
extends Node2D

## 冰锥连发器：蓄力后快速发射三枚独立冰锥。玩家按住技能期间由 Player 的预览显示瞄准，
## 松开后仍可按当前鼠标方向转向，但每帧转角受 max_turn_radians_per_second 限制；
## AI 的方向在松开时确定，发射期间保持不变，不会在极短时间内向多个方向精准散射。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"

var owner_unit: Unit
var source_slot := -1
var direction := Vector2.RIGHT
var spike_count := 3
var shot_interval := 0.09
var projectile_speed := 320.0
var max_distance := 260.0
var radius := 5.0
var damage := 14.0
var knockback_speed := 220.0
var knockback_duration := 0.24
var ball_kick_speed := 0.0
var freeze_duration := 1.0
var freeze_slow := 0.28
var max_turn_radians_per_second := 2.4

var _shots_left := 0
var _timer := 0.0
var _dismissed := false


func _ready() -> void:
	add_to_group(EFFECT_GROUP_NAME)
	_shots_left = maxi(spike_count, 0)
	_timer = 0.0
	if _shots_left <= 0:
		_finish()


func _physics_process(delta: float) -> void:
	if _dismissed:
		return
	if owner_unit == null or not is_instance_valid(owner_unit):
		_finish()
		return
	_update_player_aim(delta)
	_timer -= delta
	while _shots_left > 0 and _timer <= 0.0:
		if not _fire_spike():
			_finish()
			return
		_shots_left -= 1
		_timer += maxf(shot_interval, 0.02)
	if _shots_left <= 0:
		_finish()


## 只有本地玩家在发射途中继续用鼠标微调；AI 不重算方向，保持出手时选定的方向。
func _update_player_aim(delta: float) -> void:
	var player := owner_unit as Player
	if player == null or not player.input_enabled:
		return
	var desired := player.get_global_mouse_position() - player.global_position
	if desired.is_zero_approx():
		return
	desired = desired.normalized()
	var max_step := maxf(max_turn_radians_per_second, 0.0) * maxf(delta, 0.0)
	var turn := clampf(direction.angle_to(desired), -max_step, max_step)
	direction = direction.rotated(turn).normalized()
	owner_unit.facing = direction


func _fire_spike() -> bool:
	if owner_unit == null or not is_instance_valid(owner_unit):
		return false
	var field := get_parent()
	if field == null:
		return false
	var spike := SkillIceSpike.new()
	spike.name = "SkillIceSpike"
	spike.owner_unit = owner_unit
	spike.source_slot = source_slot
	spike.direction = direction
	spike.speed = projectile_speed
	spike.max_distance = max_distance
	spike.radius = radius
	spike.damage = damage
	spike.knockback_speed = knockback_speed
	spike.knockback_duration = knockback_duration
	spike.ball_kick_speed = ball_kick_speed
	spike.freeze_duration = freeze_duration
	spike.freeze_slow = freeze_slow
	field.add_child(spike)
	spike.global_position = owner_unit.global_position + direction * (owner_unit.get_body_radius() + radius + 2.0)
	return true


func _finish() -> void:
	if _dismissed:
		return
	_dismissed = true
	set_physics_process(false)
	queue_free()


## 重新开球或调试替换技能栏位时停止后续发射。
func dismiss() -> void:
	_finish()
