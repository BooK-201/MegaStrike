class_name TeamAI
extends RefCounted

## 一支队伍的 AI 协调层：持有该队的 AiController，负责主追球者与队伍级决策。

var controllers: Array[AiController] = []
## 主追球者的最短保持时间与切换评分优势；由 Pitch 注入。
var chaser_hold_time := 0.8
var chaser_switch_margin := 20.0
## 决策刷新间隔，单位：秒；0 表示每帧更新，大于 0 时按该间隔刷新目标与射门决策。
var reaction_time := 0.0

var _primary_chaser: AiController
var _hold_left := 0.0
var _decision_timer := 0.0
var _pending_delta := 0.0


func _init(team_controllers: Array[AiController] = []) -> void:
	controllers = team_controllers


## 每物理帧按反应间隔刷新队伍决策；间隔内沿用上一帧的移动/击打意图。
func update(world: WorldView, delta: float) -> void:
	_pending_delta += delta
	if reaction_time > 0.0:
		_decision_timer -= delta
		if _decision_timer > 0.0:
			return
		_decision_timer = reaction_time

	var decision_delta := _pending_delta
	_pending_delta = 0.0
	_select_primary(world, decision_delta)
	for controller in controllers:
		controller.is_primary_chaser = controller == _primary_chaser
		controller.update(world, decision_delta)


## 重新开球时清空队伍级选择状态。
func reset_selection() -> void:
	_primary_chaser = null
	_hold_left = 0.0
	_decision_timer = 0.0
	_pending_delta = 0.0
	for controller in controllers:
		controller.is_primary_chaser = false


## 选择主追球者：只用前锋；保持时间到期后，只有明显更优的候选才换人，避免每帧抖动。
func _select_primary(world: WorldView, delta: float) -> void:
	var candidates: Array[AiController] = []
	for controller in controllers:
		if controller.role == AiController.Role.FORWARD:
			candidates.append(controller)

	if candidates.is_empty():
		_primary_chaser = null
		return

	_hold_left = maxf(_hold_left - delta, 0.0)
	if _primary_chaser != null and _hold_left > 0.0 and candidates.has(_primary_chaser):
		return

	var best := _find_best(world, candidates)
	if best == null:
		_primary_chaser = null
		return

	if _primary_chaser != null and candidates.has(_primary_chaser) and best != _primary_chaser:
		if _score(world, _primary_chaser) - _score(world, best) >= chaser_switch_margin:
			_primary_chaser = best
	else:
		_primary_chaser = best
	_hold_left = maxf(chaser_hold_time, 0.0)


## 在所有前锋中找评分（到球距离）最低的一个。
func _find_best(world: WorldView, candidates: Array[AiController]) -> AiController:
	var best: AiController = null
	var best_score := INF
	for controller in candidates:
		var score := _score(world, controller)
		if score < best_score:
			best_score = score
			best = controller
	return best


func _score(world: WorldView, controller: AiController) -> float:
	var snapshot := world.find_unit(controller.unit)
	if snapshot == null:
		return INF
	return snapshot.position.distance_to(world.ball_position)
