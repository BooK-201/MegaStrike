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
	## 单位当前速度；用于预判移动目标的落点。
	var velocity: Vector2
	var move_speed: float
	## 碰撞体半径；用于判断飞弹线路是否被角色挡住。
	var body_radius: float
	var attack_radius: float
	var strike_ready: bool
	## 普通击打剩余的冷却时间；用于判断“谁能先接到球”时，冷却中的人不能立即出脚。
	var strike_cooldown_left: float
	var ball_in_range: bool
	## 当前生命值与上限；技能 AI 用它们评估打残、打失衡的价值。
	var health: float
	var max_health: float
	## 目标当前是否处于眩晕 / 失衡；两者都是值得追击或打伤害的窗口。
	var stunned: bool
	var imbalanced: bool
	## 控制状态：是否冰冻、冰冻剩余时长与灼伤剩余时长；供新技能 AI 避免把相冲效果浪费在错误目标上。
	var frozen: bool
	var burning: bool
	var freeze_time_left: float
	var burn_time_left: float

	## 技能栏位快照：每个栏位一项，索引与 Unit 的技能栏位一致；空栏位的 id 为空字符串。
	var skill_ids: Array[StringName] = []
	var skill_names: Array[String] = []
	var skill_cooldown_left: Array[float] = []
	var skill_active: Array[bool] = []
	## 每个栏位是否正在按住蓄力（如超新星）；与技能栏位同索引。
	var skill_charging: Array[bool] = []
	## 每个栏位已蓄力的时间，单位：秒；未蓄力时为 0。
	var skill_charge_elapsed: Array[float] = []
	## 每个栏位蓄力期间当前实际瞄准方向（与 AI 松开时使用的方向一致）；未蓄力时为零向量。
	var skill_charge_direction: Array[Vector2] = []
	## 技能定义引用（与栏位同索引，空栏位为 null）；只读共享资源，供 AI 读取技能参数。
	var skills: Array[Skill] = []

	## 每个技能栏位的当前热量与上限；与技能栏位同索引，供过载类技能决策。
	var skill_heat: Array[float] = []
	var skill_max_heat: Array[float] = []

	## 当前是否因前摇、击退、跳跃、冲锋或突进而无法行动；跳跃空中同时为 true。
	var action_locked: bool = false
	## 是否已有其他行动锁阻止使用技能；火箭冲撞可被技能打断，因此不计入。
	var skill_use_blocked: bool = false
	## 当前是否为跳跃空中免伤状态。
	var invulnerable: bool = false
	## 是否处于火箭冲撞（含惯性减速）中。
	var rocket_charge_active: bool = false
	## 是否仍处于火箭冲撞的正常位移阶段（不含惯性减速）。
	var rocket_charging: bool = false
	## 火箭冲撞的固定方向；未冲锋时为单位朝向。
	var rocket_charge_direction: Vector2 = Vector2.ZERO
	## 火箭冲撞是否已经顶住目标。
	var rocket_charge_carrying: bool = false
	## 全速撞人阶段的预计起点与剩余全速路程；供 AI 判断这次冲撞能否撞到人。
	var rocket_charge_capture_start := Vector2.ZERO
	var rocket_charge_capture_distance := 0.0
	## 当前冲撞的撞人矩形半宽与长度（含体型与技能倍率）；供 AI 与实际判定保持一致。
	var rocket_charge_capture_half_width := 0.0
	var rocket_charge_capture_length := 0.0
	## 当前仍存活的己方炮台数量。
	var active_turret_count: int = 0

## 敌方炮台的只读快照；滚动出击的首次接触推演需要知道它们会提前挡住滚动。
class TurretSnapshot extends RefCounted:
	var team: int
	var position: Vector2
	var body_radius: float

var ball_position := Vector2.ZERO
var ball_velocity := Vector2.ZERO
var ball_deceleration := 0.0
var ball_radius := 0.0
## 球当前是否被召唤物包裹控制；此时任何技能都停不住、也撞不到它。
var ball_attack_protected := false
## 球撞弹力墙后的固定加速量；由 Pitch 从 Ball 同步，仅用于 AI 球路预测。
var ball_bounce_wall_speed_bonus := 0.0
var field_bounds := Rect2()
var left_goal_position := Vector2.ZERO
var right_goal_position := Vector2.ZERO
## 球门开口中心的纵向位置与半高；由当前地图的球门长度与上下偏移决定。
var goal_center_y := 0.0
var goal_half_height := MapPreset.CELL_SIZE * float(MapPreset.GOAL_OPENING_CELLS) * 0.5
var units: Array[UnitSnapshot] = []
## 当前所有存活炮台的只读快照（双方都列出，使用方按队伍过滤）。
var turrets: Array[TurretSnapshot] = []
## 只读物理空间查询入口；需要判断墙体几何的技能 AI 用它做圆形扫掠，不写入物理世界。
var wall_space: PhysicsDirectSpaceState2D

## 当前地图的只读地形查询层；没有地形时相关查询退化为空场地。
var terrain: TerrainMap

## 球路稳定度 0..1：近期没有明显变向/反弹时接近 1，刚变向或刚被踢后恢复。
var ball_path_stability := 1.0

## 球被踢中时递增的事件序号；AI 据此按各自反应延迟响应新的球路。
var ball_event_id := 0

## 最近一次真正踢中球的单位；踢球者本身知道新球路，不经过反应延迟。
var ball_last_kicker: Unit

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


## 球员移动的下一步目标：直线可达时直达目标，否则返回寻路路径上最远的可见路点。
func find_next_move_target(from: Vector2, target: Vector2) -> Vector2:
	if terrain == null:
		return target
	if terrain.has_walkable_line(from, target):
		return target

	var path := terrain.find_path(from, target)
	if path.is_empty():
		return from

	var best := path[0]
	for index in range(1, path.size()):
		if terrain.has_walkable_line(from, path[index]):
			best = path[index]
		else:
			break
	return best


## 球从当前位置到目标的直线路线是否会穿过墙或屏障；目标在球门后方时还检查球门开口。
func has_ball_line(from: Vector2, to: Vector2) -> bool:
	if terrain != null and not terrain.has_clear_line(from, to, true):
		return false

	if field_bounds.has_point(to):
		return true
	if to.x > field_bounds.end.x:
		return _ball_goal_exit_clear(from, to, field_bounds.end.x)
	if to.x < field_bounds.position.x:
		return _ball_goal_exit_clear(from, to, field_bounds.position.x)
	return true


func _ball_goal_exit_clear(from: Vector2, to: Vector2, side_x: float) -> bool:
	var direction_x := to.x - from.x
	if absf(direction_x) <= 0.001:
		return false

	var edge_x := side_x - signf(direction_x) * ball_radius
	var scale := (edge_x - from.x) / direction_x
	if scale < 0.0:
		return false

	var y_at_edge := from.y + (to.y - from.y) * scale
	return absf(y_at_edge - goal_center_y) <= goal_half_height - ball_radius


## 估算单位按恒定速度去拦截球时，最早能抵达的球位置。
## 球路按当前速度与固定减速模拟，并在场地矩形内沿墙反弹；有地形时内部墙/屏障
## 按整格近似反弹，斜面墙按三角形边法线反弹。只用于 AI 选目标，实际运动仍由物理决定。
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
		var state := _advance_ball(position, velocity, step, bounds)
		position = state["position"]
		velocity = state["velocity"]

		if position.distance_to(unit_position) <= reach + move_speed * elapsed:
			return position
		if velocity.is_zero_approx():
			break

	return position


## 估算球在当前速度与固定减速下经过 time 秒后的位置；反弹与地形近似与 find_intercept_position 相同。
## 只用于 AI 预测，实际运动仍由物理决定；time 应限制在 prediction_horizon 内。
func predict_ball_position(time: float, velocity_scale: float = 1.0) -> Vector2:
	var position := ball_position
	var velocity := ball_velocity * velocity_scale
	var bounds := field_bounds.grow(-ball_radius)
	var remaining := maxf(time, 0.0)

	while remaining > 0.0 and prediction_step > 0.0:
		var step := minf(prediction_step, remaining)
		remaining -= step
		var state := _advance_ball(position, velocity, step, bounds)
		position = state["position"]
		velocity = state["velocity"]
		if velocity.is_zero_approx():
			break

	return position


## 推进一段球路模拟并返回新的位置与速度；供单位拦截预测与飞弹球路预测共用。
func _advance_ball(position: Vector2, velocity: Vector2, step: float, bounds: Rect2) -> Dictionary:
	var speed := maxf(velocity.length() - ball_deceleration * step, 0.0)
	if speed <= 0.0:
		velocity = Vector2.ZERO
	else:
		velocity = velocity.normalized() * speed
		var previous_position := position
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

		if terrain != null:
			var slope_hit := terrain.find_shape_collision(previous_position, position, true)
			if not slope_hit.is_empty():
				var slope_normal: Vector2 = slope_hit["normal"]
				velocity = velocity.bounce(slope_normal)
				if bool(slope_hit.get("bounce", false)):
					velocity = _apply_bounce_wall_bonus(velocity)
				position = previous_position
			else:
				var from_cell := terrain.world_to_cell(previous_position)
				var to_cell := terrain.world_to_cell(position)
				if to_cell != from_cell and terrain.is_ball_blocked_cell(to_cell):
					if absf(velocity.x) >= absf(velocity.y):
						velocity.x = -velocity.x
					else:
						velocity.y = -velocity.y
					if terrain.is_bounce_wall_cell(to_cell):
						velocity = _apply_bounce_wall_bonus(velocity)
					position = previous_position

	return {"position": position, "velocity": velocity}


## 按球撞弹力墙后的固定加速量提高预测球速。
func _apply_bounce_wall_bonus(velocity: Vector2) -> Vector2:
	var speed := velocity.length()
	if speed <= 0.0:
		return velocity
	return velocity.normalized() * (speed + maxf(ball_bounce_wall_speed_bonus, 0.0))
