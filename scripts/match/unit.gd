class_name Unit
extends CharacterBody2D

## 比赛中所有踢球单位的基础模板（球员）。
## 行为：八方向移动；朝任意方向击球；击球初速与攻击力正相关。
## 本脚本不读取输入、不判断比赛状态：移动与击打由外部控制器调用。

## 生命值变化时发出；生命值归零不自动触发离场或比赛结果，由后续规则决定。
signal health_changed(current_health: float, max_health: float)

## 单位尝试击打后发出；hit_ball 表示本次是否真正击中了球。
signal struck(striker: Unit, hit_ball: bool)

## 显示名；由生成方写入（我方取个体快照，敌方取角色模板）。
@export var display_name: String = ""

## 最大生命值。
@export var max_health: float = 100.0

## 头顶血条颜色；默认蓝色，玩家场景与敌方生成处会覆盖。
@export var health_bar_color: Color = Color(0.2, 0.7, 1, 1):
	set(value):
		health_bar_color = value
		queue_redraw()

## 头顶血条相对自身中心的位置。
@export var health_bar_offset: Vector2 = Vector2(0, -25)

## 头顶血条的宽高。
@export var health_bar_size: Vector2 = Vector2(28, 5)

## 移动速度，单位：像素/秒。
@export var move_speed: float = 90.0

## 攻击力：决定击球初速，数值越大球速越快。
@export var attack_power: float = 50.0

## 攻击力基准值；攻击力等于该值时击球初速为 base_kick_speed。
@export var base_attack_power: float = 50.0

## 体型倍率：缩放角色外观与碰撞体；攻击范围由体型决定，随体型同步。
@export var body_scale: float = 1.0

## 攻击范围 = 体型（碰撞半径） × 该倍率。
@export var attack_range_scale: float = 1.6

## 击打冷却，单位：秒。
@export var strike_cooldown: float = 0.7

## 攻击力等于基准值时的击球初速；实际初速 = base_kick_speed × attack_power / base_attack_power。
@export var base_kick_speed: float = 200.0

## 当前移动方向；由外部每帧设置，零向量表示停下。
var move_direction := Vector2.ZERO

## 最近一次非零移动方向；球与自身中心重合时用作击球方向。
var facing := Vector2.RIGHT

var _strike_cooldown_left := 0.0

## 场景里配置的体型基础半径；用于按体型倍率换算，不随倍率变化。
var _base_body_radius := 0.0

## 角色正常状态下的外观颜色；攻击闪白结束后渐变回该颜色。
var _body_color := Color(0.2, 0.7, 1, 1)

## 攻击闪白的渐变补间；再次攻击或重置状态时会重新开始。
var _flash_tween: Tween

## 当前生命值；初始与重新开球后的值由 reset_health() 设为 max_health。
var health: float = 0.0

@onready var body_shape: CollisionShape2D = $CollisionShape2D
@onready var visual: Polygon2D = $Visual
@onready var attack_range: Area2D = $AttackRange
@onready var attack_shape: CollisionShape2D = $AttackRange/CollisionShape2D


func _ready() -> void:
	_sync_body_scale()
	_body_color = visual.color
	_sync_attack_range()
	reset_health()


## 绘制攻击范围与头顶血条；攻击范围按实际半径画在角色周围。
func _draw() -> void:
	_draw_attack_range()

	var bar_rect := Rect2(health_bar_offset - health_bar_size * 0.5, health_bar_size)
	draw_rect(bar_rect.grow(1.0), Color(0.02, 0.03, 0.05, 0.9))
	draw_rect(bar_rect, Color(0.15, 0.18, 0.22, 0.85))

	if max_health <= 0.0:
		return

	var ratio := clampf(health / max_health, 0.0, 1.0)
	if ratio > 0.0:
		draw_rect(Rect2(bar_rect.position, Vector2(bar_rect.size.x * ratio, bar_rect.size.y)), health_bar_color)


## 在角色周围绘制攻击范围：半透明填充加一圈描边，半径与实际攻击范围一致。
func _draw_attack_range() -> void:
	var radius := get_attack_radius()
	if radius <= 0.0:
		return

	var fill_color := health_bar_color
	fill_color.a *= 0.15
	draw_circle(Vector2.ZERO, radius, fill_color)

	var outline_color := health_bar_color
	outline_color.a = 0.7
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, outline_color, 1.0, true)


func _physics_process(delta: float) -> void:
	_strike_cooldown_left = maxf(_strike_cooldown_left - delta, 0.0)
	velocity = move_direction * move_speed
	move_and_slide()


## 设置移动方向；非零方向归一化，保证斜向移动不加速。
func move_in_direction(direction: Vector2) -> void:
	if direction.is_zero_approx():
		move_direction = Vector2.ZERO
		return
	move_direction = direction.normalized()
	facing = move_direction


## 尝试击打：冷却中返回 false；否则进入冷却，并击打攻击范围内所有球。
## direction 为零向量时沿用 _get_kick_direction()（玩家仍指向鼠标，AI 可显式指定瞄准方向）。
## power_scale 缩放击球初速，供 AI 表现触球质量；默认 1 不改变玩家手感。
## 没有球在范围内也会进入冷却；返回本次是否击中了球。
func try_strike(direction: Vector2 = Vector2.ZERO, power_scale: float = 1.0) -> bool:
	if _strike_cooldown_left > 0.0:
		return false

	_strike_cooldown_left = strike_cooldown
	_play_strike_flash()

	var hit_ball := false
	for body in attack_range.get_overlapping_bodies():
		var ball := body as Ball
		if ball == null:
			continue
		_kick(ball, direction, power_scale)
		hit_ball = true
	struck.emit(self, hit_ball)
	return hit_ball


## 攻击时外观闪白，并在击打冷却时长内渐变恢复为正常颜色。
func _play_strike_flash() -> void:
	if visual == null:
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()

	visual.color = Color.WHITE
	if strike_cooldown <= 0.0:
		visual.color = _body_color
		return

	_flash_tween = create_tween()
	_flash_tween.tween_property(visual, "color", _body_color, strike_cooldown)


## 停止攻击闪白并立即恢复为正常颜色；由重置状态与重新着色调用。
func _stop_strike_flash() -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = null
	if visual != null:
		visual.color = _body_color


## 设置角色正常外观颜色（用于敌我着色）；同时结束正在进行的闪白。
func set_body_color(color: Color) -> void:
	_body_color = color
	_stop_strike_flash()


## 攻击范围内当前是否有球；供外部控制器判断是否击打，避免空挥进入冷却。
func has_ball_in_attack_range() -> bool:
	for body in attack_range.get_overlapping_bodies():
		if body is Ball:
			return true
	return false


## 当前攻击范围半径；由 _sync_attack_range() 同步后的攻击范围形状给出。
func get_attack_radius() -> float:
	var attack_circle := attack_shape.shape as CircleShape2D
	return attack_circle.radius if attack_circle != null else 0.0


## 距离冷却结束还有多久；0 表示可以立即击打。
func get_strike_cooldown_left() -> float:
	return _strike_cooldown_left


## 当前生命值。
func get_health() -> float:
	return health


## 设置生命值并夹在 0 与 max_health 之间；值变化时通知 UI 并重绘血条。
func set_health(value: float) -> void:
	var clamped := clampf(value, 0.0, max_health)
	if is_equal_approx(health, clamped):
		return
	health = clamped
	health_changed.emit(health, max_health)
	queue_redraw()


## 扣除生命值；负数或零不生效，生命值不会低于 0。
func take_damage(amount: float) -> void:
	if amount <= 0.0:
		return
	set_health(health - amount)


## 恢复生命值；负数或零不生效，生命值不会超过 max_health。
func heal(amount: float) -> void:
	if amount <= 0.0:
		return
	set_health(health + amount)


## 恢复满血；初始化与重新开球时调用。
func reset_health() -> void:
	health = max_health
	health_changed.emit(health, max_health)
	queue_redraw()


## 清空移动、速度与击打冷却；由球场控制器在重新开球时调用。
func reset_state() -> void:
	move_direction = Vector2.ZERO
	velocity = Vector2.ZERO
	_strike_cooldown_left = 0.0
	_stop_strike_flash()


## 按体型倍率同步碰撞体与外观尺寸；基础半径取场景里配置的碰撞半径。
func _sync_body_scale() -> void:
	var body_circle := body_shape.shape as CircleShape2D
	if body_circle == null:
		return

	if _base_body_radius <= 0.0:
		_base_body_radius = body_circle.radius

	var scaled_body := body_circle.duplicate() as CircleShape2D
	scaled_body.radius = _base_body_radius * maxf(body_scale, 0.01)
	body_shape.shape = scaled_body
	if visual != null:
		visual.scale = Vector2.ONE * maxf(body_scale, 0.01)


## 按体型（碰撞半径）与倍率同步攻击范围半径，避免场景里重复配置。
func _sync_attack_range() -> void:
	var attack_circle := attack_shape.shape as CircleShape2D
	if attack_circle == null or _base_body_radius <= 0.0:
		return

	var scaled := attack_circle.duplicate() as CircleShape2D
	scaled.radius = _base_body_radius * maxf(body_scale, 0.01) * attack_range_scale
	attack_shape.shape = scaled


## 把球沿击球方向踢出；初速由攻击力决定。显式传入的方向优先于模板默认方向。
func _kick(ball: Ball, direction: Vector2 = Vector2.ZERO, power_scale: float = 1.0) -> void:
	var kick_direction := direction
	if kick_direction.is_zero_approx():
		kick_direction = _get_kick_direction(ball)
	if kick_direction.is_zero_approx():
		kick_direction = facing
	ball.redirect(get_kick_speed() * maxf(power_scale, 0.0), kick_direction)


## 按攻击力换算击球初速：攻击力越大球速越快；基准值非正时不产生球速。
func get_kick_speed() -> float:
	if base_attack_power <= 0.0:
		return 0.0
	return base_kick_speed * maxf(attack_power, 0.0) / base_attack_power


## 击球方向；默认从自身指向球，子类可覆盖（如玩家改为指向鼠标）。
func _get_kick_direction(ball: Ball) -> Vector2:
	return ball.global_position - global_position
