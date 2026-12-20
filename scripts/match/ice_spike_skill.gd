class_name IceSpikeSkill
extends Skill

## 冰锥：按住蓄力，每蓄满一段蓄力时间增加一枚可发射的冰锥，数量从 0 累加到上限；
## 蓄满后可以继续按住蓄力，但数量不再增加；松开时按当前已蓄出的数量快速连射不可穿透的小冰锥。
## 一枚都未蓄出时松开不释放、不进入冷却。每枚冰锥都是重攻击：命中敌方角色造成伤害、击退并叠加冰冻，
## 命中球时沿飞行方向击飞球；蓄力期间显示范围、已蓄出数量与蓄力进度。

const CHARGE_PREVIEW_NAME := "IceSpikeChargePreview"

@export_group("冰锥")
## 每增加一枚冰锥所需的蓄力时间，单位：秒；达到上限后继续蓄力不再增加数量。
@export var charge_time: float = 0.7
## 连续发射的冰锥数量与相邻两枚的间隔。
@export var spike_count: int = 3
@export var shot_interval: float = 0.09
## 单枚冰锥的飞行速度、最大飞行距离与碰撞半径。
@export var projectile_speed: float = 320.0
@export var max_distance: float = 260.0
@export var projectile_radius: float = 5.0
## 单枚冰锥重攻击的伤害、击退速度与击退持续时间。
@export var damage: float = 14.0
@export var knockback_speed: float = 220.0
@export var knockback_duration: float = 0.24
## 重攻击命中球时赋予球的击飞速度，方向沿飞行方向，单位：像素/秒。
@export var ball_kick_speed: float = 280.0
## 每枚冰锥附加的一层冰冻时长与减速比例。
@export var freeze_duration: float = 1.0
@export var freeze_slow: float = 0.28
## 发射期间玩家继续转向、AI 蓄力瞄准跟随目标转向的最大角速度，单位：弧度/秒。
@export var max_turn_radians_per_second: float = 2.4


func activate(_caster: Node2D, _slot: int, _direction: Vector2) -> bool:
	return false


func uses_hold() -> bool:
	return true


## 开始可移动蓄力：只登记蓄力状态并显示预览，不进入站定行动锁；松开前不开始冷却。
func begin_hold(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false
	# token 为 0 表示没有行动锁；蓄力仍会占用技能栏位，其他技能和普通击打暂不可用。
	unit.start_skill_charge(slot, 0, direction)
	_show_charge_preview(unit, slot, direction)
	return true


## 松开后按当前方向生成连发器，随后立即进入冷却。
func release_hold(caster: Node2D, slot: int, direction: Vector2, elapsed: float) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false
	var launch_direction := direction.normalized() if not direction.is_zero_approx() else unit.facing.normalized()
	if launch_direction.is_zero_approx():
		return false
	var fired_count := get_spike_count_for_charge(elapsed)
	if fired_count <= 0:
		_clear_charge_preview(unit)
		return false
	var field := unit.get_parent()
	if field == null:
		return false
	var volley := SkillIceSpikeVolley.new()
	volley.name = "SkillIceSpikeVolley"
	volley.owner_unit = unit
	volley.source_slot = slot
	volley.direction = launch_direction
	volley.spike_count = fired_count
	volley.shot_interval = maxf(shot_interval, 0.02)
	volley.projectile_speed = maxf(projectile_speed, 0.0)
	volley.max_distance = maxf(max_distance, 0.0)
	volley.radius = maxf(projectile_radius, 1.0)
	volley.damage = maxf(damage, 0.0)
	volley.knockback_speed = maxf(knockback_speed, 0.0)
	volley.knockback_duration = maxf(knockback_duration, 0.0)
	volley.ball_kick_speed = maxf(ball_kick_speed, 0.0)
	volley.freeze_duration = maxf(freeze_duration, 0.0)
	volley.freeze_slow = clampf(freeze_slow, 0.0, 0.9)
	volley.max_turn_radians_per_second = maxf(max_turn_radians_per_second, 0.0)
	field.add_child(volley)
	volley.global_position = unit.global_position
	unit.start_skill_cooldown(slot, cooldown)
	return true


## 蓄力被击退或重置打断：预览由 SkillPreview 自行跟随行动锁清理。
func cancel_hold(caster: Node2D, _slot: int) -> void:
	var unit := caster as Unit
	if unit != null:
		_clear_charge_preview(unit)


func _show_charge_preview(unit: Unit, slot: int, direction: Vector2) -> void:
	if unit is Player and (unit as Player).input_enabled:
		return
	var preview := unit.get_node_or_null(CHARGE_PREVIEW_NAME) as SkillPreview
	if preview == null:
		preview = SkillPreview.new()
		preview.name = CHARGE_PREVIEW_NAME
		preview.owner_unit = unit
		unit.add_child(preview)
	preview.follow_charge(self, direction, slot)


func _clear_charge_preview(unit: Unit) -> void:
	if not is_instance_valid(unit):
		return
	var preview := unit.get_node_or_null(CHARGE_PREVIEW_NAME) as SkillPreview
	if preview == null:
		return
	preview.clear_preview()
	unit.remove_child(preview)
	preview.queue_free()


func get_charge_time() -> float:
	return maxf(charge_time, 0.0) * float(maxi(spike_count, 0))


## AI 蓄力瞄准的最大角速度沿用发射转向上限：蓄力时逐步跟随预判目标，不瞬转。
func get_charge_aim_turn_rate() -> float:
	return maxf(max_turn_radians_per_second, 0.0)


## 已蓄力 elapsed 秒时当前可以发射的冰锥数量：从 0 开始，每隔 charge_time 增加一枚，不超过上限。
func get_spike_count_for_charge(elapsed: float) -> int:
	var interval := maxf(charge_time, 0.0001)
	var charged := int(floor(maxf(elapsed, 0.0) / interval + 0.0001))
	return clampi(charged, 0, maxi(spike_count, 0))


func get_max_travel_distance() -> float:
	return maxf(max_distance, 0.0)
