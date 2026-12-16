class_name AiController
extends RefCounted

## 单个 AI 球员的控制器：读取 WorldView，输出 AiIntent。
## 只做决策，不直接移动单位或踢球；由 Pitch 每物理帧读取意图并施加到 Unit 上。

enum Team { OWN, ENEMY }
enum Role { GOALKEEPER, FORWARD }

## 追球/接应时距目标点小于该值就不再主动移动。
const STOP_DISTANCE := 2.0
## 目标点离场地内框的最小边距，避免把单位指挥进墙体。
const EDGE_MARGIN := 12.0

## 所属单位；由 Pitch 在生成单位时注入。
var unit: Unit

## 所属队伍与职责；由 Pitch 按重生点槽位注入。
var team: int = Team.OWN
var role: int = Role.FORWARD

## 该单位的初始重生点，用作回位/接应的基准位置。
var home_position := Vector2.ZERO

## 本帧是否被 TeamAI 选为主追球者。
var is_primary_chaser := false

## 本帧输出的行动意图。
var intent := AiIntent.new()

## 最近一次决策选择的目标点；供调试显示使用。
var target_position := Vector2.ZERO

## 当前决策状态的中文描述；供调试显示使用。
var debug_state := "待机"

## AI 调参；由 Pitch 的 AI 分组参数注入。
var separation_distance := 36.0
var keeper_lane_limit := 72.0
var keeper_advance_limit := 48.0
var support_advance := 80.0
## 预测球速时按比例低估的幅度；0 表示完全准确。
var prediction_error := 0.0
## 瞄准方向上的摆动幅度，单位：弧度；0 表示无误差。
var aim_error_radians := 0.0

## 瞄准误差的确定性摆动频率；不引入随机数，保证同一参数下可复现。
const AIM_ERROR_FREQUENCY := 2.3


## 重新开球/冻结时清空控制状态，单位由 Pitch 复位。
func reset() -> void:
	intent.reset()
	is_primary_chaser = false
	debug_state = "待机"
	if unit != null:
		target_position = unit.global_position


## 每物理帧决策一次：目前由主追球者执行追球与射门，其余职责在后续切片接入。
func update(world: WorldView, _delta: float) -> void:
	intent.reset()
	var self_state := world.find_unit(unit)
	if self_state == null:
		debug_state = "无快照"
		return
	target_position = self_state.position

	if role == Role.GOALKEEPER:
		_update_goalkeeper(world, self_state)
	elif is_primary_chaser:
		_update_chaser(world, self_state)
	else:
		_update_support(world, self_state)

	_strike_if_possible(world, self_state)


## 门将：在球门附近横向跟球，并按可调上限适度向场内出击。
func _update_goalkeeper(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var attack_sign := _attack_sign()
	var lane_y := clampf(world.ball_position.y, -keeper_lane_limit, keeper_lane_limit)
	var toward_field := (world.ball_position.x - home_position.x) * attack_sign
	var advance := clampf(toward_field, 0.0, keeper_advance_limit)
	var target := Vector2(home_position.x + attack_sign * advance, lane_y)
	debug_state = "出击" if advance > 0.0 else "守位"
	_set_move_target(world, self_state, target, 0.7)


## 主追球者：按球路预测选拦截点并移动，进入攻击范围后射向对方球门。
func _update_chaser(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var reach := self_state.attack_radius + world.ball_radius
	var velocity_scale := clampf(1.0 - prediction_error, 0.0, 1.0)
	var target := world.find_intercept_position(self_state.position, self_state.move_speed, reach, velocity_scale)
	debug_state = "追球"
	_set_move_target(world, self_state, target, 0.35)


## 非主追球者前锋：保持自己的边路，随球的前压/回收适度移动接应。
func _update_support(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var attack_sign := _attack_sign()
	var half_width := maxf(world.field_bounds.size.x * 0.5, 1.0)
	var push := clampf(world.ball_position.x * attack_sign / half_width, -1.0, 1.0)
	var target := home_position + Vector2(attack_sign * support_advance * push, 0.0)
	debug_state = "接应"
	_set_move_target(world, self_state, target, 0.8)


## 我方进攻方向为右（+1），敌方为左（-1）。
func _attack_sign() -> float:
	return 1.0 if team == Team.OWN else -1.0


## 设置移动目标：把目标约束到场地内，叠加队友/对手避让后输出意图。
func _set_move_target(world: WorldView, self_state: WorldView.UnitSnapshot, target: Vector2, separation_weight: float) -> void:
	var clamped := world.clamp_to_field(target, EDGE_MARGIN)
	target_position = clamped

	var to_target := clamped - self_state.position
	var desired := Vector2.ZERO
	if to_target.length() > STOP_DISTANCE:
		desired = to_target.normalized()

	var steering := desired + _separation(world, self_state) * separation_weight
	if steering.length() > 0.01:
		intent.move_direction = steering.normalized()
	else:
		intent.move_direction = Vector2.ZERO


## 与附近单位保持间距；单位之间没有实体碰撞，由 AI 自己避让。
func _separation(world: WorldView, self_state: WorldView.UnitSnapshot) -> Vector2:
	var result := Vector2.ZERO
	for other in world.units:
		if other.unit == self_state.unit:
			continue
		var offset := self_state.position - other.position
		var distance := offset.length()
		if distance > 0.001 and distance < separation_distance:
			result += offset / distance * (1.0 - distance / separation_distance)
	return result


## 攻击范围内有球且冷却就绪时，朝对方球门方向击打。
func _strike_if_possible(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	if not self_state.ball_in_range:
		return
	if not self_state.strike_ready:
		debug_state = "冷却"
		return

	var goal := world.right_goal_position if team == Team.OWN else world.left_goal_position
	var aim := goal - world.ball_position
	if aim.is_zero_approx():
		return

	intent.strike = true
	intent.strike_direction = _apply_aim_error(world, aim.normalized())
	debug_state = "击球"


## 按确定性摆动给射击方向叠加瞄准误差；aim_error_radians 为 0 时原样返回。
func _apply_aim_error(world: WorldView, direction: Vector2) -> Vector2:
	if aim_error_radians <= 0.0:
		return direction

	var phase := home_position.x * 0.031 + home_position.y * 0.017 + float(team) * 1.3 + float(role) * 0.9
	var error_angle := sin(world.elapsed_time * AIM_ERROR_FREQUENCY + phase) * aim_error_radians
	return direction.rotated(error_angle)
