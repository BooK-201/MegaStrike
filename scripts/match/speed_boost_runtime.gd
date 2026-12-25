class_name SpeedBoostRuntime
extends RefCounted

## 加速效果的每单位运行时：管理有时限的加速与由热量维持的过载加速。
## 栏位加速自然到期或被清除时结束对应生效标记并开始该栏位冷却；外部加速不占用栏位，也不触发冷却。

var _unit_ref: WeakRef
var unit:
	get:
		return _unit_ref.get_ref() if _unit_ref != null else null

## 正在生效的加速项；每项含倍率、剩余时长、栏位与结束后冷却。
var _boosts: Array[Dictionary] = []


## 由所属 Unit 创建时绑定。
func bind(owner) -> void:
	_unit_ref = weakref(owner)


## 是否至少有一项加速正在生效。
func is_active() -> bool:
	return not _boosts.is_empty()


## 推进有时限的加速效果；热量维持的过载加速由热量推进逻辑结束。
func tick(delta: float) -> void:
	for index in range(_boosts.size() - 1, -1, -1):
		var boost: Dictionary = _boosts[index]
		if bool(boost.get("heat_driven", false)):
			continue
		boost["remaining"] = float(boost["remaining"]) - delta
		if float(boost["remaining"]) > 0.0:
			continue
		_boosts.remove_at(index)
		_finish_boost(boost)


## 结束一项加速效果：栏位效果清除生效标记并开始对应冷却；外部加速不操作技能栏位。
func _finish_boost(boost: Dictionary) -> void:
	var owner = unit
	if owner == null:
		return
	if not bool(boost.get("external", false)):
		var slot := int(boost["slot"])
		owner.set_skill_active(slot, false)
		owner.start_skill_cooldown(slot, float(boost["cooldown"]))
	owner.queue_redraw()


## 结束全部加速效果；重新开球时调用，冷却按“效果已结束”开始且不会被清空。
func finish_all() -> void:
	while not _boosts.is_empty():
		var boost: Dictionary = _boosts.pop_back()
		_finish_boost(boost)


## 指定栏位由热量维持的过载加速的每秒消耗量；没有这种加速时返回 -1。
func get_heat_driven_drain_rate(slot: int) -> float:
	for boost in _boosts:
		if int(boost["slot"]) == slot and bool(boost.get("heat_driven", false)):
			return maxf(float(boost.get("heat_drain", 0.0)), 0.0)
	return -1.0


## 热量耗尽时移除指定栏位由热量维持的加速，并按规则开始该栏位冷却。
func finish_heat_driven_boost(slot: int) -> void:
	for index in range(_boosts.size() - 1, -1, -1):
		var boost: Dictionary = _boosts[index]
		if int(boost["slot"]) != slot or not bool(boost.get("heat_driven", false)):
			continue
		_boosts.remove_at(index)
		_finish_boost(boost)
		return


## 开始一项有时限的加速效果；结束时清除生效标记并开始该栏位冷却。
func start_timed(multiplier: float, duration: float, slot: int, cooldown_after: float) -> bool:
	var owner = unit
	if owner == null or slot < 0 or slot >= owner.get_skill_slot_count() or owner.is_skill_active(slot) or duration <= 0.0:
		return false
	owner.set_skill_active(slot, true)
	_boosts.append({
		"multiplier": maxf(multiplier, 0.01),
		"remaining": duration,
		"slot": slot,
		"cooldown": maxf(cooldown_after, 0.0),
	})
	owner.queue_redraw()
	return true


## 开始不绑定栏位的外部加速；重复施加不叠加，只保留较高倍率与较长剩余时间。
func start_external(multiplier: float, duration: float) -> bool:
	var owner = unit
	if owner == null or duration <= 0.0:
		return false
	var resolved_multiplier := maxf(multiplier, 0.01)
	for boost in _boosts:
		if not bool(boost.get("external", false)):
			continue
		boost["multiplier"] = maxf(float(boost["multiplier"]), resolved_multiplier)
		boost["remaining"] = maxf(float(boost["remaining"]), duration)
		owner.queue_redraw()
		return true
	_boosts.append({
		"multiplier": resolved_multiplier,
		"remaining": duration,
		"slot": -1,
		"cooldown": 0.0,
		"external": true,
	})
	owner.queue_redraw()
	return true


## 开始由热量维持的过载加速：没有固定时长，热量耗尽时结束并开始该栏位冷却。
func start_overdrive(multiplier: float, drain_per_second: float, slot: int, cooldown_after: float) -> bool:
	var owner = unit
	if owner == null or slot < 0 or slot >= owner.get_skill_slot_count() or owner.is_skill_active(slot) or drain_per_second <= 0.0:
		return false
	owner.set_skill_active(slot, true)
	_boosts.append({
		"multiplier": maxf(multiplier, 0.01),
		"remaining": INF,
		"slot": slot,
		"cooldown": maxf(cooldown_after, 0.0),
		"heat_driven": true,
		"heat_drain": drain_per_second,
	})
	owner.queue_redraw()
	return true


## 当前移动速度倍率；多个加速效果同时存在时取最大值。
func get_multiplier() -> float:
	var multiplier := 1.0
	for boost in _boosts:
		multiplier = maxf(multiplier, float(boost["multiplier"]))
	return multiplier


## 移除指定栏位正在生效的加速，不开始冷却；供调试替换技能栏位使用。
func remove_for_slot(slot: int) -> void:
	for index in range(_boosts.size() - 1, -1, -1):
		if int(_boosts[index]["slot"]) == slot:
			_boosts.remove_at(index)
	if unit != null:
		unit.queue_redraw()
