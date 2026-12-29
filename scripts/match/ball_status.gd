class_name BallStatus
extends RefCounted

## 球状态基类：由 Ball 在对应事件上调用，不逐帧轮询。
## 子类用 status_id 标识；同一时间球上每种状态只保留一个实例，叠层等数量信息由子类自己维护。


## 状态 id；为空时 Ball 不会登记该状态。
func get_status_id() -> StringName:
	return &""


## 球被普通击球（Unit 的普通击打）重定向时调用；striker 为击球者。
func on_normal_struck(_ball: Ball, _striker: Unit) -> void:
	pass


## 球撞墙并完成反弹后调用。
func on_wall_bounce(_ball: Ball) -> void:
	pass


## 施加该状态的技能栏位被替换时调用；移除该来源施加的状态内容。
func on_owner_slot_replaced(_ball: Ball, _owner_unit: Unit, _slot: int) -> void:
	pass


## 重新开球、开球重置或球场重置时调用；清空该状态的全部内容。
func on_reset(_ball: Ball) -> void:
	pass


## 状态是否已没有任何内容；为空时由 Ball 从登记表中移除。
func is_empty() -> bool:
	return true


## 当前层数；没有叠层概念的状态返回 0。
func get_stack_count() -> int:
	return 0
