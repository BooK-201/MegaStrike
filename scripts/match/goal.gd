class_name Goal
extends StaticBody2D

## 球场两侧的球门：长度与最大生命值由当前地图预设传入，并在球门矩形内绘制剩余生命值数字。
## 被球撞击时扣 1 点生命值；每次被击中发出 hit，生命值归零时发出 depleted，由球场控制器计分并重新开球。
## 火箭冲撞顶着目标撞到球门时同样扣除 1 点生命值，并发出 hit（by_ball 为 false）。
## 生命值归零期间球门视为暂时被击碎：碰撞关闭、不再阻挡球；重新开球时恢复伤害与碰撞。
## 本节点只负责自身生命值与命中信号，不直接改比分或移动实体。

## 球门占位颜色。
const GROUP_NAME: StringName = &"goals"
const GOAL_COLOR := Color(0.6, 0.6, 0.6, 1.0)
const HEALTH_TEXT_COLOR := Color(1.0, 1.0, 1.0, 1.0)
const HEALTH_TEXT_OUTLINE_COLOR := Color(0.05, 0.07, 0.10, 0.95)
const HEALTH_FONT_SIZE := 22
const HEALTH_OUTLINE_SIZE := 4
const HEALTH_TEXT_MIN_FONT_SIZE := 8

## 球门每次被击中（未归零的命中也会发出）；by_ball 区分球撞门与火箭冲撞带人撞门，
## attacker 为直接攻击者（火箭冲撞的冲撞者）；球撞门时由球场按最后攻击球者归属。
signal hit(by_ball: bool, attacker: Unit)

## 球门生命值归零时发出。
signal depleted

## 球门最大生命值；每次重新开球时恢复到该值。
@export var max_health: int = 3

var health: int
var _depleted := false
var _length_px := MapPreset.CELL_SIZE * float(MapPreset.GOAL_OPENING_CELLS)

@onready var collision_shape: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	add_to_group(GROUP_NAME)
	PitchDraw.register(self)
	health = maxi(max_health, 1)
	_apply_geometry()
	queue_redraw()


## 由球场按当前地图预设配置球门长度（像素）与最大生命值；同时恢复初始生命值与碰撞。
func configure(p_max_health: int, length_px: float) -> void:
	max_health = maxi(p_max_health, 1)
	_length_px = maxf(length_px, MapPreset.CELL_SIZE)
	health = max_health
	_depleted = false
	if is_node_ready():
		_apply_geometry()
	queue_redraw()


## 让碰撞矩形与当前球门长度一致；每次新建形状，避免两个球门实例共享同一形状资源。
func _apply_geometry() -> void:
	var shape := RectangleShape2D.new()
	shape.size = Vector2(MapPreset.CELL_SIZE, _length_px)
	collision_shape.shape = shape
	collision_shape.disabled = _depleted


## 被球或火箭冲撞顶着的目标撞击一次调用一次；by_ball 为假时不计入球撞门经验。
## attacker 供球场记录破门数据；已归零时忽略后续命中。
## 返回 true 表示这一下把球门击破（生命值归零）。
func take_hit(by_ball: bool = true, attacker: Unit = null) -> bool:
	if _depleted:
		return false

	health = maxi(health - 1, 0)
	queue_redraw()
	hit.emit(by_ball, attacker)
	if health == 0:
		_depleted = true
		# 暂时关闭碰撞：破门那一下起球门不再阻挡球，直到重新开球恢复。
		collision_shape.set_deferred("disabled", true)
		depleted.emit()
		return true
	return false


## 重新开球时恢复生命值与碰撞阻挡。
func reset_health() -> void:
	health = max_health
	_depleted = false
	collision_shape.disabled = false
	queue_redraw()


## 当前剩余生命值。
func get_health() -> int:
	return health


## 球门沿纵向的半长（像素）；供 AI 判断球门开口范围。
func get_half_length() -> float:
	return _length_px * 0.5


func _draw() -> void:
	var half_width := MapPreset.CELL_SIZE * 0.5
	var half_length := _length_px * 0.5
	draw_rect(
		Rect2(-half_width, -half_length, MapPreset.CELL_SIZE, _length_px),
		GOAL_COLOR
	)
	_draw_health_number()


## 在球门矩形中央绘制当前生命值；数字过宽时按球门宽度缩小字号。
func _draw_health_number() -> void:
	var font := ThemeDB.fallback_font
	if font == null:
		return
	var text := str(health)
	var width := MapPreset.CELL_SIZE
	var font_size := HEALTH_FONT_SIZE
	var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var max_text_width := width - 6.0
	if text_width > max_text_width and text_width > 0.0:
		font_size = maxi(
			HEALTH_TEXT_MIN_FONT_SIZE,
			int(floor(float(font_size) * max_text_width / text_width))
		)
	var baseline_y := (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	var origin := Vector2(-width * 0.5, baseline_y)
	PitchDraw.string_outline(
		self,
		font,
		origin,
		text,
		HORIZONTAL_ALIGNMENT_CENTER,
		width,
		font_size,
		HEALTH_OUTLINE_SIZE,
		HEALTH_TEXT_OUTLINE_COLOR
	)
	PitchDraw.string(
		self,
		font,
		origin,
		text,
		HORIZONTAL_ALIGNMENT_CENTER,
		width,
		font_size,
		HEALTH_TEXT_COLOR
	)
