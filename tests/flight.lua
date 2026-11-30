return function(test,eq,F,A,widget)
local globals={"UnitOnTaxi","GetTime","GetPlayerFacing","UnitIsDeadOrGhost","UnitIsAFK","IsPlayerMoving","UnitAffectingCombat","CreateFrame","SlashCmdList","debugprofilestop","C_SpellBook",
    "TakeTaxiNode","hooksecurefunc","C_TaxiMap","GetTaxiMapID","WaypointUIAPI"}
local saved={}
for _,key in ipairs(globals) do saved[key]=_G[key] end
local now,flying=0,false
UnitOnTaxi=function(unit) eq(unit,"player");return flying end
GetTime=function() return now end
GetPlayerFacing=function() return 0 end
UnitIsDeadOrGhost=function() return false end
UnitIsAFK=function() return false end
IsPlayerMoving=function() return true end
UnitAffectingCombat=function() return false end
local function position(x,map,node) return {map=map or 1,x=x,y=0,node=node} end
local function fixture(actions)
    now,flying=0,false
    local B={Travel=A.Travel,settings={learn=true,pins=false},char={samples={}},jobs={},
        state={position=position(0,1,"a"),quests={},completed={},onTaxi=false},wakes=0,refreshes=0,replans=0,messages=0}
    B.RequestRefresh=function(self) self.wakes=self.wakes+1 end
    B.Replan=function(self) self.replans=self.replans+1 end
    B.Message=function(self) self.messages=self.messages+1 end
    B.QuestAssist={Update=function() end}
    assert(loadfile("UI/Main.lua"))("AiLeveling",B)
    B.UI.ClassColor=function() return 1,1,1 end
    B.UI.SetNavigation=function(_,distance) B.distance=distance end
    B.State={Observe=A.State.Observe,Refresh=function(_,force)
        eq(force,true);B.refreshes=B.refreshes+1;B.state.onTaxi=flying
    end}
    assert(loadfile("Transport.lua"))("AiLeveling",B)
    assert(loadfile("Navigation.lua"))("AiLeveling",B)
    B.plan={best={actions=actions or {{kind="transit",mode="flight",title="飞往乙地",
        position=position(1),departure=position(0),departureRadius=20,arrival=12,travelSeconds=10,timeSampleKey="flighttime:test:1:2"}}}}
    B.Navigation:SetPlan(B.plan)
    B.Navigation.hbd={GetZoneDistance=function(_,m,x,y,tm,tx,ty)
        if m==tm then return math.abs(x-tx)*1000 end
    end,GetWorldCoordinatesFromZone=function(_,x,y,m) return x,y,m end,GetWorldVector=function() return 0 end}
    B.Transport:Update()
    return B
end
local function step(B,time,onTaxi,pos)
    now,flying=time,onTaxi
    B.state.position=pos
    B.Transport:Update()
    B.Navigation:Update()
end
local function start(B)
    step(B,1,true,position(0.1,1,"a"))
end
local function finish(B,pos)
    for t=2,10 do step(B,t,true,position(1,1,"b")) end
    step(B,11,false,pos or position(1,1,"b"))
end

test("实景导航地点和距离交给可见的 WaypointUI，文字消失后恢复 Daylight 距离",function()
    local B=fixture({})
    local marker,waypoint,pinpoint=DaylightUIQuestMarker,WUIWaypointFrame,WUIPinpointFrame
    local distance=widget()
    DaylightUIQuestMarker={dist=distance,IsVisible=function() return true end}
    local function caption(text)
        return {text=text,shown=true,alpha=1,IsVisible=function(self) return self.shown end,
            GetEffectiveAlpha=function(self) return self.alpha end,GetText=function(self) return self.text end}
    end
    local name,yards,near=caption("西部荒野"),caption("437 yds"),caption("")
    WUIWaypointFrame={Footer={InfoText=name,DistanceText=yards}}
    WUIPinpointFrame={Foreground={Content=near}}
    local function refresh(shown) B.Navigation:Update();eq(distance:IsShown(),shown) end
    refresh(false);refresh(false)
    yards.shown=false;refresh(false)
    name.alpha=0;refresh(true)
    near.text="与任务发布者交谈";refresh(false)
    WUIPinpointFrame=nil;refresh(true)
    distance:Hide();yards.shown=true;refresh(false);WUIWaypointFrame=nil;refresh(false)
    DaylightUIQuestMarker,WUIWaypointFrame,WUIPinpointFrame=marker,waypoint,pinpoint
end)
test("实景菱形和光点在死亡及副本外路点时收起，寻尸和本地目标按当前设置恢复",function()
    local B=fixture({})
    local oldMarker,oldUI,oldTrack,oldEnum,oldMap,oldLog,oldGhost,oldNav=DaylightUIQuestMarker,DaylightUI,C_SuperTrack,Enum,C_Map,C_QuestLog,UnitIsGhost,C_Navigation
    local marker,trail=widget(),widget()
    local targetMap,kind,ghost,enabled,restores=1,0,false,true,0
    local types={Quest=0,UserWaypoint=1,Corpse=2}
    Enum={SuperTrackingType=types}
    C_SuperTrack={GetHighestPrioritySuperTrackingType=function() return kind end,GetSuperTrackedQuestID=function() return 42 end}
    C_QuestLog={GetNextWaypoint=function(id) eq(id,42);return targetMap,.2,.3 end}
    C_Map={GetUserWaypoint=function() return {uiMapID=targetMap} end}
    local projected=true
    C_Navigation={HasValidScreenPosition=function() return projected end}
    UnitIsGhost=function() return ghost end
    local nav={Trail=function() return trail end,Refresh=function()
        restores=restores+1;marker:SetShown(enabled);trail:SetShown(enabled)
    end}
    DaylightUI={GetModule=function(_,name) eq(name,"Quests");return {ns={Nav=nav}} end}
    DaylightUIQuestMarker=marker
    marker.dist=widget();marker.dist:SetText("8818码")
    marker.IsVisible=marker.IsShown
    marker.dist.IsVisible=function() return marker:IsShown() end
    marker.dist.GetEffectiveAlpha=function() return 1 end
    local function check(shown,count)
        B.Navigation:Update();eq(marker:IsShown(),shown);eq(trail:IsShown(),shown);eq(restores,count)
    end
    B.state.inInstance,B.state.instanceId=true,1
    check(true,0);assert(B.Navigation:WorldMarkerStatus():find("DaylightUI 8818码",1,true))
    targetMap=2;check(false,0);check(false,0)
    assert(B.Navigation:WorldMarkerStatus():find("已收起",1,true))
    kind=types.UserWaypoint;nav.Refresh();check(false,1)
    targetMap=1;check(true,2)
    B.state.dead=true;kind=types.Corpse;check(false,2)
    ghost=true;kind=types.Quest;check(false,2)
    kind=types.Corpse;check(true,3)
    B.state.dead,ghost=false,false
    kind,targetMap=types.Quest,nil
    projected=false;check(false,3)
    projected=true;check(true,4)
    kind,targetMap=types.UserWaypoint,2;check(false,4)
    enabled=false;B.state.inInstance=false;check(false,5);check(false,5)
    DaylightUIQuestMarker,DaylightUI,C_SuperTrack,Enum,C_Map,C_QuestLog,UnitIsGhost,C_Navigation=oldMarker,oldUI,oldTrack,oldEnum,oldMap,oldLog,oldGhost,oldNav
end)
test("要塞内站定时隐藏轮换的飞行测距点，保留玩家的正常导航",function()
    local B=fixture({})
    local oldDF,oldEnum,oldTrack,oldUI,oldMarker=DF_NS,Enum,C_SuperTrack,DaylightUI,DaylightUIQuestMarker
    local running,kind,pinType,id=true,6,2,13
    Enum={SuperTrackingType={MapPin=6,Quest=0},SuperTrackingMapPinType={TaxiNode=2}}
    DF_NS={PathLocator={IsRunning=function() return running end},
        PathAnchors={maps={[3039]={13,10,11}},fallback={559}}}
    C_SuperTrack={GetHighestPrioritySuperTrackingType=function() return kind end,
        GetSuperTrackedMapPin=function() return pinType,id end}
    local marker,trail=widget(),widget()
    DaylightUIQuestMarker=marker
    local nav={Trail=function() return trail end,Refresh=function() marker:Show();trail:Show() end}
    DaylightUI={GetModule=function() return {ns={Nav=nav}} end}
    B.state.inInstance,B.state.instanceId,B.state.dead=true,3039,false
    local function check(visible)
        B.Navigation:Update();eq(marker:IsShown(),visible);eq(trail:IsShown(),visible)
    end
    check(false)
    id=10;check(false);assert(B.Navigation:WorldMarkerStatus():find("测距点 #10",1,true))
    id=999;check(true) -- a real taxi pin outside the locator's pool
    id=11;pinType=3;check(true) -- another kind of map pin with the same ID
    pinType=2;kind=0;check(true) -- a real quest outranks the background measurement
    kind=6;running=false;check(true)
    running=true;B.state.instanceId=100;check(true)
    id=559;check(false) -- a dungeon using the locator's fallback anchors
    B.state.inInstance=false;check(true)
    DF_NS,Enum,C_SuperTrack,DaylightUI,DaylightUIQuestMarker=oldDF,oldEnum,oldTrack,oldUI,oldMarker
end)
test("西部前线光柱使用对应路点的高度且不覆盖玩家标记",function()
    local B=fixture()
    local oldAPI,oldMap,oldPoint,oldCombat=WaypointUIAPI,C_Map,UiMapPoint,InCombatLockdown
    InCombatLockdown=function() return false end
    local stop={map=2548,x=.3071,y=.4906,z=165.76}
    local bend={map=2548,x=.41,y=.64,z=92}
    local action={kind="turnin",questId=94886,position=stop}
    assert(loadfile("Planner/ShortestPath.lua"))("AiLeveling",B)
    local route=B.ShortestPath
    local reads,writes,renames=0,{},0
    route.owned,route.goal,route.title=true,action,"西部前线"
    route.api={CurrentStop=function() return 1 end,Guidance=function()
        reads=reads+1;return {owner="AiLeveling",point=bend}
    end}
    local nav={flags="ShortestPathForever",mapID=2548,x=stop.x,y=stop.y}
    local pin={uiMapID=2548,position={x=stop.x,y=stop.y}}
    C_Map={GetUserWaypoint=function() return pin end,SetUserWaypoint=function(p) writes[#writes+1]=p end}
    UiMapPoint={CreateFromCoordinates=function(map,x,y,z) return {uiMapID=map,position={x=x,y=y},z=z} end}
    WaypointUIAPI={Navigation={GetUserNavigation=function() return nav end,IsUserNavigationTracked=function() return true end,
        NewUserNavigation=function(options)
            eq(options.syncNativeWaypoint,false);eq(options.suppressAudio,true);eq(options.flags,nav.flags)
            eq(options.x,nav.x*100);eq(options.y,nav.y*100)
            renames=renames+1;nav.name=options.name
        end,ClearUserNavigation=function() error("cleared pin") end}}
    local function sync() B.Navigation:SyncWaypointUI() end
    sync();sync();eq(#writes,1);eq(writes[1].z,165.76);eq(reads,0);eq(nav.name,"西部前线");eq(renames,1)
    nav.name="中途路点"
    nav.x,nav.y=bend.x,bend.y;sync();eq(#writes,1) -- SPF published the bend before the client moved its pin.
    pin.position.x,pin.position.y=bend.x,bend.y;sync();sync()
    eq(#writes,2);eq(writes[2].z,92);eq(reads,1)
    nav.flags="manual";sync();eq(#writes,2)
    nav.flags="ShortestPathForever";route.api.CurrentStop=function() end;sync();eq(#writes,2)
    nav.x,nav.y=stop.x,stop.y;sync();eq(nav.name,"中途路点");eq(renames,1)
    WaypointUIAPI,C_Map,UiMapPoint,InCombatLockdown=oldAPI,oldMap,oldPoint,oldCombat
end)
test("飞行前导航出发点且飞越终点不算落地",function()
    local B=fixture()
    B.Navigation:Update();eq(B.distance,0);eq(B.Navigation.index,1)
    local pinX
    B.settings.pins=true
    CreateFrame=widget
    B.Navigation.hbdPins={RemoveAllWorldMapIcons=function() pinX=nil end,RemoveAllMinimapIcons=function() end,
        AddWorldMapIconMap=function(_,owner,pin,map,x) pinX=x end,AddMinimapIconMap=function() end}
    B.Navigation:RefreshPins();eq(pinX,0)
    B.jobs.plan=coroutine.create(function() error("空中不应继续规划") end)
    start(B);eq(B.jobs.plan,nil);eq(B.Navigation:Current().kind,"flight")
    assert(B.Navigation:Current().text:find("已飞行 0:00",1,true))
    eq(pinX,nil)
    step(B,2,true,position(1,1,"b"));eq(B.Navigation.index,1);eq(B.replans,0);eq(B.distance,nil)
    eq(#A.QuestAssist.Desired(B.Navigation:Current(),B.state,true,{Get=function() error("飞行门控不应查询任务物品") end}),0)
    B=fixture()
    B.Navigation.manual={actions=B.Navigation.actions,index=1}
    start(B);eq(B.Navigation:Current().kind,"flight");finish(B)
    eq(B.Navigation.manual.index,2);eq(B.Navigation.index,1)
    B=fixture({{kind="objective",questId=1,position=position(1)}})
    B.plan.unverified=true;B.Navigation:SetPlan(B.plan)
    for i=1,4 do step(B,i*6,false,position(i/10)) end
    eq(B.replans,0)
end)
test("确认落地只结算对应航线且按真实状态刷新",function()
    local B=fixture();start(B);finish(B)
    eq(B.Navigation.index,2);eq(B.refreshes,1);eq(B.Transport.flight,nil)
    local sample=B.char.samples["flighttime:test:1:2"]
    eq(sample.n,1);eq(sample.mean,10);eq(sample.unit,"seconds");eq(B.char.samples.move,nil)
    B.Transport:Update();eq(B.refreshes,1);eq(sample.n,1)
    local hooks,selected=0,nil
    hooksecurefunc=function(name,callback) eq(name,"TakeTaxiNode");hooks=hooks+1;selected=callback end
    TakeTaxiNode=function(slot) selected(slot) end
    GetTaxiMapID=function() return 1 end
    C_TaxiMap={GetAllTaxiNodes=function() return {{nodeID=1,state=0,slotIndex=1},
        {nodeID=2,state=1,slotIndex=2,name="乙地"},{nodeID=3,state=1,slotIndex=3,name="丙地"}} end}
    local function native()
        local C=fixture();local s=C.state
        s.clientVersion,s.clientBuild,s.interface,s.faction="1.60.1","70862",16001,"Alliance"
        C.FlightData={version="timer",clientVersion="1.60.1",build="70862",interface=16001,durations={Alliance={["1:2"]=10,["1:3"]=20}}}
        assert(loadfile("Planner/Flights.lua"))("AiLeveling",C)
        local action=C.plan.best.actions[1];action.fromTaxi,action.toTaxi,action.travelSeconds=1,2,30
        C.Transport:CaptureTaxi();C.Transport:CaptureTaxi()
        return C
    end
    B=native();eq(hooks,1);TakeTaxiNode(2);TakeTaxiNode(99);eq(B.Transport.taxiRequest,nil)
    TakeTaxiNode(2);eq(B.Transport.flight,nil)
    start(B);local gate=B.Navigation:Current();assert(gate.title:find("乙地",1,true))
    assert(gate.text:find("预计剩余 0:10",1,true));eq(B.Navigation.index,1)
    B.dirty=false;step(B,2,true,position(0.5));eq(B.dirty,true)
    assert(B.Navigation:Current().text:find("预计剩余 0:09",1,true))
    B.dirty=false;step(B,2.2,true,position(0.5));eq(B.dirty,false)
    for t=3,11 do step(B,t,true,position(1)) end
    assert(not B.Navigation:Current().text:find("预计剩余",1,true));eq(B.Navigation.index,1)
    step(B,12,false,position(1,1,"b"));eq(B.Transport:FlightGate(),nil);eq(B.Navigation.index,2)
    B=native();TakeTaxiNode(3);start(B);eq(B.Transport.flight.action,nil)
    gate=B.Navigation:Current();assert(gate.title:find("丙地",1,true));assert(gate.text:find("预计剩余 0:20",1,true))
    step(B,2,false,position(0.8));eq(B.Navigation.index,1);eq(B.refreshes,1);eq(next(B.char.samples),nil)
    B=native();B.Transport.wasFlying,B.Transport.lastFlightTick=nil,nil
    start(B);gate=B.Navigation:Current();assert(not gate.text:find("已飞行",1,true));assert(not gate.text:find("预计剩余",1,true))
end)
test("无参考航线也仅在有效完整起降后记录独立绝对耗时",function()
    local B=fixture();local action=B.plan.best.actions[1]
    action.referenceSeconds=nil;action.timeSampleKey="flighttime:test:1:2"
    action.fromTaxi,action.toTaxi=1,2
    start(B);finish(B)
    local sample=B.char.samples[action.timeSampleKey]
    eq(sample.n,1);eq(sample.mean,10);eq(sample.unit,"seconds");eq(B.char.samples["flight:v1:f"],nil)
    eq(B.Transport.landings["1:2"].x,1);B.state.position.x=0.8;eq(B.Transport.landings["1:2"].x,1)
    B.Transport:Update();eq(sample.n,1)
    B=fixture();action=B.plan.best.actions[1];action.timeSampleKey="flighttime:test:1:2"
    start(B);finish(B,position(0.5,1,"other"));eq(B.char.samples[action.timeSampleKey],nil)
    for _,invalidate in ipairs({function(b) b.char.paused=true end,function(b) b.settings.learn=false end,
        function(b) b.Navigation.manual=position(0.5) end,function(b) b.Transport:World() end}) do
        B=fixture();action=B.plan.best.actions[1];action.timeSampleKey="flighttime:test:1:2"
        start(B);invalidate(B);finish(B);eq(B.char.samples[action.timeSampleKey],nil)
    end
    B=fixture();action=B.plan.best.actions[1];action.timeSampleKey="flighttime:test:1:2"
    for i=1,128 do B.char.samples["flighttime:old:1:"..i]={n=3,mean=1,m2=0,unit="seconds"} end
    start(B);finish(B)
    local count=0;for k in pairs(B.char.samples) do if k:sub(1,11)=="flighttime:" then count=count+1 end end
    eq(count,128);eq(B.char.samples[action.timeSampleKey].n,1)
end)
test("起飞时按最新原生停靠冻结采样键且不中途改写路线身份",function()
    local B=fixture();local action=B.plan.best.actions[1]
    B.FlightData={version="test"};assert(loadfile("Planner/Flights.lua"))("AiLeveling",B)
    B.state.faction="Horde";
    C_SpellBook={IsSpellKnown=function() return false end};B.Transport:SyncFlightSpeed(B.state);action.fromTaxi,action.toTaxi=1,2;action.referenceFlight=true
    action.referenceSeconds,action.sampleKind=nil,nil
    action.timeSampleKey=B.Flights.TimeKey(1,2,"Horde","1:2",1)
    B.Transport.hops={["1:2"]="1:3:2"};start(B)
    B.Transport.hops["1:2"]="1:4:2";finish(B)
    local key=B.Flights.TimeKey(1,2,"Horde","1:3:2",1)
    eq(B.char.samples[key].mean,10);eq(B.char.samples[key].n,1)
    eq(B.char.samples[action.timeSampleKey],nil)
    eq(B.char.samples[B.Flights.TimeKey(1,2,"Horde","1:4:2",1)],nil)
    C_SpellBook=saved.C_SpellBook
end)
test("起降样本按实际加速隔离且途中变化或未知不写入",function()
    for _,mode in ipairs({"base","fast","changed","unknown"}) do
        local B=fixture();local action=B.plan.best.actions[1]
        local learned=mode=="fast"
        B.FlightData={version="test"};assert(loadfile("Planner/Flights.lua"))("AiLeveling",B)
        C_SpellBook={IsSpellKnown=function() if mode~="unknown" then return learned end end}
        B.state.faction="Horde";action.fromTaxi,action.toTaxi=1,2;action.referenceFlight=true
        action.referenceSeconds,action.sampleKind=nil,nil
        B.Transport:SyncFlightSpeed(B.state);B.Transport.hops={["1:2"]="1:2"}
        start(B)
        if mode=="changed" then learned=true end
        finish(B)
        eq(B.Navigation.index,2);eq(B.refreshes,1)
        if mode=="changed" or mode=="unknown" then eq(next(B.char.samples),nil)
        else
            local speed=learned and 1.2 or 1
            eq(B.char.samples[B.Flights.TimeKey(1,2,"Horde","1:2",speed)].mean,10)
            eq(B.char.samples[B.Flights.TimeKey(1,2,"Horde","1:2",learned and 1 or 1.2)],nil)
        end
    end
    C_SpellBook=saved.C_SpellBook
end)
test("飞行落点使用大陆投影时按同世界距离确认且距离未知不结算",function()
    local B=fixture();local action=B.plan.best.actions[1]
    action.position=position(0.4,9);action.arrival=25
    action.fromTaxi,action.toTaxi=1,2
    B.Navigation.hbd.GetZoneDistance=function(_,m,x,y,tm,tx,ty)
        if m==tm then return math.abs(x-tx)*1000 end
        if m==1 and tm==9 then return math.abs(x-(tx+0.6))*1000 end
    end
    start(B);finish(B)
    eq(B.Navigation.index,2);eq(B.messages,0);eq(B.Transport.landings["1:2"].map,1)
    B=fixture();action=B.plan.best.actions[1];action.position=position(1,9)
    start(B);finish(B)
    eq(B.Navigation.index,1);eq(B.messages,1);eq(next(B.char.samples),nil)
end)
test("未观察到完整起飞和非计划航班保持实际落地重算",function()
    local B=fixture();B.Transport:World();start(B);finish(B)
    eq(B.Navigation.index,1);eq(B.refreshes,1);eq(next(B.char.samples),nil)
    B=fixture();step(B,0.5,false,position(0.5));start(B);finish(B)
    eq(B.Navigation.index,1);eq(B.refreshes,1);eq(next(B.char.samples),nil)
    B=fixture({{kind="objective",questId=1,position=position(1)}});start(B);finish(B)
    eq(B.Navigation.index,1);eq(B.refreshes,1);eq(next(B.char.samples),nil)
end)
test("出发点附近未处理的移动动作可接续真实起飞",function()
    local B=fixture();local flight=B.plan.best.actions[1]
    B.Navigation.actions={{kind="move",node="a",position=position(0)},flight}
    B.Navigation.index=1;start(B);eq(B.Navigation.index,2);eq(B.Transport.flight.action,flight)
    finish(B);eq(B.Navigation.index,3);eq(B.char.samples["flighttime:test:1:2"].n,1)
end)
test("落地无坐标时等待定位且等待时间不算飞行耗时",function()
    local B=fixture();start(B)
    for t=2,10 do step(B,t,true,position(0.5)) end
    step(B,11,false,nil);eq(B.refreshes,0);eq(B.Navigation:Current().kind,"flight")
    local ended=B.Navigation:Current().text;assert(ended:find("飞行用时 0:10",1,true))
    for t=12,20 do step(B,t,false,nil) end
    eq(B.Navigation:Current().text,ended)
    step(B,21,false,position(1,1,"b"));eq(B.refreshes,1);eq(B.char.samples["flighttime:test:1:2"].mean,10)
end)
test("飞行暂停关闭学习重载和帧中断排除耗时样本",function()
    for _,change in ipairs({
        function(B) B.char.paused=true end,
        function(B) B.settings.learn=false end,
        function(B) B.Transport:World() end,
        function(B) B.char.samples={};B.Transport:InvalidateSample() end,
        function(B) now=5 end,
    }) do
        local B=fixture();start(B);change(B)
        step(B,math.max(now,2),true,position(0.5))
        B.char.paused=false;B.settings.learn=true
        for t=math.max(now+1,3),10 do step(B,t,true,position(0.5)) end
        step(B,11,false,position(1,1,"b"));eq(B.refreshes,1);eq(next(B.char.samples),nil)
    end
end)
test("飞行保留手动目的地且不混入步行校准",function()
    local B=fixture({{kind="move",position=position(1),referenceSeconds=10}})
    B.Navigation.manual=position(0.7)
    start(B);eq(B.Navigation:Current().kind,"flight")
    assert(B.Navigation:Current().text:find("手动导航",1,true))
    finish(B);eq(B.Navigation:Current().kind,"manual");eq(B.Navigation.manual.x,0.7);eq(next(B.char.samples),nil)
    local index,replans=B.Navigation.index,B.replans
    B.char.locked=42;B.state.quests[42]={ready=false};B.char.skipped={[43]=true}
    B.state.position=position(0.7,2);B.Navigation:Update();assert(B.Navigation.manual)
    B.state.position=position(0.7);B.char.paused=true;B.Navigation:Update();assert(B.Navigation.manual)
    B.char.paused=false;B.state.dead=true;B.Navigation:Update();assert(B.Navigation.manual)
    B.state.dead=false;B.Navigation:Update()
    eq(B.Navigation.manual,nil);eq(B.Navigation.index,index);eq(B.replans,replans+1)
    eq(B.char.locked,42);eq(B.char.skipped[43],true);eq(B.state.quests[42].ready,false);eq(B.state.completed[42],nil)
    B.Navigation.manual=position(0.2);B.char.paused=true;B.Navigation:ClearManual();B.Navigation:ClearManual()
    eq(B.Navigation.manual,nil);eq(B.char.paused,true);eq(B.replans,replans+2);eq(B.Navigation.index,index)
    local nav,created,cleared=nil,0,0
    B.UI.SetNavigation=function(_,distance,angle,unverified,action) B.distance,B.angle,B.guide=distance,angle,action end
    WaypointUIAPI={Navigation={GetUserNavigation=function() return nav end,
        IsUserNavigationTracked=function() return nav~=nil end,IsPathStepWaypointTracked=function() return false end,
        NewUserNavigation=function(options)
            created=created+1;nav=options;nav.x,nav.y=nav.x/100,nav.y/100;return nav
        end,ClearUserNavigation=function() nav=nil;cleared=cleared+1 end}}
    B.char.paused=false;B.Navigation:RefreshPins();eq(nav.flags,"AiLeveling");eq(nav.x,1)
    B.Navigation:Update();eq(created,1);eq(B.distance,nil);eq(B.guide,B.Navigation.actions[index])
    local external={mapID=1,x=0.3,y=0,name="手动点"};nav=external
    B.Navigation:Update();eq(nav,external);eq(B.distance,nil);eq(B.guide,B.Navigation.actions[index])
    B.state.position=position(1);B.Navigation:Update();eq(B.Navigation.index,index+1);eq(nav,external)
    local boat={kind="transit",publicTransit=true,departure=position(1),position=position(0.2,2)}
    B.Navigation:SetPlan({travelActions={boat}})
    B.Navigation:Update();eq(boat.atDeparture,true);eq(B.guide,boat)
    B.state.position=position(0.2,2);B.Navigation:Update();eq(B.Navigation.index,2);eq(nav,external)
    B.state.position=position(0.7)
    B.Navigation:SetPlan({best={actions={{kind="objective",questId=42,title="继续任务",position=position(0.9)}}}})
    eq(nav,external);eq(created,1)
    nav=nil;B.Navigation:Update();eq(nav.name,"继续任务");eq(nav.x,0.9);eq(B.distance,nil)
    eq(B.char.locked,42);eq(B.state.completed[42],nil)
    local previousSuper,previousEnum=C_SuperTrack,Enum
    C_SuperTrack={GetHighestPrioritySuperTrackingType=function() return 7 end};Enum={SuperTrackingType={UserWaypoint=7}}
    WaypointUIAPI.Navigation.IsUserNavigationTracked=function() return false end
    local previousNav=nav;B.Navigation.actions[1].title="下一任务"
    B.Navigation:Update();eq(nav,previousNav);eq(B.distance,nil)
    C_SuperTrack,Enum=previousSuper,previousEnum
    WaypointUIAPI.Navigation.IsUserNavigationTracked=function() return nav~=nil end
    B.settings.waypointUI=false;B.Navigation:RefreshPins();eq(nav,nil);eq(cleared,1)
    nav=external;B.Navigation:Update();eq(nav,external);eq(math.floor(B.distance+0.5),200)
    B.settings.waypointUI=true
    local pickup={kind="accept",questId=44,title="顺路任务",position=position(0.8)}
    B.Navigation.plan.taskChoices={{questId=44,revisitLevel=29,pickupAction=pickup}}
    eq(B.Navigation:NavigateQuest(44),true);eq(B.Navigation:Current(),pickup)
    eq(nav.flags,"AiLeveling");eq(nav.iconType,"TEXTURE");eq(nav.iconTexture,B.UI.IconTexture("accept"));eq(nav.x,0.8);eq(B.distance,nil)
    B.state.position=position(0.8);B.Navigation:Update()
    eq(B.Navigation:Current(),pickup);eq(B.Navigation.index,index)
    B.state.quests[44]={ready=false};B.Navigation:Update()
    eq(B.Navigation.manual,nil);eq(B.Navigation.index,index);eq(nav.x,0.9)
    eq(B.char.locked,42);eq(B.replans,replans+2)
    local previousMap=C_Map
    C_Map={CanSetUserWaypointOnMap=function() return false end}
    local before=created
    B.Navigation:Update();B.Navigation:Update();eq(nav,nil);eq(created,before);eq(math.floor(B.distance+0.5),100)
    C_Map=previousMap
    -- WaypointUI can report a tracked pin while its dungeon HUD is hidden.
    B.Navigation:Update();eq(nav.flags,"AiLeveling")
    local action=B.Navigation:Current()
    B.state.inInstance,B.state.instanceId,B.state.position=true,1,nil
    B.Navigation:Update();eq(B.distance,nil);eq(B.guide,nil)
    B.Navigation:SetPlan({fallback=action,revision=B.state.revision})
    B.Navigation.hbd.GetPlayerWorldPosition=function() return 0.8,0,1 end
    B.Navigation.hbd.GetWorldVector=function() return 0.5,100 end
    B.Navigation:Update();eq(nav,nil);eq(B.distance,100);eq(B.angle,0.5);eq(B.guide,action)
    nav=external;action.position=nil;action.text="在清洁区使用清洁器。"
    B.Navigation:Update();eq(nav,external);eq(B.distance,nil);eq(B.angle,nil);eq(B.guide,action)
    B.char.paused=true;B.Navigation:Update();eq(B.guide,nil)
    B.char.paused=false;B.state.inInstance=false;B.state.position=position(0.8);action.position=position(0.9)
    B.Navigation:Update();eq(nav,external);eq(B.guide,nil)
    B.Navigation:SetPlan({fallback=action,revision=B.state.revision})
    B.Navigation:Update();eq(nav,external);eq(B.guide,action)
    nav=nil;B.Navigation:Update();eq(nav.flags,"AiLeveling");eq(B.distance,nil)
    B.Navigation.manual={action=action,actions={action},index=1,inInstance=false}
    local native={uiMapID=nav.mapID,position={x=nav.x,y=nav.y}}
    C_Map={GetUserWaypoint=function() return native end}
    WaypointUIAPI.Navigation.IsUserNavigationTracked=function() return false end
    WaypointUIAPI.Navigation.ClearUserNavigation=function(preserve,suppressAdvance)
        assert(suppressAdvance)
        if not preserve then native=nil end
        nav=nil
    end
    before=created
    B.state.dead=true;B.Navigation:Update();eq(nav,nil);eq(native,nil);eq(B.guide,nil)
    eq(#B.Navigation:MapPoints(),0);eq(B.Navigation.manual.index,1)
    -- A different native waypoint and another owner's pin survive the graveyard refresh.
    native={uiMapID=2,position={x=.4,y=.2}}
    nav={flags="AiLeveling",mapID=1,x=.9,y=0}
    B.Navigation:RefreshPins(true);eq(nav,nil);eq(native.uiMapID,2)
    nav=external;B.Navigation:Update();eq(nav,external);eq(created,before)
    B.state.dead=false;nav=nil;B.Navigation:Update();eq(B.guide,action);eq(nav.flags,"AiLeveling")
    C_Map=previousMap
    WaypointUIAPI=nil
end)
test("空中规划门控并丢弃起飞前尚未发布的计算",function()
    local B=fixture();local queued,called
    local scripts={}
    CreateFrame=function() return {RegisterEvent=function() end,SetScript=function(_,key,fn) scripts[key]=fn end} end
    SlashCmdList={}
    assert(loadfile("Core.lua"))("AiLeveling",B)
    B.ready=true;B.char={};B.state.revision=1
    B.Queue=function(_,_,fn) queued=fn end
    B.Planner={Build=function() called=(called or 0)+1;return {} end,Choose=function() error("不应发布过期计划") end}
    B:Replan();assert(queued)
    flying=true;queued();eq(B.plan.best.actions[1].mode,"flight");eq(called,1)
    queued=nil;B:Replan();eq(queued,nil);eq(B.jobs.plan,nil)
    B.jobs.plan=coroutine.create(function() error("空中不应恢复地面搜索") end)
    debugprofilestop=function() return 0 end
    scripts.OnUpdate(nil,0);eq(B.jobs.plan,nil)
    flying=false
    assert(loadfile("Data/PublicTransit.lua"))("AiLeveling",B)
    B.Transport:ObserveTram(0,1453);B.Transport:ObserveTram(369,nil)
    B:Replan(true);eq(queued,nil)
    B.jobs.plan=coroutine.create(function() error("地铁内不应恢复地面搜索") end)
    scripts.OnUpdate(nil,0);eq(B.jobs.plan,nil)
    B.Transport:ObserveTram(0,1455);B:Replan();assert(queued)
end)

for _,key in ipairs(globals) do _G[key]=saved[key] end
end
