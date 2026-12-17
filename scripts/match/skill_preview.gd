class_name SkillPreview
extends Node2D

## 玩家按住技能键时的半透明技能预览节点。
## 由 Player 创建并驱动，只负责绘制，不参与判定、碰撞、冷却或输入映射。

## 预览填充与描边的透明度；均使用技能资源上的 icon_color。
const FILL_ALPHA := 0.2
const OUTLINE_ALPHA := 0.75
const LINE_WIDTH := 1.5
const DASH_LENGTH := 8.0

## 预览所属玩家单位；由 Player 在加入场景树前写入。
var owner_unit: Unit
## 当前预览的技能；null 表示没有预览。
var skill: Skill
## 当前瞄准方向（世界方向）；预览按玩家局部坐标绘制。
var direction := Vector2.RIGHT
## 当前蓄力技能已蓄力的时间，单位：秒；非蓄力技能为 0。
var charge_elapsed := 0.0


func _ready() -> void:
	z_index = 1
	visible = false


## 更新当前预览的技能、瞄准方向与蓄力时间；技能为空时隐藏。
func show_preview(target_skill: Skill, aim_direction: Vector2, elapsed: float = 0.0) -> void:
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
	visible = true
	queue_redraw()


## 隐藏并清空预览。
func clear_preview() -> void:
	skill = null
	visible = false
	queue_redraw()


func _draw() -> void:
	if skill == null or owner_unit == null:
		return

	var fill := skill.icon_color
	fill.a = FILL_ALPHA
	var outline := skill.icon_color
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
