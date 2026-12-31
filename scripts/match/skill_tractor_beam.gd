class_name SkillTractorBeam
extends Node2D

## 牵引光束运行时（D-245，词条“偏移”）：跟随施放者的持续光束。
## 光束几何：从施放者中心沿当前瞄准方向到墙层射线命中点或最大射程；射线只检测墙层（值 1），
## 因此被墙（含弹力墙）截断、忽略屏障层（值 8），即“不能穿墙、可以穿屏障”，且不属于“穿透”词条。
## 束内球类目标（BallLike：球与冰冻角色）每帧受到指向施放者的拉力加速度（吸引型偏移）；
## 不造成伤害，不影响其他角色与召唤物。
##
## 生命周期：由 TractorBeamSkill.begin_hold 创建并持有行动锁 token；松手可请求结束，
## 未满最短持续时间时光束保底持续到最短时长；达到最长时长强制结束。
## 外部打断（眩晕/击退/重新开球/调试替换栏位）经 cancel_hold 或 dismiss() 清理，不开始冷却。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"

## 墙层位掩码，与 MapTerrain.WALL_LAYER 一致；不含屏障层 MapTerrain.BARRIER_LAYER。
const WALL_MASK: int = 1

var owner_unit: Unit
var source_slot: int = -1
var skill_ref: TractorBeamSkill
var direction: Vector2 = Vector2.RIGHT

## 保底持续时间与强制结束时间，单位：秒。
var min_duration: float = 1.0
var max_duration: float = 2.0
## 光束最大长度与束宽，单位：像素。
var beam_range: float = 320.0
var beam_width: float = 18.0
## 束内球每秒受到的指向施放者的速度增量，单位：像素/秒²。
var pull_acceleration: float = 620.0
## 由技能 begin_skill_action 取得的行动锁；自然结束时由光束解除。
var action_token: int = 0

var _elapsed: float = 0.0
var _release_requested: bool = false
var _finished: bool = false
var _length: float = 0.0
var _endpoint: Vector2 = Vector2.ZERO
var _anim_time: float = 0.0


func _ready() -> void:
	add_to_group(EFFECT_GROUP_NAME)
	PitchDraw.register(self)
	z_index = 1
	# 几何在设置位置后由 refresh_geometry() 按墙层求交得出，未求交前不绘制满射程光束。
	_endpoint = global_position
	_length = 0.0
	queue_redraw()


## 立即按当前位置与当前方向重算光束几何并重绘；创建后由技能在设置位置后调用。
func refresh_geometry() -> void:
	_resolve_geometry()
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _finished:
		return
	if not is_instance_valid(owner_unit):
		dismiss()
		return
	# 行动锁被眩晕、击退、重开等外部流程作废：取消光束且不开始冷却。
	if action_token != 0 and not owner_unit.is_skill_action_active(action_token):
		_finish(false)
		return

	_elapsed += delta
	_anim_time += delta
	# 引导期间方向持续跟随瞄准：玩家为鼠标方向，AI 为蓄力瞄准方向；松手后的保底尾部冻结最后方向。
	var live_direction := owner_unit.get_visual_live_aim_direction()
	if not _release_requested and not live_direction.is_zero_approx():
		direction = live_direction.normalized()
	global_position = owner_unit.global_position

	_resolve_geometry()
	_apply_pull(delta)

	var duration_limit := maxf(max_duration, maxf(min_duration, 0.0))
	if _elapsed + 0.000001 >= duration_limit:
		_finish(true)
		# 最长时长强制结束时玩家/AI 可能仍按住：清掉蓄力登记，避免栏位卡在蓄力态。
		if is_instance_valid(owner_unit):
			owner_unit.cancel_held_skill_charge()
		return
	if _release_requested and _elapsed + 0.000001 >= maxf(min_duration, 0.0):
		_finish(true)
		return
	queue_redraw()


## 松手请求：记录松开方向；是否立刻结束由最短持续时间保底决定。
func request_release(release_direction: Vector2 = Vector2.ZERO) -> void:
	_release_requested = true
	if not release_direction.is_zero_approx():
		direction = release_direction.normalized()


## 重新开球、试验场复位或调试替换栏位时由球场统一调用。
func dismiss() -> void:
	_finish(false)


## 光束终点：仅与墙层求交，屏障不阻挡；未命中时延伸到最大射程。
func _resolve_geometry() -> void:
	var origin := global_position
	var reach := maxf(beam_range, 0.0)
	var endpoint := origin + direction * reach
	var world_2d := get_world_2d()
	if world_2d != null:
		var query := PhysicsRayQueryParameters2D.create(origin, endpoint, WALL_MASK)
		query.collide_with_areas = false
		query.collide_with_bodies = true
		if is_instance_valid(owner_unit):
			query.exclude = [owner_unit.get_rid()]
		var hit := world_2d.direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			endpoint = hit["position"]
	_endpoint = endpoint
	_length = origin.distance_to(endpoint)


## 对光束矩形内的球类目标施加朝施放者的拉力加速度（吸引型偏移）。
func _apply_pull(delta: float) -> void:
	var origin := global_position
	var half_width := maxf(beam_width, 1.0) * 0.5
	var segment := _endpoint - origin
	var segment_length_sq := segment.length_squared()
	var accel := maxf(pull_acceleration, 0.0)
	if accel <= 0.0:
		return
	for target in BallLike.collect(get_tree()):
		var target_pos := target.global_position
		var along := 0.0
		if segment_length_sq > 0.0001:
			along = clampf((target_pos - origin).dot(segment) / segment_length_sq, 0.0, 1.0)
		var closest := origin + segment * along
		if target_pos.distance_to(closest) > half_width + BallLike.get_radius(target):
			continue
		var pull := origin - target_pos
		if pull.length_squared() <= 0.0001:
			continue
		BallLike.add_velocity(target, pull.normalized() * accel * delta)


## 统一收尾：解除行动锁、按自然结束决定是否开始冷却，并销毁本体；重复调用安全。
func _finish(start_cooldown: bool) -> void:
	if _finished:
		return
	_finished = true
	if is_instance_valid(owner_unit):
		if action_token != 0 and owner_unit.is_skill_action_active(action_token):
			owner_unit.end_skill_action(action_token)
		if start_cooldown and skill_ref != null and source_slot >= 0:
			owner_unit.start_skill_cooldown(source_slot, skill_ref.cooldown)
	set_physics_process(false)
	queue_free()


func _draw() -> void:
	if _length <= 0.01:
		return
	var team := Unit.TEAM_OWN
	if is_instance_valid(owner_unit):
		team = owner_unit.team
	var base := SkillTelegraphVisual.get_team_range_color(team)
	var width := maxf(beam_width, 1.0)
	PitchDraw.set_transform(self, Vector2.ZERO, direction.angle(), Vector2.ONE)
	var rect := Rect2(0.0, -width * 0.5, _length, width)
	PitchDraw.rect(self, rect, Color(base.r, base.g, base.b, 0.16))
	PitchDraw.rect(self, rect, Color(0.55, 0.85, 1.0, 0.55), false, 1.5, true)
	PitchDraw.line(self, Vector2.ZERO, Vector2(_length, 0.0), Color(0.78, 0.94, 1.0, 0.55), 2.2, true)
	# 向施法者方向流动的亮节，表现持续牵引。
	var gap := 42.0
	var travel := fmod(_anim_time * 150.0, gap)
	var x := _length - travel
	while x > 6.0:
		PitchDraw.line(
			self, Vector2(x, -width * 0.28), Vector2(x - 12.0, width * 0.28),
			Color(0.78, 0.94, 1.0, 0.85), 2.0, true)
		x -= gap
	PitchDraw.set_transform(self, Vector2.ZERO, 0.0, Vector2.ONE)
