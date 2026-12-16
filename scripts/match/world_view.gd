class_name WorldView
extends RefCounted

## 单帧只读世界快照：由 Pitch 构建，AI 只读取，不直接修改节点状态。
## 内容包含球、球门、场地边界、所有单位快照与球路预测所需的工具函数。

## 与 AiController.Team / AiController.Role 的枚举值对应。
class UnitSnapshot extends RefCounted:

	var unit: Unit
	var team: int
	var role: int
	var position: Vector2
	var move_speed: float
	var attack_radius: float
	var strike_ready: bool
	var ball_in_range: bool

var ball_position := Vector2.ZERO
var ball_velocity := Vector2.ZERO
var ball_deceleration := 0.0
var ball_radius := 0.0
var field_bounds := Rect2()
var left_goal_position := Vector2.ZERO
var right_goal_position := Vector2.ZERO
var units: Array[UnitSnapshot] = []

## 球路预测的时间范围与采样步长，由 Pitch 的可调参数传入。
var prediction_horizon := 1.5
var prediction_step := 0.05

## 本场已进行的 AI 活动时间；用于确定性摆动，不引入随机数。
var elapsed_time := 0.0


## 查找某个单位在本帧快照中的状态；不在快照中时返回 null。
func find_unit(unit: Unit) -> UnitSnapshot:
	for snapshot in units:
		if snapshot.unit == unit:
			return snapshot
	return null


## 把目标点约束到场地内部，并预留 margin 的边距。
func clamp_to_field(position: Vector2, margin: float = 0.0) -> Vector2:
	var inner := field_bounds.grow(-margin)
	if inner.size.x <= 0.0 or inner.size.y <= 0.0:
		return position
	return Vector2(
		clampf(position.x, inner.position.x, inner.end.x),
		clampf(position.y, inner.position.y, inner.end.y))


## 估算单位按恒定速度去拦截球时，最早能抵达的球位置。
## 球路按当前速度与固定减速模拟，并在场地矩形内沿墙反弹；
## 只用于 AI 选目标，不预测球门击破与球门开口，实际运动仍由物理决定。
func find_intercept_position(unit_position: Vector2, move_speed: float, reach: float, velocity_scale: float = 1.0) -> Vector2:
	var position := ball_position
	var velocity := ball_velocity * velocity_scale
	var elapsed := 0.0
	var bounds := field_bounds.grow(-ball_radius)

	if position.distance_to(unit_position) <= reach:
		return position

	while elapsed < prediction_horizon and prediction_step > 0.0:
		var step := minf(prediction_step, prediction_horizon - elapsed)
		elapsed += step

		var speed := maxf(velocity.length() - ball_deceleration * step, 0.0)
		if speed <= 0.0:
			velocity = Vector2.ZERO
		else:
			velocity = velocity.normalized() * speed
			position += velocity * step

			if bounds.size.x > 0.0 and bounds.size.y > 0.0:
				if position.x < bounds.position.x:
					position.x = bounds.position.x * 2.0 - position.x
					velocity.x = absf(velocity.x)
				elif position.x > bounds.end.x:
					position.x = bounds.end.x * 2.0 - position.x
					velocity.x = -absf(velocity.x)

				if position.y < bounds.position.y:
					position.y = bounds.position.y * 2.0 - position.y
					velocity.y = absf(velocity.y)
				elif position.y > bounds.end.y:
					position.y = bounds.end.y * 2.0 - position.y
					velocity.y = -absf(velocity.y)

		if position.distance_to(unit_position) <= reach + move_speed * elapsed:
			return position
		if velocity.is_zero_approx():
			break

	return position
