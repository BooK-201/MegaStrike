# MegaStrike — 项目索引（路由表）

> 本文件只做**路由**：项目有什么、细节在哪。开工只读本文件，再按任务窄读 `docs/` 里相关的小节，**不要整读** `docs/`。
> 协作规矩见 [project_rules.md](project_rules.md)（冲突时以规矩为准）；代理操作摘要见 [AGENTS.md](AGENTS.md)（会话首次请求自动加载）。
> **当前阶段以文本框架为主**：默认只写设计文本；已有 `core`、`flow` 与 `match` 的部分实现（明细见第 1 节），其余模块未实现。索引的「现状」与「设计态」严格分开。
> **草案与正式版**：`docs/game_framework.md` 与各模块文档是草案；机制以 [docs/design_decisions.md](docs/design_decisions.md) 的 `CONFIRMED` 决策为准，冲突时正式版优先。

## 0. 怎么读

1. 完整读本文件（唯一允许整读的入口），确认现状、目录与路由。
2. 读 [docs/design_decisions.md](docs/design_decisions.md) 的当前决策表，只取与任务相关的 `CONFIRMED` 行；触及第 2 节未决项先停。
3. 按任务到 `docs/<模块>.md` 先 `grep` 小节标题/关键词，再 `read` 命中行前后 20–40 行与父标题；文档头部的状态/效力说明可按需一并读；**不整读模块文档**。
4. 需要边界/中断/文档同步规则时按小节读 [project_rules.md](project_rules.md)；需要总体设计时按小节读 [docs/game_framework.md](docs/game_framework.md)。
5. [docs/history.md](docs/history.md) 只在回溯或排错时读，实现任务开工不读；需要时只读尾部或 `grep` 命中段。
6. 除本文件外，单任务文档读取累计默认不超过 200 行；超过时先说明原因。
7. 本文件与实际结构对不上时停下问，不要猜；正式版与草案冲突时以正式版为准。

## 1. 当前状态

> 本节是全项目唯一的现状/已实现清单；其他文档只链接本节，不复述。

- 引擎：Godot 4.7.2.stable
- 阶段：**文本框架为主 + 按授权实现**。游戏方向已确认，机制细则仍在讨论；`run` 已有部分实现，`meta` 未实现，`core`、`flow`、`match` 已有部分实现，明细见下。
- 游戏方向【已确认】：**肉鸽弹球（踢球）游戏**。玩家是教练兼守门员，培养球员，与队友、对手一起踢球。
- 核心循环【已确认】：比赛获得奖励 → 招募、训练升级球员 → 布置战术 → 比赛。
- 已实现（逐项）：
  - `core` 框架外壳：`World`/`UILayer` 挂载点、外壳显隐与退出。
  - `flow` 流程骨架：主界面 → 角色选择 → 比赛准备 → 比赛 → 结算 → 下一场准备（`scenes/flow/`）。
  - `flow` 角色选择：种子输入框（留空自动生成）、角色列表（只能选 Alex）、确认后进入比赛准备。
  - `flow` 比赛准备：显示本轮随机种子、当前地图名称与队伍（玩家 + 两名队友）。
  - `run` 数据（部分）：`RunState` 持有随机种子、队伍与独立地图随机流，`UnitProfile` 保存个体快照；选角确认时由 `RunState` 生成玩家个体，再按种子随机抽取 2 名队友；每场准备前由流程层用地图随机流抽取地图索引。
  - `match` 基础球场 `scenes/match/pitch.tscn`：以世界原点为中心、居中的 `Camera2D`、`CanvasLayer` 计分板、左侧我方成员列表与屏幕中央开球倒计时、进球后回位、任一方先到 3 分时结束并发出 `match_finished`；场地尺寸、外围墙、球门与重生点由当前地图预设决定。
  - `match` 开球倒计时：每场开场与进球回位完成后，屏幕中央显示 3→2→1（`UILayer/Countdown`，白色大字加黑色描边）；倒计时结束前球与角色冻结、玩家不能移动；每档时长由 `Pitch.countdown_step` 控制。
  - `match` 开场镜头：仅每场开场倒计时期间，`Camera2D.zoom` 由 `Pitch.intro_zoom_start` 平滑过渡到正常取景（由远到近）；进球后的开球不触发。
  - `match` 进球演出：球门每次被球击中触发镜头震动；击破球门的那一下球不反弹，球门暂时关闭碰撞、不再阻挡球；随后进入 1.5 秒逐渐变慢的慢动作，期间球与场内所有物体按缩放时间继续运动、镜头推近被击破球门；慢动作不影响计时，结束后在复位阶段同时完成球与角色回位和镜头回位，再进入开球倒计时；终局进球按先到 3 分规则直接结束。
  - `match` 双方重生点：我方 3 个（中间靠己方球门生成玩家，上/下前场生成准备阶段的队友）、敌方 3 个（与我方镜像、各自随机生成 1 名单位）；单位在运行时由重生点生成，敌方用红色占位区分。
  - 球 `scenes/match/ball.tscn`：纯白圆形（尺寸见 D-035）、固定减速、撞墙/球门完全反弹、`redirect()`/`respawn()`。
  - 球重生点 `scenes/match/ball_spawn.tscn`：球场正中心，图案与球一致；运行时生成球并作为球的重生点。
  - 球员模板 `scenes/match/unit.tscn`：20×20 圆形、八方向移动、攻击力与击球初速成正比（基准见 D-029）、体型倍率（见 D-035）与按体型换算的攻击范围（已绘制）、攻击范围与球重合时击打踢球（攻击时闪白并按冷却时长渐变恢复，见 D-037）、击打冷却、生命值（基础值见 D-022）与头顶血条（我方队员蓝、敌方红、玩家绿）。
  - 玩家 `scenes/match/player.tscn`：继承 `Unit`，WASD/方向键移动、鼠标左键朝鼠标方向击打，头顶血条为绿色。
  - `match` 左侧我方成员列表：`UILayer/TeamList` 自上而下显示玩家与准备阶段队友；每行左侧纯色方形头像占位，右侧上方名字、下方血条，随单位生命值刷新。
  - 角色模板库 `scenes/match/character_table.tres`：`CharacterTable` 持有 `CharacterTemplate` 行，记录角色 `id`/`name`/`tag` 与可调数值；已实现按 `id` 查表与校验，已被选角界面与敌方重生点引用。
  - 球门 `scenes/match/goal.tscn`：左右各一，1×5 格封闭矩形占位，生命值归零触发得分。
  - `match` 地图预设：`MapPreset`（`scripts/match/map_preset.gd`）自带 `width_cells`、`height_cells` 与内部墙/屏障/四向斜面墙格；共享 `scenes/match/map_table.tres` 与 `scenes/match/maps/` 下的 5 张独立预设（标准球场、中央石墙、屏障走廊、紧凑球场、开阔球场）。每张地图的尺寸与障碍布局一起定义，不做尺寸与布局的排列组合。
  - `match` 地图编辑工具（作者用）：`scenes/match/map_editor.tscn`（`scripts/match/map_editor.gd`）单独运行后从地图表选择地图，用鼠标笔刷修改内部墙/屏障/四向斜面墙格、擦除，并可修改宽高后应用；保存写回所选地图的 `.tres`。工具不参与比赛加载。
  - `match` 地形层：`MapTerrain` 运行时按预设尺寸生成外围墙环、内部墙、斜面墙与屏障的可见形状和碰撞；墙与斜面墙在碰撞层 1 同时阻挡球员与球，屏障在碰撞层 4 只阻挡球；球碰撞掩码为 9。斜面墙只生成格内三角形的碰撞，AI 按三角形几何查询其可走/可通性。`Pitch` 会同步重算内部场地、球门与六个重生点位置，并清空/隐藏场景里的旧固定外墙层；`Pitch.configure_map()` 接收当前预设，直接打开球场时使用调试默认地图。
  - `match` 地图选图：每场进入准备阶段前，`flow` 通过 `RunState` 的独立地图随机流抽取地图；准备界面显示地图名称，开始比赛时把同一预设交给球场。
  - `match` 地形寻路与踢球：`TerrainMap` 按当前预设尺寸提供球员可走层与球可通层查询；AI 用 `AStarGrid2D` 绕整格墙寻路，含斜面的地图使用细分导航网格，踢球候选按含斜面几何的球路线过滤，拦截预测按内部墙/屏障近似并处理斜面边法线。
- 当前没有完整比赛状态机（`KICKOFF`/`PLAYING`/`GOAL`）与结算数据；结算界面只是流程占位。
- 球员目前只有生命值接口、血条与成员列表显示，尚无扣血来源、生命值归零规则与球员离场机制。
- 玩家已可直接操控；队友与敌方由重生点生成并由 AI 控制；球与球员按 D-030 不做实体碰撞，触球只靠攻击范围内的击打。
- 队伍已进入比赛：球场按重生点生成玩家本人、准备阶段的 2 名队友与 3 名随机敌方单位。
- `match` 基础 AI 已实现：非玩家单位按重生点槽位挂接门将/前锋职责；`AiController` 读取 `WorldView` 输出 `AiIntent`，`Pitch` 施加意图并管理冻结/重置生命周期（见 `docs/match.md` 7.11）。
- AI 行为：`TeamAI` 在各队前锋中选择主追球者；主追球者预测球路并追球，副前锋按前插接应、抢二点/抢点、回收保护三种职责选位，门将按球距与威胁动态选择前压或回收，并封住球门到球的连线、预判射门退到门线拦截点；短距离可接到的球会主动出击接球。
- AI 反应：球被踢中时记录球事件；各队 AI 按自己的反应延迟加确定性错开量响应新球路，反应期间沿用上一帧移动方向且不重新选位或击打；踢球者与其他人一样只走普通反应延迟。
- AI 踢球方向：进入攻击范围后按局面在射门、传球、边路空当（解围/推进）与强突（朝对手所在方向推进/射门，利用对方冷却或失误）间评分选择；射门评分随靠近对方球门而提高，前锋更倾向在门前起脚；守门员不选择射门候选，但其传球/解围方向可直指对方球门（D-039），且出球时优先考虑线路与落点安全度，在上下侧向、斜向与回撤方向中选择出口，任何 AI 不选择直指本方球门的方向（D-038、D-039、`docs/match.md` 7.11）。
- AI 出脚时机与触球质量：球进入攻击范围后 AI 会短暂等待舒适击球点，再按球路稳定度、球速与球在范围中的位置计算触球质量；质量低时方向误差变大、击球力量降低，球刚反弹或被踢后稳定度恢复需要时间；玩家不经过此层。
- AI 调试：`Pitch.ai_debug_enabled` 默认关闭；运行中按 O 键切换，打开时在左下角显示职责、状态、主追球者与目标点。
- AI 难度（P3，仅敌方）：`Pitch.ai_enemy_reaction_time`、`ai_enemy_prediction_error`、`ai_enemy_aim_error_radians`、`ai_enemy_stat_scale` 已接入；默认中性，我方 AI 队友不随难度变弱。
- AI 当前仍缺：战术接入（P4）、难度曲线（与 Run 场次挂钩）与自动对战评估；球路预测按网格近似内部墙/屏障反弹，忽略球门击破与球门开口，实际效果待试玩调参。
- 球场由 `flow` 在比赛阶段挂到 `Main.World`；球、双方球员、球门、计分板与成员列表随球场一起加载。
- 主场景：`res://scenes/flow/game_flow.tscn`；由 `flow` 在运行时实例化 `scenes/core/main.tscn` 作为框架外壳。
- 输入映射：玩家移动 `player_move_up/down/left/right`（WASD 与方向键）与击打 `player_strike`（鼠标左键）；核心外壳只用内置 `ui_cancel`（Esc）退出，外壳隐藏后 Esc 归玩法，当前流程未实现返回或退出。
- 渲染呈现：`rendering/rendering_device/vsync/swapchain_image_count` 使用双缓冲，降低窗口拖动时的呈现延迟；未关闭 V-Sync。
- Autoload：无。
- 第三方插件：无。
- 正式决策：见 [docs/design_decisions.md](docs/design_decisions.md)；草案文档与正式决策冲突时，以正式决策为准。
- 版本管理：Git 已初始化；`main` 分支跟踪 `origin`（`git@github.com:BooK-201/MegaStrike.git`）。

## 2. 目录结构（现状）

```
E:\Godot\MegaStrike\
├── .gitignore / .gitattributes   # 忽略引擎缓存与导出产物；文本统一 LF
├── AGENTS.md                     # AI 代理操作摘要（自动加载）
├── project.godot                 # 工程配置：名称、主场景、窗口尺寸、特性版本与呈现设置
├── project_index.md              # 本文件：路由表
├── project_rules.md              # 项目与协作规矩
├── docs\
│   ├── design_decisions.md       # 正式决策记录（机制以这里为准）
│   ├── game_framework.md         # 草案：总体框架、循环、模块、数据、比赛/AI/经济/验收
│   ├── run.md                    # 草案 + 已实现：Run 数据与养成
│   ├── meta.md                   # 草案：俱乐部 Hub 的信息架构与交互
│   ├── match.md                  # 草案：比赛、球物理、操控、AI、计分
│   ├── core.md                   # 已实现：框架外壳
│   ├── flow.md                   # 已实现：流程骨架（主界面/选角/准备/结算）
│   └── history.md                # 建立记录与教训（开工不读）
├── scenes\
│   ├── core\main.tscn            # 框架外壳：World + UILayer + Shell
│   ├── flow\
│   │   ├── game_flow.tscn        # 流程入口（主场景）：实例化 core 与流程界面
│   │   ├── main_menu.tscn        # 主界面：开始游戏
│   │   ├── character_select.tscn # 角色选择：角色列表 + 随机种子输入 + 确认
│   │   ├── match_prepare.tscn    # 比赛准备：种子/地图/队伍摘要 + 开始比赛
│   │   └── match_result.tscn     # 结算：下一场
│   └── match\
│       ├── pitch.tscn            # 基础球场：墙/球门/球重生点/双方 3 个重生点/计分板/开球倒计时/结束判定
│       ├── goal.tscn             # 球门：1×5 格封闭矩形占位、碰撞、3 点生命值
│       ├── ball.tscn             # 球：纯白圆形、减速、撞墙/球门反弹、重定向
│       ├── ball_spawn.tscn       # 球重生点：正中心，运行时生成球，图案与球一致
│       ├── ball_visual.tscn      # 球与重生点共用的白色圆形图案
│       ├── unit.tscn             # 球员模板：圆形碰撞、八方向移动、攻击范围、击打踢球
│       ├── unit_visual.tscn      # 球员圆形占位图案
│       ├── character_table.tres  # 角色模板库：CharacterTable，行是具体角色
│       ├── map_table.tres        # 地图预设表：MapTable
│       ├── maps\                 # 地图预设资源（每张独立定义尺寸与布局）
│       │   ├── map_standard.tres # 标准球场
│       │   ├── map_central_walls.tres # 中央石墙
│       │   ├── map_barrier_lanes.tres # 屏障走廊
│       │   ├── map_compact_court.tres # 紧凑球场（不同尺寸）
│       │   └── map_wide_court.tres # 开阔球场（不同尺寸）
│       ├── map_editor.tscn       # 作者用地图编辑工具：网格画笔修改地图预设并写回 .tres
│       ├── team_member_row.tscn  # 成员列表行：头像占位 + 名字 + 血条
│       └── player.tscn           # 玩家：继承 Unit，键鼠操控、朝鼠标击打
├── scripts\
│   ├── core\main.gd              # 核心外壳脚本：挂载点与外壳开关
│   ├── flow\
│   │   ├── game_flow.gd          # 流程：界面切换、种子解析、Run 创建、地图抽取、比赛挂载与回收
│   │   ├── flow_screen.gd        # 流程界面通用脚本：按钮点击发出 advanced
│   │   ├── character_select.gd   # 角色选择：填角色列表（只可选 Alex）、发出确认
│   │   └── match_prepare.gd      # 比赛准备：显示种子、地图名与队伍摘要
│   ├── run\
│   │   ├── run_state.gd          # Run 数据：随机种子、队伍、种子随机流与独立地图随机流
│   │   └── unit_profile.gd       # 球员个体：从角色模板拷贝的数值快照
│   └── match\
│       ├── ai_controller.gd      # AI 控制器：门将/前锋职责、追球/副前锋选位/击打与地形感知踢球方向
│       ├── ai_intent.gd          # AI 意图：移动方向、是否击打、击打方向
│       ├── team_ai.gd            # 队伍 AI：主追球者选择与保持
│       ├── world_view.gd         # AI 只读世界快照、地形直线/寻路查询与球路拦截预测
│       ├── map_preset.gd         # 地图预设资源：id、名称、尺寸、内部墙/屏障/四向斜面格
│       ├── map_table.gd          # 地图预设表：按 id 查预设
│       ├── map_terrain.gd        # 运行时地形节点：按尺寸生成外围墙/内部墙/斜面墙/屏障及碰撞
│       ├── map_editor.gd         # 作者用地图编辑工具：墙/屏障/斜面笔刷、尺寸调整与保存回 .tres
│       ├── terrain_map.gd        # 地形查询层：整格墙/屏障、斜面三角几何、细分导航寻路与球路检查
│       ├── ball.gd               # 球物理与 redirect()/respawn()、球门命中通知、半径查询
│       ├── ball_spawn.gd         # 球重生点：运行时生成球并绑定重生位置
│       ├── ball_visual.gd        # 生成圆形多边形图案
│       ├── goal.gd               # 球门生命值、hit/depleted 信号与破门期碰撞开关
│       ├── pitch.gd              # 比分、球门命中编排、地形装配、开球倒计时、进球慢动作与镜头反馈、成员列表接入、AI 装配与生命周期
│       ├── team_hud.gd           # 左侧我方成员列表：按单位生成成员行并绑定
│       ├── team_member_row.gd    # 成员行：头像、名字、血条与单位生命值信号绑定
│       ├── unit.gd               # 球员模板：移动、攻击力、攻击范围（含绘制）、击打冷却、生命值与头顶血条
│       ├── unit_visual.gd        # 生成球员圆形多边形图案
│       ├── character_table.gd    # 角色模板表：按 id 查表、校验
│       ├── character_template.gd # 角色模板：单个具体角色的只读数值
│       └── player.gd             # 玩家：读取 WASD/方向键与鼠标左键
├── assets\
│   └── match\wall_black.png      # 基础球场墙图块（32×32 纯黑，含 .import）
└── addons\                       # 第三方资源与插件（暂空）
```

`meta` 等未实现模块与 `scenes/run/` 尚未创建，按需再建；**设计文档不等于已实现模块**。

## 3. 构建规范

### 3.1 布局

- 顶层固定 `assets/`、`scenes/`、`scripts/`、`docs/`、`addons/`。
- `scenes/` 与 `scripts/` 内部按**游戏功能**建镜像子目录，两侧同名对应。
- 例外——共置：非共享、专属于单一场景/角色的少量素材可直接放在该场景目录。
- 第三方资源、插件一律放 `addons/`。
- 文档：机制文档放 `docs/<模块>.md`，与模块同名；跨模块流程写在 `project_rules.md`。

### 3.2 命名

- 文件夹、文件名：`snake_case`
- 节点名：`PascalCase`

### 3.3 参数与数据归属

- 可调参数优先用 `@export` 挂在场景节点上；改数值去对应场景的节点检视面板。
- 只有**需要跨场景共享的只读定义数据**才单独建 `.tres`；被多处写入的数据不放 `.tres`。
- 文档只写参数名、作用与所在节点，不记录具体取值。

### 3.4 核心外壳边界（现状）

- `Main` 只做框架外壳：提供 `World` 与 `UILayer` 挂载点、控制外壳显示；可单独运行，也可由流程层实例化。
- `World` 是后续玩法根节点的唯一挂载点；`UILayer` 是后续 HUD/菜单的唯一挂载点。
- 核心场景不得引用尚不存在的玩法模块，也不得替玩法做规则决策。
- 玩法接管后由接入方调用 `Main.set_shell_visible(false)`，不要直接删除或改写核心节点。
- 当前 `core` **没有**场景路由、Run 状态或比赛逻辑；这些属于设计态，见 [docs/game_framework.md](docs/game_framework.md)。

## 4. 新增模块的流程

> 当前只实现了 `core`、`flow`、`run`（数据部分）与 `match` 的部分场景；新增其他模块仍须用户明确授权，按此流程走。

1. 先确认模块边界与玩法需求来自用户，不自行推断。
2. 在 `scenes/<module>/` 与 `scripts/<module>/` 建同名镜像目录。
3. 场景、脚本按 3.2 命名；入口场景保持单一、可独立实例化。
4. 需要玩法输入时，在 `project.godot` 的 `[input]` 中按模块增加，不覆盖其他模块的映射。
5. 由接入点实例化入口场景并挂到 `Main.World`；HUD/菜单挂到 `Main.UILayer`，随后隐藏框架外壳。当前接入点是 `flow`：它作为主场景在运行时实例化 `core/main.tscn`，再挂载自己的界面与比赛。
6. 新建 `docs/<module>.md`，在本文件第 5 节路由表登记，并同步目录树。
7. 跨场景共享的只读数据才建 `.tres`，并在模块文档里注明引用方。

## 5. 模块路由表（已实现）

| 模块 | 入口 | 细节文档 | 一句话职责 |
| --- | --- | --- | --- |
| core | `scenes/core/main.tscn` | [docs/core.md](docs/core.md) | 框架外壳：World/UILayer 挂载点、外壳显隐与退出 |
| flow | `scenes/flow/game_flow.tscn`（主场景） | [docs/flow.md](docs/flow.md) | 流程骨架：主界面 → 选角（种子 + Alex）→ 准备（显示种子与队伍）→ 比赛 → 结算 → 下一场准备 |
| run（部分） | `scripts/run/run_state.gd` | [docs/run.md](docs/run.md) | Run 数据（数据部分）：随机种子、队伍、`UnitProfile` 个体；金币/战术/战绩/结算未实现 |
| match（部分） | `scenes/match/pitch.tscn` | [docs/match.md](docs/match.md) | 基础球场 + 球门 + 球重生点（运行时生成球） + 双方重生点（玩家、准备阶段队友、随机敌方） + 球员模板（生命值与头顶血条） + 角色模板库 + 地图预设与墙/屏障/斜面地形 + 计分板与我方成员列表 + 开球倒计时与进球演出 + 基础 AI（门将/前锋职责、主追球者、预测追球、按局面选踢球方向、副前锋三态选位/门将、地形寻路、敌方难度参数） + 先到 3 分结束；无完整比赛状态 |

## 6. 设计态模块（未建，勿当现状）

以下模块只在文档中定义，没有对应目录、场景、脚本、Autoload 或输入映射。实现前必须先读正式决策与设计文档，并得到用户明确授权。`match` 与 `run` 已部分实现，只登记在第 5 节；未实现部分仍按设计态处理。

| 模块 | 计划职责 | 设计文档 |
| --- | --- | --- |
| meta | 俱乐部 Hub：阵容、招募、训练、战术、开赛 | [docs/meta.md](docs/meta.md) |
| ui | 共享主题/通用控件（暂不单列） | 待有复用需求再建 |

跨模块的总规则、数据流与待确认决策见 [docs/game_framework.md](docs/game_framework.md)；正式机制见 [docs/design_decisions.md](docs/design_decisions.md)。

## 7. 文档维护规则

- **小风险改动 → 自动更新文档**：文件增删/移动后的路径、新增 `@export` 参数、节点改名、措辞修正、补全引用关系。改对应 `docs/<模块>.md` 的小节与本文件的目录树/路由表，**不顺手改代码**。
- **小改动快速通道**：已授权的单场景/单资源视觉改动，只更新本文件的现状/目录树/路由表与对应 `docs/<模块>.md` 的“当前实现”；其他文档的阶段状态文案留到阶段切换时批量同步。范围与例外见 [project_rules.md](project_rules.md) 第 8 节。
- **大风险改动 → 先确认再写文档**：模块拆分/合并/改名、新增或删除功能子目录、新增 Autoload、改变跨模块依赖方向、改动“参数 vs `.tres`”归属结论、牵涉玩法/视觉/手感数值的改动。
- **同步按窄读**：用 `grep` 定位旧状态短语，只读命中行附近并局部修改；不为同步整读模块文档或跨模块通读。
- **现状只维护一处**：已实现清单只在本文件第 1 节维护；其他文档用链接引用，不复述。新增/删除实现时只改本节 + 模块文档的“当前实现”。
- **长条目拆短行**：状态与接口条目按实体/参数拆分，避免单行数百字；便于 `grep` 与局部 `edit`。
- **不记录可调参数的具体数值**：只写名字、作用与所在节点，不写默认值或调参值；结构性常量（碰撞层、视口基准尺寸、数据格式等）可以保留。
- 文档按模块拆分，较长文档开头有小节目录；新增文档要能让 `grep` 直接定位小节。
- 每次更新在回复中列出改动的文件与小节。

## 8. 跨模块注意事项

- **默认不写代码**：`meta` 目前只有文档；`run` 已有数据部分，`core`、`flow`、`match` 已有部分实现（见第 1 节）。新增任何实现需用户当轮明确授权，不要因为“先搭个空场景”就创建目录、Autoload 或输入映射。
- **草案不是实施依据**：`docs/game_framework.md` 与 `run/meta/match` 都是草案；实施时若机制有变，以 [docs/design_decisions.md](docs/design_decisions.md) 的正式决策为准。正式版未覆盖的机制仍是未决项。
- **方向已确认，细则未定**：肉鸽弹球足球、教练兼守门员、养成循环已确认；视角、操控范围、比赛形式、Run 终止条件等仍是待定项，先读 [docs/game_framework.md](docs/game_framework.md) 第 16 节。
- **不要让设计文档变成现状**：`docs/meta.md` 标注为设计态；`run.md`、`match.md` 中已实现的小节以“已实现”标注，其余仍是设计态。现状判断只以本文件第 1 节为准。
- **数据归属**：Run 级数据（金币/阵容/战术/战绩）归 `run`；比赛瞬时数据归 `match`；Hub 本地 UI 状态归 `meta`。任何实现都必须保持这个边界。
- **比赛结算只一次**：奖励、战绩、场次只能由 `run` 的结算接口写入一次；UI 不重复结算。
- **无 Autoload/事件总线/存档**：目前没有；是否需要、何时加，要在实现前确认并登记。
- **空目录**：`addons/` 仍为空并保留 `.gitkeep`；新增空目录同理。
- **框架来源**：只参考 `E:\Godot\Dash` 与 `E:\Godot\Mist` 的工程结构与协作方式，没有继承它们的玩法、场景、脚本或数值。
- **验证方式**：静态核对优先；headless 只做只读验证（`--import`、场景 smoke load、`--check-only`），执行前说明、设固定硬超时、超时即杀且不自动重试。同类验证合并执行：一次 `--import` + 一次场景 smoke 覆盖被引用的脚本；`--check-only` 只给新增或大改脚本，不重复跑。仍禁止自写 headless 测试脚本；headless 通过不等于视觉验收。弹窗运行项目或打开编辑器前先说明。
