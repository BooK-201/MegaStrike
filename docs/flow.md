# flow — 游戏流程（已实现骨架）

> **状态**：已实现流程骨架；角色选择已有种子输入与角色列表（只能选 Alex），比赛准备显示种子与队伍，主界面与结算仍是单按钮占位。
> 现状/已实现清单以 [project_index.md](../project_index.md) 第 1 节为准，本文只补充流程细节。
> 比赛规则以 [docs/design_decisions.md](design_decisions.md) 为准。

## 目录

- [1. 职责](#1-职责)
- [2. 流程](#2-流程)
- [3. 场景与脚本](#3-场景与脚本)
- [4. 接口](#4-接口)
- [5. 边界与未实现](#5-边界与未实现)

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
  → 比赛准备（开始比赛）
  → 比赛
  → 结算（下一场）
  → 比赛准备 → 比赛 → 结算 → …
```

- **主界面**：只有“开始游戏”按钮。
- **角色选择**：角色列表（当前只允许选 Alex）、随机种子输入框（留空自动生成）与“确认”按钮；确认时由流程层创建 `RunState`，生成玩家个体与两名按种子随机抽取的队友。
- **比赛准备**：显示本轮随机种子与队伍摘要，以及“开始比赛”按钮；每场比赛前都会经过一次准备。
- **比赛**：实例化 `scenes/match/pitch.tscn`，挂载前把本轮 `RunState` 交给球场；球场按重生点生成玩家、准备阶段的队友与随机敌方（见 [docs/match.md](match.md) 3.3.2）。任一方先到 3 分时由球场发出 `match_finished`，流程切到结算。
- **结算**：只有“下一场”按钮；点击回到比赛准备，开始下一场比赛。
- 每场开始都会实例化全新球场，比分与球门生命值从零开始。

## 3. 场景与脚本

| 场景 | 脚本 | 说明 |
| --- | --- | --- |
| `scenes/flow/game_flow.tscn` | `scripts/flow/game_flow.gd` | 流程入口，`project.godot` 的主场景 |
| `scenes/flow/main_menu.tscn` | `scripts/flow/flow_screen.gd` | 主界面 |
| `scenes/flow/character_select.tscn` | `scripts/flow/character_select.gd` | 角色选择 |
| `scenes/flow/match_prepare.tscn` | `scripts/flow/match_prepare.gd` | 比赛准备 |
| `scenes/flow/match_result.tscn` | `scripts/flow/flow_screen.gd` | 结算 |

- `game_flow.tscn` 根节点为 `GameFlow`（`Node`）。`_ready()` 运行时实例化 `scenes/core/main.tscn`，挂到自身下，然后调用 `Main.set_shell_visible(false)`；核心场景不再直接作为主场景。
- 四个流程界面都以全屏 `Control` → `Background`（`ColorRect`）→ `Center`（`CenterContainer`）为底；`Button` 唯一名统一为 `%Button`。
- 角色选择在 `Center/Content` 下增加角色列表 `%CharacterList`、种子输入 `%SeedInput` 与提示；列表由 `character_table.tres` 填充，非 Alex 的条目禁用。
- 比赛准备在 `Center/Content` 下增加 `%SeedLabel` 与 `%RosterLabel`，由流程层调用 `show_run()` 填充。
- 流程界面同一时刻只保留一个；切屏时先从 `Main.UILayer` 移除旧界面再释放。
- 比赛根节点只挂到 `Main.World`；界面只挂到 `Main.UILayer`。

## 4. 接口

- `flow_screen.gd`：`signal advanced`。`Button.pressed` 时发出，由 `game_flow.gd` 连接推进回调（主界面、结算）。
- `character_select.gd`：`signal confirmed(player_character_id, seed_text)`；确认时发出所选角色 id 与去掉首尾空白的种子文本。
- `match_prepare.gd`：`signal advanced` 与 `show_run(run)`；由流程层在挂载后调用，显示种子与队伍。
- `game_flow.gd`：`_show_screen(scene, handler, signal_name)` 统一换屏；选角确认后解析种子、创建 `RunState` 并生成队伍；开赛前调用 `Pitch.configure_run(run)` 把队伍交给球场；不提供 Autoload/全局单例。
- 种子解析：留空用 `randi()` 生成；整数文本直接使用；其他文本按哈希固定映射为整数。
- 比赛结束：连接 `Pitch.match_finished`；结束条件由 `Pitch.score_to_win` 决定（当前为 3 分）。
- 流程持有 `RunState` 引用；结算界面仍是占位，不发放奖励、不写战绩。

## 5. 边界与未实现

- 角色选择只开放 Alex；其他角色显示但禁用，切换角色需要正式决策。
- 队伍已进入比赛：球场按重生点生成玩家本人与准备的 2 名队友；敌方单位随机生成；双方非玩家单位由基础 AI 控制。
- 结算界面没有比分、胜负、奖励展示。
- 没有存档、场景持久化或 Run 数据（`RunState` 只存在于本次运行）。
- 没有暂停/返回：核心外壳隐藏后 `ui_cancel` 归玩法，当前流程未实现 Esc 返回或退出。
- 比赛内完整状态机（`KICKOFF`/`PLAYING`/`GOAL`）仍未实现；当前由重新开球与结束判定承担，见 [docs/match.md](match.md) 第 3.8、4、9 节。
- 地图随机选择与准备界面地图名称显示尚未实现（D-041、D-042，基线提案见第 6 节）。

## 6. 地图选择与准备显示【基线提案】

- 已确认（D-041）：比赛使用多个地图预设；地图由随机数确定后再进入准备阶段；准备阶段显示地图名称。
- 基线流程：每次进入比赛准备前，由流程层从共享地图预设中随机选定当前场地图；准备界面显示该地图名称；开始比赛时把同一地图预设显式交给球场。角色选择后首次进入准备与结算后的下一场准备都执行选图。
- 基线数据流：当前场地图由流程层持有，并同时传给准备界面与球场；不新增 Autoload。地图随机使用从 Run 种子派生的独立随机流，由 Run 侧接口推进，Flow 不自行使用全局随机。
- 已确认（D-042）：每场重新选图，地图随机由 Run 种子决定；每次进入准备阶段推进一次，同一 Run 种子与相同比赛顺序可复现地图序列。队伍生成使用的种子流不参与地图抽取。
- 界面：准备界面继续显示种子与队伍，并增加地图名称；是否显示地图完整布局未定。
- 尚未实现：地图预设、随机选图与准备界面地图名称显示。
