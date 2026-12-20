class_name AiSkillEvaluator
extends RefCounted

## 单个技能的 AI 决策器基类。
## 控制器负责局面、参数、意图和日志；这里只读取快照并写入一个技能意图。

## 所属的单名 AI 控制器；弱引用避免“控制器持有评估器、评估器又持有控制器”的循环。
var _ai_ref: WeakRef
var ai: AiController:
	get:
		return _ai_ref.get_ref() as AiController if _ai_ref != null else null


## 由 AiController 创建评估器时绑定所属控制器。
func bind(controller: AiController) -> void:
	_ai_ref = weakref(controller)


## 评估本帧是否使用这个技能；具体技能覆盖此方法。
func evaluate(_world: WorldView, _self_state: WorldView.UnitSnapshot) -> void:
	pass


## 技能处于持续状态时的专项决策；由需要覆盖的技能实现，默认不处理。
func update_active(_world: WorldView, _self_state: WorldView.UnitSnapshot) -> bool:
	return false


## 处理本技能正在进行的按住蓄力（逐步瞄准、按时松开）；返回 true 表示本帧已接管蓄力控制，
## 控制器会跳过统一择优与反应延迟，避免蓄满后被其他技能候选或击打候选抢走意图。
func handle_charge(_world: WorldView, _self_state: WorldView.UnitSnapshot) -> bool:
	return false


## 当前单位是否装备了这个技能；默认没有，由对应评估器覆盖。
func has_skill(_self_state: WorldView.UnitSnapshot) -> bool:
	return false


## 当前单位是否装备了这个评估器对应的近战词条技能；用于冲撞期间仅放行近战评估。
func has_melee_skill(_self_state: WorldView.UnitSnapshot) -> bool:
	return false


## 技能位移直线是否可通：无地形时视为可通，有地形时要求步行直线可通。
func _can_fly_kick_line(world: WorldView, from: Vector2, to: Vector2) -> bool:
	if world.terrain == null:
		return true
	return world.terrain.has_walkable_line(from, to)
