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
