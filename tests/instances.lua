return function(test,eq,F)
local saved={}
local globals={"GetNumSavedInstances","GetSavedInstanceInfo","RequestRaidInfo","GetTime","GetLocale","GetGameMessageInfo","INSTANCE_RESET_SUCCESS","GetServerTime","GetMoney","GetInstanceInfo","UnitIsDeadOrGhost","IsInInstance"}
for _,key in ipairs(globals) do saved[key]=_G[key] end
local now,rows=100,{}
GetTime=function() return now end;GetLocale=function() return "zhCN" end
GetNumSavedInstances=function() return #rows end
GetSavedInstanceInfo=function(index)
    local r=rows[index];return r.name,999999,r.reset,r.difficulty,r.locked,r.extended
end
RequestRaidInfo=function() end
INSTANCE_RESET_SUCCESS="%s 已重置。"
local function context()
    local data,s=F.Data({}),F.State();s.now=now;s.instanceName="夹具副本"
    local d={id=1,title="夹具副本",instanceId=42,lockoutNames={zhCN="夹具副本"},difficultyId=1,
        minLevel=10,maxLevel=30}
    local B={Navigation=F.Navigation,Data=data,state=s,char={samples={}},
        settings={dungeons=true,minutes=60,gearPreference="xp",role="DAMAGER"},RequestRefresh=function(self) self.refreshes=(self.refreshes or 0)+1 end}
    for _,file in ipairs({"State.lua","Instances.lua","Planner/Travel.lua","Planner/Dungeon.lua"}) do assert(loadfile(file))("AiLeveling",B) end
    B.State.Refresh=function() B.Instances:Snapshot(s) end
    B.Instances:Capture();B.Instances:Snapshot(s)
    return B,d,s
end
test("原生锁定在更新事件后就绪并按本地化名称与难度匹配",function()
    rows={{name="夹具副本",reset=300,difficulty=1,locked=true}}
    local B,d,s=context();eq(s.instanceLockouts[1].name,"夹具副本");eq(s.instanceLockouts[1].difficulty,1)
    B.Instances:Request();B.Instances:Snapshot(s);eq(s.instanceLocksKnown,false)
end)
test("锁定到期唤醒一次且普通时间流逝不反复更改指纹",function()
    now=100;rows={{name="夹具副本",reset=10,difficulty=1,locked=true}}
    local B,d,s=context();local key=B.Instances:Snapshot(s)
    s.now=105;eq(B.Instances:Snapshot(s),key)
    now=110;B.Instances:Update();B.Instances:Update();eq(B.refreshes,1)
    s.now=110;B.Instances:Snapshot(s);eq(#s.instanceLockouts,0)
end)

test("客户端实例次数错误阻止再入并由显式重新检查发起查询",function()
    rows={}
    local B,d,s=context()
    GetGameMessageInfo=function(id) return id==99 and "TRANSFER_ABORT_TOO_MANY_INSTANCES" or "OTHER" end
    B.Instances:Error(1);eq(B.Instances.entryError,nil)
    B.Instances:Error(99);B.Instances:Snapshot(s);assert(s.instanceEntryError)
    local calls=0;RequestRaidInfo=function() calls=calls+1 end
    eq(B.Instances:Retry(),true);eq(calls,1);eq(s.instanceLocksKnown,false)
    B.Instances:Capture();B.Instances:Snapshot(s);eq(s.instanceEntryError,nil)
end)
test("刷本计时排除跑尸和离线时间，真实重置与重复首领才另计",function()
    local B,d,s=context()
    local inside,dead,cash=true,false,50000
    GetServerTime=function() return now end
    GetMoney=function() return cash end
    IsInInstance=function() return inside end
    GetInstanceInfo=function() return d.title,inside and "party" or "none",1,nil,nil,nil,nil,42 end
    UnitIsDeadOrGhost=function() return dead end
    B.settings.runAlerts,B.settings.runStats=true,true
    B.UI={};B.LevelingTracker={sessionXP=1000};s.level=60
    function B.Dungeon.Catalog() return {d} end
    local function load()
        assert(loadfile("DungeonRuns.lua"))("AiLeveling",B)
        B.DungeonRuns.Normalize(B.char)
        return B.DungeonRuns
    end
    local R=load()
    local function world(flag)
        inside=flag;B.Dungeon:EncounterEvent("PLAYER_ENTERING_WORLD");R:Event("PLAYER_ENTERING_WORLD")
    end
    local function boss(success)
        B.Dungeon:EncounterEvent("ENCOUNTER_START",8,"首领",1,5)
        B.Dungeon:EncounterEvent("ENCOUNTER_END",8,"首领",1,5,success)
    end
    now=1000;world(true);world(true);eq(#B.char.dungeonRuns,1)
    now=1030;cash=cash+1234;boss(0);eq(R.active.bosses,0);boss(1);boss(1);eq(R.active.bosses,1)
    dead=true;R:Event("PLAYER_DEAD");R:Event("PLAYER_DEAD");world(false);eq(R.notice,nil)
    now=1130;cash=1000;world(true);dead=false;R:Event("PLAYER_UNGHOST")
    eq(R.active.deaths,1);eq(R.active.seconds,30);eq(R.active.net,1234)
    now=1150;R:Event("PLAYER_LOGOUT");now=1160;R=load();world(true)
    now=1170;world(false);eq(B.char.dungeonRuns[1].seconds,60);assert(R.notice.body:find("01:00"))
    R:Event("CHAT_MSG_SYSTEM","其他副本 已重置。");world(true);eq(#B.char.dungeonRuns,1)
    now=1200;boss(1);eq(#B.char.dungeonRuns,2);eq(R.active.seconds,30);eq(R.active.bosses,1)
    world(false);R:Event("CHAT_MSG_SYSTEM",d.title.." 已重置。");world(true)
    eq(#B.char.dungeonRuns,3);eq(R.active.seconds,0)
    now=1220;B.LevelingTracker.sessionXP=1500;cash=900;R:Tick()
    eq(R.active.xp,500);eq(R.active.net,-100)
    local n,seconds,bosses=R:Summary();eq(n,3);eq(seconds,110);eq(bosses,2)
    assert(R:Recent():find("3 趟"))
    world(false);now=4900;eq(R:Recent(),"近 1 小时 0 趟")
    B.settings.runStats=false;world(true);eq(R.active,nil)
    GetGameMessageInfo=function() return "TRANSFER_ABORT_TOO_MANY_INSTANCES" end
    B.Instances:Error(99);assert(R.notice and R.notice.heading:find("入场受限"))
    R:Clear();eq(#B.char.dungeonRuns,0)
    B.settings.runStats=true
    dead=false;now=5000
    for i=1,51 do
        world(true)
        now=now+60;cash=cash+10000
        world(false)
        R:Event("CHAT_MSG_SYSTEM",d.title.." 已重置。")
    end
    R=load()
    local count,total,_,sample=R:Summary()
    eq(count,50);eq(total,3000);eq(B.char.dungeonRuns[50].start,5060)
    assert(sample:find("+60.00 金",1,true))
    eq(R.Duration(3645),"1:00:45")
    B.settings.runAlerts=false;world(true);eq(R.notice,nil);eq(#B.char.dungeonRuns,50)
end)
for _,key in ipairs(globals) do _G[key]=saved[key] end
end
