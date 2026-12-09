# Forever 任务地点校核

2026-12-09，AiLeveling 0.1.364-dev。导航用任务 ID、阶段和目标 ID 区分地点。脚本交互给出可辨认的地标和操作提示，标为“附近”。角色获得进度的瞬间可能在移动、开包、合成或看剧情，单条记录不能直接当作刷新点。

## 核对范围

- 在 [QuestieDB 1.1.5](https://github.com/Questie/QuestieDB/releases/tag/v1.1.5) 和 [1.1.11](https://github.com/Questie/QuestieDB/releases/tag/v1.1.11) 分别枚举联盟、部落的九个职业。两次扫描各有 6,083 和 6,106 个不同任务 ID。用 `tools/check_quest_markers.lua` 逐阶段比较修复前后的导航输出，两个版本存在重叠。
- 将目标的序号、类型、数量、实体 ID 和地图与 [Efficient Games 的 EG Link 记录](https://github.com/JIVESCORP/eg-link-output-wowf/tree/4eaf5b07e0595b3db4e59725d0e56f95c4e39987/data/wowf) 对照，覆盖 1.60.1.70205 至 71309 的 18 个构建。使用其中的任务结构、交互和进度位置做筛选、舍入和交叉验证。原始数据由 [Efficient Games](https://efficient.games) 提供，按 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) 授权。
- 在 1.1.5 上，66 项任务的选点或定位精度变化，其中 26 项任务的 36 个独立接交步骤或子目标从无点或区域中心变为地点指引。另有「朝来隙往」从缺少事件变为分阵营提示。部落回放不再给出联盟「自然之子」的错误接取人。统计包含任务库中角色未必符合接取条件的记录。
- 自动扫描用于查异常。尚未逐点实机确认。两版库的原始差异不能直接覆盖现有任务库，尤其是巡逻路线、阵营差异和已停用的旧任务。

## 校正依据

| 情形 | 核对和处理 |
| --- | --- |
| 固定联系人 | 参考 [Forever NPC 修订](https://github.com/Questie/QuestieDB/blob/v1.1.11/src/corrections/Forever/foreverNPCFixes.lua) 与实际交互记录。核对 [海上平台](https://www.wowhead.com/forever/quest=84137)、[哈蕾亚](https://www.wowhead.com/forever/quest=92755)、[莫维克](https://www.wowhead.com/forever/quest=94399) 和达拉然大法师。[自然之子](https://www.wowhead.com/forever/quest=94912) 的接取人是阿尔菲娜。 |
| 共用物品和阵营 | [联盟火焰](https://www.wowhead.com/forever/quest=94466) 和 [部落火焰](https://www.wowhead.com/forever/quest=1525) 按物品分别限定区域。[水之召唤](https://www.wowhead.com/forever/quest=94502) 在西部荒野神龛旁进行，获得[水灵碎片](https://www.wowhead.com/forever/quest=94505)后回洛克莫丹。[朝来隙往](https://www.wowhead.com/forever/quest=84213) 的事件和机械臂分阵营定位。 |
| 怪物与掉落 | 仅对已核对的 14 个具名目标，在旧库含多个点且无巡逻路径时采用新版单点。保留多点活动区和巡逻。校正[狐狸老窝](https://www.wowhead.com/forever/quest=92014)、[飞舞之羽](https://www.wowhead.com/forever/quest=92609)等共享掉落。仅当日志只有一个目标时，允许同地图、75 码内的客户端标记在已有来源中选点。 |
| 多点交互 | [攻城机械学](https://www.wowhead.com/forever/quest=92328)、[山顶哨兵](https://www.wowhead.com/forever/quest=93127)、[棘手的办法](https://www.wowhead.com/forever/quest=93547)、[实验方法](https://www.wowhead.com/forever/quest=95316)、[剑圣的篝火](https://www.wowhead.com/forever/quest=96959)和[化兵为绿](https://www.wowhead.com/forever/quest=93747)按子目标匹配，已完成目标退出导航。 |
| 场景与道具 | [神圣的甘泉](https://www.wowhead.com/forever/quest=96979)、[敬意仪式](https://www.wowhead.com/forever/quest=95611)、[盲目的复仇](https://www.wowhead.com/forever/quest=97010)、[阿克蒙德的安息](https://www.wowhead.com/forever/quest=96302)、[希尔斯布莱德的囤积](https://www.wowhead.com/forever/quest=98059)、[困于风雪](https://www.wowhead.com/forever/quest=86667)等按动作和地标导航。同一交互在库里同时列作事件和计数目标时，只规划一次。 |
| 起点与终点不同 | [垂死的古树](https://www.wowhead.com/forever/quest=92959)先点腐化的树，再在遗骸种植。[直面洛苏娜](https://www.wowhead.com/forever/quest=92646)提示传送门和风桥。[艾奥纳斯的秘密避难所](https://www.wowhead.com/forever/quest=96449)先去港口南侧的小艇。 |

## 保留的疑点

新版库中仍有 18 项任务的 35 条物品记录能找到玩家获得进度的位置，但缺少可靠的来源点或不适合标出固定地点。书页、章节、容器和制作物涉及背包操作，不能把使用位置当作材料产地。「顺滑入喉」中科尔加的阵营权限需进一步核实。此数量只统计能匹配公开进度样本的记录，并非全库缺点总数。

## 海加尔山邪击任务链补查

2026-12-09，0.1.365-dev。两版任务库均把邪击（263757）标在 48.58，73.54。[71037 的交互记录](https://github.com/JIVESCORP/eg-link-output-wowf/blob/4eaf5b07e0595b3db4e59725d0e56f95c4e39987/data/wowf/1.60.1.71037/npcs.json)落在 49.27，77.27。[71091 的交互记录](https://github.com/JIVESCORP/eg-link-output-wowf/blob/4eaf5b07e0595b3db4e59725d0e56f95c4e39987/data/wowf/1.60.1.71091/npcs.json)同时记录了交付 96255 和接取 96322，位置为 49.32，77.26。结合[南侧牢笼的现场反馈](https://www.wowhead.com/forever/quest=95320/a-curious-question#comments)，用 49.30，77.27 作为寻找邪击的参考点。两次记录相距约 2 码，旧点偏离约 90 码。

- [罪有应得](https://www.wowhead.com/forever/quest=96435/a-fitting-end)要先在骸骨堆旁使用物品 273296，随后向骨堆交付。旧库中的脚本计数 266513 和新版物件 652449 指同一交互。
- [融合的骨髓](https://www.wowhead.com/forever/quest=96255/amalgamated-marrow)接取时召唤精英软泥怪。保留骨堆和召唤点，避免把击杀时玩家所在的位置误当成固定刷新点。
- [苦涩的复仇](https://www.wowhead.com/forever/quest=96322/a-revenge-now-bitter)接取后继续和邪击交谈。脚本计数 264707 与新版 NPC 263757 共用南侧牢笼，任务就绪再返回好奇的乌鸦。

核对方法扩展到两版库一致的单点。按角色交谈位置相互接近、与库中最近点的距离、对应任务及阶段来筛选，排除巡逻、召唤和可移动目标。

## 长者之野报到与战争精英

2026-12-09，0.1.366-dev。QuestieDB 1.1.5 与 1.1.11 都把「观察者之眼」90865 和「远离此地」92100 当作无前置任务。根据本次游戏内反馈和[伊露尼斯的接取记录](https://www.wowhead.com/forever/quest=90865/eyes-of-the-watchers#comments)，路线先走好奇的乌鸦的「西部哨站」91881（联盟）或「西部哨所」94782（部落）。这是路线安排，实际接取以角色日志和现场任务为准。已经接过营地的「终结枯萎」或「最终之死」也可以继续。

- [战争精英](https://www.wowhead.com/forever/quest=92100/anywhere-but-here#comments)在击败被遗忘的士兵后可能出现。[71091 的任务进度](https://github.com/JIVESCORP/eg-link-output-wowf/blob/4eaf5b07e0595b3db4e59725d0e56f95c4e39987/data/wowf/1.60.1.71091/objectives.json)与[对话记录](https://github.com/JIVESCORP/eg-link-output-wowf/blob/4eaf5b07e0595b3db4e59725d0e56f95c4e39987/data/wowf/1.60.1.71091/npcs.json)在 25.77，51.13 重合。此点用于搜索，现场接取位置优先。伊露尼斯仍在 18.8，62.0。观察者之眼有五个拾取位置，覆盖 25.6–26.7，53.5–57.1。靠近石像鬼雕像唤醒永恒哨兵。
- 交付「远离此地」后，在瞭望台接[战斗回忆](https://www.wowhead.com/forever/quest=96550/battle-recall)，使用刺绣剑鞘。联盟经赤脊山、部落经千针石林，各自交付「赞颂」93551 或 92102 后都能衔接「末路交汇」93567。两版库只列出部落分支。
- 「士兵的慰藉」交付后，背包中的[钓鱼之旅](https://zephras.com/forever/enUS/item/274800/)触发[最后的遗愿](https://zephras.com/forever/enUS/quest/96561/)。两个版本都缺少接取来源。沿用背包检查，未拿到物品时不标出虚构的发布人。
