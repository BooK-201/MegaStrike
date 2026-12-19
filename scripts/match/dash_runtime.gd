class_name DashRuntime
extends RefCounted

## 盾击等短距离突进的每单位运行时：管理固定方向位移、撞墙与时间结束。
## 只修改所属单位的位置、速度与朝向，不读取输入、不参与 AI 决策。

var _unit_ref: WeakRef
var unit:
	get:
		return _unit_ref.get_ref() if _unit_ref != null else null

var _remaining := 0.0
var _velocity := Vector2.ZERO
var _direction := Vector2.RIGHT
var _slot := -1


## 由所属 Unit 创建时绑定。
func bind(owner) -> void:
	_unit_ref = weakref(owner)


## 推进短距离突进；撞墙或时间结束后停止。
func update(delta: float) -> void:
	var owner = unit
	if owner == null or not is_active():
		return
	_remaining = maxf(_remaining - delta, 0.0)
	owner.velocity = _velocity
	owner.move_and_slide()
	if _remaining <= 0.0 or owner.get_slide_collision_count() > 0:
		finish()


## 开始一段固定方向的短距离突进；不携带攻击，撞墙或时间结束后停止。
func start(direction: Vector2, speed: float, duration: float, skill_slot: int = -1) -> bool:
	var owner = unit
	if owner == null or direction.is_zero_approx() or speed <= 0.0 or duration <= 0.0:
		return false

	owner._settle_jump_at_landing()
	owner._finish_fly_kick()
	owner._finish_rocket_charge()
	finish()
	owner._cancel_skill_action()
	owner._knockback_start_velocity = Vector2.ZERO
	owner._knockback_velocity = Vector2.ZERO
	owner._knockback_duration = 0.0
	owner._knockback_remaining = 0.0

	_direction = direction.normalized()
	_velocity = _direction * speed
	_remaining = duration
	_slot = skill_slot
	owner.move_direction = Vector2.ZERO
	owner.facing = _direction
	owner.velocity = _velocity
	return true


## 结束短距离突进并清除位移状态。
func finish() -> void:
	_remaining = 0.0
	_velocity = Vector2.ZERO
	_slot = -1


## 调试替换技能栏位时取消来自该栏位的突进。
func finish_for_slot(skill_slot: int) -> bool:
	if not is_active() or _slot != skill_slot:
		return false
	finish()
	return true


## 是否当前处于短距离突进中。
func is_active() -> bool:
	return _remaining > 0.0
