return function(test,eq,F,A)
local B={char={},settings={learn=true},Travel=A.Travel,Progression=A.Progression,Experience=A.Experience,
    Merchant=A.Merchant,RequestRefresh=function() end,
    Flights={Itinerary=function() return {{seconds=10,low=10,high=10,hearths=0}} end},
    Navigation={Distance=function(_,a,b) return a and b and a.map==b.map and math.abs(a.x-b.x) or nil end}}
for _,file in ipairs({"Planner/TaskGuide.lua","Planner/Objective.lua","Planner/CombatXP.lua","Camping.lua","Planner/TaskQueue.lua"}) do
    assert(loadfile(file))("AiLeveling",B)
end
local C=B.CombatXP
test("地点证据在本地合并、限制长度，关闭学习后不再写入",function()
    local addon={settings={learn=true},char={}}
    assert(loadfile("Planner/Observations.lua"))("AiLeveling",addon)
    local O,s=addon.Observations,F.State()
    s.clientBuild="70862"
    s.quests[1]={itemId=42,objectives={[2]={targetId=3,type="monster"}}}
    for i=1,2 do O.Add(s,"objective",1,2,3) end
    local rows=addon.char.siteObservations
    eq(#rows,1);eq(rows[1].count,2);eq(rows[1].item,42)
    O.Snapshot(s);eq(s.observedSites[1][2].entity,3)
    s.clientBuild="70863";s.observedSites=nil;O.Snapshot(s);eq(s.observedSites,nil)
    for i=1,400 do O.Add(s,"accept",i) end
    eq(#rows,384);eq(rows[1].id,17)
    addon.settings.learn=false;O.Add(s,"turnin",400);eq(rows[384].kind,"accept")
end)
local function state()
    return {level=45,xp=0,maxXP=117500,position={map=1,x=0,y=0},now=0,hearthReady=0,
        bags={},quests={},runSpeed=7,groupSize=1,group={},clientVersion="1.60.1",interface=16001,
        restedBonus=5000}
end
local function task(id,kind,mob,count)
    return {questId=id,stageIndex=1,remainingXP=600,stagesComplete=true,stages={{kind=kind,
        questId=id,position={map=1,x=0,y=0},combat=mob,need=count}}}
end
local mob={id=1,key="1:1",unit=100,seconds=10}
test("击杀经验按任务阶段兑现，共同击杀只计一次，后接任务重新计算",function()
    local s=state();s.restedBonus=600
    local result=B.TaskQueue.Evaluate({task(1,"objective",mob,8),task(2,"objective",mob,10),
        task(3,"accept"),task(3,"objective",mob,5),task(3,"turnin")},s,B.Navigation)
    eq(result.baseKillXP,1500);eq(result.restXP,600);eq(result.xp,2700)
    eq(result.steps[1].xp,1400);eq(result.steps[2].xp,200);eq(result.steps[4].xp,500)
    eq(result.forecast.xp,2700);eq(result.combatSeconds,150);eq(result.seconds,200);eq(result.restedBonus,0)
    eq(s.restedBonus,600)
end)
test("拾取点和商人不计击杀，实测掉率允许不同物品共享一批怪",function()
    local s=state()
    local data={db={Npc={Get=function(_,k) return ({name="穴居人",rank=0,minLevel=45,maxLevel=45})[k] end}}}
    local stage={kind="objective",targetKind="item",targetId=42,position={map=1,entityKind="npc",entityId=1},need=4}
    local spec=C.Describe(stage,s,data);eq(spec.unit,270);eq(spec.perItem,nil)
    stage.combat=spec
    local base,seconds,_,uncertain=C.Project({stages={stage}},s)
    eq(base,0);eq(seconds,160);eq(uncertain,seconds)
    eq(C.Describe({kind="objective",targetKind="npc",targetId=1,need=1,
        text="与穴居人交谈",position=stage.position},s,data),nil)
    s.combatHistory={[C.Context(s)..":drop:1:42"]={mean=2}}
    stage.combat=C.Describe(stage,s,data)
    local xp,_,ledger=C.Project({questId=1,stages={stage}},s);eq(xp,2160)
    xp,_,ledger=C.Project(task(2,"objective",{key="1:1",unit=270,seconds=20},5),s,ledger);eq(xp,0)
    eq(C.Project({questId=3,stages={stage}},s,ledger),2160)
    stage.position.sourceKind="vendor";eq(C.Describe(stage,s,data),nil)
    stage.position.entityKind="object";stage.position.sourceKind=nil;eq(C.Describe(stage,s,data),nil)
    stage.position.entityKind=nil
    local objects={}
    data.db.Item={Get=function(_,k) return k=="npcDrops" and {1} or k=="objectDrops" and objects end}
    eq(C.Describe(stage,s,data).perItem,2)
    objects[1]=7;eq(C.Describe(stage,s,data),nil)
end)
test("帐篷只计算可兑现的额外经验；等队免额外耗时且操作不预支经验",function()
    local s=state();s.tentPercent=20
    eq(C.CampGain(s,4000,20),0);eq(C.CampGain(s,15000,20),10000)
    eq(C.CampCap(s.maxXP,20),23500);eq(C.CampCap(s.maxXP,5),5875)
    eq(C.CampCap(B.Experience.xpToLevel[46],20),24640)
    eq(C.CampGain(s,math.huge,20),18500)
    local action={kind="objective"}
    local plan={taskQueue={xp=20000,baseKillXP=15000,seconds=500}}
    local tent={percent=20,name="探险帐篷"}
    assert(C.Reminder(s,plan,action,tent):find("10000"));eq(s.restedBonus,5000)
    eq(B.TaskGuide.RouteRate(s,500,20000,15000),30000/560)
    plan.taskQueue.seconds=60;eq(C.Reminder(s,plan,action,tent),nil)
    plan.taskQueue.baseKillXP=0;eq(C.Reminder(s,plan,action,tent),nil)
    s.restedBonus=0;plan.taskBatch={waiting=true}
    assert(C.Reminder(s,plan,{kind="dungeonWait"},tent):find("进本前"))
    s.restedBonus=24000;eq(C.Reminder(s,plan,action,tent),nil)
    s.group.raid=true;eq(C.Reminder(s,plan,action,tent),nil)
end)
test("帐篷逐只加倍，跨过储备末端只领余额，交任务不扣储备",function()
    local s=state();s.restedBonus=250
    local stages={task(1,"objective",mob,1),task(1,"turnin"),task(2,"objective",mob,2),
        task(3,"objective",mob,3),task(4,"objective",mob,4)}
    local result=B.TaskQueue.Evaluate(stages,s,B.Navigation)
    eq(result.steps[1].xp,200);eq(result.steps[2].xp,600)
    eq(result.steps[3].xp,200);eq(result.steps[4].xp,150);eq(result.steps[5].xp,100)
    eq(result.baseKillXP,400);eq(result.restXP,250);eq(result.restedBonus,0)
    s.restedBonus=100
    local exact=B.TaskQueue.Evaluate({stages[1],stages[3]},s,B.Navigation)
    eq(exact.steps[1].xp,200);eq(exact.steps[2].xp,100)
end)
test("击杀使角色提前升级，同一目标后续击杀及交付改按新等级",function()
    local s=state();s.xp=s.maxXP-400;s.restedBonus=300
    local id=9999999
    local q={id=id,questLevel=45,taskFacts={level=45,xp={{1,600},{46,300}}}}
    local facts={name="穴居人",minLevel=45,maxLevel=45,rank=0}
    local data={GetQuest=function() return q end,db={Npc={Get=function(_,k) return facts[k] end}}}
    local spec=C.Describe({kind="objective",need=3,targetKind="npc",targetId=1,position={map=1}},s,data)
    eq(spec.unit,270)
    local objective=task(id,"objective",spec,3)
    local result=B.TaskQueue.Evaluate({objective,task(id,"turnin")},s,B.Navigation,data)
    eq(result.baseKillXP,781);eq(result.restXP,300);eq(result.steps[2].xp,300)
    eq(result.forecast.level,46);eq(result.forecast.xp,981)
    s.restedBonus=0;eq(C.Project(objective,s),795)
    s.restedBonus=23500
    local across=B.TaskQueue.Evaluate({task(id,"objective",spec,1),objective},s,B.Navigation,data)
    eq(across.baseKillXP,781);eq(across.restXP,781);eq(across.restedBonus,22719)
    -- Turning a quest in first changes the level used by the very next kill.
    local afterHandIn=B.TaskQueue.Evaluate({task(id,"turnin"),task(id,"objective",spec,1)},s,B.Navigation,data)
    eq(afterHandIn.steps[1].xp,600);eq(afterHandIn.baseKillXP,255);eq(afterHandIn.restXP,255)
    -- A target that turns grey on the level-up still takes time to kill.
    facts.minLevel,facts.maxLevel=36,36;s.xp=s.maxXP-1
    spec=C.Describe({kind="objective",need=3,targetKind="npc",targetId=1,position={map=1}},s,data)
    local base,seconds=C.Project(task(id,"objective",spec,3),s)
    eq(base,math.floor(spec.unit+0.5));eq(seconds,spec.seconds*3)
end)
test("帐篷与直接开打使用同一队列，升级变灰或交付降档不会虚增收益",function()
    local s=state();s.xp=s.maxXP-150;s.restedBonus=0;s.tentPercent=20
    local raw={name="灰线测试怪",minLevel=36,maxLevel=36,rank=0}
    local quest={id=101,questLevel=45,taskFacts={level=45,xp={{1,600},{46,100}}}}
    local data={db={Npc={Get=function(_,key) return raw[key] end}},GetQuest=function() return quest end}
    s.combatHistory={[C.Context(s)..":mob:"..raw.name]={mean=100},[C.Context(s)..":pace"]={mean=40}}
    local spec=C.Describe({kind="objective",need=3,targetKind="npc",targetId=1,position=s.position},s,data)
    local objective=task(101,"objective",spec,3)
    local tent={name="探险帐篷",percent=20}
    local function check(order)
        local direct=B.TaskQueue.Evaluate(order,s,B.Navigation,data)
        local rested={};for k,v in pairs(s) do rested[k]=v end
        rested.tentPercent=nil;rested.restedBonus=C.CampCap(s.maxXP,20)
        local camp=B.TaskQueue.Evaluate(order,rested,B.Navigation,data)
        eq(direct.campGain,math.max(0,camp.xp-direct.xp))
        eq(B.TaskGuide.RouteRate(s,direct.seconds,direct.xp,direct.baseKillXP,direct.campGain),
            math.max(direct.xp/direct.seconds,camp.xp/(camp.seconds+60)))
        eq(C.Reminder(s,{taskQueue=direct},{kind="objective"},tent),nil)
        return direct,camp
    end
    local direct,camp=check({objective});eq(direct.xp,200);eq(camp.xp,200)
    local timing=B.TaskGuide.Timing(s.position,objective,s,B.Navigation,data)
    eq(B.TaskGuide.ChoiceRate(s,timing,0),200/timing.seconds)
    objective.stages[1].need=1
    direct,camp=check({objective,task(101,"turnin")});eq(direct.xp,700);eq(camp.xp,300)
    local whole={questId=101,stagesComplete=true,stages={objective.stages[1],task(101,"turnin").stages[1]}}
    timing=B.TaskGuide.Timing(s.position,whole,s,B.Navigation,data)
    eq(timing.campGain,0);eq(s.restedBonus,0)
    s.xp=0
    local queue=B.TaskQueue.Evaluate({objective},s,B.Navigation,data)
    s.maxSeconds=queue.seconds+59
    queue=B.TaskQueue.Evaluate({objective},s,B.Navigation,data)
    assert(queue.campOverBudget);eq(C.Reminder(s,{taskQueue=queue},{kind="objective"},tent),nil)
    s.level=59;s.maxXP=B.Experience.xpToLevel[59];s.xp=s.maxXP-150
    eq(C.CampDifference(s,100,200),50);eq(C.CampDifference(s,200,300),0)

end)
test("进本等队时独立目标累加，共同击杀去重，副本外步骤不纳入",function()
    local s=state();s.restedBonus=1000;s.tentPercent=20
    local a=task(1,"objective",{key="1:1",unit=100,seconds=10},10).stages[1]
    local b=task(2,"objective",{key="1:2",unit=100,seconds=10},10).stages[1]
    local outside=task(3,"objective",{key="2:3",unit=600,seconds=10},10).stages[1]
    local plan={taskBatch={journey={inside={{action=a},{action=b}},before={{action=outside}}}}}
    local function hint() return C.Reminder(s,plan,{kind="dungeonWait"},{name="探险帐篷",percent=20}) end
    assert(hint():find("1000",1,true))
    b.combat=a.combat;eq(hint(),nil)
    table.insert(plan.taskBatch.journey.inside,2,{action={kind="accept",questId=2}})
    assert(hint():find("1000",1,true));eq(s.restedBonus,1000)
    local previousData=B.Data
    B.Data={GetQuest=function(_,id) return {id=id,questLevel=45,taskFacts={level=45,xp={{1,600}}}} end}
    s.xp=s.maxXP-150;s.restedBonus=0
    a.combat={key="1:1",unit=100,seconds=40,playerLevel=45,lo=36,hi=36,size=1,rank=0}
    a.need=3
    plan.taskBatch.journey.inside={{action={kind="turnin",questId=9}},{action=a}}
    eq(hint(),nil) -- The in-instance hand-in turns the next pack grey.
    B.Data=previousData
end)
test("国服原文区分击杀、休息、小队奖励和交付，使用真实每波耗时",function()
    local globals={"COMBATLOG_XPGAIN_FIRSTPERSON","COMBATLOG_XPGAIN_EXHAUSTION1_GROUP","GetTime"}
    local saved={};for _,key in ipairs(globals) do saved[key]=_G[key] end
    COMBATLOG_XPGAIN_FIRSTPERSON="%s死亡，你获得%d点经验值。"
    COMBATLOG_XPGAIN_EXHAUSTION1_GROUP="%s死亡，你获得了%d点经验值。（%s点%s奖励，+%d组队奖励）"
    local line="穴居人死亡，你获得了120点经验值。（60点充分休息奖励，+5组队奖励）"
    local name,base,bonus=C.ReadKill(line);eq(name,"穴居人");eq(base,60);eq(bonus,60)
    eq(C.ReadKill("你获得了120点经验值。"),nil)
    local s=state();B.state=s;local now=20;GetTime=function() return now end
    C.Event("PLAYER_REGEN_DISABLED");C.Event("CHAT_MSG_COMBAT_XP_GAIN",line);C.Event("CHAT_MSG_COMBAT_XP_GAIN",line)
    now=40;C.Event("PLAYER_REGEN_ENABLED");local key=C.Context(s)
    eq(B.char.combatHistory[key..":pace"].mean,10);eq(B.char.combatHistory[key..":mob:穴居人"].mean,60)
    now=55;C.Event("PLAYER_REGEN_DISABLED");C.Event("CHAT_MSG_COMBAT_XP_GAIN",line)
    now=70;C.Event("PLAYER_REGEN_ENABLED");assert(math.abs(B.char.combatHistory[key..":pace"].mean-50/3)<0.01)
    for _,key in ipairs(globals) do _G[key]=saved[key] end
end)
test("清理旧存档的无效击杀样本与休息单位，保留有效观测",function()
    local sample={mean=3,n=2}
    local char={combatEpoch={},restXPUnits=3,combatHistory={good=sample,bad={mean=math.huge,n=1}}}
    C.NormalizeHistory(char)
    eq(char.restXPUnits,nil);eq(char.combatEpoch,nil);eq(char.combatHistory.bad,nil);eq(char.combatHistory.good,sample)
    char.combatEpoch="70862:45";char.restXPUnits=1;C.NormalizeHistory(char)
    eq(char.combatEpoch,"70862:45");eq(char.restXPUnits,1)
end)
test("重开同一尸体并连续拾取两具尸体，分批到账仍按来源数量学习",function()
    local oldSources,oldNum,oldLink=GetLootSourceInfo,GetNumLootItems,GetLootSlotLink
    local s=state();B.state=s
    local stage={kind="objective",questId=7,objectiveIndex=1,combat={id=1,name="鱼人",drop=42}}
    B.plan={fallback=stage,taskOrder={{questId=7,stages={stage}}}}
    C.AfterSnapshot(s);C.drop.kills=6
    local guid="Creature-0-1-2-3-1-001"
    GetNumLootItems=function() return 1 end
    GetLootSlotLink=function() return "item:42" end
    GetLootSourceInfo=function() return guid,1 end
    C.Event("LOOT_OPENED");C.Event("LOOT_OPENED");eq(C.drop.looted,1)
    guid="Creature-0-1-2-3-1-002";C.Event("LOOT_OPENED");eq(C.drop.looted,2)
    s.bags[42]=1;C.AfterSnapshot(s);eq(C.drop.looted,1)
    C.Event("LOOT_OPENED");eq(C.drop.looted,1)
    s.bags[42]=2;C.AfterSnapshot(s)
    eq(B.char.combatHistory[C.drop.key].n,2);eq(B.char.combatHistory[C.drop.key].mean,3)
    B.plan=nil;C.AfterSnapshot(s)
    GetLootSourceInfo,GetNumLootItems,GetLootSlotLink=oldSources,oldNum,oldLink
end)
test("副本入口、原地清怪与手动路线各自保留边界",function()
    local s=state();s.restedBonus=0
    local action={kind="dungeonEnter",position={map=1,x=20}}
    local plan={fallback=action,taskQueue={xpKnown=true,xp=600,seconds=120,baseKillXP=0}}
    local tent={percent=5,peer="队友"}
    assert(C.Reminder(s,plan,action,tent):find("请队友"));action.position.x=150;eq(C.Reminder(s,plan,action,tent),nil)
    plan.fallback={kind="objective"}
    local site={pulls=3,start=0,last=120,base=2400,key=C.Context(s),point=s.position}
    assert(C.Grind(s,plan,site,125):find("1200"));s.locked=1;eq(C.Grind(s,plan,site,125),nil)
    s.locked=nil;eq(C.Grind(s,plan,site,350),nil)
    s.combatHistory={[C.Context(s,70)..":visit"]={xp=6000,seconds=900,n=1}}
    eq(C.Run(s,70).xp,6000);eq(C.Run(s,71),nil)
end)
test("客户端休息条变化校准奖励，帐篷物品、专业、冷却与近期营地限制提醒",function()
    local globals={"GetTime","GetXPExhaustion","PlayerHasToy","C_Container","C_UnitAuras","InCombatLockdown","UnitLevel"}
    local saved={};for _,key in ipairs(globals) do saved[key]=_G[key] end
    local now,raw,toy,cd,buff=1000,900,false,0,nil
    UnitLevel=function() return 45 end
    GetTime=function() return now end
    GetXPExhaustion=function() return raw end
    PlayerHasToy=function(id) return id==288185 and toy end
    InCombatLockdown=function() return false end
    C_Container={GetItemCooldown=function() return 0,cd,1 end}
    C_UnitAuras={GetPlayerAuraBySpellID=function(id) return id==buff and {} or nil end}
    local s=state();s.bags[279978]=1;s.skills={[165]=19};B.state=s;B.plan=nil
    C.placed=nil;eq(C.OwnTent(s),nil);s.skills[165]=20;eq(C.OwnTent(s),5)
    toy=true;eq(C.OwnTent(s),20);cd=2000;eq(C.OwnTent(s),nil)
    buff=1229487;eq(C.Tent(s).percent,5);cd=0;buff=1229451;eq(C.Tent(s),nil)
    buff=nil;C.lastRaw=1000;C.pendingBonus=100;C.settleAt=now
    C.Tick();eq(B.char.restXPUnits,1)
    raw=700;C.pendingBonus=100;C.settleAt=now;C.Tick();eq(B.char.restXPUnits,2)
    raw=0;C.lastRaw=60;C.pendingBonus=60;C.settleAt=now;C.Tick();eq(B.char.restXPUnits,1)
    buff=1229451;C.placed={percent=20,expires=now+60}
    raw=47000;C.lastRaw=0;C.settleAt=now;C.Tick();eq(B.char.restXPUnits,2)
    C.Snapshot(s);eq(s.restedBonus,23500)
    raw=23500;C.lastRaw=0;C.settleAt=now;C.Tick();eq(B.char.restXPUnits,1)
    C.Snapshot(s);eq(s.restedBonus,23500)
    C.placed=nil
    local oldResting,oldRefresh=IsResting,B.RequestRefresh
    local resting,requests=true,0
    IsResting=function() return resting end
    B.RequestRefresh=function() requests=requests+1 end
    buff=nil;toy=false;s.bags={};C.lastPercent=nil;raw=100;C.Snapshot(s)
    local function tickRest(value)
        raw=value;C.Event("UPDATE_EXHAUSTION");now=now+1;C.Tick()
    end
    for i=1,20 do tickRest(100+i) end
    eq(requests,0)
    raw=C.CampCap(s.maxXP,5);tickRest(raw);assert(requests>0);C.Snapshot(s);eq(s.restedBonus,raw)
    requests=0
    for i=1,20 do tickRest(raw+1) end
    eq(requests,0)
    tickRest(C.CampCap(s.maxXP,20));assert(requests>0);C.Snapshot(s)
    requests=0;tickRest(raw+9);eq(requests,0)
    resting=false;now=now+3;C.Tick();assert(requests>0);C.Snapshot(s);eq(s.restedBonus,raw)
    requests=0;tickRest(raw-1);assert(requests>0)
    IsResting,B.RequestRefresh=oldResting,oldRefresh
    for _,key in ipairs(globals) do _G[key]=saved[key] end
end)
end
