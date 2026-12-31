class_name SkillPreview
extends Node2D

## 技能预览的半透明占位节点：玩家按住技能键时显示，AI 蓄力超新星时也用它显示范围。
## 只负责绘制，不参与判定、碰撞、冷却或输入映射；由 Player 或蓄力技能创建并驱动。

## 预览填充与描边的透明度；就绪时统一使用队伍范围配色（我方蓝色、敌方红色，玩家预览为蓝色，D-242）。
const FILL_ALPHA := 0.1
const OUTLINE_ALPHA := 0.375
const LINE_WIDTH := 1.5
const DASH_LENGTH := 8.0
## 技能冷却或生效中不可用时的灰色预览。
const UNAVAILABLE_COLOR := Color(0.55, 0.55, 0.55, 1.0)

## 预览所属单位；由创建方在加入场景树前写入。
var owner_unit: Unit
## 当前预览的技能；null 表示没有预览。
var skill: Skill
## 当前瞄准方向（世界方向）；预览按单位局部坐标绘制。
var direction := Vector2.RIGHT
## 原始瞄准向量的长度；供“鼠标附近最近的队友”等按瞄准位置选择的技能使用。
var aim_distance := 0.0
## 当前蓄力技能已蓄力的时间，单位：秒；非蓄力技能为 0。
var charge_elapsed := 0.0
## 当前预览是否可用；不可用时改用灰色，表示冷却或持续生效尚未结束。
var available := true
## 蓄力或前摇阶段是否使用队伍范围配色（我方蓝、敌方红，敌方更不透明）。
var use_team_range_colors := false
## 自动跟随的蓄力技能栏位；-1 表示由外部逐帧传入已蓄力时间。
var _follow_charge_slot := -1
## 自动跟随前摇行动锁的施放者与 token；-1 表示当前不是前摇预览。
var _follow_windup_caster: Unit
var _follow_windup_token := -1
## 本次预览的豆腐要塞实际落点（含碰墙提前落地的投射物）；在 show_preview 里算好供 _draw 使用。
var _tofu_layout: Array[Dictionary] = []


func _ready() -> void:
	PitchDraw.register(self)
	z_index = -1
	visible = false
	set_process(false)


## 让预览自动跟随指定栏位的蓄力；蓄力结束后自动隐藏。
func follow_charge(target_skill: Skill, aim_direction: Vector2, slot: int) -> void:
	_follow_charge_slot = slot
	_follow_windup_caster = null
	_follow_windup_token = -1
	var elapsed := 0.0
	if owner_unit != null:
		elapsed = owner_unit.get_skill_charge_elapsed(slot)
	show_preview(target_skill, aim_direction, elapsed, true, true)
	set_process(_follow_charge_slot >= 0)


## 让预览跟随一次前摇行动锁；行动锁失效或被打断时自动隐藏。
func follow_windup(target_skill: Skill, aim_direction: Vector2, slot: int, action_token: int) -> void:
	_follow_charge_slot = -1
	_follow_windup_caster = owner_unit
	_follow_windup_token = action_token
	show_preview(target_skill, aim_direction, 0.0, true, true)
	set_process(_follow_windup_token >= 0)


func _process(_delta: float) -> void:
	if _follow_windup_token >= 0:
		if (
			_follow_windup_caster == null
			or not is_instance_valid(_follow_windup_caster)
			or not _follow_windup_caster.is_skill_action_active(_follow_windup_token)
		):
			clear_preview()
		return
	if _follow_charge_slot < 0:
		return
	if skill == null or owner_unit == null or not owner_unit.is_skill_charging(_follow_charge_slot):
		clear_preview()
		return
	charge_elapsed = owner_unit.get_skill_charge_elapsed(_follow_charge_slot)
	# 蓄力预览跟随运行时当前实际瞄准方向：AI 蓄力转向时射线与占位一起逐步转动。
	var charge_direction := owner_unit.get_skill_charge_direction(_follow_charge_slot)
	if not charge_direction.is_zero_approx():
		direction = charge_direction
	queue_redraw()


## 更新当前预览的技能、瞄准方向、蓄力时间与可用状态；技能为空时隐藏。
func show_preview(
	target_skill: Skill,
	aim_direction: Vector2,
	elapsed: float = 0.0,
	skill_available: bool = true,
	team_range_colors: bool = false
) -> void:
	if target_skill == null:
		clear_preview()
		return

	var resolved_direction := aim_direction
	if resolved_direction.is_zero_approx() and owner_unit != null:
		resolved_direction = owner_unit.facing
	if resolved_direction.is_zero_approx():
		resolved_direction = Vector2.RIGHT

	skill = target_skill
	aim_distance = aim_direction.length()
	direction = resolved_direction.normalized()
	charge_elapsed = maxf(elapsed, 0.0)
	available = skill_available
	use_team_range_colors = team_range_colors
	_tofu_layout.clear()
	if target_skill is TofuFortressSkill and owner_unit != null and owner_unit.is_inside_tree():
		var world_2d := owner_unit.get_world_2d()
		var space_state := world_2d.direct_space_state if world_2d != null else null
		_tofu_layout = (target_skill as TofuFortressSkill).get_barrier_placements(
			owner_unit, direction, space_state)
	visible = true
	queue_redraw()


## 隐藏并清空预览。
func clear_preview() -> void:
	skill = null
	visible = false
	use_team_range_colors = false
	_follow_charge_slot = -1
	_follow_windup_caster = null
	_follow_windup_token = -1
	_tofu_layout.clear()
	set_process(false)
	queue_redraw()


func _draw() -> void:
	if skill == null or owner_unit == null:
		return

	var base_color := SkillTelegraphVisual.get_team_range_color(owner_unit.team) if available else UNAVAILABLE_COLOR
	var fill := base_color
	var outline := base_color
	if use_team_range_colors:
		fill = base_color
		fill.a = SkillTelegraphVisual.get_windup_fill_alpha(owner_unit.team)
		outline = base_color
		outline.a = SkillTelegraphVisual.get_outline_alpha(owner_unit.team)
	else:
		fill.a = FILL_ALPHA
		outline.a = OUTLINE_ALPHA

	if skill is MissileSkill:
		_draw_missile(skill as MissileSkill, fill, outline)
	elif skill is HeavyPunchSkill:
		_draw_heavy_punch(skill as HeavyPunchSkill, fill, outline)
	elif skill is CloudHandSkill:
		_draw_cloud_hand(skill as CloudHandSkill, fill, outline)
	elif skill is ButterflyDanceSkill:
		_draw_butterfly_dance(skill as ButterflyDanceSkill, fill, outline)
	elif skill is LaserSkill:
		_draw_laser(skill as LaserSkill, fill, outline)
	elif skill is LightningStrikeSkill:
		_draw_lightning_strike(skill as LightningStrikeSkill, fill, outline)
	elif skill is SummonDogSkill:
		_draw_summon_dog(skill as SummonDogSkill, fill, outline)
	elif skill is BatSwarmSkill:
		_draw_bat_swarm(skill as BatSwarmSkill, fill, outline)
	elif skill is WindBombSkill:
		_draw_wind_bomb(skill as WindBombSkill, fill, outline)
	elif skill is SpeedBoostSkill:
		_draw_speed_boost(fill, outline)
	elif skill is JumpSkill:
		_draw_jump(skill as JumpSkill, fill, outline)
	elif skill is BarrierSkill:
		_draw_barrier(skill as BarrierSkill, fill, outline)
	elif skill is SupernovaSkill:
		_draw_supernova(skill as SupernovaSkill, fill, outline)
	elif skill is BurstMissileSkill:
		_draw_burst_missile(skill as BurstMissileSkill, fill, outline)
	elif skill is HookSkill:
		_draw_hook(skill as HookSkill, fill, outline)
	elif skill is VolleySkill:
		_draw_volley(skill as VolleySkill, fill, outline)
	elif skill is FlyingKickSkill:
		_draw_flying_kick(skill as FlyingKickSkill, fill, outline)
	elif skill is RocketChargeSkill:
		_draw_rocket_charge(skill as RocketChargeSkill, fill, outline)
	elif skill is RollingAttackSkill:
		_draw_rolling_attack(skill as RollingAttackSkill, fill, outline)
	elif skill is TofuFortressSkill:
		_draw_tofu_fortress(skill as TofuFortressSkill, fill, outline)
	elif skill is HammerSwingSkill:
		_draw_hammer_swing(skill as HammerSwingSkill, fill, outline)
	elif skill is SweepLegSkill:
		_draw_sweep_leg(skill as SweepLegSkill, fill, outline)
	elif skill is OverdriveSkill:
		_draw_overdrive(fill, outline)
	elif skill is DeployTurretSkill:
		_draw_deploy_turret(skill as DeployTurretSkill, fill, outline)
	elif skill is SlimeLaunchSkill:
		_draw_slime_launch(skill as SlimeLaunchSkill, fill, outline)
	elif skill is FlailSmashSkill:
		_draw_flail_smash(skill as FlailSmashSkill, fill, outline)
	elif skill is ShieldBashSkill:
		_draw_shield_bash(skill as ShieldBashSkill, fill, outline)
	elif skill is IceSpikeSkill:
		_draw_ice_spike(skill as IceSpikeSkill, fill, outline)
	elif skill is IceRingSkill:
		_draw_ice_ring(skill as IceRingSkill, fill, outline)
	elif skill is WindBladeSkill:
		_draw_wind_blade(skill as WindBladeSkill, fill, outline)
	elif skill is BalloonSkill:
		_draw_balloon(skill as BalloonSkill, fill, outline)
	elif skill is SpringJumpSkill:
		_draw_spring_jump(skill as SpringJumpSkill, fill, outline)
	elif skill is BoomerangRingSkill:
		_draw_boomerang_ring(skill as BoomerangRingSkill, fill, outline)
	elif skill is HealBombSkill:
		_draw_heal_bomb(skill as HealBombSkill, fill, outline)
	elif skill is IgniteSkill:
		_draw_ignite(skill as IgniteSkill, fill, outline)
	elif skill is LightBladeSkill:
		_draw_light_blade(skill as LightBladeSkill, fill, outline)
	elif skill is StarFallSkill:
		_draw_star_fall(skill as StarFallSkill, fill, outline)
	elif skill is ShockEnchantSkill:
		_draw_shock_enchant(fill, outline)
	elif skill is RollingLogSkill:
		_draw_rolling_log(skill as RollingLogSkill, fill, outline)
	elif skill is TractorBeamSkill:
		_draw_tractor_beam(skill as TractorBeamSkill, fill, outline)
	elif skill is CottonBombSkill:
		_draw_cotton_bomb(skill as CottonBombSkill, fill, outline)
	elif skill is GravityWellSkill:
		_draw_gravity_well(skill as GravityWellSkill, fill, outline)
	elif skill is BallChaseDashSkill:
		_draw_ball_chase_dash(skill as BallChaseDashSkill, fill, outline)
	elif skill is ReflectFieldSkill:
		_draw_reflect_field(skill as ReflectFieldSkill, fill, outline)
	elif skill is BlizzardSkill:
		_draw_blizzard(skill as BlizzardSkill, fill, outline)
	elif skill is DevourSkill:
		_draw_devour(skill as DevourSkill, fill, outline)
	else:
		PitchDraw.arc(self, Vector2.ZERO, 18.0, 0.0, TAU, 32, outline, LINE_WIDTH, true)


## 弹道类预览：从施放起点沿瞄准方向到射程终点、宽度等于射弹宽度的半透明矩形（D-242）。
func _draw_projectile_lane(length: float, width: float, fill: Color, outline: Color) -> void:
	if length <= 0.0 or width <= 0.0:
		return
	PitchDraw.set_transform(self, Vector2.ZERO, direction.angle(), Vector2.ONE)
	var rect := Rect2(0.0, -width * 0.5, length, width)
	PitchDraw.rect(self, rect, fill)
	PitchDraw.rect(self, rect, outline, false, LINE_WIDTH, true)
	PitchDraw.set_transform(self, Vector2.ZERO, 0.0, Vector2.ONE)


## 飞弹预览：沿瞄准方向到最大射程（遇墙/屏障/斜面截断）的弹道矩形，宽度为飞弹直径。
func _draw_missile(missile: MissileSkill, fill: Color, outline: Color) -> void:
	var reach := _clear_missile_distance(maxf(missile.max_distance, 0.0))
	_draw_projectile_lane(reach, SkillMissile.RADIUS * 2.0, fill, outline)


## 飞弹可飞行的预览距离：地形阻挡时二分查找最近的可通行距离。
func _clear_missile_distance(max_distance: float) -> float:
	if max_distance <= 0.0 or owner_unit.terrain_map == null:
		return max_distance
	var start := owner_unit.global_position
	var terrain := owner_unit.terrain_map
	if terrain.has_clear_line(start, start + direction * max_distance, true):
		return max_distance
	var low := 0.0
	var high := max_distance
	for _iteration in range(12):
		var mid := (low + high) * 0.5
		if terrain.has_clear_line(start, start + direction * mid, true):
			low = mid
		else:
			high = mid
	return low


## 重拳预览：与命中判定一致的半透明矩形，起点在玩家中心；长宽随施放者体型换算。
func _draw_heavy_punch(punch: HeavyPunchSkill, fill: Color, outline: Color) -> void:
	var body_radius := owner_unit.get_body_radius()
	var width := maxf(punch.get_width(body_radius), 0.0)
	var rect := Rect2(0.0, -width * 0.5, maxf(punch.get_reach(body_radius), 0.0), width)
	PitchDraw.set_transform(self, Vector2.ZERO, direction.angle(), Vector2.ONE)
	PitchDraw.rect(self, rect, fill)
	PitchDraw.rect(self, rect, outline, false, LINE_WIDTH, true)
	PitchDraw.set_transform(self, Vector2.ZERO, 0.0, Vector2.ONE)


## 云手预览：与命中判定一致的矩形，起点在玩家中心；长宽随施放者体型换算。
func _draw_cloud_hand(cloud: CloudHandSkill, fill: Color, outline: Color) -> void:
	var body_radius := owner_unit.get_body_radius()
	var width := maxf(cloud.get_width(body_radius), 0.0)
	var rect := Rect2(0.0, -width * 0.5, maxf(cloud.get_reach(body_radius), 0.0), width)
	PitchDraw.set_transform(self, Vector2.ZERO, direction.angle(), Vector2.ONE)
	PitchDraw.rect(self, rect, fill)
	PitchDraw.rect(self, rect, outline, false, LINE_WIDTH, true)
	PitchDraw.set_transform(self, Vector2.ZERO, 0.0, Vector2.ONE)


## 扫堂腿预览：以自身为中心的近身圆形范围，半径 = 施放者体型半径 × 体型范围系数。
func _draw_sweep_leg(sweep: SweepLegSkill, fill: Color, outline: Color) -> void:
	if owner_unit == null:
		return
	var radius := sweep.get_attack_radius(owner_unit.get_body_radius())
	if radius <= 0.0:
		return
	PitchDraw.circle(self, Vector2.ZERO, radius, fill)
	PitchDraw.arc(self, Vector2.ZERO, radius, 0.0, TAU, 48, outline, LINE_WIDTH, true)


## 蝶舞预览：以自身为中心的大范围圆形增益区域。
func _draw_butterfly_dance(dance: ButterflyDanceSkill, fill: Color, outline: Color) -> void:
	var radius := maxf(dance.radius, 0.0)
	if radius <= 0.0:
		return
	PitchDraw.circle(self, Vector2.ZERO, radius, fill)
	PitchDraw.arc(self, Vector2.ZERO, radius, 0.0, TAU, 48, outline, LINE_WIDTH, true)


## 激光预览：与命中判定一致的细长矩形，起点在施放者中心。
func _draw_laser(laser: LaserSkill, fill: Color, outline: Color) -> void:
	var width := maxf(laser.width, 0.0)
	var rect := Rect2(0.0, -width * 0.5, laser.get_max_reach(), width)
	PitchDraw.set_transform(self, Vector2.ZERO, direction.angle(), Vector2.ONE)
	PitchDraw.rect(self, rect, fill)
	PitchDraw.rect(self, rect, outline, false, LINE_WIDTH, true)
	PitchDraw.set_transform(self, Vector2.ZERO, 0.0, Vector2.ONE)


## 牵引光束预览：撞墙截断、忽略屏障的矩形（D-245），宽度为光束宽度。
func _draw_tractor_beam(beam_skill: TractorBeamSkill, fill: Color, outline: Color) -> void:
	if owner_unit == null:
		return
	var reach := SkillRollingLog.clear_wall_distance(
		owner_unit.terrain_map, owner_unit.global_position, direction, beam_skill.get_max_reach())
	_draw_projectile_lane(reach, maxf(beam_skill.beam_width, 1.0), fill, outline)


## 闪电冲击预览：到地形阻挡前的弹道矩形，宽度为投射物宽度。
func _draw_lightning_strike(strike: LightningStrikeSkill, fill: Color, outline: Color) -> void:
	var reach := _clear_missile_distance(strike.get_max_travel_distance())
	_draw_projectile_lane(reach, maxf(strike.projectile_width, 2.0), fill, outline)


## 召唤狗狗预览：在施放者原位显示狗狗体型的占位圈。
func _draw_summon_dog(dog_skill: SummonDogSkill, fill: Color, outline: Color) -> void:
	var radius := maxf(SummonDogSkill.BASE_BODY_RADIUS * maxf(dog_skill.dog_body_scale, 0.01), 1.0)
	PitchDraw.circle(self, Vector2.ZERO, radius, fill)
	PitchDraw.arc(self, Vector2.ZERO, radius, 0.0, TAU, 24, outline, LINE_WIDTH, true)


## 蝙蝠群预览：不被墙体与屏障截断的弹道矩形，宽度为穿透投射物宽度。
func _draw_bat_swarm(bat: BatSwarmSkill, fill: Color, outline: Color) -> void:
	var reach := bat.get_max_travel_distance()
	_draw_projectile_lane(reach, maxf(bat.projectile_width, 2.0), fill, outline)


## 星坠预览：固定张角、不被墙体与屏障截断的弧带飞行走廊（从施放者体型边缘到最远外缘的填充弧带），
## 另用一道细弧标出施放者恢复行动时弧带外缘所在的位置；不绘制虚线边线（D-242）。
func _draw_star_fall(skill: StarFallSkill, fill: Color, outline: Color) -> void:
	if owner_unit == null:
		return
	var half_angle := skill.get_arc_half_angle()
	var thickness := skill.get_arc_thickness()
	var travel := skill.get_max_travel_distance()
	if half_angle <= 0.0 or travel <= 0.0:
		return
	var start_radius := maxf(owner_unit.get_body_radius(), 0.0)
	PitchDraw.set_transform(self, Vector2.ZERO, direction.angle(), Vector2.ONE)
	var corridor := SkillStarFall.build_arc_polygon(half_angle, start_radius, start_radius + thickness + travel)
	PitchDraw.colored_polygon(self, corridor, fill)
	var outline_points := PackedVector2Array(corridor)
	outline_points.append(corridor[0])
	PitchDraw.polyline(self, outline_points, outline, LINE_WIDTH, true)
	# 施放者恢复行动时弧带外缘所在的位置。
	var release_outer := start_radius + skill.get_release_distance() + thickness
	PitchDraw.arc(
		self, Vector2.ZERO, release_outer, -half_angle, half_angle, SkillStarFall.ARC_SEGMENTS,
		outline, LINE_WIDTH, true)
	PitchDraw.set_transform(self, Vector2.ZERO, 0.0, Vector2.ONE)


## 滚木预览：从身前到当前蓄力射程（被墙面截断、忽略屏障）的弹道矩形，宽度为滚木直径；
## 另显示匀速段终点刻度与蓄力进度环（D-234、D-242）。
func _draw_rolling_log(log_skill: RollingLogSkill, fill: Color, outline: Color) -> void:
	if owner_unit == null:
		return
	var total := log_skill.get_total_distance(charge_elapsed)
	var constant := log_skill.get_constant_distance(charge_elapsed)
	var radius := maxf(log_skill.log_radius, 1.0)
	var spawn_offset := owner_unit.get_body_radius() + radius + 2.0
	var spawn_point := owner_unit.global_position + direction * spawn_offset
	var wall_travel := SkillRollingLog.clear_wall_distance(
		owner_unit.terrain_map, spawn_point, direction, maxf(total, 0.0))
	var reach := spawn_offset + wall_travel
	_draw_projectile_lane(reach, radius * 2.0, fill, outline)
	var constant_end := minf(spawn_offset + constant, reach)
	if constant_end > 0.5 and constant > 0.0:
		var side := Vector2(-direction.y, direction.x) * (radius * 0.5)
		var mark := direction * constant_end
		PitchDraw.line(self, mark - side, mark + side, Color(outline, outline.a * 0.7), LINE_WIDTH, true)
	if charge_elapsed > 0.0 or not available:
		var ratio := clampf(charge_elapsed / maxf(log_skill.charge_time, 0.001), 0.0, 1.0)
		var ring_radius := owner_unit.get_body_radius() + 9.0
		PitchDraw.arc(self, Vector2.ZERO, ring_radius, 0.0, TAU, 32, Color(outline, outline.a * 0.45), 2.0, true)
		if ratio > 0.0:
			PitchDraw.arc(self, Vector2.ZERO, ring_radius, -PI * 0.5, -PI * 0.5 + TAU * ratio, 32, outline, 3.5, true)


## 棉花炸弹预览：钳制在球场范围内的落点爆炸范围圈；投掷可越过地形与屏障，不画轨迹（D-242）。
func _draw_cotton_bomb(bomb: CottonBombSkill, fill: Color, outline: Color) -> void:
	if owner_unit == null:
		return
	var explosion_radius := bomb.get_explosion_radius()
	if explosion_radius <= 0.0:
		return
	var aim_offset := direction * aim_distance
	if aim_offset.is_zero_approx():
		aim_offset = direction
	var field_bounds := Rect2()
	var field := owner_unit.get_parent()
	if field != null:
		var bounds_value: Variant = field.get("field_bounds")
		if bounds_value is Rect2:
			field_bounds = bounds_value
	var origin := owner_unit.global_position
	var target := CottonBombSkill.resolve_target_position(origin, aim_offset, field_bounds)
	var local_target := target - origin
	PitchDraw.circle(self, local_target, explosion_radius, fill)
	PitchDraw.arc(self, local_target, explosion_radius, 0.0, TAU, 40, outline, LINE_WIDTH, true)


## 引力井预览：施放射程圈与钳制在球场内的落点引力范围圈；投掷越过地形与屏障，不画轨迹（D-242）。
func _draw_gravity_well(well: GravityWellSkill, fill: Color, outline: Color) -> void:
	if owner_unit == null:
		return
	var cast_range := maxf(well.cast_range, 0.0)
	var pull_radius := maxf(well.radius, 0.0)
	if cast_range <= 0.0 or pull_radius <= 0.0:
		return
	var distance := clampf(aim_distance, 0.0, cast_range)
	if distance <= 0.5:
		distance = cast_range
	var aim_offset := direction * distance
	var field_bounds := Rect2()
	var field := owner_unit.get_parent()
	if field != null:
		var bounds_value: Variant = field.get("field_bounds")
		if bounds_value is Rect2:
			field_bounds = bounds_value
	var origin := owner_unit.global_position
	var target := GravityWellSkill.resolve_target_position(origin, aim_offset, field_bounds)
	var local_target := target - origin
	PitchDraw.arc(self, Vector2.ZERO, cast_range, 0.0, TAU, 48, Color(outline, outline.a * 0.65), LINE_WIDTH, true)
	PitchDraw.circle(self, local_target, pull_radius, fill)
	PitchDraw.arc(self, local_target, pull_radius, 0.0, TAU, 40, outline, LINE_WIDTH, true)
	PitchDraw.arc(self, local_target, maxf(pull_radius - 5.0, 0.0), 0.0, TAU, 36, Color(outline, outline.a * 0.45), 1.0, true)
	PitchDraw.circle(self, local_target, 4.0, outline)


## 追球冲刺预览：冲刺停点（球身旁的停止圈）；方向自动朝球，不画轨迹线（D-242）。
func _draw_ball_chase_dash(dash: BallChaseDashSkill, fill: Color, outline: Color) -> void:
	if owner_unit == null or owner_unit.get_tree() == null:
		return
	var ball := BallChaseDashSkill.find_ball_from(owner_unit.get_tree())
	if ball == null:
		return
	var stop_distance := BallChaseDashSkill.get_stop_distance(
		ball.get_radius(), owner_unit.get_body_radius(), maxf(dash.stop_gap, 0.0))
	var origin := owner_unit.global_position
	var to_ball := ball.global_position - origin
	var distance := to_ball.length()
	var stop_offset := Vector2.ZERO
	if distance > 0.001:
		stop_offset = to_ball / distance * maxf(distance - stop_distance, 0.0)
	var stop_radius := owner_unit.get_body_radius() + 3.0
	PitchDraw.circle(self, stop_offset, stop_radius, fill)
	PitchDraw.arc(self, stop_offset, stop_radius, 0.0, TAU, 28, outline, LINE_WIDTH, true)


## 反射力场预览：以自身为圆心的力场圈。
func _draw_reflect_field(field_skill: ReflectFieldSkill, fill: Color, outline: Color) -> void:
	var field_radius := maxf(field_skill.radius, 0.0)
	if field_radius <= 0.0:
		return
	PitchDraw.circle(self, Vector2.ZERO, field_radius, fill)
	PitchDraw.arc(self, Vector2.ZERO, field_radius, 0.0, TAU, 40, outline, LINE_WIDTH, true)
	PitchDraw.arc(self, Vector2.ZERO, maxf(field_radius - 6.0, 0.0), 0.0, TAU, 36, Color(outline, outline.a * 0.45), 1.0, true)


## 暴风雪预览：以自身为大圆心的暴风雪范围圈。
func _draw_blizzard(blizzard: BlizzardSkill, fill: Color, outline: Color) -> void:
	var effect_radius := maxf(blizzard.radius, 0.0)
	if effect_radius <= 0.0:
		return
	PitchDraw.circle(self, Vector2.ZERO, effect_radius, fill)
	PitchDraw.arc(self, Vector2.ZERO, effect_radius, 0.0, TAU, 48, outline, LINE_WIDTH, true)
	PitchDraw.arc(self, Vector2.ZERO, effect_radius * 0.6, 0.0, TAU, 36, Color(outline, outline.a * 0.45), 1.0, true)


## 风弹预览：到首个墙壁或屏障阻挡的弹道矩形（宽度为投射物直径）与命中后的爆炸范围圈（D-242）。
func _draw_wind_bomb(bomb: WindBombSkill, fill: Color, outline: Color) -> void:
	var reach := _clear_missile_distance(bomb.get_max_travel_distance())
	_draw_projectile_lane(reach, maxf(bomb.projectile_radius, 1.0) * 2.0, fill, outline)
	var blast_radius := maxf(bomb.explosion_radius, 0.0)
	if blast_radius > 0.0:
		var end := direction * reach
		PitchDraw.circle(self, end, blast_radius, fill)
		PitchDraw.arc(self, end, blast_radius, 0.0, TAU, 40, outline, LINE_WIDTH, true)


## 加速预览：玩家身边的半透明自身范围圈。
func _draw_speed_boost(fill: Color, outline: Color) -> void:
	var radius := owner_unit.get_body_radius() + 14.0
	PitchDraw.circle(self, Vector2.ZERO, radius, fill)
	PitchDraw.arc(self, Vector2.ZERO, radius, 0.0, TAU, 32, outline, LINE_WIDTH, true)


## 震荡附魔预览：自身周围与加速同款的瞬发增益圈；不表示冲击范围。
func _draw_shock_enchant(fill: Color, outline: Color) -> void:
	var radius := owner_unit.get_body_radius() + 14.0
	PitchDraw.circle(self, Vector2.ZERO, radius, fill)
	PitchDraw.arc(self, Vector2.ZERO, radius, 0.0, TAU, 32, outline, LINE_WIDTH, true)


## 跳跃预览：最大落点范围圈与地形校验后的落点圈（不绘制轨迹虚线，D-242）。
func _draw_jump(jump: JumpSkill, fill: Color, outline: Color) -> void:
	var cast_range := maxf(jump.cast_range, 0.0)
	if cast_range <= 0.0:
		return
	PitchDraw.arc(self,
		Vector2.ZERO, cast_range, 0.0, TAU, 48, Color(outline, outline.a * 0.65), LINE_WIDTH, true)
	var jump_distance := clampf(aim_distance, 0.0, cast_range)
	var global_start := owner_unit.global_position
	var landing := global_start + direction * jump_distance
	if owner_unit.terrain_map != null and jump_distance > 0.001:
		landing = owner_unit.terrain_map.find_jump_landing(
			global_start, direction, jump_distance, owner_unit.get_body_radius(), cast_range)

	var local_landing := landing - global_start
	var landing_radius := owner_unit.get_body_radius() + 2.0
	PitchDraw.circle(self, local_landing, landing_radius, fill)
	PitchDraw.arc(self, local_landing, landing_radius, 0.0, TAU, 24, outline, LINE_WIDTH, true)


## 弹簧跳跃预览：每次起跳只显示当前这一段跳跃的最大距离圈、落点与落地轻攻击范围（不绘制轨迹虚线，D-242）。
func _draw_spring_jump(spring: SpringJumpSkill, fill: Color, outline: Color) -> void:
	var cast_range := maxf(spring.cast_range, 0.0)
	if cast_range <= 0.0:
		return
	PitchDraw.arc(self, Vector2.ZERO, cast_range, 0.0, TAU, 48, Color(outline, outline.a * 0.65), LINE_WIDTH, true)
	var jump_distance := clampf(aim_distance, 0.0, cast_range)
	var global_start := owner_unit.global_position
	var landing := global_start + direction * jump_distance
	if owner_unit.terrain_map != null and jump_distance > 0.001:
		landing = owner_unit.terrain_map.find_jump_landing(
			global_start, direction, jump_distance, owner_unit.get_body_radius(), cast_range)
	var local_landing := landing - global_start
	var landing_marker_radius := owner_unit.get_body_radius() + 2.0
	var attack_radius := spring.get_landing_radius(owner_unit.get_body_radius())
	PitchDraw.circle(self, local_landing, maxf(attack_radius, 0.0), Color(fill, fill.a * 0.85))
	PitchDraw.arc(self, local_landing, maxf(attack_radius, 0.0), 0.0, TAU, 40, outline, LINE_WIDTH, true)
	PitchDraw.circle(self, local_landing, landing_marker_radius, fill)
	PitchDraw.arc(self, local_landing, landing_marker_radius, 0.0, TAU, 24, outline, LINE_WIDTH, true)


## 礼花气球预览：到首个墙面或气球寿命终点的弹道矩形（宽度为初始气球直径），以及预计爆点的最大爆炸范围（D-242）。
## 屏障不阻挡气球，因此用忽略屏障的地形墙线判断；球门不计入这条直线预览的截断。
func _draw_balloon(balloon: BalloonSkill, fill: Color, outline: Color) -> void:
	var travel := maxf(balloon.flight_speed, 0.0) * maxf(balloon.lifetime, 0.0)
	var reach := _clear_balloon_wall_distance(travel)
	_draw_projectile_lane(reach, maxf(balloon.start_radius, 1.0) * 2.0, fill, outline)
	var end := direction * reach
	PitchDraw.circle(self, end, maxf(balloon.max_radius, 0.0), Color(fill, fill.a * 0.55))
	PitchDraw.arc(self, end, maxf(balloon.max_radius, 0.0), 0.0, TAU, 40, Color(outline, outline.a * 0.75), LINE_WIDTH, true)


## 气球沿瞄准方向到首个墙面的距离；只查墙与弹力墙，忽略屏障，二分查找。
func _clear_balloon_wall_distance(max_distance: float) -> float:
	if max_distance <= 0.0 or owner_unit.terrain_map == null:
		return max_distance
	var start := owner_unit.global_position
	var terrain := owner_unit.terrain_map
	if terrain.has_clear_line(start, start + direction * max_distance, false):
		return max_distance
	var low := 0.0
	var high := max_distance
	for _iteration in range(12):
		var mid := (low + high) * 0.5
		if terrain.has_clear_line(start, start + direction * mid, false):
			low = mid
		else:
			high = mid
	return low


## 回旋彩圈预览：去程最大距离（首个地形/球门阻挡截断）末端的彩圈圆形范围（不绘制轨迹线，D-242）。
func _draw_boomerang_ring(ring: BoomerangRingSkill, fill: Color, outline: Color) -> void:
	var reach := _clear_missile_distance(maxf(ring.max_distance, 0.0))
	var end := direction * reach
	var radius := maxf(ring.ring_radius, 1.0)
	PitchDraw.circle(self, end, radius, fill)
	PitchDraw.arc(self, end, radius, 0.0, TAU, 36, outline, LINE_WIDTH, true)
	PitchDraw.circle(self, end, 2.5, outline)


## 屏障预览：与施放位置、厚度和长度一致的半透明矩形。
func _draw_barrier(barrier: BarrierSkill, fill: Color, outline: Color) -> void:
	var size := Vector2(maxf(barrier.barrier_thickness, 1.0), maxf(barrier.barrier_length, 1.0))
	var center := direction * maxf(barrier.spawn_distance, 0.0)
	PitchDraw.set_transform(self, center, direction.angle(), Vector2.ONE)
	var rect := Rect2(-size * 0.5, size)
	PitchDraw.rect(self, rect, fill)
	PitchDraw.rect(self, rect, outline, false, LINE_WIDTH, true)
	PitchDraw.set_transform(self, Vector2.ZERO, 0.0, Vector2.ONE)


## 超新星预览：按当前蓄力时间绘制会炸开的范围圈，并标出最大范围；半径固定，不随体型缩放。
func _draw_supernova(supernova: SupernovaSkill, fill: Color, outline: Color) -> void:
	var radius := supernova.get_radius(charge_elapsed)
	PitchDraw.circle(self, Vector2.ZERO, radius, fill)
	PitchDraw.arc(self, Vector2.ZERO, radius, 0.0, TAU, 40, outline, LINE_WIDTH, true)

	var max_circle := maxf(supernova.max_radius, 0.0)
	if max_circle > radius + 0.5:
		PitchDraw.arc(self, Vector2.ZERO, max_circle, 0.0, TAU, 48, outline, LINE_WIDTH * 0.7, true)


## 爆裂飞弹预览：沿瞄准方向到命中点（遇地形截断）的弹道矩形，宽度为飞弹直径，末端叠加爆炸范围圈（D-242）。
func _draw_burst_missile(missile: BurstMissileSkill, fill: Color, outline: Color) -> void:
	var reach := _clear_missile_distance(maxf(missile.max_distance, 0.0))
	_draw_projectile_lane(reach, SkillBurstMissile.RADIUS * 2.0, fill, outline)
	var blast_radius := maxf(missile.explosion_radius, 0.0)
	if blast_radius > 0.0:
		var end := direction * reach
		PitchDraw.circle(self, end, blast_radius, fill)
		PitchDraw.arc(self, end, blast_radius, 0.0, TAU, 32, outline, LINE_WIDTH, true)


## 钩子预览：沿瞄准方向到最大可达距离的弹道矩形，宽度为钩子投射物宽度（D-242）。
func _draw_hook(hook: HookSkill, fill: Color, outline: Color) -> void:
	var reach := hook.get_max_reach()
	if reach <= 0.0:
		return
	_draw_projectile_lane(reach, maxf(hook.projectile_width, 1.0), fill, outline)


## 连射预览：沿瞄准方向到截断射程的弹道矩形，宽度为单枚飞弹直径（D-242）。
func _draw_volley(volley: VolleySkill, fill: Color, outline: Color) -> void:
	var reach := _clear_missile_distance(maxf(volley.max_distance, 0.0))
	_draw_projectile_lane(reach, SkillMissile.RADIUS * 2.0, fill, outline)


## 飞踢预览：沿瞄准方向、按可通行路径截断的矩形命中区域，与冲刺中的矩形判定一致。
func _draw_flying_kick(kick: FlyingKickSkill, fill: Color, outline: Color) -> void:
	var distance := kick.get_dash_distance()
	if distance <= 0.0:
		return
	var travel := _clear_walkable_distance(distance)
	var half_width := owner_unit.get_body_radius() + maxf(kick.hit_radius_padding, 0.0)
	PitchDraw.set_transform(self, Vector2.ZERO, direction.angle(), Vector2.ONE)
	var rect := Rect2(0.0, -half_width, travel, half_width * 2.0)
	PitchDraw.rect(self, rect, fill)
	PitchDraw.rect(self, rect, outline, false, LINE_WIDTH, true)
	PitchDraw.set_transform(self, Vector2.ZERO, 0.0, Vector2.ONE)


## 吞噬预览（D-256）：沿瞄准方向到地形/屏障阻挡处的冲刺矩形，宽度为施放者体型直径；
## 末端补一个与体型同半径的圆形落点，短冲刺距离也清晰可见（不绘制方向箭头与中心线）。
func _draw_devour(devour: DevourSkill, fill: Color, outline: Color) -> void:
	if owner_unit == null:
		return
	var distance := devour.get_dash_distance()
	if distance <= 0.0:
		return
	var travel := _clear_missile_distance(distance)
	var radius := maxf(owner_unit.get_body_radius(), 1.0)
	_draw_projectile_lane(travel, radius * 2.0, fill, outline)
	var end := direction * travel
	PitchDraw.circle(self, end, radius, fill)
	PitchDraw.arc(self, end, radius, 0.0, TAU, 28, outline, LINE_WIDTH, true)


## 火箭冲撞预览：前方整条可通行路径的矩形预警区与地形截断后的终点，不绘制中心虚线与箭头（D-242）。
func _draw_rocket_charge(charge: RocketChargeSkill, fill: Color, outline: Color) -> void:
	var travel := _clear_walkable_distance(maxf(charge.get_charge_distance(), 0.0))
	var half_width := owner_unit.get_body_radius() * maxf(charge.capture_area_scale, 0.01)
	PitchDraw.set_transform(self, Vector2.ZERO, direction.angle(), Vector2.ONE)
	var path_rect := Rect2(0.0, -half_width, travel, half_width * 2.0)
	PitchDraw.rect(self, path_rect, fill)
	PitchDraw.rect(self, path_rect, outline, false, LINE_WIDTH, true)
	PitchDraw.set_transform(self, Vector2.ZERO, 0.0, Vector2.ONE)
	var end := direction * travel
	PitchDraw.circle(self, end, owner_unit.get_body_radius(), fill)
	PitchDraw.arc(self, end, owner_unit.get_body_radius(), 0.0, TAU, 24, outline, LINE_WIDTH, true)


## 滚动出击预览：沿瞄准方向从起点到地形或最大滚动距离终点的矩形，宽度为施放者体型（滚动碰撞宽度）。
func _draw_rolling_attack(roll: RollingAttackSkill, fill: Color, outline: Color) -> void:
	var travel := _clear_walkable_distance(maxf(roll.get_max_distance(), 0.0))
	var half_width := owner_unit.get_body_radius()
	PitchDraw.set_transform(self, Vector2.ZERO, direction.angle(), Vector2.ONE)
	var rect := Rect2(0.0, -half_width, travel, half_width * 2.0)
	PitchDraw.rect(self, rect, fill)
	PitchDraw.rect(self, rect, outline, false, LINE_WIDTH, true)
	PitchDraw.set_transform(self, Vector2.ZERO, 0.0, Vector2.ONE)


## 豆腐要塞预览：以施放者为圆心、沿瞄准方向张开的扇形；外弧按各投射物的实际落地距离收口（含撞墙截断）。
func _draw_tofu_fortress(fortress: TofuFortressSkill, fill: Color, outline: Color) -> void:
	var layout: Array[Dictionary] = _tofu_layout
	if layout.is_empty():
		layout = fortress.get_barrier_placements(owner_unit, direction, null)
	if layout.is_empty():
		return
	var arc_points := PackedVector2Array()
	for placement in layout:
		var radial_direction: Vector2 = placement["direction"]
		var stop_radius := maxf(float(placement["stop_radius"]), 0.0)
		if stop_radius <= 0.01:
			continue
		arc_points.append(radial_direction * stop_radius)
	if arc_points.size() < 2:
		if arc_points.size() == 1:
			PitchDraw.line(self, Vector2.ZERO, arc_points[0], outline, LINE_WIDTH, true)
		return
	var points := PackedVector2Array()
	points.append(Vector2.ZERO)
	points.append_array(arc_points)
	PitchDraw.colored_polygon(self, points, fill)
	var outline_points := PackedVector2Array(points)
	outline_points.append(Vector2.ZERO)
	PitchDraw.polyline(self, outline_points, outline, LINE_WIDTH, true)


## 火箭冲撞直线可通距离：有地形时二分查找可步行距离。
func _clear_walkable_distance(max_distance: float) -> float:
	if max_distance <= 0.0 or owner_unit.terrain_map == null:
		return max_distance
	var start := owner_unit.global_position
	if owner_unit.terrain_map.has_walkable_line(start, start + direction * max_distance):
		return max_distance
	var low := 0.0
	var high := max_distance
	for _iteration in range(12):
		var mid := (low + high) * 0.5
		if owner_unit.terrain_map.has_walkable_line(start, start + direction * mid):
			low = mid
		else:
			high = mid
	return low


## 重锤挥击预览：与命中判定一致的扇形覆盖；半径随施放者体型换算，张角不变。
func _draw_hammer_swing(swing: HammerSwingSkill, fill: Color, outline: Color) -> void:
	var half_angle := swing.get_half_angle()
	var fan_reach := maxf(swing.get_reach(owner_unit.get_body_radius()), 0.0)
	if fan_reach <= 0.0 or half_angle <= 0.0:
		return
	var points := PackedVector2Array()
	points.append(Vector2.ZERO)
	var segments := maxi(8, int(ceil(deg_to_rad(swing.arc_degrees) / 0.18)))
	for index in range(segments + 1):
		var angle := lerpf(-half_angle, half_angle, float(index) / float(segments))
		points.append(Vector2.RIGHT.rotated(angle) * fan_reach)
	PitchDraw.set_transform(self, Vector2.ZERO, direction.angle(), Vector2.ONE)
	PitchDraw.colored_polygon(self, points, fill)
	var outline_points := PackedVector2Array(points)
	outline_points.append(Vector2.ZERO)
	PitchDraw.polyline(self, outline_points, outline, LINE_WIDTH, true)
	PitchDraw.set_transform(self, Vector2.ZERO, 0.0, Vector2.ONE)


## 过载加速预览：玩家身边的自身范围圈，并显示当前热量占上限的比例环。
func _draw_overdrive(fill: Color, outline: Color) -> void:
	var radius := owner_unit.get_body_radius() + 14.0
	PitchDraw.circle(self, Vector2.ZERO, radius, fill)
	PitchDraw.arc(self, Vector2.ZERO, radius, 0.0, TAU, 32, outline, LINE_WIDTH, true)
	var slot := _find_skill_slot()
	if slot < 0:
		return
	var ratio := clampf(owner_unit.get_skill_heat(slot) / maxf(owner_unit.get_skill_max_heat(slot), 0.001), 0.0, 1.0)
	if ratio > 0.0:
		PitchDraw.arc(self,
			Vector2.ZERO, radius + 3.0, -PI * 0.5, -PI * 0.5 + TAU * ratio,
			32, Unit.OVERDRIVE_HEAT_COLOR, 2.0, true)


## 召唤炮台预览：最大召唤范围圈与沿瞄准方向解析出的实际落点圈（不绘制到落点的虚线，D-242）。
func _draw_deploy_turret(deploy: DeployTurretSkill, fill: Color, outline: Color) -> void:
	var max_distance := maxf(deploy.deploy_distance, 0.0)
	PitchDraw.arc(self, Vector2.ZERO, max_distance, 0.0, TAU, 40, outline, LINE_WIDTH * 0.7, true)
	var placement := deploy.find_deploy_position(owner_unit, direction)
	if placement.is_empty():
		return
	var local_point: Vector2 = placement["position"] - owner_unit.global_position
	PitchDraw.circle(self, local_point, maxf(deploy.placement_radius, 4.0), fill)
	PitchDraw.arc(self, local_point, maxf(deploy.placement_radius, 4.0), 0.0, TAU, 24, outline, LINE_WIDTH, true)


## 史莱姆弹射预览：沿瞄准方向到首个地形阻挡或最大射程的弹道矩形（宽度为投射物直径），
## 末端为预计生成的召唤物占位圈（D-242）。
func _draw_slime_launch(launch: SlimeLaunchSkill, fill: Color, outline: Color) -> void:
	var reach := _clear_missile_distance(maxf(launch.max_distance, 0.0))
	_draw_projectile_lane(reach, maxf(launch.projectile_radius, 1.0) * 2.0, fill, outline)
	var end := direction * reach
	PitchDraw.circle(self, end, SlimeSummon.RADIUS, fill)
	PitchDraw.arc(self, end, SlimeSummon.RADIUS, 0.0, TAU, 24, outline, LINE_WIDTH, true)


## 摆锤击预览：指定方向前方的圆形范围与连接角色和圆形的长条，不绘制方向小箭头；距离、半径与条宽随施放者体型换算。
func _draw_flail_smash(flail: FlailSmashSkill, fill: Color, outline: Color) -> void:
	# 以下在按瞄准方向旋转后的局部坐标中绘制，圆形中心沿本地 +x 轴偏移。
	var body_radius := owner_unit.get_body_radius()
	var attack_offset := maxf(flail.get_offset(body_radius), 0.0)
	var center := Vector2(attack_offset, 0.0)
	var hit_radius := maxf(flail.get_hit_radius(body_radius), 0.0)
	PitchDraw.set_transform(self, Vector2.ZERO, direction.angle(), Vector2.ONE)
	var strip_width := maxf(flail.get_strip_width(body_radius), 0.0)
	if strip_width > 0.0:
		var strip_rect := Rect2(0.0, -strip_width * 0.5, attack_offset, strip_width)
		PitchDraw.rect(self, strip_rect, fill)
		PitchDraw.rect(self, strip_rect, outline, false, LINE_WIDTH, true)
	PitchDraw.circle(self, center, hit_radius, fill)
	PitchDraw.arc(self, center, hit_radius, 0.0, TAU, 32, outline, LINE_WIDTH, true)
	PitchDraw.set_transform(self, Vector2.ZERO, 0.0, Vector2.ONE)


## 盾击预览：紧贴自身的屏障轮廓（不绘制突进轨迹虚线，D-242）。
func _draw_shield_bash(bash: ShieldBashSkill, fill: Color, outline: Color) -> void:
	var distance := bash.get_dash_distance()
	if distance <= 0.0:
		return
	PitchDraw.set_transform(self, Vector2.ZERO, direction.angle(), Vector2.ONE)
	var size := Vector2(maxf(bash.barrier_thickness, 1.0), maxf(bash.barrier_length, 1.0))
	var center := Vector2(maxf(bash.barrier_spawn_distance, 0.0), 0.0)
	var rect := Rect2(center - size * 0.5, size)
	PitchDraw.rect(self, rect, fill)
	PitchDraw.rect(self, rect, outline, false, LINE_WIDTH, true)
	PitchDraw.set_transform(self, Vector2.ZERO, 0.0, Vector2.ONE)


## 根据当前预览的技能找到其在单位上的栏位索引；找不到时返回 -1。
func _find_skill_slot() -> int:
	if owner_unit == null or skill == null:
		return -1
	for slot in range(owner_unit.get_skill_slot_count()):
		if owner_unit.get_skill(slot) == skill:
			return slot
	return -1


## 冰锥预览：最大射程、靠近施放者紧凑排列的冰锥占位（已蓄出高亮、未蓄出仅保留淡占位）与总蓄力进度环。
## 冰锥有特殊射弹占位，按用户规定保留虚线瞄准（D-242）。
func _draw_ice_spike(spike: IceSpikeSkill, fill: Color, outline: Color) -> void:
	var reach := _clear_missile_distance(spike.get_max_travel_distance())
	var end := direction * reach
	PitchDraw.dashed_line(self, Vector2.ZERO, end, outline, LINE_WIDTH, DASH_LENGTH, true)
	var count := maxi(spike.spike_count, 0)
	var charged_count := spike.get_spike_count_for_charge(charge_elapsed)
	var half_length := maxf(spike.projectile_radius * 1.7, 4.0)
	var half_width := maxf(spike.projectile_radius * 0.75, 2.5)
	# 占位从蓄力进度环外侧起步，以刚好留出小缝的间距紧凑排成一列，并保持在射程以内（D-129）。
	var first_offset := owner_unit.get_body_radius() + 9.0 + 5.0 + 4.5 + half_length + 2.0
	var spacing := half_length * 2.0 + 2.0
	var last_limit := maxf(reach - half_length, 0.0)
	first_offset = minf(first_offset, last_limit)
	if count > 1:
		var span := maxf(last_limit - first_offset, 0.0)
		spacing = minf(spacing, span / float(count - 1))
	for index in range(count):
		var point := direction * (first_offset + spacing * float(index))
		var spike_points := PackedVector2Array()
		for local in [Vector2(half_length, 0.0), Vector2(0.0, -half_width), Vector2(-half_length, 0.0), Vector2(0.0, half_width)]:
			spike_points.append(point + local.rotated(direction.angle()))
		var charged := index < charged_count
		PitchDraw.colored_polygon(self,
			spike_points,
			Color(fill, minf(fill.a + 0.1, 0.45)) if charged else Color(fill, fill.a * 0.5))
		spike_points.append(spike_points[0])
		PitchDraw.polyline(self,
			spike_points, outline if charged else Color(outline, outline.a * 0.45), LINE_WIDTH, true)
	if charge_elapsed > 0.0 or not available:
		var ratio := clampf(charge_elapsed / maxf(spike.get_charge_time(), 0.001), 0.0, 1.0)
		var ring_radius := owner_unit.get_body_radius() + 9.0
		PitchDraw.arc(self, Vector2.ZERO, ring_radius, 0.0, TAU, 32, Color(outline, outline.a * 0.45), 2.0, true)
		if ratio > 0.0:
			PitchDraw.arc(self, Vector2.ZERO, ring_radius, -PI * 0.5, -PI * 0.5 + TAU * ratio, 32, outline, 3.5, true)
		var charge_point := Vector2(ring_radius + 5.0, 0.0)
		PitchDraw.circle(self, charge_point, 2.5 + ratio * 2.0, Color(outline, outline.a + 0.25))


## 寒冰环预览：投掷射程圈、最远落点提示，以及当前朝向所选落点的冰环半径。
func _draw_ice_ring(ring: IceRingSkill, fill: Color, outline: Color) -> void:
	var cast_range := maxf(ring.cast_range, 0.0)
	var distance := clampf(aim_distance, 0.0, cast_range)
	if distance <= 0.5:
		distance = cast_range
	var landing := direction * distance
	var ring_radius := maxf(ring.ring_radius, 0.0)
	PitchDraw.arc(self, Vector2.ZERO, cast_range, 0.0, TAU, 48, Color(outline, outline.a * 0.65), LINE_WIDTH, true)
	PitchDraw.circle(self, landing, ring_radius, fill)
	PitchDraw.arc(self, landing, ring_radius, 0.0, TAU, 40, outline, LINE_WIDTH, true)
	PitchDraw.arc(self, landing, maxf(ring_radius - 5.0, 0.0), 0.0, TAU, 36, Color(outline, outline.a * 0.45), 1.0, true)
	PitchDraw.circle(self, landing, 4.0, outline)


## 风刃预览：到首个地形/屏障阻挡前的弹道矩形（宽度取月牙横向跨度），以及末端宽月牙形风刃占位（D-242）。
func _draw_wind_blade(blade: WindBladeSkill, fill: Color, outline: Color) -> void:
	var reach := _clear_missile_distance(blade.get_max_travel_distance())
	var end := direction * reach
	var crescent_width := 2.0 * SkillWindBlade.CRESCENT_OUTER_RADIUS * sin(SkillWindBlade.CRESCENT_ARC_HALF_ANGLE)
	_draw_projectile_lane(reach, crescent_width, fill, outline)
	SkillWindBlade.draw_crescent(
		self, end, direction.angle(), Color(fill, minf(fill.a + 0.15, 0.45)), outline, LINE_WIDTH)


## 治疗弹预览：距鼠标最近队友的目标选择环（不绘制追踪虚线，D-242）。
func _draw_heal_bomb(bomb: HealBombSkill, fill: Color, outline: Color) -> void:
	if owner_unit == null:
		return
	var aim_point := owner_unit.global_position + direction * maxf(aim_distance, 1.0)
	var target := bomb.find_target_for_point(owner_unit, aim_point)
	if target == null:
		return
	var target_local := target.global_position - owner_unit.global_position
	var select_radius := target.get_body_radius() + 8.0
	PitchDraw.arc(self, target_local, select_radius, 0.0, TAU, 32, outline, LINE_WIDTH + 1.0, true)
	PitchDraw.arc(self, target_local, select_radius + 4.0, 0.0, TAU, 32, Color(outline, outline.a * 0.45), 1.2, true)
	var cross := 4.0
	PitchDraw.line(self, target_local + Vector2(-cross, 0.0), target_local + Vector2(cross, 0.0), outline, LINE_WIDTH, true)
	PitchDraw.line(self, target_local + Vector2(0.0, -cross), target_local + Vector2(0.0, cross), outline, LINE_WIDTH, true)


## 点火预览：按初速与减速估算的最大射程弹道矩形（宽度为射弹直径），以及施放者身边的小范围环（D-242）。
func _draw_ignite(ignite: IgniteSkill, fill: Color, outline: Color) -> void:
	var reach := _clear_missile_distance(ignite.get_max_travel_distance())
	_draw_projectile_lane(reach, maxf(ignite.projectile_radius, 1.0) * 2.0, fill, outline)
	PitchDraw.arc(self, Vector2.ZERO, owner_unit.get_body_radius() + 7.0, 0.0, TAU, 28, Color(outline, outline.a * 0.45), 1.5, true)


## 光之刃预览：无视中间地形但受地图边界与落点可站立性约束的矩形路径，
## 并在实际瞬移尽头绘制施放者落点圈；矩形内不叠加中心轨迹线与末端横线（D-242）。
func _draw_light_blade(blade: LightBladeSkill, fill: Color, outline: Color) -> void:
	var destination := blade.get_teleport_destination(owner_unit, direction)
	var length := owner_unit.global_position.distance_to(destination)
	var width := blade.get_path_width(owner_unit)
	PitchDraw.set_transform(self, Vector2.ZERO, direction.angle(), Vector2.ONE)
	var rect := Rect2(0.0, -width * 0.5, length, width)
	PitchDraw.rect(self, rect, fill)
	PitchDraw.rect(self, rect, outline, false, LINE_WIDTH, true)
	PitchDraw.circle(self, Vector2(length, 0.0), owner_unit.get_body_radius(), fill)
	PitchDraw.arc(self, Vector2(length, 0.0), owner_unit.get_body_radius(), 0.0, TAU, 24, outline, LINE_WIDTH, true)
	PitchDraw.set_transform(self, Vector2.ZERO, 0.0, Vector2.ONE)
