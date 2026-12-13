local _, A = ...
-- Forever IDs and access rules. Sources and edition are recorded in docs/SOURCES.json.
-- Each group is a checkpoint. Parallel quests require every member; alternatives require one.
local function collect(item, text, instance, npc, object, point)
    return { item=item, text=text, instance=instance, npc=npc, object=object, point=point }
end
local note=collect(11446,"在黑石深渊击败怒炉守卫或步兵，拾取弄皱的便笺。",230,8891)
note.heading="拾取弄皱的便笺"
note.instruction="击败怒炉守卫或怒炉步兵，拾取便笺后在背包中使用。"
note.place="黑石深渊"
local ingotA=collect(267138,"在要塞铁匠区击败吞克，拾取铸模并从背包接取任务。",3039,259256)
local ingotH=collect(267137,ingotA.text,3039,259256)
local skulls={parallel={6582,6583,6584}}
local raid="个人入场"
local group="队伍钥匙"
local passage="可选通道"
local summon="首领召唤"
A.AttunementCatalog={
    {id="onyxia-a", place="奥妮克希亚的巢穴", title="龙火护符", instance=249, raid=true, kind=raid,
        faction="Alliance", item=16309, note="每人携带护符入场。联盟从燃烧平原摩根的岗哨找赫林迪斯·河角开始。",
        steps={4182,4183,4184,4185,4186,4223,4224,4241,4242,note,4264,4282,4322,6402,6403,6501,6502}},
    {id="onyxia-h", place="奥妮克希亚的巢穴", title="龙火护符", instance=249, raid=true, kind=raid,
        faction="Horde", item=16309, note="每人携带护符入场。部落从荒芜之地卡加斯找军官高图斯开始。",
        steps={98325,4903,4941,4974,6566,6567,6568,6569,6570,skulls,6585,6601,6602}},
    {id="scholo-a",place="通灵学院",title="骷髅钥匙",instance=289,kind=group,faction="Alliance",item=13704,
        note="一人开门即可让全队进入通灵学院。",steps={5092,5097,5533,5537,5538,5801,5803,5505}},
    {id="scholo-h",place="通灵学院",title="骷髅钥匙",instance=289,kind=group,faction="Horde",item=13704,
        note="一人开门即可让全队进入通灵学院。",steps={5096,5098,838,964,5514,5802,5804,5511}},
    {id="shadowforge",place="黑石深渊",title="暗炉钥匙",instance=230,kind=passage,item=11000,
        note="以灵魂形态在黑石山找弗兰克罗恩·铸铁接任务。钥匙用于本内暗炉大门。",steps={3801,3802}},
    {id="prison",place="黑石深渊",title="监狱牢房钥匙",instance=230,kind=passage,item=11140,
        note="一人持钥匙可打开监狱区的牢门。",steps={collect(11140,"前往监狱区击败审讯官格斯塔恩，拾取钥匙。",230,9018)}},
    {id="strat",place="斯坦索姆",title="城市大门钥匙",instance=329,kind=passage,item=12382,
        note="用来从东墙大门进入亡灵区。",steps={collect(12382,"击败巴瑟拉斯镇长，拾取城市大门钥匙。",329,10435)}},
    {id="dire",place="厄运之槌",title="月牙钥匙",instance=429,kind=passage,item=18249,
        note="开启北区和西区的内门。从东区追赶普希林。",steps={collect(18249,"在厄运东与普希林交谈并追赶他，击败后拾取钥匙。",429,14354)}},
    {id="workshop",place="诺莫瑞根",title="车间钥匙",instance=90,kind=passage,item=6893,
        note="队伍可使用车间后门。",steps={collect(6893,"击败电刑器6000型，从尸体拾取车间钥匙。",90,6235)}},
    {id="scarlet",place="血色修道院",title="血色十字军钥匙",instance=189,kind=passage,item=7146,
        note="用来打开军械库和大教堂。先从图书馆进入。",steps={collect(7146,"击败奥法师杜安，在房间内打开杜安的保险箱。",189,nil,103821)}},
    {id="sewer",place="达拉然城",title="达拉然下水道钥匙",instance=2959,kind=group,faction="Horde",item=277507,onAccept=96984,
        note="接到最后一项任务时获得钥匙，进门前保留任务。联盟可从旅店下水管进入。",steps={{parallel={544,93680}},545,92434,96984}},
    {id="tome",place="达拉然城",title="达拉然魔典",instance=2959,kind=summon,item=275989,
        note="携带魔典到达拉然下水道的召唤法阵，可召唤隐藏首领。",
        steps={collect(276561,"进入影牙城堡，上楼到大法师阿鲁高身后的桌子拾取黑色魔典。",33,nil,659376),
            collect(275989,"在安伯米尔镇政厅蓝色水晶旁使用黑色魔典。",nil,nil,nil,{1421,63.4,64.3})}},
    {id="celebras",place="玛拉顿",title="塞雷布拉斯节杖",instance=349,kind=passage,item=17191,
        note="在外洞第一可汗附近开启传送门，全队可直接前往地歌瀑布。",steps={7044,7046}},
    {id="compound-a",place="克罗多克要塞",title="要塞大院钥匙",instance=3039,kind=passage,item=267089,faction="Alliance",
        note="用于要塞上层。带铸模、4 张厚皮与 12 个铁锭找联盟铁匠。",steps={ingotA,94980,94981}},
    {id="compound-h",place="克罗多克要塞",title="要塞大院钥匙",instance=3039,kind=passage,item=267089,faction="Horde",
        note="用于要塞上层。带铸模、4 张厚皮与 12 个铁锭找部落铁匠。",steps={ingotH,94973,94974}},
    {id="mallet",place="祖尔法拉克",title="祖尔法拉克之槌",instance=209,kind=summon,item=9240,
        note="用成品敲响神圣水池旁的铜锣，召唤加兹瑞拉。",
        steps={collect(9241,"在辛特兰祖尔祭坛顶击败守护者奇尔加，拾取神圣之槌。",nil,7996,nil,{1425,48.6,68.2}),
            collect(9240,"登上辛萨罗顶层，在祭坛使用神圣之槌。",nil,nil,nil,{1425,59.7,77.8})}},
    {id="core",place="熔火之心",title="熔火之心的传送门",instance=409,kind=passage,raid=true,closed=true,
        note="个人捷径。完成后可由洛索斯传送入本。",steps={{any={7848,7487}}}},
    {id="water",place="熔火之心",title="水之精萃",instance=409,kind="团本机关",raid=true,closed=true,item=17333,
        note="向海达克西斯公爵取得精萃，用于熄灭团本符文。",steps={{parallel={6804,6805}},6821,6822,6823,6824,collect(17333,"向海达克西斯公爵领取水之精萃。",nil,13278)}},
    {id="blackhand",place="黑翼之巢",title="黑手的命令",instance=469,kind=passage,raid=true,closed=true,
        note="黑石塔入口附近的裂盾军需官掉落任务物品，完成后可使用命令宝珠。",steps={collect(18987,"击败裂盾军需官，拾取并使用黑手的命令。",nil,9046),7761}},
    {id="naxx",place="纳克萨玛斯",title="恐怖之城",instance=533,kind=raid,raid=true,closed=true,
        note="按银色黎明声望完成对应的一项入场任务。",steps={{any={9121,9122,9123}}}},
}

A.DungeonAccessNotes={
    {id="summit-entry",place="海加尔峰",kind="入口守卫",note="60 级，20 人团队。从海加尔山顶、诺达希尔附近进入。击败山脚守卫后，团队可选择登山路线。"},
    {id="deeps-entry",place="深穴",kind="多处入口",note="60 级，10 人团队。可从海加尔山、冬泉谷或黑喉要塞相连的入口进入。"},
    {id="spire-entry",place="黑石塔",instance=229,kind="上层入口",note="无限版进入黑石塔上层已免除晋升印章要求。黑龙开门链中前往上层的步骤仍需完成。"},
}
