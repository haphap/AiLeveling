return function(test,eq,F,plan,setupMap)
local function fixture()
    local quests={}
    for id=1,5 do quests[id]=F.Quest(id);quests[id].verified=false end
    quests[1].preQuestGroup={3};quests[5].requiredLevel=40
    local s,data=F.State(),F.Data(quests)
    s.clientVersion,s.clientBuild,s.faction="1.60.1","70862","Alliance"
    data.maps={[100]=2,[200]=1}
    local d={id="ref",reference=true,title="测试副本",instanceId=42,areas={100},entrances={{200,20,30}},
        quests={Alliance={[1]="inside",[2]="inside",[5]="inside"}}}
    data.Target=function(_,q,state)
        local active=state.quests[q.id]
        local map=active and not active.ready and q.id<=2 and 2 or not active and q.id==2 and 3 or 1
        return {map=map,x=q.id/10,y=0.3,entityKind="npc",entityId=active and active.ready and 99 or q.id,entityName="任务NPC"}
    end
    data.ObjectiveTargets=function(_,q) return {{map=q.id<=2 and 2 or 1,x=q.id/10,y=0.3,objectiveIndex=1}} end
    local B={Data=data,state=s,char={turnIns={},skipped={}},Navigation=F.Navigation,ready=true,
        settings={minutes=60,gearPreference="xp",dungeons=true,role="DAMAGER"},
        DungeonCatalog={version="1.60.1",build="70862",entries={ref=d}}}
    for _,file in ipairs({"State.lua","Planner/Eligibility.lua","Planner/Chains.lua","Planner/Travel.lua","Planner/Gear.lua",
        "Planner/Progression.lua","Planner/Supplies.lua","Planner/Dungeon.lua","Planner/DungeonRoute.lua","Planner/DungeonWalk.lua","Planner/DungeonTasks.lua",
        "Planner/TaskGuide.lua","Planner/TaskQueue.lua","Planner/Planner.lua","Planner/Selection.lua","UI/Main.lua","UI/Tracker.lua"}) do
        assert(loadfile(file))("AiLeveling",B)
    end
    data.chainIndex=B.Chains.NewIndex()
    for _,q in pairs(quests) do B.Chains.IndexQuest(data.chainIndex,q,data) end
    B.State.Refresh=function()
        s.locked=B.char.locked;s.skipped=B.char.skipped
        B.Selection:Snapshot(s);B.Dungeon:TaskBatchSnapshot(s)
    end
    return B,s,data,quests,d
end
local function run(name,fn)
    test(name,function()
        local old,afk=C_Map,UnitIsAFK
        C_Map={GetMapInfo=function(id) return {name="任务区域",mapType=id==2 and 4 or 3} end}
        UnitIsAFK=function() return false end
        fn();C_Map=old;UnitIsAFK=afk
    end)
end
run("本级解锁复用副本准入与职业条件，合并同链起点，保留区域选择",function()
    local B,s,data,q,d=fixture()
    B.DungeonCatalog.recommendedLevels={[42]={20,26}}
    s.regionTarget={map=1}
    local function openings()
        local co=coroutine.create(function() return B.Dungeon.SuggestTaskBatch(s,data,B.settings) end)
        while true do
            local ok,result,_,_,offers=coroutine.resume(co)
            assert(ok,result)
            if coroutine.status(co)=="dead" then eq(result,nil);return offers end
        end
    end
    eq(openings()[1].dungeonId,d.id)
    s.level=19;eq(#openings(),0);s.level=20
    s.completed[2]=true;eq(openings()[1].rewards.count,1)
    s.skipped[3]="ignored";eq(#openings(),0);s.skipped[3]=nil
    data.classStarts={[20]={3,4,5}}
    for _,id in ipairs({3,4}) do
        q[id].requiredClasses=1;q[id].title="职业试炼";q[id].nextQuestInChain=99
    end
    s.position={map=1,x=.41,y=.3}
    local offers=B.TaskGuide.ClassOpenings(s,data)
    eq(#offers,1);eq(offers[1].questId,4)
    s.classMask=2;eq(#B.TaskGuide.ClassOpenings(s,data),0)
    s.classMask=1;s.quests[4]={};eq(#B.TaskGuide.ClassOpenings(s,data),0)
    eq(s.regionTarget.map,1)
end)
run("副本实测收益计入任务、交通与等队，同队跨级借样本不跨职责",function()
    local B,s,data,_,d=fixture()
    assert(loadfile("Planner/CombatXP.lua"))("AiLeveling",B)
    data.Recipient=function(_,q,p) return {entityId=p.entityId,entityKind=p.entityKind} end
    s.position={map=1,x=.2,y=.3}
    s.quests[2]={rewardXP=1200,rewardXPLevel=s.level,objectives={{text="目标",numFulfilled=0,numRequired=1}}}
    local C=B.CombatXP
    s.combatHistory={[C.Context(s,d.instanceId)..":visit"]={xp=6000,seconds=600,n=2}}
    local function trip(wait)
        B.settings.waitMinutes=wait
        local co=coroutine.create(function() return B.Dungeon.SuggestTaskBatch(s,data,B.settings) end)
        while true do
            local ok,result=coroutine.resume(co)
            assert(ok,result)
            if coroutine.status(co)=="dead" then return result.trip end
        end
    end
    eq(trip(0).rate,12);eq(trip(20).rate,4)
    s.quests[2].rewardXP=12000
    eq(trip(0).rate,30)
    s.level=s.level+1;assert(C.Run(s,42).estimated)
    s.role="HEALER";eq(C.Run(s,42),nil)
end)
run("任务信息区分副本多步前置、任选、阵营和普通后续",function()
    local B,s,data,q,d=fixture()
    q[3].preQuestSingle={4,5}
    q[2].breadcrumbForQuestId=1
    q[2].nextQuestInChain=1
    data.chainIndex=B.Chains.NewIndex()
    for _,quest in pairs(q) do B.Chains.IndexQuest(data.chainIndex,quest,data) end
    local label=B.UI.DungeonPrerequisite
    eq(label(3),"副本前置 · 测试副本")
    eq(label(4),"副本前置 · 测试副本（可选）")
    eq(label(2),nil);eq(label(1),nil)
    s.quests[3]={ready=true}
    eq(label(3),"副本前置 · 测试副本")
    s.faction="Horde";eq(label(3),nil)
    d.quests.Horde={[4]="preparation",[1]="inside"}
    s.classMask=2;q[1].requiredClasses=1
    eq(label(4),"副本前置 · 测试副本");eq(label(3),nil)
    s.classMask=1
    eq(label(3),"副本前置 · 测试副本")
end)
run("入口前置随接取、完成和交付接续，接齐本内任务后停止提示",function()
    local B,s,data,_,d=fixture()
    local D=B.Dungeon
    s.position={map=1,x=.2,y=.3}
    eq(D.NearEntrance(s,data),d)
    local row,required=D.EntrancePreparation(d,s,data)
    eq(row.id,3);assert(required)
    s.quests[3]={objectives={}}
    eq(D.EntrancePreparation(d,s,data).group,2)
    s.quests[3].ready=true
    eq(D.EntrancePreparation(d,s,data).group,1)
    s.quests[3]=nil;s.completed[3]=true
    eq(D.EntrancePreparation(d,s,data).id,1)
    s.quests[1]={objectives={}}
    eq(D.EntrancePreparation(d,s,data).id,2)
    s.skipped[2]="ignored";eq(D.EntrancePreparation(d,s,data),nil);s.skipped[2]=nil
    s.quests[2]={objectives={}}
    eq(D.EntrancePreparation(d,s,data),nil)
    s.position.x=.9;eq(D.NearEntrance(s,data),nil)
    s.position.x=.2
    B.DungeonCatalog.entries.other={title="另一副本",instanceId=43,entrances=d.entrances}
    eq(D.NearEntrance(s,data),nil)
    B.Navigation.manual={title=d.title};eq(D.NearEntrance(s,data),d);B.Navigation.manual=nil
end)
run("副本分区入口和庄园子区域可触发提示，离开后恢复",function()
    local B,s,data=fixture()
    local old,sub=DF_NS,GetSubZoneText
    local west={title="厄运之槌",instanceId=429}
    local manor={title="密斯特曼托庄园",instanceId=3109}
    B.DungeonCatalog.entries.west=west
    B.DungeonCatalog.entries["reference:3109"]=manor
    DF_NS={DungeonEntry={dire_maul_west={1,60,30}}}
    s.position={map=1,x=.6,y=.3}
    eq(B.Dungeon.NearEntrance(s,data),west)
    s.position.map=1431
    GetSubZoneText=function() return "密斯特曼托庄园" end
    eq(B.Dungeon.NearEntrance(s,data),manor)
    GetSubZoneText=function() return "暮色森林" end
    eq(B.Dungeon.NearEntrance(s,data),nil)
    DF_NS,GetSubZoneText=old,sub
end)
run("区域规划按实际地点提示副本前置、交付及异地接取，不改区内路线",function()
    local B,s,data,_,d=fixture()
    d.entrances={{200,20,30}}
    data.maps[200]=4
    s.regionTarget={map=1,title="野外",ids={4}}
    local function hints()
        local result=plan(s,data,B.settings,B)
        eq(result.fallback.questId,4);eq(result.suggestedDungeon,nil)
        return result.regionDungeons
    end
    local maps=hints()
    eq(maps[1][1].row.id,3);assert(maps[1][1].pre)
    eq(maps[3][1].row.id,2);eq(maps[4][1].row.id,3);assert(maps[4][1].remote)
    s.quests[3]={objectives={}};eq(hints()[1][1].row.group,2)
    s.quests[3].ready=true;eq(hints()[1][1].row.group,1)
    s.quests[3]=nil;s.completed[3]=true;eq(hints()[1][1].row.id,1)
    s.skipped[2]="ignored";eq(hints()[3],nil)
    s.quests[1]={objectives={}};assert(hints()[4][1].inside)
    s.quests[1].ready=true;eq(hints()[1][1].row.group,1)
    s.quests[1]=nil;s.completed[1]=true;eq(next(hints()),nil)
    B.settings.dungeons=false;eq(hints(),nil)
end)
run("点击入口提示先执行指定前置，交付后保留整组并解除优先",function()
    local B,s,data,_,d=fixture()
    s.position={map=3,x=.2,y=.3}
    assert(B.Dungeon:StartTaskBatch(d.id,3))
    local function step(kind)
        B.State:Refresh()
        local a=plan(s,data,B.settings,B).fallback
        eq(a.questId,3);eq(a.kind,kind)
    end
    step("accept");s.quests[3]={objectives={}};step("objective")
    s.quests[3].ready=true;step("turnin")
    s.completed[3]=true;s.quests[3]=nil;B.State:Refresh()
    eq(s.taskBatch.entryQuest,nil);assert(s.taskBatch.baselines[1] and s.taskBatch.baselines[2])
end)
run("本次副本的野外交付跨过读图逐项接续，普通任务和新接取点不插队",function()
    local B,s,data,_,d=fixture()
    B.DungeonCatalog.entries.ref=nil;d.id="reference:42";B.DungeonCatalog.entries[d.id]=d
    s.completed[3]=true
    s.quests[1]={ready=true};s.quests[2]={ready=true};s.quests[4]={ready=true}
    s.inInstance,s.instanceId,s.position=true,42,nil
    local p=plan(s,data,B.settings,B)
    eq(p.fallback.kind,"dungeonLeave");assert(d.quests.Alliance[p.fallback.questId])
    local previous={}
    for key,value in pairs(s) do previous[key]=value end
    s.inInstance,s.instanceId,s.position=false,0,{map=1,x=0,y=0}
    B.indexReady=true;s.quests,s.questCount={},0
    B.Dungeon:TaskBatchSnapshot(s,previous)
    assert(B.char.taskBatch.handinsOnly);eq(B.char.taskBatch.baselines[4],nil)
    s.quests,s.questCount=previous.quests,3
    -- The same snapshot is rebuilt on reload with another pickup available.
    s.level=40;B.State:Refresh();eq(s.taskBatch.baselines[5],nil)
    for i=1,2 do
        p=plan(s,data,B.settings,B)
        local id=p.fallback.questId;eq(p.fallback.kind,"turnin");assert(s.quests[id] and id~=4)
        B.State:TurnedIn(id);s.quests[id]=nil;B.State:Refresh()
    end
    eq(B.char.taskBatch,nil);assert(s.quests[4])
    s.inInstance,s.instanceId=true,42;s.quests[2]={ready=true}
    B.Selection:Automatic();s.inInstance=false;B.Dungeon:TaskBatchSnapshot(s,previous)
    eq(B.char.taskBatch,nil)
end)
run("提前出本比较领奖和再进本，组队、路程和实测清怪收益改变选择",function()
    for _,explicit in ipairs({false,true}) do
        local B,s,data,q,d=fixture()
        d.id="reference:42";B.DungeonCatalog.entries={["reference:42"]=d}
        d.entrances={{200,20,30}}
        s.completed[3]=true
        s.inInstance,s.instanceId,s.position=true,42,{map=2,x=0.2,y=0.3}
        local far={map=1,x=0.95,y=0.95,entityKind="npc",entityId=99,entityName="交付人"}
        local target=data.Target
        data.Target=function(self,quest,state)
            if (state.quests[quest.id] or {}).ready then return far end
            return target(self,quest,state)
        end
        s.quests[1]={ready=true,rewardXP=900,rewardXPLevel=20}
        s.quests[2]={rewardXP=1200,rewardXPLevel=20,objectives={{text="船长",numRequired=1,numFulfilled=0}}}
        s.quests[4]={ready=true}
        if explicit then assert(B.Dungeon:StartTaskBatch(d.id)) end
        local previous={};for k,v in pairs(s) do previous[k]=v end
        s.inInstance,s.instanceId,s.position=false,0,{map=1,x=0.20,y=0.30}
        B.Dungeon:TaskBatchSnapshot(s,previous)
        assert(s.taskBatch.entered and s.taskBatch.baselines[2] and not s.taskBatch.baselines[4])
        local function check(kind,id,reason)
            local p=plan(s,data,B.settings,B)
            eq(p.fallback.kind,kind);eq(p.fallback.questId,id)
            assert(p.taskBatch.exitReason:find(reason,1,true),p.taskBatch.exitReason)
        end
        check("turnin",1,"队伍")
        F.Party(s);check("dungeonEnter",2,"入口")
        s.position=far;check("turnin",1,"就近")
        s.position={map=1,x=0.2,y=0.3}
        assert(loadfile("Planner/CombatXP.lua"))("AiLeveling",B)
        local key=B.CombatXP.Context(s,d.instanceId)..":visit"
        s.combatHistory={[key]={xp=120,seconds=1800}}
        check("turnin",1,"预计经验/小时")
        s.combatHistory[key]={xp=10000,seconds=300}
        check("dungeonEnter",2,"预计经验/小时")
        s.combatHistory[key]={xp=120,seconds=1800}
        s.group.members="original";previous.group={members="original"}
        B.Dungeon:TaskBatchSnapshot(s,previous)
        check("dungeonEnter",2,"原队仍在")
        s.group.members="replacement";B.State:Refresh()
        check("turnin",1,"预计经验/小时")
        s.instanceEntryError="进入次数受限"
        local p=plan(s,data,B.settings,B);eq(p.fallback.kind,"turnin")
        s.instanceEntryError=nil
        if explicit then
            s.inInstance,s.instanceId,s.position=true,42,{map=2,x=0.2,y=0.3}
            B.State:Refresh();eq(plan(s,data,B.settings,B).fallback.questId,2)
        else
            B.State:TurnedIn(1);s.quests[1]=nil;B.State:Refresh()
            eq(s.taskBatch,nil);assert(s.quests[2])
        end
    end
end)
run("副本内点选收集任务后达标，保留整组并导航下一项，最后再交",function()
    local B,s,data,q,d=fixture()
    d.id="reference:42";B.DungeonCatalog.entries[d.id]=d
    s.completed[3]=true
    s.inInstance,s.instanceType,s.instanceId,s.position=true,"party",42,{map=2,x=0.1,y=0.3}
    s.quests[1]={objectives={{text="材料",type="item",numRequired=8,numFulfilled=7}}}
    s.quests[2]={objectives={{text="首领",type="monster",numRequired=1,numFulfilled=0}}}
    local target=data.Target
    data.Target=function(self,quest,state)
        local point=target(self,quest,state)
        if quest.id==1 then point.map=2 end -- Its recipient is right beside the player.
        return point
    end
    assert(B.Dungeon:StartTaskBatch(d.id))
    assert(loadfile("Navigation.lua"))("AiLeveling",B)
    local nav=B.Navigation
    nav.Distance=F.Navigation.Distance
    nav.RefreshPins=function() end;nav.Update=function() end
    B.QuestAssist={Update=function() end}
    assert(B.Dungeon:ContinueTask(d,1,true));assert(nav.manual)
    eq(nav:Current().questId,1);assert(B.char.taskBatch);eq(B.char.locked,nil)
    s.quests[1].objectives[1]={text="材料",type="item",numFulfilled=8,numRequired=8,finished=true}
    s.quests[1].ready=true;s.revision=s.revision+1
    assert(nav.StaleAction({kind="objective",questId=1,targetId=81,itemGain=2},s,{revision=s.revision,itemStock={[81]=8}}))
    local p=plan(s,data,B.settings,B);B.plan=p;nav:SetPlan(p)
    eq(nav:Current().kind,"objective");eq(nav:Current().questId,2)
    eq(nav.manual,nil);eq(s.completed[1],nil);assert(s.taskBatch.baselines[1])
    local function questGroup()
        for _,row in ipairs(B.Dungeon.Tasks(d,s,data)) do if row.id==1 then return row.group end end
    end
    eq(questGroup(),1)
    local batch=s.taskBatch;s.taskBatch=nil
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"objective");eq(p.fallback.questId,2)
    s.taskBatch=batch;s.quests[2].ready=true;s.revision=s.revision+1
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"turnin");eq(p.fallback.questId,1)
    s.quests[1]=nil;s.completed[1]=true;B.State:Refresh()
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"dungeonLeave");eq(p.fallback.questId,2)
end)
run("接齐本外任务才提醒返程炉石，绑定和入本后收起",function()
    local B,s,data,quests=fixture()
    assert(loadfile("Services.lua"))("AiLeveling",B)
    quests[5].requiredLevel=1
    local target=data.Target
    data.Target=function(self,q,state)
        if q.id==5 and not state.quests[5] then return {map=2,x=0.4,y=0.3} end
        return target(self,q,state)
    end
    local inn={kind="bind",npcId=99,title="交付地旅店",position={map=1,x=0.1,y=0.3}}
    data.AmenityPoints=function() return {inn} end
    B.Navigation=setmetatable({Near=function(self,a,b,r)
        local distance=self:Distance(a,b)
        return distance~=nil and distance<=r
    end},{__index=B.Navigation})
    s.completed[3]=true;s.bags[6948]=1;s.quests[1]={objectives={}}
    assert(B.Dungeon:StartTaskBatch("ref"))
    local function reminder()
        B.State:Refresh()
        local p=plan(s,data,B.settings,B)
        return B.UI.TrackerModel(s,p,p.fallback,false,{}).bindingReminder
    end
    eq(reminder(),nil)
    s.quests[2]={objectives={}}
    assert(reminder():find(inn.title,1,true))
    s.hearthPoint=inn.position;eq(reminder(),nil)
    s.hearthPoint=nil;s.inInstance,s.instanceId=true,42;eq(reminder(),nil)
    s.inInstance,s.instanceId=false,0;eq(reminder(),nil)
end)
run("接齐前经过远端交付旅店，比较保留和换绑的整段返程",function()
    local B,s=fixture()
    for _,file in ipairs({"Hearth.lua","Planner/Estimates.lua","Planner/Flights.lua","Services.lua"}) do
        assert(loadfile(file))("AiLeveling",B)
    end
    local port={map=1,x=.1,y=.2,entityName="港口联系人"}
    local town={map=3,x=.1,y=.2,entityName="镇内联系人"}
    B.Navigation={Distance=function(_,a,b)
        return math.abs(a.x-b.x)*1000+math.abs(a.map-b.map)*4000
    end}
    function B.Navigation:Near(a,b,r) return a and b and self:Distance(a,b)<=r end
    s.position,s.hearthReady,s.now,s.bags[6948],s.taskBatch=town,0,0,1,{}
    s.hearthPoint,s.hearthBindingKey={map=2,x=.1,y=.2},"旧旅店"
    local inn={title="旅店老板",bindName="镇上",position=town,npcId=9}
    local journey={entryMap=1,before={{action={kind="accept",questId=3}}},inside={},after={}}
    for id,point in ipairs({port,port,town,town}) do
        point.entityId=point.map
        journey.after[id]={action={kind="turnin",questId=id,position=point}}
    end
    local plan={taskBatch={journey=journey,rewards={active=3}},bindingChoices={town={stop=inn}}}
    local function hint() return B.Services.DungeonBindingReminder(plan,s) end
    assert(hint():find("找港口联系人交2项 → 炉石回镇上，找镇内联系人交2项",1,true))
    eq(s.hearthBindingKey,"旧旅店");eq(s.hearthPoint.map,2)
    -- A reachable inn can shorten the trip even when the recipient is outside town.
    local outpost={map=3,x=.8,y=.2,entityName="哨站联系人"}
    for index=3,4 do journey.after[index].action.position=outpost end
    local detour=assert(hint());assert(detour:find("炉石回镇上，再去任务区域找哨站联系人",1,true))
    journey.after[5]={action={kind="turnin",questId=5}}
    journey.before={};assert((hint() or ""):find("进本前确认炉石",1,true))
    journey.after[5]=nil;journey.before={{action={kind="accept",questId=3}}}
    for index=3,4 do journey.after[index].action.position=town end
    s.hearthReady=9999;eq(hint(),nil)
    s.hearthReady=0;s.hearthPoint=town;eq(hint(),nil)
    s.hearthPoint=nil;s.position=port;eq(hint(),nil)
end)
run("多入口副本按当前可用交通选择更快入口",function()
    local B,s,data,_,d=fixture()
    d.entrances={{200,20,30},{200,90,30}}
    s.interface,s.money,s.transportKnown=16001,100,true
    s.unlocked={["taxi:1"]=true,["taxi:2"]=true}
    s.taxiAvailability={["1:2"]=true};s.taxiCosts={["1:2"]=20}
    s.taxiDepartures={[1]=s.position};s.taxiLandings={["1:2"]={map=1,x=0.9,y=0.3}}
    B.Estimates={flightBoardSeconds=3,hearthSeconds=10}
    B.FlightData={version="test",clientVersion="1.60.1",build=70862,interface=16001,
        nodes={[1]={instance=0,factionMask=1},[2]={instance=0,factionMask=1}},durations={Alliance={["1:2"]=1}}}
    assert(loadfile("Planner/Flights.lua"))("AiLeveling",B)
    local action={kind="objective",questId=1,title="本内目标",position={map=2,x=0.1,y=0.3}}
    local entry=B.Dungeon.TaskApproach(action,s,data)
    assert(entry.position.x==0.9,"flight must select the faster entrance");eq(entry.questId,1)
    s.money=0;eq(B.Dungeon.TaskApproach(action,s,data).position.x,0.9)
    s.money=100;s.transportKnown=false;eq(B.Dungeon.TaskApproach(action,s,data).position.x,0.2)
    s.transportKnown=true;s.taxiCosts={};eq(B.Dungeon.TaskApproach(action,s,data).position.x,0.9)
    s.taxiAvailability["1:2"]=false
    assert(loadfile("Hearth.lua"))("AiLeveling",B)
    s.hearthPoint={map=1,x=0.9,y=0.3};s.hearthBindingKey="旅店";s.hearthReady=0;s.hearthCooldown=3600;s.bags[6948]=1
    assert(B.Dungeon.TaskApproach(action,s,data).position.x==0.9,"hearth must select the faster entrance")
    s.bags[6948]=nil;eq(B.Dungeon.TaskApproach(action,s,data).position.x,0.2)
    eq(s.completed[1],nil);eq(s.money,100)
end)
run("副本等队保留准备与批次，附近已接目标可中断并随时恢复入口",function()
    local B,s,data,q=fixture()
    B.settings.waitMinutes=10;s.completed[3]=true
    s.quests[1]={objectives={{text="本内目标",numRequired=1,numFulfilled=0}}}
    s.quests[2]={objectives={{text="本内目标",numRequired=1,numFulfilled=0}}}
    s.quests[4]={objectives={{text="野外目标",type="monster",numRequired=1,numFulfilled=0}}}
    assert(B.Dungeon:StartTaskBatch("ref"))
    local p=plan(s,data,B.settings,B);eq(p.fallback.kind,"dungeonEnter")
    assert(B.Dungeon:ToggleTaskBatchWait());eq(s.taskBatch.waiting,true)
    assert(B.Dungeon.ValidTaskBatch(B.char.taskBatch))
    eq(B.Dungeon.ValidTaskBatch({id="ref",baselines={[1]=0},waiting="yes"}),false)
    p=plan(s,data,B.settings,B)
    eq(p.fallback.kind,"objective");eq(p.fallback.questId,4)
    eq(p.taskBatch.waiting,true);eq(p.taskBatch.remaining,2);eq(B.char.taskBatch.baselines[4],nil)
    eq(s.completed[4],nil);eq(s.quests[1].ready,nil)
    eq(p.travelActions[#p.travelActions].questId,4)
    local model=B.UI.TrackerModel(s,p,p.fallback,false);assert(model.hint:find("等队",1,true))
    assert(B.Dungeon:ToggleTaskBatchWait());eq(s.taskBatch.waiting,nil)
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"dungeonEnter");eq(p.fallback.questId,1)
    assert(B.Dungeon:ToggleTaskBatchWait())
    B.settings.waitMinutes=0;p=plan(s,data,B.settings,B);eq(p.fallback.kind,"dungeonWait");eq(p.fallback.position,nil)
    B.settings.waitMinutes=10
    s.quests[4].objectives[1].type="event";p=plan(s,data,B.settings,B);eq(p.fallback.kind,"dungeonWait")
    s.quests[4].objectives[1].type="monster"
    local blocked=B.TaskGuide.ItemGainBlocked
    B.TaskGuide.ItemGainBlocked=function(action,state) return action.questId==4 or blocked(action,state) end
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"dungeonWait");B.TaskGuide.ItemGainBlocked=blocked
    s.quests[4].ready=true
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"dungeonWait")
    s.quests[4].ready=nil;s.dead=true
    p=plan(s,data,B.settings,B);assert(p.fallback.questId~=4);s.dead=nil
    s.quests[2]=nil
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"accept");eq(p.fallback.questId,2)
    s.quests[2]={objectives={{text="本内目标",numRequired=1,numFulfilled=0}}}
    local distance=B.Navigation.Distance
    B.Navigation.Distance=function(_,a,b) if a.map==b.map then return 100000 end end
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"dungeonWait")
    B.Navigation.Distance=distance
    B.refreshAt=1;eq(B.Dungeon:ToggleTaskBatchWait(),false);eq(B.char.taskBatch.waiting,true);B.refreshAt=nil
    s.inInstance,s.instanceId,s.position=true,42,{map=2,x=0,y=0}
    B.State:Refresh();eq(B.char.taskBatch.waiting,nil)
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"objective");assert(p.fallback.questId~=4)
end)
run("关闭副本建议排除自动进本且不拖住同收件人的野外交付",function()
    local B,s,data=fixture();s.completed[3]=true;B.settings.dungeons=false
    s.quests[1]={objectives={{text="本内目标",numRequired=1,numFulfilled=0}}}
    s.quests[2]={ready=true,objectives={}}
    local p=plan(s,data,B.settings,B)
    eq(p.fallback.questId,2);eq(p.fallback.kind,"turnin")
    local blocked;for _,c in ipairs(p.taskChoices) do if c.questId==1 then blocked=c end end
    assert(blocked.entryBlocked and blocked.entryBlocked:find("已关闭副本建议",1,true))
    eq(#B.TaskGuide.DeliveryGroups(p.taskChoices,s),0)
    local model=B.UI.TrackerModel(s,p,p.fallback,false)
    local row;for _,r in ipairs(model.rows) do if r.questId==1 then row=r end end
    eq(row,nil);eq(s.completed[1],nil)
    B.settings.dungeons=true;p=plan(s,data,B.settings,B)
    eq(p.fallback.questId,2);eq(p.fallback.kind,"turnin") -- Hand in local work before leaving for the dungeon.
    for _,c in ipairs(p.taskChoices) do if c.questId==1 then eq(c.entryBlocked,nil) end end
end)
run("关闭副本建议不自动接取含本内阶段任务但保留手选及任务组",function()
    local B,s,data=fixture();s.completed[3]=true;B.settings.dungeons=false
    data.ReferenceObjectiveTargets=function(_,q)
        return {{text="任务目标",numRequired=1,numFulfilled=0}},data:ObjectiveTargets(q)
    end
    local target=data.Target
    data.Target=function(self,q,state)
        local point=target(self,q,state)
        if not state.quests[q.id] then point.map=1 end
        return point
    end
    local p=plan(s,data,B.settings,B)
    assert(p.fallback.questId~=1 and p.fallback.questId~=2)
    local checked=0;for _,c in ipairs(p.taskChoices) do
        if c.questId==1 or c.questId==2 then assert(c.entryBlocked);checked=checked+1 end
    end;eq(checked,2)
    assert(B.Selection:LockQuest(1));p=plan(s,data,B.settings,B)
    eq(p.fallback.questId,1);eq(p.fallback.kind,"accept")
    s.quests[1]={objectives={{text="本内目标",numRequired=1,numFulfilled=0}}}
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"dungeonEnter")
    assert(B.Dungeon:StartTaskBatch("ref"));p=plan(s,data,B.settings,B)
    eq(p.fallback.questId,2);eq(p.fallback.kind,"accept")
    s.quests[2]={objectives={{text="本内目标",numRequired=1,numFulfilled=0}}}
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"dungeonEnter")
end)
run("关闭副本建议仍继续当前本内目标及出本交付，缺图目标同样门控",function()
    local B,s,data=fixture();s.completed[3]=true;B.settings.dungeons=false
    s.completed[2],s.completed[4]=true,true
    s.quests[1]={objectives={{text="本内目标",numRequired=1,numFulfilled=0}}}
    local target=data.Target
    data.Target=function(self,q,state)
        if q.id==1 and not state.quests[1].ready then return end
        return target(self,q,state)
    end
    data.ObjectiveTargets=function() return {} end
    data.UnmappedTargetArea=function(_,q,state)
        if q.id==1 and not state.quests[1].ready then return 100,1 end
    end
    local p=plan(s,data,B.settings,B);eq(p.fallback.kind,"dungeonBlocked");eq(p.fallback.position,nil)
    assert(p.fallback.text:find("已关闭副本建议",1,true))
    s.inInstance,s.instanceId,s.position=true,42,{map=2,x=0,y=0}
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"objective");eq(p.fallback.questId,1)
    data.QuestContact=function(_,id,group)
        eq(id,1);eq(group,"finishedBy");return {entityKind="npc",entityId=10,entityName="交付人"}
    end
    local inside=B.Dungeon.TaskApproach({kind="turnin",questId=1,areaId=100},s,data)
    eq(inside.targetKind,"npc");eq(inside.targetId,10);eq(inside.position,nil)
    data.QuestContact=nil
    s.quests[1].ready=true;p=plan(s,data,B.settings,B);eq(p.fallback.kind,"dungeonLeave")
    s.inInstance=false;s.position={map=1,x=0,y=0}
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"turnin");eq(s.completed[1],nil)
end)
run("关闭副本建议先继续当前本内目标，完成后不自动转入另一个副本",function()
    local B,s,data=fixture();s.completed[3]=true;B.settings.dungeons=false
    s.completed[2],s.completed[4]=true,true
    B.DungeonCatalog.entries.other={title="另一个副本",instanceId=43,areas={300},entrances={{200,50,50}}}
    data.maps[300]=4
    s.quests[1]={objectives={{text="本内目标",numRequired=1,numFulfilled=0},{text="另一本目标",numRequired=1,numFulfilled=0}}}
    data.ObjectiveTargets=function() return {{map=2,x=0.1,y=0.1,objectiveIndex=1},{map=4,x=0.2,y=0.2,objectiveIndex=2}} end
    local target=data.Target
    data.Target=function(self,q,state)
        if q.id==1 and state.quests[1] and not state.quests[1].ready then
            return data:ObjectiveTargets()[state.quests[1].objectives[1].finished and 2 or 1]
        end
        return target(self,q,state)
    end
    s.inInstance,s.instanceId,s.position=true,42,{map=2,x=0,y=0}
    local p=plan(s,data,B.settings,B);eq(p.fallback.kind,"objective");eq(p.fallback.position.map,2)
    s.quests[1].objectives[1].finished=true
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"dungeonBlocked")
    assert(p.fallback.text:find("已关闭副本建议",1,true));eq(s.completed[1],nil)
end)
run("副本整组先接齐可行任务，完成前置后入本，整组完成再出本交付",function()
    local B,s,data,q=fixture()
    local clock,now=GetTime,100;GetTime=function() return now end
    s.quests[4]={ready=true};B.char.locked=4
    assert(B.Dungeon:StartTaskBatch("ref"));eq(B.char.locked,nil)
    eq(B.char.taskBatch.baselines[1],0);eq(B.char.taskBatch.baselines[2],0);eq(B.char.taskBatch.baselines[5],nil)
    -- An accepted outdoor dungeon objective must not send us away from an available pickup here.
    local target=data.Target
    s.quests[3]={objectives={{text="远处准备目标",numRequired=1,numFulfilled=0}}}
    data.Target=function(self,quest,state)
        if quest.id==2 and not state.quests[2] then return {map=1,x=0.4,y=0.3} end
        return target(self,quest,state)
    end
    local p=plan(s,data,B.settings,B);eq(p.fallback.questId,2);eq(p.fallback.kind,"accept")
    s.quests[3]=nil;data.Target=target
    p=plan(s,data,B.settings,B)
    eq(p.fallback.questId,3);eq(p.preparingQuest.id,1);eq(#p.taskChoices,2);eq(p.taskBatch.remaining,2)
    local model=B.UI.TrackerModel(s,p,p.fallback,false,{})
    eq(model.nextId,2);eq(model.nextStep.kind,"accept");eq(model.batchPhases[2],"before")
    s.quests[3]={ready=true,objectives={}};p=plan(s,data,B.settings,B);eq(p.fallback.kind,"turnin")
    s.quests[3]=nil;s.completed[3]=true
    p=plan(s,data,B.settings,B);eq(p.fallback.questId,1);eq(p.fallback.kind,"accept")
    model=B.UI.TrackerModel(s,p,p.fallback,false,{})
    eq(model.nextId,2);eq(model.nextStep.kind,"accept");eq(model.nextStep.position.map,3)
    -- A hand-in at our feet precedes another city's pickup.
    s.quests[1]={ready=true,objectives={}}
    local origin=s.position;s.position=data:Target(q[1],s)
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"turnin");eq(p.fallback.questId,1)
    s.position=origin
    s.quests[1]={objectives={{text="完成目标",numRequired=1,numFulfilled=0}}}
    -- Outdoor spawns of an accepted dungeon quest must not hide another city's pickup.
    data.Target=function(self,quest,state)
        if quest.id==1 then return {map=1,x=0.1,y=0.1} end
        return target(self,quest,state)
    end
    p=plan(s,data,B.settings,B);eq(p.fallback.questId,2);eq(p.fallback.kind,"accept")
    data.Target=target
    p=plan(s,data,B.settings,B);eq(p.fallback.questId,2);eq(p.fallback.kind,"accept");eq(p.fallback.position.map,3)
    model=B.UI.TrackerModel(s,p,p.fallback,false);assert(model.hint:find("测试副本",1,true))
    s.quests[2]={objectives={{text="完成目标",numRequired=1,numFulfilled=0}}}
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"dungeonEnter")
    s.inInstance,s.instanceId,s.position=true,42,{map=2,x=0,y=0}
    -- The same pickup rule applies to an NPC reached inside the dungeon.
    local active=s.quests[2];s.quests[2]=nil;s.position={map=2,x=0.2,y=0.3}
    data.Target=function(self,quest,state)
        local point=target(self,quest,state)
        if quest.id==2 and not state.quests[2] then point.map=2 end
        return point
    end
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"accept");eq(p.fallback.questId,2)
    s.quests[2]=active;data.Target=target;s.position={map=2,x=0,y=0}
    now=400;s.difficulty=1;B.Dungeon:UpdateTaskActivity(s)
    local sampleKey=B.Dungeon.taskActivity.key
    s.quests[1].ready=true
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"objective");eq(p.fallback.questId,2)
    s.quests[2].ready=true;p=plan(s,data,B.settings,B);eq(p.fallback.kind,"dungeonLeave")
    eq(s.completed[1],nil);eq(s.completed[2],nil)
    s.inInstance=false;s.position={map=1,x=0,y=0}
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"turnin")
    local id=p.fallback.questId;s.quests[id]=nil;s.completed[id]=true;B.char.turnIns[id]=1
    B.State:Refresh();eq(s.taskBatch.baselines[id],nil);assert(B.char.taskBatch)
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"turnin");assert(p.fallback.questId~=id)
    now=1000;id=p.fallback.questId;s.quests[id]=nil;s.completed[id]=true;B.char.turnIns[id]=1;B.State:Refresh()
    eq(s.taskBatch,nil);eq(B.char.taskBatch,nil);assert(s.quests[4])
    eq(B.char.samples[sampleKey].mean,15);eq(B.char.samples[sampleKey].unit,"minutes")
    assert(B.Dungeon:TaskActivityText("ref"):find("已恢复自动路线",1,true))
    B.State:Refresh();eq(B.char.samples[sampleKey].n,1)
    -- A new trip interrupted by a pause never replaces the complete sample.
    for id=1,2 do q[id].repeatable=true;s.quests[id]={ready=true} end
    assert(B.Dungeon:StartTaskBatch("ref"))
    s.inInstance=true;B.Dungeon:UpdateTaskActivity(s)
    assert(B.Dungeon:TaskActivityText("ref"):find("历史平均",1,true))
    B.char.paused=true;B.Dungeon:UpdateTaskActivity(s);B.char.paused=false
    now=1300;s.inInstance=false
    for id=1,2 do s.quests[id]=nil;B.char.turnIns[id]=2 end
    B.State:Refresh();eq(B.char.samples[sampleKey].n,1)
    GetTime=clock
end)
run("本地副本已接前置优先，提前进本交付保留推荐等级",function()
    local B,s,data,_,d=fixture()
    d.entryArea,d.entrances=200,{}
    data.maps[101]=4
    B.DungeonCatalog.entries.later={id="later",title="下一等级副本",reference=true,instanceId=43,areas={101},
        entrances={{200,1,1}},quests={Alliance={[4]="inside"}}}
    B.DungeonCatalog.recommendedLevels={[42]={15,20},[43]={21,30}}
    s.quests[3]={objectives={}};s.quests[4]={ready=true,objectives={}}
    local target=data.Target
    data.Target=function(self,q,state)
        if q.id==2 and state.quests[2] and state.quests[2].ready then return {sourceAreaId=100,map=2,x=.5,y=.5} end
        if q.id==4 then return {sourceAreaId=101,map=4,x=.5,y=.5} end
        return target(self,q,state)
    end
    local choices=plan(s,data,B.settings,B).dungeonChoices
    eq(choices[1].id,d.id);eq(choices[1].ongoing,true);eq(choices[1].nearby,true)
    eq(choices[1].timing.seconds,nil);eq(choices[2].recommendation,"本内可交 · 推荐21级起")
    B.DungeonCatalog.entryLevels={[43]=21}
    eq(#plan(s,data,B.settings,B).dungeonChoices,1)
    d.minLevel=21;B.DungeonCatalog.recommendedLevels[42]={21,25}
    eq(plan(s,data,B.settings,B).suggestedDungeon.recommendation,"先做准备 · 推荐21级起")
    s.level=21
    local ranked=plan(s,data,B.settings,B).dungeonChoices
    eq(ranked[1].id,d.id);eq(ranked[2].recommendation,"顺路进本交付")
    s.quests[2]={ready=true,objectives={}}
    eq(plan(s,data,B.settings,B).suggestedDungeon.recommendation,"继续任务线")
    s.level=26
    eq(plan(s,data,B.settings,B).suggestedDungeon.id,"later")
end)
run("异地副本在推荐等级最后一级优先于仍有余裕的副本",function()
    local B,s,data,q,d=fixture()
    d.entryArea,d.entrances,d.quests.Alliance=200,{}, {[2]="inside"}
    data.maps[200],data.maps[101]=3,4
    B.DungeonCatalog.entries.other={id="other",title="另一个副本",reference=true,instanceId=43,
        areas={101},entryArea=200,quests={Alliance={[4]="inside"}}}
    B.DungeonCatalog.recommendedLevels={[42]={15,20},[43]={18,25}}
    local function first() return plan(s,data,B.settings,B).suggestedDungeon end
    s.level=19;eq(first().id,"other")
    s.level=20;eq(first().id,d.id)
    s.quests[4]={objectives={}};eq(first().id,"other")
    s.quests[4]=nil;s.level=21;eq(first().id,"other")

    -- Same recommendation window, one unpriced entrance and one unknown quest reward.
    s.level=19
    d.quests.Alliance[3]="inside"
    local target=data.Target
    data.Target=function(self,quest,state)
        if quest.id==2 then return {map=2,sourceAreaId=100,x=.1,y=.3} end
        return target(self,quest,state)
    end
    q[2].questLevel=19;q[2].taskFacts={level=19,xp={{1,1000}}}
    q[4].questLevel=19;q[4].taskFacts={level=19,xp={{1,400}}}
    local pick=first()
    eq(pick.id,d.id);eq(pick.timing.seconds,nil);eq(pick.remainingXP,nil)
    eq(pick.availableRewards.count,2);eq(pick.availableRewards.xp,1000);eq(pick.availableRewards.unknownXP,1)
    s.completed[2]=true;eq(first().id,"other")
end)
run("副本任务行程随前置、接取、本内完成和交付更新",function()
    local B,s,data,q,d=fixture()
    d.quests.Alliance[4]="preparation"
    s.quests[4]={ready=true,objectives={}}
    data.ReferenceObjectiveTargets=function(_,q)
        return {{text="参考目标",numRequired=1,numFulfilled=0}},data:ObjectiveTargets(q)
    end
    data.byArea={[100]={2}};d.quests.Alliance[2]=nil
    local suggested=plan(s,data,B.settings,B).suggestedDungeon
    eq(suggested.dungeonId,"ref");eq(suggested.rewards.prepare,1);eq(s.taskBatch,nil)
    q[1].questLevel=20;q[1].taskFacts={level=20,xp={{1,100000}}}
    q[2].questLevel=20;q[2].taskFacts={level=20,xp={{1,1000}}}
    B.DungeonCatalog.recommendedLevels={[42]={20,26},[43]={21,30},[44]={10,19}}
    B.DungeonCatalog.entries.later={id="later",title="准备副本",reference=true,instanceId=43,areas={101},
        entrances={{200,1,0}},quests={Alliance={[1]="inside"}}}
    B.DungeonCatalog.entries.old={id="old",title="过级副本",reference=true,instanceId=44,areas={102},
        entrances={{200,1,0}},quests={Alliance={[2]="inside"}}}
    local ranked=plan(s,data,B.settings,B).dungeonChoices
    eq(ranked[1].dungeonId,"ref");eq(ranked[1].remainingXP,1000);eq(ranked[1].availableTasks,1)
    eq(ranked[2].dungeonId,"later");eq(ranked[2].recommendation,"先做准备 · 推荐21级起");eq(ranked[2].remainingXP,nil)
    eq(ranked[3].dungeonId,"old");eq(ranked[3].recommendation,"补做剩余任务")
    q[2].questLevel=23
    local future
    for _,candidate in ipairs(plan(s,data,B.settings,B).dungeonChoices) do
        if candidate.dungeonId=="ref" then future=candidate end
    end
    eq(future.dungeonId,"ref");eq(future.availableTasks,0);eq(future.remainingXP,nil)
    q[2].questLevel=20;q[3].questLevel=23
    local current=plan(s,data,B.settings,B).dungeonChoices[1]
    eq(current.dungeonId,"ref");eq(current.rewards.prepare,0);eq(current.remainingXP,1000)
    q[3].questLevel=nil
    B.DungeonCatalog.entries.later=nil;B.DungeonCatalog.entries.old=nil
    d.maxLevel=s.level-1
    local navigation=B.Navigation;B.Navigation={Distance=function() end}
    local unlocated=plan(s,data,B.settings,B)
    eq(unlocated.suggestedDungeon.dungeonId,"ref");eq(unlocated.dungeonChoices[1],unlocated.suggestedDungeon)
    eq(unlocated.suggestedDungeon.timing.seconds,nil);B.Navigation=navigation
    B.settings.dungeons=false;eq(plan(s,data,B.settings,B).suggestedDungeon,nil);B.settings.dungeons=true
    assert(B.Dungeon:StartTaskBatch("ref"))
    local p=plan(s,data,B.settings,B)
    local j=p.taskBatch.journey
    eq(#j.before,5);eq(#j.inside,1);eq(#j.after,1)
    eq(j.inside[1].action.questId,2);eq(j.entry.kind,"dungeonEnter");assert(j.leave)
    for _,step in ipairs(j.before) do assert(step.action.questId~=1) end
    local prerequisite
    for _,step in ipairs(j.before) do if step.action.questId==3 then prerequisite=step end end
    eq(prerequisite.preparingQuest.id,1);eq(prerequisite.action.kind,"turnin")
    local entryPreparation
    for _,step in ipairs(j.before) do if step.action.questId==4 then entryPreparation=step end end
    eq(entryPreparation.action.kind,"turnin")
    s.completed[3]=true
    s.quests[1]={objectives={{text="本内目标",numRequired=1,numFulfilled=0}}}
    s.quests[2]={objectives={{text="本内目标",numRequired=1,numFulfilled=0}}}
    p=plan(s,data,B.settings,B);eq(p.fallback.questId,4);eq(p.fallback.kind,"turnin")
    -- The entry task shares a recipient with the dungeon rewards but must be delivered before entry.
    s.quests[4]=nil;s.completed[4]=true;B.char.turnIns[4]=1;B.State:Refresh()
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"dungeonEnter")
    s.quests[2]=nil
    p=plan(s,data,B.settings,B);j=p.taskBatch.journey
    eq(#j.before,1);eq(j.before[1].action.questId,2);eq(#j.inside,2);eq(#j.after,2)
    s.inInstance,s.instanceId,s.position=true,42,{map=2,x=0,y=0}
    s.quests[1].ready=true;s.quests[2]={ready=true,objectives={}}
    p=plan(s,data,B.settings,B);j=p.taskBatch.journey
    eq(#j.inside,0);eq(j.entry,nil);assert(j.leave);eq(#j.after,2)
    eq(j.after[1].recipient.entityId,99);eq(j.after[2].recipient.entityId,99)
    s.quests[1]=nil;s.completed[1]=true;B.char.turnIns[1]=1;B.State:Refresh()
    p=plan(s,data,B.settings,B);eq(#p.taskBatch.journey.after,1)
    eq(p.taskBatch.journey.after[1].action.questId,2);eq(s.completed[2],nil)
end)
run("副本行程保留缺图目标身份，剔除低价值和受阻项，交付按真实收件人归组",function()
    local B,s,data,q,d=fixture()
    local function choice(id,recipient)
        return {questId=id,stages={{kind="objective",questId=id,title=q[id].title,areaId=100},
            {kind="objective",questId=id,title=q[id].title,position={map=1,x=0.1,y=0.1}},
            {kind="turnin",questId=id,title=q[id].title,recipient={entityKind="npc",entityId=recipient}}}}
    end
    local choices={choice(1,99),choice(2,98),choice(3,99),choice(4,99),choice(5,99)}
    choices[4].lowValue={};choices[5].entryBlocked="进入受限"
    local j=B.Dungeon.TaskJourney(d,choices,s,data)
    eq(#j.inside,3);eq(j.inside[1].action.areaId,100);eq(j.entry.kind,"dungeonEnter")
    eq(#j.after,6)
    for i=1,3 do eq(j.after[i].action.kind,"objective") end
    eq(j.after[4].action.questId,1);eq(j.after[5].action.questId,3);eq(j.after[6].action.questId,2)
    eq(choices[1].stages[1].position,nil);eq(s.completed[1],nil)
end)
run("副本任务按实际接取点、入口和前置提供指引",function()
    local B,s,data=fixture();s.completed[3]=true;s.revision=7
    data.ReferenceObjectiveTargets=function(_,q)
        return {{text="参考目标",numRequired=1,numFulfilled=0}},data:ObjectiveTargets(q)
    end
    s.quests[1]={objectives={{text="本内目标",numRequired=1,numFulfilled=0}}}
    assert(B.Dungeon:StartTaskBatch("ref"));B.plan=plan(s,data,B.settings,B);B.plan.revision=7
    assert(loadfile("UI/Dungeon.lua"))("AiLeveling",B)
    local ui=B.UI.Dungeon;ui.selected="ref";ui.tasks=B.Dungeon.Tasks(B.Dungeon.Catalog().ref,s,data)
    local rows={};for _,row in ipairs(ui.tasks) do rows[row.id]=row end
    assert(ui:TaskDirection(rows[2]):find("接取：任务区域 · 任务NPC",1,true))
    assert(ui:TaskDirection(rows[1]):find("测试副本入口",1,true))
    s.completed[3]=nil;s.quests[1]=nil
    for _,row in ipairs(B.Dungeon.Tasks(B.Dungeon.Catalog().ref,s,data)) do rows[row.id]=row end
    assert(ui:TaskDirection(rows[1]):find("前置 · 接取：任务区域 · 任务NPC",1,true))
end)
run("已就绪成员不会在门外先交付，同收件人未完成成员继续入本",function()
    local B,s,data=fixture();s.completed[3]=true
    s.quests[1]={ready=true,objectives={}};s.quests[2]={objectives={{text="完成目标",numRequired=1,numFulfilled=0}}}
    assert(B.Dungeon:StartTaskBatch("ref"))
    local p=plan(s,data,B.settings,B);eq(p.fallback.kind,"dungeonEnter");eq(p.fallback.questId,2)
end)
run("副本内收件人缺地图仍等待整组完成并显示分组，手动交付可覆盖",function()
    local B,s,data=fixture();s.completed[3]=true
    local adapter={};assert(loadfile("Data/Questie.lua"))("AiLeveling",adapter)
    data.Recipient=adapter.Data.Recipient
    data.db={Quest={Get=function(_,key) if key=="finishedBy" then return {{99}} end end},
        Npc={Get=function() return "本内收件人" end}}
    local target=data.Target
    data.Target=function(self,q,state)
        if q.id<=2 and state.quests[q.id] and state.quests[q.id].ready then return end
        return target(self,q,state)
    end
    data.UnmappedTargetArea=function(_,q,state) if q.id<=2 and state.quests[q.id] and state.quests[q.id].ready then return 100 end end
    s.quests[1]={ready=true,objectives={}};s.quests[2]={objectives={{text="完成目标",numRequired=1,numFulfilled=0}}}
    s.inInstance,s.instanceId,s.position=true,42,{map=2,x=0,y=0}
    assert(B.Dungeon:StartTaskBatch("ref"))
    local p=plan(s,data,B.settings,B)
    eq(p.fallback.questId,2);eq(p.fallback.kind,"objective")
    local model=B.UI.TrackerModel(s,p,p.fallback,false)
    assert(model.hint:find("1/2",1,true));eq(model.includesCurrent,true)
    local rows=B.Dungeon.Tasks(B.DungeonCatalog.entries.ref,s,data)
    eq(rows[1].recipient,"npc:99");eq(rows[2].recipient,"npc:99");eq(rows[1].recipientName,"本内收件人")
    assert(B.Selection:LockQuest(1));p=plan(s,data,B.settings,B)
    eq(p.fallback.questId,1);eq(p.fallback.kind,"turnin");eq(p.fallback.position,nil)
    assert(B.Dungeon:StartTaskBatch("ref"));s.quests[2].ready=true
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"turnin")
    model=B.UI.TrackerModel(s,p,p.fallback,false);assert(model.hint:find("整组已完成",1,true))
    eq(s.completed[1],nil);eq(s.completed[2],nil)
    for id=1,2 do s.quests[id]=nil;s.completed[id]=true;B.char.turnIns[id]=1 end
    B.State:Refresh();eq(s.taskBatch.returning,true);assert(B.Dungeon.ValidTaskBatch(B.char.taskBatch))
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"dungeonLeave");eq(p.fallback.position,nil)
    -- Reload preserves the exit step; leaving resumes the remaining outdoor task.
    B.Dungeon.taskActivity=nil;B.State:Refresh();eq(s.taskBatch.returning,true)
    s.quests[4]={ready=true};s.inInstance=false;s.position={map=1,x=0,y=0}
    B.State:Refresh();eq(B.char.taskBatch,nil);eq(s.taskBatch,nil)
    p=plan(s,data,B.settings,B);eq(p.fallback.questId,4);eq(p.fallback.kind,"turnin")
end)
run("进入受限时整组先交付可交成员，重试后恢复入口且野外前置可继续",function()
    local B,s,data=fixture();s.completed[3]=true
    s.quests[1]={ready=true,objectives={}};s.quests[2]={objectives={{text="完成目标",numRequired=1,numFulfilled=0}}}
    assert(B.Dungeon:StartTaskBatch("ref"));s.instanceEntryError="实例次数受限"
    local p=plan(s,data,B.settings,B);eq(p.fallback.questId,1);eq(p.fallback.kind,"turnin")
    eq(#B.TaskGuide.DeliveryGroups(p.taskChoices,s),0)
    s.quests[1]=nil;s.completed[1]=true;B.char.turnIns[1]=1;B.State:Refresh()
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"dungeonBlocked");eq(p.fallback.position,nil)
    s.instanceEntryError=nil;p=plan(s,data,B.settings,B);eq(p.fallback.kind,"dungeonEnter")
    s.instanceEntryError="实例次数受限";s.quests[2]=nil
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"accept");eq(p.fallback.questId,2)
    eq(s.completed[2],nil)
end)
run("任务组清理暂缓前置和已关闭分支，保留可替代前置及临时受阻成员",function()
    local B,s,data,q,d=fixture();assert(B.Dungeon:StartTaskBatch("ref"))
    B.Selection:Skip(3);eq(B.char.taskBatch.baselines[1],nil)
    local p=plan(s,data,B.settings,B);eq(p.fallback.questId,2)
    q[2].requiredLevel=40;B.State:Refresh();eq(s.taskBatch.baselines[2],0)
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"selectionBlocked")
    q[2].requiredLevel=1
    s.completed[2]=true;B.State:Refresh();p=plan(s,data,B.settings,B)
    eq(p.taskBatch,nil);eq(B.char.taskBatch,nil);eq(s.completed[1],nil)
    B,s,data,q,d=fixture();q[1].preQuestGroup=nil;q[1].preQuestSingle={3,4}
    assert(B.Dungeon:StartTaskBatch("ref"));B.Selection:Skip(3)
    eq(s.taskBatch.baselines[1],0);p=plan(s,data,B.settings,B);eq(p.fallback.questId,4)
    B.Selection:Skip(4);eq(s.taskBatch.baselines[1],nil);eq(s.taskBatch.baselines[2],0)
    B,s,data,q,d=fixture();q[1].preQuestGroup=nil;q[2].exclusiveTo={1}
    d.quests.Alliance[3]="preparation";q[3].breadcrumbForQuestId=1
    assert(B.Dungeon:StartTaskBatch("ref"));eq(s.taskBatch.baselines[2],0);eq(s.taskBatch.baselines[3],0)
    s.quests[1]={objectives={{text="目标",numRequired=1,numFulfilled=0}}};B.State:Refresh()
    eq(s.taskBatch.baselines[2],nil);eq(s.taskBatch.baselines[3],nil);eq(s.completed[2],nil)
    s.quests[1]=nil;s.completed[1]=true;B.State:Refresh();eq(s.taskBatch,nil)
end)
run("副本行程先交同NPC任务，随后继续已选的低收益步骤",function()
    local B,s,data,q,d=fixture();q[1].preQuestGroup=nil
    data.chainIndex=B.Chains.NewIndex()
    for _,quest in pairs(q) do B.Chains.IndexQuest(data.chainIndex,quest,data) end
    q[1].questLevel=17;q[1].taskFacts={xp={{1,1000}},level=17,rewards={items={},choices={}}}
    s.quests[1]={objectives={{text="完成目标",numRequired=1,numFulfilled=0}}};s.quests[2]={ready=true,objectives={}}
    data.Target=function(_,quest,state)
        return {map=1,x=state.quests[quest.id] and not state.quests[quest.id].ready and 2 or 0,y=0,entityKind="npc",entityId=99}
    end
    data.ObjectiveTargets=function() return {{map=1,x=2,y=0,objectiveIndex=1}} end
    assert(B.Dungeon:StartTaskBatch("ref"))
    local p=plan(s,data,B.settings,B);eq(p.fallback.questId,2);eq(p.fallback.kind,"turnin")
    local low;for _,c in ipairs(p.taskChoices) do if c.questId==1 then low=c.lowValue end end;assert(low and low.distant)
    B.State:TurnedIn(2);s.quests[2]=nil;B.State:Refresh();p=plan(s,data,B.settings,B)
    eq(p.taskBatch.id,"ref");eq(p.fallback.questId,1)
    eq(B.char.skipped[1],nil);eq(s.completed[1],nil)
    -- A fresh trip omits obsolete quests; a saved selection survives a change in level.
    s.completed[2]=nil;s.quests[2]={ready=true};q[1].questLevel=5;q[1].taskFacts.level=5
    q[1].taskFacts.xp={{1,1000},{20,100}}
    assert(B.Dungeon:StartTaskBatch("ref"));eq(s.taskBatch.baselines[1],nil)
    B.char.taskBatch.baselines[1]=0;B.State:Refresh();eq(s.taskBatch.baselines[1],0)
    s.quests[2]=nil;s.completed[2]=true;B.State:Refresh();p=plan(s,data,B.settings,B);eq(p.fallback.questId,1)
    eq(p.taskBatch.rewards.count,1)
    B.Selection:Skip(1);eq(s.taskBatch,nil);eq(s.completed[1],nil)
end)
run("交付升级后续接刚能准备的副本分支",function()
    local B,s,data,q=fixture()
    s.completed[1]=true
    s.quests[2]={ready=true,objectives={}}
    q[5].preQuestSingle={3}
    assert(B.Dungeon:StartTaskBatch("ref"));eq(s.taskBatch.baselines[5],nil)
    B.State:TurnedIn(2);s.quests[2]=nil;s.level=40;B.State:Refresh()
    eq(s.taskBatch.baselines[2],nil);eq(s.taskBatch.baselines[5],0)
    local p=plan(s,data,B.settings,B);eq(p.fallback.questId,3)
    B.State:TurnedIn(3);B.State:Refresh();p=plan(s,data,B.settings,B);eq(p.fallback.questId,5)
end)
run("任务安排重载保留进度，重复任务按本次交付计数收尾",function()
    local B,s,data,q=fixture();q[2].repeatable=true;s.completed[2]=true;B.char.turnIns[2]=7
    assert(B.Dungeon:StartTaskBatch("ref"));eq(B.char.taskBatch.baselines[2],7)
    B.State:Refresh();eq(s.taskBatch.baselines[2],7)
    s.taskBatch.baselines[2]=99;eq(B.char.taskBatch.baselines[2],7)
    s.quests[2]={ready=true};B.State:Refresh();eq(B.char.taskBatch.baselines[2],7)
    s.quests[2]=nil;B.char.turnIns[2]=8;B.State:Refresh();eq(B.char.taskBatch.baselines[2],nil)
    assert(B.char.taskBatch.baselines[1]);eq(s.completed[1],nil)
end)
run("暂缓一项保留整组，手动选择或恢复自动清除整组且状态更新时拒绝启动",function()
    local B,s,data=fixture();assert(B.Dungeon:StartTaskBatch("ref"))
    B.Selection:Skip(2);eq(B.char.taskBatch.baselines[2],nil);eq(B.char.taskBatch.baselines[1],0)
    assert(B.Selection:LockQuest(4));eq(B.char.taskBatch,nil);eq(B.char.locked,4)
    s.quests[4]={title="野外任务",objectives={{text="收集 2/5",numFulfilled=2,numRequired=5}}}
    assert(B.Dungeon:StartTaskBatch("ref"));assert(B.Selection:Automatic());eq(s.taskBatch,nil)
    local resumed=plan(s,data,B.settings,B)
    eq(resumed.taskBatch,nil);eq(s.quests[4].objectives[1].numFulfilled,2)
    local outside=false
    for _,choice in ipairs(resumed.taskChoices) do if choice.questId==4 then outside=true end end
    assert(outside,"cancelling the dungeon must restore normal quest candidates")
    B.refreshAt=1;eq(B.Dungeon:StartTaskBatch("ref"),false);eq(B.char.taskBatch,nil);B.refreshAt=nil
    B.Transport={InFlight=function() return true end};eq(B.Dungeon:StartTaskBatch("ref"),false);B.Transport=nil
end)
run("损坏任务组存档拒绝并清除，完整副本或单任务选择优先",function()
    local B,s=fixture()
    for _,bad in ipairs({{}, {id="ref",baselines={}}, {id="ref",baselines={[0]=0}},
        {id="ref",baselines={[1]=-1}}, {id="ref",baselines={[1]=math.huge}}, {id={},baselines={[1]=0}}}) do
        eq(B.Dungeon.ValidTaskBatch(bad),false);B.char.taskBatch=bad;B.Dungeon:TaskBatchSnapshot(s);eq(B.char.taskBatch,nil)
    end
    B.char.taskBatch={id="ref",baselines={[1]=0}};B.char.locked=1
    B.Dungeon:TaskBatchSnapshot(s);eq(B.char.taskBatch,nil)
end)
run("任务日志已满先推进已接成员，腾出名额后继续接取，全部未接时显示整理提示",function()
    local B,s,data=fixture();s.questLimit,s.questCount=20,20
    assert(B.Dungeon:StartTaskBatch("ref"))
    local p=plan(s,data,B.settings,B);eq(p.fallback.kind,"selectionBlocked")
    assert(p.fallback.text:find("任务日志已满",1,true))
    s.completed[3]=true;s.quests[1]={ready=true,objectives={}}
    p=plan(s,data,B.settings,B);eq(p.fallback.questId,1);eq(p.fallback.kind,"turnin")
    s.quests[1]=nil;s.completed[1]=true;s.questCount=19;B.State:Refresh()
    p=plan(s,data,B.settings,B);eq(p.fallback.questId,2);eq(p.fallback.kind,"accept")
end)

run("副本奖励汇总区分前置受阻已交付和已接状态且未知经验不补零",function()
    local B,s,data,q,d=fixture()
    for id,quest in pairs(q) do
        quest.questLevel=20;quest.taskFacts={level=20,xp={{1,id*100}},rewards={}}
    end
    s.quests[2]={ready=true,objectives={}}
    local rows=B.Dungeon.Tasks(d,s,data);local rewards=B.Dungeon.TaskRewards(rows)
    eq(rewards.count,2);eq(rewards.xp,300);eq(rewards.prepare,1);eq(rewards.ready,1);eq(rewards.blocked,1)
    q[2].taskFacts.xp=nil;rows=B.Dungeon.Tasks(d,s,data);rewards=B.Dungeon.TaskRewards(rows)
    eq(rewards.xp,100);eq(rewards.unknownXP,1)
    s.quests[2].rewardXP=700;s.quests[2].rewardXPLevel=s.level
    rows=B.Dungeon.Tasks(d,s,data);rewards=B.Dungeon.TaskRewards(rows)
    eq(rewards.xp,800);eq(rewards.unknownXP,0)
    s.quests[2]=nil;s.completed[2]=true;rows=B.Dungeon.Tasks(d,s,data);rewards=B.Dungeon.TaskRewards(rows)
    eq(rewards.count,1);eq(rewards.xp,100);eq(rewards.unknownXP,0)
    q[2].repeatable=true;rows=B.Dungeon.Tasks(d,s,data);rewards=B.Dungeon.TaskRewards(rows,{[2]=0})
    eq(rewards.count,1);eq(rewards.unknownXP,1);eq(rewards.prepare,0)
    rows[#rows+1]=rows[1];eq(B.Dungeon.TaskRewards(rows).count,2)
    q[2].taskFacts.hidden="获取限制";rows=B.Dungeon.Tasks(d,s,data)
    eq(B.Dungeon.TaskRewards(rows,{[2]=0}).count,0)
    s.quests[2]={};rows=B.Dungeon.Tasks(d,s,data);eq(B.Dungeon.TaskRewards(rows,{[2]=0}).count,1)
    s.quests[2]=nil;q[2].taskFacts.hidden=nil;data.Target=function() end
    rows=B.Dungeon.Tasks(d,s,data);eq(B.Dungeon.TaskRewards(rows,{[2]=0}).count,0)
end)
run("副本任务奖励分别比较互斥选择且缓存未知和特殊效果不计作明确提升",function()
    local B,s,data,q,d=fixture()
    q[2].questLevel=20;q[2].taskFacts={level=20,xp={{1,200}},rewards={choices={{id=100},{id=101}}}}
    s.items={[100]={id=100,usable=true,name="奖励甲",equipLoc="INVTYPE_HEAD",stats={ITEM_MOD_STRENGTH_SHORT=3}},
        [101]={id=101,usable=true,name="奖励乙",equipLoc="INVTYPE_HEAD",stats={ITEM_MOD_STRENGTH_SHORT=7}}}
    local rows=B.Dungeon.Tasks(d,s,data);local row
    for _,r in ipairs(rows) do if r.id==2 then row=r end end
    eq(row.gear.upgrade.delta,7);eq(B.Dungeon.TaskRewards(rows).upgrades,1)
    s.items[101].pending=true;s.items[100].useSpell=42
    rows=B.Dungeon.Tasks(d,s,data);eq(B.Dungeon.TaskRewards(rows).upgrades,0)
    s.items[100].useSpell=nil;s.items[101].pending=nil
    q[2].questLevel=21;rows=B.Dungeon.Tasks(d,s,data);eq(B.Dungeon.TaskRewards(rows).upgrades,0)
end)
run("本次副本收益只统计所选根任务且远处低价值成员退出建议收益",function()
    local B,s,data,q,d=fixture()
    q[1].preQuestGroup=nil;data.chainIndex=B.Chains.NewIndex()
    for _,quest in pairs(q) do B.Chains.IndexQuest(data.chainIndex,quest,data) end
    for id=1,2 do q[id].questLevel=17;q[id].taskFacts={level=17,xp={{1,1000}},rewards={items={},choices={}}} end
    s.quests[1]={objectives={{text="远处目标",numRequired=1,numFulfilled=0}}};s.quests[2]={ready=true,objectives={}}
    data.Target=function(_,quest,state)
        return {map=1,x=state.quests[quest.id] and not state.quests[quest.id].ready and 2 or 0,y=0,entityKind="npc",entityId=99}
    end
    data.ObjectiveTargets=function() return {{map=1,x=2,y=0,objectiveIndex=1}} end
    assert(B.Dungeon:StartTaskBatch("ref"))
    local p=plan(s,data,B.settings,B);eq(p.taskBatch.rewards.xp,1000);eq(p.taskBatch.rewards.count,1)
    eq(p.taskBatch.rewards.excluded,1);eq(p.taskBatch.rewards.ready,1);eq(p.fallback.questId,2)
    B.Selection:Skip(1);p=plan(s,data,B.settings,B);eq(p.taskBatch.rewards.count,1);eq(p.taskBatch.rewards.excluded,0)
end)

run("缺本内坐标的已接任务可单独继续并完整加入同NPC交付组",function()
    local B,s,data,q,d=fixture();s.completed[3]=true
    d.entrances={};d.entryArea=200;d.entryHint="从所在地区进入副本。"
    for id=1,2 do q[id].questLevel=20;q[id].taskFacts={level=20,xp={{1,id*100}},rewards={}} end
    local target=data.Target
    data.Target=function(self,quest,state)
        local active=state.quests[quest.id]
        if quest.id==2 and active and not active.ready then return end
        return target(self,quest,state)
    end
    data.UnmappedTargetArea=function(_,quest,state)
        if quest.id==2 and state.quests[2] and not state.quests[2].ready then return 100,1 end
    end
    data.ObjectiveTargets=function() return {} end
    s.quests[1]={ready=true};s.quests[2]={objectives={{text="本内目标",numRequired=1,numFulfilled=0}}}
    local rows=B.Dungeon.Tasks(d,s,data)
    local row;for _,r in ipairs(rows) do if r.id==2 then row=r end end
    eq(row.position,nil);eq(row.areaId,100)
    local rewards=B.Dungeon.TaskRewards(rows);eq(rewards.count,2);eq(rewards.active,1);eq(rewards.ready,1);eq(rewards.xp,300)
    assert(B.Dungeon:ContinueTask(d,2));eq(s.locked,2)
    assert(B.Dungeon:StartTaskBatch("ref"));eq(B.char.taskBatch.baselines[2],0);eq(s.locked,nil)
    local p=plan(s,data,B.settings,B);eq(p.fallback.kind,"dungeonEnter");eq(p.fallback.questId,2)
    eq(p.fallback.position,nil);eq(p.fallback.text,d.entryHint)
    eq(p.taskBatch.remaining,2);eq(p.taskBatch.rewards.count,2)
    eq(#B.TaskGuide.DeliveryGroups(p.taskChoices,s),1)
    s.position={map=data.maps[d.entryArea],x=0.5,y=0.5};p=plan(s,data,B.settings,B);eq(p.fallback.kind,"dungeonEnter")
    eq(s.quests[2].ready,nil)
    s.inInstance,s.instanceId,s.position=true,42,nil
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"objective");eq(p.fallback.areaId,100);eq(p.fallback.position,nil)
    B.State:Refresh();eq(s.taskBatch.baselines[2],0)
    s.quests[2].ready=true;p=plan(s,data,B.settings,B);eq(p.fallback.kind,"dungeonLeave")
    s.inInstance=false;s.position={map=1,x=0,y=0}
    for i=1,2 do
        p=plan(s,data,B.settings,B);eq(p.fallback.kind,"turnin")
        local id=p.fallback.questId;s.quests[id]=nil;s.completed[id]=true;B.char.turnIns[id]=1;B.State:Refresh()
    end
    eq(s.taskBatch,nil)
    -- An active quest absent from the provider/catalog joins by its actual instance map and stays selected for delivery.
    q[4]=nil;s.quests[4]={title="新副本任务",level=20,objectives={{text="本内目标",numRequired=1,numFulfilled=0}}}
    data.Target=function(_,quest,state)
        local active=state.quests[quest.id]
        return {map=active and not active.ready and 9 or 1,x=0.2,y=0.3}
    end
    B.Navigation={Distance=F.Navigation.Distance,hbd={GetWorldCoordinatesFromZone=function(_,x,y,map)
        if map==9 then return x,y,42 end
    end}}
    data.ObjectiveTargets=function() return {{map=9,x=0.2,y=0.3,objectiveIndex=1}} end
    assert(B.Dungeon:StartTaskBatch("ref"));eq(s.taskBatch.baselines[4],0)
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"dungeonEnter");eq(p.fallback.questId,4)
    s.inInstance,s.instanceId,s.position=true,42,{map=9,x=0.2,y=0.3}
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"objective")
    s.quests[4].ready=true;p=plan(s,data,B.settings,B);eq(p.fallback.kind,"dungeonLeave")
    -- Another quest accepted during this same trip joins without selecting the batch again.
    s.quests[6]={title="本内新接任务",objectives={{text="本内目标",numRequired=1,numFulfilled=0}}}
    local precise=data.Target
    data.Target=function(self,quest,state) if quest.id~=6 then return precise(self,quest,state) end end
    data.UnmappedTargetArea=function(_,quest) if quest.id==6 then return 100,1 end end
    B.char.taskBatch.returning=true
    B.State:Refresh();eq(s.taskBatch.baselines[6],0);eq(s.taskBatch.returning,nil)
    B.Selection:Skip(6);eq(s.taskBatch.baselines[6],nil);s.quests[6]=nil
    s.inInstance=false;s.position={map=1,x=0,y=0}
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"turnin");eq(p.fallback.questId,4)
    s.quests[4]=nil;B.char.turnIns[4]=1;B.State:Refresh();eq(s.taskBatch,nil)
end)
run("缺图目的地必须能对应副本，资格受阻和真正未知仍不加入任务组",function()
    local B,s,data,q,d=fixture();q[1].preQuestGroup=nil;d.quests.Alliance={[1]="inside"}
    data.Target=function() end;data.UnmappedTargetArea=function() return 100 end
    local rows=B.Dungeon.Tasks(d,s,data);eq(rows[1].areaId,100)
    assert(B.Dungeon:StartTaskBatch("ref"));B.Selection:Automatic()
    data.UnmappedTargetArea=function() return 999 end
    rows=B.Dungeon.Tasks(d,s,data);eq(rows[1].areaId,nil);eq(B.Dungeon:ContinueTask(d,1),false)
    eq(B.Dungeon:StartTaskBatch("ref"),false);eq(B.Dungeon.TaskRewards(rows).count,0)
    data.UnmappedTargetArea=function() return 100 end;q[1].requiredLevel=40
    rows=B.Dungeon.Tasks(d,s,data);eq(rows[1].areaId,nil);eq(B.Dungeon:ContinueTask(d,1),false)
    -- Restore a partial trip: a logged objective needs no waypoint to appear in the HUD.
    d.quests.Alliance[2]="inside";s.quests[1]={title="本内材料",objectives={{text="材料",numFulfilled=1,numRequired=4}}}
    s.quests[4]={title="野外任务",objectives={}}
    data.UnmappedTargetArea=function() end;data.ObjectiveTargets=function() return {} end
    B.char.taskBatch={id="ref",baselines={[2]=0}};B.State:Refresh()
    eq(s.taskBatch.baselines[1],0);eq(s.taskBatch.baselines[4],nil)
    local action={questId=2,kind="accept",title="领取任务"}
    local model=B.UI.TrackerModel(s,{taskBatch={id="ref",title=d.title,remaining=2}},action)
    eq(#model.rows,1);eq(model.rows[1].questId,1);assert(model.rows[1].progress:find("1/4",1,true))
end)

run("混合目标先做当前位置目标，缺图本内目标完成后才出本且真实交付后结束",function()
    local B,s,data,q,d=fixture();s.completed[3]=true;d.quests.Alliance={[1]="inside"}
    s.quests[1]={objectives={{text="野外物品",numRequired=1,numFulfilled=0},
        {text="本内物品",numRequired=2,numFulfilled=1}}}
    local target=data.Target
    data.Target=function(self,quest,state)
        local active=state.quests[quest.id]
        if active and not active.ready then
            if not active.objectives[1].finished then return {map=1,x=0.1,y=0.2,objectiveIndex=1} end
            return
        end
        return target(self,quest,state)
    end
    data.ObjectiveTargets=function(_,quest,state)
        if not state.quests[quest.id].objectives[1].finished then return {{map=1,x=0.1,y=0.2,objectiveIndex=1}} end
        return {}
    end
    data.UnmappedTargetArea=function(_,quest,state,index)
        local active=state.quests[quest.id]
        if active and not active.ready and not active.objectives[2].finished and (index==2 or not index) then return 100,2 end
    end
    data.ObjectiveIdentities=function() return {[1]={kind="item",id=101},[2]={kind="item",id=102}} end
    assert(B.Dungeon:StartTaskBatch("ref"))
    local p=plan(s,data,B.settings,B);eq(p.fallback.objectiveIndex,1)
    s.inInstance,s.instanceId,s.position=true,42,nil
    p=plan(s,data,B.settings,B)
    eq(p.fallback.kind,"objective");eq(p.fallback.objectiveIndex,2);eq(p.fallback.targetId,102)
    eq(p.fallback.position,nil);eq(p.fallback.areaId,100);eq(p.fallback.have,1);eq(p.fallback.need,2)
    eq(p.taskChoices[1].currentInstance,true);eq(p.taskChoices[1].stages[1].objectiveIndex,2)
    eq(p.taskChoices[1].stages[2].objectiveIndex,1);eq(p.taskChoices[1].stages[3].kind,"turnin")
    eq(s.quests[1].objectives[2].finished,nil);eq(s.completed[1],nil)
    s.quests[1].objectives[2].finished=true
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"dungeonLeave")
    s.inInstance=false;s.position={map=1,x=0,y=0}
    p=plan(s,data,B.settings,B);eq(p.fallback.objectiveIndex,1)
    s.quests[1].objectives[1].finished=true;s.quests[1].ready=true
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"turnin");assert(s.taskBatch)
    s.quests[1]=nil;s.completed[1]=true;B.char.turnIns[1]=1;B.State:Refresh();eq(s.taskBatch,nil)
end)
run("副本任务批次先处理野外目标再进本，普通与手选任务也保留本内目标",function()
    local B,s,data,q,d=fixture();s.completed[3]=true;d.quests.Alliance={[1]="inside"}
    local active={objectives={{text="本内目标",numRequired=1,numFulfilled=0},
        {text="野外目标",numRequired=1,numFulfilled=0}}}
    s.quests[1]=active
    data.Target=function(_,quest,state)
        return {map=state.quests[quest.id] and 2 or 1,x=0.1,y=0.2,objectiveIndex=1}
    end
    data.ObjectiveTargets=function() return {{map=2,x=0.1,y=0.2,objectiveIndex=1},{map=1,x=0.2,y=0.2,objectiveIndex=2}} end
    assert(B.Dungeon:StartTaskBatch("ref"))
    local p=plan(s,data,B.settings,B);eq(p.fallback.kind,"objective");eq(p.fallback.objectiveIndex,2)
    active.objectives[2].finished=true
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"dungeonEnter")
    B.Selection:Automatic();s.inInstance,s.instanceId,s.position=true,42,nil
    p=plan(s,data,B.settings,B);eq(p.fallback.questId,1);eq(p.fallback.kind,"objective");eq(p.fallback.objectiveIndex,1)
    assert(B.Selection:LockQuest(1));p=plan(s,data,B.settings,B);eq(p.fallback.kind,"objective")
    s.quests[1]=nil;s.inInstance=false;s.position={map=1,x=0,y=0}
    p=plan(s,data,B.settings,B);eq(p.fallback.kind,"accept")
    B.Selection:Automatic();s.inInstance,s.instanceId,s.position=true,42,nil
    s.quests[4]={ready=true,objectives={}}
    data.Target=function(_,quest) return {map=quest.id==1 and 2 or 1,x=0.1,y=0.2} end
    p=plan(s,data,B.settings,B);eq(p.fallback.questId,1);eq(p.fallback.kind,"accept")
    assert(B.Selection:LockQuest(4));p=plan(s,data,B.settings,B);eq(p.fallback.kind,"dungeonLeave")
end)

run("混合目标按实际副本区分，保留目标身份顺序和未关联的原生引导",function()
    local B,s,data=fixture()
    B.DungeonCatalog.entries.other={id="other",instanceId=43,areas={300},entrances={}}
    data.maps[300]=4
    s.inInstance,s.instanceId,s.position=true,42,nil
    local a={kind="objective",objectiveIndex=1,areaId=100}
    local b={kind="objective",objectiveIndex=2,areaId=300}
    local c={kind="objective",objectiveIndex=3,areaId=100}
    local finish={kind="turnin",areaId=100}
    local stages={a,b,c,finish}
    eq(B.Dungeon.OrderTaskObjectives(stages,s,data),a)
    eq(stages[2],c);eq(stages[3],b);eq(stages[4],finish)
    s.instanceId=43
    eq(B.Dungeon.OrderTaskObjectives(stages,s,data),b);eq(stages[2],a);eq(stages[3],c)
    local waypoint={kind="objective",position={map=1,x=0.2,y=0.2,label="客户端任务目标"}}
    stages={waypoint,a,b,finish};eq(B.Dungeon.OrderTaskObjectives(stages,s,data),nil);eq(stages[1],waypoint)
    stages={finish,a};eq(B.Dungeon.OrderTaskObjectives(stages,s,data),nil)
    s.instanceId=42
    s.quests[4]={objectives={{text="本外"},{text="本内"}}}
    data.ObjectiveTargets=function() return {{map=1,objectiveIndex=1},{map=2,objectiveIndex=2}} end
    local mixed
    for _,row in ipairs(B.Dungeon.Tasks(B.DungeonCatalog.entries.ref,s,data)) do if row.id==4 then mixed=row end end
    assert(mixed and mixed.insideObjectives[2] and not mixed.insideObjectives[1])
end)

run("副本接取点可临时导航，乘船接取后恢复原行程",function()
    local B=setupMap()
    local choices,journey={}, {before={},inside={},after={}}
    for id=80,87 do
        local action={kind="accept",questId=id,title="准备任务 "..id,position={map=2,x=(id-79)/10,y=0.5}}
        choices[#choices+1]={questId=id,actions={action},stages={action}}
        journey.before[#journey.before+1]={action=action}
    end
    local batch={id="reference:48"};B.char.taskBatch=batch
    local p={revision=B.state.revision,fallback=choices[1].actions[1],taskChoices=choices,taskOrder={},taskBatch={journey=journey}}
    B.Navigation:SetPlan(p)
    eq(#B.Navigation:MapPoints(),8)
    B.settings.mapTaskScope="route";eq(#B.Navigation:MapPoints(),8);B.settings.mapTaskScope="all"
    local departure={map=1,x=0.2,y=0.2}
    local destination={map=2,x=0.1,y=0.1}
    local boat={kind="transit",mode="boat",publicTransit=true,departure=departure,position=destination,questId=81,arrival=40,departureRadius=40}
    B.Flights={Itinerary=function() return {{}} end,Actions=function(_,action) return {boat,action} end}
    B.state.position=departure
    B.Navigation.pins[3].scripts.OnClick(B.Navigation.pins[3],"LeftButton")
    eq(B.Navigation:Current(),boat);eq(B.Navigation.Target(boat),departure);eq(B.char.taskBatch,batch)
    local manual=B.Navigation.manual
    B.Navigation:SetPlan(p);eq(B.Navigation.manual,manual);eq(B.Navigation:Sequence().index,1)
    B.settings.arrow=false
    B.Navigation.hbd={};B.Navigation.Distance=function(_,a,b) return a.map==b.map and math.sqrt((a.x-b.x)^2+(a.y-b.y)^2)*5000 or nil end
    B.UI.SetNavigation=function() end
    B.Navigation:Update();eq(boat.atDeparture,true);eq(B.Navigation:Sequence().index,1)
    B.state.position=destination;B.Navigation:Update();eq(B.Navigation:Sequence().index,2)
    eq(B.Navigation:Current(),choices[2].actions[1]);eq(B.Navigation.index,1)
    B.state.quests[81]={objectives={}};B.state.revision=B.state.revision+1
    eq(B.Navigation:Current(),choices[1].actions[1]);eq(B.Navigation.manual,nil);eq(B.char.taskBatch,batch)
    B.Navigation.hbd=nil;B.Flights=nil
    B.Navigation:RefreshPins();B.Navigation.pins[5].scripts.OnClick(B.Navigation.pins[5],"LeftButton")
    assert(B.Navigation.manual);B.Navigation.pins[1].scripts.OnClick(B.Navigation.pins[1],"RightButton")
    eq(B.Navigation.manual,nil);eq(B.char.taskBatch,batch)
    B.finish()
end)
run("内置路线使用正确的门，按目标区分首领、拾取、楼层和副本外的后续",function()
    local B,s,data=fixture()
    for _,file in ipairs({"Data/Dungeons.lua","Data/DungeonPaths.lua"}) do assert(loadfile(file))("AiLeveling",B) end
    local D=B.Dungeon
    local fort=D.Catalog()["reference:3039"]
    s.quests={[94982]={objectives={{type="item",targetId=267086,text="莫格之眼"}}},
        [94972]={objectives={{type="item",targetId=267104,text="暮光宝典"}}}}
    s.inInstance,s.instanceId,s.instanceDifficultyId=true,3039,1
    local steps={{kind="objective",questId=94982},{kind="objective",questId=94972}}
    D.SortRunSteps(steps,fort,s)
    eq(steps[1].questId,94972);eq(steps[1].routeCue.lootEncounter,3449)
    D.encounterVisit={instanceId=3039,difficulty=1,kills={[3449]="纳古克"}}
    assert(D.RunCue(fort,s,steps[1]).lootPending)
    s.instanceDifficultyId=2
    assert(not D.RunCue(fort,s,steps[1]).lootPending)
    s.inInstance=false
    local abbey=D.Catalog()["reference:189"]
    data.maps[85]=1420
    s.quests={[1951]={objectives={{type="item",text="能量仪祭"}}}}
    local entry,point=D.RunEntrance(abbey,s,{kind="dungeonEnter"},data)
    assert(entry:find("图书馆",1,true));eq(point.map,1420)
    local noRoute=D.RunOverview(abbey,s,{{id=1951,title="能量仪祭",allowed=true,group=1,
        position={map=1,x=.1,y=.2,entityName="交付人"}}},data)
    assert(noRoute:find("出本交付",1,true) and not noRoute:find("入口",1,true))
    local empty=D.Catalog()["reference:2853"]
    local overview=D.RunOverview(empty,s,{},data)
    assert(overview:find("暂无预收录任务",1,true) and overview:find("暂无已核实的入口",1,true))
    s.inInstance,s.instanceId,s.position=true,2853,{map=2}
    eq(D.TaskInstance({map=2,x=.2,y=.4},s,data),empty)
    assert(not D.TaskInstance({map=1,x=.2,y=.4},s,data))
end)

end
