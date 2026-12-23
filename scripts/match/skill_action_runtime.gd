class_name SkillActionRuntime
extends RefCounted

## 单位级技能动作运行时：管理前摇/蓄力的行动锁、按住与松开、蓄力计时和延迟释放。
## 不保存技能栏位或冷却；具体技能通过 Unit 的公开接口开始/结束本次动作。

var _unit_ref: WeakRef
var unit:
	get:
		return _unit_ref.get_ref() if _unit_ref != null else null

## 站定类技能（如重拳前摇）的行动锁；token 用于在被打断或重置后识别失效。
var _action_lock_active := false
var _action_lock_token := 0
var _action_lock_slot := -1
## 行动锁期间的移动速度倍率；0 表示完全站定。
var _action_lock_move_multiplier := 0.0

## 按住蓄力技能（如超新星）的当前状态；蓄力期间同样处于行动锁中。
var _charge_active := false
var _charge_slot := -1
var _charge_token := 0
var _charge_direction := Vector2.RIGHT
## 蓄力期间希望逐步转向的目标方向；零向量表示没有新的瞄准目标，保持当前方向。
var _charge_aim_target := Vector2.ZERO
var _charge_elapsed := 0.0
## 蓄力技能在火箭冲撞减速期间松开时，等减速结束再按松开时的蓄力量释放。
var _hold_release_pending := false
var _pending_hold_slot := -1
var _pending_hold_direction := Vector2.RIGHT
var _pending_hold_elapsed := 0.0
var _pending_hold_token := 0


## 由所属 Unit 创建时绑定。
func bind(owner) -> void:
	_unit_ref = weakref(owner)


## 当前是否存在行动锁。
func has_action_lock() -> bool:
	return _action_lock_active


## 当前行动锁来源的技能栏位。
func get_action_lock_slot() -> int:
	return _action_lock_slot


## 当前行动锁允许的移动速度倍率；0 表示站定。
func get_action_lock_move_multiplier() -> float:
	return _action_lock_move_multiplier


## 开始按住蓄力：仅对需要按住语义的技能生效；通过硬门槛后交给技能开始蓄力。
## 火箭冲撞期间非近战蓄力技能会先进入惯性减速；非位移近战蓄力不停止冲撞。
func begin_hold(slot: int, direction: Vector2 = Vector2.ZERO) -> bool:
	var owner = unit
	if owner == null or slot < 0 or slot >= owner.get_skill_slot_count() or owner.is_skill_use_locked():
		return false
	var skill: Skill = owner.get_skill(slot)
	if skill == null or not skill.uses_hold():
		return false
	if owner.get_skill_cooldown_left(slot) > 0.0 or owner.is_skill_active(slot):
		return false
	if owner.is_rocket_charge_active():
		if slot == owner._rocket_charge.slot:
			return false
		if skill.has_tag(Skill.TAG_MELEE):
			if skill.has_tag(Skill.TAG_MOVEMENT):
				return false
		else:
			owner._start_rocket_deceleration()

	var hold_direction: Vector2 = direction.normalized() if not direction.is_zero_approx() else owner.facing.normalized()
	if hold_direction.is_zero_approx():
		hold_direction = Vector2.RIGHT
	return skill.begin_hold(owner, slot, hold_direction)


## 松开蓄力技能：按已蓄力时间交给技能结算，并结束本次行动锁。
func release_hold(slot: int, direction: Vector2 = Vector2.ZERO) -> bool:
	var owner = unit
	if owner == null or not _charge_active or _charge_slot != slot:
		return false
	if slot < 0 or slot >= owner.get_skill_slot_count():
		clear_charge()
		return false
	var skill: Skill = owner.get_skill(slot)
	if skill == null:
		clear_charge()
		return false

	var elapsed := _charge_elapsed
	var token := _charge_token
	var release_direction: Vector2 = direction.normalized() if not direction.is_zero_approx() else _charge_direction
	if owner.is_rocket_charge_decelerating() and not skill.has_tag(Skill.TAG_MELEE):
		_hold_release_pending = true
		_pending_hold_slot = slot
		_pending_hold_direction = release_direction
		_pending_hold_elapsed = elapsed
		_pending_hold_token = token
		return true
	clear_charge()
	var released := skill.release_hold(owner, slot, release_direction, elapsed)
	if released and owner != null:
		owner._on_skill_release_succeeded(slot, skill)
	if is_action_active(token):
		end_action(token)
	return released


## 指定栏位当前是否正在蓄力。
func is_charging(slot: int) -> bool:
	return _charge_active and _charge_slot == slot


## 当前是否有任一栏位处于按住蓄力（不区分是否同时持有站定行动锁）。
func has_charge() -> bool:
	return _charge_active


## 指定栏位已蓄力的时间，单位：秒；未在蓄力时返回 0。
func get_charge_elapsed(slot: int) -> float:
	if not is_charging(slot):
		return 0.0
	return _charge_elapsed


## 设置蓄力期间的瞄准目标方向；仅对当前蓄力生效，实际方向由 tick 按技能允许的角速度逐步转向。
func set_charge_aim(direction: Vector2) -> void:
	if not _charge_active or direction.is_zero_approx():
		return
	_charge_aim_target = direction.normalized()


## 指定栏位当前实际瞄准方向；松开时未另给方向就用它释放。未蓄力时返回零向量。
func get_charge_direction(slot: int) -> Vector2:
	if not is_charging(slot):
		return Vector2.ZERO
	return _charge_direction


## 由蓄力技能在进入行动锁后调用，登记本次蓄力状态。
func start_charge(slot: int, token: int, direction: Vector2) -> void:
	var owner = unit
	if owner == null:
		return
	_charge_active = true
	_charge_slot = slot
	_charge_token = token
	_charge_direction = direction
	_charge_aim_target = Vector2.ZERO
	_charge_elapsed = 0.0
	_hold_release_pending = false
	if slot >= 0 and slot < owner.get_skill_slot_count():
		owner.set_skill_active(slot, true)


## 推进蓄力时间；蓄力时长本身由具体技能按参数换算范围。
func tick(delta: float) -> void:
	if _charge_active and not _hold_release_pending:
		_charge_elapsed += delta
		_turn_charge_aim(delta)


## 蓄力瞄准向目标方向逐步转向；转向速度由具体技能决定，0 表示不自动转向。
func _turn_charge_aim(delta: float) -> void:
	if _charge_aim_target.is_zero_approx():
		return
	var owner = unit
	if owner == null or _charge_slot < 0 or _charge_slot >= owner.get_skill_slot_count():
		return
	var skill: Skill = owner.get_skill(_charge_slot)
	if skill == null:
		return
	var max_step := maxf(skill.get_charge_aim_turn_rate(), 0.0) * maxf(delta, 0.0)
	if max_step <= 0.0:
		return
	var turn := clampf(_charge_direction.angle_to(_charge_aim_target), -max_step, max_step)
	_charge_direction = _charge_direction.rotated(turn).normalized()


## 清除蓄力登记与对应栏位的生效标记；不改变冷却。
func clear_charge() -> void:
	var owner = unit
	if owner != null and _charge_active and _charge_slot >= 0 and _charge_slot < owner.get_skill_slot_count():
		owner.set_skill_active(_charge_slot, false)
	_charge_active = false
	_charge_slot = -1
	_charge_token = 0
	_charge_direction = Vector2.RIGHT
	_charge_aim_target = Vector2.ZERO
	_charge_elapsed = 0.0
	_hold_release_pending = false
	_pending_hold_slot = -1
	_pending_hold_direction = Vector2.RIGHT
	_pending_hold_elapsed = 0.0
	_pending_hold_token = 0


## 火箭冲撞减速结束时结算先前松开的非近战蓄力技能：按松开时的蓄力量释放。
func finish_pending_release() -> void:
	var owner = unit
	if owner == null or not _hold_release_pending:
		return
	if not _charge_active or _charge_slot != _pending_hold_slot:
		clear_charge()
		return
	var slot := _pending_hold_slot
	var direction := _pending_hold_direction
	var elapsed := _pending_hold_elapsed
	var token := _pending_hold_token
	clear_charge()
	var skill: Skill = owner.get_skill(slot)
	if skill != null:
		var released := skill.release_hold(owner, slot, direction, elapsed)
		if released:
			owner._on_skill_release_succeeded(slot, skill)
	if is_action_active(token):
		end_action(token)


## 进入前摇等行动锁定状态；成功返回非零 token，失败返回 0。slot 记录来源技能栏位。
## move_speed_multiplier 为行动锁期间允许的移动速度倍率，0 表示站定且不接受移动输入。
func begin_action(slot: int = -1, move_speed_multiplier: float = 0.0) -> int:
	var owner = unit
	if owner == null or owner.is_skill_use_locked():
		return 0
	_action_lock_slot = slot
	_action_lock_move_multiplier = clampf(move_speed_multiplier, 0.0, 1.0)
	_action_lock_token += 1
	_action_lock_active = true
	owner.move_direction = Vector2.ZERO
	owner.velocity = Vector2.ZERO
	return _action_lock_token


## 结束指定 token 的行动锁定；token 已失效时忽略。
func end_action(token: int) -> void:
	if is_action_active(token):
		_action_lock_active = false
		_action_lock_slot = -1
		_action_lock_move_multiplier = 0.0


## 指定 token 的行动锁定是否仍然有效。
func is_action_active(token: int) -> bool:
	return _action_lock_active and token == _action_lock_token


## 让当前行动锁定失效；被打断或重新开球时调用，之后的延迟效果会据此取消。
## 若正在蓄力，同时取消蓄力并通知技能（不会开始冷却）。
func cancel() -> void:
	var owner = unit
	if _charge_active and owner != null:
		var slot := _charge_slot
		var skill: Skill = null
		if slot >= 0 and slot < owner.get_skill_slot_count():
			skill = owner.get_skill(slot)
		clear_charge()
		if skill != null:
			skill.cancel_hold(owner, slot)
	_action_lock_active = false
	_action_lock_slot = -1
	_action_lock_move_multiplier = 0.0
	_action_lock_token += 1


## 调试替换技能栏位时取消来自该栏位的行动锁/蓄力；返回是否取消了对应状态。
func cancel_for_slot(slot: int) -> bool:
	var charge_matches := _charge_active and _charge_slot == slot
	var action_matches := _action_lock_active and _action_lock_slot == slot
	if not charge_matches and not action_matches:
		return false
	if charge_matches and action_matches:
		cancel()
		return true
	var owner = unit
	if charge_matches:
		var skill: Skill = null
		if owner != null and slot >= 0 and slot < owner.get_skill_slot_count():
			skill = owner.get_skill(slot)
		clear_charge()
		if owner != null and skill != null:
			skill.cancel_hold(owner, slot)
		return true
	_action_lock_active = false
	_action_lock_slot = -1
	_action_lock_move_multiplier = 0.0
	_action_lock_token += 1
	return true
