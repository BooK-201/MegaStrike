# 新增技能流程卡（技能逻辑 + 配套 AI）

> 本文件是 **match 模块新增技能与配套 AI 的作业流程卡（操作清单）**，不是机制设计文档。
> 机制以 [design_decisions.md](design_decisions.md) 的 `CONFIRMED` 决策为准，协作规矩以 [../AGENTS.md](../AGENTS.md) 与 [../project_rules.md](../project_rules.md) 为准；冲突时停止，不自行临时处理。
> **授权前提**：本卡只说明怎么做；新增/修改任何 `.gd`、`.tscn`、`.tres` 仍需用户当轮明确说“开始实现/加技能”。
> 最后核对时点：D-229（AI 性格五轴与复合贡献向量）、2026-12-28 压测口径与 AI 热路径优化方法；技能表 37 个技能；行号会漂移，**一律先 grep 锚点再读行段**，不要依赖固定行号。

## 1. 开工输入（缺项先问，不自行补全机制）

下任务时最好一次给齐；代理开工时先核对，缺关键项先问：

1. **正式依据**：决策编号（如 D-188）或用户当轮的直接机制指令；触及未确认机制先停（见 `AGENTS.md` 第 3 节）。
2. **技能标识**：稳定 `id`（`snake_case`，被角色引用后不再改）、中文名、词条标签。
3. **原型分类**：按第 2 节选一个最接近的样板。
4. **行为形态**：是否需要方向瞄准、按住蓄力（前摇）、投射物/召唤物/屏障、持续状态。
5. **装备途径**：只进技能试验场，还是要写入正式角色的 `skill_ids`。
6. **表现范围**：默认只做逻辑与既有 2D 绘制；透视 3D 表现默认**不接**，需另行授权（D-180～D-184、`docs/match.md` 第 14 节）。
7. **性格与成本档位**：说明技能是单一目的，还是一次出手同时产生球路、对敌、区域/团队等多类价值（决定 4.4 是否提交贡献向量）；是否属于“多方向/多目标 × 多步模拟”的重评估器（决定是否要先交成本模型并在交付前压测，见 4.4 与第 5 节）。

## 2. 原型 → 最小样板（只读这一对，不要泛读）

| 技能原型 | 逻辑样板（行数量级） | 配套 AI 样板 | 按需再读的运行时 |
| --- | --- | --- | --- |
| 即时增益/无方向、范围判定 | `butterfly_dance_skill.gd`（小） | `ai/ai_butterfly_dance_evaluator.gd`（小） | 复用 `SkillTelegraphVisual`，无独立运行时 |
| 前摇 + 矩形即时伤害 | `laser_skill.gd`（中） | `ai/ai_laser_evaluator.gd`（中） | 行动锁/前摇模式看 `unit.gd` 相关方法，grep `windup` |
| 投射物 + 命中范围爆炸 | `wind_bomb_skill.gd`（小） | `ai/ai_wind_bomb_evaluator.gd`（小） | `skill_wind_bomb.gd`（中） |
| 穿透投射物 + 吸血 | `bat_swarm_skill.gd`（小） | `ai/ai_bat_swarm_evaluator.gd`（中） | `skill_bat_swarm.gd`（中） |
| 召唤物（独立实体、数量上限、AI 计数） | `summon_dog_skill.gd`（中） | `ai/ai_summon_dog_evaluator.gd`（小） | `skill_dog_summon.gd`（大，仅本原型读）、`world_view.gd` 快照字段 |
| 自身位移/近战 | `flying_kick_skill.gd` | `ai/ai_flying_kick_evaluator.gd` | 位移运行时 `fly_kick_runtime.gd` |
| 按住蓄力技能 | `spring_jump_skill.gd` | `ai/ai_spring_jump_evaluator.gd`（中） | `spring_jump_*` 预览/落点/冲击脚本 |

读取纪律：

- 先整读**基类** `scripts/match/skill.gd` 与 `scripts/match/ai/ai_skill_evaluator.gd`（合计约 190 行，是骨架与签名来源），再读选定的一个原型样板。
- 以下大文件/大评估器**只按 grep 命中行段读，禁止整读**：`ai_controller.gd`、`skill_preview.gd`、`world_view.gd`、`pitch.gd`、`pitch_view.gd`、`skill_lab.gd`、`ai/ai_tofu_fortress_evaluator.gd`、`ai/ai_rolling_attack_evaluator.gd`、`skill_dog_summon.gd`。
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
| 5 | 把评估器 preload 加进 `SKILL_EVALUATOR_SCRIPTS` 数组 | `scripts/match/ai_controller.gd`（grep `SKILL_EVALUATOR_SCRIPTS` 定位） | 配套 AI 必需 |
| 6 | 专属瞄准预览绘制分支 | `scripts/match/skill_preview.gd`（grep `skill is` 定位分支链） | 可选；无分支时走 `else` 默认圆圈 |
| 7 | AI 快照字段/计数（评估器只读 `WorldView` 快照，不直接读节点） | `scripts/match/world_view.gd`，必要时 `unit.gd` 加查询方法 | 按需（召唤物数量、持续状态等） |
| 8 | 正式角色装备：在角色行的 `skill_ids` 加 id | `scenes/match/character_table.tres`（grep `skill_ids`） | 按需；技能试验场自动加载全表，不需要改 |
| 9 | 透视 3D 表现 | `pitch_view.gd` / 3D 占位映射 | **默认不做**，需单独授权 |

注意：

- `skill_lab.gd` 已 `preload` 共享 `skill_table.tres`；只要第 3 步入表，技能试验场即可选到，不必为试验场改代码。
- 评估器由 `AiController._init()` 遍历数组自动 `new()` + `bind()`；**普通技能不要加** `_missile_evaluator` 那样的 const/专用字段，那是每帧特殊调用的历史特例（grep `MISSILE_EVALUATOR_SCRIPT` 可见）。
- `_evaluate_skills()` 每帧遍历全部评估器并调用 `evaluate()`，没有“是否装备”的统一守门；**未装备本技能必须由评估器自己处理**（见 4.4 骨架）。

## 4. 实施步骤

### 4.1 技能逻辑脚本

新建 `scripts/match/<id>_skill.gd`，命名与节点规范遵循 `AGENTS.md` 第 6 节。骨架（仅示意外形，签名以 `skill.gd` 为准）：

```gdscript
class_name XxxSkill
extends Skill

## 一句话机制：判定形状、命中规则、冷却启动时机、特殊状态。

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
- 不要在技能里自造伤害/攻击力换算公式；公共换算已在基类。
- 新增 `@export` 参数即可调参数：**文档只记参数名与作用，不记数值、不改既有默认值**。

### 4.2 运行时实体（按需）

- 投射物、召唤物、持续区域参考第 2 节对应样板；碰撞层、分组、伤害结算沿用同类，不新造通道。
- 纯代码能生成的视觉优先复用 `SkillTelegraphVisual`、`SkillAreaVisual` 与既有 `skill_*` 运行时；确需新场景才建 `scenes/match/skill_<id>.tscn`，并遵守“脚本/场景镜像目录”。
- 召唤物需要 AI 感知数量/状态时，走第 4.7 步快照，不要让评估器持有节点引用。

### 4.3 注册技能表 `scenes/match/skill_table.tres`

只做三处**局部文本插入**，不要整文件重写（复杂资源整存可能丢 uid/产生多余覆盖，见 `AGENTS.md` 第 8 节）：

1. 文件头部加一行 ext_resource，id 接续现有编号（grep `id="40_` 或直接看头部最大 `N_<name>`，以实际为准）：

   ```ini
   [ext_resource type="Script" path="res://scripts/match/<id>_skill.gd" id="<N>_<id>"]
   ```

   `uid` 可不手写：先跑一次 `--import` 让 Godot 生成 `<id>_skill.gd.uid` 并回补，或从该 `.uid` 文件复制。
2. 在 `[resource]` 段之前加 sub_resource，字段顺序对齐相邻技能：

   ```ini
   [sub_resource type="Resource" id="Resource_<id>"]
   resource_name = "<中文名>"
   script = ExtResource("<N>_<id>")
   id = &"<id>"
   name = "<中文名>"
   cooldown = <由设计/用户给定>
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

func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "<中文名>"
	var has_slot := false
	for slot in range(self_state.skills.size()):
		var skill := self_state.skills[slot] as XxxSkill
		if skill == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			ai._report_skill_decision(
				world, skill_name, false, "", 0.0, 0.0, "unavailable", block_reason)
			continue
		# 计算 direction / target_text / purpose / value / debug_text，然后：
		# ai._offer_skill(
		# 	slot, direction, skill_name, target_text, purpose, value, debug_text)
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)


func has_skill(self_state: WorldView.UnitSnapshot) -> bool:
	for skill in self_state.skills:
		if skill is XxxSkill:
			return true
	return false
```

提交候选的固定接口（签名以 `ai_controller.gd` 实际定义为准，grep `func _offer_skill`、`func _report_skill_decision`）：

- `ai._skill_block_reason(self_state, slot)`：栏位/冷却/状态等硬门槛，非空即不可用。
- `ai._offer_skill(slot, direction, skill_name, target_text, purpose, value, debug_text, floor, ball_contact, release, actual_ball_contact, contributions)`：提交一个候选；统一择优、反应延迟、自家球门风险、性格权重都在控制器里，评估器不要越权。其余参数按需传，完整签名 grep `func _offer_skill`；复合技能的 `contributions` 见下方“性格接入”。
- `purpose` 必须用控制器已归一化的目的键：grep `保护球门` 定位 `ai_controller.gd` 约 880–915 行的集合（如保护球门、争抢球权、压制防线、射门、解围、布置等），不要自造会进入分类/日志的新键；展示细节放 `target_text`/`debug_text`。
- 需要蓄力逐帧瞄准或持续状态决策时才覆盖 `handle_charge()` / `update_active()`；普通技能不覆盖。

**性格接入（D-229，机制详见 `docs/match.md` 7.22）**：

- 评估器**不直接读五轴刻度、不按角色 id/名字或技能名分支**；性格权重、冷静温度与确定性抽样都在控制器统一完成，评估器只负责给出合法候选、归一化 `purpose` 与原始收益。
- 单一目的技能：照常提交一个 `purpose` 即可，控制器自动套性格权重，无需额外代码。
- 复合技能（一次出手同时产生球路价值、对敌伤害/控制、区域/团队价值）：在 `_offer_skill()` 末尾的 `contributions` 参数传贡献向量 `[{ "purpose": <归一化目的键>, "value": <该贡献的原始收益> }, ...]`（位置在 `actual_ball_contact` 之后，完整签名 grep `func _offer_skill`）；控制器按各贡献价值加权平均性格倍率并写入决策事件。样板：`ai_flying_kick_evaluator.gd`、`ai_laser_evaluator.gd`、`ai_heavy_punch_evaluator.gd` 等（`grep -n contributions scripts/match/ai/`）。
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
- 新增或大改评估器**交付前必做**压力测试（headless 命令见第 5 节）：单技能用 `--ai-perf-skill=<技能 id>`（双方 6 个单位同带同一技能）；多个技能分摊到双方 12 个栏位用 `--ai-perf-skill-pack=<id1,id2,...>`。
- 交付说明与第 6 节文档同步必须给出该评估器的**次均、最大与 6 人同带帧均贡献**，并与安全线对照；压力场景整体 AI 帧峰值还混有走位策略、地形寻路与步行成本，引用时与技能评估器耗时分开，不能全部归因于新技能。
- 豆腐要塞、滚动出击与飞弹已在 2026-12-28 按上述方法完成一轮热路径优化（见 `docs/match.md` 第 0 节“AI 评估热路径安全优化”与 7.1.1 实测记录）；改到这三个评估器时按同一口径复测，确认仍在线内。

### 4.5 注册评估器

在 `scripts/match/ai_controller.gd` 的 `SKILL_EVALUATOR_SCRIPTS` 数组（grep 定位，当前在 196 行起）按现有格式加一行：

```gdscript
	preload("res://scripts/match/ai/ai_<id>_evaluator.gd"),
```

数组顺序无语义；不要改 `_init()`、不要加 perf 键（键由脚本路径自动生成），除非该评估器是控制器每帧直调的特例。

### 4.6 专属预览（可选）

- 技能无专属分支时，`skill_preview.gd` 的 `_draw()` 走 `else` 画默认圆圈；即时/自身效果技能（如蝶舞）通常不需要改这里，技能内的 `SkillTelegraphVisual` 已负责范围亮显。
- 需要方向射线、特殊形状或蓄力轨迹时，才在 `_draw()` 的 `skill is XxxSkill` 分支链（grep `skill is`，当前约 152–212 行）加 `elif` 与 `_draw_xxx()`，绘制只读技能参数与方向，不改玩法状态。

### 4.7 AI 快照与单位查询（按需）

- 评估器只能读 `WorldView` 与其 `UnitSnapshot`；需要新感知（召唤物计数、技能持续状态等）时，在 `world_view.gd` 的快照类加字段并在构建处填充（先例：`active_dog_count`，grep 定位）。
- 状态本体与查询方法放 `unit.gd` 或对应 runtime（先例：`start_external_speed_boost()`、`SummonDogSkill.get_active_dog_count()`）。
- 不为方便 AI 而让表现层/节点引用反向驱动逻辑（D-184）。

### 4.8 装备到正式角色（按需）

- 只在试验场验证：第 3 步入表即可。
- 要让正式比赛角色携带：在 `scenes/match/character_table.tres` 对应角色的 `skill_ids = Array[StringName]([...])` 中加 `&"<id>"`；角色模板/队伍 `.tres` 的其他改动遵循数据归属与授权范围，不批量改队伍配置（`AGENTS.md` 第 3 节：示例最多 1～2 个）。

### 4.9 透视 3D 表现（默认不做）

新技能默认只接逻辑与既有 2D 绘制（D-188、D-189 批次即此口径）。投射物/召唤物的只读 3D 占位映射与完整迁移属 `docs/match.md` 第 14 节范围，需用户另行授权；3D 表现不得反向驱动物理或玩法。

## 5. 验证（headless 只读；不弹窗、不开编辑器）

按 `AGENTS.md` 第 3 节与本机 `AGENTS.local.md`（引擎路径、`APPDATA` 重定向等本机事实以该文件为准，不写进入库文档）合并执行，执行前说明、设固定硬超时、超时即杀且不原样重试：

```powershell
# 1) 导入：生成 .uid、刷新资源（一次）
& '<godot-console>' --headless --path '<project>' --import

# 2) 场景 smoke：覆盖技能表、ai_controller、unit 等被引用脚本
& '<godot-console>' --headless --path '<project>' --quit-after 120 res://scenes/match/pitch.tscn

# 3) 技能 AI 压力测试（新增/大改评估器必做，按 match.md 7.1.1 安全线对照）
#    单技能：双方 6 单位同带；多技能分摊 12 栏位：把 --ai-perf-skill=<id> 换成
#    --ai-perf-skill-pack=<id1,id2,...>
& '<godot-console>' --headless --path '<project>' res://scenes/tools/ai_observation.tscn -- --ai-perf-auto --ai-perf-detail --ai-perf-skill=<技能 id> --ai-perf-ticks=600
```

- 新增/大改脚本按 `AGENTS.md` 第 3 节追加一次 `--check-only`（同类合并，不逐文件重复）。
- 压测固定标准球场、600 个有效 AI 帧，合成角色模板只在进程内覆盖技能栏位、不写角色表；同机单次结果只用于热点排序与门槛判断，不是跨机基准，观察场不写报告文件（`docs/match.md` 7.16）。
- 通过标准：退出码 0 且无 `ERROR` / `SCRIPT ERROR`；环境级证书/日志目录错误按 `AGENTS.local.md` 忽略。
- headless 通过只代表加载与脚本检查通过；**不做窗口验证**（用户既定规则），不自写会写文件、模拟输入或联网的测试脚本。

## 6. 文档同步（实现完成后一次性做，局部 Edit）

新增技能属于机制内容，**不适用小改动快速通道**（`project_rules.md` 第 8 节）。用 grep 定位锚点后窄读、局部修改：

1. `docs/match.md`
   - **3.5.2 技能**：技能名单行长行（grep `三十七个技能` 或上一批技能名定位）追加技能名与决策号；在技能详述区（grep `### 3.5.3` 定位节末，在其前插入）加一条短 bullet，写清判定形状、冷却时机、特殊状态与 AI 边界；**长条目拆短行**。
   - **第 7 节 AI**：在 `## 8. 得分与重置` 之前按 `grep -n '^### 7\.' docs/match.md` 得到的最大编号顺延追加（当前最大为 `7.35`，新技能 AI 小节用 `7.36`）；不要插进作者工具小节 `7.34`/`7.35` 中间，也不要顺手重编号既有小节（主题路由按编号引用）。内容写评估器文件、候选锚点、收益口径、性格贡献向量口径（若用）、成本模型与复用的热路径手段、压测次均/最大/帧均贡献与决策号。
   - **第 0 节 当前实现**：在最新批次摘要 bullet（grep 决策号如 `D-189` 定位）补一句。
2. `project_index.md`
   - 第 1 节 match 摘要长行（grep `三十七个带词条标签的技能` 定位）局部追加短语与决策号，不整行重写。
   - 新增了脚本/场景文件时，更新第 2 节目录树对应代码块（`scripts/match/`、`scripts/match/ai/`、`scenes/match/`）。
3. `docs/design_decisions.md`：仅当本技能产生新的正式决策编号时按决策流程追加；依据已有 `D-xxx` 实现时不改决策表，不编造 `CONFIRMED` 决策。
4. `docs/history.md`：仅当本次出现可复用教训时追加到教训节；不是每次必写。
5. 所有文档**不记录 `@export` 具体数值**（速度、冷却、倍率、颜色等），只写参数名、作用与所在脚本/节点；结构性常量可保留。
6. 回复中列出改动文件与小节、验证结果与未做项（如 3D 表现未接）。

## 7. 省 token / 省请求的工作规则

- **一个技能一个新会话**；一次连做多个技能时分别开会话，避免早期读取在长会话里被重复计费。
- 开工第一条消息给齐第 1 节输入，并直接引用本卡；代理只读本卡 + 决策对应行（按编号 grep `design_decisions.md`）+ 第 2 节的一个样板。
- “某机制在仓库里怎么接入”类广泛侦察（跨 5 个以上文件、只要结论）派 **Explore 子代理**，要求只返回 `文件:行 + 结论`，不回贴文件全文；要改的文件仍由实现会话自己读。
- 同一轮互不依赖的 Read/Grep/`git show` 并行发出；先 grep 拿行号，再 `offset/limit` 窄读；同一文件同一段不重复读。
- 文档同步、同类 Edit、验证命令各自合并为一轮；不边写代码边反复翻文档。
- 不整读 `docs/match.md`（1300+ 行）与第 2 节列出的大脚本；超长行用 `grep -o` 或 `awk 'NR==<行>{print substr($0,1,800)}'` 截取。
- 本卡本身需要随结构演进维护：注册点、锚点或样板变化时更新本卡与 `project_index.md` 主题路由行。

## 附：最小提交面速查

- **最简即时技能 + AI**：新增 2 个文件（`<id>_skill.gd`、`ai/ai_<id>_evaluator.gd`）+ 改 2 处注册（`skill_table.tres` 三段、`ai_controller.gd` 数组一行）+ 文档 2 处（`docs/match.md`、`project_index.md`）。
- **带运行时/召唤/预览/快照/角色装备**：再按第 3 节表第 2、6、7、8 行增加对应文件与钩子。
- 实证批次：提交 `797b65e`（D-188、D-189，六个技能）的文件清单可用 `git show 797b65e --stat` 复盘；其中还混有地图编辑器改动，只看 `*_skill.gd`、`ai_*_evaluator.gd`、`skill_table.tres`、`ai_controller.gd` 相关条目即可。
