extends Node

## 作者用角色 + 技能双重设计试验场：单人控制一名球员，在无 AI、无计分、无开球流程的干净场地上调试角色与技能。
## 复用同一个 Pitch / Unit / Skill 规则与正式数值；只替换输入来源、站位、时间控制与显示。
## 可修改或新建角色、预设队伍，修改当前技能的数值、词条与简介；分别保存到角色表、队伍表与技能表。
## 不参与 flow / run；只有点击对应保存按钮才会写回正式数据。

const PITCH_SCENE: PackedScene = preload("res://scenes/match/pitch.tscn")
const CHARACTER_TABLE: CharacterTable = preload("res://scenes/match/character_table.tres")
const CHARACTER_POOL_TABLE: CharacterPoolTable = preload("res://scenes/match/character_pool_table.tres")
const SKILL_TABLE: SkillTable = preload("res://scenes/match/skill_table.tres")
const MAP_TABLE: MapTable = preload("res://scenes/match/map_table.tres")
const TEAM_TABLE: TeamTable = preload("res://scenes/match/team_table.tres")
const BALL_SCENE: PackedScene = preload("res://scenes/match/ball.tscn")

## 试验场固定使用无内部障碍的标准球场。
const LAB_MAP_ID: StringName = &"standard"

## 可切换的时间倍率循环顺序。
const SPEED_OPTIONS: Array[float] = [1.0, 0.5, 0.25, 2.0]
## 试验场界面所在 CanvasLayer 层级（高于球场自带 UI）。
const UI_LAYER := 20
## 右侧信息面板宽度；球场画面只占用其余区域。
const SIDEBAR_WIDTH := 336.0
## 顶部调试栏高度；球场取景与右侧栏从它下方开始。
const TOP_BAR_HEIGHT := 36.0
## 试验场视角缩放范围与单步倍率：1.0 为默认取景，向上滚轮拉近，向下滚轮回到默认。
const LAB_VIEW_ZOOM_MIN := 1.0
const LAB_VIEW_ZOOM_MAX := 4.0
const LAB_VIEW_ZOOM_STEP := 1.15
## 事件记录最多保留的条数。
const EVENT_LIMIT := 80
## 回血事件的最小单次增幅；过滤逐帧缓慢恢复产生的细碎变化。
const HEAL_LOG_THRESHOLD := 0.5
## 拖动靶子或球时离场地内部边缘的最小留白。
const DRAG_FIELD_MARGIN := 3.0
## 点击选取拖动目标的额外容差。
const DRAG_PICK_PADDING := 10.0
## 未启用靶子时的占位提示。
const MISSING_TEXT := "未放置"
## 技能表路径；数值页唯一“保存到技能表”按钮会直接写回这里。
const SKILL_TABLE_PATH := "res://scenes/match/skill_table.tres"
## 角色表路径；“保存到角色表”按钮会直接写回这里。
const CHARACTER_TABLE_PATH := "res://scenes/match/character_table.tres"
## 角色池表路径；角色 id 改名影响池成员时随角色表一起写回。
const CHARACTER_POOL_TABLE_PATH := "res://scenes/match/character_pool_table.tres"
## 队伍表与队伍资源目录；“保存到队伍表”会写回队伍表，并写回本次修改过的队伍文件。
const TEAM_TABLE_PATH := "res://scenes/match/team_table.tres"
const TEAMS_DIR := "res://scenes/match/teams"
## 球场景路径；“保存到球场景”按钮会直接写回这里。
const BALL_SCENE_PATH := "res://scenes/match/ball.tscn"
## 预设队伍的槽位数：门将位、前锋 1、前锋 2。
const TEAM_SLOT_COUNT := 3
const TEAM_SLOT_LABELS: Array[String] = ["门将位", "前锋 1", "前锋 2"]
## 修改/信息面板的标签页下标：角色、队伍、数值、球、词条、简介、状态/记录。
const TAB_CHARACTER := 0
const TAB_TEAM := 1
const TAB_TUNING := 2
const TAB_BALL := 3
const TAB_TAGS := 4
const TAB_DESCRIPTION := 5
const TAB_INFO := 6
## 角色设计页的可编辑数值字段：属性名、显示标签、折叠分区（性格/属性）、范围与步长。
## 性格五轴用滑块；其余浮点字段的最小调整步长为 0.1，整数或更大步长保持不变。
const CHARACTER_NUMBER_FIELDS := [
	{"property": "ai_aggression", "label": "好斗", "group": "性格", "min": -5.0, "max": 5.0, "step": 0.1},
	{"property": "ai_showmanship", "label": "表现欲", "group": "性格", "min": -5.0, "max": 5.0, "step": 0.1},
	{"property": "ai_teamwork", "label": "团队意识", "group": "性格", "min": -5.0, "max": 5.0, "step": 0.1},
	{"property": "ai_composure", "label": "冷静", "group": "性格", "min": -5.0, "max": 5.0, "step": 0.1},
	{"property": "ai_initiative", "label": "主动性", "group": "性格", "min": -5.0, "max": 5.0, "step": 0.1},
	{"property": "move_speed", "label": "移动速度", "group": "属性", "min": 0.0, "max": 1000.0, "step": 0.1},
	{"property": "attack_power", "label": "攻击力", "group": "属性", "min": 0.0, "max": 1000.0, "step": 0.1},
	{"property": "max_health", "label": "血量", "group": "属性", "min": 1.0, "max": 100000.0, "step": 1.0},
	{"property": "body_scale", "label": "体型倍率", "group": "属性", "min": 0.05, "max": 5.0, "step": 0.1},
	{"property": "strike_cooldown", "label": "击打冷却", "group": "属性", "min": 0.0, "max": 10.0, "step": 0.1},
]
## 性格区三列（标签 / 滑块 / 数值）的固定列宽；滑块列吃掉剩余宽度，五轴每行等长对齐。
const PERSONALITY_LABEL_WIDTH := 56.0
const PERSONALITY_VALUE_WIDTH := 34.0
## “球”页可编辑的球节点参数：属性名、显示标签、类型、分组与输入范围/步长。
const BALL_TUNE_FIELDS := [
	{"property": "radius", "label": "球半径", "group": "球体", "type": TYPE_FLOAT, "min": 1.0, "max": 64.0, "step": 0.5},
	{"property": "deceleration", "label": "固定减速度", "group": "球速", "type": TYPE_FLOAT, "min": 0.0, "max": 5000.0, "step": 1.0},
	{"property": "high_speed_threshold", "label": "高速阈值", "group": "球速", "type": TYPE_FLOAT, "min": 0.0, "max": 5000.0, "step": 5.0},
	{"property": "high_speed_deceleration_rate", "label": "高速减速系数", "group": "球速", "type": TYPE_FLOAT, "min": 0.0, "max": 50.0, "step": 0.1},
	{"property": "high_speed_deceleration_scale", "label": "高速减速增长尺度", "group": "球速", "type": TYPE_FLOAT, "min": 0.0, "max": 2000.0, "step": 5.0},
	{"property": "bounce_wall_speed_bonus", "label": "弹力墙加速", "group": "球速", "type": TYPE_FLOAT, "min": 0.0, "max": 2000.0, "step": 5.0},
	{"property": "trail_enabled", "label": "运动拖尾", "group": "拖尾与外观", "type": TYPE_BOOL},
	{"property": "trail_duration", "label": "拖尾时长", "group": "拖尾与外观", "type": TYPE_FLOAT, "min": 0.0, "max": 5.0, "step": 0.1},
	{"property": "trail_width_scale", "label": "拖尾宽度比例", "group": "拖尾与外观", "type": TYPE_FLOAT, "min": 0.0, "max": 5.0, "step": 0.1},
	{"property": "trail_color", "label": "拖尾颜色", "group": "拖尾与外观", "type": TYPE_COLOR},
	{"property": "overtime_color", "label": "加时赛颜色", "group": "拖尾与外观", "type": TYPE_COLOR},
]
## 技能“数值”页可调参数的中文显示名：只用于界面显示，不改变英文导出变量名；未登记的字段回退为原字段名。
const TUNE_PARAM_LABELS := {
	"acceleration_time": "加速时间",
	"activation_cost": "激活所需热量",
	"arc_degrees": "扇形角度",
	"attack_radius": "攻击半径",
	"attack_radius_extension": "攻击范围外扩",
	"barrier_count": "屏障数量",
	"barrier_length": "屏障长度",
	"barrier_radius": "屏障半径",
	"barrier_spawn_distance": "屏障生成距离",
	"barrier_thickness": "屏障厚度",
	"base_damage": "基础伤害",
	"bounce_wall_speed_bonus": "弹力墙加速",
	"burn_damage": "灼伤伤害",
	"burn_duration": "灼伤时长",
	"burn_tick_interval": "灼伤间隔",
	"capture_area_scale": "撞人判定倍率",
	"cast_range": "施放距离",
	"chain_base_damage": "连锁基础伤害",
	"chain_damage_multiplier": "连锁伤害倍率",
	"chain_radius": "连锁半径",
	"chain_visual_duration": "连锁特效时长",
	"charge_duration": "冲锋时长",
	"charge_speed": "冲锋速度",
	"charge_time": "蓄力时间",
	"clear_speed": "解围球速",
	"cooldown": "冷却",
	"damage_multiplier": "伤害倍率",
	"dash_duration": "突进时长",
	"dash_speed": "突进速度",
	"deceleration": "减速度",
	"deploy_distance": "最大部署距离",
	"deploy_search_step": "部署搜索步长",
	"dog_body_scale": "狗狗体型倍率",
	"dog_clear_speed": "狗狗解围球速",
	"dog_health_decay_per_second": "狗狗每秒生命衰减",
	"dog_kick_cooldown": "狗狗踢球间隔",
	"dog_max_health": "狗狗生命上限",
	"dog_move_speed": "狗狗移动速度",
	"dog_pass_speed": "狗狗传球球速",
	"dog_shot_speed": "狗狗射门球速",
	"duration": "持续时间",
	"explosion_radius": "爆炸半径",
	"explosion_visual_duration": "爆炸特效时长",
	"fade_duration": "淡出时长",
	"flight_speed": "飘行速度",
	"freeze_duration": "寒冷时长",
	"heal_amount": "治疗量",
	"health_decay_per_second": "每秒生命衰减",
	"heat_drain_per_second": "每秒热量消耗",
	"heat_gain_on_ball_hit": "击球热量获取",
	"heat_gain_per_second": "每秒热量获取",
	"hit_radius_padding": "命中范围加成",
	"hit_visual_duration": "命中特效时长",
	"hold_duration": "包裹时长",
	"hop_count": "连续跳跃次数",
	"hop_duration": "单跳滞空时间",
	"jump_duration": "滞空时间",
	"kick_cooldown": "踢球间隔",
	"kick_duration": "冲刺时长",
	"kick_speed": "冲刺速度",
	"knockback_multiplier": "击退倍率",
	"landing_radius": "落地范围半径",
	"landing_radius_multiplier": "落地范围体型系数",
	"lifesteal_ratio": "吸血比例",
	"lifetime": "存在时间",
	"max_active_dogs": "狗狗数量上限",
	"max_active_turrets": "炮台上限",
	"max_distance": "最大距离",
	"max_duration": "最长持续时间",
	"max_heat": "热量上限",
	"max_health": "生命上限",
	"max_radius": "最大半径",
	"max_turn_radians_per_second": "最大转向角速度",
	"min_deploy_distance": "最小部署距离",
	"min_radius": "最小半径",
	"offset_distance": "偏移距离",
	"offset_multiplier": "攻击距离体型系数",
	"pass_speed": "传球球速",
	"placement_radius": "部署半径",
	"projectile_length": "投射物长度",
	"projectile_radius": "投射物半径",
	"projectile_speed": "投射物速度",
	"projectile_width": "投射物宽度",
	"pulse_count": "脉冲次数",
	"pulse_interval": "脉冲间隔",
	"pulse_radius": "冲击半径",
	"pulse_visual_duration": "冲击特效时长",
	"radius": "范围半径",
	"radius_multiplier": "范围半径体型系数",
	"reach": "攻击距离",
	"reach_multiplier": "体型范围系数",
	"recovery_duration": "后摇时长",
	"recovery_time": "后摇时长",
	"return_speed": "回程速度",
	"ring_duration": "圆环持续时间",
	"ring_radius": "圆环半径",
	"roll_duration": "最长滚动时间",
	"roll_speed": "滚动速度",
	"shot_count": "飞弹数量",
	"shot_interval": "发射间隔",
	"shot_speed": "射门球速",
	"spawn_distance": "生成距离",
	"speed_multiplier": "速度倍率",
	"spike_count": "冰锥数量",
	"start_radius": "初始半径",
	"stop_time": "惯性减速时长",
	"strip_width": "连接条宽度",
	"strip_width_multiplier": "连接条宽度体型系数",
	"teleport_to_path_end": "瞬移到终点",
	"throw_speed": "投掷速度",
	"travel_speed": "飞行速度",
	"turret_fire_interval": "炮台射击间隔",
	"turret_fire_range": "炮台射程",
	"turret_health_decay_per_second": "炮台每秒生命衰减",
	"turret_max_health": "炮台生命上限",
	"turret_projectile_max_distance": "炮台射弹最大距离",
	"turret_projectile_speed": "炮台射弹速度",
	"turret_startup_time": "炮台启动时间",
	"turn_radians_per_second": "转向角速度",
	"visual_duration": "特效时长",
	"wall_slam_stun_duration": "撞墙眩晕时长",
	"width": "宽度",
	"width_multiplier": "宽度体型系数",
	"width_scale": "路径宽度倍率",
	"windup_move_speed_multiplier": "前摇移速倍率",
	"windup_time": "前摇时长",
}

## 球场所在的世界节点；子节点按暂停状态一起停止。
var _world: Node2D
## 界面根控件。
var _ui_root: Control
## 根窗口与进入场景前的内容缩放设置；离开场景时还原。
var _window: Window
var _saved_content_scale_mode := Window.CONTENT_SCALE_MODE_DISABLED
var _saved_content_scale_aspect := Window.CONTENT_SCALE_ASPECT_EXPAND
var _saved_content_scale_size := Vector2i.ZERO
var _saved_content_scale_factor := 1.0
## 当前试验用球场；重建时会替换。
var _pitch: Pitch
## 当前视角缩放倍数；1.0 为默认取景，R 重置、布置模式与重建球场后保持。
var _view_zoom := 1.0
## 当前视角相对默认取景的平面平移偏移；零为默认居中，R 重置、布置模式与重建球场后保持。
var _view_pan := Vector2.ZERO
## 是否正在用 Alt+左键拖动平移视角，以及上一次鼠标的视口坐标。
var _view_panning := false
var _view_pan_last_screen := Vector2.ZERO
## 拖动平移开始时是否由本工具临时关闭了施放者键鼠输入；松开后只恢复这种情况。
var _view_pan_restore_player_input := false

## 角色模板、技能选项（第 0 项为空栏位）与当前角色。
var _characters: Array[CharacterTemplate] = []
var _skill_options: Array[Skill] = []
## 全部预设队伍与队伍页当前选择。
var _teams: Array[TeamPreset] = []
var _current_team_index := 0
var _caster_id: StringName = &""
var _caster_index := 0
## 当前两个技能栏位选中的技能；null 表示空栏位。
var _selected_skills: Array[Skill] = [null, null]
## 是否生成敌方 / 队友靶子。
var _enemy_enabled := true
var _teammate_enabled := true
## 敌方失衡开关：开启时敌方靶子保持 0 血失衡，不自然退出也不回血。
var _enemy_imbalanced := false
## 当前时间倍率在 SPEED_OPTIONS 中的下标。
var _speed_index := 0
## 可调数值：全部技能与可编辑属性定义。
var _tune_skills: Array[Skill] = []
var _prop_defs := {}
## 数值页当前调整的技能栏位（0 = 右键，1 = Shift）；只编辑该栏位实际装备的技能。
var _tune_slot := 0
## 是否有尚未写回技能表的数值修改。
var _tuning_dirty := false
## 球参数当前值（属性名 → 值）：“球”页即时应用到试验场，“保存到球场景”时写回球场景。
var _ball_values := {}
## 是否有尚未写回球场景的球参数修改。
var _ball_dirty := false
## 试验场战斗参数：攻击力基准、基准击球球速、攻击力球速影响、最低球速、基础击退参数、击退衰减时间与击退停止速度；即时应用到本场全部试验单位，不写入场景。
var _base_attack_power := 0.0
var _base_kick_speed := 0.0
var _attack_power_speed_influence := 0.0
var _min_kick_speed := 0.0
var _base_knockback_strength := 0.0
var _knockback_decay_time := 0.0
var _knockback_stop_speed := 0.0
var _base_attack_power_field: LabNumberField
var _base_kick_speed_field: LabNumberField
var _attack_influence_field: LabNumberField
var _min_kick_speed_field: LabNumberField
var _base_knockback_field: LabNumberField
var _knockback_decay_time_field: LabNumberField
var _knockback_stop_speed_field: LabNumberField
## 是否有尚未写回角色表的角色修改（属性、描述、名称、特质或默认技能）。
var _character_dirty := false
## 是否有尚未写回队伍表的队伍修改；_dirty_teams 记录具体需要写回文件的队伍。
var _team_dirty := false
var _dirty_teams: Array[TeamPreset] = []
## 角色 id 改名后，角色表与引用它的队伍文件、角色池表必须一起写回；在成功写回前保持为 true。
var _character_id_changed := false
## 本次改名是否影响了角色池成员；只在确有池引用变化时额外保存池表。
var _character_pool_references_changed := false
## 数值页最近一次操作提示（已应用、保存结果）。
var _tune_notice := ""
## 无限冷却开关：开启时每帧清零施放者两个技能栏位的剩余冷却。
var _infinite_cooldown := false
## 是否正在执行一次单步推进。
var _stepping := false
## 是否处于布置模式（暂停并允许左键拖动靶子或球）。
var _layout_mode := false
## 当前正在拖动的靶子或球。
var _drag_target: Node2D

## 试验场累计运行时间（游戏时间），只用于事件记录时间戳。
var _lab_clock := 0.0
## 重置 / 重建期间抑制由重置本身产生的生命与状态事件。
var _resetting := false
## 正在程序化同步下拉与按钮状态；此时忽略信号。
var _syncing_ui := false

## 每个技能栏位上帧的状态快照：冷却、生效、蓄力与“本次使用是否已记一条”。
var _slot_prev: Array[Dictionary] = [{}, {}]
var _cast_in_progress: Array[bool] = [false, false]
## 每个单位上帧的状态与生命值快照。
var _unit_prev := {}
var _health_prev := {}
## 事件记录文本与是否需要滚到底部。
var _event_lines := PackedStringArray()
var _log_dirty := false

var _lower_tabs: TabContainer
## 修改/信息面板顶部的“调整栏位”行；只在技能编辑页显示。
var _edit_header: HBoxContainer
var _pause_button: Button
var _step_button: Button
var _speed_button: Button
var _reset_button: Button
var _clear_cooldown_button: Button
var _layout_button: Button
var _infinite_cd_button: CheckBox
var _caster_option: OptionButton
var _skill_selectors: Array[OptionButton] = []
var _enemy_check: CheckBox
var _enemy_imbalance_check: CheckBox
var _teammate_check: CheckBox
var _status_label: Label
var _log_scroll: ScrollContainer
var _log_label: Label
var _tune_slot_option: OptionButton
var _tune_current_label: Label
var _tune_fields_box: VBoxContainer
var _tune_status_label: Label
## 球参数页：可调字段容器。
var _ball_fields_box: VBoxContainer
## 技能词条编辑区：当前技能的词条行与标题；每行一个可改文本框和删除按钮。
var _tag_rows_box: VBoxContainer
var _tag_inputs: Array[LineEdit] = []
## 技能简介输入框：多行文本，即时写入当前技能的 description。
var _description_input: TextEdit
## 数值页“技能介绍”折叠栏输入框；与“简介”页编辑同一字段。
var _tune_description_input: TextEdit
## 角色设计页：当前施放者对应的角色模板输入框、数值控件与摘要。
var _character_summary_label: Label
var _character_name_input: LineEdit
var _character_id_input: LineEdit
var _character_tag_input: LineEdit
## 角色特质效果类型下拉框；角色页只允许切换效果类型，不提供特质参数编辑。
var _character_trait_effect_option: OptionButton
var _character_description_input: TextEdit
var _character_fields_box: VBoxContainer
## 角色属性数值输入框与性格滑块：属性名 → 控件。
var _character_fields := {}
var _character_personality_sliders := {}
var _character_personality_value_labels := {}
## 队伍页：队伍选择、名称、三个槽位的角色下拉与成员摘要。
var _team_option: OptionButton
var _team_summary_label: Label
var _team_name_input: LineEdit
var _team_id_input: LineEdit
var _team_slot_options: Array[OptionButton] = []
var _team_members_label: Label
## 新建角色/队伍的小表单：名称与 ID 两栏，校验通过后才创建。
var _new_item_dialog: ConfirmationDialog
var _new_item_kind := ""
var _new_item_name_input: LineEdit
var _new_item_id_input: LineEdit
var _new_item_hint_label: Label
var _new_item_id_manual := false
var _syncing_new_item_dialog := false


func _ready() -> void:
	# 试验场界面在暂停时仍需响应；Pitch 子树单独设为可暂停，避免一起被固定。
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = false
	_apply_content_scale()
	_load_tables()
	_init_selection()
	_world = Node2D.new()
	_world.name = "World"
	_world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_world)
	_build_ui()
	var viewport := get_viewport()
	if viewport != null:
		viewport.size_changed.connect(_on_viewport_size_changed)
	_create_pitch()


## 试验场界面与球场随窗口缩放；保持与全局一致的连续缩放规则（canvas_items + expand），离开时还原。
func _apply_content_scale() -> void:
	_window = get_window()
	if _window == null:
		return
	_saved_content_scale_mode = _window.content_scale_mode
	_saved_content_scale_aspect = _window.content_scale_aspect
	_saved_content_scale_size = _window.content_scale_size
	_saved_content_scale_factor = _window.content_scale_factor
	_window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	# 只拉宽/拉高时 UI 与文字大小不变，仅扩展可见范围；整体按基准视口连续缩放。
	_window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	_window.content_scale_size = Vector2i(
		int(ProjectSettings.get_setting("display/window/size/viewport_width")),
		int(ProjectSettings.get_setting("display/window/size/viewport_height")))
	_window.content_scale_factor = 1.0


## 还原进入试验场前的窗口内容缩放设置。
func _restore_content_scale() -> void:
	if _window == null or not is_instance_valid(_window):
		return
	_window.content_scale_mode = _saved_content_scale_mode
	_window.content_scale_aspect = _saved_content_scale_aspect
	_window.content_scale_size = _saved_content_scale_size
	_window.content_scale_factor = _saved_content_scale_factor


## 窗口失去焦点时结束视角拖动，避免松键事件丢失后施放者输入一直停用。
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_end_view_pan()


## 离开场景树时解除暂停并还原窗口缩放设置，避免影响随后运行的场景。
func _exit_tree() -> void:
	var tree := get_tree()
	if tree != null:
		tree.paused = false
	var viewport := get_viewport()
	if viewport != null and viewport.size_changed.is_connected(_on_viewport_size_changed):
		viewport.size_changed.disconnect(_on_viewport_size_changed)
	_restore_content_scale()
	Engine.time_scale = 1.0


func _process(delta: float) -> void:
	if _pitch == null or not is_instance_valid(_pitch):
		return
	if not get_tree().paused:
		_lab_clock += delta
	if not _resetting:
		_observe_skill_transitions()
		_apply_infinite_cooldown()
		_apply_enemy_imbalance()
		_observe_unit_changes()
	_refresh_status()
	if _log_dirty and _log_scroll != null:
		_log_dirty = false
		_log_scroll.scroll_vertical = int(_log_scroll.get_v_scroll_bar().max_value)


func _load_tables() -> void:
	_characters.clear()
	for character in CHARACTER_TABLE.characters:
		if character != null:
			_characters.append(character)
	_teams.clear()
	for team in TEAM_TABLE.teams:
		if team != null:
			_teams.append(team)
	_skill_options.clear()
	_skill_options.append(null)
	for skill in SKILL_TABLE.skills:
		if skill != null:
			_skill_options.append(skill)
	_tune_skills.clear()
	for skill in _skill_options:
		if skill != null:
			_tune_skills.append(skill)
	_prop_defs.clear()
	for skill in _tune_skills:
		_prop_defs[String(skill.id)] = _editable_properties(skill)
	_load_ball_values()
	_load_combat_values()


func _init_selection() -> void:
	_caster_index = 0
	if not _characters.is_empty():
		_caster_id = _characters[_caster_index].id
	_load_character_skills()
	_tune_slot = 0


## 取当前施放者角色的默认技能作为初始两个栏位；用户仍可在下拉里换成任意技能。
func _load_character_skills() -> void:
	for slot in range(2):
		_selected_skills[slot] = null
	var template := _find_character(_caster_id)
	if template == null:
		return
	for slot in range(mini(template.skill_ids.size(), 2)):
		_selected_skills[slot] = SKILL_TABLE.get_by_id(template.skill_ids[slot])


func _find_character(character_id: StringName) -> CharacterTemplate:
	for character in _characters:
		if character != null and character.id == character_id:
			return character
	return null


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "SkillLabUI"
	layer.layer = UI_LAYER
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)

	var root := Control.new()
	root.name = "Root"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_root = root

	# 顶部栏显示播放/调试选项；右侧分两块独立面板：上方控制面板，下方修改/信息面板，中间留空。
	_build_top_bar(root)
	var column := VBoxContainer.new()
	column.name = "SideColumn"
	column.anchor_left = 1.0
	column.anchor_right = 1.0
	column.anchor_bottom = 1.0
	column.offset_left = -SIDEBAR_WIDTH + 4.0
	column.offset_right = -4.0
	column.offset_top = TOP_BAR_HEIGHT + 8.0
	column.offset_bottom = -4.0
	# 万一内容最小宽度超过侧栏宽度，也向左扩展，保证右边缘始终留在画面内。
	column.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	column.add_theme_constant_override("separation", 8)
	root.add_child(column)
	_build_control_panel(column)
	_build_edit_panel(column)
	_refresh_controls()
	_refresh_tune_fields()
	_refresh_ball_fields()
	_refresh_character_fields()
	_refresh_team_fields()
	_on_lower_tab_changed(_lower_tabs.current_tab)


## 顶部调试栏：播放/场地控制与无限冷却、靶子、敌方失衡等调试开关。
func _build_top_bar(root: Control) -> void:
	var bar := PanelContainer.new()
	bar.name = "TopBar"
	bar.anchor_left = 0.0
	bar.anchor_right = 1.0
	bar.offset_left = 4.0
	bar.offset_right = -4.0
	bar.offset_top = 4.0
	bar.offset_bottom = 4.0 + TOP_BAR_HEIGHT
	root.add_child(bar)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 3)
	margin.add_theme_constant_override("margin_bottom", 3)
	bar.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	margin.add_child(row)

	_pause_button = _make_top_bar_button("暂停", _on_pause_pressed)
	row.add_child(_pause_button)
	_step_button = _make_top_bar_button("单步", _on_step_pressed)
	row.add_child(_step_button)
	_speed_button = _make_top_bar_button("速度 1x", _on_speed_pressed)
	row.add_child(_speed_button)
	_reset_button = _make_top_bar_button("重置（R）", _on_reset_pressed)
	row.add_child(_reset_button)
	_clear_cooldown_button = _make_top_bar_button("清空冷却", _on_clear_cooldown_pressed)
	row.add_child(_clear_cooldown_button)
	_layout_button = Button.new()
	_layout_button.text = "布置靶子"
	_layout_button.focus_mode = Control.FOCUS_NONE
	_layout_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_layout_button.add_theme_font_size_override("font_size", 11)
	_layout_button.toggle_mode = true
	_layout_button.toggled.connect(_on_layout_toggled)
	row.add_child(_layout_button)

	row.add_child(VSeparator.new())
	_infinite_cd_button = _make_checkbox("无限冷却", false, _on_infinite_cd_toggled)
	row.add_child(_infinite_cd_button)
	_enemy_check = _make_checkbox("敌方靶子", _enemy_enabled, _on_enemy_toggled)
	row.add_child(_enemy_check)
	_teammate_check = _make_checkbox("队友靶子", _teammate_enabled, _on_teammate_toggled)
	row.add_child(_teammate_check)
	row.add_child(VSeparator.new())
	_enemy_imbalance_check = _make_checkbox("敌方失衡", _enemy_imbalanced, _on_enemy_imbalance_toggled)
	row.add_child(_enemy_imbalance_check)


func _make_top_bar_button(text: String, callback: Callable) -> Button:
	var button := _make_button(text, callback)
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return button


## 创建可展开/收起的折叠分区：返回内容容器，点击标题切换显隐。
func _make_collapsible_section(parent: Control, title: String, expanded: bool) -> VBoxContainer:
	var header := Button.new()
	header.name = "CollapsibleHeader"
	header.focus_mode = Control.FOCUS_NONE
	header.toggle_mode = true
	header.flat = true
	header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_theme_font_size_override("font_size", 11)
	header.set_pressed_no_signal(expanded)
	header.text = _collapsible_section_title(title, expanded)
	parent.add_child(header)
	var body := VBoxContainer.new()
	body.name = "CollapsibleBody"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 3)
	body.visible = expanded
	parent.add_child(body)
	header.toggled.connect(func(pressed: bool) -> void:
		body.visible = pressed
		header.text = _collapsible_section_title(title, pressed))
	return body


func _collapsible_section_title(title: String, expanded: bool) -> String:
	return ("▼ " if expanded else "▶ ") + title


## 创建右侧独立面板并返回其内容容器；控制面板不纵向扩展，修改/信息面板占满剩余高度。
func _make_side_panel(parent: Control, panel_name: String, expand_vertical: bool) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.name = panel_name
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL if expand_vertical else Control.SIZE_SHRINK_BEGIN
	parent.add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 4)
	margin.add_child(box)
	return box


## 右侧控制面板：施放者与两个技能栏位选择，以及可展开收起的全局参数栏位。
func _build_control_panel(column: VBoxContainer) -> void:
	var box := _make_side_panel(column, "ControlPanel", false)

	# 施放者选择：换角色后用该角色的默认技能重建场地。
	var caster_row := HBoxContainer.new()
	box.add_child(caster_row)
	caster_row.add_child(_make_row_label("施放者"))
	_caster_option = OptionButton.new()
	_caster_option.focus_mode = Control.FOCUS_NONE
	_caster_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_caster_option.add_theme_font_size_override("font_size", 11)
	_fit_option_width(_caster_option)
	for character in _characters:
		_caster_option.add_item(_character_option_name(character))
	if not _characters.is_empty():
		_caster_option.select(_caster_index)
	_caster_option.item_selected.connect(_on_caster_selected)
	caster_row.add_child(_caster_option)

	# 两个技能栏位：任意技能可选，第 0 项为空栏位。
	_skill_selectors.clear()
	for slot in range(2):
		var row := HBoxContainer.new()
		box.add_child(row)
		row.add_child(_make_row_label("右键技能" if slot == 0 else "Shift 技能"))
		var option := OptionButton.new()
		option.focus_mode = Control.FOCUS_NONE
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		option.add_theme_font_size_override("font_size", 11)
		_fit_option_width(option)
		for skill in _skill_options:
			option.add_item("（空）" if skill == null else _skill_display_name(skill))
		option.select(_skill_option_index(_selected_skills[slot]))
		option.item_selected.connect(_on_skill_selected.bind(slot))
		row.add_child(option)
		var tune_button := Button.new()
		tune_button.text = "调数值"
		tune_button.focus_mode = Control.FOCUS_NONE
		tune_button.add_theme_font_size_override("font_size", 10)
		tune_button.custom_minimum_size = Vector2(50.0, 0.0)
		tune_button.pressed.connect(_on_tune_slot_pressed.bind(slot))
		row.add_child(tune_button)
		_skill_selectors.append(option)

	# 全局参数：收到一个可展开/收起的栏位里，即时作用于本场全部试验单位。
	var global_params := _make_collapsible_section(box, "全局参数", false)
	_base_attack_power_field = _add_combat_param_row(
		global_params, "攻击力基准", 0.0, 1000.0, 0.1, _base_attack_power,
		_on_base_attack_power_changed)
	_base_kick_speed_field = _add_combat_param_row(
		global_params, "基准击球球速", 0.0, 5000.0, 1.0, _base_kick_speed,
		_on_base_kick_speed_changed)
	_attack_influence_field = _add_combat_param_row(
		global_params, "攻击力球速影响", 0.0, 1.0, 0.1, _attack_power_speed_influence,
		_on_attack_influence_changed)
	_attack_influence_field.allow_greater = false
	_min_kick_speed_field = _add_combat_param_row(
		global_params, "最低球速", 0.0, 5000.0, 1.0, _min_kick_speed,
		_on_min_kick_speed_changed)
	_base_knockback_field = _add_combat_param_row(
		global_params, "基础击退参数", 0.0, 1000.0, 0.1, _base_knockback_strength,
		_on_base_knockback_changed)
	_knockback_decay_time_field = _add_combat_param_row(
		global_params, "击退衰减时间", 0.0, 5.0, 0.1, _knockback_decay_time,
		_on_knockback_decay_time_changed)
	_knockback_stop_speed_field = _add_combat_param_row(
		global_params, "击退停止速度", 0.0, 1000.0, 1.0, _knockback_stop_speed,
		_on_knockback_stop_speed_changed)


## 创建试验场统一的数值输入框：只接受数字，失焦提交，聚焦时暂停施放者键鼠输入。
func _make_number_field(
	min_value: float, max_value: float, step_value: float, initial_value: float,
	integer_only: bool = false, allow_greater: bool = false, allow_lesser: bool = false
) -> LabNumberField:
	var field := LabNumberField.new()
	field.min_value = min_value
	field.max_value = max_value
	field.step = step_value
	field.integer_only = integer_only
	field.allow_greater = allow_greater
	field.allow_lesser = allow_lesser
	field.custom_minimum_size = Vector2(120.0, 0.0)
	field.size_flags_horizontal = Control.SIZE_SHRINK_END
	field.add_theme_font_size_override("font_size", 10)
	field.value = initial_value
	field.focus_entered.connect(_on_text_input_focus_entered)
	field.focus_exited.connect(_on_text_input_focus_exited)
	return field


## 在控制面板追加一行战斗参数（标签 + 数值框）；返回值便于后续同步显示。
func _add_combat_param_row(
	box: VBoxContainer, label_text: String, min_value: float, max_value: float,
	step: float, initial_value: float, callback: Callable
) -> LabNumberField:
	var row := HBoxContainer.new()
	box.add_child(row)
	row.add_child(_make_row_label(label_text))
	var field := _make_number_field(
		min_value, max_value, step, initial_value, false, true)
	field.value_changed.connect(callback)
	row.add_child(field)
	return field


## 修改/信息面板：上方是“角色 / 队伍 / 数值 / 词条 / 简介 / 状态·记录”标签页；技能页另有调整栏位行。
## 下方是三张表的共用状态反馈，以及分别写入角色表、队伍表与技能表的保存按钮。
func _build_edit_panel(column: VBoxContainer) -> void:
	var box := _make_side_panel(column, "EditPanel", true)
	_edit_header = HBoxContainer.new()
	box.add_child(_edit_header)
	_edit_header.add_child(_make_row_label("调整栏位"))
	_tune_slot_option = OptionButton.new()
	_tune_slot_option.focus_mode = Control.FOCUS_NONE
	_tune_slot_option.add_theme_font_size_override("font_size", 11)
	_fit_option_width(_tune_slot_option)
	_tune_slot_option.add_item("右键技能")
	_tune_slot_option.add_item("Shift 技能")
	_tune_slot_option.select(_tune_slot)
	_tune_slot_option.item_selected.connect(_on_tune_slot_option_selected)
	_edit_header.add_child(_tune_slot_option)
	_tune_current_label = Label.new()
	_tune_current_label.add_theme_font_size_override("font_size", 11)
	_tune_current_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tune_current_label.clip_text = true
	_tune_current_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_edit_header.add_child(_tune_current_label)

	_lower_tabs = TabContainer.new()
	_lower_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lower_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_lower_tabs)

	var character_tab := VBoxContainer.new()
	character_tab.name = "CharacterTab"
	character_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	character_tab.size_flags_vertical = Control.SIZE_EXPAND_FILL
	character_tab.add_theme_constant_override("separation", 4)
	_lower_tabs.add_child(character_tab)
	_build_character_ui(character_tab)

	var team_tab := VBoxContainer.new()
	team_tab.name = "TeamTab"
	team_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	team_tab.size_flags_vertical = Control.SIZE_EXPAND_FILL
	team_tab.add_theme_constant_override("separation", 4)
	_lower_tabs.add_child(team_tab)
	_build_team_ui(team_tab)

	var tuning_tab := VBoxContainer.new()
	tuning_tab.name = "TuningTab"
	tuning_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tuning_tab.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tuning_tab.add_theme_constant_override("separation", 4)
	_lower_tabs.add_child(tuning_tab)
	_build_tuning_ui(tuning_tab)

	var ball_tab := VBoxContainer.new()
	ball_tab.name = "BallTab"
	ball_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ball_tab.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ball_tab.add_theme_constant_override("separation", 4)
	_lower_tabs.add_child(ball_tab)
	_build_ball_ui(ball_tab)

	var tags_tab := VBoxContainer.new()
	tags_tab.name = "TagsTab"
	tags_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tags_tab.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tags_tab.add_theme_constant_override("separation", 4)
	_lower_tabs.add_child(tags_tab)
	_build_tag_ui(tags_tab)

	var description_tab := VBoxContainer.new()
	description_tab.name = "DescriptionTab"
	description_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	description_tab.size_flags_vertical = Control.SIZE_EXPAND_FILL
	description_tab.add_theme_constant_override("separation", 4)
	_lower_tabs.add_child(description_tab)
	_build_description_ui(description_tab)

	var info_tab := VBoxContainer.new()
	info_tab.name = "InfoTab"
	info_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_tab.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info_tab.add_theme_constant_override("separation", 4)
	_lower_tabs.add_child(info_tab)
	_lower_tabs.set_tab_title(TAB_CHARACTER, "角色")
	_lower_tabs.set_tab_title(TAB_TEAM, "队伍")
	_lower_tabs.set_tab_title(TAB_TUNING, "数值")
	_lower_tabs.set_tab_title(TAB_BALL, "球")
	_lower_tabs.set_tab_title(TAB_TAGS, "词条")
	_lower_tabs.set_tab_title(TAB_DESCRIPTION, "简介")
	_lower_tabs.set_tab_title(TAB_INFO, "状态/记录")
	_lower_tabs.tab_changed.connect(_on_lower_tab_changed)

	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 10)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_tab.add_child(_status_label)

	var log_title := Label.new()
	log_title.text = "事件记录"
	log_title.add_theme_font_size_override("font_size", 11)
	info_tab.add_child(log_title)

	_log_scroll = ScrollContainer.new()
	_log_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_log_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_tab.add_child(_log_scroll)

	_log_label = Label.new()
	_log_label.add_theme_font_size_override("font_size", 10)
	_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_scroll.add_child(_log_label)

	_tune_status_label = Label.new()
	_tune_status_label.add_theme_font_size_override("font_size", 10)
	_tune_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_tune_status_label)
	var save_row := HBoxContainer.new()
	box.add_child(save_row)
	save_row.add_child(_make_button("保存到角色表", _on_save_character_table_pressed))
	save_row.add_child(_make_button("保存到队伍表", _on_save_team_table_pressed))
	save_row.add_child(_make_button("保存到技能表", _on_save_table_pressed))


## 角色页：分“基础信息 / 性格 / 属性”三个可折叠分区，编辑当前施放者对应角色模板。
func _build_character_ui(parent: VBoxContainer) -> void:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	_character_fields_box = VBoxContainer.new()
	_character_fields_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_character_fields_box.add_theme_constant_override("separation", 3)
	scroll.add_child(_character_fields_box)

	var info_box := _make_collapsible_section(_character_fields_box, "基础信息", true)
	_character_summary_label = Label.new()
	_character_summary_label.add_theme_font_size_override("font_size", 10)
	_character_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_character_summary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var character_header := HBoxContainer.new()
	info_box.add_child(character_header)
	character_header.add_child(_character_summary_label)
	var add_character_button := _make_button("新建角色", _on_add_character_pressed)
	add_character_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	add_character_button.add_theme_font_size_override("font_size", 10)
	character_header.add_child(add_character_button)

	_character_id_input = _make_id_line_edit(
		"输入角色 ID（字母、数字、下划线）", _on_character_id_submitted, _on_character_id_focus_exited)
	info_box.add_child(_make_labeled_row("ID", _character_id_input))
	_character_name_input = _make_character_line_edit("输入角色名", _on_character_name_changed)
	info_box.add_child(_make_labeled_row("名称", _character_name_input))
	_character_tag_input = _make_character_line_edit("输入职业分类", _on_character_tag_changed)
	info_box.add_child(_make_labeled_row("职业", _character_tag_input))
	_character_trait_effect_option = OptionButton.new()
	_character_trait_effect_option.add_theme_font_size_override("font_size", 10)
	for type in TraitConfig.get_all_effect_types():
		_character_trait_effect_option.add_item(TraitConfig.get_effect_type_name(type))
	_fit_option_width(_character_trait_effect_option)
	_character_trait_effect_option.item_selected.connect(_on_character_trait_effect_selected)
	info_box.add_child(_make_labeled_row("特质效果", _character_trait_effect_option))

	var description_label := Label.new()
	description_label.text = "描述"
	description_label.add_theme_font_size_override("font_size", 11)
	info_box.add_child(description_label)
	_character_description_input = TextEdit.new()
	_character_description_input.placeholder_text = "输入角色描述"
	_character_description_input.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_character_description_input.custom_minimum_size = Vector2(0.0, 96.0)
	_character_description_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_character_description_input.add_theme_font_size_override("font_size", 10)
	_character_description_input.text_changed.connect(_on_character_description_changed)
	_character_description_input.focus_entered.connect(_on_text_input_focus_entered)
	_character_description_input.focus_exited.connect(_on_text_input_focus_exited)
	info_box.add_child(_character_description_input)

	var personality_box := _make_collapsible_section(_character_fields_box, "性格", true)
	_build_character_personality_controls(personality_box)
	var attribute_box := _make_collapsible_section(_character_fields_box, "属性", true)
	_add_character_number_group(attribute_box, "属性")


func _add_character_number_group(parent: VBoxContainer, group_title: String) -> void:
	for info in CHARACTER_NUMBER_FIELDS:
		if String(info["group"]) == group_title:
			_add_character_number_row(parent, info)


## 性格五轴：每轴一行，统一为固定宽标签列、等长滑块列与固定宽数值列，拖动即时写入角色模板。
func _build_character_personality_controls(parent: VBoxContainer) -> void:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 3)
	parent.add_child(grid)
	for info in CHARACTER_NUMBER_FIELDS:
		if String(info["group"]) != "性格":
			continue
		var prop_name := String(info["property"])
		var axis_label := Label.new()
		axis_label.text = String(info["label"])
		axis_label.custom_minimum_size = Vector2(PERSONALITY_LABEL_WIDTH, 0.0)
		axis_label.add_theme_font_size_override("font_size", 10)
		grid.add_child(axis_label)

		var slider := HSlider.new()
		slider.min_value = float(info["min"])
		slider.max_value = float(info["max"])
		slider.step = float(info["step"])
		slider.value = 0.0
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.focus_mode = Control.FOCUS_NONE
		slider.scrollable = false
		slider.value_changed.connect(_on_character_personality_changed.bind(prop_name))
		grid.add_child(slider)

		var value_label := Label.new()
		value_label.text = _format_personality_value(0.0)
		value_label.custom_minimum_size = Vector2(PERSONALITY_VALUE_WIDTH, 0.0)
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value_label.add_theme_font_size_override("font_size", 10)
		grid.add_child(value_label)

		_character_personality_sliders[prop_name] = slider
		_character_personality_value_labels[prop_name] = value_label


func _format_personality_value(value: float) -> String:
	return ("+" if value >= 0.0 else "-") + ("%.1f" % absf(value))


func _on_character_personality_changed(value: float, prop_name: String) -> void:
	var value_label: Label = _character_personality_value_labels.get(prop_name)
	if value_label != null:
		value_label.text = _format_personality_value(value)
	_on_character_number_changed(value, prop_name)


## 角色页的单行文本输入框：与技能简介、词条共用“聚焦时暂停施放者输入”的焦点回调。
func _make_character_line_edit(placeholder: String, callback: Callable) -> LineEdit:
	var input := LineEdit.new()
	input.placeholder_text = placeholder
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.add_theme_font_size_override("font_size", 10)
	input.text_changed.connect(callback)
	input.focus_entered.connect(_on_text_input_focus_entered)
	input.focus_exited.connect(_on_text_input_focus_exited)
	return input


## ID 输入框：输入过程中不直接改共享资源，回车或失焦时才提交并校验，避免半截 id 把引用改坏。
func _make_id_line_edit(placeholder: String, submitted_callback: Callable, focus_exited_callback: Callable) -> LineEdit:
	var input := LineEdit.new()
	input.placeholder_text = placeholder
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.add_theme_font_size_override("font_size", 10)
	input.text_submitted.connect(submitted_callback)
	input.focus_entered.connect(_on_text_input_focus_entered)
	input.focus_exited.connect(focus_exited_callback)
	input.focus_exited.connect(_on_text_input_focus_exited)
	return input


func _make_labeled_row(text: String, control: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", 10)
	row.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	return row


func _add_character_number_row(parent: VBoxContainer, info: Dictionary) -> void:
	var prop_name := String(info["property"])
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = String(info["label"])
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", 10)
	row.add_child(label)
	var step_value := float(info["step"])
	var field := _make_number_field(
		float(info["min"]), float(info["max"]), step_value, 0.0,
		is_equal_approx(step_value, 1.0))
	field.value_changed.connect(_on_character_number_changed.bind(prop_name))
	row.add_child(field)
	_character_fields[prop_name] = field


## 切换标签时只在技能编辑页显示“调整栏位”；角色、队伍与状态/记录页不显示。
func _on_lower_tab_changed(tab: int) -> void:
	if _edit_header != null:
		_edit_header.visible = (
			tab == TAB_TUNING or tab == TAB_TAGS or tab == TAB_DESCRIPTION
		)


## 队伍页：选择并修改预设队伍，或新建一支预设队伍。
## 队伍成员只保存角色 id，显示名按当前角色模板实时解析，因此角色改名不会让队伍丢失成员。
func _build_team_ui(parent: VBoxContainer) -> void:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 3)
	scroll.add_child(box)

	var select_row := HBoxContainer.new()
	box.add_child(select_row)
	select_row.add_child(_make_row_label("队伍"))
	_team_option = OptionButton.new()
	_team_option.focus_mode = Control.FOCUS_NONE
	_team_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_team_option.add_theme_font_size_override("font_size", 11)
	_fit_option_width(_team_option)
	for team in _teams:
		_team_option.add_item(_team_display_name(team))
	if not _teams.is_empty():
		_team_option.select(_current_team_index)
	_team_option.item_selected.connect(_on_team_selected)
	select_row.add_child(_team_option)
	var add_team_button := _make_button("新建队伍", _on_add_team_pressed)
	add_team_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	add_team_button.add_theme_font_size_override("font_size", 10)
	select_row.add_child(add_team_button)

	_team_summary_label = Label.new()
	_team_summary_label.add_theme_font_size_override("font_size", 10)
	_team_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_team_summary_label)

	_team_id_input = _make_id_line_edit(
		"输入队伍 ID（字母、数字、下划线）", _on_team_id_submitted, _on_team_id_focus_exited)
	box.add_child(_make_labeled_row("ID", _team_id_input))
	_team_name_input = _make_character_line_edit("输入队伍名", _on_team_name_changed)
	box.add_child(_make_labeled_row("名称", _team_name_input))

	_team_slot_options.clear()
	for slot in range(TEAM_SLOT_COUNT):
		var row := HBoxContainer.new()
		box.add_child(row)
		var label := Label.new()
		label.text = TEAM_SLOT_LABELS[slot]
		label.custom_minimum_size = Vector2(58.0, 0.0)
		label.add_theme_font_size_override("font_size", 10)
		row.add_child(label)
		var option := OptionButton.new()
		option.focus_mode = Control.FOCUS_NONE
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		option.add_theme_font_size_override("font_size", 10)
		_fit_option_width(option)
		option.item_selected.connect(_on_team_slot_selected.bind(slot))
		row.add_child(option)
		_team_slot_options.append(option)

	_team_members_label = Label.new()
	_team_members_label.add_theme_font_size_override("font_size", 10)
	_team_members_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_team_members_label)


func _team_display_name(team: TeamPreset) -> String:
	if team == null:
		return ""
	var code := String(team.id)
	var display := team.display_name if not team.display_name.is_empty() else ""
	if display.is_empty():
		return code
	if code.is_empty() or display == code:
		return display
	return "%s · %s" % [display, code]


func _get_current_team() -> TeamPreset:
	if _current_team_index < 0 or _current_team_index >= _teams.size():
		return null
	return _teams[_current_team_index]


## 成员显示名按角色 id 查当前角色模板；找不到时保留原 id 的提示，不静默换成别的角色。
func _team_member_name(character_id: StringName) -> String:
	if character_id == &"":
		return "（空）"
	var character := _find_character(character_id)
	if character == null:
		return "（未找到：%s）" % String(character_id)
	return _character_option_name(character)


func _mark_team_dirty(team: TeamPreset) -> void:
	_team_dirty = true
	if team != null and not _dirty_teams.has(team):
		_dirty_teams.append(team)


func _refresh_team_summary() -> void:
	if _team_summary_label == null:
		return
	var team := _get_current_team()
	if team == null:
		_team_summary_label.text = "当前没有可编辑的队伍。"
		if _team_members_label != null:
			_team_members_label.text = ""
		return
	_team_summary_label.text = "当前：%s" % _team_display_name(team)
	if _team_members_label != null:
		var names := PackedStringArray()
		for slot in range(TEAM_SLOT_COUNT):
			var character_id: StringName = team.character_ids[slot] if slot < team.character_ids.size() else &""
			names.append(_team_member_name(character_id))
		_team_members_label.text = "成员：" + "、".join(names)


## 重建三个槽位的角色下拉并保留各槽位已选角色 id；角色改名或新增角色后也调用这里刷新显示。
## 选择位置始终按 id 找回，不按名字查找。
func _refresh_team_slot_options() -> void:
	if _team_slot_options.is_empty():
		return
	var team := _get_current_team()
	_syncing_ui = true
	for slot in range(_team_slot_options.size()):
		var option := _team_slot_options[slot]
		option.clear()
		var selected_id: StringName = &""
		if team != null and slot < team.character_ids.size():
			selected_id = team.character_ids[slot]
		for character in _characters:
			option.add_item(_character_option_name(character))
		var selected_index := -1
		for index in range(_characters.size()):
			if _characters[index].id == selected_id:
				selected_index = index
				break
		if selected_index < 0:
			# 保留空 id 或未知 id 的提示项，避免打开队伍时静默改掉成员。
			var missing_text := "（空）" if selected_id == &"" else "（未找到：%s）" % String(selected_id)
			option.add_item(missing_text)
			selected_index = option.item_count - 1
		if option.item_count > 0:
			option.select(selected_index)
	_syncing_ui = false


## 把当前队伍的名字与成员填入队伍页；成员名字按当前角色模板实时解析。
func _refresh_team_fields() -> void:
	if _team_slot_options.is_empty():
		return
	var team := _get_current_team()
	_syncing_ui = true
	_team_name_input.text = team.display_name if team != null else ""
	_team_id_input.text = String(team.id) if team != null else ""
	_syncing_ui = false
	_refresh_team_slot_options()
	_refresh_team_summary()


## 校验 id 的文本格式；返回空字符串表示通过，否则返回给用户看的原因。
func _is_valid_entity_id(candidate: String) -> bool:
	var pattern := RegEx.new()
	pattern.compile("^[\\p{L}_][\\p{L}\\p{N}_]*$")
	return pattern.search(candidate) != null


func _validate_entity_id_text(candidate: String, kind_label: String) -> String:
	if candidate.is_empty():
		return "%s ID 不能为空。" % kind_label
	if candidate.length() > 48:
		return "%s ID 不能超过 48 个字符。" % kind_label
	if not _is_valid_entity_id(candidate):
		return "%s ID 只能由字母（中文也行）、数字和下划线组成，且不能以数字开头。" % kind_label
	return ""


func _character_id_conflict(candidate: String, ignore_character: CharacterTemplate) -> bool:
	var lowered := candidate.to_lower()
	for character in _characters:
		if character == null or character == ignore_character:
			continue
		if String(character.id).to_lower() == lowered:
			return true
	return false


func _team_id_conflict(candidate: String, ignore_team: TeamPreset) -> bool:
	var lowered := candidate.to_lower()
	for team in _teams:
		if team == null or team == ignore_team:
			continue
		if String(team.id).to_lower() == lowered:
			return true
	return false


func _validate_character_id(candidate: String, ignore_character: CharacterTemplate) -> String:
	var problem := _validate_entity_id_text(candidate, "角色")
	if problem.is_empty() and _character_id_conflict(candidate, ignore_character):
		problem = "角色 ID「%s」已被其他角色占用。" % candidate
	return problem


func _validate_team_id(candidate: String, ignore_team: TeamPreset) -> String:
	var problem := _validate_entity_id_text(candidate, "队伍")
	if problem.is_empty() and _team_id_conflict(candidate, ignore_team):
		problem = "队伍 ID「%s」已被其他队伍占用。" % candidate
	return problem


## 按名称给出 id 建议：英文转小写、空白与标点转下划线；中文名保留中文。重复时追加序号。
func _suggest_id_from_name(name_text: String, kind: String) -> String:
	var slug := name_text.strip_edges().to_lower()
	var invalid := RegEx.new()
	invalid.compile("[^\\p{L}\\p{N}_]+")
	slug = invalid.sub(slug, "_", true)
	var repeated := RegEx.new()
	repeated.compile("_+")
	slug = repeated.sub(slug, "_", true).trim_prefix("_").trim_suffix("_")
	if slug.is_empty() or slug.length() > 48 or not _is_valid_entity_id(slug):
		return ""
	var candidate := slug
	var suffix := 2
	while _entity_id_in_use(candidate, kind):
		candidate = "%s_%d" % [slug, suffix]
		suffix += 1
	return candidate


func _entity_id_in_use(candidate: String, kind: String) -> bool:
	if kind == "character":
		return _character_id_conflict(candidate, null)
	return _team_id_conflict(candidate, null)


func _on_team_id_submitted(_new_text: String) -> void:
	_apply_team_id_input()


func _on_team_id_focus_exited() -> void:
	_apply_team_id_input()


## 队伍 id 改名：只改当前队伍资源的 id；队伍文件路径与赛事种子按资源路径认队，不受影响。
func _apply_team_id_input() -> void:
	if _syncing_ui or _team_id_input == null:
		return
	var team := _get_current_team()
	if team == null:
		return
	var old_id := team.id
	var candidate := _team_id_input.text.strip_edges()
	if candidate == String(old_id):
		_team_id_input.text = String(old_id)
		return
	var problem := _validate_team_id(candidate, team)
	if not problem.is_empty():
		_team_id_input.text = String(old_id)
		_tune_notice = "队伍 ID 未修改：%s" % problem
		_refresh_tuning_status()
		return
	team.id = StringName(candidate)
	_mark_team_dirty(team)
	_team_id_input.text = candidate
	if _team_option != null and _current_team_index >= 0 and _current_team_index < _team_option.item_count:
		_team_option.set_item_text(_current_team_index, _team_display_name(team))
	_refresh_team_summary()
	_tune_notice = "已应用：队伍 ID %s → %s（成员不变；保存到队伍表后生效）" % [String(old_id), candidate]
	_refresh_tuning_status()
	_append_event("队伍 ID 改名：%s → %s" % [String(old_id), candidate])


func _on_team_selected(index: int) -> void:
	if _syncing_ui or index < 0 or index >= _teams.size():
		return
	_commit_pending_id_inputs()
	_current_team_index = index
	_refresh_team_fields()


func _on_team_name_changed(new_text: String) -> void:
	if _syncing_ui:
		return
	var team := _get_current_team()
	if team == null:
		return
	team.display_name = new_text
	_mark_team_dirty(team)
	if _team_option != null and _current_team_index >= 0 and _current_team_index < _team_option.item_count:
		_team_option.set_item_text(_current_team_index, _team_display_name(team))
	_refresh_team_summary()
	_tune_notice = "已应用：队伍名 = %s" % (new_text if not new_text.is_empty() else "（空）")
	_refresh_tuning_status()


func _on_team_slot_selected(index: int, slot: int) -> void:
	if _syncing_ui or slot < 0 or slot >= TEAM_SLOT_COUNT:
		return
	var team := _get_current_team()
	if team == null:
		return
	if index < 0 or index >= _characters.size():
		# “未找到”的提示项不是可选成员；恢复为按当前 id 重建的显示。
		_refresh_team_slot_options()
		return
	var new_id := _characters[index].id
	while team.character_ids.size() <= slot:
		team.character_ids.append(&"")
	team.character_ids[slot] = new_id
	_mark_team_dirty(team)
	_refresh_team_summary()
	_tune_notice = "已应用：%s 的%s = %s" % [
		_team_display_name(team), TEAM_SLOT_LABELS[slot], _team_member_name(new_id)]
	_refresh_tuning_status()


func _team_path_in_use(path: String) -> bool:
	for team in _teams:
		if team != null and team.resource_path == path:
			return true
	return false


func _is_ascii_snake_id(text: String) -> bool:
	var pattern := RegEx.new()
	pattern.compile("^[a-z][a-z0-9_]*$")
	return pattern.search(text) != null


## 队伍资源文件名只是存储位置，不随 id 后续改名而迁移；新队伍优先用 team_<id>.tres，中文等 id 用安全文件名。
func _make_new_team_file_path(team_id: StringName) -> String:
	var slug := String(team_id)
	if _is_ascii_snake_id(slug):
		var candidate := "%s/team_%s.tres" % [TEAMS_DIR, slug]
		if not FileAccess.file_exists(candidate) and not _team_path_in_use(candidate):
			return candidate
	var suffix := 1
	while true:
		var fallback := "%s/team_custom_%d.tres" % [TEAMS_DIR, suffix]
		if not FileAccess.file_exists(fallback) and not _team_path_in_use(fallback):
			return fallback
		suffix += 1
	return ""


## 点击“新建队伍”：先填名称与 id 的小表单，通过校验后才写入队伍文件。
func _on_add_team_pressed() -> void:
	_commit_pending_id_inputs()
	_open_new_item_dialog("team")


## 用表单给出的名称与 id 创建预设队伍：当前施放者先填入三个槽位，写入独立队伍文件并追加到队伍表后选中。
func _create_team(new_id: StringName, new_name: String) -> void:
	var member_id := _caster_id
	if member_id == &"" and not _characters.is_empty():
		member_id = _characters[0].id
	var team := TeamPreset.new()
	team.id = new_id
	team.display_name = new_name
	team.character_ids.assign([member_id, member_id, member_id])
	var path := _make_new_team_file_path(new_id)
	var error := ResourceSaver.save(team, path)
	if error != OK:
		_tune_notice = "新建队伍失败：队伍文件未能写入（错误码 %d）" % error
		_refresh_tuning_status()
		return
	# 重新读取刚写入的文件，确保放进队伍表的是带资源路径的独立 TeamPreset。
	var saved_team := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as TeamPreset
	if saved_team == null:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		_tune_notice = "新建队伍失败：无法读取新的队伍文件"
		_refresh_tuning_status()
		return
	TEAM_TABLE.teams.append(saved_team)
	var save_problem := ""
	if _character_id_changed:
		save_problem = _save_character_and_team_tables()
	else:
		save_problem = _save_team_state()
	if not save_problem.is_empty():
		TEAM_TABLE.teams.erase(saved_team)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		_tune_notice = "新建队伍失败：%s" % save_problem
		_refresh_tuning_status()
		return
	_teams.append(saved_team)
	_current_team_index = _teams.size() - 1
	_syncing_ui = true
	if _team_option != null:
		_team_option.add_item(_team_display_name(saved_team))
		_team_option.select(_current_team_index)
	_syncing_ui = false
	_refresh_team_fields()
	_tune_notice = "已新建并保存队伍：%s（三个槽位均为 %s）" % [
		_team_display_name(saved_team), _team_member_name(member_id)]
	_refresh_tuning_status()
	_append_event("新建队伍：%s（成员 %s ×3）" % [_team_display_name(saved_team), _team_member_name(member_id)])


## 数值页：滚动列出当前调整栏位技能的全部数值 / 布尔导出参数。
func _build_tuning_ui(parent: VBoxContainer) -> void:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	_tune_fields_box = VBoxContainer.new()
	_tune_fields_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tune_fields_box.add_theme_constant_override("separation", 3)
	scroll.add_child(_tune_fields_box)


## 球页：滚动列出球的半径、球速与拖尾外观参数，底部单独放“保存到球场景”按钮。
func _build_ball_ui(parent: VBoxContainer) -> void:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	_ball_fields_box = VBoxContainer.new()
	_ball_fields_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ball_fields_box.add_theme_constant_override("separation", 3)
	scroll.add_child(_ball_fields_box)
	var save_button := Button.new()
	save_button.text = "保存到球场景"
	save_button.focus_mode = Control.FOCUS_NONE
	save_button.add_theme_font_size_override("font_size", 10)
	save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_button.pressed.connect(_on_save_ball_pressed)
	parent.add_child(save_button)


## 从 Unit 脚本默认值读取试验场战斗参数初始值；只在本场试验场使用。
func _load_combat_values() -> void:
	var probe := Unit.new()
	if probe == null:
		return
	_base_attack_power = probe.base_attack_power
	_base_kick_speed = probe.base_kick_speed
	_attack_power_speed_influence = probe.attack_power_speed_influence
	_min_kick_speed = probe.min_kick_speed
	_base_knockback_strength = probe.base_knockback_strength
	_knockback_decay_time = probe.knockback_decay_time
	_knockback_stop_speed = probe.knockback_stop_speed
	probe.free()


## 把当前战斗参数应用到本场全部试验单位（施放者、敌人与队友靶子）。
func _apply_combat_values() -> void:
	if _pitch == null or not is_instance_valid(_pitch):
		return
	for unit in _pitch.get_skill_lab_units():
		if unit == null or not is_instance_valid(unit):
			continue
		unit.base_attack_power = _base_attack_power
		unit.base_kick_speed = _base_kick_speed
		unit.attack_power_speed_influence = _attack_power_speed_influence
		unit.min_kick_speed = _min_kick_speed
		unit.base_knockback_strength = _base_knockback_strength
		unit.knockback_decay_time = _knockback_decay_time
		unit.knockback_stop_speed = _knockback_stop_speed


func _on_base_attack_power_changed(value: float) -> void:
	if _syncing_ui:
		return
	_base_attack_power = value
	_apply_combat_values()
	_tune_notice = "已应用：攻击力基准 = %s（仅本次技能试验场）" % _format_seconds(value)
	_refresh_tuning_status()


func _on_base_kick_speed_changed(value: float) -> void:
	if _syncing_ui:
		return
	_base_kick_speed = value
	_apply_combat_values()
	_tune_notice = "已应用：基准击球球速 = %s（仅本次技能试验场）" % _format_seconds(value)
	_refresh_tuning_status()


func _on_min_kick_speed_changed(value: float) -> void:
	if _syncing_ui:
		return
	_min_kick_speed = value
	_apply_combat_values()
	_tune_notice = "已应用：最低球速 = %s（仅本次技能试验场）" % _format_seconds(value)
	_refresh_tuning_status()


func _on_attack_influence_changed(value: float) -> void:
	if _syncing_ui:
		return
	_attack_power_speed_influence = value
	_apply_combat_values()
	_tune_notice = "已应用：攻击力球速影响 = %s（仅本次技能试验场）" % _format_seconds(value)
	_refresh_tuning_status()


func _on_base_knockback_changed(value: float) -> void:
	if _syncing_ui:
		return
	_base_knockback_strength = value
	_apply_combat_values()
	_tune_notice = "已应用：基础击退参数 = %s（仅本次技能试验场）" % _format_seconds(value)
	_refresh_tuning_status()


func _on_knockback_decay_time_changed(value: float) -> void:
	if _syncing_ui:
		return
	_knockback_decay_time = value
	_apply_combat_values()
	_tune_notice = "已应用：击退衰减时间 = %s（仅本次技能试验场）" % _format_seconds(value)
	_refresh_tuning_status()


func _on_knockback_stop_speed_changed(value: float) -> void:
	if _syncing_ui:
		return
	_knockback_stop_speed = value
	_apply_combat_values()
	_tune_notice = "已应用：击退停止速度 = %s（仅本次技能试验场）" % _format_seconds(value)
	_refresh_tuning_status()


## 从球场景实例读取全部可调字段的初始值；不修改场景文件。
func _load_ball_values() -> void:
	_ball_values.clear()
	var probe := BALL_SCENE.instantiate()
	if probe == null:
		return
	for info in BALL_TUNE_FIELDS:
		var prop_name := String(info["property"])
		_ball_values[prop_name] = probe.get(prop_name)
	probe.free()


## 把当前球参数应用到试验场的球；场地重建后也调用，保证未保存的调整继续生效。
func _apply_ball_values() -> void:
	if _pitch == null or not is_instance_valid(_pitch) or _pitch.ball == null:
		return
	for prop_name in _ball_values.keys():
		_pitch.ball.set(prop_name, _ball_values[prop_name])


## 重建球参数页字段，并按分组标题列出。
func _refresh_ball_fields() -> void:
	if _ball_fields_box == null:
		return
	for child in _ball_fields_box.get_children():
		_ball_fields_box.remove_child(child)
		child.queue_free()
	_syncing_ui = true
	var shown_groups := {}
	for info in BALL_TUNE_FIELDS:
		var group_title := String(info.get("group", ""))
		if not group_title.is_empty() and not shown_groups.has(group_title):
			shown_groups[group_title] = true
			var group_label := Label.new()
			group_label.text = group_title
			group_label.add_theme_font_size_override("font_size", 11)
			_ball_fields_box.add_child(group_label)
		_add_ball_field_row(info)
	_syncing_ui = false
	_refresh_tuning_status()


func _add_ball_field_row(info: Dictionary) -> void:
	var prop_name := String(info["property"])
	var prop_type := int(info["type"])
	var current: Variant = _ball_values.get(prop_name)
	var row := HBoxContainer.new()
	_ball_fields_box.add_child(row)
	var label := Label.new()
	label.text = String(info["label"])
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", 10)
	row.add_child(label)
	if prop_type == TYPE_BOOL:
		var checkbox := CheckBox.new()
		checkbox.focus_mode = Control.FOCUS_NONE
		checkbox.button_pressed = bool(current)
		checkbox.toggled.connect(_on_ball_bool_changed.bind(prop_name))
		row.add_child(checkbox)
		return
	if prop_type == TYPE_COLOR:
		var picker := ColorPickerButton.new()
		picker.focus_mode = Control.FOCUS_NONE
		picker.custom_minimum_size = Vector2(72.0, 0.0)
		picker.color = current if current is Color else Color.WHITE
		picker.color_changed.connect(_on_ball_color_changed.bind(prop_name))
		row.add_child(picker)
		return
	var initial_value := float(current) if current is float or current is int else 0.0
	var field := _make_number_field(
		float(info.get("min", 0.0)), float(info.get("max", 1000000.0)),
		float(info.get("step", 0.1)), initial_value, false, true)
	field.value_changed.connect(_on_ball_value_changed.bind(prop_name))
	row.add_child(field)


func _on_ball_value_changed(value: float, prop_name: String) -> void:
	if _syncing_ui:
		return
	_set_ball_value(prop_name, value)


func _on_ball_bool_changed(pressed: bool, prop_name: String) -> void:
	if _syncing_ui:
		return
	_set_ball_value(prop_name, pressed)


func _on_ball_color_changed(color: Color, prop_name: String) -> void:
	if _syncing_ui:
		return
	_set_ball_value(prop_name, color)


## 写入一项球参数：更新内存值、立即应用到试验场的球，并标记球场景未保存。
func _set_ball_value(prop_name: String, new_value: Variant) -> void:
	_ball_values[prop_name] = new_value
	if _pitch != null and is_instance_valid(_pitch) and _pitch.ball != null:
		_pitch.ball.set(prop_name, new_value)
	_ball_dirty = true
	_tune_notice = "已应用：球.%s = %s（立即生效）" % [prop_name, str(new_value)]
	_refresh_tuning_status()


## 保存入口：把当前球参数写回球场景，正式比赛与新场地使用这些数值；不弹确认。
func _on_save_ball_pressed() -> void:
	var error := _save_ball_scene()
	if error != OK:
		_tune_notice = "保存失败：球场景文件未能写入（错误码 %d）" % error
		_refresh_tuning_status()
		return
	_ball_dirty = false
	_tune_notice = "已保存到球场景：%s（正式比赛使用这些球参数）" % BALL_SCENE_PATH
	_refresh_tuning_status()
	_append_event("已保存球场景：%s" % BALL_SCENE_PATH)


## 用新的球场景实例套用当前球参数后打包写回 ball.tscn；试验场中球的运行时位置与速度不写入场景。
func _save_ball_scene() -> Error:
	var probe := BALL_SCENE.instantiate()
	if probe == null:
		return ERR_CANT_CREATE
	for info in BALL_TUNE_FIELDS:
		var prop_name := String(info["property"])
		if _ball_values.has(prop_name):
			probe.set(prop_name, _ball_values[prop_name])
	var packed := PackedScene.new()
	var pack_error := packed.pack(probe)
	probe.free()
	if pack_error != OK:
		return pack_error
	return ResourceSaver.save(packed, BALL_SCENE_PATH)


## 词条页：滚动列出当前调整栏位技能的可编辑词条行，底部单独放“添加词条”按钮。
func _build_tag_ui(parent: VBoxContainer) -> void:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	_tag_rows_box = VBoxContainer.new()
	_tag_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tag_rows_box.add_theme_constant_override("separation", 3)
	scroll.add_child(_tag_rows_box)
	var add_button := Button.new()
	add_button.text = "添加词条"
	add_button.focus_mode = Control.FOCUS_NONE
	add_button.add_theme_font_size_override("font_size", 10)
	add_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_button.pressed.connect(_on_add_tag_pressed)
	parent.add_child(add_button)


## 简介页：多行文本框直接编辑当前技能的 description，输入即写入共享技能资源。
func _build_description_ui(parent: VBoxContainer) -> void:
	_description_input = TextEdit.new()
	_description_input.placeholder_text = "输入技能简介"
	_description_input.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_description_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_description_input.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_description_input.add_theme_font_size_override("font_size", 10)
	_description_input.text_changed.connect(_on_description_text_changed)
	_description_input.focus_entered.connect(_on_text_input_focus_entered)
	_description_input.focus_exited.connect(_on_text_input_focus_exited)
	parent.add_child(_description_input)


func _get_tune_skill() -> Skill:
	return _selected_skills[_tune_slot]


## 可调参数的界面显示名：只取中文名（不附说明）；优先读取技能/嵌套资源脚本里的 PARAM_LABELS，
## 再回退到全局显示名表，最后回退英文原名；嵌套字段“资源.字段”按最后一段查。
func _tune_param_label(prop_name: String, source: Object = null) -> String:
	var field_name := prop_name.get_slice(".", prop_name.get_slice_count(".") - 1)
	var source_label := ""
	if source is Skill:
		source_label = (source as Skill).get_param_label(field_name)
	else:
		source_label = Skill.get_resource_param_label(source, field_name)
	if not source_label.is_empty():
		return source_label
	return String(TUNE_PARAM_LABELS.get(field_name, field_name))


## 列出某技能的数值 / 布尔导出参数（@export 的脚本变量，跳过名字、词条等非数值字段）；
## 资源型导出参数（如共享的史莱姆召唤物配置）把其数值 / 布尔字段展开为“属性名.字段名”。
func _editable_properties(skill: Skill) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var base_defs: Array[Dictionary] = []
	var subclass_defs: Array[Dictionary] = []
	for entry in skill.get_property_list():
		var usage := int(entry.get("usage", 0))
		if (usage & PROPERTY_USAGE_SCRIPT_VARIABLE) == 0 or (usage & PROPERTY_USAGE_EDITOR) == 0:
			continue
		var prop_type := int(entry.get("type", TYPE_NIL))
		var prop_name := String(entry.get("name", ""))
		if prop_name.is_empty():
			continue
		if prop_type == TYPE_FLOAT or prop_type == TYPE_INT or prop_type == TYPE_BOOL:
			if prop_name == "cooldown" or prop_name == "base_damage" \
					or prop_name == "damage_multiplier" or prop_name == "knockback_multiplier":
				base_defs.append({
					"name": prop_name, "type": prop_type,
					"label": _tune_param_label(prop_name, skill), "common": true})
			else:
				subclass_defs.append({
					"name": prop_name, "type": prop_type,
					"label": _tune_param_label(prop_name, skill), "common": false})
			continue
		if prop_type != TYPE_OBJECT:
			continue
		var nested := skill.get(prop_name) as Resource
		if nested == null:
			continue
		var nested_name := String(nested.resource_name)
		var nested_group := nested_name if not nested_name.is_empty() else prop_name
		for subentry in nested.get_property_list():
			var sub_usage := int(subentry.get("usage", 0))
			if (
				(sub_usage & PROPERTY_USAGE_SCRIPT_VARIABLE) == 0
				or (sub_usage & PROPERTY_USAGE_EDITOR) == 0
			):
				continue
			var sub_type := int(subentry.get("type", TYPE_NIL))
			if sub_type != TYPE_FLOAT and sub_type != TYPE_INT and sub_type != TYPE_BOOL:
				continue
			var sub_name := String(subentry.get("name", ""))
			if sub_name.is_empty():
				continue
			subclass_defs.append({
				"name": "%s.%s" % [prop_name, sub_name],
				"type": sub_type,
				"label": _tune_param_label(sub_name, nested),
				"group": nested_group,
				"common": false,
			})
	result.append_array(base_defs)
	result.append_array(subclass_defs)
	return result


## 重建数值页字段列表：只显示当前栏位实际装备的技能；通用数值与技能特有参数各收入一个折叠栏，
## 末尾再提供一个可折叠的技能介绍输入区。
func _refresh_tune_fields() -> void:
	if _tune_fields_box == null:
		return
	_restore_player_input()
	for child in _tune_fields_box.get_children():
		_tune_fields_box.remove_child(child)
		child.queue_free()
	_tune_description_input = null
	_tag_inputs.clear()
	if _tag_rows_box != null:
		for child in _tag_rows_box.get_children():
			_tag_rows_box.remove_child(child)
			child.queue_free()
	var skill := _get_tune_skill()
	if skill == null:
		_tune_current_label.text = "当前栏位：空"
		_tune_status_label.text = ""
		_syncing_ui = true
		if _description_input != null:
			_description_input.text = ""
		_syncing_ui = false
		return
	_tune_current_label.text = "当前：%s · %s" % [_skill_display_name(skill), _slot_label(_tune_slot)]
	var skill_id := String(skill.id)
	var defs: Array = _prop_defs.get(skill_id, _editable_properties(skill))
	if not _prop_defs.has(skill_id):
		_prop_defs[skill_id] = defs
	var defs_by_name := {}
	for info in defs:
		defs_by_name[String(info["name"])] = info

	# 属性列表里导出变量先于基类变量出现；先记下每个参数所属的导出分组，供技能特有参数分组显示。
	var group_by_prop := {}
	var current_group := ""
	for entry in skill.get_property_list():
		var usage := int(entry.get("usage", 0))
		if (usage & (PROPERTY_USAGE_CATEGORY | PROPERTY_USAGE_GROUP)) != 0:
			current_group = String(entry.get("name", ""))
			continue
		var prop_name := String(entry.get("name", ""))
		if defs_by_name.has(prop_name):
			group_by_prop[prop_name] = current_group
	_syncing_ui = true
	var common_box := _make_collapsible_section(_tune_fields_box, "通用数值", true)
	var specific_box := _make_collapsible_section(_tune_fields_box, "技能特有", true)
	var shown_groups := {}
	for info in defs:
		var prop_name := String(info["name"])
		if bool(info.get("common", false)):
			_add_tune_field_row(skill, info, common_box)
			continue
		var group_title := String(group_by_prop.get(prop_name, String(info.get("group", ""))))
		if not group_title.is_empty() and not shown_groups.has(group_title):
			shown_groups[group_title] = true
			var group_label := Label.new()
			group_label.text = group_title
			group_label.add_theme_font_size_override("font_size", 11)
			specific_box.add_child(group_label)
		_add_tune_field_row(skill, info, specific_box)
	_build_tune_description_section(skill)
	for tag in skill.tags:
		_append_tag_row(skill, String(tag))
	if _description_input != null:
		_description_input.text = skill.description
	_syncing_ui = false
	_refresh_tuning_status()


## 数值页的“技能介绍”折叠栏：多行文本框即时写入当前技能 description，与“简介”页同步。
func _build_tune_description_section(skill: Skill) -> void:
	var description_box := _make_collapsible_section(_tune_fields_box, "技能介绍", true)
	var input := TextEdit.new()
	input.placeholder_text = "输入技能介绍"
	input.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	input.custom_minimum_size = Vector2(0.0, 72.0)
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.add_theme_font_size_override("font_size", 10)
	input.text = skill.description
	input.text_changed.connect(_on_tune_description_text_changed)
	input.focus_entered.connect(_on_text_input_focus_entered)
	input.focus_exited.connect(_on_text_input_focus_exited)
	description_box.add_child(input)
	_tune_description_input = input


func _add_tune_field_row(skill: Skill, info: Dictionary, parent: Control) -> void:
	var prop_name := String(info["name"])
	var prop_type := int(info["type"])
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = String(info.get("label", _tune_param_label(prop_name, skill)))
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", 10)
	row.add_child(label)
	if prop_type == TYPE_BOOL:
		var checkbox := CheckBox.new()
		checkbox.focus_mode = Control.FOCUS_NONE
		checkbox.button_pressed = bool(_get_tune_value(skill, prop_name))
		checkbox.toggled.connect(_on_tune_bool_changed.bind(prop_name, skill.id))
		row.add_child(checkbox)
		return
	# 输入时就提交，不用回车或点别处；否则改完直接去放技能仍会用旧值。
	var is_integer := prop_type == TYPE_INT
	var field := _make_number_field(
		-1000000.0, 1000000.0, 1.0 if is_integer else 0.1,
		float(_get_tune_value(skill, prop_name)), is_integer, true, true)
	field.value_changed.connect(_on_tune_value_changed.bind(prop_name, prop_type, skill.id))
	row.add_child(field)


func _append_tag_row(skill: Skill, text: String) -> LineEdit:
	var row := HBoxContainer.new()
	_tag_rows_box.add_child(row)
	var input := LineEdit.new()
	input.text = text
	input.placeholder_text = "输入词条"
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.add_theme_font_size_override("font_size", 10)
	input.text_changed.connect(_on_tag_text_changed.bind(skill.id))
	input.focus_entered.connect(_on_text_input_focus_entered)
	input.focus_exited.connect(_on_text_input_focus_exited)
	row.add_child(input)
	var remove_button := Button.new()
	remove_button.text = "删除"
	remove_button.focus_mode = Control.FOCUS_NONE
	remove_button.add_theme_font_size_override("font_size", 10)
	remove_button.custom_minimum_size = Vector2(42.0, 0.0)
	remove_button.pressed.connect(_on_remove_tag_pressed.bind(input, skill.id))
	row.add_child(remove_button)
	_tag_inputs.append(input)
	return input


## 编辑文本或数值输入框时暂停施放者的键鼠输入，避免输入时同时移动或释放技能；离开输入框后恢复。
func _on_text_input_focus_entered() -> void:
	_view_pan_restore_player_input = false
	if _pitch != null and is_instance_valid(_pitch) and _pitch.player != null:
		_pitch.player.input_enabled = false
		_pitch.player.move_in_direction(Vector2.ZERO)


func _on_text_input_focus_exited() -> void:
	_restore_player_input()


func _restore_player_input() -> void:
	if _view_panning:
		_view_pan_restore_player_input = true
		return
	if _pitch != null and is_instance_valid(_pitch) and _pitch.player != null and is_instance_valid(_pitch.player):
		_pitch.player.input_enabled = true


## 开始拖动平移时暂时关闭施放者键鼠输入，避免 Alt+左键被当成击打；只记录开始时启用的输入。
func _begin_view_pan() -> void:
	_view_pan_restore_player_input = false
	if _pitch == null or not is_instance_valid(_pitch) or _pitch.player == null or not is_instance_valid(_pitch.player):
		return
	if _pitch.player.input_enabled:
		_view_pan_restore_player_input = true
		_pitch.player.input_enabled = false
		_pitch.player.move_in_direction(Vector2.ZERO)


## 结束拖动平移并恢复由本次拖动关闭的施放者输入；文本框仍聚焦时不恢复。
func _end_view_pan() -> void:
	_view_panning = false
	if not _view_pan_restore_player_input:
		return
	_view_pan_restore_player_input = false
	var focus_owner := get_viewport().gui_get_focus_owner()
	if focus_owner is LineEdit or focus_owner is TextEdit:
		return
	if _pitch != null and is_instance_valid(_pitch) and _pitch.player != null and is_instance_valid(_pitch.player):
		_pitch.player.input_enabled = true


func _on_add_tag_pressed() -> void:
	var skill := _get_tune_skill()
	if _syncing_ui or skill == null or _tag_rows_box == null:
		return
	var input := _append_tag_row(skill, "")
	input.call_deferred("grab_focus")


func _on_tag_text_changed(_new_text: String, skill_id: StringName) -> void:
	if _syncing_ui:
		return
	_apply_tag_inputs_to_skill(SKILL_TABLE.get_by_id(skill_id))


func _on_remove_tag_pressed(input: LineEdit, skill_id: StringName) -> void:
	if _syncing_ui:
		return
	_tag_inputs.erase(input)
	var row := input.get_parent()
	if row != null and _tag_rows_box != null:
		_tag_rows_box.remove_child(row)
		row.queue_free()
	_apply_tag_inputs_to_skill(SKILL_TABLE.get_by_id(skill_id))


## 用当前词条输入行的文本重建该技能的 tags：去掉首尾空白与空行，重复词条只保留第一个。
func _apply_tag_inputs_to_skill(skill: Skill) -> void:
	if skill == null:
		return
	var new_tags: Array[StringName] = []
	var had_duplicate := false
	for input in _tag_inputs:
		if not is_instance_valid(input):
			continue
		var tag_text := input.text.strip_edges()
		if tag_text.is_empty():
			continue
		var tag := StringName(tag_text)
		if new_tags.has(tag):
			had_duplicate = true
			continue
		new_tags.append(tag)
	skill.tags = new_tags
	_tuning_dirty = true
	var display_tags := skill.get_tags_text()
	if display_tags.is_empty():
		display_tags = "（无）"
	_tune_notice = "已应用：%s 的词条 = %s" % [_skill_display_name(skill), display_tags]
	if had_duplicate:
		_tune_notice += "（重复的词条只保留第一个）"
	if new_tags.is_empty():
		_tune_notice += "（技能表校验要求至少一个词条）"
	_refresh_tuning_status()


## 简介输入框：文本即时写入共享技能资源的 description，与词条共用保存按钮。
func _on_description_text_changed() -> void:
	_apply_description_text(_description_input)


## 数值页“技能介绍”折叠栏输入框：与“简介”页编辑同一字段。
func _on_tune_description_text_changed() -> void:
	_apply_description_text(_tune_description_input)


## 把来源文本框的内容写入当前技能简介，并同步另一处简介输入框。
func _apply_description_text(source: TextEdit) -> void:
	if _syncing_ui or source == null or not is_instance_valid(source):
		return
	var skill := _get_tune_skill()
	if skill == null:
		return
	skill.description = source.text
	_syncing_ui = true
	if _description_input != null and is_instance_valid(_description_input) \
			and _description_input != source and _description_input.text != source.text:
		_description_input.text = source.text
	if _tune_description_input != null and is_instance_valid(_tune_description_input) \
			and _tune_description_input != source and _tune_description_input.text != source.text:
		_tune_description_input.text = source.text
	_syncing_ui = false
	_tuning_dirty = true
	var text := skill.description.strip_edges()
	if text.is_empty():
		_tune_notice = "已应用：%s 的简介已清空" % _skill_display_name(skill)
	else:
		_tune_notice = "已应用：%s 的简介（%d 字）" % [_skill_display_name(skill), text.length()]
	_refresh_tuning_status()


func _refresh_tuning_status() -> void:
	if _tune_status_label == null:
		return
	var text := "角色表：%s · 队伍表：%s · 技能表：%s · 球场景：%s" % [
		"● 有未保存的修改" if _character_dirty else "已保存",
		"● 有未保存的修改" if _team_dirty else "已保存",
		"● 有未保存的修改" if _tuning_dirty else "已保存",
		"● 有未保存的修改" if _ball_dirty else "已保存"]
	if not _tune_notice.is_empty():
		text += "\n%s" % _tune_notice
	_tune_status_label.text = text


func _on_tune_slot_option_selected(index: int) -> void:
	if _syncing_ui or index < 0 or index > 1:
		return
	_tune_slot = index
	_tune_notice = ""
	_refresh_tune_fields()


## 技能行旁的“调数值”：把同页下方的数值区定位到该栏位当前技能。
func _on_tune_slot_pressed(slot: int) -> void:
	if slot < 0 or slot >= _selected_skills.size():
		return
	_tune_slot = slot
	_syncing_ui = true
	if _tune_slot_option != null:
		_tune_slot_option.select(_tune_slot)
	_syncing_ui = false
	_tune_notice = ""
	_refresh_tune_fields()
	if _lower_tabs != null:
		_lower_tabs.current_tab = TAB_TUNING


func _on_tune_value_changed(value: float, prop_name: String, prop_type: int, skill_id: StringName) -> void:
	if _syncing_ui:
		return
	var skill := SKILL_TABLE.get_by_id(skill_id)
	if skill == null:
		return
	var new_value: Variant = value
	if prop_type == TYPE_INT:
		new_value = int(round(value))
	_set_tune_value(skill, prop_name, new_value)
	_tuning_dirty = true
	_tune_notice = "已应用：%s.%s = %s（之后的释放生效）" % [_skill_display_name(skill), _tune_param_label(prop_name, skill), str(new_value)]
	_refresh_tuning_status()


func _on_tune_bool_changed(pressed: bool, prop_name: String, skill_id: StringName) -> void:
	if _syncing_ui:
		return
	var skill := SKILL_TABLE.get_by_id(skill_id)
	if skill == null:
		return
	_set_tune_value(skill, prop_name, pressed)
	_tuning_dirty = true
	_tune_notice = "已应用：%s.%s = %s（之后的释放生效）" % [_skill_display_name(skill), _tune_param_label(prop_name, skill), str(pressed)]
	_refresh_tuning_status()


## 读取直接导出字段或“资源型字段.子字段”的当前值。
func _get_tune_value(target: Object, prop_path: String) -> Variant:
	var value: Variant = target
	for part in prop_path.split("."):
		if not (value is Object):
			return null
		value = (value as Object).get(part)
	return value


## 写入直接导出字段或“资源型字段.子字段”；嵌套资源由多个技能共享时只修改同一个实例。
func _set_tune_value(target: Object, prop_path: String, new_value: Variant) -> void:
	var parts := prop_path.split(".")
	var owner: Object = target
	for index in range(parts.size() - 1):
		var child: Variant = owner.get(parts[index])
		if not (child is Object):
			return
		owner = child as Object
	owner.set(parts[parts.size() - 1], new_value)


## 唯一保存入口：把当前全部技能数值、词条与简介直接写回共享技能表；不设预设、不弹确认。
func _on_save_table_pressed() -> void:
	var error := ResourceSaver.save(SKILL_TABLE, SKILL_TABLE_PATH)
	if error != OK:
		_tune_notice = "保存失败：技能表文件未能写入（错误码 %d）" % error
		_refresh_tuning_status()
		return
	_tuning_dirty = false
	_tune_notice = "已保存到技能表：%s（正式比赛使用这些数值、词条与简介）" % SKILL_TABLE_PATH
	_refresh_tune_fields()
	_append_event("已保存技能表：%s" % SKILL_TABLE_PATH)


## 保存入口：把当前全部角色模板的属性、描述、名称、特质与默认技能写回共享角色表；不设预设、不弹确认。
func _on_save_character_table_pressed() -> void:
	_commit_pending_id_inputs()
	if _character_id_changed:
		var problem := _save_character_and_team_tables()
		if not problem.is_empty():
			_tune_notice = "保存失败：%s" % problem
			_refresh_tuning_status()
			return
		_tune_notice = "已保存：角色表与引用过改名角色的队伍文件一起写回（%s）" % CHARACTER_TABLE_PATH
		_refresh_character_fields()
		_refresh_team_fields()
		_refresh_tuning_status()
		_append_event("已保存角色表与队伍表（角色 ID 改名联动）")
		return
	var error := ResourceSaver.save(CHARACTER_TABLE, CHARACTER_TABLE_PATH)
	if error != OK:
		_tune_notice = "保存失败：角色表文件未能写入（错误码 %d）" % error
		_refresh_tuning_status()
		return
	_character_dirty = false
	_tune_notice = "已保存到角色表：%s（正式比赛与观察场使用这些角色数据）" % CHARACTER_TABLE_PATH
	_refresh_character_fields()
	_refresh_tuning_status()
	_append_event("已保存角色表：%s" % CHARACTER_TABLE_PATH)


## 保存入口：先写回本次修改过的队伍文件，再写回队伍表；新建队伍已在创建时写入文件与队伍表。
func _on_save_team_table_pressed() -> void:
	_commit_pending_id_inputs()
	if _character_id_changed:
		var problem := _save_character_and_team_tables()
		if not problem.is_empty():
			_tune_notice = "保存失败：%s" % problem
			_refresh_tuning_status()
			return
		_tune_notice = "已保存：队伍表、修改过的队伍文件与角色表一起写回（角色 ID 改名联动）"
		_refresh_team_fields()
		_refresh_character_fields()
		_refresh_tuning_status()
		_append_event("已保存队伍表与角色表（角色 ID 改名联动）")
		return
	var problem := _save_team_state()
	if not problem.is_empty():
		_tune_notice = "保存失败：%s" % problem
		_refresh_tuning_status()
		return
	_tune_notice = "已保存到队伍表：%s（修改过的队伍文件同步写回；赛事种子映射不变）" % TEAM_TABLE_PATH
	_refresh_team_fields()
	_refresh_tuning_status()
	_append_event("已保存队伍表：%s" % TEAM_TABLE_PATH)


func _team_save_path(team: TeamPreset) -> String:
	if team == null:
		return ""
	var path := team.resource_path
	if path.is_empty():
		path = "%s/%s.tres" % [TEAMS_DIR, String(team.id)]
		team.take_over_path(path)
	return path


func _snapshot_files(paths: Array[String]) -> Dictionary:
	var snapshots := {}
	for path in paths:
		if snapshots.has(path):
			continue
		var exists := FileAccess.file_exists(path)
		var text := ""
		if exists:
			text = FileAccess.get_file_as_string(path)
		snapshots[path] = {"exists": exists, "text": text}
	return snapshots


func _restore_files(snapshots: Dictionary) -> void:
	for path in snapshots.keys():
		var snapshot: Dictionary = snapshots[path]
		if bool(snapshot.get("exists", false)):
			var file := FileAccess.open(String(path), FileAccess.WRITE)
			if file != null:
				file.store_string(String(snapshot.get("text", "")))
				file.close()
		elif FileAccess.file_exists(String(path)):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(String(path)))


## 把本次修改过的队伍文件与队伍表一起写回；任一写入失败时恢复写入前的文件并保留未保存标记。
func _save_team_state() -> String:
	var save_teams: Array[TeamPreset] = []
	var team_paths: Array[String] = []
	var paths: Array[String] = [TEAM_TABLE_PATH]
	for team in _dirty_teams:
		if team == null:
			continue
		var path := _team_save_path(team)
		if path.is_empty():
			return "存在没有保存路径的队伍。"
		save_teams.append(team)
		team_paths.append(path)
		if not paths.has(path):
			paths.append(path)
	var snapshots := _snapshot_files(paths)
	for index in range(save_teams.size()):
		var error := ResourceSaver.save(save_teams[index], team_paths[index])
		if error != OK:
			_restore_files(snapshots)
			return "队伍文件 %s 未能写入（错误码 %d），已恢复保存前的文件" % [team_paths[index], error]
	var table_error := ResourceSaver.save(TEAM_TABLE, TEAM_TABLE_PATH)
	if table_error != OK:
		_restore_files(snapshots)
		return "队伍表文件未能写入（错误码 %d），已恢复保存前的文件" % table_error
	_dirty_teams.clear()
	_team_dirty = false
	return ""


## 角色 id 改动后，角色表与引用它的队伍文件、角色池表必须一起落盘；任一写入失败时恢复写入前的文件。
## 成功返回空字符串并清除相关未保存标记；失败返回给用户看的原因。
func _save_character_and_team_tables() -> String:
	var save_teams: Array[TeamPreset] = []
	var team_paths: Array[String] = []
	var paths: Array[String] = [CHARACTER_TABLE_PATH, TEAM_TABLE_PATH]
	if _character_pool_references_changed:
		paths.append(CHARACTER_POOL_TABLE_PATH)
	for team in _dirty_teams:
		if team == null:
			continue
		var path := _team_save_path(team)
		if path.is_empty():
			return "存在没有保存路径的队伍。"
		save_teams.append(team)
		team_paths.append(path)
		if not paths.has(path):
			paths.append(path)
	var snapshots := _snapshot_files(paths)
	for index in range(save_teams.size()):
		var error := ResourceSaver.save(save_teams[index], team_paths[index])
		if error != OK:
			_restore_files(snapshots)
			return "队伍文件 %s 未能写入（错误码 %d），已恢复保存前的文件" % [team_paths[index], error]
	var table_error := ResourceSaver.save(TEAM_TABLE, TEAM_TABLE_PATH)
	if table_error != OK:
		_restore_files(snapshots)
		return "队伍表文件未能写入（错误码 %d），已恢复保存前的文件" % table_error
	var character_error := ResourceSaver.save(CHARACTER_TABLE, CHARACTER_TABLE_PATH)
	if character_error != OK:
		_restore_files(snapshots)
		return "角色表文件未能写入（错误码 %d），已恢复保存前的文件" % character_error
	if _character_pool_references_changed:
		var pool_error := ResourceSaver.save(CHARACTER_POOL_TABLE, CHARACTER_POOL_TABLE_PATH)
		if pool_error != OK:
			_restore_files(snapshots)
			return "角色池表文件未能写入（错误码 %d），已恢复保存前的文件" % pool_error
	_dirty_teams.clear()
	_team_dirty = false
	_character_dirty = false
	_character_id_changed = false
	_character_pool_references_changed = false
	return ""


## 点击“新建角色”：先填名称与 id 的小表单，通过校验后才写入角色表。
func _on_add_character_pressed() -> void:
	_commit_pending_id_inputs()
	_open_new_item_dialog("character")


## 用表单给出的名称与 id 创建角色：使用默认属性与性格，立即保存角色表并切换为当前施放者。
func _create_character(new_id: StringName, new_name: String) -> void:
	var character := CharacterTemplate.new()
	character.id = new_id
	character.name = new_name
	CHARACTER_TABLE.characters.append(character)
	var save_problem := ""
	if _character_id_changed:
		save_problem = _save_character_and_team_tables()
	else:
		var error := ResourceSaver.save(CHARACTER_TABLE, CHARACTER_TABLE_PATH)
		if error != OK:
			save_problem = "无法写入角色表（错误码 %d）" % error
		else:
			# 新建时已连同此前未保存的角色修改一起写回角色表。
			_character_dirty = false
	if not save_problem.is_empty():
		CHARACTER_TABLE.characters.erase(character)
		_tune_notice = "新建角色失败：%s" % save_problem
		_refresh_tuning_status()
		return
	_characters.append(character)
	var new_index := _characters.size() - 1
	_syncing_ui = true
	if _caster_option != null:
		_caster_option.add_item(_character_option_name(character))
		_caster_option.select(new_index)
	_syncing_ui = false
	_on_caster_selected(new_index)
	_refresh_team_slot_options()
	_refresh_team_summary()
	_tune_notice = "已新建并保存角色：%s（默认技能为空，可在上方技能栏选择）" % _character_option_name(character)
	_refresh_character_summary()
	_refresh_character_fields()
	_refresh_tuning_status()
	_append_event("新建角色：%s" % _character_option_name(character))


## 打开“新建角色 / 新建队伍”的模态小表单；名称与 id 都校验通过后“创建”按钮才可用。
func _open_new_item_dialog(kind: String) -> void:
	_dismiss_new_item_dialog()
	_new_item_kind = kind
	_new_item_id_manual = false
	var is_character := kind == "character"
	var dialog := ConfirmationDialog.new()
	dialog.title = "新建角色" if is_character else "新建队伍"
	dialog.ok_button_text = "创建"
	dialog.cancel_button_text = "取消"
	dialog.min_size = Vector2i(380, 0)
	_new_item_dialog = dialog
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 4)
	dialog.add_child(content)
	var name_input := LineEdit.new()
	name_input.placeholder_text = "输入角色名" if is_character else "输入队伍名"
	name_input.add_theme_font_size_override("font_size", 11)
	name_input.focus_entered.connect(_on_text_input_focus_entered)
	name_input.focus_exited.connect(_on_text_input_focus_exited)
	content.add_child(_make_labeled_row("名称", name_input))
	var id_input := LineEdit.new()
	id_input.placeholder_text = "按名称自动生成，可修改"
	id_input.add_theme_font_size_override("font_size", 11)
	id_input.focus_entered.connect(_on_text_input_focus_entered)
	id_input.focus_exited.connect(_on_text_input_focus_exited)
	content.add_child(_make_labeled_row("ID", id_input))
	var hint := Label.new()
	hint.add_theme_font_size_override("font_size", 10)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(330.0, 0.0)
	content.add_child(hint)
	_new_item_name_input = name_input
	_new_item_id_input = id_input
	_new_item_hint_label = hint
	name_input.text_changed.connect(_on_new_item_name_changed)
	id_input.text_changed.connect(_on_new_item_id_changed)
	dialog.confirmed.connect(_on_new_item_confirmed)
	dialog.canceled.connect(_on_new_item_dialog_canceled)
	add_child(dialog)
	_refresh_new_item_dialog_validity()
	dialog.popup_centered()
	name_input.call_deferred("grab_focus")


func _dismiss_new_item_dialog() -> void:
	var dialog := _new_item_dialog
	_new_item_dialog = null
	_new_item_name_input = null
	_new_item_id_input = null
	_new_item_hint_label = null
	_new_item_kind = ""
	_new_item_id_manual = false
	_syncing_new_item_dialog = false
	if dialog != null and is_instance_valid(dialog):
		dialog.hide()
		dialog.queue_free()


func _on_new_item_dialog_canceled() -> void:
	_dismiss_new_item_dialog()


func _on_new_item_name_changed(_text: String) -> void:
	if _syncing_new_item_dialog or _new_item_id_input == null:
		return
	if not _new_item_id_manual:
		_syncing_new_item_dialog = true
		_new_item_id_input.text = _suggest_id_from_name(_new_item_name_input.text, _new_item_kind)
		_syncing_new_item_dialog = false
	_refresh_new_item_dialog_validity()


func _on_new_item_id_changed(_text: String) -> void:
	if _syncing_new_item_dialog:
		return
	_new_item_id_manual = true
	_refresh_new_item_dialog_validity()


func _refresh_new_item_dialog_validity() -> void:
	if _new_item_dialog == null or not is_instance_valid(_new_item_dialog):
		return
	if _new_item_name_input == null or _new_item_id_input == null:
		return
	var name_text := _new_item_name_input.text.strip_edges()
	var id_text := _new_item_id_input.text.strip_edges()
	var problem := ""
	if name_text.is_empty():
		problem = "请填写名称。"
	elif _new_item_kind == "character":
		problem = _validate_character_id(id_text, null)
	else:
		problem = _validate_team_id(id_text, null)
	var ok_button := _new_item_dialog.get_ok_button()
	if ok_button != null:
		ok_button.disabled = not problem.is_empty()
	if _new_item_hint_label != null:
		if not problem.is_empty():
			_new_item_hint_label.text = problem
		elif _new_item_kind == "character":
			_new_item_hint_label.text = "创建后立即写入角色表；之后仍可修改 ID。"
		else:
			_new_item_hint_label.text = "创建后立即写入队伍表与队伍文件；之后仍可修改 ID。"


func _on_new_item_confirmed() -> void:
	if _new_item_dialog == null or _new_item_name_input == null or _new_item_id_input == null:
		return
	var kind := _new_item_kind
	var name_text := _new_item_name_input.text.strip_edges()
	var id_text := _new_item_id_input.text.strip_edges()
	if name_text.is_empty():
		_refresh_new_item_dialog_validity()
		return
	var problem := ""
	if kind == "character":
		problem = _validate_character_id(id_text, null)
	else:
		problem = _validate_team_id(id_text, null)
	if not problem.is_empty():
		_refresh_new_item_dialog_validity()
		return
	_dismiss_new_item_dialog()
	if kind == "character":
		_create_character(StringName(id_text), name_text)
	else:
		_create_team(StringName(id_text), name_text)


## 角色页当前显示的是施放者对应的角色模板。
func _character_option_name(character: CharacterTemplate) -> String:
	if character == null:
		return ""
	var code := String(character.id)
	var display := character.name if not character.name.is_empty() else ""
	if display.is_empty():
		return code
	if code.is_empty() or display == code:
		return display
	return "%s · %s" % [display, code]


func _character_field_label(prop_name: String) -> String:
	for info in CHARACTER_NUMBER_FIELDS:
		if String(info["property"]) == prop_name:
			return String(info["label"])
	return prop_name


func _refresh_character_summary() -> void:
	if _character_summary_label == null:
		return
	var character := _find_character(_caster_id)
	if character == null:
		_character_summary_label.text = "当前没有可编辑的角色。"
		return
	_character_summary_label.text = "当前：%s" % _character_option_name(character)


## 把当前施放者对应模板的字段填入角色页；不触发修改事件。
func _refresh_character_fields() -> void:
	if _character_fields_box == null:
		return
	var character := _find_character(_caster_id)
	_syncing_ui = true
	_refresh_character_summary()
	if character != null:
		_character_id_input.text = String(character.id)
		_character_name_input.text = character.name
		_character_tag_input.text = String(character.tag)
		_character_description_input.text = character.description
		for info in CHARACTER_NUMBER_FIELDS:
			var prop_name := String(info["property"])
			var raw_value := float(character.get(prop_name))
			if String(info["group"]) == "性格":
				var slider := _character_personality_sliders.get(prop_name) as HSlider
				if slider != null:
					slider.set_value_no_signal(raw_value)
				var value_label := _character_personality_value_labels.get(prop_name) as Label
				if value_label != null:
					value_label.text = _format_personality_value(raw_value)
			else:
				var field := _character_fields.get(prop_name) as LabNumberField
				if field != null:
					field.set_value_no_signal(raw_value)
	else:
		_character_id_input.text = ""
		_character_name_input.text = ""
		_character_tag_input.text = ""
		_character_description_input.text = ""
	_refresh_character_trait_fields(character)
	_syncing_ui = false


## 刷新角色页的特质效果下拉；旧版冷却字段通过迁移入口解析为对应的特效配置显示。
func _refresh_character_trait_fields(character: CharacterTemplate) -> void:
	if _character_trait_effect_option == null:
		return
	var config: TraitConfig = character.get_resolved_trait_config() if character != null else null
	var effect_type := TraitConfig.EffectType.NONE
	if config != null:
		effect_type = config.effect_type
	var index := TraitConfig.get_all_effect_types().find(effect_type)
	if index >= 0:
		_character_trait_effect_option.select(index)


## 角色名改变时同步施放者显示名与施放者下拉文字。
func _refresh_caster_option_text() -> void:
	if _caster_option == null:
		return
	for index in range(mini(_characters.size(), _caster_option.item_count)):
		_caster_option.set_item_text(index, _character_option_name(_characters[index]))


## 把当前角色模板中会影响当前施放者的属性立即应用到场上单位。
## 名称、移动速度、攻击力、血量、击打冷却与体型倍率直接写入；血量变化时回满，体型变化后重算碰撞、外观与攻击范围。
func _apply_character_design_to_caster() -> void:
	if _pitch == null or not is_instance_valid(_pitch) or _pitch.player == null:
		return
	var character := _find_character(_caster_id)
	if character == null:
		return
	var caster := _pitch.player
	caster.display_name = character.name
	caster.move_speed = character.move_speed
	caster.attack_power = character.attack_power
	var new_max_health := maxf(character.max_health, 1.0)
	if not is_equal_approx(caster.max_health, new_max_health):
		var was_resetting := _resetting
		_resetting = true
		caster.max_health = new_max_health
		caster.reset_health()
		_health_prev[caster] = caster.get_health()
		_resetting = was_resetting
	caster.body_scale = character.body_scale
	caster.strike_cooldown = character.strike_cooldown
	caster.configure_trait(character.get_resolved_trait_config())
	caster.refresh_body_scale()


func _on_character_id_submitted(_new_text: String) -> void:
	_apply_character_id_input()


func _on_character_id_focus_exited() -> void:
	_apply_character_id_input()


## 切换角色/队伍、打开新建表单或点保存前，先把尚未失焦的 ID 输入提交掉。
func _commit_pending_id_inputs() -> void:
	_apply_character_id_input()
	_apply_team_id_input()


## 角色 id 改名：当前角色与所有队伍槽位的成员引用同步换成新 id，不改变成员关系与显示名。
func _apply_character_id_input() -> void:
	if _syncing_ui or _character_id_input == null:
		return
	var character := _find_character(_caster_id)
	if character == null:
		return
	var old_id := character.id
	var candidate := _character_id_input.text.strip_edges()
	if candidate == String(old_id):
		_character_id_input.text = String(old_id)
		return
	var problem := _validate_character_id(candidate, character)
	if not problem.is_empty():
		_character_id_input.text = String(old_id)
		_tune_notice = "角色 ID 未修改：%s" % problem
		_refresh_tuning_status()
		return
	var new_id := StringName(candidate)
	character.id = new_id
	_character_dirty = true
	_caster_id = new_id
	var changed_teams := 0
	for team in _teams:
		if team == null:
			continue
		var team_changed := false
		for slot in range(team.character_ids.size()):
			if team.character_ids[slot] == old_id:
				team.character_ids[slot] = new_id
				team_changed = true
		if team_changed:
			_mark_team_dirty(team)
			changed_teams += 1
	var changed_pool_entries := CHARACTER_POOL_TABLE.rename_character_id(old_id, new_id)
	if changed_teams > 0 or changed_pool_entries > 0:
		# 角色表与这些引用文件必须同一次写回；单独保存任一表时都会走联动保存。
		_character_id_changed = true
	if changed_pool_entries > 0:
		_character_pool_references_changed = true
	_character_id_input.text = candidate
	_refresh_caster_option_text()
	_refresh_character_summary()
	_refresh_team_slot_options()
	_refresh_team_summary()
	_tune_notice = "已应用：角色 ID %s → %s（同步更新 %d 支队伍、%d 处池成员引用）" % [
		String(old_id), candidate, changed_teams, changed_pool_entries]
	if changed_teams > 0 or changed_pool_entries > 0:
		_tune_notice += "；保存时角色表与受影响的引用数据一起写回"
	_refresh_tuning_status()
	_append_event("角色 ID 改名：%s → %s（同步更新 %d 支队伍、%d 处池成员）" % [
		String(old_id), candidate, changed_teams, changed_pool_entries])


func _on_character_name_changed(new_text: String) -> void:
	if _syncing_ui:
		return
	var character := _find_character(_caster_id)
	if character == null:
		return
	character.name = new_text
	_character_dirty = true
	_apply_character_design_to_caster()
	_refresh_caster_option_text()
	_refresh_character_summary()
	# 队伍成员只存角色 id；改名后重建队伍下拉文字与成员摘要，不改变成员的 id。
	_refresh_team_slot_options()
	_refresh_team_summary()
	_tune_notice = "已应用：角色名 = %s" % (new_text if not new_text.is_empty() else "（空）")
	if new_text.is_empty():
		_tune_notice += "（角色表校验要求角色名非空）"
	_refresh_tuning_status()


func _on_character_tag_changed(new_text: String) -> void:
	if _syncing_ui:
		return
	var character := _find_character(_caster_id)
	if character == null:
		return
	character.tag = StringName(new_text.strip_edges())
	_character_dirty = true
	var tag_text := String(character.tag)
	_tune_notice = "已应用：%s 的特质 = %s" % [
		_character_option_name(character), tag_text if not tag_text.is_empty() else "（空）"]
	_refresh_tuning_status()


## 取得角色页要写入的特质配置；首次写入时把旧版冷却字段落成配置并清空旧字段，确保只走一套入口。
func _ensure_character_trait_config(character: CharacterTemplate) -> TraitConfig:
	var has_legacy := character.trait_cooldown_tag != &"" or character.trait_cooldown_reduction > 0.0
	if character.trait_config == null or (
		character.trait_config.effect_type == TraitConfig.EffectType.NONE and has_legacy):
		var resolved := character.get_resolved_trait_config()
		character.trait_config = resolved if resolved != null else TraitConfig.new()
	if has_legacy:
		character.trait_cooldown_tag = &""
		character.trait_cooldown_reduction = 0.0
	return character.trait_config


func _on_character_trait_effect_selected(index: int) -> void:
	if _syncing_ui:
		return
	var character := _find_character(_caster_id)
	if character == null:
		return
	var types := TraitConfig.get_all_effect_types()
	if index < 0 or index >= types.size():
		return
	var effect_type: TraitConfig.EffectType = types[index]
	var config := _ensure_character_trait_config(character)
	if config.effect_type != effect_type:
		# 每个角色只保留一种特质效果：切换类型时换成该类型的默认配置，不残留旧类型参数。
		var fresh := TraitConfig.new()
		fresh.effect_type = effect_type
		character.trait_config = fresh
	_character_dirty = true
	_apply_character_design_to_caster()
	_syncing_ui = true
	_refresh_character_trait_fields(character)
	_syncing_ui = false
	_tune_notice = "已应用：%s 的特质效果 = %s" % [
		_character_option_name(character), TraitConfig.get_effect_type_name(effect_type)]
	_refresh_tuning_status()


func _on_character_description_changed() -> void:
	if _syncing_ui or _character_description_input == null:
		return
	var character := _find_character(_caster_id)
	if character == null:
		return
	character.description = _character_description_input.text
	_character_dirty = true
	var text := character.description.strip_edges()
	if text.is_empty():
		_tune_notice = "已应用：%s 的角色描述已清空" % _character_option_name(character)
	else:
		_tune_notice = "已应用：%s 的角色描述（%d 字）" % [_character_option_name(character), text.length()]
	_refresh_tuning_status()


func _on_character_number_changed(value: float, prop_name: String) -> void:
	if _syncing_ui:
		return
	var character := _find_character(_caster_id)
	if character == null:
		return
	character.set(prop_name, value)
	_character_dirty = true
	_apply_character_design_to_caster()
	_tune_notice = "已应用：%s.%s = %s" % [
		_character_option_name(character), _character_field_label(prop_name), _format_seconds(value)]
	if prop_name.begins_with("ai_"):
		_tune_notice += "（AI 行为在观察场/正式比赛生效）"
	elif prop_name == "strike_cooldown":
		_tune_notice += "（下一次击打生效）"
	_refresh_tuning_status()


func _make_row_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(58.0, 0.0)
	label.add_theme_font_size_override("font_size", 11)
	return label


## 下拉框不按最长选项撑宽：文本过长时省略显示，展开的列表仍显示完整选项，避免侧栏被挤出画面。
func _fit_option_width(option: OptionButton) -> void:
	option.fit_to_longest_item = false
	option.clip_text = true
	option.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


func _make_button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 11)
	button.pressed.connect(callback)
	return button


func _make_checkbox(text: String, pressed: bool, callback: Callable) -> CheckBox:
	var checkbox := CheckBox.new()
	checkbox.text = text
	checkbox.focus_mode = Control.FOCUS_NONE
	checkbox.add_theme_font_size_override("font_size", 11)
	checkbox.button_pressed = pressed
	checkbox.toggled.connect(callback)
	return checkbox


func _skill_display_name(skill: Skill) -> String:
	if skill == null:
		return "空"
	return skill.name if not skill.name.is_empty() else String(skill.id)


func _skill_option_index(skill: Skill) -> int:
	var index := _skill_options.find(skill)
	return index if index >= 0 else 0


## 当前选择的施放者技能栏位文本，供日志使用。
func _slot_label(slot: int) -> String:
	return "右键" if slot == 0 else "Shift"


## 按当前设置重建试验球场：保留已选技能、角色、靶子开关、暂停状态与速度。
func _create_pitch() -> void:
	_end_view_pan()
	_drag_target = null
	if _pitch != null and is_instance_valid(_pitch):
		_world.remove_child(_pitch)
		_pitch.queue_free()
		_pitch = null

	_event_lines.clear()
	_slot_prev = [{}, {}]
	_cast_in_progress = [false, false]
	_unit_prev.clear()
	_health_prev.clear()
	_lab_clock = 0.0

	var map_preset := MAP_TABLE.get_by_id(LAB_MAP_ID)
	_pitch = PITCH_SCENE.instantiate() as Pitch
	if _pitch == null:
		push_error("技能试验场：pitch_scene 根节点不是 Pitch。")
		return
	_pitch.configure_skill_lab(_caster_id, _enemy_enabled, _teammate_enabled)
	if map_preset != null:
		_pitch.configure_map(map_preset)
	_pitch.process_mode = Node.PROCESS_MODE_PAUSABLE
	_world.add_child(_pitch)
	_pitch.set_observation_hud_visible(false)
	_pitch.set_observation_time_scale(_current_speed())
	_apply_lab_view()
	_apply_ball_values()
	_apply_combat_values()

	var caster := _pitch.player
	if caster != null:
		for slot in range(2):
			caster.replace_skill_slot(slot, _selected_skills[slot])

	_place_default_layout()
	_apply_enemy_imbalance()
	_connect_pitch_events()
	_snapshot_all_states()
	_append_event("新场地：%s · 右键 %s · Shift %s" % [
		_find_character(_caster_id).name if _find_character(_caster_id) != null else String(_caster_id),
		_skill_display_name(_pitch.player.get_skill(0)) if _pitch.player != null else MISSING_TEXT,
		_skill_display_name(_pitch.player.get_skill(1)) if _pitch.player != null else MISSING_TEXT])
	_refresh_controls()
	_refresh_status()


## 默认站位：施放者、敌方靶子、队友靶子与球分开放置；可用“布置靶子”拖动。
func _place_default_layout() -> void:
	var center := _pitch.field_bounds.get_center()
	var caster := _pitch.player
	if caster != null:
		_pitch.set_skill_lab_home(caster, center + Vector2(-60.0, 0.0))
	for unit in _pitch.get_skill_lab_units():
		if unit == caster:
			continue
		if unit.team == Unit.TEAM_ENEMY:
			_pitch.set_skill_lab_home(unit, center + Vector2(60.0, 0.0))
		else:
			_pitch.set_skill_lab_home(unit, center + Vector2(-60.0, 72.0))
	if _pitch.ball != null:
		_pitch.set_skill_lab_home(_pitch.ball, center)


func _connect_pitch_events() -> void:
	for unit in _pitch.get_skill_lab_units():
		unit.damaged.connect(_on_unit_damaged.bind(unit))
		unit.health_changed.connect(_on_unit_health_changed.bind(unit))
	if _pitch.ball != null:
		_pitch.ball.attacked.connect(_on_ball_attacked)


func _current_speed() -> float:
	return SPEED_OPTIONS[_speed_index]


## 技能试验场可用区域：顶部栏下方、右侧面板宽度之外的区域。
func _lab_view_area() -> Rect2:
	var viewport_size := get_viewport().get_visible_rect().size
	var top_offset := TOP_BAR_HEIGHT + 8.0
	return Rect2(
		Vector2(0.0, top_offset),
		Vector2(maxf(viewport_size.x - SIDEBAR_WIDTH, 1.0), maxf(viewport_size.y - top_offset, 1.0)))


func _on_viewport_size_changed() -> void:
	_apply_lab_view()


## 把当前视角缩放、平移与可用区域应用到球场取景；重建球场与窗口尺寸变化时保留视角状态。
func _apply_lab_view() -> void:
	if _pitch == null or not is_instance_valid(_pitch) or not _pitch.is_inside_tree():
		return
	_pitch.set_observation_view_zoom(_view_zoom)
	_pitch.set_observation_view_pan_offset(_view_pan)
	_pitch.set_observation_view_area(_lab_view_area())


func _append_event(text: String) -> void:
	_event_lines.append("[%6.2f] %s" % [_lab_clock, text])
	while _event_lines.size() > EVENT_LIMIT:
		_event_lines.remove_at(0)
	_log_dirty = true


## 记录技能栏位状态迁移：使用、蓄力、生效、冷却与结束。
func _observe_skill_transitions() -> void:
	var caster := _pitch.player
	if caster == null:
		return
	for slot in range(2):
		var skill := caster.get_skill(slot)
		if skill == null:
			_slot_prev[slot] = {}
			_cast_in_progress[slot] = false
			continue
		var cooldown := caster.get_skill_cooldown_left(slot)
		var active := caster.is_skill_active(slot)
		var charging := caster.is_skill_charging(slot)
		var prev: Dictionary = _slot_prev[slot]
		if not prev.is_empty():
			var prev_cooldown := float(prev.get("cooldown", 0.0))
			var prev_active := bool(prev.get("active", false))
			var prev_charging := bool(prev.get("charging", false))
			var started := false
			if charging and not prev_charging:
				started = true
				_append_event("开始蓄力：%s（%s）" % [_skill_display_name(skill), _slot_label(slot)])
			if active and not prev_active:
				started = true
			if cooldown > prev_cooldown + 0.0001 and prev_cooldown <= 0.0001:
				started = true
			if started and not _cast_in_progress[slot]:
				_cast_in_progress[slot] = true
				_append_event("使用：%s（%s）" % [_skill_display_name(skill), _slot_label(slot)])
			if prev_active and not active:
				_append_event("效果结束：%s" % _skill_display_name(skill))
			if cooldown > prev_cooldown + 0.0001:
				if not _infinite_cooldown:
					_append_event("进入冷却：%s %.2f 秒" % [_skill_display_name(skill), skill.cooldown])
			elif prev_cooldown > 0.0001 and cooldown <= 0.0001:
				_append_event("冷却结束：%s" % _skill_display_name(skill))
		if not charging and not active and cooldown <= 0.0001:
			_cast_in_progress[slot] = false
		_slot_prev[slot] = {"cooldown": cooldown, "active": active, "charging": charging}


func _read_unit_status(unit: Unit) -> Dictionary:
	return {
		"chill": unit.is_chilled(),
		"chill_time": unit.get_chill_time_left(),
		"frozen": unit.is_frozen_state(),
		"burn": unit.is_burning(),
		"stun": unit.is_stunned(),
		"imbalanced": unit.is_imbalanced(),
	}


## 记录靶子与施放者的状态变化：寒冷开始/延长/结束、进入/解除冰冻、灼伤、眩晕、失衡开始/结束。
func _observe_unit_changes() -> void:
	for unit in _pitch.get_skill_lab_units():
		var current := _read_unit_status(unit)
		var prev: Dictionary = _unit_prev.get(unit, {})
		if not prev.is_empty():
			var chill_before := bool(prev.get("chill", false))
			var chill_now := bool(current["chill"])
			var chill_time_before := float(prev.get("chill_time", 0.0))
			var chill_time_now := float(current["chill_time"])
			if chill_now and not chill_before:
				_append_event("寒冷：%s（剩余 %.2f 秒）" % [unit.display_name, chill_time_now])
			elif chill_now and chill_before and chill_time_now > chill_time_before + 0.0001:
				_append_event("寒冷延长：%s（剩余 %.2f 秒）" % [unit.display_name, chill_time_now])
			elif not chill_now and chill_before:
				_append_event("寒冷结束：%s" % unit.display_name)
			var frozen_before := bool(prev.get("frozen", false))
			var frozen_now := bool(current["frozen"])
			if frozen_now and not frozen_before:
				_append_event("陷入冰冻：%s" % unit.display_name)
			elif not frozen_now and frozen_before:
				_append_event("解除冰冻：%s" % unit.display_name)
			if bool(current["burn"]) and not bool(prev.get("burn", false)):
				_append_event("灼伤：%s" % unit.display_name)
			elif not bool(current["burn"]) and bool(prev.get("burn", false)):
				_append_event("灼伤结束：%s" % unit.display_name)
			if bool(current["stun"]) and not bool(prev.get("stun", false)):
				_append_event("眩晕：%s" % unit.display_name)
			elif not bool(current["stun"]) and bool(prev.get("stun", false)):
				_append_event("眩晕结束：%s" % unit.display_name)
			if bool(current["imbalanced"]) and not bool(prev.get("imbalanced", false)):
				_append_event("失衡：%s" % unit.display_name)
			elif not bool(current["imbalanced"]) and bool(prev.get("imbalanced", false)):
				_append_event("失衡结束：%s" % unit.display_name)
		_unit_prev[unit] = current


func _on_unit_damaged(amount: float, source: Unit, target: Unit) -> void:
	if _resetting or amount <= 0.0:
		return
	var source_name := "—"
	if source != null and is_instance_valid(source):
		source_name = source.display_name
	_append_event("受击：%s -%.1f（来源 %s）" % [target.display_name, amount, source_name])


func _on_unit_health_changed(current: float, maximum: float, unit: Unit) -> void:
	if _resetting:
		_health_prev[unit] = current
		return
	var previous := float(_health_prev.get(unit, maximum))
	if current > previous + HEAL_LOG_THRESHOLD:
		_append_event("回复：%s +%.1f（%.0f/%.0f）" % [
			unit.display_name, current - previous, current, maximum])
	_health_prev[unit] = current


func _on_ball_attacked(attacker: Node) -> void:
	if _resetting or _pitch == null or _pitch.ball == null:
		return
	var unit := attacker as Unit
	if unit == null:
		return
	unit.notify_ball_attacked()
	_append_event("击球：%s → 球（球速 %.0f）" % [unit.display_name, _pitch.ball.velocity.length()])


func _snapshot_slots() -> void:
	var caster := _pitch.player if _pitch != null else null
	for slot in range(2):
		if caster == null or caster.get_skill(slot) == null:
			_slot_prev[slot] = {}
			_cast_in_progress[slot] = false
			continue
		_slot_prev[slot] = {
			"cooldown": caster.get_skill_cooldown_left(slot),
			"active": caster.is_skill_active(slot),
			"charging": caster.is_skill_charging(slot),
		}


func _snapshot_all_states() -> void:
	if _pitch == null or not is_instance_valid(_pitch):
		return
	_snapshot_slots()
	_unit_prev.clear()
	_health_prev.clear()
	for unit in _pitch.get_skill_lab_units():
		_unit_prev[unit] = _read_unit_status(unit)
		_health_prev[unit] = unit.get_health()


## 状态文字：施放者两个栏位的冷却 / 生效 / 蓄力 / 热量，以及靶子、球的生命与状态。
func _refresh_status() -> void:
	if _status_label == null:
		return
	if _pitch == null or not is_instance_valid(_pitch):
		_status_label.text = "试验场尚未就绪。"
		return
	var caster := _pitch.player
	var lines := PackedStringArray()
	if caster != null:
		lines.append("施放者：%s · 生命 %.0f/%.0f%s" % [
			caster.display_name, caster.get_health(), caster.max_health, _status_suffix(caster)])
		lines.append("[右键] %s" % _slot_status_text(caster, 0))
		lines.append("[Shift] %s" % _slot_status_text(caster, 1))
	for unit in _pitch.get_skill_lab_units():
		if unit == caster:
			continue
		lines.append("%s：生命 %.0f/%.0f%s" % [
			unit.display_name, unit.get_health(), unit.max_health, _status_suffix(unit)])
	if _pitch.ball != null:
		lines.append("球：速度 %.0f · 位置 (%d, %d)" % [
			_pitch.ball.velocity.length(),
			roundi(_pitch.ball.global_position.x), roundi(_pitch.ball.global_position.y)])
	_status_label.text = "\n".join(lines)
	_log_label.text = "\n".join(_event_lines)


func _slot_status_text(unit: Unit, slot: int) -> String:
	var skill := unit.get_skill(slot)
	if skill == null:
		return "空栏位"
	var parts := PackedStringArray()
	parts.append(_skill_display_name(skill))
	var cooldown := unit.get_skill_cooldown_left(slot)
	if cooldown > 0.0001:
		parts.append("冷却 %.2f / %.2f 秒" % [cooldown, skill.cooldown])
	else:
		parts.append("就绪（%s 秒）" % _format_seconds(skill.cooldown))
	if unit.is_skill_charging(slot):
		parts.append("蓄力 %.2f 秒" % unit.get_skill_charge_elapsed(slot))
	if unit.is_skill_active(slot):
		parts.append("生效中")
	var max_heat := unit.get_skill_max_heat(slot)
	if max_heat > 0.0:
		parts.append("热量 %.0f/%.0f" % [unit.get_skill_heat(slot), max_heat])
	if skill is IceSpikeSkill:
		parts.append("每枚 %.2f 秒 · 上限 %d 枚" % [
			(skill as IceSpikeSkill).charge_time, (skill as IceSpikeSkill).spike_count])
	elif skill is SupernovaSkill:
		parts.append("蓄满 %.2f 秒" % (skill as SupernovaSkill).get_charge_time())
	return " · ".join(parts)


func _format_seconds(value: float) -> String:
	var text := "%.2f" % value
	while text.contains(".") and (text.ends_with("0") or text.ends_with(".")):
		text = text.left(text.length() - 1)
	return text


func _status_suffix(unit: Unit) -> String:
	var parts := PackedStringArray()
	if unit.is_chilled():
		parts.append("寒冷 %.2f 秒" % unit.get_chill_time_left())
	if unit.is_frozen_state():
		parts.append("冰冻")
	if unit.is_burning():
		parts.append("灼伤 %.2f 秒" % unit.get_burn_time_left())
	if unit.is_stunned():
		parts.append("眩晕")
	if unit.is_invulnerable():
		parts.append("无敌")
	if unit.is_imbalanced():
		parts.append("失衡")
	if unit.is_action_locked():
		parts.append("动作锁定")
	if parts.is_empty():
		return ""
	return " · " + "、".join(parts)


func _refresh_controls() -> void:
	if _pause_button == null:
		return
	var paused := get_tree().paused
	_pause_button.text = "继续" if paused else "暂停"
	_pause_button.disabled = _stepping
	_step_button.disabled = not paused or _layout_mode or _stepping
	_speed_button.disabled = _stepping
	_speed_button.text = "速度 %sx" % str(_current_speed())
	_layout_button.set_pressed_no_signal(_layout_mode)
	_layout_button.text = "布置：开" if _layout_mode else "布置靶子"


func _on_pause_pressed() -> void:
	if _stepping:
		return
	if get_tree().paused:
		if _layout_mode:
			_layout_mode = false
			_drag_target = null
		get_tree().paused = false
	else:
		get_tree().paused = true
	_refresh_controls()


## 暂停时只推进两个物理帧：短暂解除暂停并在下一物理帧开始前重新暂停。
func _on_step_pressed() -> void:
	if _stepping or _layout_mode or not get_tree().paused:
		return
	_stepping = true
	_refresh_controls()
	get_tree().paused = false
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	get_tree().paused = true
	_stepping = false
	_refresh_controls()


func _on_speed_pressed() -> void:
	if _stepping:
		return
	_speed_index = (_speed_index + 1) % SPEED_OPTIONS.size()
	if _pitch != null and is_instance_valid(_pitch):
		_pitch.set_observation_time_scale(_current_speed())
	_refresh_controls()


func _on_reset_pressed() -> void:
	if _stepping or _pitch == null or not is_instance_valid(_pitch):
		return
	_drag_target = null
	_resetting = true
	_pitch.reset_skill_lab()
	_apply_enemy_imbalance()
	_resetting = false
	_snapshot_all_states()
	var reset_text := "── 已重置：站位、生命、冷却、热量、状态与临时效果恢复 ──"
	if _enemy_imbalanced:
		reset_text += "（敌方失衡开关保持开启）"
	_append_event(reset_text)
	_refresh_status()


func _on_clear_cooldown_pressed() -> void:
	if _pitch == null or _pitch.player == null:
		return
	for slot in range(_pitch.player.get_skill_slot_count()):
		_pitch.player.start_skill_cooldown(slot, 0.0)
	_append_event("已清空施放者两个技能栏位的冷却（不取消生效中的效果）")


## 无限冷却：每帧把施放者两个技能栏位的剩余冷却清零；生效中标记、行动锁、热量与蓄力规则不变。
func _apply_infinite_cooldown() -> void:
	if not _infinite_cooldown or _pitch == null or _pitch.player == null:
		return
	var caster := _pitch.player
	for slot in range(caster.get_skill_slot_count()):
		caster.start_skill_cooldown(slot, 0.0)
		if slot < _slot_prev.size() and not _slot_prev[slot].is_empty():
			# 记为零，避免下一帧把“无限冷却清零”误记成一次冷却结束。
			_slot_prev[slot]["cooldown"] = 0.0


## 当前试验场中的敌方靶子；未启用敌方靶子时返回 null。
func _skill_lab_enemy_unit() -> Unit:
	if _pitch == null or not is_instance_valid(_pitch):
		return null
	for unit in _pitch.get_skill_lab_units():
		if unit != null and unit != _pitch.player and unit.team == Unit.TEAM_ENEMY:
			return unit
	return null


## 敌方失衡开关开启时每帧确保敌方靶子处于 0 血失衡，不因恢复延迟自然退出或回血。
func _apply_enemy_imbalance() -> void:
	if not _enemy_imbalanced:
		return
	var enemy := _skill_lab_enemy_unit()
	if enemy != null:
		enemy.set_debug_imbalanced(true)


func _on_infinite_cd_toggled(pressed: bool) -> void:
	if _syncing_ui:
		return
	_infinite_cooldown = pressed
	if pressed:
		_apply_infinite_cooldown()
	_append_event("无限冷却：%s" % ("开" if pressed else "关"))
	_refresh_status()


func _on_layout_toggled(pressed: bool) -> void:
	if _syncing_ui:
		return
	_layout_mode = pressed
	if pressed:
		get_tree().paused = true
	else:
		_drag_target = null
	_refresh_controls()


func _on_caster_selected(index: int) -> void:
	if index < 0 or index >= _characters.size():
		return
	_commit_pending_id_inputs()
	_caster_index = index
	_caster_id = _characters[index].id
	_load_character_skills()
	_sync_skill_selectors()
	_create_pitch()
	_tune_notice = ""
	_refresh_tune_fields()
	_refresh_character_fields()


func _sync_skill_selectors() -> void:
	_syncing_ui = true
	for slot in range(_skill_selectors.size()):
		_skill_selectors[slot].select(_skill_option_index(_selected_skills[slot]))
	_syncing_ui = false


func _on_skill_selected(index: int, slot: int) -> void:
	if _syncing_ui or index < 0 or index >= _skill_options.size():
		return
	if slot < 0 or slot >= 2:
		return
	_selected_skills[slot] = _skill_options[index]
	# 顶部的两个技能选择同时就是当前角色的默认技能栏（D-142：可替换装备，不改角色其他属性）。
	var character := _find_character(_caster_id)
	if character != null and slot < character.skill_ids.size():
		var new_ids: Array[StringName] = character.skill_ids.duplicate()
		new_ids[slot] = _selected_skills[slot].id if _selected_skills[slot] != null else &""
		character.skill_ids = new_ids
		_character_dirty = true
	# 换技能后数值区自动跟着当前栏位走，不用再手动切换调整对象。
	_tune_slot = slot
	_syncing_ui = true
	if _tune_slot_option != null:
		_tune_slot_option.select(slot)
	_syncing_ui = false
	if _pitch == null or _pitch.player == null:
		return
	_pitch.player.replace_skill_slot(slot, _selected_skills[slot])
	_snapshot_slots()
	_append_event("切换技能：%s → %s" % [_slot_label(slot), _skill_display_name(_selected_skills[slot])])
	_tune_notice = "已应用：%s 的%s默认技能 = %s" % [
		_character_option_name(character), _slot_label(slot), _skill_display_name(_selected_skills[slot])]
	_refresh_tune_fields()


func _on_enemy_toggled(pressed: bool) -> void:
	if _syncing_ui:
		return
	_enemy_enabled = pressed
	_create_pitch()


## 敌方失衡开关：开启时把敌方靶子置为 0 血失衡并持续保持；关闭时恢复满血并退出失衡。
func _on_enemy_imbalance_toggled(pressed: bool) -> void:
	if _syncing_ui:
		return
	_enemy_imbalanced = pressed
	var enemy := _skill_lab_enemy_unit()
	if enemy == null:
		_append_event("敌方失衡：%s（未启用敌方靶子）" % ("开" if pressed else "关"))
		_refresh_status()
		return
	_resetting = true
	enemy.set_debug_imbalanced(pressed)
	_resetting = false
	_unit_prev[enemy] = _read_unit_status(enemy)
	_health_prev[enemy] = enemy.get_health()
	if pressed:
		_append_event("敌方失衡：开（%s 生命归零并保持失衡）" % enemy.display_name)
	else:
		_append_event("敌方失衡：关（%s 恢复满血并退出失衡）" % enemy.display_name)
	_refresh_status()


func _on_teammate_toggled(pressed: bool) -> void:
	if _syncing_ui:
		return
	_teammate_enabled = pressed
	_create_pitch()


## 全局快捷键：R 复位（随时可用，包括暂停与布置模式；文本框正在编辑词条时不触发，避免输入的字母触发复位）。
## 鼠标在球场区域滚动滚轮缩放视角、Alt+左键拖动平移视角（不旋转）；R 复位不重置视角。
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button_event := event as InputEventMouseButton
		if (
			button_event.pressed
			and button_event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]
		):
			_release_text_focus_outside(button_event.position)
		if _handle_view_pan_button(button_event):
			get_viewport().set_input_as_handled()
			return
		if _handle_view_zoom_input(button_event):
			get_viewport().set_input_as_handled()
			return
	elif event is InputEventMouseMotion and _handle_view_pan_motion(event as InputEventMouseMotion):
		get_viewport().set_input_as_handled()
		return
	var focus_owner := get_viewport().gui_get_focus_owner()
	if focus_owner is LineEdit or focus_owner is TextEdit:
		return
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if not key_event.pressed or key_event.echo:
			return
		if key_event.ctrl_pressed or key_event.alt_pressed or key_event.meta_pressed:
			return
		if key_event.physical_keycode == KEY_R or key_event.keycode == KEY_R:
			_on_reset_pressed()
			get_viewport().set_input_as_handled()


## 点击当前文本框或数值输入框以外的地方时释放焦点，触发提交与退出编辑。
func _release_text_focus_outside(click_position: Vector2) -> void:
	var focus_owner := get_viewport().gui_get_focus_owner()
	if focus_owner == null:
		return
	if not (focus_owner is LineEdit or focus_owner is TextEdit):
		return
	var focus_control := focus_owner as Control
	if focus_control == null:
		return
	if focus_control.get_global_rect().has_point(click_position):
		return
	focus_control.release_focus()


## 鼠标在球场区域滚动滚轮缩放视角：上滚拉近、下滚回到默认取景；右侧面板与文本框上的滚轮不处理。
func _handle_view_zoom_input(event: InputEventMouseButton) -> bool:
	if not event.pressed:
		return false
	var direction := 0
	if event.button_index == MOUSE_BUTTON_WHEEL_UP:
		direction = 1
	elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		direction = -1
	else:
		return false
	if not _lab_view_area().has_point(event.position):
		return false
	if get_viewport().gui_get_hovered_control() != null:
		return false
	var step := LAB_VIEW_ZOOM_STEP if direction > 0 else 1.0 / LAB_VIEW_ZOOM_STEP
	var next_zoom := clampf(_view_zoom * step, LAB_VIEW_ZOOM_MIN, LAB_VIEW_ZOOM_MAX)
	if is_equal_approx(next_zoom, _view_zoom):
		return true
	_view_zoom = next_zoom
	_apply_lab_view()
	return true


## Alt+左键在球场区域按下开始拖动平移视角，松开结束；右侧面板与文本框上的按下不拦截。
func _handle_view_pan_button(event: InputEventMouseButton) -> bool:
	if event.button_index != MOUSE_BUTTON_LEFT:
		return false
	if not event.pressed:
		if not _view_panning:
			return false
		_end_view_pan()
		return true
	if _view_panning:
		_view_pan_last_screen = event.position
		return true
	if not event.alt_pressed:
		return false
	if _pitch == null or not is_instance_valid(_pitch) or not _pitch.is_inside_tree():
		return false
	if not _lab_view_area().has_point(event.position):
		return false
	if get_viewport().gui_get_hovered_control() != null:
		return false
	_view_panning = true
	_view_pan_last_screen = event.position
	_begin_view_pan()
	return true


## Alt+左键拖动中按前后光标下的逻辑平面位移平移观察视角，保持抓取的地面点跟随光标；只移动不旋转。
func _handle_view_pan_motion(event: InputEventMouseMotion) -> bool:
	if not _view_panning:
		return false
	if (event.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
		_end_view_pan()
		return false
	if _pitch == null or not is_instance_valid(_pitch) or not _pitch.is_inside_tree():
		_end_view_pan()
		return false
	var from_plane: Variant = _pitch.screen_to_plane(_view_pan_last_screen, PitchProjection.CoordinateSpace.UI)
	var to_plane: Variant = _pitch.screen_to_plane(event.position, PitchProjection.CoordinateSpace.UI)
	_view_pan_last_screen = event.position
	if not (from_plane is Vector2 and to_plane is Vector2):
		return true
	_view_pan += (from_plane as Vector2) - (to_plane as Vector2)
	_pitch.set_observation_view_pan_offset(_view_pan)
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not _layout_mode or _pitch == null or not is_instance_valid(_pitch):
		return
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index != MOUSE_BUTTON_LEFT:
			return
		if button.pressed:
			var plane: Variant = _pitch.screen_to_plane(
				button.position,
				PitchProjection.CoordinateSpace.UI
			)
			if plane is Vector2:
				_begin_drag(plane as Vector2)
		else:
			_drag_target = null
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _drag_target != null:
		var motion := event as InputEventMouseMotion
		var plane: Variant = _pitch.screen_to_plane(
			motion.position,
			PitchProjection.CoordinateSpace.UI
		)
		if plane is Vector2:
			_drag_to(plane as Vector2)
		get_viewport().set_input_as_handled()


## 左键按下时选中最近的靶子或球；施放者不参与拖动。
func _begin_drag(world_position: Vector2) -> void:
	_drag_target = null
	var best := INF
	for unit in _pitch.get_skill_lab_units():
		if unit == _pitch.player:
			continue
		var distance := world_position.distance_to(unit.global_position)
		if distance <= unit.get_body_radius() + DRAG_PICK_PADDING and distance < best:
			best = distance
			_drag_target = unit
	if _pitch.ball != null:
		var ball_distance := world_position.distance_to(_pitch.ball.global_position)
		if ball_distance <= _pitch.ball.get_radius() + DRAG_PICK_PADDING + 2.0 and ball_distance < best:
			best = ball_distance
			_drag_target = _pitch.ball
	if _drag_target is Unit:
		# 拖走前清掉运动与持续状态；技能栏位与冷却保留。
		(_drag_target as Unit).reset_state()


## 拖动目标时夹在场地内部并留出目标半径；位置立即成为新的重置站位。
func _drag_to(world_position: Vector2) -> void:
	if _drag_target == null or not is_instance_valid(_drag_target):
		_drag_target = null
		return
	var margin := DRAG_FIELD_MARGIN
	if _drag_target is Unit:
		margin += (_drag_target as Unit).get_body_radius()
	elif _drag_target == _pitch.ball:
		margin += _pitch.ball.get_radius()
	var bounds := _pitch.field_bounds.grow(-margin)
	var clamped := Vector2(
		clampf(world_position.x, bounds.position.x, bounds.end.x),
		clampf(world_position.y, bounds.position.y, bounds.end.y))
	_pitch.set_skill_lab_home(_drag_target, clamped)
