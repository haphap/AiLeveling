return function(test,eq,F,A,plan)
local function fixture()
    local quests={}
    for i=1,8 do quests[i]={id=i,title="真实入口夹具 "..i,questLevel=20,requiredLevel=1} end
    local s,d=F.State(),F.Data(quests)
    s.position={map=1,x=0.5,y=0.5}
    d.Target=function(_,q,state)
        if q.id==7 then return end
        return {map=q.id==8 and 2 or 1,x=q.id/10,y=0.5,label="数据库位置"}
    end
    return s,d,quests
end
test("全量资格通过任务保留跨区和缺位置候选且不伪造经验率",function()
    local s,d,q=fixture();q[2].requiredLevel=99;q[3].requiredRaces=2
    s.completed[4]=true;s.skipped[5]=true;s.chainDeferred={[6]=1}
    local p=plan(s,d)
    eq(p.alternatives,nil);eq(p.best,nil);eq(#p.taskChoices,3)
    eq(p.taskChoices[1].questId,1);eq(p.taskChoices[1].rate,nil);eq(p.taskChoices[1].seconds,nil)
    eq(p.fallback.kind,"accept");eq(p.fallback.position.map,1)
end)
test("任务原文按角色语言和任务编号回看，物品起始任务也可在接取前记录",function()
    local B={char={}}
    assert(loadfile("State.lua"))("AiLeveling",B)
    local oldLocale,oldId,oldText,oldGoal,oldLog,oldLogText=GetLocale,GetQuestID,GetQuestText,GetObjectiveText,C_QuestLog,GetQuestLogQuestText
    local locale,id="zhCN",3904
    GetLocale=function() return locale end
    GetQuestID=function() return id end
    GetQuestText=function() return "第一段。\n\n第二段。" end
    GetObjectiveText=function() return "收集八箱葡萄。" end
    C_QuestLog={}
    B.State:QuestOffersEvent("QUEST_DETAIL")
    local body,goal=B.State:QuestText(id)
    eq(body,"第一段。\n\n第二段。");eq(goal,"收集八箱葡萄。")
    eq(B.State:QuestText(id+1),nil)
    GetQuestText=function() return "" end
    B.State:QuestOffersEvent("QUEST_DETAIL");eq(B.State:QuestText(id),body)
    locale="enUS";eq(B.State:QuestText(id),nil);locale="zhCN"
    C_QuestLog.GetLogIndexForQuestID=function(q) return q==id+1 and 4 or nil end
    GetQuestLogQuestText=function(index) eq(index,4);return "日志正文。","日志目标。" end
    body,goal=B.State:QuestText(id+1);eq(body,"日志正文。");eq(goal,"日志目标。")
    C_QuestLog={};eq(B.State:QuestText(id+1),body)
    local legacy={}
    for i=1,260 do legacy[i]={description="旧正文",saved=i} end
    B.char.questText={zhCN=legacy,enUS="invalid"}
    legacy[-1]=true;legacy[260].objective={}
    B.State.NormalizeQuestText(B.char)
    eq(legacy[4],nil);eq(legacy[5].description,"旧正文");eq(legacy[260].objective,nil)
    eq(B.char.questText.enUS,nil)
    GetQuestText=function() return "新正文" end
    B.State:QuestOffersEvent("QUEST_DETAIL")
    eq(legacy[5],nil);eq(B.State:QuestText(id),"新正文")
    GetLocale,GetQuestID,GetQuestText,GetObjectiveText,C_QuestLog,GetQuestLogQuestText=oldLocale,oldId,oldText,oldGoal,oldLog,oldLogText
end)
test("日志任务含无坐标和数据库未收录任务且交付优先",function()
    local s,d=fixture();s.quests={[7]={title="无位置",objectives={}},[99]={title="原生新增任务",ready=true,objectives={}}}
    d.Target=function(_,q) if q.id==99 then return {map=2,x=0.5,y=0.5} end end
    local p=plan(s,d);eq(#p.taskChoices,9);eq(p.taskChoices[1].questId,99)
    eq(p.fallback.kind,"turnin");eq(p.taskChoices[2].questId,7)
end)
test("任务入口只接受当前对象并经原有锁定入口保存和实际交付解除",function()
    local s,d=fixture()
    local B={ready=true,state=s,Data=d,char={turnIns={},skipped={},paused=true},Navigation={manual={}}}
    assert(loadfile("Planner/Selection.lua"))("AiLeveling",B)
    B.State={Refresh=function() end};B.plan=plan(s,d)
    local c=B.plan.taskChoices[1]
    eq(B.Selection.CanChoose({kind="task",questId=c.questId},1),false)
    eq(B.Selection:Lock(c,1),true);eq(B.char.locked,c.questId);eq(B.char.itinerary,nil);eq(B.char.paused,false);eq(B.Navigation.manual,nil)
    s.completed[c.questId]=true;B.Selection:Snapshot(s);eq(B.char.locked,nil)
    B.char.locked=99;s.locked=99;s.completed[99]=true
    B.Selection:Snapshot(s);eq(B.char.locked,nil);eq(s.locked,nil)
end)

test("NPC 实际接取列表避开不可接任务并保留其他发布者与已接交付",function()
    local oldMap,oldLog,oldGossip,oldGuid,oldQuest,oldAccess=C_Map,C_QuestLog,C_GossipInfo,UnitGUID,GetQuestID,canaccessvalue
    local oldName,oldTitle=UnitName,GetTitleText
    C_Map={GetMapInfo=function() return {} end,GetBestMapForUnit=function() return 1 end,
        GetPlayerMapPosition=function() return {x=0.1,y=0.5} end};C_QuestLog={};canaccessvalue=nil
    local npc,list=11,{}
    UnitGUID=function(unit) eq(unit,"npc");return "Creature-0-1-2-3-"..npc.."-00000001" end
    C_GossipInfo={GetAvailableQuests=function() return list end}
    UnitName=function() return "实际发布者" end
    local B={Navigation={Distance=F.Navigation.Distance},Merchant=A.Merchant}
    assert(loadfile("State.lua"))("AiLeveling",B)
    assert(loadfile("Data/Questie.lua"))("AiLeveling",B)
    local sources,q={{11}},{id=1,title="待接任务",questLevel=20,requiredLevel=1,zoneOrSort=10}
    local entity={Get=function(id,key) if key=="name" then return "发布者 "..id end return {[10]={{id,50}}} end}
    local d=B.Data;d.maps={[10]=1}
    d.db={Enum={npcFlags={}},Npc=entity,Object=entity,Quest={GetAll=function() end,Get=function(id,key)
        if id~=1 then return end
        if key=="startedBy" or key=="finishedBy" then return sources end
    end}}
    d.cache={[1]=q};d.ids={1}
    local s=F.State();s.position={map=1,x=0,y=0.5}
    eq(plan(s,d).fallback.questId,1)
    -- A detail window identifies one offer, never all the siblings.
    GetQuestID=function() return 2 end
    B.State:QuestOffersEvent("QUEST_DETAIL");s.questOffers=B.State.questOffers
    eq(d:Target(q,s).entityId,11);eq(table.concat(d:Candidates(s),","),"1,2")
    local oldCount,oldInfo,oldAvailableTitle=GetNumAvailableQuests,GetAvailableQuestInfo,GetAvailableTitle
    GetNumAvailableQuests=function() return #list end
    GetAvailableQuestInfo=function(i) return false,1,false,false,list[i] end
    GetAvailableTitle=function(i) return "任务 "..i end
    list={2};B.State:QuestOffersEvent("QUEST_GREETING");s.questOffers=B.State.questOffers
    q.startedBy=sources
    assert(not A.Eligibility.Check(q,s,d));eq(d:QuestContact(1,"startedBy",s),nil)
    local refused=s.questOffers
    d.chainIndex=A.Chains.NewIndex()
    A.Chains.IndexQuest(d.chainIndex,{id=1,preQuestSingle={3}},d)
    A.Chains.IndexQuest(d.chainIndex,{id=2},d)
    for _,event in ipairs({"QUEST_ACCEPTED","QUEST_TURNED_IN","QUEST_REMOVED"}) do
        B.State:QuestOffersEvent(event,2);s.questOffers=B.State.questOffers
        eq(d:Target(q,s),nil);assert(not A.Eligibility.Check(q,s,d))
    end
    assert(refused[11][2]);eq(refused[11][1],nil)
    B.State:QuestOffersEvent("QUEST_TURNED_IN",3);s.questOffers=B.State.questOffers
    assert(A.Eligibility.Check(q,s,d));eq(d:Target(q,s).entityId,11)
    B.State:QuestOffersEvent("QUEST_DETAIL");s.questOffers=B.State.questOffers
    assert(s.questOffers[11][2]);eq(d:Target(q,s).entityId,11)
    q.startedBy=nil;d.chainIndex=nil
    list={1,2};B.State:QuestOffersEvent("QUEST_GREETING")
    local greeting=B.State.questOffers
    eq(greeting[11][2].title,"任务 2")
    list={2,0};B.State:QuestOffersEvent("QUEST_GREETING");eq(B.State.questOffers,greeting)
    list={};B.State:QuestOffersEvent("QUEST_GREETING");s.questOffers=B.State.questOffers
    eq(d:Target(q,s),nil);assert(greeting[11][1])
    GetNumAvailableQuests,GetAvailableQuestInfo,GetAvailableTitle=oldCount,oldInfo,oldAvailableTitle
    B.State:QuestOffersEvent("GOSSIP_SHOW");s.questOffers=B.State.questOffers
    eq(d:Target(q,s),nil);eq(#plan(s,d).taskChoices,1);eq(plan(s,d).taskChoices[1].requireCheck,true);eq(plan(s,d).fallback,nil)
    local snapshot,revision=s.questOffers,B.State.questOffersRevision
    B.State:QuestOffersEvent("GOSSIP_SHOW");eq(B.State.questOffersRevision,revision)
    for _,invalid in ipairs({false,{{questID=0}},{{questID="1"}}}) do
        list=invalid;B.State:QuestOffersEvent("GOSSIP_SHOW");eq(B.State.questOffers,snapshot)
    end
    C_GossipInfo.GetAvailableQuests=function() error("not ready") end
    B.State:QuestOffersEvent("GOSSIP_SHOW");eq(B.State.questOffers,snapshot)
    C_GossipInfo.GetAvailableQuests=function() return list end
    sources={{11,12}};q.startedBy=sources
    assert(A.Eligibility.Check(q,s,d));eq(d:Target(q,s).entityId,12);eq(plan(s,d).fallback.position.entityId,12)
    npc=12;list={};B.State:QuestOffersEvent("GOSSIP_SHOW");s.questOffers=B.State.questOffers
    eq(snapshot[12],nil);eq(d:Target(q,s),nil)
    assert(not A.Eligibility.Check(q,s,d))
    sources={{11},{13}};q.startedBy=sources
    assert(A.Eligibility.Check(q,s,d));eq(d:Target(q,s).entityKind,"object");sources={{11,12}};q.startedBy=nil
    s.quests[1]={ready=true,objectives={}};eq(d:Target(q,s).entityId,11)
    eq(plan(s,d).fallback.kind,"turnin");s.quests[1]=nil
    npc=11;GetQuestID=function() return 1 end
    B.State:QuestOffersEvent("QUEST_DETAIL");s.questOffers=B.State.questOffers
    eq(snapshot[11][1],nil);eq(d:Target(q,s).entityId,11)
    list={{questID=2}};B.State:QuestOffersEvent("GOSSIP_SHOW");s.questOffers=B.State.questOffers
    eq(d:Target(q,s),nil);assert(s.questOffers[11][2])
    list={{questID=1}};B.State:QuestOffersEvent("GOSSIP_SHOW");s.questOffers=B.State.questOffers
    eq(d:Target(q,s).entityId,11)
    B.State:QuestOffersEvent("GOSSIP_CLOSED");eq(B.State.questOffers,s.questOffers)
    B.State:QuestOffersEvent("PLAYER_LEVEL_UP");s.questOffers=B.State.questOffers
    eq(d:Target(q,s).entityId,11);eq(next(s.questOffers),nil)
    npc=nil;UnitGUID=function() return "Player-1-123" end
    B.State:QuestOffersEvent("GOSSIP_SHOW");eq(next(B.State.questOffers),nil)
    q.questLevel=0;d.ids={1};sources={{11,12}}
    eq(d:Target(q,s),nil);eq(#plan(s,d).taskChoices,1);eq(plan(s,d).taskChoices[1].requireCheck,true);eq(plan(s,d).fallback,nil)
    sources={};eq(d:Target(q,s),nil);sources={{11,12}}
    s.locked=1;eq(plan(s,d).fallback.questId,1);s.locked=nil
    npc=12;UnitGUID=function() return "Creature-0-1-2-3-"..npc.."-00000001" end
    B.State:QuestOffersEvent("QUEST_DETAIL");s.questOffers=B.State.questOffers
    eq(table.concat(d:Candidates(s),","),"1")
    q.taskFacts={hidden=true}
    eq(d:Target(q,s).entityId,12)
    local offered=plan(s,d);eq(offered.taskChoices[1].requireCheck,false);eq(offered.fallback.questId,1)
    sources={};eq(d:Target(q,s).entityId,12);sources={{11,12}}
    B.State:QuestOffersEvent("PLAYER_LEVEL_UP");s.questOffers=B.State.questOffers
    s.locked=1;eq(plan(s,d).taskChoices[1].requireCheck,true);s.locked=nil
    s.quests[1]={objectives={}};q.zoneOrSort=0
    assert(d:Target(q,s).approximate);eq(plan(s,d).fallback.kind,"objective")
    s.quests[1].ready=true;eq(plan(s,d).fallback.kind,"turnin");eq(s.completed[1],nil)
    -- A server-offered task absent from the database enters at this NPC, then the native log takes over.
    s.quests={};s.completed[1]=true;B.State:QuestOffersEvent("PLAYER_LEVEL_UP")
    npc=11;list={{questID=99,title="服务器新任务",questLevel=20}}
    B.State:QuestOffersEvent("GOSSIP_SHOW");s.questOffers=B.State.questOffers
    local fresh=plan(s,d);eq(fresh.fallback.kind,"accept");eq(fresh.fallback.questId,99)
    eq(fresh.fallback.title,"服务器新任务");eq(fresh.taskChoices[1].level,20)
    eq(fresh.fallback.position.entityId,11);eq(fresh.fallback.position.entityName,"实际发布者")
    eq(d:GetQuest(99),nil)
    B.State:QuestOffersEvent("QUEST_ACCEPTED");s.questOffers=B.State.questOffers
    s.quests[99]={title="服务器新任务",level=20,objectives={{text="目标",numRequired=1,numFulfilled=0}}}
    C_QuestLog.GetNextWaypoint=function() return 1,0.8,0.9 end
    eq(plan(s,d).fallback.kind,"objective")
    s.quests[99].ready=true;C_QuestLog.ReadyForTurnIn=function() return true end
    local turnin=plan(s,d).fallback;eq(turnin.kind,"turnin");eq(turnin.position.x,0.8)
    B.state=s;B.char={turnIns={}};B.State:TurnedIn(99);s.quests[99]=nil
    eq(#plan(s,d).taskChoices,0);eq(d:GetQuest(99,s),nil)
    GetQuestID=function() return 100 end;GetTitleText=function() return "直接提供的任务" end
    B.State:QuestOffersEvent("QUEST_DETAIL");s.questOffers=B.State.questOffers
    eq(plan(s,d).fallback.questId,100);eq(plan(s,d).fallback.title,"直接提供的任务")
    local oldLocale,oldHave=GetLocale,HaveQuestData
    GetLocale=function() return "enUS" end
    assert(loadfile("Data/QuestTitles_zhCN.lua"))("AiLeveling",B)
    local id,en=79976,"This Must Be The Place"
    eq(d:QuestTitle(id,nil,en),en);eq(B.QuestItemZhCN,nil)
    GetLocale=function() return "zhCN" end
    assert(loadfile("Data/QuestTitles_zhCN.lua"))("AiLeveling",B)
    HaveQuestData=function() return false end
    eq(d:QuestTitle(id,nil,en),"一定就是这里")
    eq(d:QuestTitle(78917,nil,"The Heart of the Void"),"虚空之心")
    eq(B.QuestItemZhCN(270007,"Worn Miner's Waistcord"),"破旧的矿工腰索")
    eq(B.QuestItemZhCN(270007,"客户端中文名"),"客户端中文名")
    eq(B.QuestItemZhCN(999999,"Future item"),"Future item")
    eq(d:QuestTitle(id,"任务 #79976",en),"一定就是这里")
    d.cache[id]={id=id,title="一定就是这里"}
    GetQuestID=function() return id end;GetTitleText=function() return en end
    B.State:QuestOffersEvent("QUEST_DETAIL");eq(B.State.questOffers[npc][id].title,"一定就是这里")
    list={{questID=id,title="客户端中文名"}};B.State:QuestOffersEvent("GOSSIP_SHOW")
    eq(d:GetQuest(id).title,"客户端中文名");eq(d:QuestTitle(id,en),"客户端中文名")
    HaveQuestData=function(key) return key==123 end
    C_QuestLog.GetTitleForQuestID=function(key) eq(key,123);return "已缓存的中文名" end
    eq(d:QuestTitle(123,nil,"Other title"),"已缓存的中文名")
    GetLocale,HaveQuestData=oldLocale,oldHave
    UnitName,GetTitleText=oldName,oldTitle
    C_Map,C_QuestLog,C_GossipInfo,UnitGUID,GetQuestID,canaccessvalue=oldMap,oldLog,oldGossip,oldGuid,oldQuest,oldAccess
end)
test("接交点目标分布与物品来源按跨区域直线距离选择",function()
    local previousMap,previousLog=C_Map,C_QuestLog
    C_Map={GetMapInfo=function() return {} end};C_QuestLog={}
    local B={State=A.State,Navigation={Distance=function(_,a,b)
        if a.map==3 or b.map==3 then return end
        return math.abs(a.x-b.x)*1000
    end}}
    assert(loadfile("Data/Questie.lua"))("AiLeveling",B)
    B.Data.maps={[10]=1,[20]=2,[30]=3}
    local drops,sources={11},{{11}}
    local entity={Get=function(id,key)
        if key=="name" then return id==11 and "狼" or "野猪" end
        if id>=100 then return {[10]={{id==499 and 0.5 or 50,50}}} end
        return id==11 and {[10]={{80,50}},[20]={{10,50}},[30]={{1,50}}} or {[10]={{50,50}}}
    end}
    B.Data.db={Npc=entity,Object=entity,Item={Get=function(id,key)
        if key=="name" then return "狼皮" elseif key=="npcDrops" then return drops
        elseif key=="startQuest" and id==21 then return 1 end
    end},Quest={Get=function(id,key)
        if key=="objectives" then return {{{11},{12}},{},{{21}}} end
        if key=="finishedBy" then return {{11}} end
        return sources
    end}}
    local s=F.State();s.position={map=1,x=0,y=0.5}
    eq(B.Data:Target({id=1},s).map,2)
    s.regionTarget={map=1}
    eq(B.Data:Target({id=1},s).map,1)
    eq(B.Data:Target({id=1},s,2).map,2)
    local _,selected=B.Data:ReferenceObjectiveTargets({id=1},s)
    eq(selected[1].map,1);eq(selected[3].map,1)
    s.quests[1]={ready=true};eq(B.Data:Target({id=1},s).map,1)
    s.quests[1]=nil;s.regionTarget=nil
    local observed={map=1,x=0.7,y=0.5,entityKind="npc",entityId=12,approximate=true}
    s.questOffers={[12]={[1]={nativeOffer=observed}}}
    eq(B.Data:Target({id=1},s).entityId,11)
    s.position.x=0.69;eq(B.Data:Target({id=1},s),observed)
    s.position.x=0;s.questNPC=12;eq(B.Data:Target({id=1},s),observed)
    s.questNPC,s.questOffers=nil,nil
    s.quests[1]={ready=true};eq(B.Data:Target({id=1},s).map,2)
    s.quests[1]={objectives={{text="狼 0/1",type="monster"},{text="野猪 0/1",type="monster"},{text="狼皮 0/1",type="item"}}}
    local points=B.Data:ObjectiveTargets({id=1},s)
    eq(#points,3);eq(points[1].map,2);eq(points[2].map,1);eq(points[3].map,2)
    eq(B.Data:ObjectiveTarget({id=1},s).map,2)
    local _,reference=B.Data:ReferenceObjectiveTargets({id=1},{position=s.position,quests={}})
    eq(reference[1].map,2);eq(reference[3].map,2)
    drops={};for id=100,499 do drops[#drops+1]=id end
    local co=coroutine.create(function() return B.Data:ObjectiveTargets({id=1},s) end)
    local resumes,result=0
    repeat
        local ok,value=coroutine.resume(co);assert(ok,value);resumes=resumes+1;result=value
    until coroutine.status(co)=="dead"
    assert(resumes>1);eq(result[3].entityId,499);eq(result[3].x,0.005)
    eq(B.Data:ObjectiveTargets({id=1},s)[3].entityId,499)
    eq(s.quests[1].ready,nil);eq(s.completed[1],nil)
    s.quests={};s.bags[21]=1;sources={{},{},{21}};B.Data.ids={}
    eq(B.Data:Candidates(s)[1],1)
    local starter=B.Data:Target({id=1},s)
    eq(starter.startItemId,21);eq(starter.map,s.position.map);eq(starter.x,s.position.x)
    eq(starter.entityId,nil);eq(s.position.startItemId,nil)
    s.quests[1]={ready=true};eq(B.Data:Target({id=1},s).startItemId,nil)
    s.quests={};s.bags[21]=0;eq(#B.Data:Candidates(s),0)
    C_Map,C_QuestLog=previousMap,previousLog
end)
test("任务总览分开已接和未接且顺序与预览使用真实日志状态",function()
    local s=F.State();s.quests={[1]={title="已接任务",objectives={}}}
    local held={kind="task",questId=1,title="已接任务",status="accept",actions={{text="继续"}}}
    local pending={kind="task",questId=2,title="未接任务",status="turnin",actions={{text="先接取"}}}
    local B={state=s,char={},plan={taskChoices={held,pending,pending},taskOrder={pending,held}},
        Navigation={Current=function() end}}
    assert(loadfile("UI/Main.lua"))("AiLeveling",B)
    assert(loadfile("UI/Plan.lua"))("AiLeveling",B)
    local text=table.concat(B.UI:TaskLines(),"\n")
    for _,value in ipairs({"已接取 1 项","未接取 1 项","已接取任务 ·","未接取任务 ·",
        "建议顺序：[未接取] 未接任务 → [已接取] 已接任务","先接取，再推进任务目标"}) do assert(text:find(value,1,true),value) end
    B.UI.Plan.preview=pending
    s.quests[2]={title="未接任务",ready=true,objectives={}}
    text=table.concat(B.UI:TaskLines(),"\n");assert(text:find("未接取 0 项",1,true))
    assert(not text:find("未接取任务 ·",1,true));assert(text:find("[可交付] 未接任务",1,true))
    s.quests={};B.plan.taskChoices={pending};B.plan.taskOrder={pending}
    text=table.concat(B.UI:TaskLines(),"\n");assert(text:find("已接取 0 项",1,true));assert(text:find("未接取 1 项",1,true))
end)
test("任务总览仅按确认的共享目标建议一起推进且飞行时不催促地面任务",function()
    local s,d=fixture();local kind,alias="npc",false;local ids={200,200,300}
    s.quests={}
    for id=1,3 do s.quests[id]={title=({"任务甲","任务乙","同坐标其他任务"})[id],
        objectives={{type="monster",text="目标 "..id,numRequired=10,numFulfilled=id,finished=false}}} end
    d.Candidates=function() return {1,2,3} end
    d.Target=function(_,q,state) return {map=1,x=0.6,y=0.5,objectiveIndex=1,entityKind="npc",
        entityId=(state.quests[q.id] or {}).ready and 1000+q.id or ids[q.id]} end
    d.ObjectiveTargets=function(_,q) local p=d:Target(q,s);return {p} end
    d.ObjectiveIdentities=function(_,q)
        return {{kind=alias and q.id==2 and "killcredit" or kind,id=alias and q.id==2 and 900 or ids[q.id],
            npcIds=alias and {200,201} or nil,objectiveType=kind=="item" and "item" or "monster"}}
    end
    local B={};for key,value in pairs(A) do B[key]=value end
    B.state=s;B.char={};B.Transport={InFlight=function() return false end}
    B.Navigation={Distance=A.Navigation.Distance,Current=function() return B.plan.fallback end}
    assert(loadfile("Planner/TaskGuide.lua"))("AiLeveling",B)
    assert(loadfile("Planner/Planner.lua"))("AiLeveling",B)
    assert(loadfile("UI/Main.lua"))("AiLeveling",B)
    assert(loadfile("UI/Tracker.lua"))("AiLeveling",B)
    B.plan=plan(s,d,nil,B)
    assert(table.concat(B.UI:TaskLines(),"\n"):find("可一起推进：任务甲、任务乙",1,true))
    local model=B.UI.TrackerModel(s,B.plan,B.plan.fallback,false)
    assert(model.hint:find("任务乙",1,true));eq(model.rows[1].questId,2);eq(model.rows[1].shared,true);eq(model.rows[1].atStop,false);eq(model.rows[1].along,true);eq(model.rows[1].sharedObjective,1)
    assert(model.rows[1].progress:find("一起推进",1,true));eq(model.rows[2].shared,nil)
    alias=true;B.plan=plan(s,d,nil,B);assert(table.concat(B.UI:TaskLines(),"\n"):find("可一起推进：任务甲、任务乙",1,true))
    ids[3]=200;B.plan=plan(s,d,nil,B);s.quests[1].objectives[1].finished=true
    assert(not table.concat(B.UI:TaskLines(),"\n"):find("可一起推进",1,true))
    s.quests[1].objectives[1].finished=false;ids[3]=300;B.plan=plan(s,d,nil,B)
    s.quests[2].objectives[1].finished=true
    assert(not table.concat(B.UI:TaskLines(),"\n"):find("可一起推进",1,true))
    s.quests[2].objectives[1].finished=false;s.skipped[2]=true
    assert(not table.concat(B.UI:TaskLines(),"\n"):find("可一起推进",1,true));s.skipped[2]=nil
    alias,kind=false,"item";for _,active in pairs(s.quests) do active.objectives[1].type="item" end
    s.bags[200]=2;B.plan=plan(s,d,nil,B)
    model=B.UI.TrackerModel(s,B.plan,B.plan.fallback,false)
    assert(model.hint:find("一并收集",1,true));eq(s.bags[200],2);eq(s.quests[1].ready,nil);eq(s.completed[1],nil)
    B.Transport.InFlight=function() return true end
    assert(not table.concat(B.UI:TaskLines(),"\n"):find("建议先做",1,true))
end)
test("原生无任务航点时从数据库定位未完成目标并跳过已完成项",function()
    local previousMap,previousLog=C_Map,C_QuestLog
    C_Map={GetMapInfo=function() return {} end};C_QuestLog={}
    local B={State=A.State,Navigation={Distance=function(_,a,b) return math.abs(a.x-b.x) end}}
    assert(loadfile("Data/Questie.lua"))("AiLeveling",B)
    B.Data.maps={[10]=1}
    B.Data.db={Quest={Get=function(_,key) if key=="objectives" then return {{{11},{12}}} end end},
        Npc={Get=function(id,key)
            if key=="name" then return id==11 and "狼" or "狗头人" end
            return {[10]={{id==11 and 10 or 30,50}}}
        end}}
    local s={position={map=1,x=0,y=0.5},completed={},quests={[1]={objectives={
        {text="狼 3/3",finished=true},{text="狗头人 1/4",finished=false}}}}}
    local pos=B.Data:Target({id=1},s);eq(pos.x,0.3);eq(pos.objectiveIndex,2)
    s.quests[1].objectives[2].text="不明确的目标";eq(B.Data:Target({id=1},s),nil)
    C_Map,C_QuestLog=previousMap,previousLog
end)
test("参考任务日志满时保留未接列表与原因，优先已接目标和交付",function()
    local s,d=fixture();s.questCount,s.questLimit=20,20
    local p=plan(s,d);eq(p.fallback.kind,"selectionBlocked")
    assert(p.fallback.text:find("任务日志已满",1,true));assert(#p.taskChoices>0)
    for _,choice in ipairs(p.taskChoices) do assert(choice.acceptBlocked) end
    s.quests[1]={title="已接任务",objectives={{text="继续目标"}}}
    p=plan(s,d);eq(p.fallback.kind,"objective");eq(p.fallback.questId,1);eq(p.taskChoices[1].acceptBlocked,nil)
    s.quests[1].ready=true;p=plan(s,d);eq(p.fallback.kind,"turnin")
    s.quests[1]=nil;s.completed[1]=true;s.questCount=19
    p=plan(s,d);eq(p.fallback.kind,"accept")
    for _,choice in ipairs(p.taskChoices) do eq(choice.acceptBlocked,nil) end
end)
test("手动锁定不能绕过容量，未知上限只阻止新的接取",function()
    local s,d=fixture();s.locked=1;s.questLimit=1;s.quests[2]={ready=true}
    local p=plan(s,d);eq(p.fallback.kind,"selectionBlocked");eq(s.locked,1);eq(s.completed[2],nil)
    s.questLimit=nil;p=plan(s,d);assert(p.fallback.text:find("上限尚未确认",1,true))
    s.quests[1]={objectives={{text="已接目标"}}}
    p=plan(s,d);eq(p.fallback.questId,1);eq(p.fallback.kind,"objective")
    s.quests[1]=nil;s.quests[2]=nil;s.questLimit=1
    p=plan(s,d);eq(p.fallback.kind,"accept");eq(p.fallback.questId,1)
end)
test("满日志提示同步到主列表总览与预览，未接状态保持真实",function()
    local s,d=fixture();s.questLimit,s.questCount=20,20
    local p=plan(s,d)
    local B={state=s,char={},plan=p,Navigation={Current=function() return p.fallback end},Planner=A.Planner,settings={}}
    for _,file in ipairs({"UI/Main.lua","UI/Tracker.lua","UI/Plan.lua"}) do assert(loadfile(file))("AiLeveling",B) end
    local model=B.UI.TrackerModel(s,p,p.fallback,false)
    eq(#model.rows,0);eq(model.unacceptedCount,#p.taskChoices)
    local summary=table.concat(B.UI:TaskLines(),"\n")
    assert(summary:find("未接取任务",1,true));assert(summary:find("任务日志已满",1,true))
    B.UI.Plan.preview=p.taskChoices[1]
end)

end
