class_name BallChaseDashSkill
extends Skill

## 追球冲刺（D-249，词条“位移”）：无视瞄准方向，朝球当前位置高速冲刺，停在球的身旁。
## 不击球、不造成伤害；冲刺方向与停点在施放瞬间按球的位置确定，撞墙或到达停点即停。

## 技能试验场“数值”页的参数中文显示名（D-236）。
const PARAM_LABELS := {
	"dash_speed": "冲刺速度",
	"stop_gap": "停球间距",
}

@export_group("追球冲刺")
## 冲刺速度，单位：像素/秒。
@export var dash_speed: float = 900.0
## 停在球身旁时在双方半径之外额外保留的间距，单位：像素。
@export var stop_gap: float = 6.0


## 朝球冲刺并立即开始冷却；已经贴近球、没有球或无法开始时返回 false。
func activate(caster: Node2D, slot: int, _direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false
	var ball := find_ball_from(unit.get_tree())
	if ball == null:
		return false
	var offset := ball.global_position - unit.global_position
	var distance := offset.length()
	var stop_distance := get_stop_distance(
		ball.get_radius(), unit.get_body_radius(), maxf(stop_gap, 0.0))
	var dash_distance := distance - stop_distance
	var speed := maxf(dash_speed, 0.0)
	if distance <= 0.001 or dash_distance <= 0.5 or speed <= 0.0:
		return false
	var dash_direction := offset / distance
	if not unit.start_dash(dash_direction, speed, dash_distance / speed, slot):
		return false
	unit.start_skill_cooldown(slot, cooldown)
	return true


## 施放者中心到球心的停止距离：球半径 + 施放者体型半径 + 停球间距；供本技能、AI 与预览共用。
static func get_stop_distance(ball_radius: float, body_radius: float, gap: float) -> float:
	return maxf(ball_radius, 0.0) + maxf(body_radius, 0.0) + maxf(gap, 0.0)


## 当前场景中的球；没有时返回 null。
static func find_ball_from(tree: SceneTree) -> Ball:
	if tree == null:
		return null
	return tree.get_first_node_in_group(Ball.GROUP_NAME) as Ball
