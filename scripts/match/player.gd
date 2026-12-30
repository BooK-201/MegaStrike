class_name Player
extends Unit

## 玩家角色：在 Unit 模板上增加键鼠操控。
## 移动：WASD 或方向键（八方向）；击打：鼠标左键，方向为玩家指向鼠标；
## 第一技能：鼠标右键；第二技能：Shift。技能方向同样指向鼠标。
## 技能改为按住显示半透明预览、松开时按当前朝向释放；瞄准期间可按 C 取消本次瞄准且不释放。
## 按住蓄力的技能（超新星、冰锥）属于蓄力状态，不使用瞄准取消。
## 只负责读取本机输入；比赛状态、胜负与结算仍由比赛层决定。

## 是否读取键鼠输入；作者观察场把玩家单位也交给 AI 时关闭，避免两套控制互相覆盖。
@export var input_enabled: bool = true

## 玩家普攻实际查球半径相对显示攻击圈向外扩大的距离（逻辑像素）；只放大本机玩家的击球判定，不改变显示圈，也不作用于 AI 队友与敌人。
## 外扩仅对正在移动的球生效，静止球仍严格按显示攻击圈判定，避免静止时实际范围与显示圈不一致被看出。
@export_range(0.0, 12.0, 0.5) var strike_hit_radius_bonus: float = 3.0

## 普攻按下当帧没碰到球时的宽容补判时长（秒，约为 60 物理帧/秒下的前几帧）；窗口内进入实际判定圈的球仍算本次击球，命中一次后窗口立即结束。
@export_range(0.0, 0.3, 0.01) var strike_grace_duration: float = 0.07

## 攻击范围外的方向箭头尺寸；仅用于地面表现，不参与判定。
const AIM_ARROW_GAP := 4.0
const AIM_ARROW_LENGTH := 9.0
const AIM_ARROW_HALF_WIDTH := 3.5

## 当前正在预览的技能栏位；-1 表示没有在按住技能键。
var _aim_slot := -1
## 技能预览节点；作为玩家子节点跟随移动与瞄准。
var _skill_preview: SkillPreview
## 暂停时保留最后一次瞄准方向，避免透视覆盖层继续跟随鼠标。
var _last_aim_arrow_direction := Vector2.ZERO


func _ready() -> void:
	super._ready()
	_skill_preview = SkillPreview.new()
	_skill_preview.name = "SkillPreview"
	_skill_preview.owner_unit = self
	add_child(_skill_preview)


## 每物理帧读取移动、击打与技能，再交给 Unit 基类处理移动和冷却。
func _physics_process(delta: float) -> void:
	if input_enabled:
		var direction := Vector2(
			Input.get_axis("player_move_left", "player_move_right"),
			Input.get_axis("player_move_up", "player_move_down"))
		move_in_direction(direction)

		if Input.is_action_just_pressed("player_strike"):
			try_player_strike()

		_update_skill_aim()
	else:
		_clear_skill_aim()

	super._physics_process(delta)
	# 普通 2D 模式也需要每帧重绘，让箭头跟随鼠标；透视覆盖层自行逐帧记录。
	queue_redraw()


## 在攻击范围圆圈外绘制扁平瞄准箭头；准备阶段隐藏，AI 接管或暂停时不更新方向。
func _draw_ground_feedback() -> void:
	super._draw_ground_feedback()
	if not input_enabled:
		return
	var pitch := get_parent()
	if pitch != null and pitch.has_method("is_preparing_match") and bool(pitch.call("is_preparing_match")):
		return
	if get_tree() == null or not get_tree().paused:
		_last_aim_arrow_direction = _current_aim_direction()
	var direction := _last_aim_arrow_direction
	if direction.is_zero_approx():
		return
	direction = direction.normalized()
	var side := Vector2(-direction.y, direction.x)
	var base_distance := maxf(get_attack_radius(), get_body_radius()) + AIM_ARROW_GAP
	var tip_distance := base_distance + AIM_ARROW_LENGTH
	var points := PackedVector2Array([
		direction * tip_distance,
		direction * base_distance + side * AIM_ARROW_HALF_WIDTH,
		direction * base_distance - side * AIM_ARROW_HALF_WIDTH,
	])
	var arrow_color := health_bar_color
	arrow_color.a = 0.9
	PitchDraw.colored_polygon(self, points, arrow_color)


## 按下技能键开始瞄准并显示预览，按住期间方向跟随鼠标，松开时释放。
func _update_skill_aim() -> void:
	var pressed_slot := -1
	if Input.is_action_just_pressed("player_skill_1"):
		pressed_slot = 0
	if Input.is_action_just_pressed("player_skill_2"):
		pressed_slot = 1
	if pressed_slot >= 0:
		if is_rocket_charge_active():
			var pressed_skill := get_skill(pressed_slot)
			if pressed_skill is RocketChargeSkill:
				# 按冲撞键本身只主动停止当前冲撞，不开始重新瞄准。
				request_stop_rocket_charge()
				pressed_slot = -1
			elif pressed_skill != null and pressed_skill.has_tag(Skill.TAG_MELEE):
				if pressed_skill.has_tag(Skill.TAG_MOVEMENT):
					# 带位移词条的近战技能在冲撞期间不可释放，也不影响当前冲撞。
					pressed_slot = -1
				# 其余近战技能可直接瞄准，冲撞继续。
			else:
				request_stop_rocket_charge()
		if pressed_slot >= 0:
			_begin_skill_aim(pressed_slot)

	if _aim_slot < 0:
		return
	if get_skill(_aim_slot) == null:
		_clear_skill_aim()
		return
	if is_skill_use_locked() and not is_skill_charging(_aim_slot):
		_clear_skill_aim()
		return
	# 按 C 只取消“瞄准”：清除预览、不释放且不影响冷却；正在蓄力的技能不在此列。
	if Input.is_action_just_pressed("player_skill_cancel") and not is_skill_charging(_aim_slot):
		_clear_skill_aim()
		return

	var aim_direction := _current_aim_direction()
	set_visual_aim_direction(aim_direction)
	var action := _skill_action_name(_aim_slot)
	if Input.is_action_just_released(action):
		var slot := _aim_slot
		var skill := get_skill(slot)
		_clear_skill_aim()
		if skill != null and skill.uses_hold():
			if is_skill_charging(slot):
				release_skill_hold(slot, aim_direction)
		else:
			try_use_skill(slot, aim_direction)
		return
	if not Input.is_action_pressed(action):
		_clear_skill_aim()
		return

	var skill_available := (
		get_skill_cooldown_left(_aim_slot) <= 0.0
		and (not is_skill_active(_aim_slot) or is_skill_charging(_aim_slot))
	)
	# 按住期间冷却结束：蓄力技能从这一刻开始蓄力，保证预览转为彩色后松开能够正常释放。
	var aim_skill := get_skill(_aim_slot)
	if aim_skill != null and aim_skill.uses_hold() and not is_skill_charging(_aim_slot) and skill_available:
		begin_skill_hold(_aim_slot, aim_direction)
	_skill_preview.show_preview(
		aim_skill, aim_direction, get_skill_charge_elapsed(_aim_slot), skill_available,
		is_skill_charging(_aim_slot))


## 开始瞄准指定技能栏位；空栏位或行动锁定时忽略。
## 需要按住蓄力的技能在按下的瞬间开始蓄力，方向在松开时按当前瞄准方向结算。
func _begin_skill_aim(slot: int) -> void:
	if is_skill_use_locked() or get_skill(slot) == null:
		return
	_aim_slot = slot
	var skill := get_skill(slot)
	if skill != null and skill.uses_hold():
		begin_skill_hold(slot, _current_aim_direction())


## 结束瞄准并清除预览。
func _clear_skill_aim() -> void:
	_aim_slot = -1
	clear_visual_aim_direction()
	if _skill_preview != null and is_instance_valid(_skill_preview):
		_skill_preview.clear_preview()


## 暂停时清理按住输入：清除技能瞄准/预览与未释放的蓄力，并停止移动意图；
## 不释放技能、不开始冷却，也不改动生命、冷却或其他比赛状态。
func cancel_pause_input() -> void:
	_clear_skill_aim()
	cancel_held_skill_charge()
	move_direction = Vector2.ZERO


## 鼠标指向在逻辑平面上的坐标；透视路径射线未与地面相交时返回自身位置，使瞄准为零向量。
func get_mouse_plane_position() -> Vector2:
	var pitch := get_parent()
	if pitch != null and pitch.has_method("get_mouse_plane_position"):
		var plane_position: Variant = pitch.call("get_mouse_plane_position")
		if plane_position is Vector2:
			return plane_position as Vector2
		return global_position
	return get_global_mouse_position()


## 当前鼠标指向；鼠标与角色重合时退回最近朝向。
func _current_aim_direction() -> Vector2:
	var aim := get_mouse_plane_position() - global_position
	return aim if not aim.is_zero_approx() else facing


## 弹簧连跳每次落地时读取鼠标当前位置，作为下一跳的落点向量（由运行时限制在射程内）。
## 本机输入关闭（作者观察场把玩家交给 AI）时使用 AI 控制器写入的目标。
func get_chained_jump_hop_offset(hops_left: int, cast_range: float) -> Vector2:
	if input_enabled:
		return _current_aim_direction()
	return super.get_chained_jump_hop_offset(hops_left, cast_range)

## 弹簧连跳的飞行预览：下一跳的方向取“当前这一跳的落点 → 鼠标”，
## 与落地那一刻 get_chained_jump_hop_offset() 的取值一致，并随鼠标实时更新。
func get_chained_jump_preview_offset(from_position: Vector2) -> Vector2:
	if input_enabled:
		var aim := get_mouse_plane_position() - from_position
		return aim if not aim.is_zero_approx() else facing
	return super.get_chained_jump_preview_offset(from_position)


## 技能栏位对应的输入动作名。
func _skill_action_name(slot: int) -> StringName:
	return &"player_skill_1" if slot == 0 else &"player_skill_2"


## 重新开球或冻结时取消正在进行的瞄准，避免预览残留。
func reset_state() -> void:
	_clear_skill_aim()
	super.reset_state()


## 玩家普攻实际判定圈比显示攻击范围外扩 strike_hit_radius_bonus；AI 路径不读此覆盖。
func _get_player_strike_radius_bonus() -> float:
	return strike_hit_radius_bonus

## 玩家普攻空挥后保留前几帧的宽容补判窗口；AI 路径不读此覆盖。
func _get_player_strike_grace_duration() -> float:
	return strike_grace_duration

## 玩家击打方向为自身指向鼠标，而不是指向球。
func _get_kick_direction(_ball: Ball) -> Vector2:
	return get_mouse_plane_position() - global_position


## 没有显式方向的击球/技能表现沿用玩家当前鼠标瞄准方向；AI 接管时不读取鼠标。
func _get_visual_default_aim_direction() -> Vector2:
	return _current_aim_direction() if input_enabled else facing
