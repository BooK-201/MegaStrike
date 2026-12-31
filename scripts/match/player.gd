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

## 玩家普攻实际查球半径相对显示攻击圈向外扩大的距离上限（逻辑像素）；只放大本机玩家的击球判定，不改变显示圈，也不作用于 AI 队友与敌人。
## 实际外扩量随目标速度在 strike_leniency_min_speed（无外扩）到 strike_leniency_max_speed（满额外扩）之间连续线性变化；
## 静止或低速目标不享受外扩，仍严格按显示攻击圈判定，避免静止时实际范围与显示圈不一致被看出。
@export_range(0.0, 12.0, 0.5) var strike_hit_radius_bonus: float = 3.0

## 玩家普攻外扩随目标速度连续缩放的下限速度：不高于此速度时宽松系数为 0；与上限之间的速度按线性比例获得部分外扩。
@export_range(0.0, 1000.0, 1.0) var strike_leniency_min_speed: float = 50.0

## 玩家普攻外扩的速度上限：达到或高于此速度时取满额 strike_hit_radius_bonus。
@export_range(0.0, 1000.0, 1.0) var strike_leniency_max_speed: float = 200.0

## 普攻按下当帧没碰到球时的宽容补判时长（秒，约为 60 物理帧/秒下的前几帧）；窗口内进入实际判定圈的球仍算本次击球，命中一次后窗口立即结束。
@export_range(0.0, 0.3, 0.01) var strike_grace_duration: float = 0.07

## 攻击范围外方向箭头的屏幕尺寸（UI 像素）；仅用于地面表现，不参与判定。
## 绘制时按当前投影比例换算成逻辑尺寸，镜头推近就缩小、拉远就放大，使箭头在屏幕上保持同样的大小（D-243）。
const AIM_ARROW_GAP_PX := 10.0
const AIM_ARROW_LENGTH_PX := 22.0
const AIM_ARROW_HALF_WIDTH_PX := 8.5

## 镜头偏远时箭头的额外缩小强度（0 不缩小）与最小缩比：在 D-243 屏幕等大基础上，
## 按角色当前投影比例相对镜头焦点处/默认取景的偏远程度线性缩小，避免远处箭头看起来和角色本体一样大。
@export_range(0.0, 1.0, 0.01) var aim_arrow_far_shrink_strength: float = 0.5
@export_range(0.5, 1.0, 0.01) var aim_arrow_far_shrink_min_scale: float = 0.8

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
			# 普通攻击打断可打断的按住技能（牵引光束）时同步结束本次技能瞄准，避免继续按住时立刻重新放出光束。
			var interrupted_charge := can_strike_interrupt_charge()
			try_player_strike()
			if interrupted_charge:
				_clear_skill_aim()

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
	var along_scale := _get_aim_arrow_screen_scale(direction)
	var across_scale := _get_aim_arrow_screen_scale(side)
	var far_shrink := _get_aim_arrow_far_shrink(direction, along_scale)
	var gap := AIM_ARROW_GAP_PX * far_shrink / along_scale
	var length := AIM_ARROW_LENGTH_PX * far_shrink / along_scale
	var half_width := AIM_ARROW_HALF_WIDTH_PX * far_shrink / across_scale
	var base_distance := maxf(get_attack_radius(), get_body_radius()) + gap
	var tip_distance := base_distance + length
	var points := PackedVector2Array([
		direction * tip_distance,
		direction * base_distance + side * half_width,
		direction * base_distance - side * half_width,
	])
	var arrow_color := health_bar_color
	arrow_color.a = 0.9
	PitchDraw.colored_polygon(self, points, arrow_color)


## 当前投影下沿给定逻辑方向每逻辑像素对应的屏幕（UI）像素；无投影接口时按 1 处理（即按逻辑像素绘制）。
func _get_aim_arrow_screen_scale(axis: Vector2) -> float:
	return _get_plane_screen_scale_at(global_position, axis)


## 逻辑平面上某点沿给定方向的屏幕像素比例；无投影接口或结果无效时按 1 处理。
func _get_plane_screen_scale_at(plane_position: Vector2, axis: Vector2) -> float:
	var pitch := get_parent()
	if pitch != null and pitch.has_method("get_plane_screen_scale"):
		var scale: Variant = pitch.call("get_plane_screen_scale", plane_position, axis)
		if (scale is float or scale is int) and is_finite(float(scale)) and float(scale) > 0.0:
			return float(scale)
	return 1.0


## 镜头偏远时箭头的额外缩比（1 不缩小）：比较角色处与镜头焦点处的投影比例得到远近差，
## 再叠加导演取景相对默认自动取景的拉远倍率；只在透视模式下生效，不会小于 aim_arrow_far_shrink_min_scale。
func _get_aim_arrow_far_shrink(direction: Vector2, along_scale: float) -> float:
	if aim_arrow_far_shrink_strength <= 0.0:
		return 1.0
	var pitch := get_parent()
	if pitch == null or not bool(pitch.get("use_perspective_view")):
		return 1.0
	var view := pitch.get_node_or_null("PitchView")
	if view == null or not view.has_method("get_camera_pose") or not view.has_method("get_fit_pose"):
		return 1.0
	var pose: Variant = view.call("get_camera_pose")
	var fit: Variant = view.call("get_fit_pose")
	if not (pose is Dictionary) or not (fit is Dictionary):
		return 1.0
	var pose_dict: Dictionary = pose
	var fit_dict: Dictionary = fit
	if not pose_dict.has("focus_plane") or not pose_dict.has("distance") or not fit_dict.has("distance"):
		return 1.0
	var focus_distance := float(fit_dict["distance"])
	var camera_distance := float(pose_dict["distance"])
	if focus_distance <= 0.0 or not is_finite(focus_distance) or not is_finite(camera_distance):
		return 1.0
	var focus_scale := _get_plane_screen_scale_at(pose_dict["focus_plane"], direction)
	if not is_finite(focus_scale) or focus_scale <= 0.0:
		return 1.0
	# 角色处比例为 1 时代表与焦点同远；导演拉远（当前相机距离超过默认取景）再额外计入偏远程度。
	var depth_ratio := along_scale / focus_scale
	var far_ratio := maxf(camera_distance / focus_distance, 1.0)
	var apparent_ratio := clampf(depth_ratio / far_ratio, 0.0, 1.0)
	var reduction := 1.0 - apparent_ratio
	return clampf(1.0 - reduction * aim_arrow_far_shrink_strength, aim_arrow_far_shrink_min_scale, 1.0)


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

## 吞噬包住球后，玩家（键鼠操控）按吐出时的鼠标方向吐出；观察场交给 AI 时沿用 AI 方案。
func uses_aimed_devour_spit() -> bool:
	return input_enabled

## 持续效果读取的当前瞄准方向：指向鼠标；输入关闭时沿用默认朝向。
func get_current_aim_direction() -> Vector2:
	if input_enabled:
		var aim := _current_aim_direction()
		if not aim.is_zero_approx():
			return aim.normalized()
	return super.get_current_aim_direction()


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


## 目标速度在 [strike_leniency_min_speed, strike_leniency_max_speed] 内线性映射为 0..1 的宽松系数；区间外钳制。
func _get_player_strike_leniency(target_speed: float) -> float:
	var min_speed := maxf(strike_leniency_min_speed, 0.0)
	var max_speed := strike_leniency_max_speed
	if max_speed <= min_speed:
		return 1.0 if target_speed > min_speed else 0.0
	return clampf((target_speed - min_speed) / (max_speed - min_speed), 0.0, 1.0)

## 玩家普攻空挥后保留前几帧的宽容补判窗口；AI 路径不读此覆盖。
func _get_player_strike_grace_duration() -> float:
	return strike_grace_duration

## 玩家击打方向为自身指向鼠标，而不是指向球。
func _get_kick_direction(_ball: Node2D) -> Vector2:
	return get_mouse_plane_position() - global_position


## 没有显式方向的击球/技能表现沿用玩家当前鼠标瞄准方向；AI 接管时不读取鼠标。
func _get_visual_default_aim_direction() -> Vector2:
	return _current_aim_direction() if input_enabled else facing
