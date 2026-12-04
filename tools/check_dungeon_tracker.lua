-- Run with the pinned database and the same arguments as tools/quest_runtime.lua.
local root=assert(arg[1])
local A,db=dofile(root.."/tools/quest_runtime.lua")
for _,file in ipairs({"Data/DungeonPaths.lua","Planner/DungeonTasks.lua","Planner/DungeonRoute.lua","Planner/DungeonWalk.lua","UI/Main.lua","UI/Tracker.lua"}) do
    assert(loadfile(root.."/"..file))("AiLeveling",A)
end
local s=dofile(root.."/tests/fixtures.lua").State()
s.clientVersion,s.clientBuild,s.interface=A.clientVersion,A.build,A.interface
s.faction,s.classMask,s.raceMask=arg[3],db.Enum.classKeys[arg[4]],db.Enum.raceMaskById[tonumber(arg[5])]
s.inInstance,s.instanceType,s.level,s.position=true,"party",49,nil
A.char,A.state,A.settings,A.indexReady={},s,{},true
local hud=A.UI
hud.tracker={currentScroll={GetVerticalScroll=function() return 0 end,SetVerticalScroll=function() end}}
C_Timer={After=function() end}
-- Optional installed journal. The addon must also work with QuestieDB alone.
if arg[8] then
    DF_NS={}
    for _,name in ipairs({"InstanceMap","DungeonEntry","DungeonQuests","DungeonQuestFlow","Route"}) do
        assert(loadfile(arg[8].."/Data_"..name..".lua"))("DungeonsForever",DF_NS)
    end
end
if arg[7]=="no-floors" then
    local hidden,outdoor={},{}
    for _,d in pairs(A.Dungeon.Catalog()) do
        for _,area in ipairs(d.areas or {}) do
            local map=A.Data.maps[area]
            if map then hidden[map]=true end
        end
        for _,gate in ipairs(d.entrances or {}) do
            local map=A.Data.maps[gate[1]]
            if map then outdoor[map]=true end
        end
        for _,stop in ipairs(A.DungeonCatalog.routeStops[d.instanceId] or {}) do
            if stop.map then hidden[stop.map]=true end
        end
    end
    local native=C_Map.GetMapInfo
    C_Map.GetMapInfo=function(map)
        if hidden[map] and not outdoor[map] then return nil end
        return native(map)
    end
end
local checked=0
for _,d in pairs(A.Dungeon.Catalog()) do
    s.instanceId,s.instanceName=d.instanceId,d.title
    s.revision=s.revision+1
    local model=hud:DungeonTrackerModel(s)
    assert(model.dungeonId==d.id)
    local later,seen=false,{}
    for _,row in ipairs(model.rows) do
        assert(not seen[row.questId])
        seen[row.questId]=true
        if row.group=="accept" or row.group=="objective" or row.group=="turnin" then
            assert(not later,d.title)
        else later=true end
    end
    local rows=A.Dungeon.Tasks(d,s,A.Data,nil,true)
    local overview=A.Dungeon.RunOverview(d,s,rows,A.Data)
    assert(type(overview)=="string" and #overview>0,d.title)
    checked=checked+1
end
assert(checked==39)
print("PASS all 39 dungeon HUDs: local steps precede other locations, unique quest rows")

s.instanceId,s.instanceName=349,"玛拉顿"
local maps={[1443]="凄凉之地",[1450]="月光林地"}
local mapInfo=C_Map.GetMapInfo
C_Map.GetMapInfo=function(id)
    if arg[7]=="no-floors" and (id==280 or id==281) then return nil end
    if maps[id] then return {mapID=id,mapType=3,name=maps[id]} end
    return mapInfo(id)
end
local function render()
    s.revision=s.revision+1
    local model=hud:DungeonTrackerModel(s)
    local byQuest={}
    for _,row in ipairs(model.rows) do byQuest[row.questId]=row end
    return byQuest,hud.tracker.instanceRoster
end
local goals={{text="塞雷布拉斯钻石",type="item",targetKind="item",targetId=17703},
    {text="塞雷布拉斯魔棒",type="item",targetKind="item",targetId=17702}}
s.quests[7044]={title="玛拉顿的传说",objectives=goals}
local rows,roster=render()
assert(rows[s.faction=="Alliance" and 7065 or 7064].group=="outsideAccept")
assert(rows[7066].group=="accept" and roster.encounters[12238] and roster.afterKill[429])
assert(rows[7044].group=="objective" and rows[7044].progress:find("诺克赛恩") and rows[7044].progress:find("维利塔恩"))
assert(roster.encounters[12236] and roster.encounters[13282])
-- Both corpses must work even if the group clears purple before orange.
assert(roster.afterKill[422] and roster.afterKill[424])
goals[1].finished=true
s.questProgressRevision=(s.questProgressRevision or 0)+1
hud:DungeonTrackerModel(s)
assert(roster.afterKill[422] and not roster.afterKill[424] and not roster.encounters[12236])
rows,roster=render()
assert(rows[7044].progress=="诺克赛恩掉落魔棒" and not roster.encounters[12236])
s.quests[7044].ready=true
rows,roster=render()
assert(rows[7044].group=="turnin" and roster.encounters[13716])
s.quests[7044],s.completed[7044]=nil,true
rows,roster=render()
assert(not rows[7044] and rows[7046].group=="accept" and roster.encounters[13716])
s.quests[7046]={title="塞雷布拉斯节杖",objectives={{text="仪式",type="object",targetKind="object",targetId=178965}}}
rows=render()
assert(rows[7046].group=="objective" and rows[7046].progress:find("仪式"))
s.quests[7046].ready=true
rows=render()
assert(rows[7046].group=="turnin")
s.quests[7066]={title="生命之种",ready=true}
rows,roster=render()
assert(rows[7066].group=="outside" and rows[7066].progress:find("守护者雷姆洛斯") and not roster.afterKill[429])
print(s.faction..": Maraudon HUD: both scepter drops, remaining drop, Celebras turn-in and ritual pickup, post-Princess Seed of Life pickup cleared on acceptance.")

-- The amulet is the sole log objective; its five individual drops only change the bags.
s.quests={[7067]={title="贱民的指引",objectives={{type="item",targetId=17758,numRequired=1}}}}
s.bags={}
local outside,inside=405,2100
local function verifyStep(id,area,needle)
    local step=assert(A.Data:DungeonObjectiveStep(id,s))
    assert(step.area==area and step.text:find(needle,1,true),step.text)
    local q=A.Data:GetQuest(id,s)
    local point=A.Data:Target(q,s)
    if area then
        local actual=point and point.sourceAreaId or A.Data:UnmappedTargetArea(q,s,step.index)
        assert(actual==area,"wrong area for "..q.title..": "..tostring(actual))
    end
    return step
end
verifyStep(7067,outside,"无名预言者")
rows=render();assert(rows[7067].group=="beforePortal")
s.bags[17757]=1
s.inInstance=false
verifyStep(7067,outside,"第一可汗")
s.inInstance=true
verifyStep(7067,inside,"紫门内")
rows,roster=render()
assert(rows[7067].group=="objective" and roster.encounters[13739] and roster.encounters[12243])
s.bags[17765]=1
rows,roster=render()
assert(not rows[7067].progress:find("第五可汗") and not roster.encounters[13738])
for i=17761,17763 do s.bags[i]=1 end
verifyStep(7067,inside,"第四可汗（紫门内）")
rows,roster=render()
assert(roster.encounters[13739] and rows[7067].progress:find("第四可汗") and not rows[7067].progress:find("第一可汗"))
s.bags[17764]=1
assert(verifyStep(7067,nil,"合成联合坠饰").inventory)
local previousLog=C_QuestLog
C_QuestLog={GetNextWaypoint=function() return 1443,.5,.5 end}
assert(not s.position and not A.Data:Target(A.Data:GetQuest(7067,s),s))
C_QuestLog=previousLog
rows,roster=render()
assert(not roster.encounters[12242] and rows[7067].progress:find("五颗宝石已齐"))
s.quests[7067].ready=true
rows=render();assert(rows[7067].group=="outside")

local plantQuest=s.faction=="Alliance" and 7041 or 7029
local water={type="item",targetId=17696,numRequired=1,numFulfilled=0,text="装满水的天蓝水瓶"}
local plants={type="monster",numRequired=8,numFulfilled=0,text="已治愈的维利斯塔姆藤蔓"}
s.quests={[plantQuest]={title="维利塔恩的污染",objectives={water,plants}}}
verifyStep(plantQuest,outside,"橙色水晶池")
rows,roster=render();assert(rows[plantQuest].group=="beforePortal" and not roster.encounters[13696])
s.bags[17696]=1
s.inInstance=false;verifyStep(plantQuest,outside,"还差 8 株")
s.inInstance=true;verifyStep(plantQuest,inside,"还差 8 株")
water.finished,plants.numFulfilled=true,6
rows,roster=render()
assert(rows[plantQuest].progress:find("还差 2 株") and roster.encounters["object:178908"] and roster.encounters[13696])
plants.finished,plants.numFulfilled=true,8
s.quests[plantQuest].ready=true
rows,roster=render()
assert(rows[plantQuest].group=="outside" and not roster.encounters["object:178908"] and not roster.encounters[13696])
print(s.faction..": prophet, five gem inventory stages, combination, empty and filled vial, vine credit and outdoor turn-ins.")


local d=A.Dungeon.Catalog()["reference:349"]
local rod={text="塞雷布拉斯魔棒",type="item",targetKind="item",targetId=17702}
local diamond={text="塞雷布拉斯钻石",type="item",targetKind="item",targetId=17703}
s.bags={}
s.quests={[7044]={title="玛拉顿的传说",objectives={diamond,rod}},[plantQuest]={title="维利塔恩的污染",objectives={
    {type="item",targetId=17696},{type="monster",targetId=13696,numRequired=8,numFulfilled=0}}}}
s.completed={}
s.inInstance=false
local function entry()
    return A.Dungeon.TaskApproach({kind="dungeonEnter",areaId=2100,title=d.title},s,A.Data)
end
assert(entry().kind=="dungeonEnter" and entry().text:find("橙门") and entry().text:find("装水"))
s.bags[17696]=1;s.inInstance=true
local function instructions()
    s.revision=s.revision+1
    return hud:DungeonTrackerModel(s).instruction
end
s.bags[17696]=nil
assert(instructions():find("进门前漏项") and instructions():find("装水"))
s.bags[17696]=1
assert(instructions():find("8 株"))
local choices={}
for _,id in ipairs({plantQuest,7044}) do
    choices[#choices+1]={questId=id,status="objective",currentInstance=true,
        actions={{kind="objective",questId=id,areaId=2100}}}
end
s.taskBatch={id=d.id,baselines={}}
assert(A.Dungeon.TaskBatchStage(choices,s,A.Data)[1].questId==plantQuest)

s.maraudonWing="purple"
assert(instructions():find("维利塔恩并拾取塞雷布拉斯钻石"))
assert(A.Dungeon.TaskBatchStage(choices,s,A.Data)[1].questId==7044)
s.taskBatch=nil
local stages={{kind="objective",targetId=17702,questId=7044},{kind="objective",targetId=17703,questId=7044}}
A.Dungeon.SortRunSteps(stages,d,s)
assert(stages[1].targetId==17703)
s.bags[17703]=1;diamond.finished=true
s.maraudonWing="orange"
s.quests[plantQuest].ready=true
assert(instructions():find("诺克赛恩并拾取塞雷布拉斯魔棒"))
s.bags[17702]=1;rod.finished=true;s.quests[7044].ready=true
assert(instructions():find("塞雷布拉斯交付"))
s.quests[7044]=nil;s.completed[7044]=true
assert(instructions():find("节杖"))
s.quests={[s.faction=="Alliance" and 7065 or 7064]={title="大地的污染",objectives={{type="monster",targetId=12201}}}}
s.inInstance=false;s.bags[17191]=1
assert(entry().text:find("使用塞雷布拉斯节杖"))
s.bags[17191]=nil;assert(not entry().text:find("使用塞雷布拉斯节杖"))
s.inInstance=true
A.Dungeon.encounterVisit={instanceId=349,difficulty=s.instanceDifficultyId,kills={[429]="瑟莱德丝公主"}}
assert(instructions():find("刚出现的扎尔塔"))
print("PASS route: orange pool, alternate purple entry, both real drops, Celebras, optional scepter shortcut, post-Princess pickup")

-- A book belongs to the library even though the cathedral guide recaps all four wings.
do
    local abbey=A.Dungeon.Catalog()["reference:189"]
    local id,item=s.faction=="Alliance" and 1050 or 1049,s.faction=="Alliance" and 5536 or 5535
    s.inInstance=false;s.instanceId=nil;s.quests={[id]={objectives={{type="item",targetId=item}}}}
    local cue=A.Dungeon.RunCue(abbey,s,{kind="objective",questId=id})
    assert(cue and cue.door=="图书馆" and cue.text,cue and cue.door)
    local hint,gate=A.Dungeon.RunEntrance(abbey,s,{kind="dungeonEnter"})
    assert(hint:find("图书馆",1,true) and gate and gate.map==1420)
    local rows={{id=id,title="书籍",allowed=true,group=2,areaId=796}}
    local route=A.Dungeon.RunOverview(abbey,s,rows,A.Data)
    assert(route:find("驯犬者洛克希") and route:find(s.faction=="Alliance" and "泰坦神话" or "堕落者纲要"))
    assert(not route:find("|cffffcf76大教堂|r"))
    s.quests[id].ready=true
    rows={{id=id,title="书籍",allowed=true,group=1,position={map=1455,x=.5,y=.5,entityName="交付人"}}}
    route=A.Dungeon.RunOverview(abbey,s,rows,A.Data)
    assert(route:find("出本交付") and route:find("交付人") and not route:find("入口"))
    print("PASS route: correct faction library book, library-only instructions, actual door and hand-in-only itinerary")
end

-- Verify catalog coverage independently of current character level and the optional guide.
local D=A.Dungeon
local withTasks,withBosses,withStops,withEntrance,targets,questCount=0,0,0,0,0,0
for _,instance in pairs(D.Catalog()) do
    local d=instance
    s.quests,s.completed,s.bags={}, {}, {}
    s.instanceId,s.inInstance,s.instanceDifficultyId=d.instanceId,true,1
    local title=D.RunOverview(d,s,{},A.Data)
    local hasBoss,hasStop=false,false
    for _,record in ipairs(A.DungeonCatalog.routeStops[d.instanceId] or {}) do
        local encounter=A.DungeonCatalog.encounters[record.id]
        assert(encounter.instanceId==d.instanceId)
        if encounter.difficultyId==0 or encounter.difficultyId==1 then
            hasBoss=true;hasStop=hasStop or record.stop
            assert(title:find(encounter.title,1,true),d.title.." · "..encounter.title)
        end
    end
    if hasBoss then withBosses=withBosses+1 end
    if hasStop then withStops=withStops+1 end
    if #d.entrances>0 or d.entryHint then
        withEntrance=withEntrance+1
        assert(not title:find("暂无已核实的入口位置",1,true),d.title)
    end
    if next(d.quests.Alliance) or next(d.quests.Horde) then withTasks=withTasks+1 end
    for id,relation in pairs(d.quests[s.faction]) do
        if relation~="preparation" then
            local q=A.Data:GetQuest(id,s)
            if q then
                local goals,points,_,areas=A.Data:ReferenceObjectiveTargets(q,s)
                s.quests[id]={title=q.title,objectives=goals}
                local included=false
                for i,o in ipairs(goals) do
                    local point=points and points[i]
                    local area=areas and areas[i]
                    if D.TaskInstance(point,s,A.Data,area)==d then
                        local cue=D.RunCue(d,s,{kind="objective",questId=id,objectiveIndex=i,position=point,
                            targetId=o.targetId,targetKind=o.targetKind,text=o.text})
                        assert(cue and cue.text and cue.text~="",d.title.." "..id.." "..o.text)
                        if cue.encounter then assert(A.DungeonCatalog.encounters[cue.encounter].instanceId==d.instanceId) end
                        targets=targets+1;included=true
                    end
                end
                if included then questCount=questCount+1 end
                s.quests[id]=nil
            end
        end
    end
end
assert(withTasks==29 and withBosses==32 and withStops==22 and withEntrance==33)
assert(questCount>100 and targets>150,questCount.." quests, "..targets.." goals")
print(string.format("PASS all 39 maps: %d with indexed quests, %d with entrance, %d with normal encounters, %d with atlas order; %d quests / %d located objectives (%s)",withTasks,withEntrance,withBosses,withStops,questCount,targets,s.faction))

local fort=D.Catalog()["reference:3039"]
local eye=s.faction=="Alliance" and 94982 or 94968
local book=s.faction=="Alliance" and 94972 or 94984
s.quests={
    [eye]={title="莫格之眼",objectives={{type="item",text="莫格之眼",targetKind="item",targetId=267086,numRequired=1,numFulfilled=0}}},
    [book]={title="暮光宝典",objectives={{type="item",text="暮光宝典",targetKind="item",targetId=267104,numRequired=1,numFulfilled=0}}},
}
s.instanceId,s.instanceDifficultyId=3039,1
local function step(id) return {kind="objective",questId=id,areaId=16842,title=s.quests[id].title} end
local stages={step(eye),step(book)}
D.SortRunSteps(stages,fort,s)
assert(stages[1].questId==book,stages[1].questId)
D.encounterVisit={instanceId=3039,difficulty=1,count=1,kills={[3449]="纳古克"}}
local cue=D.RunCue(fort,s,step(book))
assert(cue.text:find("拾取纳古克掉落的暮光宝典",1,true) and cue.lootPending)
s.revision=s.revision+1
local display=hud:DungeonTrackerModel(s)
assert(hud.tracker.instanceRoster.afterKill[3449] and display.instruction:find("拾取",1,true))
s.quests[book].ready=true
s.revision=s.revision+1;hud:DungeonTrackerModel(s)
assert(not hud.tracker.instanceRoster.afterKill[3449])
D.encounterVisit=nil

local city=D.Catalog()["reference:2970"]
s.instanceId,s.inInstance=2970,true
s.quests={[95791]={objectives={{type="monster",targetId=260353,text="盐水先知验尸官",numFulfilled=2,numRequired=3},
    {type="monster",targetId=260042,text="德雷德莱斯船长",numFulfilled=0,numRequired=1}}}}
local side=D.WalkCue(city,s,{questId=95791,kind="objective",objectiveIndex=1})
local captain=D.WalkCue(city,s,{questId=95791,kind="objective",objectiveIndex=2})
assert(side.along and side.text:find("2/3",1,true) and not side.encounter)
assert(captain.encounter==3476 and captain.text:find("德雷德莱斯船长",1,true))
s.quests[95791].objectives[1].finished=true
assert(D.WalkCue(city,s,{questId=95791,kind="objective"}).encounter==3476)
print("PASS Krol'dok book before eye, boss loot reminder clears on quest credit, Drowned City incidental mob and captain are separate")
-- A count change refreshes the visible cue without invalidating a full plan.
local trinkets=95789
s.quests={[trinkets]={title="可疑的盐水先知",objectives={{type="item",targetKind="item",targetId=270333,
    text="注入巫毒的神器",numRequired=8,numFulfilled=2}}}}
s.revision=s.revision+1
local ui=hud:DungeonTrackerModel(s)
assert(ui.instruction:find("2/8",1,true),ui.instruction)
local inside=hud.tracker.instanceRoster.inside
s.quests[trinkets].objectives[1].numFulfilled=7
s.questProgressRevision=(s.questProgressRevision or 0)+1
ui=hud:DungeonTrackerModel(s)
assert(inside==hud.tracker.instanceRoster.inside and ui.instruction:find("7/8",1,true),ui.instruction)
print("PASS live partial item credit refreshes the next cue without rebuilding the dungeon roster")
local goal=s.quests[trinkets].objectives[1]
goal.numFulfilled,goal.finished=8,true
s.quests[trinkets].ready=true
s.quests[95791]={title="德雷德莱斯船长",objectives={{type="monster",text=db.Npc.Get(260353,"name"),numRequired=3,numFulfilled=3,finished=true},
    {type="monster",text=db.Npc.Get(260042,"name"),numRequired=1,numFulfilled=0}}}
s.revision=s.revision+1
ui=hud:DungeonTrackerModel(s,{kind="objective",questId=trinkets})
local handin
for _,row in ipairs(ui.rows) do if row.questId==trinkets then handin=row end end
assert(handin and handin.kind=="turnin" and handin.group~="focus" and not s.completed[trinkets])
assert(ui.instruction:find("船长",1,true) and not ui.instruction:find("7/8",1,true),ui.instruction)
print("PASS Drowned City: eight artifacts awaiting hand-in; continue to the captain")


-- The real two-quest exit must retain the captain and change direction with party readiness.
do
    local outdoor={}
    for k,v in pairs(s) do outdoor[k]=v end
    local map=A.Data.maps[city.entryArea]
    local native=C_Map.GetMapInfo
    C_Map.GetMapInfo=function(id)
        if id==map then return {mapID=map,mapType=3,name="荆棘谷"} end
        return native(id)
    end
    local _,entrance=D.WalkEntrance(city,outdoor,nil,A.Data)
    outdoor.inInstance,outdoor.instanceId,outdoor.position=false,0,entrance
    outdoor.instanceName,outdoor.level,outdoor.questCount=nil,40,2
    A.char.turnIns={}
    D:TaskBatchSnapshot(outdoor,s)
    assert(outdoor.taskBatch and outdoor.taskBatch.baselines[95789] and outdoor.taskBatch.baselines[95791],"missing exit candidates")
    local choices=D.TaskBatchChoices(outdoor,A.Data)
    local selected,reason=D.TaskBatchStage(choices,outdoor,A.Data)
    assert(reason and selected[1].questId==95789,reason)
    dofile(root.."/tests/fixtures.lua").Party(outdoor)
    selected,reason=D.TaskBatchStage(choices,outdoor,A.Data)
    if entrance then assert(reason and selected[1].questId==95791,reason)
    else assert(reason and selected[1].questId==95789,reason) end
    print("PASS Drowned City exit: hand in artifacts solo; "..(entrance and "group at the entrance returns for the captain" or "unknown entrance keeps the hand-in"))
    A.char.taskBatch=nil;C_Map.GetMapInfo=native
end

-- Quest starters change from boss, to corpse, to the player's inventory.
do
    local starters={{36,373,2874,639,2747},{43,6981,10441,3654,592},{47,6522,17008,4421,2778},
        {109,3373,10454,5709,3584},{229,5089,12780,9568,275},{2998,95664,270866,260326,3482},{2998,95810,270865,260326,3482}}
    s.quests,s.bags,s.completed,s.taskBatch,s.level={},{},{},nil,60
    s.inInstance,s.instanceDifficultyId=true,1
    local verified=0
    for _,link in ipairs(starters) do
        local map,id,item,npc,encounter=unpack(link)
        s.instanceId=map
        D.encounterVisit=nil
        local q=A.Data:GetQuest(id,s)
        local point,issue,pickup=A.Data:Target(q,s)
        assert(not issue and pickup and pickup.cue and pickup.cue.npc==npc and pickup.cue.encounter==encounter,id)
        local d=D.Catalog()["reference:"..map]
        assert(D.TaskInstance(point,s,A.Data,pickup.areaId)==d)
        assert(hud.StarterTone(pickup)=="blue",id)
        if A.Eligibility.Check(q,s,A.Data) then
            local rows,roster=render()
            assert(rows[id] and rows[id].group=="accept" and roster.encounters[npc] and roster.afterKill[encounter],id)
            D.encounterVisit={instanceId=map,difficulty=1,count=1,kills={[encounter]=true}}
            rows,roster=render()
            assert(rows[id].progress:find("已被击败",1,true) and roster.afterKill[encounter],id)
            assert(hud.StarterTone(rows[id].dungeonAction.pickupItem)=="gold",id)
            s.bags[item]=1
            rows,roster=render()
            assert(rows[id].progress:find("使用",1,true) and not rows[id].progress:find("击败",1,true))
            assert(hud.StarterTone(rows[id].dungeonAction.pickupItem)=="green",id)
            local function stillNotified()
                for _,warning in ipairs(roster.afterKill[encounter] or {}) do
                    if warning.step.questId==id then return true end
                end
            end
            assert(not stillNotified())
            s.quests[id]={title=q.title,ready=true}
            rows,roster=render()
            assert(not stillNotified() and rows[id] and rows[id].group~="accept")
            s.quests[id],s.completed[id],s.bags[item]=nil,true,nil
            rows=render()
            assert(not rows[id])
            verified=verified+1
        end
    end
    assert(verified>=3)
    assert(not D.StarterDrop(8623,s,db))
    D.encounterVisit=nil
    print("PASS seven unique starter links; "..verified.." eligible pickups through hand-in, including corpse and bag transitions ("..s.faction..")")
end

-- Cross-instance objectives recorded under an outdoor quest category remain local
-- even when the client and database provide no floor pin for this stage.
do
    local id=96075
    local q=A.Data:GetQuest(id,s)
    s.completed,s.bags={},{}
    s.quests={[id]={title=q.title,objectives={
        {type="item",targetKind="item",targetId=272019},{type="item",targetKind="item",targetId=272018},
        {type="item",targetKind="item",targetId=272017}}}}
    local oldTargets,oldArea=A.Data.ObjectiveTargets,A.Data.UnmappedTargetArea
    function A.Data:ObjectiveTargets(quest,...)
        if quest.id==id then return {} end
        return oldTargets(self,quest,...)
    end
    function A.Data:UnmappedTargetArea(quest,...)
        if quest.id~=id then return oldArea(self,quest,...) end
    end
    s.instanceId=230
    local _,roster=render()
    assert(roster.byQuest[id] and roster.afterKill[2790] and not roster.afterKill[275])
    s.instanceId=229
    _,roster=render()
    assert(roster.byQuest[id] and roster.afterKill[275] and roster.afterKill[3069] and not roster.afterKill[2790])
    s.quests[id].objectives[2].finished=true
    s.questProgressRevision=s.questProgressRevision+1
    hud:DungeonTrackerModel(s)
    for _,entry in ipairs(roster.afterKill[275] or {}) do assert(entry.step.questId~=id) end
    assert(roster.afterKill[3069] and roster.byQuest[id].objectiveIndex==3)
    A.Data.ObjectiveTargets,A.Data.UnmappedTargetArea=oldTargets,oldArea
    s.quests={[2770]={objectives={{type="item",targetId=8707}}}}
    s.instanceId=209
    local cue=D.RunCue(D.Catalog()["reference:209"],s,{kind="objective",questId=2770,objectiveIndex=1})
    assert(cue.text:find("敲锣",1,true))
    print("PASS cross-instance credit without pins, and Zul'Farrak summoning instructions")
end
