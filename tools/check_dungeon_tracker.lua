-- Run with the pinned database and the same arguments as tools/quest_runtime.lua.
local root=assert(arg[1])
local A,db=dofile(root.."/tools/quest_runtime.lua")
for _,file in ipairs({"Planner/DungeonTasks.lua","UI/Main.lua","UI/Tracker.lua"}) do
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
goals[1].finished=true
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
