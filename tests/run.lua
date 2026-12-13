io.stdout:setvbuf("line")
local A, passed = {}, 0
local function load(path) assert(loadfile(path))("AiLeveling", A) end
for _, path in ipairs({"State.lua","Items.lua","Merchant.lua","Services.lua","Transport.lua","Instances.lua","Data/Questie.lua","Planner/Eligibility.lua",
    "Planner/Chains.lua","Planner/Travel.lua","Data/GearSpecs.lua","Data/GearSkills.lua","Data/GearLogMix.lua","Planner/Gear.lua","Planner/Progression.lua","Planner/Supplies.lua","Planner/Dungeon.lua","Planner/Planner.lua",
    "Planner/Objective.lua","Planner/CombatXP.lua","Camping.lua","Planner/Selection.lua","QuestAssist.lua", "Data/Audit.lua","Data/Experience.lua","Planner/Estimates.lua"}) do load(path) end
local F = dofile("tests/fixtures.lua")
A.Navigation=F.Navigation
local function test(name, run)
    local ok, err = pcall(run)
    if not ok then error(name .. ": " .. tostring(err), 0) end
    passed = passed + 1
    print("PASS " .. name)
end
local function eq(a,b) assert(a==b,tostring(a).." ~= "..tostring(b)) end
local function plan(state,data,options,engine)
    local co = coroutine.create(function() return (engine or A).Planner.Build(state,data,options or {minutes=60,gearPreference="xp",dungeons=true,role="DAMAGER"}) end)
    while true do
        local ok, result = coroutine.resume(co)
        assert(ok,result)
        if coroutine.status(co)=="dead" then return result end
    end
end

test("Forever 高位种族掩码不截断",function()
    eq(A.Eligibility.InMask(8589934593,8589934592),true)
    eq(A.Eligibility.InMask(8589934593,4294967296),false)
    eq(A.Eligibility.InMask(1,nil),nil)
end)
test("重复交付事件只结算一次",function()
    A.state=F.State();A.char={turnIns={}};A.State.confirmed={}
    A.state.quests={[1]={ready=true},[2]={ready=true}}
    A.state.readyTurnIns={{questId=1},{questId=2}}
    local old=A.state.quests
    A.State:TurnedIn(1);A.State:TurnedIn(1)
    assert(old[1]);eq(A.state.quests[1],nil);assert(A.state.quests[2])
    eq(A.state.readyTurnIns,nil)
    local nav={State=A.State};assert(loadfile("Navigation.lua"))("AiLeveling",nav)
    eq(nav.Navigation.StaleAction({kind="move",travelGoal={kind="turnin",questId=1}},A.state),true)
    eq(nav.Navigation.StaleAction({kind="move",travelGoal={kind="turnin",questId=2}},A.state),nil)
    A.State.deliveryChanged=nil
    eq(A.char.turnIns[1],1);eq(A.state.completed[1],true)
end)

test("地图支持表只解析数值不执行源码",function()
    local maps=A.Data.ParseMap("return {[1]=2, -- [3]=4\n [9]=0}; error('never execute')")
    eq(maps[1],2);eq(maps[3],nil);eq(maps[9],0)
end)
test("状态重建不修改正在计算的旧快照且走动不递增版本",function()
    local provider,oldNavigation=A.Data,A.Navigation
    A.Data={GetQuest=function(_,id) return F.Quest(id) end,Candidates=function() return {} end}
    A.state=F.State();local captured=A.state
    A.char={skipped={},samples={},turnIns={}}
    A.settings={role="DAMAGER",gearPreference="xp",minutes=60,dungeons=true}
    A.indexReady=true;A.requestedItems={};A.State.confirmed={}
    local pins=0
    A.Navigation={RefreshPins=function() pins=pins+1;assert(A.state.quests[42]) end}
    A.QuestAssist.Update=function() end
    local restart,manual
    A.Replan=function(_,force,immediate) restart,manual=force,immediate end
    local mapRefreshes=0;A.RequestRefresh=function() mapRefreshes=mapRefreshes+1 end
    local x,map=0.1,1
    local poiX,ready=0.3,false
    local objectiveText,objectiveType,objectiveCount,finished="目标待加载","item",0,false
    GetTime=function() return 100 end
    UnitLevel=function() return 20 end;UnitXP=function() return 100 end;UnitXPMax=function() return 1000 end
    UnitClass=function() return "战士","WARRIOR",1 end;UnitRace=function() return "人类","Human",1 end
    UnitFactionGroup=function() return "Alliance" end;GetNumGroupMembers=function() return 0 end
    IsInInstance=function() return false end
    LibQuestieDB={Enum={classKeys={WARRIOR=1},raceMaskById={[1]=1}}}
    C_QuestLog={GetMaxNumQuestsCanAccept=function() return 20 end,GetAllCompletedQuestIDs=function() return {} end,GetNumQuestLogEntries=function() return 1,1 end,
        GetInfo=function() return {questID=42,title="测试"} end,
        GetQuestsOnMap=function(mapID) return {{questID=42,mapID=mapID,x=poiX,y=0.4},
            {questID=42,mapID=mapID,x=0.9,y=0.9,isQuestStart=true}} end,
        GetQuestObjectives=function() return {{text=objectiveText,type=objectiveType,numFulfilled=objectiveCount,numRequired=3,finished=finished}} end,
        ReadyForTurnIn=function() return ready end}
    C_Map={GetBestMapForUnit=function() return map end,GetPlayerMapPosition=function() return {x=x,y=0.5} end}
    NUM_BAG_SLOTS=4
    C_Container={GetContainerNumFreeSlots=function() return 16 end,GetContainerNumSlots=function() return 0 end}
    GetInventoryItemID=function() return nil end
    local dual=false
    C_SpellBook={IsSpellKnown=function(id) return id==674 and dual end}
    A.State:Refresh(true)
    eq(pins,1);eq(manual,true);eq(A.state.quests[42].mapPin.x,0.3)
    eq(captured.quests[42],nil);eq(captured.revision,1);eq(A.state.quests[42].ready,false);eq(A.state.questCount,1);eq(A.state.questLimit,20)
    local revision=A.state.revision
    x=0.2;A.State:Position();eq(A.state.revision,revision);eq(A.state.position.x,0.2);eq(mapRefreshes,0)
    dual=true;A.State:Refresh();eq(A.state.revision,revision+1);eq(A.state.capabilities.dualWield,true)
    local before=A.state
    objectiveText="任务物品：0/3";A.State:Refresh()
    eq(A.state.revision,before.revision+1);eq(before.quests[42].objectives[1].text,"目标待加载")
    before=A.state;objectiveType="event";A.State:Refresh();eq(A.state.revision,before.revision+1)
    before=A.state;A.State:Refresh();eq(A.state.revision,before.revision)
    eq(pins,4)
    before=A.state;map=3;A.State:Position();eq(mapRefreshes,1);A.State:Refresh();eq(A.state.revision,before.revision+1)
    before=A.state;A.State:Refresh();eq(A.state.revision,before.revision)
    local oldXP=UnitXP
    A.dirty=false;UnitXP=function() return 150 end
    A.State:Refresh();eq(A.state.xp,150);eq(A.state.revision,before.revision);eq(A.dirty,false)
    UnitXP=oldXP
    before=A.state;restart=nil;A.dirty=false
    objectiveCount=1;A.State:Refresh();eq(restart,nil);eq(A.state.revision,before.revision);eq(A.dirty,true);eq(A.state.quests[42].objectives[1].numFulfilled,1)
    eq(before.objectiveGains,nil)
    eq(A.state.objectiveGains[1].id,42);eq(A.state.objectiveGains[1].index,1);eq(A.state.objectiveGains.origin.map,3)
    objectiveCount=3;finished=true;A.State:Refresh();eq(restart,true);assert(not manual)
    objectiveCount=0;finished=false;A.State:Refresh();eq(restart,true)
    objectiveType="monster";objectiveText="森林蜘蛛：0/3";A.State:Refresh()
    before=A.state;restart=nil;A.dirty=false
    objectiveCount=1;objectiveText="森林蜘蛛：1/3";A.State:Refresh()
    eq(A.state.revision,before.revision);eq(restart,nil);eq(A.dirty,true)
    eq(A.state.quests[42].objectives[1].numFulfilled,1);eq(before.quests[42].objectives[1].numFulfilled,0)
    objectiveCount=2;objectiveText="森林蜘蛛：2/3";A.State:Refresh();eq(restart,nil)
    objectiveCount=3;objectiveText="森林蜘蛛：3/3";A.State:Refresh();eq(A.state.revision,before.revision+1)
    before=A.state;restart=nil;finished=true;A.State:Refresh();eq(restart,nil);eq(A.state.revision,before.revision)
    before=A.state;finished=false;objectiveCount=0;objectiveText="野狼：0/3";A.State:Refresh()
    eq(restart,true);eq(A.state.revision,before.revision+1)
    local oldInfo,oldInside=GetInstanceInfo,IsInInstance
    local difficulty,calls=1,0
    IsInInstance=function() return true end
    GetInstanceInfo=function()
        calls=calls+1;return "测试副本","party",difficulty,"普通",5,0,false,36
    end
    A.State:Refresh();eq(calls,1);eq(A.state.instanceId,36);eq(A.state.instanceDifficultyId,1)
    local first=A.state;difficulty=201;A.State:Refresh()
    eq(A.state.revision,first.revision+1);eq(first.instanceDifficultyId,1);eq(A.state.instanceDifficultyId,201)
    first=A.state;A.State:Refresh();eq(A.state.revision,first.revision)
    IsInInstance=function() return false end;A.State:Refresh();eq(A.state.instanceDifficultyId,nil)
    GetInstanceInfo=nil;A.State:Refresh();eq(A.state.instanceId,nil);eq(A.state.instanceDifficultyId,nil)
    -- The log can trail inventory, and the quest-level flag can trail both objectives.
    local objectives=C_QuestLog.GetQuestObjectives
    local slots,itemInfo=C_Container.GetContainerNumSlots,C_Container.GetContainerItemInfo
    local money,itemAPI=GetMoney,C_Item
    C_Item={GetItemInfoInstant=function() end,GetItemInfo=function() return "碎片",nil,1,1,1,nil,nil,20 end}
    local bagCount,kills,cost,failed=7,0,0,false
    IsInInstance=function() return true,"party" end
    C_Container.GetContainerNumSlots=function(bag) return bag==0 and 1 or 0 end
    C_Container.GetContainerItemInfo=function() return {itemID=81,stackCount=bagCount} end
    GetMoney=function() return 10 end
    C_QuestLog.GetRequiredMoney=function() return cost end
    C_QuestLog.IsFailed=function() return failed end
    C_QuestLog.GetQuestObjectives=function() return {
        {type="item",targetId=81,text="碎片",numRequired=8,numFulfilled=7},
        {type="monster",text="首领",numRequired=1,numFulfilled=kills},
    } end
    A.State:Refresh();eq(A.state.quests[42].ready,false)
    bagCount=8;A.State:Refresh();eq(A.state.quests[42].objectives[1].finished,true);eq(A.state.quests[42].ready,false)
    kills,cost=1,11;A.State:Refresh();eq(A.state.quests[42].ready,false)
    cost,failed=0,true;A.State:Refresh();eq(A.state.quests[42].ready,false)
    failed=false;C_QuestLog.GetNumQuestObjectives=function() return 3 end
    A.State:Refresh();eq(A.state.quests[42].ready,false)
    C_QuestLog.GetNumQuestObjectives=nil;A.char.locked=42;manual=nil
    A.State:Refresh();eq(A.state.quests[42].ready,true);eq(manual,true);eq(A.state.completed[42],nil);eq(A.char.locked,nil)
    local readyRevision=A.state.revision
    A.State:Refresh();eq(A.state.revision,readyRevision)
    IsInInstance=function() return false end;A.State:Refresh();eq(A.state.quests[42].ready,true)
    bagCount=7;A.State:Refresh();eq(A.state.quests[42].ready,false)
    IsInInstance=function() return true,"party" end
    C_QuestLog.GetQuestObjectives=function() return {} end
    A.State:Refresh();eq(A.state.quests[42].ready,false)
    C_QuestLog.IsComplete=function() return true end;A.State:Refresh();eq(A.state.quests[42].ready,true)
    C_QuestLog.GetQuestObjectives,C_QuestLog.IsFailed,C_QuestLog.IsComplete,C_QuestLog.GetRequiredMoney=objectives,nil,nil,nil
    C_Container.GetContainerNumSlots,C_Container.GetContainerItemInfo,GetMoney,C_Item=slots,itemInfo,money,itemAPI
    GetInstanceInfo,IsInInstance=oldInfo,oldInside
    A.State:Refresh()
    local oldReward,oldAccess=GetQuestLogRewardXP,canaccessvalue
    local reward,accessible=450,true
    GetQuestLogRewardXP=function(id) eq(id,42);return reward,300 end
    canaccessvalue=function() return accessible end
    local previous=A.state
    A.State:Refresh();eq(A.state.quests[42].rewardXP,450);eq(A.state.quests[42].rewardXPLevel,20)
    eq(A.state.revision,previous.revision+1);eq(previous.quests[42].rewardXP,nil)
    previous=A.state;A.State:Refresh();eq(A.state.revision,previous.revision)
    reward=600;A.State:Refresh();eq(A.state.revision,previous.revision+1);eq(previous.quests[42].rewardXP,450)
    reward=0;A.State:Refresh();eq(A.state.quests[42].rewardXP,nil)
    reward=450;accessible=false;A.State:Refresh();eq(A.state.quests[42].rewardXP,nil)
    accessible=true;GetQuestLogRewardXP=function() error("unavailable") end
    A.State:Refresh();eq(A.state.quests[42].rewardXP,nil)
    GetQuestLogRewardXP=nil;A.State:Refresh();eq(A.state.quests[42].rewardXP,nil)
    GetQuestLogRewardXP,canaccessvalue=oldReward,oldAccess
    local oldSkills,oldWeaponSkills=C_SkillInfo,A.WeaponSkills
    local oldVersion,oldBuild,oldInterface=A.clientVersion,A.build,A.interface
    assert(loadfile("Data/WeaponSkills.lua"))("AiLeveling",A)
    A.clientVersion,A.build,A.interface="1.60.1","70862",16001
    A.Data.requirements={skills={[43]={[82]=true}}}
    local weapon={rank=80,maxRank=100,modifier=5,tempPoints=0}
    C_SkillInfo={GetSkillLineInfoByID=function(id) if id==43 then return weapon end end}
    A.State:Refresh();local prior=A.state
    A.State:Refresh();eq(A.state.revision,prior.revision)
    weapon.modifier=10;A.State:Refresh();eq(A.state.revision,prior.revision);eq(prior.weaponSkills[43].modifier,5)
    prior=A.state;weapon.tempPoints=5;A.State:Refresh();eq(A.state.revision,prior.revision)
    prior=A.state;weapon.rank=81;A.State:Refresh();eq(A.state.revision,prior.revision);eq(A.state.weaponSkills[43].rank,81)
    weapon.rank=82;A.State:Refresh();eq(A.state.revision,prior.revision+1)
    prior=A.state
    A.State.questOffers={[11]={[2]=true,[3]=false}}
    A.State.questOffersRevision=1
    A.State:Refresh();eq(A.state.questOffers[11][1],nil);eq(A.state.revision,prior.revision+1)
    local offers=A.state
    assert(A.Eligibility.Offered(2,offers) and not A.Eligibility.Offered(3,offers))
    local oldGivers=A.Data.byGiver
    A.Data.byGiver={[11]={{id=2},{id=4,requiredSkill={43,82}},{id=5,requiredSkill={43,82}}}}
    A.State.questOffers={[11]={[2]=true,[4]=true}}
    A.State:Refresh()
    local originalOffers=A.state.questOffers
    weapon.rank=81;A.State:Refresh()
    assert(A.Eligibility.Offered(2,A.state) and not A.Eligibility.Offered(4,A.state))
    assert(A.State.OfferMissing(A.state.questOffers[11],5) and originalOffers[11][4])
    weapon.rank=82;A.State:Refresh()
    eq(A.state.questOffers[11][5],false);assert(A.Eligibility.Offered(2,A.state))
    A.Data.byGiver=oldGivers
    offers=A.state
    A.State:QuestOffersEvent("QUEST_TURNED_IN");A.State:Refresh()
    eq(A.state.questOffers[11],nil);assert(offers.questOffers[11]);eq(A.state.revision,offers.revision+1)
    assert(not A.Eligibility.Offered(2,A.state) and A.Eligibility.Offered(2,offers))
    A.State.questOffers,A.State.questOffersRevision=nil,nil
    local history=A.state;A.char.turnIns[88]=1;A.State.confirmed={};A.State:Refresh()
    eq(A.state.completed[88],true);eq(history.completed[88],nil);eq(A.state.revision,history.revision+1)
    history=A.state;A.char.turnIns[88]=2;A.State:Refresh();eq(A.state.revision,history.revision+1)
    ready=true;A.State:Refresh();eq(A.state.quests[42].ready,true);eq(A.state.quests[42].mapPin.ready,false)
    history=A.state;A.State:Refresh();eq(A.state.quests[42].mapPin.ready,false)
    poiX=0.6;A.State:Refresh();eq(A.state.quests[42].mapPin.ready,true);eq(history.quests[42].mapPin.ready,false)
    local refreshPins=A.Navigation.RefreshPins
    A.Navigation.RefreshPins=function() end
    A.State:TurnedIn(42);manual=nil
    A.State:Refresh();eq(A.state.quests[42],nil);eq(manual,true)
    A.State:Refresh();eq(A.state.quests[42],nil)
    A.State.confirmed[42]=nil;A.State:Refresh();assert(A.state.quests[42]) -- a subsequent QUEST_ACCEPTED
    A.Navigation.RefreshPins=refreshPins
    C_SkillInfo,A.WeaponSkills=oldSkills,oldWeaponSkills
    A.clientVersion,A.build,A.interface=oldVersion,oldBuild,oldInterface
    local saved={C_Item=C_Item,C_PlayerInfo=C_PlayerInfo,C_TooltipInfo=C_TooltipInfo,Enum=Enum,
        GetInventoryItemID=GetInventoryItemID,GetInventoryItemLink=GetInventoryItemLink,
        CreateFrame=CreateFrame,SlashCmdList=SlashCmdList,AiLeveling=AiLeveling}
    local strength,effect=5,"装备：提高力量。"
    GetInventoryItemID=function(_,slot) if slot==5 then return 999 end end
    GetInventoryItemLink=function() return "item:999" end
    C_Item={GetItemInfo=function() return "装备","item:999",2,20,10,nil,nil,1,"INVTYPE_CHEST" end,
        GetItemStats=function() return {ITEM_MOD_STRENGTH_SHORT=strength} end}
    C_PlayerInfo={CanUseItem=function() return true end}
    Enum={TooltipDataLineType={ItemSpellTriggerOnEquip=45}}
    C_TooltipInfo={GetHyperlink=function() return {dataInstanceID=55,lines={{type=45,leftText=effect}}} end}
    local C,scripts={},{}
    CreateFrame=function() return {RegisterEvent=function() end,SetScript=function(_,key,fn) scripts[key]=fn end} end
    SlashCmdList={};assert(loadfile("Core.lua"))("AiLeveling",C)
    C.ready,C.Items,C.State=true,A.Items,A.State
    local replans,job,published=0,nil,nil
    A.Replan=function()
        replans=replans+1
        local revision=A.state.revision
        job=coroutine.create(function()
            for _=1,3 do coroutine.yield() end
            published=revision
        end)
    end
    A.State:Refresh(true);local stable=A.state.revision
    -- Repeated tooltip notifications must let the same planning job finish.
    for _=1,8 do
        scripts.OnEvent(nil,"TOOLTIP_DATA_UPDATE",55)
        A.State:Refresh()
        if coroutine.status(job)~="dead" then assert(coroutine.resume(job)) end
    end
    eq(replans,1);eq(published,stable);eq(A.state.revision,stable)
    effect="装备：额外攻击。";scripts.OnEvent(nil,"TOOLTIP_DATA_UPDATE",55);A.State:Refresh()
    eq(replans,2);eq(A.state.revision,stable+1)
    strength=6;A.State:Refresh();eq(replans,3);eq(A.state.revision,stable+2)
    A.State:Refresh();eq(replans,3)
    for _,name in ipairs({"C_Item","C_PlayerInfo","C_TooltipInfo","Enum","GetInventoryItemID","GetInventoryItemLink","CreateFrame","SlashCmdList","AiLeveling"}) do _G[name]=saved[name] end
    A.Replan=function() end
    A.Data=provider;A.Navigation=oldNavigation
end)
test("专业与声望资格直接按 ID 读取且支持多个已学专精",function()
    C_SkillInfo={GetSkillLineInfoByID=function(id) if id==164 then return {rank=150} end end}
    C_Reputation={GetFactionDataByID=function() return {currentStanding=3000} end}
    C_SpellBook={IsSpellKnown=function(id) return id==9787 or id==17040 end}
    local s=F.State()
    A.State:Qualifications(s,{skills={[164]=true,[165]=true},reputations={[72]=true},
        spells={[999]=true},specializations={[164]=true,[9787]=true,[17040]=true}})
    eq(s.skills[164],150);eq(s.skills[165],0);eq(s.reputations[72],3000)
    local q=F.Quest(1);q.requiredSpecialization=17040
    eq(A.Eligibility.Check(q,s),true)
    q.requiredSpell=999;eq(A.Eligibility.Check(q,s),false)
end)
test("专业等级、工程分支与正负技能条件按实际学习状态切换",function()
    local s,q=F.State(),F.Quest(1)
    local info,book,player=C_SkillInfo,C_SpellBook,IsPlayerSpell
    C_SkillInfo={GetSkillLineInfoByID=function(id)
        if id==164 then return {rank=225,maxRank=300} end
        if id==202 then return {rank=200,maxRank=225} end
    end}
    C_SpellBook={IsSpellKnown=function(id) if id~=33388 then return id==20219 end end}
    IsPlayerSpell=function(id) return id==1230171 end
    A.State:Qualifications(s,{skills={[164]=true},ranks={[164]=true},
        spells={[1230171]=true,[33388]=true},specializations={[202]=true,[20219]=true,[20222]=true}})
    C_SkillInfo,C_SpellBook,IsPlayerSpell=info,book,player
    local function check(allowed,hidden)
        eq(A.Eligibility.Check(q,s),allowed)
        eq(A.Eligibility.OfferBlocked(q,s),hidden)
    end
    q.requiredRanks={{164,-4},{165,-4}};check(false,true)
    s.ranks[164]=3;check(true,false)
    q.requiredRanks=nil;q.requiredSpecialization=202;check(false,true)
    q.requiredSpecialization=20219;check(true,false)
    q.requiredSpecialization=nil;q.requiredSpell=-1230171;check(false,true)
    s.spells[1230171]=false;check(true,false)
    q.requiredSpell=33388;check(false,false)
    s.spells[33388]=false;check(false,true)
    s.spells[33388]=true;check(true,false)
end)
test("任务完成历史未就绪时不放行新前置",function()
    local s,q=F.State(),F.Quest(1);s.completionKnown=false
    eq(A.State.Status(s,1),"unknown");eq(A.Eligibility.Check(q,s),false)
    s.quests[1]={};eq(A.Eligibility.Check(q,s),true)
end)

test("带符号组前置区分指定交付与互斥分支替代",function()
    local q,pre,alt,s=F.Quest(3),F.Quest(1),F.Quest(2),F.State()
    pre.exclusiveTo={2};q.preQuestGroup={1};s.completed[2]=true
    local data=F.Data({[1]=pre,[2]=alt,[3]=q})
    eq(A.Eligibility.Check(q,s,data),true)
    q.preQuestGroup={-1};eq(A.Eligibility.Check(q,s,data),false)
    s.completed[1]=true;eq(A.Eligibility.Check(q,s,data),true)
end)
test("有效审计将空接取集合记为缺口并保留任务 ID",function()
    local q=F.Quest(1);q.startedBy={};q.finishedBy={};q.preQuestGroup={-2}
    local none={GetAllIds=function() return {} end,Exists=function() return false end}
    local db={contractVersion=4,Npc=none,Object=none,Item=none,
        Quest={GetAllIds=function() return {1} end,Exists=function(id) return id==1 end,
            Get=function(_,key) return q[key] end},Support={Get=function() return {private={}} end}}
    local report=A.Audit.Build({db=db,ids={1},maps={},xp={}},true)
    eq(report.total,1);eq(report.gaps["starter-location"],1)
    eq(report.gaps["missing-prerequisite"],1);eq(report.signedPrerequisiteEntries,1)
    eq(report.gaps["verified-action-chain"],nil)
    eq(report.gaps["signed-prerequisite-rule"],nil);eq(report.quests["1"].id,1)
end)
test("导航隐藏标记仍按距离推进到达",function()
    local B={state={position={map=1,x=0,y=0,node="near"}},
        settings={pins=false,arrow=true},char={},QuestAssist={Update=function() end},
        UI={SetNavigation=function() end},Replan=function() error("不应沿路重算") end}
    assert(loadfile("Navigation.lua"))("AiLeveling",B)
    B.plan={best={actions={{kind="move",node="near",position={map=1,x=0,y=0}},
        {kind="move",node="goal",position={map=1,x=1,y=0}},
        {kind="objective",node="goal",position={map=1,x=1,y=0}}}}}
    B.Navigation:SetPlan(B.plan);eq(B.Navigation.index,1)
    B.Navigation.hbd={GetZoneDistance=function() return 0 end,
        GetWorldCoordinatesFromZone=function() return 0,0,1 end,GetWorldVector=function() return 0 end}
    B.Navigation:Update();eq(B.Navigation.index,2)
    B.Navigation:Update();eq(B.Navigation.index,3)
    GetPlayerFacing=function() return 0 end
    B.Navigation:Update();eq(B.Navigation.index,3)
end)
local function eventFrames(scripts,events)
    local frames={}
    return function()
        local f={scripts=#frames==0 and scripts or {},units={}}
        function f:RegisterEvent(name) events[name]=true end
        function f:RegisterUnitEvent(name,...) self.units[name]={...} end
        function f:SetScript(name,fn) self.scripts[name]=fn end
        frames[#frames+1]=f
        return f
    end,frames
end
test("原生难度变化事件已注册并触发状态重建",function()
    local create,slash,addons=CreateFrame,SlashCmdList,C_AddOns
    C_AddOns={GetAddOnMetadata=function(name,key) eq(name,"AiLeveling");eq(key,"Version");return "test-installed-version" end}
    local scripts,events,C={},{},{}
    local frames
    CreateFrame,frames=eventFrames(scripts,events)
    SlashCmdList={}
    assert(loadfile("Core.lua"))("AiLeveling",C)
    eq(C.version,"test-installed-version")
    C.Initialize=function() C.ready=true end
    C.Instances={Request=function() end}
    scripts.OnEvent(nil,"ADDON_LOADED","AiLeveling")
    eq(events.UNIT_SPELLCAST_SUCCEEDED,nil)
    eq(table.concat(frames[1].units.UNIT_SPELLCAST_SUCCEEDED,","),"player")
    eq(table.concat(frames[2].units.UNIT_SPELLCAST_SUCCEEDED,","),"party1,party2,party3,party4")
    eq(events.PLAYER_DIFFICULTY_CHANGED,true)
    eq(events.GOSSIP_SHOW,true);eq(events.QUEST_DETAIL,true)
    local refreshes=0;C.RequestRefresh=function() refreshes=refreshes+1 end
    scripts.OnEvent(nil,"PLAYER_DIFFICULTY_CHANGED")
    eq(refreshes,1);eq(events.QUEST_DATA_LOAD_RESULT,true)
    C.state={quests={[42]={}}}
    scripts.OnEvent(nil,"QUEST_DATA_LOAD_RESULT",42,true);eq(refreshes,2)
    scripts.OnEvent(nil,"QUEST_DATA_LOAD_RESULT",42,false);eq(refreshes,2)
    scripts.OnEvent(nil,"QUEST_DATA_LOAD_RESULT",43,true);eq(refreshes,2)
    C.state.quests[42]=nil
    scripts.OnEvent(nil,"QUEST_DATA_LOAD_RESULT",42,true);eq(refreshes,2)
    local offerEvent
    C.State={QuestOffersEvent=function(_,event) offerEvent=event end}
    scripts.OnEvent(nil,"GOSSIP_SHOW");eq(offerEvent,"GOSSIP_SHOW");eq(refreshes,3)
    eq(events.QUEST_GREETING,true)
    eq(events.QUEST_WATCH_UPDATE,true);scripts.OnEvent(nil,"QUEST_WATCH_UPDATE",42);eq(refreshes,4)
    eq(events.ENCOUNTER_START,true);eq(events.ENCOUNTER_END,true)
    local received
    C.Dungeon={EncounterEvent=function(_,...) received={...} end}
    scripts.OnEvent(nil,"ENCOUNTER_END",2732,"首领",1,5,1)
    eq(received[1],"ENCOUNTER_END");eq(received[2],2732);eq(received[6],1)
    CreateFrame,SlashCmdList,C_AddOns=create,slash,addons
end)
test("本轮装备提示更新合并刷新请求且由实际内容决定重算",function()
    local create,slash,tooltip,spell=CreateFrame,SlashCmdList,C_TooltipInfo,C_Spell
    local scripts,events,C={},{},{}
    local frames
    CreateFrame,frames=eventFrames(scripts,events)
    SlashCmdList={};C_TooltipInfo={GetHyperlink=function() end};C_Spell={GetSpellDescription=function() end}
    assert(loadfile("Core.lua"))("AiLeveling",C)
    C.Initialize=function() C.ready=true end;C.Instances={Request=function() end}
    C.Items={tooltipData={[55]=true},spellData={[15600]=true}};C.State={fingerprint="before"}
    scripts.OnEvent(nil,"ADDON_LOADED","AiLeveling");eq(events.TOOLTIP_DATA_UPDATE,true)
    local refreshes=0;C.RequestRefresh=function() refreshes=refreshes+1 end
    scripts.OnEvent(nil,"TOOLTIP_DATA_UPDATE",99);eq(refreshes,0);eq(C.State.fingerprint,"before")
    scripts.OnEvent(nil,"TOOLTIP_DATA_UPDATE");eq(refreshes,0)
    scripts.OnEvent(nil,"TOOLTIP_DATA_UPDATE",55);eq(refreshes,1);eq(C.State.fingerprint,"before")
    scripts.OnEvent(nil,"TOOLTIP_DATA_UPDATE",55);eq(refreshes,1)
    eq(events.SPELL_TEXT_UPDATE,true)
    scripts.OnEvent(nil,"SPELL_TEXT_UPDATE",42);eq(refreshes,1)
    scripts.OnEvent(nil,"SPELL_TEXT_UPDATE",15600);eq(refreshes,2);eq(C.Items.spellData[15600],nil)
    scripts.OnEvent(nil,"SPELL_TEXT_UPDATE",15600);eq(refreshes,2)
    C.requestedItems[101]=true
    scripts.OnEvent(nil,"GET_ITEM_INFO_RECEIVED",100,true);eq(refreshes,2)
    scripts.OnEvent(nil,"GET_ITEM_INFO_RECEIVED",101,true);eq(refreshes,3);eq(C.requestedItems[101],nil)
    scripts.OnEvent(nil,"GET_ITEM_INFO_RECEIVED",101,true);eq(refreshes,3)
    local cooldowns=0
    C.QuestAssist={Cooldowns=function() cooldowns=cooldowns+1 end}
    C.state={bags={}}
    scripts.OnEvent(nil,"BAG_UPDATE_COOLDOWN");eq(cooldowns,1);eq(refreshes,3)
    local container=C_Container
    C.state.bags[6948]=1;C.state.hearthReady=GetTime()+60
    C_Container={GetItemCooldown=function() return GetTime(),60,1 end}
    scripts.OnEvent(nil,"BAG_UPDATE_COOLDOWN");eq(refreshes,3)
    C_Container.GetItemCooldown=function() return GetTime(),120,1 end
    scripts.OnEvent(nil,"BAG_UPDATE_COOLDOWN");eq(refreshes,4)
    C_Container=container
    C_Spell=nil;events.SPELL_TEXT_UPDATE=nil
    C_TooltipInfo=nil;events.TOOLTIP_DATA_UPDATE=nil
    scripts.OnEvent(nil,"ADDON_LOADED","AiLeveling");eq(events.TOOLTIP_DATA_UPDATE,nil)
    eq(events.SPELL_TEXT_UPDATE,nil)
    CreateFrame,SlashCmdList,C_TooltipInfo,C_Spell=create,slash,tooltip,spell
end)
test("Forever 接任务事件与规划期间沿路移动保留有效结果",function()
    local scripts, C = {}, {}
    CreateFrame=function() return {RegisterEvent=function() end,SetScript=function(_,k,v) scripts[k]=v end} end
    SlashCmdList={}
    assert(loadfile("Core.lua"))("AiLeveling",C)
    C.State={confirmed={[42]=true}}
    scripts.OnEvent(nil,"QUEST_ACCEPTED",42)
    eq(C.State.confirmed[42],nil)
    C.ready=true;C.state={revision=1,position={map=1,node="start"}};C.char={}
    C.Queue=function(_,_,fn) fn() end
    C.Navigation={SetPlan=function() end}
    C.Planner={Build=function()
        C.state={revision=1,position={map=1,node="near"}}
        return {best={id=1},alternatives={}}
    end,Choose=function(_,fresh) return fresh end}
    C:Replan();eq(C.plan.best.id,1)
    local pending
    C.settings={minutes=60}
    C.Queue=function(_,_,fn) pending=fn end
    C.Planner.Build=function(_,_,options)
        eq(options.minutes,60)
        return {best={id=1},alternatives={}}
    end
    C:Replan();C.settings.minutes=5;pending();eq(C.plan.best.id,1)
    -- Leaving a selected activity on the same map supersedes its unfinished plan.
    C.state.routeFocus="dungeon";local previous=C.plan
    C.Planner.Build=function(snapshot)
        if snapshot.routeFocus then C.state.routeFocus=nil;return {fallback={kind="dungeonEnter"}} end
        return {fallback={kind="accept",questId=42}}
    end
    C:Replan();pending();eq(C.plan,previous);pending();eq(C.plan.fallback.questId,42)
    dofile("tests/assist.lua")(test,eq,F,A,C)
end)
dofile("tests/dungeon.lua")(test,eq,F,plan)
local setupUI,widget,setupMap=dofile("tests/ui_fixture.lua")(eq,F,A)
dofile("tests/dungeon_batch.lua")(test,eq,F,plan,setupMap)
dofile("tests/gear_transport.lua")(test,eq,F,A,plan)
dofile("tests/reward_gear.lua")(test,eq,F,A,plan)
dofile("tests/item_sets.lua")(test,eq,F,A,plan)
dofile("tests/item_effects.lua")(test,eq,F,A,plan)
dofile("tests/weapon_skills.lua")(test,eq,F,A,plan)
dofile("tests/instances.lua")(test,eq,F)
dofile("tests/supplies.lua")(test,eq,F,A,plan)
dofile("tests/flight.lua")(test,eq,F,A,widget)
dofile("tests/selection.lua")(test,eq,F,A,plan)
dofile("tests/chains.lua")(test,eq,F,A,plan)
dofile("tests/settings.lua")(test,eq,F,A,plan,setupUI,widget,setupMap)
dofile("tests/routes.lua")(test,eq,F,A,setupMap)
dofile("tests/tasks.lua")(test,eq,F,A,plan)
dofile("tests/cross_zone.lua")(test,eq,F,A,plan)
dofile("tests/movement.lua")(test,eq,F,A,plan)
dofile("tests/task_guide.lua")(test,eq,F,A,plan)
dofile("tests/task_timing.lua")(test,eq,F,A)
dofile("tests/task_value.lua")(test,eq,F,A,plan)
dofile("tests/reference_services.lua")(test,eq,F,A,plan)
dofile("tests/merchant.lua")(test,eq,F,A,plan)
dofile("tests/party.lua")(test,eq,F)
dofile("tests/services.lua")(test,eq,F,A,plan)
dofile("tests/experience.lua")(test,eq,F,A,plan)
dofile("tests/combat_xp.lua")(test,eq,F,A)
dofile("tests/reference_flights.lua")(test,eq,F,A,plan)
dofile("tests/public_transit.lua")(test,eq,F,A,plan)
dofile("tests/pvp_tasks.lua")(test,eq,F,A,plan)
dofile("tests/hearth.lua")(test,eq,F,A)
dofile("tests/world_interact.lua")(test,eq)
dofile("tests/area_fallback.lua")(test,eq,F,A)
dofile("tests/bag_highlight.lua")(test,eq)
dofile("tests/bag_snapshot.lua")(test,eq)
dofile("tests/attunements.lua")(test,eq,F)
print(string.format("\n%d 个关键回归场景通过",passed))
