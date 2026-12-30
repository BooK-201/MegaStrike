# history — 建立记录与教训

> 本文件只在回溯历史、排错或需要背景时读；开工不必读。
> 记录按时间追加，不覆盖旧条目。

## 2026-12-08：建立类型中立的项目框架

- 参考 `E:\Godot\Dash` 与 `E:\Godot\Mist` 的工程结构、文档路由与协作约定，建立 MegaStrike 的骨架。
- 用户说明 MegaStrike 的游戏类型与 Dash 不同，具体模块和玩法之后再补充；因此本次只做框架，不复制 Dash 的平台跳跃玩法、场景、脚本与数值。
- 建立 `scenes/core/main.tscn` 与 `scripts/core/main.gd`：核心外壳、`World` / `UILayer` 挂载点、`Shell` 显示与 Esc 退出。`World` 使用普通 `Node`，不预设 2D/3D 或视角。
- 建立 `project_index.md`、`project_rules.md`、`AGENTS.md`、`docs/core.md`，并预留 `assets/`、`addons/`。
- 未新增 Autoload、事件总线、存档、输入映射、玩法目录或占位角色。
- 未初始化 Git；版本管理待用户决定。

## 2026-12-08：确认肉鸽弹球足球方向，转为文本框架

- 用户补充：MegaStrike 是肉鸽弹球（踢球）游戏；玩家是教练兼守门员，培养球员，与队友、对手一起踢球；循环为“比赛奖励 → 招募/训练升级 → 布置战术 → 比赛”。
- 用户明确要求：**不要构建具体代码，只写文本框架**。因此本轮没有新增任何 `.gd`、`.tscn`、`.tres`、Autoload、输入映射或玩法目录。
- 新增 `docs/game_framework.md`：总体循环、模块划分、数据契约、比赛/AI/经济/UI/异常/验收与待确认决策。
- 新增设计态模块文档 `docs/run.md`、`docs/meta.md`、`docs/match.md`；全部标注未实现。
- 更新 `project_index.md`、`project_rules.md`、`AGENTS.md`、`docs/core.md`：区分“现状”与“设计态”，并写入“未明确说开始实现前不写代码”的硬规则。
- 当前唯一实现仍是 `core` 外壳；`run` / `meta` / `match` 均未建目录、未建场景。

## 2026-12-08：确立“草案 / 正式版”效力

- 用户补充注意事项：刚才写的框架是草稿；具体实施时如果机制有变，以正式版为准。
- 新增 `docs/design_decisions.md` 作为正式决策入口，记录 D-001～D-007；只有 `CONFIRMED` 条目是正式机制。
- 明确 `game_framework`、`run`、`meta`、`match` 为草案；草案用于讨论与细化，与正式版冲突时正式版优先。
- 更新 `project_rules.md`、`project_index.md`、`AGENTS.md`、`docs/core.md`：写入草案/正式版效力、冲突处理与变更流程。
- 仍未新增任何代码、场景、Autoload 或模块目录。

## 2026-12-09：添加基础球场

- 用户授权实现 `match` 的第一部分：基础球场。
- 新增 `scenes/match/pitch.tscn`：`Pitch`（`Node2D`）下挂 `Walls`（`TileMapLayer`），以 `assets/match/wall_black.png`（32×32 纯黑）为图块，`TileSet` 内联在场景中。
- 球场以世界原点为中心：内部空白横向 15 格 × 纵向 9 格（480×288 像素），墙环 17×11 格；`Walls` 偏移半个格子，使上下左右轴对称。
- 未添加球门、碰撞、球、球员、脚本、相机或特效，也未接入 `Main.World`。
- 用 Godot 4.7.2 的 `--headless --import` 导入 PNG；`project.godot` 未变化。

## 2026-12-09：放宽 headless 为只读验证

- 复盘后用户同意：允许 `--import`、场景 smoke load、`--check-only` 等只读 headless 命令；执行前说明目的，设固定硬超时，超时即杀、不自动重试，成功需退出码 0 且无 `ERROR` / `SCRIPT ERROR`。
- 自写 headless 测试脚本仍禁止；headless 通过不等于视觉验收。
- 同步 `project_rules.md` 第 1 节、`project_index.md` 第 8 节、`AGENTS.md` 第 3 节、`docs/core.md` 第 7 节与 `docs/game_framework.md` 第 14 节；教训 4 改为“静态核对优先，headless 只做只读验证”。

## 2026-12-09：添加球与球重生点

- 用户授权实现 `match` 的球：20×20 纯白封闭圆形、固定减速度、撞墙完全反弹、提供 `redirect(speed, direction)`，并在球场正中央放图案一致的球重生点。
- 新增 `scenes/match/ball.tscn`、`ball_spawn.tscn`、`ball_visual.tscn` 与 `scripts/match/ball.gd`、`ball_visual.gd`。
- 球用 `CharacterBody2D` + `move_and_collide()` 自定义反射，保证按固定减速度减速且反弹不损失速度；球在碰撞层 2、掩码 1。
- 基础球场 `TileSet` 增加物理层与逐格矩形碰撞多边形；球场场景挂上 `BallSpawn` 与 `Ball`，`Ball.spawn_point_path` 指向 `BallSpawn`。
- 球与重生点共用 `ball_visual.tscn` 图案，保证视觉一致。
- 更新正式决策 D-008～D-010，以及索引、`AGENTS.md`、`project_rules.md`、`core.md`、`match.md`、`game_framework.md` 的现状描述。
- 只读验证：两个新脚本 `--headless --check-only` 退出码 0；球场 `--headless --quit-after` smoke load 退出码 0。`--import` 因沙箱无法读根证书、无法写用户编辑器配置而报环境错误，但资源已导入；未做弹窗试玩或视觉验收。

## 2026-12-09：优化文档读取规则

- 复盘球实现：token 大头是通读文档与同步 8 个文档，代码只有约 4KB。
- 在 `project_rules.md` 第 0/3/8/11 节、`AGENTS.md` 第 2/3 节、`project_index.md` 第 0/7 节写入「窄读协议」。
- 规则要点：`project_index.md` 是唯一整读入口；`design_decisions.md` 只取相关 `CONFIRMED` 行；模块文档先 `grep` 再读命中段；除索引外单任务累计默认 ≤ 200 行；扩读须说明理由；`history.md` 不在开工读取范围；文档同步同样按窄读。

## 2026-12-09：添加球员（unit）模板

- 用户授权实现比赛的基础踢球单位，英文定名 `unit`（不用 player，避免与玩家混淆）：八方向移动、朝任意方向击球、力量属性决定击球初速、20×20 圆形、攻击范围为自身尺寸的可调倍率、攻击范围与球重合时可击打、击打有独立冷却；并允许直接控制或改参数测试。
- 新增 `scenes/match/unit.tscn`、`unit_visual.tscn` 与 `scripts/match/unit.gd`、`unit_visual.gd`；`Unit` 用 `CharacterBody2D`，碰撞层 3、掩码 1（只撞墙），`AttackRange`（`Area2D`，掩码 2）检测球。
- 踢球走 `Ball.redirect()`：方向取“自身指向球”，初速 = `base_kick_speed` × `power`；冷却期间 `try_strike()` 直接返回 `false`。
- 新增测试用控制器 `scripts/match/unit_debug_control.gd`，在 `pitch.tscn` 里挂一名 `Unit` 与 `UnitDebugControl`；方向键移动、空格/回车击打，不新增输入映射（复用内置 `ui_*`）。
- 追加正式决策 D-011；更新 `docs/match.md` 3.1.1/3.5/6.2、`project_index.md` 的现状与目录树、`AGENTS.md` 的现状摘要。
- 顺带把草案里球员的英文概念名统一为 `unit`：`PlayerProfile` → `UnitProfile`、`recruit_player()` / `train_player()` → `recruit_unit()` / `train_unit()`。
- 只读验证：三个新脚本 `--headless --check-only` 退出码 0；`pitch.tscn` smoke load 在重定向 `APPDATA`（沙箱无法写用户目录）后退出码 0，无 `SCRIPT ERROR`；仅有环境级证书库读取错误。未做弹窗试玩或视觉验收。

## 2026-12-09：球门、计分板与重新开球

- 用户要求增加左右球门、顶部计分板，以及球门被击破后的重新开球/重置动作。
- 追加正式决策 D-012～D-014：球门 1×5 格、开口外 1 格、3 点生命值；计分板为 UI、顶部居中、`x:x`；重新开球为减速补间重置。
- 新增 `scenes/match/goal.tscn`、`scripts/match/goal.gd` 与 `scripts/match/pitch.gd`；删除左右墙中间各 5 格，球门放在开口外 1 格。
- 球撞到 `Goal` 时调用 `take_hit()`；球门归零后由 `pitch.gd` 加分并启动 1 秒重新开球；球与角色暂停物理，按减速曲线回到 `BallSpawn`/`UnitSpawn`，随后恢复球门生命值与实体状态。
- 球场内新增 `UILayer`（`CanvasLayer`）与顶部居中 `Scoreboard`（`Label`），显示左右比分。
- 只读 headless `--import` 与 `pitch.tscn` smoke load 均退出码 0；输出仅有环境级错误（系统证书库、`user://` 日志路径），没有项目脚本或资源错误。

## 2026-12-09：添加玩家与键鼠操控

- 用户要求增加玩家：WASD 或方向键移动，鼠标左键击打，击打方向为玩家指向鼠标的方向。
- 追加正式决策 D-015。
- 新增 `scenes/match/player.tscn`、`scripts/match/player.gd`；`Player` 继承 `Unit`，覆盖 `_get_kick_direction()` 使击球方向指向鼠标；移动、攻击范围、力量与冷却沿用模板。
- `Unit` 增加 `_get_kick_direction()` 钩子，默认返回“自身指向球”；`_kick()` 改用该钩子，模板行为不变。
- `project.godot` 新增玩家输入映射：`player_move_up/down/left/right`（WASD 与方向键）与 `player_strike`（鼠标左键）。
- `pitch.tscn` 用 `Player` 替换原测试用 `Unit` + `UnitDebugControl`，`UnitSpawn` 改为 `PlayerSpawn`；`pitch.gd` 的重新开球改管 `Player`；删除已无引用的 `unit_debug_control.gd`。
- 更新 `docs/match.md` 3.5/3.5.1/3.8/5.1/5.2/6.2、索引、`AGENTS.md`、`project_rules.md`、`docs/core.md`、`docs/game_framework.md`。
- 只读验证：`player.gd`/`unit.gd`/`pitch.gd` `--check-only` 退出码 0；`pitch.tscn` smoke load 退出码 0，无脚本/资源错误或 InputMap 错误；仅有环境级证书库错误。未做弹窗试玩与视觉验收。

## 2026-12-09：收敛文档状态与代理流程

- 复盘两轮实现的 token/时间成本：主要花在状态清单重复维护、超长单行复制、整段读取，以及一次误扫盘。
- 现状/已实现清单收敛到 [project_index.md](../project_index.md) 第 1 节；`AGENTS.md`、`project_rules.md`、`game_framework.md`、`core.md`、`match.md` 头部不再复述完整清单，改为链接。
- `project_index.md` 的“已实现”拆成逐项短行；索引与 `AGENTS.md` 的长状态行同步拆短。
- 窄读协议补充：单次读取以 `grep` 命中行前后 20–40 行为主；`history.md` 只读尾部或命中段。
- headless 验证改为合并执行：一次 `--import` + 一次场景 smoke 覆盖被引用脚本；`--check-only` 只用于新增或大改脚本。
- 本机事实改放 `AGENTS.local.md`（已 gitignore）：引擎路径、`APPDATA` 重定向等；`AGENTS.md` 只保留通用发现顺序与“如存在先读”的指针。
- 新增教训 16～20。

## 2026-12-09：球场不预置球，改由球重生点生成

- 用户纠正：基础球场不应有 `Ball` 节点，球由球重生点生成。
- 新增 `scripts/match/ball_spawn.gd`：`BallSpawn` 持有 `ball_scene`，`spawn_ball()` 实例化球、绑定重生点并挂到球场根节点，`respawn_ball()` 回位或重新生成。
- 删除 `pitch.tscn` 的 `Ball` 节点与 `spawn_point_path` 覆盖；`pitch.gd` 在 `_ready` 中从 `BallSpawn.spawn_ball()` 取球。
- `Ball` 移除 `spawn_point_path`，改由 `set_spawn_point()` 注入。
- 追加正式决策 D-016，D-010 标记 `SUPERSEDED`。
- 只读验证：`--import` 退出码 0；第一次 pitch smoke 因 `_ready` 中 `add_child` 父节点忙碌报错，改为 deferred 后第二次 smoke 退出码 0，仅剩环境级证书错误；未做弹窗试玩。

## 2026-12-10：流程骨架与“先到 3 分”结束

- 用户要求：主界面加“开始游戏”，进入角色选择（只有确认），再进入比赛；比赛流程为准备 → 比赛 → 结算；任一方先到 3 分结束；结算后进入下一场准备。
- 追加正式决策 D-017（先到 3 分结束）与 D-018（流程骨架）。
- 新增 `flow` 模块：`scenes/flow/game_flow.tscn` 作为主场景，`main_menu` / `character_select` / `match_prepare` / `match_result` 四个界面各只有一个推进按钮；`flow_screen.gd` 统一发出 `advanced`。
- `game_flow.gd` 运行时实例化 `core/main.tscn`，隐藏外壳，界面挂 `UILayer`、球场挂 `World`；每场开始都新建球场实例。
- `project.godot` 主场景改为 `res://scenes/flow/game_flow.tscn`。
- `pitch.gd` 增加 `score_to_win` 与 `match_finished`：达到目标比分时冻结球与玩家、取消重新开球并发出结束信号。
- 文档同步：新增 `docs/flow.md`，更新索引、`design_decisions.md`、`core.md`、`match.md`、`AGENTS.md`、`project_rules.md`。
- 只读验证：`--import` 与 `game_flow.tscn`、`pitch.tscn` 两次 smoke load 均退出码 0，仅有环境级证书错误；未做弹窗试玩与视觉验收。

## 2026-12-10：随机种子、选角与初始建队

- 用户要求：增加随机种子系统；开始游戏后选 player 角色（只能 Alex），生成玩家个体到队伍；选完按随机种子随机生成两名队友个体到队伍；只有提到随机种子的随机才用种子随机流。
- 追加正式决策 D-020，并把“玩家本人是否进角色模板表”从未决项中移除。
- 新增 `scripts/run/`：`RunState` 持有 `run_seed`、`roster` 与种子随机流，`start_new_run()` 生成玩家个体并抽取两名不同角色队友；`UnitProfile` 保存从 `CharacterTemplate` 拷贝的数值快照（英文名沿用既有草案的 `UnitProfile`，避免与比赛 `Player` 节点混淆）。
- `character_select` 改为角色列表 + 种子输入：列表由 `character_table.tres` 填充，只有 Alex 可选；确认发出 `confirmed(player_character_id, seed_text)`。
- `game_flow.gd` 解析种子（留空 `randi()`、整数直用、其他文本哈希）并创建 `RunState`；`match_prepare` 显示种子与队伍摘要。
- 种子随机流只用于种子驱动的队友生成；自动生成种子走全局随机，避免其他随机消耗种子序列。
- 文档同步：`design_decisions.md`、`project_index.md`、`run.md`、`flow.md`、`game_framework.md`。
- 只读验证：`--import` 与 `game_flow.tscn` smoke load；未做弹窗试玩与视觉验收。

## 2026-12-10：双方重生点与球队生成

- 用户要求：基础球场我方 3 个重生点（中间靠球门生成玩家本人，上下前场生成准备阶段的队友），敌方 3 个重生点与我方镜像并随机生成单位。
- 追加正式决策 D-021。
- `pitch.tscn` 用 6 个 `Marker2D` 重生点替换原 `PlayerSpawn` + 预置 `Player`；根节点新增 `enemy_table`（指向 `character_table.tres`）与 `enemy_color`。
- `pitch.gd` 增加 `configure_run(run)`、按重生点生成双方、套用 `UnitProfile`/模板数值、敌方用全局随机抽表、全体单位重新开球回位与结束冻结。
- `game_flow.gd` 在挂载球场前调用 `configure_run(_run)`。
- 副作用：玩家本人数值改为读 `run.roster[0]`（Alex 快照），不再只吃 `player.tscn` 默认值。
- 文档同步：`design_decisions.md`、`project_index.md`、`match.md` 3.1.1/3.3/3.3.1/3.3.2/3.5.1/3.8、`flow.md`。
- 只读验证：`--import`、`pitch.tscn` smoke load；未做弹窗试玩与视觉验收。

## 2026-12-15：拖动标题栏移动窗口时画面滞后

- 用户反馈：拖动窗口时摄像机会飘、滞后；确认是按住标题栏移动窗口，不是缩放窗口。
- 误诊与撤回：最初按“窗口缩放带动居中相机重新取景”处理，加了 `canvas_items` + `keep` 拉伸模式；确认是移动窗口后已撤回，相机与拉伸模式都与此问题无关。
- 排查：`Camera2D` 固定在原点、无脚本驱动、无平滑；标题栏拖动由 Windows 的窗口移动模态循环接管，Godot 用 `WM_TIMER` 继续跑主循环（引擎 issue #74497 的标题栏帧更新问题也属这一层）。项目侧可调的只有呈现排队延迟。
- 处理：`project.godot` 的 `rendering/rendering_device/vsync/swapchain_image_count` 改为双缓冲，降低 V-Sync 开启时的呈现延迟；未关闭 V-Sync（避免画面撕裂）。
- 文档同步：`project_index.md`、`AGENTS.md`。
- 只读验证：`--import`、`pitch.tscn` smoke load；未做弹窗视觉验收。

## 2026-12-15：开球倒计时

- 用户要求：每场比赛开场与进球后的开球增加 3→2→1 倒计时，显示在屏幕中央，白色大字加黑色描边；进球后等球与角色归位再开始；倒计时结束前角色不能移动。
- 追加正式决策 D-023。
- `pitch.tscn` 的 `UILayer` 新增 `Countdown`（`Label`，居中锚点、白字黑描边、默认隐藏）。
- `pitch.gd` 新增 `countdown_step`、`_start_initial_kickoff()`、`_freeze_entities()`、`_start_countdown()`、`_show_countdown_number()`、`_hide_countdown()`；开场冻结后直接倒计时，进球后回位补间结束再倒计时；倒计时结束才恢复物理与输入，结束比赛或开始新开球会清理倒计时补间并隐藏数字。
- 文档同步：`design_decisions.md`、`project_index.md`、`match.md` 状态、2.1、3.7、3.8、4、5.2。
- 只读验证：`--import`、`pitch.tscn` smoke load；未做弹窗与视觉验收。

## 2026-12-15：开场镜头由远拉近

- 用户要求：比赛刚开始的开球倒计时同时，镜头从 80% 逐渐缩放到 100%，营造由远到近的感觉；每场比赛只播放一次，不是每次开球。
- 追加正式决策 D-024。
- `pitch.gd` 新增 `intro_zoom_start` 与 `_play_intro_zoom()`；仅在 `_start_initial_kickoff()` 中调用，过渡时长与开场倒计时一致（`COUNTDOWN_START × countdown_step`）；进球后的 `_start_kickoff()` 不调用；结束比赛时终止镜头补间并恢复正常取景。
- 文档同步：`design_decisions.md`、`project_index.md`、`match.md` 3.1.1 与 3.8。
- 只读验证：`--import`、`pitch.tscn` smoke load；未做弹窗与视觉验收。

## 2026-12-15：进球镜头反馈、慢动作与复位整合

- 用户要求：球门被打中时镜头震动；球门被击破那一下球不反弹；镜头放大移向球门并进入慢动作，1.5 秒后恢复正常；已有球与角色复位动作整合到这段动作中。
- 追加正式决策 D-025（为 D-012 增加破门不反弹例外，取代 D-014 中独立的 1 秒回位）。
- `goal.gd` 新增 `hit` 信号，`take_hit()` 改为返回本次命中是否击破球门。
- `ball.gd` 在击破球门的碰撞上不再反弹，球停在撞击处。
- `pitch.gd` 连接 `hit` 并新增镜头震动、破门慢动作与镜头推近、复位与镜头回位；慢动作/镜头/复位补间使用 `set_ignore_time_scale(true)` 按真实时间推进；`Engine.time_scale` 在慢动作结束、比赛结束与离树时恢复；终局进球仍按 D-017 直接结束。
- 移除 `kickoff_duration`，复位时长改用 `goal_slow_motion_duration`；新增 `goal_slow_motion_scale`、`goal_camera_zoom`、`goal_camera_return_duration`、`goal_hit_shake_strength`、`goal_hit_shake_duration`。
- 文档同步：`design_decisions.md`、`project_index.md`、`match.md` 状态、2.1、3.1.1、3.6、3.8、3.9、4、5.2、8.2。
- 只读验证：`--import`、`pitch.tscn` smoke load；未做弹窗与视觉验收。

## 2026-12-15：破门时球门暂时不再阻挡球、震动幅度减半

- 用户要求：球门得分那一下相当于球门被暂时击碎，不再阻挡球，这一下不反弹球；镜头震动幅度减小一半。
- 追加正式决策 D-026。
- `goal.gd` 在生命值归零时延迟关闭 `CollisionShape2D`，`reset_health()` 时恢复；`ball.gd` 击破球门那一下保留速度、不反弹并继续前进。
- `pitch.gd` 的 `goal_hit_shake_strength` 默认值减半（数值不写入文档）。
- 文档同步：`design_decisions.md`、`match.md` 3.6/3.9、`project_index.md`。
- 只读验证：`--import`、`pitch.tscn` smoke load；未做弹窗与视觉验收。

## 2026-12-15：进球慢动作时间倍率渐变

- 用户要求：慢动作倍数从 0.5 逐渐变为 0.05（越来越慢）。
- 追加正式决策 D-027。
- `pitch.gd` 把 `goal_slow_motion_scale` 拆为 `goal_slow_motion_scale_start` 与 `goal_slow_motion_scale_end`；慢动作期间通过 `tween_method` 按真实时间推进地渐变修改 `Engine.time_scale`，结束时恢复为 1。
- 文档同步：`design_decisions.md`、`match.md` 3.9、`project_index.md`。
- 只读验证：`--import`、`pitch.tscn` smoke load；未做弹窗与视觉验收。

## 2026-12-15：慢动作作用于全场物体、起始倍率改为 0.3、不影响计时

- 用户要求：慢动作过程中球和场内所有物体都要真正慢动作；起始倍率改为 0.3；慢动作不影响计时。
- 追加正式决策 D-028。
- `pitch.gd` 的 `_start_goal_reaction()` 不再冻结实体、不再创建复位补间：球与单位物理继续运行，由 `Engine.time_scale` 按真实时间从 0.3 渐变到 0.05；慢动作结束回调才冻结并创建复位补间。
- 慢动作结束后的 `_finish_goal_reaction()` 在同一时长内并行执行镜头回位与球/角色复位，随后进入倒计时；慢动作/镜头/复位/倒计时补间均按真实时间推进（`set_ignore_time_scale(true)` 或演出期间 time_scale 为正常值），不受慢动作影响。
- 文档同步：`design_decisions.md`、`match.md` 3.8/3.9/5.2、`project_index.md`。
- 只读验证：`--import`、`pitch.tscn` smoke load；未做弹窗与视觉验收。

## 2026-12-16：击球球速改为由攻击力换算

- 用户要求：球员属性“力量”改称“攻击力”；击球球速与攻击力正相关，攻击力基础为 50，此时球速为 200。
- 追加正式决策 D-029，局部修订 D-011、D-015、D-019 的属性名称与击球初速换算。
- `unit.gd`、`character_template.gd`、`unit_profile.gd`、`pitch.gd` 的 `power` 统一改名 `attack_power`；`Unit` 新增 `base_attack_power` 与 `get_kick_speed()`，实际初速 = `base_kick_speed` × `attack_power` / `base_attack_power`。
- 角色模板原有相对倍率按 1→50、2→100、3→150 换算，写入 `character_table.tres`。
- 文档同步：`design_decisions.md`、`match.md` 3.3.1/3.5/3.5.1、`project_index.md`、`run.md`、`meta.md`、`game_framework.md` 中的属性名称与换算。
- 只读验证：`--import`、`pitch.tscn` smoke load；未做弹窗与视觉验收。

## 2026-12-16：确认 AI 首版前提并写下实现基线

- 用户确认三项前提：挡球只靠范围击打（球员与球不做实体碰撞）；AI 可读取球速并允许预测；首版 AI 立即区分职责。追加正式决策 D-030～D-032。
- 在 `match.md` 第 7 节新增 7.5～7.10 AI 实现基线提案：稳定契约（`WorldView`/`Intent`）与可替换策略、Pitch/TeamAI/AiController/Unit 分层、按出生点槽位的门将+前锋职责、决策与移动、P0～P4 切片、验证与未定项。
- 同步清除冲突草案：移除球员-球实体碰撞的旧表述（`match.md` 职责/3.5/6.1/待补/验收、`game_framework.md` 乐趣与物理描述、`project_index.md` 现状），把“AI 不做预判”改为可读球速预测但受误差与反应约束。
- 修改 `project_index.md` 版本管理状态与 `project_rules.md` 第 10 节，反映 Git 已初始化并跟踪 GitHub 远端。
- 本轮只新增/修改文档，没有新增或修改游戏代码；AI 仍未实现。

## 2026-12-16：实现 AI 基础（P0～P2）

- 用户说“开始实现”后，按已确认基线在分支 `feat/ai-controller` 上分三次提交：P0 接口与生命周期、P1 主追球与射门、P2 门将/接应与调试显示。
- 新增 `scripts/match/ai_intent.gd`、`world_view.gd`、`ai_controller.gd`、`team_ai.gd`；`pitch.gd` 增加 AI 装配、每物理帧驱动、冻结/重置生命周期、AI 参数与可选调试文本。
- `unit.gd` 的 `try_strike()` 支持传入击打方向，并新增 `has_ball_in_attack_range()`、`get_attack_radius()`；`ball.gd` 新增 `get_radius()`。
- 行为：前锋用球速与减速预测拦截点并追球射门；非主追球前锋在边路接应；门将横向跟球并适度出击击打；单位之间软避让；主追球者有保持时间与切换评分优势。
- 只读验证：`--import`、新增脚本 `--check-only`、`pitch.tscn` 600 帧 headless smoke；仅有环境级证书库错误，未见脚本或资源错误；未做弹窗试玩与视觉验收。
- 文档同步：`project_index.md` 第 1 节/目录树/路由表、`docs/match.md` 状态/3.3.2/3.4/3.5/7.9/7.11、`AGENTS.md` 第 5 节、`project_rules.md` 第 1/6 节、`docs/flow.md` 第 5 节、`docs/game_framework.md` 第 4 节。
- 未实现：P3 难度调参、P4 战术接入；AI 实际手感与验收仍需实际对战验证。

## 2026-12-16：下调现有角色攻击力

- 用户要求：现有球员攻击力 100→70、150→85。
- 追加正式决策 D-033（原并发新增的 D-030 与 AI 决策编号冲突，按正式决策表顺延为 D-033）；仅改 `scenes/match/character_table.tres` 中 7 行角色的 `attack_power`，换算规则与默认值不变。
- 只读验证：`--import`、`pitch.tscn` smoke load；未做弹窗与视觉验收。

## 2026-12-16：AI 调试热键与敌方难度参数（P3）

- 用户要求：运行中按 O 切换 `Pitch.ai_debug_enabled`，并接入 P3。
- `Pitch` 增加 `_unhandled_input()`：按 O 切换 AI 调试文本显示，不新增输入映射；调试文本按需创建并在关闭时隐藏。
- P3：`TeamAI` 增加决策刷新间隔与累计时间；`AiController` 增加球速预测误差与确定性瞄准摆动；`WorldView` 增加 AI 活动时间与预测速度缩放参数；`Pitch` 增加 `ai_enemy_reaction_time`、`ai_enemy_prediction_error`、`ai_enemy_aim_error_radians`、`ai_enemy_stat_scale`，仅作用于敌方；默认中性，不改变 P2 行为。
- 击打意图在每次施加后清除，避免反应间隔内重复尝试击打；`TeamAI` 的保持时间按累计时间衰减。
- 只读验证：`--import`、`pitch.tscn` 600 帧 headless smoke，退出码 0；仅有环境级证书库错误；未做弹窗试玩、O 键实际输入验证与难度参数调校。
- 文档同步：`project_index.md` 第 1 节/路由表、`docs/match.md` 状态/7.9/7.11、`AGENTS.md` 第 5 节、`project_rules.md` 第 1/6 节。

## 2026-12-16：球减半、攻击范围统一为体型 1.35 倍并绘制

- 用户要求：球大小改为现在的一半；绘制出角色攻击范围（体型的 1.35 倍）。
- 追加正式决策 D-034，局部修订 D-008 的球尺寸并统一攻击范围倍率。
- `ball_visual.gd` 的 `DIAMETER` 减半，`ball.tscn` 碰撞半径减半并移除旧的放大视觉多边形覆盖，球与球重生点共用新图案。
- `Unit`、`CharacterTemplate`、`UnitProfile` 的 `attack_range_scale` 默认值与 `character_table.tres` 各角色行统一为 1.35。
- `Unit._draw()` 新增 `_draw_attack_range()`：按实际攻击范围半径绘制半透明填充与描边，颜色取 `health_bar_color`。
- 文档同步：`design_decisions.md`、`match.md` 3.4/3.5、`project_index.md`。
- 只读验证：`--import`、`pitch.tscn` smoke load；未做弹窗与视觉验收。

## 2026-12-16：球改半大、攻击范围为体型 1.6 倍、角色新增体型倍率

- 用户要求：球视觉直径 16、碰撞半径 8；攻击范围统一为体型 1.6 倍；所有角色攻击范围由体型决定；给角色增加体型倍率（1、0.9、1.1、1.2），分配方式由用户选择“随机”。
- 追加正式决策 D-035，更新 D-034 的球尺寸与攻击范围倍率；D-034 标记为 `SUPERSEDED`。
- `ball_visual.gd` 的 `DIAMETER` 改为 16，`ball.tscn` 碰撞半径改为 8。
- `character_template.gd`、`unit_profile.gd` 移除 `attack_range_scale`，新增 `body_scale` 并在快照中拷贝；`pitch.gd` 改为写入 `body_scale`。
- `unit.gd` 新增 `body_scale` 与 `_sync_body_scale()`：按场景基础半径生成各自碰撞形状并缩放 `Visual`；攻击范围半径 = 基础体型半径 × `body_scale` × `attack_range_scale`；`attack_range_scale` 默认改为 1.6。
- 角色表随机分配结果：Alex 1.2、Ben 0.9、Chris 1、David 1.2、Emma 1、Frank 1.1、Grace 0.9、Henry 1、Ivy 1.1、Jack 1.2；所有行的 `attack_range_scale` 移除，写入 `body_scale`。
- 文档同步：`design_decisions.md`、`match.md` 3.3.1/3.4/3.5、`project_index.md`。
- 只读验证：`--import`、`pitch.tscn` smoke load；未做弹窗与视觉验收。

## 2026-12-16：球员移动速度减半

- 用户要求：球员速度值统一设置为现在的一半。
- 追加正式决策 D-036。
- `unit.gd` 与 `character_template.gd` 的 `move_speed` 默认值减半；`character_table.tres` 中各角色显式配置的 `move_speed` 同步减半（未单独配置的 Alex 沿用减半后的默认值），角色间相对速度差保留。
- 文档同步：`design_decisions.md`、`history.md`；其余文档只写参数名，无需改数值。
- 只读验证：`--import`、`pitch.tscn` smoke load；未做弹窗与视觉验收。

## 2026-12-16：角色攻击时闪白并按冷却时长渐变恢复

- 用户要求：角色攻击的时候闪白，渐变恢复，恢复时间等于 cd。
- 追加正式决策 D-037。
- `unit.gd` 记录角色正常外观颜色与闪白补间；`try_strike()` 进入冷却时启动闪白，`strike_cooldown` 时长内从白色渐变回正常颜色；`reset_state()` 与重新着色会立即结束闪白。
- `pitch.gd` 的 `_tint()` 改走 `Unit.set_body_color()`，保证敌方颜色是闪白恢复的目标色；玩家与 AI 单位共用同一逻辑。
- 文档同步：`design_decisions.md`、`match.md` 3.5、`project_index.md`。
- 只读验证：`--import`、`pitch.tscn` smoke load；未做弹窗与视觉验收。

## 2026-12-16：AI 根据局面选择踢球方向

- 用户要求：AI 不能只会朝前踢，要根据情况判断踢球方向。
- 追加正式决策 D-038。
- `ai_controller.gd` 增加踢球方向候选与评分：射门、队友传球、边路空当（解围/推进）；按前进收益、远离本方球门、线路/落点对手密度与类型权重选向；过滤直指本方球门的方向，守门员不射门且其非射门方向不直指对方球门；保留确定性瞄准误差。
- `pitch.gd` 增加 `ai_shot_range`、`ai_pass_range`、`ai_kick_lane_clearance` 并注入所有 AI 控制器；新增参数沿用同一 AI 分组。
- 文档同步：`design_decisions.md`、`match.md` 6.2/7.11、`game_framework.md` 9.3、`project_index.md`。
- 只读验证：`--import`、`pitch.tscn` 600 帧 headless smoke，退出码 0；仅有环境级证书库错误；未做弹窗试玩，方向选择的实际效果待试玩调整。

## 2026-12-16：取消守门员解围不得直指对方球门的限制

- 用户要求：去掉“守门员的传球/解围方向也不能直指对方球门，避免门将直接得分”的限制。
- 追加正式决策 D-039，取消 D-038 中该守门员方向限制。
- `ai_controller.gd` 的 `_can_kick_toward()` 删除门将非射门方向的额外过滤；所有 AI 仍过滤直指本方球门的方向，守门员仍不选择射门候选。
- 文档同步：`design_decisions.md`、`match.md` 6.2/7.11、`game_framework.md` 8.2、`project_index.md`。
- 只读验证：`--import`、`pitch.tscn` 600 帧 headless smoke，退出码 0；仅有环境级证书库错误；未做弹窗试玩。

## 2026-12-16：确认地形与地图预设，并写下地形下的 AI 方案

- 用户确认：墙影响球员与球；屏障只影响球不影响球员；比赛使用多个地图预设；地图由随机数确定后进入准备阶段，准备阶段显示地图名称。追加正式决策 D-040、D-041。
- `match.md` 新增 3.10 与 7.12（均为基线提案）：地图预设与墙/屏障语义、球员可走层与球可通层分离、地图数据/寻路/球路预测与踢球候选的地形感知方案；同步修订 7.1/7.8 的“不使用寻路”前提。
- `flow.md` 新增第 6 节：进入准备前随机选图、准备界面显示地图名称、开始比赛时复用同一预设；`game_framework.md` 的 AI 基线同步加入地形引用的说明。
- 待确认：地图随机是否使用 Run 种子流、是否每场重新选图、各预设是否共享尺寸/球门/重生点、是否显示完整布局。
- 本轮只新增/修改文档与正式决策，没有新增或修改游戏代码；地形、地图预设与寻路尚未实现。

## 2026-12-16：确认每场重选地图、Run 种子与共用场地

- 用户确认：每场重新选地图；地图随机使用 Run 种子；所有地图预设只改变内部墙/屏障布局，共用球场尺寸、左右球门与六个重生点。追加正式决策 D-042。
- `match.md` 3.10、`flow.md` 第 6 节、`run.md` 8.1 同步：每次进入准备阶段推进 Run 种子派生的独立地图随机流，不消耗队伍生成流；同一 Run 种子与比赛顺序可复现地图序列；预设不改场地结构。
- 尚未实现：地图预设、随机选图、准备界面地图名称、墙/屏障碰撞层与 AI 地形查询。
- 本轮只改文档与正式决策，没有新增或修改游戏代码。

## 2026-12-16：实现地图预设、地形碰撞、Run 种子选图与 AI 地形寻路

- 用户明确说“开始实现”后，按 D-040～D-042 落地地图与地形方案。
- 新增 `MapPreset`、`MapTable` 与共享 `scenes/match/map_table.tres`、三张预设资源（标准球场、中央石墙、屏障走廊）；预设只配置内部墙/屏障格。
- 新增 `MapTerrain`：运行时绘制并生成碰撞；墙在碰撞层 1 同时阻挡球员与球，屏障在碰撞层 4 只阻挡球；球碰撞掩码改为 9，保留墙/球门层 1。
- 新增 `TerrainMap`：15×9 格地形查询；球员可走层只排除墙（AStarGrid2D 寻路），球可通层同时排除墙与屏障；`WorldView` 增加地形查询、下一路点与球路线检查，拦截预测加入内部墙/屏障近似反弹。
- `Pitch.configure_map()` 接入当前预设与调试默认地图；`RunState` 增加独立地图随机流与 `roll_next_map_index()`；`flow` 每场准备前抽图，`match_prepare` 新增 `%MapLabel` 显示地图名称。
- AI 踢球候选加入球路线过滤与绕圈兜底；门将方向限制按 D-039 保持取消。
- 文档同步：`project_index.md`、`docs/match.md`、`docs/flow.md`、`docs/run.md`、`docs/game_framework.md`、`AGENTS.md`、`project_rules.md`。
- 只读验证：`--import`、`pitch.tscn` 600 帧与 `game_flow.tscn` 60 帧 headless smoke，退出码均 0；仅有环境级证书库错误。未做弹窗试玩与视觉验收；地图选择/准备界面显示的实际点击流程与屏障碰撞手感仍待试玩确认。

## 2026-12-16：地图预设支持不同尺寸

- 用户要求：加入不同尺寸的地图；每张地图独立，不做尺寸与障碍布局的排列组合。追加正式决策 D-043，局部修订 D-042 的共用尺寸部分。
- `MapPreset` 新增 `width_cells`/`height_cells`；新增完整独立预设“紧凑球场”与“开阔球场”，原有三张 15×9 预设保留。
- `MapTerrain` 改为按预设尺寸生成外围墙环、内部墙/屏障与碰撞，清空并隐藏场景内旧固定外墙层；`Pitch` 按预设重算内部场地矩形、球门、球重生点与六个重生点，`field_bounds` 改为运行时派生值。
- `TerrainMap` 按预设网格尺寸配置 A*；`WorldView` 与 `AiController` 的球门开口判断改用固定 5 格球门开口，不再依赖 15×9 比例；AI 的移动和踢球查询随场地尺寸工作。
- 文档同步：`design_decisions.md`、`docs/match.md`、`project_index.md`、`AGENTS.md`、`project_rules.md`。
- 只读验证：`--import`、`pitch.tscn` 600 帧与 `game_flow.tscn` 60 帧 headless smoke，退出码均 0；仅有环境级证书库错误。未做弹窗试玩与视觉验收；新尺寸地图的镜头、外墙与重生点实际观感待试玩确认。

## 2026-12-16：AI 踢球决策更偏进攻

- 用户反馈：AI 太爱传球，拿到球能进攻也传给队友。
- `ai_controller.gd` 的 `_score_kick_option()` 调整评分权重：提高前进收益权重，提高射门类型加分与近距离额外加分，降低线路/落点安全权重；传球类型改为小幅减分，空当推进改为小幅加分。
- 文档同步：`docs/match.md` 7.11。
- 未做弹窗试玩；实际进攻/传控比例待试玩调整。

## 2026-12-16：AI 增加强突候选

- 用户要求：AI 除了找角度，也可以朝会被对手挡住的方向推进或射门，利用对方攻击冷却与失误强行突破；但 AI 不得直接计算对手攻击冷却。
- `ai_controller.gd` 新增 `KickKind.BREAKTHROUGH` 与对应候选：位于球前方的对手位置进入候选，仍经地形/本方球门过滤；评分只使用位置、线路与落点安全度，不读取 `strike_ready` 等冷却信息；类型只给较小加分，因此优先正常角度，没有更好角度时才考虑强突。
- 调试状态新增“强突”。
- 文档同步：`docs/match.md` 7.11、`docs/history.md`。
- 未做弹窗试玩；强突出现频率与收益待试玩调整。

## 2026-12-16：AI 出脚加入时机与触球质量

- 用户反馈：AI 碰球瞬间就完美击球不够真实；希望加入失误，且球路越稳定越不容易失误。
- `Pitch` 跟踪球路稳定度：球突然变向（反弹/被踢）后降至低位，再随时间恢复；通过 `WorldView.ball_path_stability` 提供给 AI。
- `AiController` 增加出脚等待与触球质量：球进入攻击范围后先等待，优先在舒适核心且球路稳定或球向外飞离时出脚，超过上限则强行出脚；质量由球路稳定度、球速与球在范围中的位置决定，并映射为确定性方向误差与击球力量倍率。
- `AiIntent` 增加 `power_scale`，`Unit.try_strike(direction, power_scale)` 支持按倍率缩放击球初速；玩家默认仍为 1。
- `Pitch` 新增 `ai_contact_*` 与 `ai_ball_speed_reference` 参数并注入所有 AI。
- 文档同步：`docs/match.md` 7.11、`project_index.md`、`docs/history.md`。
- 只读验证：5 个改动脚本 `--check-only` 退出码 0；`pitch.tscn` 300 帧 headless smoke 退出码 0；未做弹窗试玩。

## 2026-12-16：副前锋改为三态选位

- 用户反馈：两名前锋主攻表现很好，但副职责前锋很呆，尤其在大图。
- `AiController._update_support()` 不再用 home 固定偏移：按球权倾向与进攻进度切换到前插、抢二点/抢点、回收保护三种状态。
- 前插按场地比例决定深度与横向通道，并用前进收益、队友间距、落点空当、传球线路和本方球门安全度评分选点；抢二点站到对方球门前并跟随球的位置；回收退到球与本方球门之间并向中路靠拢。
- 目标按 `support_hold_time` 保持，避免每帧抖动；调试状态显示前插/抢二点/回收。
- `Pitch` 新增 `ai_support_depth_fraction`、`ai_support_width_fraction`、`ai_support_cover_fraction`、`ai_support_rebound_depth_fraction`、`ai_support_hold_time`，并调整 `ai_support_advance` 为前插最小深度。
- 文档同步：`docs/match.md` 7.11、`project_index.md`、`docs/history.md`。
- 只读验证：改动脚本 `--check-only` 退出码 0；`pitch.tscn` 300 帧 headless smoke 退出码 0；未做弹窗试玩。

## 2026-12-17：门将防守改为动态纵深与封角

- 用户反馈：敌人门将球到身后仍在前面不后退，需要判断局势靠前或靠后站接球。
- `AiController._update_goalkeeper()` 不再用出生点单向计算推进；纵深由球到本方球门线的距离与 `keeper_depth_ratio` 决定，受 `keeper_advance_limit` 限制，并支持向门线回收。
- 横向改为取门将球门到球的连线在当前纵深的交点；球朝本方球门运动时按 `keeper_threat_depth_scale` 回收；球越过门将到身后时直接退到门线附近。
- 增加射门预测：按球速与减速估算到达门线的 y，若进入球门开口且线路无遮挡，则退到门线对应拦截点。
- `Pitch` 新增 `ai_keeper_depth_ratio`、`ai_keeper_threat_depth_scale`、`ai_keeper_target_hold_time`；目标按保持时间更新，球到身后或朝球门运动时立即重新判断。
- 调试状态新增“退防”。
- 文档同步：`docs/match.md` 7.11、`project_index.md`、`docs/history.md`。
- 只读验证：改动脚本 `--check-only` 退出码 0；`pitch.tscn` 300 帧 headless smoke 退出码 0；未做弹窗试玩。

## 2026-12-17：AI 反应与出脚恢复

- 用户反馈：双方前锋经常同步行动并叠在一起；踢球者刚把球踢出，不应立刻与对手或队友同时重新反应。
- `Unit` 新增 `struck(striker, hit_ball)` 信号；`Pitch` 记录球事件序号与最近踢球者，并写入 `WorldView`。
- `AiController` 新增个人反应计时：检测球事件后，按 `ai_reaction_time` 加按出生点槽位、职责、队伍生成的确定性错开量延迟响应；反应期间沿用上一帧移动方向，不重新选位或击打。
- 踢球者进入更长的 `ai_kick_recovery_time` 出脚恢复，期间停止并暂停追球；`TeamAI` 选主追球者时排除恢复中的前锋，当前主追球者恢复时允许立即切换。
- 该机制同时作用于双方队伍，不使用随机数，也不读取对手冷却。
- `Pitch` 新增 `ai_reaction_time`、`ai_reaction_spread`、`ai_kick_recovery_time`；调试状态新增“反应中”“出脚恢复”。
- 文档同步：`docs/match.md` 7.11、`project_index.md`、`docs/history.md`。
- 只读验证：5 个改动脚本 `--check-only` 退出码 0；`pitch.tscn` 300 帧 headless smoke 退出码 0；未做弹窗试玩。

## 2026-12-17：去掉出脚恢复，只保留 AI 反应错开

- 用户反馈：出脚恢复让游戏节奏变慢、角色笨重。
- 移除 `AiController` 的 `kick_recovery_time`、`_kick_recovery_left` 与“出脚恢复”状态；踢球者不再单独暂停追球，与其他单位一样只走普通反应延迟。
- `TeamAI` 恢复为只按距离与保持时间选择主追球者，不再排除恢复中的前锋。
- `Pitch` 移除 `ai_kick_recovery_time`；`WorldView` 与 `Pitch` 移除不再使用的 `ball_last_kicker`，保留 `Unit.struck` 与 `ball_event_id` 供反应机制使用。
- 文档同步：`docs/match.md` 7.11、`project_index.md`、`docs/history.md`。
- 只读验证：改动脚本 `--check-only` 退出码 0；`pitch.tscn` 300 帧 headless smoke 退出码 0；未做弹窗试玩。

## 2026-12-17：前锋更靠近球门更积极射门，门将主动接短距离球

- 用户要求：前锋越靠近球门越积极射门；敌方守门员应更积极接短距离移动就能到的球。
- `AiController` 新增 `shot_proximity_bonus`，射门候选的前进距离加分由固定值改为按球离对方球门的接近程度乘以该权重；新增 `Pitch.ai_shot_proximity_bonus`。
- 门将选点新增短距离接球：球未被预判射门且不在身后时，用 `find_intercept_position` 判断可否短距离接到；接球点距球门线不超过 `keeper_challenge_depth`、距当前位置不超过 `keeper_challenge_range` 时直接去接球位置，调试状态显示“接球”。
- `Pitch` 新增 `ai_keeper_challenge_range`、`ai_keeper_challenge_depth`。
- 文档同步：`docs/match.md` 7.11、`project_index.md`、`docs/history.md`。
- 只读验证：改动脚本 `--check-only` 退出码 0；`pitch.tscn` 300 帧 headless smoke 退出码 0；未做弹窗试玩。

## 2026-12-17：门将出球更谨慎，增加侧向与斜向出口

- 用户要求：守门 AI 更谨慎地考虑出球路线，前方不安全时考虑上下或斜向出球。
- `AiController` 新增门将专用空当候选 `_keeper_space_targets()`：与球同深的上下侧向、向前斜向、深斜向和回撤斜向；门将评分时线路与落点安全度权重按 `keeper_route_safety_weight` 放大。
- 门将仍不选择射门候选、不直指本方球门，传球与线路过滤沿用现有规则。
- `Pitch` 新增 `ai_keeper_route_safety_weight`。
- 文档同步：`docs/match.md` 7.11、`project_index.md`、`docs/history.md`。
- 只读验证：改动脚本 `--check-only` 退出码 0；`pitch.tscn` 300 帧 headless smoke 退出码 0；未做弹窗试玩。

## 2026-12-17：门将身后球也允许短距离接球

- 用户反馈：球在门将背后上下弹时，门将只跟着上下移动却接不到球。
- 门将选点中，短距离接球判断不再跳过球在身后的情况：球不在预判射门轨迹上时，若预测拦截点满足 `ai_keeper_challenge_range` 与 `ai_keeper_challenge_depth`，门将直接前往接球点；接不到才退回门线附近按球位横向封堵。
- 射门预判仍优先于接球判断；接球点仍受预测误差影响。
- 文档同步：`docs/match.md` 7.11、`docs/history.md`。
- 只读验证：改动脚本 `--check-only` 退出码 0；`pitch.tscn` 300 帧 headless smoke 退出码 0；未做弹窗试玩。

## 2026-12-17：对手改为从预设队伍中抽取

- 用户要求：做一些预设队伍，每场对手从预设队伍中抽取，不再随机抽取个体。追加正式决策 D-053。
- 新增 `TeamPreset`、`TeamTable`、共享 `scenes/match/team_table.tres` 与 4 支独立队伍资源（铁壁队、疾风队、烈焰队、全能队）；角色按 id 引用角色模板表，`character_ids` 顺序即门将/前锋槽位顺序。
- `RunState` 新增从 `run_seed` 派生的独立对手队伍随机流与 `roll_next_opponent_index()`；`flow` 每场准备前抽队伍并显示队伍名与成员；`Pitch.configure_opponent_team()` 接收预设并按槽位生成敌方。
- 直接打开球场调试、未传入预设队伍时仍按角色模板表逐个随机，作为调试回退。
- 文档同步：`design_decisions.md`、`docs/run.md`、`docs/flow.md`、`docs/match.md`、`project_index.md`、`docs/history.md`。
- 只读验证：`--import`、`pitch.tscn` 120 帧与 `game_flow.tscn` 60 帧 headless smoke、6 个改动/新增脚本 `--check-only` 退出码均为 0；仅有环境级证书库错误；未做弹窗试玩。

## 2026-12-18：AI 接入其余四个技能并完善玩家侧表现

- 用户要求：飞弹的技能释放已大致没问题，完善剩下的重拳、加速、跳跃、屏障；本轮选择 AI 与玩家侧都做。追加正式决策 D-056、D-057。
- `AiController` 新增 S2 技能评估：每帧按飞弹→屏障→重拳→跳跃→加速顺序评估，最多写入一个技能意图；重拳选重拳范围内贴近球的敌方目标并按前摇预判位置，屏障在球朝本方球门运动且屏障落在来球线路时施放，跳跃在步行路线被阻挡且落点能缩短到目标距离时使用，加速在到移动目标较远时使用。
- 技能决策记录改为按技能名分键去重，`debug_skill_decision` 按栏位拼接各技能摘要，事件里的 `skill` 字段写入实际技能名；7.15 与 7.13/7.14 的“仅飞弹记录/释放”说明同步更新。
- `Pitch` 新增 AI 参数 `ai_heavy_punch_ball_range`、`ai_speed_boost_min_distance`、`ai_jump_min_gain`、`ai_barrier_threat_distance`、`ai_barrier_min_ball_speed` 并注入控制器；敌方 AI 复用瞄准误差与预判误差，不使用随机数。
- 角色模板调整：Chris 装备加速与跳跃，Ben 装备重拳与加速，David 装备屏障与重拳；`Unit` 为加速生效增加体型外占位环、为跳跃空中增加起点轨迹与落点圈（只改 `_draw`，不新增素材或输入）。
- 文档同步：`design_decisions.md`（D-056、D-057）、`docs/match.md`（3.5.2、7.13～7.15、新增 7.17）、`project_index.md`（第 1 节技能与 AI 现状）、`docs/history.md`。
- 只读验证：`--import` 成功；`ai_controller.gd`、`pitch.gd`、`unit.gd` 的 `--check-only` 退出码均为 0；`pitch.tscn` 600 帧与 `ai_observation.tscn` 600 帧 headless smoke 退出码均为 0，`ai_observation.tscn` 另以固定 60 FPS 跑 3600 帧及最终改动后 1200 帧退出码 0 且无 `ERROR` / `SCRIPT ERROR`；未做弹窗试玩与视觉验收。

## 2026-12-18：玩家技能按住预览、松开释放

- 用户要求：按下技能按键、还没放开时可以看到预览，所有技能都有，用半透明表示。追加正式决策 D-058。
- `Player` 输入语义改为：按下右键或 Shift 进入瞄准并显示预览，按住期间方向跟随鼠标，松开同一按键时按当前朝向调用 `try_use_skill()`；短按在松开帧释放；行动锁定、重新开球、切换为 AI 控制时清除瞄准且不释放。
- 新增 `SkillPreview`（`scripts/match/skill_preview.gd`）作为玩家子节点，按技能的 `icon_color` 以半透明绘制：飞弹为瞄准虚线与末端圈（地形阻挡时二分查找可通行距离）、重拳为命中矩形、加速为自身范围圈、跳跃为地形校验落点轨迹、屏障为施放位置矩形；只做绘制，不参与判定。
- 文档同步：`docs/design_decisions.md`（D-058）、`docs/match.md`（3.5.2、输入表）、`project_index.md`（第 1 节、目录树、输入映射）、`docs/history.md`。
- 只读验证：`--import` 成功；`player.gd`、`skill_preview.gd` 的 `--check-only` 退出码均为 0；`pitch.tscn` 与 `ai_observation.tscn` 各 600 帧 headless smoke 退出码均为 0 且无 `ERROR` / `SCRIPT ERROR`；按住/松开与预览的实际观感需窗口试玩确认。

## 2026-12-18：地图编辑器镜像、手动重生点与弹力墙

- 用户要求：地图编辑器增加中心对称镜像（默认打开）；手动放置球重生点与角色重生点、未放置时用默认位置；球重生点可多个并在每次开球随机选一个；新增普通与斜面弹力墙，暂用粉色纯色块，球碰到加速、对人不影响。追加正式决策 D-059；用户选择角色重生点按左半场我方/右半场敌方分配，镜像作用于全部可编辑元素，弹力墙按固定值增加球速。
- `MapPreset` 新增整格/四向斜面弹力墙数组、手动球重生点与角色重生点数组，以及中心对称镜像的格子与斜面朝向换算；编辑器新增对应笔刷、粉色弹力墙绘制、重生点标记与默认开启的镜像开关，擦除、尺寸裁剪与保存排序覆盖全部新数组。
- `MapTerrain` 新增粉色弹力墙（碰撞层 4、只挡球）并把弹力墙碰撞体标记给球；`Ball` 在反射后按 `bounce_wall_speed_bonus` 固定加速；`TerrainMap`/`WorldView` 把弹力墙纳入球的可通性与预测，球员可走层仍忽略屏障与弹力墙。
- `Pitch` 按地图手动重生点重建球与六个角色重生点，球重生点每次开球随机选择；角色重生点按左右半场归属队伍、按槽位排序并用默认位置补齐。
- 文档同步：`docs/design_decisions.md`（D-059）、`docs/match.md`（3.3.2、3.4、3.8、3.9、3.10、7.12）、`project_index.md`（第 1 节与目录树）、`docs/history.md`。

## 2026-12-18：地图编辑器重生点编号、镜像重建与笔刷分类

- 用户要求：角色重生点显示数字编号，1 为守门员（我方为玩家）；开启镜像时修改边界以左半边为准更新镜像；笔刷按“墙/弹力墙（+ 屏障）- 方块/斜面”分类，选中斜面后滚轮切换方向。追加正式决策 D-060。
- 编辑器在角色重生点标记上按双方各自槽位绘制编号（我方与敌方均从 1 起，1 为门将位）；新增笔刷类型与形状两级选择，原四个方向的斜面按钮合并为形状=斜面后滚轮切换方向，并显示当前方向；屏障只有方块。
- 镜像开启时应用尺寸先裁剪越界格，再以左半边（奇数宽度含中列）为准、按中心旋转 180° 重建右半边，覆盖墙、屏障、弹力墙、普通/弹力斜面与两类重生点。
- 文档同步：`docs/design_decisions.md`（D-060）、`docs/match.md`（3.3.2、3.10）、`project_index.md`（第 1 节）、`docs/history.md`。
- 只读验证：`map_editor.gd --check-only` 退出码 0；`map_editor.tscn` headless 10 帧 smoke 退出码 0，无 `ERROR` / `SCRIPT ERROR`；本轮未改运行时脚本，未做窗口试玩。

## 2026-12-18：作者工具统一迁入 tools 目录

- 用户要求：地图编辑器、AI 观察场这类工具单独放在一个地方，便于人工打开。追加正式决策 D-061。
- 将 `map_editor.tscn`、`ai_observation.tscn` 从 `scenes/match/` 迁到 `scenes/tools/`；对应 `map_editor.gd`、`ai_observation.gd` 及其 `.uid` 从 `scripts/match/` 迁到 `scripts/tools/`；更新两个场景的脚本引用路径。
- 布局约定同步到 `AGENTS.md`、`project_rules.md`、`project_index.md`：作者工具统一在 `scenes/tools/` 与 `scripts/tools/` 镜像目录，不混入游戏模块目录、不参与正式流程。
- 文档同步：`docs/design_decisions.md`（D-061）、`docs/match.md`（3.10、7.16）、`project_index.md`（第 1、2、3.1 节）、`docs/history.md`。
- 只读验证：`--import` 成功；迁移后的 `map_editor.gd`、`ai_observation.gd` 的 `--check-only` 退出码均为 0；`scenes/tools/map_editor.tscn` 与 `scenes/tools/ai_observation.tscn` headless 10 帧 smoke 退出码均为 0，无 `ERROR` / `SCRIPT ERROR`；未做窗口试玩与视觉验收。

## 2026-12-18：地图编辑器新增圆柱/圆角形状、半透明预览与保存裁剪

- 用户要求：角色重生点过多时多余的不保存；当前绘制物体加入半透明预览；新增 1 格圆柱和四向圆角墙（半径 1 格）；“形状”行移到“类型”下一行。追加正式决策 D-063；用户确认圆角墙为格内四分之一圆实心，并明确圆柱与圆角属于所有类型（墙/弹力墙/屏障）都可选的形状。
- `MapPreset` 为墙/屏障/弹力墙三种材质补齐方块、四向斜面、圆柱与四向圆角墙数据与几何辅助；`MapTerrain` 按材质层生成对应形状的可见图形与碰撞，墙类同时阻挡球员与球，屏障与弹力墙只阻挡球。
- `TerrainMap`/`WorldView` 的球员可走、球可通、寻路、踢球线路与拦截预测接入圆柱和圆角墙几何；弹力类形状仍计入固定加速。
- 编辑器工具栏改为“类型”行与下一行“形状”行，形状含方块/斜面/圆柱/圆角；鼠标所在格及镜像格显示当前笔刷的半透明预览；保存时每方只保留按槽位排序的前 3 个角色重生点。
- 文档同步：`docs/design_decisions.md`（D-063）、`docs/match.md`（3.3.2、3.10、7.12）、`project_index.md`（第 1、2 节）、`docs/history.md`。
- 只读验证：`--import` 成功；`map_preset.gd`、`map_terrain.gd`、`terrain_map.gd`、`world_view.gd`、`pitch.gd`、`map_editor.gd`、`ai_observation.gd` 的 `--check-only` 退出码均为 0；`pitch.tscn`、`scenes/tools/map_editor.tscn`、`scenes/tools/ai_observation.tscn` headless 10 帧 smoke 退出码均为 0，无 `ERROR` / `SCRIPT ERROR`；现有地图未含新形状，未做窗口试玩与视觉验收。

## 2026-12-18：地图编辑器地图增删与地图池标签

- 用户要求：地图编辑器新增增加、删除地图功能；可以给地图增加标签，以此构成地图池；地图池有多个，每张地图可有多个标签并属于不同池；游戏中抽取地图时只从指定的地图池抽取。追加正式决策 D-065；用户选择“Run 数据提供地图池字段、由外部指定，未指定时退回全部地图”。
- `MapPreset` 新增 `tags: Array[StringName]`；`MapTable` 新增 `get_maps_by_tag()` 与 `get_all_tags()`；`RunState` 新增 `map_pool_tag`；`game_flow._roll_next_match_map()` 先按池过滤再从池内抽索引，指定池为空时报错。
- 地图编辑器工具栏新增“地图信息”行，可编辑 ID、名称；标签按钮打开编辑窗口，可在列表中逐个添加/删除多个标签；新增地图写入 `scenes/match/maps/` 并追加到地图表，删除地图从地图表与磁盘移除且至少保留一张；新增地图与删除地图都有确认/失败处理。
- 文档同步：`docs/design_decisions.md`（D-065）、`docs/match.md`（3.10）、`docs/flow.md`（第 4、6 节）、`docs/run.md`（第 0、8.1 节）、`project_index.md`（第 1、2 节）、`docs/history.md`。
- 只读验证：`--import` 成功；`map_preset.gd`、`map_table.gd`、`run_state.gd`、`game_flow.gd`、`map_editor.gd` 的 `--check-only` 退出码均为 0；`game_flow.tscn`、`pitch.tscn`、`scenes/tools/map_editor.tscn` headless 10 帧 smoke 退出码均为 0，无 `ERROR` / `SCRIPT ERROR`；未做窗口试玩、按钮交互与地图池实际抽取验证。

## 2026-12-18：门将 AI 边界抖动、提前接球与踢球者反应

- 用户反馈：球离球门很远时门将在防守边界抽搐；能提前接球时却沿球路向后退；自己刚踢出的球也要等明显反应时间。
- 门将目标改为每帧重算，并按距离比例平滑减速接近，移除 `ai_keeper_target_hold_time` 与 `AiController.keeper_target_hold_time`；球已远到纵深被限制在最大前压边界时不按球速做威胁回收，避免在边界来回抽动。
- 门将提前接球判断提到射门预判之前；球朝本方球门运动时只接受比当前位置更远离球门的接球点，接不到就交给门线退防，不再沿球路倒追。
- `Pitch` 通过 `WorldView.ball_last_kicker` 标记最近真正踢中球的单位；踢球者本人不进入反应延迟，下一帧即可按新球路行动，其他单位仍按延迟响应。
- `Unit.move_in_direction` 保留不超过 1 的方向长度作为速度倍率，供门将平滑接近目标；玩家键盘输入维持原速。
- 文档同步：`docs/match.md` 7.11、`project_index.md` 第 1 节、`docs/history.md`。
- 只读验证：`--import` 成功；`ai_controller.gd`、`pitch.gd`、`unit.gd`、`world_view.gd` 的 `--check-only` 退出码均为 0；`pitch.tscn` headless 120 帧 smoke 退出码 0 且无 `ERROR` / `SCRIPT ERROR`；未做弹窗试玩与视觉验收。

## 2026-12-18：生命自动恢复与失衡状态

- 用户要求：角色受击后一段时间未再扣血则缓慢恢复生命；生命值归零进入失衡，角色仍可正常比赛，但受击击退距离大幅增加（包括归零的那一次），生命值最低为 0；失衡状态下持续一段时间不受攻击则退出失衡并快速恢复生命值。追加正式决策 D-066，补充 D-022 并明确归零后的处理为“进入失衡、不触发离场或结算”。
- `Unit` 新增 `health_regen_delay`、`health_regen_per_second`、`imbalance_knockback_multiplier`、`imbalance_recovery_delay`、`imbalance_recovery_per_second`；`take_damage()` 在归零时进入失衡，`take_heavy_hit()` 在伤害结算后按是否失衡放大击退速度（击退时长不变，距离同比例增加），并重置恢复等待。
- 未失衡时，距上次受击超过恢复延迟后缓慢回血；失衡期间不缓慢回血，持续未受击达到解除延迟后退出失衡并进入快速恢复，回满或再次受击时结束快速恢复。新增只读接口 `is_imbalanced()`；`reset_health()` 清除失衡与恢复计时，重新开球仍恢复满血。
- 所有技能的重攻击仍统一经 `Unit.take_heavy_hit()` 或 `take_damage()` 结算，因此无需改动各技能资源与场景数值；未新增视觉反馈、输入映射或 HUD 元素。
- 文档同步：`docs/design_decisions.md`（D-066）、`docs/match.md`（3.5）、`project_index.md` 第 1 节、`docs/history.md`。
- 只读验证：`unit.gd --check-only` 退出码 0；`--import` 成功；`pitch.tscn` 120 帧 headless smoke 退出码 0，无项目脚本错误（仅有环境级证书库错误）；未做窗口试玩、实际受击/回血手感验证与视觉验收。

## 2026-12-18：进球回位时立即重置角色状态

- 用户要求：进球后角色位置重置的时候，就重置状态。追加正式决策 D-067，明确角色状态与回位同时重置，而非等到开球倒计时结束。
- `Pitch._finish_goal_reaction()` 在冻结实体后立即对所有单位调用 `reset_health()`，清除失衡与恢复计时；`reset_state()` 仍由 `_freeze_entities()` 同时执行。`_finish_kickoff()` 移除重复的角色生命值重置，只保留球门生命值恢复与角色位置最终对齐。
- 球门生命值与碰撞仍在开球倒计时结束时恢复；技能冷却仍不重置。
- 文档同步：`docs/design_decisions.md`（D-067）、`docs/match.md`（3.5、3.8、3.9）、`project_index.md` 第 1 节、`docs/history.md`。
- 只读验证：`pitch.gd --check-only` 退出码 0；`--import` 成功；`pitch.tscn` headless 120 帧 smoke 退出码 0，无项目脚本错误；未做窗口试玩与视觉验收。

## 2026-12-18：赛前准备三栏与上场队员选择

- 用户要求：赛前准备左侧表格显示队伍全部队员，中间按地图绘制略缩图，右侧显示球员详细信息；可从队伍选择每个位置的上场队员，位置自动沿用上一场选择，未分配的位置留空。追加正式决策 D-068。
- `RunState` 新增 `lineup` 与 `set_lineup_slot()`/`get_lineup_profile()`/`get_profile_by_id()`；位置顺序为门将、前锋上、前锋下，同一名队员只占一个位置，选人写回 Run 并在整轮 Run 内沿用，新 Run 起始为空。
- `match_prepare` 场景重做为三栏：左栏 `Tree` 队员表与位置下拉框，中栏新增 `MapPreview`（`scripts/flow/map_preview.gd`）按 `MapPreset` 绘制略缩图，右栏显示选中队员的数值与技能；`show_run` 改为接收 `MapPreset`。
- `Pitch` 我方生成改为按 `RunState.lineup` 逐槽位生成：空位置不生成；玩家本人的 profile 被选入时生成 `Player` 并由键鼠操控，其余由 `Unit` 生成并交给 AI；观察场与未传入 Run 的调试路径保持原行为。
- 文档同步：`docs/design_decisions.md`（D-068）、`docs/flow.md`（第 2～6、8 节）、`docs/run.md`（第 0 节）、`docs/match.md`（2.2、3.3.2、3.5.1、3.7、3.10、7.7、7.11）、`project_index.md`（第 1、2、5 节）、`docs/history.md`。
- 只读验证：`map_preview.gd`（首次需先 `--import` 注册新全局类）、`match_prepare.gd` 的 `--check-only` 退出码 0；`match_prepare.tscn` 与 `pitch.tscn` headless smoke 退出码 0；未做窗口试玩、实际选人交互与视觉验收。

## 2026-12-18：赛前准备改为头像列表、可点击重生点与上场按钮

- 用户要求：左栏只显示角色头像和名字；地图略缩图显示可交互的双方角色重生点并在上方显示角色名，点击后右栏预览对应球员（含对方）；预览增加“上场”按钮，点击后指定位置；取消位置下拉框。追加正式决策 D-069。
- `MapPreview` 新增 `spawn_pressed(is_own, slot)` 信号、`set_roster_names()` 与 `set_selected_own_slot()`；重生点位置改为按与 `Pitch` 相同的规则计算（手动格优先、默认槽位补齐），绘制双方 3 个槽位的角色名并支持点击命中。
- `match_prepare` 左栏改为按钮行（方形首字头像 + 名字），移除位置下拉框与 Tree 队员表；右栏增加 `%TargetLabel` 与 `%AssignButton`，点击我方重生点选中位置并高亮，点击“上场”调用 `RunState.set_lineup_slot()`；敌方槽位可预览但不可上场。
- `game_flow` 的 `show_run` 额外传入当前对手队伍 `TeamPreset`，供地图敌方名字与右栏对手详情使用。
- 文档同步：`docs/design_decisions.md`（D-069）、`docs/flow.md`（第 2～4、6～8 节）、`docs/match.md`（3.10）、`project_index.md`（第 1、2、5 节）、`docs/history.md`。
- 只读验证：`--import` 成功；`map_preview.gd`、`match_prepare.gd` 的 `--check-only` 退出码 0；`match_prepare.tscn` headless smoke 退出码 0，仅环境级证书库错误；未做窗口试玩与点击交互验收。

## 2026-12-18：AI 观察场支持选定地图

- 用户要求：在主分支让 AI 观察工具可以选定地图。追加正式决策 D-074（编号顺延，避开 `feat/exp-level-system` 已用的 D-070～D-073）。
- `ai_observation.gd` 把固定的 `OBSERVATION_MAP_ID` 改为可变的 `_map_id`（默认仍为标准球场），新增 `_maps` 从地图表读取全部非空地图；“对局配置”浮层（原“阵容配置”）新增地图下拉，打开时回显当前地图，点击“应用并重开”读取所选地图并重建 Pitch，取消不改动，重开按钮沿用当前地图；摘要继续显示当前地图名。
- 地图仍经 `Pitch.configure_map()` 交给球场，不改 `Pitch`、地图数据、正式流程、规则、数值与输入映射。
- 文档同步：`docs/design_decisions.md`（D-074）、`docs/match.md`（7.16）、`project_index.md`（第 1、2 节）、`docs/history.md`。
- 只读验证：`--import` 成功；`ai_observation.gd` 的 `--check-only` 退出码 0；`scenes/tools/ai_observation.tscn` headless smoke 退出码 0，无 `ERROR` / `SCRIPT ERROR`；未做窗口试玩与视觉验收。

## 2026-12-18：AI 观察场缩放保持宽高比

- 用户要求：AI 观测视窗随窗口缩放时保持比例，不被压扁或拉长。追加正式决策 D-075。
- `ai_observation.gd` 打开观察场期间把窗口的 `content_scale_aspect` 由 `CONTENT_SCALE_ASPECT_IGNORE` 改为 `CONTENT_SCALE_ASPECT_KEEP`；内容缩放模式与基准尺寸不变，窗口比例不同时多出的区域留空，离开场景仍还原原窗口设置。
- 文档同步：`docs/design_decisions.md`（D-075）、`docs/match.md`（7.16）、`project_index.md`（第 1 节）、`docs/history.md`。
- 只读验证：`ai_observation.gd` 的 `--check-only` 退出码 0；`scenes/tools/ai_observation.tscn` headless smoke 退出码 0，无 `ERROR` / `SCRIPT ERROR`；未做窗口拖拽视觉验收。

## 2026-12-18：赛前准备右栏高度不再撑动整体布局

- 用户反馈：进入准备阶段时三栏与顶/底文字位置不正确，点击地图重生点后才恢复。
- 原因：右栏 `%TargetLabel` 的默认文案换行，使右栏最小高度增大，整个 `Root` 超过默认窗口高度；点击我方重生点后文案变短，布局才重新贴合。
- `match_prepare.tscn`：右栏内容包进纵向 `ScrollContainer`（`%RightScroll`），`%TargetLabel` 改为单行省略显示，默认文案改为“上场位置：未选择”。
- `match_prepare.gd`：`_update_assign_state()` 的默认文案同步为单行。
- 文档同步：`docs/flow.md` 第 8 节、`docs/history.md`。
- 只读验证：`match_prepare.tscn` 无头 smoke load 退出码 0、无 `ERROR` / `SCRIPT ERROR`；未做窗口试玩与视觉验收。

## 2026-12-18：经验值与升级系统

- 用户要求：比赛中攻击到球加 1 经验，球打到球门加 10 经验，进球得分全队加 20 经验；玩家与队友初始 1 级、0 经验，1 级升 2 级需 100 经验，从 2 级开始每级所需经验比上一级多 50。追加正式决策 D-070，并将当前改动合并到 `main` 后从 `main` 新建 `feat/exp-level-system`。
- `UnitProfile` 新增 `level`、`experience`、`get_experience_to_next_level()` 与 `gain_experience()`；经验与等级随 Run 跨比赛保留，升级不修改球员数值。
- `Ball.redirect()` 增加可选攻击者并发出 `attacked` 信号；击打、飞踢、飞弹、范围爆炸与钩子命中球时传入攻击者，由 `Pitch` 统一给玩家队伍攻击者加 1 经验。
- `Pitch` 记录最后攻击者与单位到 `UnitProfile` 的映射；球门每次命中时给最后攻击球的我方球员加 10 经验，我方进球时给 Run `roster` 全体成员加 20 经验。球门命中经验采用同步信号，终局进球也能在结束前结算。
- 左侧成员列表在名字后显示等级；赛前准备右栏为我方队员显示等级与当前经验。
- 文档同步：`docs/design_decisions.md`（D-070）、`docs/match.md`（3.4、3.5、3.5.3、3.7.1、8.3）、`docs/run.md`（第 0、2.2 节）、`docs/flow.md`（第 8 节）、`project_index.md`（第 1、2、5 节）、`docs/history.md`。
- 只读验证：`--import` 成功；`unit_profile.gd`、`ball.gd`、`unit.gd`、`pitch.gd`、`team_member_row.gd`、`skill_missile.gd`、`skill_area.gd`、`skill_hook_projectile.gd`、`match_prepare.gd` 的 `--check-only` 退出码均为 0；`pitch.tscn` 120 帧与 `match_prepare.tscn` 60 帧 headless smoke 退出码均为 0，无项目脚本错误；未做窗口试玩与实际得分经验结算验证。

## 2026-12-18：技能命中不加经验与结算界面显示经验升级

- 用户要求：技能命中球不加经验；比赛结束后结算界面显示获得经验和升级。追加正式决策 D-071，局部修订 D-070 中“攻击到球按击打与技能统一结算 +1”的说明。
- +1 经验改由 `Unit.struck`（普通击打命中球）触发；`Ball.attacked` 与 `Pitch._on_ball_attacked()` 只记录最后攻击者，供球门命中时结算 +10；飞踢、飞弹、范围爆炸与钩子等技能命中球不再增加经验。
- `Pitch` 新增本场起始等级与经验获取累计，`get_match_experience_summary()` 返回每名队员的获得经验、升级前后等级、升级数与当前经验进度；`flow` 在释放球场前读取并传给结算界面。
- 新增 `scripts/flow/match_result.gd`，`match_result.tscn` 改为结算专用界面，显示每名队员经验与升级、本场总经验与升级人数，保留“下一场”按钮。
- 文档同步：`docs/design_decisions.md`（D-071）、`docs/match.md`（2.1、3.5.3、9.2）、`docs/flow.md`（第 0、2、3、4、5 节）、`project_index.md`（第 1、2 节）、`docs/history.md`。
- 只读验证：`--import` 成功；`pitch.gd`、`game_flow.gd`、`match_result.gd` 的 `--check-only` 退出码均为 0；`match_result.tscn` 30 帧、`pitch.tscn` 120 帧与主场景 60 帧 headless smoke 退出码均为 0，无项目脚本错误；未做窗口试玩与实际经验/升级结算验证。

## 2026-12-18：击打冷却统一与赛前详情字段调整

- 用户要求：所有球员击打冷却统一为 0.7 秒，不要有浮动；赛前准备球员详情不显示特质、身份、位置，改为显示血量、速度、力量、体型；等级与经验移到名字右边显示。追加正式决策 D-072、D-073。
- 角色模板表 10 名角色的 `strike_cooldown` 全部改为 0.7；`Unit` 与 `UnitProfile` 的击打冷却默认值同步为 0.7，击打闪白恢复时长继续取该值。
- `match_prepare` 右栏移除 `DetailTag`，将 `DetailName` 与新增的 `DetailLevel` 放入 `NameRow` 同行显示名字、等级与当前经验；等级与经验仅我方队员显示。`DetailStats` 改为血量、速度、力量、体型，不再显示击打冷却；血量读取新增的 `Unit.BASE_MAX_HEALTH`。
- 文档同步：`docs/design_decisions.md`（D-072、D-073）、`docs/flow.md`（第 3、8 节）、`docs/match.md`（3.3.1、3.5）、`project_index.md`（第 1 节）、`docs/history.md`。
- 只读验证：`--import` 成功；`unit.gd`、`unit_profile.gd`、`match_prepare.gd` 的 `--check-only` 退出码均为 0；`match_prepare.tscn`、`pitch.tscn` 与主场景 headless smoke 退出码均为 0，无项目脚本错误；未做窗口试玩与视觉验收。

## 2026-12-19：角色选择开放全部角色并显示技能

- 用户要求：开始游戏阶段的玩家角色选项解锁全部角色，并显示每个角色的技能。追加正式决策 D-076。
- `character_select.gd`：移除只能选择 Alex 的限制与禁用条目；列表每个条目显示“角色名 + 右键技能 + Shift 技能”（技能名从 `skill_table.tres` 解析），仍默认选中 Alex；确认仍只发出角色 id 与种子文本。
- `character_select.tscn`：扩大角色列表以容纳技能文本，提示文案同步。
- 文档同步：`docs/design_decisions.md`（D-076）、`docs/flow.md`（第 0、2、3、4、5 节）、`docs/game_framework.md`（流程示意）、`project_index.md`（第 1、2、5 节）、`docs/history.md`。
- 只读验证：`character_select.tscn` 与 `game_flow.tscn` 的 headless smoke 退出码均为 0，无项目脚本错误；未做窗口试玩与视觉验收。

## 2026-12-19：弹力墙阻挡球员并增强弹力

- 用户要求：增加一点弹力墙的弹力效果，并让弹力墙阻挡球员。追加正式决策 D-077，局部修订 D-059。
- `ball.gd`：上调 `bounce_wall_speed_bonus` 的默认值，撞弹力墙反射后的固定加速更明显。
- `map_terrain.gd`：弹力墙碰撞体同时位于墙层与屏障层（层 1 与层 4），因此球员与球都会与弹力墙发生物理碰撞；弹力墙仍带 `bounce_wall` 标记供球在反射后加速。
- `terrain_map.gd`：球员可走层、可站立圆、直线可达与 A* 寻路都纳入弹力墙的方块、斜面、圆柱与圆角墙；含弹力墙曲面/斜面的地图启用细分导航网格。
- 地图编辑器提示与地图预设注释同步为“阻挡球员与球”。
- 文档同步：`docs/design_decisions.md`（D-077）、`docs/match.md`（3.4、3.10、7.12）、`project_index.md`（第 1 节）、`docs/history.md`。
- 只读验证：`--import` 成功；`ball.gd`、`map_terrain.gd`、`terrain_map.gd`、`map_preset.gd`、`map_editor.gd` 的 `--check-only` 退出码均为 0；`pitch.tscn` 与 `game_flow.tscn` headless smoke 退出码均为 0，无项目脚本错误；未做窗口试玩、撞击手感与 AI 寻路视觉验收。

## 2026-12-19：新增重锤队与六个新技能

- 用户要求：新建重锤队（门将布丽吉塔、前锋莱因哈特与托比昂），为三人配置数值与技能，新增技能具备完整 AI 与玩家瞄准逻辑，完成后提交 GitHub。追加正式决策 D-079。
- 角色与队伍：角色模板表新增莱因哈特、托比昂、布丽吉塔；预设队伍表新增 `team_hammer.tres`（重锤队，槽位顺序布丽吉塔→莱因哈特→托比昂）。
- 技能：新增火箭冲锋、重锤挥击、过载加速、召唤炮台、摆锤击、盾击六个技能资源，并接入玩家按住预览与 AI 决策；重攻击统一可伤害角色、炮台并击飞球。
- 状态：`Unit` 增加火箭冲锋/惯性、盾击突进、技能栏位独立热量与炮台登记；`SkillBarrier` 增加跟随目标；新增炮台与炮台射弹；`SkillArea` 增加扇形与定向圆形结算。AI 增加 `AiIntent.stop_charge` 与冲锋状态、热量、炮台数量快照。
- 文档同步：`docs/design_decisions.md`（D-079）、`docs/match.md`（3.3.3、3.5.2、7.19）、`project_index.md`（第 1、2、5 节）、`docs/history.md`。
- 只读验证：`--import` 成功；新增六个技能脚本、炮台/射弹、前摇视觉、`skill_area.gd`、`skill_barrier.gd`、`unit.gd`、`ai_controller.gd`、`skill_preview.gd`、`player.gd`、`world_view.gd`、`ai_intent.gd`、`pitch.gd` 的 `--check-only` 退出码均为 0；`pitch.tscn`、`game_flow.tscn`、`ai_observation.tscn` headless smoke 无项目脚本错误；未做窗口试玩与视觉验收。

## 2026-12-19：技能增加词条标签

- 用户要求：给技能加上标签/词条进行分类，例如投射物、召唤、屏障、加速、位移、近战。追加正式决策 D-088。
- `skill.gd`：新增可多选的 `tags: Array[StringName]` 与六个标准词条常量 `TAG_PROJECTILE`、`TAG_SUMMON`、`TAG_BARRIER`、`TAG_SPEED_UP`、`TAG_MOVEMENT`、`TAG_MELEE`；新增 `has_tag()`、`get_tags_text()` 与 `get_display_text()`。
- `skill_table.gd`：新增 `get_skills_by_tag()`（空词条返回全部、保持表内顺序）与 `get_all_tags()`（去重、按字符串排序）；`validate()` 增加词条非空与不重复校验。
- `skill_table.tres`：十六个技能补齐词条；飞踢、火箭冲撞、盾击为双词条，其余为单词条；位移只归施放者自身产生位移的技能（钩子拉拽目标不算）。
- 界面：`character_select.gd` 与 `match_prepare.gd` 的技能显示改用 `Skill.get_display_text()`，在技能名后以“（词条）”显示，多个词条用顿号分隔；不改 HUD、布局与视觉样式。
- 文档同步：`docs/design_decisions.md`（D-088）、`docs/match.md`（3.5.2 与技能接口表）、`docs/flow.md`（第 0、3、4、8 节相关行）、`project_index.md`（第 1 节摘要行）、`docs/history.md`。
- 只读验证：`--import` 成功；`skill.gd`、`skill_table.gd`、`character_select.gd`、`match_prepare.gd` 的 `--check-only` 退出码均为 0；`character_select.tscn`、`match_prepare.tscn`、`pitch.tscn` 各 60 帧 headless smoke 退出码均为 0，无项目脚本错误；未做窗口试玩与视觉验收。

## 2026-12-19：赛前准备拖动上场与四名随机队友

- 用户要求：准备阶段的上场方式从确认按钮改为拖动放置；玩家固定在门将位置；开局再多随机给玩家两名队友。追加正式决策 D-089。
- `run_state.gd`：`TEAMMATE_COUNT` 改为四，队伍仍由种子随机流不重复抽取；新 Run 的 `lineup` 预置门将位为玩家、两个前锋位留空；`set_lineup_slot()` 锁定门将位只能为玩家、前锋位只能为队友，同一队友改放另一前锋位时清空原位置。
- `match_prepare.gd`：移除“上场”按钮及选中位置逻辑；左栏 `PrepareMemberRow` 仅队友行可拖动并生成拖动预览；玩家行仅可点击预览；地图落下队友后调用 `RunState.set_lineup_slot()` 并刷新地图与右栏状态。
- `map_preview.gd`：新增队友拖动数据校验、`member_dropped(profile_id, slot)` 信号与前端落点高亮；仅接受我方两个前锋位，门将位、敌方位置与其他区域均非落点；移除旧的选中位置高亮接口。
- `match_prepare.tscn` / `character_select.tscn`：移除 `%AssignButton`，新增 `%DragHint` 并同步标题、图例、提示文案；角色选择提示改为四名队友且玩家固定门将。
- 文档同步：`docs/design_decisions.md`（D-089）、`docs/flow.md`（第 0、2、3、4、5、8 节相关行）、`docs/run.md`（第 0、3.1、11 节）、`docs/match.md`（第 0、2.2、3.3.2、3.5.1、7.7 节）、`project_index.md`（第 1 节 flow 摘要行）、`docs/history.md`。
- 只读验证：`--import` 退出码 0；`run_state.gd`、`match_prepare.gd`、`map_preview.gd`、`game_flow.gd` 的 `--check-only` 退出码均为 0；`match_prepare.tscn`、`game_flow.tscn`、`pitch.tscn` 120 帧 headless smoke 退出码均为 0，无项目脚本错误；窗口确认准备界面显示玩家与四名随机队友，拖动队友上场可写入前锋位并刷新地图与右栏状态。用户要求停止继续操作窗口。

## 2026-12-19：赛前准备拖动细化与详情栏重排

- 用户要求：略缩图里的我方队员也可拖动、换位、拖到空白处下场；拖动时显示角色图而不是说明文字；去掉准备界面的随机种子、左栏与右栏注释小字；等级与经验条移到名字下方，敌方也显示等级但无经验条。追加正式决策 D-090。
- `run_state.gd`：新增 `swap_lineup_slots()` 交换两个前锋位（允许空位，门将位不参与，失败不改状态）；场上下场通过 `set_lineup_slot(原前锋位, &"")` 清空该位。
- `match_prepare.gd` / `prepare_drag_avatar.gd`：`PrepareMemberRow` 拖动预览改为与列表一致的纯色方形首字头像；新增共用头像预览脚本；`_on_member_dropped(profile_id, from_slot, target_slot)` 以阵容中的实际来源为准，已上场队友拖到另一前锋位时换位、拖到 `target_slot = -1` 时下场，未上场队友拖入前锋位时上场并替换目标位原队员。
- `map_preview.gd`：新增 `_get_drag_data`，只让非空我方前锋标记作为拖动来源；`set_roster_names()` 增加 `own_ids` 参数；`member_dropped` 改为 `(profile_id, from_slot, target_slot)`；`_can_drop_data()` / `_drop_data()` 支持名单拖入、另一前锋位换位与无重生点标记的空白处下场。
- `match_prepare.tscn`：移除 `%SeedLabel`、`%HintLabel`、`%DragHint`；`%DetailLevel` 从 `NameRow` 移到名字下方的新 `%ExperienceRow`，新增 `%ExperienceBar`（ProgressBar）与 `%ExperienceValue`；我方显示等级、经验条和当前数值，敌方只显示等级。`match_prepare.gd` 同步移除随机种子显示。
- 文档同步：`docs/design_decisions.md`（D-090）、`docs/flow.md`（第 0、2、3、4、8 节相关行）、`docs/run.md`（第 0 节）、`docs/match.md`（第 0、3.5.3 节相关行）、`project_index.md`（目录树）、`docs/history.md`。
- 只读验证：`--import` 退出码 0；`prepare_drag_avatar.gd`、`run_state.gd`、`match_prepare.gd`、`map_preview.gd` 的 `--check-only` 退出码均为 0；`match_prepare.tscn` 120 帧 headless smoke 退出码为 0，无项目脚本错误；未操作游戏窗口。

## 2026-12-19：门将接身后滚向球门的球

- 用户反馈：球到了守门员身后靠近球门的敌方处，守门员不会去接，仍在前面站着。
- 原因：门将主动接球判断中，只要球朝本方球门运动且接球点比当前位置更靠近球门，就一律放弃接球；球在门将身后慢慢滚向球门时也被当成射门交给门线退防，于是去接球的机会被否掉。
- `scripts/match/ai/ai_move_policy.gd`：新增 `_ball_time_to_goal_line()` 计算球按当前速度与减速越过本方球门线的用时，并让 `_predict_goal_line_shot_y()` 复用它；`_keeper_challenge_target()` 在“球在门将身后且朝球门运动”的分支改为比较门将按预测触到接球点的用时与球越线用时，只有来不及在越线前触到才放弃接球、转为门线退防；预测时限内不会越线的慢球或停球、越线前能赶到的球仍优先接球。未新增或改动可调参数。
- 文档同步：`docs/match.md` 7.11 门将站位与接球预判、`docs/match.md` 第 0 节 AI 行为摘要、`docs/history.md`。
- 只读验证：`--check-only` 与 `pitch.tscn` headless smoke；未做弹窗试玩与实战手感验收。

## 2026-12-19：普通击打球速增加绝对下限

- 用户反馈：低攻击力打球时球速太慢，经常出现球还没角色跑得快；随后明确要求“不要让球和跑速直接相关”。
- 原因：普通击打初速只按攻击力线性换算，AI 低质量触球还会再乘力量倍率；低攻击力或低质量出脚时初速可能接近甚至低于击球者跑速，球一开始减速就更追不上角色。
- `scripts/match/unit.gd`：新增独立的 `min_kick_speed`；`get_kick_speed(power_scale = 1.0)` 先按原公式换算并乘触球质量倍率，再与绝对球速下限取较大值；`_kick()` 把触球力量倍率传入换算。下限不读取 `move_speed`、移速倍率或加速状态。只改普通击打，不改技能击球、球减速、角色移速和 AI 方向误差。
- 文档同步：`docs/design_decisions.md`（D-091 标为被取代，新增 D-092）、`docs/match.md`（第 0 节、3.5、6.1）、`docs/history.md`。
- 只读验证：`pitch.tscn` 的 120 帧 headless smoke 退出码 0、无项目脚本错误；复跑 `unit.gd` 的 `--check-only` 时进程以访问冲突退出，没有项目脚本错误；未做弹窗试玩与实战手感验收。

## 2026-12-19：球增加运动拖尾

- 用户要求：给球加一个拖尾。
- `scripts/match/ball.gd`：在 `Ball` 自身的 `_draw()` 中绘制白色半透明拖尾，位于球图案下方；物理帧记录世界坐标轨迹并按存在时长渐细、渐淡，球停下后只淡出已有尾迹，`respawn()` 立即清空。拖尾不参与碰撞、减速、反弹或 AI。
- 新增 `trail_enabled`、`trail_duration`、`trail_color`、`trail_width_scale`；未新增场景节点或素材。
- 文档同步：`docs/design_decisions.md`（D-093）、`docs/match.md`（第 0 节与 3.4）、`docs/history.md`。
- 只读验证：`ball.gd` 的 `--check-only` 退出码 0；`pitch.tscn` 的 120 帧 headless smoke 退出码 0、无项目脚本错误；未做弹窗运行与拖尾视觉效果验收。

## 2026-12-19：火箭冲撞 AI 优先撞人、近战范围跟随施放者

- 用户要求：火箭冲撞相比位移更擅长干扰敌人与造成伤害，角色使用时应更注重撞到人而不是单纯调整站位（并非绝对不可以）；近战技能的预览和生效范围要始终跟随释放角色，移动中释放或释放时出现移动都不能把预览留在原地。追加正式决策 D-094、D-095。
- `scripts/match/ai/ai_rocket_charge_evaluator.gd`：起手先按目标速度预判前摇、加速与全速接触位置，在放大后的撞人矩形与实际地形可通约束下选择可撞到敌方角色的方向，优先于旧的接近球用法；没有任何可撞目标时仍保留旧接近逻辑。冲撞中的撞人判断同样预判目标移动，并用快照中的预计起点、剩余全速路程反推加速等待时间；已顶住目标仍直接视为能撞到。
- `scripts/match/heavy_punch_skill.gd`、`scripts/match/hammer_swing_skill.gd`、`scripts/match/flail_smash_skill.gd`：重拳、重锤挥击、摆锤击的前摇范围覆盖与命中高亮改挂为施放者子节点，随其当前位置移动；实际命中结算沿用结算时的施放者位置。超新星、飞踢、火箭冲撞原有预览与判定已随施放者，不改范围、方向、数值、配色或输入。
- 文档同步：`docs/design_decisions.md`（D-094、D-095）、`docs/match.md`（第 0 节、3.5.2、7.19）、`project_index.md`（第 1 节 match 摘要）、`docs/history.md`。
- 只读验证：`--import` 与 `pitch.tscn` 180 帧 smoke 退出码均为 0 且无项目脚本错误；`ai_observation.tscn` 600 帧退出码 0，但复现了既有球拖尾的绘制报错（`ball.gd:174` 的 `canvas_item_add_primitive`），不是本次改动引入；未做弹窗运行与视觉验收。

## 2026-12-19：火箭冲撞主动停止伤害的误读（D-096，已取代）

- 用户反馈“撞到人以后手动停止没有伤害，一定要撞到墙停止才有伤害”被误解为要求主动停止也造成伤害，曾追加 D-096；随后用户澄清手动停止不应有伤害，D-096 已标记 SUPERSEDED，由 D-097 取代，以下为当时的错误改动记录。
- `scripts/match/rocket_charge_runtime.gd`：`start_deceleration(deal_carry_damage = false)` 在手动停止传入 true 且当前顶着有效目标时，先按 `wall_slam_damage` 对目标结算一次伤害，再解除顶撞并照常进入惯性减速；不发出 `rocket_charge_wall_hit`，不触发镜头震动。撞墙仍未走惯性入口，只按原撞墙伤害结算一次；满速持续时间到点的自然结束仍不造成额外伤害。
- `scripts/match/unit.gd`：冲撞中改用其他技能、开始蓄力或普通攻击所调用的减速入口默认按手动停止处理；`request_stop()` 明确走手动停止结算。重复停止请求不会重复造成伤害。
- 文档同步：`docs/design_decisions.md`（D-096）、`docs/match.md`（第 0 节、3.5.2 火箭冲撞）、`project_index.md`（第 1 节 match 摘要）、`docs/history.md`。
- 只读验证：`--import` 与 `pitch.tscn` 180 帧 headless smoke 退出码均为 0，无项目脚本错误；`git diff --check` 通过；未做弹窗运行与实际血量验收。

## 2026-12-19：火箭冲撞提前停止改为不扣血击退，近战释放不受冲撞影响

- 用户更正：手动提前停止不应该有伤害，只有撞到墙停止才有伤害；提前停止时给被顶住的目标一个击退效果，初速度与冲撞速度相同。追加正式决策 D-097，取代 D-096。随后要求“火箭冲撞改为不影响近战技能释放，但是如果有位移标签，则不能释放该近战技能”，追加 D-098。
- `scripts/match/rocket_charge_runtime.gd`、`scripts/match/rocket_charge_skill.gd`：移除 D-096 的主动停止伤害；`request_stop()` 与手动减速入口改为在解除顶撞后调用 `Unit.apply_knockback()`，方向沿冲撞方向，速度取本次冲撞最高速度，持续时间取新增 `stop_knockback_duration`；仅带目标撞墙按 `wall_slam_damage` 扣血，自然到点结束仍不伤害也不击退。新增 `Unit.apply_knockback(direction, speed, duration)`，不扣血、不套用失衡倍率；撞墙信号与镜头震动仍只在撞墙时触发。
- `scripts/match/unit.gd`、`scripts/match/player.gd`、`scripts/match/skill_action_runtime.gd`：冲撞期间释放无位移词条的近战技能不再停止冲撞，可直接瞄准/蓄力/进入前摇；近战且带位移词条的技能被硬门槛拒绝且不改变冲撞；按冲撞键本身仍是主动停止；非近战技能保留先减速再尝试释放的旧规则。
- `scripts/match/heavy_punch_skill.gd`、`scripts/match/hammer_swing_skill.gd`、`scripts/match/flail_smash_skill.gd`、`scripts/match/skill_action_runtime.gd`、`scripts/match/skill_telegraph_visual.gd`、`scripts/match/skill_punch_visual.gd`：重拳、重锤挥击、摆锤击、超新星不再等待火箭冲撞惯性减速结束，按原时长结算；范围提示同步按原前摇时长转入命中高亮，因挂为施放者子节点而继续跟随移动中的角色。
- `scripts/match/ai_controller.gd` 与 `scripts/match/ai/`：冲撞中能继续撞人时仍评估无位移词条的近战技能（重拳、超新星、重锤挥击、摆锤击）并可与冲撞并行；飞踢等近战+位移技能显示禁用原因；不能撞人或减速期间仍按原逻辑停止/评估其他技能。`has_melee_skill()` 用于区分近战评估器，未改 AI 参数。
- 文档同步：`docs/design_decisions.md`（D-096 标为 SUPERSEDED，新增 D-097、D-098）、`docs/match.md`（第 0 节、3.5.2、技能参数与接口、7.19）、`project_index.md`（第 1 节 match 摘要）、`docs/history.md`。
- 只读验证：`--import` 与 `pitch.tscn` 180 帧 headless smoke 退出码均为 0，无项目脚本错误；`git diff --check` 通过；未做弹窗运行、实际击退距离与实战手感验收。

## 2026-12-19：修复球拖尾绘制报错

- 用户反馈：运行 AI 观察时 `ball.gd` 的 `_draw()` 报 `Condition "pc == 0 || pc > 4" is true`（`canvas_item_add_primitive`）。
- 原因：`CanvasItem.draw_primitive()` 每次只接受 1～4 个点；原实现把整条拖尾的所有三角形拼成一个大数组一次传入，有两段以上时点数超过 4，没有可绘制线段时点数为 0。
- `scripts/match/ball.gd`：`_draw()` 改为每个有效线段用 4 点四边形（原渐细渐淡的顶点色不变）单独调用 `draw_primitive()`；不改拖尾参数、样式或玩法。
- 只读验证：`--import` 与 `ai_observation.tscn` 600 帧 headless 退出码均为 0，无项目脚本错误、无 `ball.gd` 绘制报错；`git diff --check` 通过；未做弹窗视觉验收。

## 2026-12-19：火箭冲撞统一边界判定、撞门与撞墙眩晕

- 用户反馈：火箭冲撞顶人撞向球门时总在球门前一格停下，技能也不把外围边框识别成墙。追加正式决策 D-099；用户确认撞到球门也触发冲撞结算，球门受一次等同于球击中的伤害，被撞的人撞墙后眩晕。
- 根因：物理外围墙与球门只存在于 `MapTerrain` 节点；`TerrainMap` 只登记内部墙，并用 `field_bounds` 整矩形当作不可出界的硬边界。带人落点走 `is_standable_circle()`，在球门开口仍被内部边界拦下，实际位于球门面前一格，还会被当作撞墙结算；预览与 AI 走 `has_clear_line()`，既不识别外围墙，也不受该矩形边界约束。
- `scripts/match/map_preset.gd`、`map_terrain.gd`、`terrain_map.gd`：外围墙环格由同一函数生成并登记进地形查询，保留球门开口；`TerrainMap` 增加外围墙环外缘的 `outer_bounds`，`is_standable_circle()` 改用该边界并识别外围墙格。球员直线查询把外围墙与球门正面作为阻挡；球路查询仍可把球门中心作为终点，避免破坏射门线路判断。
- `scripts/match/rocket_charge_runtime.gd`、`rocket_charge_skill.gd`、`unit.gd`：带人落点被阻挡时用实际物理球形查询判断是否碰到球门；撞门仍触发冲撞结束、目标伤害与撞墙信号，并调用 `Goal.take_hit(false)` 使球门扣 1 点生命值。新增 `wall_slam_stun_duration` 与 `Unit.apply_stun()/is_stunned()`，撞墙或撞门后只让被顶住的目标眩晕，期间禁止移动、击打与技能，仍可受击和击退；重新开球清除眩晕。
- `scripts/match/goal.gd`、`pitch.gd`：`Goal.hit` 携带 `by_ball`，球撞门仍给最后击球者加经验；火箭冲撞带人撞门不结算该经验，仍触发命中与归零得分逻辑。
- 文档同步：`docs/design_decisions.md`（D-099）、`docs/match.md`（第 0 节、技能参数与接口）、`project_index.md`（第 1 节 match 摘要）、`docs/history.md`。
- 只读验证：`--import` 与 `pitch.tscn` 120 帧 headless smoke 退出码均为 0，无项目脚本错误；`git diff --check` 通过。未做弹窗运行与实际撞墙/撞门手感验收。

## 2026-12-19：开球重置时清除球拖尾

- 用户要求：“球的拖尾在重置的时候要消除掉”。
- 原因：`Ball.respawn()` 会清拖尾，但进球后的开球重置走 `Pitch` 的回位补间（`global_position` 被直接移动）与倒计时结束后的落位，未调用清拖尾；冻结期间旧尾迹既不老化也不重绘消失。
- `scripts/match/ball.gd`：将清拖尾入口改为公开方法 `clear_trail()`，`respawn()` 与禁用拖尾时仍调用。
- `scripts/match/pitch.gd`：`_finish_goal_reaction()` 冻结实体、开始回位时立即 `ball.clear_trail()`；`_finish_kickoff()` 落位后再清除一次。不改拖尾参数、样式或玩法。
- 文档同步：`docs/design_decisions.md`（D-100）、`docs/match.md` 3.4 与接口表、`docs/history.md`。
- 只读验证：`--import` 与 `ai_observation.tscn` 600 帧 headless 退出码均为 0，无项目脚本错误；`git diff --check` 通过；未做弹窗试玩与重置视觉验收。

## 2026-12-19：球门血量显示与地图级球门参数（D-101）

- 用户要求：“增加球门血量显示，在球门上绘制数字。不同的地图可以调整球门长度、球门位置（上下偏移）、球门血量”。
- `scripts/match/map_preset.gd`：新增 `goal_length_cells`、`goal_offset_cells`（格数，正向下）、`goal_health`；新增开口起点、偏移范围、中心偏移、合法性修正与预设外围墙环的统一入口，外围墙开口按这些参数生成。
- `scripts/match/goal.gd`、`scenes/match/goal.tscn`：球门负责绘制灰色矩形与居中生命值数字（白字深色描边，多位数超宽时缩小字号）；移除独立 `Visual` 占位多边形。新增 `configure(max_health, length_px)` 按地图重建碰撞形状与上限，命中扣血与开球重置都会重绘数字。
- `scripts/match/pitch.gd`：按当前地图的球门长度、上下偏移与血量配置左右球门并写入 `WorldView`。`map_terrain.gd`、`terrain_map.gd` 的外围墙开口改用预设配置；`world_view.gd`、`ai_controller.gd` 与 AI 移动/踢球/飞弹评估统一按实际球门中心与半高判断开口。
- `scripts/flow/map_preview.gd`、`scripts/tools/map_editor.gd`：准备阶段略缩图按地图预设绘制球门长度与偏移；地图编辑器新增“球门”行（长度、上下偏移、血量）并同步开口标记，修改尺寸或长度时自动把越界参数夹回合法范围。
- 文档同步：`docs/design_decisions.md`（D-101）、`docs/match.md`（第 0 节、3.6、3.7、3.10）、`project_index.md` 第 1 节 match 摘要、`docs/history.md`。
- 只读验证：`--import`、`pitch.tscn` 120 帧与 `map_editor.tscn` 10 帧 headless smoke 退出码均为 0，无项目脚本错误；`git diff --check` 通过。另用临时改值的 `map_wide_court.tres`（长度 3、偏移 2、血量 6）弹出球场窗口确认左右球门显示“6”、本体为 3 格且整体下移，随后已恢复原文件并确认哈希一致。

## 2026-12-19：球门改为直接占据边界开口格（D-102）

- 用户要求：“修改，球门不用自动往场外挖一格，图示在哪就是那里”。
- `scripts/match/pitch.gd`：`GOAL_OUTSET` 由“一格外墙 + 半球门宽”改为半个球门宽；球门中心落在场地内侧边缘外的边界环开口格中心，球门本体紧贴场地内侧边界，不再额外向场外占一格。
- `scripts/match/terrain_map.gd`：`outer_bounds` 改为与 `field_bounds` 相同，球员可站立与寻路边界不再向场外扩一格；球门正面与场地边界齐平。
- `scripts/flow/map_preview.gd`：略缩图的球门矩形从外围墙外一格移入外围墙环开口格。
- `scripts/tools/map_editor.gd`：绿色球门标记改为直接绘制在左右边界格内的球门矩形，并在矩形中央显示该地图的球门血量；网格左右各预留一格宽度避免球门被裁切；保留原纵向余量，避免窗口初始绘制阶段小尺寸三角形退化。
- 文档同步：`docs/design_decisions.md`（D-102，并注明 D-012、D-101 的位置规则被修订）、`docs/match.md`（第 0 节、3.1.1、技能段、接口表、3.6、3.10）、`project_index.md` 第 1 节 match 摘要、`docs/history.md`。
- 只读验证：`--import`、`pitch.tscn` 120 帧与 `map_editor.tscn` 10 帧 headless smoke 退出码均为 0，无项目脚本错误；`git diff --check` 通过。弹出球场窗口确认球门直接嵌入左右边界开口格、紧贴场地内侧且显示剩余血量数字；弹出地图编辑器确认左右边界格内的绿色球门矩形与血量数字位置一致。

## 2026-12-19：修复钩子 AI 只在贴脸时释放（D-105）

- 用户反馈：“钩子技能的 AI 出了问题，总是贴脸释放”。根因：钩子评估只要求目标在施放者身后（攻击方向）且在射程内，没有最小距离；AI 追球或与敌人争抢时，目标刚擦身而过的那一刻恰好满足“在身后”，此时距离最近，于是每次都在贴脸时出钩。评估还直接瞄准目标当前位置，没有按钩子减速飞行的用时预判移动，远距离移动目标大多空钩，实际只有贴脸才打得中。
- `scripts/match/ai/ai_hook_evaluator.gd`：球与敌方角色都先用 `HookSkill.get_travel_time()` 预判命中点（球复用 `WorldView.predict_ball_position()`，敌人按速度线性预判）；命中点到施放者的距离须达到有效射程的 `MIN_RANGE_RATIO` 且不超过有效射程，内圈视为贴脸不释放；瞄准方向改为指向预判命中点；地形阻挡、会被其他敌方角色（勾敌人时还包括球）先截住的线路不发钩。对敌收益评分不变。
- `scripts/match/hook_skill.gd`：新增 `get_travel_time()`（按减速飞行计算飞过一段距离所需时间；超出最大距离、减速停住或存在时间返回 INF）；`get_max_reach()` 的存在时间上限改为按减速后的真实飞行距离计算（当前参数下结果不变，技能预览不变）。
- 文档同步：`docs/design_decisions.md`（D-105）、`docs/match.md`（7.18、7.21）、`docs/history.md`。
- 只读验证：`--import`、`ai_hook_evaluator.gd` 与 `hook_skill.gd` 的 `--check-only`、`pitch.tscn` 120 帧 headless smoke 退出码均为 0，除环境级日志/证书提示外无项目脚本错误；未做弹窗试玩与视觉验收。

## 2026-12-19：新增重攻击/轻攻击分类与“重攻击”词条（D-106）

- 用户要求：明确能够造成伤害并同时击退的攻击为重攻击，重攻击针对技能的部分而不是整个技能；相对的轻攻击只在角色没有生命值时（含打空血的那一下）才击退，并为目前所有拥有重攻击的技能加上“重攻击”词条。追加正式决策 D-106。
- `scripts/match/unit.gd`：新增 `take_light_hit()`：跳跃空中或伤害不大于 0 时不命中，否则扣血；只有受击后生命值为 0 时才进入击退。重攻击与条件击退共用 `_apply_hit_knockback()`，保留火箭冲撞期间免击退与失衡倍率；同时修复上一提交在 `take_heavy_hit()` 末尾无条件把 `_knockback_remaining` 清零、导致重攻击不产生击退位移的回归。`apply_knockback()` 仍为不造成伤害的纯击退，不属于重攻击或轻攻击。
- `scripts/match/skill_turret_projectile.gd`、`deploy_turret_skill.gd`、`skill_turret.gd`：炮台射弹改走轻攻击；新增 `turret_projectile_knockback_speed`、`turret_projectile_knockback_duration`。
- `scripts/match/skill_area.gd`、`flail_smash_skill.gd`：摆锤击长条改走轻攻击（圆形仍是重攻击）；新增 `strip_knockback_speed`、`strip_knockback_duration`。
- `scripts/match/rocket_charge_runtime.gd`、`rocket_charge_skill.gd`、`unit.gd`：撞墙/撞门伤害改走轻攻击，目标有生命值时仍只扣血并眩晕，目标没有生命值时沿离开墙面方向击退；新增 `wall_slam_knockback_speed`、`wall_slam_knockback_duration` 并作为 `Unit.start_rocket_charge()` 尾部可选参数传给运行时。火箭冲撞提前停止的击退仍是纯击退，因此该技能不带“重攻击”词条。
- `scripts/match/skill.gd`、`scenes/match/skill_table.tres`：新增 `Skill.TAG_HEAVY_ATTACK`（“重攻击”）；给飞弹、重拳、超新星、爆裂飞弹、钩子、连射、飞踢、重锤挥击、摆锤击追加该词条；火箭冲撞、召唤炮台及无重攻击部分的技能不加。词条仍只用于分类与显示，不参与判定。
- 文档同步：`docs/design_decisions.md`（D-106）、`docs/match.md`（第 0 节、3.5.2 技能、参数与接口表）、`project_index.md`（第 1 节 match 摘要）、`docs/history.md`。
- 只读验证：`--import` 退出码 0；本轮改动的其他 8 个脚本 `--check-only` 退出码 0，`unit.gd` 的 `--check-only` 仍以访问冲突退出（此前的已知检查器问题，无项目脚本错误）；`pitch.tscn` 120 帧 headless smoke 退出码 0，无项目脚本错误；未做弹窗试玩与视觉验收。

## 2026-12-19：飞弹与连射改为轻攻击（D-107）

- 用户要求：移除飞弹和连射的重攻击效果。追加正式决策 D-107，局部修订 D-106 的重攻击技能归属。
- `scripts/match/skill_missile.gd`：飞弹投射物命中角色改走 `Unit.take_light_hit()`；跳跃空中仍不命中并继续飞行，其余目标有生命值时只扣血不击退，目标已无生命值或被这一下打到 0 时用已有的击退参数击退。命中炮台改走新增的 `SkillTurret.take_light_hit()`，只扣血。
- `scripts/match/missile_skill.gd`、`volley_skill.gd`、`skill_turret.gd`：同步轻攻击注释与炮台轻攻击受击接口；伤害、冷却、弹道、击退参数值、球速与 AI 不变。
- `scripts/match/skill.gd`、`scenes/match/skill_table.tres`：从飞弹与连射的技能词条移除“重攻击”；现行带该词条的技能为重拳、超新星、爆裂飞弹、钩子、飞踢、重锤挥击、摆锤击。
- 文档同步：`docs/design_decisions.md`（D-107）、`docs/match.md`（3.5.2 技能词条与飞弹/连射说明）、`project_index.md`（第 1 节 match 摘要）、`docs/history.md`。
- 只读验证：`--import` 退出码 0；改动的五个脚本 `--check-only` 退出码均为 0；`pitch.tscn` 120 帧 headless smoke 退出码 0，无项目脚本错误；未做弹窗试玩与视觉验收。

## 2026-12-19：AI 观察场界面调整（D-109）

- 用户要求：开局先选对局配置再开始；隐藏当前看不完的 AI 技能决策日志；右侧改为“全员数据/单人数据”两种模式；UI 不遮挡球场；隐藏 UI 只隐藏观察场特有界面，保留正常游戏 UI。
- `scripts/tools/ai_observation.gd`：启动时只打开“对局配置”浮层，按钮为“开始”，点下后才创建第一张球场；移除底部决策日志，右侧改为固定侧栏（控制按钮、模式切换、单人下拉与滚动数据）；全员模式显示名称与动态决策变量（生命、状态、技能冷却、温度、意愿、还手、当前状态与目标），单人模式显示所选 AI 的详细属性、性格、技能栏位与当前/上次决策；“隐藏 UI”只隐藏该侧栏与配置浮层，不再隐藏球场 HUD。
- `scripts/match/pitch.gd`：新增 `set_observation_view_area()`，按可用区域重算镜头基准并将球场等比收进左侧；进球慢动作、开球缩放与比赛结束时回到该基准；新增 `get_ai_observation_entries()` 提供全部 AI 的结构化只读快照。
- `scripts/match/ai_controller.gd`：新增只读的短期意愿、意愿目的与还手时间读取方法，供观测面板显示；不改变 AI 决策。
- 文档同步：`docs/design_decisions.md`（D-109）、`docs/match.md`（第 0 节、7.15、7.16）、`docs/history.md`。
- 只读验证：`--import` 退出码 0；`ai_observation.gd`、`pitch.gd`、`ai_controller.gd` 的 `--check-only` 退出码均为 0；`pitch.tscn` 与 `ai_observation.tscn` 各 300 帧 headless smoke 退出码均为 0，无项目脚本错误；未做窗口试玩与视觉验收。

## 2026-12-19：观察场隐藏成员列表与我方预设队伍（D-110）

- 用户要求：观察界面不显示左上角角色血量和头像；对局配置里我方也能选预设队伍。
- `scripts/tools/ai_observation.gd`：创建球场后调用 `Pitch.set_observation_team_list_visible(false)` 隐藏左上角我方成员列表（头像、血条与玩家技能图标）；对局配置新增“我方预设”下拉，套用后填充我方三个槽位，手动改槽位后回到“自定义”；默认阵容若与某个预设完全一致会回显对应预设；配置浮层加高以容纳新增一行。
- `scripts/match/pitch.gd`：新增 `set_observation_team_list_visible()`，只控制成员列表显隐，不影响记分板与倒计时。
- 文档同步：`docs/design_decisions.md`（D-110）、`docs/match.md`（第 0 节、7.16）、`docs/history.md`。
- 只读验证：`--import` 退出码 0；`ai_observation.gd`、`pitch.gd` 的 `--check-only` 退出码均为 0；`pitch.tscn` 与 `ai_observation.tscn` 各 300 帧 headless smoke 退出码均为 0，无项目脚本错误；未做窗口试玩与视觉验收。

## 2026-12-19：副前锋不追球与抢球区约束（D-111）

- 用户反馈同队两名前锋频繁同时追球、队伍收缩且四个前锋挤在一起；要求先实现“副前锋禁抢、选位脱离球坐标、硬性抢球区约束”第一组。
- `scripts/match/ai/ai_move_policy.gd`：副前锋前插、抢二点、回收的目标点改为以出生点边路和阵型线为基准，球位只在 `ai_support_ball_dead_zone` 内平移；每帧把目标点推出球与主追球者的 `ai_support_ball_exclusion_radius` 抢球区。
- `scripts/match/ai_controller.gd`、`scripts/match/ai/ai_kick_policy.gd`：非主追球副前锋在未满足临时接管条件时不执行普通击球，球在范围内显示“让球”；主追球者无法行动或副前锋明显更接近球时允许临时击球。
- `scripts/match/team_ai.gd`：主追球者眩晕/行动锁定时立即释放，由另一名可行动前锋临时接管；把当前主追球者注入所有控制器。
- `scripts/match/pitch.gd`：新增并注入 `ai_support_ball_dead_zone`、`ai_support_ball_exclusion_radius`、`ai_support_takeover_margin`。
- 文档同步：`docs/design_decisions.md`（D-111）、`docs/match.md`（第 0 节、7.11）、`project_index.md`、`docs/history.md`。
- 只读验证：5 个改动脚本 `--check-only` 退出码均为 0；`--import` 退出码 0；`pitch.tscn`、`ai_observation.tscn` 各 300 帧 headless smoke 退出码均为 0，未出现 ERROR/SCRIPT ERROR；未做窗口试玩与视觉验收。

## 2026-12-19：修正副前锋躲球（D-112）

- 用户试玩第一组后反馈：效果不好，甚至出现球过来时副前锋躲开。
- 根因：D-111 把球与主追球者作为抢球区中心，每帧把副前锋目标点推到区外；球滚向副前锋时目标点反被推走，形成躲球；普通击球门槛还要求比主追球者更近一定距离，进一步偏向让球。
- 修改：`scripts/match/ai/ai_move_policy.gd` 删除每帧抢球区推离及对应辅助函数，保留出生点边路/阵型线站位锚与球位死区平移；`scripts/match/ai_controller.gd` 的临时击球条件改为副前锋到球距离不超过主追球者距离加 `ai_support_takeover_margin`（主追球者无法行动时仍直接允许）；`scripts/match/pitch.gd` 移除 `ai_support_ball_exclusion_radius` 参数并更新 `ai_support_takeover_margin` 说明。
- 文档同步：`docs/design_decisions.md`（D-112 修订 D-111）、`docs/match.md`（第 0 节、7.11）、`project_index.md`、`docs/history.md`。
- 只读验证：4 个改动脚本 `--check-only` 退出码均为 0；`--import` 退出码 0；`pitch.tscn`、`ai_observation.tscn` 各 300 帧 headless smoke 退出码均为 0，未出现 ERROR/SCRIPT ERROR；未做窗口试玩与视觉验收。
- 教训：防堆叠约束不能把“球本身”设为持续避让中心；当球主动滚向球员时，继续把人推离会让正常接球变成躲球。站位锚定只应作用于无球跑位。

## 2026-12-19：动态球权认领（D-113）

- 用户否定固定责任区，要求球场动态、灵活并保留一点混乱，选择“试试动态认领”，并点名前锋应判断门将是否会接球。
- `scripts/match/team_ai.gd`：每队每帧只设一名球权认领者，候选为全体成员（门将先通过自身主动接球条件）；评分改为到达预计接球点还需移动的预测距离，沿用保持时间与切换优势；认领者失能时立即重选。
- `scripts/match/ai/ai_move_policy.gd`、`scripts/match/ai_controller.gd`：门将只在成为认领者时主动出击，新增只读的接球点查询供 TeamAI 比较；未认领的门将不出脚；其余让球与临时接管门槛沿用。
- 文档同步：`docs/design_decisions.md`（D-113）、`docs/match.md`（第 0 节、7.11）、`project_index.md`。不新增参数。
- 验证：4 个改动脚本 `--check-only` 退出码均为 0；`--import` 首次以访问冲突退出，重跑退出码 0；`pitch.tscn`、`ai_observation.tscn` 各 300 帧 headless smoke 退出码均为 0，无 ERROR/SCRIPT ERROR；未做窗口试玩与视觉验收。

## 2026-12-19：赛后选手数据与 MVP（D-114）

- 用户要求：每场比赛记录每名选手的对人伤害量、击球数、破门数（对球门造成伤害），赛后小结选出 MVP 并展示。
- `scripts/match/unit.gd`：新增 `damaged(amount, source)` 信号，`take_damage()`、`take_heavy_hit()`、`take_light_hit()` 增加可选来源参数并透传；仅在实际扣除生命值时发出，溢出伤害不计。
- `scripts/match/heavy_punch_skill.gd`、`skill_area.gd`、`skill_hook_projectile.gd`、`skill_missile.gd`、`skill_turret_projectile.gd`、`fly_kick_runtime.gd`、`rocket_charge_runtime.gd`：对球员命中时传入施放者或炮台所属单位；不改伤害、冷却、击退、弹道与 AI 数值。
- `scripts/match/goal.gd`：`Goal.hit(by_ball, attacker)` 与 `take_hit(by_ball, attacker)` 记录直接攻击者；球撞门时由球场按最后攻击球者归属，火箭冲撞带人撞门由冲撞者归属。
- `scripts/match/pitch.gd`：新增每名上场球员的本场统计；在 `Ball.attacked` 中累计击球数，在 `Unit.damaged` 中累计对人伤害，在球门命中同步回调中累计对对方球门的破门数（本方球门不计）；新增 `get_match_score()` 与 `get_match_player_stats()`，按胜方、破门数、对人伤害、击球数、出场顺序选出 MVP 并标记。
- `scripts/flow/game_flow.gd`、`scripts/flow/match_result.gd`、`scenes/flow/match_result.tscn`：释放球场前读取比分、经验与选手数据；结算界面新增比分、金色高亮 MVP、我方/对手选手数据、口径说明，保留原经验与升级摘要。
- 文档同步：`docs/design_decisions.md`（D-114）、`docs/match.md`（第 0 节、3.5.3、3.5.4、接口表、3.9）、`docs/flow.md`、`project_index.md`、`docs/history.md`。不新增输入映射、Autoload、持久化战绩或奖励。
- 只读验证：`--import` 退出码 0；修改脚本的 `--check-only` 除三个投射物脚本因 `class_name` 与同名场景导致检查器报“引用的场景资源不存在”（直接加载对应场景退出码 0）外均为 0；`pitch.tscn`、`match_result.tscn`、`game_flow.tscn`、`ai_observation.tscn` headless smoke 退出码均为 0；延长 `pitch.tscn` 至 900 帧仅出现退出时引擎资源清理提示，无 SCRIPT ERROR/Parse Error。未完成窗口试玩与视觉验收。

## 2026-12-19：技能小改：召唤物队伍配色、盾击延长、火箭冲撞击破球门续冲、摆锤击隐藏箭头（D-117）

- 用户要求：召唤物本体染色成队伍颜色；盾击持续时间变为现在的 2 倍、速度不变；火箭冲撞如果撞人得分（球门生命值因此归零），就无视球门继续冲出去；摆锤击不显示小箭头。
- `scripts/match/skill_turret.gd`、`deploy_turret_skill.gd`、`unit.gd`：炮台新增 `body_color`，部署时从召唤者的 `get_body_color()` 同步队伍主色；本体外圈、内圈、描边与头顶血条跟随该主色，射弹与判定不变。
- `scripts/match/shield_bash_skill.gd`：`dash_duration` 由原值翻倍为两倍，`dash_speed` 不变；屏障时长与突进轨迹预览随参数同步。
- `scripts/match/rocket_charge_runtime.gd`：`_slam_carry()` 先解除顶撞并照常结算目标伤害、球门扣血与眩晕；`Goal.take_hit()` 返回破门时保留本次冲撞的剩余时间、速度与方向继续冲出，并记录该目标 id 使本次冲撞不再重新捕获它。未破门的撞墙/撞门仍立即结束冲撞；终局仍按先到分立即冻结。
- `scripts/match/skill_preview.gd`、`skill_telegraph_visual.gd`：删除摆锤击圆形内的方向小箭头，保留圆形、长条与命中高亮；其他圆形前摇的箭头绘制不变。
- 文档同步：`docs/design_decisions.md`（D-117）、`docs/match.md`（第 0 节、3.5.2 技能说明、接口表）、`project_index.md` 第 1 节 match 摘要、`docs/history.md`。
- 只读验证：`--import` 退出码 0、无项目脚本错误；`unit.gd`、`deploy_turret_skill.gd`、`shield_bash_skill.gd`、`rocket_charge_runtime.gd`、`skill_preview.gd`、`skill_telegraph_visual.gd` 的 `--check-only` 退出码均为 0 且无报错；`skill_turret.gd` 的 `--check-only` 退出码 0，但出现与同名场景相关的已知检查器资源提示，改为直接加载 `skill_turret.tscn` 的 headless smoke 退出码 0 且无报错；`pitch.tscn` 180 帧 headless smoke 退出码 0 且无报错。未做窗口试玩与视觉验收。

## 2026-12-19：火箭冲撞破门续冲修订：目标一起被顶出（D-118）

- 用户澄清：火箭冲撞顶着目标撞门并让球门生命值归零时，目标要一起被顶着继续冲出去。追加正式决策 D-118，局部修订 D-117 的“解除顶撞且不再捕获该目标”。
- `scripts/match/rocket_charge_runtime.gd`：破门时不再解除顶撞或结束冲撞，目标保持被顶住状态并一起移动；新增 `_breaking_through_goal`，续冲期间跳过目标落点的场地可站立边界检查，直到本次冲撞自然结束、主动停止、撞墙或重置；未破门的撞墙/撞门仍先解除顶撞并立即结束冲撞。
- 文档同步：`docs/design_decisions.md`（D-118，并在 D-099、D-117 注明修订关系）、`docs/match.md`（第 0 节、3.5.2 火箭冲撞边界说明、接口表）、`project_index.md` 第 1 节 match 摘要、`docs/history.md`。
- 只读验证：`rocket_charge_runtime.gd` 的 `--check-only` 退出码 0、无报错；`pitch.tscn` 180 帧 headless smoke 退出码 0、无报错；`git diff --check` 通过。未做窗口试玩与视觉验收。

## 2026-12-19：轻攻击也能击球，寒冰环内暂停冰冻倒计时（D-119）

- 用户要求：轻攻击也会对球有影响，修正此前把轻攻击视为对球无效的假设；寒冰环中的敌人冰冻时长不减少。
- 此前只有飞弹、连射、炮台射弹与摆锤击长条会击球；风刃和点火直接忽略球，寒冰环落地脉冲只遍历角色，且 `Unit._tick_status_effects()` 对所有冰冻层无条件倒计时。
- `scripts/match/wind_blade_skill.gd`、`skill_wind_blade.gd`：新增 `ball_kick_speed`；风刃命中球时沿飞行方向击飞一次并继续飞行，同一颗球不重复结算。
- `scripts/match/ignite_skill.gd`、`skill_ignite.gd`：新增 `ball_kick_speed`；点火命中球时沿飞行方向击飞一次并继续飞行，不再“对球无效”，仍不施加灼伤。
- `scripts/match/ice_ring_skill.gd`、`skill_ice_ring.gd`：新增 `landing_ball_kick_speed`；落地脉冲同时把环内的球沿离开环心方向击飞，后续纯视觉脉冲不击球；落地后把冰环加入 `FREEZE_FIELD_GROUP`，提供 `is_freeze_holding()` 只读查询，结束时移除。
- `scripts/match/unit.gd`：新增 `_is_in_freeze_field()`；`_tick_status_effects()` 在单位处于仍存在的冰环范围内时跳过冰冻层倒计时，离开环或环消失后从原剩余时间继续减少；灼伤计时不变。
- 文档同步：`docs/design_decisions.md`（D-119）、`docs/match.md`（第 0 节、3.5.2、3.5.5、7.24 当前边界）、`docs/history.md`、`project_index.md` 第 1 节。AI 评估器本轮未改，未计入新增击球收益与方向风险。
- 只读验证：`--import` 无 ERROR/SCRIPT ERROR；7 个改动脚本逐个 `--check-only` 退出码均为 0 且无报错；`pitch.tscn` 180 帧 headless smoke 退出码 0 且无报错；`git diff --check` 通过。未做窗口验证（用户说明窗口验证不起作用，以后不再安排）。

## 2026-12-19：协作约定调整：不做窗口验证、回复精简

- 用户明确窗口验证从未起作用，以后不再安排；除用户当轮明确要求外，不弹窗运行项目或打开编辑器做验证。
- 最终回复默认只报完成情况、文档同步与验证结果、未做项，不展开实现细节或新增参数名，除非用户要求。
- 同步更新 `AGENTS.md` 第 3、8、12 节，`project_rules.md` 第 1、2、8 节，`project_index.md` 第 8 节。

## 2026-12-19：重攻击默认击球，冰锥与重拳补上击球（D-120）

- 用户要求把重攻击/轻攻击定义写进设计：重攻击默认对球与人都有效、对人有击退，并明确冰锥是重攻击。
- 设计文档原本已有 D-106 的轻重分类，但没有写明对球的默认效果；本次追加 D-120，并在 `docs/match.md` 3.5.2 写成“分类以对角色效果为准，两类攻击默认都对球有效”。
- `scripts/match/heavy_punch_skill.gd`：新增 `ball_kick_speed`，前摇结束的重攻击把矩形内的球沿施放方向击飞。
- `scripts/match/ice_spike_skill.gd`、`skill_ice_spike_volley.gd`、`skill_ice_spike.gd`：新增并逐层传递 `ball_kick_speed`；每枚冰锥命中球时沿飞行方向击飞球并消耗，命中角色仍为伤害、击退、冰冻。
- `scripts/match/skill.gd`：同步“重攻击”词条注释与完整归属列表。冰锥原本已带“重攻击”词条，标签数据未改。
- 文档同步：`docs/design_decisions.md`（D-120）、`docs/match.md`（第 0 节、3.5.2、3.5.5、参数表、7.24 当前边界）、`project_index.md` 第 1 节、`docs/history.md`。
- 只读验证：5 个改动脚本逐个 `--check-only` 退出码均为 0 且无报错；`--import` 退出码 0；`pitch.tscn` 180 帧 headless smoke 退出码 0 且无报错；`git diff --check` 通过。未做窗口验证。

## 2026-12-19：冰锥分段蓄力计数、玩家按 C 取消瞄准（D-121）

- 用户要求：冰锥蓄力时间改为每蓄满一段增加一枚，从 0 累加到 3，蓄满后可以继续蓄力但数量不再增加，并有对应视觉效果；所有技能玩家瞄准时可按 C 取消，冰锥属于蓄力而非瞄准。
- `scripts/match/ice_spike_skill.gd`：`charge_time` 改为每枚冰锥的蓄力间隔；新增 `get_spike_count_for_charge(elapsed)`，`get_charge_time()` 返回蓄满上限的总时间；`release_hold()` 按当前已蓄出数量生成连发器，数量为 0 时清理预览、不释放也不开始冷却；蓄满后继续按住时数量夹在上限。
- `scripts/match/skill_preview.gd`：冰锥预览按已蓄出数量高亮对应占位，未蓄出的占位改为淡填充与淡描边；总进度环继续使用蓄力时间与蓄满总时间之比。
- `scripts/match/player.gd`、`project.godot`：新增输入动作 `player_skill_cancel`（C）；瞄准期间按下且当前栏位未处于蓄力时，清除预览与瞄准状态，松开技能键也不再释放；冷却中的灰色预览同样可取消。正在蓄力的超新星与冰锥不属于瞄准，C 不取消它们。
- 文档同步：`docs/design_decisions.md`（D-121）、`docs/match.md`（第 0 节、3.5.2、7.24）、`project_index.md`（第 1 节摘要与输入映射）、`docs/history.md`。
- 只读验证：3 个改动脚本逐个 `--check-only` 退出码均为 0 且无报错；`--import` 退出码 0；`pitch.tscn` 180 帧 headless smoke 退出码 0 且无报错；`git diff --check` 通过。未做窗口验证。

## 2026-12-19：屏障推球改为直接获得推动速度（D-128）

- 用户要求：盾击的屏障推着球时，慢球（含静止）速度应变为被推动后的速度，不能推了还不动；这不是给球叠加一个速度来改方向。所有屏障对球的影响都按同一设定，并写入屏障设定。
- `scripts/match/ball.gd`：`Ball` 加入 `balls` 分组并新增 `receive_barrier_push()`；球速低于屏障推动速度时，速度直接设为屏障的推动速度（不保留、不叠加原速度），球速不低于推动速度时仍走原反射；与 `SkillBarrier` 碰撞并被推动时，用推动后的速度走完本帧剩余位移。
- `scripts/match/skill_barrier.gd`：跟随屏障按自身实际位移计算推动速度 `get_push_velocity()`，每帧检测与本组球的重叠并推动慢球（静止球也会被推动）；静止屏障推动速度为零，仍只反射。盾击没有新增参数，推动速度取跟随屏障随突进移动的速度。
- 文档同步：`docs/design_decisions.md`（D-128）、`docs/match.md`（第 0 节、3.4、3.5.2、3.10）、`project_index.md`（第 1 节摘要）、`docs/history.md`。
- 只读验证：`--import` 退出码 0 且无错误；`ball.gd` 的 `--check-only` 退出码 0 且无报错；`pitch.tscn` 10 帧 headless smoke 退出码 0 且无报错；`git diff --check` 通过。`skill_barrier.gd` 单独 `--check-only` 会报场景反向引用该脚本的既有加载报错（同类的 `skill_missile.gd` 直接检查也如此），但同一脚本经过 `--import` 与场景 smoke 均可正常加载。未做窗口验证。

## 2026-12-19：冰冻合并为单一状态、冰锥占位靠近、飞踢矩形瞄准（D-129）

- 用户要求：冰锥与其他冰冻叠加不是新增效果，而是同一个冰冻效果累加时长；冰锥蓄力图标排列更紧凑且更靠近施放者；飞踢瞄准改为矩形区域。
- `scripts/match/unit.gd`：冰冻改为单一剩余时长与一份减速比例；重复施加不新增效果、只累加剩余时间，减速比例取已有效果与新施加中的较大值；移除层数查询与多个标记点，状态提示改为一个状态环加一个标记点；寒冰环内暂停计时、灼伤互斥和清零规则不变。
- `scripts/match/pitch.gd`、`scripts/match/world_view.gd`、`scripts/tools/skill_lab.gd`：AI 快照移除冰冻层数字段；技能试验场改为显示冰冻剩余时长，并记录冰冻的开始、延长与结束。
- `scripts/match/fly_kick_runtime.gd`、`scripts/match/flying_kick_skill.gd`、`scripts/match/ai/ai_flying_kick_evaluator.gd`、`scripts/match/skill_preview.gd`、`scripts/match/unit.gd`：飞踢命中由跟随角色的圆形改为沿冲刺路径的矩形（起点到当前已移动位置，半宽为体型半径加 `hit_radius_padding`），每个目标仍只命中一次；预览改为按可通行距离截断的矩形，冲刺中提示画已覆盖的矩形；AI 沿瞄准线可达距离改为冲刺距离加目标体型半径。复用 `hit_radius_padding` 作为矩形半宽附加量，未改任何数值。
- `scripts/match/skill_preview.gd`：冰锥蓄力占位从沿射程百分比分散排列改为从蓄力环外侧起步、按弹体长度留小缝紧凑排列，并限制在射程内；射程虚线与蓄力进度环保持不变。
- 文档同步：`docs/design_decisions.md`（D-129）、`docs/match.md`（第 0 节、3.5.2、3.5.5、7.18、7.25 等）、`project_index.md`（第 1 节摘要）、`docs/history.md`。
- 只读验证：`--import` 退出码 0 且无报错；`pitch.tscn` 与 `skill_lab.tscn` 各 10 帧 headless smoke 退出码 0 且无报错；`git diff --check` 通过。未做窗口验证，新的紧凑排列与矩形预览外观尚未目视确认。

## 2026-12-19：技能词条编辑与爆裂飞弹本体大小（D-130）

- 用户要求：还要加上增删改技能词条的功能；顺便把爆裂飞弹本体大小调到 15。
- `scripts/tools/skill_lab.gd`：数值页当前技能的数值字段下方新增词条编辑区，逐行可改文本框（改名）和“删除”，并有“添加词条”追加输入行；文本即改即写入共享 `Skill.tags`，去首尾空白、忽略空行、重复只保留第一个，删空提示技能表校验要求至少一个词条；继续复用“保存到技能表”写回整个技能表，未保存仅本次运行有效。编辑词条文本框时暂停施放者键鼠输入，`_input` 在文本框聚焦时不响应 R 复位，离开后恢复。
- `scripts/match/skill_burst_missile.gd`、`scenes/match/skill_burst_missile.tscn`：`SkillBurstMissile.RADIUS` 与碰撞 CircleShape2D 半径同步从 5 调到 15；爆炸半径、伤害、击退、速度、碰撞掩码与命中逻辑不变，预览与 AI 通过同一常量自动使用新半径。
- 文档同步：`docs/design_decisions.md`（D-130）、`docs/match.md`（第 0 节、3.5.2、7.25）、`project_index.md`（第 1 节摘要）、`docs/history.md`。
- 只读验证：`--import` 退出码 0 且无报错；`skill_lab.tscn` 与 `pitch.tscn` 各 10 帧 headless smoke 退出码 0 且无报错；`git diff --check` 通过。未做窗口验证，词条按钮、文本输入即时生效与保存交互未做鼠标实测。

## 2026-12-19：技能试验场精简文字、词条独立分页、控制与修改面板分区（D-131）

- 用户反馈：最上面不需要标题和介绍；词条单开一栏，不要放在最下面；其他注释文字也删掉，占画面空间（保留 R 复位）；控制面板和修改/信息栏分开放，不要挤在一起。
- `scripts/tools/skill_lab.gd`：移除右侧最上方“技能试验场”标题、顶部操作/布置提示、数值页和词条页的说明文字与词条标题；R 复位保留并标到“重置（R）”按钮上。右侧拆成上下两块独立 `PanelContainer`（`ControlPanel` 与 `EditPanel`，间距 8），上方仅放播放/场地控制、靶子开关、施放者与两个技能栏位；下方放共享的“调整栏位”选择、三个标签页（`数值` / `词条` / `状态/记录`）以及共用状态反馈和保存按钮。
- 词条编辑从数值滚动区移入独立的“词条”页（`TagsTab`），仍即时写入共享 `Skill.tags`、去空白与重复、删空提示校验要求；词条文本框聚焦时暂停施放者输入并在 `_input` 跳过 R 复位的规则不变。数值页现在只保留参数行，保存按钮与状态行从数值页挪到标签页下方的共用底部。
- 文档同步：`docs/design_decisions.md`（D-131）、`docs/match.md`（第 0 节、7.25）、`project_index.md`（第 1 节摘要）、`docs/history.md`。
- 只读验证：`--import` 退出码 0 且无报错；`skill_lab.tscn` 15 帧 headless smoke 退出码 0 且无报错；`git diff --check` 通过。未做窗口验证，实际分区间距、标签页与按钮观感需运行查看。

## 2026-12-20：新增史莱姆队、史莱姆弹跳与史莱姆弹射（D-133）

- 用户要求新增史莱姆队：三个相同的史莱姆，打法灵活自由、冷静避战。技能为史莱姆弹跳（跳跃）与史莱姆弹射：直线发射史莱姆投射物，碰到墙壁、球或人物时在投射物处生成史莱姆召唤物；召唤物拥有 50 点生命值、每秒失去 25 点生命值，可踢球，优先射门，没有射门角度就传球。
- 数据：`scenes/match/character_table.tres` 新增 `slime` 角色（低好斗、高团队、高冷静），`scenes/match/skill_table.tres` 新增 `slime_bounce`（`JumpSkill` 资源，独立名称与参数）与 `slime_launch`（`SlimeLaunchSkill`）；`scenes/match/team_table.tres` 与 `teams/team_slime.tres` 新增史莱姆队，三个槽位都引用 `slime`，因此选角、敌方预设池、观察场与技能试验场自动读取到它。
- 新技能与召唤物：`slime_launch_skill.gd`、`skill_slime_projectile.gd`、`skill_slime_summon.gd` 及对应场景实现直线投射物、命中位置生成召唤物、生命衰减、队伍配色和自动踢球。召唤物继承 `SkillTurret` 以复用受击、分组、来源栏位清理与队伍配色接口，但独立处理物理帧，不发射炮台射弹。每次踢球依次寻找未被地形/屏障/人物挡住的射门落点、同队传球线路与安全空当解围；球不会被踢向本方球门。投射物在生成后第一个物理帧不启用本体碰撞，先完成首次踢球，避免与刚命中的球初始重叠。
- 技能 AI 与预览：`ai_slime_launch_evaluator.gd` 加入 `AiController.SKILL_EVALUATOR_SCRIPTS`，预测投射物首次碰到的地形/球/人物，只有命中点生成的召唤物能踢到球时才提交候选；`ai_jump_evaluator.gd` 的候选名与行动文本改读当前跳跃类技能的显示名，使史莱姆弹跳在日志中不再显示成普通跳跃。`skill_preview.gd` 新增史莱姆弹射的虚线射程与末端召唤物占位圈。
- 文档同步：`docs/design_decisions.md`（D-133）、`docs/match.md`（第 0 节、3.3.3、3.5.2、3.6 预览/调试/表现、7.20、7.26）、`project_index.md`（第 1 节摘要与目录树）、`docs/history.md`。
- 只读验证：`--import` 退出码 0 且无报错；`pitch.tscn` 与 `skill_lab.tscn` 各 10 帧 headless smoke 退出码 0 且无报错；修订文档差异 `git diff --check` 通过。未做窗口验证，投射物命中、召唤物自动踢球的优先顺序与画面表现仍需运行中观察。

## 2026-12-20：史莱姆弹射射弹重攻击、召唤物体型攻击范围与包裹控球（D-134）

- 用户要求：史莱姆弹射的射弹部分增加重攻击效果；史莱姆召唤物攻击范围和体型保持一致；召唤物击球改为把球包裹住、0.2 秒后再踢出，控制住球时球不会被攻击。
- 射弹重攻击：`SlimeLaunchSkill` 与 `SkillSlimeProjectile` 新增 `damage`、`knockback_speed`、`knockback_duration`、`ball_kick_speed`；射弹首次命中敌方角色或敌方召唤物时按 `take_heavy_hit` 结算并传入施放者来源，命中球时按飞行方向击飞；随后仍按原逻辑在投射物位置生成史莱姆召唤物。命中友方、跳跃空中单位、墙壁或屏障不结算攻击，只生成召唤物。`slime_launch` 的词条追加“重攻击”。
- 攻击范围：移除史莱姆弹射与召唤物上独立的 `summon_kick_range`/`kick_range` 参数；`SlimeSummon.get_attack_radius()` 改为 `get_body_radius() × attack_range_scale`（无有效施放者时使用 `Unit.DEFAULT_ATTACK_RANGE_SCALE`），检测球时按“攻击半径 + 球半径”与角色 `AttackRange` 的圆形重合规则一致。`Unit` 新增 `DEFAULT_ATTACK_RANGE_SCALE` 常量供角色默认倍率与召唤物回退共用。
- 包裹控球：`Ball` 新增攻击保护状态、`begin_hold()`/`cancel_hold()`/`release_hold_and_kick()` 与 `is_attack_protected()`/`is_attack_protected_by()`；受保护时球停止物理与拖尾、碰撞层暂时归零，`redirect()`、`receive_barrier_push()` 与普通击打均忽略它。`SlimeSummon` 发现球后先调用 `begin_hold()` 把球放进本体（本体 `z_index` 更高会盖住球），从包裹后的位置选好射门/传球/解围目标并保存球速，经过 `hold_duration`（默认与共享资源均为 0.2 秒）后调用 `release_hold_and_kick()` 踢出；包裹时绘制体外半透明胶质圈。召唤物在控制期间被清除、被伤害清空生命或场景销毁时只 `cancel_hold()` 原地释放球，不踢出。
- 技能资源：修订时保留了 `skill_table.tres` 中已有的史莱姆弹射试玩调参（弹射速度、冷却、召唤物生命、踢球间隔与射门球速），没有用脚本默认值覆盖；只追加本次的重攻击参数、`summon_hold_duration`，移除不再存在的独立踢球距离字段，并更新词条。
- 技能 AI：`ai_slime_launch_evaluator.gd` 同时提交通用弹道模型评估的重攻击候选与瞄准球的召唤物候选；重攻击候选覆盖击球/打敌的期望收益，召唤物候选使用 `SlimeSummon.RADIUS × attack_range_scale + 球半径` 判断命中点是否可踢，球直接挡住投射物时交由重攻击候选处理。
- 文档同步：`docs/design_decisions.md`（D-134，追加并说明局部修订 D-133）、`docs/match.md`（第 0 节、3.5.2、表现、7.26）、`project_index.md`（第 1 节摘要）、`docs/history.md`。
- 只读验证：`--import` 退出码 0 且无报错；`pitch.tscn` 与 `skill_lab.tscn` 各 10 帧 headless smoke 退出码 0 且无报错；`git diff --check` 通过。未做窗口验证，重攻击命中、球的包裹/免伤/释放和召唤物画面仍需运行中观察。

## 2026-12-20：修复非穿透投射物穿过墙与球门

- 用户反馈：墙和球门应阻挡非穿透类型投射物，但飞弹会直接穿过去。
- 根因：投射物 `Area2D` 及各脚本把 `monitorable` 设为 `false`；在当前引擎下这会让 `body_entered` 收不到墙、球门等 `StaticBody2D` 的进入通知，飞行逻辑继续把投射物瞬移过去。
- 修复：`skill_missile`、`skill_burst_missile`、`skill_turret_projectile`、`skill_slime_projectile` 场景与 `skill_hook_projectile` 的 `Trigger` 移除 `monitorable = false`；`skill_ice_spike.gd`、`skill_wind_blade.gd`、`skill_ignite.gd`、`skill_heal_bomb.gd` 的 `_ready()` 不再关闭 `monitorable`，统一恢复默认的开启监测。碰撞层仍为 0，不改变目标筛选、伤害、速度、射程、AI 或手感数值；穿透类风刃/点火的穿人规则与治疗弹穿墙规则不变，钩子本体仍由 `move_and_collide()` 撞墙停止。
- 连带修复：`skill_slime_projectile.gd` 的命中回调在物理查询刷新期间添加史莱姆召唤物会报“Can't change this state while flushing queries”；现立即停止投射物并延迟到帧末执行 `_finish_hit()` 生成召唤物，命中处位置不变。
- 文档同步：`docs/match.md` 第 0 节地形层、`docs/history.md`。
- 只读验证：墙与球门探针中飞弹、爆裂飞弹在命中后按预期消失；`--import`、`pitch.tscn` 与 `skill_lab.tscn` headless smoke 均退出码 0 且无项目脚本错误。未做窗口验证。

## 2026-12-20：准备界面技能图标悬停详情与技能简介编辑（D-136）

- 用户要求：修改准备页面右边的球员详情页，技能不显示右键/Shift，直接显示技能图标；鼠标放上去时查看技能词条和简介；技能测试工具要可以修改技能简介。
- `Skill` 新增 `@export_multiline var description`（默认为空，仅展示用）；`match_prepare.tscn` 的 `%DetailSkills` 改为“技能”标题加 `%SkillIcons`，`match_prepare.gd` 内置 `SkillIcon` 沿用 HUD 占位图标样式并设悬停提示（技能名、词条、简介，空值有占位文案，自定义提示标签自动换行）。
- `skill_lab.gd` 修改/信息面板新增“简介”页：多行文本框即时写入当前调整栏位技能的 `description`，状态行给出已应用提示，与数值、词条共用“保存到技能表”；编辑简介时暂停施放者输入且 R 不复位。
- 只读验证：`--import` 与 `match_prepare.tscn` / `skill_lab.tscn` headless smoke load；未做窗口验证与悬停视觉验收。
- 文档同步：`docs/design_decisions.md`（D-136）、`docs/flow.md` 第 0/3/4/8 节、`docs/match.md` 第 0/7.25 节、`project_index.md` 第 1 节、本文件。

## 2026-12-20：准备界面技能悬停改为显式详情面板、两个技能分行（D-138）

- 用户反馈：D-136 的原生悬停提示无效；两个技能要分别放在两行。
- `match_prepare.tscn`：`%SkillIcons` 由水平排列改为纵向 `VBoxContainer`；`%DetailSkills` 内新增默认隐藏的 `%SkillTooltip`（`PanelContainer`）与自动换行 `%SkillTooltipLabel`。
- `match_prepare.gd`：`SkillIcon` 不再设置 `tooltip_text` 或覆盖 `_make_custom_tooltip`，只保存当前技能；两个图标分别连接 `mouse_entered`/`mouse_exited`，悬停时在图标下方展开详情面板显示技能名、词条与简介，移出即收起，切换预览时同步刷新。
- 只读验证：`--headless --import`、`match_prepare.tscn` 与 `skill_lab.tscn` smoke load；未做窗口验证与悬停人工验收。
- 文档同步：`docs/design_decisions.md`（D-138）、`docs/flow.md` 第 0/3/4/8 节、`docs/match.md` 第 0/7.25 节、`project_index.md` 第 1 节、本文件。

## 2026-12-20：首版 16 队淘汰赛与对阵表（D-139）

- 用户确认先实现一版赛事；收口为单届 16 队四轮单败淘汰：玩家只打自己的比赛，同轮其他对局在玩家结算后按预置种子自动结算；输即止步，赢下决赛夺冠；止步或夺冠后从对阵表开始新赛事并创建新 Run。本轮不扩展训练、招募、金币或战术。
- 数据：新增 `scripts/run/tournament_state.gd`（`TournamentState`：16 席、四轮对阵、当前轮/对手/冠军查询、按轮次幂等结算与种子强度自动晋级）；`RunState` 增加 `tournament`、`start_tournament()`、`record_tournament_result()`，移除对手队伍随机流与 `roll_next_opponent_index()`。15 个对手席位复用现有预设队伍、以种子编号区分；玩家按预置对位依次面对 16、8、4、2 号种子。
- 流程与界面：新增 `scenes/flow/tournament_bracket.tscn` / `scripts/flow/tournament_bracket.gd`，四列展示 16 强至决赛；`game_flow.gd` 改为选角→对阵表→准备→比赛→结算→对阵表，准备界面显示当前轮次与种子对手；结算界面新增 `%TournamentLabel` 与“查看对阵”按钮，并改用滚动容器避免内容超出窗口；赛事结果在释放球场前按当前轮次记录一次。
- 文档同步：`docs/design_decisions.md`（D-139）、`docs/flow.md` 第 0/2/3/4/5/6/7/9 节、`docs/run.md` 第 0/2/3/7/8/9/11 节、`docs/match.md` 第 0/2.1/3.3.3/9.2 节、`docs/game_framework.md` 第 3/5.1 节、`project_index.md` 第 1/2/5 节、本文件。
- 只读验证：`--headless --import`、`tournament_state.gd` / `run_state.gd` / `tournament_bracket.gd` / `game_flow.gd` 的 `--check-only`、`game_flow.tscn` / `tournament_bracket.tscn` / `match_result.tscn` 的 10 帧 smoke load 均退出码 0 且无脚本错误；`git diff --check` 通过。未做窗口验证；四轮晋级与终局的运行路径未做自动运行测试，只经静态核对。

## 2026-12-20：准备左栏上场灰名与技能图标、右栏图标加全称、比赛画面随窗口放大（D-141）

- 用户要求：准备阶段左栏已上场队员名字变灰，名字右侧靠右显示两个技能图标，左栏不因角色名字长短伸缩；右栏球员详情改为方形图标加技能全称；比赛界面窗口拉大时画面一起放大，不再只是中间一小块。
- `match_prepare.gd` / `match_prepare.tscn`：`LeftPanel` 固定宽度、不扩展并裁剪内容；队员行的名字放进独立裁剪框（省略超长文本），其后追加两个 `SkillIcon`，整行仍由 `PrepareMemberRow` 处理点击与拖动；`_update_member_lineup_styles()` 按 `RunState.lineup` 给已上场名字加灰色覆盖，下场时移除。右栏每个技能占一行，由 `SkillIcon` 与技能全称 `Label` 组成，空栏位显示“未装备技能”；悬停信号改接到技能行，仍控制 `%SkillTooltip` 展开与收起。
- `game_flow.gd`：比赛开始前保存窗口内容缩放设置并切换为 `canvas_items` + `keep`（基准为项目视口尺寸），使球场、HUD 与比赛界面随窗口等比放大、比例不符时留边；离开比赛（`_clear_pitch()`）还原原设置，不修改 `project.godot`，不影响准备界面与作者工具。
- 只读验证：`--headless --import`、`match_prepare.tscn`、`game_flow.tscn`、`skill_lab.tscn` headless smoke load 均退出码 0、无错误；未做窗口验证、悬停人工验收与放大缩放的实际观感确认。
- 文档同步：`docs/design_decisions.md`（D-141）、`docs/flow.md` 第 0/3/4/8 节、`docs/match.md` 相机关联条目、`project_index.md` 第 1 节、本文件。

## 2026-12-20：角色与技能解耦（D-142）

- 用户要求：角色性格/打法不能和技能强关联，因为角色可以换技能；代码层面也不要出现这种实现。
- 文档：`docs/team_design_template.md` 升到 v4，明确角色档案与技能分开填写；`docs/team_design_draft.md` 的四队角色档案去掉了技能专属表述，技能用途、AI 使用要求只留在对应技能下。
- 实现约束：追加 D-142，明确角色风格、职责、性格、描述与 AI 性格属于角色自身，技能效果、表现与 AI 评估随当前装备的技能动态生效；不得按角色 id、名字、tag 或专属分支决定技能规则。
- 只读核对：现有 AI 技能评估器按当前装备栏位查找技能类型，性格权重按通用行为目的计算，检索未发现按角色名/角色 id 写死技能的分支。本轮仅改设计文档，未改代码、场景或资源。

## 2026-12-20：礼花气球血条与球门反弹、己方召唤物不挡己方技能、弹簧跳跃下一跳预览（D-148）

- 用户要求：气球召唤物血条改短且不随体型变大；己方召唤物不阻挡己方技能；气球在球门上反弹；弹簧跳跃起跳后的预览直接显示下一个落地的范围。
- `skill_balloon.gd`：血条宽度改为固定常量 `HEALTH_BAR_WIDTH`，不随当前半径变化；墙面扫掠不再排除球门，气球撞球门按法线反弹且不扣球门血量，已破球门不阻挡。
- `skill_burst_missile.gd`、`skill_slime_projectile.gd`：命中己方 `SkillTurret`（炮台、史莱姆召唤物、礼花气球）直接返回，飞弹与史莱姆射弹继续飞行；史莱姆射弹穿过己方召唤物时不生成新召唤物；敌方召唤物仍按原规则结算。
- `skill_spring_jump_preview.gd` 改为实时下一跳预览：`origin_position` 为当前这一跳落点，按 `Unit.get_chained_jump_preview_offset()` 每物理帧重算下一落点（玩家为鼠标位置，AI 为控制器写入的向量，并复用 `find_jump_landing` 地形调整）；`JumpRuntime` 起跳回调补传当前跳位移作零向量兜底；`SpringJumpSkill.on_hop_started` 只在仍有后续跳跃时生成预览并按单位/栏位替换旧预览，最后一跳不生成；连跳被打断时预览自行清理。
- 文档同步：`docs/design_decisions.md`（D-148）、`docs/match.md`（第 0 节、7.27）、`project_index.md`（第 1 节摘要）、本文件。
- 只读验证：`--headless --import`、`pitch.tscn` 与 `skill_lab.tscn` headless smoke 退出码 0 且无项目脚本错误；未做窗口试玩与视觉验收。

## 2026-12-20：弹簧跳跃视觉范围分层：玩家预览与落点伤害范围提示（D-149）

- 用户要求：玩家释放弹簧跳跃时能看到预览跳跃距离；其他人释放时只给玩家看落点伤害范围，并理清玩家预览与伤害范围预览的关系。
- `SkillSpringJumpPreview` 明确为玩家本人（`Player` 且 `input_enabled`）专用的下一跳完整跳跃预览：单跳最大距离圈、按当前鼠标实时计算的下一落点轨迹、落点与落地轻攻击范围；最后一跳没有下一落点，不生成该预览。
- 新增 `SkillSpringJumpDamageTelegraph`（`scripts/match/skill_spring_jump_damage_telegraph.gd`）：非玩家施放者（AI 队友、敌人及作者观察场中由 AI 接管的玩家单位）每次起跳时，在当前这一跳的落点只显示与 `landing_radius` 同半径的圆形伤害范围提示，沿用 `SkillTelegraphVisual` 的队伍范围配色（我方蓝、敌方红）；不显示距离圈、轨迹或下一跳预测。
- `SpringJumpSkill.on_hop_started()` 通过 `_uses_player_preview()` 分流；每次起跳由 `_dismiss_previews_for()` 清掉旧视觉，两类节点共用 `SkillSpringJumpPreview.GROUP_NAME` 并加入 `skill_effects` 组，落地、连跳中断或重新开球时清理。落地冲击高亮 `SkillSpringJumpImpact` 对所有施放者保留。
- 文档同步：`docs/design_decisions.md`（D-149）、`docs/match.md`（第 0 节技能预览说明、7.27）、`project_index.md`（目录树补新脚本）、本文件。未改动伤害判定、射程、落点决策、AI 或数值。
- 只读验证：`--headless --import`、新脚本与 `spring_jump_skill.gd` 的 `--check-only`、`pitch.tscn`（120 帧）与 `skill_lab.tscn`（15 帧）headless smoke 均退出码 0 且无项目脚本错误；未做窗口试玩与视觉验收。

## 2026-12-20：杜布、朱莉叶、老奶奶、滚动出击与豆腐要塞（D-150）

- 用户要求：新增三名角色与两种技能；杜布守门优先，滚动出击锁定方向并在接触敌人或球时范围重攻击、停球；豆腐要塞放出共 8 块圆形屏障并展开为圆弧防线，AI 只在防守压力很大时使用；朱莉叶有格斗家特质，带“拳脚”词条的技能冷却减少 30%；老奶奶慢速、低主动性，不擅长追球和破门。
- 数据：`character_table.tres` 新增 `dubu`、`juliet`、`grandma`；`CharacterTemplate`/`UnitProfile`/`Unit` 增加通用特质冷却减免字段与 `ai_chase_priority`；`skill_table.tres` 新增 `rolling_attack`、`tofu_fortress`；重拳、飞踢加入“拳脚”词条；朱莉叶默认飞踢+重拳，杜布默认滚动出击+豆腐要塞，老奶奶默认空栏位。本次不新增预设队伍或赛事签位。
- 新技能与 AI：新增 `RollingAttackSkill`/`RollingAttackRuntime`、`TofuFortressSkill`/`TofuBarrier`，并接入 `SkillPreview`、`AI` 前置检查、目的收益评估器、技能试验场和重置清理；`TeamAI` 认领距离除以追球主动性，默认值保持旧行为。`skill_lab.gd` 角色页增加追球主动性、减免词条与缩减比例编辑。
- 只读验证：`--headless --import`、新增与修改的核心脚本 `--check-only`、`pitch.tscn` 300 帧多次、`skill_lab.tscn`/`ai_observation.tscn`/`game_flow.tscn` 120 帧 headless smoke 均退出码 0 且无项目脚本错误；`git diff --check` 通过。未做窗口试玩，实际命中、屏障封堵与 AI 手感仍需运行观察。
- 文档同步：`docs/design_decisions.md`（D-150）、`docs/match.md`（第 0 节、3.3.1、3.5.2、7.20、7.22、7.25、新增 7.28）、`project_index.md`（第 1 节与目录树）、本文件。

## 2026-12-21：滚动出击 AI 改为首次接触与球权推演（D-151）

- 用户反馈：滚动出击应当把球控制住并用范围击退争夺球权；滚动速度慢、难以主动出击；当前 AI 经常出击撞到人然后球漏了。
- 原因：旧评估器把球路与敌方目标分开评分，球路只用 `find_intercept_position()` 的宽松截点，不检查滚动路径上是否先碰到敌人/炮台/墙，也不检查停球后谁先能拿到球；撞人选项不要求球在撞击范围内；我方已能普通击打、已占先机或球正朝对方球门发展时也会提交。
- 评估器：`ai_rolling_attack_evaluator.gd` 重写为逐帧推演——按滚速/时长/地形/球路/敌方移动找首次接触，要求撞击范围停住球并比较停球后双方进入击打范围的时间（计入击退位移/时长、击打冷却、火箭冲撞击退免疫）；只保留“保护球门”与“争抢球权”两类候选，增加普通击打/队友可击球/我方正常领先/我方攻势球/球被包裹等否决门槛；候选方向取自未来球路与敌方移动采样，并以本帧实际瞄准误差后的方向推演。
- 只读快照：`WorldView.UnitSnapshot.strike_cooldown_left`、`WorldView.ball_attack_protected`、`WorldView.TurretSnapshot`/`WorldView.turrets`，由 `Pitch._build_world_view()` 填充；不改技能数值、判定、词条、玩家输入与其他技能。
- 文档同步：`docs/design_decisions.md`（D-151）、`docs/match.md`（7.28 AI 与快照说明）、本文件。只读验证：三个改动脚本 `--check-only` 与 `pitch.tscn` 300 帧 headless smoke 均退出码 0 且无脚本错误；未做窗口试玩，实际命中率与出手频率仍需运行观察。

## 2026-12-21：豆腐要塞相切几何、碰墙停下、防挤球与 AI 重做（D-152）

- 用户要求：铺满后相邻圆相切、可调参数以相切为基础；屏障碰墙停止；修复贴墙释放把球穿墙挤出地图外；并分析这个长冷却、防守与组织进攻强、覆盖范围广的技能，优化 AI。
- 几何参数：`TofuFortressSkill` 移除独立导出的 `travel_distance`；停止半径由 `barrier_radius / sin(half_step)` 推导，`get_radial_directions()` 按有效张角均匀排布（起始半径上排不开时收窄夹角），默认配置（共享技能表与脚本默认同步）下相邻圆心距等于直径、铺满后两两相切。共享技能表 `barrier_radius` 调到与脚本默认一致，以在相切后保持较宽的覆盖。
- 碰墙与防挤球：`TofuBarrier` 由 `StaticBody2D` 改为 `CharacterBody2D`（掩码只含墙层与球层，浮空运动）；`TofuFortressSkill` 激活时用 `PhysicsDirectSpaceState2D.cast_motion()` 从施放者中心沿各径向对屏障圆做扫掠，得到每块屏障被墙截断的实际起止半径（`get_barrier_placements()`），新预览与 AI 共用同一几何。运行时 `move_and_collide()` 再次防墙；碰球只暂停、不推球也不重叠，球离开后继续，消除贴着墙和球生成时把球挤出墙外的挤压。
- 只读快照：`WorldView.wall_space` 由 `Pitch._build_world_view()` 注入物理空间只读查询；预览在 `show_preview()` 缓存含墙截断的落点，`_draw_tofu_fortress()` 按实际落点绘制。
- AI：`ai_tofu_fortress_evaluator.gd` 重写——无屏障基准球路与逐候选（未来球路采样、场地中心、两侧球门中心/开口两端）完整推演对比；推演含屏障展开、碰墙截断、被球挡住、圆形反弹与逐帧球路/双方进球时刻/双方进入击打范围时间。评分三类：保护球门；射门/推进/争抢球权（反弹进球或明显改善球权归属与推进）；封锁球路（对手明显先拿到球且屏障能在其拿球前铺满时，覆盖射门线路或前场解围线路）。正常走位来得及接、普通低收益反弹、本来就进的本方攻势球、反弹后仍丢球权或仍进本方球门的方案都拒绝。
- 文档同步：`docs/design_decisions.md`（D-152）、`docs/match.md`（第 0 节摘要、3.5 豆腐要塞、参数表、预览、7.28 的豆腐要塞/AI/预览）、本文件。
- 只读验证：`--headless --import`；`tofu_fortress_skill.gd`/`tofu_barrier.gd`/`skill_preview.gd`/`world_view.gd`/`pitch.gd`/`ai_tofu_fortress_evaluator.gd` 的 `--check-only`（屏障脚本的 check-only 会附带既有场景脚本加载的噪声提示，脚本退出码 0）；`pitch.tscn`、`skill_lab.tscn`、`ai_observation.tscn` headless smoke 均退出码 0 且无项目脚本错误；`git diff --check` 通过。未做窗口试玩；贴墙落点、相切覆盖与 AI 出手频率仍需运行观察。

## 2026-12-21：冰锥 AI 蓄力瞄准逐步转向与蓄满必放（D-153）

- 用户反馈：AI 蓄力瞄准时不会换方向，最后释放时一帧甩过去很不真实；AI 还会一直蓄力不放。
- 机制分析：冰锥按住蓄力可移动，每满 `charge_time` 增加一枚，蓄满 `spike_count` 枚后才能发挥全部收益；松开时按当前已蓄出数量以 `shot_interval` 连发，AI 的连发器在松开时锁定方向，不在发射中逐枚重算。旧评估器只在开始蓄力与松开时各算一次预判：蓄力中预览方向固定，松开帧才把方向覆盖成最新预判。蓄满后的松开只是一项普通技能候选，仍要与其他技能、性格权重、决策温度抽样竞争，还会被个人反应延迟提前返回；落选后意图被其他技能占用，而单位正在蓄力又无法使用其他技能，于是长期不松手。
- 运行时：`SkillActionRuntime` 记录蓄力瞄准目标方向，在 `tick()` 中按技能允许的最大角速度逐步转向，松开时未另给方向就沿用当前实际方向；`Unit.set_skill_charge_aim()` / `get_skill_charge_direction()` 转发，`Skill.get_charge_aim_turn_rate()` 为基类默认 0，`IceSpikeSkill` 沿用 `max_turn_radians_per_second` 作为 AI 蓄力转向上限。`SkillPreview._process()` 跟随当前实际蓄力方向重绘；玩家瞄准仍走原有鼠标方向，不调用该目标接口。
- AI 意图：`AiIntent.charge_aim_direction` 只更新蓄力瞄准，不重新蓄力或开始冷却，`Pitch._apply_ai_intents()` 在技能释放前施加并清空；`WorldView.UnitSnapshot.skill_charge_direction` 提供每栏位当前实际瞄准方向。
- AI 评估：`ai_ice_spike_evaluator.gd` 新增 `handle_charge()` 并由 `AiController._update_charging_skills()` 在反应延迟与统一择优之前调用；蓄力中按“剩余蓄力时间 + 连发中心偏移 + 单枚飞行时间”重算预判方向，锁定首选目标并用小幅收益优势门槛抑制来回切换。蓄满后直接请求松开（`_request_charge_release()`），不参与统一择优；无有效目标时仍按当前瞄准方向松开。开始蓄力仍按统一收益线评估，冻结灼伤目标跳过、命中概率与冷却成本模型不变。
- 文档同步：`docs/design_decisions.md`（D-153）、`docs/match.md`（第 0 节摘要、7.13 意图、7.24 冰锥与边界）、本文件。
- 只读验证：`--headless --import`、`pitch.tscn` headless smoke、`ai_ice_spike_evaluator.gd` 的 `--check-only` 均退出码 0 且无脚本错误；未做窗口试玩，转向观感与蓄满释放频率仍需运行观察。

## 2026-12-23：失衡机制修改：按生命值延长击退时长、0 血撞墙硬直与强控灰显（D-164）

- 用户反馈：失衡带来的负面效果不明显，回复过快让伤害容易被抹掉；需要更长的脱战延迟与更慢的恢复，并测试血量越低越容易被推动、0 血撞墙硬直、击退主要体现为时间而非速度、强控状态外观灰显。
- 运行时：`Unit` 新增 `full_health_knockback_multiplier`、`empty_health_knockback_multiplier`、`knockback_wall_stun_duration`、`hard_control_gray_strength`；`imbalance_knockback_multiplier` 改为击退时长倍率，恢复延迟与速率基线调慢。`_apply_hit_knockback()` 保持初速度不变，击退时长乘以 `get_hit_knockback_multiplier()`（非失衡按生命比例插值，失衡取失衡倍率）；`apply_knockback()` 仍不套用倍率（D-097）。生命值为 0 时在击退移动后检测墙体/球门碰撞，清除击退并施加眩晕作为硬直，每次击退只触发一次。
- 外观：`is_hard_controlled()` 覆盖眩晕、硬直与被火箭冲撞顶住；`_sync_hard_control_visual()` 在强控状态切换时把角色本体颜色向灰色偏移，攻击闪白补间按剩余时间接续到当前底色，血条、攻击范围与技能提示不受影响。
- 文档同步：`docs/design_decisions.md`（D-164）、`docs/match.md`（第 0 节摘要、3.5 单位规则与参数/接口表、3.5.2 攻击分类、火箭冲撞提前停止击退）、本文件。
- 只读验证：`--headless --import`、`unit.gd` 的 `--check-only`、`pitch.tscn` headless smoke 均退出码 0 且无脚本错误；未做窗口试玩，恢复节奏、撞墙硬直与灰显观感仍需运行观察。

## 2026-12-23：技能试验场增加敌方失衡开关（D-165）

- 用户要求：`skill_lab.tscn` 增加切换敌人失衡状态的开关，用于测试失衡击退与撞墙硬直。
- 运行时：`Unit` 新增调试方法 `set_debug_imbalanced(enabled)`，开启时清零生命、进入失衡并清除快速恢复与受击计时，关闭时调用 `reset_health()`；正式流程不调用。
- 技能试验场：控制面板靶子开关下方新增“敌方失衡”复选开关；开启时立即并每帧保持敌方靶子 0 血失衡，关闭时恢复满血并退出失衡；重置（按钮与 R 键）保持开关状态并在重置后重新强制失衡；敌方靶子关闭时保留开关状态，重建场地时自动生效。事件记录补充失衡开始/结束，状态区沿用“失衡”后缀。
- 文档同步：`docs/design_decisions.md`（D-165）、`docs/match.md`（第 0 节摘要、7.25 技能试验场）、本文件。
- 只读验证：`--headless --import` 退出码 0 且无报错；`skill_lab.tscn` 15 帧 headless smoke 退出码 0 且无报错；未做窗口验证，开关排版与实际保持/恢复交互需窗口确认。

## 2026-12-23：球高速阻尼与技能试验场球参数（D-168）

- 用户要求：增加球速限制（球速大于阈值时越快减速越快，低速仍匀速减速），并把球速、球大小等球相关参数加入 `skill_lab` 可调整与保存。
- 球：`Ball` 新增 `radius`（同步碰撞形状与视觉缩放，`get_radius()` 返回该半径）、`high_speed_threshold` 与 `high_speed_deceleration_rate`；`_slow_down` 在球速超过阈值时按“（球速 − 阈值）× 系数”在固定减速之上额外减速；`trail_color` 在非加时赛修改时同步退出加时赛恢复用的底色。
- AI 预测同步：`WorldView` 新增球的阈值/系数及球速衰减、停止距离、路程与到达用时换算；`Pitch._build_world_view()` 从球同步新参数；球路推进、门将到门线用时与横向落点、豆腐要塞球路推演改用同一套高速减速规则。
- 技能试验场：修改/信息面板新增“球”页，列出球半径、固定减速度、高速阈值、高速减速系数、弹力墙加速、运动拖尾开关/时长/宽度比例/颜色与加时赛颜色；数值、布尔与颜色修改即时作用于试验场的球，重建场地后继续应用；“保存到球场景”用新的球场景实例套用当前参数后打包写回 `scenes/match/ball.tscn`，不写入运行时位置或速度；状态行增加球场景已保存/未保存状态。
- 文档同步：`docs/design_decisions.md`（D-168）、`docs/match.md`（第 0 节当前实现摘要、3.4、6.1、7.8 球路预测、7.25）、本文件。
- 只读验证：`--headless --import` 退出码 0 且无报错；修改脚本 `ball.gd`、`world_view.gd`、`pitch.gd`、`ai_move_policy.gd`、`ai_tofu_fortress_evaluator.gd`、`skill_lab.gd` 的 `--check-only` 均退出码 0；`skill_lab.tscn` 30 帧 headless smoke 退出码 0 且无报错。未做窗口验证，球高速手感与“球”页排版、颜色控件及“保存到球场景”的实际写回需窗口确认。

## 2026-12-23：赛前准备 → 比赛 → 暂停 → 继续同场景连续转场（D-172）

- 用户要求：进入赛前准备时就创建并挂载本轮真实 `Pitch`，准备、比赛与暂停共用同一球场；点击开始不重建球场，连续过渡到正常取景与唯一一次开场倒计时；正式比赛正常阶段按 Esc 暂停为只读赛前 UI，继续不重播倒计时。
- flow：`game_flow.gd` 改为在 `_show_match_prepare()` 创建并挂载真实球场，进入准备即启用比赛内容缩放、结算时还原；`_start_match()` 锁定阵容并启动转场；新增流程阶段机与转场完成握手，锁定开始/继续/Esc 重复触发；`MatchPrepare` 保持常驻透明覆盖层，通过 `panel_transition_duration` 驱动面板滑出/滑入与标签淡出，暂停时只读并复用同一组详情/按钮。
- match：`Pitch` 新增正式预览模式、预览单位同步、锁阵容开赛与暂停/继续相机转场；`MapPreview` 改为透明交互层，不再绘制独立略缩图，点击区/名字/落点环统一按真实重生点与当前相机投影计算；暂停使用场景树冻结完整模拟，清理玩家按住输入且不重置比赛状态；`Pitch.pause_camera_transition_duration` 控制暂停相机转场，`_camera_tween` 统一镜头补间所有权；直接打开球场、AI 观察场与技能试验场的原开场行为保持不变。
- 文档同步：`docs/design_decisions.md`（D-172，局部修订 D-024、D-068、D-069、D-089、D-090）、`docs/flow.md`、`docs/match.md`、`project_index.md`、本文件。
- 只读验证：`--headless --import` 退出码 0 且无错误行；`game_flow.tscn` 30 帧 headless smoke 退出码 0 且无错误行；`pitch.gd`、`game_flow.gd`、`match_prepare.gd`、`map_preview.gd` 的 `--check-only` 均退出码 0。未做窗口验证，准备页真实球场取景、拖动/点击投影对齐、面板滑动、相机连续性、暂停只读 UI 与连续暂停/继续仍需窗口验收。

## 2026-12-23：读取预算改为按任务分档，索引增加主题路由

- 起因：另一会话写球队角色设计稿时文档读取接近旧额度上限。排查结论：路由只到模块级；按行数计的额度自 2026-12-09 起未随文档增长调整，且不计行长（决策表单行数百字、`match.md` 第 0 节段落级长行），每次命中段固定 41–81 行，写作类任务还把待改文件计入。
- 用户决定：改规则和路由表；本次不瘦身 `match.md` 第 0 节与决策表。
- 规则变更：读取预算按任务分档（单模块小改 200 行、跨模块或机制类 400 行、写设计稿与维护约定按需），只计正文章节，检索定位的输出与本任务要写的文件不计；决策表优先按决策编号定位；“不整读模块文档”不变。
- 路由变更：`project_index.md` 第 5 节增加“主题 → 小节”路由表；主题路由引用的小节新增、改名或删除时同步改表。
- 文档同步：`project_rules.md` 第 0/3/8/11 节、`AGENTS.md` 第 2/9 节、`project_index.md` 第 0/5/7 节、本文件。

## 2026-12-24：确认逻辑 2D 平面与透视 3D 表现方向，补全迁移设计态方案

- 起因：用户确认新的视觉方向——比赛逻辑、物理碰撞、AI、技能判定与交互继续严格使用原 2D 平面；画面迁移为透视 3D 表现、不采用正交；地图使用 3D，角色以 Blender 低模、像素贴图与骨骼动画为长期主路线；2D UI、关键地面提示与调试覆盖层可保留；3D 表现只读逻辑状态，不得反向驱动物理或玩法。本轮只做设计决策与迁移清单，不写代码、不改场景资源、不提交 Git。
- 正式决策：`docs/design_decisions.md` 追加 D-180～D-184（`CONFIRMED`）；“视角与维度”未决项改写为已确认部分由 D-180～D-184 消解、仅透视镜头具体表现参数待定；“正式美术介入时间”未决项保留待定，长期路线归 D-182。
- 草案同步：`docs/game_framework.md` 第 7.1 节去掉“基线提案”标记并指向正式决策，第 14/16 节维度与视觉方向条目同步，末句基线说明限定范围。
- 设计态方案：`docs/match.md` 新增第 14 节（分层与硬性规则、接触点盘点、分批迁移清单与回归检查点、候选透视镜头参数名与节点）；`docs/flow.md` 新增第 10 节（准备页取景、`MapPreview` 投影、暂停只读与连续转场、内容缩放、释放清理）；`docs/core.md` 第 6 节补充透视 3D 迁移设计态条目（3D 表现子树挂 `World` 下、由 `match` 管理）。
- 约定同步：`project_index.md` 第 5 节主题路由新增“透视 3D 表现迁移（设计态）”行、第 8 节“方向已确认，细则未定”条目更新；`project_rules.md` 第 6.2 节新增设计态条目、第 6.3 节新增逻辑与表现分层强制规则；`AGENTS.md` 第 3 节待定项与禁止改变方向条目更新、第 5 节新增逻辑与表现分层条目。
- 核对范围：仅修改设计文档与约定文档；未改 `.gd`/`.tscn`/`.tres`；未运行 headless 或窗口验证；未提交 Git。

## 2026-12-24：实现 match 局部 2D→透视 3D 投影基础与静态透视相机执行层（D-185）

- 授权范围：用户明确授权实现 2D 逻辑坐标与透视 3D 表现之间的投影基础，暂不全量迁移地形与角色；仅改 match 必要脚本及必要接入，不新增 Autoload、事件总线或 `SubViewport`，不改物理位置、碰撞层、AI、技能判定、手感数值、输入映射与流程生命周期，不做窗口验证，不提交 Git。
- 正式决策：`docs/design_decisions.md` 追加 D-185（`CONFIRMED`）；初始透视相机参数、映射参数与局部启用开关经用户确认（文档只记参数名、作用与归属，不记取值）。
- 脚本：新增 `scripts/match/pitch_view.gd`（`PitchView`，运行时创建透视 `Camera3D`、逻辑↔3D 地面映射与视觉高度换算）与 `scripts/match/pitch_projection.gd`（`PitchProjection`，渲染视口/窗口/UI 坐标空间区分、透视射线与逻辑地面求交、2D `Canvas` 回退）；`scripts/match/pitch.gd` 增加默认关闭的 `use_perspective_view`、投影参数导出与统一接口；`scripts/match/player.gd` 三处鼠标读取与 `scripts/match/skill_ice_spike_volley.gd` 一处收口到 `get_mouse_plane_position()`。未改 `.tscn`、`.tres`、`project.godot`；`--import` 为新脚本生成 `.gd.uid` 文件。
- 排查记录：`player.gd` 初版用 `as Pitch` 形成 `pitch.gd → player.tscn → player.gd → Pitch` 循环依赖，导致 `--import` 在 `pitch.gd:192` 报 `SKILL_TABLE` 类型错误并连带多个脚本编译失败；对照未改动的 `HEAD` 副本导入干净，改为父节点 `has_method()` / `call()` 动态调用后消除，2D 瞄准结果不变。
- 只读验证（固定硬超时）：`--import`、`pitch.tscn` smoke load 与 5 个新增/大改脚本的 `--check-only` 均退出码 0 且无 `ERROR` / `SCRIPT ERROR`；未做窗口验证；未提交 Git。
- 尚未人工验证：透视 3D 实际画面与取景、启用开关后 `Camera3D` 渲染与鼠标射线手感、关闭时 2D 瞄准逐像素等价、透视模式下窗口/UI 坐标换算与低分辨率 `SubViewport` 预留、启用后现有 `Camera2D` 转场/推近/震动尚未迁移、运行态性能与真实输入事件一致性。
- 文档同步：`project_index.md`、`docs/design_decisions.md`、`docs/match.md` 第 0/13/14 节、`docs/flow.md`、`docs/core.md`、`docs/game_framework.md`、`project_rules.md`、`AGENTS.md`、本文件。

## 2026-12-25：从本地 12-24 改动移植地图编辑器与六个新技能逻辑（D-187～D-189）

- 取舍：GitHub 最新 `origin/main`（`feb89ab`，透视球场与逻辑表现分层，占用 D-180～D-186）为准；本地未推送的 D-180～D-184（伤害/击退统一公式、AI 能力分层、AI 寻路等）不随本次合入，只移植 2026-12-24 下午的地图编辑器改动与六个新技能（蝶舞、激光、闪电冲击、召唤狗狗、蝙蝠群、风弹）的逻辑和配套 AI；用户明确地图编辑器保持纯 2D、技能只移逻辑不管视觉表现，因此未接入透视绘制层。
- 地图编辑器（D-187）：`MapPreset` 重生点拆分、球门偏移中心镜像、`map_editor.gd` 工具栏/单键保存/尺寸锚定重映射、7 张地图重生点数据迁移与 `map_custom_3.tres` 新地图（弯道球场）来自本地改动；`pitch.gd` 仅合入球门镜像与门将/前锋重生点几何，保留 `origin/main` 的透视相机与表现代码。
- 技能（D-188、D-189）：新增 6 个技能脚本、3 个效果脚本与 6 个 AI 评估器；为让新技能在 GitHub 基底的旧接口上工作，`Skill` 增加 `damage_multiplier`/`knockback_multiplier`/`lifesteal_ratio` 与 `get_damage()`/`get_ball_kick_speed()`/`get_knockback_speed()`（既有技能数值不变），`Unit` 与 `SpeedBoostRuntime` 增加不绑定栏位的外部加速（蝶舞），`WorldView.UnitSnapshot`/`Pitch` 增加 `active_dog_count` 与 `get_unit_reaction_time()`（适配控制器 `reaction_time`），狗狗追球寻路改用现有 `TerrainMap.find_path()`/`has_walkable_line()` 与 `is_standable_circle()`；共享技能表新增六个技能，`AiController` 注册新评估器并加入狗狗数量上限检查。
- 文档同步：`docs/design_decisions.md` 顺延追加 D-187～D-189；`docs/match.md` 更新第 0 节、3.3.2、3.5.2、3.10 与新增 7.31、7.32；`project_index.md` 更新 match 摘要、目录树与主题路由；本文件。`docs/design_decisions.md` 原 D-185/D-186 透视决策保持不变。
- 只读验证：`--headless --import`、`pitch.tscn` 120 帧 smoke、`map_editor.tscn` 10 帧 smoke 退出码均为 0 且无项目 `ERROR` / `SCRIPT ERROR`；未做窗口验证，技能实际命中/治疗/连锁、狗狗追球踢球与 AI 决策、地图编辑器交互和透视画面表现仍需窗口运行确认。
## 2026-12-25：恢复本地 D-180～D-184 实现并顺延为 D-190～D-193

- 起因：用户明确此前丢弃的本地 D-180～D-184 必须实际实现并保留记录；`origin/main` 的 D-180～D-186 已用于透视 3D 决策，故按新编号顺延记录：原 D-180→D-190（伤害与击退公式、技能试验场参数）、原 D-182→D-191（AI 能力分层与淘汰赛种子强度）、原 D-183→D-192（AI 寻路阶段一）、原 D-184→D-193（AI 寻路阶段二）；原 D-181 的三个技能并入既有 D-188。
- 代码恢复：从本地备份 `backup/local-2026-12-24-work` 恢复 D-180～D-184 的全部实现并保留 GitHub 最新的透视 3D 改动；`unit.gd` 合并攻击力球速收缩、技能伤害/击退换算与外部加速，`pitch.gd` 合并 AI 能力解析、对手种子、寻路观测与反应延迟并保留透视相机导演，`game_flow.gd` 合并对手种子传递与内容缩放投影刷新，`skill_balloon.gd` 合并统一伤害公式与透视绘制；`terrain_map.gd`、`world_view.gd`、`ai_move_policy.gd`、`team_ai.gd`、`ai_controller.gd`、`ai_jump_evaluator.gd`、`ai_perf_sampler.gd`、`tournament_state.gd`、`ai_observation.gd`、`skill_lab.gd`、全部技能脚本与 AI 评估器、共享技能表及 `skill_preview.gd` 的新技能预览均已恢复（预览改用 `PitchDraw`，兼容透视覆盖层）。
- 文档同步：`docs/design_decisions.md` 将原本地 D-180～D-186 决策行顺延/合并为 D-187～D-193；`docs/match.md` 合并本地完整实现文档与透视 3D 文档并统一新编号；`docs/flow.md`、`docs/run.md` 同步 AI 能力与对手种子（D-191）；`project_index.md` 更新匹配摘要与 AI 主题路由；本文件。
- 只读验证：`--headless --import`、`pitch.tscn`、`map_editor.tscn`、`ai_observation.tscn`、`skill_lab.tscn` 单场景 smoke 退出码均为 0 且无项目 `ERROR` / `SCRIPT ERROR`；未做窗口验证，伤害/击退手感、AI 能力差异、寻路行为、技能预览与实际命中仍需运行观察。
## 2026-12-26：像素卡通渲染方向与透视 3D 统一像素化输出（D-194）

- 授权与约束：用户明确视觉效果采用像素卡通渲染风格化，授权本轮实现透视 3D 画面的统一像素化输出并做不改变行为的表现层性能整理；保持透视 `Camera3D`、不改正交；渲染尺寸、放大策略与调试一键切换经选项由用户确认；只改表现层，不改 AI、物理步长、技能频率、模拟精度、玩法数值、渲染器、引擎版本与 `project.godot`，不加逐投射物灯光，不提交 Git。
- 正式决策：`docs/design_decisions.md` 追加 D-194（`CONFIRMED`）；具体渲染尺寸、最近邻铺满 UI 的放大方式与像素化范围由用户确认，取值由 `PitchView` 导出持有，文档不记录数值。
- 代码：`PitchView` 新建低分辨率 `SubViewport`，把透视相机、地形、动态视觉移入并以根视口最近邻 `TextureRect` 铺满 UI 显示；`PitchProjection` 自动维护 UI↔渲染视口换算并处理窗口/鼠标/射线；`PitchFeedbackOverlay` 保持同帧单次缓冲录制，地面提示改由渲染视口内同伴节点按 `RENDER_VIEWPORT` 坐标重放并关闭低分辨率抗锯齿，HUD/状态条/球门数字留在 UI 层清晰绘制；`Pitch` 增加调试作弊模式 P 键在 UI 全分辨率与多档像素尺寸（`PitchView.pixel_debug_height_presets` 导出持有，覆盖选项四档）间循环对比与公开开关；静态地形同类合批、同一 `MapTerrain` 不重复重建，无光照材质共享缓存，屏障/召唤物/投射物/弹簧预览与预警条目池化复用，阴影贴地层高度偏移调整。
- 只读验证（固定硬超时）：`--headless --import` 退出码 0、`ERROR`/`SCRIPT ERROR` 计数 0；`pitch_projection.gd`、`pitch_view.gd`、`pitch_feedback_overlay.gd`、`pitch.gd` 的 `--check-only` 均退出码 0 且无错误；`pitch.tscn`、`game_flow.tscn`、`skill_lab.tscn`、`ai_observation.tscn` 的 `--quit-after 10` smoke load 均退出码 0、`ERROR`/`SCRIPT ERROR` 计数 0（仍有既有 `character_table.tres` UID 警告）；改动文件的 `git diff --check` 退出码 0。未做窗口验证，未提交 Git；headless 无真实渲染设备，渲染性能未测得，不报告帧率/耗时提升。
- 文档同步：`docs/design_decisions.md`、`docs/match.md` 第 0/14.3/14.4 节、`docs/flow.md` 第 10 节、`project_index.md`、本文件。

## 2026-12-26：UI 像素贴图统一像素网格与九宫格详情面板试点（D-196）

- 用户确认九宫格试验场内容位置无误但像素颗粒偏小，要求全游戏 UI 像素贴图与比赛画面、角色头像保持统一像素颗粒；试验场按 `PitchView.DEFAULT_PIXEL_RENDER_HEIGHT` 与头像同一换算改为最近邻预放大后切九宫格，用户确认一致。
- 正式决策：`docs/design_decisions.md` 追加 D-196（`CONFIRMED`）。
- 新增共享辅助 `scripts/ui/pixel_panel_style_box.gd`（`PixelPanelStyleBox`）：按当前 UI 可见高度与 `PitchView.DEFAULT_PIXEL_RENDER_HEIGHT` 预放大九宫格源贴图并自动处理切边与窗口高度变化；`content_margin` 沿用回退样式实际边距，贴图缺失或不可读时返回原回退样式；控件本体设 Nearest，内部文字根节点保持线性过滤。
- 试点接入 `scripts/meta/base.gd` 右侧锻炼详情面板：使用测试占位贴图 `assets/ui/panels/test_panel.png`，保留原 `StyleBoxFlat` 回退；未改容器、锚点、最小尺寸、字体、交互、玩法逻辑或项目设置。
- 试验场 `scripts/tools/ui_nine_slice_lab.gd` 同步改为同一像素网格缩放。
- 只读验证（固定硬超时）：`--import` 退出码 0；`pixel_panel_style_box.gd`、`base.gd` 的 `--check-only` 均退出码 0；`base.tscn` headless 10 帧 smoke 退出码 0，无 `ERROR` / `SCRIPT ERROR`；未做窗口验证，视觉由用户人工验收。
- 文档同步：`docs/design_decisions.md`、`docs/meta.md` 第 0 节、`project_index.md`、本文件。

## 2026-12-26：基地改为子界面入口与训练界面（D-197）

- 授权与约束：用户直接要求基地改为多个子界面的入口，提供“训练”“招募”“比赛”三个按钮；训练界面参考比赛选人阶段，左侧队伍全部角色头像、左下角返回按钮、中间 3D 角色正面站立、右侧角色详情；招募先空着不加机制；先隐藏升级系统。未改 run 的升级接口与规则，未加具体招募机制，未做窗口验证，未提交 Git。
- 正式决策：docs/design_decisions.md 追加 D-197（CONFIRMED）。
- 代码：base.gd 改为基地入口（顶栏奖金/赛事状态 + 训练/招募/比赛三个入口按钮 + 子界面切换与信号转发）。
- 新增 training.tscn/training.gd（队员头像列表、左下角返回、右侧队员详情与技能栏/技能库/学习/强化，隐藏锻炼升级入口；成功操作发 run_changed 刷新基地奖金）；character_preview.gd（低分辨率 SubViewport + 最近邻放大的 3D 角色正面站立占位预览：与比赛单位同源胶囊、玩家/队友体色、体型倍率、朝向相机双眼与脚下阴影，只读）；recruit.tscn/recruit.gd 占位；schedule.tscn/schedule.gd 迁出原赛程表并加返回按钮。
- 只读验证（固定硬超时）：`--headless --import` 退出码 0、无 ERROR；character_preview/training/schedule/recruit/base 五个脚本 `--check-only` 均退出码 0 且无错误；`scenes/meta/base.tscn` `--quit-after 10` headless smoke 退出码 0、ERROR/SCRIPT ERROR 计数 0；未做窗口验证，3D 预览画面、布局、头像像素放大宽度与技能拖拽/学习/强化实际交互需运行验收。
- 文档同步：docs/design_decisions.md、docs/meta.md 第 0/2.1/4.3 节、docs/flow.md 第 0/2/3/4 节、docs/run.md 第 0 节、project_index.md 第 1/2/5/8 节、本文件。

## 2026-12-26：窗口与 UI 连续缩放（D-198）

- 用户要求如以撒的结合般连续缩放：只拉宽或只拉高时 UI、字号与像素颗粒大小不变，仅扩展可见范围并按锚点重排；宽高都变大时 UI、文字、基础像素与字体一起放大；经复述确认：小于基准等比缩小、限制很小的最小窗口尺寸、连续比例缩放、宽高都变大但比例不同时取较小倍率并把多余方向给视野。
- 正式决策：`docs/design_decisions.md` 追加 D-198（`CONFIRMED`）；D-075 标为 `SUPERSEDED`，D-141 的窗口缩放留边条款注明由 D-198 取代。
- 全局缩放：`project.godot` 的 `[display]` 增加 `window/stretch/mode="canvas_items"` 与 `window/stretch/aspect="expand"`；`game_flow.gd` 增加很小的最小窗口尺寸限制，比赛期间内容缩放改为 `expand`；`ai_observation.gd`、`skill_lab.gd` 的窗口缩放改为 `expand`，工具与流程界面统一使用全局规则。窗口比基准小时按比例连续缩小；宽高都变大但比例不同时按较小倍率缩放并把多余方向留给可见范围。
- 像素网格：`PitchView` 新增按项目基准视口高度计算的 UI 像素倍率，`PixelArtTextureRect`、`PixelPanelStyleBox`、九宫格试验场与 `CharacterPreview` 统一改为使用固定逻辑像素大小；`PitchView` 低分辨率 3D 视口按固定逻辑像素大小随可见区域增加像素数，只拉宽/拉高时不再放大颗粒。
- 只读验证（固定硬超时）：`--import` 退出码 0；`pitch_view.gd`、`pixel_art_texture_rect.gd`、`pixel_panel_style_box.gd`、`ui_nine_slice_lab.gd`、`character_preview.gd`、`game_flow.gd`、`ai_observation.gd`、`skill_lab.gd` 的 `--check-only` 均退出码 0；`game_flow.tscn`、`pitch.tscn`、`skill_lab.tscn`、`ai_observation.tscn`、`ui_nine_slice_lab.tscn`、`base.tscn`、`training.tscn` 各 10 帧 headless smoke 退出码 0，无 `ERROR` / `SCRIPT ERROR`（`pitch.tscn` 既有 `character_table.tres` UID 警告与本次无关）；未做窗口验证，实际拉伸观感由用户人工验收。
- 文档同步：`docs/design_decisions.md`、`docs/flow.md` 第 10 节、`docs/match.md` 相关小节、`docs/history.md`、`project_index.md`、`project_rules.md` 第 10.4 节、`AGENTS.md` 第 8 节。

## 2026-12-26：游戏视场居中基准与周边背景延伸（D-199）

- 用户反馈上一版 `expand` 实现不符合预期，经复述确认目标：游戏画面内容保持在中间，始终以窗口中居中的最大基准比例视场缩放；像素大小同样以该视场为准；窗口形状变化时 UI 按锚点贴周围移动，基准视场外的窗口区域显示更多背景而不是黑边或留空。
- 正式决策：`docs/design_decisions.md` 追加 D-199（`CONFIRMED`，细化 D-198）。
- 代码：`PitchView` 增加居中基准比例视场作为全窗口模式的取景目标；低分辨率渲染仍铺满整个逻辑可见区域并保持固定逻辑像素大小；相机垂直视野按基准逻辑高度归一化，使基准视场内构图与默认窗口一致、视场外继续按相同像素颗粒渲染周边背景；流程或观察指定取景子区域时仍按子区域取景，所有模式共用同一视野缩放基准，避免切换取景区域时视野跳变。
- 只读验证（固定硬超时）：`pitch_view.gd` 的 `--check-only` 退出码 0；`pitch.tscn`、`game_flow.tscn`、`skill_lab.tscn`、`ai_observation.tscn` 各 10 帧 headless smoke 退出码 0，无 `ERROR` / `SCRIPT ERROR`；未做窗口验证，实际拉伸观感由用户人工验收。
- 文档同步：`docs/design_decisions.md`、`docs/flow.md` 第 10 节、`docs/match.md` 相关小节、`docs/history.md`、`project_index.md`。

## 2026-12-26：视场外背景填充（D-200）

- 用户反馈 D-199 仍不符合预期：窗口看起来一直保持 3:2 比例、多出的区域是空白。追问确认期望：只拉宽时横向出现更多背景、中心物体不变、像素尺寸不变、UI 向两边靠边移动；上一版铺满窗口时的问题是“多出的区域是空白”。
- 正式决策：`docs/design_decisions.md` 追加 D-200（`CONFIRMED`，D-199 落地补充）。
- 代码：`PitchView` 新增导出 `background_color`（占位背景色）；在静态地形根节点下增加大范围外围背景地面网格（位于球场地面下方，不与球场共面），并为透视相机设置同色环境底色，使基准视场外、窗口扩展出的区域显示连续背景而不是空白；外围地面不计入自动取景包围盒，不参与碰撞、逻辑或 AI。
- 只读验证（固定硬超时）：`pitch_view.gd` 的 `--check-only` 退出码 0；`pitch.tscn`、`game_flow.tscn`、`skill_lab.tscn`、`ai_observation.tscn` 各 10 帧 headless smoke 退出码 0，无 `ERROR` / `SCRIPT ERROR`（`pitch.tscn` 既有 `character_table.tres` UID 警告与本次无关）；未做窗口验证，背景观感由用户人工验收。
- 文档同步：`docs/design_decisions.md`、`docs/match.md` 3.1.1、`docs/flow.md` 第 10 节、`docs/history.md`、`project_index.md`。

## 2026-12-26：窗口实机查看与棋盘格占位背景（D-200 补充）

- 用户反馈视口仍未做到，并授权本对话打开游戏窗口查看画面以确认可行性。
- 实机结果（Windows 窗口截图，非 headless）：`pitch.tscn` 在 1400×640、1200×640、960×800、960×640 下，基准比例视场内的球场大小与构图不变、像素颗粒不变，UI 按窗口边缘排布；此前视场外只是单色背景，与空白无法区分。将外围背景改为与背景色同色系的棋盘格占位地面后，宽/高多出的区域可见连续背景地面，确认视口确实铺满整个窗口，不是 Godot 设置限制。
- 流程界面（主菜单、选角、基地、训练、赛程表）在 1200×640 下背景铺满窗口，UI 按锚点贴边；未改玩法逻辑、输入或数值。
- 只读验证（固定硬超时）：`pitch_view.gd` 的 `--check-only` 退出码 0；`pitch.tscn`、`game_flow.tscn`、`skill_lab.tscn`、`ai_observation.tscn` 各 10 帧 headless smoke 退出码 0，无 `ERROR` / `SCRIPT ERROR`。
- 文档同步：`docs/design_decisions.md` D-200、`docs/match.md` 3.1.1、本文件。

## 2026-12-26：技能试验场可调参数显示中文名（D-201）

- 用户反馈技能试验场可调参数都是英文看起来不自然，要求不把参数本身改成中文、只在技能试验场显示每个可调参数的中文翻译，只要名字、不要解释说明。
- 正式决策：`docs/design_decisions.md` 追加 D-201（`CONFIRMED`）。
- 代码：`scripts/tools/skill_lab.gd` 新增 `TUNE_PARAM_LABELS` 显示名映射表与 `_tune_param_label()`；技能“数值”页字段标签只显示中文名（嵌套资源字段按子字段名显示中文名，未登记字段回退英文原名），“已应用”状态提示同步显示中文参数名；英文 `@export` 变量名、技能资源数据与正式玩法、数值、输入映射均不变。
- 只读验证（固定硬超时）：`skill_lab.gd` 的 `--check-only` 退出码 0；`skill_lab.tscn` 10 帧 headless smoke 退出码 0，无 `ERROR` / `SCRIPT ERROR`；改动文件 `git diff --check` 退出码 0；未做窗口验证，实际标签排版与“已应用”提示由用户运行查看。
- 文档同步：`docs/design_decisions.md`、`docs/match.md` 7.25、本文件。

## 2026-12-26：技能击退改为指数衰减与低速截止、清理逐技能击退时长；吸血参数只保留蝙蝠群（D-203、D-204）

- 用户选择“指数衰减+低速截止”：击退不再按逐技能时长线性匀减速，而是全局指数衰减并在低速截止；同时要求技能不再单独定义击退时长，公共只保留基础伤害、伤害倍率与击退倍率，并把不吸血技能的吸血参数去掉。
- 正式决策：`docs/design_decisions.md` 追加 D-203、D-204（`CONFIRMED`；D-202 已被并行任务占用，编号顺延）。
- 击退：`scripts/match/unit.gd` 新增 `knockback_decay_time`、`knockback_stop_speed` 两个导出参数；击退状态改为单一 `_knockback_velocity`，按 `v(t)=v0·e^(−t/τ)` 衰减，降到停止速度（下限 1 像素/秒）及以下清零并恢复行动；`full_health_knockback_multiplier`、`empty_health_knockback_multiplier`、`imbalance_knockback_multiplier` 改为乘击退初速度；`take_heavy_hit` / `take_light_hit` / `apply_knockback` 去掉时长参数；新增 `is_knocked_back()`、`get_knockback_distance()`、`get_knockback_control_time()`。
- 参数清理：移除全部技能、运行时、`SkillArea`、`Unit` 包装与技能表里的击退时长字段（`knockback_duration`、`strip_knockback_duration`、`pulse_knockback_duration`、`landing_knockback_duration`、`stop_knockback_duration`、`wall_slam_knockback_duration`、`turret_projectile_knockback_duration`、`pull_duration`）及对应传参；飞踢、滚动出击、火箭冲撞、跳跃、突进运行时统一调用 `_clear_knockback_state()`；AI 滚动出击评估改用 `get_knockback_distance()` 与 `get_knockback_control_time()` 估算位移与控制时间。
- 吸血：`lifesteal_ratio` 从 `Skill` 基类移除，移到 `BatSwarmSkill` 自己的导出参数（默认 0.5）；`bat_swarm` 技能表数据保留 `lifesteal_ratio = 0.5`，其余技能不再拥有该字段；`skill_lab.gd` 数值页只对蝙蝠群显示“吸血比例”。
- 技能表：`scenes/match/skill_table.tres` 清理 heavy_punch、supernova、hammer_swing、ice_ring、wind_blade、light_blade、spring_jump、boomerang_ring、cloud_hand 中已移除的击退时长字段。
- 技能试验场：`scripts/tools/skill_lab.gd` 控制面板新增“击退衰减时间”“击退停止速度”两个即时调参框（只作用于本次试验场，不写入场景）；中文标签表移除已删除参数的条目，保留“击退倍率”，保留蝙蝠群的“吸血比例”。
- 只读验证（固定硬超时）：`--headless --import` 退出码 0；`unit.gd`、`skill_lab.gd` 的 `--check-only` 退出码 0；`skill_lab.tscn` 10 帧、`pitch.tscn` 60 帧与 `ai_observation.tscn` 10 帧 headless smoke 退出码 0，均无 `ERROR` / `SCRIPT ERROR`。未做窗口验证，实际击退手感与试验场新增调参框观感需运行确认。
- 文档同步：`docs/design_decisions.md`（D-203、D-204）、`docs/match.md` 相关小节与技能参数表、本文件。另：本轮读取 `scenes/match/skill_table.tres` 时曾误用一次命令行 grep，之后已改用文件工具读取与局部编辑。

## 2026-12-26：技能试验场顶部栏与可折叠分区、角色血量属性默认 250（D-205、D-206）

- 用户要求：暂停、无限冷却等调试选项移到顶部栏；球速影响、基础击退参数等全局参数收进一个可展开收起的栏位；角色页内部拆成“基础信息 / 性格 / 属性”三个可展开收起的分区；角色可调属性新增“血量”，所有角色血量设为 250 默认值。
- 正式决策：`docs/design_decisions.md` 追加 D-205、D-206（`CONFIRMED`）。
- 技能试验场界面（`scripts/tools/skill_lab.gd`）：新增 `TOP_BAR_HEIGHT` 与 `_build_top_bar()`，把暂停/继续、单步、速度、重置（R）、清空冷却、布置靶子按钮与无限冷却、敌方靶子、队友靶子、敌方失衡开关移入横跨全宽的顶部栏；右侧栏与 `_lab_view_area()` 取景/鼠标交互区域从顶部栏下方开始。新增通用 `_make_collapsible_section()`（标题按钮切换内容显隐，▼/▶ 标记）；控制面板保留施放者与两个技能栏位，四个全局参数（攻击力球速影响、基础击退参数、击退衰减时间、击退停止速度）收进默认收起的“全局参数”栏位。角色页改用三个可折叠分区：基础信息（摘要/新建角色/ID/名称/特质/特质效果/描述）、性格（性格四轴与追球主动性）、属性（移动速度、攻击力、血量、体型倍率、击打冷却）；`CHARACTER_NUMBER_FIELDS` 的分组同步改为“性格”“属性”。
- 角色血量（`scripts/match/character_template.gd`、`scripts/run/unit_profile.gd`、`scripts/match/unit.gd`、`scripts/tools/skill_lab.gd`）：`CharacterTemplate` 新增 `@export var max_health: float = 250.0`；`UnitProfile.from_template()` 拷贝模板血量；`Unit.BASE_MAX_HEALTH` 改为 250；技能试验场角色页属性区新增“血量”数值框，修改后立即更新施放者上限并回满，切换/新建角色沿用模板值。现有角色模板未单独覆盖，均使用 250 默认值；未改动 `character_table.tres`。
- 只读验证（固定硬超时）：`--headless --import` 退出码 0；`skill_lab.gd` 的 `--check-only` 退出码 0；`skill_lab.tscn` 10 帧与 `pitch.tscn` 30 帧 headless smoke 退出码 0，均无 `ERROR` / `SCRIPT ERROR`。未做窗口验证，顶部栏排布、折叠分区观感与实际血量显示需运行确认。
- 文档同步：`docs/design_decisions.md`（D-205、D-206）、`docs/match.md` 相关小节、`docs/run.md`、本文件。

## 2026-12-27：窗口缩放再次显示固定比例的原因排查与运行时兜底

- 现象：用户反馈正式游戏再次变成固定宽高比，但稍后查看新启动的正式游戏窗口又恢复正常。
- 排查：`project.godot` 的 `window/stretch/mode="canvas_items"`、`window/stretch/aspect="expand"` 自 2026-12-26 18:38 未被改动；并行任务在 00:36～01:50 修改过 `pitch_view.gd`、`game_flow.gd`、`skill_lab.gd`、`character_preview.gd`、`match_prepare.gd`、`base.gd`，核对后与缩放相关的代码（参考视场、像素网格、背景地面、`expand` 覆盖）均仍保留，未发现其他对话改回固定比例。用最新代码重新启动 `pitch.tscn` 与正式主流程，在 1200×640、1300×639 下均正常（背景棋盘格铺满、中央视场不变、UI 贴边）。判断最可能是测试时使用了旧游戏进程或编辑器未重新加载的外部 `project.godot` 设置。
- 兜底：`game_flow.gd` 新增 `_apply_window_scaling()`，在主流程 `_ready()` 时显式设置 `content_scale_mode = CANVAS_ITEMS`、`content_scale_aspect = EXPAND`、基准尺寸与缩放因子，即使 `project.godot` 之后被编辑器保存或并行任务改写回 `keep`/`disabled`，正式主流程仍保持连续缩放。
- 文档：`AGENTS.md` 第 8 节与 `project_index.md` 注明 `canvas_items + expand` 为 D-198 必需设置、不得改回；`docs/flow.md` 第 10 节补充启动兜底说明。
- 只读验证（固定硬超时）：`game_flow.gd` 的 `--check-only` 退出码 0；`game_flow.tscn`、`pitch.tscn` 各 10 帧 headless smoke 退出码 0，无 `ERROR` / `SCRIPT ERROR`。

## 2026-12-27：升级属性比例成长、种子固定技能学习顺序与敌方轮次等级（D-211）

- 用户要求：每升一级攻击、生命、速度按 1 级基础数值增加 10%；每个角色下一个学习的技能固定且随机、与种子有关；比赛越到后面敌人等级越高。
- 正式决策：`docs/design_decisions.md` 追加 D-211（`CONFIRMED`）。
- `scripts/run/unit_profile.gd`：从模板拷贝时保存 1 级基础值 `base_move_speed`、`base_attack_power`、`base_max_health`；新增 `LEVEL_STAT_GROWTH_PER_LEVEL`、`get_level_stat_multiplier()`、`apply_level_stats()`、`set_level()`；等级 N 属性 = 1 级值 ×（1 + 比例 ×（N − 1））。
- `scripts/run/run_state.gd`：移除 `LEVEL_UP_MOVE_SPEED_GAIN` / `LEVEL_UP_ATTACK_POWER_GAIN` / `LEVEL_UP_MAX_HEALTH_GAIN`，`train_level_up()` 改为等级 +1 后 `apply_level_stats()`；新增 `get_next_learnable_skill()`（按 `run_seed` 与角色模板 id 对技能表确定性散列排序，取第一个未学技能），`get_learn_skill_block_reason()` 与 `train_learn_skill()` 只接受该技能。
- `scripts/run/tournament_state.gd`：新增 `ENEMY_LEVEL_BY_ROUND` 与 `get_current_enemy_level()`；`scripts/match/pitch.gd` 生成敌方时按当前轮等级 `set_level()`，`scripts/flow/match_prepare.gd` 敌方详情预览同步等级与属性。
- `scripts/meta/training.gd`：学习新技能由 OptionButton 可选列表改为只读展示下一个固定技能，移除选项重建与选择回调。
- 文档同步：`docs/design_decisions.md`（D-211）、`docs/run.md`、`docs/meta.md`、`docs/match.md`、`docs/flow.md`、`project_index.md`、本文件。

## 2026-12-27：选人卡统一、赛程随机化与折线、右栏排版与玩家队名、准备拖拽 3D 与技能等级显示（D-213）

- 用户要求：三张选人卡宽高统一并适当缩小 3D 预览；赛程表队伍全随机、不显示种子、敌人晋级随机并用折线画晋级路线；赛程右栏每名角色间空一行，顺序为属性、技能、角色介绍；玩家队伍叫“玩家角色名字”队；准备界面拖拽 3D 小人对准鼠标、与场景同缩放，进入位置后在球场显示 3D 不止开赛后才出现；右侧技能显示等级 `lv.X`。
- 正式决策：`docs/design_decisions.md` 追加 D-213（`CONFIRMED`）。
- `scripts/meta/character_choice_grid.gd`：新增 `_apply_shared_card_size()` 统一同一组卡片宽高；预览最小高度改为 `CARD_PREVIEW_HEIGHT`（缩小）、描述固定高度 `CARD_DESCRIPTION_HEIGHT`、名字与技能名单行省略。
- `scripts/run/tournament_state.gd`、`scripts/run/run_state.gd`、`scripts/flow/game_flow.gd`：`TournamentState.start()` 从预设队伍表有放回随机抽取 15 个对手席位，使用 Run 种子派生的赛事随机流；同轮其他对局随机决出胜者；移除固定 `SEED_TEAM_PATHS` 队伍映射，签位内部种子只用于 AI 能力与敌方技能波动；`get_entrant_label()` 不再带种子；玩家队名由 `game_flow` 传为“角色名 + 队”。
- `scripts/meta/schedule.gd`：新增内部类 `BracketLines` 折线图层与面板位置刷新，绘制相邻轮次对局晋级路线；右栏本队与对手按角色分条、角色间空一行，顺序统一为基础属性→技能→角色介绍，标题不再显示种子。
- `scripts/meta/character_preview.gd`、`scripts/flow/prepare_drag_avatar.gd`、`scripts/flow/map_preview.gd`、`scripts/flow/match_prepare.gd`、`scripts/match/pitch.gd`、`scripts/match/pitch_view.gd`：`CharacterPreview.get_subject_screen_metrics()` 与 `Pitch.get_preview_unit_screen_height()` 让拖动跟随预览按球场取景缩放并对准鼠标；悬停有效前锋位改为球场内临时 3D 单位 `show_preview_drop_ghost()`，落位后 `sync_preview_lineup()` 调用 `PitchView.sync_now()` 当帧显示；`PitchView` 同步单位可见性。敌方预览技能等级与球场生成共用 `UnitProfile.get_enemy_skill_enhancement_level()`。
- `scripts/ui/skill_row.gd`：新增可选等级标签 `set_skill_level()`；准备右栏已装备技能行显示 `lv.X`，空栏位不显示，其他界面不受影响。
- 文档同步：`docs/design_decisions.md`（D-213）、`docs/flow.md`、`docs/meta.md`、`docs/run.md`、`docs/match.md`、`project_index.md`、本文件。

## 2026-12-27：地图池系统与地图池编辑器（D-216）

- 用户要求：增加地图池系统，参考角色池，做出作者工具，同时保留地图标签系统。
- 正式决策：`docs/design_decisions.md` 追加 D-216（`CONFIRMED`）。
- 新增 `scripts/match/map_pool_table.gd`（`MapPoolTable`）、`scripts/match/map_pool.gd`（`MapPool`）、`scripts/match/map_pool_entry.gd`（`MapPoolEntry`）与共享空池表 `scenes/match/map_pool_table.tres`；池条目只存 `map_id`、可选权重覆盖与 `weight_override`，未覆盖时使用 `DEFAULT_ENTRY_WEIGHT`；提供 `get_pool()`、`get_entry_weight()`、`rename_map_id()`、`remove_map_id()` 与 `validate()`。
- `scripts/run/run_state.gd`：新增 `map_pool_id`；新增 `roll_next_map_from_pool()` 与 `roll_next_map_pool_index()`，按池条目绝对权重推进同一独立地图随机流；权重不大于 0 的成员不参与。
- `scripts/flow/game_flow.gd`：预加载 `map_pool_table.tres`；`_roll_next_match_map()` 优先级改为 `map_pool_id` 显式地图池 → `map_pool_tag` 标签池 → 全部地图，保留原标签过滤逻辑。
- 新增作者工具 `scenes/tools/map_pool_editor.tscn` / `scripts/tools/map_pool_editor.gd`：按池管理、按地图管理双向视图，池内单独权重、校验与保存，只读显示地图标签并支持搜索标签；标签仍在地图编辑器中编辑。
- `scripts/tools/map_editor.gd`：地图 ID 改名时调用 `rename_map_id()` 迁移地图池引用并写回池表，删除地图时调用 `remove_map_id()` 清理引用并写回；标签编辑提示区分标签地图池与显式地图池。
- 文档同步：`docs/design_decisions.md`（D-216）、`docs/match.md`、`docs/run.md`、`docs/flow.md`、`project_index.md`、本文件。
- 只读验证（固定硬超时）：`--headless --import` 退出码 0；新增/改动脚本 `--check-only` 退出码均为 0；`scenes/tools/map_pool_editor.tscn` 与 `scenes/flow/game_flow.tscn` headless 10 帧 smoke 退出码均为 0，无 `ERROR` / `SCRIPT ERROR`；未做窗口验证、按钮交互、实际保存与地图池抽取的实机验证。

## 2026-12-27：赛前正俯视、赛中头顶名字与血条间距（D-217）

- 用户要求比赛选人界面改为正上方俯视，开赛平滑过渡到比赛镜头；开赛后继续在血条上方显示名字，并抬高血条。
- 正式决策：`docs/design_decisions.md` 追加 D-217（`CONFIRMED`）；正常比赛基础机位与暂停概览不改俯视。
- `Pitch` 的赛前取景基线使用正俯视，`PitchView` 按目标俯角计算自动取景并在切换时保留旧姿态；开场补间同时过渡焦点、缩放与俯角，严格俯视的相机基由偏航与俯角直接构造。
- `Unit` 在正式开赛后经现有状态条投影通道绘制深色底白字角色名，暂停时保留；准备页仍只由 `MapPreview` 绘制。`PitchView` 增大状态条与模型顶部的视觉间距，准备名字锚点同步上移。
- 文档同步：`docs/design_decisions.md`、`docs/flow.md`、`docs/match.md`、`project_index.md`、本文件。
- 只读验证：`scenes/match/pitch.tscn` headless 5 帧 smoke 通过，无 `ERROR` / `SCRIPT ERROR`；全量 `--import` 仍报告本轮未修改的 `scripts/tools/map_editor.gd` 缺少 `_build_delete_pool_dialog()`、`_load_pool_table()`、`_apply_tool_mode()`，因此不能记为全项目导入通过。未做窗口、实际转场或画面视觉验收。

## 2026-12-27：地图编辑与地图池分配合并、每轮固定地图池选图（D-218）

- 用户要求：把地图编辑器和地图池分配合并为一个工具，地图池分配中提供地图编辑器同款预览；比赛中每一轮的地图根据种子在不同地图池抽取，第一轮一级地图池、第二轮二级地图池、第三轮三级地图池、第四轮四级地图池。
- 正式决策：`docs/design_decisions.md` 追加 D-218（`CONFIRMED`，细化并局部取代 D-216 的选池方式与作者工具入口；D-217 已被并行的赛前俯视任务占用，编号顺延）。
- `scripts/tools/map_editor.gd`：工具栏顶部新增“地图编辑 / 地图池分配”模式切换；地图池分配模式复用同一 `_draw()` 只读预览右侧选中的地图（进入时刷新地图实例，左侧预览区域让出右侧面板宽度），提供池选择、新建/删除池、池 ID/显示名、搜索、成员勾选、单独权重、校验与保存池表；删除独立 `scenes/tools/map_pool_editor.tscn` 与 `scripts/tools/map_pool_editor.gd`（及 `.uid`）。
- `scripts/run/run_state.gd`：新增 `ROUND_MAP_POOL_IDS = [pool_1, pool_2, pool_3, pool_4]`、`get_round_map_pool_id()` 与 `roll_next_round_map()`；`roll_next_map_from_pool()` 改为显式传入 `pool_id`；移除 `map_pool_id` 字段；保留 `map_pool_tag` 作为轮次无对应池时的兜底。
- `scripts/flow/game_flow.gd`：`_show_match_prepare()` 按当前赛事轮次调用 `_roll_next_match_map(round_index)`，从该轮对应地图池按权重抽取，池不存在/为空/无正权重时按轮次报错，不跨池抽取。
- 文档同步：`docs/design_decisions.md`（D-218）、`docs/match.md`、`docs/run.md`、`docs/flow.md`、`project_index.md`、本文件。
- 只读验证（固定硬超时）：`--headless --import` 退出码 0；`map_editor.gd`、`run_state.gd`、`game_flow.gd` 的 `--check-only` 退出码均为 0；`scenes/tools/map_editor.tscn` 与 `scenes/flow/game_flow.tscn` headless 10 帧 smoke 退出码均为 0，无 `ERROR` / `SCRIPT ERROR`；未做窗口验证、按钮交互、地图池分配预览与实际保存，也未做实际四轮抽图验证。

## 2026-12-27：经验与训练费用指数曲线、冠军页、失败重新挑战与技能浮窗修复（D-221～D-223）

- 用户要求：减少比赛胜利获得的全队经验；升级所需经验与奖金改为指数增长；强化技能奖金前期少后期多；目标为无败绩进入第四轮时约 3～5 名初始队员到达 8 级且两个技能可升到 3 级；夺冠后新增独立页面显示“我们是冠军！”与按为队员花费奖金排名的全局统计；失败结算提供接受失败与重新挑战（获得 500 奖金补贴、保持经验与奖金不变、重开本轮）；修复所有界面技能详情浮窗首次显示纵向拉长的问题。
- 正式决策：`docs/design_decisions.md` 追加 D-221（指数曲线与胜利经验下调）、D-222（冠军页与重新挑战）、D-223（浮窗首次显示修复）。
- `scripts/run/unit_profile.gd`：经验阈值改为 `BASE_EXPERIENCE_TO_LEVEL × EXPERIENCE_GROWTH_RATE^(level-1)` 取整；新增 `spent_coins`、全局统计字段、`add_match_statistics()` 与 `gain_experience()` 累计全局经验。
- `scripts/run/run_state.gd`：胜利/失败结束经验下调；升级费用与强化技能费用改为指数曲线；新增 `RETRY_SUBSIDY`、结算前赛事/招募快照、`can_retry_failed_round()`、`retry_failed_round()`、`get_member_global_ranking()`；结算接收 `player_stats` 并累计个人统计；升级、学习与强化时累计 `spent_coins`。
- `scripts/run/tournament_state.gd`：新增 `is_player_champion()`、`create_snapshot()`、`restore_snapshot()`。
- `scripts/match/pitch.gd`：`get_match_player_stats()` 为我方条目补充 `profile_id`。
- `scripts/flow/match_result.gd` / `scenes/flow/match_result.tscn`：新增 `retry_requested` 信号、重新挑战按钮与补贴说明；`show_summary()` 支持 `show_retry` 与主动作按钮文案。
- 新增 `scenes/flow/champion_summary.tscn` / `scripts/flow/champion_summary.gd`：冠军总结页面；`scripts/flow/game_flow.gd` 接通夺冠→冠军页→基地与失败→重新挑战→基地（重开本轮）。
- `scripts/ui/skill_tooltip_panel.gd`：首次显示前先固定自动换行 Label 的宽度并延迟刷新一次尺寸。
- 文档同步：`docs/design_decisions.md`（D-221～D-223）、`docs/run.md`、`docs/flow.md`、`project_index.md`、本文件。

## 2026-12-30：球高速指数减速与试验场球速参数、技能参数中文名由技能脚本提供（D-235、D-236）

- 用户要求：球速超过阈值后的降速度按指数增大而非线性；技能试验场增加更多球速相关可调参数（攻击力与速度的转换、最低球速等）；新增技能（星坠、震荡附魔、滚木）的参数需要显示中文，并建议设计技能时顺带写参数名、由技能处读取。
- 正式决策：`docs/design_decisions.md` 追加 D-235、D-236（`CONFIRMED`）。
- 球减速：`scripts/match/ball.gd` 新增 `high_speed_deceleration_scale`，超限额外减速度改为 `rate × scale × (e^((speed − 阈值) / scale) − 1)`，尺度不大于 0 退回线性；`scripts/match/world_view.gd` 同步该参数并更新轨迹推进、停距/路程/用时估算（指数段改为小步长积分，阈值内仍用闭式解），`pitch.gd` 同步到快照，`ai_tofu_fortress_evaluator.gd` 两处模拟循环使用同一公式。
- 技能试验场：`scripts/tools/skill_lab.gd` “球”页新增“高速减速增长尺度”；“全局参数”新增“攻击力基准”“基准击球球速”“最低球速”三个即时调参框（读取并写入试验场全部单位的 `base_attack_power`、`base_kick_speed`、`min_kick_speed`）。
- 参数中文名：`scripts/match/skill.gd` 新增 `COMMON_PARAM_LABELS`、`get_param_label()` 与 `get_resource_param_label()`；`star_fall_skill.gd`、`shock_enchant_skill.gd`、`rolling_log_skill.gd` 与 `slime_summon_profile.gd` 增加 `PARAM_LABELS`；`skill_lab.gd` 的 `_tune_param_label()` 与 `_editable_properties()` 优先读取技能/嵌套资源脚本标签，再回退原全局 `TUNE_PARAM_LABELS`，最后回退英文名。
- 文档同步：`docs/design_decisions.md`（D-235、D-236）、`docs/match.md`（第 0 节、3.4、7.25）、`docs/skill_authoring.md`（4.1 与核对时点）、`project_index.md`、本文件。

## 教训

1. **框架 ≠ 玩法**：Dash 的工程结构可以借，平台跳跃的状态机、关卡、数值不能借；类型未定时尤其要克制。
2. **先空后填**：没有模块需求就不建目录；空骨架比“猜出来的玩法”安全，也不会误导后续代理。
3. **核心只做外壳**：`Main` 不承载玩法状态；挂载点、外壳显隐和退出是它仅有的职责。
4. **静态核对优先，headless 只做只读验证**：框架阶段没有业务逻辑时，读文件、对路径、查引用即可；需要加载验证时只允许 `--import`、场景 smoke load、`--check-only` 等只读命令，设固定硬超时、超时即杀且不自动重试；不为“跑一下”自写测试脚本；headless 通过不等于视觉验收。
5. **文档只写现状**：未落地的玩法、模块与规划不写进索引，避免把“打算”写成“现状”。
6. **文本阶段只写文本**：用户明确说“不要构建具体代码”时，连空场景、占位脚本、Autoload 都不建；设计文档不是开工许可。
7. **设计要区分已确认与提案**：用户给的是方向，不是全部规则；视角、操控、比赛形式、Run 终止条件等仍是待定项，必须标注。
8. **先定数据归属再定场景**：`run` 管 Run 数据，`meta` 管 Hub，`match` 管比赛；数据流不清时不要写代码。
9. **结算幂等是底线**：奖励、战绩、场次只能写一次；结果面板重复点击、场景重载都不能重复发奖励。
10. **不要把“能跑的空壳”当成框架完成**：框架包括规则、边界、数据契约与验收标准，代码只是其中一层。
11. **草案不是实施依据**：草案可以写得很细，但细不等于正式；实施时机制有变，以正式版为准。
12. **正式版要可追溯**：机制变更先追加正式决策 ID，再改草案与代码；不能用“临时实现”制造第二个真相。
13. **静态 TileMap 可以直接生成**：Godot 4 的 `TileMapLayer.tile_map_data` 是小端二进制：2 字节格式版本（当前为 0），之后每格 12 字节：`int16 x`、`int16 y`、`uint16 source_id`、`uint16 atlas_x`、`uint16 atlas_y`、`uint16 alternative`。`.tscn` 里可写成 `tile_map_data = PackedByteArray("<base64>")`，不必在编辑器里手绘。基础球场就是按这个布局生成 52 格墙环；PNG 用 `Godot_v4.7.2-stable_win64_console.exe --headless --path <项目> --import` 导入，`project.godot` 未被改写。下次做同类静态 tilemap 先看这条，不要重新研究格式。
14. **TileMapLayer 碰撞挂在 TileSet 上**：给墙加碰撞时，在 `TileSet` 定义 `physics_layer_0/collision_layer`，在 `TileSetAtlasSource` 的 tile 数据写 `0:0/0/physics_layer_0/polygon_0/points`；球用 `CharacterBody2D` + `move_and_collide()` 手动反射，可同时满足“完全反弹”和“固定减速度”。`RigidBody2D` 的阻尼是指数衰减，不适合固定减速。
15. **文档读取要预算**：先路由、再 `grep`、只读命中段；读取预算按任务分档，档位见 `project_rules.md` 第 0 节。通读整份模块文档通常不提高正确率，只放大上下文。
16. **查工具路径禁止递归扫盘**：先看 `AGENTS.local.md`，再用 MCP、`Get-Command` 与少量候选目录；找不到就问用户。递归遍历整盘既慢，又会用巨量文件列表吃掉上下文。
17. **现状摘要与明细分层**（2026-12-19 修订）：`project_index.md` 第 1 节只保留全局事实与每个模块一句话摘要 + 链接，已实现明细迁入各 `docs/<模块>.md` 的“当前实现”小节；索引不再复制明细，避免每个任务开工都重复读大段状态。
18. **headless 合并验证**：一次 `--import` + 一次目标场景 smoke load 就能覆盖被引用的全部脚本；`--check-only` 只给新增或大改脚本，重复跑不增加信息。
19. **输入映射与玩家瞄准**：Godot 4 输入映射可手写最小 `Object(InputEventKey,"device":-1,"physical_keycode":...)` 与 `Object(InputEventMouseButton,...,"button_index":1)`；单位与玩家的击球方向差异用 `_get_kick_direction()` 覆盖，不复制整套踢球逻辑。
20. **沙箱下 user:// 写入失败**：把 `APPDATA` 指向临时目录再跑 headless 即可；这类日志/证书错误属于环境，不要因此改项目设置。
21. **AGENTS 改动放最后**：编辑 `AGENTS.md` / `AGENTS.local.md` 会触发整文件自动重载；一次性改完，避免多次重载吃掉上下文。
22. **生成点不要在 `_ready` 里直接给父节点 `add_child`**：父场景可能仍在搭建子节点，Godot 会拒绝并留下泄漏；用 `call_deferred` 生成，或由父场景 `_ready` 主动调用生成方法。
23. **组合根可以放在流程层**：让 `flow` 作为主场景、在运行时实例化 `core/main.tscn`，既保住“核心不认识玩法模块”，又不需要 Autoload 或场景路由；代价是 `core/main.tscn` 不再是 `run/main_scene`，文档要同步启动流程。
24. **拖动标题栏不在项目代码里**：移动窗口由 Windows 的模态移动循环接管，`Camera2D` 没有任何位移来源；这类“画面滞后”要先分清是移动窗口还是缩放窗口、是冻结还是呈现延迟，别往相机或拉伸模式上改。项目侧只能降低呈现延迟（如交换链双缓冲），彻底规避需改窗口样式或渲染后端，须先确认。
25. **全局时间倍率要收口**：`Engine.time_scale` 是全局状态；慢动作/镜头演出用 `Tween.set_ignore_time_scale(true)` 保证真实时长，并在演出结束、比赛结束与 `_exit_tree` 时恢复，避免泄漏到下一场。
26. **新增 `class_name` 后先导入再检查**：新脚本尚未被编辑器/导入注册时，其他脚本引用它会报 “Could not find type”；先跑一次 `--import` 再 `--check-only`，不是引用写错。
27. **动态文本不要撑开整屏布局**：容器内会随选中项变化的文本会改变最小高度；默认窗口下多一行就可能把整屏顶出边界，点击后才“跳回正确”。把可变内容放进滚动容器，并让状态标签保持单行，避免布局随选中状态重排。
28. **改地形材质的阻挡对象要全链路同步**：除了物理碰撞层，还要同步 `TerrainMap` 的球员可走层、可站立圆、直线可达、A* 导航网格、跳跃落点与编辑器提示；只改碰撞层会让 AI 和跳跃逻辑仍把该材质当可通行。
29. **token 的大头常是轮次而不是单次读取**：独立读取/检索同轮合并，跨文件补丁一次发出，验证固定命令一次跑完并只筛错误行；不要全量 diff 无关文件，也不要在大仓库脏工作区里把别人的改动塞进上下文。
30. **`draw_primitive()` 每次最多 4 个点**：传整块三角形数组会触发 `canvas_item_add_primitive` 的 `pc == 0 || pc > 4`；按段画四边形，或改用支持任意三角形数组的接口。
31. **Area2D 投射物不要关闭 `monitorable`**：当前 Godot 4.7.2 下 `monitorable = false` 的 `Area2D` 即使 `monitoring = true`、掩码覆盖墙层，也收不到墙/球门的 `body_entered`，表现为飞弹直接穿墙；投射物碰撞层已为 0，保持默认 `monitorable` 即可。
32. **动态节点的悬停提示不要只依赖 `tooltip_text`**：Godot 原生的 `tooltip_text` / `_make_custom_tooltip` 在程序生成并频繁改内容的图标上可能不显示；用 `mouse_entered` / `mouse_exited` 驱动显式详情面板更可控，面板放在图标下方不会挤走指针，便于稳定悬停查看。
33. **允许中文的 ID 不要用 `String.is_valid_identifier()` 校验**：Godot 4.7.2 下它对中文返回 false；改用 `RegEx` 的 Unicode 类别 `^[\p{L}_][\p{L}\p{N}_]*$`（中文名建议也先过同一校验）。角色/队伍 ID 改名要连同引用它的队伍成员、种子映射与默认项一起处理，单独放开输入框会把引用改坏。
34. **高频采样本身要按开销设计**：地形几何查询等热路径不要每次调用都写聚合 Dictionary；先在模块内用定长数组累计总耗时、次数与最大值，每 AI 帧批量提交一次。计时钩子必须在 `WorldView` 构建和地形引用传递之前就位，否则快照构建阶段会漏采；跨场景比较要固定有效 AI 帧数，并把嵌套阶段分开解读，不能把控制器、技能、地形等父子项相加。
35. **“语义不变”的性能优化要逐项对照原实现**：几何预编译不能只缓存顶点，内部点判定、法线中心、同距离胜负和来源顺序都要保持；复制数学函数容易写反边方向，优先提取共享判定函数。同帧评估缓存键必须覆盖队伍、技能实例、预测时长和速度缩放等影响结果的参数，共享的 Dictionary/Array 必须只读；跨候选复用障碍数组前要确认模拟过程不会写入它。
36. **候选级降载要同时看次均成本、候选数量与局面调用次数**：AABB、距离平方、整条路径保守预筛和按需计算球权竞速可降低单次推演成本，但随机瞄准、技能可用时机、进球与冷却会改变候选数；总耗时和帧峰值未必同步下降。删除个体碰撞或敌人未来移动采样属于 AI 行为模型简化，会改变输入与可能决策，不能继续套用 D-167 的“语义不变”口径；应单独记录决策，并明确运行时技能判定是否仍保留原行为。
37. **硬预算应放在重复基准计算之后、昂贵候选枚举之前**：豆腐评估的无屏障基准路径与双方触球扫描可在同帧共享，首次反弹前的候选路径也能直接复用基准状态；先消除这些重复工作，再限制每次选择和每帧的完整模拟次数，比单纯缩短评分代码更有效。预算耗尽或遇到明确高价值结果时提前接受，意味着不再比较全部方向、不保证全局最优；这种取舍必须作为正式 AI 决策记录，不能混入“结果不变”的安全优化。性能复测还需区分总耗时、次均、最大值和调用数，避免把不同随机对局的差值全部归因于优化。
38. **`--check-only` 通过后仍要跑目标场景 smoke**：GDScript 的动态属性赋值不会都在解析期报错，`LineEdit`/`SpinBox` 没有 `disabled`，应使用 `editable`；`TabContainer` 在构建首个页面时就可能发出 `tab_changed`，切换回调必须等详情控件创建完成。容器辅助函数若已 `add_child`，不要再把返回控件重复加入同一父节点。
39. **`Control.scale` 不等于缩小布局占位**：缩放整个 `HBoxContainer` 不会逐张重排卡片，只设 `pivot_offset` 也不能解决；每张卡需要外层固定占位 Control，把卡根节点以左上角为轴缩放，并按缩放后的实际最小尺寸同步外层 `custom_minimum_size`。训练切换角色时的横向跳动要同时固定左右两栏对外宽度，只限制右栏或反复修改左栏最小宽度都会让中央预览继续移动。
40. **镜像 3D 的可见性不能读 2D 祖先链**：透视模式会隐藏球场的 2D 根节点，`unit.is_visible_in_tree()` 会因此对所有逻辑单位返回 false；只读 3D 表现应判断单位自身的 `visible`，这样既不受 2D 父节点隐藏影响，也能识别拖动落点期间对单个原单位的临时隐藏。
41. **自动换行浮窗首次显示前要先定宽**：隐藏中的 `Label`（`autowrap`）宽度为 0，直接 `reset_size()` 会按极窄宽度换行，把浮窗纵向撑得很高，第二次显示才恢复正常；首次显示前先写入固定换行宽度并同步 `size.x`，布局后再延迟刷新一次尺寸即可稳定。
42. **技能 AI 成本要用“全技能单技能压力测试”定期体检**：观察场自动采样的 `--ai-perf-skill=<id>` 让双方 6 个单位同带同一技能，才能把单个评估器的次均/最大/帧均贡献从整体 AI 帧里分离出来；2026-12-28 实测 37 个技能中豆腐要塞（次均 0.322 ms、最大 4.524 ms）与滚动出击（0.231 ms、3.855 ms）明显超过安全线，飞弹（0.112 ms、2.698 ms）略超，其余在线内。整体 AI 帧的 p95 峰值还混有地形寻路开销，不能全部归因到技能评估器；新技能 AI 交付前应按 `docs/match.md` 7.1.1 的同一口径复测。
43. **AI 热路径先查“同帧重复查询”和“每步分配”**：地形直线查询在候选循环里被重复调用（豆腐区域评分的 10 条目标线 × 全部候选方向、飞弹每条球路与每个敌人各查一次）且没有帧内缓存，是比评分公式更大的开销；球路步进每步返回新 Dictionary、缓存键每次 `var_to_str` 拼接、明细计时每次 `"detail|" + key` 拼接都会放大 GDScript 开销。先把同帧可共享的查询/轨迹改为帧级缓存与 Packed 数组、把直线与恒向位移的地形检查一次算完，再考虑压缩候选；新增上限/排序属于 AI 决策取舍，应单独记录，不能与语义不变的优化混为一谈。`--ai-perf-detail` 下的明细计时本身也计入被测耗时，批量提交后复测基线会变化。
44. **压测数值要同时记录同机负载**：同一构建在编辑器、聊天软件等后台占用 CPU 时，单技能评估器总耗时可波动约 1.4～1.5 倍；比较优化前后应在同一时段交叉复测，并把整体 AI 物理帧均值作为负载参考一起记录。首次被挡步行查询会在 AI 帧内整图计算导航节点状态（单次可达数十毫秒），应在单位登记阶段按体型预热导航网格；`_report_skill_decision`、冷却文本格式化与瞄准误差三角函数这类“每帧每技能都走”的公共路径，往往比单个评估器的评分公式更值得先缓存。
45. **`--import` 退出码为 0 不代表新脚本没有解析错误**：Godot 4.7.2 的 GDScript 没有 `DEG_TO_RAD` 常量（仓库统一用 `deg_to_rad()` 函数）；写错后 `--import` 仍以 0 退出，只在日志里打印 `SCRIPT ERROR: Parse Error` 并连带多条“Failed to compile depended scripts”。`--import` 之后要同样筛 `SCRIPT ERROR`，先修掉再跑场景冒烟，并重跑一次 `--import` 让全局类缓存干净重建。
46. **观察场压测退出时的资源占用提示是既有现象**：`ai_observation.tscn --ai-perf-auto` 在报告之后打印“ObjectDB instances were leaked at exit”与“resources still in use at exit”（2026-12-29 同一场景换技能对照，均为 203 个实例、42 个资源，与所测技能无关）。判定压测是否通过时只看报告之前的 `SCRIPT ERROR` 与其他 `ERROR`，不必为这两条提示另跑对照。
