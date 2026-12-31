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
	## 普通击打是否被前摇、击退、冲锋、突进、眩晕等击打类行动锁禁止；跳跃空中不锁击打。
	var strike_locked: bool
	## 本帧能否执行一次普通击打（冷却结束且未被击打类行动锁禁止）；不含“球被保护”等全局限制。
	var can_strike_normal: bool
	var ball_in_range: bool
	## 当前生命值与上限；技能 AI 用它们评估打残、打失衡的价值。
	var health: float
	var max_health: float
	## 目标当前是否处于眩晕 / 失衡；两者都是值得追击或打伤害的窗口。
	var stunned: bool
	var imbalanced: bool
	## 控制状态：是否寒冷/冰冻、灼伤，以及寒冷与灼伤剩余时长；供新技能 AI 评估状态收益。
	var chilled: bool
	var frozen: bool
	var burning: bool
	var chill_time_left: float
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
	## 是否正处于吞噬冲刺或吞入后的持续状态；期间不能再次施放吞噬。
	var devour_busy: bool = false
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
	## 当前仍存活的己方狗狗召唤物数量；供召唤狗狗 AI 与技能不可用原因判断上限。
	var active_dog_count: int = 0

## 敌方炮台的只读快照；滚动出击的首次接触推演需要知道它们会提前挡住滚动。
class TurretSnapshot extends RefCounted:
	var team: int
	var position: Vector2
	var body_radius: float

## 可被反射力场反射的投射物只读快照（双方都列出）；反射力场评估器按队伍过滤。
class ProjectileSnapshot extends RefCounted:
	var team: int
	var position: Vector2
	var direction: Vector2
	var speed: float
	var radius: float

## 同帧共享的球路轨迹：按固定步长推进的位置与速度序列，避免逐步分配字典。
class BallTrajectory extends RefCounted:
	var step := 0.0
	var velocity_scale := 1.0
	var positions := PackedVector2Array()
	var velocities := PackedVector2Array()

var ball_position := Vector2.ZERO
var ball_velocity := Vector2.ZERO
var ball_deceleration := 0.0
## 球的高速减速阈值、额外减速系数与指数增长尺度；由 Pitch 从 Ball 同步，仅用于 AI 球路预测。
var ball_high_speed_threshold := 0.0
var ball_high_speed_deceleration_rate := 0.0
var ball_high_speed_deceleration_scale := 0.0
var ball_radius := 0.0
## 球当前是否被召唤物包裹控制；此时任何技能都停不住、也撞不到它。
var ball_attack_protected := false
## 球当前叠加的震荡层数；0 表示球上没有震荡状态。
var ball_shock_stacks := 0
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
## 当前所有可反射投射物的只读快照（双方都列出，使用方按队伍过滤）。
var projectiles: Array[ProjectileSnapshot] = []
## 只读物理空间查询入口；需要判断墙体几何的技能 AI 用它做圆形扫掠，不写入物理世界。
var wall_space: PhysicsDirectSpaceState2D

## 当前地图的只读地形查询层；没有地形时相关查询退化为空场地。
var terrain: TerrainMap

## 作者性能采样器；正式比赛为 null，不参与决策。
var perf: AiPerfSampler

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

## 同一帧内的触球时间估算缓存：按单位快照对象索引，内层按球速缩放比例区分；每帧重建。
var _touch_cache := {}

## 同一帧内的拦截点估算缓存：按单位快照对象索引，内层按球速缩放比例区分。
var _intercept_cache := {}

## 同一帧内的球直线可行性缓存：键为起终点四元组；每帧重建。
var _line_cache := {}

## 同一帧内的球位置预测缓存：键为 (time, velocity_scale)；每帧重建。
var _predict_cache := {}

## 同一帧内单位到目标点的步行成本缓存（仅被挡、需要路径查询的候选）；键覆盖单位、实际半径、起终网格、地形版本与预测参数。
var _unit_walk_cost_cache := {}
## 每帧所有 AI 共享的完整绕行路径查询预算；预算耗尽时降级为只做便宜的直线估算/跳过被挡候选。
const TOUCH_PATH_QUERY_LIMIT := 4
const INTERCEPT_PATH_QUERY_LIMIT := 4
const FRAME_PATH_QUERY_LIMIT := 64
const UNIT_WALK_COST_CACHE_LIMIT := 512
var _path_query_budget_left := FRAME_PATH_QUERY_LIMIT

## 同一帧内共享的球路轨迹缓存：键为 (步长, 球速缩放比例)；WorldView 每帧重建，不跨帧保留。
var _ball_trajectories := {}
## 单步推进结果暂存，供 _step_ball 的调用方读取，避免每步返回新字典。
var _step_position := Vector2.ZERO
var _step_velocity := Vector2.ZERO
var _step_speed := 0.0

## 技能评估器的同帧只读结果缓存；键必须包含技能、队伍及所有会影响结果的参数。
var evaluator_cache := {}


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


## 带实际体型的普通移动直线查询：直线胶囊全程可通行（含场地边界收缩）；无地形时视为可通。
func has_walkable_clear_line(from: Vector2, to: Vector2, radius: float) -> bool:
	if terrain == null:
		return true
	return terrain.has_walkable_clear_line(from, to, radius)


## 带实际体型的普通移动路径规划：返回 TerrainMap.find_walk_path() 的结果字典；无地形时为直达路径。
func find_walk_path(from: Vector2, to: Vector2, radius: float) -> Dictionary:
	if terrain == null:
		var direct_length := from.distance_to(to)
		return {
			"ok": true,
			"path": PackedVector2Array([to]),
			"raw_path": PackedVector2Array([from, to]),
			"goal": to,
			"projected": false,
			"reason": "ok",
			"reason_text": "",
			"radius": radius,
			"direct": true,
			"path_length": direct_length,
			"used_astar": false,
		}
	return terrain.find_walk_path(from, to, radius)


## 带体型的步行到达成本查询（供跳跃评估等调用）：直线畅通走廉价直达，被挡时才进入共享的路径成本查询，
## 并受每帧完整路径查询预算保护；无地形时始终直达。
func get_walk_cost(from_world: Vector2, to_world: Vector2, radius: float) -> Dictionary:
	if terrain == null:
		return _direct_walk_cost(from_world, to_world)
	if terrain.has_walkable_clear_line(from_world, to_world, radius):
		return _direct_walk_cost(from_world, to_world)
	if _path_query_budget_left <= 0:
		return _budget_exhausted_walk_cost(from_world)
	_path_query_budget_left -= 1
	return terrain.find_walk_cost(from_world, to_world, radius, true)


func _direct_walk_cost(from_world: Vector2, to_world: Vector2) -> Dictionary:
	var length := from_world.distance_to(to_world)
	return {
		"ok": true,
		"distance": length,
		"path_length": length,
		"direct": true,
		"projected": false,
		"goal": to_world,
		"goal_gap": 0.0,
		"reason": "ok",
		"reason_text": "",
		"used_astar": false,
	}


func _budget_exhausted_walk_cost(from_world: Vector2) -> Dictionary:
	return {
		"ok": false,
		"distance": INF,
		"path_length": INF,
		"direct": false,
		"projected": false,
		"goal": from_world,
		"goal_gap": INF,
		"reason": "budget_exhausted",
		"reason_text": "每帧路径查询预算耗尽",
		"used_astar": false,
	}


func _unit_walk_cost_key(
	state: UnitSnapshot, target: Vector2, velocity_scale: float
) -> String:
	var start_grid := terrain.nav_cell_at(state.position) if terrain != null else Vector2i.ZERO
	var goal_grid := terrain.nav_cell_at(target) if terrain != null else Vector2i.ZERO
	var terrain_revision := terrain.revision if terrain != null else 0
	var parts := PackedStringArray([
		str(state.unit.get_instance_id() if state.unit != null else 0),
		"%.4f" % state.body_radius,
		"%d,%d" % [start_grid.x, start_grid.y],
		"%d,%d" % [goal_grid.x, goal_grid.y],
		str(terrain_revision),
		"%.5f" % velocity_scale,
		"%.4f" % prediction_horizon,
		"%.4f" % prediction_step,
		"%.3f" % ball_radius,
		"%.3f" % ball_deceleration,
		"%.3f" % ball_high_speed_threshold,
		"%.3f" % ball_high_speed_deceleration_rate,
		"%.3f" % ball_high_speed_deceleration_scale,
		"%.3f" % state.move_speed,
		"%.3f" % state.attack_radius,
		"%.3f,%.3f" % [state.position.x, state.position.y],
		"%.3f,%.3f" % [target.x, target.y],
	])
	return "|".join(parts)


## 单位到候选触点的步行成本：直线胶囊可通时直接返回便宜直达；
## 被挡时才占用本次调用与每帧共享的完整路径查询预算，并按缓存键复用。
func _estimate_unit_walk_cost(
	state: UnitSnapshot, target: Vector2, velocity_scale: float, budget: Dictionary
) -> Dictionary:
	if terrain == null:
		return _direct_walk_cost(state.position, target)
	if terrain.has_walkable_clear_line(state.position, target, state.body_radius):
		return _direct_walk_cost(state.position, target)
	var key := _unit_walk_cost_key(state, target, velocity_scale)
	if _unit_walk_cost_cache.has(key):
		if perf != null and perf.is_in_tick():
			perf.record("walk_cost_cache_hit", 0)
		return _unit_walk_cost_cache[key]
	if int(budget.get("left", 0)) <= 0 or _path_query_budget_left <= 0:
		return _budget_exhausted_walk_cost(state.position)
	budget["left"] = int(budget["left"]) - 1
	_path_query_budget_left -= 1
	var result := terrain.find_walk_cost(state.position, target, state.body_radius, true)
	if _unit_walk_cost_cache.size() >= UNIT_WALK_COST_CACHE_LIMIT:
		_unit_walk_cost_cache.clear()
	_unit_walk_cost_cache[key] = result
	return result


## 球从当前位置到目标的直线路线是否会穿过墙或屏障；目标在球门后方时还检查球门开口。
## 同帧相同起终点的查询直接复用结果；缓存随每帧新建的 WorldView 失效。
func has_ball_line(from: Vector2, to: Vector2) -> bool:
	var key := Vector4(from.x, from.y, to.x, to.y)
	if _line_cache.has(key):
		return bool(_line_cache[key])
	var clear := true
	if terrain != null and not terrain.has_clear_line(from, to, true):
		clear = false
	elif field_bounds.has_point(to):
		clear = true
	elif to.x > field_bounds.end.x:
		clear = _ball_goal_exit_clear(from, to, field_bounds.end.x)
	elif to.x < field_bounds.position.x:
		clear = _ball_goal_exit_clear(from, to, field_bounds.position.x)
	_line_cache[key] = clear
	return clear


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


## 一次预计击球直接飞进本方球门所需的高置信度；低于该值只按软风险扣分。
const OWN_GOAL_HARD_CONFIDENCE := 0.7
## 软风险折算尺度与上限；只影响 AI 候选收益，不改球与技能的运行时数值。
const OWN_GOAL_RISK_SCALE := 1.6
const OWN_GOAL_RISK_CAP := 2.0


## 共享自家球门风险判断：只看技能赋予球的第一段直线球路，不推演多次弹墙。
## contact 必须带着最终提交给 AiIntent 的出球方向与速度；own_team 用于识别对手的二次进攻位置。
## 硬风险表示“高置信、球速足够、第一段无阻挡直入本方球门”，由调用方排除候选；
## 软风险只返回 penalty，交给候选收益统一竞争。
func assess_own_goal_risk(
	contact: ActualBallContact, own_goal_position: Vector2, own_team: int
) -> Dictionary:
	var result := {
		"expected": false,
		"hard": false,
		"penalty": 0.0,
		"confidence": 0.0,
		"reason": "",
		"inherited": false,
	}
	if contact == null or not contact.has_contact():
		return result
	result["expected"] = true
	if contact.kind == ActualBallContact.Kind.PROTECT_STOP or contact.out_speed <= 0.001:
		return result

	var direction := contact.out_direction.normalized()
	if direction.is_zero_approx():
		return result

	var confidence := clampf(contact.confidence, 0.0, 1.0)
	result["confidence"] = confidence
	var field_width := field_bounds.size.x
	var goal_x := own_goal_position.x
	var to_goal_x := goal_x - contact.point.x
	var goal_ward := direction.x * to_goal_x > 0.001
	var y_at_goal := 0.0
	var crosses_line := false
	var inside_opening := false
	var goal_alignment := 0.0
	var distance_to_line := INF
	if absf(direction.x) > 0.001:
		var scale := to_goal_x / direction.x
		if scale > 0.0:
			crosses_line = true
			y_at_goal = contact.point.y + direction.y * scale
			distance_to_line = scale
			inside_opening = (
				absf(y_at_goal - goal_center_y) <= goal_half_height - ball_radius)
			var soft_opening := goal_half_height + ball_radius * 2.0
			goal_alignment = clampf(
				1.0 - absf(y_at_goal - goal_center_y) / maxf(soft_opening, 1.0), 0.0, 1.0)
	elif goal_ward:
		goal_alignment = 0.5

	var reach := ball_stopping_distance(contact.out_speed) + ball_radius
	var speed_reaches := reach >= distance_to_line

	var line_clear := true
	if terrain != null and crosses_line:
		line_clear = terrain.has_clear_line(
			contact.point, Vector2(goal_x, y_at_goal), true)

	# 球本来就在朝本方球门运动，且这一脚与来球方向接近：属原有风险，不按“新造成的乌龙”硬禁。
	var inherited := false
	var incoming_speed := ball_velocity.length()
	if incoming_speed > 1.0 and ball_position.distance_to(own_goal_position) <= field_width * 0.3:
		var incoming_dir := ball_velocity.normalized()
		var incoming_goal_ward := incoming_dir.dot(
			(own_goal_position - ball_position).normalized()) > 0.6
		inherited = incoming_goal_ward and incoming_dir.dot(direction) > 0.45
	result["inherited"] = inherited

	if not goal_ward or not crosses_line:
		return result

	if not inherited and inside_opening and speed_reaches and line_clear \
			and confidence >= OWN_GOAL_HARD_CONFIDENCE:
		result["hard"] = true
		result["reason"] = "第一段球路无阻挡直入本方球门（置信%.0f%%）" % (confidence * 100.0)
		return result

	if inherited:
		result["reason"] = "球已朝本方球门运动，属原有风险"
		return result

	# 软风险：方向、球速、置信度、距离、危险区与对手二次进攻机会共同折算，只扣期望分。
	var speed_factor := clampf(contact.out_speed / maxf(field_width * 0.22, 1.0), 0.0, 1.0)
	var proximity := clampf(
		1.0 - ball_position.distance_to(own_goal_position) / maxf(field_width * 0.55, 1.0),
		0.0, 1.0)
	var danger_zone := 1.0 if absf(ball_position.x - goal_x) <= field_width * 0.33 else 0.0
	var possession := 1.0
	var exit_point := Vector2(goal_x, y_at_goal)
	for snapshot in units:
		if snapshot.team == own_team:
			continue
		if snapshot.position.distance_to(exit_point) <= field_width * 0.1:
			possession += 0.12
	possession = clampf(possession, 1.0, 1.25)

	var chance := goal_alignment * confidence * speed_factor
	if not inside_opening:
		# 不进门但仍朝本方危险区域：按低置信折向/补射风险保留少量扣分。
		chance *= 0.3 if danger_zone > 0.0 else 0.0
	elif not speed_reaches:
		chance *= 0.5
	if chance <= 0.0:
		return result

	var penalty := OWN_GOAL_RISK_SCALE * chance * (0.45 + 0.55 * proximity) \
		* (0.35 + 0.65 * danger_zone) * possession
	result["penalty"] = minf(penalty, OWN_GOAL_RISK_CAP)
	result["reason"] = "球路逼近本方球门（置信%.0f%%）" % (confidence * 100.0)
	return result


## 同帧共享的球路预测状态：按固定步长从球当前位置推进到第 index 步结束时。
## 缓存只在当帧有效；多个单位与评估器因此共用同一条基准球路，不必各自重复推进。
## 球停下后后续状态保持不变，返回同一个已停下的状态。
func ball_path_state(step: float, index: int, velocity_scale: float = 1.0) -> Dictionary:
	var trajectory := _get_ball_trajectory(step, velocity_scale)
	_ensure_ball_steps(trajectory, index)
	var resolved := mini(index, trajectory.positions.size() - 1)
	return {
		"position": trajectory.positions[resolved],
		"velocity": trajectory.velocities[resolved],
	}


## 返回从当前球位置起按 step 推进 steps 步的完整位置序列（长度 steps + 1）；
## 与 ball_path_state 共用同一份同帧轨迹缓存，供直线滚动等需要整条球路的评估器直接读取。
func ball_path_positions(step: float, steps: int, velocity_scale: float = 1.0) -> PackedVector2Array:
	var trajectory := _get_ball_trajectory(step, velocity_scale)
	_ensure_ball_steps(trajectory, steps)
	return trajectory.positions.slice(0, steps + 1)


## 取或创建一条同帧球路轨迹；首项为当前球位置与按缩放比例后的球速。
func _get_ball_trajectory(step: float, velocity_scale: float) -> BallTrajectory:
	var key := Vector2(step, velocity_scale)
	var trajectory: BallTrajectory = _ball_trajectories.get(key)
	if trajectory == null:
		trajectory = BallTrajectory.new()
		trajectory.step = step
		trajectory.velocity_scale = velocity_scale
		trajectory.positions.append(ball_position)
		trajectory.velocities.append(ball_velocity * velocity_scale)
		_ball_trajectories[key] = trajectory
	return trajectory


## 保证轨迹至少推进到第 index 步；球停下后后续位置与速度保持不变。
## 与 _step_ball 同一推进规则，但在循环内展开以减少逐步方法调用。
func _ensure_ball_steps(trajectory: BallTrajectory, index: int) -> void:
	if trajectory.positions.size() > index:
		return
	var bounds := field_bounds.grow(-ball_radius)
	var has_bounds := bounds.size.x > 0.0 and bounds.size.y > 0.0
	var bounds_min_x := bounds.position.x
	var bounds_min_y := bounds.position.y
	var bounds_max_x := bounds.end.x
	var bounds_max_y := bounds.end.y
	var step := trajectory.step
	var decel_base := maxf(ball_deceleration, 0.0)
	var decel_threshold := maxf(ball_high_speed_threshold, 0.0)
	var decel_rate := maxf(ball_high_speed_deceleration_rate, 0.0)
	var decel_scale := ball_high_speed_deceleration_scale
	var terrain_ref := terrain
	var terrain_has_shapes := terrain_ref != null and terrain_ref._has_ball_shapes
	var terrain_origin := Vector2.ZERO
	var terrain_cell_size := 1.0
	var terrain_max_x := 0
	var terrain_max_y := 0
	if terrain_ref != null:
		terrain_origin = terrain_ref.field_bounds.position
		terrain_cell_size = terrain_ref.cell_size
		terrain_max_x = terrain_ref.grid_size.x - 1
		terrain_max_y = terrain_ref.grid_size.y - 1
	var positions := trajectory.positions
	var velocities := trajectory.velocities
	while positions.size() <= index:
		var last := positions.size() - 1
		var position := positions[last]
		var velocity := velocities[last]
		if velocity.is_zero_approx():
			positions.append(position)
			velocities.append(velocity)
			continue
		var length := velocity.length()
		var speed := length
		if step > 0.0:
			var decel := decel_base
			if speed > decel_threshold and decel_rate > 0.0:
				if decel_scale > 0.0:
					decel += decel_rate * decel_scale * (
						exp((speed - decel_threshold) / decel_scale) - 1.0)
				else:
					decel += (speed - decel_threshold) * decel_rate
			speed = maxf(speed - decel * step, 0.0)
		if speed <= 0.0:
			velocity = Vector2.ZERO
		else:
			velocity = velocity / length * speed
			var previous_position := position
			position += velocity * step
			if has_bounds:
				if position.x < bounds_min_x:
					position.x = bounds_min_x * 2.0 - position.x
					velocity.x = absf(velocity.x)
				elif position.x > bounds_max_x:
					position.x = bounds_max_x * 2.0 - position.x
					velocity.x = -absf(velocity.x)
				if position.y < bounds_min_y:
					position.y = bounds_min_y * 2.0 - position.y
					velocity.y = absf(velocity.y)
				elif position.y > bounds_max_y:
					position.y = bounds_max_y * 2.0 - position.y
					velocity.y = -absf(velocity.y)
			if terrain_ref != null:
				var local := previous_position - terrain_origin
				var from_x := clampi(int(floor(local.x / terrain_cell_size)), 0, terrain_max_x)
				var from_y := clampi(int(floor(local.y / terrain_cell_size)), 0, terrain_max_y)
				local = position - terrain_origin
				var to_x := clampi(int(floor(local.x / terrain_cell_size)), 0, terrain_max_x)
				var to_y := clampi(int(floor(local.y / terrain_cell_size)), 0, terrain_max_y)
				var slope_hit := {}
				if terrain_has_shapes:
					# 只有线段经过的格子登记了球阻挡形状时才做形状求交，开阔场地直接跳过。
					var has_shape := false
					if from_x == to_x and from_y == to_y:
						var single_cell := Vector2i(from_x, from_y)
						has_shape = (
							terrain_ref._ball_poly_cells.has(single_cell)
							or terrain_ref._ball_cyl_cells.has(single_cell))
					else:
						var scan_x0 := mini(from_x, to_x)
						var scan_x1 := maxi(from_x, to_x)
						var scan_y0 := mini(from_y, to_y)
						var scan_y1 := maxi(from_y, to_y)
						for scan_y in range(scan_y0, scan_y1 + 1):
							for scan_x in range(scan_x0, scan_x1 + 1):
								var scan_cell := Vector2i(scan_x, scan_y)
								if (
									terrain_ref._ball_poly_cells.has(scan_cell)
									or terrain_ref._ball_cyl_cells.has(scan_cell)
								):
									has_shape = true
									break
							if has_shape:
								break
					if has_shape:
						slope_hit = terrain_ref._find_shape_collision(previous_position, position, true)
				if not slope_hit.is_empty():
					var slope_normal: Vector2 = slope_hit["normal"]
					velocity = velocity.bounce(slope_normal)
					if bool(slope_hit.get("bounce", false)):
						velocity = _apply_bounce_wall_bonus(velocity)
					position = previous_position
				elif from_x != to_x or from_y != to_y:
					var to_cell := Vector2i(to_x, to_y)
					if (
						terrain_ref.walls.has(to_cell)
						or terrain_ref.barriers.has(to_cell)
						or terrain_ref.bounce_walls.has(to_cell)
					):
						if absf(velocity.x) >= absf(velocity.y):
							velocity.x = -velocity.x
						else:
							velocity.y = -velocity.y
						if terrain_ref.bounce_walls.has(to_cell):
							velocity = _apply_bounce_wall_bonus(velocity)
						position = previous_position
		positions.append(position)
		velocities.append(velocity)
	trajectory.positions = positions
	trajectory.velocities = velocities


## 估算单位按恒定速度去拦截球时最早能抵达的球位置（兼容包装）：
## 返回路径到达成本最早满足的球路点；预测窗口内没有满足条件的点时退回最后预测位置（只作移动目标，不代表可触球）。
func find_intercept_position(state: UnitSnapshot, velocity_scale: float = 1.0) -> Vector2:
	var estimate := find_intercept_estimate(state, velocity_scale)
	return estimate.get("position", ball_position)


## 带体型的拦截点估算：球路预测与反弹模型不变；直线胶囊畅通时保留便宜直达判定，
## 被角色墙体阻挡时改用同一半径的步行路径到达成本。候选先按直线下界与时间窗口预筛，
## 仅对有希望的被挡候选做完整路径查询，并受单次与每帧共享预算限制。
## 返回 {ok, position, time, reach_time, direct, used_detour, effective_distance, path_length,
## goal, goal_gap, path_queries, reason}；ok 为 false 时 position 为最后预测球路位置，不表示可触球。
func find_intercept_estimate(state: UnitSnapshot, velocity_scale: float = 1.0) -> Dictionary:
	var started_us := Time.get_ticks_usec() if perf != null and perf.is_in_tick() else 0
	var entry := _cache_entry_for(_intercept_cache, state)
	var result: Dictionary
	if entry.has(velocity_scale):
		result = entry[velocity_scale]
	else:
		result = _find_intercept_estimate(state, velocity_scale)
		if String(result.get("reason", "")) != "budget_exhausted":
			entry[velocity_scale] = result
	if started_us > 0:
		perf.record("intercept_estimate", Time.get_ticks_usec() - started_us)
	return result


## 取某单位快照在当前帧缓存里的子字典（内层按球速缩放比例区分）；
## 快照与球位置在一帧内只读不变，因此无需再拼接长字符串键。
func _cache_entry_for(cache: Dictionary, state: UnitSnapshot) -> Dictionary:
	if cache.has(state):
		return cache[state]
	var entry := {}
	cache[state] = entry
	return entry


func _find_intercept_estimate(state: UnitSnapshot, velocity_scale: float = 1.0) -> Dictionary:
	var reach := state.attack_radius + ball_radius
	var radius := state.body_radius
	var move_speed := maxf(state.move_speed, 0.001)
	var budget := {"left": INTERCEPT_PATH_QUERY_LIMIT}
	var fail_reason := "timeout"
	var direct_immediate := (
		ball_position.distance_to(state.position) <= reach
		and (
			terrain == null
			or terrain.has_walkable_clear_line(state.position, ball_position, radius)))
	if direct_immediate:
		return {
			"ok": true,
			"position": ball_position,
			"time": 0.0,
			"reach_time": 0.0,
			"direct": true,
			"used_detour": false,
			"effective_distance": 0.0,
			"path_length": ball_position.distance_to(state.position),
			"goal": ball_position,
			"goal_gap": 0.0,
			"path_queries": 0,
			"reason": "ok",
		}
	if prediction_step <= 0.0 or prediction_horizon <= 0.0:
		return {
			"ok": false,
			"position": ball_position,
			"time": INF,
			"reach_time": INF,
			"direct": false,
			"used_detour": false,
			"effective_distance": INF,
			"path_length": INF,
			"goal": ball_position,
			"goal_gap": INF,
			"path_queries": 0,
			"reason": "no_prediction",
		}

	var trajectory := _get_ball_trajectory(prediction_step, velocity_scale)
	var elapsed := 0.0
	var full_steps := 0
	var bounds := field_bounds.grow(-ball_radius)
	var last_position := ball_position
	while elapsed < prediction_horizon:
		var step := minf(prediction_step, prediction_horizon - elapsed)
		elapsed += step
		var position: Vector2
		var velocity: Vector2
		if step < prediction_step:
			_ensure_ball_steps(trajectory, full_steps)
			var last_index := trajectory.positions.size() - 1
			_step_ball(trajectory.positions[last_index], trajectory.velocities[last_index], step, bounds)
			position = _step_position
			velocity = _step_velocity
		else:
			full_steps += 1
			_ensure_ball_steps(trajectory, full_steps)
			position = trajectory.positions[full_steps]
			velocity = trajectory.velocities[full_steps]
		last_position = position
		var distance := position.distance_to(state.position)
		var lower_arrive := 0.0 if distance <= reach else maxf(0.0, distance - reach) / move_speed
		if lower_arrive <= elapsed + 0.000001:
			var walk := _estimate_unit_walk_cost(state, position, velocity_scale, budget)
			if bool(walk.get("ok", false)):
				var gap := float(walk.get("goal_gap", INF))
				if gap <= reach + 0.0001:
					var path_length := float(walk.get("path_length", INF))
					var effective := maxf(0.0, path_length - reach + gap)
					if effective / move_speed <= elapsed + 0.000001:
						var direct := bool(walk.get("direct", false))
						return {
							"ok": true,
							"position": position,
							"time": elapsed,
							"reach_time": elapsed,
							"direct": direct,
							"used_detour": not direct,
							"effective_distance": effective,
							"path_length": path_length,
							"goal": walk.get("goal", position),
							"goal_gap": gap,
							"path_queries": INTERCEPT_PATH_QUERY_LIMIT - int(budget["left"]),
							"reason": "ok",
						}
			else:
				var walk_reason := String(walk.get("reason", "unreachable"))
				if walk_reason == "budget_exhausted":
					fail_reason = "budget_exhausted"
				elif fail_reason != "budget_exhausted":
					fail_reason = walk_reason
		if velocity.is_zero_approx():
			break
	return {
		"ok": false,
		"position": last_position,
		"time": INF,
		"reach_time": INF,
		"direct": false,
		"used_detour": false,
		"effective_distance": INF,
		"path_length": INF,
		"goal": last_position,
		"goal_gap": INF,
		"path_queries": INTERCEPT_PATH_QUERY_LIMIT - int(budget["left"]),
		"reason": fail_reason,
	}


## 估算单位最早能完成一次有效普通击打的时间与落点：按现有球路预测逐段检查
## “击打冷却结束”与“按最大移速能进入攻击范围”两个条件，返回最早满足的采样点。
## 返回 {ok, time, point, reach_time, direct, used_detour, path_queries, reason}；ok 为 false 表示预测窗口内无法有效触球。
## 直线胶囊可通时保留便宜的直线到达时间；被角色墙体阻挡时使用同一体型半径的路径到达成本，
## 不可达或预算耗尽的被挡候选不会被当作短距离触球。仍忽略加速与击打前摇；行动锁剩余时长不可见，
## 眩晕或行动锁中且不在攻击范围内视为不可触球（跳跃空中本身不锁普通击打）。
func estimate_normal_touch(state: UnitSnapshot, velocity_scale: float = 1.0) -> Dictionary:
	var started_us := Time.get_ticks_usec() if perf != null and perf.is_in_tick() else 0
	var result := _estimate_normal_touch(state, velocity_scale)
	if started_us > 0:
		perf.record("touch_estimate", Time.get_ticks_usec() - started_us)
	return result


## 估算某球路采样点能否在击打冷却与到达范围条件下被有效触球。
func _touch_candidate_at(
	state: UnitSnapshot, position: Vector2, distance: float, reach: float,
	cooldown: float, velocity_scale: float, budget: Dictionary
) -> Dictionary:
	if state.action_locked:
		# 行动锁期间无法绕行；只有当前站位已够到且直线无遮挡才可能等到冷却结束后出脚。
		if distance > reach:
			return {"ok": false, "reason": "action_locked"}
		var locked_clear := (
			terrain == null
			or terrain.has_walkable_clear_line(state.position, position, state.body_radius))
		if not locked_clear:
			return {"ok": false, "reason": "action_locked"}
		return {
			"ok": true,
			"touch_time": maxf(cooldown, 0.0),
			"arrive_time": 0.0,
			"effective_distance": 0.0,
			"path_length": distance,
			"direct": true,
			"used_detour": false,
		}
	var move_speed := maxf(state.move_speed, 0.001)
	if terrain == null or terrain.has_walkable_clear_line(state.position, position, state.body_radius):
		# 直线可通时直接得到与 _direct_walk_cost 相同的路径长度，省去两次字典分配。
		var direct_effective := maxf(0.0, distance - reach)
		var direct_arrive := direct_effective / move_speed
		return {
			"ok": true,
			"touch_time": maxf(cooldown, direct_arrive),
			"arrive_time": direct_arrive,
			"effective_distance": direct_effective,
			"path_length": distance,
			"direct": true,
			"used_detour": false,
		}
	var walk := _estimate_unit_walk_cost(state, position, velocity_scale, budget)
	if not bool(walk.get("ok", false)):
		return {"ok": false, "reason": String(walk.get("reason", "unreachable"))}
	var gap := float(walk.get("goal_gap", INF))
	if gap > reach + 0.0001:
		return {"ok": false, "reason": "touch_unreachable"}
	var direct := bool(walk.get("direct", false))
	var path_length := float(walk.get("path_length", INF))
	var effective := maxf(0.0, path_length - reach + gap)
	var arrive := effective / move_speed
	return {
		"ok": true,
		"touch_time": maxf(cooldown, arrive),
		"arrive_time": arrive,
		"effective_distance": effective,
		"path_length": path_length,
		"direct": direct,
		"used_detour": not direct,
	}


func _estimate_normal_touch(state: UnitSnapshot, velocity_scale: float = 1.0) -> Dictionary:
	var cache_entry := _cache_entry_for(_touch_cache, state)
	if cache_entry.has(velocity_scale):
		return cache_entry[velocity_scale]

	var reach := state.attack_radius + ball_radius
	var cooldown := maxf(state.strike_cooldown_left, 0.0)
	var result := {
		"ok": false,
		"time": INF,
		"point": ball_position,
		"reach_time": INF,
		"direct": false,
		"used_detour": false,
		"path_queries": 0,
		"reason": "no_touch",
		"effective_distance": INF,
		"path_length": INF,
	}
	if state.stunned or state.strike_locked:
		result["reason"] = "locked"
		cache_entry[velocity_scale] = result
		return result
	var radius := state.body_radius
	if state.ball_in_range and cooldown <= 0.0 and state.can_strike_normal:
		if (
			terrain == null
			or terrain.has_walkable_clear_line(state.position, ball_position, radius)
		):
			result = {
				"ok": true,
				"time": 0.0,
				"point": ball_position,
				"reach_time": 0.0,
				"direct": true,
				"used_detour": false,
				"path_queries": 0,
				"reason": "ok",
				"effective_distance": 0.0,
				"path_length": 0.0,
			}
			cache_entry[velocity_scale] = result
			return result

	var trajectory := _get_ball_trajectory(prediction_step, velocity_scale)
	# 预先补齐整个预测窗口的轨迹，循环内直接读数组，避免每步查缓存或调用推进方法。
	if prediction_step > 0.0:
		_ensure_ball_steps(trajectory, int(ceil(prediction_horizon / prediction_step)) + 1)
	var positions := trajectory.positions
	var velocities := trajectory.velocities
	var elapsed := 0.0
	var full_steps := 0
	var bounds := field_bounds.grow(-ball_radius)
	var move_speed := maxf(state.move_speed, 0.001)
	var effective_speed := 0.0 if state.action_locked else move_speed
	var state_x := state.position.x
	var state_y := state.position.y
	var budget := {"left": TOUCH_PATH_QUERY_LIMIT}
	var fail_reason := "out_of_time"
	while elapsed < prediction_horizon and prediction_step > 0.0:
		var step := minf(prediction_step, prediction_horizon - elapsed)
		elapsed += step
		var position: Vector2
		var velocity: Vector2
		if step < prediction_step:
			_step_ball(positions[full_steps], velocities[full_steps], step, bounds)
			position = _step_position
			velocity = _step_velocity
		else:
			full_steps += 1
			position = positions[full_steps]
			velocity = velocities[full_steps]
		var stop_sample := velocity.is_zero_approx()
		var dx := position.x - state_x
		var dy := position.y - state_y
		var distance_sq := dx * dx + dy * dy
		# 与原先“距离下界到达时间 > 当前采样时刻则跳过”等价，先用平方距离避免每步开方。
		var allowed := reach + effective_speed * (elapsed + 0.000001)
		if not stop_sample and (cooldown > elapsed + 0.000001 or distance_sq > allowed * allowed):
			continue
		var distance := sqrt(distance_sq)
		var candidate := _touch_candidate_at(
			state, position, distance, reach, cooldown, velocity_scale, budget)
		if bool(candidate.get("ok", false)):
			var touch := float(candidate["touch_time"])
			if stop_sample or touch <= elapsed + 0.000001:
				result = {
					"ok": true,
					"time": touch,
					"point": position,
					"reach_time": elapsed,
					"direct": bool(candidate.get("direct", false)),
					"used_detour": bool(candidate.get("used_detour", false)),
					"path_queries": TOUCH_PATH_QUERY_LIMIT - int(budget["left"]),
					"reason": "ok",
					"effective_distance": float(candidate.get("effective_distance", 0.0)),
					"path_length": float(candidate.get("path_length", 0.0)),
				}
				break
		else:
			var candidate_reason := String(candidate.get("reason", "unreachable"))
			if candidate_reason == "budget_exhausted":
				fail_reason = "budget_exhausted"
			elif fail_reason != "budget_exhausted":
				fail_reason = candidate_reason
		if stop_sample:
			break
	result["reason"] = fail_reason
	result["path_queries"] = TOUCH_PATH_QUERY_LIMIT - int(budget["left"])
	if fail_reason != "budget_exhausted":
		cache_entry[velocity_scale] = result
	return result


## 估算球在当前速度与固定减速下经过 time 秒后的位置；反弹与地形近似与 find_intercept_position 相同。
## 只用于 AI 预测，实际运动仍由物理决定；time 应限制在 prediction_horizon 内。
func predict_ball_position(time: float, velocity_scale: float = 1.0) -> Vector2:
	var remaining := maxf(time, 0.0)
	if remaining <= 0.0 or prediction_step <= 0.0:
		return ball_position
	var cache_key := Vector2(time, velocity_scale)
	if _predict_cache.has(cache_key):
		return _predict_cache[cache_key]

	var full_steps := 0
	while remaining >= prediction_step:
		remaining -= prediction_step
		full_steps += 1
	var trajectory := _get_ball_trajectory(prediction_step, velocity_scale)
	_ensure_ball_steps(trajectory, full_steps)
	var result := trajectory.positions[full_steps]
	if remaining > 0.0:
		_step_ball(
			result, trajectory.velocities[full_steps],
			remaining, field_bounds.grow(-ball_radius))
		result = _step_position
	_predict_cache[cache_key] = result
	return result


## 与 Ball 相同的高速减速规则：阈值内只有固定减速；超限后额外减速随超出量按 scale 指数增长；scale 不大于 0 时退回线性增量。
static func deceleration_for_speed(
	speed: float, decel: float, threshold: float, rate: float, scale: float
) -> float:
	var base := maxf(decel, 0.0)
	var limit := maxf(threshold, 0.0)
	if speed <= limit:
		return base
	var coeff := maxf(rate, 0.0)
	if coeff <= 0.0:
		return base
	var excess := speed - limit
	if scale <= 0.0:
		return base + excess * coeff
	return base + coeff * scale * (exp(excess / scale) - 1.0)


## 当前球速对应的减速度：不超过高速阈值时只有固定减速，超过后额外减速按指数增长。
func ball_deceleration_at_speed(speed: float) -> float:
	return WorldView.deceleration_for_speed(
		speed, ball_deceleration, ball_high_speed_threshold,
		ball_high_speed_deceleration_rate, ball_high_speed_deceleration_scale)


## 按与 Ball 相同的规则推进一段 step 后的球速。
func decay_ball_speed(speed: float, step: float) -> float:
	var current := maxf(speed, 0.0)
	if current <= 0.0 or step <= 0.0:
		return current
	return maxf(current - ball_deceleration_at_speed(current) * step, 0.0)


## 球从 initial_speed 减速到静止所经过的距离；不会停下时返回 INF。
func ball_stopping_distance(initial_speed: float) -> float:
	var speed := maxf(initial_speed, 0.0)
	if speed <= 0.0:
		return 0.0
	var decel := maxf(ball_deceleration, 0.0)
	var threshold := maxf(ball_high_speed_threshold, 0.0)
	var rate := maxf(ball_high_speed_deceleration_rate, 0.0)
	var scale := ball_high_speed_deceleration_scale
	if speed <= threshold or rate <= 0.0 or scale <= 0.0:
		if decel <= 0.000001:
			if speed > threshold and rate > 0.0 and threshold <= 0.0:
				return speed / rate
			return INF
		if speed <= threshold or rate <= 0.0:
			return speed * speed / (2.0 * decel)
		var excess := speed - threshold
		var phase1_time := log(1.0 + rate * excess / decel) / rate
		var phase1_distance := threshold * phase1_time + excess / rate - decel * phase1_time / rate
		return phase1_distance + threshold * threshold / (2.0 * decel)
	# 指数减速段没有闭式解：按小步长积分到阈值，再接阈值内的固定减速段。
	var distance := 0.0
	var current := speed
	var sim_step := 0.02
	var iterations := 0
	while current > threshold and iterations < 20000:
		iterations += 1
		var next_speed := maxf(
			current - deceleration_for_speed(current, decel, threshold, rate, scale) * sim_step,
			0.0)
		if next_speed <= threshold:
			var frac := clampf(
				(current - threshold) / maxf(current - next_speed, 0.000001), 0.0, 1.0)
			distance += 0.5 * (current + threshold) * sim_step * frac
			current = threshold
			break
		distance += 0.5 * (current + next_speed) * sim_step
		current = next_speed
		if current <= 0.0001:
			break
	if decel <= 0.000001:
		if threshold <= 0.0 and current > 0.0:
			return distance + current / maxf(rate, 0.000001)
		return INF
	if current > threshold and current > 0.001:
		return INF
	return distance + current * current / (2.0 * decel)


## 球以 initial_speed 出发经过 time 秒后沿原方向走过的路程（连续近似）。
func ball_travel_distance(initial_speed: float, time: float) -> float:
	var speed := maxf(initial_speed, 0.0)
	if speed <= 0.0 or time <= 0.0:
		return 0.0
	var decel := maxf(ball_deceleration, 0.0)
	var threshold := maxf(ball_high_speed_threshold, 0.0)
	var rate := maxf(ball_high_speed_deceleration_rate, 0.0)
	var scale := ball_high_speed_deceleration_scale
	if speed > threshold and rate > 0.0 and scale > 0.0:
		var current := speed
		var distance := 0.0
		var remaining := time
		var sim_step := 0.02
		while remaining > 0.000001 and current > threshold:
			var step := minf(sim_step, remaining)
			var next_speed := maxf(
				current - deceleration_for_speed(current, decel, threshold, rate, scale) * step,
				0.0)
			if next_speed <= threshold:
				var frac := clampf(
					(current - threshold) / maxf(current - next_speed, 0.000001), 0.0, 1.0)
				distance += 0.5 * (current + threshold) * step * frac
				remaining -= step * frac
				current = threshold
				break
			distance += 0.5 * (current + next_speed) * step
			current = next_speed
			remaining -= step
			if current <= 0.001:
				break
		if remaining > 0.000001 and current > 0.0:
			if decel <= 0.000001:
				distance += current * remaining
			else:
				var stop_time := current / decel
				var effective_time := minf(remaining, stop_time)
				distance += current * effective_time - 0.5 * decel * effective_time * effective_time
		return distance
	if speed > threshold and rate > 0.0:
		var excess := speed - threshold
		if decel <= 0.000001:
			return threshold * time + excess * (1.0 - exp(-rate * time)) / rate
		var phase1_time := log(1.0 + rate * excess / decel) / rate
		if time <= phase1_time:
			return (
				threshold * time
				+ (excess + decel / rate) * (1.0 - exp(-rate * time)) / rate
				- decel * time / rate)
		var phase1_distance := (
			threshold * phase1_time + excess / rate - decel * phase1_time / rate)
		var coast_time := minf(time - phase1_time, threshold / decel)
		return phase1_distance + threshold * coast_time - 0.5 * decel * coast_time * coast_time
	if decel <= 0.000001:
		return speed * time
	var stop_time := speed / decel
	var effective_time := minf(time, stop_time)
	return speed * effective_time - 0.5 * decel * effective_time * effective_time


## 球以 initial_speed 沿原方向走过 distance 所需的时间；停下前走不到时返回 -1。
func ball_time_to_travel(initial_speed: float, distance: float) -> float:
	if distance <= 0.0:
		return 0.0
	var speed := maxf(initial_speed, 0.0)
	if speed <= 0.0:
		return -1.0
	var decel := maxf(ball_deceleration, 0.0)
	var threshold := maxf(ball_high_speed_threshold, 0.0)
	var rate := maxf(ball_high_speed_deceleration_rate, 0.0)
	var scale := ball_high_speed_deceleration_scale
	var high_speed := speed > threshold and rate > 0.0
	if high_speed and scale > 0.0:
		var exp_stop_distance := ball_stopping_distance(speed)
		if exp_stop_distance < INF:
			if distance > exp_stop_distance + 0.0001:
				return -1.0
			distance = minf(distance, exp_stop_distance)
		var current := speed
		var remaining_distance := distance
		var elapsed := 0.0
		var sim_step := 0.02
		var iterations := 0
		while remaining_distance > 0.0001 and iterations < 200000:
			iterations += 1
			if current <= threshold:
				if decel <= 0.000001:
					if current <= 0.000001:
						return -1.0
					elapsed += remaining_distance / current
				else:
					var tail_stop_distance := current * current / (2.0 * decel)
					if remaining_distance > tail_stop_distance + 0.0001:
						return -1.0
					var discriminant := current * current - 2.0 * decel * remaining_distance
					if discriminant <= 0.0:
						elapsed += current / decel
					else:
						elapsed += (current - sqrt(discriminant)) / decel
				remaining_distance = 0.0
				break
			var next_speed := maxf(
				current - deceleration_for_speed(current, decel, threshold, rate, scale) * sim_step,
				0.0)
			var step_distance := 0.5 * (current + next_speed) * sim_step
			if step_distance >= remaining_distance:
				elapsed += sim_step * remaining_distance / maxf(step_distance, 0.000001)
				remaining_distance = 0.0
				break
			remaining_distance -= step_distance
			elapsed += sim_step
			current = next_speed
			if current <= 0.0001:
				break
		if remaining_distance > 0.0001:
			return -1.0
		return elapsed
	if high_speed or decel > 0.000001:
		var stop_distance := ball_stopping_distance(speed)
		if stop_distance < INF:
			if distance > stop_distance + 0.0001:
				return -1.0
			distance = minf(distance, stop_distance)
	if not high_speed:
		if decel <= 0.000001:
			return distance / speed
		var stop_time := speed / decel
		var discriminant := speed * speed - 2.0 * decel * distance
		if discriminant <= 0.0:
			return stop_time
		return (speed - sqrt(discriminant)) / decel
	# 线性兜底的高速度阶段没有简单闭式解；路程随时间单调递增，用二分求用时。
	var upper := 1.0
	while ball_travel_distance(speed, upper) < distance:
		upper *= 2.0
		if upper > 1000000.0:
			return -1.0
	var low := 0.0
	for _iteration in range(40):
		var mid := (low + upper) * 0.5
		if ball_travel_distance(speed, mid) >= distance:
			upper = mid
		else:
			low = mid
	return upper


## 按现有预测规则推进球一步；结果写入 _step_position / _step_velocity / _step_speed，避免每步分配字典。
## 地图没有斜面/圆柱等几何形状时跳过形状求交包装（其性能计时也随之省略），结果不变。
func _step_ball(position: Vector2, velocity: Vector2, step: float, bounds: Rect2) -> void:
	var length := velocity.length()
	var speed := length
	if length > 0.0 and step > 0.0:
		var decel := maxf(ball_deceleration, 0.0)
		var threshold := maxf(ball_high_speed_threshold, 0.0)
		var rate := maxf(ball_high_speed_deceleration_rate, 0.0)
		if speed > threshold and rate > 0.0:
			var scale := ball_high_speed_deceleration_scale
			if scale > 0.0:
				decel += rate * scale * (exp((speed - threshold) / scale) - 1.0)
			else:
				decel += (speed - threshold) * rate
		speed = maxf(speed - decel * step, 0.0)
	if speed <= 0.0:
		velocity = Vector2.ZERO
	else:
		velocity = velocity / length * speed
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

		var terrain_ref := terrain
		if terrain_ref != null:
			var slope_hit := {}
			if terrain_ref._has_ball_shapes:
				# 球路逐步推演是内部预测步骤，直接求交，不逐步记录为独立的形状查询耗时。
				slope_hit = terrain_ref._find_shape_collision(previous_position, position, true)
			if not slope_hit.is_empty():
				var slope_normal: Vector2 = slope_hit["normal"]
				velocity = velocity.bounce(slope_normal)
				if bool(slope_hit.get("bounce", false)):
					velocity = _apply_bounce_wall_bonus(velocity)
				position = previous_position
			else:
				var origin := terrain_ref.field_bounds.position
				var cs := terrain_ref.cell_size
				var max_x := terrain_ref.grid_size.x - 1
				var max_y := terrain_ref.grid_size.y - 1
				var local := previous_position - origin
				var from_x := clampi(int(floor(local.x / cs)), 0, max_x)
				var from_y := clampi(int(floor(local.y / cs)), 0, max_y)
				local = position - origin
				var to_x := clampi(int(floor(local.x / cs)), 0, max_x)
				var to_y := clampi(int(floor(local.y / cs)), 0, max_y)
				if from_x != to_x or from_y != to_y:
					var to_cell := Vector2i(to_x, to_y)
					if (
						terrain_ref.walls.has(to_cell)
						or terrain_ref.barriers.has(to_cell)
						or terrain_ref.bounce_walls.has(to_cell)
					):
						if absf(velocity.x) >= absf(velocity.y):
							velocity.x = -velocity.x
						else:
							velocity.y = -velocity.y
						if terrain_ref.bounce_walls.has(to_cell):
							velocity = _apply_bounce_wall_bonus(velocity)
						position = previous_position
	_step_position = position
	_step_velocity = velocity
	_step_speed = velocity.length()


## 推进一段球路模拟并返回新的位置与速度；供旧接口与外部调用方使用。
func _advance_ball(position: Vector2, velocity: Vector2, step: float, bounds: Rect2) -> Dictionary:
	_step_ball(position, velocity, step, bounds)
	return {"position": _step_position, "velocity": _step_velocity}


## 按球撞弹力墙后的固定加速量提高预测球速。
func _apply_bounce_wall_bonus(velocity: Vector2) -> Vector2:
	var speed := velocity.length()
	if speed <= 0.0:
		return velocity
	return velocity.normalized() * (speed + maxf(ball_bounce_wall_speed_bonus, 0.0))
