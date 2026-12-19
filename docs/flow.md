# flow — 游戏流程（已实现骨架）

> **状态**：已实现流程骨架；角色选择已有种子输入与角色列表（全部角色可选并显示各自的技能），比赛准备为三栏界面（玩家与四名随机队友的头像名字列表、可点击并拖动或接收拖动的地图略缩图、球员预览与名字下方的等级/经验条），把队友拖到前锋位上场、在场上前锋之间拖动换位或拖到空白处下场，玩家固定为门将；结算界面显示本场每名队员获得的经验与升级；每场准备前按 Run 种子随机选图与对手队伍。
> 现状摘要见 [project_index.md](../project_index.md) 第 1 节；**本模块已实现明细的唯一来源是本文第 0 节“当前实现”**，本文其余小节补充流程细节。
> 比赛规则以 [docs/design_decisions.md](design_decisions.md) 为准。

## 目录

- [0. 当前实现（flow 现状明细）](#0-当前实现flow-现状明细)
- [1. 职责](#1-职责)
- [2. 流程](#2-流程)
- [3. 场景与脚本](#3-场景与脚本)
- [4. 接口](#4-接口)
- [5. 边界与未实现](#5-边界与未实现)
- [6. 地图选择与准备显示](#6-地图选择与准备显示)
- [7. 对手队伍选择与准备显示](#7-对手队伍选择与准备显示)
- [8. 上场队员选择与队员详情](#8-上场队员选择与队员详情)

## 0. 当前实现（flow 现状明细）

> 原索引第 1 节的 `flow` 明细迁入本节；新增/删除 `flow` 实现时同步本节与索引第 1 节对应摘要行，不把明细抄回索引。

- `flow` 流程骨架：主界面 → 角色选择 → 比赛准备 → 比赛 → 结算 → 下一场准备（`scenes/flow/`）。
- `flow` 角色选择：种子输入框（留空自动生成）、角色列表（所有角色可选，列表显示每个角色的右键/Shift 技能，技能名后附词条）、确认后进入比赛准备。
- `flow` 比赛准备：三栏界面，左侧只显示玩家与四名随机队友的头像与名字；中间按地图预设绘制地图略缩图并显示可点击的双方角色重生点与角色名，把队友拖到我方前锋重生点即可上场，拖动场上我方前锋可在两个前锋位间换位或拖到空白处下场，玩家固定为门将；右侧显示选中球员（含对方）的名字、其下方的等级与经验条（敌方仅等级）、血量、速度、力量、体型与两个技能（技能名后附词条）以及其上场状态；显示当前地图名称与对手队伍，不显示随机种子与左右栏注释小字。

## 1. 职责

`flow` 负责把界面串成一场接一场的比赛流程：

- 切换流程界面；
- 把界面挂到 `Main.UILayer`；
- 把比赛球场挂到 `Main.World`，比赛结束后回收；
- 隐藏核心框架外壳。

它**不**负责：比分、进球判定、比赛内状态机、角色数据、Run 数据或结算奖励。这些分别属于 `match` 与未来的 `run`。

## 2. 流程

```
主界面（开始游戏）
  → 角色选择（确认）
  → 按 Run 种子选地图与对手队伍
  → 比赛准备（开始比赛）
  → 比赛
  → 结算（下一场）
  → 按 Run 种子选地图与对手队伍 → 比赛准备 → 比赛 → 结算 → …
```

- **主界面**：只有“开始游戏”按钮。
- **角色选择**：角色列表（所有角色可选，并显示每个角色的右键/Shift 技能）、随机种子输入框（留空自动生成）与“确认”按钮；确认时由流程层创建 `RunState`，生成玩家个体与四名按种子随机抽取的队友，并初始化独立的地图随机流与对手队伍随机流。
- **比赛准备**：每次进入准备前先按 Run 种子抽取当前场地图与对手队伍；准备界面显示当前地图名称与对手队伍（不显示随机种子），左栏只列出队员头像与名字，中栏绘制地图略缩图并显示可点击的双方重生点与角色名，把左侧队友拖到我方前锋重生点即可上场、拖动场上我方前锋可换位、拖到略缩图空白处下场，玩家固定为门将且不可拖动，右栏预览选中的球员（含对方），名字下方显示等级与经验条（敌方仅显示等级、无经验条），底部为“开始比赛”按钮。
- **比赛**：实例化 `scenes/match/pitch.tscn`，挂载前把本轮 `RunState`、当前地图预设与当前对手队伍交给球场；球场按 `RunState.lineup` 的 3 个位置槽位生成我方单位（玩家固定在门将位并由键鼠操控，未分配的前锋位留空，已分配前锋由 AI 控制），并按本场预设队伍生成敌方、按预设构建地形（见 [docs/match.md](match.md) 3.3.2、3.10）。任一方先到 3 分时由球场发出 `match_finished`，流程切到结算。
- **结算**：显示本场每名队员获得的经验、升级前后等级与当前经验进度（D-071）；点击“下一场”回到比赛准备并重新选图与对手队伍，开始下一场比赛。
- 每场开始都会实例化全新球场，比分与球门生命值从零开始。

## 3. 场景与脚本

| 场景 | 脚本 | 说明 |
| --- | --- | --- |
| `scenes/flow/game_flow.tscn` | `scripts/flow/game_flow.gd` | 流程入口，`project.godot` 的主场景 |
| `scenes/flow/main_menu.tscn` | `scripts/flow/flow_screen.gd` | 主界面 |
| `scenes/flow/character_select.tscn` | `scripts/flow/character_select.gd` | 角色选择 |
| `scenes/flow/match_prepare.tscn` | `scripts/flow/match_prepare.gd` | 比赛准备 |
| `scenes/flow/match_result.tscn` | `scripts/flow/match_result.gd` | 结算：本场经验与升级 |

- `game_flow.tscn` 根节点为 `GameFlow`（`Node`）。`_ready()` 运行时实例化 `scenes/core/main.tscn`，挂到自身下，然后调用 `Main.set_shell_visible(false)`；核心场景不再直接作为主场景。
- 主界面、角色选择与结算以全屏 `Control` → `Background`（`ColorRect`）→ `Center`（`CenterContainer`）为底；`Button` 唯一名统一为 `%Button`。结算在 `Center/Content` 下显示标题、`%SummaryLabel`（本场经验摘要）与“下一场”按钮。
- 角色选择在 `Center/Content` 下增加角色列表 `%CharacterList`、种子输入 `%SeedInput` 与提示；列表由 `character_table.tres` 填充，每个条目显示角色名与两个技能名及词条（按 `skill_table.tres` 解析，经 `Skill.get_display_text()`），全部角色可选，默认选中 Alex。
- 比赛准备改为全屏 `Control` → `Background` + `Margin` → `Root` 的三栏布局：左栏 `%MemberList`（头像+名字行，队友行可拖动、玩家行不可拖动），中栏 `%MapPreview`（`scripts/flow/map_preview.gd`，`MapPreview`，可拖动并接收队友拖动），右栏 `RightScroll` 内为 `NameRow`（`%DetailName`）、`ExperienceRow`（`%DetailLevel`、`%ExperienceBar`、`%ExperienceValue`）、`%DetailStats`、`%DetailSkills`、`%TargetLabel`，底部 `%Button`；已移除 `%SeedLabel`、`%HintLabel`、`%DragHint`。
- 流程界面同一时刻只保留一个；切屏时先从 `Main.UILayer` 移除旧界面再释放。
- 比赛根节点只挂到 `Main.World`；界面只挂到 `Main.UILayer`。

## 4. 接口

- `flow_screen.gd`：`signal advanced`。`Button.pressed` 时发出，由 `game_flow.gd` 连接推进回调（主界面）。
- `match_result.gd`：`signal advanced` 与 `show_summary(entries: Array[Dictionary])`；由流程层在比赛结束后传入 `Pitch.get_match_experience_summary()` 的条目，显示每名队员的获得经验、升级前后等级与当前经验进度，并统计本场总经验与升级人数。
- `character_select.gd`：`signal confirmed(player_character_id, seed_text)`；列表由角色模板表填充并显示每个角色的两个技能名与词条，全部角色可选，默认选中 Alex；确认时发出所选角色 id 与去掉首尾空白的种子文本。
- `match_prepare.gd`：`signal advanced` 与 `show_run(run, map_preset, enemy_team, enemy_text = "—")`；由流程层在挂载后调用，显示地图名称与对手队伍，并把地图预设、双方角色名和我方槽位 id 交给 `%MapPreview`；左栏 `PrepareMemberRow` 只允许队友行拖动，拖动预览使用 `prepare_drag_avatar.gd` 的方形角色头像；收到 `%MapPreview.member_dropped(profile_id, from_slot, target_slot)` 后按来源与目标调用 `RunState.set_lineup_slot()` 或 `RunState.swap_lineup_slots()`，刷新地图与右栏预览状态。
- `map_preview.gd`：`MapPreview.show_map(map_preset)`、`set_roster_names(own_names, enemy_names, own_ids = [])`、`signal spawn_pressed(is_own, slot)` 与 `signal member_dropped(profile_id, from_slot, target_slot)`；按 `MapPreset` 的尺寸、墙/屏障/弹力墙格、球门与重生点绘制略缩图，重生点上显示角色名并可点击预览；实现 `_get_drag_data`、`_can_drop_data` 与 `_drop_data`：我方已上场前锋标记可拖动（门将位与敌方不可拖动），可从名单接收队友到前锋位，场上前锋拖到另一前锋位换位，拖到略缩图内没有重生点标记的空白处时 `target_slot = -1` 表示下场；悬停在前锋落点时画绿色高亮环。
- `prepare_drag_avatar.gd`：`create(display_name, avatar_color)` 生成与队员列表同样式的纯色方形首字头像，作为左栏行与略缩图前锋标记共用的拖动预览；不带说明文字。
- `game_flow.gd`：`_show_screen(scene, handler, signal_name)` 统一换屏；选角确认后解析种子、创建 `RunState` 并生成队伍；每次进入准备前按 `RunState.map_pool_tag` 过滤地图池（空标签时用全部地图），再调用 `RunState.roll_next_map_index()` 抽图、调用 `RunState.roll_next_opponent_index()` 抽对手队伍并持有当前预设；开赛前调用 `Pitch.configure_run(run)`、`Pitch.configure_map(map_preset)` 与 `Pitch.configure_opponent_team(team)` 把队伍、地图和对手队伍交给球场；不提供 Autoload/全局单例。
- 种子解析：留空用 `randi()` 生成；整数文本直接使用；其他文本按哈希固定映射为整数。
- 比赛结束：连接 `Pitch.match_finished`；结束条件由 `Pitch.score_to_win` 决定（当前为 3 分）。流程在释放球场前读取 `Pitch.get_match_experience_summary()`，再把摘要交给结算界面。
- 流程持有 `RunState` 引用；经验与等级由比赛写回 Run，结算界面只展示本场经验与升级，不额外发放金币等奖励、不写战绩。

## 5. 边界与未实现

- 队伍已进入比赛：球场按 `RunState.lineup` 的 3 个位置槽位生成我方单位，玩家固定在门将位并接受键鼠输入，未分配的前锋位留空；已分配的前锋与敌方按本场预设队伍生成并由基础 AI 控制。
- 结算界面只展示本场经验与升级，没有比分、胜负与金币等奖励展示。
- 没有存档、场景持久化或 Run 数据（`RunState` 只存在于本次运行）。
- 没有暂停/返回：核心外壳隐藏后 `ui_cancel` 归玩法，当前流程未实现 Esc 返回或退出。
- 比赛内完整状态机（`KICKOFF`/`PLAYING`/`GOAL`）仍未实现；当前由重新开球与结束判定承担，见 [docs/match.md](match.md) 第 3.8、4、9 节。
- 准备界面显示地图略缩图，略缩图按地图数据与双方上场名单绘制重生点与名字，不含实时单位与比赛状态。

## 6. 地图选择与准备显示（已实现）

- 已确认（D-041、D-042）：每场重新选图；地图由 Run 种子决定；地图在进入准备阶段前确定，准备阶段显示地图名称。
- 流程实现：`game_flow._show_match_prepare()` 先用 `MAP_TABLE.get_maps_by_tag(_run.map_pool_tag)` 过滤候选地图，再调用 `RunState.roll_next_map_index(候选数量)` 抽取地图，把 `_current_map` 暂存在流程层；准备界面通过 `show_run(run, map_preset, enemy_team, enemy_text)` 显示地图名称并把同一预设交给 `%MapPreview`；`_start_match()` 调用 `Pitch.configure_map(_current_map)` 把同一预设交给球场。
- 地图池：标签构成池，一张地图可有多个标签；`RunState.map_pool_tag` 非空时只从对应标签的候选地图抽取，为空时退回全部地图；指定了标签但池为空时报错，不跨池抽取。
- 随机流实现：`RunState` 持有独立地图随机流，在 `start_new_run()` 中由 `run_seed` 派生；每次进入准备阶段推进一次，不消耗队伍生成流。角色选择后的首次准备与结算后的下一场准备都会重新选图。
- 地图预设来源：`game_flow.gd` 预加载 `scenes/match/map_table.tres`，通过 `MapTable.get_maps_by_tag()` 读取标签池；流程不自行使用全局随机。
- 界面实现：`match_prepare.tscn` 的 `%MapLabel` 显示地图名称，`%MapPreview` 按当前地图预设绘制略缩图（尺寸、外围墙与球门开口、墙/斜面/圆柱/圆角、屏障与弹力墙、球重生点、双方角色重生点与名字）。
- 当前限制：连续两张相同地图允许；略缩图不显示实时单位。

## 7. 对手队伍选择与准备显示（已实现）

- 已确认（D-053）：每场对手从预设队伍表中抽取一支，不再逐个随机抽取角色；预设队伍由固定的一组角色按敌方重生点槽位顺序组成。
- 流程实现：`game_flow._show_match_prepare()` 调用 `RunState.roll_next_opponent_index(TEAM_TABLE.teams.size())` 抽取对手队伍，把 `_current_enemy_team` 暂存在流程层；准备界面通过 `show_run(run, map_preset, enemy_team, enemy_text)` 显示队伍名、成员角色名，并在地图重生点与右栏预览中使用该队伍；`_start_match()` 调用 `Pitch.configure_opponent_team(_current_enemy_team)` 把同一预设交给球场。
- 随机流实现：`RunState` 持有独立对手队伍随机流，在 `start_new_run()` 中由 `run_seed` 派生；每次进入准备阶段推进一次，不消耗队伍生成流或地图随机流。首次准备与每场之后的准备都会重新抽取。
- 数据来源：`game_flow.gd` 预加载 `scenes/match/team_table.tres`；角色名由 `character_table.tres` 按 id 解析；流程不自行使用全局随机。
- 界面实现：`match_prepare.tscn` 的 `%EnemyLabel` 显示“队伍名（成员角色名）”；准备阶段在地图略缩图上显示敌方 3 个重生点的角色名，并可点击查看其详情。
- 当前限制：连续两场遇到同一支队伍允许；预设队伍中的角色顺序即敌方门将与两名前锋的槽位顺序。

## 8. 上场队员选择与队员详情（已实现）

- 已确认（D-068、D-069、D-089、D-090）：准备阶段左栏只显示队员头像与名字，中栏为地图略缩图，右栏预览选中的球员（含对方）；取消“上场”确认按钮，左侧队友行与略缩图上的我方前锋标记都可拖动到前锋位，玩家固定为门将，不可拖动。
- 准备界面摘要与文案（D-090）：顶栏只显示地图与对手，不显示随机种子；左栏底部与右栏底部的注释小字已移除。
- 数据：`RunState.lineup` 保存 3 个位置的队员 profile id，位置顺序由 `RunState.POSITION_NAMES` 定义为门将、前锋（上）、前锋（下），与球场我方 3 个重生点槽位一致；新 Run 时 `start_new_run()` 把玩家写入门将位并留空两个前锋位。
- 继承：`lineup` 属于整轮 Run，比赛结束与切换界面不重置，因此下一次准备阶段自动回显上一场的选人；新开 Run 时恢复为“玩家门将 + 空前锋位”。
- 左栏：`%MemberList` 用按钮行列出 `run.roster`（玩家 + 四名随机队友），每行只有纯色方形头像（首字占位；玩家绿色、队友蓝色）与角色名；点击切换右栏预览。玩家行不可拖动；队友行可拖动，拖动时显示跟随鼠标的方形角色头像，不显示说明文字。
- 中间：`%MapPreview` 按当前地图与双方名单绘制双方 3 个重生点；重生点上方显示当前角色名（空位显示“空”），点击重生点切换预览，其中点击我方门将位预览玩家本人；`MapPreview` 通过 `spawn_pressed(is_own, slot)` 通知界面。略缩图上的我方前锋标记可拖动，拖动时同样显示角色头像；拖动悬停在我方前锋位时画绿色落点环，释放后通过 `member_dropped(profile_id, from_slot, target_slot)` 通知界面。拖动来源仅限非空的我方前锋标记，门将位与敌方标记不可拖动；门将位与敌方标记不是有效落点，空的前锋位仍可接受拖入。
- 右栏：`%DetailName` 单独显示名字；名字下方 `ExperienceRow` 同行显示 `%DetailLevel`、`%ExperienceBar` 与 `%ExperienceValue`（仅我方队员显示经验条与经验数值，敌方只显示等级、无经验条，D-090）。`%DetailStats` 显示血量、速度、力量、体型；`%DetailSkills` 显示两个技能名与词条（按技能表解析，经 `Skill.get_display_text()`）；对方角色按本场预设队伍槽位从角色模板表读取；不再显示特质、身份、位置、击打冷却与右栏注释小字。
- 右栏布局与状态：详情内容放在纵向滚动容器 `%RightScroll` 内，`%TargetLabel` 固定单行显示预览球员的上场状态（玩家为“门将（固定）”，队友按实际位置显示前锋上/前锋下/未上场，对方显示“仅预览”）；右栏内容高度变化不再撑大整屏三栏与顶/底栏。
- 上场、换位与下场：从左侧把未上场队友拖到我方前锋位后调用 `RunState.set_lineup_slot()` 写入；把已上场队友（从左侧行或略缩图标记开始拖）拖到另一前锋位时调用 `RunState.swap_lineup_slots()` 交换两人，目标位为空时即移动到该位；从略缩图标记拖到没有重生点标记的空白处时调用 `set_lineup_slot(原前锋位, &"")` 下场；从左侧把未上场队友拖到已有前锋位仍替换该位置队员。成功后刷新地图名字、槽位与右栏状态；对方球员只能预览，玩家不能拖动。
- 开赛：球场按 `lineup` 逐位置生成我方单位，空前锋位不生成；玩家固定在门将位由 `Player` 场景生成并接受键鼠输入，两个前锋位的队友由 `Unit` 场景生成并交给 AI。
- 地图仍由流程层在进入准备前按 Run 种子选出并原样交给球场。
