class_name TofuFortressSkill
extends Skill

## 豆腐要塞：朝瞄准方向发射一排圆形投射物，沿以自身为圆心的弧线向外飞出；
## 每枚投射物碰到角色、墙（含球门）或球，或者飞到停止半径，就原地变成圆形屏障；
## 碰到敌方角色、炮台或球时先结算一次重攻击再变成屏障，击中不会被成屏障吞掉。
## 铺满后形成一段相邻圆彼此相切的圆弧防线。
##
## 相切是整套参数的基准：只暴露投射物数量、屏障半径、圆弧张角、飞行速度与存在时间；
## 停止半径由“相邻圆心距 = 2 × 屏障半径”反推，调节数量、半径或张角后依然相切。
## 张角大到在当前体型下无法在身体外侧排开时，会自动收窄到仍可相切的最大张角。

const BARRIER_SCENE: PackedScene = preload("res://scenes/match/tofu_barrier.tscn")
## 墙所在的物理碰撞层；投射物用它预测碰到墙时的落地位置。
const WALL_COLLISION_MASK: int = 1

@export_group("豆腐要塞")
## 每次释放的投射物数量；每枚落地后成为一块屏障。
@export var barrier_count: int = 8
## 单块圆形屏障的半径，单位：像素。
@export var barrier_radius: float = 14.0
## 整排投射物覆盖的圆弧张角，单位：度；默认落地后相邻圆相切。
@export var arc_degrees: float = 80.0
## 投射物从身边向外飞行的速度，单位：像素/秒。
@export var travel_speed: float = 220.0
## 投射物与屏障从生成到消失的存在时间，单位：秒。
@export var lifetime: float = 5.0


func _init() -> void:
	knockback_multiplier = 3.43


## 沿圆弧生成一排投射物，每枚落地后成为一块圆形屏障；所有屏障共用冷却。
func activate(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false
	var aim_direction := direction.normalized() if not direction.is_zero_approx() else unit.facing.normalized()
	if aim_direction.is_zero_approx():
		return false
	var field := unit.get_parent()
	if field == null:
		return false

	var space_state := _get_space_state(unit)
	var placements := get_barrier_placements(unit, aim_direction, space_state)
	if placements.is_empty():
		return false
	var barriers: Array[TofuBarrier] = []
	var barrier_lifetime := unit.query_barrier_duration(lifetime, self)
	var skill_damage := maxf(get_damage(unit), 0.0)
	var skill_knockback := maxf(get_knockback_speed(unit), 0.0)
	var skill_ball_speed := maxf(get_ball_kick_speed(unit), 0.0)
	for placement in placements:
		var radial_direction: Vector2 = placement["direction"]
		var barrier := BARRIER_SCENE.instantiate() as TofuBarrier
		if barrier == null:
			for spawned in barriers:
				spawned.dismiss()
			return false
		barrier.configure(
			unit, slot, barrier_radius, travel_speed, barrier_lifetime,
			skill_damage, skill_knockback, skill_ball_speed,
			unit.global_position + radial_direction * float(placement["start_radius"]),
			unit.global_position + radial_direction * float(placement["stop_radius"]))
		field.add_child(barrier)
		barriers.append(barrier)

	unit.start_skill_cooldown(slot, cooldown)
	return true


## 产物为屏障，供特质按产物类别识别。
func produces_barrier() -> bool:
	return true


## 本次释放的投射物（屏障）数量，至少 1 枚。
func get_barrier_count() -> int:
	return maxi(barrier_count, 1)


## 本次释放各投射物的径向方向：以瞄准方向为中轴，在有效张角内均匀排布。
## 相邻方向的夹角取 get_half_step_radians() 的两倍，因此落地后相邻圆相切。
func get_radial_directions(aim_direction: Vector2, caster: Unit = null) -> Array[Vector2]:
	var result: Array[Vector2] = []
	if aim_direction.is_zero_approx():
		return result
	var normalized_aim := aim_direction.normalized()
	var count := get_barrier_count()
	var half_step := get_half_step_radians(caster)
	var half_angle := half_step * float(count - 1)
	for index in range(count):
		var weight := 0.0 if count <= 1 else float(index) / float(count - 1)
		var angle := lerpf(-half_angle, half_angle, weight)
		result.append(normalized_aim.rotated(angle))
	return result


## 相邻两个投射物方向的夹角的一半；决定相切时的停止半径。
## 张角先按配置换算；若按该张角相切所需的半径小于起始半径（身体挡住），
## 就收窄到起始半径上仍能相切的最大夹角。
func get_half_step_radians(caster: Unit = null) -> float:
	var count := get_barrier_count()
	if count <= 1:
		return 0.0
	var total_radians := deg_to_rad(clampf(arc_degrees, 0.0, 360.0))
	var nominal := total_radians / float(count - 1) * 0.5
	if nominal <= 0.0001:
		return 0.0
	if caster == null:
		return nominal
	var start_radius := get_start_radius(caster)
	if start_radius <= 0.001:
		return nominal
	var radius := maxf(barrier_radius, 1.0)
	var feasible := asin(clampf(radius / start_radius, 0.0, 1.0))
	return minf(nominal, feasible)


## 投射物刚出现时中心到施放者的径向距离。
func get_start_radius(unit: Unit) -> float:
	return (unit.get_body_radius() if unit != null else 0.0) + maxf(barrier_radius, 1.0)


## 投射物飞到该半径时原地变成屏障；由相切条件 2 × R × sin(half_step) = 2 × barrier_radius 反推。
func get_stop_radius(unit: Unit) -> float:
	var start_radius := get_start_radius(unit)
	var half_step := get_half_step_radians(unit)
	if half_step <= 0.0001:
		return start_radius
	var tangent_radius := maxf(barrier_radius, 1.0) / sin(half_step)
	return maxf(tangent_radius, start_radius)


## 从身体外侧飞到停止半径的距离。
func get_travel_distance(unit: Unit) -> float:
	return maxf(get_stop_radius(unit) - get_start_radius(unit), 0.0)


## 投射物飞到停止半径所需时间；供 AI 估算落地过程。
func get_travel_time(unit: Unit = null) -> float:
	if travel_speed <= 0.0:
		return INF
	return get_travel_distance(unit) / travel_speed


## 本次释放的每枚投射物的径向方向与实际起止半径（中心到施放者的距离）。
## space_state 非空时用圆形扫掠找墙：会碰到墙的那枚投射物提前在墙边落地成为屏障，
## 起点也被限制在墙前，不会生成在墙里或穿墙。
func get_barrier_placements(
	unit: Unit, aim_direction: Vector2, space_state: PhysicsDirectSpaceState2D = null,
	radial_directions: Array[Vector2] = []
) -> Array[Dictionary]:
	var placements: Array[Dictionary] = []
	if unit == null or aim_direction.is_zero_approx():
		return placements
	var directions := radial_directions
	if directions.is_empty():
		directions = get_radial_directions(aim_direction, unit)
	var start_radius := get_start_radius(unit)
	var stop_radius := get_stop_radius(unit)
	var radius := maxf(barrier_radius, 1.0)
	var can_cast := space_state != null and unit.is_inside_tree() and stop_radius > start_radius + 0.001
	var cast_query: PhysicsShapeQueryParameters2D = null
	var cast_origin := Vector2.ZERO
	if can_cast:
		# 同一批径向投射物共用一份形状与查询参数，只改朝向与扫掠距离，避免逐枚新建对象。
		var cast_shape := CircleShape2D.new()
		cast_shape.radius = radius
		cast_query = PhysicsShapeQueryParameters2D.new()
		cast_query.shape = cast_shape
		cast_query.collision_mask = WALL_COLLISION_MASK
		cast_query.collide_with_bodies = true
		cast_query.collide_with_areas = false
		cast_query.exclude = []
		cast_origin = unit.global_position
	for radial_direction in directions:
		var actual_start := start_radius
		var actual_stop := stop_radius
		if can_cast:
			var wall_limit := _cast_wall_limit(
				space_state, cast_query, cast_origin, radial_direction, stop_radius)
			if wall_limit < stop_radius - 0.01:
				actual_stop = clampf(wall_limit, 0.0, stop_radius)
				actual_start = minf(start_radius, actual_stop)
		placements.append({
			"direction": radial_direction,
			"start_radius": actual_start,
			"stop_radius": actual_stop,
		})
	return placements


func _get_space_state(unit: Unit) -> PhysicsDirectSpaceState2D:
	if unit == null or not unit.is_inside_tree():
		return null
	var world_2d := unit.get_world_2d()
	if world_2d == null:
		return null
	return world_2d.direct_space_state


## 圆形投射物从施放者中心沿径向扫到 max_radius 时，最早碰到墙的位置（返回中心到施放者的距离）。
## 起点就与墙重叠时按零距离处理，投射物立即在原地变成屏障，不会生成在墙里。
## query 由调用方复用，仅更新变换与扫掠运动。
func _cast_wall_limit(
	space_state: PhysicsDirectSpaceState2D, query: PhysicsShapeQueryParameters2D,
	origin: Vector2, direction: Vector2, max_radius: float
) -> float:
	query.transform = Transform2D(0.0, origin)
	query.motion = direction.normalized() * maxf(max_radius, 0.0)
	var cast := space_state.cast_motion(query)
	if cast.size() < 2:
		return maxf(max_radius, 0.0)
	var safe := clampf(float(cast[0]), 0.0, 1.0)
	return maxf(max_radius, 0.0) * safe
