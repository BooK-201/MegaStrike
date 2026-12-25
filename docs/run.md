# run — Run 数据与养成（草案 v0.1-draft，数据、赛事、金币与训练部分已实现）

> **状态**：数据、赛事、金币与训练部分已实现（随机种子、队伍、个体、16 队淘汰赛、比赛奖金与结束经验、经验累计与溢出、锻炼升级/拖拽装备技能/学习新技能/强化技能），其余仍为设计态。**本模块已实现明细的唯一来源是本文第 0 节“当前实现”**；摘要见 [project_index.md](../project_index.md) 第 1 节。
> **效力**：本文是草案；机制以 [docs/design_decisions.md](design_decisions.md) 的 `CONFIRMED` 决策为准，冲突时正式版优先。
> 本文只描述数据归属、行为规则与接口契约；实现需用户明确授权。
> 上位文档：[docs/game_framework.md](game_framework.md)。

## 目录

- [0. 当前实现（部分）](#0-当前实现部分)
- [1. 职责](#1-职责)
- [2. 状态模型](#2-状态模型)
- [3. 生命周期](#3-生命周期)
- [4. 招募](#4-招募)
- [5. 训练](#5-训练)
- [6. 战术](#6-战术)
- [7. 比赛结算](#7-比赛结算)
- [8. 随机与难度](#8-随机与难度)
- [9. 接口契约](#9-接口契约)
- [10. 不变量与边界](#10-不变量与边界)
- [11. 待定](#11-待定)

## 0. 当前实现（部分）

- `scripts/run/run_state.gd`：`RunState`（`RefCounted`）持有 `run_seed`、`map_pool_tag`、`roster`、`lineup`、`tournament`、金币 `coins`、最近奖金 `last_prize_awarded`、队伍种子随机流与独立地图随机流；`map_pool_tag` 由外部指定，为空时地图抽取退回全部地图；`start_new_run()` 生成玩家个体，再按种子抽取队友并清空上一届赛事；`start_tournament()` 启动 16 队赛事；`record_tournament_result(own_score, enemy_score, round_index)` 只结算当前轮的第一次玩家赛果，首次结算时发放本场奖金（D-173）与本场结束经验（D-179，记入 `last_experience_awarded`）并返回结算文案；`roll_next_map_index()` 供流程层每场准备前抽取地图索引；不再持有对手队伍随机流。
- `scripts/run/tournament_state.gd`：`TournamentState`（`RefCounted`）保存 16 个参赛签位与四轮对局（每场 `a`、`b`、`winner`），提供当前轮次、玩家对手、逐场对阵、冠军与终局查询。`start()` 按 `BRACKET_SEED_ORDER` 与 `SEED_TEAM_PATHS` 建立对阵：玩家为 1 号种子，其余 15 席按队伍资源路径认队、复用现有预设队伍并用种子编号区分，因此设计工具里改队伍 id 不影响签表（D-146）；`record_player_result(player_won, round_index)` 只接受当前轮的第一次结算，同轮其他对局与玩家止步后的剩余轮次按种子序号较小者自动晋级（D-139）。8 号种子签位使用马戏团 `circus`，原烈焰队仍保留在 12 号种子（D-145）。`get_player_opponent_seed()` 从当前对手 `Entrant.seed` 返回种子序号（没有对手时为 0），供 `flow` 传给 `match` 作为敌方 AI 能力强度的唯一赛事来源（D-191）；本模块不计算 AI 能力数值，也不向 `match` 暴露赛事内部状态。
- `scripts/run/unit_profile.gd`：`UnitProfile`（`RefCounted`）保存个体快照，字段为 `id`、`display_name`、`preset_id`、`tag`、AI 性格四轴（`ai_aggression`、`ai_showmanship`、`ai_teamwork`、`ai_composure`）、数值（含最大生命值 `max_health`）、已学会技能 `learned_skill_ids`、两个已装备技能 id（`skill_ids`）、各技能栏位的强化等级 `skill_enhancement_levels`（与 `skill_ids` 对齐）、`is_user`、等级 `level` 与当前等级经验 `experience`；AI 性格随模板拷贝且只影响 AI 决策偏好。
- 等级与经验（D-070、D-179）：玩家与队友初始 `level = 1`、`experience = 0`；`get_experience_to_next_level()` 给出 1 级的 100 与之后每级多 50 的升级需求；`gain_experience()` 只累加经验，不自动升级、不扣除阈值，经验可超过当前等级阈值并无限保留溢出；经验在比赛中写回，随 Run 跨比赛保留，新 Run 从 1 级重新开始；经验本身不改变个体数值。升级由基地手动执行（`train_level_up()`，消耗当前等级经验阈值与奖金，提升等级、移动速度、攻击力与最大生命值），见第 0 节。
- 个体数值在生成时从 `CharacterTemplate` 拷贝；模板只读，调整模板不影响已生成个体（D-019）。
- 队伍规模由 `RunState.TEAMMATE_COUNT` 控制；当前为玩家 + 四名队友（D-020、D-089）。
- 队伍生成使用种子随机流；地图选择使用从 Run 种子派生的独立地图随机流（D-042），对手队伍选择使用另一个从 Run 种子派生的独立随机流（D-053），三者互不消耗；地图池由 `map_pool_tag` 指定并在抽取前过滤候选地图（D-065）；自动生成种子等随机走全局随机。
- `lineup`（D-068、D-089、D-090）：3 个上场位置的 profile id 数组；门将位始终为玩家，前锋上/前锋下可留空或由队友占用。`set_lineup_slot()` 校验位置与队员：玩家不能移到前锋位，队友不能占用门将位，同一名队友最多占一个前锋位；`swap_lineup_slots()` 交换两个前锋位（允许空位，门将位不参与，失败不改状态）；拖到空白处下场通过清空原前锋位实现。`lineup` 随 Run 保留，下一场准备阶段自动沿用上一场选人，新 Run 时门将位预置玩家、前锋位留空。
- 流程接入：选角确认时由 `RunState` 生成玩家个体，再按种子随机抽取 4 名队友，随后调用 `start_tournament()` 创建赛事并进入基地（`meta`）；每场准备前由流程层用地图随机流抽取地图索引，对手取赛事当前轮对手席位；赛程表展示四轮对阵与各队信息，并从基地进入当前轮比赛准备或开始新赛事（D-173）。
- 队伍已通过球场重生点进入比赛：球场按 `lineup` 逐位置生成我方单位，空位置不生成；比赛经验由 match 写回 Run，赛事晋级/终局、本场奖金与比赛结束经验由 `record_tournament_result()` 写入 `tournament` 并累加金币与经验；未实现：战术、战绩、招募与通知。
- 金币与奖金（D-173）：`coins` 随 Run 保留，新 Run 时重置为 `STARTING_COINS`；每场玩家赛果首次结算时按胜负与进球数发放奖金并记入 `last_prize_awarded`，同一轮重复结算不再发放；赛事结束不清空金币，开始新赛事沿用当前金币；奖金常量：`MATCH_WIN_PRIZE`、`MATCH_LOSS_PRIZE`、`MATCH_GOAL_PRIZE_BONUS`。比赛结束经验（D-179）：`record_tournament_result()` 首次结算时另给我方全员发放结束经验，按胜负取 `MATCH_WIN_EXPERIENCE` 或 `MATCH_LOSS_EXPERIENCE`，记入 `last_experience_awarded`，同轮重复结算不重复发放。
- 训练（D-174）：基地通过 `RunState` 命令花费金币训练球员，先校验后修改，失败返回 false 且不改变任何状态；`get_level_up_cost()`、`get_skill_upgrade_cost()` 查询费用（无效目标或已达上限返回 -1）；`get_level_up_block_reason()`、`get_learn_skill_block_reason()`、`get_equip_skill_block_reason()`、`get_unequip_skill_block_reason()`、`get_skill_upgrade_block_reason()` 返回不可用原因，空字符串表示可执行。
- 锻炼升级（D-179）：`train_level_up(profile_id)` 手动升级，消耗当前等级的经验阈值（`get_experience_to_next_level()`）与随等级递增的奖金（`LEVEL_UP_BASE_COST`、`LEVEL_UP_COST_STEP`），提升 `level` 并增加移动速度、攻击力与最大生命值 `max_health`（`LEVEL_UP_MOVE_SPEED_GAIN`、`LEVEL_UP_ATTACK_POWER_GAIN`、`LEVEL_UP_MAX_HEALTH_GAIN`）；经验不足或奖金不足时失败且不改变状态；经验只累计不自动升级，溢出保留。
- 学习新技能（D-179）：`train_learn_skill(profile_id, skill_id, skill_table)` 把 `SkillTable` 中尚未学会的技能加入 `UnitProfile.learned_skill_ids`，费用为 `LEARN_SKILL_COST`；新学技能进入技能库、不自动装备，已学会的技能不可重复学习。
- 装备与卸下技能（D-179）：`train_equip_skill(profile_id, skill_id, slot)` 把已学会技能装备到指定技能栏位——目标栏为空时装备（技能原在其他栏位则移动到该栏并清空原栏），目标栏已有其他技能时两栏交换技能与强化等级，从未装备过的技能把目标栏强化等级归零；`train_unequip_skill(profile_id, slot)` 卸下该栏位技能并清零强化等级；失败不改变状态。
- 强化技能：`train_upgrade_skill(profile_id, slot)` 提升该栏位的强化等级（上限 `MAX_SKILL_ENHANCEMENT_LEVEL`），费用随当前强化等级递增（`SKILL_UPGRADE_BASE_COST`、`SKILL_UPGRADE_COST_STEP`）；强化等级存于 `UnitProfile.skill_enhancement_levels`，比赛时只缩短对应技能的冷却时间（D-175，每级减免 `UnitProfile.SKILL_ENHANCEMENT_COOLDOWN_REDUCTION_PER_LEVEL`，见 [docs/match.md](match.md)）。
- `scenes/run/` 尚不存在；本模块目前只有数据脚本，基地面板在 `scenes/meta/base.tscn`（见 [docs/meta.md](meta.md) 第 0 节）。

## 1. 职责

`run` 是整次 Run 的**唯一可信数据源**，负责：

- 金币、阵容、战术、战绩、场次、随机种子。
- 招募、训练、战术切换的合法性校验与扣费。
- 比赛结果的幂等结算与奖励发放。
- 向 Hub 与 Match 提供只读/受控读取的数据。
- 为后续存档提供序列化边界。

当前已实现的部分只有随机种子与队伍数据，其余职责仍是设计态。

`run` 不负责：

- 场景加载、按钮、动画、音效。
- 球物理、AI、比赛计时。
- 球员模型、球场绘制。

## 2. 状态模型

### 2.1 RunState

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `coins` | 整数 | 当前金币，不能为负 |
| `roster` | 球员列表 | 含玩家本人；顺序不代表首发 |
| `tournament` | `TournamentState` | 当前届赛事；新 Run 由 `start_tournament()` 建立，玩家止步或夺冠即结束（D-139） |
| `tactics` | 战术 | 当前赛前战术 |
| `wins` / `draws` / `losses` | 整数 | 战绩 |
| `matches_played` | 整数 | 已结算场次，用于难度 |
| `run_seed` | 整数 | 本轮随机种子 |
| `is_run_over` | 布尔 | Run 是否结束；首版与 `tournament.is_finished` 一致 |
| `last_result` | 结果 | 最近一场比赛的结果，供 Hub 展示 |

### 2.2 球员档案

| 字段 | 说明 |
| --- | --- |
| `id` | Run 内唯一，跨场景稳定 |
| `display_name` | 显示名，可重复 |
| `role` | 门将/后卫/中场/前锋 |
| `preset_id` | 来源角色模板的 `id`；属性以生成时快照为准 |
| `pace` / `attack_power` / `control` | 三项可训练属性 |
| `is_user` | 玩家本人标记；固定门将，不可招募 |
| `level` | 等级；玩家与队友初始 1 级，升级曲线见 D-070 |
| `experience` | 当前等级内经验；升级后保留多余经验 |
| `jersey_number` | 球衣号，纯表现 |
| `overall` | 计算值，不单独训练 |

规则：

- 属性有上下限；具体上下限属于可调参数，不在文档中记录。
- 个体基础属性来自生成时拷贝的角色模板（D-019）；之后调整模板不回写已有球员。
- 当前实现（D-020）只拷贝模板的 `id`/`name`/`tag` 与数值；`level`、`experience` 已由 D-070 实现，`role`、可训练属性、球衣号、`overall` 等字段尚未实现。
- 玩家本人只允许有一个；`is_user` 为真时不得被移除、替换或重复生成。
- 招募球员的 `id` 不得与现有球员重复；名字允许重复，UI 用 `id` 区分。
- 首版无伤病、疲劳、年龄、合同、士气。

### 2.3 战术

| 字段 | 说明 |
| --- | --- |
| `style` | 均衡/进攻/防守 |
| `formation` | 阵型标识 |
| `pressing` | 逼抢强度 |
| `width` | 横向宽度 |

- 战术是“行为参数”，不是直接加属性。
- 战术对象由 `run` 持有；Match 只读。
- 战术变更必须在赛前完成；比赛中修改战术的首版不支持。

## 3. 生命周期

### 3.1 新 Run

> 【已实现】D-020、D-089 的初始建队流程：选角确认时创建 `RunState`，生成玩家个体，再按种子抽取四名队友。

1. 生成或读取随机种子（界面上留空则由全局随机生成）。
2. 设定初始金币。【未实现】
3. 创建玩家本人门将（当前按所选角色模板生成个体）。
4. 生成初始外场阵容（当前为按种子随机抽取四名队友，玩家固定门将）。
5. 设定默认战术。【未实现】
6. 战绩归零，`matches_played = 0`，`is_run_over = false`。【未实现】
7. 通知 Hub 刷新。【未实现】

### 3.2 单场之间

1. Match 结束，生成结果并调用 `run` 的结算接口。
2. `run` 校验结果未结算，更新金币/战绩/场次。
3. 返回结果摘要给 Match 展示。
4. 返回 Hub 后，Hub 读取最新 `run` 状态。

### 3.3 Run 结束（D-139，首版已确认）

- 首版赛事为单届 16 队单败淘汰赛，玩家输一场即在本轮止步，赢下决赛即夺冠。
- 玩家止步或夺冠后本次 Run 结束；开始新赛事时回到角色选择并创建新 Run。
- 训练、招募、金币与战术不是首版赛事的组成部分，仍按各自待定规则另行确认。

### 3.4 重置

- 重置必须二次确认。
- 重置会清空金币、阵容、战术、战绩与随机进度。
- 重置后玩家本人门将重新生成，不能沿用旧对象引用。

## 4. 招募

### 4.1 前置条件

- 金币足够。
- 阵容未满。
- Run 未结束（若后续有结束状态）。

任一条件不满足，招募失败且不扣费。

### 4.2 生成规则

- 从招募池随机生成一名外场球员。
- 位置按权重抽取；初始属性在角色基准上浮动。
- 名字从名字池组合；允许与现有球员重名。
- 球衣号从可用号码中分配；不可重复。
- 生成结果受 Run 种子控制，便于复现。

### 4.3 结果反馈

- 成功：扣费、加入阵容、返回新球员摘要，Hub 选中该球员并显示提示。
- 失败：不扣费，返回明确原因（金币不足/阵容已满/Run 已结束）。

## 5. 训练

> 本节属性训练的草案已被 D-174 取代：已实现的是基地中的锻炼升级、学习新技能与强化技能（见第 0 节与 D-174、D-175）；`train_unit(unit_id, stat)` 草案未实现。

### 5.1 前置条件

- 有选中的球员。
- 金币足够。
- 目标属性未达上限。

### 5.2 行为

- 玩家选择训练哪一项属性；首版不做随机训练。
- 成功时：扣费 → 属性 +1 → 发出变更通知。
- 失败时：不扣费、不加属性，返回原因。
- 操作要原子化：不能出现“扣了钱没加属性”或“加了属性没扣钱”。

### 5.3 边界

- 属性满：训练按钮禁用，提示“已满”。
- 金币不足：按钮禁用，显示差额。
- 球员不存在/已被移除：操作失败，刷新列表。
- 首版不训练位置、不转职、不重置属性。

## 6. 战术

- 提供有限选项（风格/阵型/逼抢/宽度），默认均衡。
- 切换战术不发金币，但只在 Hub 生效。
- 战术持久化到 `run`，下一场沿用。
- 战术必须能映射为 Match 可读的行为参数；不能只有 UI 名称。
- 不允许“唯一最优战术”：不同战术应有取舍，具体平衡在实现阶段调。

## 7. 比赛结算

> 已实现的是赛事晋级结算（D-139，见 3.3）与本场奖金发放（D-173）：按比分记录玩家胜负、晋级、止步或夺冠，首次结算时发放奖金并累加金币，经验仍按 D-070 写回；结算界面显示本场奖金与当前奖金，点击“前往基地”返回基地。本节其余奖励公式、战绩与场次统计仍是草案，未实现。

### 7.1 输入

- 胜负结果（胜/平/负）。
- 比分（进球/失球）。
- 比赛标识或场次号（用于幂等）。

### 7.2 规则

- 只有 Match 的结束流程能调用结算。
- 结算前校验结果合法（比分非负、结果与比分一致）。
- 奖励 = 基础奖励 + 进球奖励 + 可能的修正；具体公式属于可调参数。
- 输球也给保底奖励，避免经济断裂。
- 结算只执行一次；重复调用返回已有结果，不重复加钱。
- 结算成功后更新 `wins/draws/losses`、`matches_played`、`last_result`。

### 7.3 输出

返回一个不可变的结果摘要，供结果面板展示：

- 结果、比分；
- 本场金币收入；
- 当前总金币；
- 战绩变化。

## 8. 随机与难度

### 8.1 随机

- 只有明确由随机种子决定的随机（当前为初始队友生成与每场地图选择）使用 Run 种子流。
- 其他随机（例如种子留空时自动生成种子）使用全局随机，不消耗种子流。
- 不同用途应使用独立随机流，避免“招募一次影响比赛结果”这种隐式耦合；当前队伍生成与地图选择分用两个独立随机流。
- 地图随机由 Run 种子决定（D-042）：`RunState` 从 `run_seed` 派生独立地图随机流，每次进入准备阶段推进一次；不消耗队伍生成流。同一 Run 种子与比赛顺序可复现地图序列。地图池标签由 `map_pool_tag` 指定（D-065），只影响抽取前候选地图的过滤，不改变随机流本身；未指定时退回全部地图。
- 对手队伍改由赛事对阵表确定（D-139）：首版按预置种子位置与预设队伍组成 16 席对阵，不再为每场比赛抽取对手；其余对局按种子序号自动结算，因此同一对阵下玩家路径的对手固定。
- 排错时需要能复现：记录种子与场次即可重放种子驱动的随机序列。
- 种子输入支持整数；非数字文本按哈希固定映射为整数，保证同文本可复现。

### 8.2 难度

- 已实现（D-191）：赛事对局的敌方 AI 能力强度以当前对手的 `Entrant.seed` 为主要来源，`TournamentState.get_player_opponent_seed()` 只提供种子，具体的中性基底、种子修正与个体差异由 `match` 的 `Pitch.configure_opponent_seed()` 解析为四项 AI 能力修正；不接任何属性缩放（`ai_enemy_stat_scale` 保持现状且不被本机制读取）。
- 首版只覆盖赛事对手种子的 AI 能力分层，不含站位质量、团队默契、复杂传球网络，也不按 `matches_played` 或轮次另造强度曲线。
- 完整难度曲线、战术倾向与奖励曲线仍为后续设计/未实现：主要由 `matches_played` 驱动，可调维度包含对手属性、战术倾向、球速/场地参数等；不通过直接削弱玩家守门员来提升难度，难度曲线与奖励曲线必须一起看，避免“越打越穷”。

## 9. 接口契约

> 以下是行为契约，不是代码签名；实现时可使用方法、信号或资源，但语义必须一致。

### 9.1 查询

- 获取当前金币。
- 获取阵容（只读视图或副本）。
- 获取玩家本人门将。
- 获取可首发外场球员列表。
- 获取当前战术。
- 获取战绩与场次（未实现）。
- 获取最近结果（未实现）。

已实现的部分：金币字段 `coins`、最近奖金 `last_prize_awarded`，以及 `get_level_up_cost()`、`get_skill_upgrade_cost()`、`get_level_up_block_reason()`、`get_learn_skill_block_reason()`、`get_skill_upgrade_block_reason()`（见第 0 节）。

### 9.2 命令

- `start_new_run()`：清空并初始化。
- `start_tournament(team_table, player_label)`：建立本届 16 队淘汰赛对阵。
- `record_tournament_result(own_score, enemy_score, round_index)`：按当前轮次幂等记录玩家赛果并推进对阵。
- `train_level_up(profile_id)`、`train_learn_skill(profile_id, slot, skill_id, skill_table)`、`train_upgrade_skill(profile_id, slot)`：已实现的训练命令（D-174、D-175），校验失败返回 false 且不改变状态。
- `recruit_unit()`：校验并招募，返回成功/失败与原因（未实现）。
- `train_unit(unit_id, stat)`：按属性训练的草案命令（已被 D-174 取代，未实现）。
- `set_tactics(tactics)`：校验并保存（未实现）。
- `settle_match(match_result)`：幂等结算（未实现；首版奖金与晋级由 `record_tournament_result()` 结算）。
- `end_run()`：结束本轮（规则待定，未实现）。

### 9.3 通知

- 金币变化。
- 阵容变化。
- 战术变化。
- Run 重置/结束。
- 结算完成。

通知用于 UI 刷新，不用于驱动玩法规则；玩法规则必须在命令内部完成。

## 10. 不变量与边界

1. `coins >= 0`。
2. 阵容中恰好一个 `is_user` 门将（或明确的“玩家本人”记录）。
3. 球员 `id` 唯一。
4. 招募/训练失败不改变任何状态。
5. 同一场比赛不重复结算。
6. Hub 与 Match 不持有独立的金币/阵容副本。
7. 重置后旧球员引用全部失效，UI 必须重建。
8. 任意命令在 Run 已结束时按规则拒绝（若实现结束状态）。

## 11. 待定

- 后续赛事的结构与长度（首版已由 D-139 确定为单届 16 队单败淘汰，输即止步、夺冠即结束）。
- 阵容上限与后续招募池规模；初始队伍已由 D-020、D-089 定为玩家 + 四名队友。
- 是否允许解约/替换球员。
- 训练是否允许选择位置/转职。
- 是否引入伤病、疲劳、合同、永久成长。
- 首版是否需要磁盘存档。
- 难度曲线的具体参数（首版奖金公式已由 D-173 确定）。
