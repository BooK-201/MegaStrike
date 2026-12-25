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
			# 刷新间隔内保持既有目标与技能意图，只让路径跟随安全推进，不再读取新局面做目标决策。
			for controller in controllers:
				controller.hold_movement(world, delta, false)
			return
		_decision_timer = reaction_time

	var decision_delta := _pending_delta
	_pending_delta = 0.0
	var perf := world.perf
	var started_us := Time.get_ticks_usec() if perf != null else 0
	_select_claimant(world, decision_delta)
	if perf != null:
		perf.record("claim", Time.get_ticks_usec() - started_us)
	for controller in controllers:
		controller.is_primary_chaser = controller == _claimant
		controller.team_primary_chaser = _claimant
		started_us = Time.get_ticks_usec() if perf != null else 0
		controller.update(world, decision_delta)
		if perf != null:
			perf.record("controller", Time.get_ticks_usec() - started_us)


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


## 认领评分：完成第一次有效普通击打的有效触球成本，越小越适合去争球；不可触球返回 INF。
## 成本按共享触球时间模型换算成移速距离（秒 × 最大移速），保留原有 chaser_switch_margin 的像素语义。
## 前锋与门将都使用带体型的路径到达成本：前锋走 estimate_normal_touch，门将走主动接球估算的
## effective_distance；门将的接球条件、出击范围、时间竞速与路径不可达共用同一口径。
func _claim_distance(world: WorldView, controller: AiController) -> float:
	var snapshot := world.find_unit(controller.unit)
	if snapshot == null or snapshot.stunned:
		return INF
	var velocity_scale := clampf(1.0 - controller.prediction_error, 0.0, 1.0)
	var touch_time := INF
	if controller.role == AiController.Role.GOALKEEPER:
		var keeper := controller.get_keeper_claim_estimate(world, snapshot)
		if not bool(keeper.get("ok", false)):
			return INF
		var travel := float(keeper.get("effective_distance", INF)) / maxf(snapshot.move_speed, 0.001)
		if travel == INF:
			return INF
		touch_time = maxf(snapshot.strike_cooldown_left, travel)
	else:
		var touch := world.estimate_normal_touch(snapshot, velocity_scale)
		if bool(touch.get("ok", false)):
			touch_time = float(touch["time"])
	if touch_time == INF:
		return INF
	# 主动性越低，等效认领成本越高；默认 1 时与原“谁更近谁追球”的排序方向一致。
	var effective_distance := touch_time * maxf(snapshot.move_speed, 0.001)
	return effective_distance / clampf(controller.chase_priority, 0.05, 1.0)
