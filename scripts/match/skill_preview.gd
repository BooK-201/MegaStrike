class_name SkillPreview
extends Node2D

## 技能预览的半透明占位节点：玩家按住技能键时显示，AI 蓄力超新星时也用它显示范围。
## 只负责绘制，不参与判定、碰撞、冷却或输入映射；由 Player 或蓄力技能创建并驱动。

## 预览填充与描边的透明度；就绪时使用技能资源上的 icon_color。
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


func _ready() -> void:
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
	direction = resolved_direction.normalized()
	charge_elapsed = maxf(elapsed, 0.0)
	available = skill_available
	use_team_range_colors = team_range_colors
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
	set_process(false)
	queue_redraw()


func _draw() -> void:
	if skill == null or owner_unit == null:
		return

	var base_color := skill.icon_color if available else UNAVAILABLE_COLOR
	var fill := base_color
	var outline := base_color
	if use_team_range_colors:
		base_color = SkillTelegraphVisual.get_team_range_color(owner_unit.team)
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
	elif skill is HammerSwingSkill:
		_draw_hammer_swing(skill as HammerSwingSkill, fill, outline)
	elif skill is OverdriveSkill:
		_draw_overdrive(fill, outline)
	elif skill is DeployTurretSkill:
		_draw_deploy_turret(skill as DeployTurretSkill, fill, outline)
	elif skill is FlailSmashSkill:
		_draw_flail_smash(skill as FlailSmashSkill, fill, outline)
	elif skill is ShieldBashSkill:
		_draw_shield_bash(skill as ShieldBashSkill, fill, outline)
	else:
		draw_arc(Vector2.ZERO, 18.0, 0.0, TAU, 32, outline, LINE_WIDTH, true)


## 飞弹预览：从施放者沿瞄准方向的半透明射线与最大射程末端圈；遇到墙/屏障/斜面时截断。
func _draw_missile(missile: MissileSkill, fill: Color, outline: Color) -> void:
	var reach := _clear_missile_distance(maxf(missile.max_distance, 0.0))
	var end := direction * reach
	draw_dashed_line(Vector2.ZERO, end, outline, LINE_WIDTH, DASH_LENGTH, true)
	draw_circle(end, SkillMissile.RADIUS, fill)
	draw_arc(end, SkillMissile.RADIUS, 0.0, TAU, 16, outline, LINE_WIDTH, true)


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


## 重拳预览：与命中判定一致的半透明矩形，起点在玩家中心。
func _draw_heavy_punch(punch: HeavyPunchSkill, fill: Color, outline: Color) -> void:
	var width := maxf(punch.width, 0.0)
	var rect := Rect2(0.0, -width * 0.5, maxf(punch.reach, 0.0), width)
	draw_set_transform(Vector2.ZERO, direction.angle(), Vector2.ONE)
	draw_rect(rect, fill)
	draw_rect(rect, outline, false, LINE_WIDTH, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 加速预览：玩家身边的半透明自身范围圈。
func _draw_speed_boost(fill: Color, outline: Color) -> void:
	var radius := owner_unit.get_body_radius() + 14.0
	draw_circle(Vector2.ZERO, radius, fill)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 32, outline, LINE_WIDTH, true)


## 跳跃预览：沿瞄准方向的虚线轨迹与地形校验后的落点圈。
func _draw_jump(jump: JumpSkill, fill: Color, outline: Color) -> void:
	var jump_distance := maxf(jump.jump_speed, 0.0) * maxf(jump.jump_duration, 0.0)
	var global_start := owner_unit.global_position
	var landing := global_start + direction * jump_distance
	if owner_unit.terrain_map != null:
		landing = owner_unit.terrain_map.find_jump_landing(
			global_start, direction, jump_distance, owner_unit.get_body_radius())

	var local_landing := landing - global_start
	var landing_radius := owner_unit.get_body_radius() + 2.0
	draw_dashed_line(Vector2.ZERO, local_landing, outline, LINE_WIDTH, DASH_LENGTH, true)
	draw_circle(local_landing, landing_radius, fill)
	draw_arc(local_landing, landing_radius, 0.0, TAU, 24, outline, LINE_WIDTH, true)


## 屏障预览：与施放位置、厚度和长度一致的半透明矩形。
func _draw_barrier(barrier: BarrierSkill, fill: Color, outline: Color) -> void:
	var size := Vector2(maxf(barrier.barrier_thickness, 1.0), maxf(barrier.barrier_length, 1.0))
	var center := direction * maxf(barrier.spawn_distance, 0.0)
	draw_set_transform(center, direction.angle(), Vector2.ONE)
	var rect := Rect2(-size * 0.5, size)
	draw_rect(rect, fill)
	draw_rect(rect, outline, false, LINE_WIDTH, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 超新星预览：按当前蓄力时间绘制会炸开的范围圈，并标出最大范围。
func _draw_supernova(supernova: SupernovaSkill, fill: Color, outline: Color) -> void:
	var radius := supernova.get_radius(charge_elapsed)
	draw_circle(Vector2.ZERO, radius, fill)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 40, outline, LINE_WIDTH, true)

	var max_circle := maxf(supernova.max_radius, 0.0)
	if max_circle > radius + 0.5:
		draw_arc(Vector2.ZERO, max_circle, 0.0, TAU, 48, outline, LINE_WIDTH * 0.7, true)


## 爆裂飞弹预览：沿瞄准方向的虚线、命中点与爆炸范围圈；遇地形截断。
func _draw_burst_missile(missile: BurstMissileSkill, fill: Color, outline: Color) -> void:
	var reach := _clear_missile_distance(maxf(missile.max_distance, 0.0))
	var end := direction * reach
	draw_dashed_line(Vector2.ZERO, end, outline, LINE_WIDTH, DASH_LENGTH, true)
	draw_circle(end, SkillBurstMissile.RADIUS, fill)
	draw_arc(end, SkillBurstMissile.RADIUS, 0.0, TAU, 16, outline, LINE_WIDTH, true)

	var blast_radius := maxf(missile.explosion_radius, 0.0)
	if blast_radius > 0.0:
		draw_circle(end, blast_radius, fill)
		draw_arc(end, blast_radius, 0.0, TAU, 32, outline, LINE_WIDTH, true)


## 钩子预览：沿瞄准方向到最大可达距离的虚线与末端的椭圆投射物轮廓。
func _draw_hook(hook: HookSkill, fill: Color, outline: Color) -> void:
	var reach := hook.get_max_reach()
	if reach <= 0.0:
		return
	draw_dashed_line(Vector2.ZERO, direction * reach, outline, LINE_WIDTH, DASH_LENGTH, true)
	draw_set_transform(direction * reach, direction.angle(), Vector2.ONE)
	_draw_ellipse(
		maxf(hook.projectile_length, 1.0) * 0.5,
		maxf(hook.projectile_width, 1.0) * 0.5,
		fill, outline)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 本地坐标下沿 x 轴的半透明椭圆轮廓；供钩子预览使用。
func _draw_ellipse(half_length: float, half_width: float, fill: Color, outline: Color) -> void:
	var points := PackedVector2Array()
	for index in range(24):
		var angle := TAU * float(index) / 24.0
		points.append(Vector2(cos(angle) * half_length, sin(angle) * half_width))
	draw_colored_polygon(points, fill)
	var outline_points := PackedVector2Array(points)
	outline_points.append(points[0])
	draw_polyline(outline_points, outline, LINE_WIDTH, true)


## 连射预览：沿瞄准方向的虚线、地形截断后的射程与依次排列的小飞弹占位圈。
func _draw_volley(volley: VolleySkill, fill: Color, outline: Color) -> void:
	var reach := _clear_missile_distance(maxf(volley.max_distance, 0.0))
	var end := direction * reach
	draw_dashed_line(Vector2.ZERO, end, outline, LINE_WIDTH, DASH_LENGTH, true)
	var count := maxi(volley.shot_count, 0)
	for index in range(count):
		var ratio := 1.0
		if count > 1:
			ratio = lerpf(0.25, 1.0, float(index) / float(count - 1))
		var point := direction * reach * ratio
		draw_circle(point, SkillMissile.RADIUS, fill)
		draw_arc(point, SkillMissile.RADIUS, 0.0, TAU, 16, outline, LINE_WIDTH, true)


## 飞踢预览：沿瞄准方向的冲刺虚线、地形校验后的落点与命中范围圈。
func _draw_flying_kick(kick: FlyingKickSkill, fill: Color, outline: Color) -> void:
	var distance := kick.get_dash_distance()
	if distance <= 0.0:
		return
	var global_start := owner_unit.global_position
	var landing := global_start + direction * distance
	if owner_unit.terrain_map != null:
		landing = owner_unit.terrain_map.find_jump_landing(
			global_start, direction, distance, owner_unit.get_body_radius())
	var local_landing := landing - global_start
	draw_dashed_line(Vector2.ZERO, local_landing, outline, LINE_WIDTH, DASH_LENGTH, true)
	var hit_radius := owner_unit.get_body_radius() + maxf(kick.hit_radius_padding, 0.0)
	draw_circle(local_landing, hit_radius, fill)
	draw_arc(local_landing, hit_radius, 0.0, TAU, 24, outline, LINE_WIDTH, true)


## 火箭冲撞预览：前方整条可通行路径的矩形预警区、中心虚线与地形截断后的终点。
func _draw_rocket_charge(charge: RocketChargeSkill, fill: Color, outline: Color) -> void:
	var travel := _clear_walkable_distance(maxf(charge.get_charge_distance(), 0.0))
	var half_width := owner_unit.get_body_radius() * maxf(charge.capture_area_scale, 0.01)
	draw_set_transform(Vector2.ZERO, direction.angle(), Vector2.ONE)
	var path_rect := Rect2(0.0, -half_width, travel, half_width * 2.0)
	draw_rect(path_rect, fill)
	draw_rect(path_rect, outline, false, LINE_WIDTH, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var end := direction * travel
	draw_dashed_line(Vector2.ZERO, end, outline, LINE_WIDTH, DASH_LENGTH, true)
	draw_circle(end, owner_unit.get_body_radius(), fill)
	draw_arc(end, owner_unit.get_body_radius(), 0.0, TAU, 24, outline, LINE_WIDTH, true)
	var arrow_start := end - direction * 10.0
	draw_colored_polygon(PackedVector2Array([
		end + direction * 5.0,
		arrow_start + direction.orthogonal() * 4.5,
		arrow_start - direction.orthogonal() * 4.5,
	]), outline)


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


## 重锤挥击预览：与命中判定一致的扇形覆盖。
func _draw_hammer_swing(swing: HammerSwingSkill, fill: Color, outline: Color) -> void:
	var half_angle := swing.get_half_angle()
	var fan_reach := maxf(swing.reach, 0.0)
	if fan_reach <= 0.0 or half_angle <= 0.0:
		return
	var points := PackedVector2Array()
	points.append(Vector2.ZERO)
	var segments := maxi(8, int(ceil(deg_to_rad(swing.arc_degrees) / 0.18)))
	for index in range(segments + 1):
		var angle := lerpf(-half_angle, half_angle, float(index) / float(segments))
		points.append(Vector2.RIGHT.rotated(angle) * fan_reach)
	draw_set_transform(Vector2.ZERO, direction.angle(), Vector2.ONE)
	draw_colored_polygon(points, fill)
	var outline_points := PackedVector2Array(points)
	outline_points.append(Vector2.ZERO)
	draw_polyline(outline_points, outline, LINE_WIDTH, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 过载加速预览：玩家身边的自身范围圈，并显示当前热量占上限的比例环。
func _draw_overdrive(fill: Color, outline: Color) -> void:
	var radius := owner_unit.get_body_radius() + 14.0
	draw_circle(Vector2.ZERO, radius, fill)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 32, outline, LINE_WIDTH, true)
	var slot := _find_skill_slot()
	if slot < 0:
		return
	var ratio := clampf(owner_unit.get_skill_heat(slot) / maxf(owner_unit.get_skill_max_heat(slot), 0.001), 0.0, 1.0)
	if ratio > 0.0:
		draw_arc(
			Vector2.ZERO, radius + 3.0, -PI * 0.5, -PI * 0.5 + TAU * ratio,
			32, Unit.OVERDRIVE_HEAT_COLOR, 2.0, true)


## 召唤炮台预览：最大召唤范围圈与沿瞄准方向解析出的实际落点圈。
func _draw_deploy_turret(deploy: DeployTurretSkill, fill: Color, outline: Color) -> void:
	var max_distance := maxf(deploy.deploy_distance, 0.0)
	draw_arc(Vector2.ZERO, max_distance, 0.0, TAU, 40, outline, LINE_WIDTH * 0.7, true)
	var placement := deploy.find_deploy_position(owner_unit, direction)
	if placement.is_empty():
		return
	var local_point: Vector2 = placement["position"] - owner_unit.global_position
	draw_dashed_line(Vector2.ZERO, local_point, outline, LINE_WIDTH, DASH_LENGTH, true)
	draw_circle(local_point, maxf(deploy.placement_radius, 4.0), fill)
	draw_arc(local_point, maxf(deploy.placement_radius, 4.0), 0.0, TAU, 24, outline, LINE_WIDTH, true)


## 摆锤击预览：指定方向前方固定距离的圆形范围、连接角色与圆形的长条，并用箭头标出重攻击击退方向。
func _draw_flail_smash(flail: FlailSmashSkill, fill: Color, outline: Color) -> void:
	# 以下在按瞄准方向旋转后的局部坐标中绘制，圆形中心沿本地 +x 轴偏移。
	var center := Vector2(maxf(flail.offset_distance, 0.0), 0.0)
	var hit_radius := maxf(flail.radius, 0.0)
	draw_set_transform(Vector2.ZERO, direction.angle(), Vector2.ONE)
	var strip_width := maxf(flail.strip_width, 0.0)
	if strip_width > 0.0:
		var strip_rect := Rect2(0.0, -strip_width * 0.5, maxf(flail.offset_distance, 0.0), strip_width)
		draw_rect(strip_rect, fill)
		draw_rect(strip_rect, outline, false, LINE_WIDTH, true)
	draw_circle(center, hit_radius, fill)
	draw_arc(center, hit_radius, 0.0, TAU, 32, outline, LINE_WIDTH, true)
	var arrow_length := maxf(hit_radius * 0.75, 10.0)
	draw_line(center, center + Vector2(arrow_length, 0.0), outline, LINE_WIDTH + 0.5, true)
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(arrow_length + 7.0, 0.0),
		center + Vector2(arrow_length, -4.5),
		center + Vector2(arrow_length, 4.5),
	]), outline)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 盾击预览：紧贴自身的屏障轮廓与沿瞄准方向的短突进轨迹。
func _draw_shield_bash(bash: ShieldBashSkill, fill: Color, outline: Color) -> void:
	var distance := bash.get_dash_distance()
	if distance <= 0.0:
		return
	var global_start := owner_unit.global_position
	var landing := global_start + direction * distance
	if owner_unit.terrain_map != null:
		landing = owner_unit.terrain_map.find_jump_landing(
			global_start, direction, distance, owner_unit.get_body_radius())
	draw_dashed_line(Vector2.ZERO, landing - global_start, outline, LINE_WIDTH, DASH_LENGTH, true)
	draw_set_transform(Vector2.ZERO, direction.angle(), Vector2.ONE)
	var size := Vector2(maxf(bash.barrier_thickness, 1.0), maxf(bash.barrier_length, 1.0))
	var center := Vector2(maxf(bash.barrier_spawn_distance, 0.0), 0.0)
	var rect := Rect2(center - size * 0.5, size)
	draw_rect(rect, fill)
	draw_rect(rect, outline, false, LINE_WIDTH, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 根据当前预览的技能找到其在单位上的栏位索引；找不到时返回 -1。
func _find_skill_slot() -> int:
	if owner_unit == null or skill == null:
		return -1
	for slot in range(owner_unit.get_skill_slot_count()):
		if owner_unit.get_skill(slot) == skill:
			return slot
	return -1
