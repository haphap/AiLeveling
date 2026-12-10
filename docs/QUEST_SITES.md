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
- [融合的骨髓](https://www.wowhead.com/forever/quest=96255/amalgamated-marrow)的精英软泥怪可能在前一步「罪有应得」向骨堆交付时就已出现。保留骨堆和召唤点，避免把击杀时玩家所在的位置误当成固定刷新点。
- [苦涩的复仇](https://www.wowhead.com/forever/quest=96322/a-revenge-now-bitter)接取后继续和邪击交谈。脚本计数 264707 与新版 NPC 263757 共用南侧牢笼，任务就绪再返回好奇的乌鸦。

核对方法扩展到两版库一致的单点。按角色交谈位置相互接近、与库中最近点的距离、对应任务及阶段来筛选，排除巡逻、召唤和可移动目标。

## 长者之野报到与战争精英

2026-12-09，0.1.366-dev。QuestieDB 1.1.5 与 1.1.11 都把「观察者之眼」90865 和「远离此地」92100 当作无前置任务。根据本次游戏内反馈和[伊露尼斯的接取记录](https://www.wowhead.com/forever/quest=90865/eyes-of-the-watchers#comments)，路线先走好奇的乌鸦的「西部哨站」91881（联盟）或「西部哨所」94782（部落）。这是路线安排，实际接取以角色日志和现场任务为准。已经接过营地的「终结枯萎」或「最终之死」也可以继续。

- [战争精英](https://www.wowhead.com/forever/quest=92100/anywhere-but-here#comments)在击败被遗忘的士兵后可能出现。[71091 的任务进度](https://github.com/JIVESCORP/eg-link-output-wowf/blob/4eaf5b07e0595b3db4e59725d0e56f95c4e39987/data/wowf/1.60.1.71091/objectives.json)与[对话记录](https://github.com/JIVESCORP/eg-link-output-wowf/blob/4eaf5b07e0595b3db4e59725d0e56f95c4e39987/data/wowf/1.60.1.71091/npcs.json)在 25.77，51.13 重合。此点用于搜索，现场接取位置优先。伊露尼斯仍在 18.8，62.0。观察者之眼有五个拾取位置，覆盖 25.6–26.7，53.5–57.1。靠近石像鬼雕像唤醒永恒哨兵。
- 交付「远离此地」后，在瞭望台接[战斗回忆](https://www.wowhead.com/forever/quest=96550/battle-recall)，使用刺绣剑鞘。联盟经赤脊山、部落经千针石林，各自交付「赞颂」93551 或 92102 后都能衔接「末路交汇」93567。两版库只列出部落分支。
- 「士兵的慰藉」交付后，背包中的[钓鱼之旅](https://zephras.com/forever/enUS/item/274800/)触发[最后的遗愿](https://zephras.com/forever/enUS/quest/96561/)。两个版本都缺少接取来源。沿用背包检查，未拿到物品时不标出虚构的发布人。

## 长者之野营地的可接标记

2026-12-09，0.1.369-dev。按 QuestieDB 1.1.11 的接取点核对海加尔山地图 2482 西部（10.9–18.1，47.0–58.0），共 9 个发布者、25 项不同任务。以下条件仅用于补库中缺少的字段。已接任务沿用日志进度，NPC 现场提供任务时以对话为准。

- 联盟的[修理成瘾](https://db.icy-veins.com/wow-forever/quests/91564)与[重返磨坊](https://db.icy-veins.com/wow-forever/quests/92189)排在「终结枯萎」92449 后。根据[工程学](https://www.wowhead.com/forever/quest=91564/itching-for-a-fixing#comments)和[锻造](https://www.wowhead.com/forever/quest=92189/back-to-the-grind#comments)的接取反馈，从 0.1.373-dev 起参照同营地制皮 90854、裁缝 95769 的 225 点估算推荐条件。0.1.375-dev 已撤销这一估算门槛。两项实际接取点数仍待确认。部落的[穿针引线的解决之道](https://db.icy-veins.com/wow-forever/quests/95769)沿用库内裁缝要求，补上部落的「终结枯萎」95026。
- 「重返磨坊」的发布者是特里格·铁手（265866，15.75，50.73）。旧逻辑在锻造 54 点时已显示可接。0.1.375-dev 起，已学锻造可在区域页主动查看发布人并看到「待确认」。NPC 明确提供后，才进入普通行程及可接标记。已接任务仍按日志指引，交付地点不变。
- 「大厨上阵」的[联盟](https://www.wowhead.com/forever/quest=92433/now-were-cooking#comments)和[部落](https://www.wowhead.com/forever/quest=97119/now-were-cooking#comments)反馈未确定精确点数，0.1.373–0.1.374 曾用烹饪 225 估计，0.1.375-dev 起改为等待现场确认。根据[任务链](https://db.icy-veins.com/wow-forever/quests/96674)和[玩家报到顺序](https://www.wowhead.com/forever/quest=96674/ewe-wandered-off#comments)，「迷途的羔羊」暂排在「最终之死」和「终结枯萎」均交付后。
- [野鸡](https://www.wowhead.com/forever/quest=96601/cluck-cluck#comments)需要先用 /chicken 触发，看到真实任务后才标可接。「远离此地」在战争精英出现前标注击败士兵的触发区。
- NPC 的普通对话与纯任务列表都可更新接取点。完整空列表只撤销该发布者的接取点，任务详情单独补入，读取中途失败保留上次完整列表。

## 全库 NPC 接取状态

2026-12-09，0.1.370-dev。QuestieDB 1.1.11 的 6,106 项记录中，5,222 项含 NPC 接取来源，其中 46 项另有物件或物品来源。其余按物件优先分类，314 项从物件开始，406 项从物品开始，164 项没有这三种接取来源。只有 NPC 对话会更新现场任务列表。

- 单项详情只能证明该项已提供。完整列表可以排除该 NPC 未提供的任务。另一位发布者、物件、背包触发和已接任务的交付独立判断。
- 接取、交付、移除任务后，仅重新核对发生变化的任务及任务关系索引中的直接关联项。升级、进世界和角色资格变化会清除旧观察。观察记录不写入角色存档。
- [你的奖励到了！](https://db.icy-veins.com/wow-forever/quests/60860)在旧库的任务等级与接取等级为 0/0，1.1.11 改为 60/1。它和[特快专递](https://kovarel.com/wow-forever/quests/60870-a-special-delivery)按实际提供情况纳入自动路线。
- [钓鱼大师](https://db.icy-veins.com/wow-forever/quests/8193)、[钓鱼学徒](https://www.wowhead.com/forever/quest=8194/apprentice-angler)、[稀有鱼类](https://db.icy-veins.com/wow-forever/quests/8221)三项及[各取所需](https://db.icy-veins.com/wow-forever/quests/97065)三项同样等待现场确认。手动查看保留数据库位置，任务接取后按角色日志继续。

## 2026-12-09 全库接取、目标和交付点复核

对照 [QuestieDB 1.1.12](https://github.com/Questie/QuestieDB/releases/tag/v1.1.12) 与 1.1.11，分别按联盟、部落和九个职业运行 `tools/check_quest_markers.lua`。1.1.12 收录 6,111 项任务，合并相同任务、阶段、序号及目标后有 19,821 条，保留各配置不同取点后有 24,358 条。另检查仅见于客户端缓存的 120 项。19 个 Forever 构建的[玩家观察记录](https://github.com/JIVESCORP/eg-link-output-wowf/tree/af8630288080eb3b65c1f131ed19fe21afec1a98/data/wowf)来自 [Efficient Games](https://efficient.games)，按 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) 署名。这里对位置去重、分组，选取活动区代表点并另写提示。

- 上轮 561 条差异中，378 条可匹配同一实体的其他刷新点，59 条可匹配其他来源，49 条在巡逻路径上，19 条经地图换算后吻合，29 条在本版代表点附近。其余 27 条逐项检查，包含 5 条阵营差异、3 条已补充的活动区、2 条分步任务、1 处哨塔、1 项雷鹰活动范围和 15 条材料记录。新库额外出现「强大的物品」材料差异。75 码用于筛查，任务进度产生地点可能是拍卖行、背包合成点或护送终点。
- 同一份 1.1.12 库改动前后，58 项任务的 68 条代表结果发生变化，另合并「上游污染」「虚空之路」各自重复的事件和计数目标。其余活动点会随玩家所在位置、阵营与现有日志变化。14,564 条有坐标点或活动区，449 条只能指向附近，4,808 条仅有区域、缺位置或未拆分。另有 8,918 条已定位记录缺少可匹配的玩家样本。未实机逐点验证。
- 海加尔山「净化之风」5 处羽毛进度均在东北侧，「丰富的来源」8 处软泥进度均在西南侧。「残忍的智慧」补回海加尔猫头鹰活动区。「融合的骨髓」继续按骸骨堆、精英软泥怪、南侧牢笼的顺序处理。「秘法混合物」的两口锅共享死木巢穴附近的区域提示，洞内坐标未确定。
- 萨满、德鲁伊等职业任务按实际阵营和任务阶段核对。[巨豹之灵](https://wowfah.com/npc/great-cat-spirit-11957)的接取、对话、交付统一到月光林地 54.63，75.09。[虚空之路](https://guide.wow4ever.se/en/quests/98252)引导到灰谷大道，交付按道路上的两处交互记录选择。
- [浪中银光](https://questing.wiki/wow-forever/quests/86614/)优先使用洛克莫丹 48.12，39.72，原工具箱位置保留在提示中。[盎格库尔](https://questing.wiki/wow-forever/quests/1373/)参考掉落处与悲伤沼泽东侧的搜索范围。[安多哈尔一号哨塔](https://keldurn.com/en/classic/db/npc/10902-andorhal-tower-one)仍采用 40.05，71.6，单次进度记录不足以移动塔址。
- 「塔纳利斯的样本」从合格标本追溯到未化验样本的掉落生物，计数仍看任务日志。「无人知晓的秘密」持有小背包时提示原地打开。「墓地相见」引导到加基森城外墓地使用视灵药剂，随后去北面找人。「挖掘场的补给品」在缺少触发区的库中补回挖掘场营地。

## 2026-12-09 全库定位复查与物品来源

对 QuestieDB 1.1.12 的 6,111 项任务和客户端缓存独有的 120 项任务，按联盟、部落各九个职业分别回放自动与指定查找。以任务 ID、阶段、原序号、目标类型和目标 ID 追溯上一版 20,196 条记录。7 个新手营地各合并两条重复营火，另合并两条水晶塔和一条供奉石，保留每个独立计数。1.1.11 的 6,106 个任务 ID 在新库中均有收录。

| 定位结果 | 任务库 | 仅缓存 | 合计 |
| --- | ---: | ---: | ---: |
| 点位或活动范围 | 14,665 | 30 | 14,695 |
| 近似位置 | 481 | 1 | 482 |
| 仅区域、区域编号或无独立点位 | 4,658 | 344 | 5,002 |
| 合计 | 19,804 | 375 | 20,179 |

以上取各配置中信息最完整的指定查找结果。自动模式少 117 个接取位置，保留物品触发等条件限制。可用位置包含数据库单一来源，其中 9,046 条任务库记录没有可匹配的玩家样本。对 19 个构建的观察数据沿用上节署名与比较方法。对照到 75 码以外或异图的数据继续检查同一来源的其他点、其他来源、巡逻路线、地图换算和分步操作。交易、制作和背包变化的位置不充作刷新坐标。

- 自动定位、指定查找、步骤重排和重复合并共涉及 491 项任务的 616 条记录。物品触发任务只有在指定查找、地图查找或前置准备时才额外给出已知掉落来源。背包已有触发物品时就地使用，仍以实际任务日志判定进度。
- 「强力洗涤」的心脏和入水条件共同指向永恒之井，保留两个计数。「广阔天地」按各自营地主人定位，等待实际坐下和获得效果。73 个露营专业条件给出对应专业与 20 点要求。「清算黑棘契约」依据法杖使用分布提示附近区域。
- 「黑龙幻象」取黑石塔来源。四条「瓦塔拉克饰品的左瓣」按各自召唤目标所在副本区分。将厄运之槌和斯坦索姆共七个楼层关联到对应副本，楼层坐标不直接投射到野外。
- 材料按物品与来源类型核对。五类布料采用有拾取记录的生物，皮革与厚蝎鳞按剥皮技能筛选。宝石和草药区分采集点与随机箱子，马戏团的流动商人（NPC 14846）不作为固定供应商。对 16 条上轮待核材料补查采集、掉落、商人或制作途径，来源证据不保证每次掉落或商人有库存。
- 302 种任务材料的专业对应关系均经客户端 1.60.1.70862 的 [SpellEffect](https://wago.tools/db2/SpellEffect/csv?build=1.60.1.70862&locale=zhCN) 创建物品效果与 [SkillLineAbility](https://wago.tools/db2/SkillLineAbility/csv?build=1.60.1.70862&locale=zhCN) 的法术与专业编号连接核对。另参考 DaylightRecipes 的 [ForeverDB.app](https://foreverdb.app/) 1.60.1.70888 配方快照。提示只描述专业来源，不假定角色拥有配方。

复核用 `tools/check_quest_markers.lua`，沿用 `tools/quest_runtime.lua` 参数，另传第七个参数为本版本原生地图 ID 的逗号分隔列表。第八个参数传 `manual` 时依次指定每个任务，省略时检查自动定位。没有坐标时保留未定位、条件、所属区域或副本，避免将区域中心作为精确目标。现场接取仍需满足阵营、前置、角色阶段及 NPC 实际提供状态。

## 0.1.375-dev 按实际操作和独立位置记录复核

使用 QuestieDB 1.1.12 的 6,111 项任务和 120 项仅缓存任务，逐一导出接取、目标、交付及未拆分步骤。合计 20,179 步，按联盟和部落的九职业分别执行自动安排和指定查找。[Efficient Games 的 Forever 观察数据](https://github.com/JIVESCORP/eg-link-output-wowf/tree/af8630288080eb3b65c1f131ed19fe21afec1a98/data/wowf)覆盖 19 个客户端构建。任务定义取自 1.60.1.71309。按任务和目标编号、顺序、类型与数量匹配进度，按任务、接取或交付阶段、实体类型和编号匹配联系人。

| 每步在各配置和查找模式中取得的最高位置证据 | 步数 |
|---|---:|
| 有对应目标的玩家进度记录，距离指引点不超过 75 码 | 1,099 |
| 有该 NPC 或物件的发布或交付记录，同时有该实体在 75 码内的位置记录 | 4,650 |
| 至少有一处数据库指引点，缺少匹配样本或地图比例 | 9,017 |
| 所有导出结果均无独立导航点，或与可用样本有位置分歧 | 5,413 |

3,460 步在不同模式或配置间证据等级不同。75 码用于匹配玩家记录，活动区、巡逻和触发区仍按范围解释。联系人位置和对话来自分别汇总的记录，无法推知某个角色在此时可接该任务。制作、邮件、开包和部分副本操作本身没有固定地图点。

**上次的 835 条缺口**中，314 条已补明操作方式或排除默认推荐，521 条仍缺充分来源。其中 344 条属于 120 个仅缓存任务。10 份客户端任务扫描中能读取这 120 个编号的文本，现场记录中没有相应的接取、目标进度或交付。168 条属于其他来源未明的步骤，另有 9 条属于物品触发步骤。「黑盒子」的旧资料提供了掉落线索，暂不标固定点。

- 「重返磨坊」的[职业、等级及发布人](https://wowfwiki.com/wiki/Back_to_the_Grind)可交叉核对。专业点数不足以确认 NPC 当前提供该任务。默认地图和行程都等现场对话，主动查看区域能看到发布人和待核原因。已接和可交付按任务日志处理。相同规则适用于缺少实证点数的工程和烹饪任务，库中已有明确专业门槛的任务沿用原值。
- 64 个经典套装任务编号与[无限版任务链](https://www.wowhead.com/forever/guide/tier-05-dungeon-set-2-quest-locations-rewards)职业、阵营及步骤逐项匹配。旧编号无 NPC 刷新点或现场领取记录，现默认采用无限版编号。例如联盟德鲁伊的「热心的建议」采用 84147，旧编号 8905 只在真实日志或 NPC 对话确认后启用。部落的「伯德雷的不幸」9032 在其他清单仍有记载，本次保留。
- 259 个来源不明的触发物品中，250 项已补明获取方式。包括 149 份[世界掉落或交易的工匠文书](https://www.wowhead.com/forever/guide/professions/craftsmans-writs-overview-recipes-rewards)、72 种开包结果（包括[密封的工匠文书](https://wowforever.gg/en/atlas/knowledge/items/sealed-craftsman-s-writ-i22568/)）、10 种合成或解译、2 项装箱标签、2 项商人购买、6 项与前序任务相关、8 项具名但无固定坐标的来源，以及「布莱恩·铜须的信」的多物品来源。手动查找时显示可定位的来源，持有真正的触发物品后改为就地使用。
- 10 个合成或解译结果从客户端 1.60.1.70862 的 SpellEffect 创建物品、ItemEffect 使用效果和 ItemXItemEffect 输入物品关联得到。两阵营的货运标签另由任务原文确认。任务奖励匹配物品编号，未根据任务名推断掉落。检查了 482 个原近似位置，141 个在 75 码内有对应样本、37 个样本更远、303 个无匹配样本，另有 1 个仅缓存点。保留近似标识。

复核脚本为 `tools/audit_quest_positions.py`。依次传入 `check_quest_markers.lua` 自动和手动的 TSV 目录、按客户端构建分目录的观察记录、地图比例表和输出 CSV 路径。同一步在不同配置返回不同坐标时，CSV 分行保留。

## Wowhead 无限版逐项核对（0.1.376-dev）

按 QuestieDB 1.1.12 与客户端缓存的并集核对 6,231 个任务编号。Wowhead Forever 返回 6,176 个同编号条目、50 个明确未收录和 5 个超出接口范围。全库任务编号、所有步骤、原有 521 条来源疑问、482 个近似点及长者之野的 4 项专业任务均可在[分项核对表](https://github.com/haphap/AiLeveling/releases/download/v0.1.376-dev/quest-wowhead-0.1.376.zip)中按任务编号筛选。

- 521 条来源疑问中，242 条对应测试、占位或停用内容，13 条对应可核实的旧任务编号，22 条补明了触发方式、联络人或本内地点。另有 63 条涉及旧活动、战场或旧版占位，保留游戏内确认；9 条仅查到人名或触发物品；172 条尚缺相应阶段的可靠来源。阶段和目标序号独立保留。老编号「船长的箱子」与 8551 正文相同，领取记录对应 8551。「戈多克食人魔的事务」的副本攻略直接指向 7703。[船长的箱子](https://www.wowhead.com/forever/quest=8551/the-captains-chest) · [厄运之槌北区任务指南](https://www.wowhead.com/forever/guide/dire-maul-gordoks-commons-north-dungeon-overview-location-rewards)
- 洛丹伦废墟「记住我爱你」在拉斯玛尔墓地从遗体旁取得信件，已有信件可在背包使用。「憎恶生物」的接取与交付在入口左侧的特鲁曼上尉。黑喉要塞「喂食时间！」在副本后段池塘旁找食肉鞭笞者。「迷惑闪光」94825、94826 的交付统一匹配铁炉堡城内刷新点。[记住我爱你](https://www.wowhead.com/forever/quest=92415/remember-that-i-love-you) · [副本任务指南](https://www.wowhead.com/forever/guide/dungeons/every-dungeon-quest-location) · [喂食时间！](https://www.wowhead.com/forever/quest=92067/feeding-time) · [迷惑闪光](https://www.wowhead.com/forever/quest=94825/confounding-flash)
- 482 个近似位置中，4 个接取或交付步骤都对应暮色森林小屋里的盲眼玛丽。插件参考点 81.99、59.09 距公开记录 81.95、59.11 约 1 码。其余 51 条有可比的公开目击或地标，283 条只对应到分布区域，144 条没有找到可对照的公开位置。巡逻路线上的目击、山洞入口、区域中心与精确交互点在表内分别标明。[仰望星空](https://www.wowhead.com/forever/quest=175/look-to-the-stars)
- 「重返磨坊」由特里格·铁手收取致密磨刀石、致密砂轮各 2 件。无限版原文要求锻造身份，未列最低接取点数。地区目录可预览，普通地图在 NPC 对话实际提供任务后显示可接。联盟、部落的烹饪任务按各自的 NPC 核对。[重返磨坊](https://www.wowhead.com/forever/quest=92189/back-to-the-grind) · [联盟大厨上阵](https://www.wowhead.com/forever/quest=92433/now-were-cooking) · [部落大厨上阵](https://www.wowhead.com/forever/quest=97119/now-were-cooking)

复查新版资料时，先运行 `tools/audit_quest_positions.py` 导出步骤，再运行 `python tools/audit_wowhead_quests.py 步骤.csv 新缓存目录 全库任务编号.csv`。后者区分有效记录、明确未收录、超出编号范围与请求失败。接口收录只验证编号；坐标、接取条件与副本内阶段另行核对。

## v0.1.377-dev 全库复核

以 QuestieDB 1.1.12 和客户端任务缓存的并集为清单。6,231 个编号在联盟、部落各九个职业的自动推荐与指定查找中回放，共 20,176 个接取、目标、交付或未拆分步骤。每个编号都保留在导出表里，包括隐藏标志、旧任务以及客户端给了任务正文但没有给坐标的记录。

上版 244 条待查来源涉及 160 个任务编号。本版核明 27 条操作来源，10 条是随其他任务写入的完成标记，2 条属已移除的旧任务。剩余 205 条涉及 136 个编号。其中 149 条涉及历史活动、存档条目、旧前置或当前开放条件，56 条仍缺接取者、掉落或其他步骤证据。逐条证据和缺少的字段见发布附件《来源复核.csv》。这组数字仅统计原来源疑点；全库每种定位的证据等级另见《全库步骤.csv》。

- 三个「槌场激斗」编号分别对应拉扎尔、斯卡尔、姆斯高格。到竞技场找对应稀有首领，拾取后在背包接取，再带到竞技场上方交付。活动区域保留近似标记。[拉扎尔之心](https://www.wowhead.com/forever/item=277556) · [斯卡尔的破碎护手](https://www.wowhead.com/forever/item=277557) · [姆斯高格的荆棘王冠](https://www.wowhead.com/forever/item=277558)
- 菲拉斯「旧钥匙」在 76.58、47.98 拾取，开箱在 79.21、49.41。海加尔山的钓鱼之旅来自前序「士兵的慰藉」的储物箱。背包中有可开启任务的物品时，按客户端报告的物品及任务编号就地提示。[旧钥匙](https://www.wowhead.com/forever/quest=95599) · [士兵的慰藉](https://www.wowhead.com/forever/quest=96558)
- 部落「征服海岛」获胜后回贫瘠之地商旅海岸 65.0、34.9。瘟疫记录的三个掉落目标分属通灵学院和斯坦索姆，藏宝海湾只接交这项任务。[征服海岛](https://db.icy-veins.com/wow-forever/quests/98919) · [瘟疫记录](https://www.wowhead.com/forever/quest=96087)
- 482 个原近似点均按原地图、实体编号重新比对。181 个参考点的 75 码内有同一实体样本，51 个只有较远的同图样本，250 个缺少同图样本。拾取位置、巡逻目击和任务进度有不同含义，报告保留样本类型、距离与构建号。进度证据要求目标定义和玩家进度来自同一构建，匹配任务编号、目标序号、类型、目标编号和数量。[EG Link 的 19 个 Forever 构建](https://github.com/JIVESCORP/eg-link-output-wowf/tree/af8630288080eb3b65c1f131ed19fe21afec1a98/data/wowf) · [All The Things 无限版逐任务来源与编辑说明](https://github.com/ATTWoWAddon/AllTheThings/tree/0b061afeaa4f30458f85018d8e51cd0a2271ed27/.contrib/.db/forever)

复现时给 `tools/check_quest_markers.lua` 第九个参数传入 HereBeDragons 的地图尺寸表，再运行 `tools/audit_quest_positions.py 自动目录 指定目录 观察记录目录 地图尺寸.lua 输出.csv --recipe docs/QUEST_LOCATION_RECIPE.json`。配方会检查两种模式是否都包含全部 18 个阵营职业组合。仅在背包触发且没有固定点的步骤标为「物品接取」。

## 攻略、任务库和玩家记录对照（0.1.378-dev）

- 海加尔山的两步连在同一处。先清理周围、使用术士骸骨袋并准备迎战，再向骨堆交付 96435。接取 96255 后击败已出现的精英，回南侧牢笼找邪击。[Polestar 海加尔山攻略及现场备注](https://github.com/fitzforge/polestar/blob/b034219781c17ed265aca0d2a73171450a1d8124/guides/forever/50-60/mount-hyjal.guide#L257-L274)
- 圣骑士坐骑链的上古圣马之魂在厄运之槌西区击败特迪斯·扭木后出现。部落在此交 97182、接 97183。另一只战马之魂在通灵学院尸骨储藏所的审判事件后出现。地图能标出房间时使用房间参考点。[亡灵圣骑士坐骑攻略](https://wowhandbook.com/classes/paladin/mounts/) · [ForeverCore 对应任务关系](https://github.com/Karrz1/ForeverCore/blob/23275285f8e65fe69f33774242d3228e76f9ae0c/sql/custom/world/2026_11_24_95_world_forever_everlake_catchup.sql#L774-L791)
- 「荣誉之地：第6周」由加基森的维兹克·尘链接取及交付，要求完成 3 场暗矛群岛战斗。普通规划在实际看到任务后才显示。经典战场任务的攻略记录仅用于确定发布人，当前可接状态取自玩家日志或 NPC 对话。[任务原文](https://www.wowhead.com/forever/quest=96917/field-of-honor-week-6) · [RestedXP 无限版启用的攻略清单](https://github.com/RestedXP/RXPGuides/blob/1de98e5234f31b4c8baab99d9cb7ef9b00d26128/Guides/GuideList-forever.xml)
- 加基森锻造 7652–7659 在无限版有 243 点交付引导、随后看到全部七项配方任务的实录。240 点能学腰带配方，240–242 点的接取条件仍待验证。其他来源冲突的专业门槛在主动查看时注明两种数值，当前发布者给出的任务始终优先。[Polestar 专业勘误](https://github.com/fitzforge/polestar/blob/b034219781c17ed265aca0d2a73171450a1d8124/forever-db/corrections/quests.json)
- 东、西瘟疫之地的两名提里奥共用名字。三项起始任务找河边的 1855，「在梦中」等护送结束找塔楼旁的 12126。矮人牧师的七封绝望祷言引导信交给铁炉堡高阶牧师洛汉；服务器缓存的种族位均为 4。[护送事件](https://wowfwiki.com/wiki/In_Dreams) · [矮人牧师指引](https://github.com/fitzforge/polestar/blob/b034219781c17ed265aca0d2a73171450a1d8124/guides/forever/class/priest/desperate-prayer-and-chastise.guide)
- [本版逐项核对表](https://github.com/haphap/AiLeveling/releases/download/v0.1.378-dev/quest-guides-0.1.378.zip)覆盖 6,344 个来源编号，列出 205 条上次未决来源和 482 个近似点。205 条中补明 2 条，3 条归入旧编号，200 条仍待实证。另列 Polestar 全部 1,259 项勘误，50 个接取或交付字段在库间仍有差异。

### 接取、交付与同名物件（0.1.379-dev）

- 艾萨拉「背叛」3505 交给辛多雷召唤宝典（247449，59.5，31.3）。91497 的接交与 91500 的接取也使用这本书。[玩家交付记录](https://github.com/foreverfraddons/forever-db/blob/b19a9007e7fbda5fb2a1e2269f3bfd2768865494/recorded/qrec-16d32a1151c7.QuesticusCollect.json) · [任务页](https://www.wowhead.com/forever/quest=3505/betrayed)
- 部落「通灵学院的钥匙」5511 由药剂师迪瑟斯接交。丹莫罗 311 先用麦酒引开守卫，再点击酒桶接取后续。千针石林的「瑞兹尔的图表」1194 先引开瑞兹尔，再拿无人看守的图表。暮光侦察报告 95181 的收件人是克罗姆罗什；塞拉摩标准医疗包 98914 由北方城堡的布里安娜经手。后两项的地图接取提示仍要求游戏中看到发布者提供任务。[钥匙](https://www.wowhead.com/forever/quest=5511/the-key-to-scholomance) · [酒桶](https://db.icy-veins.com/wow-forever/quests/311) · [报告](https://guildloot.de/en/quest/forever/95181-twilight-scouting-report/) · [补给包](https://db.icy-veins.com/wow-forever/quests/98914)
- 「阿迦玛甘之血」93604 在剃刀高地入口外使用锅炉召唤精英，回辛德拉地区交付。希利苏斯停发的是重复兑换 8319，8318、8323、8324 仍按各自条件处理。[暴雪热修](https://us.forums.blizzard.com/en/wow/t/wow-forever-hotfixes-december-9-2026/2403040/1) · [锅炉位置与操作](https://wowfwiki.com/wiki/Agamaggan%27s_Blood)
- 费伍德的同名净化任务按物件编号分开接交。17 项均将无限版任务页列出的物件与该物件的刷新坐标对照，其中 3 项另有玩家交付记录。旧版同名任务的编号有错位，历史坐标仅按物件编号匹配。客户端的本任务交付点优先。例：4465 的交付采样为 40.13，44.40，4464 为 40.18，56.62。[Polestar 物件对应表](https://github.com/fitzforge/polestar/blob/b034219781c17ed265aca0d2a73171450a1d8124/forever-db/corrections/quests.json) · [4465 交付实录](https://github.com/JIVESCORP/eg-link-output-wowf/blob/af8630288080eb3b65c1f131ed19fe21afec1a98/data/wowf/1.60.1.71309/npcs.json) · [任务与物件坐标](https://db.icy-veins.com/wow-forever/quests/4465)
