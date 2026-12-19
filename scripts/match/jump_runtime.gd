class_name JumpRuntime
extends RefCounted

## 跳跃技能的每单位运行时：管理空中位移、落点、碰撞掩码与无敌状态。
## 只修改所属单位的位置、速度、碰撞掩码，不读取输入、不参与 AI 决策。

var _unit_ref: WeakRef
var unit:
	get:
		return _unit_ref.get_ref() if _unit_ref != null else null

var _velocity := Vector2.ZERO
var _start_position := Vector2.ZERO
var _target := Vector2.ZERO
var _remaining := 0.0
var _slot := -1
var _saved_collision_mask := 0
var _mask_disabled := false


## 由所属 Unit 创建时绑定。
func bind(owner) -> void:
	_unit_ref = weakref(owner)


## 推进跳跃位移；期间碰撞掩码为 0，可直接越过墙体，到点后精确落到已校验的落点。
func update(delta: float) -> void:
	var owner = unit
	if owner == null or not is_active():
		return
	_remaining -= delta
	if _remaining <= 0.0:
		owner.global_position = _target
		finish()
		owner.velocity = Vector2.ZERO
		return
	owner.velocity = _velocity
	owner.move_and_slide()
	owner.queue_redraw()


## 结束跳跃：清除位移状态并恢复跳跃前的碰撞掩码。
func finish() -> void:
	_remaining = 0.0
	_velocity = Vector2.ZERO
	_slot = -1
	if _mask_disabled and unit != null:
		unit.collision_mask = _saved_collision_mask
		_mask_disabled = false
	if unit != null:
		unit.queue_redraw()


## 若仍在空中，先落到目标点再结束；供其他位移或冲撞开始前统一收尾。
func settle_and_finish() -> void:
	var owner = unit
	if owner != null and is_active():
		owner.global_position = _target
	finish()


## 调试替换技能栏位时取消来自该栏位的跳跃，并先落到目标点。
func finish_for_slot(skill_slot: int) -> bool:
	if not is_active() or _slot != skill_slot:
		return false
	settle_and_finish()
	return true


## 是否处于跳跃空中阶段。
func is_active() -> bool:
	return _remaining > 0.0


## 本次跳跃的起点、落点与来源栏位；供占位表现与调试替换读取。
func get_start_position() -> Vector2:
	return _start_position


func get_target_position() -> Vector2:
	return _target


func get_slot() -> int:
	return _slot


## 向指定方向开始一次快速跳跃；期间不会受到攻击、仍可击打，并可越过墙体。
## 落点交给地形查询；目标在墙内时沿跳跃方向就近调整到可站立位置。
func start(direction: Vector2, speed: float, duration: float, skill_slot: int = -1) -> bool:
	var owner = unit
	if owner == null or direction.is_zero_approx() or speed <= 0.0 or duration <= 0.0:
		return false

	# 上一次跳跃若尚未结束，先落到它的目标点，避免从半空继续起跳。
	if is_active():
		owner.global_position = _target
	finish()
	owner._finish_fly_kick()
	owner._finish_dash()
	owner._finish_rocket_charge()

	var jump_direction := direction.normalized()
	var jump_distance := speed * duration
	var target_position: Vector2 = owner.global_position + jump_direction * jump_distance
	if owner.terrain_map != null:
		target_position = owner.terrain_map.find_jump_landing(
			owner.global_position, jump_direction, jump_distance, owner.get_body_radius())

	owner._cancel_skill_action()
	owner._knockback_start_velocity = Vector2.ZERO
	owner._knockback_velocity = Vector2.ZERO
	owner._knockback_duration = 0.0
	owner._knockback_remaining = 0.0
	_target = target_position
	_start_position = owner.global_position
	_velocity = (target_position - owner.global_position) / duration
	_remaining = duration
	_slot = skill_slot
	_saved_collision_mask = owner.collision_mask
	owner.collision_mask = 0
	_mask_disabled = true
	owner.move_direction = Vector2.ZERO
	owner.facing = jump_direction
	owner.queue_redraw()
	return true
