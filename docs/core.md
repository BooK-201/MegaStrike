# core — 框架外壳

> 对应入口：`scenes/core/main.tscn`（框架外壳场景，由 `flow` 在运行时实例化）
> 对应脚本：`scripts/core/main.gd`
> 本文只描述已经存在的核心外壳；现状摘要见 [project_index.md](../project_index.md) 第 1 节，**本模块已实现明细的唯一来源是本文第 0 节“当前实现”**。
> 机制以 [docs/design_decisions.md](design_decisions.md) 的正式决策为准；本文是现状说明，不覆盖玩法机制。
> 当前以文本框架为主：本文描述的是既有实现，不代表其他玩法模块已开始构建。

## 目录

- [0. 当前实现（core 现状明细）](#0-当前实现core-现状明细)
- [1. 职责](#1-职责)
- [2. 场景树](#2-场景树)
- [3. 脚本接口](#3-脚本接口)
- [4. 启动与退出](#4-启动与退出)
- [5. 玩法模块接入](#5-玩法模块接入)
- [6. 边界与约束](#6-边界与约束)
- [7. 验证方式](#7-验证方式)
- [8. 已知限制](#8-已知限制)

## 0. 当前实现（core 现状明细）

> 原索引第 1 节的 `core` 明细迁入本节；新增/删除 `core` 实现时同步本节与索引第 1 节对应摘要行，不把明细抄回索引。

- `core` 框架外壳：`World`/`UILayer` 挂载点、外壳显隐与退出；入口 `scenes/core/main.tscn`，脚本 `scripts/core/main.gd`；由 `flow` 在运行时实例化并隐藏外壳。

## 1. 职责

`core` 是 MegaStrike 的**框架外壳**，只解决四件事：

1. 作为可独立运行的框架外壳场景（`scenes/core/main.tscn`），供流程层实例化。
2. 提供稳定的玩法根挂载点 `World`。
3. 提供稳定的界面挂载点 `UILayer`。
4. 在玩法尚未接入时显示框架外壳，并允许用 Esc 退出。

它**不**负责：角色控制、球物理、比赛、养成、招募、战术、胜负、计分、存档、暂停菜单、音频或任何具体玩法状态。球物理目前位于 `match`，不在核心场景里。

## 2. 场景树

```
Main (Node, main.gd)
├── World (Node)                    # 玩法根节点挂载点（2D/3D 中立）
└── UILayer (CanvasLayer)           # HUD / 菜单挂载点
    └── Shell (Control)             # 框架外壳，覆盖全屏
        ├── Background (ColorRect)
        └── Center (CenterContainer)
            └── Layout (VBoxContainer)
                ├── Title (Label)      # “MegaStrike”
                ├── Subtitle (Label)   # 框架状态说明
                ├── Status (Label)     # 引擎版本与启动状态（场景唯一名 %Status）
                └── Hint (Label)       # Esc 退出提示
```

- `Main` 是场景根节点，`main.gd` 挂在它上面。
- `World` 与 `UILayer` 是并列的两个挂载点：玩法节点不要挂到 `Shell` 下，界面节点也不要挂到 `World` 下。
- `Shell` 只负责框架期的占位显示；玩法接管后调用 `set_shell_visible(false)` 隐藏，不要删除节点。
- `Status` 使用场景唯一名 `%Status` 访问，改名时一并改脚本。

## 3. 脚本接口

`scripts/core/main.gd` 对外提供以下成员：

| 成员 | 类型 | 作用 |
| --- | --- | --- |
| `world` | `Node` | `World` 节点引用 |
| `ui_layer` | `CanvasLayer` | `UILayer` 节点引用 |
| `shell` | `Control` | `Shell` 节点引用 |
| `mount_world(instance)` | 方法 | 把玩法根节点挂到 `World`，返回同一实例 |
| `mount_ui(instance)` | 方法 | 把 HUD/菜单挂到 `UILayer`，返回同一实例 |
| `set_shell_visible(value)` | 方法 | 显示/隐藏框架外壳 |
| `is_shell_visible()` | 方法 | 查询外壳是否可见 |

约定：

- `mount_world()` / `mount_ui()` 只负责 `add_child`，不重置节点变换、不注入参数、不调用模块生命周期方法；模块自己负责初始化。
- 调用方应保证传入节点尚未有父节点；重复挂载或跨树移动由接入方处理。
- 核心不提供单例访问。接入方应持有 `Main` 引用，不要把 `Main` 做成全局状态。

## 4. 启动与退出

启动流程（当前）：

1. Godot 读取 `project.godot` 的 `run/main_scene`，实例化 `scenes/flow/game_flow.tscn`。
2. `GameFlow._ready()` 在运行时实例化 `scenes/core/main.tscn` 并挂到自身下；`Main._ready()` 把自身设为 `PROCESS_MODE_ALWAYS`，读取引擎版本并写入 `%Status`。
3. `GameFlow` 调用 `set_shell_visible(false)` 隐藏框架外壳，并把流程界面挂到 `UILayer`。
4. 单独运行 `scenes/core/main.tscn` 时，外壳保持可见，等待玩法模块接入。

退出规则：

- `Shell` 可见时，按 `ui_cancel`（默认 Esc）退出游戏。
- `Shell` 隐藏后，`Main` 不再处理 `ui_cancel`，该输入完全交给玩法模块。
- 玩法模块若需要“暂停/返回”，应在外壳隐藏后自行处理 Esc，不要依赖核心退出。

## 5. 玩法模块接入

游戏方向与模块边界已在 [docs/game_framework.md](game_framework.md) 定义；新增模块仍须用户明确授权，才按以下顺序接入：

1. 先确认第 16 节的关键决策（视角、操控、比赛形式、Run 规则等）。
2. 建 `scenes/<module>/` 与 `scripts/<module>/`，放入模块入口场景与脚本。
3. 模块入口保持自包含：自己创建子节点、连接自身信号、管理自身状态。
4. 由接入点实例化模块入口，调用 `Main.mount_world(instance)` 挂到 `World`。
5. HUD、菜单等界面节点调用 `Main.mount_ui(instance)` 挂到 `UILayer`。
6. 玩法准备就绪后调用 `Main.set_shell_visible(false)` 隐藏框架外壳。
7. 需要输入映射时，在 `project.godot` 的 `[input]` 中按模块追加；不要覆盖已有动作。
8. 新建 `docs/<module>.md`，更新 `project_index.md` 的目录树与路由表。

不要在 `Main` 中写 `if module == ...` 之类的分支，也不要在核心场景里 `preload` 具体玩法场景。核心不认识任何模块名。

当前接入示例：`flow`（`scenes/flow/game_flow.tscn`）作为主场景，在运行时实例化 `scenes/core/main.tscn`，隐藏外壳，再把流程界面与比赛分别挂到 `UILayer` / `World`。`flow` 是接入点，不属于核心。

## 6. 边界与约束

- **维度中立**：核心不假设 2D/3D；`World` 用普通 `Node` 以同时容纳 2D 与 3D 玩法根节点。游戏方向已由 D-180、D-181、D-184 确认：逻辑与物理固定为 2D 平面，画面采用透视 3D 表现（非正交），3D 表现只读逻辑状态；核心仍不替这个选择背书。不要从 Dash 搬角色控制或关卡。
- **透视 3D 迁移（核心未改）**：设计态方案为 3D 表现子树挂在 `World` 下、由 `match` 管理并只读逻辑状态，`UILayer` 的 2D HUD 不变；方案见 [docs/match.md](match.md) 第 14 节与 [docs/flow.md](flow.md) 第 10 节。当前 `match` 已在自身局部实现投影基础与默认关闭的透视相机执行层（D-185，见 [docs/match.md](match.md) 第 0 节），未改核心，也未预建 3D 目录、场景或资源。
- **单一挂载点**：玩法根节点只进 `World`，界面只进 `UILayer`；不要另建并列根节点绕过契约。
- **无全局状态**：当前无 Autoload、事件总线、存档系统。跨模块共享需求出现后，先确认再新增。
- **无玩法输入**：`project.godot` 目前没有 `[input]` 段；新增动作时按模块隔离命名，避免通用词冲突。
- **外壳可回退**：框架期外壳可随时重新显示；隐藏外壳不等于销毁场景。
- **节点路径是契约**：`World`、`UILayer`、`Shell`、`%Status` 改名必须同步 `main.gd`、本文与所有接入方。

## 7. 验证方式

- 默认用静态核对：读 `project.godot`、`main.tscn`、`main.gd` 的节点路径与引用是否一致；检查文件编码与换行。
- **允许只读 headless 验证**：`--import`、单场景 `--quit-after` smoke load、`--check-only` 等引擎内置只读命令；执行前说明命令与目的，设固定硬超时，超时即终止且不自动重试。只读验证不保存场景、不改 `project.godot`，成功需退出码为 0 且无 `ERROR` / `SCRIPT ERROR`。
- **仍禁止自写 headless 测试脚本**：会写项目文件、改状态、模拟输入或联网的脚本；headless 通过不等于视觉验收。
- 需要弹窗运行项目或打开编辑器时，先向用户说明再执行；编辑器可能改写 `project.godot`，事后要核对变化。
- 核心框架本身没有业务逻辑，静态核对足以确认结构；不要为了“跑一下”引入测试场景或临时脚本。

## 8. 已知限制

- 现状摘要以 [project_index.md](../project_index.md) 第 1 节为准；本模块已实现明细以本文第 0 节为准。
- 已有玩家输入映射（WASD/方向键移动、鼠标左键击打）；没有暂停、设置、音量、存档。
- 没有音频、字体、主题或美术资源；`assets/` 仅有基础球场墙图块。
- 没有 Autoload、事件总线或场景切换器；后续模块需要时再评估。
- 未初始化 Git；版本管理方式待用户决定。
- 框架参考自 `Dash` 与 `Mist` 的结构，但玩法与内容没有继承；MegaStrike 的玩法设计见 [docs/game_framework.md](game_framework.md)。
