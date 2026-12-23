# flow — 游戏流程（已实现骨架）

> **状态**：已实现流程骨架与首版赛事；角色选择已有种子输入与角色列表（全部角色可选并显示各自的技能）；确认后展示 16 队四轮淘汰赛对阵表，止步或夺冠后可开始新赛事；比赛准备为三栏界面（玩家与四名随机队友的头像名字列表、中央常驻真实球场预览与透明交互层、球员预览与名字下方的等级/经验条），把队友拖到前锋位上场、在场上前锋之间拖动换位或拖到空白处下场，玩家固定为门将；准备、比赛与暂停共用同一真实球场，点击开始连续转场，正常比赛中按 Esc 进入只读暂停并恢复赛前两侧 UI；结算界面显示本场赛事结果、比分、双方球员数据与高亮 MVP，以及本场每名队员获得的经验与升级；每场准备前按 Run 种子随机选图，对手由当前轮对阵确定。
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
- [9. 16 队淘汰赛与对阵表](#9-16-队淘汰赛与对阵表)

## 0. 当前实现（flow 现状明细）

> 原索引第 1 节的 `flow` 明细迁入本节；新增/删除 `flow` 实现时同步本节与索引第 1 节对应摘要行，不把明细抄回索引。

- `flow` 流程骨架：主界面 → 角色选择 → 16 队淘汰赛对阵表 → 比赛准备 → 比赛 → 结算 → 对阵表；止步或夺冠后由对阵表的“开始新赛事”回到角色选择（`scenes/flow/`）。
- `flow` 角色选择：种子输入框（留空自动生成）、角色列表（所有角色可选，列表显示每个角色的右键/Shift 技能，技能名后附词条）、确认后创建 Run 与 16 队赛事并进入对阵表。
- `flow` 赛事对阵表：四列展示 16 强、8 强、4 强、决赛的全部签位与胜者；顶部显示当前轮次与下一场对手或止步/夺冠结果；按钮在未结束时进入当前轮准备，结束后开始新赛事。玩家作为 1 号种子，其余对局按种子序号较小者晋级；玩家止步后剩余对局继续自动结算至冠军产生。
- `flow` 比赛准备：三栏界面，左侧显示玩家与四名随机队友的头像、名字与靠右的两个技能图标（已上场队员名字变灰，左栏宽度固定）；中间是进入准备时即挂载并冻结的真实球场，由相机等比收进中央区域，`MapPreview` 只作为透明交互层按真实重生点与当前相机投影显示可点击区、角色名和落点环，把队友拖到我方前锋重生点即可上场，拖动场上我方前锋可在两个前锋位间换位或拖到空白处下场，玩家固定为门将；右侧显示选中球员（含对方）的名字、其下方的等级与经验条（敌方仅等级）、血量、速度、力量、体型与两个技能行（每行方形技能图标加技能全称，不显示右键/Shift 栏位名，悬停该行查看词条与简介）以及其上场状态；显示当前地图名称与对手队伍，不显示随机种子与左右栏注释小字。
- `flow` 连续转场与暂停（D-172）：点击“开始比赛”锁定本轮阵容并禁止拖放，左右面板滑出、准备交互层与多余标签退出、比赛 HUD 进入，相机从预览取景连续推近到正常取景，与唯一一次开场倒计时协调播放；正常比赛阶段按 Esc 先冻结完整模拟，再把相机拉远到赛前概览、左右 UI 以只读暂停模式滑入，按钮改为“继续比赛”；暂停中可点击队员查看详情但不能改阵，继续时侧栏滑出、相机回到正常取景、比赛 HUD 恢复，转场完成后直接解除暂停且不播放倒计时。

## 1. 职责

`flow` 负责把界面串成一场接一场的比赛流程：

- 切换流程界面；
- 把界面挂到 `Main.UILayer`；
- 进入准备时把本轮唯一真实球场挂到 `Main.World`，贯穿准备、比赛与暂停，结算后回收；
- 隐藏核心框架外壳。

它**不**负责：比分、进球判定、比赛内状态机、角色数据、Run 数据或结算奖励。这些分别属于 `match` 与未来的 `run`。

## 2. 流程

```
主界面（开始游戏）
  → 角色选择（确认）
  → 16 队淘汰赛对阵表
  → 按 Run 种子选地图 → 比赛准备（开始比赛）
  → 比赛
  → 结算（查看对阵）
  → 对阵表（胜则进入下一轮准备；止步或夺冠则开始新赛事并回到角色选择）
```

- **主界面**：只有“开始游戏”按钮。
- **角色选择**：角色列表（所有角色可选，并显示每个角色的右键/Shift 技能）、随机种子输入框（留空自动生成）与“确认”按钮；确认时由流程层创建 `RunState`，生成玩家个体与四名按种子随机抽取的队友，初始化独立的地图随机流，并创建 16 队赛事。
- **对阵表**：角色选择确认后创建 Run 与赛事，显示 16 队四轮对阵、玩家当前轮次或终局结果；未结束时按钮进入当前轮比赛准备，已止步或夺冠时按钮开始新赛事并回到角色选择（D-139）。
- **比赛准备**：每次进入准备前先按 Run 种子抽取当前场地图，对手由赛事当前轮对阵确定；准备界面显示当前地图名称与对手队伍（不显示随机种子），左栏只列出队员头像与名字，中栏是冻结的真实球场与透明交互层，按真实重生点与当前相机投影显示可点击区、名字与落点环，把左侧队友拖到我方前锋重生点即可上场、拖动场上我方前锋可换位、拖到中央交互层空白处下场，玩家固定为门将且不可拖动，右栏预览选中的球员（含对方），名字下方显示等级与经验条（敌方仅显示等级、无经验条），底部为“开始比赛”按钮。每次阵容修改成功后只同步刷新预览我方单位，不重建地形、不重置相机。
- **比赛**：进入准备时已把 `scenes/match/pitch.tscn` 挂到 `Main.World` 并在挂载前交给球场本轮 `RunState`、当前地图预设与当前对手队伍；球场按 `RunState.lineup` 的 3 个位置槽位生成我方预览单位（玩家固定在门将位，未分配的前锋位留空，已分配前锋由 AI 控制），并按本场预设队伍生成敌方、按预设构建地形（见 [docs/match.md](match.md) 3.3.2、3.10）。点击开始锁定阵容后，同一球场直接进入唯一一次开场倒计时与推近，不重新实例化；倒计时结束才恢复球、单位、AI 与玩家输入。任一方先到 3 分时由球场发出 `match_finished`，流程记账赛事胜负后切到结算。
- **暂停与继续**：仅正式比赛正常进行阶段响应 `ui_cancel`（Esc）；先冻结完整比赛模拟，再把镜头平滑拉远到赛前概览、左右赛前 UI 同步滑入为只读模式，按钮改为“继续比赛”。暂停可浏览队员详情，但不能拖动、换位、下场或修改 `RunState.lineup`；继续时侧栏滑出、镜头回到正常取景、比赛 HUD 恢复，转场完成后直接解除暂停，不额外播放倒计时。开场转场、开球倒计时、进球演出与已结束比赛不进入暂停。
- **结算**：显示本场赛事结果（晋级、止步或夺冠）、比分、我方与对手每名上场球员的破门数、击球数、对人伤害与实际 MVP，以及本场每名队员获得的经验、升级前后等级与当前经验进度（D-071、D-114）；点击“查看对阵”回到对阵表。
- 每场进入准备时实例化一次全新球场，贯穿准备、比赛与暂停；结算时读取同一球场数据后回收，下一场再创建新球场，比分与球门生命值从零开始。

## 3. 场景与脚本

| 场景 | 脚本 | 说明 |
| --- | --- | --- |
| `scenes/flow/game_flow.tscn` | `scripts/flow/game_flow.gd` | 流程入口，`project.godot` 的主场景 |
| `scenes/flow/main_menu.tscn` | `scripts/flow/flow_screen.gd` | 主界面 |
| `scenes/flow/character_select.tscn` | `scripts/flow/character_select.gd` | 角色选择 |
| `scenes/flow/tournament_bracket.tscn` | `scripts/flow/tournament_bracket.gd` | 16 队四轮淘汰赛对阵表：当前轮对手、胜者与玩家终局 |
| `scenes/flow/match_prepare.tscn` | `scripts/flow/match_prepare.gd` | 比赛准备与只读暂停覆盖层 |
| `scenes/flow/match_result.tscn` | `scripts/flow/match_result.gd` | 结算：本场赛事结果、比分、双方球员数据、MVP、本场经验与升级 |

- `game_flow.tscn` 根节点为 `GameFlow`（`Node`）。`_ready()` 运行时实例化 `scenes/core/main.tscn`，挂到自身下，然后调用 `Main.set_shell_visible(false)`；核心场景不再直接作为主场景。
- 主界面、角色选择以全屏 `Control` → `Background`（`ColorRect`）→ `Center`（`CenterContainer`）为底；结算在 `Background` 与 `Center` 之间增加 `Scroll`（`ScrollContainer`），内容仍位于 `Scroll/Center/Content`，内容短时居中、超过窗口时可滚动。`Button` 唯一名统一为 `%Button`。结算的 `Content` 下显示标题、`%TournamentLabel`（本场赛事结果）、`%ScoreLabel`（比分）、`%MvpLabel`（金色高亮 MVP）、`%StatsLabel`（双方选手数据）、`%SummaryLabel`（本场经验摘要）、口径说明与“查看对阵”按钮。
- 对阵表为全屏 `Control` → `Background` + `Margin` → `Root`，含标题、`%StatusLabel`、`%Rounds`（四列 `PanelContainer`，由脚本按 `TournamentState` 的对阵数据构建）、图例与 `%Button`；每场用两行显示双方签位，金色为胜者、蓝色为玩家、`✓` 标记晋级者，涉及玩家的对局带蓝色边框。
- 角色选择在 `Center/Content` 下增加角色列表 `%CharacterList`、种子输入 `%SeedInput` 与提示；列表由 `character_table.tres` 填充，每个条目显示角色名与两个技能名及词条（按 `skill_table.tres` 解析，经 `Skill.get_display_text()`），全部角色可选，默认选中 Alex。
- 比赛准备与暂停覆盖层为全屏透明 `Control` → `Margin` → `Root` 的三栏布局：`Background` 隐藏、中央 `CenterPanel` 透明无底板，左栏 `%MemberList`（头像+名字+靠右两个技能图标行，队友行可拖动、玩家行不可拖动；`LeftPanel` 固定宽度并裁剪内容），中栏 `%MapPreview`（`scripts/flow/map_preview.gd`，`MapPreview`，透明交互层，可拖动并接收队友拖动），右栏 `RightScroll` 内为 `NameRow`（`%DetailName`）、`ExperienceRow`（`%DetailLevel`、`%ExperienceBar`、`%ExperienceValue`）、`%DetailStats`、`%DetailSkills`（“技能”标题、`%SkillIcons` 两行“方形图标 + 技能全称”与 `%SkillTooltip` 悬停详情面板）、`%TargetLabel`，底部 `%Button`；已移除 `%SeedLabel`、`%HintLabel`、`%DragHint`。装饰容器不拦截鼠标，标签与底部栏通过透明度过渡保留布局占位，避免准备与暂停的中央区域尺寸变化。
- 准备覆盖层在进入比赛后不释放，而是保持非活动透明状态，供暂停时复用同一组面板、详情与按钮，避免重复叠加 UI、补间或信号回调；结算切屏时才释放。
- 流程界面同一时刻只保留一个；切屏时先从 `Main.UILayer` 移除旧界面再释放。
- 比赛根节点只挂到 `Main.World`；界面只挂到 `Main.UILayer`。同一场准备、比赛与暂停共用同一个 `Pitch` 实例。

## 4. 接口

- `flow_screen.gd`：`signal advanced`。`Button.pressed` 时发出，由 `game_flow.gd` 连接推进回调（主界面）。
- `match_result.gd`：`signal advanced` 与 `show_summary(entries: Array[Dictionary], player_stats: Array[Dictionary] = [], own_score: int = 0, enemy_score: int = 0, tournament_text: String = "")`；由流程层在比赛结束后传入 `Pitch.get_match_experience_summary()`、`get_match_player_stats()`、`get_match_score()` 与赛事结算文案，显示本场赛事结果、比分、全部上场球员的破门/击球/对人伤害、高亮 MVP，以及每名队员的获得经验、升级前后等级与当前经验进度，并统计本场总经验与升级人数；按钮为“查看对阵”。
- `character_select.gd`：`signal confirmed(player_character_id, seed_text)`；列表由角色模板表填充并显示每个角色的两个技能名与词条，全部角色可选，默认选中 Alex；确认时发出所选角色 id 与去掉首尾空白的种子文本。
- `match_prepare.gd`：`signal advanced`、`signal start_transition_finished`、`signal pause_transition_finished`、`signal resume_transition_finished` 与 `show_run(run, map_preset, enemy_team, enemy_text = "—", pitch = null)`；由流程层在挂载后调用，显示地图名称与对手队伍，绑定真实球场并把双方角色名和我方槽位 id 交给 `%MapPreview`；左栏 `PrepareMemberRow` 只在准备阶段允许队友行拖动，拖动预览使用 `prepare_drag_avatar.gd` 的方形角色头像；收到 `%MapPreview.member_dropped(profile_id, from_slot, target_slot)` 后按来源与目标调用 `RunState.set_lineup_slot()` 或 `RunState.swap_lineup_slots()`，成功后调用 `Pitch.sync_preview_lineup()` 同步预览我方单位并刷新名字、槽位与右栏状态；失败或暂停只读模式不修改状态。提供 `play_match_start_transition()`、`enter_pause_mode()`、`finish_pause_transition()`、`play_resume_transition()` 管理左右面板滑出/滑入、标签与底部栏淡入淡出及只读锁；`MatchPrepare.panel_transition_duration` 控制这些 UI 过渡时长。左栏每行名字放在独立裁剪框内并省略超长文本，名字右侧显示两个 `SkillIcon`；`_update_member_lineup_styles()` 按 `RunState.lineup` 把已上场队员名字变灰。右栏每行技能由内置类 `SkillIcon` 与全称标签组成，按预览球员的技能 id 从共享技能表解析并刷新；技能行的 `mouse_entered`/`mouse_exited` 控制 `%SkillTooltip` 的展开与收起。
- `map_preview.gd`：`MapPreview` 是透明交互层，`bind_pitch(pitch)`、`set_mode(PREPARE / PAUSE_READONLY / DISABLED)`、`set_interaction_locked(locked)`、`set_roster_names(own_names, enemy_names, own_ids = [])`、`signal spawn_pressed(is_own, slot)` 与 `signal member_dropped(profile_id, from_slot, target_slot)`；不再绘制地形、墙体、球门或球，准备阶段按 `Pitch.get_spawn_marker_data()` 的真实重生点与当前相机投影绘制可点击区、角色名与绿色落点环，并随相机、窗口或布局变化同步刷新；实现 `_get_drag_data`、`_can_drop_data` 与 `_drop_data`：我方已上场前锋标记可拖动（门将位与敌方不可拖动），可从名单接收队友到前锋位，场上前锋拖到另一前锋位换位，拖到中央交互层内没有重生点标记的空白处时 `target_slot = -1` 表示下场。暂停只读模式不绘制固定重生点名字或拖放标记，只按 `Pitch.get_live_unit_marker_data()` 的真实单位当前位置响应点击预览。
- `prepare_drag_avatar.gd`：`create(display_name, avatar_color)` 生成与队员列表同样式的纯色方形首字头像，作为左栏行与地图前锋标记共用的拖动预览；不带说明文字。
- `tournament_bracket.gd`：`signal advanced` 与 `show_tournament(tournament: TournamentState)`；只读赛事数据并重建四列对阵，按钮发出 `advanced`，由 `game_flow.gd` 根据 `is_finished` 决定进入下一轮准备或开始新赛事。
- `game_flow.gd`：`_show_screen(scene, handler, signal_name)` 统一换屏；选角确认后解析种子、创建 `RunState` 并生成队伍，调用 `RunState.start_tournament(TEAM_TABLE, 玩家显示名)` 创建赛事后进入对阵表；每次进入准备前按 `RunState.map_pool_tag` 过滤地图池（空标签时用全部地图），再调用 `RunState.roll_next_map_index()` 抽图，当前对手由 `_run.tournament.get_player_opponent_team()` 取得；进入准备时调用 `Pitch.configure_run(run)`、`Pitch.configure_map(map_preset)`、`Pitch.configure_opponent_team(team)` 与 `Pitch.configure_match_preview(true)`，把球场设为 `PROCESS_MODE_PAUSABLE` 后挂到 `Main.World`；进入准备时即调用 `_apply_match_content_scale()` 把窗口内容缩放设为 `canvas_items` + `keep`、基准为项目视口尺寸，使预览、比赛与 HUD 等比放大、比例不符时留边，离开比赛进入结算时由 `_restore_match_content_scale()` 还原；流程阶段机锁定开始/继续与 Esc 重复触发，仅正常比赛阶段 Esc 暂停、暂停中 Esc 继续；`Pitch.pause_camera_transition_duration` 控制暂停拉远与继续回镜的相机过渡时长；不提供 Autoload/全局单例。
- 种子解析：留空用 `randi()` 生成；整数文本直接使用；其他文本按哈希固定映射为整数。
- 比赛结束：连接 `Pitch.match_finished`；结束条件由 `Pitch.score_to_win` 决定（当前为 3 分）。流程在释放球场前读取 `Pitch.get_match_experience_summary()`、`Pitch.get_match_player_stats()` 与 `Pitch.get_match_score()`，再调用 `RunState.record_tournament_result(我方分, 对手分, 当前轮次)` 记录一次赛事结果并把结算文案交给结算界面；开赛时记录 `_current_round_index`，重复的旧比赛回调不再推进下一轮。
- 流程持有 `RunState` 引用；经验与等级由比赛写回 Run，赛事晋级/终局写入 `RunState.tournament`；结算界面展示本场赛事结果、比分、双方球员数据、MVP、本场经验与升级，不额外发放金币等奖励，金币/训练/招募/战术仍未实现。

## 5. 边界与未实现

- 队伍已进入比赛：球场按 `RunState.lineup` 的 3 个位置槽位生成我方单位，玩家固定在门将位并接受键鼠输入，未分配的前锋位留空；已分配的前锋与敌方按本场预设队伍生成并由基础 AI 控制。
- 首版赛事已接入完整淘汰流程，但结算界面只展示赛事结果、比分、球员数据、MVP 与本场经验，没有金币等奖励展示；完整比赛状态机仍未实现。
- 没有存档、场景持久化或 Run 数据（`RunState` 只存在于本次运行）。
- 没有返回/退出：核心外壳隐藏后 `ui_cancel` 归玩法；正式比赛正常进行阶段用 `ui_cancel` 暂停/继续，开场转场、开球倒计时、进球演出与已结束比赛不响应暂停。
- 比赛内完整状态机（`KICKOFF`/`PLAYING`/`GOAL`）仍未实现；当前由重新开球与结束判定承担，流程暂停使用场景树冻结而非比赛状态机，见 [docs/match.md](match.md) 第 3.8、4、9 节。
- 准备界面中央是冻结的真实球场与透明交互层，不绘制独立略缩图；准备与暂停中的球员详情、拖动规则与只读限制见第 8 节。

## 6. 地图选择与准备显示（已实现）

- 已确认（D-041、D-042）：每场重新选图；地图由 Run 种子决定；地图在进入准备阶段前确定，准备阶段显示地图名称。
- 流程实现：`game_flow._show_match_prepare()` 先用 `MAP_TABLE.get_maps_by_tag(_run.map_pool_tag)` 过滤候选地图，再调用 `RunState.roll_next_map_index(候选数量)` 抽取地图，把 `_current_map` 暂存在流程层；随后创建并挂载真实 `Pitch`，通过 `Pitch.configure_map(_current_map)` 把同一预设交给球场；准备界面通过 `show_run(..., pitch)` 绑定同一球场并把中央区域交给相机取景；`_start_match()` 不再创建或重新配置球场。
- 地图池：标签构成池，一张地图可有多个标签；`RunState.map_pool_tag` 非空时只从对应标签的候选地图抽取，为空时退回全部地图；指定了标签但池为空时报错，不跨池抽取。
- 随机流实现：`RunState` 持有独立地图随机流，在 `start_new_run()` 中由 `run_seed` 派生；每次进入准备阶段推进一次，不消耗队伍生成流。角色选择后首次进入准备、每轮结算后经对阵表进入下一轮准备都会选图；对阵表本身不选图。
- 地图预设来源：`game_flow.gd` 预加载 `scenes/match/map_table.tres`，通过 `MapTable.get_maps_by_tag()` 读取标签池；流程不自行使用全局随机。
- 界面实现：`match_prepare.tscn` 的 `%MapLabel` 显示地图名称；中央直接显示常驻真实球场（地图、墙/屏障/弹力墙、球门、球与单位均来自同一 `Pitch`），`%MapPreview` 仅按真实重生点与当前相机投影绘制可点击区、名字与落点环。
- 当前限制：连续两张相同地图允许；准备阶段球场冻结，不推进比赛时间、AI 或单位物理。

## 7. 对手队伍选择与准备显示（已实现）

- 已确认（D-139）：首版赛事的对手由 16 队淘汰赛对阵表决定，不再在每场准备前随机抽取；15 个对手席位复用现有预设队伍并用种子编号区分。D-053 中“预设队伍由固定的一组角色按重生点槽位组成”的部分继续有效。
- 流程实现：`game_flow._show_match_prepare()` 调用 `_run.tournament.get_player_opponent_team()` 取得当前轮对手并暂存在 `_current_enemy_team`；创建真实球场时调用 `Pitch.configure_opponent_team(_current_enemy_team)` 交给球场；准备界面通过 `show_run(..., pitch)` 显示当前轮次、种子编号、队伍名与成员角色名，并在真实球场重生点与右栏预览中使用该队伍。赛事对阵与推进见第 9 节。
- 数据来源：`game_flow.gd` 预加载 `scenes/match/team_table.tres`；角色名由 `character_table.tres` 按 id 解析；流程不自行使用全局随机。
- 界面实现：`match_prepare.tscn` 的 `%EnemyLabel` 显示“当前轮次 · N号种子 队伍名（成员角色名）”；准备阶段在真实球场的敌方 3 个重生点上方显示角色名并可点击查看详情，敌方单位只读且不能拖动。
- 当前限制：同一预设队伍可在不同种子席位重复出现，界面用种子编号区分；预设队伍中的角色顺序即敌方门将与两名前锋的槽位顺序。

## 8. 上场队员选择与队员详情（已实现）

- 已确认（D-068、D-069、D-089、D-090、D-172）：准备阶段左栏只显示队员头像与名字，中栏为真实球场预览与透明交互层，右栏预览选中的球员（含对方）；取消“上场”确认按钮，左侧队友行与球场上的我方前锋标记都可拖动到前锋位，玩家固定为门将，不可拖动；D-172 只把“独立略缩图”改为真实球场预览，交互规则保留。
- 准备界面摘要与文案（D-090）：顶栏只显示地图与对手，不显示随机种子；左栏底部与右栏底部的注释小字已移除。
- 数据：`RunState.lineup` 保存 3 个位置的队员 profile id，位置顺序由 `RunState.POSITION_NAMES` 定义为门将、前锋（上）、前锋（下），与球场我方 3 个重生点槽位一致；新 Run 时 `start_new_run()` 把玩家写入门将位并留空两个前锋位。
- 继承：`lineup` 属于整轮 Run，比赛结束与切换界面不重置，因此下一次准备阶段自动回显上一场的选人；新开 Run 时恢复为“玩家门将 + 空前锋位”。
- 左栏：`%MemberList` 用按钮行列出 `run.roster`（玩家 + 四名随机队友），每行有纯色方形头像（首字占位；玩家绿色、队友蓝色）、角色名与靠右的两个方形技能图标（同一技能底色加首字占位样式，空栏位显示“—”）；名字位于独立裁剪框，超长时省略显示，左栏 `LeftPanel` 固定宽度且不扩展、裁剪内容，不随角色名字长短伸缩（D-141）。已在 `RunState.lineup` 中的队员名字变灰，未上场保持默认色；上场、换位、下场后刷新名字颜色（D-141）。点击切换右栏预览。玩家行不可拖动；队友行可拖动，拖动时显示跟随鼠标的方形角色头像，不显示说明文字。
- 中间：`%MapPreview` 不再绘制地形，而是按真实 `Pitch` 的 6 个重生点与当前相机投影计算可点击区；准备阶段在重生点上方显示当前角色名（空位显示“空”），点击重生点切换预览，其中点击我方门将位预览玩家本人；`MapPreview` 通过 `spawn_pressed(is_own, slot)` 通知界面。球场上的我方前锋标记可拖动，拖动时同样显示角色头像；拖动悬停在我方前锋位时画绿色落点环，释放后通过 `member_dropped(profile_id, from_slot, target_slot)` 通知界面。拖动来源仅限非空的我方前锋标记，门将位与敌方标记不可拖动；门将位与敌方标记不是有效落点，空的前锋位仍可接受拖入。暂停只读模式不绘制固定重生点的名字与拖放标记，只按真实单位当前位置响应点击预览。
- 右栏：`%DetailName` 单独显示名字；名字下方 `ExperienceRow` 同行显示 `%DetailLevel`、`%ExperienceBar` 与 `%ExperienceValue`（仅我方队员显示经验条与经验数值，敌方只显示等级、无经验条，D-090）。`%DetailStats` 显示血量、速度、力量、体型；`%DetailSkills` 只显示“技能”标题、`%SkillIcons` 两个技能行与默认隐藏的 `%SkillTooltip` 详情面板。每个技能行由方形技能图标（沿用 HUD 的占位样式：技能底色加技能名首字）与技能全称标签组成，两行纵向排列，不显示右键/Shift 字样，也不使用引擎原生 `tooltip_text`；空栏位显示“未装备技能”（D-136、D-138、D-141）。鼠标移入某个技能行时在该行下方展开 `%SkillTooltip`（`PanelContainer` 内自动换行的 `%SkillTooltipLabel`），显示技能名、词条与简介（`Skill.name`、`get_tags_text()`、`description`；空词条显示“无”，空简介显示“暂无简介”），鼠标移出该行即收起，切换预览时图标、技能全称与已展开的详情同步刷新；对方角色按本场预设队伍槽位从角色模板表读取；不再显示特质、身份、位置、击打冷却与右栏注释小字。
- 右栏布局与状态：详情内容放在纵向滚动容器 `%RightScroll` 内，`%TargetLabel` 固定单行显示预览球员的上场状态（玩家为“门将（固定）”，队友按实际位置显示前锋上/前锋下/未上场，对方显示“仅预览”）；右栏内容高度变化不再撑大整屏三栏与顶/底栏。
- 上场、换位与下场：从左侧把未上场队友拖到我方前锋位后调用 `RunState.set_lineup_slot()` 写入；把已上场队友（从左侧行或球场标记开始拖）拖到另一前锋位时调用 `RunState.swap_lineup_slots()` 交换两人，目标位为空时即移动到该位；从球场标记拖到没有重生点标记的空白处时调用 `set_lineup_slot(原前锋位, &"")` 下场；从左侧把未上场队友拖到已有前锋位仍替换该位置队员。成功后调用 `Pitch.sync_preview_lineup()` 刷新预览我方单位（玩家仍固定门将、空位不生成、敌方只读，不重建地形或重置相机），并刷新名字、槽位与右栏状态；失败拖放不改变 Run 或场上单位。对方球员只能预览，玩家不能拖动；暂停只读模式不能拖动、换位或下场。
- 开赛：点击开始后锁定 `RunState.lineup` 与拖放；正式比赛经验起始快照、本场统计与初始化在此时确定。球场按锁定阵容逐位置生成我方单位，空前锋位不生成；玩家固定在门将位由 `Player` 场景生成并接受键鼠输入，两个前锋位的队友由 `Unit` 场景生成并交给 AI；倒计时结束前保持冻结。
- 地图仍由流程层在进入准备前按 Run 种子选出并原样交给球场。

## 9. 16 队淘汰赛与对阵表（已实现）

- 赛事数据：`scripts/run/tournament_state.gd` 的 `TournamentState` 由 `RunState.tournament` 持有，保存 16 个签位、四轮对局、当前轮次、玩家止步/夺冠与冠军；`start()` 用预设队伍表建立整张对阵表，玩家固定为 1 号种子与首位签位，其余签位按 `BRACKET_SEED_ORDER` 与 `SEED_TEAM_PATHS`（按队伍资源路径认队）复用预设队伍。
- 流程：选角确认后先 `RunState.start_new_run()` 再 `start_tournament()`，成功后显示对阵表；点击“进入X准备”才抽取本轮地图并进入准备；比赛结束后 `RunState.record_tournament_result(own_score, enemy_score, round_index)` 只接受当前轮次的第一次结算，同轮其他对局按种子序号较小者晋级；结算“查看对阵”回到对阵表。
- 晋级与终局：玩家胜则进入下一轮，输即止步；止步时其余对局继续自动结算至冠军产生；赢下决赛即夺冠。止步或夺冠后 `game_flow` 清空当前 Run 引用，对阵表的“开始新赛事”回到角色选择，确认后创建新 Run 与新赛事。
- 路径：种子序号越小越强。按预置表与自动结算，玩家四轮的对手依次为 16 号种子疾风队、8 号种子烈焰队、4 号种子灰鼠队、2 号种子史莱姆队。
- 未实现：赛间训练、招募、金币、战术与赛事存档；其余对局没有独立比赛模拟或比分，只按预置种子判定胜者。
