return function(test,eq,F,A,plan)
local function fixture(quests)
    quests=quests or {[1]=F.Quest(1),[2]=F.Quest(2),[3]=F.Quest(3)}
    for _,q in pairs(quests) do q.questLevel=20;q.taskFacts={level=20,xp={{1,1000}}} end
    local state,data=F.State(),F.Data(quests)
    data.Target=function(_,q) return {map=1,x=q.id/10,y=0} end
    local B={Planner=A.Planner,Data=data,state=state,ready=true,
        char={turnIns={},skipped={},samples={}},Navigation={Current=function() end},refreshes=0,
        Transport={InFlight=function(self) return self.flying end},UI={}}
    assert(loadfile("Planner/Selection.lua"))("AiLeveling",B)
    B.State={Refresh=function(_,force)
        eq(force,true);B.refreshes=B.refreshes+1
        B.Selection:Snapshot(B.state);B.state.revision=B.state.revision+1
    end}
    B.plan=plan(state,data)
    return B
end

test("执行备选只接受当前计划对象与当前决策位置",function()
    local B=fixture();local candidate=B.plan.taskChoices[1]
    local function reject()
        local ok=B.Selection:Lock(candidate,B.plan.revision)
        eq(ok,false);eq(B.char.itinerary,nil);eq(B.refreshes,0)
    end
    B.state.revision=2;reject();B.state.revision=1
    B.refreshAt=1;reject();B.refreshAt=nil
    B.state.position.map=2;reject();B.state.position.map=1
    B.Transport.flying=true;reject();B.Transport.flying=false
    local forged={kind="task",questId=candidate.questId}
    eq(B.Selection:Lock(forged,B.plan.revision),false)
    B.char.turnIns[1]=2;B.char.gearTarget="other";B.char.gearBaseline=1
    B.char.paused=true;B.Navigation.manual={map=1,x=0,y=0}
    local ok,reason=B.Selection:Lock(candidate,B.plan.revision);assert(ok,reason)
    eq(B.char.locked,candidate.questId);eq(B.char.gearTarget,nil);eq(B.Navigation.manual,nil);eq(B.char.paused,false)
    eq(next(B.state.completed),nil);eq(B.refreshes,1)
end)
test("恢复自动与任务暂缓清理旧锁定并保留副本控制",function()
    local B=fixture();B.char.locked=1
    B.Selection:LockQuest(3);eq(B.char.itinerary,nil);eq(B.char.locked,3)
    B.char.locked=1;B.char.gearTarget="wanted";B.Gear={GetSource=function(id) if id=="wanted" then return {questId=1} end end}
    B.Selection:Skip(1);eq(B.char.itinerary,nil);eq(B.char.locked,nil);eq(B.char.skipped[1],B.state.level);eq(B.char.gearTarget,nil)
    assert(B.state.skipped~=B.char.skipped)
    B.char.locked=3;B.Selection:Skip(2);eq(B.char.locked,3)
    local nextPlan=plan(B.state,B.Data);eq(#nextPlan.taskChoices,1);eq(nextPlan.taskChoices[1].questId,3)
    B.Selection:Skip(2,true);eq(B.char.skipped[2],"ignored")
    B.Selection:Snapshot(B.state);eq(B.char.skipped[1],B.state.level)
    local nextState={}
    for k,v in pairs(B.state) do nextState[k]=v end
    nextState.level=B.state.level+1
    B.Selection:Snapshot(nextState)
    eq(B.state.skipped[1],B.state.level);B.state=nextState
    eq(B.char.skipped[1],nil);eq(B.char.skipped[2],"ignored");eq(B.char.locked,3)
    eq(#plan(B.state,B.Data).taskChoices,2)
    B.Selection:ResumeQuest(2);eq(#plan(B.state,B.Data).taskChoices,3)
    B.char.serviceStop={};assert(B.Selection:Automatic());eq(B.char.itinerary,nil);eq(B.char.paused,false);eq(B.char.serviceStop,nil)
end)

test("整区规划从跨区前置接续到下一项，保留忽略并可退出",function()
    local B=fixture()
    local state,data=B.state,B.Data
    B.indexReady=true
    local root,follow=data:GetQuest(2),data:GetQuest(3)
    root.preQuestGroup={1};follow.preQuestGroup={2}
    local entry={map=2,title="目标区域",catalogZone={quests={root,follow}}}
    local unrelated=F.Quest(9)
    state.quests[9]={ready=true,objectives={}}
    data.Target=function(_,q) return {map=q.id==1 and 1 or 2,x=0.5,y=0.5} end
    B.char.skipped[3]="ignored";state.skipped=B.char.skipped
    assert(B.Selection:StartRegion(entry))
    -- Saved before the event filter, including a quest absent in newer indexes.
    table.insert(state.regionTarget.ids,81768)
    local function check(id,kind)
        local p=plan(state,data)
        for _,c in ipairs(p.taskChoices) do assert(c.questId~=unrelated.id) end
        eq(p.fallback.questId,id);eq(p.fallback.kind,kind)
        return p
    end
    eq(check(1,"accept").preparingQuest.id,2)
    state.quests[1]={objectives={}};check(1,"objective")
    state.quests[1].ready=true;check(1,"turnin")
    state.quests[1]=nil;state.completed[1]=true;check(2,"accept")
    state.inInstance=true;B.Selection:Snapshot(state);eq(state.regionTarget,nil)
    state.inInstance=false;B.Selection:Snapshot(state);eq(state.regionTarget.map,2)
    state.completed[2]=true;check(nil,"selectionBlocked")
    B.Selection:ResumeQuest(3);check(3,"accept")
    state.completed[3]=true;assert(check(nil,"selectionBlocked").fallback.title:find("已收尾",1,true))
    B.Selection:Automatic();eq(state.regionTarget,nil);eq(B.char.regionTarget,nil)
end)
test("梦魇入侵只认实接和现场可接，旧区域规划不被活动任务卡住",function()
    local B=fixture({[81855]=F.Quest(81855)})
    local s=B.state
    B.Data.Target=function() return {map=1,x=.1,y=.2} end
    B.Eligibility=A.Eligibility
    eq(#B.plan.taskChoices,0)
    B.char.locked=81855;s.locked=81855
    B.Selection:Snapshot(s);eq(s.locked,nil);eq(B.char.locked,nil)
    s.regionTarget={map=1,title="菲拉斯",ids={81855}}
    assert(plan(s,B.Data).fallback.title:find("已收尾",1,true))
    s.questOffers={[221480]={[81855]=true}}
    eq(plan(s,B.Data).fallback.kind,"accept")
    s.questOffers=nil;s.quests[81855]={objectives={}}
    eq(plan(s,B.Data).fallback.kind,"objective")
    s.quests[81855].ready=true
    eq(plan(s,B.Data).fallback.kind,"turnin")
    s.quests[81855]=nil;s.completed[81855]=true
    assert(plan(s,B.Data).fallback.title:find("已收尾",1,true))
    for _,id in ipairs({81716,81730,81768,81786,81874,81986,82068,84011,84012,84013,84014,84015,84016}) do
        assert(not A.Eligibility.Check(F.Quest(id),s,B.Data))
    end
    assert(A.Eligibility.UnconfirmedQuest(8905,s) and not A.Eligibility.UnconfirmedQuest(84147,s))
    s.questOffers={[11]={[8905]=true}};assert(not A.Eligibility.UnconfirmedQuest(8905,s))
    s.questOffers=nil;s.quests[8905]={ready=true};assert(not A.Eligibility.UnconfirmedQuest(8905,s))
    s.quests[8905]=nil
    assert(not A.Eligibility.UnconfirmedQuest(81944,s))
    for _,id in ipairs({81748,81818,81862,84010,84017,92698}) do
        assert(A.Eligibility.Check(F.Quest(id),s,B.Data))
    end
end)
test("选区先做区内可定位的任务，跨区前置不会占住本轮导航",function()
    local B=fixture()
    local s,data=B.state,B.Data
    B.indexReady=true
    data:GetQuest(2).preQuestGroup={1}
    s.quests[1]={ready=true,objectives={}}
    local point={[1]=1,[2]=2,[3]=2}
    data.Target=function(_,q) return point[q.id] and {map=point[q.id],x=0.2,y=0.2} end
    local entry={map=2,title="目标区域",catalogZone={quests={data:GetQuest(2),data:GetQuest(3)}}}
    assert(B.Selection:StartRegion(entry))
    local function check(id,kind)
        local p=plan(s,data)
        eq(p.fallback.questId,id);eq(p.fallback.kind,kind)
        eq(p.taskOrder[1].questId,id)
    end
    check(3,"accept")
    s.position.map=2;s.quests[3]={objectives={}};check(3,"objective")
    s.quests[3].ready=true;check(3,"turnin")
    s.quests[3]=nil;s.completed[3]=true;check(1,"turnin")
    s.quests[1]=nil;s.completed[1]=true;check(2,"accept")
    s.quests[3]={objectives={}};s.completed[3]=nil;point[3]=nil
    check(2,"accept")
    point[3]=2;s.quests[3]=nil;s.questCount=s.questLimit
    s.completed[1]=nil;s.quests[1]={ready=true,objectives={}}
    check(1,"turnin")
    entry.catalogZone.quests={data:GetQuest(2)}
    entry.region={choices={{questId=2},{questId=3}},revisit={}}
    assert(B.Selection:StartRegion(entry));eq(#s.regionTarget.ids,2)
    s.questCount=1;check(3,"accept")
    s.position.map=1
    B.Selection:Automatic();check(1,"turnin")
end)
test("列表选中真实任务后统一检查时效，副本须明确接受",function()
    local B=fixture();assert(loadfile("UI/Main.lua"))("AiLeveling",B)
    assert(loadfile("UI/Plan.lua"))("AiLeveling",B)
    local candidate=B.plan.taskChoices[#B.plan.taskChoices]
    B.state.revision=B.state.revision+1
    eq(B.UI.Plan:Choose(candidate,B.plan.revision),false);eq(B.refreshes,0)
    B.state.revision=B.plan.revision
    assert(B.UI.Plan:Choose(candidate,B.plan.revision));eq(B.char.locked,candidate.questId)
    local d={id="dungeon:7",kind="dungeon",dungeonId=7,title="测试副本",requiresAcceptance=true,actions={}}
    B.plan={revision=B.state.revision,origin=B.state.position,alternatives={d},best=d,taskChoices={}}
    local accepted=0;B.Dungeon={StartTaskBatch=function(_,id) eq(id,7);accepted=accepted+1;return true end}
    assert(B.UI.Plan:Choose(d,B.plan.revision));eq(accepted,1)
end)
test("单任务锁定在实际非重复任务交付后解除",function()
    local B=fixture();B.char.locked=1;B.state.locked=1;B.state.completed[1]=true
    B.state.quests[1]={ready=true,objectives={}};B.Selection:Snapshot(B.state);eq(B.char.locked,1)
    B.state.quests[1]=nil;B.Selection:Snapshot(B.state);eq(B.char.locked,nil);eq(B.state.locked,nil)
    B.Data:GetQuest(2).repeatable=true;B.char.locked=2;B.state.completed[2]=true
    B.Selection:Snapshot(B.state);eq(B.char.locked,2)
end)
test("恢复命令清除任务和副本锁定并保留装备目标",function()
    local B=fixture();local oldCreate,oldSlash=CreateFrame,SlashCmdList
    CreateFrame=function() return {RegisterEvent=function() end,SetScript=function() end} end
    SlashCmdList={}
    assert(loadfile("Core.lua"))("AiLeveling",B)
    B.UI.frame={};B.char.locked=1;B.char.paused=true;B.char.serviceStop={}
    B.char.taskBatch={id="ref",baselines={[3]=0}};B.char.gearTarget="wanted";B.Navigation.manual={map=1}
    SlashCmdList.AILEVELING("resume");eq(B.char.serviceStop,nil)
    eq(B.char.itinerary,nil);eq(B.char.locked,nil);eq(B.char.paused,false)
    eq(B.char.taskBatch,nil);eq(B.char.gearTarget,"wanted");eq(B.Navigation.manual,nil)
    CreateFrame,SlashCmdList=oldCreate,oldSlash
end)
test("异步规划位置与交付快照独立于当前状态原地变化",function()
    local B=fixture();local oldCreate,oldSlash=CreateFrame,SlashCmdList
    CreateFrame=function() return {RegisterEvent=function() end,SetScript=function() end} end
    SlashCmdList={};assert(loadfile("Core.lua"))("AiLeveling",B)
    local oldPlan=B.plan
    local run
    B.Queue=function(self,key,fn) run=coroutine.create(fn);self.jobs[key]=run end
    B.Planner={Build=function(snapshot)
        eq(snapshot.position.x,0);eq(snapshot.completed[99],nil)
        coroutine.yield()
        eq(snapshot.position.x,0);eq(snapshot.completed[99],nil)
        return {revision=snapshot.revision,best={id=42},alternatives={}}
    end}
    B.Navigation.SetPlan=function() end
    B:Replan();assert(coroutine.resume(run))
    local running=run;B:Replan();eq(run,running)
    B.state.position.x=0.1;B.state.completed[99]=true
    local ok,reason=coroutine.resume(run);assert(ok,reason)
    eq(B.plan.best.id,42);assert(B.plan~=oldPlan)
    B.state.revision=B.state.revision+1;B:Replan();assert(run~=running)
    assert(loadfile("Navigation.lua"))("AiLeveling",B)
    B.Navigation.SetPlan=function() end;B.Eligibility=A.Eligibility
    local goal={kind="objective",questId=1,objectiveIndex=1,position={map=1,x=0.3,y=0}}
    B.state.quests[1]={objectives={{finished=false,numFulfilled=0,numRequired=20}}}
    B.Planner.Build=function(snapshot)
        for i=1,3 do coroutine.yield() end
        return {revision=snapshot.revision,fallback=goal}
    end
    B:Replan(true);running=run
    for i=1,3 do
        assert(coroutine.resume(running))
        B.state.revision=B.state.revision+1;B.state.quests[1].objectives[1].numFulfilled=i
        B:Replan();eq(run,running)
    end
    local ok,why=coroutine.resume(running);assert(ok,why)
    eq(B.plan.fallback,goal);eq(B.plan.revision,B.state.revision-3);assert(run~=running)
    -- A finished target cannot replace the visible plan while the next calculation catches up.
    local published=B.plan;running=run;assert(coroutine.resume(running))
    B.state.quests[1].objectives[1].finished=true;B.state.revision=B.state.revision+1
    for i=1,3 do local ok,why=coroutine.resume(running);assert(ok,why) end
    eq(B.plan,published);assert(run~=running)
    running=run;B.state.locked=2;B.state.revision=B.state.revision+1;B:Replan(true);assert(run~=running)
    running=run;B.state.position.map=2;B:Replan();assert(run~=running)
    -- A route review cannot cancel the player's selected dungeon.
    local review={taskBatch={blocked={}},taskChoices={{questId=1,lowValue={distant=true}}},fallback={kind="taskReview"}}
    B.Planner.Build=function(snapshot) review.revision=snapshot.revision;return review end
    B.char.taskBatch={id="ref",baselines={[1]=0}}
    local refreshes=B.refreshes;B:Replan(true)
    local ok,why=coroutine.resume(run);assert(ok,why)
    eq(B.char.taskBatch.baselines[1],0);eq(B.plan,review);eq(B.refreshes,refreshes);eq(B.state.completed[1],nil)
    CreateFrame,SlashCmdList=oldCreate,oldSlash
end)
end
