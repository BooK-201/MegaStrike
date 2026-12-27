# flow — 游戏流程（已实现骨架）

> **状态**：已实现流程骨架与首版赛事；角色选择已有种子输入与初始池三选一角色卡（正面 3D、属性、技能与简介，D-208）；确认后进入基地入口（训练场/升级/招募/比赛入口，见 [docs/meta.md](meta.md) 第 0 节），可在升级子界面查看队员与训练技能、在比赛子界面查看 16 队四轮淘汰赛赛程表与其他队伍信息并进入当前轮比赛准备，止步或夺冠后可开始新赛事；招募子界面已接入淘汰队伍三选一（免费、每轮一次、排除已拥有，D-208）；基地“训练场”不经选人直接进入只含玩家与球的基础球场，无比分、无时间限制，进球自动归位，顶部显示随键位更新的操作教程，Esc 打开设置面板可改键位，点击“返回基地”按钮回到基地（D-225、D-226）；比赛准备为三栏界面（玩家与三名随机队友的头像名字列表、中央常驻真实球场预览与透明交互层、球员预览与名字下方的 3D 预览、等级/经验条及末尾角色简介），把队友拖到前锋位上场、在场上前锋之间拖动换位或拖到空白处下场，玩家固定为门将；准备、比赛与暂停共用同一真实球场，点击开始连续转场，正常比赛中按 Esc 进入只读暂停并恢复赛前两侧 UI；结算界面显示本场赛事结果、比分、双方球员数据与高亮 MVP，以及逐人经验条与数值；结算时发放一次本场奖金，奖励行显示奖金与全队经验合计（D-173、D-210），点击“前往基地”进入基地；每场准备前按 Run 种子随机选图，对手由当前轮对阵确定。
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

- `flow` 流程骨架：主界面 → 角色选择 → 基地 → 比赛准备 → 比赛 → 结算 → 基地；夺冠时结算后先进入独立冠军总结页面再到基地，失败时结算提供“接受失败”与“重新挑战”两个选项（D-222）；基地入口提供“训练场”“升级”“招募”“比赛”四个入口（见 [docs/meta.md](meta.md) 第 0 节），赛事未结束时从比赛子界面进入当前轮准备，止步或夺冠后从比赛子界面“开始新赛事”回到角色选择（`scenes/flow/`）。
- `flow` 训练场（D-225～D-227）：基地发出 `training_ground_requested` 后，`game_flow` 不经选人、不进入比赛准备，直接创建并挂载 `scenes/match/pitch.tscn`，调用 `Pitch.configure_training_ground(_run)` 与 `Pitch.configure_map(standard)`，不随机抽图、不推进赛事与地图随机流；球场保留与正式比赛相同的我方成员列表（玩家头像、名字/等级、血条与技能图标及冷却数字），顶部操作教程条位于顶栏与成员列表下方居中，右上角为“Esc 设置”提示与“返回基地”按钮（根节点、教程条与容器不拦截球场键鼠输入）。训练场覆盖层自行处理 Esc：未开面板时打开设置面板并暂停场景树，面板打开时关闭面板并恢复；设置面板列出 8 个玩家输入动作的当前键位，点击按键后按新的键盘键或鼠标键生效（Esc 取消、滚轮无效，与另一动作冲突时交换旧键位），可“恢复默认”回到工程默认键位，改动只写入运行时 `InputMap`；面板另提供“无限冷却”开关（默认关），切换时发出 `infinite_cooldown_changed`，由 `game_flow` 转给 `Pitch.set_training_ground_infinite_cooldown()`（只作用于玩家普通击打与技能冷却）。点击训练场右上角或设置面板内的“返回基地”发出 `exit_requested`，由流程回收球场、还原窗口内容缩放并回到基地入口；不连接 `match_finished`，不读写赛事结果、奖金或经验。
- `flow` 冠军总结与失败重新挑战（D-222）：夺冠结算界面的主动作按钮为“查看冠军总结”，进入 `scenes/flow/champion_summary.tscn`（`scripts/flow/champion_summary.gd`）显示“我们是冠军！”与全体队员全局统计，按为队员花费的奖金从高到低排名，页面按钮“前往基地”；失败结算界面显示“接受失败”与“重新挑战”两个按钮与补贴说明，重新挑战调用 `RunState.retry_failed_round()` 恢复本轮赛事与招募状态、保留经验与奖金并发放 `RETRY_SUBSIDY` 补贴后返回基地，由比赛子界面重新进入这一轮准备。
- `flow` 角色选择（D-208、D-213、D-215）：从 `initial` 初始池加权抽取三名候选，使用共享 `CharacterChoiceGrid` 显示左中右三栏、每张在 D-214 基础上继续整体放大并同步布局占位且三张宽高统一的角色卡（卡片最顶部为纯白单行角色名，名字下方显示等级与职业小字，`CharacterPreview` 正面 3D 预览高度缩小、按该等级重算的生命/速度/攻击/体型、同一行左右各半横排的两个图标加名称技能行及角色简介，整体高度较前小幅收拢，不显示稀有度，D-224、D-228），保留种子输入框（留空自动生成）与确认按钮；初始池不足四个正权重不同角色时显示配置错误并禁止确认，不回退全角色。确认后创建 Run、三名池内队友与 16 队赛事并进入基地；Run 创建失败时保留选角页并显示错误。
- `flow` 赛程表入口：最终对阵展示已由 `meta` 基地的比赛子界面承担（D-173、D-197）；原 `scenes/flow/tournament_bracket.*` 保留但不再由流程路由。赛程表四列展示 16 强、8 强、4 强、决赛的全部签位与胜者，点击任意队伍可查看信息；按钮在赛事未结束时进入当前轮准备，结束后开始新赛事。玩家固定首位签位，15 个对手按每轮不放回、用尽后补齐的方式从预设队伍表抽取且界面不显示种子；同轮其他对局与玩家止步后的剩余对局随机决出胜者至冠军产生（D-213）。
- `flow` 比赛准备：三栏界面，顶栏主标题为“比赛准备”，下方小字只显示当前比赛阶段名与地图名；左右两栏上下拉长占更多界面高度；左栏只显示玩家与三名随机队友的头像和名字（已上场队员名字变灰，左栏宽度固定，D-210）；中间是进入准备时即挂载并冻结的真实球场，由相机等比收进中央区域（透视 3D 表现下由 `PitchView` 按球场尺寸与中央预览区域以正上方俯视自动取景，完整装下球场并略留边距；不显示独立的“球场预览”标题行，D-217），`MapPreview` 只作为透明交互层按真实重生点与当前相机投影显示可点击区、角色名和落点环（透视激活时沿地面圆采样生成真实投影轮廓，描边、拖放目标环、选中环与名字均按该轮廓绘制，点击/拖动命中以轮廓多边形为准并保留轮廓外保守容差；有 3D 单位时角色名改画在单位头顶血条上方，空位仍显示在重生点环上方，D-215；不直接控制相机，按 `Pitch.camera_view_changed` 及布局、视口与内容缩放变化重投影），地图上当前查看详情的角色带高亮环，把队友拖到我方前锋重生点即可上场，拖动场上我方前锋可在两个前锋位间换位或拖到空白处下场，玩家固定为门将；右侧显示选中球员（含对方）的名字、等级与经验条（敌方仅等级）、血量、速度、力量、两个技能行（每行方形技能图标加技能全称，已装备技能名称右侧显示等级 `lv.X`，不显示右键/Shift 栏位名）及排在末尾的角色简介；技能词条与简介由页面级浮动面板在悬浮技能行时显示，不显示常驻详情、点击切换或选中高亮（D-209）；不显示随机种子、上场状态文字与左右栏注释小字。拖动跟随 3D 预览中心对准鼠标、大小与球场取景下的角色同比例，悬停有效前锋位时球场内显示临时 3D 落点模型，落位后由真实球场 `PitchView` 当帧以与正式比赛相同的只读 3D 胶囊体显示并默认朝右（D-213、D-215）。
- `flow` 连续转场与暂停（D-172）：点击“开始比赛”锁定本轮阵容并禁止拖放，左右面板滑出、准备交互层与多余标签退出、比赛 HUD 进入，相机从正上方预览取景连续推近并转回正常比赛俯角与取景，与唯一一次开场倒计时协调播放（D-217）；正常比赛阶段按 Esc 先冻结完整模拟，再把相机拉远到赛前概览、左右 UI 以只读暂停模式滑入，按钮改为“继续比赛”；暂停中可点击队员查看详情但不能改阵，继续时侧栏滑出、相机回到正常取景、比赛 HUD 恢复，转场完成后直接解除暂停且不播放倒计时。透视视图下同一转场节奏由 `Pitch` 统一驱动透视相机导演，准备、比赛与暂停继续共用同一球场实例；`game_flow` 在应用或恢复比赛内容缩放后通知球场刷新投影映射。
- `flow` 对手种子传递（D-191）：进入准备阶段时由 `TournamentState.get_player_opponent()`/`get_player_opponent_seed()` 取得当前对手队伍与种子，创建常驻球场后调用 `Pitch.configure_opponent_seed()` 把种子交给 `match` 解析敌方 AI 能力修正；`flow` 自身不计算能力、属性或难度数值，也不把我方队友纳入赛事修正。敌方逐单位等级由 `Pitch` 与 `MatchPrepare` 直接读取 `RunState.tournament.get_current_enemy_level(unit_slot)`（D-224），不由 `flow` 传入；首轮额外 AI 削弱由 `Pitch` 按当前赛事轮次解析。签位内部种子只供 AI 能力与敌方技能波动使用，界面不显示也不决定自动晋级（D-213）。

## 1. 职责

`flow` 负责把界面串成一场接一场的比赛流程：

- 切换流程界面；
- 把界面挂到 `Main.UILayer`；
- 进入准备时把本轮唯一真实球场挂到 `Main.World`，贯穿准备、比赛与暂停，结算后回收；
- 隐藏核心框架外壳。

它**不**负责：比分、进球判定、比赛内状态机、角色数据、Run 数据或结算奖励。这些分别属于 `match` 与 `run`。

## 2. 流程

```
主界面（开始游戏）
  → 角色选择（确认）
  → 基地入口（训练场 / 升级 / 招募 / 比赛）
  → 按 Run 种子选地图 → 比赛准备（开始比赛）
  → 比赛
  → 结算（晋级/接受失败前往基地；夺冠“查看冠军总结”→ 冠军总结 → 前往基地；失败可“重新挑战”回基地重开本轮）
  → 基地入口（胜则在比赛子界面进入下一轮准备；止步或夺冠则开始新赛事并回到角色选择）
基地入口（训练场）→ 基础球场（只有玩家与球，无比分、无时间限制，进球自动归位，顶部操作教程）→ Esc 设置面板（可改键位）→ 返回基地 → 基地入口
```

- **主界面**：只有“开始游戏”按钮。
- **角色选择**：初始池随机三名候选的三栏角色卡，每张在 D-214 基础上继续整体放大并同步布局占位，三张卡统一宽高且整体高度较前小幅收拢，卡片最顶部显示纯白单行角色名，名字下方与淘汰招募卡相同显示等级与职业小字（正面 3D、按等级重算的属性、同一行左右各半横排的图标加名称技能行与角色简介，D-213、D-215、D-224、D-228）、随机种子输入框（留空自动生成）与“确认选择”按钮；确认时由流程层创建 `RunState`，生成玩家个体与三名按种子从初始池抽取的不同队友，初始化独立的地图与招募随机流，并创建 16 队赛事。
- **基地**：角色选择确认后创建 Run 与赛事并进入基地入口；入口提供“训练场”“升级”“招募”“比赛”四个入口。“训练场”直接进入基础球场（`standard`），不选人、不进入准备，只生成玩家本人与球；不计分、不加时、不结束比赛（隐藏计分与加时），也不写入 Run 经验与战绩，球门被击破后播完进球演出即自动把球与玩家复位并恢复操作；保留与正式比赛相同的我方成员列表（玩家头像、血条与技能），其下方居中显示简易操作教程（默认“WASD 移动，鼠标瞄准，左键 踢球，右键/Shift 释放技能，用球击破对方的球门得分”，随键位实时更新），按 Esc 打开设置面板（暂停球场，可改 8 个玩家输入动作的键盘/鼠标键位、切换无限冷却、恢复默认或关闭继续），点击右上角或面板内“返回基地”回到基地入口（D-225～D-227）。“升级”子界面（原训练）左侧为队伍全部队员头像与名字列表、左下角返回，中间为选中队员 3D 角色正面站立预览，右侧为队员详情、经验条与奖金升级入口，以及技能训练（技能栏与技能库拖拽装备/卸下/交换、学习新技能、按节点显示下级效果的强化技能，D-212）；招募子界面已接入淘汰队伍三选一（免费、每轮一次、排除已拥有，D-208）；比赛子界面为四轮对阵赛程表，点击任意队伍查看信息并标记当前轮对手，赛事未结束时按钮进入当前轮比赛准备，已止步或夺冠时按钮开始新赛事并回到角色选择（D-139、D-173、D-174、D-197）。详见 [docs/meta.md](meta.md) 第 0 节。
- **比赛准备**：每次进入准备前先按 Run 种子抽取当前场地图，对手由赛事当前轮对阵确定；准备界面顶栏只显示当前比赛阶段名与地图名（不显示随机种子与对手摘要），左栏只列出队员头像与名字，中栏是冻结的真实球场与透明交互层，按真实重生点与当前相机投影显示可点击区、名字与落点环并高亮当前查看详情的角色，把左侧队友拖到我方前锋重生点即可上场、拖动场上我方前锋可换位、拖到中央交互层空白处下场，玩家固定为门将且不可拖动，右栏预览选中的球员（含对方）的等级与经验条（敌方仅显示等级、无经验条），技能行显示 `lv.X` 等级且之后显示角色简介，不显示额外 3D 角色；拖动跟随 3D 预览对准鼠标并与球场取景同比例，悬停有效落点时球场内以临时 3D 单位显示落点，落位后立即由真实球场显示（D-213），底部为“开始比赛”按钮；中央底部不显示地图图例（D-210）。每次阵容修改成功后只同步刷新预览我方单位，不重建地形、不重置相机。
- **比赛**：进入准备时已把 `scenes/match/pitch.tscn` 挂到 `Main.World` 并在挂载前交给球场本轮 `RunState`、当前地图预设与当前对手队伍；球场按 `RunState.lineup` 的 3 个位置槽位生成我方预览单位（玩家固定在门将位，未分配的前锋位留空，已分配前锋由 AI 控制），并按本场预设队伍生成敌方、按预设构建地形（见 [docs/match.md](match.md) 3.3.2、3.10）。点击开始锁定阵容后，同一球场直接进入唯一一次开场倒计时与推近，不重新实例化；倒计时结束才恢复球、单位、AI 与玩家输入。任一方达到 3 分的进球先播完既有慢动作，随后由球场发出 `match_finished`（D-220），流程记账赛事胜负后切到结算。
- **暂停与继续**：仅正式比赛正常进行阶段响应 `ui_cancel`（Esc）；先冻结完整比赛模拟，再把镜头平滑拉远到赛前概览、左右赛前 UI 同步滑入为只读模式，按钮改为“继续比赛”。暂停可浏览队员详情，但不能拖动、换位、下场或修改 `RunState.lineup`；继续时侧栏滑出、镜头回到正常取景、比赛 HUD 恢复，转场完成后直接解除暂停，不额外播放倒计时。开场转场、开球倒计时、进球演出与已结束比赛不进入暂停。
- **结算**：显示本场赛事结果（晋级、止步或夺冠）、比分、实际 MVP，以及我方在左、对手在右的选手数据；双方姓名与破门、击球、对人伤害按列对齐，不显示玩家/队友/对手身份括号。每名队员的比赛过程经验与比赛结束经验合计、等级、经验条和当前经验数值按列对齐，经验条只钳制显示比例，真实经验与溢出保留规则不变（D-071、D-114、D-179、D-210）。奖励行直接显示“奖金+…”与“全队经验+…”，其中全队经验为本场全体队员过程经验与结束经验之和，不显示当前奖金、单独的全队总经验汇总或底部口径注释（D-173、D-210）；点击“前往基地”进入基地。夺冠时主动作按钮为“查看冠军总结”，进入独立冠军页面显示“我们是冠军！”与按为队员花费奖金排名的队员全局统计，再由“前往基地”进入基地；失败时主动作按钮为“接受失败”，另显示“重新挑战”按钮与补贴说明，重新挑战后回到基地并重开这一轮（D-222）。
- 每场进入准备时实例化一次全新球场，贯穿准备、比赛与暂停；结算时读取同一球场数据后回收，下一场再创建新球场，比分与球门生命值从零开始。

## 3. 场景与脚本

| 场景 | 脚本 | 说明 |
| --- | --- | --- |
| `scenes/flow/game_flow.tscn` | `scripts/flow/game_flow.gd` | 流程入口，`project.godot` 的主场景 |
| `scenes/flow/main_menu.tscn` | `scripts/flow/flow_screen.gd` | 主界面 |
| `scenes/flow/character_select.tscn` | `scripts/flow/character_select.gd` | 角色选择 |
| `scenes/flow/tournament_bracket.tscn` | `scripts/flow/tournament_bracket.gd` | 旧对阵表，保留但不再由流程路由（由基地比赛子界面替代） |
| `scenes/flow/match_prepare.tscn` | `scripts/flow/match_prepare.gd` | 比赛准备与只读暂停覆盖层 |
| `scenes/flow/match_result.tscn` | `scripts/flow/match_result.gd` | 结算：本场赛事结果、比分、左右双方球员数据、MVP、逐人经验条与数值、奖金及全队经验奖励行；失败时提供接受失败/重新挑战选项（D-222） |
| `scenes/flow/champion_summary.tscn` | `scripts/flow/champion_summary.gd` | 冠军总结页面：显示“我们是冠军！”与按花费奖金排名的全体队员全局统计（D-222） |
| `scenes/flow/training_ground.tscn` | `scripts/flow/training_ground.gd` | 训练场覆盖层：顶部操作教程、右上角“Esc 设置”与“返回基地”按钮、Esc 设置面板（改键位/无限冷却/恢复默认/返回基地/关闭）（D-225～D-227） |
| `scenes/meta/base.tscn` | `scripts/meta/base.gd` | 基地入口：顶栏、训练场/升级/招募/比赛入口与子界面切换（由流程挂载，见 [docs/meta.md](meta.md) 第 0 节） |
| `scenes/meta/training.tscn` | `scripts/meta/training.gd` | 升级子界面（原训练）：队员头像列表、3D 角色预览、队员详情、经验条/奖金升级与技能训练（D-212） |
| `scenes/meta/recruit.tscn` | `scripts/meta/recruit.gd` | 淘汰招募子界面：当前轮三选一、免费招募与空/已招募状态（D-208） |
| `scenes/meta/schedule.tscn` | `scripts/meta/schedule.gd` | 比赛子界面：赛程表、队伍信息与进入准备/开始新赛事 |

- `game_flow.tscn` 根节点为 `GameFlow`（`Node`）。`_ready()` 运行时实例化 `scenes/core/main.tscn`，挂到自身下，然后调用 `Main.set_shell_visible(false)`；核心场景不再直接作为主场景。
- 主界面以全屏 `Control` → `Background`（`ColorRect`）→ `Center`（`CenterContainer`）为底；结算在 `Background` 与 `Center` 之间增加 `Scroll`（`ScrollContainer`），内容仍位于 `Scroll/Center/Content`，内容短时居中、超过窗口时可滚动。`Button` 唯一名统一为 `%Button`。结算的 `Content` 下显示标题、`%TournamentLabel`（本场赛事结果与奖金/全队经验奖励行）、`%ScoreLabel`（比分）、`%MvpLabel`（金色高亮 MVP）、“选手数据”标题、`%StatsContainer`（左右两列，各自用 `GridContainer` 对齐姓名、破门、击球与对人伤害）、“角色经验”标题与 `%ExperienceContainer`（逐行 `GridContainer` 对齐姓名、本场经验、等级、`ProgressBar` 和当前经验数值）及“前往基地”按钮；不再保留 `%StatsLabel`、`%SummaryLabel`、总经验汇总和口径说明节点（D-210）。
- 基地（`scenes/meta/base.tscn`）由 `flow` 挂载到 `Main.UILayer`，内部切换训练、招募与比赛子界面；训练中央 3D 预览与开局/招募角色卡共用 `scripts/meta/character_preview.gd`，三栏候选卡由 `scripts/meta/character_choice_grid.gd` 构建，界面结构与交互见 [docs/meta.md](meta.md) 第 0 节。
- 旧对阵表为全屏 `Control` → `Background` + `Margin` → `Root`，含标题、`%StatusLabel`、`%Rounds`（四列 `PanelContainer`，由脚本按 `TournamentState` 的对阵数据构建）、图例与 `%Button`；每场用两行显示双方签位，金色为胜者、蓝色为玩家、`✓` 标记晋级者，涉及玩家的对局带蓝色边框。
- 角色选择场景现在只保留全屏根节点，背景、边距、标题、状态、候选滚动区、种子输入与确认按钮均由 `character_select.gd` 构建；不再使用旧 `%CharacterList`。候选卡由共享 `CharacterChoiceGrid` 生成，技能名与词条按 `skill_table.tres` 解析，技能/角色简介取自对应模板；初始池错误显示在状态行并禁用确认。
- 比赛准备与暂停覆盖层为全屏透明 `Control` → `Margin` → `Root` 的三栏布局：`Background` 隐藏、中央 `CenterPanel` 透明无底板；顶栏主标题 `Title`（“比赛准备”）下方小字行 `InfoRow` 只含 `%StageLabel`（当前比赛阶段名）与 `%MapLabel`（地图名）；左栏 `%MemberList` 只含头像与名字（队友行可拖动、玩家行不可拖动；`LeftPanel` 固定宽度并裁剪内容），中栏 `CenterContent` 直接为 `%MapPreview`（`scripts/flow/map_preview.gd`，`MapPreview`，透明交互层，可拖动并接收队友拖动），无独立的“球场预览”标题行与底部 `MapLegend`；右栏 `RightScroll` 内为 `NameRow`（`%DetailName`）、动态插入的 `CharacterPreview`、`ExperienceRow`（`%DetailLevel`、`%ExperienceBar`、`%ExperienceValue`）、`%DetailStats`、`%DetailSkills`（“技能”标题与 `%SkillIcons` 两个“方形图标 + 技能全称”技能行，悬浮时由页面级 `SkillTooltipPanel` 显示词条与简介，无常驻详情或选中高亮）以及末尾动态创建的角色简介区，底部 `%Button`；左右两栏上下拉长占更多界面高度；已移除 `%SeedLabel`、`%HintLabel`、`%DragHint`、`%TargetLabel`、`MapLegend` 与独立标题行 `MapTitle`。装饰容器不拦截鼠标，标签与底部栏通过透明度过渡保留布局占位，避免准备与暂停的中央区域尺寸变化。
- 准备覆盖层在进入比赛后不释放，而是保持非活动透明状态，供暂停时复用同一组面板、详情与按钮，避免重复叠加 UI、补间或信号回调；结算切屏时才释放。
- 流程界面同一时刻只保留一个；切屏时先从 `Main.UILayer` 移除旧界面再释放。
- 比赛根节点只挂到 `Main.World`；界面只挂到 `Main.UILayer`。同一场准备、比赛与暂停共用同一个 `Pitch` 实例。

## 4. 接口

- `flow_screen.gd`：`signal advanced`。`Button.pressed` 时发出，由 `game_flow.gd` 连接推进回调（主界面）。
- `match_result.gd`：`signal advanced`、`signal retry_requested` 与 `show_summary(entries: Array[Dictionary], player_stats: Array[Dictionary] = [], own_score: int = 0, enemy_score: int = 0, tournament_text: String = "", show_retry: bool = false, next_button_text: String = "前往基地")`；由流程层在比赛结束后传入 `Pitch.get_match_experience_summary()`、`get_match_player_stats()`、`get_match_score()` 与赛事结算文案，显示本场赛事结果、比分、高亮 MVP、左右双方按列对齐的破门/击球/对人伤害，以及每名队员的获得经验、等级、经验条与当前经验数值；不显示身份括号、单独的全场总经验或口径注释；失败时显示“接受失败”主动作与“重新挑战”按钮及补贴说明，夺冠时主动作文案为“查看冠军总结”（D-210、D-222）。
- `champion_summary.gd`：`signal advanced` 与 `show_summary(run: RunState)`；只读 `RunState.get_member_global_ranking()`，显示“我们是冠军！”、冠军队伍文案与全体队员全局统计表（排名、球员、等级、花费奖金、出场、胜场、破门、击球、对人伤害、MVP、累计经验），按花费奖金降序排列，按钮“前往基地”发出 `advanced`（D-222）。
- `character_select.gd`：`signal confirmed(player_character_id, seed_text)` 与 `show_error(message)`；从 `RunState` 的初始池检查和加权抽取接口取得三名候选，默认选中第一张卡；确认时发出所选角色 id 与去掉首尾空白的种子文本，Run 创建失败时由 `game_flow` 调用 `show_error()` 保留当前页面。
- `match_prepare.gd`：`signal advanced`、`signal start_transition_finished`、`signal pause_transition_finished`、`signal resume_transition_finished` 与 `show_run(run, map_preset, enemy_team, stage_text = "—", pitch = null)`；由流程层在挂载后调用，顶栏 `%StageLabel` 显示比赛阶段名、`%MapLabel` 显示地图名称，绑定真实球场并把双方角色名和我方槽位 id 交给 `%MapPreview`；左栏 `PrepareMemberRow` 只在准备阶段允许队友行拖动，拖动预览使用 `prepare_drag_avatar.gd` 的方形角色头像；收到 `%MapPreview.member_dropped(profile_id, from_slot, target_slot)` 后按来源与目标调用 `RunState.set_lineup_slot()` 或 `RunState.swap_lineup_slots()`，成功后调用 `Pitch.sync_preview_lineup()` 同步预览我方单位并刷新名字、槽位、地图选中高亮与右栏状态；失败或暂停只读模式不修改状态。提供 `play_match_start_transition()`、`enter_pause_mode()`、`finish_pause_transition()`、`play_resume_transition()` 管理左右面板滑出/滑入、标签与底部栏淡入淡出及只读锁；`MatchPrepare.panel_transition_duration` 控制这些 UI 过渡时长。左栏每行只保留头像与名字，名字放在独立裁剪框内并省略超长文本；`_update_member_lineup_styles()` 按 `RunState.lineup` 把已上场队员名字变灰。右栏每行技能由共享 `SkillRow` 构建，按预览球员的技能 id 从共享技能表解析并刷新；悬浮信号交给页面级 `SkillTooltipPanel` 显示名称、词条与简介，移出、切换预览或锁定侧栏时隐藏。`_show_preview()` 同时刷新只读 `CharacterPreview` 与末尾角色简介（空简介显示“暂无简介”），敌方预览按 `RunState.tournament.get_current_enemy_level(unit_slot)` 的该单位等级显示 Lv. 与对应属性（D-211、D-224），并调用 `_sync_map_selection()`，把当前预览角色（我方按 `RunState.lineup` 槽位、敌方按预览槽位、未上场或无选中传 -1）交给 `%MapPreview.set_preview_selection()` 高亮。
- `map_preview.gd`：`MapPreview` 是透明交互层，`bind_pitch(pitch)`、`set_mode(PREPARE / PAUSE_READONLY / DISABLED)`、`set_interaction_locked(locked)`、`set_roster_names(own_names, enemy_names, own_ids = [])`、`set_preview_selection(is_own, slot)`、`signal spawn_pressed(is_own, slot)` 与 `signal member_dropped(profile_id, from_slot, target_slot)`；不再绘制地形、墙体、球门或球，准备阶段按 `Pitch.get_spawn_marker_data()` 的真实重生点与当前相机投影绘制可点击区、角色名与绿色落点环，有单位时用 `Pitch` 提供的头顶血条上方锚点经 `Pitch.plane_and_height_to_viewport()` 投影把名字画在血量上面，空位仍按重生点轮廓顶边绘制（D-215），并为 `set_preview_selection` 指定的选中角色（`slot < 0` 清除）在落点环外绘制一圈高亮环，并随相机、窗口或布局变化同步刷新；实现 `_get_drag_data`、`_can_drop_data` 与 `_drop_data`：我方已上场前锋标记可拖动（门将位与敌方不可拖动），可从名单接收队友到前锋位，场上前锋拖到另一前锋位换位，拖到中央交互层内没有重生点标记的空白处时 `target_slot = -1` 表示下场。暂停只读模式不绘制固定重生点名字或拖放标记，只按 `Pitch.get_live_unit_marker_data()` 的真实单位当前位置响应点击预览，并按选中阵营与槽位在该单位位置绘制高亮环。
- `prepare_drag_avatar.gd`：`create(profile, scene_height_px)` 用透明外层居中跟随鼠标、内部 `CharacterPreview` 按球场当前取景下该体型的角色屏幕高度缩放并把角色本体中心对准鼠标，作为左栏行与地图前锋标记共用的拖动预览；不带说明文字（D-213）。
- `tournament_bracket.gd`（保留，不再由 `game_flow.gd` 路由）：`signal advanced` 与 `show_tournament(tournament: TournamentState)`；只读赛事数据并重建四列对阵，按钮发出 `advanced`，由 `game_flow.gd` 根据 `is_finished` 决定进入下一轮准备或开始新赛事。
- `base.gd`（`meta` 模块）：`signal start_match_requested`、`signal new_tournament_requested`、`signal training_ground_requested` 与 `show_run(run, character_table, skill_table)`，作为基地入口承载并切换子界面；`training.gd`（`signal back_requested`、`signal run_changed`）、`recruit.gd`（`signal back_requested`、`signal run_changed`，`show_run(run, character_table, skill_table)`）、`character_choice_grid.gd`（开局/招募共用候选卡）、`schedule.gd`（`signal back_requested`、`signal start_match_requested`、`signal new_tournament_requested`）与 `character_preview.gd`；只通过 `RunState` 接口读写，见 [docs/meta.md](meta.md) 第 0 节。`training_ground.gd`（`flow`，D-226、D-227）：`signal exit_requested`、`signal infinite_cooldown_changed(enabled: bool)`；`_input` 接管训练场 Esc（打开/关闭设置面板，面板打开时 `get_tree().paused = true`，改键中 Esc 取消捕获）；设置面板另含“无限冷却”开关（默认关），`game_flow` 将其转发给 `Pitch.set_training_ground_infinite_cooldown()`；改键写入运行时 `InputMap`（`player_move_up/down/left/right`、`player_strike`、`player_skill_1`、`player_skill_2`、`player_skill_cancel`），冲突时与另一动作交换旧键位，首次进入时保存的工程默认键位供“恢复默认”使用；顶部 `%TutorialLabel` 按当前键位生成操作教程；根节点、教程条与容器 `mouse_filter = IGNORE`。
- `game_flow.gd`：`_show_screen(scene, handler, signal_name)` 统一换屏；选角确认后解析种子、创建 `RunState` 并生成队伍，调用 `RunState.start_tournament(TEAM_TABLE, 玩家显示名)` 创建赛事后进入基地；`_show_base()` 实例化 `BASE_SCENE`（`scenes/meta/base.tscn`）挂到 `Main.UILayer` 并调用 `show_run(_run, CHARACTER_TABLE, SKILL_TABLE)`，连接 `start_match_requested` → `_show_match_prepare()`、`new_tournament_requested` → 清空当前 Run 并回到角色选择、`training_ground_requested` → `_show_training_ground()`；训练场阶段为 `FlowPhase.TRAINING_GROUND`，挂载球场前调用 `Pitch.configure_training_ground(_run)` 与 `Pitch.configure_map(MAP_TABLE.get_by_id(TRAINING_GROUND_MAP_ID))`（`standard`），挂载 `TRAINING_GROUND_SCENE` 覆盖层并连接 `exit_requested` 与 `infinite_cooldown_changed`（转发给 `Pitch.set_training_ground_infinite_cooldown()`），训练场阶段不处理 Esc（由覆盖层接管），点击“返回基地”时调用 `_leave_training_ground()` 回收球场并回到基地；每次进入准备前按 `RunState.map_pool_tag` 过滤地图池（空标签时用全部地图），再调用 `RunState.roll_next_map_index()` 抽图，当前对手由 `_run.tournament.get_player_opponent_team()` 取得；进入准备时调用 `Pitch.configure_run(run)`、`Pitch.configure_map(map_preset)`、`Pitch.configure_opponent_team(team)` 与 `Pitch.configure_match_preview(true)`，把球场设为 `PROCESS_MODE_PAUSABLE` 后挂到 `Main.World`；进入准备时即调用 `_apply_match_content_scale()` 把窗口内容缩放设为 `canvas_items` + `keep`、基准为项目视口尺寸，使预览、比赛与 HUD 等比放大、比例不符时留边，离开比赛进入结算时由 `_restore_match_content_scale()` 还原（训练场同样先应用、离开时还原）；流程阶段机锁定开始/继续与 Esc 重复触发，仅正常比赛阶段 Esc 暂停、暂停中 Esc 继续，训练场阶段 Esc 由训练场覆盖层打开/关闭设置面板；`Pitch.pause_camera_transition_duration` 控制暂停拉远与继续回镜的相机过渡时长；不提供 Autoload/全局单例。
- 种子解析：留空用 `randi()` 生成；整数文本直接使用；其他文本按哈希固定映射为整数。
- 比赛结束：连接 `Pitch.match_finished`；结束条件由 `Pitch.score_to_win` 决定（当前为 3 分），该信号在终局进球的慢动作结束后才发出（D-220）。流程在释放球场前读取 `Pitch.get_match_experience_summary()`、`Pitch.get_match_player_stats()` 与 `Pitch.get_match_score()`，再调用 `RunState.record_tournament_result(我方分, 对手分, 当前轮次, 本场选手数据)` 记录一次赛事结果并把结算文案交给结算界面（该调用同时按 D-173 发放并记录本场奖金、按 D-222 累计队员全局统计，流程在文案后追加“奖金+…，全队经验+…”奖励行；全队经验按经验摘要中每名队员的过程经验与本次结束经验求和，不改变 Run 的发放规则）；开赛时记录 `_current_round_index`，重复的旧比赛回调不再推进下一轮。结算后按 `TournamentState.is_player_champion()` 与 `RunState.can_retry_failed_round()` 决定主动作：夺冠时先进入冠军总结页面再到基地，失败时提供“接受失败”与“重新挑战”，重新挑战调用 `RunState.retry_failed_round()` 后回到基地重开本轮（D-222）。
- 流程持有 `RunState` 引用；经验与等级由比赛写回 Run，赛事晋级/终局写入 `RunState.tournament`；结算界面展示本场赛事结果、比分、左右双方球员数据、MVP、逐人经验条与奖励行；金币与训练已由 `run` 实现并在基地升级子界面（原训练）使用（D-173、D-174、D-175、D-197），淘汰招募已按 D-208 接入，基地训练场按 D-225～D-227 接入；战术、战绩与存档仍未实现。

## 5. 边界与未实现

- 队伍已进入比赛：球场按 `RunState.lineup` 的 3 个位置槽位生成我方单位，玩家固定在门将位并接受键鼠输入，未分配的前锋位留空；已分配的前锋与敌方按本场预设队伍生成并由基础 AI 控制。
- 首版赛事已接入完整淘汰流程，结算界面展示赛事结果、比分、球员数据、MVP、本场经验与本场奖金；完整比赛状态机仍未实现。
- 没有存档或场景持久化；Run 数据（含金币、队伍与训练结果）只存在于本次运行。
- 没有返回/退出：核心外壳隐藏后 `ui_cancel` 归玩法；正式比赛正常进行阶段用 `ui_cancel` 暂停/继续，开场转场、开球倒计时、进球演出与已结束比赛不响应暂停；训练场阶段用 `ui_cancel` 打开/关闭设置面板（此时游戏暂停），用“返回基地”按钮回到基地入口（D-225、D-226）。
- 比赛内完整状态机（`KICKOFF`/`PLAYING`/`GOAL`）仍未实现；当前由重新开球与结束判定承担，流程暂停使用场景树冻结而非比赛状态机，见 [docs/match.md](match.md) 第 3.8、4、9 节。
- 准备界面中央是冻结的真实球场与透明交互层，不绘制独立略缩图；准备与暂停中的球员详情、拖动规则与只读限制见第 8 节。

## 6. 地图选择与准备显示（已实现）

- 已确认（D-041、D-042）：每场重新选图；地图由 Run 种子决定；地图在进入准备阶段前确定，准备阶段显示地图名称。
- 流程实现：`game_flow._show_match_prepare()` 按当前赛事轮次 `_run.tournament.current_round` 调用 `RunState.roll_next_round_map(MAP_POOL_TABLE, MAP_TABLE, 轮次)`，从该轮对应地图池（`pool_1`～`pool_4`）按成员与权重抽取；轮次没有对应池时用 `MAP_TABLE.get_maps_by_tag(_run.map_pool_tag)` 过滤候选地图，再调用 `RunState.roll_next_map_index(候选数量)` 抽取地图；把 `_current_map` 暂存在流程层；随后创建并挂载真实 `Pitch`，通过 `Pitch.configure_map(_current_map)` 把同一预设交给球场；准备界面通过 `show_run(..., pitch)` 绑定同一球场并把中央区域交给相机取景；`_start_match()` 不再创建或重新配置球场。
- 地图池：比赛每轮使用固定对应地图池（第一轮 `pool_1` 一级地图池、第二轮 `pool_2` 二级地图池、第三轮 `pool_3` 三级地图池、第四轮 `pool_4` 四级地图池，D-218），只从对应池按条目权重抽取；轮次没有对应池时 `RunState.map_pool_tag` 非空则只从对应标签的候选地图抽取，都为空时退回全部地图；指定池或标签但候选为空时报错，不跨池抽取。地图标签系统保留。
- 随机流实现：`RunState` 持有独立地图随机流，在 `start_new_run()` 中由 `run_seed` 派生；每次进入准备阶段推进一次，不消耗队伍生成流。角色选择后首次进入准备、每轮结算后经对阵表进入下一轮准备都会选图；对阵表本身不选图。
- 地图预设来源：`game_flow.gd` 预加载 `scenes/match/map_table.tres` 与 `scenes/match/map_pool_table.tres`，分别读取地图表、标签池与轮次地图池；流程不自行使用全局随机。
- 界面实现：`match_prepare.tscn` 顶栏 `InfoRow` 由 `%StageLabel`（当前比赛阶段名，由 `show_run(..., stage_text, pitch)` 传入）与 `%MapLabel`（地图名称）组成；中央直接显示常驻真实球场（地图、墙/屏障/弹力墙、球门、球与单位均来自同一 `Pitch`），无独立标题行，`%MapPreview` 仅按真实重生点与当前相机投影绘制可点击区、名字与落点环，并高亮当前查看详情的角色。
- 当前限制：连续两张相同地图允许；准备阶段球场冻结，不推进比赛时间、AI 或单位物理。

## 7. 对手队伍选择与准备显示（已实现）

- 已确认（D-139，经 D-213 局部修订）：首版赛事的对手由 16 队淘汰赛对阵表决定，不在每场准备前随机抽取；15 个对手席位按每轮不放回、用尽后补齐的方式从预设队伍表分配（候选足够时不重复，不足时同一轮次内不重复），界面不显示种子编号（D-213、D-214）。D-053 中“预设队伍由固定的一组角色按重生点槽位组成”的部分继续有效。
- 流程实现：`game_flow._show_match_prepare()` 调用 `_run.tournament.get_player_opponent_team()` 取得当前轮对手并暂存在 `_current_enemy_team`，同时用 `get_player_opponent_seed()` 取值后在创建球场时经 `Pitch.configure_opponent_seed()` 交给 `match`（D-191）；创建真实球场时调用 `Pitch.configure_opponent_team(_current_enemy_team)` 交给球场；流程层通过 `_current_stage_name()` 取当前轮次名交给准备界面 `%StageLabel`（不再显示种子编号、队伍名与成员角色名的对手摘要），并在真实球场重生点与右栏预览中使用该队伍。赛事对阵与推进见第 9 节。
- 数据来源：`game_flow.gd` 预加载 `scenes/match/team_table.tres`；角色名由 `character_table.tres` 按 id 解析；流程不自行使用全局随机。
- 界面实现：准备阶段在真实球场的敌方 3 个重生点上方显示角色名并可点击查看详情，敌方单位只读且不能拖动；敌方角色名只显示在球场与右栏详情中（移除 `%EnemyLabel` 对手摘要）。
- 当前限制：候选队伍不足 15 支时，同一预设队伍可在后续补齐轮次重复出现；界面不显示种子编号（D-213、D-214）；预设队伍中的角色顺序即敌方门将与两名前锋的槽位顺序。

## 8. 上场队员选择与队员详情（已实现）

- 已确认（D-068、D-069、D-089、D-090、D-172）：准备阶段左栏只显示队员头像与名字，中栏为真实球场预览与透明交互层，右栏预览选中的球员（含对方）；取消“上场”确认按钮，左侧队友行与球场上的我方前锋标记都可拖动到前锋位，玩家固定为门将，不可拖动；D-172 只把“独立略缩图”改为真实球场预览，交互规则保留。
- 准备界面摘要与文案：顶栏主标题为“比赛准备”，下方小字只显示当前比赛阶段名与地图名，不显示随机种子与对手摘要；左栏底部与右栏底部的注释小字已移除，不显示黄色上场状态文字 `%TargetLabel`。
- 数据：`RunState.lineup` 保存 3 个位置的队员 profile id，位置顺序由 `RunState.POSITION_NAMES` 定义为门将、前锋（上）、前锋（下），与球场我方 3 个重生点槽位一致；新 Run 时 `start_new_run()` 把玩家写入门将位并留空两个前锋位。
- 继承：`lineup` 属于整轮 Run，比赛结束与切换界面不重置，因此下一次准备阶段自动回显上一场的选人；新开 Run 时恢复为“玩家门将 + 空前锋位”。
- 左栏：`%MemberList` 用按钮行列出 `run.roster`（开局为玩家 + 三名随机队友，招募后包含新成员），每行只有方形头像（按角色 ID 显示贴图，无贴图时首字占位；玩家绿色、队友蓝色）与角色名，不再显示技能图标；头像贴图层复用 `PixelArtTextureRect`，每个源像素完整对应一个球场低分辨率像素，不压缩、不重采样，队员按钮行高与必要的左栏最小宽度随头像适配（D-210）。名字位于独立裁剪框，超长时省略显示；左栏 `LeftPanel` 不随角色名字长短伸缩，只在完整显示像素头像需要时扩展最小宽度（D-141 的名字宽度规则不变，D-210 移除左栏技能图标）。已在 `RunState.lineup` 中的队员名字变灰，未上场保持默认色；上场、换位、下场后刷新名字颜色（D-141）。点击切换右栏预览。玩家行不可拖动；队友行可拖动，拖动时显示中心对准鼠标、与球场取景同比例、默认朝右的 3D 角色预览，不显示说明文字（D-213）。
- 中间：`%MapPreview` 不再绘制地形，而是按真实 `Pitch` 的 6 个重生点与当前相机投影计算可点击区；准备阶段在重生点上方显示当前角色名（空位显示“空”），有 3D 单位时名字显示在单位头顶血条上方（`Pitch.get_spawn_marker_data()` 提供血条上方名字锚点），点击重生点切换预览，其中点击我方门将位预览玩家本人；当前右栏查看详情（即选中的球员）在地图上带一圈高亮环：准备阶段按重生点槽位绘制，暂停只读阶段按真实单位位置绘制，我方未上场队员、敌方不可预览或无选中时不显示；`MapPreview` 通过 `spawn_pressed(is_own, slot)` 通知界面。透视 3D 表现下标记仍按当前透视相机投影定位，命中半径改为沿两个透视方向投影近似并保留最小命中半径；准备阶段 `Pitch` 把中央预览区域与正俯视目标角同步给 `PitchView.set_fit_view_area()` 自动取景，开赛或离开预览时恢复正常比赛俯角并清除预览区域（D-217）。球场上的我方前锋标记可拖动，拖动时同样显示中心对准鼠标、与球场同比例的朝右 3D 角色；拖动悬停在有效我方前锋位时画绿色落点环，并在球场内以临时真实 3D 单位显示该位置落点预览（`Pitch.show_preview_drop_ghost()`，覆盖并暂时隐藏该槽原单位，不写 `RunState`），离开有效目标、拖放结束或切换模式后立即清除；释放后通过 `member_dropped(profile_id, from_slot, target_slot)` 通知界面，`sync_preview_lineup()` 立即同步 3D 表现使落位角色当帧以与正式比赛相同的只读 3D 胶囊体显示在球场，不等开赛；准备阶段全部单位默认朝右（`PitchView` 按 `Unit.facing` 旋转单位视觉根节点）；暂停只读不显示落点模型（D-213、D-215）。拖动来源仅限非空的我方前锋标记，门将位与敌方标记不可拖动；门将位与敌方标记不是有效落点，空的前锋位仍可接受拖入。暂停只读模式不绘制固定重生点的名字与拖放标记，只按真实单位当前位置响应点击预览与高亮。
- 右栏：`%DetailName` 显示名字，名字右侧以小字显示职业 `tag`（为空时隐藏）；名字与 `ExperienceRow` 之间不再插入 3D 角色预览（D-212 修正 D-210 的位置）。`ExperienceRow` 同行显示 `%DetailLevel`、`%ExperienceBar` 与 `%ExperienceValue`（仅我方队员显示经验条与经验数值，敌方只显示等级、无经验条，D-090）。`%DetailStats` 显示血量、速度、力量；`%DetailSkills` 只显示“技能”标题与 `%SkillIcons` 内两个共享 `SkillRow`。每个技能行由方形技能图标（优先显示技能贴图，无贴图时使用技能底色加技能名首字）与技能全称标签组成，已装备技能名称右侧显示实际等级 `lv.X`（`SkillRow.set_skill_level()`，X 为 1～5；敌方预览的技能等级按与球场生成相同的确定性波动计算），一行一个技能，不显示右键/Shift 字样；空栏位显示“未装备技能”且不显示等级（D-209、D-213）。技能区之后是末尾“角色简介”，正文取自当前角色模板，空简介显示“暂无简介”，我方与敌方预览均显示（D-210）。悬浮技能行的图标、名称或整行时，由挂在准备页面根节点的 `SkillTooltipPanel` 显示技能名、词条与简介（`Skill.name`、`get_tags_text()`、`description`；空词条显示“无”，空简介显示“暂无简介”），移出后隐藏；浮层跟随鼠标并限制在页面边界内，不被 `%RightScroll` 裁剪，暂停冻结时仍可更新。不再点击切换技能、默认选中第一项或显示选中高亮，也不再显示常驻技能详情；场景中的旧 `%SkillTooltip` 节点运行时隐藏，不再作为展示来源。切换预览球员、刷新技能或锁定侧栏时隐藏浮层；左栏不再有技能图标，队员行的点击、拖动与换位规则不变；对方角色按本场预设队伍槽位从角色模板表读取；除名字旁的职业小字外，不再显示身份、位置、击打冷却、体型与右栏注释小字。
- 右栏布局：详情内容放在纵向滚动容器 `%RightScroll` 内，已移除 `%TargetLabel` 及其黄色上场状态文字（玩家“门将（固定）”、队友前锋上/前锋下/未上场、对方“仅预览”均不再显示）；右栏内容高度变化不再撑大整屏三栏与顶/底栏。
- 上场、换位与下场：从左侧把未上场队友拖到我方前锋位后调用 `RunState.set_lineup_slot()` 写入；把已上场队友（从左侧行或球场标记开始拖）拖到另一前锋位时调用 `RunState.swap_lineup_slots()` 交换两人，目标位为空时即移动到该位；从球场标记拖到没有重生点标记的空白处时调用 `set_lineup_slot(原前锋位, &"")` 下场；从左侧把未上场队友拖到已有前锋位仍替换该位置队员。成功后调用 `Pitch.sync_preview_lineup()` 刷新预览我方单位并立即同步 3D 表现，使落位角色当帧显示在球场（玩家仍固定门将、空位不生成、敌方只读，不重建地形或重置相机，D-213），并刷新名字、槽位、地图选中高亮与右栏状态；失败拖放不改变 Run 或场上单位。对方球员只能预览，玩家不能拖动；暂停只读模式不能拖动、换位或下场。
- 开赛：点击开始后锁定 `RunState.lineup` 与拖放；正式比赛经验起始快照、本场统计与初始化在此时确定。球场按锁定阵容逐位置生成我方单位，空前锋位不生成；玩家固定在门将位由 `Player` 场景生成并接受键鼠输入，两个前锋位的队友由 `Unit` 场景生成并交给 AI；倒计时结束前保持冻结；开赛后由 `Unit` 状态条通道在头顶血条上方继续显示角色名，暂停时保留，准备阶段不与 `MapPreview` 重复绘制（D-217）。
- 地图仍由流程层在进入准备前按 Run 种子选出并原样交给球场。

## 9. 16 队淘汰赛与对阵表（已实现）

- 赛事数据：`scripts/run/tournament_state.gd` 的 `TournamentState` 由 `RunState.tournament` 持有，保存 16 个签位、四轮对局、当前轮次、玩家止步/夺冠与冠军；`start(team_table, player_label, rng_seed)` 用预设队伍表建立整张对阵表，玩家固定在首位签位，其余 15 席按每轮不放回、用尽后补齐的方式从预设队伍表抽取，随机流种子由 `RunState.start_tournament()` 从 `run_seed` 派生（D-213）；签位保留内部 `BRACKET_SEED_ORDER` 种子序号只供 AI 能力与敌方技能波动，不显示也不决定晋级。
- 流程：选角确认后先 `RunState.start_new_run()` 再 `start_tournament()`（玩家队名为“玩家所选角色名 + 队”），成功后进入基地（赛程表展示整张对阵）；在基地赛程表点击“进入X准备”才抽取本轮地图并进入准备；比赛结束后 `RunState.record_tournament_result(own_score, enemy_score, round_index)` 只接受当前轮次的第一次结算并发放本场奖金（D-173），同轮其他对局由赛事随机流随机决出胜者（D-213）；结算“前往基地”回到基地。
- 晋级与终局：玩家胜则进入下一轮，输即止步；止步时其余对局继续随机结算至冠军产生；赢下决赛即夺冠。止步或夺冠后，基地赛程表的“开始新赛事”由 `game_flow` 清空当前 Run 引用并回到角色选择，确认后创建新 Run 与新赛事。
- 路径：各轮对手不再固定为特定种子队伍，由随机签表与随机晋级产生；玩家对手的签位内部种子序号仍经 `Pitch.configure_opponent_seed()` 交给 `match`，作为敌方 AI 能力分层来源（D-191、D-213）。赛程表四列对局之间用折线画出晋级路线（D-213）。
- 未实现：战术与赛事存档；淘汰招募已按 D-208 接入，其余对局没有独立比赛模拟或比分，只随机判定胜者。

## 10. 透视 3D 准备与转场适配（相机导演与流程适配已实现，其余设计态）

> 设计态，未实现；正式依据为 D-180～D-184，初始透视相机与映射参数已由 D-185 确认，区域取景与转场参数待确认。本节只记录流程层在 3D 表现迁移中的适配边界，不改第 0 节“当前实现”。**已落地部分（D-186）**：透视相机导演与准备、开赛、暂停、继续的流程适配已按用户要求实现，现状见第 0 节与 [match.md](match.md) 第 0 节；14.4 剩余候选参数与跟随平滑仍为设计态，且未做窗口人工验证。

- **流程界面保持 2D**：主界面、选角、基地、准备面板与结算界面继续使用 `UILayer` 下的 2D Control/CanvasLayer 界面；3D 只出现在球场表现层。
- **准备页真实球场取景**：进入准备后仍由 `Pitch` 挂载逻辑球场并开启预览模式（`configure_match_preview(true)`、`set_preview_view_area(area)`）；透视下由 `Pitch` 内部的 `Camera3D` 对整片场地取景，准备面板覆盖层位置不变（`Pitch` 持有默认关闭的透视相机执行层；按球场尺寸与预览目标区域自动取景与透视相机导演已实现，见 [match.md](match.md) 第 0 节；准备、开赛、暂停与继续共用同一 `Pitch` 与同一 `Camera3D`，保留阵容锁定规则且继续不重播倒计时）。自动取景内缩使用已实现的 `PitchView` 导出 `view_fit_margin_ratio`；其余区域取景与转场候选参数（如 `overview_view_distance`、`area_framing_margin`）见 [match.md](match.md) 第 14.4 节，仍待确认。
- **MapPreview 点击与拖放**：`scripts/flow/map_preview.gd` 的出生点/队员标记投影由 `world_to_viewport()` 改为“逻辑平面坐标 → 屏幕投影”的桥接查询；屏幕点击/拖放由“屏幕坐标 → 射线与逻辑平面求交”换算为逻辑坐标后再发 `spawn_pressed` / `member_dropped`，不把 3D 相机或节点引用暴露给流程层（现状：`MapPreview` 在本地 UI 坐标按真实投影轮廓绘制描边/拖放目标环/选中环/名字，并以投影轮廓多边形判定点击与拖动命中、轮廓外采用保守容差；拖放判定规则与回调未改，不暴露 3D 相机；射线求交换算尚未作为主路径，见第 0 节）。
- **暂停只读与转场**：暂停只读 UI（`_live_unit_markers()`）与 D-172 连续转场（准备/暂停概览 ↔ 比赛取景、`play_pause_camera_transition`）仍由 `Pitch` 统一驱动；透视下由 `Pitch` 把逻辑焦点、取景区域、推近、拉远与震动转换为 `PitchView` 局部导演状态，保留原触发时机、时长与缓动，暂停只读、继续不新增倒计时，流程层调用时机与所有权不变（现状：已按透视导演实现，D-186）。
- **缩放与视口**：项目全局启用 `canvas_items` + `expand` 连续缩放（D-198）：只拉宽/拉高时 UI 与字号大小不变、按锚点重排并扩展可见范围，整体放大时 UI、文字与像素颗粒一起连续放大，窗口小于基准时等比缩小；`game_flow` 启动时显式应用同一 `canvas_items + expand` 作为兜底，`_apply_match_content_scale()` 与还原沿用同一规则。透视球场由 `PitchView` 内部低分辨率 `SubViewport` 渲染并以最近邻铺满 UI 可见区域（D-194），低分辨率像素保持固定逻辑大小，只拉宽/拉高时增加像素数而非放大颗粒；全窗口比赛取景以窗口中居中的最大基准比例视场为构图与自动取景基准（D-199），视场外窗口区域继续渲染同一 3D 场景的周边背景（由 `PitchView` 外围背景地面与环境底色占位填充，导出 `background_color`，D-200），流程/观察指定取景子区域时仍按子区域取景；`game_flow` 在内容缩放应用/恢复后通知 `Pitch` 刷新投影映射，同步更新低分辨率渲染尺寸与 UI↔渲染视口换算，窗口尺寸、UI 缩放与 `MapPreview` 预览区域变化都会自动刷新投影，准备/暂停取景区域由 `PitchProjection` 换算到渲染视口坐标。
- **生命周期**：比赛结束 `queue_free()` 时 3D 表现子树随 `Pitch` 一并释放；切换准备/结算/回基地不残留 3D 节点或相机。
