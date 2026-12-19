# match — 比赛（草案 v0.1-draft）

> **状态**：设计态为主。已实现部分的范围摘要见 [project_index.md](../project_index.md) 第 1 节；**本模块已实现明细的唯一来源是本文第 0 节“当前实现”**，其余已实现小节（3.1.1～3.9、3.10、7.11～7.19、9.1）补充接口与实现细节。完整比赛状态、AI 战术接入、难度曲线与结算仍未实现。
> **效力**：本文是草案；机制以 [docs/design_decisions.md](design_decisions.md) 的 `CONFIRMED` 决策为准，冲突时正式版优先。
> 本文描述比赛行为、物理与 AI 规则；3.1.1～3.9、3.10、7.11、7.12、7.13、7.14、7.15、7.16、7.17、7.18、7.19 与 9.1 之外仍是设计态，实现需用户明确授权。
> 上位文档：[docs/game_framework.md](game_framework.md)；数据接口见 [docs/run.md](run.md)。

## 目录

- [0. 当前实现（match 现状明细）](#0-当前实现match-现状明细)
- [1. 职责](#1-职责)
- [2. 比赛结构](#2-比赛结构)
- [3. 场地与实体](#3-场地与实体)
- [4. 比赛状态](#4-比赛状态)
- [5. 操控](#5-操控)
- [6. 球物理](#6-球物理)
- [7. AI 行为](#7-ai-行为)
- [8. 得分与重置](#8-得分与重置)
- [9. 结束与结算](#9-结束与结算)
- [10. HUD 与反馈](#10-hud-与反馈)
- [11. 边界与异常](#11-边界与异常)
- [12. 验收](#12-验收)
- [13. 待定](#13-待定)

## 0. 当前实现（match 现状明细）

> 原索引第 1 节的 `match` 明细迁入本节；新增/删除 `match` 实现时同步本节与索引第 1 节对应摘要行，不把明细抄回索引。本节只写已存在的内容，其余仍是设计态。

- 基础球场 `scenes/match/pitch.tscn`：以世界原点为中心、居中的 `Camera2D`、`CanvasLayer` 计分板、左侧我方成员列表与屏幕中央开球倒计时、进球后回位、任一方先到 3 分时结束并发出 `match_finished`；场地尺寸、外围墙、球门与重生点由当前地图预设决定。
- `match` 开球倒计时：每场开场与进球回位完成后，屏幕中央显示 3→2→1（`UILayer/Countdown`，白色大字加黑色描边）；倒计时结束前球与角色冻结、玩家不能移动；每档时长由 `Pitch.countdown_step` 控制。
- `match` 开场镜头：仅每场开场倒计时期间，`Camera2D.zoom` 由 `Pitch.intro_zoom_start` 平滑过渡到正常取景（由远到近）；进球后的开球不触发。
- `match` 进球演出：球门每次被球击中触发镜头震动；击破球门的那一下球不反弹，球门暂时关闭碰撞、不再阻挡球；随后进入 1.5 秒逐渐变慢的慢动作，期间球与场内所有物体按缩放时间继续运动、镜头推近被击破球门；慢动作不影响计时，结束后在复位阶段同时完成球与角色回位和镜头回位，再进入开球倒计时；终局进球按先到 3 分规则直接结束。
- `match` 双方重生点：我方 3 个槽位按 `RunState.lineup`（门将固定为玩家、前锋上/前锋下可留空）在对应重生点生成队员，空前锋位不生成；敌方 3 个（与我方镜像、按本场预设队伍的角色顺序每个重生点生成 1 名单位）；单位在运行时由重生点生成，敌方用红色占位区分；地图配置了手动角色重生点格时，左半场填入我方槽位、右半场填入敌方槽位，不足的槽位回退默认位置。
- 球 `scenes/match/ball.tscn`：纯白圆形（尺寸见 D-035），移动时带渐细渐淡的白色拖尾（D-093）、固定减速、撞墙/球门完全反弹、撞弹力墙反射后按 `bounce_wall_speed_bonus` 固定加速、`redirect()`/`respawn()`。
- 球重生点 `scenes/match/ball_spawn.tscn`：默认位于球场正中心，图案与球一致；运行时生成球并作为球的重生点；地图有手动球重生点格时改为每次开球随机选一个。
- 球员模板 `scenes/match/unit.tscn`：20×20 圆形、八方向移动、攻击力与击球初速成正比（基准见 D-029；普通击打初速另有不关联跑速的绝对球速下限，见 D-092）、体型倍率（见 D-035）与按体型换算的攻击范围（已绘制）、攻击范围与球重合时击打踢球（攻击时闪白并按冷却时长渐变恢复，见 D-037）、击打冷却、生命值（基础值见 D-022）与头顶血条（我方队员蓝、敌方红、玩家绿）。
- `match` 生命恢复与失衡（D-066）：受击后一段时间没有再次扣血时缓慢恢复生命值；生命值降到 0 时进入失衡，角色仍可正常比赛，但受到攻击时击退距离按倍率增大（包括使生命值归零的那一次）；失衡期间持续一段时间不受攻击则退出失衡并快速恢复生命值；生命值下限为 0。进球后角色开始回位时恢复满血并清除失衡与恢复计时，不等到开球倒计时结束（D-067）。
- 玩家 `scenes/match/player.tscn`：继承 `Unit`，WASD/方向键移动、鼠标左键朝鼠标方向击打，头顶血条为绿色。
- `match` 经验与升级（D-070、D-071）：比赛中我方球员普通击打命中球加 1 经验（技能命中球不加经验），球击中球门时最后攻击球的我方球员加 10 经验，我方进球得分时 Run 队伍全体成员加 20 经验；玩家与队友初始 1 级、0 经验，1→2 级需 100 经验，之后每级所需经验比上一级多 50；经验与等级保存在 `UnitProfile` 并跨比赛保留，升级不改变球员数值；左侧成员列表显示等级，赛前详情在我方球员名字下方显示等级、经验条与当前经验数值，敌方只显示等级；比赛结束后的结算界面显示本场每名队员获得的经验、升级前后等级与当前经验进度。
- `match` 技能系统：每个角色两个技能栏位；技能定义独立存于 `scenes/match/skill_table.tres`，角色模板按 id 引用、生成球员时解析；已实现飞弹、重拳、加速、跳跃、屏障、超新星、爆裂飞弹、钩子、连射、飞踢、火箭冲撞、重锤挥击、过载加速、召唤炮台、摆锤击、盾击十六个技能；重攻击命中敌方角色会造成伤害并击退（重攻击与轻攻击的定义、词条见 3.5.2，D-106）；队友不会被技能命中，队友与跳跃空中角色不受新技能影响；击退期间无法行动但仍可被攻击，跳跃空中不受攻击且可普通击打；加速在效果结束后开始冷却；跳跃可越过墙体，落点卡墙时沿跳跃方向调整到最近的可站立位置；飞弹撞墙消失；重拳范围显示半透明纯色覆盖；加速生效期间显示体型外占位环，跳跃空中显示起点轨迹与落点圈。超新星站定蓄力、范围随蓄力增长、松开立刻爆炸；爆裂飞弹命中墙/角色/球时在命中点爆炸；钩子是逐渐减速、撞墙停止的椭圆投射物并把目标拉向施放者；连射朝固定方向连发 6 枚小飞弹；飞踢冲刺并对碰到的球与敌方角色各攻击一次（D-062）。玩家按住技能键时显示该技能的半透明预览，冷却或持续生效中预览为灰色、就绪后恢复彩色，松开时释放，所有技能都有预览，超新星预览随蓄力扩大；AI 蓄力超新星时也显示当前与最大爆炸范围。所有角色均已装备两个技能：Alex 为飞弹+重拳，Ben 为重拳+加速，Chris 为加速+跳跃，David 为屏障+钩子，Emma 为超新星+连射，Frank 为爆裂飞弹+超新星，Grace 为钩子+飞踢，Henry 为连射+屏障，Ivy 为飞踢+飞弹，Jack 为爆裂飞弹+跳跃，原十个技能每个都恰好被两名角色引用（D-064）；重锤队：莱因哈特为火箭冲撞+重锤挥击，托比昂为过载加速+召唤炮台，布丽吉塔为摆锤击+盾击（D-079）；AI 已接入全部十六个技能；技能冷却不随开球/进球重置；调试显示开启时可用 Alt+滚轮循环切换玩家第一技能栏。
- `match` 左侧我方成员列表：`UILayer/TeamList` 自上而下显示玩家与准备阶段队友；每行左侧纯色方形头像占位，右侧上方名字与等级、下方血条，随单位生命值、等级与经验刷新；三行血条宽度为原来的一半，玩家行血条右侧有两个方形技能图标，按技能底色与名字首字占位，冷却时中央显示向上取整的整数倒计时，冷却结束隐藏数字。
- `match` 重锤队与新增技能：火箭冲撞具备前摇、短暂逐渐加速、锁向冲锋、撞墙停止、主动停止与惯性减速，冲撞期间不受击退；只有全速阶段会在前方体型相关的矩形范围内撞住首个敌人并顶着其随行，目标撞墙时受到伤害并结束冲撞，带人与不带人撞墙都触发镜头震动（D-079、D-081、D-082）；顶着目标主动提前停止时不造成伤害，改为解除顶撞并沿冲撞方向以冲撞速度击退目标（D-097）；重锤挥击为前摇后扇形重攻击；摆锤击在前方固定距离生成圆形重攻击且击退方向为指定方向，另有连接角色与圆形的细长条，长条为轻攻击、低伤害，目标有生命值时不击退、没有生命值（含打到 0）时击退（D-106），同时命中圆形与长条时只按圆形结算一次（D-079、D-085）；过载加速按技能栏位独立积攒热量，加速期间持续消耗热量，耗尽后恢复正常并冷却，并在血条下方显示热量（D-079、D-080）；召唤炮台在限定距离内放置可攻击、生命随时间衰减、部署后先启动再转向目标发射慢速轻攻击射弹的炮台（D-079、D-084）；射弹在目标有生命值时只伤不击退，目标没有生命值（含打到 0）时击退（D-106）；盾击生成紧贴并跟随自身的挡球屏障后短距离突进（D-079）。六技能均接入玩家按住预览与 AI 决策。
- `match` 蓄力与前摇范围提示：超新星蓄力以及重拳、重锤挥击、摆锤击、火箭冲撞前摇期间显示可视范围，绘制在角色之下；我方蓝色、敌方红色，敌方填充与描边的不透明度略高，透明度按 D-083 减半；火箭冲撞预警区为覆盖整条可通行路径的矩形（D-082、D-083）。
- `match` 技能跟随、火箭冲撞 AI 与近战释放（D-094、D-095、D-097、D-098）：火箭冲撞 AI 起手先预判敌方移动寻找可撞到人的方向；冲撞中同样按目标移动预判判断能否继续撞人；没有任何可撞目标时才保留朝移动目标接近的位移用法。重拳、重锤挥击、摆锤击的前摇范围提示及命中高亮是施放者子节点，始终跟随施放者当前位置；实际命中按结算时的施放者位置计算。火箭冲撞不影响无位移词条的近战技能释放，近战且带位移词条的技能在冲撞期间不能释放（D-097、D-098）。
- 角色模板库 `scenes/match/character_table.tres`：`CharacterTable` 持有 `CharacterTemplate` 行，记录角色 `id`/`name`/`tag` 与可调数值；已实现按 `id` 查表与校验，已被选角界面与敌方重生点引用；当前含 Alex、Ben、Chris、David、Emma、Frank、Grace、Henry、Ivy、Jack、莱因哈特、托比昂、布丽吉塔 13 名角色。
- 球门 `scenes/match/goal.tscn`：左右各一，宽度 1 格，直接占据外围墙环的开口格并紧贴场地内侧边界；纵向长度、上下偏移与最大生命值由当前地图预设的 `goal_length_cells`、`goal_offset_cells`、`goal_health` 决定；球门矩形中央绘制当前生命值数字，命中与开球重置时刷新；生命值归零触发得分。
- `match` 地图预设：`MapPreset`（`scripts/match/map_preset.gd`）自带 `width_cells`、`height_cells`、`tags`、球门长度 `goal_length_cells`、球门上下偏移 `goal_offset_cells`、球门血量 `goal_health`，三种材质（墙/屏障/弹力墙）各自的方块格、四向斜面格、圆柱格与四向圆角墙格，以及手动球重生点格与角色重生点格；`tags` 用于组成地图池，一张地图可填多个；共享 `scenes/match/map_table.tres` 与 `scenes/match/maps/` 下的独立预设（含标准球场、中央石墙、屏障走廊、紧凑球场、开阔球场与弹力球场）。每张地图的尺寸、球门参数与障碍布局一起定义，不做尺寸与布局的排列组合。
- `match` 预设队伍：`TeamPreset`（`scripts/match/team_preset.gd`）按敌方重生点槽位顺序记录角色 id；共享 `scenes/match/team_table.tres` 与 `scenes/match/teams/` 下的预设队伍（铁壁队、疾风队、烈焰队、全能队、重锤队；重锤队为门将布丽吉塔、前锋莱因哈特与托比昂）。每场准备前由 `flow` 用 Run 的独立对手队伍随机流抽取一支，开赛时交给球场按预设队伍生成敌方 3 名单位；准备界面显示对手队伍名与成员。
- 作者工具（独立运行，不参与比赛加载）：地图编辑器 `scenes/tools/map_editor.tscn`（`scripts/tools/map_editor.gd`）与 AI 观察场 `scenes/tools/ai_observation.tscn`（`scripts/tools/ai_observation.gd`）；两者统一放在 `tools` 目录，便于直接打开。
- `match` 地图编辑工具（作者用）：`scenes/tools/map_editor.tscn`（`scripts/tools/map_editor.gd`）单独运行后从地图表选择地图，在“类型”行下方选形状（方块/斜面/圆柱/圆角），选中斜面或圆角后用滚轮切换方向；另有擦除、球重生点与角色重生点工具，角色重生点显示每方独立的槽位编号（1 为门将，我方 1 为玩家），保存时每方只保留前 3 个。鼠标所在格及镜像格显示当前笔刷的半透明预览。地图信息行可编辑 ID、名称；标签按钮打开窗口逐个添加/删除多个标签；“球门”行可修改球门长度（格）、上下偏移（格，正向下）与血量，偏移范围随高度和长度限制并同步在左右边界格绘制球门本体与血量数字；提供新增地图（写入 `scenes/match/maps/` 并追加到地图表）与删除地图（从地图表和磁盘移除，至少保留一张）。默认开启中心对称镜像，绘制与擦除同步作用于绕地图中心旋转 180° 的对应格，斜面与圆角朝向随之翻转；修改尺寸时以左半边为准重建镜像；保存写回所选地图的 `.tres`。工具不参与比赛加载。
- `match` 地形层：`MapTerrain` 运行时按预设尺寸生成外围墙环、内部墙、斜面、圆角墙、圆柱、屏障与弹力墙的可见形状和碰撞；墙类（方块/斜面/圆角/圆柱）在碰撞层 1 同时阻挡球员与球，屏障的所有形状在碰撞层 4 只阻挡球，弹力墙同时位于碰撞层 1 与 4 并阻挡球员与球；球碰撞掩码为 9。屏障为半透明占位色、墙为黑色、弹力墙为粉色；方块为整格、斜面为三角形、圆角墙为四分之一圆、圆柱为圆形，均只生成对应形状的碰撞；球撞弹力墙后反射并按固定值加速。`Pitch` 会同步重算内部场地与球门，并按地图手动重生点重建球与六个角色重生点位置（缺少时回退默认），同时清空/隐藏场景里的旧固定外墙层；`Pitch.configure_map()` 接收当前预设，直接打开球场时使用调试默认地图。
- `match` 地图选图：每场进入准备阶段前，`flow` 按 `RunState.map_pool_tag` 从 `MapTable.get_maps_by_tag()` 过滤地图池（空标签退回全部地图），再通过独立地图随机流抽取；准备界面显示地图名称与略缩图，开始比赛时把同一预设交给球场。
- `match` 地形寻路与踢球：`TerrainMap` 按当前预设尺寸提供球员可走层与球可通层查询；AI 用 `AStarGrid2D` 绕墙类与弹力墙障碍寻路，含墙类或弹力墙斜面/圆角/圆柱的地图使用细分导航网格，踢球候选按含斜面/圆角/圆柱几何的球路线过滤，拦截预测按内部墙/屏障/弹力墙近似并处理斜面边与圆柱法线。
- 当前没有完整比赛状态机（`KICKOFF`/`PLAYING`/`GOAL`）与完整结算数据；结算界面已显示本场经验与升级，但比分、胜负、金币与战绩仍未展示或写回。
- 球员已具备生命值、头顶血条、成员列表血条与生命恢复/失衡规则；生命值归零按 D-066 进入失衡且不触发离场或结算，目前仍无球员离场机制。
- 玩家已可直接操控；队友与敌方由重生点生成并由 AI 控制；球与球员按 D-030 不做实体碰撞，触球只靠攻击范围内的击打。
- 队伍已进入比赛：球场按 `RunState.lineup` 的 3 个位置生成我方队员（玩家固定在门将位并由键鼠操控，空前锋位不生成）与 3 名本场预设队伍的敌方单位。
- `match` 基础 AI 已实现：非玩家单位按重生点槽位挂接门将/前锋职责；`AiController` 读取 `WorldView` 输出 `AiIntent`，`Pitch` 施加意图并管理冻结/重置生命周期（见 `docs/match.md` 7.11）。
- AI 行为：`TeamAI` 在各队前锋中选择主追球者；主追球者预测球路并追球，副前锋按前插接应、抢二点/抢点、回收保护三种职责选位，门将按球距与威胁动态选择前压或回收，并封住球门到球的连线、预判射门退到门线拦截点；短距离可接到的球会优先主动接球，球在身后滚向球门时赶在越线前能触到就先接，来不及才退到门线封堵；球远离球门时在防守边界保持稳定，目标按距离比例平滑接近。
- AI 反应：球被踢中时记录球事件与踢球者；各队 AI 按自己的反应延迟加确定性错开量响应新球路，反应期间沿用上一帧移动方向且不重新选位或击打；踢球者本人不进入反应延迟。
- AI 踢球方向：进入攻击范围后按局面在射门、传球、边路空当（解围/推进）与强突（朝对手所在方向推进/射门，利用对方冷却或失误）间评分选择；射门评分随靠近对方球门而提高，前锋更倾向在门前起脚；守门员不选择射门候选，但其传球/解围方向可直指对方球门（D-039），且出球时优先考虑线路与落点安全度，在上下侧向、斜向与回撤方向中选择出口，任何 AI 不选择直指本方球门的方向（D-038、D-039、`docs/match.md` 7.11）。
- AI 出脚时机与触球质量：球进入攻击范围后 AI 会短暂等待舒适击球点，再按球路稳定度、球速与球在范围中的位置计算触球质量；质量低时方向误差变大、击球力量降低，球刚反弹或被踢后稳定度恢复需要时间；玩家不经过此层。
- AI 调试：`Pitch.ai_debug_enabled` 默认关闭；运行中按 O 键切换，打开时在左下角显示玩家当前两个技能，以及各 AI 的职责、状态、主追球者、目标点与技能栏位可用性；装备技能的 AI 行下方显示按技能拼接的当前技能判断；调试开启时 Alt+鼠标滚轮循环切换玩家第一技能栏（不新增输入映射）。
- AI 技能接口（S0）：`AiIntent` 可携带技能栏位、方向、蓄力释放标记与主动停止冲锋标记，`WorldView` 单位快照含技能栏位（id/名称/冷却/生效中/蓄力中/已蓄力时间/热量）、行动锁定、跳跃空中、火箭冲撞状态、炮台数量与技能定义，`Pitch` 统一经 `Unit.try_use_skill()` 施加，蓄力技能经 `Unit.release_skill_hold()` 松开，并在尝试后清空意图；S0 接口本身不含技能策略；AI 调试显示各技能栏位是否就绪或不可用原因（见 `docs/match.md` 7.13）。
- AI 技能目的与择优（D-103）：十六个技能统一按目的与收益决策——击球必须形成射门、有效向前推进或危险区解围；对敌按伤害、打失衡、争抢干扰、保护球门、压制防线、追击眩晕等收益评分（不再要求目标贴近球，也不因球在攻击范围而禁止全部技能）；各技能在同一帧提交候选，与普通击打、让队友击球一起比较后只执行一项（见 `docs/match.md` 7.21）。
- AI 性格与决策温度（D-104）：角色模板/个体快照带好斗、表现欲、团队意识、冷静四轴；性格按目的调整收益权重，冷静与压力/关键局面决定温度，用确定性 Gumbel 键在合格候选中按温度抽样，同一采样时期保持候选稳定；技能目的有短暂连续性加成，刚受伤后短时间更偏向攻击性目的；不改变角色数值、技能判定或玩家输入（见 `docs/match.md` 7.22）。
- AI 技能决策日志：装备技能的 AI 的当前判断与事件（按技能分别去重，成功释放或未发原因分类变化时记录，含目的、原始收益、权重后收益、温度、阈值与原因）由各技能评估器提交、`AiController` 记录、`Pitch` 收集并保留最近若干条；`Pitch.get_ai_skill_observation_lines()` 与 `get_ai_skill_events()` 供观察场读取（见 `docs/match.md` 7.15）。
- AI 观察场（作者工具）：`scenes/tools/ai_observation.tscn` 单独运行，默认标准球场；可在“对局配置”浮层的地图下拉中选定地图表中的任意地图（“应用并重开”按新地图与新阵容重建，重开沿用当前地图）；我方与对手各 3 个槽位可从角色模板表换人（允许重复），对手可套用预设队伍后再逐槽修改；全部由 AI 控制；右上角暂停/继续、单步、调速与重开，右侧实时技能判断，底部最近技能决策日志与对局配置浮层；提供“隐藏 UI”开关，隐藏观察界面与球场 HUD 后保留“显示 UI”按钮恢复；打开期间按窗口等比缩放画面与界面（保持宽高比，多余区域留空）；不参与 `flow`/`run`（见 `docs/match.md` 7.16）。
- AI 难度（P3，仅敌方）：`Pitch.ai_enemy_reaction_time`、`ai_enemy_prediction_error`、`ai_enemy_aim_error_radians`、`ai_enemy_stat_scale` 已接入；默认中性，我方 AI 队友不随难度变弱。
- AI 当前仍缺：战术接入（P4）、难度曲线（与 Run 场次挂钩）与自动批量对战评估/统计（当前只有手动观察场）；球路预测按网格近似内部墙/屏障反弹，忽略球门击破与球门开口，实际效果待试玩调参。
- 球场由 `flow` 在比赛阶段挂到 `Main.World`；球、双方球员、球门、计分板与成员列表随球场一起加载。

## 1. 职责

`match` 负责单场比赛的完整运行时：

- 球场、球门、墙、球、球员的生成与销毁。
- 球物理与球员击打。
- 玩家守门员输入、AI 队友与对手。
- 计时、比分、开球、进球、结束。
- 比赛 HUD、结果面板。
- 把结果提交给 `run` 结算，然后返回 Hub。

`match` 不负责：

- 招募、训练、战术编辑（它只读取战术）。
- 金币/战绩的永久存储（由 `run` 负责）。
- Hub 布局、跨 Run 进度。
- 存档系统（首版不做）。

## 2. 比赛结构

### 2.1 单场流程

```
进入比赛（flow 的比赛准备）
  → 读取阵容与战术            【设计态】
  → 生成双方球员/球/球门      【当前生成球与双方球员；球门为场景预置】
  → KICKOFF（站位、倒计时）    【当前开场冻结后倒计时；进球演出后进入倒计时】
  → PLAYING（计时、碰撞、进球）【当前无计时的比赛进行】
  → GOAL（反馈、等待重置）→ KICKOFF  【当前破门后慢动作、镜头推近与复位，再倒计时】
  → 时间结束 / 胜负条件        【当前为任一方先到 3 分】
  → ENDED（结果面板）          【当前由 flow 的结算界面显示本场经验与升级；比分/胜负与金币仍未展示】
  → 提交结算                   【设计态；run 未实现】
  → 返回 Hub                   【当前返回下一场准备】
```

### 2.2 双方

- 主队：玩家所在队伍；赛前准备阶段可把四名随机队友拖到两个前锋位（D-068、D-089），玩家本人固定为门将由玩家操控，已分配前锋由 AI 控制，空前锋位不生成单位。
- 客队：AI 队伍；门将和外场均由 AI 控制。
- 我方两个前锋位由赛前拖动队员决定，玩家固定门将；比赛内首版不做换人。
- 队名、比分、计时在 HUD 上始终可读。

## 3. 场地与实体

### 3.1 场地【基线提案】

- 2D 俯视封闭球场，矩形/圆角矩形。
- 四周有墙，球不出界；两端各一个球门。
- 球门有宽度限制，门柱可反弹；球门后方有停止区域。
- 场地尺寸服务于“几秒内能从一端跑到另一端”的节奏，不按真实球场比例。
- 观众、看台、广告牌属于表现层，不参与碰撞。
- 基础球场的已实现部分见 3.1.1；球门与其余场地规则仍是提案。

### 3.1.1 基础球场（已实现）

- 入口：`scenes/match/pitch.tscn`；根节点 `Pitch`（`Node2D`），其局部原点即球场正中心，对应当前世界坐标 `(0, 0)`。
- 相机：`Camera2D` 位于原点，`anchor_mode` 为居中模式，使球场正中心显示在窗口正中；开场倒计时期间的镜头缩放见 3.8；进球命中与破门的镜头反馈见 3.9。
- 墙体：`Walls`（`TileMapLayer`），使用 `assets/match/wall_black.png`（32×32 纯黑图块）与内联 `TileSet`；`Walls` 偏移半个格子，使墙环围出的空白区域关于原点上下、左右轴对称。
- 空白区域：横向 15 格、纵向 9 格，即 480×288 像素；墙环外框为 17×11 格，即 544×352 像素。
- 墙体为单圈边界；左右墙中间各挖开 5 格，作为球门开口。
- 墙体有碰撞：`TileSet` 启用物理层，每个墙格带矩形碰撞多边形；球与球员可据此碰撞。
- 左右球门直接占据开口所在的边界格，紧贴场地内侧边界，球门规则见 3.6；计分板见 3.7；重新开球见 3.8。
- 场上放有球重生点与双方各 3 个球队重生点（见 3.3.2）；球与双方的球员都在运行时由重生点生成，球场不预置球员节点，供直接打开场景测试。
- 结束判定：`Pitch.score_to_win`（默认 3）控制单场目标分；任一方先到即冻结球与玩家、发出 `match_finished`，不再重新开球。由 `flow` 负责接收并切到结算，见 [docs/flow.md](flow.md)。
- 比赛阶段由 `flow` 把球场挂到 `Main.World`；也可直接打开该场景单独查看。

### 3.2 实体职责

| 实体 | 职责 | 关键规则 |
| --- | --- | --- |
| 球 | 被碰撞、反弹、进球 | 基础物理与球门命中已实现（见 3.4、3.6）；始终可见；不能穿墙；进球后参与重新开球 |
| 玩家 | 玩家直接控制 | 已实现 WASD/方向键移动、鼠标左键击打与右键/Shift 按住预览、松开释放技能（见 3.5.1、3.5.2）；守门员职责与活动范围待定 |
| AI 守门员 | 自动封堵 | 不轻易离开禁区；不读玩家输入作弊 |
| 外场球员 | 跑位、争抢、踢球 | 角色/战术决定站位；避免堆叠 |
| 球门 | 判定得分 | 被球撞击扣 1 点生命值；归零时对方得 1 分；开球时恢复 |
| 墙 | 限制场地 | 反弹球与球员；左右墙中间留出球门开口 |

### 3.3 生成

- 球员数量、角色、属性来自 `run` 与比赛配置。
- 客队当前按本场抽中的预设队伍生成（见 3.3.2、3.3.3）；AI 难度系数与难度曲线仍是提案。
- 开球前所有实体回到合法站位；不能在上一次进球的位置继续。
- 缺少球员时按规则补默认球员或阻止开赛；不能生成空引用。

### 3.3.1 角色模板库（已实现）

- 角色模板 `CharacterTemplate`（`scripts/match/character_template.gd`）：一个具体角色的只读定义，字段为 `id`、`name`、`tag`、AI 性格四轴（`ai_aggression`、`ai_showmanship`、`ai_teamwork`、`ai_composure`）、`move_speed`、`attack_power`、`body_scale`、`strike_cooldown`；AI 性格字段只影响 AI 决策偏好与稳定性，不影响数值或玩家操作。
- 角色模板表 `CharacterTable`（`scripts/match/character_table.gd`）：`characters`（`Array[CharacterTemplate]`）；整份表只有一个共享 `.tres`：`scenes/match/character_table.tres`。
- 一行一个具体角色；位置（`role`）与队伍不属于模板，归个体与重生点槽位。
- `base_kick_speed` 与 `base_attack_power` 是全局换算基准，留在 `Unit`，不逐行复制。
- 所有角色的 `strike_cooldown` 统一为同一值，不按角色浮动（D-072）。
- 生成球员时按 `id` 查表，把字段拷贝到 `Unit`；先写字段再 `add_child`，保证 `_ready()` 同步攻击范围时读到的是模板值。
- `id` 为空：使用 `Unit` 场景默认值；`id` 非空但查不到：报错并拒绝生成，不得静默生成默认球员。
- 模板在运行时只读；调整模板不影响已经生成的角色（个体是生成时的快照）。
- `validate()` 检查 `id` 非空且唯一、角色名非空。
- `name` 会同步写入 `Resource.resource_name`，检视面板里数组的资源槽直接显示角色名，不靠编号辨认；新增行只需填 `name`。
- 接入方式：重生点通过 `run.lineup` 取出的个体快照（我方）或直接查表（敌方）使用该表，见 3.3.2。

### 3.3.2 重生点与双方生成（已实现）

- 位置：`Pitch`（`scenes/match/pitch.tscn`）下 6 个 `Marker2D` 重生点：
  - 我方：`OwnGoalSpawn`（中间、靠近己方球门）、`OwnForwardTopSpawn`、`OwnForwardBottomSpawn`（上/下前场）。
  - 敌方：`EnemyGoalSpawn`、`EnemyForwardTopSpawn`、`EnemyForwardBottomSpawn`，与我方左右镜像。
- 我方在左半场，己方球门为左门；敌方在右半场。
- 地图手动重生点：`MapPreset.character_spawn_cells` 非空时按格子中心放置；左半场给我方、右半场给敌方；双方各自按“靠近本方球门的为门将位、其余从上到下”排序后填入 3 个槽位，不足的槽位回退默认位置；编辑器开启中心对称时成对生成。编辑器在角色重生点标记上显示该槽位编号，1 为门将位；保存时每方只保留排序后的前 3 个，多余的不写入地图资源。
- 我方生成（D-068）：`Pitch` 按 `RunState.lineup` 的 3 个位置槽位（门将、前锋上、前锋下）依次取队员个体并生成到对应重生点；没有分配队员的槽位不生成单位。
- 玩家本人：`lineup` 的门将位（槽位 0）始终是玩家个体，固定生成 `player.tscn` 并按该个体数值配置；玩家持有的单位不由 AI 接管。
- 队友：两个前锋位的非空槽位按所在位置生成 `unit.tscn`，数值取自对应个体快照；人数与角色由准备阶段拖动选择决定，最多两名。
- 敌方：3 个重生点按本场预设队伍（`Pitch.configure_opponent_team` 传入）的 `character_ids` 顺序各生成 1 名 `unit.tscn`，数值拷自 `Pitch.enemy_table` 查到的角色模板（D-053）。未传入预设队伍（直接打开球场调试）时，退回从 `enemy_table` 逐个随机抽 1 行，随机走全局随机（D-020、D-021）。
- 生成顺序：先写 `@export` 数值再 `add_child`，保证 `_ready()` 同步攻击范围时读到模板值（同 3.3.1）。
- 颜色：我方沿用场景颜色（玩家绿色、队友默认蓝）；敌方用 `Pitch.enemy_color` 占位色区分，身体与头顶血条一起改色。
- 显示名：`Unit.display_name` 在生成时写入（我方取个体快照，敌方取角色模板），供左侧成员列表使用。
- 数据入口：`Pitch.configure_run(run)`、`configure_map(map_preset)`、`configure_opponent_team(team)` 由 `flow` 在挂载前调用；传入 Run 后我方严格按 `RunState.lineup` 生成（允许空位置），未传入 Run 时按调试模式只生成默认玩家本人，敌方仍按 `enemy_table` 逐个随机生成，供直接打开球场测试。
- 进球演出与开球时所有单位回到各自重生点，见 3.8、3.9。
- AI 已接入（见 7.11）；当前仍缺：难度系数、双方人数配置与战术接入。

### 3.3.3 预设队伍（已实现）

- 预设队伍 `TeamPreset`（`scripts/match/team_preset.gd`）：`id`、`display_name`、`character_ids`（`Array[StringName]`，按敌方重生点槽位顺序：第 1 个给门将，其余给前场）；只记录角色 id，不复制数值。
- 预设队伍表 `TeamTable`（`scripts/match/team_table.gd`）：`teams`（`Array[TeamPreset]`）；共享 `scenes/match/team_table.tres`，每支队伍是 `scenes/match/teams/` 下的独立 `.tres`（铁壁队、疾风队、烈焰队、全能队、重锤队）。
- 选择：每场进入准备阶段前，`flow` 用 `RunState.roll_next_opponent_index()` 的独立对手随机流抽取一支；同一 Run 种子与比赛顺序可复现（D-053）。
- 生成：`Pitch._spawn_enemies()` 按 `character_ids` 顺序用 `enemy_table.get_by_id()` 解析角色模板，逐个槽位生成；缺失角色或槽位不足时报错并跳过该槽位，不回退随机。
- 准备显示：`match_prepare` 的 `%EnemyLabel` 由 `flow` 传入“队伍名（成员角色名）”。
- 调试回退：未传入预设队伍时（直接打开 `pitch.tscn`），仍按角色模板表逐个随机生成。

### 3.4 球与球重生点（已实现）

- 入口：`scenes/match/ball.tscn`；根节点 `Ball`（`CharacterBody2D`），脚本 `scripts/match/ball.gd`。
- 外观：纯白色封闭圆形（尺寸见 D-035）；图案由 `scenes/match/ball_visual.tscn` 生成，球与球重生点共用同一图案。
- 拖尾（D-093）：由 `Ball._draw()` 在球本体图案下方绘制；移动时记录世界坐标轨迹，靠近球端较宽较亮，向后渐细渐淡；球停下后只淡出已有尾迹，不再追加采样点，`respawn()` 立即清空。进球后的开球重置开始时也立即清除旧拖尾，回位与倒计时期间不再显示（D-100）。仅影响视觉，参数见下方接口表。
- 碰撞：`CircleShape2D`，半径与视觉半径一致；球在碰撞层 2、掩码 9（墙/球门层 1 与屏障/弹力墙层 4），墙、屏障与弹力墙都按现有反弹规则影响球；球员掩码 1，屏障不阻挡球员，弹力墙同时阻挡球员与球。
- 运动：俯视、无重力；每物理帧按 `Ball.deceleration` 固定减速，速度归零后停住。
- 反弹：撞墙时按碰撞法线反射，反射不损失速度；每帧处理有限次连续碰撞，避墙角抖动。
- 弹力墙：同时阻挡球员与球；球撞上后先按法线反射，再按 `Ball.bounce_wall_speed_bonus` 固定增加球速。
- 重生点：`scenes/match/ball_spawn.tscn`；`BallSpawn`（`Marker2D`）默认位于球场正中心，挂同一 `ball_visual` 图案；运行时生成球并把自身绑定为球的重生点，基础球场不预置球节点。地图有手动球重生点格时改用这些格子中心，每次开球随机选择一个；没有有效手动格时回到场地中心。
- 当前仍缺：正式比赛状态机与越线进球规则；当前进球以球门生命值归零判定。

球节点接口：

| 成员 | 类型 | 作用 |
| --- | --- | --- |
| `deceleration` | `@export float` | 固定减速度 |
| `bounce_wall_speed_bonus` | `@export float` | 撞弹力墙反射后增加的固定球速 |
| `trail_enabled` | `@export bool` | 是否显示球的运动拖尾 |
| `trail_duration` | `@export float` | 拖尾保留时长；球停下后尾迹在该时长内淡出 |
| `trail_color` | `@export Color` | 拖尾颜色；Alpha 为靠近球一端的最大不透明度 |
| `trail_width_scale` | `@export float` | 拖尾靠近球一端的宽度相对球直径的比例 |
| `redirect(speed, direction, attacker = null)` | 方法 | 把速度设为 `speed`，方向设为 `direction`；零方向或非正速度时停球；传入攻击者时发出 `attacked` 信号 |
| `respawn()` | 方法 | 回到重生点、清空速度并立即清除拖尾 |
| `clear_trail()` | 方法 | 立即清除已有拖尾；开球重置与回重生点时调用 |
| `get_radius()` | 方法 | 返回当前碰撞半径；供 AI 计算有效击打距离 |
| `set_spawn_point(point)` | 方法 | 由 `BallSpawn` 调用，绑定重生位置 |
| `velocity` | 继承属性 | 当前速度向量 |
| `attacked(attacker)` | 信号 | 球被一次攻击重定向时发出；攻击者为触发本次攻击的单位节点 |

球重生点接口：`spawn_ball()` 生成球，`respawn_ball()` 让球回到重生点或重新生成；`ball_scene`（`@export PackedScene`）指向球场景。

调试：在运行中的场景里对 `Ball` 调用 `redirect(speed, direction)` 即可重定向；其他物体也通过同一公开方法触发。

### 3.5 球员（已实现）

- 入口：`scenes/match/unit.tscn`；根节点 `Unit`（`CharacterBody2D`），脚本 `scripts/match/unit.gd`。球员英文统一用 `unit`；玩家英文用 `player`，两者不混用。
- 定位：比赛中所有踢球单位的基础模板；玩家、AI 队友、对手都从它派生或复用，不把操控写进模板本身（玩家由 `Player` 派生并读取键鼠输入，见 3.5.1）。
- 外观：20×20 圆形占位图案 `scenes/match/unit_visual.tscn`，颜色与球区分；实际外观按 `body_scale` 缩放。
- 碰撞：`CircleShape2D` 半径与视觉半径一致；球员在碰撞层 3、掩码 1，只与墙/球门做实体碰撞；不与球做实体碰撞，击球只走“击打”（D-030）。
- 移动：八方向；`move_in_direction()` 接收方向并归一化，避免斜向加速；速度由 `move_speed` 控制。
- 体型：`body_scale` 缩放角色的碰撞体与外观；基础体型半径取场景碰撞体半径，`_ready()` 时按倍率生成各自的碰撞形状，不改写共享资源。
- 攻击范围：子节点 `AttackRange`（`Area2D`，掩码 2 检测球）；半径 = 基础体型半径 × `body_scale` × `attack_range_scale`，在 `_ready()` 里同步，不需要在场景里重复配置；`attack_range_scale` 是 `Unit` 上的全局倍率（见 D-035），角色模板不逐行配置，攻击范围完全由体型倍率决定。
- 攻击范围显示：由 `Unit._draw()` 在角色周围绘制，半径取实际攻击范围；半透明填充加一圈描边，颜色沿用该单位的 `health_bar_color`。
- 击打：`try_strike()` 任何时候都可尝试；冷却由 `strike_cooldown` 控制，所有角色统一（D-072）；命中攻击范围内所有球。
- 攻击表现：开始一次击打时角色外观闪白，并在 `strike_cooldown` 时长内渐变恢复为正常颜色；恢复时间与击打冷却一致；重置状态时立即恢复。
- 踢球：攻击力部分初速 = `base_kick_speed` × `attack_power` / `base_attack_power` × 触球质量倍率；最终初速不低于独立的绝对球速下限 `min_kick_speed`，不读取角色移动速度或加速倍率（D-029、D-092），由 `get_kick_speed(power_scale)` 换算；方向由 `_get_kick_direction()` 决定，默认从自身指向球，子类可覆盖。
- 生命值：`max_health` 控制上限，基础值由 `Unit` 脚本参数给出（见 D-022）；`_ready()` 与进球后角色开始回位时通过 `reset_health()` 回满。`health_changed(current_health, max_health)` 在变化时发出。
- 头顶血条：由 `Unit._draw()` 在角色头顶绘制，填充色取 `health_bar_color`（玩家绿色、我方队员蓝色、敌方红色，见 D-022），宽度按当前生命值比例；位置与尺寸由 `health_bar_offset`、`health_bar_size` 控制。
- 受击接口：`take_damage(amount)`、`heal(amount)`、`set_health(value)`，结果夹在 0 与 `max_health` 之间；当前扣血来源为技能的重攻击与轻攻击，生命值归零不触发离场、得分或胜负。
- 生命自动恢复（D-066）：受击后经过 `health_regen_delay` 未再扣血，生命值按 `health_regen_per_second` 缓慢恢复；失衡期间不进行缓慢恢复。
- 失衡状态（D-066）：生命值降到 0 时进入失衡，角色仍可正常移动、击打与释放技能；失衡状态下受到攻击时击退速度乘以 `imbalance_knockback_multiplier`（击退时长不变，击退距离随速度增大），使生命值归零的那次攻击同样适用。
- 解除失衡（D-066）：失衡状态下经过 `imbalance_recovery_delay` 未再受到攻击，则退出失衡并按 `imbalance_recovery_per_second` 快速恢复生命值；快速恢复期间再次受击会停止快速恢复，之后按普通恢复规则处理。进球后角色开始回位时与 `reset_health()` 清除失衡与恢复计时（D-067）。
- 经验与升级（D-070）：球员节点带有 `level`、`experience` 与 `experience_to_next_level`，用于 HUD 显示；实际经验保存在 Run 的 `UnitProfile`，由球场在比赛内写回。重新开球不清空等级与经验，升级不改变移动、攻击、体型等数值。
- 当前仍缺：击打反馈与动画、现有技能攻击之外的其他扣血来源。

球员节点接口：

| 成员 | 类型 | 作用 |
| --- | --- | --- |
| `display_name` | `@export String` | 显示名；由生成方写入 |
| `max_health` | `@export float` | 生命值上限 |
| `health_regen_delay` / `health_regen_per_second` | `@export float` | 未失衡时受击后开始缓慢恢复的延迟 / 缓慢恢复速率 |
| `imbalance_knockback_multiplier` | `@export float` | 失衡状态下受击时的击退速度倍率 |
| `imbalance_recovery_delay` / `imbalance_recovery_per_second` | `@export float` | 失衡状态下退出失衡所需的不受攻击时长 / 退出后的快速恢复速率 |
| `health_bar_color` | `@export Color` | 头顶血条填充色 |
| `health_bar_offset` / `health_bar_size` | `@export Vector2` | 头顶血条的位置与宽高 |
| `move_speed` | `@export float` | 移动速度 |
| `attack_power` | `@export float` | 攻击力，决定击球初速 |
| `body_scale` | `@export float` | 体型倍率，同时缩放碰撞体与外观；攻击范围随体型换算 |
| `attack_range_scale` | `@export float` | 攻击范围相对体型的全局倍率 |
| `strike_cooldown` | `@export float` | 击打冷却 |
| `base_attack_power` | `@export float` | 攻击力换算基准 |
| `base_kick_speed` | `@export float` | 攻击力等于基准值时的攻击力换算球速；攻击力部分初速 = 基准球速 × 攻击力 / 攻击力基准 × 触球质量倍率 |
| `min_kick_speed` | `@export float` | 普通击打最终初速的绝对下限；不关联跑速或加速效果；0 表示不设下限 |
| `move_in_direction(direction)` | 方法 | 设置移动方向；非零方向自动归一化 |
| `try_strike(direction = Vector2.ZERO, power_scale = 1.0)` | 方法 | 尝试击打；可显式指定击打方向，零向量沿用默认方向；`power_scale` 缩放攻击力部分的球速；冷却中返回 `false`；返回本次是否击中球 |
| `has_ball_in_attack_range()` | 方法 | 攻击范围内当前是否有球；供 AI 判断是否值得击打 |
| `get_attack_radius()` | 方法 | 当前攻击范围半径 |
| `get_kick_speed(power_scale = 1.0)` | 方法 | 按当前攻击力与触球质量倍率换算普通击打初速，并应用不关联跑速的绝对球速下限（D-092） |
| `reset_state()` | 方法 | 清空移动方向、速度与击打冷却；重新开球时由球场控制器调用 |
| `get_strike_cooldown_left()` | 方法 | 剩余冷却时间 |
| `get_health()` / `set_health(value)` | 方法 | 读取 / 设置当前生命值（夹在 0 与上限之间并通知 UI） |
| `take_damage(amount)` / `heal(amount)` | 方法 | 扣血 / 回血；非正数忽略；扣血会重置恢复计时 |
| `is_imbalanced()` | 方法 | 当前是否处于生命值归零后的失衡状态 |
| `reset_health()` | 方法 | 恢复满血并清除失衡与恢复计时；初始化与进球后角色开始回位时调用 |
| `health_changed(current_health, max_health)` | 信号 | 生命值变化时发出，供血条与成员列表刷新 |
| `level` / `experience` / `experience_to_next_level` | 属性 | 当前等级 / 当前等级内经验 / 升到下一级所需经验；用于 HUD 显示 |
| `set_level_progress(level, experience, experience_to_next_level)` | 方法 | 由球场同步 Run 个体的等级与经验；变化时发出 `experience_changed` |
| `experience_changed(level, experience, experience_to_next_level)` | 信号 | 等级或经验进度变化时发出，供成员列表刷新 |
| `move_direction` / `facing` | 属性 | 当前移动方向 / 最近一次非零移动方向 |
| `health` | 属性 | 当前生命值 |
| `velocity` | 继承属性 | 当前移动速度向量 |

### 3.5.1 玩家（已实现）

- 入口：`scenes/match/player.tscn`；根节点 `Player`（`CharacterBody2D`），脚本 `scripts/match/player.gd`；`Player` 继承 `Unit`。
- 生成：玩家固定在门将位，由 `OwnGoalSpawn` 在运行时生成，位置与数值来自本轮 `run.roster[0]`，见 3.3.2；正式流程中不会移到其他位置槽位。
- 操控：WASD 或方向键八方向移动（输入动作 `player_move_*`）；鼠标左键击打（输入动作 `player_strike`）。
- 击打方向：覆盖 `_get_kick_direction()`，返回“自身指向鼠标”的方向；球只需要在攻击范围内，不需要位于鼠标方向上。
- 其余行为（移动、攻击范围、攻击力、击打冷却、踢球初速）沿用 `Unit`；生成时套用门将位玩家个体的数值，场景上的 `@export` 只作默认值；玩家固定占据门将位，始终生成玩家单位。
- 外观：与球员模板共用圆形图案，用不同颜色占位区分。
- 当前仍缺：守门员职责与活动范围、冲刺/扑救、手柄支持与按键重绑定 UI。
- 调试：`scenes/match/pitch.tscn` 里运行时生成的 `Player` 可直接用键鼠操作；也可以在运行中的场景里修改 `Player.position`、`attack_power` 等参数测试。

### 3.5.2 技能（已实现）

- 定位：每个角色拥有两个技能栏位；技能是独立的共享定义，不属于某个角色，不同角色可以按同一个技能 id 引用同一个技能（D-046、D-047）。
- 数据：`Skill`（`scripts/match/skill.gd`）定义 `id`、`name`、`cooldown` 与 `activate(caster, slot, direction)` 入口；`SkillTable`（`scripts/match/skill_table.gd`）按 id 查找并校验；共享技能表 `scenes/match/skill_table.tres` 当前包含飞弹、重拳、加速、跳跃、屏障、超新星、爆裂飞弹、钩子、连射、飞踢、火箭冲撞、重锤挥击、过载加速、召唤炮台、摆锤击、盾击十六个技能（D-062、D-079）。
- 技能词条（D-088、D-106）：`Skill.tags` 为可多选的 `Array[StringName]`，用于分类与按词条检索；`Skill.TAG_*` 常量定义七个标准词条。归属：投射物=飞弹、爆裂飞弹、钩子、连射；召唤=召唤炮台；屏障=屏障、盾击；加速=加速、过载加速；位移=跳跃、飞踢、火箭冲撞、盾击（仅施放者自身位移，拉拽目标不算）；近战=重拳、超新星、飞踢、火箭冲撞、重锤挥击、摆锤击；重攻击=至少包含一个同时造成伤害与击退的攻击部分的技能：重拳、超新星、爆裂飞弹、钩子、飞踢、重锤挥击、摆锤击（D-106）；飞弹与连射已改为轻攻击，不再带该词条（D-107）。重攻击词条只表示技能拥有重攻击，不表示全部部分都是重攻击（如摆锤击长条是轻攻击）；火箭冲撞的撞墙伤害与提前停止击退分属不同部分，没有同时造成伤害并击退的重攻击，因此不带该词条。角色选择列表与赛前准备右栏在技能名后以“（词条）”显示，多个词条用顿号分隔；词条只用于分类与显示，不参与技能判定，不影响数值与 AI。
- 角色引用：`CharacterTemplate.skill_ids` 固定两个栏位，空字符串表示空栏位；`UnitProfile` 在生成个体时拷贝这两个 id。当前 Alex 为 `missile` + `heavy_punch`，Ben 为 `heavy_punch` + `speed_boost`，Chris 为 `speed_boost` + `jump`，David 为 `barrier` + `hook`，Emma 为 `supernova` + `volley`，Frank 为 `burst_missile` + `supernova`，Grace 为 `hook` + `flying_kick`，Henry 为 `volley` + `barrier`，Ivy 为 `flying_kick` + `missile`，Jack 为 `burst_missile` + `jump`（D-057、D-062、D-064）；莱因哈特为 `rocket_charge` + `hammer_swing`，托比昂为 `overdrive` + `deploy_turret`，布丽吉塔为 `flail_smash` + `shield_bash`（D-079）。原十个技能每个恰好被两名角色引用，新增六个技能各由重锤队一名角色引用。
- 解析与生成：`Pitch` 用共享技能表解析技能 id，生成球员时通过 `Unit.configure_skill_slots()` 写入；玩家、队友与敌方都走同一路径，玩家由键鼠释放，AI 单位按 7.17 的决策释放。
- 释放与冷却：`Unit.try_use_skill(slot, direction)` 检查栏位、冷却、持续生效状态与行动状态；没有次数或充能限制。技能可以立即开始冷却，也可以像加速那样在效果结束时才开始冷却；冷却中的输入不生效。空栏位按键不生效。
- 攻击分类（D-106）：重攻击是能够造成伤害并同时施加击退的攻击；轻攻击是能够造成伤害但本身不击退的攻击。分类针对技能的每个攻击部分或单次命中，不代表整个技能。重攻击命中目标角色时造成伤害并击退；轻攻击命中目标角色时通常只扣血，只有受击后生命值为 0 时才有击退（包括这一下把生命值打到 0 的那一下），失衡倍率照常生效。火箭冲撞提前停止的击退不造成伤害，既不是重攻击也不是轻攻击。击退速度在持续时间内从初始速度逐渐降到零（由快到慢）；被击退期间角色不能移动、击打或释放技能，但仍可受击。跳跃的空中阶段不会受到攻击；击退状态在重新开球时清除。
- 队伍过滤：技能只命中敌方角色；施放者与队友不会被命中或击退。飞弹、爆裂飞弹、钩子与连射碰到队友会继续飞行，重拳与飞踢直接跳过队友，范围爆炸也只结算敌方角色与球（D-050、D-062）。
- 超新星：按住技能键后角色站定蓄力，爆炸半径随蓄力时间从最小半径增长到最大半径；蓄力期间可松开立即在自身周围炸开，对范围内球与敌方角色生效；蓄力被击退、重新开球等打断时不开始冷却。蓄力状态由 `Unit` 记录，`Skill.uses_hold()` / `begin_hold()` / `release_hold()` / `cancel_hold()` 提供按住语义。AI 蓄力时，单位身上显示当前与最大爆炸范围预览（D-078）。
- 爆裂飞弹：向瞄准方向发射一枚独立配置的飞弹；命中墙、球门、屏障、敌方角色或球时，在命中点产生一次小型圆形重攻击爆炸，爆炸同时影响范围内的球与敌方角色。飞弹数值取本技能自己的参数，与飞弹技能无关。
- 钩子：投出椭圆投射物，速度逐渐降低；本体与触发探测的碰撞半径随椭圆短轴缩放。撞到墙或屏障后停在原处，触发命中或存在时间结束后消失。触发时把碰到的球或敌方角色拉向释放者；对角色表现为反向击退并结算技能伤害。
- 连射：朝释放时的固定方向连续发射 6 枚小飞弹，发射过程中方向不变；每枚飞弹的伤害、速度、最大飞行距离等数值取本技能自己的参数，与飞弹技能无关。每枚飞弹命中敌方角色按轻攻击结算：目标有生命值时只扣血不击退，目标已无生命值或被这一下打到 0 时才按本技能的 `knockback_speed`、`knockback_duration` 击退（D-107）。全部发射完毕后发射器清理自身。
- 飞踢：沿瞄准方向冲刺一段距离，途中对碰到的球与敌方角色各施加一次攻击；撞墙或冲刺结束后停止，期间处于行动锁。
- 飞弹：向瞄准方向发射投射物；命中敌方角色时按轻攻击处理：目标有生命值时只造成伤害不击退，目标已无生命值或被这一下打到 0 时才按本技能的 `knockback_speed`、`knockback_duration` 击退（D-107）；命中球时把球沿飞行方向击飞；命中墙、球门或屏障后消失，达到最大距离后消失。处于跳跃空中的角色与队友不会被命中，飞弹继续飞行。
- 重拳：施放时角色站定进入前摇，前摇期间无法行动；前摇结束后对前方矩形区域内除施放者、队友与跳跃空中目标外的角色造成伤害与击退。前摇期间受到重攻击，或在没有生命值时被轻攻击命中而被击退时会打断前摇，但已开始的冷却不重置。
- 重拳范围视觉：范围以半透明纯色矩形覆盖显示，位置、朝向与尺寸与重拳判定一致；覆盖层是施放者子节点，前摇与命中高亮都跟随施放者当前位置（D-095）；前摇期间我方显示蓝色、敌方显示红色，敌方不透明度略高，填充与描边透明度按 D-083 减半；命中生效时短暂变亮，随后消失。前摇被打断、调试切换或重新开球时覆盖层同步移除。
- 加速：立即获得持续数秒的移动速度增益；增益期间该栏位不能再次释放，也不显示普通冷却；效果结束后才开始该栏位冷却。重新开球时若增益仍在，效果会结束并立即开始冷却。
- 跳跃：沿瞄准方向位移；空中阶段不会受到攻击、无法移动或释放其他技能，但仍可普通击打且不打断跳跃，并可越过墙体；落地后恢复普通移动。落点由地形查询验证：若目标位置在墙内或超出场地，则沿跳跃方向向前或向后寻找最近的可站立位置并作为实际落点。
- 屏障：在角色面前生成一道垂直于朝向上的临时屏障；屏障在碰撞层 4，只阻挡球、不阻挡角色，球撞上会反弹；飞弹命中屏障会被拦截。屏障存在时间结束后自动消失。
- 火箭冲撞（D-081～D-083、D-086、D-087）：短暂前摇期间显示覆盖整条可通行路径的矩形预警区（宽度由体型与 `capture_area_scale` 派生，我方蓝色、敌方红色，透明度按 D-083 减半）；前摇后沿锁定方向先用 `acceleration_time` 线性加速到最高速度，再保持最高速度冲撞 `charge_duration`。只有全速阶段才进行撞人判定：前方一块矩形区域内首个可捕获的敌方角色（跳过队友与跳跃空中角色）会被顶在施撞者正前方并强制逐帧随其移动，目标进入行动锁、不能主动移动、攻击或释放技能，也不会被其他攻击击退而脱离（其他攻击仍正常结算伤害）；矩形宽度和长度均为角色体型直径乘以 `capture_area_scale`，默认略大于原有尺寸，体型越大判定范围越宽。目标被顶到墙上时受到 `wall_slam_damage` 伤害，冲撞立即结束并解除顶撞。顶着目标撞墙和不带目标撞墙都会发出 `Unit.rocket_charge_wall_hit` 并触发镜头震动；惯性阶段滑撞墙体也触发。
- 火箭冲撞的停止与提前停止击退（D-081、D-097）：撞墙立即停止；主动停止、满速持续时间结束、使用非近战技能或普通攻击都会进入惯性减速。顶着目标主动停止（含冲撞中改用非近战技能、蓄力或普通攻击）时，解除顶撞并对目标施加一次击退：方向沿冲撞方向、初速度等于本次冲撞速度、持续时间取 `stop_knockback_duration`；不造成伤害，不发出撞墙信号，也不触发镜头震动。只有带目标撞墙才按 `wall_slam_damage` 造成伤害；满速持续时间到点自然结束仍只解除顶撞，不附带额外伤害或击退。这次提前停止击退不造成伤害，不属于重攻击或轻攻击，也不套用失衡倍率。
- 火箭冲撞的边界、撞门与眩晕（D-099、D-102）：外围墙环、内部墙与球门本体统一进入地形查询；球员可站立与寻路边界取场地内侧矩形，球门正面与场地边界齐平，冲撞路线预览与 AI 预判把外围墙、内部墙和球门本体判为阻挡。顶着目标撞到内部墙、外围墙或球门都会立即结束冲撞、按 `wall_slam_damage` 对目标结算并触发撞墙信号；撞到球门时球门额外扣 1 点生命值，按球撞门处理命中与归零得分，但不结算球撞门经验。被撞目标在撞墙或撞门结算后眩晕，时长由 `wall_slam_stun_duration` 控制；眩晕期间不能移动、击打或使用技能，仍可正常受击并被击退；重新开球清除眩晕。撞墙/撞门伤害按轻攻击处理：目标受击后仍有生命值时只扣血并进入眩晕，已无生命值或被这一下打到 0 时还沿离开墙面的方向击退，击退初速度与持续时间由 `wall_slam_knockback_speed`、`wall_slam_knockback_duration` 控制（D-106）。
- 火箭冲撞期间的行动与技能（D-086、D-087、D-098）：技能前摇、冲撞与惯性阶段都不会被攻击击退打断，仍正常承受伤害，并处于行动锁。无位移词条的近战技能（重拳、超新星、重锤挥击、摆锤击）在冲撞或惯性期间可直接瞄准、蓄力、进入前摇并按原时长结算，不停止冲撞、不等待惯性减速结束；冲撞与这些近战技能可同时进行，范围与命中按施放者当时的位置计算。同时带近战与位移词条的技能（飞踢及冲撞本身）在冲撞期间不可释放，也不因此停止冲撞。非近战技能仍按原规则先进入惯性减速并继续尝试释放：前摇从激活开始计时，计时在减速期间完成时等待减速结束立即结算；非近战蓄力技能在减速期间可蓄力，松开时保留松开瞬间蓄力量，等减速结束后立即释放；等待期间行动锁与范围提示保留。普通攻击仍不执行击打，只触发主动停止（顶着目标时按上述提前停止规则击退目标）。火箭冲撞的位移阶段可与无位移词条的近战前摇/蓄力并行；重新开球会取消冲撞、近战技能与相关效果，并解除顶撞。
- 重锤挥击：短暂前摇后朝指定方向释放扇形重攻击；重攻击对范围内敌方角色与炮台造成伤害与击退，对球沿指定方向击飞；前摇期间显示扇形范围覆盖，覆盖层挂在施放者身上并随其移动，我方蓝色、敌方红色且敌方不透明度略高（D-095）。
- 重锤挥击/摆锤击的方向性重攻击：命中范围只决定目标是否被打中，角色与炮台的击退方向、球的击飞方向统一为施放时指定的方向，而不是从圆形或扇形顶点向外。
- 摆锤击：短暂前摇后在指定方向前方固定距离生成圆形范围，并由一条连接角色中心与圆形中心的细长条覆盖两者之间的路径（D-085）；圆形中心随目标方向改变，命中与击退规则同上，圆形范围与定向重攻击保持不变。长条部分是轻攻击：命中角色按 `strip_damage` 扣血，目标受击后仍有生命值时只扣血、不击退、不打断行动；目标已无生命值或被这一下打到 0 时沿指定方向击退，初速度与持续时间由 `strip_knockback_speed`、`strip_knockback_duration` 控制；命中炮台只扣血；命中球时沿指定方向以 `strip_ball_kick_speed` 击飞。同一目标同时落在圆形与长条内时只按圆形结算一次，不再吃长条伤害。长条宽度由 `strip_width` 配置；前摇期间同时显示圆形范围、长条与方向箭头，我方蓝色、敌方红色且敌方不透明度略高；范围提示与命中高亮挂在施放者身上，以其当前位置为原点并随其移动（D-095）。
- 过载加速（D-080）：每个栏位独立积攒热量；未加速时普通击打命中球与随时间经过会积攒热量，达到上限停止。热量达到门槛后可激活；激活不一次性扣除热量，而是在加速期间按 `heat_drain_per_second` 持续消耗，期间不会随时间或击球积攒热量。加速没有固定时长，不会自行恢复正常；热量耗尽时恢复正常并开始该栏位冷却。热量耗尽后须重新积攒并手动激活，不会自动再次进入加速；热量不足时不释放也不进入冷却。热量仅属于该技能，不是角色普遍属性，HUD 在血条下方显示该单位已装备栏位的热量。
- 召唤炮台（D-084）：在瞄准方向上、最大召唤距离内寻找可站立落点并生成炮台；炮台固定不动、有独立生命值与头顶血条，生命随时间衰减，也会被普通击打、重攻击与各类技能攻击。炮台部署后先经过 `turret_startup_time` 启动时间，启动中不索敌、不转向、不射击（仍可受击，生命自然衰减照常）；启动完成后持续向范围内最近的敌方单位或球转向，并发射慢速轻攻击射弹，命中角色通常只造成伤害不击退，目标已无生命值或被这一下打到 0 时击退（击退强度由 `turret_projectile_knockback_speed`、`turret_projectile_knockback_duration` 控制），命中球时以较低球速重定向；没有目标时朝默认进攻方向。炮台图案随当前发射方向旋转，射弹使用同一方向，血条保持水平不旋转。同时存在的炮台数量受技能参数限制。
- 盾击：紧贴自身生成只挡球的跟随屏障，同时向前短距离突进；突进结束、被打断或重新开球时屏障消失。突进期间不造成伤害，也不免疫击退。
- 重置范围：开球/进球时飞弹、爆裂飞弹、钩子、连射、屏障、炮台与炮台射弹被清理，重拳前摇、重锤/摆锤前摇、飞踢、盾击突进、火箭冲撞及其顶撞状态、击退、跳跃与超新星蓄力状态被取消，加速与过载加速效果结束并按规则开始冷却；技能冷却不被清空，新一场比赛生成新单位时从零开始。击打冷却仍按原规则在重新开球时清空。
- 玩家输入：鼠标右键为第一技能（`player_skill_1`，当前 Alex 为飞弹），Shift 为第二技能（`player_skill_2`，当前 Alex 为重拳）；与击打一样，技能释放方向取玩家指向鼠标的方向。按下技能键后进入瞄准并显示预览，按住期间方向实时跟随鼠标，松开时按当前朝向释放；短按在松开帧释放；行动锁定、重新开球等会取消瞄准且不释放（D-058）。超新星在按下的瞬间开始蓄力，按住期间继续蓄力并显示增长的预览，松开时立即炸开（D-062）。技能栏位冷却中或持续生效中时仍可按住查看预览，但预览为灰色；按住期间冷却结束会恢复本色，蓄力技能从此刻开始蓄力（D-078）。火箭冲撞中按无位移词条的近战技能键不会停止冲撞，可直接瞄准、按住蓄力或松开释放，前摇与蓄力按原时长结算；按带位移词条的近战技能键（如飞踢）不会开始瞄准，也不改变当前冲撞；再按冲撞键本身仍是主动停止（D-097、D-098）。按非近战技能键仍会先进入惯性减速并开始该技能的按住瞄准/蓄力，前摇或蓄力在减速期间完成时等待减速结束后立即结算（D-086）。火箭冲撞中按普通攻击仍不执行击打，只触发主动停止（顶着目标时按提前停止规则击退目标，D-079、D-097）；盾击与召唤炮台同样按鼠标方向结算。
- 技能预览：所有技能都有半透明占位预览、不参与判定，并绘制在角色下层；填充与描边的基础透明度按 D-083 减半。玩家瞄准预览由玩家子节点绘制：就绪时使用技能资源的 `icon_color`，冷却或持续生效中显示灰色（D-078）。飞弹显示沿瞄准方向的虚线与最大射程末端圈，遇到墙/屏障/斜面时截断；重拳显示与命中区域一致的矩形；加速显示自身范围圈；跳跃显示虚线轨迹与地形校验后的落点圈；屏障显示施放位置与尺寸一致的矩形；超新星显示随蓄力时间扩大的当前爆炸圈与最大范围圈；爆裂飞弹显示射线、命中点与爆炸范围圈；钩子显示最大可达距离与末端椭圆轮廓；连射显示射线与依次排列的小飞弹占位圈；飞踢显示冲刺虚线、落点与命中范围圈（D-062）。火箭冲撞显示覆盖整条可通行路径的矩形预警区、中心虚线、地形截断后的终点与箭头；重锤挥击显示与命中判定一致的扇形；过载加速显示自身范围圈与当前热量比例环；召唤炮台显示最大召唤范围与解析后的落点圈；摆锤击显示指定方向前方的圆形范围、连接角色与圆形的长条与方向箭头（D-085）；盾击显示紧贴自身的屏障轮廓与短突进轨迹（D-079）。蓄力与前摇期间（超新星蓄力，以及重拳、重锤挥击、摆锤击、火箭冲撞前摇）使用队伍范围配色：我方蓝色、敌方红色，敌方填充和描边的不透明度略高，所有透明度按 D-083 降为 D-082 的一半；AI 蓄力超新星时同样显示当前与最大爆炸范围（D-078）。重拳、重锤挥击、摆锤击施放后的前摇范围覆盖与命中高亮挂在施放者身上，始终以角色当前位置为原点（D-095）。
- 调试切换：按 O 打开调试显示后，Alt+鼠标滚轮只循环第一技能栏（右键），顺序按技能表（飞弹→重拳→加速→跳跃→屏障→超新星→爆裂飞弹→钩子→连射→飞踢→火箭冲撞→重锤挥击→过载加速→召唤炮台→摆锤击→盾击），滚轮下为后、上为前；切换后新技能立即就绪，该栏位旧冷却清零，加速、跳跃、重拳前摇、飞踢、超新星蓄力以及该栏位已放出的飞弹/爆裂飞弹/钩子/连射/屏障被取消；第二栏位不变。关闭调试显示后滚轮不生效。调试文本显示玩家两个栏位的当前技能。
- AI：已接入全部十六个技能：飞弹（S1，见 7.14）与重拳、加速、跳跃、屏障（S2，见 7.17），以及超新星、爆裂飞弹、钩子、连射、飞踢（见 7.18），以及火箭冲撞、重锤挥击、过载加速、召唤炮台、摆锤击、盾击（见 7.19）；S0 已接通技能意图、只读快照与统一施加链路（`AiIntent` 技能栏位/方向、`WorldView` 技能栏位与行动锁定快照、`Pitch` 经 `Unit.try_use_skill()` 施加，蓄力技能通过 `AiIntent.skill_release` 走 `Unit.release_skill_hold()`），调试显示列出各 AI 技能栏位的就绪/不可用原因；详见 7.13、7.14、7.17、7.18、7.19。
- 表现：飞弹、屏障与重拳范围使用纯色占位图形；加速生效期间在体型外显示占位环，跳跃空中显示起点到当前位置的轨迹与落点圈；玩家按住技能键时显示半透明技能预览，不可用时预览为灰色；AI 蓄力超新星时显示当前与最大范围圈；玩家技能图标与冷却数字见 3.7.1。

技能可调参数（均在对应技能资源上，不在文档记录取值）：

| 技能 | 可调参数 |
| --- | --- |
| 飞弹 | `cooldown`、`projectile_speed`、`max_distance`、`damage`、`knockback_speed`、`knockback_duration`、`ball_kick_speed` |
| 重拳 | `cooldown`、`windup_time`、`reach`、`width`、`damage`、`knockback_speed`、`knockback_duration`、`hit_visual_duration` |
| 加速 | `cooldown`、`speed_multiplier`、`duration` |
| 跳跃 | `cooldown`、`jump_speed`、`jump_duration` |
| 屏障 | `cooldown`、`spawn_distance`、`barrier_length`、`barrier_thickness`、`duration` |
| 超新星 | `cooldown`、`charge_time`、`min_radius`、`max_radius`、`damage`、`knockback_speed`、`knockback_duration`、`ball_kick_speed`、`visual_duration` |
| 爆裂飞弹 | `cooldown`、`projectile_speed`、`max_distance`、`explosion_radius`、`damage`、`knockback_speed`、`knockback_duration`、`ball_kick_speed`、`visual_duration` |
| 钩子 | `cooldown`、`projectile_speed`、`deceleration`、`max_distance`、`max_duration`、`pull_speed`、`pull_duration`、`ball_pull_speed`、`damage`、`projectile_length`、`projectile_width` |
| 连射 | `cooldown`、`shot_count`、`shot_interval`、`projectile_speed`、`max_distance`、`damage`、`knockback_speed`、`knockback_duration`、`ball_kick_speed` |
| 飞踢 | `cooldown`、`kick_speed`、`kick_duration`、`damage`、`knockback_speed`、`knockback_duration`、`ball_kick_speed`、`hit_radius_padding` |
| 火箭冲撞 | `cooldown`、`windup_time`、`acceleration_time`、`charge_speed`、`charge_duration`、`stop_time`、`wall_slam_damage`、`capture_area_scale`、`stop_knockback_duration`、`wall_slam_stun_duration`、`wall_slam_knockback_speed`、`wall_slam_knockback_duration` |
| 重锤挥击 | `cooldown`、`windup_time`、`reach`、`arc_degrees`、`damage`、`knockback_speed`、`knockback_duration`、`ball_kick_speed`、`hit_visual_duration` |
| 过载加速 | `cooldown`、`max_heat`、`heat_gain_per_second`、`heat_drain_per_second`、`heat_gain_on_ball_hit`、`activation_cost`、`speed_multiplier` |
| 召唤炮台 | `cooldown`、`deploy_distance`、`min_deploy_distance`、`deploy_search_step`、`placement_radius`、`max_active_turrets`、`turret_max_health`、`turret_health_decay_per_second`、`turret_startup_time`、`turret_fire_interval`、`turret_fire_range`、`turret_projectile_speed`、`turret_projectile_max_distance`、`turret_projectile_damage`、`turret_projectile_knockback_speed`、`turret_projectile_knockback_duration`、`turret_ball_kick_speed` |
| 摆锤击 | `cooldown`、`windup_time`、`offset_distance`、`radius`、`damage`、`knockback_speed`、`knockback_duration`、`ball_kick_speed`、`hit_visual_duration`、`strip_width`、`strip_damage`、`strip_knockback_speed`、`strip_knockback_duration`、`strip_ball_kick_speed` |
| 盾击 | `cooldown`、`dash_speed`、`dash_duration`、`barrier_spawn_distance`、`barrier_length`、`barrier_thickness` |

技能相关接口：

| 成员 | 类型 | 作用 |
| --- | --- | --- |
| `CharacterTemplate.skill_ids` | `@export Array[StringName]` | 两个技能栏位引用的技能 id；空字符串为空栏位 |
| `CharacterTemplate.SKILL_SLOT_COUNT` | 常量 | 角色技能栏位数 |
| `CharacterTemplate.ai_aggression` / `ai_showmanship` / `ai_teamwork` / `ai_composure` | `@export_range(0.0, 1.0)` | AI 性格四轴：好斗、表现欲、团队意识、冷静；`UnitProfile.from_template()` 拷贝到个体快照，生成 AI 控制器时经 `configure_personality()` 注入 |
| `Skill.id` / `Skill.name` / `Skill.cooldown` / `Skill.icon_color` / `Skill.tags` | `@export` | 技能 id、显示名、冷却、HUD 图标占位底色与技能词条（可多选） |
| `Skill.TAG_PROJECTILE` / `TAG_SUMMON` / `TAG_BARRIER` / `TAG_SPEED_UP` / `TAG_MOVEMENT` / `TAG_MELEE` / `TAG_HEAVY_ATTACK` | 常量 | 七个标准词条：投射物、召唤、屏障、加速、位移、近战、重攻击；重攻击词条表示技能至少包含一个重攻击部分（D-106） |
| `Skill.has_tag(tag)` / `get_tags_text(separator)` / `get_display_text()` | 方法 | 是否带有指定词条 / 词条拼接为显示文本 / 技能名附词条（如“重拳（近战、重攻击）”） |
| `Skill.activate(caster, slot, direction)` | 方法 | 释放入口；返回是否成功释放，具体技能负责启动冷却或推迟冷却 |
| `Skill.uses_hold()` / `begin_hold()` / `release_hold()` / `cancel_hold()` | 方法 | 按住蓄力技能的按住语义（超新星使用）；开始蓄力、松开释放与取消 |
| `SkillTable.get_by_id(skill_id)` | 方法 | 按 id 查找技能；找不到返回 `null` |
| `SkillTable.get_skills_by_tag(tag)` / `get_all_tags()` | 方法 | 按词条筛选技能（空词条表示全部，保持表内顺序）/ 返回全部非空词条、去重并按字符串排序 |
| `SkillTable.validate()` | 方法 | 校验 id 唯一、名称非空、冷却大于 0、词条非空且不重复 |
| `Unit.configure_skill_slots(skill_ids, table)` | 方法 | 生成球员时解析并写入两个技能栏位 |
| `Unit.try_use_skill(slot, direction = Vector2.ZERO)` | 方法 | 尝试释放栏位技能；空栏位、冷却中、持续生效中或行动锁定时返回 `false` |
| `Unit.start_skill_cooldown(slot, seconds)` | 方法 | 由技能调用，开始指定栏位冷却 |
| `Unit.replace_skill_slot(slot, skill)` | 方法 | 调试切换用：替换栏位技能、清零该栏位冷却并清空该栏位正在生效的状态 |
| `Unit.is_skill_active(slot)` | 方法 | 指定栏位是否仍在持续生效（如加速） |
| `Unit.begin_skill_hold(slot, direction)` / `release_skill_hold(slot, direction)` | 方法 | 开始按住蓄力 / 松开释放；蓄力技能通过它们走按住语义 |
| `Unit.is_skill_charging(slot)` / `get_skill_charge_elapsed(slot)` | 方法 | 指定栏位是否正在蓄力 / 已蓄力时间 |
| `Unit.start_fly_kick(direction, speed, duration, damage, knockback_speed, knockback_duration, ball_kick_speed, hit_radius_padding, slot)` | 方法 | 开始一次飞踢冲刺；途中每个目标只攻击一次 |
| `Unit.start_rocket_charge(direction, speed, duration, stop_time, slot, acceleration_time, wall_slam_damage, capture_area_scale, stop_knockback_duration, wall_slam_stun_duration, wall_slam_knockback_speed, wall_slam_knockback_duration)` | 方法 | 开始一次火箭冲撞；可选参数保留默认值时兼容原调用；携带首个命中的敌方目标并在其撞墙或球门时按轻攻击结算伤害，再按 `wall_slam_stun_duration` 施加眩晕；目标没有生命值时沿离开墙面的方向、按新增的轻攻击击退参数击退。提前停止时按 `stop_knockback_duration` 施加不扣血击退 |
| `Unit.is_rocket_carried()` | 方法 | 是否正被火箭冲撞顶在面前强制移动；期间行动锁与击打锁生效 |
| `Unit.is_rocket_charge_full_speed()` / `get_rocket_charge_capture_rect()` | 方法 | 是否处于可撞人的全速阶段 / 当前体型对应的前方撞人矩形 |
| `Unit.is_rocket_charge_windup_active()` | 方法 | 火箭冲撞前摇是否正在进行；前摇期间受到攻击同样不会被击退打断 |
| `Unit.rocket_charge_wall_hit(striker, carried_target)` | 信号 | 冲撞撞墙时发出；顶着目标撞墙时 `carried_target` 为真，供球场触发镜头震动 |
| `Unit.rocket_charge_deceleration_finished` | 信号 | 火箭冲撞惯性减速结束时发出；非近战蓄力技能等待它结束后再结算，近战技能不再等待 |
| `Unit.is_skill_use_locked()` / `is_rocket_charge_decelerating()` | 方法 | 是否被非冲撞行动锁阻止使用技能 / 是否正处于冲撞惯性减速阶段 |
| `Unit.is_rocket_charge_carrying()` / `get_rocket_charge_capture_start_position()` / `get_rocket_charge_capture_remaining_distance()` | 方法 | 是否已顶住目标 / 全速撞人阶段的预计起点与剩余路程，供 AI 判断能否撞到人 |
| `Unit.get_skill(slot)` | 方法 | 读取栏位解析出的技能；空栏位返回 `null` |
| `Unit.get_skill_cooldown_left(slot)` | 方法 | 该栏位剩余冷却 |
| `Unit.get_skill_slot_count()` | 方法 | 技能栏位总数 |
| `SkillTurret.is_starting_up()` | 方法 | 炮台是否仍处于部署后的启动阶段；启动中不索敌、不转向、不射击 |
| `Unit.begin_skill_action(slot = -1)` / `end_skill_action(token)` | 方法 | 开始/结束站定前摇等行动锁定；slot 记录来源栏位 |
| `Unit.is_skill_action_active(token)` / `is_action_locked()` | 方法 | 判断行动锁定是否有效 / 角色当前是否无法行动 |
| `Unit.take_heavy_hit(damage, direction, knockback_speed, knockback_duration)` | 方法 | 施加一次重攻击（造成伤害并击退）；跳跃空中返回 `false`，否则扣血、登记受击并进入击退 |
| `Unit.take_light_hit(damage, direction, knockback_speed, knockback_duration)` | 方法 | 施加一次轻攻击；跳跃空中或伤害不大于 0 时返回 `false`，否则扣血；只有受击后生命值为 0（含这一下打到 0）时才按重攻击同一流程击退，生命值仍大于 0 时不击退、不打断行动 |
| `Unit.apply_knockback(direction, speed, duration)` | 方法 | 施加一次不扣血、不套用失衡倍率的纯击退；初速度取 `direction * speed`，不属于重攻击或轻攻击，供火箭冲撞提前停止使用 |
| `Unit.apply_stun(duration)` / `is_stunned()` | 方法 | 施加眩晕 / 当前是否处于眩晕；期间不能主动移动、击打或使用技能，仍可受击并被击退 |
| `Unit.is_invulnerable()` | 方法 | 当前是否为跳跃空中免伤状态 |
| `Unit.start_jump(direction, speed, duration, slot = -1)` | 方法 | 开始一次方向跳跃；落点由地形查询校验并允许越墙 |
| `Unit.start_speed_boost(multiplier, duration, slot, cooldown_after)` | 方法 | 开始一项加速；结束后开始该栏位冷却并清除生效标记 |
| `Unit.start_overdrive_speed_boost(multiplier, drain_per_second, slot, cooldown_after)` | 方法 | 开始由热量维持的过载加速；没有固定时长，热量耗尽时结束并开始该栏位冷却 |
| `Unit.get_move_speed_multiplier()` / `get_body_radius()` | 方法 | 当前移动速度倍率 / 当前体型碰撞半径 |
| `Unit.team` / `Unit.terrain_map` | 属性 | 当前队伍 / 生成时注入的比赛地形 |
| `TerrainMap.is_standable_circle(position, radius)` | 方法 | 判断球员圆是否位于场地内侧边界以内且不碰墙或斜面；球门正面与边界齐平，不可越过 |
| `TerrainMap.find_jump_landing(start, direction, distance, radius)` | 方法 | 目标可站立则直接使用；否则沿方向向前/向后搜索最近的可站立落点 |

### 3.5.3 经验与升级（已实现）

- 数据（D-070）：经验与等级保存在 Run 的 `UnitProfile`（`level`、`experience`），玩家与队友在新 Run 中初始为 1 级、0 经验；比赛内获得经验会写回同一个个体，并随 Run 跨比赛保留。新 Run 重新开始；升级不修改移动、攻击、体型等数值。
- 升级曲线：1 级升 2 级需要 100 经验；从 2 级开始，每级所需经验比上一级多 50（100、150、200…）。`UnitProfile.get_experience_to_next_level()` 给出当前等级需求，`gain_experience()` 扣除阈值并处理连续升级，升级后保留多余经验。
- 攻击命中球：我方球员每次以普通击打命中球，该球员加 1 经验；飞踢、飞弹、范围爆炸与钩子等技能命中球不加经验。`Unit.struck` 负责 +1 结算；`Ball.redirect()` 仍记录攻击者并发出 `attacked` 信号，供球门命中时的最后攻击者判定使用（D-071）。敌方、观察场与调试模式不累计经验。
- 球击中球门：每次球门命中时，最后攻击球的我方球员加 10 经验；若最后攻击者为敌方或没有攻击者，则我方不获得这次经验。该结算在命中信号上同步执行，终局进球也会在比赛结束前完成。
- 进球得分：我方攻破右侧球门得分时，Run 队伍 `roster` 中全部成员各加 20 经验（含未上场队员）；敌方进球不给我方加经验，敌方单位不累计经验。
- 写回与显示：`Pitch` 记录我方单位到 `UnitProfile` 的映射，获得经验后同步更新场上单位的等级与经验进度；左侧成员列表在名字后显示 `Lv.等级`，赛前准备右栏在名字下方显示我方队员的等级、经验条与当前经验数值，敌方只显示等级。升级只记录等级，不触发其他效果。
- 本场结算摘要（D-071）：`Pitch` 记录本场开始时每名队员的等级与每名队员获得的经验总量；`get_match_experience_summary()` 返回按 Run 队伍顺序排列的条目，含名字、是否玩家、获得经验、升级前后等级、升级数与结算后的当前经验进度。`flow` 在比赛结束后、释放球场前读取，并交给结算界面显示。

### 3.6 球门（已实现）

- 入口：`scenes/match/goal.tscn`；根节点 `Goal`（`StaticBody2D`），脚本 `scripts/match/goal.gd`。
- 尺寸与位置：宽度固定 1 格，球门本体直接占据左右外围墙环的开口格，紧贴场地内侧边界，球门正面与场地边界齐平，不再在开口外额外偏移一格。纵向长度由地图预设 `MapPreset.goal_length_cells` 决定；球门中心按 `MapPreset.goal_offset_cells` 相对场地中心上下偏移（正向下），只改变纵向位置。长度与偏移经 `get_goal_length_cells()`、`get_goal_opening_start()`、`get_goal_center_offset()` 夹在场地高度内并同时用于外围墙开口与球门本体。视觉为灰色纯色封闭矩形占位，中央绘制剩余生命值数字。
- 碰撞：碰撞层与墙相同；球和球员会与球门实体碰撞，球撞门一般按法线反弹；击破球门的那一下不反弹球，且球门碰撞暂时关闭、不再阻挡球（见 3.9）。
- 生命值、数字与信号：`Pitch` 按当前地图的 `MapPreset.goal_health` 调用 `Goal.configure()`，设置 `Goal.max_health` 并把当前生命值同步为上限；球或火箭冲撞每次命中扣 1 点，命中后立即刷新球门中央的数字，归零时显示 0 并发出 `depleted`；开球重置恢复满值并刷新数字。每次命中发出 `hit`。数字为白色带深色描边，宽度超出球门时自动缩小字号。
- 接口：`configure(max_health, length_px)`（按地图设置上限、长度并重建碰撞形状）、`take_hit()`（返回本次命中是否击破球门）、`reset_health()`、`get_health()`、`get_half_length()`。
- 计分由球场控制器处理：左门归零右方 +1，右门归零左方 +1。

### 3.7 计分板与 UI 层（已实现）

- 入口：`scenes/match/pitch.tscn` 内的 `UILayer`（`CanvasLayer`），子节点 `Scoreboard`（`Label`）。
- 位置：屏幕正中间上方；使用锚点固定在视口顶部中央，不随 `Camera2D` 移动。
- 文本：`x:x`，左侧为左方比分、右侧为右方比分；由 `scripts/match/pitch.gd` 更新。
- 另有 `Countdown`（`Label`）用于开球倒计时，同样属于 `UILayer`，见 3.8。
- 当前显示比分、我方成员列表、开球倒计时与球门上的生命值数字；没有计时或完整比赛状态。

### 3.7.1 我方成员列表（已实现）

- 入口：`UILayer/TeamList`（`VBoxContainer`，脚本 `TeamHud`，`scripts/match/team_hud.gd`）；挂在已有比赛 UI 层左侧，自上而下排列。
- 内容：只列我方实际生成的参赛成员，按位置槽位顺序排列（可能没有玩家本人，也可能为空列表）；每行左侧是纯色方形头像占位，右侧上方是名字与当前等级（`Lv.等级`），下方是血条（D-049、D-070）。
- 血条：三行血条的宽度都缩短为原来的一半；血条仍按单位生命值比例填充，颜色与头顶血条一致。
- 行场景：`scenes/match/team_member_row.tscn`，脚本 `scripts/match/team_member_row.gd`；头像与血条颜色取单位的头顶血条颜色，名字取 `Unit.display_name`，等级取 `Unit.level`。
- 技能图标：只有玩家行在血条右侧显示两个方形技能图标，从左到右对应右键技能与 Shift 技能；队友行不显示图标。当前没有图标素材，图标用技能资源上的 `icon_color` 作为底色，并显示技能名首字；空栏位显示暗色方块。
- 冷却倒计时：玩家技能进入冷却后，图标底色不变，中央改为显示剩余冷却向上取整的整数；冷却归零后立即恢复显示技能名首字或空栏位符号。加速在效果生效期间尚未进入冷却，因此不显示倒计时；效果结束后开始显示。
- 刷新：成员行绑定玩家后按帧读取 `Unit.get_skill()` 与 `Unit.get_skill_cooldown_left()`，因此技能冷却变化和调试切换技能都会同步到图标和倒计时。
- 数据绑定：`TeamHud.show_members()` 接收我方单位列表，逐行绑定 `Unit.health_changed` 与 `Unit.experience_changed`；单位扣血、回血或升级时成员行同步刷新。
- 构建：`Pitch` 在生成完我方单位后调用 `show_members(_own_units)`；成员行不拦截鼠标事件，不影响玩家的鼠标击打。

### 3.8 开球与倒计时（已实现）

- 触发：每场比赛开场进入开球倒计时；进球后的开球先经过 3.9 的进球演出（含复位），再进入倒计时。
- 开场：球与所有单位生成后先冻结，直接在屏幕中央开始倒计时，不经过回位补间。
- 倒计时：屏幕中央 `UILayer/Countdown` 依次显示 3 → 2 → 1，白色大字加黑色描边；每档数字的显示时长由 `Pitch.countdown_step` 控制；倒计时结束即恢复比赛。
- 开场镜头：仅每场开场与倒计时同时播放一次，`Camera2D.zoom` 从 `Pitch.intro_zoom_start` 平滑过渡到正常取景，过渡时长与开场倒计时一致；进球后的开球保持正常取景，不触发缩放。
- 冻结：开场倒计时、慢动作结束后的复位阶段与开球倒计时期间球和所有单位停止物理处理，玩家输入不生效，角色不能移动、击打或释放技能；进球慢动作期间物理继续按缩放时间运行。开球流程全程不判定得分。
- 重置内容：进球演出结束、球与角色开始回位的同一时刻，所有单位即清空移动方向、速度与击打冷却，恢复满血，并清除失衡与恢复计时（D-067）；球清空速度，飞弹与屏障被清理，重拳前摇、击退与跳跃状态被取消，加速效果结束并按规则开始冷却；技能冷却不重置（D-046、D-047）。左右球门恢复生命值与碰撞仍在开球倒计时结束时执行。
- 重生点：球由 `BallSpawn` 生成；地图配置了多个手动球重生点时，每次开球在它们之间随机选择一个，未配置时使用球场正中心。所有单位使用各自绑定的球队重生点（见 3.3.2），进球演出结束后的复位阶段全部回到原位。
- 结束例外：比分达到 `Pitch.score_to_win` 时不再开球，改为结束比赛并发出 `match_finished`。
- 当前没有显式的 `KICKOFF/PLAYING/GOAL` 状态机；开球流程由球场内部的“开球/进球演出中”与“已结束”标记控制。

### 3.9 进球演出与镜头反馈（已实现）

- 命中震动：球门每次被球击中（包括未击破的命中）都会触发镜头震动；`Goal.hit` 由球场接收，幅度与时长由 `Pitch.goal_hit_shake_strength`、`Pitch.goal_hit_shake_duration` 控制，使用真实时间。
- 火箭冲撞撞墙震动：带着目标撞墙或未带目标撞墙都会触发与球门命中相同的镜头震动；惯性阶段滑撞墙体也触发；顶着目标时由目标撞墙触发一次，冲撞自己先撞墙时由冲撞者触发一次。该震动同样使用 `Pitch.goal_hit_shake_strength`、`Pitch.goal_hit_shake_duration`。
- 破门不反弹：击破球门的那一下，球不再按法线反弹，球门碰撞暂时关闭、不再阻挡球，球保持速度继续穿过；重新开球重置时恢复碰撞，球在进球演出结束后的复位中回到本次选中的球重生点。
- 慢动作与镜头推近：未达到结束比分的进球后，球与所有单位不冻结，物理继续按缩放后的时间运行（球继续移动、角色照常运动）；时间倍率从 `Pitch.goal_slow_motion_scale_start` 在慢动作时长内逐渐变为 `Pitch.goal_slow_motion_scale_end`（倍率越小越慢，渐变按真实时间推进），持续 `Pitch.goal_slow_motion_duration`（真实时间）；同一段动作内镜头移到被击破球门并缩放到 `Pitch.goal_camera_zoom`。慢动作只缩放物理/动画时间，不影响慢动作时长、镜头与倒计时等计时。
- 恢复正常：慢动作结束即恢复时间倍率并冻结实体，同时重置角色状态（含满血、失衡与恢复计时，D-067）；在 `Pitch.goal_camera_return_duration` 内同时完成镜头回到原点与正常缩放、球与角色回到各自重生点，随后进入 3.8 的开球倒计时。
- 终局进球：比分达到 `Pitch.score_to_win` 时按 D-017 直接结束比赛，不进入慢动作、镜头推近与复位流程。

### 3.10 地图与地形（已实现）

- **已确认（D-040）**：墙同时影响球员与球；屏障只影响球，不影响球员。屏障对球沿用球撞墙的反射规则，不阻挡球员移动。
- **已确认（D-059、D-077）**：弹力墙同时阻挡球员与球；球撞上后按 `Ball.bounce_wall_speed_bonus` 反射并固定加速，加速默认值在 D-077 中上调。
- **已确认（D-044）**：地图新增四种朝向的斜面墙；斜面墙属于墙类，同时阻挡球员与球；物理碰撞使用格内三角斜面。
- **已确认（D-063）**：圆柱（1 格直径）与圆角墙（格内四分之一圆实心、半径 1 格、四向）作为形状，对墙、弹力墙、屏障三种类型都可用；材质决定阻挡对象与弹力效果。
- **已确认（D-065）**：地图标签构成地图池，一张地图可有多个标签并属于多个池；地图编辑支持新增/删除地图与编辑标签；地图抽取只从 Run 指定的池过滤后的地图中抽取，未指定时退回全部地图。
- **已确认（D-045）**：AI 与寻路按斜面几何查询；含斜面的地图使用细分导航网格；球路检查按斜面三角形求交；拦截预测按斜面边法线反弹。
- **已确认（D-041、D-042、D-043、D-068、D-069）**：使用多个地图预设；每场进入准备阶段前由 Run 种子重新随机选图；准备阶段显示地图名称、略缩图与可点击的双方角色重生点；每张地图独立定义自己的场地尺寸与墙/屏障布局，不做尺寸与障碍布局的排列组合。
- **预设数据**：`MapPreset` 保存 `id`、`display_name`、`tags`、`width_cells`、`height_cells`，以及三种材质（墙/屏障/弹力墙）各自的方块格、四向斜面格、圆柱格与四向圆角墙格；另有手动球重生点 `ball_spawn_cells` 与角色重生点 `character_spawn_cells`。`tags` 是地图池标签，可填多个。圆角墙为格内四分之一圆实心、半径 1 格；圆柱为 1 格直径。共享 `scenes/match/map_table.tres`（`MapTable`）引用 `scenes/match/maps/` 下的五张预设（标准球场、中央石墙、屏障走廊、紧凑球场、开阔球场）。格子坐标对应各预设自己的内部网格。
- **作者编辑工具**：`scenes/tools/map_editor.tscn`（`scripts/tools/map_editor.gd`，统一放在 `tools` 目录）不参与比赛加载。单独运行后在网格上先选类型（墙/弹力墙/屏障），下一行选形状（方块/斜面/圆柱/圆角），选中斜面或圆角后用鼠标滚轮切换左上/右上/左下/右下朝向；另有擦除、球重生点与角色重生点工具，用左键绘制、右键擦除。鼠标所在格及镜像格显示当前笔刷的半透明预览。角色重生点标记显示槽位编号：每方独立编号，1 为门将位，我方 1 为玩家；保存时每方只保留排序后的前 3 个。可从地图表切换地图，并可修改宽度/高度后应用尺寸。默认开启“中心对称镜像”，绘制或擦除任一元素时同步作用于绕地图中心旋转 180° 的对应格，斜面与圆角朝向随之翻转；修改尺寸时以左半边为准重建右半边镜像；可手动关闭。保存写回所选地图的 `.tres`；未保存时切换地图或重载会先确认。工具另提供“地图信息”行编辑 ID 与名称；标签按钮打开标签编辑窗口，可在列表中逐个添加或删除多个标签（每个标签构成一个地图池）；并提供新增地图（写入 `scenes/match/maps/` 并追加到地图表）和删除地图（从地图表与磁盘移除，至少保留一张）；新标签只用于地图池筛选，不改变地图数据格式。
- **运行时地形**：`MapTerrain` 按当前预设构建外围墙、内部墙、斜面、圆角墙、圆柱、屏障与弹力墙的可见形状和碰撞：墙类（方块/斜面/圆角/圆柱）在碰撞层 1；屏障在碰撞层 4（掩码值 8）；弹力墙同时位于碰撞层 1 与 4。球碰撞掩码为 9（层 1 与层 4），球员掩码为 1，因此墙类与弹力墙同时阻挡球员与球，屏障只阻挡球。屏障使用半透明占位色、墙沿用黑色、弹力墙暂时使用粉色纯色块；方块为整格，斜面为三角形，圆角墙为四分之一圆多边形，圆柱为圆形，均只生成对应形状的碰撞；球撞弹力墙后反射并按 `Ball.bounce_wall_speed_bonus` 加速。
- **重生点几何**：`Pitch` 按预设尺寸计算场地后，球重生点优先使用 `ball_spawn_cells`（每次开球随机选一个），角色重生点优先使用 `character_spawn_cells` 的左右半场分配结果；没有手动数据或槽位不足时回退到原有默认位置。
- **尺寸与几何**：`Pitch` 按预设的 `width_cells`/`height_cells` 计算内部场地矩形，并重新定位球门、球重生点与双方重生点；球门纵向长度取 `goal_length_cells`、中心上下偏移取 `goal_offset_cells`、最大生命值取 `goal_health`，并同时配置两个球门的 `Goal.configure()`。球门中心位于场地内侧边缘外半个球门宽度处，球门本体直接占据外围墙环的开口格并紧贴场地边界；`TerrainMap.outer_bounds` 与 `field_bounds` 相同，球员可站立/寻路边界不再向场外扩一格。外围墙环和球门开口由 `MapTerrain`、`TerrainMap` 按同一预设的 `get_perimeter_wall_cells()` 重建，场景里的旧固定尺寸外墙 `TileMapLayer` 在运行时清空并隐藏；`MapPreview` 与地图编辑器也使用相同的球门几何，编辑器图示中的球门矩形即实际位置。AI 网格随场地尺寸变化。
- **当前地图**：`Pitch` 在挂载前由 `flow` 调用 `configure_map()` 接收当前预设；直接打开 `pitch.tscn` 时使用地图表中的 `wide_court` 作为调试默认地图。
- **选择与显示**：每场进入准备阶段前，流程层按 `RunState.map_pool_tag` 从 `MapTable.get_maps_by_tag()` 过滤出候选地图（空标签时退回全部地图），再推进 Run 的独立地图随机流取得预设；准备界面显示地图名称（`match_prepare` 的 `MapLabel`）并由 `MapPreview` 绘制略缩图与可点击的双方角色重生点，开始比赛时同一预设交给球场。指定池为空时报错，不跨池抽取。
- **AI 地形查询**：AI 通过 `TerrainMap` 与 `WorldView` 查询球员可走层（墙类方块/斜面/圆角/圆柱与弹力墙阻挡，屏障不阻挡）和球可通层（三种材质的所有形状都阻挡），不直接访问地形节点；斜面、圆角墙与圆柱按几何判断，球路预测会把弹力墙反射后的固定加速计入；详见 7.12。
- **当前限制**：准备阶段用略缩图展示地图，不显示实时单位；连续抽到同一地图允许；镜头没有按地图尺寸自动缩放（当前预设都在固定视野内）。

## 4. 比赛状态

| 状态 | 进入条件 | 行为 | 退出 |
| --- | --- | --- | --- |
| `KICKOFF` | 开场/进球后 | 站位、球在重生点、禁止得分、短暂倒计时 | 倒计时结束 → `PLAYING` |
| `PLAYING` | 开球完成 | 计时、移动、碰撞、踢球、得分 | 进球 → `GOAL`；时间到 → `ENDED` |
| `GOAL` | 有效进球 | 停止/减弱模拟、展示反馈、禁止再次得分 | 停顿结束 → `KICKOFF` |
| `ENDED` | 时间到/胜负条件 | 停止模拟、展示结果、等待返回 | 玩家确认 → Hub |

规则：

- 状态只能由比赛控制器切换；球员/球不得自行改状态。
- `GOAL` 和 `ENDED` 中不得再改变比分。
- `ENDED` 后玩家输入不再影响球/球员。
- 开球保护窗口内，球门传感器不触发。
- 状态切换要清理上一状态的临时计时器/锁，避免“进球后还在计分”。

当前实现：还没有显式的 `KICKOFF/PLAYING/GOAL/ENDED` 状态机；只有“开球/进球演出中（回位、慢动作、倒计时）”与“已结束”两个内部标记，开球与进球演出见 3.8、3.9。准备与结算界面由 `flow` 负责，不属于比赛内部状态。

## 5. 操控

### 5.1 玩家可控范围

- 只控制玩家本人；外场队友不可直接控制。
- 首版不支持切换球员、不给队友下实时指令。
- 守门员活动范围：己方禁区或己方半场（具体边界在实现时确认）；当前玩家可自由移动，未被限制。
- 当前只实现了玩家（`Player`）的键鼠操控，见 5.2；其余球员没有直接操控。

### 5.2 输入（玩家，已实现）

| 输入 | 行为 | 约束 |
| --- | --- | --- |
| WASD / 方向键 | 玩家移动 | 八方向；当前没有活动范围限制 |
| 鼠标左键 | 击打 | 方向指向鼠标；受攻击范围与击打冷却约束 |
| 鼠标右键 | 第一技能（Alex 当前为飞弹） | 按住显示半透明预览，松开时按鼠标方向释放；冷却或持续生效中预览为灰色，就绪后恢复彩色；受该栏位技能冷却约束；空栏位不生效 |
| Shift | 第二技能（Alex 当前为重拳） | 按住显示半透明预览，松开时按鼠标方向释放；冷却或持续生效中预览为灰色，就绪后恢复彩色；受该栏位技能冷却约束；空栏位不生效 |
| 冲刺/扑救 | 短距离快速位移 | 【基线提案】冷却、方向锁定、有失位风险 |
| 返回 | 不直接在比赛中返回 | 结果面板待实现 |

规则：

- 输入只在 `PLAYING` 生效；状态机尚未实现，当前开场倒计时、慢动作结束后的复位阶段与开球倒计时期间单位物理处理暂停，玩家输入不生效；进球慢动作期间物理继续按缩放时间运行，其余时间正常响应输入。
- 冲刺不能无限连按；冷却期间输入无效（未实现）。
- 击打方向由鼠标决定，球只需要在攻击范围内。
- 技能没有使用次数限制，冷却中按键无效；开球或进球不重置技能冷却（D-046）。
- 守门员活动范围是未决项，当前玩家可自由移动。
- 移动不依赖鼠标；鼠标只用于击打与技能方向。

### 5.3 手感目标

- 横移跟手，覆盖门宽的大部分。
- 冲刺有明确前后摇，扑救成功有强反馈。
- 出击是风险决策：离开门线可能被吊射。
- 不要求“真实足球门将”的复杂动作，优先可读与可操作。

## 6. 球物理

### 6.1 基本规则

> 当前已实现的部分（固定减速、撞墙反弹、重定向、回重生点）见 3.4；以下为完整目标。

- 球是动态体：位置、速度、半径、弹性、阻尼、最大速度。
- 无重力（俯视）；球不会自然下落。
- 球撞墙/门柱时按碰撞法线反弹；球员与球不做实体碰撞，触球只通过攻击范围内的击打（D-030）。
- 球员的击打改变球的速度与方向；攻击力影响击球初速，普通击打初速还受独立的绝对球速下限约束，不关联跑速（D-029、D-092）。
- 球速随时间阻尼下降；过低时可被球员重新击打。
- 球不能穿过正常碰撞的墙与门柱；高速时使用连续碰撞或足够小的物理步长，避免隧穿。

### 6.2 踢球

> 当前实现是 3.5 的“击打”式踢球：攻击范围与球重合时由 `Unit.try_strike()` 直接重定向球。玩家（`Player`）的击球方向由 D-015 定为指向鼠标；普通球员默认指向球。以下接触冲量、朝球门方向扰动等仍是完整目标。

- 球员与球接触时可施加一次“踢球冲量”，有冷却。
- 踢球方向：AI 按场上局面在射门、传球、解围/推进之间选择（见 7.11）；玩家仍指向鼠标。
- 攻击力属性影响初速；控球属性影响方向稳定性/冷却。
- 同一球员不能每帧重复施力；同一球不能被多个球员同帧叠加成异常速度。
- 球速有上限；反弹后也要钳制。

### 6.3 防卡死

- 球长时间低速且无有效接触：轻推或重置到中心。
- 球卡在墙角/门柱缝隙：允许位置修正或重置。
- 球员堆叠：软排斥/站位约束；不要用硬碰撞把球挤穿墙。
- 球飞出场地：视为物理异常，重置并记录警告（不崩溃）。

### 6.4 物理与表现分离

- 球的碰撞半径与视觉半径可以有细微差异，但不能影响可读性。
- 不在物理帧里做重 UI/粒子；反馈可以异步/延迟。
- 物理参数集中在比赛配置/场景中，不散落在多个脚本。

## 7. AI 行为

> **效力**：D-030～D-032 已确认为正式前提（挡球只靠范围击打、AI 可读取球速并允许预测、首版起区分职责）；7.1～7.4 是行为草案，7.5～7.10 是实现方案基线提案，7.11 记录已实现部分。P0～P3 已实现，P4 未实现。

### 7.1 总体

- AI 队友与对手使用同一套基础行为，通过队伍方向、职责、战术、难度参数区分。
- AI 可读取球的位置与速度，并允许预测球路（D-031）；不读取玩家输入。预测精度与反应延迟由可调参数约束。
- AI 的失误来自反应、站位、属性，不来自随机送分。
- 首版按“追球 + 阵型点 + 避让 + 踢球”实现；地形版本按 7.12 的地图查询与寻路（已实现基础版）。

### 7.2 角色行为

| 角色 | 近球 | 无球 | 约束 |
| --- | --- | --- | --- |
| 门将 | 封堵/解围 | 门线横向跟随球 | 不轻易离开禁区 |
| 后卫 | 抢断/解围 | 保护中路、盯防最近威胁 | 不盲目压过中线 |
| 中场 | 争二点球、分球 | 连接前后场、保持阵型 | 不长期贴边 |
| 前锋 | 射门/抢点 | 跑身后、拉开宽度 | 不回本方禁区 |

> 首版实际启用的职责见 7.7（按出生点槽位，仅门将与前锋）；后卫、中场为后续扩展。

### 7.3 队伍协作

- 同一队同时只有 1～2 人上抢；其余保持阵型。
- 主追球者由距离/职责/战术决定，不能每帧反复切换导致抖动。
- 丢球后最近本方球门的球员优先回位。
- 队友之间保持最小间距，避免全部挤在球上。
- 战术影响：进攻更前压、防守更回收、逼抢更积极/更保守。

### 7.4 难度

- 难度通过反应延迟、站位质量、射门精度、对手属性提升。
- 不直接削弱玩家守门员。
- 难度上限要保证玩家有扑救空间；不能被 AI 每脚必进。
- 对手强度与 Run 场次挂钩；具体曲线待调参。

### 7.5 已确认前提

- 挡球与触球只靠攻击范围内的击打；球员与球没有实体碰撞（D-030）。
- AI 可以读取球的位置与速度，并允许据此预测球路（D-031）。
- AI 从首版起区分职责（D-032）。

### 7.6 实现方案【基线提案】

- **稳定契约、可替换策略**：对外只依赖 `WorldView`（只读世界快照）与 `Intent`（移动方向、是否击打、击打方向）；状态机、效用评分等策略可在内部替换，`Unit`、`Pitch` 与场景不为更换策略而重写。
- **分层**：`Pitch` 管规则、冻结与生成；`TeamAI` 管主追球者、职责与阵型；`AiController` 管单个球员的目标与状态；`Unit` 只执行移动和击打。
- **生命周期**：只在比赛允许行动时思考；倒计时、回位、慢动作与结束阶段不产生意图；重新开球清空 AI 意图与状态；不新增 Autoload、事件总线或第三方插件。
- **信息边界**：AI 只通过 `WorldView` 读取球、双方球员、球门与自身/队伍信息；不读取玩家输入；不直接访问其他节点的内部状态。
- **踢球接口**：AI 需要能指定击打方向；击打仍受攻击范围、攻击力与冷却的既有约束。
- **参数归属**：AI 的可调参数用 `@export` 挂在对应场景节点；随机来源由外部注入，便于复现同一决策。

### 7.7 首版职责【基线提案】

- 职责按出生点槽位划分：靠近本方球门的中间槽位为门将；上、下前场槽位为前锋。
- 我方各槽位的单位由 `RunState.lineup` 决定：玩家固定在我方门将位（槽位 0）并由玩家操控，不由 AI 接管；两个前锋位的非空槽位由 AI 接管，空位置不生成单位；敌方 3 人为 1 名门将和 2 名前锋。
- 门将：在门线附近站位，随球横向移动，用攻击范围击打封堵或解围，不轻易离门。
- 前锋：争抢、射门、接应和回位；互相避让，不全部堆在球上。
- 后卫、中场等更多职责不在首版启用；后续如加入，沿用同一分层与接口。

### 7.8 决策与移动【基线提案】

- `TeamAI` 按距离、角度、职责与战术评分选出主追球者，并用保持时间或“明显更优才换人”的规则避免抖动。
- 单个 AI 用有限状态机（追球、射门、回位、接应、避让）配合效用评分选择目标；状态切换要避免来回抖动。
- 移动采用转向：朝目标点 seek，并与其他球员保持 separation；地形版本使用 7.12 的玩家可走层与 A* 寻路，卡墙时做简单脱困。
- 球路预测：用球的位置、速度与固定减速估算拦截点或第二落点；预测误差与反应延迟由 AI 参数控制。
- 难度通过反应延迟、走位质量、瞄准误差与对手属性体现，不直接削弱玩家；首版不引入复杂传球网络。

### 7.9 实施切片【基线提案】

| 切片 | 范围 | 完成判据 | 状态 |
| --- | --- | --- | --- |
| P0 接口与生命周期 | `WorldView`、AI 意图、指定击打方向、按槽位挂接职责、冻结/重置时停用 AI | 倒计时/结束期间 AI 不行动；玩家操控与已有比赛流程不受影响 | 已实现，headless 只读验证通过 |
| P1 单个 AI 闭环 | 1 名前锋追球、预测拦截、射门 | 实际对战中能稳定追到球并把球踢向对方球门，不乌龙、不卡墙 | 已实现，待试玩验收 |
| P2 职责与协作 | 门将和前锋职责、回位/接应、主追球者选择与避让 | 不全员围球、不反复换追球者、门将不轻易离门 | 已实现（基础版），待试玩验收 |
| P3 难度与调参 | 反应延迟、预测/瞄准误差与对手强度 | 玩家仍有扑救空间，难度可调且可复现 | 已实现（敌方参数化、默认中性），待试玩调参 |
| P4 战术接入 | 战术影响前压/回收与逼抢强度 | 战术差异可感知；战术数据就绪后实施 | 未实现 |

- 每个切片都能实际对战验证、单独提交、整片回退；AI 实现使用独立功能分支，切片之间不混入无关改动。
- P0 不写 AI 策略，先保证接口、生命周期与可调试性，再叠加行为。
- 策略效果不理想时只替换控制器内部，不回写 `Unit`/`Pitch`；机制需要变化时按正式决策流程停下确认。

### 7.10 验证与观测【基线提案】

- AI 效果主要靠实际对战观察与调参验证；headless 只用于只读加载与静态检查，不用自写脚本模拟输入或对局（除非另行授权）。
- 提供可开关的 AI 调试显示：当前职责、状态、目标点与主追球者，便于判断抖动、堆叠、卡墙和乌龙；调试显示不进入正式 HUD 设计。
- 每个切片先记录观察到的具体问题再调参，不靠一次性感觉定稿。
- 未定项：7.7 的槽位职责映射细节、后续职责扩展、战术如何影响 AI、难度曲线、是否需要自动批量对战验证（需另行授权）。

### 7.11 当前实现（已实现）

- 脚本：`scripts/match/ai_intent.gd`、`world_view.gd`、`ai_controller.gd`、`team_ai.gd`；`pitch.gd` 装配控制器并每物理帧驱动。
- 生命周期：AI 只在 `ai_enabled` 且未处于开球重置、进球慢动作、结算时更新；其他阶段清空 AI 意图并让 AI 单位停下，玩家输入不受影响。
- 职责：按出生点槽位挂接；我方非玩家单位与敌方均按槽位挂接 AI，玩家本人的单位不挂 AI，空位置无单位，见 3.3.2。
- 决策：`TeamAI` 只在前锋中选主追球者，使用保持时间与切换评分优势；主追球者预测球路并追球，副前锋按前插接应、抢二点/抢点、回收保护三种职责选位，门将按球距与威胁动态选择纵深并封住球门到球的连线。
- 踢球方向：进入攻击范围后，`AiController` 在射门、队友传球、边路空当（解围/推进）与强突候选中按前进收益、远离本方球门、线路与落点安全度评分选向；评分偏进攻，前进收益权重大于安全与落点权重，射门有最高类型加分，且离对方球门越近按 `ai_shot_proximity_bonus` 增加越多，传球不加基础分、并在没有明显向前优势时让位于空当推进；`ai_shot_range` 内的非门将才考虑射门，`ai_pass_range` 内的队友才作为传球候选，`ai_kick_lane_clearance` 决定线路与落点的安全间距；守门员不选择射门候选，但其传球/解围方向可直指对方球门（D-039）；任何 AI 都不选择直指本方球门的方向；瞄准误差仍按敌方参数叠加。
- 强突候选：前场对手所在位置可作为踢球目标，即使该方向会被对手挡住；该候选仍按低线路/落点安全度受罚，只在没有更安全角度时作为有风险的推进或射门选择。评分只读取单位位置与地形，不读取或推算对手攻击冷却，因此是否成功突破取决于实际比赛中的冷却与失误。
- 出脚时机与触球质量：球进入攻击范围后 AI 不再立即出脚；至少等待 `ai_contact_min_time`，随后优先等球进入攻击范围的舒适核心且球路稳定度达到 `ai_contact_stability_threshold`，或球开始向外飞离时出脚，最多等到 `ai_contact_max_time`。出脚时按球路稳定度、球速与球在攻击范围中的位置计算触球质量；质量低时叠加方向误差并降低击球力量，质量高时接近正常。球路稳定度由 `Pitch` 按近期是否突然变向（反弹或被踢）计算并通过 `WorldView.ball_path_stability` 提供；该层不读取对手攻击冷却，玩家输入不经过此层。
- 反应：`Unit.try_strike()` 发出 `struck` 信号，`Pitch` 在真正踢中球时递增 `ball_event_id`，并用 `WorldView.ball_last_kicker` 标记踢球者；各队 AI 控制器在自己的更新中检测事件，按 `ai_reaction_time` 加按出生点槽位、职责、队伍生成的确定性错开量延迟响应，反应期间沿用上一帧移动方向且不重新选位或击打。踢球者本人知道自己的出球方向，不进入反应延迟，下一帧即可按新球路行动；其他单位仍按延迟响应。不使用随机数，也不读取对手冷却。
- 副前锋职责：`AiController._support_mode_for()` 按球权倾向与球在进攻方向上的进度判断，对手在本方半场更接近球时回收，球进入进攻半场且球速较快或位置较深时抢二点，其余时间前插。前插按 `ai_support_depth_fraction` 与 `ai_support_advance` 取较大值决定深度，按 `ai_support_width_fraction` 生成三个横向通道，按前进收益、与队友间距、落点空当、传球线路与本方球门安全度评分选点；抢二点站到对方球门前并跟随球纵向位置；回收退到球与本方球门之间并向中路靠拢。目标按 `ai_support_hold_time` 保持，避免每帧抖动。
- 门将站位：`AiMovePolicy._update_goalkeeper()` 不再从出生点单向向前压；纵深由球到本方球门线的距离乘 `ai_keeper_depth_ratio` 得到，并受 `ai_keeper_advance_limit` 限制；球朝本方球门运动时按 `ai_keeper_threat_depth_scale` 向门线回收，但球已远到纵深被限制在最大前压边界时不再按球速回收，避免在防守边界来回抽动。横向取球门中心到球连线在当前纵深的交点，并限制在 `ai_keeper_lane_limit`。目标每帧重算，门将按距离比例平滑减速接近目标，不设置额外保持时间；球越过门将到身后时，先判断能否短距离接到，接不到才退到门线附近。
- 门将接球与射门预判：若球可通过短距离移动接到，且接球点距离本方球门线不超过 `ai_keeper_challenge_depth`、从当前位置移动不超过 `ai_keeper_challenge_range`，门将优先去接球，而不是先退到门线沿球路后退；该判断先于射门预判，对球在门将前方或身后都生效，主动接球仍受预测误差影响。球在门将身后朝本方球门运动时，不再一律放弃接球：只要门将按预测能在球越过门线前触到接球点，就先去接球；来不及才退到门线封堵，不沿球路向球门方向倒追射门。若预测球会飞入球门开口，则退到门线对应拦截点；预测只按球速与减速计算，地形遮挡或球会先停下时不算射门。
- 门将出球线路：门将的空当候选除了向前通道，还包含与球同深的上下侧向、向前斜向、深斜向和回撤斜向出口；评分时线路与落点安全度权重按 `ai_keeper_route_safety_weight` 放大，因此前方线路被挡住或对手贴近时，会优先选择上下或斜向的安全出球方向，而不是继续直向前。门将仍不选择射门候选、不直指本方球门，传球候选与线路过滤共用同一套规则。
- 避让：单位之间按 `ai_separation_distance` 做软避让；移动目标被约束在 `field_bounds` 内。
- 接口：`Unit.try_strike(direction, power_scale)` 可指定击打方向（零向量沿用默认）与击球力量倍率（默认不改变玩家手感）；`Unit.struck(striker, hit_ball)` 供 `Pitch` 记录球事件；`WorldView` 提供 `ball_event_id`、`ball_path_stability`；新增 `has_ball_in_attack_range()`、`get_attack_radius()`；`Ball.get_radius()`。
- 调试：`Pitch.ai_debug_enabled` 为真时在左下角显示玩家当前两个技能，以及每个 AI 的职责、状态、主追球者标记、目标点与技能栏位可用性；状态包含追球/前插/抢二点/回收/守位/出击/接球/退防/反应中/冷却/等球/等击球点以及踢球决策类型（射门/传球/强突/解围/推进），出脚时附带触球质量百分比；装备飞弹的 AI 行下方显示当前技能判断（未发原因或已发评分），并在技能栏位文本中保留最近一次技能决策；默认关闭，运行中按 O 键切换（`Pitch._unhandled_input()`，不新增输入映射）。调试显示开启时 Alt+滚轮循环切换玩家第一技能栏，规则见 3.5.2；见 `Pitch._setup_ai_debug()`。
- 难度与调参（P3，仅敌方）：`Pitch.ai_enemy_reaction_time` 控制敌方 AI 决策刷新间隔，间隔内沿用已有移动/击打意图；`ai_enemy_prediction_error` 按比例低估球速；`ai_enemy_aim_error_radians` 给射击方向叠加随时间确定性摆动的误差；`ai_enemy_stat_scale` 在生成敌方时缩放移动速度与攻击力。默认中性，不改变基础行为；不使用随机数，相同参数下可复现；我方 AI 队友不随这组参数变弱。
- 可调参数（挂在 `Pitch`）：`ai_enabled`、`ai_control_player`、`ai_chaser_hold_time`、`ai_chaser_switch_margin`、`ai_separation_distance`、`ai_keeper_lane_limit`、`ai_keeper_advance_limit`、`ai_keeper_depth_ratio`、`ai_keeper_threat_depth_scale`、`ai_keeper_challenge_range`、`ai_keeper_challenge_depth`、`ai_keeper_route_safety_weight`、`ai_support_advance`、`ai_support_depth_fraction`、`ai_support_width_fraction`、`ai_support_cover_fraction`、`ai_support_rebound_depth_fraction`、`ai_support_hold_time`、`ai_shot_range`、`ai_shot_proximity_bonus`、`ai_missile_min_ball_score`、`ai_missile_enemy_ball_range`、`ai_pass_range`、`ai_kick_lane_clearance`、`ai_contact_min_time`、`ai_contact_max_time`、`ai_contact_core_ratio`、`ai_contact_stability_threshold`、`ai_contact_quality_error_radians`、`ai_contact_quality_power_min`、`ai_ball_speed_reference`、`ai_reaction_time`、`ai_reaction_spread`、`ai_prediction_horizon`、`ai_prediction_step`、`ai_debug_enabled`、`ai_enemy_reaction_time`、`ai_enemy_prediction_error`、`ai_enemy_aim_error_radians`、`ai_enemy_stat_scale`。
- 当前限制：P4 战术接入、难度曲线（与 Run 场次挂钩）与自动对战评估未实现；球路预测按网格近似内部墙/屏障/弹力墙反弹（弹力墙计入固定加速），忽略球门开口与击破；实际手感需试玩调参。

### 7.12 地形下的移动与踢球（已实现，基础版）

- **地形查询**：`Pitch` 按选中预设构建 `TerrainMap` 并交给 `WorldView`；AI 通过 `WorldView` 查询球员可走层（墙类方块/斜面/圆角/圆柱与弹力墙阻挡、屏障可通过）和球可通层（三种材质的所有形状都阻挡），不直接访问 TileMap 或地形节点。
- **移动**：`AiController._set_move_target()` 先做直线可达检查；不可直达时用 `AStarGrid2D` 寻路，并把最远的可见路点作为移动方向；屏障不参与球员寻路，弹力墙参与，单位间软避让保留。含墙类或弹力墙斜面/圆角/圆柱的地图使用细分导航网格，其他地图保持整格网格；当前未按单位体型膨胀，也未做路径缓存。
- **寻路坐标**：每个预设使用自己的 `width_cells` × `height_cells` 网格（32 像素格）；无墙类或弹力墙曲面/斜面的地图用整格网格，含墙类或弹力墙曲面/斜面的地图在每个格内细分导航网格，子格中心落在墙类方块、斜面、圆角、圆柱或弹力墙形状内时视为阻挡；斜向寻路不穿角；目标落在阻挡子格时改去最近的可行走子格。
- **踢球方向**：`AiController._can_kick_toward()` 先用 `WorldView.has_ball_line()` 检查球到目标的直线是否被整格墙、屏障、弹力墙或斜面/圆角/圆柱几何阻挡，以及目标球门是否从门开口可达；被挡的候选不进入评分。所有候选都被挡时，`_fallback_space_target()` 绕球一周寻找可通方向。
- **拦截预测**：`WorldView.find_intercept_position()` 在矩形边界反弹之外，按格近似处理内部墙/屏障/弹力墙反弹，斜面与圆角墙按多边形边法线反弹，圆柱按圆形法线反弹，弹力墙类形状反射后计入固定加速；仍忽略球门击破与球门开口，也不按球的真实半径做精确碰撞。
- **查询成本**：当前每次 AI 决策按需计算格线检查与 A*，未做路径缓存；当前地图规模较小，先采用简单实现，后续有需要再优化。
- **当前限制**：准备阶段显示地图名称与略缩图（含预设的球门长度与上下偏移）；当前地形只提供阻挡与弹力墙加速，没有泥地、冰面等其他速度或代价修正；AI 尚不做利用地形的战术规划；斜面/圆角/圆柱寻路按细分网格子格中心近似，不等同于精确的单位碰撞通行性。

### 7.13 AI 技能接口（S0，已实现）

- 定位：这是“AI 使用技能”的接口与观测切片，只打通意图、快照与施加链路；S0 本身不含技能策略。飞弹策略由 7.14（S1）接入，重拳、加速、跳跃、屏障由 7.17（S2）接入（D-051、D-052、D-056）。
- 意图：`AiIntent` 新增 `skill_slot`（技能栏位，-1 表示不使用）与 `skill_direction`（零向量沿用 `Unit` 默认朝向），随 `reset()` 清空。
- 快照：`WorldView.UnitSnapshot` 新增 `skill_ids`、`skill_names`、`skill_cooldown_left`、`skill_active`（与 `Unit` 技能栏位同索引）及 `action_locked`、`skill_use_blocked`、`invulnerable`、`rocket_charge_carrying`、`rocket_charge_capture_start`、`rocket_charge_capture_distance`、`rocket_charge_capture_half_width`、`rocket_charge_capture_length`；由 `Pitch._build_world_view()` 从 `Unit` 的公开只读接口填充，AI 不直接访问节点内部状态。
- 施加：`Pitch._apply_ai_intents()` 在移动与击打之后读取技能意图，调用 `Unit.try_use_skill(slot, direction)`；与击打相同，无论成功与否本帧只尝试一次并清空技能意图。冷却、行动锁定、冻结与重置规则仍由 `Unit` 与现有生命周期统一处理。
- 调试：`AiController` 以快照的栏位数据计算每个已装备技能的可用性，`debug_skill_state` 列出“就绪”或不可用原因（跳跃中、行动锁定、生效中、冷却秒数）；`Pitch` 的 AI 调试行在职责、状态、目标点后追加该文本，空栏位不显示，两个栏位都为空时显示“无技能”。
- 当前限制：S0 本身没有技能价值评分、目标与方向选择、地形/线路检查、队伍技能机会分配、敌方难度参数接入与反应延迟约束；飞弹的评分、目标与线路/预测已由 7.14 接入，其余四个技能的决策已由 7.17 接入。

### 7.14 AI 飞弹（S1，已实现）

- 定位：在 7.13 接口上接入第一个会实际释放的技能——飞弹；AI 与玩家共用 `Unit.try_use_skill()`，不改动技能资源数值与判定（D-052）。其余四个技能统一走 7.17 的同一套评估与记录。
- 接口：`WorldView.UnitSnapshot` 新增 `velocity`、`body_radius`、`skills`（与栏位同索引的只读技能定义引用）；`WorldView.predict_ball_position(time, velocity_scale)` 返回球经过指定时间后的预测位置，与既有拦截预测共用球路模拟。
- 触发前提：AI 处于可决策阶段且不在个人反应时间内，飞弹栏位通过 7.13 的硬门槛；飞弹与普通击打、其他技能一起按 7.21 的收益统一择优，不再因为球在攻击范围、队友在击球范围或在编队中的评估顺序而直接跳过。
- 目标比较：同时评估“命中球形成射门/推进/解围”的球路收益与“命中敌方角色”的伤害/干扰收益，分别与各自收益线比较后取最优；每帧最多写入一个技能意图。`ai_missile_min_ball_score` 是击球类候选的最低收益线。
- 球路评估：在 `ai_prediction_horizon` 与飞弹最大射程内，用球的位置预测做固定点迭代求最早相遇点，飞弹从施放者直线飞向该点；命中后球沿该方向按技能资源的击飞速度移动。`_evaluate_ball_skill_route()` 只接受射门、有效向前推进或危险区解围；没有明确收益的触球（包括回敲到己方半场）不发；方向直指本方球门、线路上被地形或敌方角色遮挡、或预测无法收敛时不发。
- 敌方目标评估：按目标当前速度预判移动并求提前量，跳跃空中目标不考虑；线路上被其他敌方角色或球遮挡时不发。收益由 `_evaluate_enemy_skill_advantage()` 按伤害比例、争球、球门威胁、门前压制、残血/失衡/眩晕窗口评分；`ai_missile_enemy_ball_range` 只作为争球区域的收益权重，区域外的敌人仍可因伤害或威胁价值被选中。
- 预测与难度：球路与目标预判复用现有 AI 预测模型；敌方难度参数 `ai_enemy_prediction_error` 用于缩放球速与目标速度的预判，`ai_enemy_aim_error_radians` 叠加在发射方向上；个人反应延迟与队伍决策间隔与现有踢球决策共用，不使用随机数。
- 调试：AI 调试行在技能栏位可用性之后保留最近一次技能决策，例如 `飞弹·射门·球(2.05)` 或 `飞弹·打失衡·敌(1.62)`，重新开球时清空；7.13 的技能栏位可用性文本继续显示就绪/冷却/行动锁定。
- 当前限制：未实现队伍级技能机会分配与冷却保留策略；球路、反弹与移动目标的预测仍是近似模型，实际命中受物理碰撞与对手移动影响。
- 观测：每个装备飞弹的 AI 的当前技能判断与最近决策事件记录在 7.15，作者观察场见 7.16。

### 7.15 AI 技能决策日志（已实现）

- 定位：补齐“AI 为什么用或不用技能”的观测，不改变技能策略与数值（D-054、D-056）。对装备了任一技能的 AI 都产生决策记录；未装备技能的 AI 不写判断与事件。
- 当前判断：`AiController.debug_skill_decision` 每次评估后刷新，按技能栏位顺序拼接每个已装备技能的摘要。成功执行时为 `技能名[目的] 已发:目标(收益)`，例如 `飞弹[射门] 已发:球(2.05)`；未执行时为 `技能名 未发(原因)`，原因包括反应中、栏位不可用、线路被挡住、收益不足、本帧选择普通击打（`outbid_by_strike`）、本帧选择队友击球（`outbid_by_teammate`）、本帧选择其他技能更优（`outbid`）等。
- 事件：某技能成功释放或“未发原因分类”变化时追加一条事件；相同原因逐帧不重复记录。事件包含 AI 活动时间、单位名、队伍、职责、技能名、是否释放、目标、目的（`purpose`）、原始收益（`score`）、阈值/最低收益线（`threshold`）、原因码与原因文本；成功事件另含权重后收益 `weighted_score`、原始收益 `raw_score` 与决策温度 `temperature`（见 7.22）。`Pitch._collect_ai_skill_events()` 每帧收集各控制器的事件，内存中最多保留 `AI_SKILL_EVENT_LIMIT` 条；`Pitch.get_ai_skill_events()` 返回副本。重新开球时清空控制器的待发事件与各技能的去重键，但保留 Pitch 已收集的历史；重开观察场时随新 Pitch 一起清空。
- 接入：`Pitch.get_ai_skill_observation_lines()` 返回带技能栏位的 AI 的状态、目标、技能栏位可用性、上次技能、当前判断与性格/温度摘要，供观察场面板读取；`ai_debug_enabled` 的调试文本也会在对应 AI 行下方追加“判断 …”与性格/温度行。
- 限制：日志只在内存，不导出、不做统计；时间戳为 AI 活动时间（不含倒计时、慢动作与暂停）；原因分类不变而具体评分变化时，日志不追加新事件，实时判断仍显示最新评分。

### 7.16 AI 观察场（作者工具，已实现）

- 定位：`scenes/tools/ai_observation.tscn`（`scripts/tools/ai_observation.gd`，与地图编辑器统一放在 `tools` 目录）是独立运行的作者工具，用于稳定观察 AI 技能决策；不参与 `flow`、`run` 或结算，不改正式 HUD、输入映射与数值（D-054、D-055、D-074）。
- 配置：地图与双方阵容都可在“对局配置”浮层中选定。地图下拉列出地图表中的全部地图，默认标准球场（D-074）；我方与对手各 3 个槽位（门将/玩家位、前锋1、前锋2）都可从角色模板表换人，允许重复角色；对手还可用下拉套用预设队伍，手动改任一对手槽位后回到“自定义”。“应用并重开”按所选地图与阵容重建；打开浮层时自动暂停，关闭或应用后还原此前暂停状态，取消不改动地图与阵容选择。
- 规则复用：直接实例化同一个 `pitch.tscn` 与 `AiController`，比赛、技能、AI 规则与正式比赛一致；观察场只替换输入来源与界面。观察场不使用 RunState，而是用内存中的 `TeamPreset` 配置双方：我方经 `Pitch.configure_observation_own_team(team)` 按槽位生成，对手经 `Pitch.configure_opponent_team(team)` 生成；不写回正式数据。地图经同一个 `Pitch.configure_map(map_preset)` 交给球场，尺寸、地形、球门与重生点随所选预设重算。重开时移除旧 Pitch 并创建新 Pitch，保留当前地图、阵容、暂停状态与速度。
- 全 AI 接入：`Pitch.ai_control_player`（默认关闭）开启后玩家单位不读取键鼠输入并挂 AI 控制器；`Player.input_enabled`（默认开启）控制玩家单位是否读取键鼠输入。正式流程保持默认值。
- 控制：右上角按钮暂停/继续、单步、速度循环与重开，不使用新增输入映射。暂停使用场景树暂停，观察界面与按钮在暂停时仍处理；单步在暂停时只推进一步物理帧；速度通过 `Pitch.set_observation_time_scale()` 设置并与进球慢动作相乘；重开保留当前暂停状态与速度选择。
- 面板：右上角配置摘要显示当前地图与对手，右侧显示带技能 AI 的实时判断（状态、目标、技能栏位、上次技能、当前判断、性格四轴与当前决策温度）；底部显示最近若干条技能决策事件（时间、队伍/职责、单位、技能、结果或原因），标题栏带“对局配置”按钮。对局先到目标分数结束后冻结并提示重开，不自动开始下一场。
- 隐藏 UI：底部面板标题栏带“隐藏 UI”按钮，隐藏观察界面与球场 HUD（计分板、成员列表、倒计时），只保留“显示 UI”按钮恢复；隐藏期间对局与暂停状态不变，重开或配置应用后仍保持隐藏状态。球场 HUD 的显示/隐藏经 `Pitch.set_observation_hud_visible()` 控制。
- 缩放：观察场打开期间把窗口内容缩放设为 `canvas_items` 并保持宽高比（D-075），窗口任一边拉大或缩小时，观察界面、球场画面与球场 HUD 按同一比例等比放大缩小；窗口宽高比与基准不同时多出的区域留空，不压扁或拉长内容；离开场景时还原窗口原缩放设置，不修改 `project.godot`。
- 限制：地图只能从共享地图表中选择，不支持临时修改地图数据；不做自动批量对战、统计、录像或日志导出；headless 只能验证加载与无脚本错误，面板排版与按钮操作仍需窗口运行确认。

### 7.17 AI 其余技能（S2，已实现）

- 定位：在 7.13 接口与 7.14 飞弹基础上，让 AI 释放重拳、加速、跳跃、屏障（D-056）；与玩家共用 `Unit.try_use_skill()` 与技能表数值，不新增技能或输入映射。
- 共同规则：AI 只在可决策阶段（不在反应计时内）评估技能；所有技能按 7.21 的目的与收益统一择优，每帧最多一个技能意图；空栏位、冷却中、生效中或行动锁定由 7.13 的硬门槛跳过。
- 屏障：球朝本方球门运动、球速达到门槛、球距本方球门不超过 `ai_barrier_threat_distance`，且按施放者位置计算的屏障中心落在来球线路上并会在屏障存在期间被球经过时施放，朝向沿来球速度反向；收益按球距球门的威胁与到达紧迫程度评估，敌方 AI 叠加现有瞄准误差。
- 重拳：对所有敌方目标按技能前摇预判移动落点，位置落在重拳矩形内即进入候选；收益由 7.21 的对敌收益评分决定（伤害/打失衡/争球干扰/保护球门），不再要求敌人与球的距离不超过 `ai_heavy_punch_ball_range`（该参数只作为争球收益权重范围）；跳跃空中的目标不选，收益不足不发。
- 跳跃：当前移动目标与施放者之间没有步行直线通路、且按 `TerrainMap.find_jump_landing()` 计算的落点能把到目标的距离缩短至少 `ai_jump_min_gain` 时进入候选；收益按节省的时间、目标是否在争球/接应点及与对手的抢位差距评估，不足不发；不使用步行寻路，不考虑目标在墙后时的其他路径。
- 加速：当前存在移动方向、且到当前移动目标的距离不小于 `ai_speed_boost_min_distance` 时进入候选；收益按相对步行节省的时间、目标是否在争球/接应点及与对手的抢位差距评估；方向沿用单位朝向，效果结束后由 `Unit` 开始冷却。
- 难度：敌方 AI 的 `ai_enemy_prediction_error` 影响重拳对目标移动的预判与屏障的球路判断；`ai_enemy_aim_error_radians` 叠加在重拳与屏障的施放方向上；不使用随机数。
- 观测：每个技能的当前判断与事件走 7.15 的同一套记录，实时摘要按技能栏位顺序拼接；调试文本“上次技能”显示最近一次成功释放的技能。
- 限制：没有队伍级技能机会分配与冷却保留策略；重拳按单个敌方目标选择，不做多目标评分；跳跃只判断到当前目标的直线收益；屏障只看当前球路，不预判击破球门或球路改变。

### 7.18 AI 新技能（已实现）

- 定位：在 7.13 的接口上接入超新星、爆裂飞弹、钩子、连射、飞踢（D-062）；与玩家共用 `Unit` 的技能判定与数值，不新增输入映射。
- 共同规则：这些技能与其余技能一起按 7.21 的收益统一择优，不再有固定先后或“球在攻击范围就全部让位”；每帧仍最多写入一个技能意图，空栏位、冷却中、生效中或行动锁定由既有硬门槛跳过。
- 超新星：按最大爆炸范围内敌人（后续目标收益打折）与球的球路收益合计，达到收益线才蓄力；蓄力期间若当前爆炸范围已覆盖最近目标或已蓄满，则通过 `AiIntent.skill_release` 松开释放；蓄力中保持行动锁，其他技能不可用；蓄力期间显示当前与最大爆炸范围，便于玩家判断躲避（D-078）。
- 爆裂飞弹/连射：复用飞弹的球路收益与对敌收益，但按技能自身的飞行速度、射程、投射物半径与伤害预判（连射按多发合计伤害折算）；线路被地形或角色挡住、方向指向本方球门或收益不足时不发。
- 钩子：分别计算“把球拉向前场形成射门/推进”的球路收益，以及“把位于自己身后的敌方角色拉离本方球门并造成伤害”的对敌收益，取达标最优者；线路需地形可通，收益不足不发。钩子是远程拉拽技能：先按钩子自身减速飞行的用时预判球或敌方角色的命中点，命中点到施放者的距离须处在有效射程的外半段（不小于有效射程的一半），内圈贴脸距离不释放；瞄准方向指向预判命中点，瞄准线会被其他敌方角色（勾敌方角色时还包括球）先截住时也不发。
- 飞踢：当前球或冲刺距离内任意敌方角色、直线可通且不在普通攻击范围时进入候选；分别按球路收益与对敌收益（伤害/失衡/争球/球门威胁）评分，达标才冲刺；敌人不必贴着球。
- 观测：每个新技能沿用 7.15 的当前判断与事件记录（含目的与收益），实时摘要按技能栏位顺序拼接；调试文本“上次技能”显示最近一次成功释放的技能。

### 7.19 AI 重锤队技能（已实现）

- 定位：在 7.13 接口上接入火箭冲撞、重锤挥击、过载加速、召唤炮台、摆锤击与盾击（D-079）；与玩家共用 `Unit` 判定、技能资源与输入之外的同一套释放链路。
- 火箭冲撞（D-086、D-087、D-094、D-097、D-098）：以撞人为主要用途，起手先遍历有效敌方目标，按目标当前速度预判前摇、加速与全速接触时刻，寻找撞人矩形可覆盖的方向；能撞到人时优先这样释放，不再只看是否拉近球。冲撞中同样按目标速度预判剩余全速路程能否撞到有效目标（已经顶住目标视为能撞到）；能撞到时不主动停下打球，也不使用非近战技能；无位移词条的近战技能仍照常评估并与冲撞并行释放，带位移词条的近战技能被技能硬门槛禁止释放。这里的可撞到判定使用与实际撞人判定相同的放大后矩形（快照中的半宽与长度已包含 `capture_area_scale`）。没有任何可撞目标时保留原有接近用法：球不在攻击范围、移动目标在可冲锋距离内、冲锋能明显拉近距离且进攻方向与直线可通时可释放；冲撞中撞不到人时仍按原逻辑在球进入攻击范围、越过球所在通道或即将越过时通过 `AiIntent.stop_charge` 主动停止，并可尝试其他技能；非近战技能命中触发减速后会实际释放，前摇/蓄力在减速期间完成时等待减速结束立即结算；近战技能不受该等待影响，普通攻击仍不执行击打、只触发主动停止（顶着目标时按提前停止规则击退目标）。冲撞期间仍不转向；冲撞优先于反应延迟处理，避免反应计时错过停止时机。
- 重锤挥击：按前摇预判后落在扇形内的球与任意敌方单位都进入候选，分别计算球路收益与对敌收益（不再优先球或要求敌人贴近球）；摆锤击同理，但要求目标落在自身前方固定距离的圆形内（不以低伤害长条作为施放依据，D-085）。方向性重攻击的击退/击飞方向与玩家一致，均为瞄准方向；收益不足不发。
- 过载加速：热量达到释放门槛、当前存在移动方向且到移动目标的距离达到门槛时进入候选，按 7.21 的位移收益评估（节省时间、争球/接应、抢位差距）决定是否释放；技能栏位硬门槛会显示热量不足与当前热量，热量耗尽后恢复正常并冷却。
- 召唤炮台：没有超过同时存在上限、召唤方向上有可站立落点时，在移动目标方向上寻找落点并按落点对球路封锁、进攻三区压制、本方门前保护的价值决定是否布置；落点解析与玩家预览一致。
- 盾击：球不在普通攻击范围、处于突进距离加攻击范围之内且直线可通时，朝球方向突进，用跟随屏障挡球；收益取“来球威胁/保护球门”与“短突进占到位的位移收益”的较高者，不足不发。
- 观测与清理：这些技能的当前判断和事件沿用 7.15；炮台属于可攻击的临时技能效果，不计入 `world.units` 的主追球选择，普通击打、重击、范围技能、飞弹与飞踢都能对其造成伤害。

### 7.20 技能与 AI 决策模块边界（已实现）

- 定位：按“新增技能只改对应技能的评估与运行时代码”拆分原先集中在 `Unit` 与 `AiController` 的技能专用逻辑；拆分本身不改变技能规则、数值、意图内容或输入。
- AI 技能评估：`scripts/match/ai/ai_skill_evaluator.gd` 定义评估器基类；十六个技能各有一个 `ai_*_evaluator.gd`，只读取 `WorldView`/`UnitSnapshot`，通过控制器的收益评估辅助方法与 `_offer_skill()` 提交带目的/收益的候选，由 `AiController` 统一择优后写入技能意图（D-103，见 7.21）。`AiController.SKILL_EVALUATOR_SCRIPTS` 的顺序只保留为同收益时的稳定顺序与日志拼接顺序；评估器与控制器之间用弱引用绑定，避免引用环。火箭冲撞的持续状态仍在对应评估器的 `update_active()` 中处理。
- AI 走位与普通击球：`scripts/match/ai/ai_move_policy.gd` 的 `AiMovePolicy` 管理门将站位/出击、主追球者追球与副前锋前插/抢二点/回收；`scripts/match/ai/ai_kick_policy.gd` 的 `AiKickPolicy` 管理出脚时机、触球质量与普通踢球方向评分。两者只写入控制器的移动/普通击球意图与调试文本，各自持有短期状态；`AiController` 负责反应计时、调用顺序与技能评估调度。
- 技能运行时：火箭冲撞的冲撞、惯性减速、顶人、被顶关系与撞墙结算已迁入 `scripts/match/rocket_charge_runtime.gd` 的 `RocketChargeRuntime`；跳跃的空中位移、落点、碰撞掩码与无敌状态迁入 `scripts/match/jump_runtime.gd` 的 `JumpRuntime`；飞踢的冲刺位移、逐目标命中记录与结算迁入 `scripts/match/fly_kick_runtime.gd` 的 `FlyKickRuntime`；盾击等短距离突进迁入 `scripts/match/dash_runtime.gd` 的 `DashRuntime`；有时限加速与过载加速的持续效果迁入 `scripts/match/speed_boost_runtime.gd` 的 `SpeedBoostRuntime`；行动锁、蓄力计时、按住/松开与延迟释放迁入 `scripts/match/skill_action_runtime.gd` 的 `SkillActionRuntime`；技能栏位引用、冷却、生效标记、热量与炮台登记迁入 `scripts/match/skill_loadout_runtime.gd` 的 `SkillLoadoutRuntime`。`Unit` 保留原有公开方法并转发，外部调用方与 `WorldView` 快照接口不变。
- 当前边界：技能状态不再存放在 `Unit`；`Unit` 只持有各技能运行时引用、角色基础属性、移动/碰撞/生命、普通击打冷却、击退与失衡等通用状态。`Unit` 仍保留技能释放入口、技能资源激活与调试替换的协调逻辑；具体技能规则在技能资源、效果节点或对应运行时中。

### 7.21 AI 技能目的与收益择优（已实现，D-103）

- 定位：把技能释放从“按固定顺序先满足局部条件就用”改为“先说明目的，再比较收益”；D-104 起再按性格权重与决策温度在合格候选中抽样（见 7.22），仍由 `AiController` 每帧最多写入一个技能意图，执行仍走 `Pitch` 的同一施加链路与全部技能判定/数值。
- 候选与择优：`AiController._offer_skill()` 收集各评估器的候选（栏位、方向、目的、收益、目标、最低收益线、是否处理球、是否松开蓄力）；`_try_use_skills()` 先剔除原始收益低于 `floor` 的候选，再把 `intent.strike` 作为普通击打候选、队友可击球时把“让队友击球”作为击球类候选，按 7.22 的权重与温度抽样一项。候选未选中时记录 `low_value`、`outbid_by_strike`（本帧选择普通击打）、`outbid_by_teammate`（本帧选择队友击球更优）或 `outbid`（本帧选择了其他技能）。
- 击球收益：`_evaluate_ball_skill_route()` 只把三类结果视为有效目的——射门（方向穿过对方球门开口且线路可通，收益随距离衰减）、有效向前推进（取得足够场地进度并进入进攻侧）、危险区解围（球在本方深处且能把球带离本方球门）。没有形成这些收益的触球不释放；回敲、横敲到己方深处的收益为零，不再因为“能打到球”就放技能。击球类候选的收益线取 `ai_missile_min_ball_score` 与统一收益线的较大值。
- 对敌收益：`_evaluate_enemy_skill_advantage()` 以伤害占目标生命上限的比例为基础，叠加目标是否在争球/控球、是否靠近本方球门（保护球门）、是否靠近对方球门（压制防线）、目标残血、一次技能可打至失衡、目标处于眩晕/失衡等收益。`ai_missile_enemy_ball_range` 与 `ai_heavy_punch_ball_range` 只作为“争球区域”的收益权重，不再把区域外的敌人直接排除；跳跃空中目标仍不选，线路/地形/预测与难度误差规则不变。
- 位移收益：`_evaluate_positional_advantage()` 按到当前目标点实际节省的时间、目标是否在球路/争球点、与对手的抢位差距评收益，供加速、过载加速、跳跃、盾击和火箭冲撞的无撞人位移用法使用；原距离门槛（`ai_speed_boost_min_distance`、`ai_jump_min_gain` 等）仍是使用前提。
- 各技能用途：飞弹/爆裂飞弹/连射按球路收益与打人收益比较；重拳/重锤挥击/摆锤击按伤害/干扰等对敌收益选择方向；钩子只对有效射程外半段的预判命中点出手，可为拉球射门/推进，或把球门方向的敌人拉走并造成伤害；超新星按最大爆炸范围内敌人与球的叠加收益决定是否蓄力，范围覆盖有效目标或蓄满时松开；火箭冲撞优先撞人，撞不到时才以位移收益决定是否接近；召唤炮台按落点对球路、进攻三区与本方门前的价值布置；屏障/盾击按保护球门的威胁程度评估。
- 观测：实时摘要与事件在 7.15 的基础上增加目的，例如 `飞弹[射门] 已发:球(2.05)`；事件增加 `purpose` 字段，`score` 为收益值、`threshold` 为该项最低收益线（或比较基准）。行动文本带目的与目标，例如 `飞弹·射门·球(2.05)`、`重拳·打失衡(1.38)`。
- 边界：仍是启发式收益评分，不预测未来全部技能效果；队伍级技能机会分配与冷却保留策略未实现；不新增输入映射、技能数值或 Autoload；随机键的确定性派生规则见 7.22。

### 7.22 AI 性格、决策温度与短期意愿（已实现，D-104）

- 定位：在 7.21 的“目的 + 收益”候选之上，让不同角色对同一局面有不同偏好和不同稳定性，但不改变技能判定、数值、硬门槛与玩家输入。
- 性格数据：`CharacterTemplate` 与 `UnitProfile` 各有四轴 `ai_aggression`（好斗）、`ai_showmanship`（表现欲）、`ai_teamwork`（团队意识）、`ai_composure`（冷静），取值 0..1；`UnitProfile.from_template()` 拷贝，`Pitch._register_unit()` 对 AI 控制器调用 `AiController.configure_personality()` 注入。角色表中每个角色有独立取值；玩家本人不进入 AI 控制器时不使用性格。
- 目的权重：`AiController._personality_multiplier()` 按目的应用小幅倍率（约 0.72..1.35）。好斗提高打血量/打失衡/追击/压制防线/争抢干扰与争抢球权/抢占球权；表现欲提高射门、范围爆发及用技能的吸引力并降低普通击打吸引力；团队意识提高解围/保护球门/挡球保护/回防、接应/前插/回位与“团队让球”；冷静在攻击性目的与防守/接应目的上做小幅相反修正。所有倍率有上下限，不会把无收益方案变成可选。
- 决策温度：`AiController._decision_temperature()` 由冷静给基准温度（越冷静越低）；被对手贴近、自身生命比例下降会放大温度；球靠近本方球门、靠近对方球门有机会、或候选里存在射门/范围爆发等终结目的时会收紧温度并设置上限/下限。温度只影响合格候选间的抽样，不改变原始收益。
- 抽样方式：候选得分 `weighted = raw * personality_multiplier`，按 `sampled = weighted + temperature * gumbel` 取最大的一项（Gumbel-max 等价于按温度做 softmax 采样）。普通击打与“团队让球”是无技能偏移的候选。`_decision_gumbel()` 以单位显示名、重生点、队伍、职责、采样时期与候选键确定性派生随机数；`DECISION_EPOCH_SECONDS` 内同一候选键保持不变，避免逐帧重抽导致抖动；不使用全局随机数。
- 短期意愿：技能被选中执行后记录其目的，`INTENT_HOLD_TIME` 内相同目的获得 `INTENT_HOLD_BONUS` 的小幅权重加成；单位生命值刚下降后 `RETALIATION_TIME` 内攻击性目的获得 `RETALIATION_BONUS` 的小幅加成；两者只影响权重，不越过收益门槛。重新开球/重置会清空这些短期状态。
- 观测：`AiController.debug_decision_temperature` 保存当前帧温度，`get_personality_debug_text()` 输出四轴与温度；Pitch 的 AI 调试文本与 AI 观察场实时面板追加该行。成功事件额外带 `raw_score`、`weighted_score`、`temperature`；`purpose` 仍是目的，`score` 为候选参与比较的收益（D-108 起远程投射物为其期望收益，见 7.23）；`get_ai_skill_events()` 返回副本。
- 边界：性格与温度只影响 AI，不改变玩家操作；角色数值、技能数值和输入映射不变；采样键是确定性派生，不消费全局随机数，便于观察场复现；性格四轴已经存于角色模板与个体快照，未另设 UI 展示。

### 7.23 AI 远程投射物命中不确定性、期望收益与冷却成本（已实现，D-108）

- 定位：让飞弹、爆裂飞弹、连射不再按“精确提前量必定命中”来评估；命中前的预判不确定性和发射时的执行偏差会降低命中率与期望收益，并由冷却机会成本约束普通机会也立刻消耗技能。钩子等独立评估器不在此规则内。
- 入口：`AiController._choose_projectile_target()` 统一接收技能的冷却、爆炸半径、连射弹数和候选键；`_assess_projectile_shot()` 为每个候选计算命中概率、冷却成本和命中后的原始收益折减。命中概率与被弹开的采样方向只由该函数给出，发射后不再修正方向。
- 预判不确定性：`_assess_projectile_shot()` 按目标当前速度、飞行时间与 `Pitch.ai_projectile_uncertainty` 计算横向不确定标准差；球按比角色更可预测的系数处理。目标速度越高、飞行时间越长，误差范围越大；静止目标的预判误差为零。敌方原有 `prediction_error` 对提前量的低估仍照常保留。
- 执行误差：基础误差标准差由 `Pitch.ai_projectile_aim_error_radians` 提供；`_projectile_error_factor()` 再按冷静、当前生命比例、最近敌人距离和刚受伤后的短暂还手时间放大或缩小。敌方难度误差 `ai_enemy_aim_error_radians` 另计，并用 `_deterministic_normal()` 在发射候选阶段取一次确定性正态偏差叠加到方向上；采样键由角色显示名、重生点、队伍、职责、采样时期、技能栏位、候选目标派生，不使用全局随机数。
- 命中概率：`_assess_projectile_shot()` 以目标半径 + 投射物半径 + 爆炸半径的容错比例作为命中半径，按估算横向/角度误差求正态命中概率；爆裂飞弹的爆炸范围提供更大容错，连射按多发折算“至少一发命中”的概率，结果夹在上下限内。该概率是启发式估计，不是对真实物理的统计校准。
- 期望收益与门槛：参与比较的收益改为 `原始收益 × 命中概率 − 冷却机会成本`。冷却成本由技能资源的 `cooldown` 与 `Pitch.ai_projectile_cooldown_cost_per_second` 折算并有上限；不修改实际冷却。只有期望收益达到原收益线（击球类取 `ai_missile_min_ball_score` 与统一收益线的较大值，打人取统一收益线）的候选才提交；之后再按 7.22 的性格权重与温度抽样。原始收益、命中率、成本和偏差随候选写入事件与调试，便于区分“没打中”和“不值得打”。
- 参数：`Pitch` 新增 `ai_projectile_uncertainty`、`ai_projectile_aim_error_radians`、`ai_projectile_cooldown_cost_per_second`，在 `_setup_ai_teams()` 注入双方所有 AI 控制器；`ai_enemy_prediction_error` 与 `ai_enemy_aim_error_radians` 仍只作用于敌方。玩家输入、技能伤害/冷却/弹道和移动不变。
- 观测：飞弹/爆裂飞弹/连射的行动文本显示命中百分比；成功事件新增 `hit_probability`、`gross_score`（命中前原始收益）、`cooldown_cost`、`angle_error`，`score` 为期望收益、`raw_score` 为未乘性格权重的期望收益、`weighted_score` 为性格加权后收益、`temperature` 为温度。候选被 `floor` 拒绝时记录为 `low_value`/期望收益不足，并在判断文本中显示命中百分比。

## 8. 得分与重置

### 8.1 进球判定

- 球整体越过门线才得分；门柱/门框反弹不算。
- 以球进入的球门判定得分方；乌龙球算给对方。
- 只有 `PLAYING` 且不在开球保护窗口内才判定。
- 同一帧多次触发只算一次。
- 哨响后的进球不算。

### 8.2 进球流程

1. 判定有效 → 比分 +1。
2. 进入 `GOAL`，停止/减弱模拟，展示进球反馈。
3. 记录进球方、比分、时间。
4. 停顿结束 → 双方回站位，球回中心。
5. 进入 `KICKOFF`，短暂倒计时后恢复 `PLAYING`。

当前实现：破门即进入慢动作与镜头推近，第 4 步的复位整合在该演出内，见 3.9；终局进球按 D-017 直接结束。

### 8.3 重置规则

- 重置不影响比分、计时、战术、等级与经验。
- 重置必须清空球的残余速度与旋转。
- 球员回到合法站位，不能卡在墙里/球门里。
- 重置后开球保护窗口内不能得分。

## 9. 结束与结算

### 9.1 结束条件

- 正式决策（D-017）：单场为“先到 3 分”，任一方比分达到 3 分时比赛立即结束，不再开球。
- 达到目标分时冻结模拟与输入，球场发出 `match_finished`。
- 固定时长、时间到判定胜负仍是后续可选方案，不在当前实现范围。
- 结束哨响后冻结模拟与输入。

### 9.2 结算

1. 生成 `MatchResult`：结果、比分、奖励、是否已结算。
2. 调用 `run` 的结算接口；只调用一次。
3. 显示结果面板：比分、胜负、本场收入、总金币（可选）。
4. 玩家确认后返回 Hub；不自动重开。
5. 若结算失败，显示错误并允许重试；不得静默返回导致奖励丢失。

当前实现：`run` 的完整结算尚未实现；`flow` 收到 `match_finished` 后先读取球场记录的本场经验摘要，再显示结算界面（D-071）；界面显示每名队员获得的经验、升级前后等级与当前经验进度，“下一场”回到比赛准备。比分、胜负与金币奖励都还没有展示或写回。

### 9.3 幂等

- 同一场比赛的结果只能结算一次。
- 结果面板重复点击“返回”只路由一次。
- 场景切换/重载不能再次触发结算。
- 未结算就退出比赛：视为放弃，或先确认后结算；规则待定。

## 10. HUD 与反馈

### 10.1 必备信息

- 主队名、客队名。
- 比分。
- 计时/剩余时间。
- 当前战术（至少主队）。
- 开球/进球/结束提示。
- 结果面板与返回按钮。

### 10.2 可读性

- 球始终可见，不被 HUD/特效遮挡。
- 球门方向清晰；己方/对方颜色区分明确。
- 比分/时间字号足够；关键信息不依赖颜色。
- 进球/扑救反馈短暂、不阻塞操作。
- 结果面板出现时，背景比赛冻结/变暗。

### 10.3 反馈层次

1. 球与球门。
2. 比分/时间。
3. 进球/扑救。
4. 战术/球员状态。
5. 装饰性内容。

## 11. 边界与异常

| 情况 | 处理 |
| --- | --- |
| 球卡住/低速无接触 | 轻推或重置中心 |
| 球飞出场地 | 重置并记录警告 |
| 同一帧多次进球 | 只算一次 |
| `GOAL` 中再次触发 | 忽略 |
| `ENDED` 后进球 | 不算 |
| 球员卡墙/卡门 | 重置站位或位置修正 |
| 守门员冲出限制区 | 钳制/减速 |
| 缺少球员/阵容为空 | 补默认或阻止开赛，需统一规则 |
| 结算重复调用 | 返回已有结果，不重复发奖励 |
| 场景切换时比赛未结束 | 放弃或确认结算；待定 |
| 结果面板重复点击 | 只路由一次 |
| 物理异常导致 NaN/无穷速度 | 重置球，记录错误 |

## 12. 验收

1. 进入比赛能看到双方、比分、计时、球与球门。
2. 玩家守门员可移动/冲刺，活动范围受限。
3. 球会反弹、阻尼、被球员击打改变方向，不穿过正常碰撞的墙与球门。
4. 有 AI 队友与对手，能完成跑位、争抢、射门/解围。
5. 进球能正确判定、比分变化、开球重置。
6. 比赛结束能判定胜负，结果只结算一次。
7. 结果面板显示比分/奖励，返回 Hub 后数据正确。
8. 战术差异在 AI 行为中可感知。
9. 球始终可见；HUD 不遮挡关键区域。
10. 无脚本错误、无重复结算、无场景切换后残留比赛节点。

## 13. 待定

- 2D 俯视/侧视/3D 的最终选择。
- 实时/回合制/自动模拟的比赛形式。
- 单场结束条件与比赛时长。
- 双方上场人数、替补与换人。
- 玩家是否只能控制守门员，是否可切换球员或下指令。
- 球门尺寸、场地尺寸、球物理参数。
- 是否加入犯规/越位/角球等规则（首版建议不做）。
- 视觉风格与音效方向。
