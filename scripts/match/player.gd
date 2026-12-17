class_name Player
extends Unit

## 玩家角色：在 Unit 模板上增加键鼠操控。
## 移动：WASD 或方向键（八方向）；击打：鼠标左键，方向为玩家指向鼠标；
## 第一技能：鼠标右键；第二技能：Shift。技能方向同样指向鼠标。
## 只负责读取本机输入；比赛状态、胜负与结算仍由比赛层决定。

## 是否读取键鼠输入；作者观察场把玩家单位也交给 AI 时关闭，避免两套控制互相覆盖。
@export var input_enabled: bool = true


## 每物理帧读取移动、击打与技能，再交给 Unit 基类处理移动和冷却。
func _physics_process(delta: float) -> void:
	if input_enabled:
		var direction := Vector2(
			Input.get_axis("player_move_left", "player_move_right"),
			Input.get_axis("player_move_up", "player_move_down"))
		move_in_direction(direction)

		if Input.is_action_just_pressed("player_strike"):
			try_strike()

		var aim_direction := get_global_mouse_position() - global_position
		if Input.is_action_just_pressed("player_skill_1"):
			try_use_skill(0, aim_direction)
		if Input.is_action_just_pressed("player_skill_2"):
			try_use_skill(1, aim_direction)

	super._physics_process(delta)


## 玩家击打方向为自身指向鼠标，而不是指向球。
func _get_kick_direction(_ball: Ball) -> Vector2:
	return get_global_mouse_position() - global_position
