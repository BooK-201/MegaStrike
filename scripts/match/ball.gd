class_name Ball
extends CharacterBody2D

## 球场上的球。
## 行为：球速不超过高速阈值时按固定减速度减速；超过阈值后超出部分的额外减速按指数增长，超得越多减速越快；
## 撞墙或球门沿法线完全反弹（不损失速度）。
## 撞到球门时通知球门扣血。
## 对外接口：redirect() 供调试指令或其他物体重定向球；respawn() 回到重生点。

## 每物理帧最多处理的连续碰撞次数，避免墙角处死循环。
const MAX_COLLISIONS_PER_FRAME := 4
## 球所在分组；供运动屏障检测需要推动的球。
const GROUP_NAME: StringName = &"balls"
## 球场景与共享球图案的基准半径；radius 以它为基准缩放视觉节点。
const BASE_RADIUS := 8.0

## 球自身判定圈（碰撞半径）的显示颜色：与玩家攻击范围同风格的黄色圈，仅表现，不参与判定。
const CONTACT_RANGE_COLOR := Color(1.0, 0.85, 0.1, 1.0)
## 判定圈填充与描边的不透明度；2D 回退与 PitchView 贴地 3D 贴花共用。
const CONTACT_RANGE_FILL_ALPHA := 0.12
const CONTACT_RANGE_OUTLINE_ALPHA := 0.85

## 球被一次攻击重定向时发出；attacker 为攻击者，可能为空（调试或其他非攻击重定向）。
signal attacked(attacker: Node)

## 球半径；同时决定碰撞半径（get_radius()）与视觉大小，以 BASE_RADIUS 为基准缩放球图案。
@export var radius: float = 8.0:
	set(value):
		radius = maxf(value, 0.0)
		_apply_radius()

## 固定减速度，单位：像素/秒²；球速不超过 high_speed_threshold 时只按它减速。
@export var deceleration: float = 25.0

## 高速阈值，单位：像素/秒；球速超过该值后，超出部分会额外增加减速度。
@export var high_speed_threshold: float = 400.0

## 高速额外减速系数，单位：1/秒；球速刚超过阈值时每多 1 像素/秒额外增加的减速度，随后超出部分的额外减速按指数增长。
@export var high_speed_deceleration_rate: float = 2.0

## 高速减速增长尺度，单位：像素/秒；超出阈值的速度每增加该尺度，额外减速度按指数上升，越小增长越陡；不大于 0 时退回线性增量。
@export var high_speed_deceleration_scale: float = 200.0

## 撞到弹力墙并完成反射后，在球速上增加的固定速度，单位：像素/秒。
@export var bounce_wall_speed_bonus: float = 80.0

## 是否显示运动拖尾。
@export var trail_enabled: bool = true

## 拖尾保留时长，单位：秒。
@export var trail_duration: float = 0.18

## 拖尾颜色；Alpha 为靠近球一端的最大不透明度。
@export var trail_color: Color = Color(1, 1, 1, 0.6):
	set(value):
		trail_color = value
		# 非加时赛期间修改时同步退出加时赛要恢复的底色。
		if not _overtime_active:
			_base_trail_color = value

## 拖尾靠近球一端的宽度相对球直径的比例。
@export var trail_width_scale: float = 0.85

## 加时赛期间球本体与拖尾通用的红色；拖尾只替换 RGB，保留原有渐变透明度。
@export var overtime_color: Color = Color(1, 0, 0, 1)

## 加时赛期间攻击踢球的初速倍率；由球场设置，非攻击重定向不受影响。
var attack_speed_multiplier := 1.0

## 加时赛配色当前是否生效；以及进入前的球本体与拖尾颜色，退出时原样恢复。
var _overtime_active := false
var _base_body_color := Color.WHITE
var _base_trail_color := Color.WHITE

## 当前重生点；由 BallSpawn 在生成球后绑定。
var spawn_point: Node2D

## 拖尾采样点的世界坐标与已存在时长；按时间从新到旧渐细、渐淡。
var _trail_positions: Array[Vector2] = []
var _trail_ages: Array[float] = []

## 被召唤物包裹控制期间：球不移动、关闭球碰撞层，并且忽略一切攻击与推动。
var _attack_protected := false
var _controller: Node = null
## 进入控制前的球碰撞层，解除控制时原样恢复。
var _saved_collision_layer := 2
## 当前球上生效的状态：键为状态 id，值为该状态的唯一实例；只在球事件发生时调用，不逐帧轮询。
var _statuses: Dictionary = {}
## 最后一次以攻击方式重定向球的单位；供撞墙触发的震荡归属最后一次击球队伍。
var _last_attacker: Unit = null

@onready var body_shape: CollisionShape2D = $CollisionShape2D
@onready var body_visual: Polygon2D = $Visual


func _ready() -> void:
	PitchDraw.register(self)
	_saved_collision_layer = collision_layer
	_base_body_color = body_visual.color
	_base_trail_color = trail_color
	_apply_radius()
	add_to_group(GROUP_NAME)


## 把 radius 同步到碰撞形状与视觉节点；碰撞形状复制一份，避免修改场景共享的子资源。
func _apply_radius() -> void:
	if body_shape == null:
		return
	var circle := body_shape.shape as CircleShape2D
	if circle != null:
		circle = circle.duplicate() as CircleShape2D
		body_shape.shape = circle
		circle.radius = radius
	if body_visual != null:
		body_visual.scale = Vector2.ONE * (radius / BASE_RADIUS)


func _physics_process(delta: float) -> void:
	if _attack_protected:
		return
	if trail_enabled:
		_age_trail(delta)
	elif not _trail_positions.is_empty():
		clear_trail()
	_slow_down(delta)
	if velocity.is_zero_approx():
		return
	_move_and_bounce(delta)
	if trail_enabled:
		_record_trail_point()


## 当前球速对应的减速度：不超过高速阈值时只有固定减速；超过阈值后额外减速度随超出量指数增长。
func get_deceleration_for_speed(speed: float) -> float:
	var base := maxf(deceleration, 0.0)
	var threshold := maxf(high_speed_threshold, 0.0)
	if speed <= threshold:
		return base
	var rate := maxf(high_speed_deceleration_rate, 0.0)
	if rate <= 0.0:
		return base
	var excess := speed - threshold
	if high_speed_deceleration_scale <= 0.0:
		return base + excess * rate
	return base + rate * high_speed_deceleration_scale * (
		exp(excess / high_speed_deceleration_scale) - 1.0)


## 按当前球速对应的减速度降低速度，速度降到 0 时停住；高速球比低速球减速更快。
func _slow_down(delta: float) -> void:
	var speed := velocity.length()
	if speed <= 0.0:
		velocity = Vector2.ZERO
		return

	speed = maxf(speed - get_deceleration_for_speed(speed) * delta, 0.0)
	if speed <= 0.0:
		velocity = Vector2.ZERO
	else:
		velocity = velocity.normalized() * speed


## 移动并按碰撞法线反弹；remainder 继续参与本帧剩余位移。
func _move_and_bounce(delta: float) -> void:
	var motion := velocity * delta
	for _collision_index in range(MAX_COLLISIONS_PER_FRAME):
		var collision := move_and_collide(motion)
		if collision == null:
			return

		var collider := collision.get_collider()
		if collider is Goal:
			# 击破球门的那一下：球门暂时不再阻挡，球保持速度继续前进，不反弹。
			if (collider as Goal).take_hit():
				return

		if collider is SkillBarrier:
			var speed_before := velocity.length()
			if receive_barrier_push((collider as SkillBarrier).get_push_velocity()):
				# 被屏障推着走：用推动后的速度走完本帧剩余位移，不再按原来的慢速反射。
				var remaining_time := collision.get_remainder().length() / maxf(speed_before, 0.001)
				motion = velocity * remaining_time
				continue

		var is_wall_bounce := _is_wall_collider(collider)
		var normal := collision.get_normal()
		velocity = velocity.bounce(normal)
		motion = collision.get_remainder().bounce(normal)
		if _is_bounce_wall(collider):
			_apply_bounce_wall_bonus()
		if is_wall_bounce:
			_notify_wall_bounce()


## 运动屏障推挤球：球比屏障的推动速度慢时（含静止与低速来球），速度直接取屏障的推动速度，
## 不叠加球的原有速度；球本来就不慢于屏障时返回 false，由碰撞按原反射规则处理。
func receive_barrier_push(push_velocity: Vector2) -> bool:
	if _attack_protected:
		return false
	var push_speed := push_velocity.length()
	if push_speed <= 0.0 or velocity.length() >= push_speed:
		return false
	velocity = push_velocity
	return true


## 碰撞体是否属于弹力墙；由 MapTerrain 在弹力墙碰撞体上标记。
func _is_bounce_wall(collider: Object) -> bool:
	return collider != null and collider.has_meta("bounce_wall") and bool(collider.get_meta("bounce_wall"))


## 碰撞体是否属于会触发撞墙反弹的墙体：地形墙与弹力墙位于碰撞层 1；球门与技能/地图屏障不算。
func _is_wall_collider(collider: Object) -> bool:
	if collider == null or collider is Goal:
		return false
	var body := collider as CollisionObject2D
	return body != null and (body.collision_layer & 1) != 0


## 反射后按固定值增加球速，方向保持反射后的方向。
func _apply_bounce_wall_bonus() -> void:
	var speed := velocity.length()
	if speed <= 0.0:
		return
	velocity = velocity.normalized() * (speed + maxf(bounce_wall_speed_bonus, 0.0))


## 推进拖尾采样点的存在时长；超时的采样点被移除，球停下后尾迹自然淡出。
func _age_trail(delta: float) -> void:
	var changed := false
	for index in range(_trail_ages.size() - 1, -1, -1):
		_trail_ages[index] += delta
		if _trail_ages[index] >= trail_duration:
			_trail_ages.remove_at(index)
			_trail_positions.remove_at(index)
			changed = true
	if changed or not _trail_positions.is_empty():
		queue_redraw()


## 记录球移动后的位置；位置几乎不变时不重复追加采样点。
func _record_trail_point() -> void:
	if trail_duration <= 0.0:
		return
	if not _trail_positions.is_empty() and _trail_positions[_trail_positions.size() - 1].distance_squared_to(global_position) < 0.01:
		return
	_trail_positions.append(global_position)
	_trail_ages.append(0.0)
	queue_redraw()


## 清空拖尾并请求重绘；由回重生点、开球重置等位置跳转调用。
func clear_trail() -> void:
	if _trail_positions.is_empty():
		return
	_trail_positions.clear()
	_trail_ages.clear()
	queue_redraw()


## 拖尾只读表现状态：世界坐标采样点与存在时长（旧到新）、保留时长、最大宽度与颜色；供 PitchView 生成 3D 拖尾网格。
func get_trail_visual_state() -> Dictionary:
	var max_width := get_radius() * 2.0 * maxf(trail_width_scale, 0.0)
	return {
		"enabled": trail_enabled and trail_duration > 0.0 and trail_color.a > 0.0 and max_width > 0.0,
		"positions": _trail_positions.duplicate(),
		"ages": _trail_ages.duplicate(),
		"duration": trail_duration,
		"max_width": max_width,
		"color": trail_color,
	}


## 在球本体图案下方绘制分段渐细、渐淡的拖尾；逐段取方向，碰墙折返时不会扭结。
## 透视模式下判定圈与拖尾改由 PitchView 生成贴地 3D 贴花/网格（角色与墙体按深度遮挡），覆盖层录制时只保留震荡环等 2D 提示。
func _draw() -> void:
	_draw_contact_range()
	_draw_shock_indicator()
	if PitchDraw.is_recording(self):
		return
	if not trail_enabled or trail_duration <= 0.0 or trail_color.a <= 0.0:
		return
	var count := _trail_positions.size()
	var max_width := get_radius() * 2.0 * maxf(trail_width_scale, 0.0)
	if count < 2 or max_width <= 0.0:
		return

	var local_points := PackedVector2Array()
	var factors: Array[float] = []
	for index in range(count):
		local_points.append(to_local(_trail_positions[index]))
		factors.append(clampf(1.0 - _trail_ages[index] / trail_duration, 0.0, 1.0))

	for index in range(count - 1):
		var start := local_points[index]
		var end := local_points[index + 1]
		var tangent := end - start
		if tangent.is_zero_approx():
			continue
		tangent = tangent.normalized()
		var normal := Vector2(-tangent.y, tangent.x)
		var start_fade := factors[index]
		var end_fade := factors[index + 1]
		var start_half_width := max_width * 0.5 * lerpf(0.12, 1.0, start_fade)
		var end_half_width := max_width * 0.5 * lerpf(0.12, 1.0, end_fade)
		var start_left := start + normal * start_half_width
		var start_right := start - normal * start_half_width
		var end_left := end + normal * end_half_width
		var end_right := end - normal * end_half_width
		var start_color := Color(trail_color.r, trail_color.g, trail_color.b, trail_color.a * pow(start_fade, 1.6))
		var end_color := Color(trail_color.r, trail_color.g, trail_color.b, trail_color.a * pow(end_fade, 1.6))
		# draw_primitive 每次最多接受 4 个点，所以每段用 4 点四边形单独绘制。
		PitchDraw.primitive(self,
			PackedVector2Array([start_left, start_right, end_right, end_left]),
			PackedColorArray([start_color, start_color, end_color, end_color]),
			PackedVector2Array()
		)


## 在球周围绘制与玩家攻击范围同风格的黄色判定圈：半透明填充加一圈描边，半径取球自身碰撞半径；仅表现，不参与判定。
func _draw_contact_range() -> void:
	# 透视模式下改由 PitchView 生成贴地 3D 贴花（球与角色按深度遮挡），覆盖层录制时跳过 2D 圆。
	if PitchDraw.is_recording(self):
		return
	var radius := get_radius()
	if radius <= 0.0:
		return
	var fill_color := Color(CONTACT_RANGE_COLOR, CONTACT_RANGE_FILL_ALPHA)
	PitchDraw.circle(self, Vector2.ZERO, radius, fill_color)
	var outline_color := Color(CONTACT_RANGE_COLOR, CONTACT_RANGE_OUTLINE_ALPHA)
	PitchDraw.arc(self, Vector2.ZERO, radius, 0.0, TAU, 40, outline_color, 1.2, true)


## 球带震荡层时在球体外画一圈震荡环与按层数排列的小点；仅表现，不参与判定。
func _draw_shock_indicator() -> void:
	var stacks := get_shock_stack_count()
	if stacks <= 0:
		return
	var color := ShockStatus.SHOCK_COLOR
	var ring_radius := get_radius() + 5.0
	PitchDraw.arc(self, Vector2.ZERO, ring_radius, 0.0, TAU, 24, Color(color, 0.85), 1.8, true)
	var pip_count := mini(stacks, 12)
	for index in range(pip_count):
		var angle := -PI * 0.5 + TAU * float(index) / float(pip_count)
		var point := Vector2(cos(angle), sin(angle)) * (ring_radius + 2.2)
		PitchDraw.circle(self, point, 1.7, color)


## 重定向球：速度设为 speed，方向设为 direction。
## speed <= 0 或 direction 为零向量时停球。
## 传入 attacker 时发出 attacked 信号，供球场结算攻击命中球的经验（D-070），并记为最后一次击球球的单位。
## normal_strike 为真表示这是单位的普通击球，会触发球上的震荡等状态；技能击球保持默认 false。
## 球被召唤物包裹控制期间忽略任何攻击重定向；只有控制者调用 release_hold_and_kick() 才能踢出。
func redirect(
	speed: float, direction: Vector2, attacker: Node = null, normal_strike: bool = false
) -> void:
	if _attack_protected:
		return
	if speed <= 0.0 or direction.is_zero_approx():
		velocity = Vector2.ZERO
	else:
		# 加时赛倍率只作用于攻击踢球；无攻击者的重定向（复位、调试等）保持原速。
		if attacker != null and is_instance_valid(attacker):
			speed *= maxf(attack_speed_multiplier, 0.0)
		velocity = direction.normalized() * speed

	if attacker != null and is_instance_valid(attacker):
		var attacker_unit := attacker as Unit
		if attacker_unit != null:
			_last_attacker = attacker_unit
		attacked.emit(attacker)
	if normal_strike and attacker != null and attacker is Unit:
		_notify_normal_struck(attacker as Unit)


## 由球场在进入/退出加时赛时调用：active 为真时球本体与拖尾变红，并启用攻击初速倍率。
func set_overtime_active(active: bool, multiplier: float) -> void:
	attack_speed_multiplier = multiplier if active else 1.0
	if active == _overtime_active:
		return
	_overtime_active = active
	if body_visual != null:
		if active:
			body_visual.color = overtime_color
			trail_color = Color(overtime_color.r, overtime_color.g, overtime_color.b, _base_trail_color.a)
		else:
			body_visual.color = _base_body_color
			trail_color = _base_trail_color
	queue_redraw()


## 球当前是否被某个召唤物包裹控制并免疫攻击。
func is_attack_protected() -> bool:
	return _attack_protected


## 当前控球者是否为指定节点；未被控制或控球者不同时返回 false。
func is_attack_protected_by(controller: Node) -> bool:
	return _attack_protected and _controller == controller


## 由召唤物开始包裹球：停球、清除拖尾并暂时关闭球所在的碰撞层，之后球不再移动或被攻击。
## 同一时间只允许一个控球者；已被控制时返回 false。
func begin_hold(controller: Node) -> bool:
	if _attack_protected or controller == null or not is_instance_valid(controller):
		return false
	_attack_protected = true
	_controller = controller
	collision_layer = 0
	velocity = Vector2.ZERO
	clear_trail()
	return true


## 解除包裹并使球重新可被攻击；controller 为空时允许球场重置强制解除。
## 控制者不匹配时不改变状态，返回 false。
func cancel_hold(controller: Node = null) -> bool:
	if not _attack_protected:
		return false
	if controller != null and _controller != controller:
		return false
	_attack_protected = false
	_controller = null
	velocity = Vector2.ZERO
	# 可能在物理信号回调中被清除；延迟恢复，并跳过已经被新一次包裹接管的情况。
	call_deferred("_restore_collision_layer")
	return true


## 由控球召唤物在包裹时间结束后踢出球：解除保护、恢复碰撞层，再按给定方向与速度重定向。
## 只有当前控球者能调用；成功后仍会像普通击球一样发出 attacked 信号。
func release_hold_and_kick(
	speed: float, direction: Vector2, attacker: Node = null, controller: Node = null
) -> bool:
	if not _attack_protected or _controller == null or _controller != controller:
		return false
	_attack_protected = false
	_controller = null
	collision_layer = _saved_collision_layer
	velocity = Vector2.ZERO
	redirect(speed, direction, attacker)
	return true


## 延迟恢复已解除保护的球碰撞层；若球在延迟执行前又被包裹，则保持关闭。
func _restore_collision_layer() -> void:
	if not _attack_protected:
		collision_layer = _saved_collision_layer


## 当前碰撞半径；供 AI 判断有效击打距离。
func get_radius() -> float:
	var circle := body_shape.shape as CircleShape2D
	return circle.radius if circle != null else 0.0


## 当前球体外观颜色（含加时等状态变化）；3D 表现层只读同步用。
func get_body_color() -> Color:
	if body_visual != null:
		return body_visual.color
	return _base_body_color


## 最后一次以攻击重定向球的单位；已被释放或未记录时返回 null。
func get_last_attacker() -> Unit:
	if _last_attacker != null and is_instance_valid(_last_attacker):
		return _last_attacker
	return null


## 清除最后一次击球球的单位记录。
func clear_last_attacker() -> void:
	_last_attacker = null


## 按状态 id 取当前生效的状态实例；没有时返回 null。
func get_status(status_id: StringName) -> BallStatus:
	return _statuses.get(status_id) as BallStatus


## 登记一个状态；同一 status_id 只保留一个实例，层数等内容由状态自己维护。
func add_status(status: BallStatus) -> void:
	if status == null:
		return
	var status_id := status.get_status_id()
	if status_id == &"":
		return
	_statuses[status_id] = status
	notify_status_changed()


## 球当前的震荡层数；没有震荡状态时为 0。
func get_shock_stack_count() -> int:
	var status := get_status(ShockStatus.STATUS_ID)
	return status.get_stack_count() if status != null else 0


## 清除全部球状态；重新开球、开球重置或球场重置时调用。
func clear_statuses() -> void:
	if _statuses.is_empty():
		return
	for status in _statuses.values():
		if status != null:
			(status as BallStatus).on_reset(self)
	_statuses.clear()
	queue_redraw()


## 施加指定状态的技能栏位被替换时，通知状态移除该来源的内容。
func notify_owner_slot_replaced(owner_unit: Unit, slot: int) -> void:
	if _statuses.is_empty():
		return
	for status in _statuses.values():
		if status != null:
			(status as BallStatus).on_owner_slot_replaced(self, owner_unit, slot)
	_remove_empty_statuses()
	queue_redraw()


## 状态层数变化后刷新球体上的状态绘制。
func notify_status_changed() -> void:
	queue_redraw()


## 普通击球命中球：把事件交给当前已登记的状态，不逐帧轮询。
func _notify_normal_struck(striker: Unit) -> void:
	if _statuses.is_empty():
		return
	for status in _statuses.values():
		if status != null:
			(status as BallStatus).on_normal_struck(self, striker)
	_remove_empty_statuses()
	queue_redraw()


## 球撞墙反弹：把事件交给当前已登记的状态，不逐帧轮询。
func _notify_wall_bounce() -> void:
	if _statuses.is_empty():
		return
	for status in _statuses.values():
		if status != null:
			(status as BallStatus).on_wall_bounce(self)
	_remove_empty_statuses()
	queue_redraw()


## 移除内容已空的状态实例。
func _remove_empty_statuses() -> void:
	var empty_ids: Array = []
	for status_id in _statuses.keys():
		var status := _statuses[status_id] as BallStatus
		if status == null or status.is_empty():
			empty_ids.append(status_id)
	for status_id in empty_ids:
		_statuses.erase(status_id)


## 由球重生点绑定重生位置。
func set_spawn_point(point: Node2D) -> void:
	spawn_point = point


## 回到重生点并清空速度；未配置重生点时只清空速度。同时清除球状态与最后击球记录。
func respawn() -> void:
	cancel_hold()
	velocity = Vector2.ZERO
	clear_trail()
	clear_statuses()
	clear_last_attacker()
	if is_instance_valid(spawn_point):
		global_position = spawn_point.global_position
