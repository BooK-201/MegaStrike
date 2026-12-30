class_name SlimeUnitVisual
extends Node3D

## 比赛单位的共享史莱姆表现：只读 Unit 状态与表现事件，驱动 GPU 蒙皮与 AnimationPlayer。
## 模型不含碰撞、AI 或判定；逻辑位置、朝向、跳跃高度和状态条仍由 PitchView 决定。

const MODEL_PATH: String = "res://assets/match/characters/slime_demo/slime_demo.glb"
const MODEL_FORWARD_ROTATION := PI * 0.5

const ANIM_IDLE: StringName = &"idle"
const ANIM_MOVE: StringName = &"move"
const ANIM_STRIKE: StringName = &"strike"
const ANIM_HIT: StringName = &"hit"
const ANIM_CAST: StringName = &"cast"
const ANIM_JUMP: StringName = &"jump"
const ANIM_SQUEEZE: StringName = &"squeeze"

## jump 动作的起跳与落地关键段时间（导入后的秒数）；Root 位移不参与游戏内播放，
## 腾空仍由 PitchView 读取逻辑跳跃进度后施加在表现节点上。
const JUMP_TAKEOFF_TIME: float = 10.0 / 30.0
const JUMP_LAND_TIME: float = 31.0 / 30.0
const JUMP_LANDING_SPEED_SCALE := 1.25

const MOVE_REFERENCE_SPEED := 90.0
const MOVE_SPEED_SCALE_MIN := 0.55
const MOVE_SPEED_SCALE_MAX := 1.55
const MOVE_START_SPEED := 6.0
const EYE_DARKEN := 0.62
## 模型水平外径相对逻辑碰撞直径的展示倍率；保持 1，避免看起来比碰撞范围大。
## 只影响外观尺寸；碰撞、攻击范围与地面逻辑提示不变。
const VISUAL_FOOTPRINT_SCALE := 1.0

const MODE_LOOP := 0
const MODE_ONE_SHOT := 1
const MODE_JUMP := 2
const MODE_LANDING := 3

static var _model_scene_cache: PackedScene
static var _model_cache_checked := false
static var _source_size := Vector2.ZERO

var _unit_ref: WeakRef
var _model_root: Node3D
var _mesh: MeshInstance3D
var _animation_player: AnimationPlayer
var _body_material: StandardMaterial3D
var _eye_material: StandardMaterial3D
var _model_scale := 1.0
var _mode := MODE_LOOP
var _loop_name: StringName = &""
var _one_shot_name: StringName = &""
var _jump_origin := Vector2.ZERO
var _jump_target := Vector2.ZERO
var _was_knocked_back := false
var _action_facing := Vector2.ZERO


static func _ensure_model_cache() -> void:
	if _model_cache_checked:
		return
	_model_cache_checked = true
	if not ResourceLoader.exists(MODEL_PATH, "PackedScene"):
		return
	var loaded := load(MODEL_PATH)
	if loaded is PackedScene:
		_model_scene_cache = loaded as PackedScene


## 模型是否可用；不可用时 PitchView 继续使用原有胶囊占位，不阻断比赛启动。
static func is_model_available() -> bool:
	_ensure_model_cache()
	return _model_scene_cache != null


## 开发期调试用：绕过资源缓存重新读取 GLB 模型与动作，确认包含预期网格与 AnimationPlayer 后才替换静态缓存并清空模型尺寸缓存；失败保留旧模型。
static func reload_model_resource() -> bool:
	_model_cache_checked = true
	var loaded: Resource = ResourceLoader.load(
		MODEL_PATH, "PackedScene", ResourceLoader.CACHE_MODE_REPLACE)
	if not (loaded is PackedScene):
		return false
	var scene := loaded as PackedScene
	var sample := scene.instantiate()
	var valid := (
		sample != null
		and sample.find_child("Slime_Body", true, false) is MeshInstance3D
		and sample.find_child("AnimationPlayer", true, false) is AnimationPlayer)
	if sample != null:
		sample.free()
	if not valid:
		return false
	_model_scene_cache = scene
	_source_size = Vector2.ZERO
	return true


## 开发期调试用：丢弃旧模型并用当前缓存的模型资源重建模型、材质与动作，保留 Unit 事件绑定、缩放与配色；失败返回 false。
func reload_model() -> bool:
	var unit := _unit()
	if _model_root != null and is_instance_valid(_model_root):
		if _model_root.get_parent() == self:
			remove_child(_model_root)
		_model_root.queue_free()
	_model_root = null
	_mesh = null
	_animation_player = null
	_body_material = null
	_eye_material = null
	_mode = MODE_LOOP
	_loop_name = &""
	_one_shot_name = &""
	_action_facing = Vector2.ZERO
	_jump_origin = Vector2.ZERO
	_jump_target = Vector2.ZERO
	_was_knocked_back = unit != null and unit.is_knocked_back()
	if not _build_model():
		return false
	_play_loop(ANIM_IDLE, 1.0)
	if unit != null:
		_update_colors(unit)
	return true


## 模型静止包围盒的（最大水平边长，高度），单位是导入后的模型单位。
static func get_model_source_size() -> Vector2:
	_ensure_model_cache()
	if _model_scene_cache == null:
		return Vector2.ZERO
	if _source_size.is_zero_approx():
		var sample := _model_scene_cache.instantiate()
		var sample_mesh := sample.find_child("Slime_Body", true, false) as MeshInstance3D
		if sample_mesh != null:
			var bounds := sample_mesh.get_aabb()
			_source_size = Vector2(maxf(bounds.size.x, bounds.size.z), bounds.size.y)
		sample.free()
	return _source_size


## 按碰撞半径等比缩放后，静止姿态的史莱姆视觉高度（世界单位）。
static func get_visual_height_for_radius_world(radius_world: float) -> float:
	var source := get_model_source_size()
	if source.x <= 0.0 or radius_world <= 0.0:
		return 0.0
	return source.y * (get_visual_footprint_radius_world(radius_world) * 2.0 / source.x)


## 模型在当前碰撞半径下的展示占地半径（世界单位）；只用于缩放与阴影。
static func get_visual_footprint_radius_world(radius_world: float) -> float:
	return maxf(radius_world, 0.0) * VISUAL_FOOTPRINT_SCALE


## 构建只读模型表现并连接该 Unit 的表现事件；失败时返回 false，由调用方走胶囊占位。
func setup(unit: Unit) -> bool:
	if not _build_model():
		return false
	_unit_ref = weakref(unit)
	unit.struck.connect(_on_unit_struck)
	unit.damaged.connect(_on_unit_damaged)
	unit.skill_released.connect(_on_unit_skill_released)
	_mode = MODE_LOOP
	_play_loop(ANIM_IDLE, 1.0)
	return true


## 角色卡与训练预览用：没有 Unit，只展示模型和待机动作。
func setup_for_preview(face_right: bool) -> bool:
	if not _build_model():
		return false
	if face_right:
		_model_root.rotation.y = MODEL_FORWARD_ROTATION
	_mode = MODE_LOOP
	_play_loop(ANIM_IDLE, 1.0)
	return true


func _build_model() -> bool:
	_ensure_model_cache()
	if _model_scene_cache == null:
		return false
	var instance := _model_scene_cache.instantiate() as Node3D
	if instance == null:
		return false
	_model_root = Node3D.new()
	_model_root.name = "SlimeModel"
	_model_root.rotation.y = MODEL_FORWARD_ROTATION
	add_child(_model_root)
	_model_root.add_child(instance)
	_mesh = instance.find_child("Slime_Body", true, false) as MeshInstance3D
	_animation_player = instance.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _mesh == null or _animation_player == null:
		_model_root.queue_free()
		return false
	# 沿用 PitchView 现有地面圆盘阴影，不再额外投一层实时阴影。
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_prepare_materials()
	_prepare_animations()
	return true


func _prepare_materials() -> void:
	_body_material = _make_material(Color.WHITE)
	_body_material.roughness = 0.5
	_eye_material = _make_material(Color(0.05, 0.12, 0.14, 1.0))
	_eye_material.roughness = 0.5
	for surface_index in range(_mesh.mesh.get_surface_count()):
		var source_material := _mesh.mesh.surface_get_material(surface_index)
		var material := _eye_material if (
			source_material != null
			and source_material.resource_name == "Slime_Eye_Ink") else _body_material
		_mesh.set_surface_override_material(surface_index, material)


func _make_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return material


func _prepare_animations() -> void:
	for loop_name in [ANIM_IDLE, ANIM_MOVE]:
		var loop_animation := _animation_player.get_animation(loop_name)
		if loop_animation != null:
			loop_animation.loop_mode = Animation.LOOP_LINEAR
	var squeeze_animation := _animation_player.get_animation(ANIM_SQUEEZE)
	if squeeze_animation != null:
		squeeze_animation.loop_mode = Animation.LOOP_NONE
	# 游戏内保留 PitchView 对跳跃高度的既有所有权：只播放形变，不播放 jump 的 Root 位移。
	var jump_animation := _animation_player.get_animation(ANIM_JUMP)
	if jump_animation != null:
		for track_index in range(jump_animation.get_track_count() - 1, -1, -1):
			if (
				jump_animation.track_get_type(track_index) == Animation.TYPE_POSITION_3D
				and String(jump_animation.track_get_path(track_index)).ends_with(":Root")
			):
				jump_animation.remove_track(track_index)
	if not _animation_player.animation_finished.is_connected(_on_animation_finished):
		_animation_player.animation_finished.connect(_on_animation_finished)


func _play_loop(animation_name: StringName, speed_scale: float) -> void:
	if _animation_player == null or not _animation_player.has_animation(animation_name):
		return
	_mode = MODE_LOOP
	_one_shot_name = &""
	_loop_name = animation_name
	_action_facing = Vector2.ZERO
	_animation_player.play(animation_name)
	_animation_player.speed_scale = speed_scale


func _play_one_shot(animation_name: StringName) -> void:
	if _animation_player == null or not _animation_player.has_animation(animation_name):
		return
	if _mode == MODE_ONE_SHOT and _one_shot_priority(_one_shot_name) > _one_shot_priority(animation_name):
		return
	if _mode == MODE_ONE_SHOT and _one_shot_name == animation_name:
		return
	_mode = MODE_ONE_SHOT
	_one_shot_name = animation_name
	_loop_name = &""
	if animation_name == ANIM_STRIKE or animation_name == ANIM_CAST:
		var unit := _unit()
		_action_facing = unit.get_visual_action_direction() if unit != null else Vector2.ZERO
	else:
		_action_facing = Vector2.ZERO
	_animation_player.play(animation_name)
	_animation_player.speed_scale = 1.0


func _one_shot_priority(animation_name: StringName) -> int:
	match animation_name:
		ANIM_HIT:
			return 4
		ANIM_CAST:
			return 3
		ANIM_STRIKE:
			return 2
		_:
			return 1


func _on_unit_struck(_striker: Unit, _hit_ball: bool) -> void:
	_play_one_shot(ANIM_STRIKE)


func _on_unit_damaged(_amount: float, _source: Unit) -> void:
	_play_one_shot(ANIM_HIT)


func _on_unit_skill_released(_slot: int, _skill: Skill) -> void:
	# 跳跃类技能已经由跳跃相位接管；其余技能成功释放时播放通用施放动作。
	var unit := _unit()
	if unit != null and unit.is_jump_active():
		return
	_play_one_shot(ANIM_CAST)


func _on_animation_finished(animation_name: StringName) -> void:
	if _mode == MODE_ONE_SHOT and animation_name == _one_shot_name:
		_mode = MODE_LOOP
		_one_shot_name = &""
		_loop_name = &""
		_action_facing = Vector2.ZERO
		_animation_player.speed_scale = 1.0
	elif _mode == MODE_LANDING and animation_name == ANIM_JUMP:
		_mode = MODE_LOOP
		_loop_name = &""
		_animation_player.speed_scale = 1.0


func _unit() -> Unit:
	return _unit_ref.get_ref() as Unit if _unit_ref != null else null


## 由 PitchView 每帧只读调用：更新配色与动作状态；不读取或写入逻辑位置。
func sync(unit: Unit) -> void:
	if _animation_player == null or unit == null:
		return
	_update_colors(unit)
	var knocked_back := unit.is_knocked_back()
	if knocked_back and not _was_knocked_back:
		_play_one_shot(ANIM_HIT)
	_was_knocked_back = knocked_back
	if _mode == MODE_ONE_SHOT:
		return
	if unit.is_jump_active():
		_sync_jump(unit)
		return
	if _mode == MODE_JUMP:
		_begin_landing_recovery()
		return
	if _mode == MODE_LANDING:
		return
	_sync_base_loop(unit)


func _update_colors(unit: Unit) -> void:
	var visual_color := unit.get_visual_color()
	if not _body_material.albedo_color.is_equal_approx(visual_color):
		_body_material.albedo_color = visual_color
	var eye_color := visual_color.darkened(EYE_DARKEN)
	if not _eye_material.albedo_color.is_equal_approx(eye_color):
		_eye_material.albedo_color = eye_color


func _sync_base_loop(unit: Unit) -> void:
	var speed := unit.velocity.length()
	var want_move := (
		speed > MOVE_START_SPEED
		and not unit.is_knocked_back()
		and not unit.is_stunned()
		and not unit.is_hard_controlled())
	var wanted := ANIM_MOVE if want_move else ANIM_IDLE
	var speed_scale := 1.0
	if want_move:
		speed_scale = clampf(
			speed / MOVE_REFERENCE_SPEED, MOVE_SPEED_SCALE_MIN, MOVE_SPEED_SCALE_MAX)
	if _mode != MODE_LOOP or _loop_name != wanted:
		_play_loop(wanted, speed_scale)
	elif not is_equal_approx(_animation_player.speed_scale, speed_scale):
		_animation_player.speed_scale = speed_scale


func _sync_jump(unit: Unit) -> void:
	var origin := unit.get_jump_start_position()
	var target := unit.get_jump_target_position()
	if _mode != MODE_JUMP or not origin.is_equal_approx(_jump_origin) or not target.is_equal_approx(_jump_target):
		_jump_origin = origin
		_jump_target = target
		_mode = MODE_JUMP
		_one_shot_name = &""
		_loop_name = &""
		_action_facing = Vector2.ZERO
		_animation_player.play(ANIM_JUMP)
		_animation_player.speed_scale = 0.0
		_animation_player.seek(JUMP_TAKEOFF_TIME, true)
	var span := _jump_origin.distance_to(_jump_target)
	var progress := 0.0
	if span > 0.001:
		progress = clampf(_jump_origin.distance_to(unit.global_position) / span, 0.0, 1.0)
		var sample_time := lerpf(JUMP_TAKEOFF_TIME, JUMP_LAND_TIME, progress)
		_animation_player.seek(sample_time, true)


func _begin_landing_recovery() -> void:
	_mode = MODE_LANDING
	_loop_name = &""
	_action_facing = Vector2.ZERO
	_animation_player.play(ANIM_JUMP)
	_animation_player.speed_scale = JUMP_LANDING_SPEED_SCALE
	_animation_player.seek(JUMP_LAND_TIME, true)


## 按当前逻辑碰撞半径等比缩放模型；碰撞体与逻辑半径不由表现层修改。
func set_body_radius_world(radius_world: float) -> void:
	var source := get_model_source_size()
	if source.x <= 0.0 or radius_world <= 0.0:
		return
	var target_scale := get_visual_footprint_radius_world(radius_world) * 2.0 / source.x
	if not is_equal_approx(target_scale, _model_scale):
		_model_scale = target_scale
		scale = Vector3.ONE * _model_scale


## 当前静止姿态的视觉高度（世界单位）；PitchView 用它定位头顶状态条。
func get_visual_height() -> float:
	return get_model_source_size().y * _model_scale


## 当前展示朝向：击球/施法的单次动作期间沿用动作瞄准方向；击退时由 Unit 给出反向，
## 其余时刻读取玩家瞄准、蓄力方向或逻辑移动朝向。返回值不写回逻辑状态。
func get_facing_direction() -> Vector2:
	var unit := _unit()
	if unit == null:
		return Vector2.ZERO
	if unit.is_knocked_back():
		return unit.get_visual_facing_direction()
	var live_aim := unit.get_visual_live_aim_direction()
	if not live_aim.is_zero_approx():
		return live_aim
	if (
		_mode == MODE_ONE_SHOT
		and (_one_shot_name == ANIM_STRIKE or _one_shot_name == ANIM_CAST)
		and not _action_facing.is_zero_approx()
	):
		return _action_facing
	return unit.get_visual_facing_direction()


## 预览用的统一配色入口；比赛单位由 sync() 按 Unit 状态每帧更新。
func set_preview_colors(body_color: Color) -> void:
	if _body_material == null or _eye_material == null:
		return
	_body_material.albedo_color = body_color
	_eye_material.albedo_color = body_color.darkened(EYE_DARKEN)
