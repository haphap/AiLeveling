return function(test,eq,F,A,plan)
local function item(id,strength)
    return {id=id,name="奖励 "..id,equipLoc="INVTYPE_HEAD",usable=true,stats={ITEM_MOD_STRENGTH_SHORT=strength}}
end
local function fixture()
    local B={};for k,v in pairs(A) do B[k]=v end
    for _,file in ipairs({"Planner/Gear.lua","Planner/TaskGuide.lua","Planner/TaskQueue.lua","Planner/Planner.lua","Planner/Selection.lua"}) do
        assert(loadfile(file))("AiLeveling",B)
    end
    local quests={}
    for id=1,3 do
        local q=F.Quest(id);q.verified=false;q.questLevel=20
        q.taskFacts={level=20,xp={{1,1000}},rewards={items={},choices={}}};quests[id]=q
    end
    quests[2].taskFacts.rewards.choices={{id=100,count=1},{id=101,count=1}}
    local s,d=F.State(),F.Data(quests);s.items={[100]=item(100,5),[101]=item(101,8)}
    s.equipment[1]=item(99,1)
    d.Target=function(_,q) return {map=1,x=q.id==1 and 0.5 or 0.52,y=0} end
    d.ReferenceObjectiveTargets=function(_,q) return {{text="目标"}},{d:Target(q)},false end
    d.ObjectiveTargets=function(_,q) local p=d:Target(q);p.objectiveIndex=1;return {p} end
    d.chainIndex=B.Chains.NewIndex();for _,q in pairs(quests) do B.Chains.IndexQuest(d.chainIndex,q,d) end
    B.Data,B.state,B.char,B.ready=d,s,{turnIns={},skipped={}},true
    B.State={};for k,v in pairs(A.State) do B.State[k]=v end
    B.State.Refresh=function() s.gearTarget=B.char.gearTarget end
    B.Navigation={};for k,v in pairs(F.Navigation) do B.Navigation[k]=v end
    return B,s,d,quests
end
local function find(p,id) for _,c in ipairs(p.taskChoices) do if c.questId==id then return c end end end
local balanced={minutes=60,gearPreference="balanced",dungeons=false,role="DAMAGER"}

test("满级副本比较同槽装等及双项收益，区分备选、降级和过渡装",function()
    local B,s=fixture()
    for _,file in ipairs({"Data/Dungeons.lua","Data/DungeonLoot.lua","Data/RaidLoot.lua","Planner/Dungeon.lua","Planner/DungeonRoute.lua","Planner/Endgame.lua"}) do
        assert(loadfile(file))("AiLeveling",B)
    end
    local journal=DF_NS
    DF_NS={InstanceMap={inst={[2974]="test_hold"}},DungeonLoot={test_hold={{"Boss","测试首领","",123,{{99910},{99911}}}}}}
    local function ring(id,ilvl,single,group)
        return {id=id,name="指环"..id,quality=3,itemLevel=ilvl,equipLoc="INVTYPE_FINGER",usable=true,
            stats={ITEM_MOD_STRENGTH_SHORT=single,ITEM_MOD_STAMINA_SHORT=group}}
    end
    s.level,s.clientVersion=60,"1.60.1"
    s.gearSpec={key="prot_warrior",role="tank"}
    s.gearSnapshot={spec=s.gearSpec,level=60,weights={STRENGTH=1},groupWeights={STAMINA=1}}
    s.equipment={[11]=ring(1,67,10,10),[12]=ring(2,55,10,10)}
    local candidates={
        [13340]=ring(13340,60,10,10), [13345]=ring(13345,60,11,8),
        [13361]=ring(13361,72,9,9), [13529]=ring(13529,54,11,12),
        [10798]=ring(10798,60,11,11), [278216]=ring(278216,62,8,11),
        [278217]=ring(278217,56,12,12), [99910]=ring(99910,60,15,15),
        [99911]=ring(99911,60,13,13),
    }
    candidates[99911].usable=false
    local function read(id) return candidates[id] end
    local rows=B.Endgame.Compare(s,read)
    local found={}
    for _,group in ipairs({rows.party,rows.raid}) do
        for _,v in ipairs(group) do found[v.item.id]=v.upgrade end
    end
    eq(found[13340].slot,12);eq(found[13340].levelDelta,5);eq(found[13340].alternative,"仅装等")
    eq(found[13345].alternative,"偏单体");eq(found[278216].alternative,"偏群体")
    assert(not found[13361] and not found[99911])
    assert(found[10798] and found[99910] and found[13529] and found[278217])
    eq(found[13529].alternative,nil);eq(found[13529].levelDelta,-1)
    local groups=B.Endgame.Groups(rows)
    eq(groups.raid[1].options,1);assert(not B.Gear.IsImprovement(found[13345]))
    s.equipment[12].itemLevel=60
    local after=B.Endgame.Compare(s,read)
    for _,v in ipairs(after.party) do assert(v.item.id~=13340 and v.item.id~=13345) end
    DF_NS=journal
end)
test("满级收益按同槽最佳掉落的期望计分，套装、盾牌和武器加权，备选不冲高排名",function()
    local B,s=fixture()
    assert(loadfile("Planner/Endgame.lua"))("AiLeveling",B)
    local E=B.Endgame
    B.DungeonCatalog={entries={},recommendedLevels={}}
    B.RaidLoot={deeps={},summit={},onyxia={}}
    local groups={}
    for id=1,2 do
        local key="reference:"..id
        B.DungeonCatalog.entries[key]={id=key,instanceId=id,title=key}
        B.DungeonCatalog.recommendedLevels[id]={50,60}
    end
    groups[1]={{name="甲",items={1,4},rates={[1]=50,[4]=90}},{name="乙",items={2},rates={[2]=50}}}
    groups[2]={{name="丙",items={3},rates={[3]=50}},{name="丁",items={3},rates={[3]=50}}}
    B.Dungeon={DropGroups=function(id) return groups[id] end}
    E.Index()
    local rows={party={},raid={}}
    for id,delta in ipairs({10,6,10,100}) do
        local site=id==3 and "2" or "1"
        rows.party[id]={source=E.sites[site][id][1],item={id=id},upgrade={slot=1,delta=delta,role="tank",
            alternative=id==4 and "偏单体" or nil}}
    end
    local function rank(set)
        return E.Groups(rows,set,s).party
    end
    local g=rank()
    eq(g[1].key,"2");eq(g[1].gain,7.5);eq(g[2].gain,6.5);eq(g[2].options,1)
    eq(rank({setItems={{id=2}}})[1].gain,16.5)
    rows.party[1].item.equipLoc="INVTYPE_SHIELD";rows.party[1].upgrade.slot=17
    eq(rank()[1].gain,9.75)
    rows.party[1].upgrade.role="healer";eq(rank()[1].gain,8)
    rows.party[1].item.equipLoc="INVTYPE_WEAPON";rows.party[1].upgrade.slot=16
    eq(rank()[1].gain,9)
    E.costs["1"].bosses=20
    eq(rank()[1].key,"2")
end)
test("满级排序随组队、钥匙和个人刷本耗时刷新，个人门槛与队伍开门分开处理",function()
    local B,s=fixture()
    for _,file in ipairs({"Data/Dungeons","Data/Attunements","Data/DungeonLoot","Data/RaidLoot","Planner/Dungeon","Planner/DungeonRoute","Planner/Endgame"}) do
        assert(loadfile(file..".lua"))("AiLeveling",B)
    end
    local E=B.Endgame
    E.Index()
    B.settings={waitMinutes=30}
    s.groupSize,s.group,s.role,s.faction,s.accessItems=1,nil,"TANK","Alliance",{}
    local function group(key,gain)
        local _,sources=next(E.sites[key])
        return {key=key,source=sources[1],gain=gain}
    end
    local a,b,c=group("289",10),group("onyxia",1000),group("summit",1)
    local groups={party={a},raid={b,c}}
    E.Rank(groups,s)
    eq(groups.raid[1],c);assert(b.blocked and b.hourly==0 and not a.blocked and a.delay>0)
    local initial,run=a.hourly,a.run
    s.accessItems[16309]="bank"
    s.groupSize,s.group=5,{online=5,tank=1,healer=1}
    E.Rank(groups,s)
    eq(a.wait,0);assert(a.hourly>initial and b.blocked)
    local noKey=a.hourly
    s.accessItems[13704],s.accessItems[16309]="held","held"
    local good={id=289,bosses=E.costs["289"].bosses,difficulty=1,seconds=run*90}
    B.char.dungeonRuns={{id=289,bosses=1,difficulty=1,seconds=360},
        {id=289,bosses=good.bosses,difficulty=201,seconds=360},good}
    B.DungeonRuns={active=good}
    E.Rank(groups,s)
    eq(a.samples,0);eq(a.run,run);eq(a.delay,0);assert(a.hourly>noKey)
    eq(groups.raid[1],b);assert(not b.blocked)
    B.DungeonRuns.active=nil
    E.Rank(groups,s)
    eq(a.samples,1);assert(a.run>run)
    B.settings.runStats=false
    E.Rank(groups,s);eq(a.run,run)
    assert(math.abs(E.sites["329"][13529][1].chance-.186)<.0001)
end)
test("整本追踪合并套装和多来源装备，拾取后保留同本其余目标",function()
    local B,s,d=fixture()
    for _,file in ipairs({"Data/Dungeons.lua","Data/DungeonLoot.lua","Data/RaidLoot.lua","Planner/Dungeon.lua","Planner/DungeonRoute.lua","Planner/DungeonTasks.lua","Planner/DungeonWalk.lua","Planner/Endgame.lua"}) do
        assert(loadfile(file))("AiLeveling",B)
    end
    s.clientVersion,s.level,s.role="1.60.1",60,"TANK"
    d.maps={[139]=1423,[28]=1422}
    local reads={}
    local rows=B.Endgame.Compare(s,function(id)
        if id~=16671 and id~=18681 and id~=13361 and id~=13529 and id~=278216 and id~=278217 then return end
        assert(not reads[id]);reads[id]=true
        local v=item(id,12)
        v.quality=3;s.items[id]=v;return v
    end)
    local groups=B.Endgame.Groups(rows,{setItems={{id=16671,name="大地之怒护腕"},{id=16722,name="光铸护腕"}}})
    eq(#groups.party,2);eq(#groups.raid,1)
    local scholo,strat=groups.party[1],groups.party[2]
    eq(scholo.key,"289");eq(scholo.setCount,2);eq(#scholo.items,3)
    assert(scholo.byItem[16671].upgrade and scholo.byItem[16671].set and not scholo.byItem[16722].upgrade)
    eq(strat.key,"329");eq(strat.setCount,1);eq(#strat.items,3)
    assert(strat.byItem[16671].set)
    assert(B.Endgame.Track(strat))
    local first=plan(s,d,balanced,B).fallback
    eq(first.kind,"dungeonEnter");eq(first.position.map,1423)
    assert(first.title:find("3 件") and first.text:find("奈鲁布恩坎") and first.text:find("瑞文戴尔男爵"))
    s.bags[16671]=1;B.Gear:SyncTarget(s)
    local second=plan(s,d,balanced,B).fallback
    eq(second.position.x,41.45/100);assert(second.title:find("后门"))
    s.inInstance,s.instanceId=true,329
    s.equipment[1]=s.items[13529];B.Gear:SyncTarget(s)
    local last=plan(s,d,balanced,B).fallback
    eq(last.kind,"dungeonRun");assert(last.text:find("瑞文戴尔男爵") and not last.text:find("奈鲁布恩坎"))
    s.bags[13361]=1;B.Gear:SyncTarget(s)
    assert(not s.gearTarget and not B.char.gearTarget)
    s.inInstance,s.instanceId=false,nil
    assert(B.Endgame.Track(groups.raid[1]))
    local raid=plan(s,d,balanced,B).fallback
    eq(raid.position.map,2482);assert(raid.text:find("腐朽古树 × 2"))
    s.bags[278216]=1;B.Gear:SyncTarget(s)
    eq(#B.Gear.GetSource(s.gearTarget).run,1)
end)
test("满级野外按实穿装备比较副本与团本，目标覆盖满级默认状态并在拾取后释放",function()
    local B,s,d=fixture()
    for _,file in ipairs({"Data/Dungeons.lua","Data/DungeonLoot.lua","Data/RaidLoot.lua","Planner/Dungeon.lua","Planner/DungeonRoute.lua","Planner/DungeonTasks.lua","Planner/DungeonWalk.lua","Planner/Endgame.lua"}) do
        assert(loadfile(file))("AiLeveling",B)
    end
    s.clientVersion,s.level,s.role="1.60.1",60,"TANK"
    s.equipment[1].itemLevel=55
    s.equipment[4]={id=777,itemLevel=1};s.equipment[19]={id=888,itemLevel=2}
    eq(B.Endgame.ItemLevel(s),55)
    s.equipment[4],s.equipment[19]=nil,nil
    eq(plan(s,d,balanced,B).complete,true)
    local count=0
    for _,list in pairs(B.RaidLoot) do for _,row in ipairs(list) do count=count+#row.items end end
    eq(count,290)
    local function read(id)
        if id~=13361 and id~=278216 and id~=278658 then return end
        local v=item(id,12)
        v.quality=3;s.items[id]=v;return v
    end
    local rows=B.Endgame.Compare(s,read)
    eq(#rows.party,1);eq(#rows.raid,2)
    -- The background scan is sliced and never publishes a partial ranking.
    local oldItem,oldClock,oldCombat=C_Item,debugprofilestop,InCombatLockdown
    local reads=0
    C_Item={GetItemInfo=function() return "测试" end}
    debugprofilestop=function() return 0 end
    InCombatLockdown=function() return false end
    B.jobs,B.indexReady={},true
    B.Queue=function(self,key,fn) self.jobs[key]=coroutine.create(fn) end
    B.Items={Key=function(v) return v.id end,Read=function(_,id) reads=reads+1;return read(id) end}
    B.Endgame.Tick()
    assert(coroutine.resume(B.jobs.endgame))
    eq(reads,10);eq(B.Endgame.rows,nil)
    s.inInstance=true;B.Endgame.Tick();eq(B.jobs.endgame,nil)
    s.inInstance=false;B.Endgame.Tick()
    while coroutine.status(B.jobs.endgame)~="dead" do assert(coroutine.resume(B.jobs.endgame)) end
    eq(#B.Endgame.rows.raid,2);eq(#B.Endgame.rows.party,1)
    C_Item,debugprofilestop,InCombatLockdown=oldItem,oldClock,oldCombat
    local src=rows.party[1].source
    eq(src.wing,"后门")
    d.maps={[139]=1423,[51]=1427,[46]=1428,[28]=1422,[357]=1444}
    for _,entry in pairs(B.DungeonCatalog.entries) do
        for _,door in ipairs(entry.entrances or {}) do d.maps[door[1]]=d.maps[door[1]] or door[1] end
    end
    s.accessItems={[16309]="held"}
    for id,bosses in pairs(B.DungeonCatalog.dropsByInstance) do
        for _,boss in ipairs(bosses) do
            for _,itemId in ipairs(boss.items) do
                if not (boss.beta and boss.beta[itemId]) then
                    assert(B.Endgame.sites[tostring(id)][itemId],"缺失掉落 "..id.."/"..itemId)
                end
            end
        end
    end
    local checked={}
    for _,drop in ipairs(B.Endgame.all) do
        local k=drop.site..(drop.wing or "")
        if not checked[k] then
            local entry=B.Endgame.Plan(drop,s,d,balanced).fallback
            assert(entry.kind=="dungeonEnter" and entry.position,k)
            if drop.instanceId==329 and drop.wing=="正门" then eq(entry.position.x,26.52/100) end
            s.inInstance,s.instanceName=true,drop.site
            eq(B.Endgame.Plan(drop,s,d,balanced).fallback.kind,"dungeonRun")
            s.inInstance,s.instanceName=false,nil
            checked[k]=true
        end
    end
    assert(checked["黑石塔上层"] and checked["黑石塔下层"] and checked["通灵学院"] and checked["黑石深渊"])
    assert(checked["斯坦索姆正门"] and checked["厄运之槌西区"] and checked["厄运之槌北区"] and checked["厄运之槌东区"])
    assert(checked["奥妮克希亚的巢穴"] and checked["海加尔峰"] and checked["深穴"])
    eq(B.Gear:SetTarget(src.id),true)
    local p=plan(s,d,balanced,B)
    assert(p.gearPlan);eq(p.fallback.kind,"dungeonEnter")
    eq(p.fallback.position.map,1423);eq(p.fallback.position.x,41.45/100);assert(p.fallback.text:find("瑞文戴尔男爵"))
    s.inInstance,s.instanceId=true,329
    eq(plan(s,d,balanced,B).fallback.kind,"dungeonRun")
    s.inInstance,s.instanceId=false,nil
    s.bags[13361]=1;B.Gear:SyncTarget(s);eq(s.gearTarget,nil)
    eq(#B.Endgame.Compare(s,read).party,0)
    for _,v in ipairs(rows.raid) do
        eq(B.Gear:SetTarget(v.source.id),true)
        local r=plan(s,d,balanced,B)
        eq(r.fallback.position.map,2482)
        eq(r.fallback.position.x,(v.item.id==278216 and 89.81 or 68.87)/100)
        s.now=100;s.instanceLockouts={{name=v.source.site,resetAt=110}}
        assert(plan(s,d,balanced,B).fallback.text:find("已有进度"))
        s.instanceLockouts=nil
    end
    s.faction="Alliance";s.accessItems={}
    local _,guide=B.Endgame.Access({raid="onyxia"},s);eq(guide,"onyxia-a")
    s.accessItems[16309]="bank";assert(B.Endgame.Access({raid="onyxia"},s):find("银行"))
    s.accessItems[16309]="held";eq(B.Endgame.Access({raid="onyxia"},s),nil)
end)
test("同构建首领掉落进入比较与手选导航，击败不当作拿到装备且版本失配保留选择",function()
    local B,s,d=fixture()
    for _,file in ipairs({"Data/Dungeons.lua","Planner/Dungeon.lua","Planner/DungeonTasks.lua"}) do assert(loadfile(file))("AiLeveling",B) end
    s.clientVersion,s.clientBuild="1.60.1","70862"
    local id="drop:2732:272998"
    local source=B.Gear.GetSource(id,d)
    assert(source and source.reference);eq(source.instanceId,389);eq(source.kind,"dungeon")
    local count=0;for _ in pairs(B.Gear.DungeonSources(s)) do count=count+1 end;eq(count,11)
    s.items[source.itemId]=item(source.itemId,8)
    local value=B.Gear.Source(source,s,d)
    eq(value.upgrade.delta,7);eq(value.chanceLow,0);eq(value.chanceHigh,1);eq(value.expectedAttemptsHigh,nil)
    local fake={};for key,v in pairs(source) do fake[key]=v end
    fake.encounterId=2733;eq(B.Gear.Source(fake,s,d),nil)
    local dungeon=B.DungeonCatalog.entries[source.dungeonId]
    eq(#B.Gear.DungeonBenefits(dungeon,s,d),1)
    d.maps={};for _,area in ipairs(dungeon.areas) do d.maps[area]=2 end
    for _,entry in ipairs(dungeon.entrances) do d.maps[entry[1]]=1 end
    eq(B.Gear:SetTarget(id),true);eq(B.char.gearTarget,id)
    local p=plan(s,d,balanced,B)
    assert(p.gearPlan);eq(p.best,nil);eq(p.fallback.kind,"dungeonEnter");eq(p.fallback.questId,nil)
    eq(p.fallback.position.map,1);assert(p.fallback.text:find("奥格弗林特",1,true))
    s.instanceEntryError="等级不足";eq(plan(s,d,balanced,B).fallback.kind,"dungeonBlocked");s.instanceEntryError=nil
    s.inInstance,s.instanceId=true,389
    p=plan(s,d,balanced,B);eq(p.fallback.kind,"dungeonRun");assert(p.fallback.text:find("拾取",1,true))
    B.Dungeon.encounterVisit={instanceId=389,difficulty=1,kills={[2732]="奥格弗林特"}}
    p=plan(s,d,balanced,B);assert(p.fallback.text:find("已击败",1,true))
    B.Gear:SyncTarget(s);eq(s.gearTarget,id);eq(s.gearAcquired,nil)
    s.clientVersion="other";eq(B.Gear.GetSource(id,d),nil);eq(B.Gear.Source(source,s,d),nil)
    p=plan(s,d,balanced,B);eq(p.fallback.kind,"selectionBlocked");eq(s.gearTarget,id)
    s.clientVersion="1.60.1";s.clientBuild="70862";s.bags[source.itemId]=1;B.Gear:SyncTarget(s)
    eq(s.gearTarget,nil);eq(s.gearAcquired,source.itemId)
    eq(B.Gear:SetTarget(id),false)
    eq(next(s.completed),nil)
end)

test("真实任务奖励解析来源身份并按互斥奖励分别比较而不相加",function()
    local B,s,d,q=fixture()
    local source=B.Gear.GetSource("reward:2:101",d);assert(source.reference);eq(source.verified,nil);eq(source.choice,true)
    eq(B.Gear.GetSource("reward:2:999",d),nil);eq(B.Gear.GetSource("reward:999:101",d),nil)
    eq(B.Gear.GetSource("reward:02:101",d),nil)
    local p=plan(s,d,balanced,B);local c=find(p,2)
    eq(c.gear.upgrade.delta,7);eq(c.gearSources["reward:2:100"].upgrade.delta,4)
    eq(c.gearSources["reward:2:101"].upgrade.delta,7);eq(c.remainingXP,1000)
    local fake={id="reward:2:101",reference=true,kind="quest",questId=1,itemId=101}
    eq(B.Gear.Source(fake,s,d),nil)
    q[2].questLevel=21;eq(B.Gear.GetSource("reward:2:101",d),nil)
end)

test("装备偏好只在接近最高移动收益的未接任务间生效且不挤掉已接整组",function()
    local B,s,d,q=fixture()
    local p=plan(s,d,balanced,B);eq(p.fallback.questId,2);assert(p.preferenceApplied)
    eq(plan(s,d,{minutes=60,gearPreference="xp"},B).fallback.questId,1)
    q[2].taskFacts.xp={{1,900}};eq(plan(s,d,balanced,B).fallback.questId,1)
    q[2].taskFacts.xp={{1,1000}};s.items[101]=item(101,0);s.items[100]=item(100,0)
    eq(plan(s,d,balanced,B).fallback.questId,1)
    s.items[101]=item(101,8);s.quests[1]={ready=true,objectives={}}
    p=plan(s,d,balanced,B);eq(p.fallback.questId,1);eq(p.fallback.kind,"turnin")
    s.quests[1]={objectives={{text="未完成",numRequired=1,numFulfilled=0}}}
    eq(plan(s,d,balanced,B).fallback.questId,1)
end)

test("奖励缓存未知武器资料及特殊效果不驱动自动切换",function()
    local B,s,d=fixture();s.items[100].pending=true;s.items[101].pending=true
    local p=plan(s,d,balanced,B);eq(p.fallback.questId,1);eq(find(p,2).gear,nil)
    s.items[101].pending=nil;s.items[101].equipLoc="INVTYPE_WEAPON"
    p=plan(s,d,balanced,B);eq(p.fallback.questId,1);assert(find(p,2).gearSources["reward:2:101"].upgrade.provisional)
    s.items[101].equipLoc="INVTYPE_HEAD";s.items[101].useSpell=42
    p=plan(s,d,balanced,B);eq(p.fallback.questId,1);assert(find(p,2).gearSources["reward:2:101"])
    s.items[101].usable=false;p=plan(s,d,balanced,B);eq(find(p,2).gearSources["reward:2:101"],nil)
end)

test("手选任务奖励接续前置及任务并在实际获得或交付其他奖励后解除",function()
    local B,s,d,q=fixture();q[2].preQuestGroup={3}
    B.Chains.IndexQuest(d.chainIndex,q[2],d)
    eq(B.Gear:SetTarget("reward:2:101"),true);eq(B.char.gearTarget,"reward:2:101");eq(B.char.locked,nil)
    local p=plan(s,d,nil,B);eq(p.fallback.questId,3);eq(p.preparingQuest.id,2)
    s.quests[3]={ready=true,objectives={}};eq(plan(s,d,nil,B).fallback.questId,3)
    s.quests[3]=nil;s.completed[3]=true;p=plan(s,d,nil,B);eq(p.fallback.questId,2)
    s.quests[2]={objectives={{numRequired=1,numFulfilled=0,text="目标"}}}
    p=plan(s,d,nil,B);eq(p.fallback.kind,"objective");eq(p.fallback.questId,2)
    B.Gear:SyncTarget(s);eq(s.gearTarget,"reward:2:101")
    s.bags[101]=1;B.Gear:SyncTarget(s);eq(s.gearTarget,nil);eq(s.gearAcquired,101)
    s.bags[101]=nil;s.gearAcquired=nil;eq(B.Gear:SetTarget("reward:2:101"),true)
    s.quests[2]=nil;s.completed[2]=true;B.Gear:SyncTarget(s);eq(s.gearTarget,nil);eq(s.gearAcquired,nil)
    eq(B.Gear:SetTarget("reward:2:101"),false)
end)

test("装备目标暂缓和缺前置阻断保留用户选择且不回落其他任务",function()
    local B,s,d,q=fixture();eq(B.Gear:SetTarget("reward:2:101"),true)
    q[2].requiredLevel=99
    local p=plan(s,d,nil,B);eq(p.fallback.kind,"selectionBlocked");eq(s.gearTarget,"reward:2:101")
    q[2].requiredLevel=1;B.Selection:Skip(2);eq(B.char.gearTarget,nil)
    s.skipped[2]=true;eq(B.Gear:SetTarget("reward:2:101"),false)
end)

test("比较可选任务奖励，保留负提升和互斥选择的处理",function()
    local B,s,d=fixture()
    local choice={};local q=d:GetQuest(2)
    B.Gear.TaskBenefits(choice,q,s,d);eq(choice.rewardPick.item.id,101)
    s.equipment[1]=item(99,20);s.bags[101]=1
    B.Gear.TaskBenefits(choice,q,s,d);eq(choice.rewardPick.item.id,101);assert(choice.rewardPick.upgrade.delta<0)
    assert(loadfile("QuestAssist.lua"))("AiLeveling",B)
    local pick=B.QuestAssist.CompareRewards({s.items[100],s.items[101]},s);eq(pick.item.id,101)
    s.items[100].stats.ITEM_MOD_STRENGTH_SHORT=8
    B.Gear.TaskBenefits(choice,q,s,d);eq(choice.rewardPick.item.id,100)
    s.items[100].usable=false;B.Gear.TaskBenefits(choice,q,s,d);eq(choice.rewardPick.item.id,101)
    q.taskFacts.rewards.items=q.taskFacts.rewards.choices;q.taskFacts.rewards.choices={}
    B.Gear.TaskBenefits(choice,q,s,d);eq(choice.rewardPick,nil)
end)
test("远处低价值奖励任务退出整组而有效装备和手选目标保留",function()
    local B,s,d,q=fixture()
    q[2].questLevel=17;q[2].taskFacts.level=17
    s.items[100]=item(100,0);s.items[101]=item(101,0)
    s.quests[1]={ready=true,objectives={}}
    s.quests[2]={objectives={{text="远处目标",numRequired=1,numFulfilled=0}}}
    d.Target=function(_,quest,state)
        return {map=1,x=quest.id==2 and state.quests[2] and not state.quests[2].ready and 2 or 0,y=0,entityKind="npc",entityId=9}
    end
    d.ObjectiveTargets=function() return {{map=1,x=2,y=0,objectiveIndex=1}} end
    local p=plan(s,d,balanced,B);assert(find(p,2).lowValue.distant);eq(p.fallback.questId,1)
    eq(#B.TaskGuide.DeliveryGroups(p.taskChoices,s),0);eq(s.skipped[2],nil)
    s.items[101]=item(101,8);p=plan(s,d,balanced,B)
    eq(find(p,2).lowValue,nil);eq(p.fallback.questId,2);eq(#B.TaskGuide.DeliveryGroups(p.taskChoices,s),1)
    eq(B.Gear:SetTarget("reward:2:101"),true);s.items[101]=item(101,0)
    eq(B.TaskGuide.LowValue(q[2],s,d,{timing={seconds=400}}),nil)
    q[2].taskFacts=nil;p=plan(s,d,balanced,B)
    eq(p.fallback.kind,"selectionBlocked");eq(s.gearTarget,"reward:2:101")
end)

test("奖励物品延迟加载合并请求且选定来源加入状态快照",function()
    local B,s,d=fixture();B.requestedItems={}
    assert(loadfile("Items.lua"))("AiLeveling",B)
    local oldItem,oldPlayer=C_Item,C_PlayerInfo
    local calls,loaded=0,false
    C_Item={GetItemInfo=function(id)
        if loaded then return "奖励",tostring(id),1,20,1,nil,nil,1,"INVTYPE_HEAD" end
    end,GetItemStats=function() return {ITEM_MOD_STRENGTH_SHORT=8} end,
        RequestLoadItemDataByID=function() calls=calls+1 end}
    C_PlayerInfo={CanUseItem=function() return true end}
    s.items={};s.equipment={}
    local source=B.Gear.GetSource("reward:2:101",d)
    eq(B.Gear.Source(source,s,d),nil);eq(B.Gear.Source(source,s,d),nil);eq(calls,1)
    loaded=true;B.requestedItems[101]=nil
    assert(B.Gear.Source(source,s,d).upgrade.delta>0)
    B.char.gearTarget=source.id;B.Items:Snapshot(s);eq(s.items[101].pending,false)
    C_Item,C_PlayerInfo=oldItem,oldPlayer
end)
test("低属性套装奖励保留效果比较与手动任务接续，不自动当作提升",function()
    local B,s,d,q=fixture();assert(loadfile("Data/ItemSets.lua"))("AiLeveling",B)
    local function piece(id,slot,strength)
        local sid=B.ItemSets.items[id]
        return {id=id,name="套装候选",usable=true,equipLoc=slot,stats={ITEM_MOD_STRENGTH_SHORT=strength},
            setId=sid,setInfo=sid and B.ItemSets.sets[sid]}
    end
    s.equipment={[5]=piece(999,"INVTYPE_CHEST",5),[10]=piece(10401,"INVTYPE_HAND",1)}
    s.items={[10399]=piece(10399,"INVTYPE_CHEST",2)}
    q[2].taskFacts.rewards.choices={{id=10399,count=1}}
    local p=plan(s,d,balanced,B);local c=find(p,2);local id="reward:2:10399"
    assert(c.gearSources[id]);eq(c.gearSources[id].upgrade.delta,-3);eq(c.gear,nil);eq(p.fallback.questId,1)
    assert(table.concat(c.gearSources[id].upgrade.notes,"\n"):find("获得 2 件套效果",1,true))
    eq(B.Gear:SetTarget(id),true);eq(plan(s,d,balanced,B).fallback.questId,2)
    s.bags[10399]=1;B.Gear:SyncTarget(s);eq(s.gearTarget,nil);eq(s.gearAcquired,10399)
    s.bags[10399]=nil;s.equipment[10]=nil
    eq(B.Gear:SetTarget(id),false);eq(find(plan(s,d,balanced,B),2).gearSources[id],nil)
end)



test("原生装备提示按链接读取主动及命中效果并列出换装得失",function()
    local B,s,d=fixture();B.requestedItems={}
    assert(loadfile("Items.lua"))("AiLeveling",B)
    local oldItem,oldPlayer,oldTooltip,oldEnum=C_Item,C_PlayerInfo,C_TooltipInfo,Enum
    local loc,calls="INVTYPE_HEAD",{}
    C_Item={GetItemInfo=function(link) return "原生装备",link,2,20,1,nil,nil,1,loc end,
        GetItemStats=function() return {ITEM_MOD_STRENGTH_SHORT=8} end,
        GetItemSpell=function() return "主动",42 end}
    C_PlayerInfo={CanUseItem=function() return true end}
    Enum={TooltipDataLineType={ItemSpellTriggerOnUse=144,ItemSpellTriggerOnProc=146,ItemSpellTriggerOnEquip=145}}
    C_TooltipInfo={GetHyperlink=function(link)
        calls[#calls+1]=link
        return {dataInstanceID=99,lines={{type=0,leftText="普通属性"},{type=145,leftText="装备：增加力量"},
            {type=144,leftText="使用：恢复生命"},{type=146,leftText="命中时：造成额外伤害"}}}
    end}
    local old=B.Items:Read(99,"item:99:123");local new=B.Items:Read(100,"item:100:456")
    eq(calls[1],"item:99:123");eq(calls[2],"item:100:456");eq(#new.effects,3);eq(B.Items.tooltipData[99],true)
    eq(new.effects[2].kind,"proc");eq(new.effects[2].text,"命中时：造成额外伤害")
    s.equipment[1]=old;local r=B.Gear.Upgrade(new,s);eq(#r.notes,6)
    local notes=table.concat(r.notes,"\n");assert(notes:find("失去：",1,true));assert(notes:find("获得：",1,true))
    assert(not notes:find("#42",1,true));assert(not notes:find("普通属性",1,true))
    loc="";B.Items:Read(101,"item:101");eq(#calls,2)
    C_Item,C_PlayerInfo,C_TooltipInfo,Enum=oldItem,oldPlayer,oldTooltip,oldEnum
end)
test("装备效果延迟或接口异常保留未知，重新读取成功后恢复",function()
    local B,s,d=fixture();B.requestedItems={}
    assert(loadfile("Items.lua"))("AiLeveling",B)
    local oldItem,oldPlayer,oldTooltip,oldEnum=C_Item,C_PlayerInfo,C_TooltipInfo,Enum
    C_Item={GetItemInfo=function(link) return "奖励",link,2,20,1,nil,nil,1,"INVTYPE_HEAD" end,
        GetItemStats=function() return {ITEM_MOD_STRENGTH_SHORT=8} end}
    C_PlayerInfo={CanUseItem=function() return true end}
    Enum={TooltipDataLineType={ItemSpellTriggerOnUse=144,ItemSpellTriggerOnProc=146}}
    C_TooltipInfo={GetHyperlink=function() end}
    local candidate=B.Items:Read(101,"item:101");eq(candidate.pending,false);assert(candidate.effectsPending)
    s.items[100]=item(100,0);s.items[101]=candidate
    local p=plan(s,d,balanced,B);eq(p.fallback.questId,1);eq(find(p,2).gear,nil)
    C_TooltipInfo.GetHyperlink=function() error("资料尚未就绪") end
    assert(B.Items:Read(101,"item:101").effectsPending)
    C_TooltipInfo.GetHyperlink=function() return {dataInstanceID=55,lines={}} end
    assert(B.Items:Read(101,"item:101").effectsPending);eq(B.Items.tooltipData[55],true)
    C_TooltipInfo.GetHyperlink=function() return {lines={false}} end
    assert(B.Items:Read(101,"item:101").effectsPending)
    C_TooltipInfo.GetHyperlink=function() return {lines={{type=0,leftText="奖励"}}} end
    s.items[101]=B.Items:Read(101,"item:101");eq(s.items[101].effectsPending,nil)
    eq(plan(s,d,balanced,B).fallback.questId,2)
    C_TooltipInfo.GetHyperlink=function() return {lines={{type=146}}} end
    candidate=B.Items:Read(101,"item:101");eq(candidate.effects[1].text,"命中触发效果")
    C_TooltipInfo=nil;eq(B.Items:Read(101,"item:101").pending,false)
    s.equipment={};s.bagEntries={};B.Items:Snapshot(s);eq(next(B.Items.tooltipData),nil)
    C_Item,C_PlayerInfo,C_TooltipInfo,Enum=oldItem,oldPlayer,oldTooltip,oldEnum
end)

end
