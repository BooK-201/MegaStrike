class_name TeamAI
extends RefCounted

## 一支队伍的 AI 协调层：持有该队的 AiController，负责动态球权认领与队伍级决策。

var controllers: Array[AiController] = []
## 球权认领者的最短保持时间与切换评分优势；由 Pitch 注入。评分是到预计接球点还需移动的距离（像素）。
var chaser_hold_time := 0.8
var chaser_switch_margin := 20.0
## 决策刷新间隔，单位：秒；0 表示每帧更新，大于 0 时按该间隔刷新目标与射门决策。
var reaction_time := 0.0

## 当前球权认领者；可以是门将或任一前锋。
var _claimant: AiController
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
	_select_claimant(world, decision_delta)
	for controller in controllers:
		controller.is_primary_chaser = controller == _claimant
		controller.team_primary_chaser = _claimant
		controller.update(world, decision_delta)


## 重新开球时清空队伍级选择状态。
func reset_selection() -> void:
	_claimant = null
	_hold_left = 0.0
	_decision_timer = 0.0
	_pending_delta = 0.0
	for controller in controllers:
		controller.is_primary_chaser = false
		controller.team_primary_chaser = null


## 动态认领：每队只让当前最合适的一名成员去争球，门将或前锋均可；其余人按自己的无球职责行动。
## 门将只有符合自身接球条件时才进入候选；保持时间与切换优势用于保留惯性、避免来回抖动。
func _select_claimant(world: WorldView, delta: float) -> void:
	if controllers.is_empty():
		_claimant = null
		return

	_hold_left = maxf(_hold_left - delta, 0.0)
	var current_available := (
		_claimant != null
		and controllers.has(_claimant)
		and _claim_distance(world, _claimant) < INF)
	if current_available and _hold_left > 0.0:
		return

	var best := _find_best(world)
	if best == null:
		_claimant = null
		return

	if not current_available:
		_claimant = best
	elif best != _claimant:
		if _claim_distance(world, best) + chaser_switch_margin <= _claim_distance(world, _claimant):
			_claimant = best
	_hold_left = maxf(chaser_hold_time, 0.0)


## 在所有可行动的成员中找认领评分最低的一个；门将必须先符合自身主动接球条件。
func _find_best(world: WorldView) -> AiController:
	var best: AiController = null
	var best_score := INF
	for controller in controllers:
		var score := _claim_distance(world, controller)
		if score < best_score:
			best_score = score
			best = controller
	return best


## 认领评分：到达预计接球点还需移动的距离，越小越适合去争球；不可行动返回 INF。
## 门将沿用自身主动接球条件并把接球点交给同一套比较；前锋按球路预测的拦截点计算。
func _claim_distance(world: WorldView, controller: AiController) -> float:
	var snapshot := world.find_unit(controller.unit)
	if snapshot == null or snapshot.action_locked or snapshot.stunned:
		return INF
	var distance := INF
	if controller.role == AiController.Role.GOALKEEPER:
		var keeper_target := controller.get_keeper_claim_target(world, snapshot)
		if keeper_target == Vector2.INF:
			return INF
		distance = snapshot.position.distance_to(keeper_target)
	else:
		var velocity_scale := clampf(1.0 - controller.prediction_error, 0.0, 1.0)
		var reach := snapshot.attack_radius + world.ball_radius
		var intercept := world.find_intercept_position(
			snapshot.position, snapshot.move_speed, reach, velocity_scale)
		distance = snapshot.position.distance_to(intercept)
	if distance == INF:
		return INF
	# 主动性越低，等效认领距离越远；默认 1 时与原有“谁更近谁追球”完全一致。
	return distance / clampf(controller.chase_priority, 0.05, 1.0)
