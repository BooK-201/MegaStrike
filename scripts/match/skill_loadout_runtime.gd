class_name SkillLoadoutRuntime
extends RefCounted

## 单位的技能栏位运行时：管理技能引用、冷却、生效标记、热量与炮台登记。
## 只保存/推进技能状态，不决定技能何时释放；释放门槛与技能激活仍由 Unit 与技能资源负责。

const SLOT_COUNT := 2

var _unit_ref: WeakRef
var unit:
	get:
		return _unit_ref.get_ref() if _unit_ref != null else null

## 两个技能栏位解析出的技能；null 表示空栏位或找不到对应技能。
var _slots: Array[Skill] = [null, null]
## 各技能栏位的剩余冷却；不随开球或进球重置。
var _cooldown_left: Array[float] = [0.0, 0.0]
## 各技能栏位是否正在持续生效（如加速、蓄力）；生效期间不能再次释放该栏位。
var _active: Array[bool] = [false, false]
## 每个技能栏位独立的热量值；只有装备过载类技能的栏位会积攒与消耗。
var _heat: Array[float] = [0.0, 0.0]
## 当前由本单位召唤且仍存活的炮台；用于限制同时存在数量与 AI 观测。
var _active_turrets: Array[Node] = []


## 由所属 Unit 创建时绑定。
func bind(owner) -> void:
	_unit_ref = weakref(owner)


## 按角色快照配置两个技能栏位；必须在单位加入场景树前调用。
func configure(skill_ids: Array[StringName], table: SkillTable) -> void:
	for index in range(SLOT_COUNT):
		var skill_id := &""
		if index < skill_ids.size():
			skill_id = skill_ids[index]
		_slots[index] = null
		if table != null and skill_id != &"":
			_slots[index] = table.get_by_id(skill_id)
		_cooldown_left[index] = 0.0
		_active[index] = false
		_heat[index] = 0.0


func slot_count() -> int:
	return SLOT_COUNT


func get_skill(slot: int) -> Skill:
	if slot < 0 or slot >= _slots.size():
		return null
	return _slots[slot]


func get_cooldown(slot: int) -> float:
	if slot < 0 or slot >= _cooldown_left.size():
		return 0.0
	return _cooldown_left[slot]


func is_active(slot: int) -> bool:
	if slot < 0 or slot >= _active.size():
		return false
	return _active[slot]


func set_active(slot: int, value: bool) -> void:
	if slot >= 0 and slot < _active.size():
		_active[slot] = value


func clear_active() -> void:
	for index in range(_active.size()):
		_active[index] = false


func start_cooldown(slot: int, seconds: float) -> void:
	if slot < 0 or slot >= _cooldown_left.size():
		return
	_cooldown_left[slot] = maxf(seconds, 0.0)


## 技能冷却只在单位物理处理运行时推进；开球/进球冻结期间暂停，但剩余时间保留。
func tick_cooldowns(delta: float) -> void:
	for index in range(_cooldown_left.size()):
		_cooldown_left[index] = maxf(_cooldown_left[index] - delta, 0.0)


## 比赛调试作弊用：把全部技能栏位的剩余冷却清零；不取消生效中的效果或热量。
func clear_cooldowns() -> void:
	for index in range(_cooldown_left.size()):
		_cooldown_left[index] = 0.0


## 减少所有技能栏位的当前剩余冷却（下限为 0）；不储备尚未开始的冷却，不影响生效状态、热量或基础冷却。
func reduce_cooldowns(amount: float) -> void:
	if amount <= 0.0:
		return
	for index in range(_cooldown_left.size()):
		_cooldown_left[index] = maxf(_cooldown_left[index] - amount, 0.0)


func get_heat(slot: int) -> float:
	if slot < 0 or slot >= _heat.size():
		return 0.0
	return _heat[slot]


func get_max_heat(slot: int) -> float:
	var skill := get_skill(slot) as OverdriveSkill
	if skill == null:
		return 0.0
	return maxf(skill.max_heat, 0.0)


## 指定栏位热量占上限的比例；没有热量技能时返回 -1，供 HUD 判断是否显示热量条。
func get_heat_ratio() -> float:
	for slot in range(_slots.size()):
		var skill := _slots[slot] as OverdriveSkill
		if skill == null:
			continue
		var maximum := maxf(skill.max_heat, 0.0)
		if maximum <= 0.0:
			return 0.0
		return clampf(get_heat(slot) / maximum, 0.0, 1.0)
	return -1.0


## 增加指定栏位的热量并夹在上限内；栏位生效中时不积攒。
func add_heat(slot: int, amount: float) -> float:
	if slot < 0 or slot >= _heat.size() or amount <= 0.0 or is_active(slot):
		return get_heat(slot)
	var maximum := get_max_heat(slot)
	if maximum <= 0.0:
		return 0.0
	_heat[slot] = minf(_heat[slot] + amount, maximum)
	if unit != null:
		unit.queue_redraw()
	return _heat[slot]


## 消耗指定栏位的热量；不足时不消耗并返回 false。
func consume_heat(slot: int, amount: float) -> bool:
	if slot < 0 or slot >= _heat.size() or amount < 0.0:
		return false
	if _heat[slot] + 0.0001 < amount:
		return false
	_heat[slot] = maxf(_heat[slot] - amount, 0.0)
	if unit != null:
		unit.queue_redraw()
	return true


## 推进过载类技能的热量：正常时随时间积攒到上限，加速期间持续消耗并在耗尽时恢复正常。
func tick_heat(delta: float) -> void:
	var owner = unit
	if owner == null:
		return
	for slot in range(_slots.size()):
		var skill := _slots[slot] as OverdriveSkill
		if skill == null or slot >= _heat.size():
			continue
		var maximum := maxf(skill.max_heat, 0.0)
		if maximum <= 0.0:
			_heat[slot] = 0.0
			continue
		var previous := _heat[slot]
		var drain_rate: float = owner._speed_boost.get_heat_driven_drain_rate(slot)
		if drain_rate >= 0.0:
			_heat[slot] = maxf(previous - drain_rate * delta, 0.0)
			if not is_equal_approx(previous, _heat[slot]):
				owner.queue_redraw()
			if _heat[slot] <= 0.0:
				_heat[slot] = 0.0
				owner._speed_boost.finish_heat_driven_boost(slot)
			continue
		_heat[slot] = minf(_heat[slot] + maxf(skill.heat_gain_per_second, 0.0) * delta, maximum)
		if not is_equal_approx(previous, _heat[slot]):
			owner.queue_redraw()


## 普通击打命中球时为已装备且未生效的过载类技能积攒热量。
func gain_ball_hit_heat() -> void:
	for slot in range(_slots.size()):
		var skill := _slots[slot] as OverdriveSkill
		if skill == null or is_active(slot):
			continue
		add_heat(slot, skill.heat_gain_on_ball_hit)


## 调试替换：清空该栏位旧冷却、热量与生效标记并写入新技能。
func replace_slot(slot: int, skill: Skill) -> void:
	if slot < 0 or slot >= _slots.size():
		return
	_active[slot] = false
	_cooldown_left[slot] = 0.0
	_heat[slot] = 0.0
	_slots[slot] = skill


func register_turret(turret: Node) -> void:
	if turret == null:
		return
	if not _active_turrets.has(turret):
		_active_turrets.append(turret)


func unregister_turret(turret: Node) -> void:
	_active_turrets.erase(turret)


## 当前仍存活的己方炮台数量。
func get_active_turret_count() -> int:
	for index in range(_active_turrets.size() - 1, -1, -1):
		if not is_instance_valid(_active_turrets[index]):
			_active_turrets.remove_at(index)
	return _active_turrets.size()


func clear_turrets() -> void:
	_active_turrets.clear()
