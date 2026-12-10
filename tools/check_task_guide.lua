-- Real QuestieDB release + generated reference facts; offline character/map stubs only.
local root,package,faction=assert(arg[1]),assert(arg[2]),assert(arg[3])
local client,metadata=dofile("emulator/client.lua"),dofile("emulator/metadata.lua")
client.install({expansion="Forever",faction=faction,classFile="WARRIOR",locale="zhCN"})
metadata.load(package.."/QuestieDB_Forever.toc","QuestieDB")
local db=metadata.loadAddon(package.."/QuestieDB_Forever.toc","QuestieDB",package)
local A={clientVersion="1.60.1",build="70862",interface=16001,Navigation={Distance=function(_,a,b)
    if a and b and a.map==b.map then return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2)*1000 end
end}}
C_Map={GetMapInfo=function(id) return {mapID=id} end};C_QuestLog={}
for _,file in ipairs({"State.lua","Hearth.lua","Data/TaskFacts.lua","Data/ItemLimits.lua","Data/Experience.lua","Data/Flights.lua","Data/Questie.lua","Planner/Eligibility.lua",
    "Planner/Chains.lua","Planner/CombatXP.lua","Planner/TaskGuide.lua","Planner/TaskQueue.lua","Planner/Estimates.lua","Planner/Gear.lua","Planner/Progression.lua","Planner/Travel.lua","Planner/Flights.lua",
    "Planner/Supplies.lua","Planner/Dungeon.lua","Planner/Planner.lua","QuestAssist.lua"}) do
    assert(loadfile(root.."/"..file))("AiLeveling",A)
end
local function run(fn,label)
    local co=coroutine.create(fn)
    local started,maxResume,resumes=os.clock(),0,0
    while true do
        local tick=os.clock();local ok,value=coroutine.resume(co);assert(ok,value)
        maxResume=math.max(maxResume,os.clock()-tick);resumes=resumes+1
        if coroutine.status(co)=="dead" then
            if label then print(string.format("%s: %.1f ms CPU; %d resumes; longest %.1f ms",label,(os.clock()-started)*1000,resumes,maxResume*1000)) end
            return value
        end
    end
end
assert(A.Data:Connect(db));run(function() A.Data:BuildIndex() end,"task + service index")
local s=dofile(root.."/tests/fixtures.lua").State()
s.clientVersion,s.clientBuild,s.interface="1.60.1","70862",16001
s.maxXP=A.Experience.xpToLevel[1]
s.level=1;s.faction=faction;s.classMask=db.Enum.classKeys.WARRIOR;s.raceMask=db.Enum.raceMaskById[faction=="Alliance" and 1 or 2]
s.position={map=faction=="Alliance" and 1429 or 1411,x=0.5,y=0.5};s.completionKnown=true
local options={minutes=60,gearPreference="xp",dungeons=false,role="DAMAGER"}
do
    local fall=A.Data:GetQuest(472)
    assert(fall.requiredLevel==25 and fall.questLevel==30 and A.TaskGuide.XP(fall,25,s)==1200)
    local horn=A.Data:GetQuest(78307)
    assert(A.TaskGuide.XP(horn,23,s)==2300 and horn.preQuestSingle[1]==78261)
    assert(A.TaskGuide.XP(A.Data:GetQuest(421),16,s)==875)
    local autograph=A.Data:GetQuest(558)
    assert(autograph.taskFacts.hidden=="event" and A.TaskGuide.XP(autograph,20,s)==660)
    assert(A.TaskGuide.XP(A.Data:GetQuest(349),35,s)==nil)
    for _,id in ipairs({1374,6804}) do
        local allowed,reason=A.Eligibility.Check(A.Data:GetQuest(id),s,A.Data)
        assert(not allowed and reason=="无限版已停用")
    end
    local successor=A.Data:GetQuest(93128)
    -- Providers 1.0.13 and 1.1.5 encode this sole prerequisite as all-of and any-of respectively.
    local parents=successor.preQuestGroup or successor.preQuestSingle or {}
    assert(successor.requiredLevel==35 and #parents==1 and parents[1]==93122)
end
local plan=run(function() return A.Planner.Build(s,A.Data,options) end)
assert(plan.fallback and #plan.taskChoices>0)
for _,c in ipairs(plan.taskChoices) do
    if c.stages[1] then
        assert(c.stages[1].kind=="accept" and c.stages[#c.stages].kind=="turnin")
    else
        assert(c.lowValue or c.revisitLevel)
    end
    if c.questId==plan.fallback.questId then assert(not c.requireCheck) end
end
print(faction..": "..#plan.taskChoices.." reference task chains; automatic #"..plan.fallback.questId)
s.questCount=s.questLimit
local full=run(function() return A.Planner.Build(s,A.Data,options) end)
assert(full.fallback.kind=="selectionBlocked" and full.fallback.text:find("任务日志已满",1,true))
assert(#full.taskChoices==#plan.taskChoices)
for _,choice in ipairs(full.taskChoices) do if choice.stages[1] then assert(choice.acceptBlocked) end end
s.locked=plan.fallback.questId
local locked=run(function() return A.Planner.Build(s,A.Data,options) end)
assert(locked.fallback.kind=="selectionBlocked" and s.locked==plan.fallback.questId)
s.questCount=s.questLimit-1
local available=run(function() return A.Planner.Build(s,A.Data,options) end)
assert(available.fallback.kind=="accept" and available.fallback.questId==s.locked)
s.locked=nil;s.questCount=nil
print(faction..": full native quest count blocks automatic/manual acceptance; releasing one slot resumes the selected task")
local id=faction=="Alliance" and 7 or 788
local objective=db.Quest.Get(id,"objectives")[1][1]
s.quests[id]={title=A.Data:GetQuest(id).title,objectives={{text=db.Npc.Get(objective[1],"name").." 0/10",numFulfilled=0,numRequired=10}}}
plan=run(function() return A.Planner.Build(s,A.Data,options) end)
local chosen
for _,c in ipairs(plan.taskChoices) do if c.questId==id then chosen=c end end
assert(chosen and chosen.stages[1].kind=="objective" and chosen.stages[#chosen.stages].kind=="turnin")
assert(chosen.work==nil)
assert(chosen.timing and chosen.timing.seconds and chosen.timing.coarse and chosen.timing.travel>0)
print(string.format("straight-line travel #%d: %.1f seconds, movement %.1f seconds",id,chosen.timing.travel,chosen.timing.seconds))
assert(chosen.stages[#chosen.stages].position and chosen.remainingXP and chosen.remainingXP>0)
local recipient=chosen.stages[#chosen.stages].position
assert(recipient.entityKind=="npc" and recipient.entityId and recipient.entityName)
local actual=false
for _,npc in ipairs((db.Quest.Get(id,"finishedBy") or {})[1] or {}) do if npc==recipient.entityId then actual=true end end
assert(actual,"recipient identity must come from finishedBy")
print(string.format("delivery recipient #%d: NPC #%d %s",id,recipient.entityId,recipient.entityName))
print(string.format("accepted #%d: %d remaining steps, %.0f reference XP, turn-in located",id,#chosen.stages,chosen.remainingXP))
s.quests[id].ready=true
plan=run(function() return A.Planner.Build(s,A.Data,options) end)
for _,c in ipairs(plan.taskChoices) do if c.questId==id then assert(#c.stages==1 and c.stages[1].kind=="turnin") end end
print("native ready fact reduces remaining chain to turn-in only")
s.xp=399
local prediction=run(function() return A.Planner.Build(s,A.Data,options) end)
for _,choice in ipairs(prediction.taskChoices) do
    if choice.questId==id then
        assert(choice.forecast and not choice.forecast.uncertain and choice.forecast.level==2 and choice.forecast.xp==169)
        assert(choice.forecast.curveSource==A.Experience.source and s.level==1 and s.xp==399 and not s.completed[id])
        print(string.format("reference #%d: turn-in 170 XP -> level 2, 169/900; actual level and completion unchanged",id))
    end
end
print(string.format("reference service NPCs: %d; active flags vendor=%d repair=%d",A.Data.serviceCount,db.Enum.npcFlags.VENDOR,db.Enum.npcFlags.REPAIR))
print(string.format("reference trainer/inn NPCs: %d; active flags trainer=%d innkeeper=%d",A.Data.amenityCount,db.Enum.npcFlags.TRAINER,db.Enum.npcFlags.INNKEEPER))
for _,kind in ipairs({"bind","train"}) do
    local points=A.Data:AmenityPoints(s,kind);assert(#points>0)
    for _,point in ipairs(points) do
        local friendly=db.Npc.Get(point.npcId,"friendlyToFaction")
        assert(friendly=="AH" or friendly==(faction=="Alliance" and "A" or "H"))
        assert(point.position.map==s.position.map)
    end
    print(string.format("%s: %s -> #%d %s, %d local reference points",faction,kind,points[1].npcId,points[1].title,#points))
end
do
    local destination=faction=="Alliance" and 1436 or 1413
    local previous=C_Map.GetMapInfo
    C_Map.GetMapInfo=function(id)
        local info=previous(id)
        if id==s.position.map or id==destination then info.mapType=3 end
        return info
    end
    for _,kind in ipairs({"bind","train"}) do
        local points=A.Data:AmenityPoints(s,kind,{[s.position.map]=true,[destination]=true})
        local seen,remote={},0
        for _,point in ipairs(points) do
            local p=point.position
            assert(p.map==s.position.map or p.map==destination)
            local friendly=db.Npc.Get(point.npcId,"friendlyToFaction")
            assert(friendly=="AH" or friendly==(faction=="Alliance" and "A" or "H"))
            local key=string.format("%d:%d:%.9f:%.9f",point.npcId,p.map,p.x,p.y)
            assert(not seen[key]);seen[key]=true
            if p.map==destination then remote=remote+1 end
        end
        assert(remote>0)
        print(string.format("%s: cross-zone %s -> map %d, %d remote reference points",faction,kind,destination,remote))
    end
    C_Map.GetMapInfo=previous
end
for _,kind in ipairs({"vendor","repair"}) do
    s.freeSlots=kind=="vendor" and 0 or 10;s.durability=kind=="repair" and 0.1 or 1
    plan=run(function() return A.Planner.Build(s,A.Data,options) end)
    assert(plan.maintenance and plan.fallback and plan.fallback.kind=="service" and plan.fallback.serviceKind==kind)
    local action=plan.fallback
    local friendly=db.Npc.Get(action.npcId,"friendlyToFaction")
    assert(friendly=="AH" or friendly==(faction=="Alliance" and "A" or "H"))
    assert(not plan.best and not action.seconds and not action.moneyCost)
    print(string.format("%s: %s -> #%d %s, map %d %.1f %.1f, native resource completion required",faction,kind,
        action.npcId,action.title,action.position.map,action.position.x*100,action.position.y*100))
end
s.freeSlots=10;s.durability=1
plan=run(function() return A.Planner.Build(s,A.Data,options) end)
assert(not plan.maintenance and plan.fallback.questId==id)
print("resolved maintenance returns to the native ready task")

local lowCount=0
local fixture=dofile(root.."/tests/fixtures.lua")
for _,id in ipairs(A.Data.ids) do
    local q=A.Data:GetQuest(id)
    if q and q.questLevel and q.questLevel>0 and q.questLevel<50 then
        local probe=fixture.State()
        probe.level,probe.quests,probe.class=q.questLevel+10,{[id]={}},"WARRIOR"
        probe.classMask,probe.raceMask=s.classMask,s.raceMask
        local low=A.TaskGuide.LowValue(q,probe,A.Data)
        if low then
            assert(low.xp<=low.baseXP*0.25)
            probe.quests[id].ready=true;assert(not A.TaskGuide.LowValue(q,probe,A.Data))
            lowCount=lowCount+1
        end
    end
end
assert(lowCount>0)
print(string.format("real-data low-value checks: %d low-XP objectives still allow delivery when ready",lowCount))

do
    local pickupState=dofile(root.."/tests/fixtures.lua").State()
    pickupState.clientVersion,pickupState.clientBuild,pickupState.interface="1.60.1","70862",16001
    pickupState.level,pickupState.maxXP,pickupState.faction=3,A.Experience.xpToLevel[3],faction
    pickupState.classMask,pickupState.raceMask=s.classMask,s.raceMask
    pickupState.completionKnown=true
    local extraId=faction=="Alliance" and 33 or 790
    pickupState.completed[faction=="Alliance" and 783 or 4641]=true
    pickupState.quests[id]={title=A.Data:GetQuest(id).title,
        objectives={{text=db.Npc.Get(objective[1],"name").." 0/10",numFulfilled=0,numRequired=10}}}
    pickupState.currentTask=id
    -- Full-zone rectangle widths/heights from fixed 1.60.1.70862 UiMapAssignment.csv.
    local size=faction=="Alliance" and {3470.8332519532,2314.5830078125} or {5287.4996337891,3524.9998779297}
    local distance=A.Navigation.Distance
    A.Navigation.Distance=function(_,a,b)
        if a and b and a.map==b.map then return math.sqrt(((a.x-b.x)*size[1])^2+((a.y-b.y)*size[2])^2) end
    end
    pickupState.position=assert(A.Data:Target(A.Data:GetQuest(extraId),pickupState))
    local candidates=A.Data.Candidates
    A.Data.Candidates=function() return {id,extraId} end
    local pickup=A.TaskQueue.Pickup
    A.TaskQueue.Pickup=function() end
    local before=run(function() return A.Planner.Build(pickupState,A.Data,options) end)
    local baseline=assert(A.TaskQueue.Evaluate(before.taskOrder,pickupState,A.Navigation,A.Data))
    A.TaskQueue.Pickup=pickup
    local after=run(function() return A.Planner.Build(pickupState,A.Data,options) end,"native-zone pickup plan")
    assert(before.fallback.questId==id and after.fallback.kind=="accept" and after.fallback.questId==extraId)
    local queue=assert(after.taskQueue)
    assert(queue.xpKnown and queue.xp/queue.seconds>baseline.xp/baseline.seconds)
    assert(after.fallback.pickupResume and not pickupState.quests[extraId] and not pickupState.completed[id])
    print(string.format("%s real pickup #%d + #%d: %.1f seconds / %.0f XP -> %.1f seconds / %.0f XP (straight-line model)",
        faction,id,extraId,baseline.seconds,baseline.xp,queue.seconds,queue.xp))
    A.Data.Candidates=candidates
    local full=run(function() return A.Planner.Build(pickupState,A.Data,options) end,"full candidate pickup plan")
    assert(full.fallback and #full.taskChoices>1 and not pickupState.quests[extraId])
    print(string.format("%s full candidate pool: %d choices, next #%d %s",faction,#full.taskChoices,full.fallback.questId,full.fallback.kind))
    A.Navigation.Distance=distance
end

do
    local q=A.Data:GetQuest(60860)
    -- Older snapshots store this reward as 0/0, newer ones as 60/1.
    assert(q.questLevel==0 and q.requiredLevel==0 or q.questLevel==60 and q.requiredLevel==1)
    local context=dofile(root.."/tests/fixtures.lua").State()
    context.level=58
    context.faction,context.classMask,context.raceMask=faction,s.classMask,s.raceMask
    context.completionKnown=true
    for _,npc in ipairs(q.startedBy[1]) do
        local side=db.Npc.Get(npc,"friendlyToFaction")
        if side=="AH" or side==(faction=="Alliance" and "A" or "H") then
            context.position=A.Data:EntityPoints(db.Npc,npc)[1]
            if context.position then break end
        end
    end
    assert(context.position and not A.Data:Target(q,context))
    context.locked=q.id;local manual=assert(A.Data:Target(q,context));context.locked=nil
    context.questOffers={[manual.entityId]={[q.id]=true}}
    local offered=run(function() return A.Planner.TaskChoices(context,A.Data,A.Data:Candidates(context),true,options) end)
    local found
    for _,choice in ipairs(offered) do if choice.questId==q.id then found=choice end end
    assert(found and found.actions[1].position.entityId==manual.entityId)
    context.questOffers={[manual.entityId]={}}
    local unavailable=run(function() return A.Planner.Build(context,A.Data,options) end)
    assert(unavailable.fallback and unavailable.fallback.questId~=q.id)
    context.quests[q.id]={ready=true,objectives={}}
    assert(A.Data:Target(q,context) and not context.completed[q.id])
    print(faction..": real #60860 enters automatic choices only when offered; manual target and native ready delivery remain available")
end

do
    local ids=faction=="Horde" and {99101,97275} or {91741}
    for _,id in ipairs(ids) do
        local q=A.Data:GetQuest(id)
        local supplied=q.sourceItemId
        local context=dofile(root.."/tests/fixtures.lua").State()
        context.faction,context.classMask,context.raceMask=faction,s.classMask,s.raceMask
        context.clientVersion,context.clientBuild,context.interface="1.60.1","70862",16001
        context.position=s.position
        if id==91741 then context.bags[247834]=1 end
        context.position=assert(A.Data:Target(q,context))
        if id==91741 then assert(q.startedBy[3][1]==247834 and supplied~=247834) end
        assert(A.Data:CacheQuest(q,context) and supplied>0 and A.TaskGuide.XP(q,context.level,context)>0)
        local descriptions,_,complex=A.Data:ReferenceObjectiveTargets(q,context)
        assert(not complex and #descriptions==1 and descriptions[1].targetId==supplied and
            descriptions[1].numRequired==1 and descriptions[1].providedOnAccept)
        local first={kind="accept",questId=q.id,title=q.title,position=assert(A.Data:Target(q,context))}
        local stages,complete=A.TaskGuide.Stages(q,context,A.Data,first)
        assert(complete and #stages==2 and stages[2].kind=="turnin" and
            stages[2].itemRequirements[1].need==1 and stages[2].itemRequirements[1].providedOnAccept)
        assert(not context.quests[q.id] and not context.completed[q.id] and not context.bags[supplied])
        local saved=q.sourceItemId;q.sourceItemId=nil
        assert(not A.Data:CacheQuest(q,context));q.sourceItemId=saved
        local inventory=dofile(root.."/tools/continuous_inventory.lua")
        local active=assert(inventory.Accept(q,context,A.Data))
        assert(active.ready and context.bags[supplied]==1 and not context.completed[q.id])
        inventory.TurnIn(q.id,context)
        assert(context.completed[q.id] and context.bags[supplied]==0 and not context.quests[q.id])
        print(faction..": real #"..id.." previews accept + delivery; supplied item count is one; simulated turn-in consumes it")
    end
end

do
    local ids=faction=="Alliance" and {91733,490,99143,79096} or {97225,79093,97583,79096}
    local inventory=dofile(root.."/tools/continuous_inventory.lua")
    for _,id in ipairs(ids) do
        local q=assert(A.Data:GetQuest(id))
        local context=dofile(root.."/tests/fixtures.lua").State()
        context.faction,context.classMask,context.raceMask=faction,s.classMask,s.raceMask
        context.clientVersion,context.clientBuild,context.interface="1.60.1","70862",16001
        context.position=s.position
        local facts=assert(A.Data:CacheQuest(q,context))
        local descriptions,_,complex=A.Data:ReferenceObjectiveTargets(q,context)
        assert(not complex and #descriptions==#facts.objectives)
        for _,o in ipairs(descriptions) do
            local matched=false
            for _,fact in ipairs(facts.objectives) do
                if fact.id==o.targetId then assert(o.numRequired==fact.count);matched=true end
            end
            assert(matched)
        end
        local active=assert(inventory.Accept(q,context,A.Data))
        assert(not active.ready and not context.completed[id])
        local count=active.objectives[1].numRequired
        active.objectives[1].numRequired=count+1
        local requirements=A.TaskGuide.ItemRequirements(q,context,A.Data)
        local native=false
        for _,need in ipairs(requirements) do
            if need.targetId==active.objectives[1].targetId then assert(need.need==count+1);native=true end
        end
        assert(native);active.objectives[1].numRequired=count
        for index,o in ipairs(active.objectives) do
            assert(o.numRequired>0 and o.numRequired%1==0 and not o.providedOnAccept)
            context.bags[o.targetId]=o.numRequired-1
            inventory.Refresh(context);assert(not active.ready)
            inventory.Objective(id,index,context)
        end
        assert(active.ready and not context.completed[id])
        inventory.TurnIn(id,context)
        for _,o in ipairs(active.objectives) do assert(context.bags[o.targetId]==0) end
        print(faction..": real #"..id.." item counts complete collection and consumption; native quantities take priority")
    end
end

for _,row in ipairs(faction=="Horde" and {{97246,3368},{1507,5909}} or {{99047,6094}}) do
    local id,recipient=row[1],row[2]
    local q=assert(A.Data:GetQuest(id))
    local context=dofile(root.."/tests/fixtures.lua").State()
    context.faction,context.classMask,context.raceMask=faction,s.classMask,s.raceMask
    context.clientVersion,context.clientBuild,context.interface="1.60.1","70862",16001
    context.position=s.position
    if q.questLevel==-1 then
        context.class,context.classMask="WARLOCK",db.Enum.classKeys.WARLOCK
        for _,level in ipairs({20,30,59}) do
            context.level=level
            assert(A.Eligibility.Check(q,context,A.Data))
            local included=false
            for _,candidate in ipairs(A.Data:Candidates(context)) do if candidate==q.id then included=true end end
            assert(included and A.Data:DeliveryOnly(q,context) and not A.TaskGuide.XP(q,level,context))
        end
        context.level=19;assert(not A.Eligibility.Check(q,context,A.Data));context.level=20
    end
    assert(A.Data:DeliveryOnly(q,context))
    if q.questLevel>0 then assert(A.TaskGuide.XP(q,context.level,context)>0) end
    local stages,complete=A.TaskGuide.Stages(q,context,A.Data,
        {kind="accept",questId=q.id,title=q.title,position=assert(A.Data:Target(q,context))})
    assert(complete and #stages==2 and stages[2].kind=="turnin" and stages[2].position.entityId==recipient)
    context.quests[q.id]={objectives={}}
    local target=assert(A.Data:Target(q,context))
    assert(target.entityId==recipient and not context.quests[q.id].ready and not context.completed[q.id])
    print(faction..": real #"..id.." continues to the recipient for conversation and waits for native completion")
end
if faction=="Horde" then
    local q=assert(A.Data:GetQuest(98405))
    local context=dofile(root.."/tests/fixtures.lua").State()
    context.faction,context.class,context.classMask,context.raceMask="Horde","DRUID",db.Enum.classKeys.DRUID,db.Enum.raceMaskById[6]
    context.clientVersion,context.clientBuild,context.interface="1.60.1","70862",16001
    context.level=20;context.position=A.Data:EntityPoints(db.Npc,11802)[1]
    local text=assert((db.Quest.Get(q.id,"objectivesText") or {})[1])
    context.quests[q.id]={objectives={{type="event",text=text,finished=false}}}
    local choices=run(function() return A.Planner.TaskChoices(context,A.Data,{q.id},true,options) end)
    local action=assert(choices[1]).actions[1]
    assert(action.kind=="objective" and action.position.entityId==11957 and action.position.entityKind=="npc")
    assert(choices[1].stages[1].text==text and action.position.entityName==db.Npc.Get(11957,"name"))
    assert(action.position.map==1450 and action.position.x==.5463 and action.position.y==.7509)
    context.position=action.position
    assert(A.Data:Target(q,context).entityId==11957 and not context.quests[q.id].ready and not context.completed[q.id])
    context.quests[q.id].objectives[1].finished=true
    assert(#A.Data:ObjectiveTargets(q,context)==0 and not context.completed[q.id])
    context.quests[q.id].ready=true
    choices=run(function() return A.Planner.TaskChoices(context,A.Data,{q.id},true,options) end)
    assert(choices[1].actions[1].kind=="turnin" and choices[1].actions[1].position.entityId==11957)
    print("Horde: real #98405 event text locates Great Cat Spirit #11957; arrival leaves it unfinished; native completion enables turn-in")
end
if faction=="Horde" then
    local q=assert(A.Data:GetQuest(1464))
    local context=dofile(root.."/tests/fixtures.lua").State()
    context.faction,context.class,context.classMask,context.raceMask="Horde","SHAMAN",db.Enum.classKeys.SHAMAN,db.Enum.raceMaskById[6]
    context.clientVersion,context.clientBuild,context.interface="1.60.1","70862",16001
    context.level=15;context.position=A.Data:EntityPoints(db.Npc,5900)[1];context.bags[6636]=1
    context.completed[1525]=true
    assert(q.repeatable)
    local eligible,reason=A.Eligibility.Check(q,context,A.Data)
    assert(eligible,reason)
    assert(A.Data:DeliveryOnly(q,context),"Fire Sapta must be a delivery-only restock")
    assert(A.TaskGuide.ItemLimit(6636,context)==1 and A.TaskGuide.XP(q,context.level,context)==0)
    local held=run(function() return A.Planner.TaskChoices(context,A.Data,{q.id},true,options) end)
    assert(#held==1 and held[1].lowValue and not context.completed[q.id] and context.bags[6636]==1)
    local full=run(function() return A.Planner.Build(context,A.Data,options) end)
    assert(full.fallback and full.fallback.questId~=q.id)
    context.locked=q.id
    assert(run(function() return A.Planner.Build(context,A.Data,options) end).fallback.questId==q.id)
    context.locked=nil;context.bags[6636]=0
    local missing=run(function() return A.Planner.TaskChoices(context,A.Data,{q.id},true,options) end)
    assert(#missing==1 and not missing[1].lowValue)
    context.bags[6636]=1;context.quests[q.id]={ready=true,objectives={}}
    local active=run(function() return A.Planner.TaskChoices(context,A.Data,{q.id},true,options) end)
    assert(not active[1].lowValue and active[1].actions[1].kind=="turnin")
    print("Horde: real #1464 stops automatic restocking while Fire Sapta is held; consumption restores it; manual and accepted tasks remain available")
end
do
    local q=assert(A.Data:GetQuest(273))
    local row=assert(db.Quest.Get(q.id,"objectives")[5][1])
    assert(#row[1]>1,"real multi-target fixture changed")
    local context={position=s.position,faction=faction,completed={},quests={[q.id]={objectives={
        {type="monster",targetKind="killcredit",targetId=row[2]}}}}}
    local action={kind="objective",questId=q.id,objectiveIndex=1}
    local targets=A.QuestAssist.TargetNPCs(action,context,A.Data)
    local seen={};for _,npc in ipairs(targets) do assert(not seen[npc.id]);seen[npc.id]=true end
    for _,npcId in ipairs(row[1]) do assert(seen[npcId],"missing real kill-credit NPC #"..npcId) end
    context.quests[q.id].objectives[1].finished=true
    assert(#A.QuestAssist.TargetNPCs(action,context,A.Data)==0)
    print(faction..": real #273 exposes "..#targets.." kill-credit NPC targets and removes completed objectives")
end

if faction=="Horde" then
    local q=assert(A.Data:GetQuest(889));local context={}
    for key,value in pairs(s) do context[key]=value end
    context.level,context.quests,context.completed=20,{}, {[5052]=true,[889]=true}
    context.position=assert(A.Data:Target(q,context))
    assert(q.repeatable and A.TaskGuide.XP(q,20,context)==0)
    local function choices() return run(function() return A.Planner.TaskChoices(context,A.Data,{q.id},true,options) end) end
    assert(choices()[1].lowValue)
    local next=run(function() return A.Planner.Build(context,A.Data,options) end)
    assert(next.fallback and next.fallback.questId~=q.id)
    context.locked=q.id;assert(not choices()[1].lowValue);context.locked=nil
    context.quests[q.id]={ready=true,objectives={}};assert(not choices()[1].lowValue)
    context.quests={};context.completed[q.id]=nil;assert(not choices()[1].lowValue)
    local unknown=assert(A.Data:GetQuest(16));assert(A.TaskGuide.XP(unknown,20,context)==0)
    context.completed[16]=true;assert(not A.TaskGuide.LowValue(unknown,context,A.Data))
    print("Horde: real #889 is deprioritized after turn-in at 0 XP; manual, active and first-run remain; #16 rewards an item")
    local courier=assert(A.Data:GetQuest(79007))
    context.quests,context.completed={},{};context.level=20
    context.position=assert(A.Data:Target(courier,context))
    assert(A.Data:DeliveryOnly(courier,context))
    local stages,complete=A.TaskGuide.Stages(courier,context,A.Data,{kind="accept",questId=courier.id,position=context.position})
    assert(complete and #stages==2 and stages[2].kind=="turnin")
    local recipient=stages[2].position
    assert(recipient.entityKind=="object" and recipient.entityId==415107)
    context.quests[courier.id]={objectives={}}
    assert(A.Data:Target(courier,context).entityId==recipient.entityId)
    assert(not context.quests[courier.id].ready and not context.completed[courier.id])
    print("Horde: real #79007 continues to one of its actual object recipients; native completion remains required")
    local pet=assert(A.Data:GetQuest(97583))
    context.level,context.quests,context.completed=10,{}, {[pet.id]=true}
    context.position=assert(A.Data:Target(pet,context))
    assert(A.Data:CacheQuest(pet,context).companionReward==275682 and A.TaskGuide.XP(pet,context.level,context)==0)
    assert(A.TaskGuide.LowValue(pet,context,A.Data))
    local continued=run(function() return A.Planner.Build(context,A.Data,options) end)
    assert(continued.fallback and continued.fallback.questId~=pet.id)
    context.locked=pet.id;assert(not A.TaskGuide.LowValue(pet,context,A.Data));context.locked=nil
    context.quests[pet.id]={objectives={}};assert(not A.TaskGuide.LowValue(pet,context,A.Data));context.quests={}
    context.clientVersion="other";assert(not A.TaskGuide.LowValue(pet,context,A.Data));context.clientVersion="1.60.1"
    context.completed={};assert(not A.TaskGuide.LowValue(pet,context,A.Data))
    print("Horde: real #97583 companion repeat yields to leveling after turn-in; first-run, active and manual remain")
end

-- Legacy entries remain browseable until the actual NPC offers them.
do
    local q=assert(A.Data:GetQuest(78270));local context={}
    for key,value in pairs(s) do context[key]=value end
    context.level,context.quests,context.completed=23,{},{}
    context.class,context.classMask="ROGUE",db.Enum.classKeys.ROGUE
    context.quests[78261]={objectives={}} -- The work order belongs to the active parent quest.
    context.position=assert(A.Data:Target(q,context))
    local descriptions=A.Data:ReferenceObjectiveTargets(q,context)
    assert(#descriptions==1 and descriptions[1].targetId==210187 and descriptions[1].numRequired==1)
    assert(A.TaskGuide.XP(q,23,context)==0 and not A.Data:DeliveryOnly(q,context))
    local function choice() return run(function() return A.Planner.TaskChoices(context,A.Data,{q.id},true,options) end)[1] end
    assert(choice().requireCheck)
    context.locked=q.id;assert(choice());context.locked=nil
    context.questOffers={[4086]={[q.id]=true}};assert(not choice().requireCheck)
    context.questOffers=nil;context.quests[q.id]={objectives=descriptions}
    assert(not choice().requireCheck and not context.quests[q.id].ready and not context.completed[q.id])
    context.quests={};context.clientVersion="other";assert(A.Data:CacheQuest(q,context)==nil)
    print(faction..": real #78270 keeps its work-order requirement; automatic selection waits for the actual NPC offer; active and manual remain")
end

-- Reused plant names must preserve the quest's object identity. A live ready
-- pin can resolve a disputed site even if it is far from the catalogue point.
do
    local context={faction=faction,quests={},completed={},bags={}}
    for _,sample in ipairs({{996,174600,0.5754,0.200},{4465,174713,0.4013,0.4440},{4116,174597,0.5058,0.1392}}) do
        local id,object,x,y=unpack(sample)
        local q=assert(A.Data:GetQuest(id,context))
        local accept=assert(A.Data:Target(q,context))
        assert(accept.entityId==object and accept.map==1448)
        assert(math.abs(accept.x-x)<.00001 and math.abs(accept.y-y)<.00001)
        context.quests[id]={ready=true,mapPin={ready=true,map=1448,x=.36,y=.52}}
        local handin=assert(A.Data:Target(q,context))
        assert(handin.entityId==object and handin.x==.36 and handin.y==.52)
        context.quests[id]=nil
    end
    local plans=assert(A.Data:Target(A.Data:GetQuest(1194,context),context))
    assert(plans.entityId==20805 and plans.travelHint:find("引开"))
    assert(A.Eligibility.UnconfirmedQuest(8319,context))
    for _,id in ipairs({8318,8323,8324}) do assert(not A.Eligibility.UnconfirmedQuest(id,context)) end
    if db.Npc.Get(247449,"spawns") then
        for _,id in ipairs({3505,91497}) do
            context.quests[id]={ready=true}
            local p=assert(A.Data:Target(A.Data:GetQuest(id,context),context))
            assert(p.entityId==247449 and p.map==1447)
        end
        assert(A.Data:QuestContact(91500,"startedBy",context).entityId==247449)
    end
    print(faction..": repeatable plant contacts, native turn-in override, silithid exchange and Azshara tome handoffs passed")
end
