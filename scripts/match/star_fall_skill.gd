class_name StarFallSkill
extends Skill

## 星坠：站定向前推出一道穿透重攻击弧形；弧形本体与命中判定见 SkillStarFall。
## 弧形是以推出点为圆心的等角弧带：张角固定、没有扇形的尖端，因此越远越宽；
## 不与墙壁、地形或屏障碰撞。飞行速度随已飞距离线性变慢：
## 慢到释放结束阈值时本次释放结束、施放者恢复行动；慢到停止阈值时视为完全停止，弧形消失。
## 沿途每个敌方角色、敌方召唤物与球只结算一次：角色与召唤物受到重攻击，球沿推出方向击飞。

## 停止阈值的最小取值；速度只会无限逼近 0，留一个下限保证弧形总会消失。
const STOP_RATIO_MIN := 0.01

## 技能试验场“数值”页的参数中文显示名；与 @export 变量一一对应，只影响界面显示。
const PARAM_LABELS := {
	"arc_angle_deg": "弧带张角",
	"arc_thickness": "弧带厚度",
	"launch_speed": "推出初速",
	"max_distance": "减速基准距离",
	"release_speed_ratio": "释放结束速度比例",
	"stop_speed_ratio": "停止速度比例",
}

@export_group("星坠")
## 弧形的张角，单位：度；飞行过程中保持不变，越远弧带越宽。
@export var arc_angle_deg: float = 15.0
## 弧带的径向厚度，单位：像素；不随飞行距离变化。
@export var arc_thickness: float = 28.0
## 弧带刚推出时的速度，单位：像素/秒。
@export var launch_speed: float = 620.0
## 速度随飞行距离线性下降的基准距离，单位：像素；弧带每飞过这段距离，速度就按比例下降，飞满时降为 0。
@export var max_distance: float = 420.0
## 释放结束阈值：速度降到初速的该比例时本次释放结束，施放者恢复行动；不应低于停止阈值。
@export_range(0.0, 1.0, 0.01) var release_speed_ratio: float = 0.25
## 停止阈值：速度降到初速的该比例时视为完全停止，弧形消失。
@export_range(0.0, 1.0, 0.01) var stop_speed_ratio: float = 0.05


func _init() -> void:
	knockback_multiplier = 2.0


## 进入站定行动锁并推出弧形，同时开始冷却；行动锁由弧形在释放结束时解除。
## 释放过程中被打断（受击、眩晕）时行动锁随通用规则提前结束，已推出的弧形继续飞行到停止。
func activate(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false
	var launch_direction := direction.normalized() if not direction.is_zero_approx() else unit.facing.normalized()
	if launch_direction.is_zero_approx():
		return false
	var field := unit.get_parent()
	if field == null:
		return false

	var token := unit.begin_skill_action(slot)
	if token == 0:
		return false

	var arc := SkillStarFall.new()
	arc.name = "SkillStarFall"
	arc.owner_unit = unit
	arc.source_slot = slot
	arc.action_token = token
	arc.direction = launch_direction
	arc.half_angle = get_arc_half_angle()
	arc.thickness = get_arc_thickness()
	arc.start_radius = maxf(unit.get_body_radius(), 0.0)
	arc.launch_speed = maxf(launch_speed, 0.0)
	arc.distance_scale = maxf(max_distance, 0.0)
	arc.release_speed_ratio = get_release_speed_ratio()
	arc.stop_speed_ratio = get_stop_speed_ratio()
	arc.damage = maxf(get_damage(unit), 0.0)
	arc.knockback_speed = maxf(get_knockback_speed(unit), 0.0)
	arc.ball_kick_speed = maxf(get_ball_kick_speed(unit), 0.0)
	arc.body_color = icon_color
	field.add_child(arc)
	arc.global_position = unit.global_position
	unit.start_skill_cooldown(slot, cooldown)
	return true


## 弧形的半张角，单位：弧度。
func get_arc_half_angle() -> float:
	return deg_to_rad(clampf(arc_angle_deg, 0.0, 90.0)) * 0.5


## 弧带的径向厚度，单位：像素。
func get_arc_thickness() -> float:
	return maxf(arc_thickness, 0.0)


## 停止阈值；最低取 STOP_RATIO_MIN，保证弧形总会消失。
func get_stop_speed_ratio() -> float:
	return clampf(stop_speed_ratio, STOP_RATIO_MIN, 1.0)


## 释放结束阈值；不低于停止阈值，保证施放者一定先恢复行动、弧形后才消失。
func get_release_speed_ratio() -> float:
	return clampf(release_speed_ratio, get_stop_speed_ratio(), 1.0)


## 弧带内缘从推出点到消失的最大飞行距离，单位：像素。
func get_max_travel_distance() -> float:
	return maxf(max_distance, 0.0) * (1.0 - get_stop_speed_ratio())


## 弧带内缘从推出点到施放者恢复行动的飞行距离，单位：像素。
func get_release_distance() -> float:
	return maxf(max_distance, 0.0) * (1.0 - get_release_speed_ratio())


## 弧带外缘能到达的最大半径（从推出点量起），单位：像素；start_radius 为弧带内缘的起始半径。
func get_max_reach(start_radius: float) -> float:
	return maxf(start_radius, 0.0) + get_arc_thickness() + get_max_travel_distance()


## 弧带外缘到达距推出点 radial_distance 处的用时，单位：秒；
## start_radius 为弧带内缘的起始半径；该位置超出飞行范围时返回 -1。
func get_arrival_time(radial_distance: float, start_radius: float) -> float:
	var travel := radial_distance - maxf(start_radius, 0.0) - get_arc_thickness()
	var remaining := 1.0 - travel / maxf(max_distance, 0.001)
	if remaining < get_stop_speed_ratio():
		return -1.0
	if remaining >= 1.0:
		return 0.0
	return get_time_for_remaining_ratio(remaining)


## 剩余速度比从 1 降到 remaining_ratio 的用时；速度随距离线性下降，所以用时是对数闭式解。
func get_time_for_remaining_ratio(remaining_ratio: float) -> float:
	var ratio := clampf(remaining_ratio, 0.0001, 1.0)
	return maxf(max_distance, 0.0) / maxf(launch_speed, 0.001) * log(1.0 / ratio)
