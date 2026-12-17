# MegaStrike — AI 代理约定

> 面向在该仓库工作的 AI 代理（DeepSeek Harness 等）。本文件随仓库一起版本管理，会话首次请求时自动加载。
> 项目入口是 [project_index.md](project_index.md)，正式机制是 [docs/design_decisions.md](docs/design_decisions.md)，总体草案是 [docs/game_framework.md](docs/game_framework.md)，权威规矩是 [project_rules.md](project_rules.md)。本文件是面向代理的操作摘要：与规矩冲突时以规矩为准，用户当轮的直接指令优先于以上全部。
> **草案与正式版**：`game_framework` 与 `run/meta/match` 文档是草案；机制以 `design_decisions.md` 的 `CONFIRMED` 决策为准，冲突时正式版优先。

## 1. 当前阶段

- **文本框架为主，按用户授权实现**：默认只写设计文本；用户明确授权后才实现具体模块。
- 游戏方向已确认：**肉鸽弹球（踢球）游戏**；玩家是教练兼守门员，培养球员，与队友、对手一起踢球。
- 核心循环已确认：比赛奖励 → 招募/训练升级 → 布置战术 → 比赛。
- **当前实现范围**：以 [project_index.md](project_index.md) 第 1 节为准；本文不重复维护已实现清单。
- 当前框架文档是草案；实施时若机制有变，以正式决策记录为准。草案不是实施依据。

## 2. 开工顺序

1. 读 [project_index.md](project_index.md)（唯一整读入口），确认现状、目录与设计态边界。
2. 读 [docs/design_decisions.md](docs/design_decisions.md) 的决策表，只取相关 `CONFIRMED` 行；触及第 2 节未决项先停。
3. 到 `docs/<模块>.md` 先 `grep` 小节标题/关键词，再 `read` 命中行前后 20–40 行及父标题；文档头部的状态/效力说明可按需一并读；**不整读模块文档**。
4. 边界/中断/文档同步按小节读 [project_rules.md](project_rules.md)（第 1、2、8 节优先）；总体设计按小节读 [docs/game_framework.md](docs/game_framework.md)。
5. [docs/history.md](docs/history.md) 只在排错/回溯时读；需要时只读尾部或 `grep` 命中段。除 `project_index.md` 外，单任务文档读取累计默认 ≤ 200 行，超出先说明。
6. 按文档定位到实际文件；默认只改 `.md`，实现代码必须由用户当轮授权，不要顺手扩展范围。

## 3. 硬性禁止

- **禁止在用户明确说“开始实现”之前写任何代码**：不新建 `.gd`、`.tscn`、`.tres`、Autoload、输入映射或第三方插件，也不做“先搭个空场景/原型”的绕路。
- **禁止把设计写成现状**：现状只以 [project_index.md](project_index.md) 第 1 节为准；不得把设计态写成已实现。
- **禁止无目的整读文档**：模块文档只读命中段；`docs/history.md` 不在开工读取范围；跨模块扩读必须先说明理由。
- **禁止把草案当正式版**：机制以 [docs/design_decisions.md](docs/design_decisions.md) 的 `CONFIRMED` 决策为准；实施时若机制有变，以正式版为准，不得拿草案里的基线提案继续实现。
- **禁止擅自补全未确认机制**：视角、比赛形式、操控范围、Run 终止条件等仍是待定项；可以在文档里写“基线提案”，但必须标注未确认。
- 禁止改变用户已确认的方向：不得改成非弹球、非足球、非养成，或取消教练/守门员身份。
- **headless 只用于只读验证**：允许 `--import`、单场景 `--quit-after` smoke load、`--check-only`；执行前说明，设固定硬超时，超时即杀且不自动重试；同类验证合并执行（一次 `--import` + 一次场景 smoke 覆盖被引用脚本，`--check-only` 只给新增/大改脚本）。只读验证不保存场景、不改 `project.godot`，成功需退出码 0 且无 `ERROR` / `SCRIPT ERROR`。仍禁止自写会写文件、改状态、模拟输入或联网的 headless 测试脚本；headless 通过不等于视觉验收。
- 要弹窗运行项目或打开编辑器的验证，先说明再执行。
- 禁止擅自改动视觉设计（配色、排版、动效、贴图风格等）与玩法规则、手感数值。
- 禁止擅自修改任何可调参数/手感数值（脚本 `@export` 默认值、场景节点或实例覆盖值、`.tres` 数据都算）；文档不记录这类数值。
- 禁止批量生成或改动游戏内容与布局；需要示例时最多放 1～2 个。
- 禁止擅自改引擎版本（当前 4.7.2.stable）、渲染器与 `config/features`。
- 禁止新增 Autoload、事件总线、存档系统或第三方插件；确需时先确认。
- 禁止在没有对应模块时预建功能目录；设计文档中的模块表不代表目录已存在。
- 禁止在未获用户授权时初始化 Git、连接远端、创建分支或提交。

## 4. 框架边界

- `Main`（`scenes/core/main.tscn`）只做框架外壳：提供 `World` / `UILayer` 挂载点、控制外壳显隐；不承载玩法状态。可单独运行，也可由流程层实例化。
- `World` 是玩法根节点的唯一挂载点；`UILayer` 是 HUD/菜单的唯一挂载点；`Shell` 是框架外壳。
- 玩法通过 `Main.mount_world()` / `Main.mount_ui()` 接入，接管后调用 `Main.set_shell_visible(false)`。
- 核心不得引用任何玩法模块；玩法模块也不改写核心场景，只通过公开方法接入。
- 外壳可见时 `ui_cancel`（Esc）退出游戏；外壳隐藏后 Esc 归玩法模块使用。
- 当前无 Autoload、无事件总线、无场景路由、无存档系统；不要假设它们存在。

## 5. 模块与文档

| 模块 | 职责 | 文档 |
| --- | --- | --- |
| flow | 流程骨架：主界面、选角、准备、比赛、结算的界面切换与比赛挂载 | [docs/flow.md](docs/flow.md) |
| run | 金币、阵容、战术、战绩、随机种子、结算 | [docs/run.md](docs/run.md) |
| meta | 俱乐部 Hub：阵容、招募、训练、战术、开赛 | [docs/meta.md](docs/meta.md) |
| match | 球场、球、球员、AI、计分、结果 | [docs/match.md](docs/match.md) |

- `match` 的已实现范围见 [project_index.md](project_index.md) 第 1 节；基础 AI、敌方难度参数、不同尺寸的地图预设与墙/屏障/斜面地形、AI 地形寻路已实现；完整比赛状态、AI 战术接入、难度曲线与结果仍是设计态。
- 模块文档是草案，不是实施依据；先读 [docs/design_decisions.md](docs/design_decisions.md)，再确认第 16 节的关键决策。
- 实施时若机制有变，以正式决策记录为准；冲突或需要偏离时先停下，不要自行“临时处理”。
- 模块边界：`run` 是 Run 数据唯一来源；`meta` 只通过 `run` 接口读写；`match` 只读阵容/战术，结束后走 `run` 结算。
- 比赛结果只结算一次；失败操作不得改变状态；Hub/Match 不得缓存金币/阵容副本。

## 6. 布局与命名

- 顶层固定 `assets/`、`scenes/`、`scripts/`、`docs/`、`addons/`；前三个按游戏功能建镜像子目录，第三方资源与插件只进 `addons/`。
- 作者用独立工具统一放在 `scenes/tools/` 与 `scripts/tools/`（镜像目录），不混入游戏模块目录；工具不参与正式流程。
- 文件夹、文件名用 `snake_case`；节点名用 `PascalCase`。
- 单场景/单角色自用的少量素材可共置在该场景目录，跨场景共享的才进 `assets/`。
- 机制文档放 `docs/<模块>.md`，与模块同名；跨模块流程写进 [project_rules.md](project_rules.md)。

## 7. 参数归属

- 可调参数用 `@export` 挂在场景节点上；只有跨场景共享的只读定义数据才建 `.tres`；被多处写入的数据不放 `.tres`。
- 文档只写参数名、作用与所在节点，不记录具体取值；结构性常量可以保留。

## 8. Godot 操作（实现阶段才用）

- 检查场景优先用 Godot MCP 工具（`mcp__godot__*`），改 `.tscn` 前先读现有内容并备份。`add_node` 等写操作会整场景 load → pack → save，可能丢 `uid`、给实例补多余覆盖字段；含内联 TileSet / 大段 base64 的复杂场景优先用 `edit` 局部修改，不要整文件重写。
- 打开编辑器会改写 `project.godot`（补 `config/features`、渲染器字段）；确需打开时先说明，事后把变化回写 [项目索引](project_index.md) 与 [docs/core.md](docs/core.md)。
- 运行项目会弹出游戏窗口；要跑之前先说一声。
- 现有模块、场景与输入映射见 [project_index.md](project_index.md) 第 1、2 节；无 Autoload、无插件；不要假设存在其他未登记的模块。
- `project.godot` 除主场景、窗口尺寸、特性版本与呈现双缓冲设置外，只有已登记的 `player_*` 输入映射；没有渲染器或拉伸模式。

## 9. 文档同步

- 小风险改动（文件增删移动、节点改名、新增设计小节、措辞修正）→ 自动更新对应 `docs/<模块>.md` 的小节；文件增删或新增模块时同时改 `project_index.md` 的目录树与路由表。
- **小改动快速通道**：已授权的单场景/单资源视觉改动，只同步 `project_index.md` 的现状/目录树/路由表与对应模块文档的“当前实现”；其他阶段状态文案留到阶段切换时批量同步。范围与例外见 [project_rules.md](project_rules.md) 第 8 节。
- 设计内容必须标注“设计态/基线提案”；未实现的内容不得写进 `project_index.md` 的“当前状态”。
- **现状只维护一处**：已实现清单只在 `project_index.md` 第 1 节维护；其他文档链接引用，不复述；长条目拆短行。
- 文档不记录可调参数的具体数值（速度、伤害、冷却、时长、金币、颜色、窗口等），只写参数名与作用；结构性常量可保留。
- 大风险改动（模块拆分/合并、新增 Autoload、改变跨模块依赖、玩法与视觉变更）→ 先确认，再写文档。
- 约定本身变化时，同时更新 `project_rules.md`、`project_index.md` 与本文件，不要让三者各自漂移。
- 实现过程中的可复用教训记在 [docs/history.md](docs/history.md) 的教训节；开工不必读，排错或回溯时读。
- 文档要能被 `grep` 定位：小节标题 + 列表/表格，不要写成超长句。

## 10. 环境备注

以下条目是条件式的：换一台机器不成立就忽略，不要当成项目事实。

- 本机事实（引擎路径、可用命令、用户目录等）写 `AGENTS.local.md`（已在 `.gitignore` 排除），不写进本文件；如存在，开工先读。
- 查找工具/引擎路径：先 MCP（`get_godot_version`），再 `Get-Command`，再少量已知候选目录；找不到就问用户；禁止递归扫盘。
- 若 `git` 不在 PATH：先用 `Get-Command git` 探测，再依次试常见安装位置（Git for Windows 安装目录、便携版解压目录）；找到后按全路径调用，找不到就停下问用户，不要自行安装。
- 若访问 GitHub 的 HTTPS 失败（TLS 凭据不可用）：远端操作一律走 SSH，仓库创建等网页操作交给用户。
- 写项目目录之外的路径（如 `~/.gitconfig`、`~/.ssh/known_hosts`）会被沙箱拒绝；不要绕路，先说明再请求授权。

## 11. 语言

- 与用户交流、写文档与提交信息用中文；代码标识符按对应语言的惯例。
