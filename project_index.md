# MegaStrike — 项目索引（路由表）

> 本文件只做**路由**：项目有什么、细节在哪。开工只读本文件，再按任务窄读 `docs/` 里相关的小节，**不要整读** `docs/`。
> 协作规矩见 [project_rules.md](project_rules.md)（冲突时以规矩为准）；代理操作摘要见 [AGENTS.md](AGENTS.md)（会话首次请求自动加载）。
> **当前阶段以文本框架为主**：默认只写设计文本；已有 `core`、`flow`、`run`（数据、金币与训练部分）、`meta`（基地入口与子界面）与 `match` 的部分实现；模块摘要见第 1 节，已实现明细在对应 `docs/<模块>.md` 的“当前实现”小节。
> **草案与正式版**：`docs/game_framework.md` 与各模块文档是草案；机制以 [docs/design_decisions.md](docs/design_decisions.md) 的 `CONFIRMED` 决策为准，冲突时正式版优先。

## 0. 怎么读

1. 完整读本文件（唯一允许整读的入口），确认全局事实、模块摘要、目录与路由。
2. 读 [docs/design_decisions.md](docs/design_decisions.md) 的当前决策表，只取与任务相关的 `CONFIRMED` 行；优先按任务给出的决策编号定位，只能用关键词时先看命中条数，命中过多就换更具体的词或只看每行开头，再整行读少数几条；触及第 2 节未决项先停。
3. 先在第 5 节“主题路由”查任务主题对应的小节并直接读；表里没有的主题，到 `docs/<模块>.md` 先 `grep` 小节标题/关键词，再 `read` 命中行前后 20–40 行与父标题；模块现状明细在对应文档的 `## 0. 当前实现` 小节，按需窄读；**不整读模块文档**。
4. 需要边界/中断/文档同步规则时按小节读 [project_rules.md](project_rules.md)；需要总体设计时按小节读 [docs/game_framework.md](docs/game_framework.md)。
5. [docs/history.md](docs/history.md) 只在回溯或排错时读，实现任务开工不读；需要时只读尾部或 `grep` 命中段。
6. 读取预算按任务分档：除本文件外，单模块小改默认不超过 200 行，跨模块或机制类任务不超过 400 行，写设计稿或维护约定时按需读相关小节；只计正文章节，检索定位的输出与本任务要写的文件不计；超出所属档位先说明原因。
7. 本文件与实际结构对不上时停下问，不要猜；正式版与草案冲突时以正式版为准。

## 1. 当前状态（摘要）

> 本节只维护全局事实与各模块一句话摘要；**每个模块的已实现明细只在对应 `docs/<模块>.md` 的“当前实现”小节维护**，本索引不复制明细。

- 引擎：Godot 4.7.2.stable
- 阶段：**文本框架为主 + 按授权实现**。游戏方向已确认，机制细则仍在讨论；`run`、`meta`、`core`、`flow`、`match` 均已有部分实现（`meta` 已实现基地入口、训练场与升级/招募/比赛子界面）。
- 游戏方向【已确认】：**肉鸽弹球（踢球）游戏**。玩家是教练兼守门员，培养球员，与队友、对手一起踢球。
- 核心循环【已确认】：比赛获得奖励 → 招募、训练升级球员 → 布置战术 → 比赛。

| 模块 | 现状摘要 | 明细文档 |
| --- | --- | --- |
| core | 框架外壳已实现：`World`/`UILayer` 挂载点、外壳显隐与退出 | [docs/core.md](docs/core.md) 第 0 节 |
| flow | 流程骨架与首版赛事已实现：主界面 → 角色选择 → 基地 → 比赛准备 → 比赛 → 结算 → 基地；基地“训练场”不经选人直接进入基础球场（只有玩家与球、无比分、无时间限制、进球自动归位，保留正式比赛同款玩家头像/血条/技能成员列表，顶部操作教程随键位更新，Esc 打开设置面板可改键位与切换无限冷却，按钮返回基地，D-225～D-227）；准备即挂载常驻真实球场并连续转场，正式比赛正常阶段支持只读 Esc 暂停/继续（D-172），结算按双方左右分栏显示数据、为逐人经验提供经验条并前往基地（D-173、D-179、D-210）；开局初始池三选一与淘汰队伍招募已接入，共用正面 3D 角色卡，三张卡统一宽高、在 D-214 基础上继续整体放大、预览缩小且每张卡及布局占位实际缩放，卡片顶部显示纯白单行角色名与名字下方等级/职业小字、双技能左右各半横排且高度小幅收拢、不显示稀有度，开局与淘汰招募共用同一显示（D-208、D-210、D-212～D-215、D-219、D-224、D-228）；赛程对手优先不重复、不显示种子、随机晋级并绘制晋级折线，玩家队名为角色名加“队”，本队队友显示角色原本职业（D-213～D-215）；准备右栏技能显示 lv.X，拖拽 3D 小人对准鼠标且与球场同比例、落点与落位在球场内即时以正式比赛同款 3D 显示并默认朝右，准备阶段使用正上方俯视并在开赛时平滑转回比赛机位，角色名在准备与开赛后均显示于血条上方，赛前详情名字旁显示职业（D-213、D-215、D-217、D-219）；夺冠后进入独立冠军总结页显示“我们是冠军！”与按为队员花费奖金排名的全员全局统计，失败结算提供“接受失败 / 重新挑战”（重新挑战发放补贴、保留经验与奖金并重开本轮），技能详情浮窗首次显示高度已修复（D-222、D-223） | [docs/flow.md](docs/flow.md) 第 0 节 |
| run（部分） | Run 数据、赛事与养成已实现：随机种子、队伍、上场位置、经验、16 队淘汰赛对阵与晋级/夺冠结果、独立地图随机流（每轮从对应地图池抽取，D-218）、独立赛事随机流（对手队伍优先不重复、晋级随机、界面不显示种子，D-213、D-214）、金币、比赛奖金与结束经验结算（D-173、D-179）、开局队友按区间随机等级、敌方逐轮逐单位随机等级、淘汰招募角色等级对应上一轮敌方区间（D-224、D-228），经验只累加不自动升级与溢出保留、锻炼升级（按 1 级基础值比例提升速度/力量/最大生命值）/拖拽装备技能/学习新技能（种子固定学习顺序）/强化技能（D-174、D-179、D-211、D-212）、初始池三名队友与每轮免费淘汰招募（D-208）；经验阈值、升级奖金与强化技能奖金改为指数曲线并下调胜利全队经验，队员累计花费奖金与个人全局统计、失败重开快照与重挑战补贴、冠军排名查询已接入（D-221、D-222）；战术/战绩未实现 | [docs/run.md](docs/run.md) 第 0 节 |
| match（部分） | 球场、球、球员、玩家（攻击范围外显示绿色扁平瞄准箭头，镜头偏远时轻微缩小）、四十八个带词条标签的技能（含棉花炸弹与新词条“投掷”，D-247，以及引力井、追球冲刺、反射力场、暴风雪，D-248～D-251，以及替身术、吞噬，D-254、D-255）、球门、HUD、开球倒计时与进球演出、AI 与技能决策、地图地形、角色/队伍/角色池表与双向角色池编辑器、地图池表与地图编辑器内的地图池分配等作者工具已实现（D-202、D-216、D-218；池抽取玩法已由 D-208 接入开局与淘汰招募）；开球后按比赛时间累计的加时赛已接通（球与拖尾变红、攻击出球初速加成，D-160），先到 3 分已接通，终局进球先播完慢动作再发出结束信号（D-220），敌方逐单位随机等级与首轮额外 AI 削弱已接入（D-224）；正式流程共用常驻球场并支持场景树冻结的只读暂停（D-172），技能基础伤害、攻击倍率与冷却的节点强化及敌方技能种子波动已接入（D-212），比赛过程经验与个体最大生命值写入已接入（D-179），通用角色特质配置与六种效果（守护者、格斗家、皇帝、狂战士、打火机、钻石）已接入（D-176、D-177），燃烧与寒冷合并为按持时抵消的冷热值、寒冷减速统一 35%、寒冷条满 15 秒进入可被当作球攻击/破门/滑动反弹的冰冻状态（D-244），透视 3D 最小可玩链路已实现（按用户要求调整的自动取景透视相机、同源 MapPreset 3D 地形与球门、球、共享史莱姆低模角色（旧胶囊保留为加载失败回退）及其待机/移动/击球/受击/施法/跳跃动作、跳跃升降、阴影、透视鼠标瞄准与弹簧跳跃专用 3D 提示，D-185；共享投影绘制已接入技能预览/预警、地面余效、状态条与球门数字，炮台、气球、史莱姆等特殊召唤物及已盘点的技能投射物已接入只读 3D 占位表现），透视相机导演已落地（`Pitch` 统一把逻辑焦点、取景区域、推近拉远与震动转换为透视相机状态，开场/进球/慢动作/暂停转场与准备/开赛/暂停/继续共用同一 Pitch 适配，`MapPreview` 改用真实投影轮廓与保守点击区，D-186），地图编辑器重生点拆分为门将与前锋重生点、球门偏移中心镜像、单键保存与尺寸锚定重映射已实现（D-187，编辑器保持 2D），蝶舞、激光、闪电冲击、召唤狗狗、蝙蝠群、风弹六个新技能及对应 AI 评估器已实现（D-188、D-189），星坠穿透弧形重攻击及对应 AI 评估器已实现（D-230），震荡附魔与事件驱动的球震荡状态已实现（D-231），滚木蓄力重攻击滚轮与对应 AI 评估器已实现（D-234）、棉花炸弹（越过地形指定落点、固定落地时间、不分队伍大范围低伤害重攻击）及对应 AI 评估器已实现（D-247），球高速超限减速改为指数增长并扩展试验场球速参数、技能参数中文名改由技能脚本声明（D-235、D-236），玩家普攻实际查球半径略外扩于显示圈（外扩随目标速度由 0 到满额连续缩放，低速/静止不享受外扩，D-259）并带按下后前几帧单次宽容补判（仅限本机玩家，AI 队友与敌人不变）、球新增黄色判定圈（D-238），攻击力与技能伤害/击退统一公式及技能试验场战斗参数（D-190；技能伤害已按 D-194 之后的 D-195 修订为独立基础伤害加攻击力乘倍率）、AI 能力分层与淘汰赛种子强度（D-191）、AI 性格五轴双极刻度与复合贡献权重（D-229）、敌方等级随赛事轮次提高并与升级共用 1 级基础值比例成长（D-211）、AI 寻路阶段一与阶段二（D-192、D-193）已实现（已盘点本体均由 `PitchView` 只读生成简单 3D 几何，旧 2D 本体已清理，保留反馈继续共享投影，画面待人工验收），透视 3D 统一像素化输出已实现（低分辨率 `SubViewport` + 最近邻铺满 UI，3D 与地面投影提示像素化、HUD/状态条/文字保持清晰，调试作弊模式 P 键多档像素尺寸循环对比，静态地形合批与材质/产物复用，默认像素颗粒 1:2、全视口自动取景横向收紧与调试作弊面板视角调试滑块见 D-232，视角可一键保存为项目默认视角且调试面板固定在高层覆盖层见 D-233，D-194；赛前正俯视、开赛角度补间与赛中头顶名字/血条间距见 D-217），基地训练场模式已实现（`Pitch.configure_training_ground`，基础球场中只生成玩家与球、不计分不加时、进球自动归位，保留玩家成员列表并提供无限冷却开关，D-225、D-227），球场默认木板主题外观已接入（`PitchTheme`/`PitchThemeTable` 默认主题与按地图指派、色块为主的无缝木板贴图与地面压暗（无标线，地面顶面按逻辑平面显式 UV 平铺且与墙顶贴图同密度）、卡通渲染着色器分档明暗与反向外壳描边、面组掩码 2D 剪影后处理 1 显示像素颗粒描边（角色/球在外部像素描轮廓；地形按顶面+8 向侧面面组描棱边与墙角，顶面与竖直侧面接地面/背景/围边处描外轮廓，覆盖墙底与柱底接缝及圆柱侧影；不读深度不用几何阈值）、静态屏障外轮廓渐隐、技能临时屏障不变；单位攻击范围与球判定圈改为贴地 3D 贴花（地面之上、角色与墙体之下，按深度遮挡）、球拖尾改为贴地 3D 顶点色网格（同样按深度遮挡）；透视覆盖层不再重放 2D 攻击圈、球判定圈与拖尾，用户授权）；比赛调试面板新增“重载美术资源（贴图/动作/模型）”按钮（源 PNG 贴图/技能图标/头像重新读取，重新导入的 GLB 模型与动作重建场上单位）；开赛/开球前双方相向站位（我方在左朝右面向敌方、敌方在右朝左面向我方），普通攻击或定向技能释放后静止未移动时保持该次攻击朝向（用户授权）；其余表现迁移为设计态，完整比赛状态机与战绩结算未实现 | [docs/match.md](docs/match.md) 第 0 节 |
| meta（基地部分） | 基地入口与子界面已实现：顶栏显示奖金与赛事状态，入口依次提供“训练场”“升级”“招募”“比赛”四个入口，“训练场”转发流程层直接进入基础球场（D-225），“升级”为原训练子界面；升级子界面左侧队伍全员头像列表与左下角返回、中栏上方角色信息、下方可拖动旋转的比赛同款史莱姆正面预览与靠右自适应双技能槽，右栏技能详情、选中槽位强化与技能库（支持拖拽装备/卸下/交换；学习新技能暂时隐藏，D-239、D-240）；升级页静态界面节点树已迁入 `scenes/meta/training.tscn`，可在 Godot 编辑器手动调整，脚本只绑定节点刷新数据（D-241）；招募子界面已接入淘汰队伍三选一（免费、每轮一次、排除已拥有，共用继续放大、顶部显示纯白单行角色名与等级/职业小字、双技能左右各半横排且高度小幅收拢、不显示稀有度的统一宽高角色卡，候选等级对应上一轮敌方等级区间，D-208、D-212～D-215、D-219、D-224、D-228）；比赛子界面为赛程表，折线显示晋级路线、不显示种子、右栏不显示基础数值、保留技能后角色介绍且角色间空一行（D-224），本队队友条目显示角色原本职业而非“队友”，查看四轮对阵与各队信息、进入当前轮准备或开始新赛事（D-173～D-175、D-179、D-196、D-197、D-208、D-213、D-215）；战术/重置确认/战绩未实现 | [docs/meta.md](docs/meta.md) 第 0 节 |

- 主场景：`res://scenes/flow/game_flow.tscn`；由 `flow` 在运行时实例化 `scenes/core/main.tscn` 作为框架外壳。
- 输入映射：玩家移动 `player_move_up/down/left/right`（WASD 与方向键）、击打 `player_strike`（鼠标左键）、第一技能 `player_skill_1`（鼠标右键）与第二技能 `player_skill_2`（Shift）、瞄准时取消 `player_skill_cancel`（C，只取消非蓄力技能的瞄准，不取消超新星与冰锥的蓄力）；两个技能均为按住显示预览、松开释放；核心外壳只用内置 `ui_cancel`（Esc）退出，外壳隐藏后 Esc 归玩法，正式比赛正常进行阶段用 Esc 暂停/继续（D-172），当前流程未实现返回或退出。
- 渲染呈现：`rendering/rendering_device/vsync/swapchain_image_count` 使用双缓冲，降低窗口拖动时的呈现延迟；未关闭 V-Sync；项目全局 `display/window/stretch` 为 `canvas_items` + `expand`，窗口整体放大时 UI、文字与像素颗粒连续放大，只拉宽/拉高时 UI 与字号大小不变并扩展可见范围，窗口小于基准时等比缩小，最小窗口尺寸仅防止窗口缩不见（D-198；`game_flow` 启动时显式应用同一设置作为兜底）；全窗口 3D 比赛取景以居中最大基准比例视场为构图基准，视场外由 `PitchView` 外围背景地面与环境底色填充（导出 `background_color`，D-199、D-200）；透视球场 3D 画面由 `PitchView` 内部低分辨率 `SubViewport` 渲染并以最近邻铺满 UI（D-194），不改全局渲染器、引擎版本与 `config/features`。
- Autoload：无。
- 第三方插件：无。
- 正式决策：见 [docs/design_decisions.md](docs/design_decisions.md)；草案文档与正式决策冲突时，以正式决策为准。
- 版本管理：当前版本为 `v0.1.0-internal`（2026-12-27，首个内部简易测试版，非正式试玩）；版本号见 `VERSION`，更新记录见 [CHANGELOG.md](CHANGELOG.md)。Git 已初始化；`main` 分支跟踪 `origin`（`git@github.com:BooK-201/MegaStrike.git`）；手工美术工作长期复用 `art/manual-assets`，切换条件与接入规范见 [project_rules.md](project_rules.md) 第 10 节。
- 已知未实现（摘要）：完整比赛状态机与战绩结算、`run` 的战术、`meta` 的战术/重置确认/战绩、AI 战术接入与难度曲线、赛事存档；首版 16 队淘汰赛已实现（D-139），金币、奖金、经验与训练已实现（D-173～D-175、D-179），明细以各模块文档的“未实现/设计态”小节为准，设计态不得视为现状。

## 2. 目录结构（现状）

> 只列路径帮助定位；每个文件的职责与实现细节见对应模块文档的“当前实现”小节与代码本身。

```text
E:\Godot\MegaStrike\
├── AGENTS.md / project_rules.md / project_index.md / project.godot / VERSION / CHANGELOG.md
├── docs\
│   ├── design_decisions.md / game_framework.md / history.md
│   ├── team_design_template.md / team_design_draft.md
│   ├── core.md / flow.md / run.md / meta.md / match.md
│   └── skill_authoring.md（新增技能流程卡：技能逻辑 + 配套 AI，含开工输入模板、请求预算、接口速查、性格贡献向量、耗时压测与热路径优化清单）
├── scenes\
│   ├── core\main.tscn
│   ├── flow\ game_flow.tscn, main_menu.tscn, character_select.tscn, tournament_bracket.tscn, match_prepare.tscn, match_result.tscn, champion_summary.tscn, training_ground.tscn
│   ├── meta\ base.tscn, training.tscn, recruit.tscn, schedule.tscn
│   ├── match\
│   │   ├── pitch.tscn, goal.tscn, ball.tscn, ball_spawn.tscn
│   │   ├── unit.tscn, player.tscn, team_member_row.tscn
│   │   ├── character_table.tres, character_pool_table.tres, skill_table.tres, map_table.tres, map_pool_table.tres, team_table.tres, pitch_view_defaults.tres, pitch_theme_table.tres
│   │   ├── skill_missile.tscn, skill_burst_missile.tscn, skill_hook_projectile.tscn, skill_barrier.tscn, tofu_barrier.tscn
│   │   ├── skill_turret.tscn, skill_turret_projectile.tscn, skill_slime_projectile.tscn, skill_slime_summon.tscn
│   │   ├── pitch_themes\ wood_default.tres, grass_default.tres, ice_default.tres（球场外观主题：木板/草地/冰面）
│   │   ├── maps\ map_standard.tres, map_central_walls.tres, map_barrier_lanes.tres, map_compact_court.tres, map_wide_court.tres, map_custom_1.tres
│   │   └── teams\ team_iron_wall.tres, team_gale.tres, team_blaze.tres, team_allround.tres, team_hammer.tres, team_grey_rats.tres, team_slime.tres, team_circus.tres
│   └── tools\ map_editor.tscn, ai_observation.tscn, skill_lab.tscn, character_pool_editor.tscn, ui_nine_slice_lab.tscn
├── scripts\
│   ├── core\main.gd
│   ├── flow\ game_flow.gd, flow_screen.gd, tournament_bracket.gd, match_result.gd, champion_summary.gd, character_select.gd, match_prepare.gd, map_preview.gd, prepare_drag_avatar.gd, training_ground.gd
│   ├── meta\ base.gd, training.gd, training_drop_area.gd, recruit.gd, schedule.gd, character_preview.gd, character_choice_grid.gd
│   ├── run\ run_state.gd, tournament_state.gd, unit_profile.gd
│   ├── match\
│   │   ├── shaders\ pitch_toon.gdshader, pitch_post_outline.gdshader
│   │   ├── pitch.gd, pitch_view.gd, pitch_view_defaults.gd, pitch_theme.gd, pitch_theme_table.gd, slime_unit_visual.gd, pitch_projection.gd, pitch_draw.gd, pitch_feedback_overlay.gd, pixel_art_texture_rect.gd, ball.gd, ball_like.gd, ball_status.gd, shock_status.gd, ball_spawn.gd, goal.gd
│   │   ├── unit.gd, player.gd, team_hud.gd, team_member_row.gd
│   │   ├── rocket_charge_runtime.gd, jump_runtime.gd, fly_kick_runtime.gd, dash_runtime.gd, rolling_attack_runtime.gd, devour_runtime.gd
│   │   ├── speed_boost_runtime.gd, skill_action_runtime.gd, skill_loadout_runtime.gd
│   │   ├── ai_controller.gd, ai_intent.gd, team_ai.gd, world_view.gd, ai_perf_sampler.gd
│   │   ├── ai\ ai_skill_evaluator.gd, ai_move_policy.gd, ai_kick_policy.gd, 其余四十七个 ai_*_evaluator.gd
│   │   ├── map_preset.gd, map_table.gd, team_preset.gd, team_table.gd, map_terrain.gd, terrain_map.gd
│   │   ├── character_table.gd, character_template.gd, character_pool_table.gd, character_pool.gd, character_pool_entry.gd, map_pool_table.gd, map_pool.gd, map_pool_entry.gd, trait_config.gd, trait_runtime.gd
│   │   ├── skill.gd, skill_table.gd, skill_area.gd, skill_area_visual.gd, skill_shock_pulse.gd, skill_preview.gd, skill_telegraph_visual.gd, skill_punch_visual.gd
│   │   ├── missile_skill.gd, heavy_punch_skill.gd, speed_boost_skill.gd, jump_skill.gd, slime_bounce_skill.gd, barrier_skill.gd, supernova_skill.gd
│   │   ├── burst_missile_skill.gd, hook_skill.gd, volley_skill.gd, flying_kick_skill.gd, rocket_charge_skill.gd, hammer_swing_skill.gd, cloud_hand_skill.gd, sweep_leg_skill.gd, butterfly_dance_skill.gd, laser_skill.gd, lightning_strike_skill.gd, summon_dog_skill.gd, bat_swarm_skill.gd, wind_bomb_skill.gd, star_fall_skill.gd, shock_enchant_skill.gd, rolling_log_skill.gd, tractor_beam_skill.gd, cotton_bomb_skill.gd, gravity_well_skill.gd, ball_chase_dash_skill.gd, reflect_field_skill.gd, blizzard_skill.gd, substitute_skill.gd, devour_skill.gd
│   │   ├── overdrive_skill.gd, deploy_turret_skill.gd, flail_smash_skill.gd, shield_bash_skill.gd
│   │   ├── ice_spike_skill.gd, ice_ring_skill.gd, wind_blade_skill.gd, heal_bomb_skill.gd, ignite_skill.gd, light_blade_skill.gd, slime_launch_skill.gd, slime_summon_profile.gd, balloon_skill.gd, spring_jump_skill.gd, boomerang_ring_skill.gd, rolling_attack_skill.gd, tofu_fortress_skill.gd
│   │   ├── skill_missile.gd, skill_burst_missile.gd, skill_hook_projectile.gd, skill_volley.gd, skill_lightning_strike.gd, skill_bat_swarm.gd, skill_wind_bomb.gd, skill_star_fall.gd, skill_rolling_log.gd, skill_tractor_beam.gd, skill_cotton_bomb.gd, skill_gravity_well.gd, skill_reflect_field.gd, skill_blizzard.gd, skill_substitute_effect.gd, skill_barrier.gd, skill_slime_projectile.gd, tofu_barrier.gd
│   │   ├── skill_turret.gd, skill_turret_projectile.gd, skill_slime_summon.gd, skill_dog_summon.gd, slime_summon_factory.gd
│   │   └── skill_ice_spike.gd, skill_ice_spike_volley.gd, skill_ice_ring.gd, skill_wind_blade.gd, skill_heal_bomb.gd, skill_heal_pulse.gd, skill_ignite.gd, skill_balloon.gd, skill_boomerang_ring.gd, skill_spring_jump_preview.gd, skill_spring_jump_damage_telegraph.gd, skill_spring_jump_impact.gd
│   ├── tools\ map_editor.gd, ai_observation.gd, skill_lab.gd, character_pool_editor.gd, ui_nine_slice_lab.gd
│   └── ui\ pixel_panel_style_box.gd, skill_row.gd, skill_card.gd, skill_info.gd, skill_tooltip_panel.gd
├── assets\match\pitch\wood_default\ ground_wood.png, wall_top.png, wall_side.png, bounce_top.png, bounce_side.png, goal_top.png, goal_side.png, barrier_outline.png, backdrop_wood.png, apron_wood.png（各含 .import）
├── assets\match\pitch\grass_default\ ground_grass.png, wall_top.png, wall_side.png, goal_top.png, goal_side.png, backdrop_grass.png, apron_grass.png（各含 .import）
├── assets\match\pitch\ice_default\ ground_ice.png, wall_top.png, wall_side.png, goal_top.png, goal_side.png, backdrop_ice.png, apron_ice.png（各含 .import）
├── assets\match\wall_black.png (+ .import)
├── assets\ui\skills\festival_balloon.png (+ .import)
├── assets\ui\portraits\juliet.png (+ .import)
├── assets\ui\panels\test_panel.png (+ .import)
├── assets\_source\ui\panels\test_panel.aseprite
├── assets\_source\ui\portraits\juliet.aseprite（`assets\_source\.gdignore`）
└── addons\（暂空，保留 .gitkeep）
```

`meta` 的招募/战术/重置确认/战绩等未实现部分与 `scenes/run/` 尚未创建，按需再建；**设计文档不等于已实现模块**。

新队伍与新角色的轻量填写模板见 [docs/team_design_template.md](docs/team_design_template.md)；按该模板整理的新队伍草案见 [docs/team_design_draft.md](docs/team_design_draft.md)。均不代表已确认设计或已授权实现。

## 3. 构建规范

### 3.1 布局

- 顶层固定 `assets/`、`scenes/`、`scripts/`、`docs/`、`addons/`。
- `scenes/` 与 `scripts/` 内部按**游戏功能**建镜像子目录，两侧同名对应。
- 作者用独立工具统一放在 `scenes/tools/` 与 `scripts/tools/`（镜像目录），不混入游戏模块目录；工具不参与正式流程，便于人工单独打开。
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
6. 新建 `docs/<module>.md`（含“当前实现”小节），在本文件第 5 节路由表登记，并同步目录树与第 1 节摘要行。
7. 跨场景共享的只读数据才建 `.tres`，并在模块文档里注明引用方。

## 5. 模块路由表（已实现）

| 模块 | 入口 | 文档 | 一句话职责 |
| --- | --- | --- | --- |
| core | `scenes/core/main.tscn` | [docs/core.md](docs/core.md) | 框架外壳与挂载点 |
| flow | `scenes/flow/game_flow.tscn`（主场景） | [docs/flow.md](docs/flow.md) | 流程界面切换、基地路由与比赛挂载 |
| run（部分） | `scripts/run/run_state.gd` | [docs/run.md](docs/run.md) | Run 数据、赛事与养成（数据、金币、经验、训练与淘汰招募已实现） |
| meta（基地部分） | `scenes/meta/base.tscn` | [docs/meta.md](docs/meta.md) | 基地入口与训练场/升级/招募/比赛入口（训练场由 flow 直接挂载基础球场；升级页静态界面节点树在 `scenes/meta/training.tscn` 可在编辑器调整（中上角色信息、可拖动旋转的史莱姆正面预览与自适应浮动技能槽、右侧技能详情/强化/技能库）；招募为淘汰队伍三选一；比赛为赛程表/开赛） |
| match（部分） | `scenes/match/pitch.tscn` | [docs/match.md](docs/match.md) | 单场比赛运行时、技能、AI、地图地形、最小透视 3D 可玩链路与透视相机导演 |
| ui（部分） | `scripts/ui/skill_row.gd`、`scripts/ui/skill_card.gd`、`scripts/ui/skill_tooltip_panel.gd` | [flow.md](docs/flow.md) · `8. 赛前准备`；决策 D-209、D-237 | 跨界面只读技能行、共享技能详情卡与数值说明、页面级悬浮详情；另有像素九宫格面板样式辅助 `pixel_panel_style_box.gd` |

### 主题路由（按任务主题查小节）

按任务主题在下表查到小节后直接读该小节，不必从头检索整份文档。小节以标题为准、编号仅供浏览，标题可用 `grep` 命中；较长的节（`3.5.2 技能`、`3.5 球员`、各文档第 0 节）先在节内 `grep` 关键词，再读命中行附近。表里没有的主题，按第 0 节第 3 条的办法定位。

| 任务主题 | 文档与小节 | 代码/数据出处 |
| --- | --- | --- |
| 技能的定义与效果 | [match.md](docs/match.md) · `3.5.2 技能` | `scripts/match/skill.gd` 及同目录 `*_skill.gd`、`scenes/match/skill_table.tres` |
| AI 如何使用技能 | [match.md](docs/match.md) · `7.13`～`7.46` 各小节，按标题定位 | `scripts/match/ai/` |
| 新增技能与配套 AI（作业流程卡） | [skill_authoring.md](docs/skill_authoring.md)（整读短卡：开工输入与任务模板、原型样板、注册清单、性格贡献向量（D-229）、耗时压测与热路径优化、接口速查、验证与文档同步、请求预算） | 卡内第 1 节任务模板、第 2 节样板表、第 3 节注册面、4.4 节、4.10 节接口速查 |
| 技能 AI 耗时安全线与压力测试 | [match.md](docs/match.md) · `7.1.1 AI 性能前置设计（D-171）`、`7.16 AI 观察场` | `scripts/tools/ai_observation.gd`、`scripts/match/ai_perf_sampler.gd` |
| 角色模板与特质 | [match.md](docs/match.md) · `3.3.1 角色模板库`、`7.30 通用角色特质配置与六种效果` | `scripts/match/character_template.gd`、`scripts/match/trait_config.gd`、`scenes/match/character_table.tres` |
| 角色池、稀有度权重与双向编辑 | [match.md](docs/match.md) · `3.3.1 角色模板库` 的角色池条目、`7.34 角色池编辑器`；决策 D-202 | `scripts/match/character_pool_table.gd`、`scripts/match/character_pool.gd`、`scripts/match/character_pool_entry.gd`、`scripts/tools/character_pool_editor.gd`、`scenes/match/character_pool_table.tres` |
| 地图池、标签池与地图池分配 | [match.md](docs/match.md) · `3.10 地图与地形`、`7.35 地图池分配`；决策 D-065、D-216、D-218 | `scripts/match/map_pool_table.gd`、`scripts/match/map_pool.gd`、`scripts/match/map_pool_entry.gd`、`scripts/tools/map_editor.gd`、`scenes/match/map_pool_table.tres` |
| 预设队伍 | [match.md](docs/match.md) · `3.3.3 预设队伍` | `scenes/match/teams/` |
| 球员数值口径 | [run.md](docs/run.md) · `2.2 球员档案`；[match.md](docs/match.md) · `3.5 球员` | `scripts/run/unit_profile.gd`、`scripts/match/unit.gd` |
| 失衡、硬直 | [match.md](docs/match.md) · `3.5 球员` | — |
| 经验与升级 | [match.md](docs/match.md) · `3.5.3 经验与升级` | — |
| 地图与地形 | [match.md](docs/match.md) · `3.10 地图与地形` | `scripts/match/pitch.gd` |
| 球与球物理 | [match.md](docs/match.md) · `3.4 球与球重生点`、`6. 球物理` | — |
| 球门、开球、进球与计分 | [match.md](docs/match.md) · `3.6 球门`、`3.8 开球与倒计时`、`8. 得分与重置` | — |
| 比赛状态、暂停、结束与结算 | [match.md](docs/match.md) · `4. 比赛状态`、`9. 结束与结算` | — |
| 玩家输入 | [match.md](docs/match.md) · `5.2 输入（玩家，已实现）` | — |
| HUD 与界面层 | [match.md](docs/match.md) · `3.7 计分板与 UI 层`、`10. HUD 与反馈` | — |
| 赛前准备、选队与淘汰赛 | [flow.md](docs/flow.md) · `6.`～`9.` 各小节；流程总览看 `0. 当前实现` | `scripts/flow/game_flow.gd`、`scripts/flow/match_prepare.gd` |
| 金币、开局池抽取、淘汰招募、训练与结算 | [run.md](docs/run.md) · `0. 当前实现（部分）`、`3.1 新 Run`、`4. 招募`、`5. 训练`、`7. 比赛结算`；决策 D-208、D-221、D-222 | `scripts/run/run_state.gd`、`scripts/run/tournament_state.gd` |
| 冠军总结页、失败重新挑战、技能详情浮窗 | [flow.md](docs/flow.md) · `0. 当前实现`；决策 D-222、D-223、D-237 | `scripts/flow/champion_summary.gd`、`scripts/flow/match_result.gd`、`scripts/ui/skill_tooltip_panel.gd`、`scripts/ui/skill_card.gd`、`scripts/ui/skill_info.gd` |
| 基地界面 | [meta.md](docs/meta.md) · `0. 当前实现`、`2. 信息架构`、`4. 交互规则`；[flow.md](docs/flow.md) · `0. 当前实现`（训练场） | `scripts/meta/`、`scripts/flow/training_ground.gd`、`scripts/flow/game_flow.gd`、`scripts/match/pitch.gd` |
| 框架外壳与挂载点 | [core.md](docs/core.md) · `5. 玩法模块接入` | — |
| 作者工具（技能试验场、AI 观察场、角色池编辑器、地图编辑器） | [match.md](docs/match.md) · `7.16 AI 观察场`、`7.25 技能试验场`、`7.34 角色池编辑器`、`7.35 地图池分配` | `scripts/tools/skill_lab.gd`、`scripts/tools/ai_observation.gd`、`scripts/tools/character_pool_editor.gd`、`scripts/tools/map_editor.gd` |
| 透视 3D 投影基础、共享反馈、表现迁移、相机导演与像素化输出（最小链路、透视导演、共享反馈、技能简单几何占位与像素化输出已实现，其余设计态） | [match.md](docs/match.md) · `14. 透视 3D 表现迁移（最小链路、相机导演与共享投影反馈已实现，其余设计态）`、`14.4 透视镜头表现参数`；[flow.md](docs/flow.md) · `10. 透视 3D 准备与转场适配（相机导演与流程适配已实现，其余设计态）` | `scripts/match/pitch_view.gd`、`scripts/match/slime_unit_visual.gd`、`scripts/match/pitch_projection.gd`、`scripts/match/pitch_draw.gd`、`scripts/match/pitch_feedback_overlay.gd`、`scripts/match/pitch.gd`、`scripts/flow/map_preview.gd`、`scripts/flow/game_flow.gd` |
| 球场外观主题、木板贴图与静态屏障外轮廓 | [match.md](docs/match.md) · `14.5 球场外观主题与静态屏障外轮廓（已实现，用户授权）` | `scripts/match/pitch_theme.gd`、`scripts/match/pitch_theme_table.gd`、`scripts/match/shaders/pitch_toon.gdshader`、`scripts/match/shaders/pitch_post_outline.gdshader`、`scenes/match/pitch_theme_table.tres`、`scenes/match/pitch_themes/wood_default.tres`、`assets/match/pitch/wood_default/` |
| 手工美术资产、模型/动画/图标/UI 替换与美术分支 | [project_rules.md](project_rules.md) · `10. 版本管理与美术接入` | `assets/`、`scripts/match/pitch_view.gd`、`scripts/match/pixel_art_texture_rect.gd`、`scripts/ui/pixel_panel_style_box.gd`、`scripts/tools/ui_nine_slice_lab.gd`、各 UI 脚本 |
| 新队伍与新角色设计稿 | 先读 [team_design_template.md](docs/team_design_template.md)，再查本表“技能的定义与效果”“角色模板与特质”“球员数值口径”三行 | — |
| 机制依据与改动原因 | [design_decisions.md](docs/design_decisions.md) · 决策表，按决策编号查 | — |

## 6. 设计态模块（未建，勿当现状）

以下模块只在文档中定义，没有完整目录、场景或 Autoload。实现前必须先读正式决策与设计文档，并得到用户明确授权。`match`、`run` 与 `meta` 已部分实现，只登记在第 5 节；未实现部分仍按设计态处理。

- `ui`：完整共享主题仍未建；已按复用需求建立 `scripts/ui/pixel_panel_style_box.gd`（像素九宫格面板样式辅助）、`scripts/ui/skill_row.gd`（只读技能行）、`scripts/ui/skill_card.gd`（共享技能详情卡）、`scripts/ui/skill_info.gd`（技能关键数值与强化预告计算）与 `scripts/ui/skill_tooltip_panel.gd`（页面级技能悬浮详情），均登记在第 5 节。

跨模块的总规则、数据流与待确认决策见 [docs/game_framework.md](docs/game_framework.md)；正式机制见 [docs/design_decisions.md](docs/design_decisions.md)。

## 7. 文档维护规则

- **小风险改动 → 自动更新文档**：文件增删/移动后的路径、新增 `@export` 参数、节点改名、措辞修正、补全引用关系。改对应 `docs/<模块>.md` 的小节与本文件的目录树/路由表/摘要行，**不顺手改代码**。
- **小改动快速通道**：已授权的单场景/单资源视觉改动，只更新本文件的摘要/目录树/路由表与对应 `docs/<模块>.md` 的“当前实现”；其他文档的阶段状态文案留到阶段切换时批量同步。范围与例外见 [project_rules.md](project_rules.md) 第 8 节。
- **大风险改动 → 先确认再写文档**：模块拆分/合并/改名、新增或删除功能子目录、新增 Autoload、改变跨模块依赖方向、改动“参数 vs `.tres`”归属结论、牵涉玩法/视觉/手感数值的改动。
- **同步按窄读**：用 `grep` 定位旧状态短语，只读命中行附近并局部修改；不为同步整读模块文档或跨模块通读。
- **现状分两层维护**：本文件第 1 节只维护全局事实与每个模块一句话摘要 + 链接；**各模块的已实现明细只在 `docs/<模块>.md` 的“当前实现”小节（第 0 节）维护**。新增/删除实现时同步模块文档“当前实现”与本文件第 1 节摘要行，不把明细抄回索引；其他文档不复述。
- **长条目拆短行**：状态与接口条目按实体/参数拆分，避免单行数百字；便于 `grep` 与局部 `edit`。
- **不记录可调参数的具体数值**：只写名字、作用与所在节点，不写默认值或调参值；结构性常量（碰撞层、视口基准尺寸、数据格式等）可以保留。
- 文档按模块拆分，较长文档开头有小节目录；新增文档要能让 `grep` 直接定位小节。
- **主题路由同步**：第 5 节主题路由引用的小节新增、改名或删除时同步改表；出现常查的新主题时补一行，不把整份目录抄进表里。
- 每次更新在回复中列出改动的文件与小节。

## 8. 跨模块注意事项

- **默认不写代码**：`meta` 已有基地界面，`run` 已有数据、金币与训练部分，`core`、`flow`、`match` 已有部分实现（摘要见第 1 节）。新增任何实现需用户当轮明确授权，不要因为“先搭个空场景”就创建目录、Autoload 或输入映射。
- **草案不是实施依据**：`docs/game_framework.md` 与 `run/meta/match` 都是草案；实施时机制有变，以 [docs/design_decisions.md](docs/design_decisions.md) 的正式决策为准。正式版未覆盖的机制仍是未决项。
- **方向已确认，细则未定**：肉鸽弹球足球、教练兼守门员、养成循环已确认；逻辑与物理固定 2D 平面、画面迁移透视 3D（不采用正交）、地图 3D 与角色长期美术路线、2D UI/关键地面提示/调试覆盖层可保留、3D 表现只读逻辑状态已由 D-180～D-184 确认；比赛形式、操控范围、Run 终止条件、透视镜头的跟随平滑、剩余候选取景/转场参数与正式美术介入时间仍是待定项（初始透视相机与映射参数已由 D-185 确认并由 `Pitch` 导出持有；既有镜头节奏按现有导出语义映射为透视导演状态已落地，D-186；此前按用户直接要求调整相机俯角、球场自动取景与角色视觉高度，见 [docs/match.md](docs/match.md) 第 0 节），先读 [docs/game_framework.md](docs/game_framework.md) 第 16 节。
- **不要让设计文档变成现状**：`docs/meta.md` 仅基地入口与子界面已实现（第 0 节），其余为设计态；`run.md`、`match.md` 中已实现的小节以“已实现”标注，其余仍是设计态。现状摘要以本文件第 1 节为准，已实现明细以对应 `docs/<模块>.md` 的“当前实现”小节为准；两者冲突时停下核对。
- **数据归属**：Run 级数据（金币/阵容/战术/战绩）归 `run`；比赛瞬时数据归 `match`；Hub 本地 UI 状态归 `meta`。任何实现都必须保持这个边界。
- **比赛结算只一次**：奖励、战绩、场次只能由 `run` 的结算接口写入一次；UI 不重复结算。
- **无 Autoload/事件总线/存档**：目前没有；是否需要、何时加，要在实现前确认并登记。
- **空目录**：`addons/` 仍为空并保留 `.gitkeep`；新增空目录同理。
- **框架来源**：只参考 `E:\Godot\Dash` 与 `E:\Godot\Mist` 的工程结构与协作方式，没有继承它们的玩法、场景、脚本或数值。
- **验证方式**：静态核对优先；headless 只做只读验证（`--import`、场景 smoke load、`--check-only`），执行前说明、设固定硬超时、超时即杀且不自动重试。同类验证合并执行：一次 `--import` + 一次场景 smoke 覆盖被引用的脚本；`--check-only` 只给新增或大改脚本，不重复跑。仍禁止自写 headless 测试脚本；headless 通过只代表加载与脚本检查通过。不做窗口验证：除用户当轮明确要求外，不弹窗运行项目或打开编辑器做验证。
