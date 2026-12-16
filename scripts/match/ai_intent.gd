class_name AiIntent
extends RefCounted

## AI 每物理帧输出的行动意图；由 Pitch 读取后施加到 Unit 上。
## 这是 AI 决策与 Unit 执行之间的稳定契约，具体策略在 AiController 内部实现。

## 移动方向；零向量表示停下，由 Unit 归一化。
var move_direction := Vector2.ZERO

## 本帧是否尝试击打。
var strike := false

## 击打方向；零向量时使用 Unit 的默认方向（指向球，或玩家指向鼠标）。
var strike_direction := Vector2.ZERO


## 清空意图，准备接收下一帧决策。
func reset() -> void:
	move_direction = Vector2.ZERO
	strike = false
	strike_direction = Vector2.ZERO
