class_name SkillTelegraphVisual
extends Node2D

## 带前摇的范围技能占位视觉：支持扇形、指定方向上的圆形、摆锤击复合区域与矩形路径。
## 作为施放者的子节点，前摇与命中高亮始终跟随施放者当前位置。
## 前摇期间显示较淡覆盖层与攻击范围，命中生效时短暂变亮，然后消失。
## 我方使用蓝色、敌方使用红色，敌方的不透明度略高。
## 行动锁被打断、重新开球或调试切换时由自身检查或球场效果清理移除。

## 临时技能效果分组；重新开球时由球场统一清理。
const EFFECT_GROUP_NAME: StringName = &"skill_effects"

enum Shape { FAN, CIRCLE, FLAIL, RECT }

## 我方与敌方的范围配色；敌方填充和描边的不透明度都略高。
const OWN_RANGE_COLOR := Color(0.2, 0.65, 1.0, 1.0)
const ENEMY_RANGE_COLOR := Color(1.0, 0.3, 0.3, 1.0)
const OWN_WINDUP_ALPHA := 0.11
const ENEMY_WINDUP_ALPHA := 0.15
const OWN_IMPACT_ALPHA := 0.22
const ENEMY_IMPACT_ALPHA := 0.26
const OWN_OUTLINE_ALPHA := 0.425
const ENEMY_OUTLINE_ALPHA := 0.475
const LINE_WIDTH := 1.5

## 施放者与来源栏位；供调试切换技能和球场清理使用。
var owner_unit: Unit
var source_slot := -1
## 用于确认前摇是否仍有效的行动锁信息。
var caster: Unit
var action_token := -1
var shape := Shape.FAN
## 扇形半径、张角（弧度）；只用于 FAN。
var reach := 0.0
var arc_radians := 0.0
## 圆形中心的前向偏移与半径；只用于 CIRCLE。
var offset_distance := 0.0
var radius := 0.0
## 摆锤击连接角色与圆形的长条宽度；只用于 FLAIL。
var strip_width := 0.0
## 光之刃等矩形路径技能的前向长度与宽度；只用于 RECT（局部 +x 为朝向）。
var rect_length := 0.0
var rect_width := 0.0
var windup_time := 0.0
var impact_duration := 0.0
var color := OWN_RANGE_COLOR

var _elapsed := 0.0
var _impact_started := false
var _impact_elapsed := 0.0
var _dismissed := false


func _ready() -> void:
	PitchDraw.register(self)
	z_index = -1
	if owner_unit != null and is_instance_valid(owner_unit):
		color = SkillTelegraphVisual.get_team_range_color(owner_unit.team)
	add_to_group(EFFECT_GROUP_NAME)
	queue_redraw()


## 指定队伍的范围基础色；我方蓝色，敌方红色。
static func get_team_range_color(team: int) -> Color:
	return ENEMY_RANGE_COLOR if team == Unit.TEAM_ENEMY else OWN_RANGE_COLOR


## 前摇阶段填充的不透明度；敌方略高于我方。
static func get_windup_fill_alpha(team: int) -> float:
	return ENEMY_WINDUP_ALPHA if team == Unit.TEAM_ENEMY else OWN_WINDUP_ALPHA


## 命中生效阶段填充的不透明度；敌方略高于我方。
static func get_impact_fill_alpha(team: int) -> float:
	return ENEMY_IMPACT_ALPHA if team == Unit.TEAM_ENEMY else OWN_IMPACT_ALPHA


## 范围描边的不透明度；敌方略高于我方。
static func get_outline_alpha(team: int) -> float:
	return ENEMY_OUTLINE_ALPHA if team == Unit.TEAM_ENEMY else OWN_OUTLINE_ALPHA


func _physics_process(delta: float) -> void:
	if _dismissed:
		return

	if _impact_started:
		_impact_elapsed += delta
		if _impact_elapsed >= maxf(impact_duration, 0.0):
			dismiss()
		return

	_elapsed += delta
	if _elapsed < windup_time:
		if not _has_valid_action():
			dismiss()
		return

	_impact_started = true
	_impact_elapsed = 0.0
	queue_redraw()
	if maxf(impact_duration, 0.0) <= 0.0:
		dismiss()


func _has_valid_action() -> bool:
	return (
		caster != null
		and is_instance_valid(caster)
		and caster.is_skill_action_active(action_token)
	)


## 外部确认命中时立即进入亮显阶段，并不再依赖原行动锁；供光之刃瞬移后把高亮留在原路径。
func begin_impact() -> void:
	if _dismissed:
		return
	_elapsed = maxf(windup_time, _elapsed)
	_impact_started = true
	_impact_elapsed = 0.0
	caster = null
	action_token = -1
	queue_redraw()
	if maxf(impact_duration, 0.0) <= 0.0:
		dismiss()


## 由球场或调试切换清理：立即停止并消失。
func dismiss() -> void:
	if _dismissed:
		return
	_dismissed = true
	set_physics_process(false)
	queue_free()


func _draw() -> void:
	var team := Unit.TEAM_OWN
	if owner_unit != null and is_instance_valid(owner_unit):
		team = owner_unit.team
	color = SkillTelegraphVisual.get_team_range_color(team)
	var alpha := (
		SkillTelegraphVisual.get_impact_fill_alpha(team)
		if _impact_started
		else SkillTelegraphVisual.get_windup_fill_alpha(team)
	)
	var fill := color
	fill.a = alpha
	var outline := color
	outline.a = SkillTelegraphVisual.get_outline_alpha(team)

	if shape == Shape.RECT:
		var rect := Rect2(0.0, -maxf(rect_width, 0.0) * 0.5, maxf(rect_length, 0.0), maxf(rect_width, 0.0))
		PitchDraw.rect(self, rect, fill)
		PitchDraw.rect(self, rect, outline, false, LINE_WIDTH, true)
		PitchDraw.line(self, Vector2.ZERO, Vector2(maxf(rect_length, 0.0), 0.0), outline, LINE_WIDTH, true)
		return

	if shape == Shape.CIRCLE or shape == Shape.FLAIL:
		var center := Vector2(maxf(offset_distance, 0.0), 0.0)
		if shape == Shape.FLAIL:
			var strip_width_resolved := maxf(strip_width, 0.0)
			if strip_width_resolved > 0.0:
				var strip_rect := Rect2(0.0, -strip_width_resolved * 0.5, maxf(offset_distance, 0.0), strip_width_resolved)
				PitchDraw.rect(self, strip_rect, fill)
				PitchDraw.rect(self, strip_rect, outline, false, LINE_WIDTH, true)
		PitchDraw.circle(self, center, maxf(radius, 0.0), fill)
		PitchDraw.arc(self, center, maxf(radius, 0.0), 0.0, TAU, 36, outline, LINE_WIDTH, true)
		if shape == Shape.FLAIL:
			return
		PitchDraw.line(self, center, center + Vector2(maxf(radius, 0.0) * 0.9, 0.0), outline, LINE_WIDTH + 0.5, true)
		PitchDraw.colored_polygon(self, PackedVector2Array([
			center + Vector2(maxf(radius, 0.0) * 0.9 + 8.0, 0.0),
			center + Vector2(maxf(radius, 0.0) * 0.9, -5.0),
			center + Vector2(maxf(radius, 0.0) * 0.9, 5.0),
		]), outline)
		return

	var half_angle := clampf(arc_radians, 0.0, TAU) * 0.5
	var fan_reach := maxf(reach, 0.0)
	if fan_reach <= 0.0 or half_angle <= 0.0:
		return
	var points := PackedVector2Array()
	points.append(Vector2.ZERO)
	var segments := maxi(8, int(ceil(arc_radians / 0.18)))
	for index in range(segments + 1):
		var angle := lerpf(-half_angle, half_angle, float(index) / float(segments))
		points.append(Vector2.RIGHT.rotated(angle) * fan_reach)
	PitchDraw.colored_polygon(self, points, fill)
	var outline_points := PackedVector2Array(points)
	outline_points.append(Vector2.ZERO)
	PitchDraw.polyline(self, outline_points, outline, LINE_WIDTH, true)
