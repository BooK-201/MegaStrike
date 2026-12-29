# 史莱姆基础体 · 七动作与游戏接入

这个示例保留用户重新塑形的史莱姆轮廓，并补齐为比赛单位共用的基础模型与动作库。**模型和动画只做表现；2D 碰撞、物理、AI、技能判定和数值没有改变。**

## 文件

| 文件 | 内容 |
| --- | --- |
| [slime_demo.blend](slime_demo.blend) | 主工程：用户新形状、材质、四骨骼蒙皮、七个动作与预览棚 |
| [slime_demo_user_shape.blend](slime_demo_user_shape.blend) | 接手时用户塑形版本的原样备份（未补动作、未恢复材质） |
| [slime_demo.glb](../../../../../assets/match/characters/slime_demo/slime_demo.glb) | 实际供 Godot 导入的 GLB，含细分后的蒙皮网格、两套材质和七个动画 |
| [sync_to_game.cmd](sync_to_game.cmd) | 一键从已保存的 `.blend` 导出 GLB 并让 Godot 重新导入 |
| [sync_to_game_blender.py](sync_to_game_blender.py) | `sync_to_game.cmd` 调用的无界面 Blender 导出脚本 |
| [README.md](README.md) | 本说明 |

旧的 `preview/` 动图和关键帧板画的是接手前的旧轮廓，已删除，避免误当作当前外观。

## 七个动作

均为 30 fps；切换动作时每个共享通道都会重新写帧，不会留下上一个动作的姿态。

| 动作名 | 帧范围 | 播放 | 表现 |
| --- | --- | --- | --- |
| `idle` | 1–49 | 循环 | 呼吸起伏、轻微摇摆、眨眼 |
| `move` | 1–25 | 循环 | 略向前倾，压缩—前涌拉伸—回稳的移动节律 |
| `strike` | 1–22 | 单次 | 后仰蓄压 → 身体整体向前甩出 → 回弹收稳 |
| `hit` | 1–20 | 单次 | 受创压扁 → 拉高回弹 → 左右余震 → 归位 |
| `cast` | 1–24 | 单次 | 扭转聚气、眯眼 → 向上弹出、睁大 → 回弹 |
| `jump` | 1–48 | 单次 | 下蹲蓄压 → 起跳拉伸 → 滞空 → 落地压扁 → 小回弹 |
| `squeeze` | 1–32 | 循环 | 最初示例的纯挤压动作，保留在动作库中 |

### 在 Blender 中查看

1. 打开 [slime_demo.blend](slime_demo.blend)。
2. 在 Outliner 选中 `Slime_Rig`，把下方时间轴区域切到 Dope Sheet，模式选 Action Editor，再点动作下拉切换。
3. 把 Timeline 的结束帧设为该动作的末帧、当前帧回到第 1 帧后按空格播放。Text Editor 内有简版说明 `README_史莱姆示例`。

### 骨架

- `Root`：只承载整段跳跃动作的腾空高度；游戏内不使用它的 jump 位移轨，腾空仍由 `PitchView` 读取逻辑跳跃进度后施加。
- `Body`：局部 Y 轴为高度、局部 X 轴为横向、局部 Z 轴为面朝方向；缩放负责挤压拉伸，旋转负责前倾、后仰、扭转和侧晃。缩放中心在贴地根部。
- `Face.L` / `Face.R`：分别驱动用户造型上的两只凸起眼睛与高光。它们是 `Body` 的子骨骼，但“继承缩放”为无，所以身体被压扁时眼睛保持圆形，位置仍跟随身体。
- `Body` 的变形权重覆盖身体；两只眼睛各由对应 Face 骨骼驱动。没有软体模拟、形态键、碰撞或游戏规则。
- 身体材质为 `Slime_Jade_Gel`，眼睛为 `Slime_Eye_Ink`；底色由 `Col` 顶点色渐变驱动。用户新增的 `细分` 修改器原样保留，导出 GLB 时会应用该修改器，因此游戏里是圆滑后的轮廓。

## 游戏内接入

- [slime_unit_visual.gd](../../../../../scripts/match/slime_unit_visual.gd) 在每个比赛单位下实例化同一 GLB，按 `Unit` 的只读状态驱动 AnimationPlayer；导出路径缺失或加载失败时，[pitch_view.gd](../../../../../scripts/match/pitch_view.gd) 继续生成原来的胶囊占位，不阻断启动。
- 表现层用现有队伍色做无光照材质：身体使用 `Unit.get_visual_color()`（沿用攻击闪白与强控灰显），眼睛用同色压暗。模型的水平外径直接按当前碰撞直径等比缩放，不再额外放大；地面阴影随模型同步缩放，碰撞、攻击范围、AI、技能判定、逻辑地面提示和全部数值不变。
- 状态映射：`idle` / `move` 按实际速度在循环间切换并按速度调播放速率；`Unit.struck` 触发 `strike`，`Unit.damaged` 或进入击退触发 `hit`，技能成功释放信号触发 `cast`。新增的 `skill_released` 只是 Unit 的只读通知，不参与结算。
- `jump` 只播放身体形变：腾空进度对应原动作起跳到落地的区段，落地后继续播放回弹段；游戏内已移除动画的 Root 位移轨，避免与既有 `jump_visual_height` 叠加。
- 朝向只读跟随动作意图：移动按 `facing`；击球、技能释放面向实际方向；玩家按住技能键与蓄力期间跟随实时瞄准或蓄力方向；被击退时把背面朝向击退方向。朝向辅助状态不写回逻辑 `facing`。
- 当前接入范围是**上场单位**（玩家、队友、敌人）。角色卡、招募、基地训练的 `CharacterPreview` 仍使用旧的胶囊占位，准备界面的地面投影与名字锚点继续读取逻辑数据；本次未替换这些 UI 预览。
- `squeeze` 保留为动作库/试听动作，游戏内没有自动触发点。

## 修改模型或动作后怎么更新

1. 在 Blender 里修改并保存 [slime_demo.blend](slime_demo.blend)（先按 `Ctrl+S`，脚本读的是磁盘上的保存版本）。
2. 双击 [sync_to_game.cmd](sync_to_game.cmd)。它会用无界面 Blender 按当前规则重新导出 `slime_demo.glb`，再调用 Godot 的 `--headless --import` 更新导入缓存。
3. 看到 `Done.` 后，如果游戏正开着，重开当前场景或游戏即可看到新模型和新动作；不需要打开 Godot 编辑器。

更新时可以放心修改的东西：

- 直接改 `Slime_Body` 的形状、细分、材质、顶点组或 `Face` 骨骼的对应关系；改完保存即可。
- 直接改七个已有动作的关键帧。请保留动作名 `idle`、`move`、`strike`、`hit`、`cast`、`jump`、`squeeze`，也要保留 Fake User，否则重新打开工程后动作可能丢失。

需要同时改代码的情况：

- 要新增第八个动作而不是修改已有七个动作：脚本仍会导出它，但 `slime_unit_visual.gd` 里没有播放映射，需要再加映射。
- 要改 `Slime_Rig`、`Slime_Body`、`Root`、`Body`、`Face.L`、`Face.R` 或材质名 `Slime_Jade_Gel` / `Slime_Eye_Ink`：游戏按这些名字查找，改名后需要同步改脚本。
- 只改动作长度或动作内姿势不需要改代码；击球、受击、施法单次动作播完自动回待机/移动，跳跃按逻辑滞空进度取帧。

本机路径已经写在 `sync_to_game.cmd` 里；换机器或升级引擎后，可在运行前用环境变量 `BLENDER_EXE` 与 `GODOT_EXE` 指向新的 Blender 与 Godot 控制台程序。

这是视觉与只读表现接入，不含新的玩法决策；正式配色、像素贴图、角色差异挂件和剩余 UI 预览仍待后续确认与制作。
