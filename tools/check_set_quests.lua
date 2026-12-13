-- Run with tools/quest_runtime.lua arguments from the QuestieDB emulator.
local root=arg[1]
local A,db,run=dofile(root.."/tools/quest_runtime.lua")
local F=dofile(root.."/tests/fixtures.lua")
for _,file in ipairs({"Data/DungeonLoot","Data/RaidLoot","Planner/DungeonRoute","Planner/DungeonWalk","Planner/DungeonTasks",
    "Data/Attunements","Planner/Attunements","Planner/Endgame","Planner/SetQuests"}) do
    assert(loadfile(root.."/"..file..".lua"))("AiLeveling",A)
end
A.Flights=nil
C_Map.GetMapInfo=function(id) return {mapID=id,mapType=3,name="地图"} end
local checked,exchanges,inside=0,0,0
for _,class in ipairs({"PALADIN","WARRIOR","HUNTER","DRUID","PRIEST","SHAMAN","MAGE","ROGUE","WARLOCK"}) do
    local s=F.State()
    s.level,s.clientVersion,s.clientBuild,s.faction,s.class,s.raceId=58,"1.60.1","70862",arg[3],class,tonumber(arg[5])
    s.classMask,s.raceMask=db.Enum.classKeys[class],db.Enum.raceMaskById[s.raceId]
    s.position={map=1423,x=0.5,y=0.5};s.completionKnown=true
    s.attunement="t05";s.accessItems={};s.items={}
    local g=assert(A.SetQuests.Guide(s))
    for index,id in ipairs(g.steps) do
        local q=assert(A.Data:GetQuest(id))
        local tag=class.." "..id.." "..q.title
        local ok,why=A.Eligibility.Check(q,s,A.Data)
        assert(ok,tag.." "..tostring(why))
        local p=A.Attunements.Progress(g,s,A.Data)
        assert(p.next.id==id and p.count==index-1,tag)
        if p.missing then
            local needed=(db.Quest.Get(id,"objectives") or {})[3]
            for _,o in ipairs(needed) do
                if o[1]~=21928 and o[1]~=22381 then
                    assert(p.missing==o[1] and p.source,tag.." requires "..o[1])
                    local sample=s.faction=="Horde" and 22381 or 21928
                    s.bags[sample]=15
                    s.quests[id]={ready=false,title=q.title,objectives={}}
                    local drop=run(function() return A.Planner.Build(s,A.Data,{}).fallback end)
                    assert(drop.kind=="dungeonEnter" and drop.position and drop.title:find(p.itemName,1,true),tag.." T0 navigation "..drop.kind)
                    s.quests[id],s.bags[sample]=nil,nil
                    s.accessItems[o[1]]="held"
                    p=A.Attunements.Progress(g,s,A.Data)
                    exchanges=exchanges+1
                end
            end
            assert(not p.missing,tag)
        end
        for _,kind in ipairs({"accept","objective","turnin"}) do
            if kind~="accept" then s.quests[id]={ready=kind=="turnin",title=q.title,objectives=A.Data:ReferenceObjectiveTargets(q,s)} end
            local plan=run(function() return A.Planner.Build(s,A.Data,{}) end)
            local a=assert(plan.fallback)
            assert(a.questId==id and (a.kind==kind or a.kind=="dungeonEnter"),tag.." "..a.kind.." "..tostring(a.text))
            if kind~="objective" then assert(a.position,tag.." "..kind.." missing position") end
            if a.kind=="dungeonEnter" then
                local inst=assert(A.Dungeon.TaskInstance(nil,s,A.Data,a.questAction.areaId),tag)
                local previous=s.position
                s.inInstance,s.instanceId,s.position=true,inst.instanceId,nil
                local within=run(function() return A.Planner.Build(s,A.Data,{}) end)
                local nextAction=within.fallback
                assert(nextAction.kind==kind and nextAction.questId==id and nextAction.text,tag.." inside "..nextAction.kind)
                if kind=="objective" then assert(within.setTip and nextAction.text==within.setTip,tag.." room hint") end
                s.inInstance,s.instanceId,s.position=false,nil,previous
                inside=inside+1
            end
            if class=="PALADIN" then print(id,kind,a.kind,a.position and a.position.map or "-",a.text) end
        end
        s.quests[id]=nil;s.completed[id]=true
        checked=checked+1
    end
    assert(A.Attunements.Progress(g,s,A.Data).done)
end
print(arg[3],checked,"steps",exchanges,"T0 items",inside,"inside actions")
