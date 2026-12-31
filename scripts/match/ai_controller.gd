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
## 球在进攻方向上越过该进度阈值且已被对手控制时，副前锋转入回收。
const SUPPORT_COVER_PROGRESS := 0.15
## 球越过该进度阈值后，副前锋开始考虑抢二点/抢点。
const SUPPORT_REBOUND_PROGRESS := 0.5
## 球越过该进度阈值时无论球速都考虑抢点。
const SUPPORT_REBOUND_DEEP_PROGRESS := 0.7
## 球速达到参考球速的该比例时，视为快速运动中的二点球。
const SUPPORT_REBOUND_SPEED_RATIO := 0.3
## 门将接近目标点时的减速半径：越接近目标移动越慢，避免在慢速目标附近反复起步与停步。
const KEEPER_ARRIVE_RADIUS := 8.0
## 技能收益的统一通过线；低于它的技能不释放。普通击打可执行时按下面的击打基准比较。
const SKILL_MIN_ADVANTAGE := 0.55
## 本帧普通击打可执行时，技能必须超过的收益基准；避免为一个低收益技能放弃正常踢球。
## 让队友处理的固定收益；普通击打本身改用踢球策略给出的实际路线收益。
const TEAMMATE_DEFER_ADVANTAGE := 1.0
## 决策噪声的刷新周期；同一周期内同一候选的随机键保持不变，避免逐帧抖动。
const DECISION_EPOCH_SECONDS := 0.25
## 一次技能释放后，相同目的在接下来这段时间内获得很短的倾向加成。
const INTENT_HOLD_TIME := 0.9
const INTENT_HOLD_BONUS := 0.12
## 刚受伤后短时间内更倾向还手；只影响攻击性目的的小幅权重。
const RETALIATION_TIME := 1.2
const RETALIATION_BONUS := 0.10
## 爆炸范围折算为命中容错半径的比例；范围越大，同样角度误差越容易命中。
const PROJECTILE_AREA_FORGIVENESS := 0.6
## 多发连射按“至少一发命中”折算时的部分独立权重；不把多发误当成完全独立射击。
const SALVO_HIT_ATTEMPT_WEIGHT := 0.35
## 远程投射物冷却机会成本的收益上限，避免高冷却技能被过度折价。
const PROJECTILE_COOLDOWN_COST_CAP := 0.4

## 所属单位；由 Pitch 在生成单位时注入。
var unit: Unit

## 所属队伍与职责；由 Pitch 按重生点槽位注入。
var team: int = Team.OWN
var role: int = Role.FORWARD

## 该单位的初始重生点，用作回位/接应的基准位置。
var home_position := Vector2.ZERO

## 本帧是否被 TeamAI 选为球权认领者（主追球者，可能是门将）。
var is_primary_chaser := false

## 本帧输出的行动意图。
var intent := AiIntent.new()

## 最近一次决策选择的目标点；供调试显示使用。
var target_position := Vector2.ZERO

## 当前决策状态的中文描述；供调试显示使用。
var debug_state := "待机"

## 当前技能栏位的可用性描述（就绪或不可用原因）；供调试显示使用。
var debug_skill_state := "待机"

## 最近一次技能决策的描述；不随每帧刷新，重新开球时清空，供调试显示使用。
var debug_skill_action := ""

## 当前帧技能决策的文本摘要；供观察面板与调试显示使用。
var debug_skill_decision := ""

## 每个技能的最近一次决策分类键；按技能名索引，只在结果或原因变化时追加事件。
var _last_skill_decision_keys: Dictionary = {}

## 每个技能的当前决策摘要；按技能名索引，用于拼出 debug_skill_decision。
var _skill_decision_texts: Dictionary = {}

## 待 Pitch 取走的技能决策事件。
var _pending_skill_events: Array[Dictionary] = []

## 本帧各技能评估器提交的候选行动；统一按目的权重与温度抽样后只执行一项。
var _skill_offers: Array[Dictionary] = []

## AI 性格五轴，双极刻度 -5..+5、0 中性；由角色模板快照注入，仅影响 AI 的决策权重与温度。
var personality_aggression := 0.0
var personality_showmanship := 0.0
var personality_teamwork := 0.0
var personality_composure := 0.0
var personality_initiative := 0.0
## AI 能力四轴，取值 0..1（中性默认见 ABILITY_NEUTRAL）；与性格五轴、单位属性相互独立。
## 由 Pitch 在比赛侧解析后注入，控制器不读取 RunState 或 TournamentState。
var ability_reaction_speed := 0.5
var ability_observation := 0.5
var ability_decision := 0.5
var ability_execution_stability := 0.5
## 对手种子与赛事修正（仅观测；已合入上面的能力四轴；0 表示无赛事来源）。
var ability_opponent_seed := 0
var _ability_seed_modifier := Vector4.ZERO
var _ability_individual_offset := Vector4.ZERO
## 基础误差参数（由 Pitch 注入的原有敌方难度参数）；能力修正只在此基础上合并，重复应用不叠加。
var _base_prediction_error := 0.0
var _base_aim_error_radians := 0.0
## 能力解析后的派生倍率与决策误差幅度；只随能力/基础参数重算。
var _reaction_delay_scale := 1.0
var _contact_error_scale := 1.0
var _projectile_error_scale := 1.0
var _decision_error_sigma := 0.0
## 当前帧决策温度（供观察调试）；温度越高，越可能在接近的方案中选择非最高收益者。
var debug_decision_temperature := 0.0
## 本帧选中的候选在决策能力收益估计误差下的记录（只读观测；与性格权重、温度分开）。
var debug_decision_error_ratio := 0.0
var debug_decision_base_score := 0.0
var debug_decision_estimated_score := 0.0
var debug_decision_weighted_score := 0.0
## 短期意愿：上一技能目的与剩余的保持时间（秒）。
var _last_action_purpose := ""
var _intent_hold_left := 0.0
## 每个技能上一次未发原因文本；与去重键一起用于跳过重复的调试文本刷新。
var _last_skip_texts: Dictionary = {}
## 冷却中原因文本缓存（按栏位记录显示到十分位后的数值与文本），避免每帧做浮点格式化。
var _cooldown_text_cache: Dictionary = {}
## 同帧瞄准误差摆动缓存：时间、相位与敌方难度误差角。
var _aim_error_cached_time := -1.0
var _aim_error_cached_phase := 0.0
var _aim_error_cached_angle := 0.0
## 受伤后的短暂还手倾向；_last_health 只在单场/单控制器生命周期内使用。
var _retaliation_time_left := 0.0
var _last_health := -1.0

## AI 调参；由 Pitch 的 AI 分组参数注入。
var separation_distance := 36.0
var keeper_lane_limit := 72.0
var keeper_advance_limit := 48.0
## 门将站位纵深占“球到本方球门线距离”的比例。
var keeper_depth_ratio := 0.55
## 球朝本方球门运动时，门将纵深向门线回收的比例；只在球未到最大前压边界时生效。
var keeper_threat_depth_scale := 0.7
## 门将主动接球时，最多从当前位置移动的距离，单位：像素。
var keeper_challenge_range := 96.0
## 门将主动接球时允许离开本方球门线的最大纵深，单位：像素。
var keeper_challenge_depth := 160.0
## 门将出球时对线路与落点安全度的额外权重；越大越谨慎。
var keeper_route_safety_weight := 1.4
var support_advance := 80.0
## 前插深度按场地宽度取的比例；与 support_advance 取较大值。
var support_depth_fraction := 0.18
## 副前锋横向拉开的比例，按半场高度计算。
var support_width_fraction := 0.55
## 回收时从球到本方球门方向取点的比例。
var support_cover_fraction := 0.35
## 抢点时副前锋站在对方球门前的深度，按场地宽度比例计算。
var support_rebound_depth_fraction := 0.18
## 副前锋选位的最短保持时间，单位：秒。
var support_hold_time := 0.35
## 同一队当前球权认领者的控制器；由 TeamAI 每帧注入，供其他成员判断临时接管。
var team_primary_chaser: AiController
## 副前锋站位受球位置牵引的最大平移距离，单位：像素。
var support_ball_dead_zone := 64.0
## 副前锋临时接管普通击球时，允许比主追球者离球更远的容差，单位：像素。
var support_takeover_margin := 24.0
## 预测球速时按比例低估的幅度；0 表示完全准确。由能力与基础预测误差合并后的最终值。
var prediction_error := 0.0
## 瞄准方向上的摆动误差，单位：弧度；0 表示无误差。由能力与基础瞄准误差合并后的最终值。
var aim_error_radians := 0.0
## 射门判定的最大球到对方球门距离，单位：像素。
var shot_range := 220.0
## 射门评分中，越靠近对方球门越增加的比例权重。
var shot_proximity_bonus := 1.4
## 飞弹击球所需的最低球路评分；低于该值不发射。
var missile_min_ball_score := 1.0
## 飞弹攻击敌方角色时，目标与球的最大距离；0 表示不主动攻击角色。
var missile_enemy_ball_range := 96.0
## 所有 AI 的远程投射物（飞弹/爆裂飞弹/连射）预判不确定系数与执行误差；不改变技能实际数值。
var projectile_uncertainty := 0.35
var projectile_aim_error_radians := 0.025
var projectile_cooldown_cost_per_second := 0.035
## 重拳攻击敌方角色时，目标与球的最大距离；超过后不视为争球，0 表示不使用重拳。
var heavy_punch_ball_range := 96.0
## 加速的使用门槛：到当前移动目标的距离不小于该值时才释放，单位：像素。
var speed_boost_min_distance := 120.0
## 跳跃必须至少缩短到目标的距离多少才值得使用，单位：像素。
var jump_min_gain := 24.0
## 屏障只在球距本方球门不超过该距离时考虑，单位：像素。
var barrier_threat_distance := 260.0
## 屏障要求球朝本方球门运动的最小速度，单位：像素/秒。
var barrier_min_ball_speed := 20.0
## 传球判定的最大球到队友距离，单位：像素。
var pass_range := 260.0
## 判定踢球线路通畅所需的最小对手间距，单位：像素。
var kick_lane_clearance := 48.0
## 球进入攻击范围后至少等待多久再出脚，避免碰球瞬间就完成击球。
var contact_min_time := 0.08
## 球进入攻击范围后最多等待多久，超过后按当前触球质量强行出脚。
var contact_max_time := 0.25
## 攻击范围内视为“舒适击球点”的核心半径比例；球进入核心后不再等待。
var contact_core_ratio := 0.65
## 出脚所需的最低球路稳定度；球刚变向时会先等稳定度恢复。
var contact_stability_threshold := 0.85
## 触球质量最差时附加的最大方向误差，单位：弧度。
var contact_quality_error_radians := 0.6
## 触球质量最差时的击球力量倍率。
var contact_quality_power_min := 0.55
## 计算球速难度时的参考球速，单位：像素/秒。
var ball_speed_reference := 200.0
## 响应一次球被踢出事件的基础反应延迟，单位：秒。
var reaction_time := 0.08
## 按单位确定性错开的反应延迟范围，单位：秒；不引入随机数。
var reaction_spread := 0.08

## 瞄准误差的确定性摆动频率；不引入随机数，保证同一参数下可复现。
const AIM_ERROR_FREQUENCY := 2.3
## 触球质量误差的确定性摆动频率；与敌方难度误差错开。
const CONTACT_ERROR_FREQUENCY := 3.7
## 能力四轴中性值；中性默认沿用既有基础误差与反应参数，只保留很低的决策估计残余。
const ABILITY_NEUTRAL := 0.5
## 观察预判不足时额外增加的球速低估上限，以及高能力对基础预测误差的减免比例。
const ABILITY_MAX_PREDICTION_ERROR := 0.24
const ABILITY_PREDICTION_HIGH_RELIEF := 0.5
## 执行稳定不足时额外增加的瞄准摆动上限（弧度），以及高能力对基础瞄准误差的减免比例。
const ABILITY_MAX_AIM_ERROR_RADIANS := 0.10
const ABILITY_AIM_HIGH_RELIEF := 0.55
## 个人反应延迟倍率范围：低能力更慢、高能力更快；中性为 1。
const ABILITY_REACTION_SCALE_LOW := 1.7
const ABILITY_REACTION_SCALE_HIGH := 0.55
## 触球质量误差与投射物执行误差因子的倍率范围；中性为 1。
const ABILITY_CONTACT_ERROR_SCALE_LOW := 1.35
const ABILITY_CONTACT_ERROR_SCALE_HIGH := 0.75
const ABILITY_PROJECTILE_ERROR_SCALE_LOW := 1.3
const ABILITY_PROJECTILE_ERROR_SCALE_HIGH := 0.75
## 决策收益估计误差：低能力时的相对标准差上限与保留的残余下限，以及单候选最大偏差比例。
const ABILITY_DECISION_ERROR_SIGMA_MAX := 0.24
const ABILITY_DECISION_ERROR_SIGMA_MIN := 0.008
const ABILITY_DECISION_ERROR_MAX_RATIO := 0.35
## 性格双极刻度：-5..+5，0 中性；响应曲线中段平缓、两端更陡（|t|^1.5）。
const PERSONALITY_MIN := -5.0
const PERSONALITY_MAX := 5.0
const PERSONALITY_CURVE_POWER := 1.5
## 性格目的权重为对数系数（乘法对称，中性 1.0）；单候选总对数权重与最终倍率保持宽松上限。
const PERSONALITY_WEIGHT_LOG_LIMIT := 1.2
const PERSONALITY_MULTIPLIER_MIN := 0.2
const PERSONALITY_MULTIPLIER_MAX := 5.0
## 所有技能对表现欲的通用偏好系数；普通击打本身在目的表中带反向系数。
const PERSONALITY_SKILL_SHOWMANSHIP := 0.25
## 主动性对球权认领成本的对数倍率系数：正极更主动、负极更愿意让队友处理。
const INITIATIVE_CLAIM_LOG_COEFFICIENT := 0.65
## 目的权重表：通用目的 -> {性格轴: 对数系数}；覆盖全部评估器可能产出的目的。
const PERSONALITY_PURPOSE_WEIGHTS := {
	"射门": {"showmanship": 0.70, "aggression": 0.25},
	"范围爆发": {"showmanship": 0.70, "aggression": 0.25},
	"打血量": {"aggression": 0.70, "composure": -0.20},
	"打失衡": {"aggression": 0.70, "composure": -0.20},
	"追击": {"aggression": 0.70, "composure": -0.20},
	"压制防线": {"aggression": 0.70, "composure": -0.20},
	"争抢干扰": {"aggression": 0.70, "composure": -0.20},
	"争抢球权": {"aggression": 0.55, "teamwork": 0.30, "initiative": 0.25, "composure": -0.15},
	"抢占球权": {"aggression": 0.55, "teamwork": 0.30, "initiative": 0.25, "composure": -0.15},
	"推进": {"initiative": 0.60, "teamwork": 0.30, "aggression": 0.15},
	"解围": {"teamwork": 0.65, "composure": 0.30},
	"保护球门": {"teamwork": 0.65, "composure": 0.30},
	"挡球保护": {"teamwork": 0.65, "composure": 0.30},
	"回防": {"teamwork": 0.65, "composure": 0.30},
	"接应来球": {"teamwork": 0.50, "composure": 0.25, "initiative": 0.25},
	"前插接应": {"teamwork": 0.50, "composure": 0.25, "initiative": 0.25},
	"机动占位": {"teamwork": 0.50, "composure": 0.25, "initiative": 0.25},
	"回位": {"teamwork": 0.55, "composure": 0.30, "initiative": -0.15},
	"布置": {"teamwork": 0.50, "composure": 0.25, "initiative": 0.10},
	"布置火力": {"teamwork": 0.50, "composure": 0.25, "initiative": 0.10},
	"封锁球路": {"teamwork": 0.50, "composure": 0.25, "initiative": 0.10},
	"治疗支援": {"teamwork": 0.70, "composure": 0.25, "showmanship": -0.15},
	"范围冰冻": {"teamwork": 0.55, "composure": 0.30, "aggression": -0.20},
	"范围压制": {"teamwork": 0.55, "composure": 0.30, "aggression": -0.20},
	"穿刺压制": {"aggression": 0.60, "showmanship": 0.25},
	"灼伤压制": {"aggression": 0.60, "showmanship": 0.25},
	"远程压制": {"aggression": 0.60, "showmanship": 0.25},
	"突击压制": {"aggression": 0.60, "showmanship": 0.25},
	"穿透压制": {"aggression": 0.60, "showmanship": 0.25},
	"干扰": {"showmanship": 0.55, "aggression": 0.35},
	"来回干扰": {"showmanship": 0.55, "aggression": 0.35},
	"球路干扰": {"showmanship": 0.55, "aggression": 0.30},
	"回收球权": {"teamwork": 0.55, "aggression": 0.25, "initiative": 0.20},
	"团队加速": {"teamwork": 0.60, "initiative": 0.20},
	"普通击打": {"showmanship": -0.25},
	"团队让球": {"teamwork": 0.60, "initiative": -0.25, "composure": 0.10},
	"冲刺": {"aggression": 0.40, "showmanship": 0.20},
	"长距离机动": {"initiative": 0.45, "teamwork": 0.15},
	"拉拽干扰": {"aggression": 0.45, "initiative": 0.25},
	"移动": {"initiative": 0.45, "teamwork": 0.15},
}
## 冷静轴的温度与压力分段端点：中性 0 对齐旧 0.5 默认。
const PERSONALITY_TEMPERATURE_NEUTRAL := 0.265
const PERSONALITY_TEMPERATURE_CALM := 0.055
const PERSONALITY_TEMPERATURE_HOT := 0.56
const PERSONALITY_PRESSURE_NEUTRAL := 0.575
const PERSONALITY_PRESSURE_CALM := 0.25
const PERSONALITY_PRESSURE_HOT := 1.10
## 飞弹瞄准固定点迭代次数；少量迭代即可覆盖常见球速与目标移动。
const MISSILE_AIM_ITERATIONS := 6

## 技能评估顺序是 AI 优先级的一部分；每帧最多写入一个技能意图。
const MISSILE_EVALUATOR_SCRIPT := preload("res://scripts/match/ai/ai_missile_evaluator.gd")
const ROCKET_CHARGE_EVALUATOR_SCRIPT := preload("res://scripts/match/ai/ai_rocket_charge_evaluator.gd")
const SPRING_JUMP_EVALUATOR_SCRIPT := preload("res://scripts/match/ai/ai_spring_jump_evaluator.gd")
const SKILL_EVALUATOR_SCRIPTS := [
	MISSILE_EVALUATOR_SCRIPT,
	preload("res://scripts/match/ai/ai_barrier_evaluator.gd"),
	preload("res://scripts/match/ai/ai_heavy_punch_evaluator.gd"),
	preload("res://scripts/match/ai/ai_laser_evaluator.gd"),
	preload("res://scripts/match/ai/ai_cloud_hand_evaluator.gd"),
	preload("res://scripts/match/ai/ai_jump_evaluator.gd"),
	preload("res://scripts/match/ai/ai_speed_boost_evaluator.gd"),
	preload("res://scripts/match/ai/ai_butterfly_dance_evaluator.gd"),
	preload("res://scripts/match/ai/ai_supernova_evaluator.gd"),
	preload("res://scripts/match/ai/ai_burst_missile_evaluator.gd"),
	preload("res://scripts/match/ai/ai_hook_evaluator.gd"),
	preload("res://scripts/match/ai/ai_volley_evaluator.gd"),
	preload("res://scripts/match/ai/ai_flying_kick_evaluator.gd"),
	preload("res://scripts/match/ai/ai_hammer_swing_evaluator.gd"),
	preload("res://scripts/match/ai/ai_sweep_leg_evaluator.gd"),
	preload("res://scripts/match/ai/ai_flail_smash_evaluator.gd"),
	ROCKET_CHARGE_EVALUATOR_SCRIPT,
	preload("res://scripts/match/ai/ai_overdrive_evaluator.gd"),
	preload("res://scripts/match/ai/ai_deploy_turret_evaluator.gd"),
	preload("res://scripts/match/ai/ai_shield_bash_evaluator.gd"),
	preload("res://scripts/match/ai/ai_ice_spike_evaluator.gd"),
	preload("res://scripts/match/ai/ai_ice_ring_evaluator.gd"),
	preload("res://scripts/match/ai/ai_wind_blade_evaluator.gd"),
	preload("res://scripts/match/ai/ai_lightning_strike_evaluator.gd"),
	preload("res://scripts/match/ai/ai_heal_bomb_evaluator.gd"),
	preload("res://scripts/match/ai/ai_ignite_evaluator.gd"),
	preload("res://scripts/match/ai/ai_light_blade_evaluator.gd"),
	preload("res://scripts/match/ai/ai_slime_launch_evaluator.gd"),
	preload("res://scripts/match/ai/ai_balloon_evaluator.gd"),
	SPRING_JUMP_EVALUATOR_SCRIPT,
	preload("res://scripts/match/ai/ai_boomerang_ring_evaluator.gd"),
	preload("res://scripts/match/ai/ai_rolling_attack_evaluator.gd"),
	preload("res://scripts/match/ai/ai_tofu_fortress_evaluator.gd"),
	preload("res://scripts/match/ai/ai_summon_dog_evaluator.gd"),
	preload("res://scripts/match/ai/ai_bat_swarm_evaluator.gd"),
	preload("res://scripts/match/ai/ai_wind_bomb_evaluator.gd"),
	preload("res://scripts/match/ai/ai_star_fall_evaluator.gd"),
	preload("res://scripts/match/ai/ai_shock_enchant_evaluator.gd"),
	preload("res://scripts/match/ai/ai_rolling_log_evaluator.gd"),
	preload("res://scripts/match/ai/ai_tractor_beam_evaluator.gd"),
	preload("res://scripts/match/ai/ai_cotton_bomb_evaluator.gd"),
	preload("res://scripts/match/ai/ai_gravity_well_evaluator.gd"),
	preload("res://scripts/match/ai/ai_ball_chase_dash_evaluator.gd"),
	preload("res://scripts/match/ai/ai_reflect_field_evaluator.gd"),
	preload("res://scripts/match/ai/ai_blizzard_evaluator.gd"),
	preload("res://scripts/match/ai/ai_substitute_evaluator.gd"),
	preload("res://scripts/match/ai/ai_devour_evaluator.gd"),
]

## 球被踢出后的个人反应计时。
var _reaction_left := 0.0
## 已响应的最近一次球事件序号，以及每个单位确定性的反应错开量。
var _last_ball_event_id := 0
var _reaction_offset := 0.0
## 反应期间沿用上一帧的移动方向，避免突然停住。
var _last_move_direction := Vector2.ZERO

## 按固定优先级排列的技能评估器；每次创建控制器时各实例化一次。
var _skill_evaluators: Array[AiSkillEvaluator] = []
## 与评估器数组同索引的采样键；只在性能细分开启时使用，避免每帧拼接字符串。
var _perf_eval_keys: Array[String] = []
var _perf_charge_keys: Array[String] = []
var _missile_evaluator: AiSkillEvaluator
var _rocket_charge_evaluator: AiSkillEvaluator
var _spring_jump_evaluator: AiSkillEvaluator
## 走位与普通击球策略各自持有自己的短期状态，控制器只负责输出意图。
var _move_policy := AiMovePolicy.new()
var _kick_policy := AiKickPolicy.new()

func _init() -> void:
	_move_policy.bind(self)
	_kick_policy.bind(self)
	for script in SKILL_EVALUATOR_SCRIPTS:
		var evaluator := script.new() as AiSkillEvaluator
		evaluator.bind(self)
		_skill_evaluators.append(evaluator)
		var evaluator_name := (script as Script).resource_path.get_file().trim_suffix(".gd")
		_perf_eval_keys.append("eval|" + evaluator_name)
		_perf_charge_keys.append("charge|" + evaluator_name)
		if script == MISSILE_EVALUATOR_SCRIPT:
			_missile_evaluator = evaluator
		elif script == ROCKET_CHARGE_EVALUATOR_SCRIPT:
			_rocket_charge_evaluator = evaluator
		elif script == SPRING_JUMP_EVALUATOR_SCRIPT:
			_spring_jump_evaluator = evaluator

## 从角色模板快照注入 AI 性格；不修改角色数值、技能或输入。
func configure_personality(
	aggression: float, showmanship: float, teamwork: float, composure: float,
	initiative: float = 0.0
) -> void:
	personality_aggression = clampf(aggression, PERSONALITY_MIN, PERSONALITY_MAX)
	personality_showmanship = clampf(showmanship, PERSONALITY_MIN, PERSONALITY_MAX)
	personality_teamwork = clampf(teamwork, PERSONALITY_MIN, PERSONALITY_MAX)
	personality_composure = clampf(composure, PERSONALITY_MIN, PERSONALITY_MAX)
	personality_initiative = clampf(initiative, PERSONALITY_MIN, PERSONALITY_MAX)


## 单轴双极性格值归一化为 -1..1 的响应强度：中段平缓、两端更陡；0 严格中性。
func get_personality_unit(axis: String) -> float:
	var value := 0.0
	match axis:
		"aggression":
			value = personality_aggression
		"showmanship":
			value = personality_showmanship
		"teamwork":
			value = personality_teamwork
		"composure":
			value = personality_composure
		"initiative":
			value = personality_initiative
	var t := clampf(value / PERSONALITY_MAX, -1.0, 1.0)
	if is_zero_approx(t):
		return 0.0
	return signf(t) * pow(absf(t), PERSONALITY_CURVE_POWER)


## 主动性轴对应的球权认领倍率；中性 1，正极更主动，负极更愿意让队友处理。
func get_claim_priority() -> float:
	return exp(INITIATIVE_CLAIM_LOG_COEFFICIENT * get_personality_unit("initiative"))


## 注入基础预测/瞄准误差（原有敌方难度参数）；与能力修正分开保存，重复调用不叠加。
func configure_error_bases(prediction_error_base: float, aim_error_base: float) -> void:
	_base_prediction_error = clampf(prediction_error_base, 0.0, 1.0)
	_base_aim_error_radians = maxf(aim_error_base, 0.0)
	refresh_ability_effects()


## 注入四轴能力与赛事修正；能力已由 Pitch 解析，本方法只合并到统一误差链路，不读取 Run/赛事状态。
func configure_abilities(
	reaction_speed: float, observation: float, decision: float, execution_stability: float,
	opponent_seed: int = 0, seed_modifier: Vector4 = Vector4.ZERO,
	individual_offset: Vector4 = Vector4.ZERO
) -> void:
	ability_reaction_speed = clampf(reaction_speed, 0.0, 1.0)
	ability_observation = clampf(observation, 0.0, 1.0)
	ability_decision = clampf(decision, 0.0, 1.0)
	ability_execution_stability = clampf(execution_stability, 0.0, 1.0)
	ability_opponent_seed = maxi(opponent_seed, 0)
	_ability_seed_modifier = seed_modifier
	_ability_individual_offset = individual_offset
	refresh_ability_effects()


## 由基础参数与能力四轴重新计算最终个人反应/预测/瞄准/触球/决策误差。
## 始终从基础值重算，避免同一能力修正被重复叠加。
func refresh_ability_effects() -> void:
	var observation := clampf(ability_observation, 0.0, 1.0)
	var observation_low := clampf((ABILITY_NEUTRAL - observation) * 2.0, 0.0, 1.0)
	var observation_high := clampf((observation - ABILITY_NEUTRAL) * 2.0, 0.0, 1.0)
	prediction_error = clampf(
		_base_prediction_error * (1.0 - observation_high * ABILITY_PREDICTION_HIGH_RELIEF)
		+ observation_low * ABILITY_MAX_PREDICTION_ERROR,
		0.0, 1.0)

	var execution := clampf(ability_execution_stability, 0.0, 1.0)
	var execution_low := clampf((ABILITY_NEUTRAL - execution) * 2.0, 0.0, 1.0)
	var execution_high := clampf((execution - ABILITY_NEUTRAL) * 2.0, 0.0, 1.0)
	aim_error_radians = clampf(
		_base_aim_error_radians * (1.0 - execution_high * ABILITY_AIM_HIGH_RELIEF)
		+ execution_low * ABILITY_MAX_AIM_ERROR_RADIANS,
		0.0, 1.5)
	_contact_error_scale = (
		1.0
		+ execution_low * (ABILITY_CONTACT_ERROR_SCALE_LOW - 1.0)
		+ execution_high * (ABILITY_CONTACT_ERROR_SCALE_HIGH - 1.0))
	_projectile_error_scale = (
		1.0
		+ execution_low * (ABILITY_PROJECTILE_ERROR_SCALE_LOW - 1.0)
		+ execution_high * (ABILITY_PROJECTILE_ERROR_SCALE_HIGH - 1.0))

	var reaction := clampf(ability_reaction_speed, 0.0, 1.0)
	var reaction_low := clampf((ABILITY_NEUTRAL - reaction) * 2.0, 0.0, 1.0)
	var reaction_high := clampf((reaction - ABILITY_NEUTRAL) * 2.0, 0.0, 1.0)
	_reaction_delay_scale = (
		1.0
		+ reaction_low * (ABILITY_REACTION_SCALE_LOW - 1.0)
		+ reaction_high * (ABILITY_REACTION_SCALE_HIGH - 1.0))

	var decision := clampf(ability_decision, 0.0, 1.0)
	_decision_error_sigma = (
		ABILITY_DECISION_ERROR_SIGMA_MIN
		+ (ABILITY_DECISION_ERROR_SIGMA_MAX - ABILITY_DECISION_ERROR_SIGMA_MIN)
		* pow(1.0 - decision, 4.0))


## 最终个人反应延迟：基础反应时间与确定性错开量按能力倍率缩放；中性默认等于原值。
func get_personal_reaction_delay() -> float:
	return maxf((maxf(reaction_time, 0.0) + _reaction_offset) * _reaction_delay_scale, 0.0)


## 执行稳定性对触球质量误差的缩放倍率；只读观测。
func get_contact_error_scale() -> float:
	return _contact_error_scale


## 决策能力对应的收益估计误差幅度（相对标准差）；与冷静温度独立。
func get_decision_error_sigma() -> float:
	return _decision_error_sigma


func get_ability_seed_modifier_dict() -> Dictionary:
	return {
		"reaction_speed": _ability_seed_modifier.x,
		"observation": _ability_seed_modifier.y,
		"decision": _ability_seed_modifier.z,
		"execution_stability": _ability_seed_modifier.w,
	}


func get_ability_individual_offset_dict() -> Dictionary:
	return {
		"reaction_speed": _ability_individual_offset.x,
		"observation": _ability_individual_offset.y,
		"decision": _ability_individual_offset.z,
		"execution_stability": _ability_individual_offset.w,
	}


## 供 AI 调试与观察场读取的性格/当前温度摘要；只读，不参与决策。
func get_personality_debug_text() -> String:
	return "性格 好斗%.1f 表现%.1f 团队%.1f 冷静%.1f 主动%.1f · 温度%.2f" % [
		personality_aggression, personality_showmanship,
		personality_teamwork, personality_composure, personality_initiative,
		debug_decision_temperature]


## 供 AI 调试与观察场读取的能力与最终误差摘要；只读，不参与决策。
func get_ability_debug_text() -> String:
	return "能力 反应%.2f 预判%.2f 决策%.2f 执行%.2f · 反应延迟%.3fs 预测误差%.2f 瞄准误差%.3f 决策σ%.2f" % [
		ability_reaction_speed, ability_observation, ability_decision, ability_execution_stability,
		get_personal_reaction_delay(), prediction_error, aim_error_radians, _decision_error_sigma]


## 供观察场读取的短期决策状态；只读，不参与决策。
func get_intent_hold_left() -> float:
	return _intent_hold_left


## 上一次选中技能的目的；只读，空字符串表示没有短期意愿。
func get_intent_purpose() -> String:
	return _last_action_purpose


## 受伤后还手倾向的剩余时间；只读，不参与其他逻辑。
func get_retaliation_time_left() -> float:
	return _retaliation_time_left


## 门将当前符合主动接球条件时的接球点；不满足返回 Vector2.INF。供 TeamAI 动态认领比较，不改变门将站位。
func get_keeper_claim_target(world: WorldView, self_state: WorldView.UnitSnapshot) -> Vector2:
	return _move_policy.keeper_claim_target(world, self_state)


## 门将主动接球估算：包含路径到达成本 effective_distance 与不可达/预算/范围原因，供 TeamAI 认领统一比较。
func get_keeper_claim_estimate(world: WorldView, self_state: WorldView.UnitSnapshot) -> Dictionary:
	return _move_policy.keeper_claim_estimate(world, self_state)


## 当前路径跟随状态的只读调试信息；供 AI 观察场显示，不参与决策。
func get_path_debug() -> Dictionary:
	return _move_policy.get_path_debug()


## 队伍刷新间隔等决策保持帧：不重新选择目标、技能或击打，只沿既有路径安全推进移动意图。
func hold_movement(world: WorldView, delta: float, track_progress: bool = true) -> void:
	var self_state := world.find_unit(unit)
	if self_state == null:
		intent.move_direction = Vector2.ZERO
		return
	if self_state.rocket_charge_active or (unit != null and unit.is_chained_jump_active()):
		intent.move_direction = Vector2.ZERO
		return
	var perf := world.perf
	var started_us := Time.get_ticks_usec() if perf != null else 0
	_move_policy.update_held(world, self_state, delta, track_progress)
	if perf != null:
		perf.record("move", Time.get_ticks_usec() - started_us)
	_last_move_direction = intent.move_direction


## 重新开球/冻结时清空控制状态，单位由 Pitch 复位。
func reset() -> void:
	intent.reset()
	is_primary_chaser = false
	team_primary_chaser = null
	debug_state = "待机"
	debug_skill_state = "待机"
	debug_skill_action = ""
	debug_skill_decision = ""
	_last_skill_decision_keys.clear()
	_skill_decision_texts.clear()
	_pending_skill_events.clear()
	_skill_offers.clear()
	debug_decision_temperature = 0.0
	debug_decision_error_ratio = 0.0
	debug_decision_base_score = 0.0
	debug_decision_estimated_score = 0.0
	debug_decision_weighted_score = 0.0
	_last_action_purpose = ""
	_intent_hold_left = 0.0
	_retaliation_time_left = 0.0
	_last_health = -1.0
	_move_policy.reset()
	_kick_policy.reset()
	_reaction_left = 0.0
	_last_ball_event_id = 0
	_last_move_direction = Vector2.ZERO
	_reaction_offset = _compute_reaction_offset()
	if unit != null:
		target_position = unit.global_position

## 按出生点槽位、职责与队伍生成确定性的反应错开量，让各 AI 不在同一帧响应。
func _compute_reaction_offset() -> float:
	if reaction_spread <= 0.0:
		return 0.0
	var seed_value := absf(home_position.x * 0.0137 + home_position.y * 0.0289 + float(team) * 0.173 + float(role) * 0.097)
	return fposmod(seed_value, 1.0) * reaction_spread

## 每物理帧决策一次：门将、主追球者和接应前锋分别处理移动，再在攻击范围内选择踢球方向。
func update(world: WorldView, delta: float) -> void:
	intent.reset()
	var self_state := world.find_unit(unit)
	if self_state == null:
		debug_state = "无快照"
		return
	var perf := world.perf
	var started_us := 0

	var step := maxf(delta, 0.0)
	_intent_hold_left = maxf(_intent_hold_left - step, 0.0)
	_retaliation_time_left = maxf(_retaliation_time_left - step, 0.0)
	if _last_health >= 0.0 and self_state.health < _last_health - 0.01:
		_retaliation_time_left = RETALIATION_TIME
	_last_health = self_state.health

	started_us = Time.get_ticks_usec() if perf != null else 0
	_refresh_skill_debug(self_state)
	if perf != null:
		perf.record("skill_debug", Time.get_ticks_usec() - started_us)
	target_position = self_state.position

	# 按住蓄力由对应评估器逐帧接管（逐步转向、蓄满即松开）；不进入反应延迟与统一择优。
	started_us = Time.get_ticks_usec() if perf != null else 0
	var hold_controlled := _update_charging_skills(world, self_state)
	if perf != null:
		perf.record("charging", Time.get_ticks_usec() - started_us)

	# 弹簧连跳空中：每帧按最新局面重新决定下一跳的落点，落地时运行时读取这份目标。
	if unit.is_chained_jump_active():
		started_us = Time.get_ticks_usec() if perf != null else 0
		_update_chained_jump_decision(world, self_state, step)
		if perf != null:
			perf.record("chained_jump", Time.get_ticks_usec() - started_us)
		return

	# 冲撞中优先判断能否撞到人：能撞到就继续冲撞，不主动停下打球。
	# 火箭冲撞不影响近战技能释放：能撞到人时只额外评估近战词条技能，让它们与冲撞并行；
	# 不能撞到人时仍可停止击球或尝试其他技能；减速期间继续评估蓄力释放与其他技能。
	if self_state.rocket_charge_active:
		started_us = Time.get_ticks_usec() if perf != null else 0
		var prioritize_hit := _rocket_charge_evaluator.update_active(world, self_state)
		if perf != null:
			perf.record("rocket_active", Time.get_ticks_usec() - started_us)
		_last_move_direction = Vector2.ZERO
		if not hold_controlled:
			_try_use_skills(world, self_state, prioritize_hit)
		return

	_update_reaction(world, delta)
	# 取消蓄力通常是为了当帧让普通击打接管（例如球滚到脚边或逼近本方球门），此时不让反应延迟再拦住出脚。
	if hold_controlled and intent.cancel_skill_charge:
		_reaction_left = 0.0
	if _reaction_left > 0.0:
		# 仅沿已有路径继续推进并校验安全，不为新局面重新选择目标。
		_move_policy.update_held(world, self_state, delta, true)
		_last_move_direction = intent.move_direction
		if not hold_controlled:
			debug_state = "反应中"
		if _missile_evaluator.has_skill(self_state):
			_report_skill_decision(world, "飞弹", false, "", 0.0, 0.0, "reaction", "反应中")
		return

	started_us = Time.get_ticks_usec() if perf != null else 0
	_move_policy.update(world, self_state, delta)
	if perf != null:
		perf.record("move", Time.get_ticks_usec() - started_us)
	started_us = Time.get_ticks_usec() if perf != null else 0
	_kick_policy.strike_if_possible(world, self_state, delta, _can_strike_ball(world, self_state))
	if perf != null:
		perf.record("kick", Time.get_ticks_usec() - started_us)
	if hold_controlled:
		# 走位与普通击球策略仍可运行，但显示保留蓄力评估器的文本，且本帧不再统一择优技能。
		debug_state = debug_skill_action
	else:
		_try_use_skills(world, self_state)
	_last_move_direction = intent.move_direction


## 弹簧连跳的逐跳决策：仍用通用走位策略给出当前移动目标，再据此重新选下一跳落点。
## 空中不能移动或使用其他技能，因此只写入单位上的下一跳目标并结束本帧决策。
func _update_chained_jump_decision(
	world: WorldView, self_state: WorldView.UnitSnapshot, delta: float
) -> void:
	_move_policy.update(world, self_state, delta)
	intent.move_direction = Vector2.ZERO
	if _spring_jump_evaluator == null:
		return
	for slot in range(self_state.skills.size()):
		var spring := self_state.skills[slot] as SpringJumpSkill
		if spring == null:
			continue
		var offset: Vector2 = _spring_jump_evaluator.call(
			"choose_chained_hop_offset", world, self_state, spring,
			unit.get_chained_jump_hops_left())
		unit.set_chained_jump_ai_offset(offset)
		debug_state = "弹簧连跳中"
		debug_skill_action = "%s·重新选落点" % spring.name
		return


## 刷新技能栏位的调试描述：列出每个已装备栏位是否就绪，或当前不可用的原因。
## 只用于观测，不写入技能意图。
func _refresh_skill_debug(self_state: WorldView.UnitSnapshot) -> void:
	var parts := PackedStringArray()
	for slot in range(self_state.skill_ids.size()):
		if self_state.skill_ids[slot] == &"":
			continue
		var skill_name := String(self_state.skill_ids[slot])
		if slot < self_state.skill_names.size() and not self_state.skill_names[slot].is_empty():
			skill_name = self_state.skill_names[slot]
		var reason := _skill_block_reason(self_state, slot)
		parts.append("%s:%s" % [skill_name, "就绪" if reason.is_empty() else reason])
	debug_skill_state = "无技能" if parts.is_empty() else " / ".join(parts)

## 技能栏位的硬门槛：返回空字符串表示当前可用，否则返回不可用原因。
## 只检查单位自身状态；目标、方向、地形与队伍机会由各技能的具体策略继续检查。
func _skill_block_reason(self_state: WorldView.UnitSnapshot, slot: int) -> String:
	if slot < 0 or slot >= self_state.skill_ids.size() or slot >= self_state.skill_active.size() or slot >= self_state.skill_cooldown_left.size():
		return "无栏位"
	if slot < self_state.skill_charging.size() and self_state.skill_charging[slot]:
		return "蓄力中"
	if self_state.skill_use_blocked:
		return "跳跃中" if self_state.invulnerable else "行动锁定"
	if self_state.skill_ids[slot] == &"":
		return "空栏位"
	if self_state.skill_active[slot]:
		return "生效中"
	if self_state.skill_cooldown_left[slot] > 0.0:
		var cooldown := self_state.skill_cooldown_left[slot]
		var rounded_tenths := int(round(cooldown * 10.0))
		var cached: Dictionary = _cooldown_text_cache.get(slot, {})
		if int(cached.get("tenths", -1)) == rounded_tenths:
			return String(cached.get("text", ""))
		var text := "冷却%.1fs" % cooldown
		_cooldown_text_cache[slot] = {"tenths": rounded_tenths, "text": text}
		return text

	var skill := self_state.skills[slot] if slot < self_state.skills.size() else null
	if skill is OverdriveSkill and slot < self_state.skill_heat.size():
		var overdrive := skill as OverdriveSkill
		if self_state.skill_heat[slot] + 0.0001 < maxf(overdrive.activation_cost, 0.0):
			return "热量%.0f/%.0f" % [self_state.skill_heat[slot], maxf(overdrive.max_heat, 0.0)]
	if skill is DeployTurretSkill:
		var max_turrets := (skill as DeployTurretSkill).max_active_turrets
		if max_turrets > 0 and self_state.active_turret_count >= max_turrets:
			return "已有炮台"
	if skill is SummonDogSkill:
		var max_dogs := maxi((skill as SummonDogSkill).max_active_dogs, 1)
		if self_state.active_dog_count >= max_dogs:
			return "已有狗狗"
	if (
		self_state.rocket_charge_active
		and skill != null
		and skill.has_tag(Skill.TAG_MELEE)
		and skill.has_tag(Skill.TAG_MOVEMENT)
	):
		return "冲撞中位移近战禁用"
	return ""

## 更新个人反应：球被踢出后，其他 AI 按自己的延迟响应新球路；
## 踢球者本人知道自己的出球方向，不进入反应延迟，下一帧即可继续按新球路行动。
func _update_reaction(world: WorldView, delta: float) -> void:
	var step := maxf(delta, 0.0)
	_reaction_left = maxf(_reaction_left - step, 0.0)

	if world.ball_event_id == _last_ball_event_id:
		return
	_last_ball_event_id = world.ball_event_id
	if world.ball_last_kicker == unit:
		_reaction_left = 0.0
		return
	_reaction_left = maxf(_reaction_left, get_personal_reaction_delay())

## 我方进攻方向为右（+1），敌方为左（-1）。
func _attack_sign() -> float:
	return 1.0 if team == Team.OWN else -1.0

## 评估器提交一个候选行动：不直接写意图，由 _try_use_skills 统一比较收益后择优执行。
## floor 是该行动的最低收益通过线，ball_contact 表示该方案的主要目的是处理球（团队让球语义）。
## actual_ball_contact 描述这次出手实际预计会怎样碰到球（附带击球也算），只用于自家球门风险与球路结算，
## 不参与团队让球判断；一个方向只提交一个候选，打人与击球的收益必须合并在同一个 value 里。
func _offer_skill(
	slot: int, direction: Vector2, skill_name: String, target_label: String,
	purpose: String, value: float, action_text: String, floor: float = SKILL_MIN_ADVANTAGE,
	ball_contact: bool = false, release: bool = false,
	actual_ball_contact: ActualBallContact = null, contributions: Array = []
) -> void:
	_skill_offers.append({
		"slot": slot,
		"direction": direction,
		"skill_name": skill_name,
		"target_label": target_label,
		"purpose": purpose,
		"value": value,
		"raw_value": value,
		"action_text": action_text,
		"floor": floor,
		"ball_contact": ball_contact,
		"release": release,
		"actual_ball_contact": actual_ball_contact,
		"contributions": contributions,
	})


## 逐帧处理正在进行的按住蓄力：由对应评估器接管瞄准与松开。
## 返回 true 表示本帧已有蓄力被接管，调用方本次不再评估其他技能候选。
func _update_charging_skills(world: WorldView, self_state: WorldView.UnitSnapshot) -> bool:
	var perf := world.perf
	var detailed := perf != null and perf.detailed_evaluators
	for index in range(_skill_evaluators.size()):
		var started_us := Time.get_ticks_usec() if detailed else 0
		var handled := _skill_evaluators[index].handle_charge(world, self_state)
		if detailed:
			perf.record(_perf_charge_keys[index], Time.get_ticks_usec() - started_us)
		if handled:
			return true
	return false


## 蓄力评估器直接请求松开：方向传零向量，由运行时沿用蓄力期间逐步转到的当前实际瞄准方向。
## 蓄满后的松开不再参与收益比较、性格权重或反应延迟，避免被其他候选长期压住而不松手。
func _request_charge_release(
	world: WorldView, slot: int, skill_name: String, target_label: String,
	purpose: String, score: float, action_text: String,
	actual_ball_contact: ActualBallContact = null
) -> void:
	intent.skill_slot = slot
	intent.skill_direction = Vector2.ZERO
	intent.skill_release = true
	intent.strike = false
	intent.strike_direction = Vector2.ZERO
	intent.power_scale = 1.0
	debug_skill_action = action_text
	debug_state = action_text
	_report_skill_decision(world, skill_name, true, target_label, score, 0.0, "", "", purpose)
	if not _pending_skill_events.is_empty():
		# 蓄满松开不走抽样：加权收益等于原始收益，温度记为 0，便于观察场与普通择优区分。
		var event: Dictionary = _pending_skill_events[_pending_skill_events.size() - 1]
		event["raw_score"] = score
		event["risk_adjusted_score"] = score
		event["weighted_score"] = score
		event["temperature"] = 0.0
		# 释放链路本身不受球路风险影响（D-153）；这里只记录松开瞬间的实际球接触与风险，供观察与回溯。
		var contact := actual_ball_contact
		event["ball_contact_expected"] = contact != null and contact.expected
		event["ball_contact_kind"] = contact.kind if contact != null else 0
		event["ball_contact_purpose"] = contact.purpose if contact != null else ""
		event["risk_counted"] = false
		if contact != null and contact.has_contact():
			event["actual_ball_contact_desc"] = contact.describe()
			var risk := world.assess_own_goal_risk(contact, _own_goal_position(world), team)
			event["risk_confidence"] = float(risk.get("confidence", 0.0))
			event["own_goal_hard"] = bool(risk.get("hard", false))
			if bool(risk.get("expected", false)):
				event["risk_penalty"] = 0.0
				event["risk_reason"] = String(risk.get("reason", "球路风险"))


## 收集本帧所有可用技能的候选行动，再与普通击打/让队友击球一起按目的权重与温度抽样一项。
## 原始收益低于 floor 的候选仍不参与（目的不成立或收益不足）；性格只影响合格方案间的倾向与稳定性。
## melee_only 为真时只收集近战词条技能，供火箭冲撞能继续撞人时放行并行近战。
func _try_use_skills(
	world: WorldView, self_state: WorldView.UnitSnapshot, melee_only: bool = false
) -> void:
	var perf := world.perf
	var started_us := Time.get_ticks_usec() if perf != null else 0
	_evaluate_skills(world, self_state, melee_only)
	if perf != null:
		perf.record("skills", Time.get_ticks_usec() - started_us)


func _evaluate_skills(
	world: WorldView, self_state: WorldView.UnitSnapshot, melee_only: bool = false
) -> void:
	_skill_offers.clear()
	debug_decision_error_ratio = 0.0
	debug_decision_base_score = 0.0
	debug_decision_estimated_score = 0.0
	debug_decision_weighted_score = 0.0
	var decision_sigma := get_decision_error_sigma()
	var perf := world.perf
	var detailed := perf != null and perf.detailed_evaluators
	for index in range(_skill_evaluators.size()):
		var evaluator := _skill_evaluators[index]
		if melee_only and not evaluator.has_melee_skill(self_state):
			continue
		var started_us := Time.get_ticks_usec() if detailed else 0
		evaluator.evaluate(world, self_state)
		if detailed:
			perf.record(_perf_eval_keys[index], Time.get_ticks_usec() - started_us)

	var candidates: Array[Dictionary] = []
	for offer_index in range(_skill_offers.size()):
		var offer: Dictionary = _skill_offers[offer_index]
		# 共享球路风险在 floor 比较之前生效：硬风险直接排除，软风险先扣分再比门槛。
		var risk_started_us := Time.get_ticks_usec() if perf != null else 0
		_apply_own_goal_risk(world, offer)
		if perf != null:
			perf.record("own_goal_risk", Time.get_ticks_usec() - risk_started_us)
		if bool(offer.get("own_goal_hard", false)):
			continue
		var raw := float(offer["value"])
		if raw + 0.0001 < float(offer.get("floor", 0.0)):
			continue
		candidates.append({
			"kind": "skill",
			"offer_index": offer_index,
			"raw": raw,
			"key": "技能|%s|%s|%s|%d" % [
				String(offer["skill_name"]), String(offer["purpose"]),
				String(offer["target_label"]), int(offer["slot"])],
		})

	var has_active_charge := self_state.skill_charging.has(true)
	# 普通击打收益读取踢球策略本帧已选定的同一路线方案，不再用固定基线；执行仍只用这份意图。
	var strike_payoff := _kick_policy.get_strike_payoff()
	var strike_available := (
		intent.strike
		and strike_payoff > 0.0
		and not self_state.rocket_charge_active
		and not has_active_charge)
	if strike_available:
		candidates.append({
			"kind": "strike", "raw": strike_payoff, "key": "普通击打"})
	elif not has_active_charge and _teammate_can_strike_ball(world):
		var has_ball_offer := false
		for candidate in candidates:
			var ball_offer: Dictionary = _skill_offers[int(candidate["offer_index"])]
			if bool(ball_offer.get("ball_contact", false)):
				has_ball_offer = true
				break
		if has_ball_offer:
			candidates.append({
				"kind": "defer", "raw": TEAMMATE_DEFER_ADVANTAGE, "key": "团队让球"})

	if candidates.is_empty():
		for offer in _skill_offers:
			_report_unselected_offer(world, offer, "low_value", "收益不足")
		return

	debug_decision_temperature = _decision_temperature(world, self_state)
	var best_index := -1
	var best_sampled := -INF
	for index in range(candidates.size()):
		var candidate: Dictionary = candidates[index]
		var purpose := "普通击打"
		var skill_name := "普通击打"
		var contributions: Array = []
		var kind := String(candidate["kind"])
		if kind == "skill":
			var skill_offer: Dictionary = _skill_offers[int(candidate["offer_index"])]
			purpose = String(skill_offer["purpose"])
			skill_name = String(skill_offer["skill_name"])
			var raw_contributions: Variant = skill_offer.get("contributions", [])
			if raw_contributions is Array:
				contributions = raw_contributions
		elif kind == "defer":
			purpose = "团队让球"
			skill_name = "团队让球"
		var raw := float(candidate["raw"])
		# 决策能力带来的有限收益估计误差：只作用于已通过硬门槛的候选比较，不改变原始门槛结果。
		var estimate_ratio := _decision_estimate_ratio(String(candidate["key"]), world.elapsed_time)
		var estimated_raw := maxf(raw, 0.0) * (1.0 + estimate_ratio)
		candidate["decision_error_ratio"] = estimate_ratio
		candidate["estimated_raw"] = estimated_raw
		var personality_multiplier := _personality_multiplier(purpose, skill_name, contributions)
		candidate["personality_multiplier"] = personality_multiplier
		if kind == "skill":
			var annotated_offer: Dictionary = _skill_offers[int(candidate["offer_index"])]
			annotated_offer["decision_error_sigma"] = decision_sigma
			annotated_offer["decision_error_ratio"] = estimate_ratio
			annotated_offer["estimated_score"] = estimated_raw
			annotated_offer["personality_multiplier"] = personality_multiplier
		var weighted := estimated_raw * personality_multiplier
		var gumbel := _decision_gumbel(String(candidate["key"]), world.elapsed_time)
		var sampled := weighted + debug_decision_temperature * gumbel
		candidate["weighted"] = weighted
		candidate["sampled"] = sampled
		candidates[index] = candidate
		if sampled > best_sampled:
			best_sampled = sampled
			best_index = index

	var chosen: Dictionary = candidates[best_index]
	var chosen_kind := String(chosen["kind"])
	debug_decision_error_ratio = float(chosen.get("decision_error_ratio", 0.0))
	debug_decision_base_score = float(chosen.get("raw", 0.0))
	debug_decision_estimated_score = float(chosen.get("estimated_raw", 0.0))
	debug_decision_weighted_score = float(chosen.get("weighted", 0.0))
	if chosen_kind == "skill":
		var chosen_offer_index := int(chosen["offer_index"])
		var best: Dictionary = _skill_offers[chosen_offer_index]
		intent.skill_slot = int(best["slot"])
		intent.skill_direction = best["direction"]
		intent.skill_release = bool(best.get("release", false))
		# 本次抽样选中了技能，本帧不再同时尝试普通击打。
		intent.strike = false
		intent.strike_direction = Vector2.ZERO
		intent.power_scale = 1.0
		debug_skill_action = String(best["action_text"])
		debug_state = debug_skill_action
		_report_skill_decision(
			world, String(best["skill_name"]), true, String(best["target_label"]),
			float(best["value"]), float(best.get("floor", 0.0)), "", "", String(best["purpose"]))
		_annotate_last_skill_event(
			best, float(chosen["weighted"]), debug_decision_temperature)
		_last_action_purpose = String(best["purpose"])
		_intent_hold_left = INTENT_HOLD_TIME
		for index in range(_skill_offers.size()):
			if index == chosen_offer_index:
				continue
			_report_unselected_offer(
				world, _skill_offers[index], "outbid",
				"本帧选择%s更优" % String(best["skill_name"]))
		return

	var fallback_code := "outbid_by_strike" if chosen_kind == "strike" else "outbid_by_teammate"
	var fallback_text := "本帧选择普通击打更优" if chosen_kind == "strike" else "本帧选择队友击球更优"
	for offer in _skill_offers:
		_report_unselected_offer(world, offer, fallback_code, fallback_text)


## 对单个技能候选应用共享自家球门风险：硬风险标记为排除，软风险从候选收益中扣期望分。
## 球路正面收益由各评估器在 value 中自行加算，这里只扣分，避免重复加算。
func _apply_own_goal_risk(world: WorldView, offer: Dictionary) -> void:
	var contact := offer.get("actual_ball_contact") as ActualBallContact
	if contact == null or not contact.has_contact():
		return
	var risk := world.assess_own_goal_risk(contact, _own_goal_position(world), team)
	if not bool(risk.get("expected", false)):
		return
	offer["actual_ball_contact_desc"] = contact.describe()
	offer["risk_confidence"] = float(risk.get("confidence", 0.0))
	if bool(risk.get("hard", false)):
		offer["own_goal_hard"] = true
		offer["risk_reason"] = String(risk.get("reason", "球路直指本方球门"))
		return
	var penalty := float(risk.get("penalty", 0.0))
	if penalty <= 0.0001:
		return
	offer["risk_penalty"] = penalty * _own_goal_risk_weight(float(offer.get("raw_value", 0.0)))
	offer["risk_reason"] = String(risk.get("reason", "球路逼近本方球门"))
	offer["value"] = float(offer.get("raw_value", 0.0)) - float(offer["risk_penalty"])


## 性格对软风险的重视倍率；硬风险不受性格影响。团队意识/冷静越高越保守，
## 表现欲只在候选本身有正面收益时允许更多风险，不做角色专属分支。
func _own_goal_risk_weight(raw_value: float) -> float:
	var team_drive := get_personality_unit("teamwork")
	var calm := get_personality_unit("composure")
	var show := get_personality_unit("showmanship")
	var weight := 1.0 + team_drive * 0.20 + calm * 0.15
	if raw_value >= SKILL_MIN_ADVANTAGE:
		weight -= show * 0.12
	return clampf(weight, 0.55, 1.55)


## 报告未选中的技能候选：硬风险或风险扣分后低于门槛记为 own_goal_risk，否则按实际落选原因记录。
func _report_unselected_offer(
	world: WorldView, offer: Dictionary, reason_code: String, reason_text: String
) -> void:
	var floor := float(offer.get("floor", 0.0))
	var risk_penalty := float(offer.get("risk_penalty", 0.0))
	if bool(offer.get("own_goal_hard", false)):
		_report_offer_decision(
			world, offer, "own_goal_risk", String(offer.get("risk_reason", "球路直指本方球门")))
		return
	var adjusted := float(offer["value"])
	if adjusted + 0.0001 < floor:
		if risk_penalty > 0.0001:
			_report_offer_decision(
				world, offer, "own_goal_risk", "%s（球路风险扣%.2f后收益不足）" % [
					String(offer.get("risk_reason", "球路风险")), risk_penalty])
			return
		_report_offer_decision(world, offer, "low_value", "收益不足")
		return
	if risk_penalty > 0.0001:
		reason_text += "（球路风险-%.2f）" % risk_penalty
	_report_offer_decision(world, offer, reason_code, reason_text)


## 报告落选候选，并把只读接触/风险诊断写入这次刚产生的事件。
## 若报告因去重没有产生新事件，则不改写上一条记录，避免覆盖其他技能。
func _report_offer_decision(
	world: WorldView, offer: Dictionary, reason_code: String, reason_text: String
) -> void:
	var count := _pending_skill_events.size()
	_report_skill_decision(
		world, String(offer["skill_name"]), false, "", float(offer.get("value", 0.0)),
		float(offer.get("floor", 0.0)), reason_code, reason_text)
	if _pending_skill_events.size() <= count:
		return
	var event: Dictionary = _pending_skill_events[_pending_skill_events.size() - 1]
	var contact := offer.get("actual_ball_contact") as ActualBallContact
	event["ball_contact_expected"] = contact != null and contact.expected
	event["ball_contact_kind"] = contact.kind if contact != null else 0
	event["ball_contact_purpose"] = contact.purpose if contact != null else ""
	event["own_goal_hard"] = bool(offer.get("own_goal_hard", false))
	event["risk_counted"] = float(offer.get("risk_penalty", 0.0)) > 0.0001
	for key in ["risk_confidence", "risk_reason", "actual_ball_contact_desc", "risk_penalty"]:
		if offer.has(key):
			event[key] = offer[key]
	for key in ["decision_error_sigma", "decision_error_ratio", "estimated_score"]:
		if offer.has(key):
			event[key] = offer[key]


## 记录带权后的抽样信息，便于观察场分辨“收益最高”与“这次因性格/温度抽中了谁”。
## 同时记录球接触与球路风险，供观察场确认 AI 实际预计会碰到什么。
func _annotate_last_skill_event(offer: Dictionary, weighted: float, temperature: float) -> void:
	if _pending_skill_events.is_empty():
		return
	var event: Dictionary = _pending_skill_events[_pending_skill_events.size() - 1]
	event["raw_score"] = float(offer.get("raw_value", offer["value"]))
	event["risk_adjusted_score"] = float(offer["value"])
	event["decision_error_sigma"] = float(offer.get("decision_error_sigma", _decision_error_sigma))
	event["decision_error_ratio"] = float(offer.get("decision_error_ratio", 0.0))
	event["estimated_score"] = float(offer.get("estimated_score", offer["value"]))
	event["personality_multiplier"] = float(offer.get("personality_multiplier", 1.0))
	var contribution_copy: Array = []
	var raw_contributions: Variant = offer.get("contributions", [])
	if raw_contributions is Array:
		for entry in raw_contributions:
			if entry is Dictionary:
				contribution_copy.append({
					"purpose": String(entry.get("purpose", "")),
					"value": float(entry.get("value", 0.0)),
				})
	event["weighted_contributions"] = contribution_copy
	event["weighted_score"] = weighted
	event["temperature"] = temperature
	for key in [
		"hit_probability", "gross_score", "cooldown_cost", "angle_error",
		"risk_confidence", "risk_penalty", "risk_reason",
		"actual_ball_contact_desc", "own_goal_hard",
	]:
		if offer.has(key):
			event[key] = offer[key]
	# 只读诊断：实际是否预计碰球、碰球时属于哪种目的、风险是否已在本候选收益里扣过。
	var contact := offer.get("actual_ball_contact") as ActualBallContact
	event["ball_contact_expected"] = contact != null and contact.expected
	event["ball_contact_kind"] = contact.kind if contact != null else 0
	event["ball_contact_purpose"] = contact.purpose if contact != null else ""
	event["risk_counted"] = float(offer.get("risk_penalty", 0.0)) > 0.0001


## 把投射物评估的命中概率、税前原始收益与冷却成本等附加到刚提交的候选，供事件与调试读取。
func _annotate_last_offer(option: Dictionary) -> void:
	if _skill_offers.is_empty():
		return
	var offer: Dictionary = _skill_offers[_skill_offers.size() - 1]
	for key in ["hit_probability", "gross_score", "cooldown_cost", "angle_error"]:
		if option.has(key):
			offer[key] = option[key]


## 当前是否可以执行普通击球：球权认领者，或满足临时接管条件的副前锋；未认领的门将不出脚。
## 临时接管包括认领者无法行动，或副前锋到球的距离不比认领者远出容差；球滚到脚边时正常接球。
func _can_strike_ball(world: WorldView, self_state: WorldView.UnitSnapshot) -> bool:
	# 与 Unit.try_strike 的实际条件对齐：眩晕或击打类行动锁期间不能出脚（跳跃空中不锁击打）。
	# 冷却仍由踢球策略等待，不在这里判为“让球”，否则会清空等待计时。
	if self_state.stunned or self_state.strike_locked:
		return false
	if is_primary_chaser:
		return true
	if role == Role.GOALKEEPER:
		return false
	if team_primary_chaser == null:
		return true
	var primary_state := world.find_unit(team_primary_chaser.unit)
	if primary_state == null:
		return true
	if primary_state.action_locked or primary_state.stunned:
		return true
	var self_distance := self_state.position.distance_to(world.ball_position)
	var primary_distance := primary_state.position.distance_to(world.ball_position)
	return self_distance <= primary_distance + support_takeover_margin


## 队友（含玩家）当前是否可击球；只用于把“让队友处理”作为击球类候选的竞争者。
func _teammate_can_strike_ball(world: WorldView) -> bool:
	for other in world.units:
		# 与普通击打的真实执行条件一致：球在范围内、冷却结束，且未被眩晕/行动锁禁止出脚。
		if other.team == team and other.unit != unit and other.ball_in_range and other.can_strike_normal:
			return true
	return false


## 单个通用目的的乘法权重：对数系数 × 双极强度求和；技能通用表现欲偏好对所有技能生效。
func _personality_purpose_weight(purpose: String, skill_name: String) -> float:
	var log_weight := 0.0
	var axes: Dictionary = PERSONALITY_PURPOSE_WEIGHTS.get(purpose, {})
	for axis in axes:
		log_weight += float(axes[axis]) * get_personality_unit(String(axis))
	if skill_name != "普通击打" and skill_name != "团队让球":
		log_weight += PERSONALITY_SKILL_SHOWMANSHIP * get_personality_unit("showmanship")
	log_weight = clampf(log_weight, -PERSONALITY_WEIGHT_LOG_LIMIT, PERSONALITY_WEIGHT_LOG_LIMIT)
	return exp(log_weight)


## 性格对候选收益的权重，以及短期意愿/受伤还手的小幅加成。
## 复合动作用贡献向量（多条通用目的）按价值加权平均；普通候选退回单一目的。
func _personality_multiplier(purpose: String, skill_name: String, contributions: Array = []) -> float:
	var mult := _personality_purpose_weight(purpose, skill_name)
	if not contributions.is_empty():
		var total_value := 0.0
		var weighted_sum := 0.0
		for entry in contributions:
			if not (entry is Dictionary):
				continue
			var c_purpose := String(entry.get("purpose", ""))
			var c_value := maxf(float(entry.get("value", 0.0)), 0.0)
			if c_purpose.is_empty() or c_value <= 0.0001:
				continue
			total_value += c_value
			weighted_sum += c_value * _personality_purpose_weight(c_purpose, skill_name)
		if total_value > 0.0001:
			mult = weighted_sum / total_value
	if _retaliation_time_left > 0.0 and purpose in [
		"射门", "打血量", "打失衡", "追击", "压制防线", "争抢干扰", "争抢球权", "抢占球权"
	]:
		mult += RETALIATION_BONUS * clampf(_retaliation_time_left / maxf(RETALIATION_TIME, 0.001), 0.0, 1.0)
	if _intent_hold_left > 0.0 and purpose == _last_action_purpose:
		mult += INTENT_HOLD_BONUS * clampf(_intent_hold_left / maxf(INTENT_HOLD_TIME, 0.001), 0.0, 1.0)
	return clampf(mult, PERSONALITY_MULTIPLIER_MIN, PERSONALITY_MULTIPLIER_MAX)


## 供评估器内部比较同类目标时使用：与控制器统一择优同一份性格权重，原始门槛仍由调用方先判定。
func get_personality_weighted_value(
	purpose: String, skill_name: String, value: float, contributions: Array = []
) -> float:
	return maxf(value, 0.0) * _personality_multiplier(purpose, skill_name, contributions)


## 当前决策温度：冷静双极轴决定中性基准与压力敏感度；被逼抢/受伤时升高；门前险情或明确得分机会时收紧。
func _decision_temperature(world: WorldView, self_state: WorldView.UnitSnapshot) -> float:
	var composure := get_personality_unit("composure")
	var base := (
		lerpf(PERSONALITY_TEMPERATURE_NEUTRAL, PERSONALITY_TEMPERATURE_CALM, composure)
		if composure >= 0.0
		else lerpf(PERSONALITY_TEMPERATURE_NEUTRAL, PERSONALITY_TEMPERATURE_HOT, -composure))
	var pressure_scale := (
		lerpf(PERSONALITY_PRESSURE_NEUTRAL, PERSONALITY_PRESSURE_CALM, composure)
		if composure >= 0.0
		else lerpf(PERSONALITY_PRESSURE_NEUTRAL, PERSONALITY_PRESSURE_HOT, -composure))
	var field_width := maxf(world.field_bounds.size.x, 1.0)
	var own_goal := _own_goal_position(world)
	var attack_goal := _attack_goal_position(world)
	var ball_own_goal := world.ball_position.distance_to(own_goal)
	var danger := clampf(1.0 - ball_own_goal / maxf(field_width * 0.32, 1.0), 0.0, 1.0)
	var ball_attack_goal := world.ball_position.distance_to(attack_goal)
	var scoring_chance := clampf(1.0 - ball_attack_goal / maxf(field_width * 0.25, 1.0), 0.0, 1.0)
	var stakes := clampf(maxf(danger, scoring_chance), 0.0, 1.0)
	var has_finisher := false
	for offer in _skill_offers:
		if String(offer["purpose"]) in ["射门", "范围爆发"]:
			has_finisher = true
			break
	var nearest_enemy := INF
	for other in world.units:
		if other.team == team:
			continue
		nearest_enemy = minf(nearest_enemy, other.position.distance_to(self_state.position))
	var crowding := clampf(1.0 - nearest_enemy / maxf(field_width * 0.18, 1.0), 0.0, 1.0)
	var health_ratio := clampf(self_state.health / maxf(self_state.max_health, 1.0), 0.0, 1.0)
	var pressure := crowding * 0.6 + (1.0 - health_ratio) * 0.4
	var temperature := base
	temperature *= 1.0 + pressure * pressure_scale
	temperature *= 1.0 - stakes * 0.4
	if has_finisher:
		temperature *= 0.7
	return clampf(temperature, 0.02, 0.7)


## 本帧某候选的 Gumbel 采样键；由角色位置/队伍/职责/时期/候选名确定性派生，不占用全局随机数。
func _decision_gumbel(candidate_key: String, elapsed_time: float) -> float:
	var epoch := int(floor(maxf(elapsed_time, 0.0) / maxf(DECISION_EPOCH_SECONDS, 0.001)))
	var identity := unit.display_name if unit != null else ""
	var salt := "%s|%s|%d|%d|%d|%s" % [identity, str(home_position), team, role, epoch, candidate_key]
	var value := (hash(salt) & 0x7fffffff) % 1000003
	var uniform := (float(value) + 0.5) / 1000003.0
	uniform = clampf(uniform, 0.000001, 0.999999)
	return -log(-log(uniform))


## 决策能力对单个合格候选的收益估计偏差比例；键由单位、重生点、队伍、职责、时期与候选名确定性派生。
## 不消费全局随机数，也不改变候选是否合格。
func _decision_estimate_ratio(candidate_key: String, elapsed_time: float) -> float:
	if _decision_error_sigma <= 0.0:
		return 0.0
	var normal := _deterministic_normal_with_salt(candidate_key, elapsed_time, "decision_est")
	return clampf(
		normal * _decision_error_sigma,
		-ABILITY_DECISION_ERROR_MAX_RATIO, ABILITY_DECISION_ERROR_MAX_RATIO)

## 弹道类技能（飞弹/爆裂飞弹/连射）的通用目标评估：每个最终方向只形成一个候选，
## 并完整结算该方向实际会命中的球与敌人；球/敌不再互斥取最高。
## 击球方案计入爆炸范围内的敌人，打人方案计入附带击球；两者都乘以命中概率并扣除冷却成本。
func _choose_projectile_target(
	world: WorldView, self_state: WorldView.UnitSnapshot,
	projectile_speed: float, max_distance: float, projectile_radius: float,
	damage: float, ball_focus_range: float, cooldown_seconds: float,
	area_radius: float, salvo_count: int, shot_key: String,
	ball_kick_speed: float, ball_blast: bool = false
) -> Dictionary:
	var speed := maxf(projectile_speed, 0.001)
	var distance_limit := maxf(max_distance, 0.0)
	if projectile_speed <= 0.0 or distance_limit <= 0.0:
		return {"reason_code": "no_range", "reason_text": "弹道技能没有有效射程"}
	# 执行误差倍率只取决于施放者与当前局面，整次评估算一次，传给球/敌人各发命中率估算。
	var shot_error_factor := _projectile_error_factor(world, self_state)
	var ball_floor := maxf(SKILL_MIN_ADVANTAGE, maxf(missile_min_ball_score, 0.0))
	var best := {}
	var best_value := -INF
	var reason_code := "no_target"
	var reason_text := "没有合适目标"
	var saw_low_value := false
	var shot_salvo := maxi(salvo_count, 1)

	var ball_aim := _find_projectile_ball_aim(
		world, self_state.position, speed, distance_limit, projectile_radius)
	if ball_aim.is_empty():
		reason_code = "no_ball_intercept"
		reason_text = "无法预判球路落点"
	else:
		var hit_point: Vector2 = ball_aim["position"]
		var ball_direction: Vector2 = ball_aim["direction"]
		if _projectile_path_blocked(
			world, self_state.position, hit_point, null, true, projectile_radius):
			reason_code = "blocked"
			reason_text = "线路被敌方角色挡住"
		else:
			var shot := _assess_projectile_shot(
				world, self_state, shot_key + "|ball", ball_direction,
				float(ball_aim.get("time", 0.0)), self_state.position.distance_to(hit_point),
				world.ball_velocity.length(), world.ball_radius, projectile_radius,
				area_radius, shot_salvo, true, cooldown_seconds, shot_error_factor)
			# 用最终提交方向结算球路与风险，而不是叠加误差前的预判中心。
			var actual_direction: Vector2 = shot["direction"]
			var route := _evaluate_ball_skill_route(world, hit_point, actual_direction)
			if String(route["purpose"]).is_empty():
				reason_code = "low_ball_value"
				reason_text = "没有形成射门、有效推进或解围"
			else:
				var blast := _projectile_blast_enemy_value(
					world, hit_point, area_radius, damage, ball_focus_range)
				var gross := float(route["value"]) + float(blast["value"])
				var net := gross * float(shot["probability"]) - float(shot["cost"])
				if net >= ball_floor:
					var contact := _projectile_ball_contact(
						world, self_state.position, hit_point, actual_direction,
						float(shot["probability"]), ball_kick_speed, ball_blast,
						ActualBallContact.Kind.PRIMARY, true)
					contact.purpose = String(route["purpose"])
					var label := "球"
					if int(blast["count"]) > 0:
						label = "球+敌%d" % int(blast["count"])
					best = {
						"direction": actual_direction,
						"score": net,
						"purpose": String(route["purpose"]),
						"target_label": label,
						"target_kind": "ball",
						"floor": ball_floor,
						"gross_score": gross,
						"hit_probability": float(shot["probability"]),
						"cooldown_cost": float(shot["cost"]),
						"angle_error": float(shot["angle_error"]),
						"ball_value": float(route["value"]),
						"enemy_value": float(blast["value"]),
						"hit_point": hit_point,
						"travel_time": float(ball_aim.get("time", 0.0)),
						"actual_ball_contact": contact,
					}
					best_value = net
				else:
					saw_low_value = true
					reason_code = "low_expected_value"
					reason_text = "%s期望收益%.2f不足(命中%.0f%%)" % [
						String(route["purpose"]), net, float(shot["probability"]) * 100.0]

	var enemy_aim := _find_projectile_enemy_aim(
		world, self_state, self_state.position, speed, distance_limit, projectile_radius,
		damage, maxf(ball_focus_range, 0.0), cooldown_seconds, area_radius,
		shot_salvo, shot_key + "|enemy", ball_kick_speed, ball_blast, shot_error_factor)
	if enemy_aim.has("direction"):
		var enemy_value := float(enemy_aim["score"])
		if enemy_value >= float(enemy_aim.get("floor", SKILL_MIN_ADVANTAGE)) \
				and enemy_value > best_value + 0.0001:
			best = enemy_aim.duplicate()
			best.erase("reason_code")
			best.erase("reason_text")
			best_value = enemy_value
	elif enemy_aim.has("low_value"):
		saw_low_value = true
	elif best.is_empty():
		reason_code = String(enemy_aim.get("reason_code", reason_code))
		reason_text = String(enemy_aim.get("reason_text", reason_text))

	if best.is_empty():
		if saw_low_value:
			return {"reason_code": "low_value", "reason_text": "可命中的方案期望收益不足"}
		return {"reason_code": reason_code, "reason_text": reason_text}
	return best


## 球/弹道方向带来的实际球接触描述；爆炸类按运行时“爆炸中心→球”的径向规则换算。
## known_out_direction/confidence_scale 供“打人方案的附带击球”传入已算好的爆炸中心径向结果。
func _projectile_ball_contact(
	world: WorldView, origin: Vector2, hit_point: Vector2, direction: Vector2,
	hit_probability: float, ball_kick_speed: float, ball_blast: bool,
	kind: ActualBallContact.Kind, value_counted: bool,
	known_out_direction := Vector2.ZERO, confidence_scale := 1.0
) -> ActualBallContact:
	var out_direction := direction
	var confidence := clampf(hit_probability * confidence_scale, 0.0, 1.0)
	if ball_blast:
		if not known_out_direction.is_zero_approx():
			out_direction = known_out_direction.normalized()
		else:
			var center := origin + direction * origin.distance_to(hit_point)
			var radial := hit_point - center
			if radial.length() <= maxf(world.ball_radius, 1.0) * 0.25:
				out_direction = _unit_facing_direction()
				# 球与爆炸中心几乎重合时出球方向由施放者朝向兜底，置信度不足以判硬风险。
				confidence *= 0.35
			else:
				out_direction = radial.normalized()
	return ActualBallContact.make(
		true, confidence, hit_point, out_direction, ball_kick_speed, kind,
		ActualBallContact.Source.APPROXIMATION, value_counted)


## 施放者当前朝向；用于爆炸中心与球重合时与运行时兜底方向保持一致。
func _unit_facing_direction() -> Vector2:
	if unit != null and not unit.facing.is_zero_approx():
		return unit.facing.normalized()
	return Vector2.ZERO


## 沿技能中心线的实际球接触：用已叠加瞄准误差的最终方向判断球预判点是否落在技能路径截面内。
## 供近战矩形、冲刺与直线投射物等“沿技能方向出球”的技能使用；出球方向与运行时一致取技能方向。
func _line_ball_contact(
	world: WorldView, origin: Vector2, direction: Vector2, reach: float,
	half_width: float, kick_speed: float, lead: float, velocity_scale: float,
	kind: ActualBallContact.Kind, value_counted: bool
) -> ActualBallContact:
	if world.ball_attack_protected or kick_speed <= 0.0:
		return null
	var heading := direction.normalized()
	if heading.is_zero_approx():
		return null
	var ball_at := world.predict_ball_position(maxf(lead, 0.0), clampf(velocity_scale, 0.0, 1.0))
	var offset := ball_at - origin
	var forward := offset.dot(heading)
	var lateral := absf(offset.cross(heading))
	if forward < -world.ball_radius or forward > reach + world.ball_radius:
		return null
	if lateral > half_width + world.ball_radius:
		return null
	var confidence := clampf(0.55 + 0.35 * velocity_scale, 0.0, 0.9)
	return ActualBallContact.make(
		true, confidence, ball_at, heading, kick_speed, kind,
		ActualBallContact.Source.DIRECT_PATH, value_counted)


## 爆炸范围同时命中敌人的收益；击球方案把这份收益一并计入，而不是只取球或敌一种。
func _projectile_blast_enemy_value(
	world: WorldView, center: Vector2, area_radius: float, damage: float,
	ball_focus_range: float
) -> Dictionary:
	if area_radius <= 0.0:
		return {"value": 0.0, "count": 0}
	var total := 0.0
	var count := 0
	for other in world.units:
		if other.team == team or other.unit == unit or other.invulnerable:
			continue
		if other.position.distance_to(center) > area_radius + other.body_radius:
			continue
		var advantage := _evaluate_enemy_skill_advantage(
			world, other, damage, false, ball_focus_range)
		total += float(advantage["value"]) * (1.0 if count == 0 else 0.6)
		count += 1
	return {"value": total, "count": count}

## 记录一次技能决策：更新该技能的实时摘要；结果/原因分类变化或成功释放时追加事件。
## 同一单位的多个技能各自去重，debug_skill_decision 按技能栏位顺序拼接当前摘要。
func _report_skill_decision(
	world: WorldView, skill_name: String, fired: bool, target: String, score: float, threshold: float,
	reason_code: String, reason_text: String, purpose: String = ""
) -> void:
	var key := ""
	if fired:
		key = "fired|" + purpose + "|" + target
		_skill_decision_texts[skill_name] = "%s[%s] 已发:%s(%.2f)" % [skill_name, purpose, target, score]
		_last_skip_texts.erase(skill_name)
	else:
		key = "skip|" + reason_code
		# 同一技能连续多帧处于相同未发状态（例如冷却中）时文本不变，直接返回，
		# 避免每帧重建拼接文本与刷新整串技能摘要。
		if (
			String(_last_skill_decision_keys.get(skill_name, "")) == key
			and String(_last_skip_texts.get(skill_name, "")) == reason_text
		):
			return
		_last_skip_texts[skill_name] = reason_text
		_skill_decision_texts[skill_name] = skill_name + " 未发(" + reason_text + ")"
	var perf := world.perf
	var started_us := Time.get_ticks_usec() if perf != null else 0
	_refresh_skill_decision_text()
	if perf != null:
		perf.record("decision_text", Time.get_ticks_usec() - started_us)

	if not fired and String(_last_skill_decision_keys.get(skill_name, "")) == key:
		return
	_last_skill_decision_keys[skill_name] = key

	var event := {
		"time": world.elapsed_time,
		"unit": unit.display_name if unit != null else "",
		"team": team,
		"role": role,
		"skill": skill_name,
		"fired": fired,
		"target": target,
		"score": score,
		"threshold": threshold,
		"purpose": purpose,
		"reason_code": reason_code,
		"reason_text": reason_text,
	}
	_pending_skill_events.append(event)

## 清除某个技能的当前决策摘要与去重键（该技能不再装备时调用）。
func _clear_skill_decision(skill_name: String) -> void:
	_last_skill_decision_keys.erase(skill_name)
	_last_skip_texts.erase(skill_name)
	_skill_decision_texts.erase(skill_name)
	_refresh_skill_decision_text()

## 按技能栏位顺序拼接各技能当前决策摘要，空栏位与无摘要技能跳过。
func _refresh_skill_decision_text() -> void:
	var parts := PackedStringArray()
	if unit == null:
		debug_skill_decision = ""
		return
	for slot in range(unit.get_skill_slot_count()):
		var skill := unit.get_skill(slot)
		if skill == null:
			continue
		var text := String(_skill_decision_texts.get(skill.name, ""))
		if not text.is_empty():
			parts.append(text)
	debug_skill_decision = " / ".join(parts)

## 取走并清空本控制器累积的技能决策事件；由 Pitch 每帧收集并保留最近若干条。
func take_skill_events() -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	events.assign(_pending_skill_events)
	_pending_skill_events.clear()
	return events

## 通用弹道求交：按给定速度、最大距离与投射物半径预判球的最早相遇点。
func _find_projectile_ball_aim(
	world: WorldView, origin: Vector2, projectile_speed: float,
	max_distance_limit: float, projectile_radius: float
) -> Dictionary:
	var speed := maxf(projectile_speed, 0.001)
	var max_distance := maxf(max_distance_limit, 0.0)
	if max_distance <= 0.0:
		return {}
	var max_time := minf(world.prediction_horizon, max_distance / speed)
	if max_time <= 0.0:
		return {}
	var velocity_scale := clampf(1.0 - prediction_error, 0.0, 1.0)
	var time := clampf(origin.distance_to(world.ball_position) / speed, 0.0, max_time)
	for _iteration in range(MISSILE_AIM_ITERATIONS):
		var predicted := world.predict_ball_position(time, velocity_scale)
		time = clampf(origin.distance_to(predicted) / speed, 0.0, max_time)
	var hit_point := world.predict_ball_position(time, velocity_scale)
	var distance := origin.distance_to(hit_point)
	if distance > max_distance or distance <= 0.001:
		return {}
	if absf(distance - speed * time) > world.ball_radius + projectile_radius:
		return {}
	if not world.has_ball_line(origin, hit_point):
		return {}
	return {"position": hit_point, "direction": (hit_point - origin) / distance, "time": time}

## 通用弹道对敌求交：预判敌方移动并命中，按伤害、球权争夺、球门威胁与打失衡价值打分，
## 再以命中概率与冷却成本折算期望收益；ball_focus_range 只影响争球区域的收益权重。
## 每个敌人的最终方向只形成一个候选：沿该方向若先碰球或爆炸波及球，就把实际球路收益与风险一并结算。
func _find_projectile_enemy_aim(
	world: WorldView, self_state: WorldView.UnitSnapshot, origin: Vector2,
	projectile_speed: float, max_distance_limit: float, projectile_radius: float,
	damage: float, ball_focus_range: float, cooldown_seconds: float,
	area_radius: float, salvo_count: int, shot_key: String,
	ball_kick_speed: float, ball_blast: bool = false, error_factor: float = -1.0
) -> Dictionary:
	var speed := maxf(projectile_speed, 0.001)
	var max_distance := maxf(max_distance_limit, 0.0)
	if max_distance <= 0.0:
		return {"reason_code": "no_range", "reason_text": "弹道技能没有有效射程"}
	var max_time := minf(world.prediction_horizon, max_distance / speed)
	if max_time <= 0.0:
		return {"reason_code": "no_enemy_target", "reason_text": "没有可命中的敌方目标"}
	var velocity_scale := clampf(1.0 - prediction_error, 0.0, 1.0)
	var ball_floor := maxf(SKILL_MIN_ADVANTAGE, maxf(missile_min_ball_score, 0.0))
	var best := {}
	var best_value := -INF
	var low_value := false
	var reason_code := "no_enemy_target"
	var reason_text := "没有可命中的敌方目标"
	var enemy_ordinal := 0
	for other in world.units:
		enemy_ordinal += 1
		if other.team == team or other.unit == unit:
			continue
		if other.invulnerable:
			reason_code = "target_invulnerable"
			reason_text = "目标处于跳跃空中"
			continue
		var target_velocity := other.velocity * velocity_scale
		# 目标即使全速朝施放者移动也进不了射程：直接跳过后续迭代与线路查询。
		var max_target_travel := target_velocity.length() * max_time
		if (
			origin.distance_to(other.position) - max_target_travel
			> max_distance + other.body_radius + projectile_radius
		):
			reason_code = "no_target_intercept"
			reason_text = "无法预判敌方移动"
			continue
		var time := clampf(origin.distance_to(other.position) / speed, 0.0, max_time)
		for _iteration in range(MISSILE_AIM_ITERATIONS):
			var predicted_target := other.position + target_velocity * time
			time = clampf(origin.distance_to(predicted_target) / speed, 0.0, max_time)
		var hit_point := other.position + target_velocity * time
		var distance := origin.distance_to(hit_point)
		if distance > max_distance or distance <= 0.001:
			reason_code = "no_target_intercept"
			reason_text = "无法预判敌方移动"
			continue
		if absf(distance - speed * time) > other.body_radius + projectile_radius:
			reason_code = "no_target_intercept"
			reason_text = "无法预判敌方移动"
			continue
		if not world.has_ball_line(origin, hit_point):
			reason_code = "blocked"
			reason_text = "线路被地形挡住"
			continue
		# 球不当作阻挡：沿最终方向是否先碰到球，由下面的实际效果结算判断。
		if _projectile_path_blocked(world, origin, hit_point, other.unit, true, projectile_radius):
			reason_code = "blocked"
			reason_text = "线路被其他角色挡住"
			continue
		var aim_direction := (hit_point - origin) / distance
		var assessment := _assess_projectile_shot(
			world, self_state, "%s|%d" % [shot_key, enemy_ordinal], aim_direction,
			time, distance, other.velocity.length(), other.body_radius,
			projectile_radius, area_radius, salvo_count, false, cooldown_seconds,
			error_factor)
		var actual_direction: Vector2 = assessment["direction"]
		var side := _projectile_ball_side_effect(
			world, origin, actual_direction, distance, time, projectile_radius,
			area_radius, ball_blast, other, velocity_scale)
		var enemy_hit := true
		if not side.is_empty():
			enemy_hit = bool(side.get("enemy_hit", true))
		var ball_route := {"purpose": "", "value": 0.0}
		var contact: ActualBallContact = null
		if not side.is_empty():
			ball_route = _evaluate_ball_skill_route(
				world, side["point"], side["out_direction"])
			contact = _projectile_ball_contact(
				world, origin, side["point"], actual_direction,
				float(assessment["probability"]),
				ball_kick_speed, ball_blast,
				ActualBallContact.Kind.PRIMARY if not enemy_hit \
					else ActualBallContact.Kind.INCIDENTAL, true,
				side.get("out_direction", Vector2.ZERO),
				float(side.get("confidence_scale", 1.0)))
			contact.purpose = String(ball_route["purpose"])
		if not enemy_hit:
			# 球在敌人之前被命中：敌人实际不会被打中，只剩球路效果成为候选。
			if String(ball_route["purpose"]).is_empty():
				reason_code = "low_ball_value"
				reason_text = "先命中的球没有形成有效推进或解围"
				continue
			var solo_gross := float(ball_route["value"])
			var solo_value := solo_gross * float(assessment["probability"]) \
				- float(assessment["cost"])
			if solo_value < ball_floor:
				low_value = true
				continue
			if solo_value <= best_value:
				continue
			best = {
				"direction": actual_direction,
				"score": solo_value,
				"gross_score": solo_gross,
				"hit_probability": float(assessment["probability"]),
				"cooldown_cost": float(assessment["cost"]),
				"angle_error": float(assessment["angle_error"]),
				"purpose": String(ball_route["purpose"]),
				"target_label": "球",
				"target_kind": "ball",
				"floor": ball_floor,
				"ball_value": solo_gross,
				"enemy_value": 0.0,
				"actual_ball_contact": contact,
			}
			best_value = solo_value
			continue
		var advantage := _evaluate_enemy_skill_advantage(
			world, other, damage, false, ball_focus_range)
		var enemy_gross := float(advantage["value"])
		var ball_value := float(ball_route["value"])
		var gross_value := enemy_gross + ball_value
		var value := gross_value * float(assessment["probability"]) - float(assessment["cost"])
		if value < SKILL_MIN_ADVANTAGE:
			low_value = true
			continue
		if value <= best_value:
			continue
		var target_name := other.unit.display_name if other.unit != null else ""
		var label := "敌" if target_name.is_empty() else "敌·%s" % target_name
		if not side.is_empty() and String(ball_route["purpose"]) != "":
			label += "+球"
		best = {
			"direction": actual_direction,
			"score": value,
			"gross_score": gross_value,
			"hit_probability": float(assessment["probability"]),
			"cooldown_cost": float(assessment["cost"]),
			"angle_error": float(assessment["angle_error"]),
			"purpose": String(advantage["purpose"]),
			"target_label": label,
			"target_kind": "enemy",
			"floor": SKILL_MIN_ADVANTAGE,
			"ball_value": ball_value,
			"enemy_value": enemy_gross,
			"hit_point": hit_point,
			"travel_time": time,
			"primary_snapshot": other,
			"actual_ball_contact": contact,
		}
		best_value = value
	if not best.is_empty():
		return best
	if low_value:
		return {"low_value": true, "reason_code": "low_value", "reason_text": "可命中的方案期望收益不足"}
	return {"reason_code": reason_code, "reason_text": reason_text}


## 沿最终发射方向估算投射物实际会怎样碰到球：先撞球、还是在敌人命中点爆炸波及球。
## 返回 {} 表示球不受影响；enemy_hit 表示该方向是否仍能命中原目标。
func _projectile_ball_side_effect(
	world: WorldView, origin: Vector2, direction: Vector2, travel_distance: float,
	travel_time: float, projectile_radius: float, area_radius: float,
	ball_blast: bool, target: WorldView.UnitSnapshot, velocity_scale: float
) -> Dictionary:
	if world.ball_attack_protected or direction.is_zero_approx():
		return {}
	if travel_distance <= 0.001 or travel_time <= 0.0:
		return {}
	var ball_at := world.predict_ball_position(travel_time, velocity_scale)
	var enemy_point := origin + direction * travel_distance
	var ball_r := world.ball_radius + projectile_radius
	var along := (ball_at - origin).dot(direction)
	var perp := absf((ball_at - origin).dot(direction.orthogonal()))
	var direct_hit := along >= -ball_r and along <= travel_distance + ball_r \
		and perp <= ball_r
	var direct_first := direct_hit and along < travel_distance - 0.001
	if not ball_blast:
		if not direct_first:
			return {}
		return {"point": ball_at, "out_direction": direction, "direct_first": true, "enemy_hit": false}
	var enemy_hit := true
	var endpoint := enemy_point
	if direct_first:
		enemy_hit = ball_at.distance_to(enemy_point) <= area_radius + target.body_radius
		endpoint = origin + direction * maxf(along, 0.0)
	elif ball_at.distance_to(enemy_point) > area_radius + world.ball_radius:
		return {}
	var radial := ball_at - endpoint
	var out_direction := _unit_facing_direction()
	var confidence_scale := 1.0
	if radial.length() > maxf(world.ball_radius, 1.0) * 0.25:
		out_direction = radial.normalized()
	else:
		# 爆炸中心与球几乎重合：方向取施放者朝向兜底，不能据此判硬风险。
		confidence_scale = 0.35
	return {
		"point": ball_at,
		"out_direction": out_direction,
		"direct_first": direct_first,
		"enemy_hit": enemy_hit,
		"confidence_scale": confidence_scale,
	}


## 评估一次远程投射物发射：目标未来位置不确定与执行误差形成命中概率，冷却形成机会成本。
## direction 是精确预判中心；实际发射方向叠加一次确定性的角度偏差，飞行中不再修正。
func _assess_projectile_shot(
	world: WorldView, self_state: WorldView.UnitSnapshot, shot_key: String,
	direction: Vector2, travel_time: float, travel_distance: float, target_speed: float,
	target_radius: float, projectile_radius: float, area_radius: float, salvo_count: int,
	target_is_ball: bool, cooldown_seconds: float, error_factor: float = -1.0
) -> Dictionary:
	var factor := error_factor
	if factor < 0.0:
		factor = _projectile_error_factor(world, self_state)
	var execution_sigma := maxf(projectile_aim_error_radians, 0.0) * factor
	# 敌方难度误差仍另有摆动；这里只把它计入命中率估计，不让概率高估难度带来的偏差。
	execution_sigma += absf(aim_error_radians) * 0.5
	# 球比角色更可预测：滚动/反弹仍有误差，但小于会主动变向的角色。
	var volatility := 0.5 if target_is_ball else 1.0
	var target_sigma := maxf(target_speed, 0.0) * maxf(travel_time, 0.0)
	target_sigma *= maxf(projectile_uncertainty, 0.0) * volatility
	var distance := maxf(travel_distance, 0.001)
	var sigma_at_target := sqrt(pow(execution_sigma * distance, 2.0) + target_sigma * target_sigma)
	var effective_radius := maxf(target_radius, 0.0) + maxf(projectile_radius, 0.0)
	effective_radius += maxf(area_radius, 0.0) * PROJECTILE_AREA_FORGIVENESS
	var probability := 1.0
	if sigma_at_target > 0.001:
		probability = _approx_erf(effective_radius / (sqrt(2.0) * sigma_at_target))
	if salvo_count > 1:
		var attempts := 1.0 + float(salvo_count - 1) * SALVO_HIT_ATTEMPT_WEIGHT
		probability = 1.0 - pow(1.0 - probability, attempts)
	probability = clampf(probability, 0.02, 0.99)
	var cost := clampf(
		maxf(cooldown_seconds, 0.0) * maxf(projectile_cooldown_cost_per_second, 0.0),
		0.0, PROJECTILE_COOLDOWN_COST_CAP)
	var angle_sigma := sigma_at_target / distance
	var angle_error := _deterministic_normal(shot_key, world.elapsed_time) * angle_sigma
	return {
		"probability": probability,
		"cost": cost,
		"direction": direction.rotated(angle_error),
		"angle_error": angle_error,
	}


## 近似误差函数 erf(x)（Abramowitz-Stegun 7.1.26）；Godot 全局函数不含 erf。
func _approx_erf(x: float) -> float:
	var sign := 1.0 if x >= 0.0 else -1.0
	var a := absf(x)
	var t := 1.0 / (1.0 + 0.3275911 * a)
	var poly := ((((1.061405429 * t - 1.453152027) * t + 1.421413741) * t - 0.284496736) * t + 0.254829592) * t
	return sign * (1.0 - poly * exp(-a * a))


## 执行误差倍率：冷静越低、受伤或被贴身逼抢时越大，刚被击伤后短时间再放大一点。
func _projectile_error_factor(world: WorldView, self_state: WorldView.UnitSnapshot) -> float:
	var composure := get_personality_unit("composure")
	var factor := (
		lerpf(1.1, 0.65, composure)
		if composure >= 0.0
		else lerpf(1.1, 1.8, -composure))
	var health_ratio := clampf(self_state.health / maxf(self_state.max_health, 1.0), 0.0, 1.0)
	factor *= 1.0 + (1.0 - health_ratio) * 0.35
	var nearest_enemy := INF
	for other in world.units:
		if other.team == team:
			continue
		nearest_enemy = minf(nearest_enemy, other.position.distance_to(self_state.position))
	var field_width := maxf(world.field_bounds.size.x, 1.0)
	var crowding := clampf(
		1.0 - nearest_enemy / maxf(field_width * 0.16, 1.0), 0.0, 1.0)
	factor *= 1.0 + crowding * 0.25
	if _retaliation_time_left > 0.0:
		factor *= 1.15
	factor = clampf(factor, 0.5, 2.0)
	# 执行稳定性只缩放最终倍率；中性默认倍率为 1，结果与既有行为一致。
	return clampf(factor * _projectile_error_scale, 0.25, 3.0)


## 发射瞬间的确定性正态误差（单位随外部传入的 sigma）：同一采样时期内同一发弹的偏差保持稳定。
func _deterministic_normal(shot_key: String, elapsed_time: float) -> float:
	return _deterministic_normal_with_salt(shot_key, elapsed_time, "aim")


## 带用途后缀的确定性正态误差；不同用途使用不同盐值，互不消耗随机数。
func _deterministic_normal_with_salt(shot_key: String, elapsed_time: float, suffix: String) -> float:
	var epoch := int(floor(maxf(elapsed_time, 0.0) / maxf(DECISION_EPOCH_SECONDS, 0.001)))
	var identity := unit.display_name if unit != null else ""
	var salt := "%s|%s|%d|%d|%d|%s|%s" % [
		identity, str(home_position), team, role, epoch, shot_key, suffix]
	var first := (float((hash(salt + "|a") & 0x7fffffff) % 1000003) + 0.5) / 1000003.0
	var second := (float((hash(salt + "|b") & 0x7fffffff) % 1000003) + 0.5) / 1000003.0
	first = clampf(first, 0.000001, 1.0)
	return sqrt(-2.0 * log(first)) * cos(TAU * second)


## 通用弹道路径遮挡：其他敌方角色，以及未忽略时的球。
func _projectile_path_blocked(
	world: WorldView, from: Vector2, to: Vector2, ignore_unit: Unit,
	ignore_ball: bool, projectile_radius: float
) -> bool:
	for other in world.units:
		if other.team == team or other.unit == unit or other.unit == ignore_unit:
			continue
		if _segment_hits_circle(from, to, other.position, other.body_radius + projectile_radius):
			return true
	if not ignore_ball and _segment_hits_circle(
		from, to, world.ball_position, world.ball_radius + projectile_radius):
		return true
	return false

## 线段与圆是否相交；用于飞弹线路上的角色与球遮挡判断。
func _segment_hits_circle(from: Vector2, to: Vector2, center: Vector2, radius: float) -> bool:
	var segment := to - from
	var length_sq := segment.length_squared()
	if length_sq <= 0.000001:
		return from.distance_to(center) <= radius
	var t := clampf((center - from).dot(segment) / length_sq, 0.0, 1.0)
	return (from + segment * t).distance_to(center) <= radius

## 场地进度：-1 为本方球门线，0 为中线，+1 为对方球门线。
func _field_progress(world: WorldView, position: Vector2) -> float:
	var half_width := maxf(world.field_bounds.size.x * 0.5, 1.0)
	var center_x := world.field_bounds.position.x + half_width
	return clampf((position.x - center_x) * _attack_sign() / half_width, -1.0, 1.0)


## 评估“用技能把球打向 direction”的战术收益：射门、向前推进或危险区解围。
## 没有明确收益的触球（例如往己方半场回敲、只碰一下球）返回空目的，不释放技能。
func _evaluate_ball_skill_route(
	world: WorldView, hit_point: Vector2, direction: Vector2
) -> Dictionary:
	# 球被包裹控制时技能改不到球：只移除击球收益，敌人等独立效果仍可正常评分。
	if world.ball_attack_protected:
		return {"purpose": "", "value": 0.0}
	var field_width := maxf(world.field_bounds.size.x, 1.0)
	var attack_goal := _attack_goal_position(world)
	var own_goal := _own_goal_position(world)
	var goal_distance := hit_point.distance_to(attack_goal)
	if _direction_aims_at_goal(hit_point, direction, attack_goal, world.goal_half_height):
		if world.has_ball_line(hit_point, hit_point + direction * (goal_distance + world.ball_radius)):
			var proximity := clampf(1.0 - goal_distance / maxf(field_width * 0.9, 1.0), 0.0, 1.0)
			# 距离过远的“射门”收益递减，避免后场随意朝对方球门轰一脚也被当成有效进攻。
			var reach_factor := clampf(
				1.0 - maxf(0.0, goal_distance / field_width - 0.6) / 0.5, 0.15, 1.0)
			return {"purpose": "射门", "value": (1.3 + proximity * 1.0) * reach_factor}

	var endpoint := world.clamp_to_field(hit_point + direction * field_width * 0.5, EDGE_MARGIN)
	var progress := (endpoint.x - hit_point.x) * _attack_sign() / field_width
	var zone_after := _field_progress(world, endpoint)
	var safety := _lane_clearance_ratio(world, hit_point, endpoint) * 0.6
	safety += _point_clearance_ratio(world, endpoint) * 0.4
	var own_before := hit_point.distance_to(own_goal)
	var own_after := endpoint.distance_to(own_goal)
	var clearance_gain := (own_after - own_before) / field_width
	var danger := clampf(1.0 - own_before / maxf(field_width * 0.38, 1.0), 0.0, 1.0)
	var moving_to_own_goal := (
		world.ball_velocity.length_squared() > 1.0
		and world.ball_velocity.dot(own_goal - hit_point) > 0.0
	)
	var threat := danger
	if moving_to_own_goal:
		threat = maxf(threat, clampf(1.0 - own_before / maxf(field_width * 0.55, 1.0), 0.0, 1.0))

	if threat >= 0.28 and clearance_gain > 0.02:
		var defend_value := 0.85 + threat * 0.6
		defend_value += clampf(clearance_gain * 4.0, 0.0, 0.6) + safety * 0.25
		return {"purpose": "解围", "value": defend_value}

	if progress > 0.06 and zone_after > -0.05:
		var attack_value := 0.45 + progress * 2.4
		attack_value += clampf(zone_after, 0.0, 1.0) * 0.3 + safety * 0.25
		return {"purpose": "推进", "value": attack_value}

	return {"purpose": "", "value": 0.0}


## 评估对一个敌方角色施放伤害/干扰技能的收益：伤害比例、是否在争球、是否威胁本方球门、
## 是否在对方门前压制，以及是否能打出失衡、追击眩晕目标。
func _evaluate_enemy_skill_advantage(
	world: WorldView, other: WorldView.UnitSnapshot, damage: float,
	control: bool, ball_focus_range: float
) -> Dictionary:
	var max_health := maxf(other.max_health, 1.0)
	var health_ratio := clampf(other.health / max_health, 0.0, 1.0)
	var field_width := maxf(world.field_bounds.size.x, 1.0)
	var own_goal := _own_goal_position(world)
	var attack_goal := _attack_goal_position(world)
	var ball_distance := other.position.distance_to(world.ball_position)
	var focus_range := maxf(ball_focus_range, other.attack_radius + world.ball_radius + 2.0)
	var ball_focus := clampf(1.0 - ball_distance / maxf(focus_range, 1.0), 0.0, 1.0)
	var on_ball := ball_distance <= other.attack_radius + world.ball_radius + 2.0
	var near_own_goal := clampf(
		1.0 - other.position.distance_to(own_goal) / maxf(field_width * 0.45, 1.0), 0.0, 1.0)
	var near_attack_goal := clampf(
		1.0 - other.position.distance_to(attack_goal) / maxf(field_width * 0.45, 1.0), 0.0, 1.0)

	var value := clampf(damage / max_health, 0.0, 1.5) * 1.5
	if control:
		value += 0.12
	if ball_focus > 0.0:
		value += 0.55 * ball_focus
	if on_ball:
		value += 0.1
	value += near_own_goal * 0.45 + near_attack_goal * 0.25
	if health_ratio < 0.5:
		value += 0.5 - health_ratio
	var can_imbalance := damage > 0.0 and other.health > 0.0 and other.health <= damage + 0.001
	if can_imbalance:
		value += 0.3
	if other.stunned:
		value += 0.25
	elif other.imbalanced:
		value += 0.1

	var purpose := "打血量"
	if can_imbalance:
		purpose = "打失衡"
	elif near_own_goal >= 0.35 and (on_ball or ball_focus > 0.3):
		purpose = "保护球门"
	elif other.stunned:
		purpose = "追击"
	elif near_attack_goal >= 0.4:
		purpose = "压制防线"
	elif ball_focus > 0.2:
		purpose = "争抢干扰"
	return {"value": value, "purpose": purpose, "on_ball": on_ball}


## 评估加速、跳跃或冲刺类位移的收益：节省到目标点的时间、是否去争球/接应来球、与对手的抢位差距。
func _evaluate_positional_advantage(
	world: WorldView, self_state: WorldView.UnitSnapshot, target: Vector2, distance_gain: float
) -> Dictionary:
	var distance := self_state.position.distance_to(target)
	var move_speed := maxf(self_state.move_speed, 1.0)
	var saved_time := maxf(distance_gain, 0.0) / move_speed
	var field_width := maxf(world.field_bounds.size.x, 1.0)
	var target_on_ball := clampf(
		1.0 - target.distance_to(world.ball_position) / maxf(field_width * 0.28, 1.0), 0.0, 1.0)
	var nearest_enemy := INF
	for other in world.units:
		if other.team == team or other.invulnerable:
			continue
		nearest_enemy = minf(nearest_enemy, other.position.distance_to(target))
	var race := 0.0
	if target_on_ball > 0.05 and nearest_enemy < INF:
		var margin := nearest_enemy - distance
		race = clampf(0.55 - margin / maxf(field_width * 0.25, 1.0), 0.0, 1.0)
	var value := 0.3 + clampf(saved_time / 0.35, 0.0, 1.0) * 0.5
	value += target_on_ball * 0.3 + race * 0.25

	var purpose := "机动占位"
	if role == Role.GOALKEEPER:
		purpose = "回防" if target_on_ball > 0.2 else "回位"
	elif target_on_ball > 0.25:
		purpose = "争抢球权" if race > 0.15 else "接应来球"
	elif is_primary_chaser:
		purpose = "抢占球权"
	else:
		purpose = "前插接应"
	return {"value": value, "purpose": purpose, "target_on_ball": target_on_ball, "race": race}

## 普通踢球的基础路线评分：前进收益、远离本方球门、线路与落点周围对手密度。
## 技能击球另走 _evaluate_ball_skill_route，按射门/推进/解围的目的与收益判断。
func _score_ball_route(world: WorldView, from: Vector2, target: Vector2) -> float:
	var field_width := maxf(world.field_bounds.size.x, 1.0)
	var progress := clampf((target.x - from.x) * _attack_sign() / field_width, -1.0, 1.0)
	var own_goal_safety := clampf(target.distance_to(_own_goal_position(world)) / field_width, 0.0, 1.0)
	var lane := _lane_clearance_ratio(world, from, target)
	var target_open := _point_clearance_ratio(world, target)
	var lane_weight := 0.55
	var open_weight := 0.4
	if role == Role.GOALKEEPER:
		lane_weight *= maxf(keeper_route_safety_weight, 0.0)
		open_weight *= maxf(keeper_route_safety_weight, 0.0)
	return progress + own_goal_safety * 0.4 + lane * lane_weight + target_open * open_weight

## 判断从 origin 沿 direction 的射线是否会穿过指定球门开口；goal_position 为球门中心，goal_half_height 为开口半高。
func _direction_aims_at_goal(
	origin: Vector2, direction: Vector2, goal_position: Vector2, goal_half_height: float
) -> bool:
	if absf(direction.x) <= 0.001:
		return false
	var scale := (goal_position.x - origin.x) / direction.x
	if scale <= 0.0:
		return false
	var y_at_goal := origin.y + direction.y * scale
	return absf(y_at_goal - goal_position.y) <= goal_half_height

## 踢球线路周围最近对手与安全间距的比值，范围 0..1。
func _lane_clearance_ratio(world: WorldView, from: Vector2, to: Vector2) -> float:
	var nearest := INF
	for other in world.units:
		if other.team == team:
			continue
		nearest = minf(nearest, _distance_point_to_segment(other.position, from, to))
	if nearest == INF:
		return 1.0
	return clampf(nearest / maxf(kick_lane_clearance, 0.001), 0.0, 1.0)

## 落点周围最近对手与安全间距的比值，范围 0..1。
func _point_clearance_ratio(world: WorldView, point: Vector2) -> float:
	var nearest := INF
	for other in world.units:
		if other.team == team:
			continue
		nearest = minf(nearest, other.position.distance_to(point))
	if nearest == INF:
		return 1.0
	return clampf(nearest / maxf(kick_lane_clearance, 0.001), 0.0, 1.0)

func _distance_point_to_segment(point: Vector2, from: Vector2, to: Vector2) -> float:
	var segment := to - from
	var length_sq := segment.length_squared()
	if length_sq <= 0.000001:
		return point.distance_to(from)
	var t := clampf((point - from).dot(segment) / length_sq, 0.0, 1.0)
	return point.distance_to(from + segment * t)

func _attack_goal_position(world: WorldView) -> Vector2:
	return world.right_goal_position if team == Team.OWN else world.left_goal_position

func _own_goal_position(world: WorldView) -> Vector2:
	return world.left_goal_position if team == Team.OWN else world.right_goal_position

## 按确定性摆动给踢球方向叠加敌方难度误差与触球质量误差；两者都为 0 时原样返回。
## 最终方向只在此处叠加一次；自家球门风险与执行共用同一份叠加后的方向。
## 误差角度只取决于控制器与当前帧时间，同帧多次调用复用，避免每个候选方向重复三角函数。
func _apply_aim_error(world: WorldView, direction: Vector2, quality: float) -> Vector2:
	var contact_error := contact_quality_error_radians * (1.0 - clampf(quality, 0.0, 1.0)) * _contact_error_scale
	if aim_error_radians <= 0.0 and contact_error <= 0.0:
		return direction
	if world.elapsed_time != _aim_error_cached_time:
		_aim_error_cached_time = world.elapsed_time
		_aim_error_cached_phase = (
			home_position.x * 0.031 + home_position.y * 0.017
			+ float(team) * 1.3 + float(role) * 0.9)
		_aim_error_cached_angle = (
			sin(world.elapsed_time * AIM_ERROR_FREQUENCY + _aim_error_cached_phase)
			* aim_error_radians)
	var angle := _aim_error_cached_angle
	if contact_error > 0.0:
		angle += sin(
			world.elapsed_time * CONTACT_ERROR_FREQUENCY + _aim_error_cached_phase * 1.7
		) * contact_error
	return direction.rotated(angle)
