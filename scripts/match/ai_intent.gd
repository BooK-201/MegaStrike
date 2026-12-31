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

## 击球力量倍率；1 表示按攻击力正常出球，AI 触球质量差时会降低。
var power_scale := 1.0

## 本帧要释放的技能栏位（从 0 起）；-1 表示不使用技能，由 AI 策略按需写入。
var skill_slot := -1

## 技能释放方向；指定落点类技能（跳跃、史莱姆弹跳）在此保存相对施放者的落点向量。
## 零向量时使用 Unit 的默认方向。
var skill_direction := Vector2.ZERO

## 本次技能意图是否为“松开蓄力技能”；true 时由 Pitch 调用 Unit.release_skill_hold()。
var skill_release := false

## 本帧是否取消当前按住蓄力（不释放、不开始冷却）；true 时由 Pitch 在施加击打前调用 Unit.cancel_held_skill_charge()。
var cancel_skill_charge := false

## 蓄力期间的瞄准目标方向；非零时由 Pitch 交给 Unit 按技能角速度逐步转向。
## 与 skill_slot/skill_direction 相互独立：只更新瞄准，不会重新蓄力或开始冷却。
var charge_aim_direction := Vector2.ZERO

## 本帧是否主动停止火箭冲撞；true 时由 Pitch 调用 Unit.request_stop_rocket_charge()。
var stop_charge := false


## 清空意图，准备接收下一帧决策。
func reset() -> void:
	move_direction = Vector2.ZERO
	strike = false
	strike_direction = Vector2.ZERO
	power_scale = 1.0
	skill_slot = -1
	skill_direction = Vector2.ZERO
	skill_release = false
	cancel_skill_charge = false
	charge_aim_direction = Vector2.ZERO
	stop_charge = false
