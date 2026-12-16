class_name AiController
extends RefCounted

## 单个 AI 球员的控制器：读取 WorldView，输出 AiIntent。
## 只做决策，不直接移动单位或踢球；由 Pitch 每物理帧读取意图并施加到 Unit 上。

enum Team { OWN, ENEMY }
enum Role { GOALKEEPER, FORWARD }

## 所属单位；由 Pitch 在生成单位时注入。
var unit: Unit

## 所属队伍与职责；由 Pitch 按重生点槽位注入。
var team: int = Team.OWN
var role: int = Role.FORWARD

## 该单位的初始重生点，用作回位/接应的基准位置。
var home_position := Vector2.ZERO

## 本帧是否被 TeamAI 选为主追球者。
var is_primary_chaser := false

## 本帧输出的行动意图。
var intent := AiIntent.new()

## 最近一次决策选择的目标点；供调试显示使用。
var target_position := Vector2.ZERO

## 当前决策状态的中文描述；供调试显示使用。
var debug_state := "待机"

## AI 调参；由 Pitch 的 AI 分组参数注入。
var separation_distance := 36.0
var keeper_lane_limit := 72.0
var keeper_advance_limit := 48.0
var support_advance := 80.0


## 重新开球/冻结时清空控制状态，单位由 Pitch 复位。
func reset() -> void:
	intent.reset()
	is_primary_chaser = false
	debug_state = "待机"
	if unit != null:
		target_position = unit.global_position


## 每物理帧决策一次；P0 阶段只输出空意图，具体行为在后续切片接入。
func update(world: WorldView, _delta: float) -> void:
	intent.reset()
	var self_state := world.find_unit(unit)
	if self_state == null:
		debug_state = "无快照"
		return
	target_position = self_state.position
	debug_state = "待机"
