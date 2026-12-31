class_name CottonBombSkill
extends Skill

## 棉花炸弹：瞬发无前摇，朝指定位置投掷一枚巨大炸弹；落点钳制在球场范围内，
## 抛物线越过墙壁与屏障，落地时间固定、与投掷距离无关。
## 落地时产生大范围圆形爆炸：不分队伍，对范围内所有角色（含队友与施放者本人）、
## 所有召唤物与球各结算一次低伤害重攻击，受击方向为爆心指向目标。

## 技能试验场“数值”页的参数中文显示名；新 @export 参数必须在这里登记（D-236）。
const PARAM_LABELS := {
	"landing_time": "落地时间",
	"explosion_radius": "爆炸半径",
	"bomb_radius": "炸弹半径",
	"visual_duration": "爆炸亮显时长",
	"throw_height": "投掷高度（仅视觉）",
}

@export_group("棉花炸弹")
## 从出手到落地的固定时间，单位：秒；与投掷距离无关。
@export var landing_time: float = 0.8
## 落地爆炸的圆形范围半径，单位：像素。
@export var explosion_radius: float = 105.0
## 飞行中炸弹本体的绘制半径，单位：像素；只影响表现。
@export var bomb_radius: float = 14.0
## 落地爆炸范围亮显持续时间，单位：秒。
@export var visual_duration: float = 0.3
## 3D 投掷物抛物线的峰值视觉高度，单位：逻辑像素；只影响视觉表现，不改变飞行路径、落地时间与判定（D-260）。
@export var throw_height: float = 48.0


func _init() -> void:
	knockback_multiplier = 2.0


## 生成棉花炸弹飞行体并立即开始冷却；direction 是施放者指向落点的向量，长度表示投掷距离。
func activate(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false
	var field := unit.get_parent()
	if field == null:
		return false
	var aim_offset := direction if not direction.is_zero_approx() else unit.facing.normalized()
	if aim_offset.is_zero_approx():
		return false
	var field_bounds := Rect2()
	var bounds_value: Variant = field.get("field_bounds")
	if bounds_value is Rect2:
		field_bounds = bounds_value
	var start_position := unit.global_position
	var target := resolve_target_position(start_position, aim_offset, field_bounds)

	var bomb := SkillCottonBomb.new()
	bomb.name = "SkillCottonBomb"
	bomb.owner_unit = unit
	bomb.source_slot = slot
	bomb.start_position = start_position
	bomb.target_position = target
	bomb.fallback_direction = (target - start_position).normalized()
	bomb.landing_time = maxf(landing_time, 0.0)
	bomb.radius = maxf(bomb_radius, 1.0)
	bomb.explosion_radius = maxf(explosion_radius, 0.0)
	bomb.damage = maxf(get_damage(unit), 0.0)
	bomb.knockback_speed = maxf(get_knockback_speed(unit), 0.0)
	bomb.ball_kick_speed = maxf(get_ball_kick_speed(unit), 0.0)
	bomb.visual_duration = maxf(visual_duration, 0.0)
	bomb.throw_height = maxf(throw_height, 0.0)
	field.add_child(bomb)
	bomb.global_position = start_position
	unit.start_skill_cooldown(slot, cooldown)
	return true


## 把施放者位置加瞄准偏移解析为球场范围内的落点；预览、AI 与运行时共用。
static func resolve_target_position(origin: Vector2, offset: Vector2, field_bounds: Rect2) -> Vector2:
	var target := origin + offset
	if field_bounds.size.x > 0.0 and field_bounds.size.y > 0.0:
		target.x = clampf(target.x, field_bounds.position.x, field_bounds.end.x)
		target.y = clampf(target.y, field_bounds.position.y, field_bounds.end.y)
	return target


## 供 AI 与预览读取的爆炸半径。
func get_explosion_radius() -> float:
	return maxf(explosion_radius, 0.0)


## 供 AI 读取的固定落地时间。
func get_landing_time() -> float:
	return maxf(landing_time, 0.0)
