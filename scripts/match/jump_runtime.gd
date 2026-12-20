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
## 连跳链：剩余后续跳跃次数、单跳最大距离、上一次位移向量与时长，以及技能回调对象。
var _chain_active := false
var _chain_left := 0
var _chain_range := 0.0
var _chain_step := Vector2.ZERO
var _chain_duration := 0.0
var _landing_target: Object
var _landing_callback := Callable()
var _hop_started_callback := Callable()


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
		_land()
		return
	owner.velocity = _velocity
	owner.move_and_slide()
	owner.queue_redraw()


## 结束跳跃：清除位移状态并恢复跳跃前的碰撞掩码。
func finish() -> void:
	_remaining = 0.0
	_velocity = Vector2.ZERO
	_slot = -1
	_clear_chain()
	if _mask_disabled and unit != null:
		unit.collision_mask = _saved_collision_mask
		_mask_disabled = false
	if unit != null:
		unit.queue_redraw()


## 一次跳跃正常落地：先恢复碰撞掩码并通知技能结算落地效果；
## 连跳链还有后续跳跃时，在落地这一刻向技能取下一跳的目标向量并开始下一跳，否则结束整条链。
func _land() -> void:
	var owner = unit
	if owner == null:
		return
	var landed_slot := _slot
	_remaining = 0.0
	_velocity = Vector2.ZERO
	if _mask_disabled:
		owner.collision_mask = _saved_collision_mask
		_mask_disabled = false
	var callback_target := _landing_target
	var callback := _landing_callback
	var continues := _chain_active and _chain_left > 0
	if continues:
		_chain_left -= 1
	# 先结算当前落地的攻击与表现，再读取落点时的最新鼠标 / AI 目标开始下一跳。
	if callback_target != null and is_instance_valid(callback_target) and callback.is_valid():
		callback.call(owner, landed_slot)
	if continues and owner != null and is_instance_valid(owner):
		var next_offset := Vector2.ZERO
		if callback_target != null and is_instance_valid(callback_target) and callback_target.has_method("choose_next_hop_offset"):
			next_offset = callback_target.choose_next_hop_offset(
				owner, landed_slot, _chain_left, _chain_range)
		if next_offset.is_zero_approx():
			next_offset = _chain_step
		_chain_step = next_offset.limit_length(_chain_range)
		if not _chain_step.is_zero_approx() and _begin_hop(
			_chain_step, _chain_range, _chain_duration, landed_slot
		):
			return
	_clear_chain()
	_slot = -1
	if owner != null and is_instance_valid(owner):
		owner.velocity = Vector2.ZERO
		owner.queue_redraw()


## 清空连跳链与落地回调；普通跳跃、被打断或重新开球时调用。
func _clear_chain() -> void:
	_chain_active = false
	_chain_left = 0
	_chain_range = 0.0
	_chain_step = Vector2.ZERO
	_chain_duration = 0.0
	_landing_target = null
	_landing_callback = Callable()
	_hop_started_callback = Callable()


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


## 当前是否处于带后续落点决策的连跳链中（包括最后一跳）。
func is_chained() -> bool:
	return _chain_active and is_active()


## 当前连跳链还剩几次后续跳跃；最后一次跳跃期间为 0。
func get_chain_left() -> int:
	return _chain_left


## 本次跳跃的起点、落点与来源栏位；供占位表现与调试替换读取。
func get_start_position() -> Vector2:
	return _start_position


func get_target_position() -> Vector2:
	return _target


func get_slot() -> int:
	return _slot


## 向射程内的指定落点开始一次跳跃；期间不会受到攻击、仍可击打，并可越过墙体。
## target_offset 是相对起点的落点向量，长度超过 cast_range 时夹在射程边缘；
## 落点交给地形查询，若目标不可站立则在场内沿该方向就近调整，实际滞空时间恒为 duration。
func start(target_offset: Vector2, cast_range: float, duration: float, skill_slot: int = -1) -> bool:
	var owner = unit
	if (
		owner == null
		or target_offset.is_zero_approx()
		or cast_range <= 0.0
		or duration <= 0.0
	):
		return false

	# 上一次跳跃若尚未结束，先落到它的目标点，避免从半空继续起跳。
	if is_active():
		owner.global_position = _target
	finish()
	return _begin_hop(target_offset, cast_range, duration, skill_slot)


## 连跳：第一跳按 target_offset 的方向与距离起跳（每跳最多 cast_range），
## 每次正常落地调用 landing_owner.on_hop_landed(owner, slot)；还有后续跳跃时，
## 在该次落地调用 landing_owner.choose_next_hop_offset(...) 重新取落点，再继续下一跳。
## 跳跃被打断、单位重置或重新开球会取消剩余跳跃，不补发落地回调。
func start_chained(
	target_offset: Vector2, cast_range: float, duration: float,
	hop_count: int, skill_slot: int, landing_owner: Object
) -> bool:
	var owner = unit
	if (
		owner == null
		or target_offset.is_zero_approx()
		or cast_range <= 0.0
		or duration <= 0.0
		or hop_count <= 0
	):
		return false
	if is_active():
		owner.global_position = _target
	finish()
	var step := target_offset.limit_length(cast_range)
	if step.is_zero_approx():
		return false
	_chain_left = maxi(hop_count - 1, 0)
	_chain_active = true
	_chain_range = cast_range
	_chain_step = step
	_chain_duration = duration
	_landing_target = landing_owner
	if landing_owner != null and landing_owner.has_method("on_hop_landed"):
		_landing_callback = Callable(landing_owner, "on_hop_landed")
	if landing_owner != null and landing_owner.has_method("on_hop_started"):
		_hop_started_callback = Callable(landing_owner, "on_hop_started")
	if not _begin_hop(step, cast_range, duration, skill_slot):
		_clear_chain()
		return false
	return true


## 执行单次跳跃位移；不重置连跳链。地形落点规则与普通跳跃相同。
func _begin_hop(target_offset: Vector2, cast_range: float, duration: float, skill_slot: int) -> bool:
	var owner = unit
	if (
		owner == null
		or target_offset.is_zero_approx()
		or cast_range <= 0.0
		or duration <= 0.0
	):
		return false
	owner._finish_fly_kick()
	owner._finish_dash()
	owner._finish_rocket_charge()

	var requested_offset := target_offset.limit_length(cast_range)
	var jump_distance := requested_offset.length()
	var jump_direction := requested_offset / jump_distance
	var target_position: Vector2 = owner.global_position + requested_offset
	if owner.terrain_map != null:
		target_position = owner.terrain_map.find_jump_landing(
			owner.global_position, jump_direction, jump_distance, owner.get_body_radius(), cast_range)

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
	if not _mask_disabled:
		_saved_collision_mask = owner.collision_mask
		owner.collision_mask = 0
		_mask_disabled = true
	owner.move_direction = Vector2.ZERO
	owner.facing = jump_direction
	owner.queue_redraw()
	if _chain_active and _hop_started_callback.is_valid():
		_hop_started_callback.call(
			owner, skill_slot, _target, _start_position, cast_range, duration, _chain_step)
	return true
