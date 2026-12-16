class_name TeamAI
extends RefCounted

## 一支队伍的 AI 协调层：持有该队的 AiController，负责主追球者与队伍级决策。
## 当前 P0 阶段只把更新转发给各控制器；主追球者与职责协作在后续切片接入。

var controllers: Array[AiController] = []
## 主追球者的最短保持时间与切换评分优势；由 Pitch 注入。
var chaser_hold_time := 0.8
var chaser_switch_margin := 20.0


func _init(team_controllers: Array[AiController] = []) -> void:
	controllers = team_controllers


## 每物理帧更新全队 AI。
func update(world: WorldView, delta: float) -> void:
	for controller in controllers:
		controller.is_primary_chaser = false
		controller.update(world, delta)


## 重新开球时清空队伍级选择状态。
func reset_selection() -> void:
	for controller in controllers:
		controller.is_primary_chaser = false
