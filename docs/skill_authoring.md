# 新增技能流程卡（技能逻辑 + 配套 AI）

> 本文件是 **match 模块新增技能与配套 AI 的作业流程卡（操作清单）**，不是机制设计文档。
> 机制以 [design_decisions.md](design_decisions.md) 的 `CONFIRMED` 决策为准，协作规矩以 [../AGENTS.md](../AGENTS.md) 与 [../project_rules.md](../project_rules.md) 为准；冲突时停止，不自行临时处理。
> **授权前提**：本卡只说明怎么做；新增/修改任何 `.gd`、`.tscn`、`.tres` 仍需用户当轮明确说“开始实现/加技能”。
> 最后核对时点：D-258（近战词条攻击范围随体型；光之刃长度、超新星半径与位移长度除外）、D-257（投掷类 3D 球体与抛物线表现、移除 2D 投掷本体）、D-256（吞噬：瞄准冲刺预览、按被吞敌人攻击力固定掉血、吞敌最短吐出时间、成功吞噬不打断冲刺）、D-255（吞噬：前摇冲刺、包球与吞敌状态、共用史莱姆包裹配置）、D-254（替身术：交换位置与职责及持续换回）、D-253（投掷类技能透视实体圆球）、D-252（牵引光束普通攻击打断与首帧穿墙修复）、D-251（暴风雪：跟随自身的持续范围寒冷）、D-250（反射力场与可反射投射物接口）、D-249（追球冲刺）、D-248（引力井）、D-247（棉花炸弹与新词条“投掷”）、D-245（牵引光束与新词条“偏移”、`BallLike` 偏移接口）、D-236（技能参数中文名由脚本 `PARAM_LABELS` 提供）、D-235（球高速指数减速与试验场球速参数）、D-234（滚木：按住蓄力 + 滚动体）、D-231（震荡附魔与事件驱动球状态）、D-230（星坠）、D-229（AI 性格五轴与复合贡献向量）、2026-12-28 压测口径与 AI 热路径优化方法、2026-12-29 流程复盘（请求预算、开工输入分级、接口速查、验证口径、文档锚点）；技能表 48 个技能；行号会漂移，**一律先 grep 锚点再读行段**，不要依赖固定行号。
> **请求预算见第 7 节**：一个新技能的目标是 10 轮请求以内；接口签名查 4.10，不要为此去读控制器与单位脚本。

## 1. 开工输入（机制与词条缺项先问，其余按默认并列入交付说明）

下任务时按本节末尾的模板一次给齐；代理开工时先逐项核对。“必须由用户给”的项缺了就先问，不要自行补全；“可按默认”的项照默认处理，并写进交付说明的假设清单。

| 输入 | 必须由用户给（缺了先问） | 可按默认（交付说明里列出） |
| --- | --- | --- |
| 正式依据 | 决策编号，或用户当轮的机制指令；触及未确认机制先停（`AGENTS.md` 第 3 节） | — |
| 技能标识 | 中文名与词条标签；不属于哪个词条也写明 | `id`：中文名译成 `snake_case`，入表后不再改 |
| 机制细节 | 下方清单里影响玩法的每一项；没给的先问，或由用户明确说“由你定” | — |
| 原型分类 | — | 代理按第 2 节选最接近的样板；组合原型只补读差异部分 |
| 数值初值 | 用户给定的数值 | 其余参照同类技能定初值，并标明哪些是初值；文档仍不记数值 |
| 装备途径 | 要写入正式角色的 `skill_ids` 时，点名角色 | 只进技能试验场；入表后技能会自动进入“学习新技能”的可学范围 |
| 表现范围 | 要接透视 3D 表现时明确授权（D-180～D-184） | 只做逻辑与既有地面绘制（见 4.2、4.9） |
| 性格与成本档位 | — | 代理按技能是否同时产生球路、对敌、区域/团队等多类价值，决定是否提交贡献向量（4.4） |

- 用户当轮给出的是新机制而没有决策编号时，按 `project_rules.md` 第 8 节“正式决策变更 → 先记录再改”，**开工前**先在决策表追加编号再实现；决策只写用户给出的机制，其余实现口径注明不属于确认范围（样板 D-188、D-230）。
- 词条以用户给出的为准，不要按“独立飞行的攻击体”自行推断“投射物”：用户说明投射物会被屏障阻挡，而无视屏障的穿透技能不算（先例：星坠，D-230，只带“穿透、重攻击”）。
- 近战词条特点（D-258）：带“近战”词条的新技能，其攻击范围尺寸（矩形长宽、扇形半径、圆形半径等）应按施放者体型半径换算，并在运行时、预览与 AI 评估中共用同一份换算；位移长度不随体型缩放（先例：飞踢冲刺距离、弹簧跳跃单跳距离）；如遇特别注明（如光之刃长度、超新星半径）按其固定口径处理。

**机制细节清单**（提示词没覆盖、又会影响玩法的项，逐项核对）：

- 形状：判定形状与方向；哪些尺寸固定，哪些随距离或时间变化。
- 运动：速度与射程；速度随距离还是随时间变化。
- 命中：影响哪些对象（敌方角色、召唤物、球、队友）；每个目标结算一次还是多次；击退与击球的方向。
- 施放代价与打断：站定、前摇或蓄力的时长与结束条件；被击退或眩晕打断后，效果是取消还是继续。
- 结束与清理：自然消失的条件；重新开球、试验场复位、调试替换栏位时的清理。

**任务模板**（复制后填写，方括号里留一个选项）：

```text
按 docs/skill_authoring.md 新增技能“<中文名>”（id：<snake_case>）和配套 AI。
- 词条：<词条列表；不属于哪个词条也写明>。
- 机制：<逐条写出给出的机制>。
- 没说到的机制细节：[先问我] / [你按同类技能的惯例定，开工前列出假设等我确认] / [你定，交付说明里列出]。
- 数值：<已给定的数值>；其余参照同类技能定初值，并标明哪些是初值。
- 装备：只进技能试验场 / 装备到 <角色>。
- 表现：逻辑 + 地面绘制 / 同时接 3D 占位。
```

## 2. 原型 → 最小样板（只读一个样板对，不要泛读）

| 技能原型 | 逻辑样板（行数量级） | 配套 AI 样板 | 按需再读的运行时 |
| --- | --- | --- | --- |
| 即时增益/无方向、范围判定 | `butterfly_dance_skill.gd`（小） | `ai/ai_butterfly_dance_evaluator.gd`（小） | 复用 `SkillTelegraphVisual`，无独立运行时 |
| 前摇 + 矩形即时伤害 | `laser_skill.gd`（中） | `ai/ai_laser_evaluator.gd`（中） | 无独立运行时；站定写法见 4.1 |
| 站定推出 + 几何判定的飞行体（无视地形与屏障） | `star_fall_skill.gd`（小） | `ai/ai_star_fall_evaluator.gd`（中） | `skill_star_fall.gd`（中：扫掠判定与弧形地面绘制） |
| 投射物 + 命中范围爆炸 | `wind_bomb_skill.gd`（小） | `ai/ai_wind_bomb_evaluator.gd`（小） | `skill_wind_bomb.gd`（中） |
| 穿透投射物 + 吸血 | `bat_swarm_skill.gd`（小） | `ai/ai_bat_swarm_evaluator.gd`（中） | `skill_bat_swarm.gd`（中） |
| 召唤物（独立实体、数量上限、AI 计数） | `summon_dog_skill.gd`（中） | `ai/ai_summon_dog_evaluator.gd`（小） | `skill_dog_summon.gd`（大，仅本原型读）、`world_view.gd` 快照字段 |
| 自身位移/近战 | `flying_kick_skill.gd` | `ai/ai_flying_kick_evaluator.gd` | 位移运行时 `fly_kick_runtime.gd` |
| 按住蓄力技能 | `spring_jump_skill.gd` | `ai/ai_spring_jump_evaluator.gd`（中） | `spring_jump_*` 预览/落点/冲击脚本 |

读取纪律：

- 先整读**基类** `scripts/match/skill.gd` 与 `scripts/match/ai/ai_skill_evaluator.gd`（合计约 210 行，是骨架来源），再读选定的**一个**原型的逻辑样板、AI 样板与运行时；基类、样板与第 3 节的锚点命令在同一条消息里并行读取。
- 组合原型（例如“站定 + 飞行体”）只补读另一原型的差异片段（如 `laser_skill.gd` 里的行动锁写法），不要把第二套样板整读；AI 样板只读一个。
- 常用接口签名查 4.10 速查表；不要为了查签名去读 `ai_controller.gd`、`unit.gd`、`world_view.gd`。
- 以下大文件/大评估器**只按 grep 命中行段读，禁止整读**：`ai_controller.gd`、`skill_preview.gd`、`world_view.gd`、`pitch.gd`、`pitch_view.gd`、`skill_lab.gd`、`ai/ai_tofu_fortress_evaluator.gd`、`ai/ai_rolling_attack_evaluator.gd`、`skill_dog_summon.gd`。
- 本卡已经给出默认做法的事（如 4.9 的 3D 表现默认不做、4.2 的本体显示方式）不要再去读大文件求证。
- 用最近同类提交当“变更面模板”，比全仓 grep 快：

```powershell
git show 797b65e --stat
git show 797b65e -- scripts/match/butterfly_dance_skill.gd scripts/match/ai/ai_butterfly_dance_evaluator.gd
```

## 3. 注册面清单（逐个核对，漏一个就可能静默失效）

| # | 接入点 | 文件 | 必需性 |
| --- | --- | --- | --- |
| 1 | 技能逻辑类 `class_name XxxSkill extends Skill` | `scripts/match/<id>_skill.gd` | 必需 |
| 2 | 投射物/召唤物/区域等运行时实体 | `scripts/match/skill_<id>.gd`（必要时配 `scenes/match/skill_<id>.tscn`） | 按需 |
| 3 | 技能表数据：`ext_resource` + `[sub_resource]` + 末尾 `skills` 数组 | `scenes/match/skill_table.tres` | 必需 |
| 4 | AI 评估器 `extends AiSkillEvaluator`（性格权重由控制器统一注入，复合贡献见 4.4） | `scripts/match/ai/ai_<id>_evaluator.gd` | 配套 AI 必需 |
| 5 | 把评估器 preload 加进 `SKILL_EVALUATOR_SCRIPTS` 数组 | `scripts/match/ai_controller.gd` | 配套 AI 必需 |
| 6 | 专属瞄准预览绘制分支 | `scripts/match/skill_preview.gd` | 可选；无分支时走 `else` 默认圆圈 |
| 7 | AI 快照字段/计数（评估器只读 `WorldView` 快照，不直接读节点） | `scripts/match/world_view.gd`，必要时 `unit.gd` 加查询方法 | 按需（召唤物数量、持续状态等） |
| 8 | 正式角色装备：在角色行的 `skill_ids` 加 id | `scenes/match/character_table.tres`（grep `skill_ids`） | 按需；技能试验场自动加载全表，不需要改 |
| 9 | 透视 3D 表现 | `pitch_view.gd` / 3D 占位映射 | **默认不做**，需单独授权（4.9） |

注意：

- 入表顺序：先写完新脚本并跑一次 `--import` 生成 `.uid`，再写技能表的 `ext_resource`（见 4.3 与第 5 节）。
- `skill_lab.gd` 已 `preload` 共享 `skill_table.tres`；只要第 3 步入表，技能试验场即可选到，不必为试验场改代码。
- 带“投射物”词条的新投射物运行时要在 `_ready()` 加入 `Skill.REFLECTABLE_PROJECTILE_GROUP`，并实现 `get_reflect_radius()` 与 `reflect_projectile(new_owner)`，否则反射力场与 AI 投射物快照看不到它（D-250）。
- 评估器由 `AiController._init()` 遍历数组自动 `new()` + `bind()`；**普通技能不要加** `_missile_evaluator` 那样的 const/专用字段，那是每帧特殊调用的历史特例（grep `MISSILE_EVALUATOR_SCRIPT` 可见）。
- `_evaluate_skills()` 每帧遍历全部评估器并调用 `evaluate()`，没有“是否装备”的统一守门；**未装备本技能必须由评估器自己处理**（见 4.4 骨架）。

注册锚点一次取齐（在项目根目录执行一条命令）：

```bash
grep -n "const SKILL_EVALUATOR_SCRIPTS" scripts/match/ai_controller.gd                                                                 # 评估器数组头
awk '/const SKILL_EVALUATOR_SCRIPTS/{f=1} f&&/^\]/{print prev; exit} f{prev=NR": "$0}' scripts/match/ai_controller.gd                  # 数组最后一行
grep -n "skill is" scripts/match/skill_preview.gd | tail -n 2                                                                          # 预览分支链末两项
grep -n "ext_resource" scenes/match/skill_table.tres | tail -n 1                                                                       # 技能表最后一个 ext_resource
grep -n "^\[resource\]" scenes/match/skill_table.tres                                                                                  # 技能表 sub_resource 插入点
```

## 4. 实施步骤

### 4.1 技能逻辑脚本

新建 `scripts/match/<id>_skill.gd`，命名与节点规范遵循 `AGENTS.md` 第 6 节。骨架（仅示意外形，签名以 `skill.gd` 为准）：

```gdscript
class_name XxxSkill
extends Skill

## 一句话机制：判定形状、命中规则、冷却启动时机、特殊状态。

## 技能试验场“数值”页的参数中文显示名；新 @export 参数必须在这里登记（D-236）。
const PARAM_LABELS := {
	"radius": "范围半径",
}

@export_group("<技能分组名>")
## 参数名与作用；具体数值不写进文档，默认值由设计/用户给定。
@export var radius: float = 0.0

## 由 Unit.try_use_skill() 通过栏位、冷却与行动状态检查后调用。
func activate(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false
	# 1) 判定与效果；伤害/球速/击退统一用基类：
	#    get_damage(unit) / get_ball_kick_speed(unit) / get_knockback_speed(unit)
	# 2) 成功后启动冷却：unit.start_skill_cooldown(slot, cooldown)
	#    冷却若在前摇/效果结束后才启动，沿用 speed_boost / laser 的既有模式。
	# 3) 亮显、预警、余效优先复用 SkillTelegraphVisual / SkillAreaVisual。
	return true
```

- 按住蓄力才覆盖 `uses_hold()` / `begin_hold()` / `release_hold()` / `cancel_hold()`；普通瞬时技能不要加。
- 站定或前摇：`var token := unit.begin_skill_action(slot)`（返回 0 表示当前被锁，直接返回 `false`），之后用 `unit.end_skill_action(token)` 解除；受击退、眩晕、重新开球与调试替换栏位都会让 token 失效（详见 4.10）。
- 由运行时持有行动锁时，每条结束路径都要解除它：自然结束、参数无效、施放者失效、`dismiss()`（重新开球、试验场复位、替换栏位）。
- 不要在技能里自造伤害/攻击力换算公式；公共换算已在基类。
- 新增 `@export` 参数即可调参数：**文档只记参数名与作用，不记数值、不改既有默认值**；同时在技能脚本的 `const PARAM_LABELS := {...}` 登记参数中文显示名（D-236），嵌套资源脚本同样声明同名常量，公共参数名由 `Skill.COMMON_PARAM_LABELS` 提供。
- 内置 API 先 grep 仓库里的既有写法再用，不要凭印象写。例：角度换算用 `deg_to_rad()`，本引擎的 GDScript 没有 `DEG_TO_RAD` 常量。

### 4.2 运行时实体（按需）

- 投射物、召唤物、持续区域参考第 2 节对应样板；碰撞层、分组、伤害结算沿用同类，不新造通道。
- 效果节点约定：加入 `skill_effects` 组，带 `owner_unit`、`source_slot` 与 `dismiss()`；重新开球、试验场复位与 `Unit.replace_skill_slot()` 靠这三样清理（样板 `skill_bat_swarm.gd`）。
- 需要改变所属单位位移、碰撞、显隐或体型的持续状态，可写单位级运行时（样板 `devour_runtime.gd`：在 `Unit._init()` 绑定、`_physics_process()` 推进、`reset_state()`/`_exit_tree()`/`replace_skill_slot()` 清理，并在受击与生命归零钩子里处理打断）；对应 AI 快照状态按需加入 `WorldView.UnitSnapshot`（先例 `devour_busy`）。
- 命中判定：常规飞行体用 `Area2D` + 碰撞掩码；需要无视地形与屏障时，掩码不含墙壁与屏障层，或者直接用几何判定。形状特殊（非矩形、圆形）或每帧变形的判定，优先写成静态几何函数，让运行时与 AI 评估器共用（先例 `SkillStarFall.circle_intersects_arc()`）。目标可能在两帧之间穿过较薄的判定区：每帧按“上一帧位置到当前位置”的扫掠区间结算。
- 本体显示的默认做法（即 4.9 所说的“既有 2D 绘制”）：节点里调用 `PitchDraw.register(self)`，在 `_draw()` 中用 `PitchDraw.circle / arc / rect / line / dashed_line / colored_polygon / polyline / set_transform` 绘制；透视反馈覆盖层会把这些图形重录并投影到地面，普通 2D 与透视视角都能看到（样板 `skill_heal_pulse.gd`、`skill_star_fall.gd`）。带 `get_perspective_visual_state()` 的节点才会由 `PitchView` 生成 3D 占位，属于第 3 节第 9 项。
- 纯代码能生成的视觉优先复用 `SkillTelegraphVisual`、`SkillAreaVisual` 与既有 `skill_*` 运行时；确需新场景才建 `scenes/match/skill_<id>.tscn`，并遵守“脚本/场景镜像目录”。
- 召唤物需要 AI 感知数量/状态时，走第 4.7 步快照，不要让评估器持有节点引用。

### 4.3 注册技能表 `scenes/match/skill_table.tres`

只做三处**局部文本插入**，不要整文件重写（复杂资源整存可能丢 uid/产生多余覆盖，见 `AGENTS.md` 第 8 节）：

1. 文件头部加一行 ext_resource，id 接续现有编号（看头部最大的 `N_<name>`，以实际为准）：

   ```ini
   [ext_resource type="Script" uid="uid://<与生成的 .uid 文件一致>" path="res://scripts/match/<id>_skill.gd" id="<N>_<id>"]
   ```

   `uid` 的写法与相邻条目一致：新脚本写完后先跑一次 `--import`，Godot 会生成 `<id>_skill.gd.uid`，把其中的 uid 复制进来。
2. 在 `[resource]` 段之前加 sub_resource，字段顺序对齐相邻技能：

   ```ini
   [sub_resource type="Resource" id="Resource_<id>"]
   resource_name = "<中文名>"
   script = ExtResource("<N>_<id>")
   id = &"<id>"
   name = "<中文名>"
   cooldown = <由设计/用户给定>
   rarity = <0 普通 / 1 稀有 / 2 史诗；按机制复杂度与数值人工标定，D-237>
   icon_color = Color(...)
   tags = Array[StringName]([&"<词条>"])
   description = "<玩家可见简介；允许为空，不参与逻辑>"
   ```

3. 把 `SubResource("Resource_<id>")` 追加到文件末尾 `skills = Array[ExtResource("2_skill")]([...])` 数组中。

保存后可用 `SkillTable.validate()` 的规则自查：id 非空且唯一、name 非空、`cooldown > 0`、tags 非空且不重复。

### 4.4 AI 评估器

新建 `scripts/match/ai/ai_<id>_evaluator.gd`（注意：**无 `class_name`**，靠 `ai_controller.gd` 的 preload 路径注册）。骨架：

```gdscript
extends AiSkillEvaluator

## 策略一句话：候选锚点来源、收益口径、是否枚举方向、复杂度（应随人数/目标线性）。

const SKILL_NAME := "<中文名>"

func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无<中文名>栏位"
	for slot in range(self_state.skills.size()):
		var skill := self_state.skills[slot] as XxxSkill
		if skill == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		# 计算 direction / target_label / purpose / value / action_text，然后：
		# ai._offer_skill(slot, direction, SKILL_NAME, target_label, purpose, value, action_text)
		return
	if not has_slot:
		ai._clear_skill_decision(SKILL_NAME)
		return
	ai._report_skill_decision(world, SKILL_NAME, false, "", 0.0, 0.0, reason_code, reason_text)


func has_skill(self_state: WorldView.UnitSnapshot) -> bool:
	for skill in self_state.skills:
		if skill is XxxSkill:
			return true
	return false
```

提交候选用到的接口见 4.10 速查表（签名以 `ai_controller.gd` 实际定义为准，发现不一致时回填本卡）：

- 评估器只负责给出合法候选、归一化的 `purpose` 与原始收益；统一择优、反应延迟、自家球门风险与性格权重都在控制器里，评估器不要越权。
- `purpose` 不要自造：对敌收益取 `_evaluate_enemy_skill_advantage()` 返回的目的，球路取 `_evaluate_ball_skill_route()` 返回的目的；目的键全集是 `ai_controller.gd` 的 `PERSONALITY_PURPOSE_WEIGHTS`。
- 成本口径照同类评估器，不要自造：用了 `_assess_projectile_shot()` 的按“原始收益 × 命中概率 − 冷却成本”计值（先例蝙蝠群、星坠）；没有使用出手机会评估的直接用原始收益（先例激光、光之刃）。站定与前摇的时间不单独折算成本。
- 需要蓄力逐帧瞄准或持续状态决策时才覆盖 `handle_charge()` / `update_active()`；普通技能不覆盖。

**性格接入（D-229，机制详见 `docs/match.md` 7.22）**：

- 评估器**不直接读五轴刻度、不按角色 id/名字或技能名分支**；性格权重、冷静温度与确定性抽样都在控制器统一完成，评估器只负责给出合法候选、归一化 `purpose` 与原始收益。
- 单一目的技能：照常提交一个 `purpose` 即可，控制器自动套性格权重，无需额外代码。
- 复合技能（一次出手同时产生球路价值、对敌伤害/控制、区域/团队价值）：在 `_offer_skill()` 末尾的 `contributions` 参数传贡献向量 `[{ "purpose": <归一化目的键>, "value": <该贡献的原始收益> }, ...]`；控制器按各贡献价值加权平均性格倍率并写入决策事件。样板：`ai_flying_kick_evaluator.gd`、`ai_laser_evaluator.gd`、`ai_heavy_punch_evaluator.gd`、`ai_star_fall_evaluator.gd` 等（`grep -n contributions scripts/match/ai/`）。
- 评估器内部对多个方向/目标做同类比较时，用 `ai.get_personality_weighted_value(purpose, skill_name, value, contributions)` 取性格加权后的值排序，与控制器择优口径一致；**收益门槛、硬风险与资格判断仍用未加权原始收益**，性格不能把不合格候选变成合格。

**成本纪律与热路径工具箱（D-171；2026-12-28 优化方法）**：

- 候选锚点优先复用 `_choose_projectile_target()`、`_assess_projectile_shot()`、`_line_ball_contact()`、`_evaluate_ball_skill_route()`、`_evaluate_positional_advantage()` 等既有估算；不逐敌人重复搜索、不做高复杂度枚举（参照 `docs/match.md` 7.31、7.32 的成本说明）。
- 动手前先列成本模型：`评估调用次数 × 候选数 × 预测步数 × 每步地形/单位检查数`；候选漏斗先走冷却/射程/球权/硬风险等廉价门控，再做距离/AABB/可达性保守预筛，只让少数候选进入完整模拟。预测只模拟会改变本次选择的内容，不默认做全方向、全时长、全目标搜索（`docs/match.md` 7.1.1）。
- 同帧可共享的计算用 `world.evaluator_cache`（帧内只读字典，随 `WorldView` 失效）：共享球路预测、按队伍区分的触球竞速、无技能基准球路、与候选方向无关的目标预筛等；缓存键必须覆盖队伍、技能实例、预测时长、速度缩放等全部影响因素，缓存结果不得被评估器改写。先例：`ai_tofu_fortress_evaluator.gd`（基准球路、方向无关目标线预筛）、`ai_rolling_attack_evaluator.gd`（预测球路、帧模拟计数），grep `evaluator_cache` 定位。
- 地形/几何查询：复用 `TerrainMap` 预编译静态多边形/圆柱与保守包围盒剔除；直线与恒向位移的地形可行性一次算完，不要在“候选方向 × 目标线 × 预测步”循环里重复发起相同查询。
- 减少热路径分配与字符串拼接：步进轨迹优先用 `Packed*Array` 或复用数组/字典，避免每步 new `Dictionary`；缓存键用结构化整数或短前缀，不要每帧 `var_to_str()` 大对象；`_report_skill_decision()`、冷却文本格式化、瞄准误差三角函数等“每帧每技能都走”的公共路径优先缓存结果（`docs/history.md` 教训 43）。
- 语义不变的优化（帧缓存、预编译、剔除、距离平方、少分配）与行为性降载（砍候选上限、降预测精度、提前接受、降频）**分开提交、分开记录**；后者会改变 AI 决策，必须先经用户确认并写入决策/文档，不能包装成等价优化。
- 测量注意：`--ai-perf-detail` 的明细计时本身计入被测耗时；同机后台负载可使数值波动约 1.4～1.5 倍，优化前后在同一时段交叉复测，并同时记录整体 AI 决策段均值作为负载参考（`docs/history.md` 教训 44）。

**耗时安全线与交付压测（压测约定，见 `docs/match.md` 7.1.1）**：

- 安全线：单技能评估器次均 ≤ 0.10 ms、单次最大 ≤ 2.0 ms（6 个单位同带时帧均贡献 ≤ 0.60 ms）；次均 ≥ 0.20 ms 或最大 ≥ 4.0 ms 视为明显超线，必须先优化或书面说明原因。
- 新增或大改评估器**交付前必做**压力测试（命令见第 5 节）。
- 交付说明与第 6 节文档同步必须给出该评估器的**次均、最大与 6 人同带帧均贡献**，并与安全线对照；压力场景整体 AI 帧峰值还混有走位策略、地形寻路与步行成本，引用时与技能评估器耗时分开，不能全部归因于新技能。
- 豆腐要塞、滚动出击与飞弹已在 2026-12-28 按上述方法完成一轮热路径优化（见 `docs/match.md` 第 0 节“AI 评估热路径安全优化”与 7.1.1 实测记录）；改到这三个评估器时按同一口径复测，确认仍在线内。

### 4.5 注册评估器

在 `scripts/match/ai_controller.gd` 的 `SKILL_EVALUATOR_SCRIPTS` 数组末尾（第 3 节的锚点命令可以定位）按现有格式加一行：

```gdscript
	preload("res://scripts/match/ai/ai_<id>_evaluator.gd"),
```

数组顺序无语义；不要改 `_init()`、不要加 perf 键（键由脚本路径自动生成），除非该评估器是控制器每帧直调的特例。

### 4.6 专属预览（可选）

- 技能无专属分支时，`skill_preview.gd` 的 `_draw()` 走 `else` 画默认圆圈；即时/自身效果技能（如蝶舞）通常不需要改这里，技能内的 `SkillTelegraphVisual` 已负责范围亮显。
- 需要方向射线、特殊形状或蓄力轨迹时，才在 `_draw()` 的 `skill is XxxSkill` 分支链末尾（第 3 节的锚点命令可以定位）加 `elif` 与 `_draw_xxx()`，绘制只读技能参数与方向，不改玩法状态。预览节点的原点是施放者中心，`direction` 是瞄准方向；专用形状先写成静态函数，再与运行时共用（先例 `SkillStarFall.build_arc_polygon()`）。

### 4.7 AI 快照与单位查询（按需）

- 评估器只能读 `WorldView` 与其 `UnitSnapshot`；需要新感知（召唤物计数、技能持续状态等）时，在 `world_view.gd` 的快照类加字段并在构建处填充（先例：`active_dog_count`，grep 定位）。
- 状态本体与查询方法放 `unit.gd` 或对应 runtime（先例：`start_external_speed_boost()`、`SummonDogSkill.get_active_dog_count()`）。
- 不为方便 AI 而让表现层/节点引用反向驱动逻辑（D-184）。

### 4.8 装备到正式角色（按需）

- 只在试验场验证：技能入表即可。
- 要让正式比赛角色携带：在 `scenes/match/character_table.tres` 对应角色的 `skill_ids = Array[StringName]([...])` 中加 `&"<id>"`；角色模板/队伍 `.tres` 的其他改动遵循数据归属与授权范围，不批量改队伍配置（`AGENTS.md` 第 3 节：示例最多 1～2 个）。

### 4.9 透视 3D 表现（默认不做）

新技能默认只接逻辑与既有地面绘制（D-188、D-189 批次与星坠 D-230 都是这个口径，显示做法见 4.2）。投射物/召唤物的只读 3D 占位映射与完整迁移属 `docs/match.md` 第 14 节范围，需用户另行授权；3D 表现不得反向驱动物理或玩法。

- “投掷”词条技能的默认透视视觉（D-253、D-257、D-260）：3D 实体圆球（`kind = "orb"`，半径按技能）+ 各技能独立的 `@export throw_height`（只影响视觉的抛物线峰值高度，须登记 `PARAM_LABELS`），运行时 `get_perspective_visual_state()` 返回 `flight_progress` 与 `arc_height = throw_height`；`PitchView` 会在地面逻辑位置自动显示半透明黑色影子（不随抛物线抬升）。新投掷技能默认按此接入。

### 4.10 接口速查（核对时点同文首；与代码不一致时以代码为准，并回填本卡）

评估器一侧（`ai` 是所属的 `AiController`，只读 `WorldView` 快照）：

| 接口 | 返回 | 用途 |
| --- | --- | --- |
| `ai._skill_block_reason(self_state, slot)` | `String`，空表示可用 | 栏位、冷却、行动锁定等硬门槛 |
| `ai._offer_skill(slot, direction, skill_name, target_label, purpose, value, action_text, floor = SKILL_MIN_ADVANTAGE, ball_contact = false, release = false, actual_ball_contact = null, contributions = [])` | 无 | 提交一个候选 |
| `ai._report_skill_decision(world, skill_name, fired, target, score, threshold, reason_code, reason_text, purpose = "")` | 无 | 记录未发原因或决策摘要 |
| `ai._clear_skill_decision(skill_name)` | 无 | 未装备本技能时清除摘要 |
| `ai._annotate_last_offer(option)` | 无 | 把 `hit_probability`、`gross_score`、`cooldown_cost`、`angle_error` 附到刚提交的候选 |
| `ai._assess_projectile_shot(world, self_state, shot_key, direction, travel_time, travel_distance, target_speed, target_radius, projectile_radius, area_radius, salvo_count, target_is_ball, cooldown_seconds, error_factor = -1.0)` | `{probability, cost, direction, angle_error}` | 出手机会评估：命中概率、冷却成本、叠加一次瞄准误差后的方向 |
| `ai._evaluate_enemy_skill_advantage(world, other, damage, control, ball_focus_range)` | `{value, purpose, on_ball}` | 对敌收益与目的键 |
| `ai._evaluate_ball_skill_route(world, hit_point, direction)` | `{purpose, value}` | 球路收益；目的为空表示没有明确收益 |
| `ai._line_ball_contact(world, origin, direction, reach, half_width, kick_speed, lead, velocity_scale, kind, value_counted)` | `ActualBallContact` 或 null | 沿直线的球接触 |
| `ai._apply_aim_error(world, direction, quality)` | `Vector2` | 只叠加一次瞄准误差 |
| `ai.get_personality_weighted_value(purpose, skill_name, value, contributions = [])` | `float` | 评估器内部给同类候选排序 |
| `AiController.SKILL_MIN_ADVANTAGE` | 常量 | 默认收益门槛 |

- 快照字段（只读）：`world.units`（每个元素是 `UnitSnapshot`，常用 `position`、`velocity`、`body_radius`、`team`、`unit`、`invulnerable`、`health`、`max_health`、`stunned`）；`world.ball_position`、`ball_velocity`、`ball_radius`、`ball_attack_protected`；`world.predict_ball_position(time, velocity_scale = 1.0)`（帧内缓存）；`world.prediction_horizon`；`world.evaluator_cache`；`self_state.skills`、`position`、`body_radius`、`unit`、`role`、`devour_busy`。
- `ActualBallContact.make(expected, confidence, point, out_direction, out_speed, kind, source, value_counted = false, purpose = "")`：`Kind` 用 `PRIMARY`（主要目的就是处理球）或 `INCIDENTAL`（附带击球），`Source` 用 `DIRECT_PATH` 或 `AREA_SWEEP`。附带击球即使没有球路收益也要登记，供控制器做自家球门风险判断。

运行时一侧：

| 接口 | 用途 |
| --- | --- |
| `unit.begin_skill_action(slot = -1, move_speed_multiplier = 0.0)`，返回 token | 进入行动锁，默认站定；返回 0 表示当前被锁 |
| `unit.end_skill_action(token)` / `unit.is_skill_action_active(token)` | 解除或查询行动锁；受击退、眩晕、重新开球、调试替换栏位会让 token 失效，轻攻击不会 |
| `unit.start_skill_cooldown(slot, seconds)` | 开始冷却 |
| `unit.take_heavy_hit(damage, direction, knockback_speed, source)` / `unit.take_light_hit(...)` | 角色受击；重攻击同时造成伤害与击退，跳跃空中不生效 |
| `get_damage(unit)` / `get_ball_kick_speed(unit)` / `get_knockback_speed(unit)`（`Skill` 基类） | 统一的伤害、球速、击退换算 |
| `SkillTurret.take_heavy_hit(damage, direction, knockback_speed)`、`is_alive()`、`get_body_radius()`、`team` | 炮台与全部召唤物共用（史莱姆、狗狗、气球都继承 `SkillTurret`） |
| `Ball.redirect(speed, direction, attacker = null, normal_strike = false)`、`get_radius()`、`velocity` | 击球；球被召唤物包裹控制时自动无效；普通击球传 `normal_strike = true` 才触发球状态，技能击球保持默认 false |
| `Ball.add_status(status)`、`get_status(id)`、`clear_statuses()`、`get_shock_stack_count()`、`notify_owner_slot_replaced(owner_unit, slot)`、`get_last_attacker()` | 事件驱动的球状态登记：`BallStatus` 子类只在 `on_normal_struck()` / `on_wall_bounce()` / `on_owner_slot_replaced()` / `on_reset()` 被调用，不逐帧轮询（样板 `shock_status.gd`） |
| `ShockStatus.resolve_shock(ball, radius, damage, knockback_speed, attacker_team, source, visual_duration = 0.0, visual_owner = null, visual_slot = -1)` | 以球心结算一次不作用于球自身的重攻击冲击，攻击不属于 `attacker_team` 的角色与炮台 |
| `BallLike.collect(tree)`、`BallLike.get_radius(target)`、`BallLike.get_velocity(target)`、`BallLike.add_velocity(target, delta_velocity)`、`BallLike.redirect(target, speed, direction, attacker, normal_strike)` | 球类目标统一入口：实际球体 `Ball` 与冰冻角色统一按球处理；`add_velocity()` 供偏移等持续效果逐帧累加速度（D-244、D-245） |
| `Unit.GROUP_NAME`、`SkillTurret.GROUP_NAME`、`Ball.GROUP_NAME` | 几何判定时遍历用的分组 |
| `unit.is_devour_busy()` / `begin_devour_hold(holder)` / `end_devour_hold(holder)` / `is_devour_held()` | 吞噬冲刺或吞入状态的查询；被吞状态进入（隐藏、关闭碰撞、不可行动与受伤）与解除 |
| `unit.clear_motion_for_swap()`、`pitch.get_unit_role(unit)` / `swap_unit_roles(a, b)` / `set_unit_role(unit, role)` / `set_unit_home(unit, home)` | 位置交换前清理运动；单位职责与职责基准站位的查询、交换与恢复（同步 AI 控制器） |

## 5. 验证（先自查，再尽量一轮跑完；headless 只读，不弹窗、不开编辑器）

### 5.1 验证前自查

写完代码先对照下面各项，一次改完再验证；验证之后又改了代码，就要重跑受影响的步骤：

1. 机制与用户输入逐条对应；自己补的机制细节与数值初值已列入交付说明的假设清单。
2. 技能表词条与用户给出的一致。
3. 行动锁在每条结束路径上都会解除；初速、距离、时长等参数为 0 时技能仍会结束。
4. 评估器：未装备时调用 `_clear_skill_decision()`；目的键与成本口径照 4.4。
5. 内置 API 与仓库既有写法一致。

### 5.2 执行

引擎路径、`APPDATA` 重定向等本机事实以 `AGENTS.local.md` 为准。执行前说明，设固定硬超时，超时即杀且不原样重试。每条命令自己筛出错误行与关键结果，不要在下一条请求里再翻日志。

| 步骤 | 命令要点 | 时机与判定 |
| --- | --- | --- |
| ① 导入 | `--headless --path <project> --import`；筛 `SCRIPT ERROR`，并打印新脚本的 `.uid` | 新脚本与注册类改动写完后执行一次。退出码为 0 也可能有解析错误；出现时修掉后重跑本步 |
| ② 冒烟 | `--headless --path <project> --quit-after 120 res://scenes/match/pitch.tscn`；筛 `ERROR` | 技能表写完后执行；覆盖技能表、评估器、预览等被引用脚本 |
| ③ 脚本检查 | 每个新增或大改脚本一次：`--headless --path <project> --check-only --script res://<脚本路径>`；筛 `ERROR` | 与②在同一轮执行 |
| ④ AI 压测 | `--headless --path <project> res://scenes/tools/ai_observation.tscn -- --ai-perf-auto --ai-perf-detail --ai-perf-skill=<id> --ai-perf-ticks=600`；多个技能分摊 12 个栏位时改用 `--ai-perf-skill-pack=<id1,id2,...>` | 新增或大改评估器必做；打印 `AI物理帧 ms` 与 `评估:<id>` 两行即可 |

- 通过标准：各步退出码为 0，且没有 `ERROR` / `SCRIPT ERROR`。以下几类不算失败：`AGENTS.local.md` 列出的环境级错误；冒烟日志里既有资源的 `invalid UID` 警告；观察场压测在报告之后打印的 `ObjectDB instances were leaked at exit` 与 `resources still in use at exit`（2026-12-29 实测是工具退出的既有现象，换技能后数字不变）。提示出现在报告之前，或数字明显不同时，再排查。
- 压测固定标准球场、600 个有效 AI 帧，合成角色模板只在进程内覆盖技能栏位、不写角色表；同机单次结果只用于热点排序与门槛判断，不是跨机基准，观察场不写报告文件（`docs/match.md` 7.16）。
- headless 只做只读验证：不写会改状态、模拟输入或联网的测试脚本；**不做窗口验证**（用户既定规则）。

### 5.3 验证能证明什么

- 能证明：资源与脚本加载通过、脚本检查通过、评估器耗时在安全线内。
- 不能证明：技能是否被 AI 实际放出，以及命中、行动锁解除、消失、预览形状等运行时行为。压测报告不含释放次数，不要为了寻找“是否放出”的证据另跑对照。
- 交付说明里直接写明哪些没有验证，并附上下面这份清单，供用户在技能试验场确认：
  1. 按住技能键时，预览的形状与方向正确。
  2. 释放后的本体显示、命中对象、击退与击球方向符合设计。
  3. 站定、前摇或蓄力在预定条件下结束；被击退或眩晕打断后的表现符合设计。
  4. 技能在预定条件下消失；重新开球与试验场复位后没有残留。
  5. AI 会在合理的时机与方向释放（观察场或试验场的 AI 对局）。

## 6. 文档同步（先一条命令取齐锚点，再一轮并行改完）

新增技能属于机制内容，**不适用小改动快速通道**（`project_rules.md` 第 8 节）。编辑长行时用短而唯一的片段做定位，不要整行重打；只写参数名与作用，**不记录 `@export` 具体数值**（速度、冷却、倍率、颜色等），结构性常量可保留。

锚点一次取齐（在项目根目录执行，把 `<当前技能数>` 换成文首核对时点的数字）：

```bash
grep -n "<当前技能数>个\|^### 3\.5\.3\|^## 8\. \|^### 7\.3[0-9]\|归属：投射物=\|^- 技能预览：\|^- 调试切换：\|^- 重置范围：\|7\.11～7\.3[0-9]" docs/match.md | cut -c1-110
grep -n "<当前技能数>个\|其余<当前技能数减一>个\|skill_authoring" project_index.md | cut -c1-110
```

改动点：

1. `docs/design_decisions.md`：用户当轮给出新机制时，决策编号已在开工前追加（见第 1 节）；依据已有决策实现时不改决策表，不编造 `CONFIRMED` 决策。
2. `docs/match.md`
   - 计数：技能系统行、AI 技能目的行、7.20 评估器行与“AI：已接入全部 N 个技能”行的技能数加一。
   - 文首状态：两处“已实现小节”的范围加上新的 AI 小节号。
   - **第 0 节 当前实现**：在最新批次的 bullet 之后加一条。
   - **3.5.2 技能**：技能名单行追加技能名；“技能词条”归属行补充新技能的词条；在 `### 3.5.3` 之前加一条详述 bullet，写清判定形状、冷却时机、打断处理、结束与清理，长条目拆短行；参数表加新技能的参数行与查询方法行。
   - **表现与清理**：“技能预览”行加一句预览形状（有专属预览时）；“调试切换”行的技能表顺序加上技能名；“重置范围”行加上新效果的清理（有运行时效果时）。
   - **第 7 节 AI**：在 `## 8. 得分与重置` 之前，按 `grep -n '^### 7\.'` 得到的最大编号顺延追加（当前最大为 `7.39`，下一个用 `7.40`）；不要插进作者工具小节 `7.34`、`7.35` 中间，也不要顺手重编号既有小节（主题路由按编号引用）。内容写评估器文件、候选锚点、收益口径、性格贡献向量口径（若用）、成本模型、压测次均/最大/帧均贡献与决策号。
3. `project_index.md`：第 1 节 match 摘要行的技能数加一，并追加短语与决策号；第 2 节目录树加上新的技能脚本、运行时脚本，并更新评估器计数；第 5 节主题路由里“AI 如何使用技能”的小节范围与本卡行的内容描述保持最新。
4. `docs/history.md`：出现可复用教训时追加到教训节，不是每次必写。
5. 本卡：注册点、锚点、样板或接口有变化时，更新本卡与文首的核对时点。
6. 交付说明列出：假设清单（自己补的机制细节与数值初值）、改动文件与小节、验证结果（含压测的三项数值）、未做项（如 3D 表现未接、未装备到正式角色）、5.3 的人工验收清单。

## 7. 请求预算与合并规则（省请求、省 token）

一轮请求指一条消息，消息内的并行工具调用算同一轮。一个新技能（带运行时与预览）的目标如下；超出时先停下找出原因，不要逐个试探。

| 阶段 | 目标 | 合并办法 |
| --- | --- | --- |
| 开工读取 | 2～3 轮 | 索引、本机事实、本卡与决策行一轮；基类、一个样板对与锚点命令一轮 |
| 写代码与注册 | 2 轮 | 技能脚本、运行时、评估器、评估器注册与预览分支互不依赖，写在同一条消息里；`--import` 之后再写技能表 |
| 验证 | 2 轮 | 导入一轮；冒烟、脚本检查、压测合并成一轮，命令自带输出筛选 |
| 文档同步 | 2 轮 | 锚点命令一轮；全部 Edit 并行一轮 |
| 收尾 | 1 轮 | 状态检查与交付说明 |
| 合计 | 9～10 轮、45 次左右的工具调用 | 对照基线：2026-12-29 的星坠用了约 45 轮、125 次调用 |

- 接口与默认做法先查本卡（4.2、4.10），查不到再读代码；读代码时先 grep 拿行号，再小范围读取，互不依赖的读取并行发出。
- 只读一个样板对；本卡已经给出默认做法的事不去求证。星坠一次多读了 3D 占位映射、钩子运行时和第三个评估器，约 450 行，都没有用上。
- 验证前先自查（5.1），一次改完再验证。星坠写完就验证，自查后又改了三处，整套验证重跑了一遍。
- 已知的日志噪声直接忽略（5.2），不要为它另跑对照。
- 文档同步按第 6 节的清单一次找全锚点。星坠的锚点分了三轮才找全，还漏了“重置范围”一行。
- 一个技能一个新会话；一次连做多个技能时分别开会话，避免早期读取在长会话里被重复计费。
- “某机制在仓库里怎么接入”类广泛侦察（跨 5 个以上文件、只要结论）可以派 Explore 子代理，要求只返回 `文件:行 + 结论`，不回贴文件全文；要改的文件仍由实现会话自己读。
- 不整读 `docs/match.md`（1300+ 行）与第 2 节列出的大脚本；超长行用 `grep -o` 或 `awk 'NR==<行>{print substr($0,1,800)}'` 截取。

## 附：最小提交面速查

- **最简即时技能 + AI**：新增 2 个文件（`<id>_skill.gd`、`ai/ai_<id>_evaluator.gd`）+ 改 2 处注册（`skill_table.tres` 三段、`ai_controller.gd` 数组一行）+ 文档 2 处（`docs/match.md`、`project_index.md`）。
- **带运行时/召唤/预览/快照/角色装备**：再按第 3 节表第 2、6、7、8 行增加对应文件与钩子。
- 实证批次：提交 `797b65e`（D-188、D-189，六个技能）的文件清单可用 `git show 797b65e --stat` 复盘；其中还混有地图编辑器改动，只看 `*_skill.gd`、`ai_*_evaluator.gd`、`skill_table.tres`、`ai_controller.gd` 相关条目即可。星坠（D-230）是“带运行时与专属预览、不接 3D”的样例：2 个新文件加 1 个运行时，另有评估器注册一行与预览一个分支。
