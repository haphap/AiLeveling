return function(test,eq,F,A)
local savedMap,savedQuest=C_Map,C_QuestLog
local savedReputation,savedSpell=C_Reputation,C_Spell
local function fixture()
    C_Map={GetMapInfo=function(map) if map==1 then return {name="任务区域"} end end};C_QuestLog={}
    C_Reputation,C_Spell=nil,nil
    local B={State=A.State,Travel=A.Travel}
    assert(loadfile("Navigation.lua"))("AiLeveling",B)
    B.Navigation.Distance=function(_,a,b)
        if a and b and a.map==b.map then return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2)*1000 end
    end
    for _,file in ipairs({"Data/Questie.lua","Planner/TaskGuide.lua"}) do assert(loadfile(file))("AiLeveling",B) end
    local rows={finishedBy={{9}},startedBy={{8}},objectives={{{6},{7}}}}
    local npcs={[9]={name="交付者"},[8]={name="发布者"},[6]={name="怪物甲"},[7]={name="怪物乙"}}
    B.Data.maps={[12]=1}
    B.Data.db={Quest={Get=function(_,key) return rows[key] end},Npc={Get=function(id,key) return npcs[id] and npcs[id][key] end},
        Object={Get=function() end},Item={Get=function() end}}
    local q={id=1,title="区域任务",zoneOrSort=12}
    local s=F.State();s.position={map=1,x=0,y=0};s.runSpeed=7
    s.quests={[1]={objectives={{text="日志中无法对应的目标",type="monster",numRequired=3,numFulfilled=1}}}}
    return B,q,s,rows,npcs
end
test("缺少任务联系人时补上已核实的触发物品，保留任务库的新来源",function()
    local B,q,s,rows,npcs=fixture()
    q.id=93971;s.quests={};s.bags={[263930]=1}
    rows.startedBy={{},{},{}}
    local point,_,item=B.Data:Target(q,s)
    eq(item.id,263930);eq(item.held,true);eq(point.startItemId,263930)
    rows.startedBy={{8}}
    npcs[8].spawns={[12]={{36,41}}}
    point,_,item=B.Data:Target(q,s)
    eq(point.entityId,8);eq(item,nil)
end)
test("当前背包接取标记只确认对应物品，保留资格与交付状态",function()
    local B,q,s,rows=fixture()
    q.id=81768;s.quests={};s.bags={[100]=1};s.itemOffers={[q.id]=100}
    B.Data.db.Quest.GetAll=function() return nil end
    B.Data.db.Item.Get=function(_,key) if key=="name" then return "背包信件" end end
    rows.startedBy={{8}}
    local found=B.Data:GetQuest(q.id,s)
    eq(found.startedBy[3][1],100);eq(B.Data:Candidates(s)[1],q.id)
    local point,_,item=B.Data:Target(found,s);eq(item.held,true);eq(point.startItemId,100)
    eq(A.Eligibility.ConfirmedAt(q.id,s,point),true)
    assert(not A.Eligibility.ConfirmedAt(q.id,s,{entityKind="npc",entityId=8}))
    eq(A.Eligibility.Check(found,s,B.Data),true)
    found.requiredLevel=s.level+1;eq(A.Eligibility.Check(found,s,B.Data),false);found.requiredLevel=nil
    s.completed[q.id]=true;eq(A.Eligibility.Check(found,s,B.Data),false)
    s.itemOffers={};eq(B.Data:GetQuest(q.id,s),nil);assert(A.Eligibility.UnconfirmedQuest(q.id,s))
end)
test("物品触发任务仅在指定查找时指向掉落来源，已持有时就地接取",function()
    local B,q,s,rows,npcs=fixture()
    local d=B.Data
    s.quests,s.bags={},{}
    rows.startedBy={[3]={100}}
    rows.objectives={[3]={{100,count=1}}}
    npcs[6].spawns={[12]={{31,42}}}
    d.db.Item.Get=function(_,k)
        if k=="npcDrops" then return {6} elseif k=="name" then return "线索" end
    end
    eq(d:Target(q,s),nil)
    s.locked=q.id
    local p,_,item=d:Target(q,s)
    eq(p.entityId,6);eq(p.starterDrop,true);eq(p.x,.31)
    assert(item.text:find("怪物甲") and item.text:find("线索"))
    local stages=B.TaskGuide.Stages(q,s,d,{kind="accept",position=p,pickupItem=item})
    eq(stages[2].kind,"turnin")
    s.bags[100]=1
    p,_,item=d:Target(q,s)
    eq(item.held,true);eq(p.startItemId,100);eq(p.x,s.position.x)
    s.bags[100]=nil
    s.quests[1]={objectives={{type="item",targetId=100,targetKind="item",numRequired=1,numFulfilled=0}}}
    stages=B.TaskGuide.Stages(q,s,d,{kind="objective"})
    eq(stages[1].kind,"objective");eq(stages[1].targetId,100)
end)
test("容器、商人和备选触发物品按来源提示，背包道具优先",function()
    local B,q,s,rows,npcs=fixture()
    local d=B.Data
    s.quests,s.bags={},{}
    rows.startedBy={[3]={101,100}}
    npcs[6].spawns={[12]={{31,42}}}
    local items={[101]={name="密信",itemDrops={110}},[110]={name="密封包裹"},
        [100]={name="申请书",vendors={6}}}
    d.db.Item.Get=function(id,k) return items[id] and items[id][k] end
    local p,_,item=d:Target(q,s)
    eq(p,nil);assert(item.text:find("密封包裹",1,true))
    s.bags[110]=1
    p,_,item=d:Target(q,s);eq(p,nil);assert(not item.held and item.text:find("打开背包中的",1,true))
    s.locked=q.id
    p,_,item=d:Target(q,s);eq(p.entityId,6);eq(item.id,100);assert(item.text:find("购买",1,true))
    s.bags[100]=1
    p,_,item=d:Target(q,s);eq(p.startItemId,100);assert(item.held)
end)
test("制作材料不借用副本归属或流动商人位置，剥皮技能足够才给出生物坐标",function()
    local B,q,s,rows,npcs=fixture()
    local d=B.Data
    q.zoneOrSort=16842
    s.skills={}
    rows.objectives={[3]={{3575},{4304}}}
    npcs[14846]={friendlyToFaction="AH",spawns={[12]={{12,14}}}}
    npcs[5300]={name="野兽",maxLevel=44,spawns={[12]={{36,46}}}}
    d.db.Item.Get=function(id,k)
        if k=="vendors" and id==4304 then return {14846} end
        if k=="name" then return id==3575 and "铁锭" or "厚皮" end
    end
    local desc=d:ReferenceObjectiveTargets(q,s)
    s.quests[1]={objectives=desc}
    eq(d:UnmappedTargetArea(q,s,1),nil)
    local stages=B.TaskGuide.Stages(q,s,d,{kind="objective"})
    eq(stages[1].position,nil);assert(stages[1].text:find("熔炼"))
    eq(stages[2].position,nil);assert(stages[2].text:find("剥皮"))
    s.skills[393]=219
    eq(#d:ObjectiveTargets(q,s),0)
    s.skills[393]=220
    local p=d:ObjectiveTargets(q,s)[1]
    eq(p.entityId,5300);eq(p.sourceKind,"skinning");assert(p.travelHint:find("剥皮"))
end)
test("艾奥纳斯逐步解锁，关键材料缺少信仰的象征时才推荐支线",function()
    local B,_,s,rows,npcs=fixture()
    local data=B.Data
    B.Eligibility=A.Eligibility
    s.quests,s.level={},51
    rows.objectives,rows.startedBy={},{}
    data.db.Quest.GetAll=function(id,keys)
        local result={}
        for n,key in ipairs(keys) do result[n]=rows[key] end
        return result
    end
    local chain={78093,96438,79939,79940,96449,79945,79946,79963,79970,81762,81764,81765,81766,96476,81790,81885,82135}
    local child=data:GetQuest(81944)
    assert(not A.Eligibility.Check(child,s,data))
    for i=2,#chain do
        local q=data:GetQuest(chain[i])
        assert(not A.Eligibility.Check(q,s,data))
        s.completed[chain[i-1]]=true
        assert(A.Eligibility.Check(q,s,data))
        if q.id==81766 then
            s.bags[219930]=1
            eq(data:Target(q,s).startItemId,219930)
            s.bags[219930]=nil
        elseif q.id==81790 then
            s.quests[81790]={objectives={{text="信仰的象征"}}}
            assert(A.Eligibility.Check(child,s,data))
            s.bags[220169]=1
            assert(not A.Eligibility.Check(child,s,data))
            s.bags[220169]=nil
            s.quests[81790].objectives[1].finished=true
            assert(not A.Eligibility.Check(child,s,data))
            s.quests[81790]=nil
        end
    end
    assert(not A.Eligibility.Check(child,s,data))
    s.quests[81944]={ready=true,mapPin={map=1453,x=.48,y=.49,ready=true}}
    local target=data:Target(child,s)
    eq(target.map,1453);eq(target.x,.48);eq(target.entityId,nil)
end)
test("顶级零件交给永望镇的努米，工坊标记不覆盖交付和后续接取",function()
    local B,q,s,rows,npcs=fixture()
    B.Data.maps[616],B.Data.maps[618]=2482,1452
    C_Map.GetMapInfo=function(map) return {mapID=map,mapType=3} end
    s.position={map=2482,x=.602,y=.615}
    npcs[228216]={name="努米",spawns={[616]={{60.1,61.18}},[618]={{61.33,36.92}}}}
    npcs[249235]={name="凯莱娜·春语",spawns={[616]={{60.1,61.18}}}}
    rows.startedBy,rows.finishedBy,rows.objectives={{249235}},{{228216}},{}
    q.id,s.quests=92008,{}
    eq(B.Data:Target(q,s).map,2482)
    local log={ready=true,mapPin={map=2482,x=.601,y=.612,ready=true}}
    s.quests[q.id]=log
    local target=B.Data:Target(q,s)
    eq(target.map,1452);eq(target.entityId,228216);eq(target.siteName,"永望镇")
    log.mapPin={map=1452,x=.614,y=.369,ready=true}
    eq(B.Data:Target(q,s).x,.614)
    log.ready=false
    C_QuestLog.GetNextWaypoint=function() return 2482,.601,.612 end
    eq(B.Data:Target(q,s).map,1452)
    s.completed[q.id],s.quests[q.id]=true,nil
    q.id=92009
    rows.startedBy,rows.finishedBy=rows.finishedBy,rows.startedBy
    eq(B.Data:Target(q,s).map,1452)
    s.quests[q.id]={ready=true}
    eq(B.Data:Target(q,s).entityId,249235);eq(B.Data:Target(q,s).map,2482)
end)
test("长者之野先报到，现场接取和已接任务优先，战争精英两阵营汇合",function()
    local B,_,s,rows,npcs=fixture()
    local D=B.Data
    D.maps[616]=2482
    C_Map.GetMapInfo=function(map) return {mapID=map,mapType=3} end
    rows.startedBy,rows.objectives={{255009}},{}
    D.db.Quest.GetAll=function(id,keys)
        local values={}
        for i,key in ipairs(keys) do
            if key=="preQuestSingle" and id==93567 then values[i]={92102}
            else values[i]=rows[key] end
        end
        return values
    end
    s.level,s.quests,s.position=58,{},{map=2482,x=.20,y=.59}
    local eyes,veteran=D:GetQuest(90865),D:GetQuest(92100)
    local function eligible(q) return A.Eligibility.Check(q,s,D) end
    for _,branch in ipairs({{"Alliance",91881,92449,93551},{"Horde",94782,95026,92102}}) do
        local side,post,work,praise=unpack(branch)
        s.faction,s.completed,s.quests=side,{},{[post]={ready=true}}
        for _,q in ipairs({eyes,veteran}) do
            local ok,reason,pre=eligible(q)
            eq(ok,false);eq(pre,post);assert(reason:find("营地"))
        end
        s.quests,s.completed={},{[post]=true}
        assert(eligible(eyes) and eligible(veteran))
        s.quests,s.completed={[work]={}},{}
        assert(eligible(eyes) and eligible(veteran))
        s.quests,s.completed={},{[praise]=true}
        assert(eligible(D:GetQuest(93567)))
    end
    s.completed={}
    local observed={map=2482,x=.24,y=.50,approximate=true}
    s.questOffers={[255009]={[92100]={nativeOffer=observed}}}
    assert(eligible(veteran) and not eligible(eyes))
    eq(D:Target(veteran,s),observed)
    s.skipped={[92100]="ignored"}
    assert(not eligible(veteran))
    s.questOffers,s.skipped=nil,{}
    npcs[255009]={name="战争精英",spawns={[616]={{20.36,59.31}}}}
    local p=D:Target(veteran,s)
    assert(p.spawnArea and p.offerTrigger and p.travelHint:find("被遗忘的士兵"))
    eq(p.x,.2577)
    s.quests[90865]={objectives={{type="item",targetKind="item",targetId=273322,numRequired=8}}}
    rows.objectives={[3]={{273322}}}
    npcs[249237]={name="永恒哨兵",spawns={[616]={{22.89,46}}}}
    D.db.Item.Get=function(id,key) if id==273322 and key=="npcDrops" then return {249237} end end
    assert(eligible(eyes))
    p=D:Target(eyes,s)
    eq(p.entityId,249237);assert(p.spawnArea and p.travelHint:find("雕像"))
    eq(D:InteractionSite(96550,{type="event"}).useItem,274795)
    s.bags={[274800]=1}
    eq(D:Target(D:GetQuest(96561),s).startItemId,274800)
    C_Map,C_QuestLog,C_Reputation,C_Spell=savedMap,savedQuest,savedReputation,savedSpell
end)

test("超级清洁器共用前置，长者之野按营地进度、专业与实际接取过滤",function()
    local B,_,s,rows=fixture()
    local D=B.Data
    D.db.Quest.GetAll=function(id,keys)
        local values={}
        for i,key in ipairs(keys) do values[i]=rows[key] end
        return values
    end
    rows.preQuestSingle={2955,4605,4606}
    s.level=30;s.completed[2952]=true
    assert(A.Eligibility.Check(D:GetQuest(4604),s,D));eq(rows.preQuestSingle[1],2955)
    rows.preQuestSingle=nil;s.completed[2952]=nil
    s.level,s.quests,s.skills=58,{},{}
    local function check(id) return A.Eligibility.Check(D:GetQuest(id),s,D) end
    for _,id in ipairs({92433,97119}) do
        s.skills[185]=224;assert(not check(id))
        s.skills[185]=225;assert(not check(id));assert(not A.Eligibility.OfferBlocked(D:GetQuest(id),s,D,true))
    end
    s.skills={}
    assert(check(95027) and not check(96601) and not check(96674))
    assert(not check(95769));s.completed[95026]=true;assert(check(95769))
    s.completed={}
    for id,skill in pairs({[91564]=202,[92189]=164}) do
        s.skills[skill]=300;assert(not check(id))
        s.completed[92449]=true;assert(not check(id))
        for _,rank in ipairs({1,54,224,225,300}) do
            s.skills[skill]=rank;assert(not check(id))
            assert(A.Eligibility.OfferBlocked(D:GetQuest(id),s,D))
            assert(not A.Eligibility.OfferBlocked(D:GetQuest(id),s,D,true))
        end
        s.skills[skill]=nil;assert(not check(id))
        s.completed[92449]=nil
    end
    s.completed[92449]=true;assert(not check(96674))
    s.completed[92591]=true;assert(check(96674))
    s.completed={};s.questOffers={[249968]={[91564]=true,[92433]=true}}
    assert(check(91564) and check(92433) and not check(92189))
    s.skipped[91564]="ignored";assert(not check(91564))
    s.questOffers=nil;s.quests[92433]={ready=true};assert(check(92433))
    C_Map,C_QuestLog,C_Reputation,C_Spell=savedMap,savedQuest,savedReputation,savedSpell
end)

test("邪击的南侧牢笼、骸骨堆召唤及后续交谈分开导航",function()
    local B,q,s,rows,npcs=fixture()
    local D=B.Data
    C_Map.GetMapInfo=function(map) return {mapID=map,mapType=3} end
    D.maps[616]=2482
    local old={map=2482,x=.4858,y=.7354,ready=true}
    s.position=old
    C_QuestLog.GetNextWaypoint=function() return old.map,old.x,old.y end
    npcs[263757]={name="邪击",spawns={[616]={{48.58,73.54}}}}
    npcs[264306]={name="觉醒的邪能灰烬软泥怪",spawns={[616]={{40.71,80.36}}}}
    npcs[257753]={name="好奇的乌鸦",spawns={[616]={{48.26,85.72}}}}
    D.db.Object.Get=function(id,key)
        if id==652449 and key=="spawns" then return {[616]={{40.83,80.26}}} end
    end
    local cage,pile={{263757}},{[2]={652449}}
    q.id,q.zoneOrSort,s.quests=96435,616,{}
    rows.startedBy,rows.finishedBy,rows.objectives=cage,pile,{{{266513}}}
    eq(D:Target(q,s).y,77.27/100)
    s.quests[q.id]={objectives={{type="monster",text="掷出骸骨"}}}
    eq(D:Target(q,s).useItem,273296)
    eq(D:InteractionSite(q.id,{type="object",targetId=652449}).entityId,652449)
    s.quests[q.id].ready=true
    eq(D:Target(q,s).entityId,652449);assert(D:Target(q,s).travelHint:find("交付时"))
    q.id,s.quests=96255,{}
    rows.startedBy,rows.finishedBy,rows.objectives=pile,cage,{{{264306}}}
    assert(D:Target(q,s).travelHint:find("前一步交付"))
    s.quests[q.id]={objectives={{type="monster",numRequired=1}}}
    local target=D:Target(q,s)
    eq(target.entityId,264306);assert(target.travelHint:find("精英软泥怪"))
    s.quests[q.id]={ready=true,mapPin=old}
    target=D:Target(q,s)
    eq(target.entityId,263757);eq(target.y,77.27/100)
    q.id,s.quests=96322,{}
    rows.startedBy,rows.finishedBy=cage,{{257753}}
    eq(D:Target(q,s).y,target.y)
    for _,id in ipairs({264707,263757}) do
        rows.objectives={{{id}}}
        s.quests[q.id]={objectives={{targetKind="npc",targetId=id}}}
        local talk=D:Target(q,s)
        eq(talk.y,target.y);eq(talk.entityId,263757);assert(talk.travelHint:find("交谈"))
    end
    s.quests[q.id].ready=true;eq(D:Target(q,s).entityId,257753)
end)
test("跨区接交按任务阶段选点，同一职业物件按任务分支选择，普通多点仍可用",function()
    local B,q,s,rows,npcs=fixture()
    local D=B.Data
    D.maps={[361]=1448,[616]=2482,[14]=1411,[38]=1432,[40]=1436,[85]=1420}
    C_Map.GetMapInfo=function(map) return {mapID=map,mapType=3} end
    npcs[256222]={name="凯萨拉斯",spawns={[361]={{51.23,82.16}},[616]={{73.34,81.88}}}}
    rows.finishedBy={{256222}}
    q.id=91952
    local pin={map=1448,x=.5123,y=.8216,ready=true}
    s.regionTarget,s.position,s.browseMap={map=1448},pin,1448
    s.quests={[q.id]={ready=true,mapPin=pin}}
    eq(D:Target(q,s).map,2482)
    npcs[9].spawns=npcs[256222].spawns
    rows.finishedBy={{9}}
    eq(D:Target(q,s).map,1448)
    D.db.Object.Get=function(id,key)
        if key=="spawns" then
            if id==61934 then return {[14]={{38.96,58.22}},[38]={{31.79,64.52}}} end
            if id==459259 then return {[40]={{53.18,40.02}},[85]={{54.58,57.8}}} end
        end
    end
    rows.finishedBy={[2]={61934}}
    for id,map in pairs({[1526]=1411,[94467]=1432}) do
        q.id,s.quests=id,{[id]={ready=true,mapPin={map=1411,x=.3896,y=.5822,ready=true}}}
        eq(D:Target(q,s).map,map)
    end
    rows.finishedBy={[2]={459259}}
    q.id,s.quests=84213,{[84213]={ready=true}}
    for faction,map in pairs({Alliance=1436,Horde=1420}) do
        s.faction=faction
        eq(D:Target(q,s).map,map)
        rows.triggerEnd={"事件",{[85]={{53.85,57.01}}}}
        s.quests[q.id]={objectives={{type="event"}}}
        eq(D:Target(q,s).map,map)
        s.quests[q.id]={ready=true}
    end
end)
test("激流逃生和银色仲裁者找不同医师，交付标记不能原地回跳",function()
    local B,q,s,rows,npcs=fixture()
    B.Data.maps[139]=1423
    C_Map.GetMapInfo=function(map) return {mapID=map,mapType=3} end
    npcs[16284],npcs[2614]={name="银色医师"},{name="银色医师"}
    q.id,s.quests=8152,{[8152]={ready=true}}
    local chapel=B.Data:Target(q,s)
    eq(chapel.entityId,16284);eq(chapel.siteName,"圣光之愿礼拜堂")
    rows.startedBy,rows.finishedBy={{16284}},{{2614}}
    q.id,s.quests=97986,{}
    eq(B.Data:Target(q,s).x,chapel.x)
    s.quests[q.id]={ready=true,mapPin={map=chapel.map,x=chapel.x,y=chapel.y,ready=true}}
    local camp=B.Data:Target(q,s)
    eq(camp.entityId,2614);eq(camp.siteName,"黑木湖西北营地")
    assert(camp.x~=chapel.x)
end)
test("当心背后在旅店接取后去墓地会合，客户端标记优先",function()
    local B,q,s,rows,npcs=fixture()
    q.id,q.zoneOrSort=95196,15
    B.Data.maps[15]=1445;C_Map.GetMapInfo=function() return {name="尘泥沼泽"} end
    s.position={map=1445,x=.66,y=.45};s.quests={}
    rows.startedBy,rows.finishedBy,rows.objectives={{260146}},{{260271}},{{{260146}}}
    npcs[260146]={name="萨利",spawns={[15]={{66,45}}}}
    npcs[260271]={name="萨利",spawns={[15]={{63,42}}}}
    eq(B.Data:Target(q,s).x,.66)
    s.quests[q.id]={objectives={{text="萨利",numRequired=1}}}
    local p=B.Data:Target(q,s)
    eq(p.x,.63);assert(p.travelHint:find("墓地",1,true))
    C_QuestLog.GetNextWaypoint=function() return 1445,.61,.4 end
    eq(B.Data:Target(q,s).x,.61)
    C_QuestLog.GetNextWaypoint=nil
    s.quests[q.id].ready=true;eq(B.Data:Target(q,s).x,.63)
end)
test("单目标地图标记只在已知刷新点间选择，拒绝无关标记和多目标串点",function()
    local B,q,s,rows,npcs=fixture()
    rows.objectives={{{6}}}
    npcs[6].spawns={[12]={{10,10},{71,72}}}
    local active={objectives={{type="monster",text="怪物甲",numRequired=1}},mapPin={map=1,x=.70,y=.72}}
    s.quests[1]=active
    eq(B.Data:Target(q,s).x,.71)
    active.mapPin.x=.32
    eq(B.Data:Target(q,s).x,.10)
    active.mapPin.x=.70;active.mapPin.ready=true
    eq(B.Data:Target(q,s).x,.10)
    active.mapPin.ready=false;active.objectives[2]={type="monster",text="怪物乙",finished=true}
    eq(B.Data:Target(q,s).x,.10)
end)
test("水火召唤共用物品，按任务分支选地图并衔接交付",function()
    local B,q,s,rows,npcs=fixture()
    local D=B.Data
    D.maps={[14]=1411,[38]=1432,[130]=1421,[40]=1436}
    C_Map.GetMapInfo=function(map) return {mapID=map,mapType=3} end
    rows.objectives={[3]={{6655}}}
    D.db.Item.Get=function(id,key) if key=="npcDrops" then return id==6655 and {5893,268763} or {5894} end end
    npcs[5893]={name="火之魂",spawns={[14]={{38,58}}}}
    npcs[268763]={name="火之魂",spawns={[38]={{31,64}}}}
    npcs[5894]={name="水之魂",spawns={[130]={{38,44}}}}
    npcs[5895]={name="水之魂",spawns={[130]={{38,44}}}}
    npcs[258043]={name="诺里克",spawns={[38]={{41.8,19}}}}
    s.position={map=1411,x=.38,y=.58}
    for id,map in pairs({[1526]=1411,[94467]=1432,[94502]=1436}) do
        local item=id==94502 and 7812 or 6655
        rows.objectives[3][1]={item}
        q.id,s.quests=id,{[id]={objectives={{type="item",targetKind="item",targetId=item}},mapPin=s.position}}
        eq(D:Target(q,s).map,map)
    end
    C_QuestLog.GetNextWaypoint=function() return 1421,.38,.44 end
    s.position={map=1421,x=.38,y=.44}
    rows.objectives,rows.finishedBy={},{{5895}}
    q.id,s.quests=94503,{[94503]={objectives={}}}
    eq(D:Target(q,s).map,1436)
    q.id,s.quests,rows.startedBy=94505,{},{{5895}}
    eq(D:Target(q,s).map,1436)
    s.bags[7813]=1;rows.finishedBy={{258043}}
    s.quests[94505]={objectives={{type="item",targetId=7813}}}
    eq(D:Target(q,s).map,1432)
    q.id,s.quests=100,{[100]={ready=true}}
    rows.finishedBy={{5895}};eq(D:Target(q,s).map,1421)
end)
test("脚本交互按子目标识别地点，完成后轮换，重排和同名方向不串点",function()
    local B,q,s,rows,npcs=fixture()
    local D=B.Data
    C_Map.GetMapInfo=function(map) return {mapID=map,mapType=3} end
    D.maps[616]=2482
    q.id,q.zoneOrSort=93127,616
    rows.objectives={[2]={{651979},{651987},{651986}}}
    local goals={{type="object",text="激活南部哨兵石"},{type="object",text="激活西部哨兵石"},{type="object",text="激活北部哨兵石"}}
    s.position={map=2482,x=.685,y=.27}
    s.quests={[93127]={objectives=goals}}
    C_QuestLog.GetNextWaypoint=function() return 1,.4,.4 end
    eq(D:Target(q,s).x,.6842)
    goals[2].finished=true
    eq(D:Target(q,s).x,.8304)
    goals[3].finished=true
    eq(D:Target(q,s).x,.8468)
    goals[1].finished=true;eq(#D:ObjectiveTargets(q,s),0)
    npcs[9].spawns={[616]={{68,50}}};s.quests[93127].ready=true
    eq(D:Target(q,s).x,.68)
    q.id,s.quests=96959,{[96959]={objectives={{type="object",text="点燃东南部篝火"}}}}
    eq(D:Target(q,s).x,.548)
    eq(D:InteractionSite(93547,{text="在旅店旁种植"}).useItem,259268)
    eq(D:InteractionSite(93547,{targetId=999,text="在旅店旁种植"}),nil)
    rows.objectives,rows.triggerEnd={{{267213}}},{"装水",{[616]={{41.46,44.99}}}}
    q.id,s.quests=96979,{}
    local descriptions,points=D:ReferenceObjectiveTargets(q,s)
    eq(#descriptions,1);eq(points[1].useItem,275991)
    eq(D:InteractionSite(q.id,{type="monster"}).x,points[1].x)
    eq(D:InteractionSite(q.id,{type="item",text="饮水葫芦"}),nil)
end)
test("稀疏掉落点按实测区域选近处，完整分布、任务完成和交付照常处理",function()
    local B,q,s,rows,npcs=fixture()
    local d=B.Data
    d.maps[616]=1
    q.id,q.zoneOrSort=92017,616
    rows.objectives={[3]={{274287}}}
    npcs[249491]={name="高山攀风者",spawns={[616]={{36.48,66.77}}}}
    npcs[9].spawns={[616]={{70,40}}}
    d.db.Item.Get=function(id,key)
        if id==274287 and key=="npcDrops" then return {249491} end
    end
    local goal={type="item",targetKind="item",targetId=274287,numRequired=5,text="羽毛"}
    s.quests={[q.id]={objectives={goal}}}
    s.position={map=1,x=.69,y=.23}
    local t=d:Target(q,s)
    eq(t.x,69.18/100);eq(t.spawnArea,true);eq(t.entityId,249491)
    s.position={map=1,x=.80,y=.45}
    eq(d:Target(q,s).x,80.11/100)
    eq(npcs[249491].spawns[616][1][1],36.48)
    npcs[249491].spawns[616]={{81,45},{85,48}}
    eq(d:Target(q,s).x,.81)
    goal.finished=true;eq(#d:ObjectiveTargets(q,s),0)
    s.quests[q.id].ready=true;eq(d:Target(q,s).entityId,9)
end)
test("污染源和交互事件只显示一次，墓地按已接日志引导用药",function()
    local B,q,s,rows=fixture()
    local d=B.Data
    q.id,q.zoneOrSort,s.quests=96085,16591,{}
    rows.objectives,rows.triggerEnd={{{263615}}},{"污染源",{[16591]={{59.42,29.3}}}}
    local desc,points=d:ReferenceObjectiveTargets(q,s)
    eq(#desc,1);eq(points[1].map,2548);eq(points[1].x,.5942)
    q.id,s.quests=3912,{[3912]={objectives={{type="monster",text="墓地使用药剂"}}}}
    local t=d:Target(q,s)
    eq(t.map,1446);eq(t.useItem,11243)
    s.quests[q.id].objectives[1].finished=true;eq(#d:ObjectiveTargets(q,s),0)
end)
test("野外群怪目标和掉落选有多处记录的活动区，接交和单个目标保留原坐标",function()
    local B,q,s,rows,npcs=fixture()
    local d=B.Data
    local spawns={{1,1},{1,1},{1,1},{1,1},{1,1},{1,1},{1,1},
        {40,50},{40.1,50},{40.2,50},{40.3,50},{40.4,50},{40.5,50},{40.6,50},{40.7,50},{40.8,50},
        {70,50},{70.3,50},{70.6,50}}
    npcs[6].spawns={[12]=spawns}
    rows.startedBy,rows.finishedBy,rows.objectives={{6}},{{6}},{{{6}}}
    local goal={text="怪物甲",type="monster",numRequired=3}
    local active={objectives={goal}}
    s.quests[1]=nil
    eq(d:Target(q,s).x,0.01)
    s.quests[1]=active
    local target=d:Target(q,s)
    eq(target.x,40.4/100);eq(target.spawnArea,true);eq(target.entityId,6)
    s.position={map=1,x=0.75,y=0.5}
    eq(d:Target(q,s).x,70.3/100)
    s.position={map=1,x=0,y=0}
    goal.numRequired=1
    eq(d:Target(q,s).x,0.01)
    goal.type,goal.text,goal.numRequired="item","毛皮",3
    rows.objectives={[3]={{100}}}
    d.db.Item.Get=function(_,k) if k=="npcDrops" then return {6} elseif k=="name" then return "毛皮" end end
    target=d:Target(q,s)
    eq(target.x,40.4/100);eq(target.targetId,100);eq(target.spawnArea,true)
    goal.numRequired=1
    eq(d:Target(q,s).x,40.4/100)
    npcs[6].rank=2
    eq(d:Target(q,s).x,0.01)
    npcs[6].rank=0
    s.inInstance=true
    eq(d:Target(q,s).x,0.01)
    s.inInstance=false
    npcs[6].spawns={[12]={{1,1}}}
    npcs[6].waypoints={[12]={{{1,1},{84,95}}}}
    s.position={map=1,x=0.85,y=0.95}
    target=d:Target(q,s)
    eq(target.x,0.84);eq(target.sourceKind,"patrol");eq(target.approximate,true);eq(target.targetId,100)
    d.cache[q.id]=q
    npcs[6].waypoints[12][2]={{50,50},{-1,-1},{80,80},{90,90}}
    local segments={}
    d:QuestPatrolSegments(q.id,s,1,nil,segments)
    eq(#segments,2);eq(segments[1][3],0.84);eq(segments[2][1],0.8);eq(segments[2][3],0.9)
    d:QuestPatrolSegments(q.id,s,2,nil,segments);eq(#segments,2)
    goal.finished=true;d:QuestPatrolSegments(q.id,s,1,nil,segments);eq(#segments,2);goal.finished=false
    npcs[7].spawns={[12]={{20,20}}}
    d.db.Item.Get=function(_,k) if k=="npcDrops" then return {7,6} elseif k=="name" then return "毛皮" end end
    eq(d:Target(q,s).entityId,6)
    active.ready=true
    s.position={map=1,x=0,y=0}
    eq(d:Target(q,s).x,0.01)
end)
test("零数量进入区域仍需实际完成且多个触发目标分别保留",function()
    local B,q,s,rows=fixture();q.questLevel=10;s.quests={};rows.objectives={}
    s.clientVersion,s.clientBuild,s.interface="1.60.1","70862",16001
    local facts={level=10,objectives={{kind="areaTriggerEnter",id=44590,count=0}},complex=false}
    B.TaskFacts={cacheXP={version="1.60.1",build="70862",interface=16001,quests={[1]=facts}}}
    rows.triggerEnd={"Explore",{[12]={{20,30}}}}
    local descriptions,positions,complex=B.Data:ReferenceObjectiveTargets(q,s)
    eq(#descriptions,1);eq(descriptions[1].areaTriggerId,44590);eq(descriptions[1].numRequired,nil)
    eq(descriptions[1].finished,false);eq(complex,false);eq(positions[1].x,0.2)
    eq(B.Data:DeliveryOnly(q,s),false)
    facts.objectives[2]={kind="areaTriggerEnter",id=44591,count=0}
    descriptions,positions=B.Data:ReferenceObjectiveTargets(q,s)
    eq(#descriptions,2);eq(positions[1].approximate,true);eq(positions[2].approximate,true)
    local stages=B.TaskGuide.Stages(q,s,B.Data,{kind="accept",position={map=1,x=0,y=0}})
    eq(#stages,4);eq(stages[2].areaTriggerId,44590);eq(stages[3].areaTriggerId,44591)
    s.quests[1]={objectives=descriptions};s.position=positions[1]
    eq(#B.Data:ObjectiveTargets(q,s),2);eq(s.quests[1].ready,nil)
    descriptions[1].finished=true;eq(#B.Data:ObjectiveTargets(q,s),1)
    eq(descriptions[2].finished,false);eq(s.completed[1],nil)
    s.quests={};facts.objectives={{kind="areaTrigger",id=223,count=0}}
    descriptions=B.Data:ReferenceObjectiveTargets(q,s)
    eq(#descriptions,1);eq(descriptions[1].numRequired,nil);eq(descriptions[1].finished,false)
    rows.triggerEnd=nil
    facts.objectives={{kind="criteriaTree",id=224929,count=1},{kind="criteriaTree",id=224931,count=1},{kind="npc",id=6,count=1}}
    descriptions,positions,complex=B.Data:ReferenceObjectiveTargets(q,s)
    eq(#descriptions,3);eq(complex,false);eq(B.Data:DeliveryOnly(q,s),false)
    local events={}
    for index,o in ipairs(descriptions) do if o.criteriaTreeId then
        events[o.criteriaTreeId]=index;eq(o.type,"event");eq(o.numRequired,1);eq(o.finished,false);eq(o.targetId,nil)
    end end
    assert(events[224929] and events[224931])
    stages=B.TaskGuide.Stages(q,s,B.Data,{kind="accept",position={map=1,x=0,y=0}})
    eq(#stages,5);eq(stages[events[224929]+1].criteriaTreeId,224929)
    s.quests[1]={objectives=descriptions};s.position=positions[events[224929]]
    eq(B.Data:ObjectiveIdentities(q,s)[events[224929]],nil)
    B.Data:ObjectiveTargets(q,s);eq(descriptions[events[224929]].finished,false);eq(s.quests[1].ready,nil)
    descriptions[events[224929]].finished=true;B.Data:ObjectiveTargets(q,s)
    eq(descriptions[events[224931]].finished,false);eq(s.completed[1],nil)
end)
test("同构建确认仅交付时未绑定日志目标的辅助提示不拦住收件人导航",function()
    local B,q,s,rows,npcs=fixture();q.questLevel=10;rows.objectives={};s.quests={}
    local facts={level=10,complex=false,objectives={}}
    q.taskFacts=facts;rows.extraObjectives={{nil,5,"乘坐交通返回交付",0,{{"monster",8}}}}
    eq(B.Data:DeliveryOnly(q,s),false)
    B.TaskFacts={cacheXP={version="1.60.1",build="70862",interface=16001,quests={[1]=facts}}}
    s.clientVersion,s.clientBuild,s.interface="1.60.1","70862",16001
    npcs[8].spawns={[12]={{10,10}}};npcs[9].spawns={[12]={{80,90}}}
    eq(B.Data:DeliveryOnly(q,s),true)
    local stages,complete=B.TaskGuide.Stages(q,s,B.Data,{kind="accept",position=B.Data:Target(q,s)})
    eq(complete,true);eq(#stages,2);eq(stages[2].kind,"turnin");eq(stages[2].position.entityId,9)
    s.quests[1]={objectives={}}
    eq(B.Data:Target(q,s).entityId,9);eq(s.quests[1].ready,nil);eq(s.completed[1],nil)
    s.quests[1].objectives={{type="event",finished=false}}
    eq(B.Data:DeliveryOnly(q,s),false);s.quests={}
    rows.extraObjectives[1][4]=1;eq(B.Data:DeliveryOnly(q,s),false)
    rows.extraObjectives[1][4]=nil;eq(B.Data:DeliveryOnly(q,s),false)
    rows.extraObjectives[1][4]=0
    facts.complex=true;eq(B.Data:DeliveryOnly(q,s),false);facts.complex=false
    q.questLevel=-1;s.level=30;eq(B.Data:DeliveryOnly(q,s),true)
    stages,complete=B.TaskGuide.Stages(q,s,B.Data,{kind="accept",position=B.Data:Target(q,s)})
    eq(complete,true);eq(#stages,2);eq(stages[2].position.entityId,9)
    eq(s.quests[1],nil);eq(s.completed[1],nil)
    s.clientVersion="other";eq(B.Data:DeliveryOnly(q,s),false)
    s.clientVersion="1.60.1";s.clientBuild="70862";q.questLevel=10;rows.finishedBy={{9,10}}
    npcs[10]={name="另一交付者",spawns={[12]={{20,30}}}}
    eq(B.Data:DeliveryOnly(q,s),true);eq(B.Data:Recipient(q),nil)
    stages,complete=B.TaskGuide.Stages(q,s,B.Data,{kind="accept",position=B.Data:Target(q,s)})
    eq(complete,true);eq(#stages,2);eq(stages[2].position.entityId,10)
    eq(B.Data:Recipient(q,stages[2].position).entityId,10)
    s.quests[1]={objectives={}};eq(B.Data:Target(q,s).entityId,10)
    eq(s.quests[1].ready,nil);eq(s.completed[1],nil)
    s.quests={};rows.finishedBy={{},{}};eq(B.Data:DeliveryOnly(q,s),false)
end)
test("事件物品付款与未知资料不被归为仅交付任务",function()
    local B,q,s,rows=fixture();q.questLevel=10;rows.objectives={};s.quests={}
    local facts={level=10,complex=false,objectives={}};q.taskFacts=facts
    eq(B.Data:DeliveryOnly(q,s),true)
    for key,value in pairs({triggerEnd={1},extraObjectives={{1}},objectives={nil,nil,{{100}}}}) do
        local old=rows[key];rows[key]=value;eq(B.Data:DeliveryOnly(q,s),false);rows[key]=old
    end
    for key,value in pairs({specialFlags=2,requiredSourceItems={{100,1}}}) do
        local old=q[key];q[key]=value;eq(B.Data:DeliveryOnly(q,s),false);q[key]=old
    end
    for key,value in pairs({complex=true,objectives={{kind="item",id=100}},level=11}) do
        local old=facts[key];facts[key]=value;eq(B.Data:DeliveryOnly(q,s),false);facts[key]=old
    end
    s.quests[1]={objectives={{text="真实日志要求",finished=false}}};eq(B.Data:DeliveryOnly(q,s),false);s.quests={}
    q.taskFacts=nil;eq(B.Data:DeliveryOnly(q,s),false)
    B.TaskFacts={cacheXP={version="1.60.1",build="70862",interface=16001,quests={[1]=facts}}}
    s.clientVersion,s.clientBuild,s.interface="1.60.1","70862",16001;eq(B.Data:DeliveryOnly(q,s),true)
    facts.itemUses={[500]={spellId=123}};eq(B.Data:DeliveryOnly(q,s),false);facts.itemUses=nil
    s.clientVersion="other";eq(B.Data:DeliveryOnly(q,s),false)
end)
test("接取时发放的单件交付物品不重复规划收集且不写入背包",function()
    local B,q,s,rows=fixture();s.quests={};s.bags={};rows.objectives={[3]={{100,count=1}}}
    q.sourceItemId=100;q.startedBy=rows.startedBy
    local descriptions=B.Data:ReferenceObjectiveTargets(q,s)
    eq(descriptions[1].providedOnAccept,true);eq(descriptions[1].finished,false);eq(descriptions[1].numFulfilled,0)
    local stages=B.TaskGuide.Stages(q,s,B.Data,{kind="accept",position=B.Data:Target(q,s)})
    eq(#stages,2);eq(stages[2].kind,"turnin");eq(s.bags[100],nil);eq(s.completed[q.id],nil)
    s.quests[q.id]={objectives={{text="实际尚未取得",type="item",finished=false,numRequired=1,numFulfilled=0}}}
    descriptions=B.Data:ReferenceObjectiveTargets(q,s);eq(descriptions[1].providedOnAccept,nil)
    stages=B.TaskGuide.Stages(q,s,B.Data,{kind="objective",position=B.Data:Target(q,s)})
    eq(stages[1].kind,"objective");eq(s.quests[q.id].objectives[1].finished,false)
end)
test("掉落触发物品与多件未知发放数量仍需收集且事件保留",function()
    local B,q,s,rows=fixture();s.quests={};s.bags={};rows.objectives={[3]={{100,count=1}}}
    q.sourceItemId=100;q.startedBy={[3]={100}}
    eq(B.Data:ReferenceObjectiveTargets(q,s)[1].providedOnAccept,nil)
    q.startedBy={[3]={99}}
    eq(B.Data:ReferenceObjectiveTargets(q,s)[1].providedOnAccept,true)
    eq(s.bags[100],nil);eq(s.completed[q.id],nil)
    q.startedBy={[3]={99,100}}
    eq(B.Data:ReferenceObjectiveTargets(q,s)[1].providedOnAccept,nil)
    q.startedBy=rows.startedBy;rows.objectives[3][1].count=2
    eq(B.Data:ReferenceObjectiveTargets(q,s)[1].providedOnAccept,nil)
    rows.objectives[3][1].count=1;rows.triggerEnd={"事件",{[12]={{20,30}}}}
    local stages=B.TaskGuide.Stages(q,s,B.Data,{kind="accept",position=B.Data:Target(q,s)})
    eq(#stages,3);eq(stages[2].kind,"objective");assert(stages[2].text:find("事件",1,true))
end)
test("已有目标身份仅补匹配缓存数量且保留明确数量及版本边界",function()
    local B,q,s,rows=fixture();q.questLevel=10;s.quests={};s.bags={[100]=5}
    rows.objectives={[3]={{100},{101}}}
    local facts={level=10,objectives={{kind="item",id=100,count=6},{kind="npc",id=101,count=7}}}
    B.TaskFacts={cacheXP={version="1.60.1",build="70862",interface=16001,quests={[1]=facts}}}
    s.clientVersion,s.clientBuild,s.interface="1.60.1","70862",16001
    local desc=B.Data:ReferenceObjectiveTargets(q,s)
    eq(desc[1].numRequired,6);eq(desc[1].numFulfilled,5);eq(desc[1].finished,false);eq(desc[2].numRequired,nil)
    eq(rows.objectives[3][1].count,nil)
    rows.objectives[3][1].count=2;eq(B.Data:ReferenceObjectiveTargets(q,s)[1].numRequired,2)
    rows.objectives[3][1].count=nil;q.taskFacts={objectives={{kind="item",id=100,count=3}}}
    eq(B.Data:ReferenceObjectiveTargets(q,s)[1].numRequired,6);q.taskFacts=nil
    s.clientVersion="other";eq(B.Data:ReferenceObjectiveTargets(q,s)[1].numRequired,nil);s.clientVersion="1.60.1";s.clientBuild="70862"
    q.questLevel=11;eq(B.Data:ReferenceObjectiveTargets(q,s)[1].numRequired,nil);q.questLevel=10
    facts.objectives[3]={kind="item",id=100,count=4};eq(B.Data:ReferenceObjectiveTargets(q,s)[1].numRequired,nil)
end)
test("当前构建缓存补充空目标并识别物品来源但保留原生日志状态",function()
    local B,q,s,rows,npcs=fixture();q.questLevel=10;rows.objectives={}
    B.TaskFacts={cacheXP={version="1.60.1",build="70862",interface=16001,quests={
        [1]={level=10,objectives={{kind="item",id=100,count=2}},complex=false}}}}
    s.clientVersion,s.clientBuild,s.interface="1.60.1","70862",16001
    B.Data.db.Item.Get=function(_,key) if key=="name" then return "头颅" elseif key=="npcDrops" then return {6} end end
    npcs[6].spawns={[12]={{25,30}}}
    s.quests[1].objectives={{text="头颅：0/2",type="item",finished=false}}
    local p=B.Data:Target(q,s);eq(p.targetId,100);eq(p.entityId,6);eq(p.x,0.25)
    s.bags[100]=2
    p=B.Data:Target(q,s);eq(p.targetId,100);eq(s.quests[1].objectives[1].finished,false)
    eq(s.quests[1].ready,nil);eq(s.completed[1],nil)
    s.quests[1].objectives[1].finished=true;eq(#B.Data:ObjectiveTargets(q,s),0)
    s.quests={};local descriptions,positions=B.Data:ReferenceObjectiveTargets(q,s)
    eq(descriptions[1].finished,true);eq(descriptions[1].numRequired,2);eq(descriptions[1].numFulfilled,2);eq(next(positions),nil)
    local stages=B.TaskGuide.Stages(q,s,B.Data,{kind="accept",position={map=1,x=0,y=0}})
    eq(#stages,2);eq(stages[2].kind,"turnin");eq(s.quests[1],nil)
    s.bags[100]=1;descriptions,positions=B.Data:ReferenceObjectiveTargets(q,s)
    eq(descriptions[1].finished,false);eq(positions[1].targetId,100)
    stages=B.TaskGuide.Stages(q,s,B.Data,{kind="accept",position={map=1,x=0,y=0}})
    eq(#stages,3);eq(stages[2].need,2);eq(stages[2].have,1)
end)
test("缓存目标按构建与任务等级隔离且不覆盖Questie修正",function()
    local B,q,s,rows=fixture();q.questLevel=10;rows.objectives={}
    B.TaskFacts={cacheXP={version="1.60.1",build="70862",interface=16001,quests={
        [1]={level=10,objectives={{kind="item",id=100,count=2}},complex=false}}}}
    s.clientVersion,s.clientBuild,s.interface="1.60.1","70862",16001
    eq(B.Data:ObjectiveEntries(q,s)[3][1][1],100)
    for key,value in pairs({clientVersion="other",interface=1}) do
        local old=s[key];s[key]=value;eq(next(B.Data:ObjectiveEntries(q,s)),nil);s[key]=old
    end
    q.questLevel=11;eq(next(B.Data:ObjectiveEntries(q,s)),nil);q.questLevel=10
    q.questLevel=-1;s.level=30;eq(B.Data:ObjectiveEntries(q,s)[3][1].count,2)
    s.clientVersion="other";eq(next(B.Data:ObjectiveEntries(q,s)),nil);s.clientVersion="1.60.1";s.clientBuild="70862"
    rows.objectives={{{6}}};eq(B.Data:ObjectiveEntries(q,s),rows.objectives)
end)
test("缓存未支持要求保留复杂标记且不按单目标猜测身份",function()
    local B,q,s,rows=fixture();q.questLevel=10;rows.objectives={}
    B.TaskFacts={cacheXP={version="1.60.1",build="70862",interface=16001,quests={
        [1]={level=10,objectives={{kind="npc",id=6,count=1}},complex=true}}}}
    s.clientVersion,s.clientBuild,s.interface="1.60.1","70862",16001
    eq(next(B.Data:ObjectiveIdentities(q,s)),nil)
    local _,_,complex=B.Data:ReferenceObjectiveTargets(q,s);eq(complex,true)
end)
test("同构建目标进度位置补区域兜底并按身份数量匹配且不覆盖精确坐标",function()
    local B,q,s,rows,npcs=fixture();q.questLevel=10;rows.objectives={{{6,count=3}}}
    s.clientVersion,s.clientBuild,s.interface="1.60.1","70862",16001
    s.quests[1].objectives[1].text="怪物甲 1/3"
    local fact={kind="npc",id=6,count=3,locations={{map=1,x=0.2,y=0.3},{map=1,x=0.8,y=0.3},{map=99,x=0,y=0}}}
    B.TaskFacts={cacheXP={version="1.60.1",build="70862",interface=16001,quests={
        [1]={level=10,objectives={fact},complex=false}}}}
    local p=B.Data:Target(q,s);eq(p.x,0.2);eq(p.approximate,true);eq(p.sourceKind,"observation");eq(p.targetId,6)
    eq(fact.locations[1].sourceKind,nil)
    s.position={map=1,x=0.95,y=0.3};eq(B.Data:Target(q,s).x,0.8)
    npcs[6].spawns={[12]={{70,60}}};p=B.Data:Target(q,s);eq(p.x,0.7);eq(p.approximate,nil)
    npcs[6].spawns={[12]={{-1,-1}}};eq(B.Data:Target(q,s).x,0.8)
    C_QuestLog.GetNextWaypoint=function() return 1,0.9,0.4 end
    eq(B.Data:Target(q,s).x,0.9);C_QuestLog.GetNextWaypoint=nil
    s.clientVersion="other";eq(B.Data:Target(q,s).x,0.5);s.clientVersion="1.60.1";s.clientBuild="70862"
    q.questLevel=11;eq(B.Data:Target(q,s).x,0.5);q.questLevel=10
    s.quests[1].objectives[1].numRequired=4;eq(B.Data:Target(q,s).x,0.5)
    s.quests[1].objectives[1].numRequired=3;fact.id=7;eq(B.Data:Target(q,s).x,0.5);fact.id=6
    s.quests[1].objectives[1].finished=true;eq(#B.Data:ObjectiveTargets(q,s),0);eq(s.completed[1],nil)
    s.quests={}
    local descriptions,positions=B.Data:ReferenceObjectiveTargets(q,s)
    eq(descriptions[1].numRequired,3);eq(positions[1].x,0.8);eq(positions[1].sourceKind,"observation")
end)
test("缺交付坐标或目标对应时使用任务区域中心且精确位置优先",function()
    local B,q,s,rows,npcs=fixture();local d=B.Data
    local p=d:Target(q,s);eq(p.map,1);eq(p.x,0.5);eq(p.y,0.5);eq(p.approximate,true);eq(p.objectiveIndex,1)
    eq(next(d:ObjectiveIdentities(q,s)),nil);eq(p.targetId,nil)
    s.quests[1].ready=true;p=d:Target(q,s);eq(p.entityId,9);eq(p.approximate,true)
    npcs[9].spawns={[12]={{20,30}}};p=d:Target(q,s);eq(p.x,0.2);eq(p.approximate,nil)
    s.quests[1].ready=nil;s.quests[1].objectives[1].text="怪物甲：1/3"
    npcs[6].spawns={[12]={{25,35}}};p=d:Target(q,s);eq(p.x,0.25);eq(p.targetId,6)
    C_QuestLog.GetNextWaypoint=function() return 1,0.1,0.2 end
    p=d:Target(q,s);eq(p.x,0.25);eq(p.entityName,"怪物甲")
    local active=s.quests[1]
    active.mapPin={map=1,x=0.7,y=0.8,ready=false}
    p=d:Target(q,s);eq(p.x,0.25);eq(p.entityId,6);eq(p.targetId,6)
    npcs[6].spawns=nil
    p=d:Target(q,s);eq(p.x,0.7);eq(p.entityId,nil);eq(p.targetId,6)
    active.objectives[2]={text="上一步",finished=true}
    eq(d:ObjectiveTargets(q,s)[1].areaOnly,true)
    active.ready=true;p=d:Target(q,s);eq(p.x,0.2);eq(p.entityId,9)
    active.mapPin={map=1,x=0.85,y=0.95,ready=true}
    p=d:Target(q,s);eq(p.x,0.2);eq(p.entityName,"交付者")
    npcs[7].name="另一位交付者";npcs[7].spawns={[12]={{84,95}}};rows.finishedBy={{9,7}}
    p=d:Target(q,s);eq(p.x,0.85);eq(p.entityId,7)
    rows.finishedBy={{9}};npcs[9].waypoints={[12]={{{20,30},{84,95}}}}
    p=d:Target(q,s);eq(p.x,0.85);eq(p.entityId,9)
    active.mapPin.x=0.65;C_QuestLog.GetNextWaypoint=nil
    p=d:Target(q,s);eq(p.sourceKind,"patrol");eq(p.approximate,true)
    local origin=s.position
    active.mapPin=nil;s.position={map=2,x=.1,y=.1}
    npcs[9].waypoints[12]={{{38,42},{84,95}}}
    p=d:Target(q,s);eq(p.x,.38);eq(p.y,.42);eq(p.sourceKind,"patrol")
    s.position=origin
    npcs[9].waypoints[12]={{{20,30},{20.2,30.1}}}
    active.mapPin=nil
    p=d:Target(q,s);eq(p.x,.2);eq(p.entityId,9);eq(p.approximate,nil)
    s.quests={};eq(d:Target(q,s),nil)
    npcs[8].spawns={[12]={{36,41}}};p=d:Target(q,s);eq(p.x,0.36);eq(p.entityId,8)
    q.zoneOrSort=-12;eq(d:AreaTarget(q),nil)
    q.zoneOrSort=99;eq(d:AreaTarget(q),nil)
end)
test("已知实体区域的缺坐标标记优先于任务分类并保留身份",function()
    local B,q,s,rows,npcs=fixture();local d=B.Data
    C_Map.GetMapInfo=function(map) return {mapID=map} end
    d.maps[99]=2;npcs[6].spawns={[99]={{-1,-1}}}
    q.zoneOrSort=-61;s.quests[1].objectives[1].text="怪物甲：1/3"
    s.quests[1].mapPin={map=1,x=0.6,y=0.7,ready=false}
    local p=d:Target(q,s);eq(p.map,2);eq(p.approximate,true);eq(p.targetId,6);eq(p.entityId,6)
    eq(p.label,"区域参考点");eq(#d:EntityPoints(d.db.Npc,6),0)
    s.quests[1].ready=true;s.quests[1].mapPin.ready=true;npcs[9].spawns={[99]={{-1,-1}}}
    p=d:Target(q,s);eq(p.map,2);eq(p.entityId,9);eq(p.approximate,true)
    s.quests={};npcs[8].spawns={[99]={{-1,-1}}}
    eq(d:Target(q,s),nil);eq(d:UnmappedTargetArea(q,s),99)
end)
test("缺地图收件人仍按真实身份归组且不混同发布者或备选收件人",function()
    local B,q,s,rows,npcs=fixture();local d=B.Data
    npcs[9].spawns={[97]={{-1,-1}}};npcs[8].spawns={[12]={{10,20}}}
    local choices={}
    for id=1,2 do
        local quest={id=id,title="同收件人任务",zoneOrSort=12}
        s.quests[id]={ready=id==1,objectives={{text="怪物甲",type="monster"}}}
        local first={kind=id==1 and "turnin" or "objective",questId=id,areaId=id==1 and 97 or nil}
        local stages,complete=B.TaskGuide.Stages(quest,s,d,first)
        eq(complete,false);eq(stages[#stages].position,nil)
        choices[id]={questId=id,stages=stages}
    end
    local groups,byQuest=B.TaskGuide.DeliveryGroups(choices,s)
    eq(#groups,1);eq(groups[1].key,"npc:9");eq(groups[1].title,"交付者");eq(groups[1].ready,1)
    eq(byQuest[1],byQuest[2]);eq(s.completed[1],nil)
    rows.finishedBy={{9,8}};eq(d:Recipient(q),nil)
    npcs[8].friendlyToFaction,npcs[9].friendlyToFaction="H","A"
    npcs[9].spawns={[12]={{90,90}}}
    s.faction="Alliance";eq(d:Target(q,s).entityId,9)
    s.faction="Horde";eq(d:Target(q,s).entityId,8)
    local chosen={entityKind="npc",entityId=8,entityName="发布者"}
    eq(d:Recipient(q,chosen).entityId,8)
    rows.finishedBy={nil,{9}};d.db.Object.Get=function() return "交付对象" end
    eq(d:Recipient(q).entityKind,"object")
    choices[2].stages[#choices[2].stages].recipient=d:Recipient(q)
    eq(#B.TaskGuide.DeliveryGroups(choices,s),0)
    rows.finishedBy={};eq(d:Recipient(q),nil)
end)
test("多来源目标及接交始终优先精确坐标且忽略其他无效标记",function()
    local B,q,s,rows,npcs=fixture();local d=B.Data
    npcs[9].spawns={[12]={{-1,-1}}};npcs[8].spawns={[12]={{90,90}}}
    rows.finishedBy={{9,8}};s.quests[1].ready=true
    local p=d:Target(q,s);eq(p.entityId,8);eq(p.approximate,nil)
    rows.finishedBy={{8,9}};p=d:Target(q,s);eq(p.entityId,8)
    s.quests[1].ready=nil;rows.objectives={nil,nil,{{100}}}
    d.db.Item.Get=function(_,key) if key=="npcDrops" then return {9,8} elseif key=="name" then return "物品" end end
    s.quests[1].objectives={{text="物品",type="item"}}
    p=d:Target(q,s);eq(p.entityId,8);eq(p.targetId,100);eq(p.approximate,nil)
    npcs[9].spawns={[12]={{-1,10}}};eq(#d:EntityPoints(d.db.Npc,9,true),0)
end)
test("物件掉落显示拾取来源和物品，石环附车间位置",function()
    local B,q,s,rows=fixture();local d=B.Data
    local name="玛尔冯的箱子"
    rows.objectives={nil,nil,{{10556}}}
    d.db.Item.Get=function(_,key)
        if key=="class" then return 12 elseif key=="objectDrops" then return {149036} elseif key=="name" then return "石环" end
    end
    d.db.Object.Get=function(_,key)
        if key=="spawns" then return {[12]={{62.5,38.54}}} elseif key=="name" then return name end
    end
    s.quests[1].objectives={{text="0/1 石环",type="item",numFulfilled=0,numRequired=1}}
    local p=d:Target(q,s)
    eq(p.travelHint,"棘齿城车间 · 62.5，38.5\n打开「玛尔冯的箱子」取出石环。")
    eq(p.entityId,149036);eq(p.targetId,10556)
    local class=12
    d.db.Item.Get=function(_,key)
        if key=="class" then return class elseif key=="objectDrops" then return {200} elseif key=="name" then return "钥匙" end
    end
    rows.objectives[3][1][1]=101;name="旧木箱";s.quests[1].objectives[1].text="钥匙"
    eq(d:Target(q,s).travelHint,"从「旧木箱」拾取钥匙。")
    name="钥匙";eq(d:Target(q,s).travelHint,"拾取「钥匙」。")
    class=7;eq(d:Target(q,s).travelHint,nil)
end)
test("购买型任务使用友好商人坐标并保留物品身份和参考阶段阵营",function()
    local B,q,s,rows,npcs=fixture();local d=B.Data
    q.zoneOrSort=-284;s.faction="Alliance";rows.objectives={nil,nil,{{100}}}
    d.db.Item.Get=function(_,key) if key=="vendors" then return {9,8} elseif key=="name" then return "饲料" end end
    npcs[9].friendlyToFaction="H";npcs[9].spawns={[12]={{10,10}}}
    npcs[8].friendlyToFaction="A";npcs[8].spawns={[12]={{20,30}}}
    s.quests[1].objectives={{text="饲料：0/1",type="item",numRequired=1,numFulfilled=0}}
    local p=d:Target(q,s);eq(p.entityId,8);eq(p.targetKind,"item");eq(p.targetId,100)
    eq(p.sourceKind,"vendor");eq(p.x,0.2);eq(p.objectiveIndex,1)
    eq(s.quests[1].ready,nil);eq(s.completed[1],nil)
    B.UI={};assert(loadfile("UI/Main.lua"))("AiLeveling",B)
    local text=B.UI.ActionText({kind="objective",position=p},{})
    assert(text:find("向发布者购买饲料",1,true));assert(not text:find("库存",1,true))
    eq(B.UI.ActionText({kind="turnin",position=p},{}),"交付任务")
    local stages=B.TaskGuide.Stages(q,s,d,{kind="objective",objectiveIndex=1,position=p})
    eq(stages[1].purchase.npcId,8);eq(stages[1].purchase.map,1)
    -- A closer drop source must not suppress the buying alternative.
    npcs[6].spawns={[12]={{1,1}}}
    d.db.Item.Get=function(_,key)
        if key=="vendors" then return {9,8} elseif key=="npcDrops" then return {6} elseif key=="name" then return "饲料" end
    end
    p=d:Target(q,s);eq(p.entityId,6);eq(p.purchase.npcId,8)
    stages=B.TaskGuide.Stages(q,s,d,{kind="objective",objectiveIndex=1,position={map=1,x=0.01,y=0.01,label="客户端任务目标"}})
    eq(stages[1].purchase.npcId,8)
    npcs[6].spawns=nil
    s.quests={};local descriptions,positions=d:ReferenceObjectiveTargets(q,s)
    eq(positions[1].entityId,8);eq(descriptions[1].targetId,100)
    s.faction="Horde";descriptions,positions=d:ReferenceObjectiveTargets(q,s);eq(positions[1].entityId,9)
    s.faction=nil;descriptions,positions=d:ReferenceObjectiveTargets(q,s);eq(positions[1].approximate,true);eq(positions[1].entityId,nil);eq(positions[1].sourceKind,nil)
    npcs[8].friendlyToFaction="AH";descriptions,positions=d:ReferenceObjectiveTargets(q,s);eq(positions[1].entityId,8)
    npcs[8].spawns={[12]={{-1,-1}}};descriptions,positions=d:ReferenceObjectiveTargets(q,s)
    eq(positions[1].approximate,true);eq(positions[1].targetId,100)
end)
test("独立事件地点进入已接和未接规划且保留原生完成事实",function()
    local B,q,s,rows,npcs=fixture();local d=B.Data
    q.zoneOrSort=-141;rows.objectives={};rows.triggerEnd={"Protect Daphne",{[12]={{42,88}}}}
    npcs[8].spawns={[12]={{20,30}}};npcs[9].spawns={[12]={{25,35}}}
    s.quests[1].objectives={{text="保护目标",type="event",finished=false}}
    local p=d:Target(q,s);eq(p.x,0.42);eq(p.sourceKind,"trigger");eq(p.objectiveIndex,1);eq(p.targetId,nil)
    local stages,complete=B.TaskGuide.Stages(q,s,d,{kind="objective",position=p,objectiveIndex=1})
    eq(complete,true);eq(#stages,2);eq(stages[1].position.sourceKind,"trigger")
    eq(s.completed[1],nil);eq(s.quests[1].ready,nil)
    s.quests[1].objectives[1].finished=true;eq(#d:ObjectiveTargets(q,s),0)
    s.quests[1].ready=true;p=d:Target(q,s);eq(p.entityId,9);eq(p.sourceKind,nil)
    s.quests={};stages,complete=B.TaskGuide.Stages(q,s,d,{kind="accept",position=d:Target(q,s)})
    eq(complete,true);eq(#stages,3);eq(stages[2].position.x,0.42);eq(stages[2].targetId,nil)
    s.quests[1]={objectives={}};p=d:Target(q,s);eq(p.sourceKind,"trigger")
    stages,complete=B.TaskGuide.Stages(q,s,d,{kind="objective",position=p});eq(complete,true)
    C_QuestLog.GetNextWaypoint=function() return 1,0.1,0.2 end
    eq(d:Target(q,s).sourceKind,"trigger")
    C_QuestLog.GetNextWaypoint=nil;rows.triggerEnd=nil
    s.quests[1].objectives={{type="event",text="聆听交付者的教诲",finished=false}}
    p=d:Target(q,s);eq(p.entityId,9);eq(p.entityName,"交付者");eq(p.x,0.25);eq(p.targetId,nil)
    s.position=p;p=d:Target(q,s);eq(p.objectiveIndex,1);eq(s.quests[1].ready,nil);eq(s.completed[1],nil)
    rows.triggerEnd={"Event",{[12]={{42,88}}}};eq(d:Target(q,s).sourceKind,"trigger");rows.triggerEnd=nil
    s.quests[1].objectives[1].text="交付者与发布者";eq(d:Target(q,s).entityId,nil)
    s.quests[1].objectives[1].text="聆听交付者";s.quests[1].objectives[1].targetId=6
    eq(d:Target(q,s).entityId,nil);s.quests[1].objectives[1].targetId=nil
    s.quests[1].objectives[1].finished=true;eq(#d:ObjectiveTargets(q,s),0)
end)
test("事件与怪物混合目标保持独立且不猜测多个事件的对应",function()
    local B,q,s,rows,npcs=fixture();local d=B.Data
    rows.objectives={{{6}}};rows.triggerEnd={"Event",{[12]={{42,88}}}}
    npcs[6].spawns={[12]={{10,20}}}
    s.quests[1].objectives={{text="怪物甲",type="monster"},{text="另一语言事件",type="event"}}
    local p=d:ObjectiveTargets(q,s);eq(#p,2);eq(p[1].targetId,6);eq(p[2].sourceKind,"trigger")
    local descriptions,positions=d:ReferenceObjectiveTargets(q,s)
    eq(#descriptions,2);eq(positions[1].targetId,6);eq(positions[2].sourceKind,"trigger")
    s.quests[1].objectives={{text="怪物甲",type="event"}}
    eq(next(d:ObjectiveIdentities(q,s)),nil);eq(d:Target(q,s).sourceKind,"trigger")
    s.quests[1].objectives[2]={text="另一个事件",type="event",finished=true}
    p=d:Target(q,s);eq(p.approximate,true);eq(p.sourceKind,nil)
    s.quests[1].objectives={{text="无对应的怪物",type="monster"},{text="未知目标"}}
    p=d:ObjectiveTargets(q,s);eq(p[1].sourceKind,nil);eq(p[2].sourceKind,nil)
    rows.objectives={};s.quests[1].objectives={{text="无类型事件"}}
    eq(d:Target(q,s).sourceKind,"trigger")
end)
test("单目标特殊坐标修复钓鱼来源并保持目标身份和完成判据",function()
    local B,q,s,rows,npcs=fixture();local d=B.Data
    q.zoneOrSort=-101;rows.objectives={nil,nil,{{100}}}
    d.db.Item.Get=function(_,key) if key=="name" then return "小齿轮" end end
    rows.extraObjectives={{{[12]={{35,44},{60,70}}},20,"Fish",0}}
    s.quests[1].objectives={{text="小齿轮",type="item",numFulfilled=0,numRequired=8}}
    npcs[8].spawns={[12]={{10,20}}};npcs[9].spawns={[12]={{10,20}}}
    local p=d:Target(q,s);eq(p.sourceKind,"extra");eq(p.x,0.35);eq(p.targetId,100);eq(p.objectiveIndex,1)
    local stages,complete=B.TaskGuide.Stages(q,s,d,{kind="objective",position=p,objectiveIndex=1})
    eq(complete,true);eq(stages[1].need,8);eq(stages[1].targetId,100)
    eq(s.completed[1],nil);eq(s.quests[1].ready,nil)
    s.quests[1].objectives[1].finished=true;eq(#d:ObjectiveTargets(q,s),0)
    s.quests={};local descriptions,positions=d:ReferenceObjectiveTargets(q,s)
    eq(positions[1].sourceKind,"extra");eq(descriptions[1].targetId,100)
    stages,complete=B.TaskGuide.Stages(q,s,d,{kind="accept",position=d:Target(q,s)})
    eq(complete,true);eq(stages[2].position.sourceKind,"extra")
end)
test("特殊实体按明确目标序号定位且多个说明不合并为单一目标",function()
    local B,q,s,rows,npcs=fixture();local d=B.Data
    rows.extraObjectives={{nil,4,"Use first",1,{{"object",100}}},{nil,4,"Use second",2,{{"monster",8}}}}
    d.db.Object.Get=function(id,key) if key=="spawns" then return {[12]={{40,60}}} end end
    npcs[8].spawns={[12]={{20,30}}}
    s.quests[1].objectives={{text="怪物甲",type="monster"},{text="怪物乙",type="monster"}}
    local p=d:ObjectiveTargets(q,s);eq(p[1].entityId,100);eq(p[1].targetId,6);eq(p[2].entityId,8);eq(p[2].targetId,7)
    s.quests[1].objectives[1].finished=true;p=d:ObjectiveTargets(q,s);eq(#p,1);eq(p[1].objectiveIndex,2)
    rows.extraObjectives[2][4]=1;s.quests[1].objectives[1].finished=false
    p=d:ObjectiveTargets(q,s);eq(p[1].approximate,true);eq(p[1].sourceKind,nil)
    rows.extraObjectives[1][4]=0;rows.extraObjectives[2][4]=0;s.quests[1].objectives[2]=nil
    eq(d:Target(q,s).sourceKind,nil)
    rows.extraObjectives={{{[12]={{-1,-1,1},{101,10}}},20,"invalid",1}}
    eq(d:Target(q,s).sourceKind,nil)
    rows.extraObjectives={{nil,4,"use",1,{{"monster",8}}}}
    npcs[6].spawns={[12]={{10,15}}};p=d:Target(q,s);eq(p.entityId,6);eq(p.sourceKind,nil)
end)
test("参考特殊目标尊重数据库顺序修正并隔离格式不全的序号",function()
    local B,q,s,rows=fixture();local d=B.Data
    rows.objectives={{{6}},nil,{{100}}};d.db.Item.Get=function(_,key) if key=="name" then return "物品" end end
    rows.extraObjectives={{{[12]={{40,60}}},20,"item",1},{{[12]={{20,30}}},4,"npc",2}}
    d.db.ObjectiveFirst={itemObjectiveFirst={[1]=true}}
    local descriptions,p=d:ReferenceObjectiveTargets(q,s)
    eq(descriptions[1].targetKind,"item");eq(p[1].x,0.4);eq(p[1].targetId,100);eq(p[2].targetId,6)
    rows.objectives[4]={99};descriptions,p=d:ReferenceObjectiveTargets(q,s)
    eq(p[1].sourceKind,nil);eq(p[1].approximate,true)
    rows.objectives[4]=nil;rows.triggerEnd={"event",{[12]={{70,80}}}}
    d.db.ObjectiveFirst.eventObjectiveFirst={[1]=true}
    descriptions,p=d:ReferenceObjectiveTargets(q,s);eq(descriptions[1].type,"event");eq(p[1].sourceKind,"trigger")
end)
test("计数目标选最近可用实体并保留独立目标身份和日志进度",function()
    local B,q,s,rows,npcs=fixture();local d=B.Data
    rows.objectives={[5]={{{6,7},100}}};npcs[100]={name="共同计数"}
    npcs[6].spawns={[12]={{70,80}}};npcs[7].spawns={[12]={{20,30}}}
    s.quests[1].objectives={{text="不同语言计数",type="monster",numRequired=8,numFulfilled=2}}
    local p=d:Target(q,s);eq(p.entityId,7);eq(p.targetId,100);eq(p.targetKind,"killcredit")
    s.objectiveTargets={}
    eq(d:ObjectiveTargets(q,s)[1].entityId,7)
    eq(d:ObjectiveTargets(q,s,6)[1].entityId,6)
    eq(d:ObjectiveTargets(q,s)[1].entityId,7)
    s.objectiveTargets=nil
    local stages=B.TaskGuide.Stages(q,s,d,{kind="objective",position=p,objectiveIndex=1})
    eq(stages[1].targetKind,"killcredit");eq(stages[1].need,8);eq(stages[1].have,2)
    eq(s.quests[1].ready,nil);eq(s.completed[1],nil)
    s.position={map=1,x=0.7,y=0.8};eq(d:Target(q,s).entityId,6)
    npcs[6].spawns={[12]={{-1,-1}}};eq(d:Target(q,s).entityId,7)
    npcs[7].spawns=nil;p=d:Target(q,s);eq(p.entityId,6);eq(p.approximate,true)
    s.quests[1].objectives[1].finished=true;eq(#d:ObjectiveTargets(q,s),0)
    s.quests[1].ready=true;eq(d:Target(q,s).entityId,9)
end)
test("计数目标混合顺序和别名匹配不将每种实体展开成独立任务",function()
    local B,q,s,rows,npcs=fixture();local d=B.Data
    rows.objectives={[1]={{8}},[5]={{{6,7},100,"特殊行动"}}};npcs[100]={name="共同计数"}
    npcs[6].spawns={[12]={{20,30}}};npcs[7].spawns={[12]={{40,50}}}
    d.db.ObjectiveFirst={killCreditObjectiveFirst={[1]=true}}
    local descriptions,p,complex=d:ReferenceObjectiveTargets(q,s)
    eq(complex,false);eq(#descriptions,2);eq(descriptions[1].targetId,100);eq(p[1].entityId,6)
    s.quests[1].objectives={{text="怪物乙：2/8",type="monster"},{text="发布者",type="monster"}}
    local ids=d:ObjectiveIdentities(q,s);eq(ids[1].id,100);eq(ids[2].id,8)
    s.quests[1].objectives[1].text="特殊行动：2/8";eq(d:ObjectiveIdentities(q,s)[1].id,100)
    s.quests[1].objectives[1]={targetId=7,targetKind="npc",type="monster"};eq(d:ObjectiveIdentities(q,s)[1].id,100)
    s.quests[1].objectives[1].targetId=999;eq(d:ObjectiveIdentities(q,s)[1],nil)
    rows.objectives[5][2]={{7},101};npcs[101]={name="另一计数"}
    s.quests[1].objectives[1]={text="怪物乙：2/8",type="monster"};eq(d:ObjectiveIdentities(q,s)[1],nil)
end)
test("单项护送计数保留事件说明并与独立事件和物品目标隔离",function()
    local B,q,s,rows,npcs=fixture();local d=B.Data
    rows.objectives={[5]={{{6,7},100}}};npcs[100]={name="护送完成"};npcs[6].spawns={[12]={{20,30}}}
    s.quests[1].objectives={{text="护送到达",type="event"}}
    local p=d:Target(q,s);eq(p.targetKind,"killcredit");eq(p.entityId,6)
    s.quests[1].objectives[1].type="item";eq(next(d:ObjectiveIdentities(q,s)),nil)
    s.quests[1].objectives[1].type="event";rows.triggerEnd={"separate",{[12]={{40,50}}}}
    eq(next(d:ObjectiveIdentities(q,s)),nil);eq(d:Target(q,s).sourceKind,"trigger")
    s.quests[1].objectives[1].type="monster";eq(next(d:ObjectiveIdentities(q,s)),nil)
end)
test("已展开计数目标允许特殊序号定位而声望格式不全仍隔离",function()
    local B,q,s,rows,npcs=fixture();local d=B.Data
    rows.objectives={[1]={{8}},[5]={{{6,7},100}}};npcs[100]={name="共同计数"}
    d.db.ObjectiveFirst={killCreditObjectiveFirst={[1]=true}}
    rows.extraObjectives={{{[12]={{40,60}}},3,"target",1}}
    local descriptions,p,complex=d:ReferenceObjectiveTargets(q,s)
    eq(complex,false);eq(p[1].sourceKind,"extra");eq(p[1].targetId,100)
    rows.objectives[4]={99};descriptions,p,complex=d:ReferenceObjectiveTargets(q,s)
    eq(complex,true);eq(p[1].sourceKind,nil);eq(p[1].approximate,true)
end)
test("声望目标展开具体门槛且已满足时省去参考步骤而不写入完成",function()
    local B,q,s,rows=fixture();local d=B.Data
    rows.objectives={[4]={72,3000}};s.quests={};s.reputations={[72]=2999}
    C_Reputation={GetFactionDataByID=function() return {name="暴风城",currentStanding=2999} end}
    local descriptions,p,complex=d:ReferenceObjectiveTargets(q,s)
    eq(complex,false);eq(#descriptions,1);eq(descriptions[1].text,"暴风城声望达到友善")
    eq(descriptions[1].finished,false);eq(p[1].targetKind,"reputation");eq(p[1].targetId,72)
    local stages=B.TaskGuide.Stages(q,s,d,{kind="accept",position=d:Target(q,s)})
    eq(#stages,3);eq(stages[2].have,2999);eq(stages[2].need,3000)
    s.reputations[72]=3000;descriptions,p=d:ReferenceObjectiveTargets(q,s)
    eq(descriptions[1].finished,true);eq(next(p),nil)
    stages=B.TaskGuide.Stages(q,s,d,{kind="accept",position=d:Target(q,s)})
    eq(#stages,2);eq(stages[2].kind,"turnin");eq(s.completed[1],nil);eq(s.quests[1],nil)
    s.reputations={};descriptions=d:ReferenceObjectiveTargets(q,s);eq(descriptions[1].finished,false)
    eq(descriptions[1].numFulfilled,nil)
end)
test("已接声望以日志完成为准且不会把阵营ID当物品来源",function()
    local B,q,s,rows=fixture();local d=B.Data
    rows.objectives={[4]={72,3000}};s.reputations={[72]=4000}
    C_Reputation={GetFactionDataByID=function() return {name="暴风城"} end}
    d.db.Item.Get=function() error("声望不能查物品掉落") end
    s.quests[1].objectives={{text="暴风城声望",type="reputation",numRequired=3000,numFulfilled=2999,finished=false}}
    local p=d:Target(q,s);eq(p.targetId,72);eq(p.approximate,true)
    local stages=B.TaskGuide.Stages(q,s,d,{kind="objective",position=p,objectiveIndex=1})
    eq(stages[1].have,2999);eq(s.quests[1].ready,nil)
    s.quests[1].objectives[1].type="item";eq(next(d:ObjectiveIdentities(q,s)),nil)
    s.quests[1].objectives[1].type="reputation";s.quests[1].objectives[1].finished=true
    eq(#d:ObjectiveTargets(q,s),0)
    s.quests[1].ready=true;eq(d:Target(q,s).entityId,9)
end)
test("混合声望目标保持序号并使用明确特殊目标实体",function()
    local B,q,s,rows,npcs=fixture();local d=B.Data
    rows.objectives={[1]={{6}},[4]={72,3000}}
    rows.extraObjectives={{nil,1,"Gain reputation",2,{{"monster",7}}}}
    npcs[6].spawns={[12]={{20,30}}};npcs[7].spawns={[12]={{40,50}}}
    s.quests={};s.reputations={[72]=1000}
    local descriptions,p,complex=d:ReferenceObjectiveTargets(q,s)
    eq(complex,false);eq(#descriptions,2);eq(p[2].entityId,7);eq(p[2].targetId,72)
    eq(p[2].targetKind,"reputation");eq(p[2].sourceKind,"extra")
    s.reputations[72]=3000;descriptions,p=d:ReferenceObjectiveTargets(q,s)
    eq(#descriptions,2);eq(descriptions[2].finished,true);eq(p[2],nil);eq(p[1].targetId,6)
end)
test("施法目标分开展示和匹配且学会法术不推定施法完成",function()
    local B,q,s,rows=fixture();local d=B.Data
    rows.objectives={[6]={{100,nil,777},{101}}}
    C_Spell={GetSpellName=function(id) return id==100 and "缓落术" or "影遁" end}
    d.db.Item.Get=function() error("施法地点不能用法术物品的掉落地点") end
    s.quests={};s.spells={[100]=true,[101]=true}
    local descriptions,p,complex=d:ReferenceObjectiveTargets(q,s)
    eq(complex,false);eq(#descriptions,2);eq(descriptions[1].text,"按任务要求施放缓落术")
    eq(descriptions[1].finished,false);eq(p[1].targetKind,"spell");eq(p[1].targetId,100)
    s.quests[1]={objectives={{text="影遁：0/1",type="spell"},{text="缓落术：0/1",type="spell"}}}
    local ids=d:ObjectiveIdentities(q,s);eq(ids[1].id,101);eq(ids[2].id,100)
    s.quests[1].objectives[1].type="event";eq(d:ObjectiveIdentities(q,s)[1].id,101)
    s.quests[1].objectives[1].finished=true;p=d:ObjectiveTargets(q,s);eq(#p,1);eq(p[1].objectiveIndex,2)
    eq(s.completed[1],nil);eq(s.quests[1].ready,nil)
    C_Spell=nil;descriptions=d:ReferenceObjectiveTargets(q,s);eq(descriptions[1].text,"按任务日志施放指定法术")
end)
test("职业种族分类施法目标用发布者区域中心兜底并保留原生坐标优先",function()
    local B,q,s,rows,npcs=fixture();local d=B.Data
    rows.objectives={[6]={{100},{101}}};q.zoneOrSort=-261
    npcs[8].spawns={[12]={{20,30}}}
    local descriptions,p=d:ReferenceObjectiveTargets(q,s)
    eq(#descriptions,2);eq(p[1].map,1);eq(p[1].x,0.5);eq(p[1].approximate,true);eq(p[2].targetId,101)
    s.quests[1].objectives=descriptions
    C_QuestLog.GetNextWaypoint=function() return 1,0.2,0.3 end
    eq(d:Target(q,s).label,"客户端任务目标")
    C_QuestLog.GetNextWaypoint=nil;rows.extraObjectives={{{[12]={{60,70}}},4,"cast",1}}
    p=d:ObjectiveTargets(q,s);eq(p[1].x,0.6);eq(p[1].approximate,nil);eq(p[2].x,0.5)
    rows.extraObjectives[1][1]={[96]={{60,70}}}
    p=d:ObjectiveTargets(q,s);eq(#p,1);eq(p[1].objectiveIndex,2)
    eq(d:UnmappedTargetArea(q,s,1),96)
    local stages,complete=B.TaskGuide.Stages(q,s,d,{kind="objective",areaId=96,objectiveIndex=1})
    eq(complete,false);eq(stages[1].areaId,96);eq(stages[1].position,nil)
    local _,positions,_,areas=d:ReferenceObjectiveTargets(q,s)
    eq(positions[1],nil);eq(areas[1],96);eq(positions[2].x,0.5)
end)
test("施法前置顺序修正保留原目标索引且同名匹配不猜测",function()
    local B,q,s,rows=fixture();local d=B.Data
    rows.objectives={[1]={{6}},[6]={{100},{101}}}
    d.db.ObjectiveFirst={spellObjectiveFirst={[1]=true}}
    rows.extraObjectives={{{[12]={{40,50}}},4,"cast",1}}
    local descriptions,p=d:ReferenceObjectiveTargets(q,s)
    eq(descriptions[1].targetId,101);eq(descriptions[2].targetId,100);eq(descriptions[3].targetId,6)
    eq(p[1].sourceKind,"extra");eq(p[1].targetKind,"spell")
    C_Spell={GetSpellName=function() return "同名法术" end}
    s.quests[1].objectives={{text="同名法术",type="spell"}};eq(next(d:ObjectiveIdentities(q,s)),nil)
    s.quests[1].objectives[1].targetKind="spell";s.quests[1].objectives[1].targetId=101
    eq(d:ObjectiveIdentities(q,s)[1].id,101)
end)
test("缺UI地图的事件保留实际区域并排除已完成和多事件歧义",function()
    local B,q,s,rows,npcs=fixture();local d=B.Data;q.zoneOrSort=99;rows.objectives={}
    rows.triggerEnd={"event",{[99]={{-1,-1}}}};s.quests[1].objectives={{text="事件",type="event"}}
    eq(d:Target(q,s),nil);local area,index=d:UnmappedTargetArea(q,s);eq(area,99);eq(index,1)
    s.quests[1].objectives[1].type=nil;eq(d:UnmappedTargetArea(q,s),99)
    s.quests[1].objectives[1].type="event";s.quests[1].objectives[1].finished=true;eq(d:UnmappedTargetArea(q,s),nil)
    s.quests[1].objectives[1].finished=false;s.quests[1].objectives[2]={type="event",finished=true}
    eq(d:UnmappedTargetArea(q,s),nil)
    s.quests[1].objectives={};eq(d:UnmappedTargetArea(q,s),99)
    rows.triggerEnd[2][98]={{20,30}};eq(d:UnmappedTargetArea(q,s),nil)
    rows.triggerEnd[2]={[99]={{-1,-1,1},{101,1}}};eq(d:UnmappedTargetArea(q,s),nil)
    rows.triggerEnd[2]={[12]={{20,30}}};eq(d:UnmappedTargetArea(q,s),nil)
    rows.triggerEnd=nil;npcs[9].spawns={[98]={{-1,-1}}}
    s.quests[1].objectives={{type="event",text="聆听交付者"}}
    eq(d:Target(q,s),nil);area,index=d:UnmappedTargetArea(q,s);eq(area,98);eq(index,1)
end)
test("缺地图的接交和实体目标按实际来源区域解析且不猜任务分类",function()
    local B,q,s,rows,npcs=fixture();local d=B.Data;q.zoneOrSort=99
    npcs[8].spawns={[98]={{20,30}}};npcs[9].spawns={[97]={{-1,-1}}};npcs[6].spawns={[96]={{30,40}}}
    s.quests={};eq(d:UnmappedTargetArea(q,s),98)
    s.quests[1]={ready=true,objectives={}};eq(d:UnmappedTargetArea(q,s),97)
    s.quests[1]={objectives={{text="怪物甲",type="monster"}}}
    local area,index=d:UnmappedTargetArea(q,s);eq(area,96);eq(index,1)
    s.quests[1].objectives[1].text="无法对应";eq(d:UnmappedTargetArea(q,s),nil)
    rows.objectives={[5]={{{6,7},100}}};npcs[7].spawns={[96]={{50,60}}}
    eq(d:UnmappedTargetArea(q,s),96)
    npcs[7].spawns={[95]={{50,60}}};eq(d:UnmappedTargetArea(q,s),nil)
    npcs[7].spawns={[12]={{50,60}}};eq(d:UnmappedTargetArea(q,s),nil)
    local mine={instanceId=90,areas={97,98}}
    B.Dungeon={};B.DungeonCatalog={entries={["reference:90"]=mine}}
    assert(loadfile("Planner/DungeonTasks.lua"))("AiLeveling",B)
    q.zoneOrSort=12;s.quests={};npcs[8].spawns={[97]={{-1,-1}},[98]={{-1,-1}}}
    eq(d:Target(q,s),nil);eq(d:UnmappedTargetArea(q,s),97)
    mine.areas={98};eq(d:UnmappedTargetArea(q,s),nil)
    rows.objectives={[3]={{9308}}}
    d.db.Item.Get=function(_,key) if key=="npcDrops" then return {7,8} end end
    s.quests[1]={objectives={{type="item",targetKind="item",targetId=9308}}}
    eq(d:Target(q,s).entityId,7)
    s.inInstance,s.instanceId=true,90
    C_QuestLog.GetNextWaypoint=function() return 1,0.5,0.5 end
    eq(d:Target(q,s),nil);eq(d:UnmappedTargetArea(q,s),98)
    mine.areas={97,98}
    s.quests[1]={ready=true,mapPin={map=1,x=0.5,y=0.5,ready=true}}
    C_QuestLog.ReadyForTurnIn=function() return true end
    eq(d:Target(q,s),nil);eq(d:UnmappedTargetArea(q,s),97)
    s.inInstance,s.instanceId=false,nil
    eq(d:Target(q,s),nil);eq(d:UnmappedTargetArea(q,s),97)
end)
test("副本目标缺地图时不退回野外分类中心且逐目标保留区域",function()
    local B,q,s,rows,npcs=fixture();local d=B.Data
    npcs[6].spawns={[96]={{20,30}}};npcs[7].spawns={[97]={{30,40}}}
    npcs[9].spawns={[12]={{20,20}}}
    s.quests[1].objectives={{text="怪物甲",type="monster"},{text="怪物乙",type="monster"}}
    eq(d:Target(q,s),nil);eq(#d:ObjectiveTargets(q,s),0)
    eq(d:UnmappedTargetArea(q,s,1),96);eq(d:UnmappedTargetArea(q,s,2),97)
    eq(d:UnmappedTargetArea(q,s,3),nil)
    local stages,complete=B.TaskGuide.Stages(q,s,d,{kind="objective",questId=1,areaId=96,objectiveIndex=1})
    eq(complete,false);eq(#stages,3);eq(stages[1].areaId,96);eq(stages[2].areaId,97)
    eq(stages[1].position,nil);eq(stages[2].position,nil);eq(stages[3].position.x,0.2)
    eq(B.TaskGuide.Timing(s.position,{stages=stages,stagesComplete=complete},s,B.Navigation).seconds,nil)
    npcs[7].spawns={[12]={{30,40}}}
    local p=d:Target(q,s);eq(p.objectiveIndex,2);eq(p.x,0.3)
    s.quests[1].objectives[2].finished=true;eq(d:Target(q,s),nil)
    eq(d:UnmappedTargetArea(q,s,2),nil);eq(s.quests[1].objectives[1].finished,nil)
end)
test("缺地图接交与未接任务的未来目标优先保留各自实际区域",function()
    local B,q,s,rows,npcs=fixture();local d=B.Data
    npcs[8].spawns={[98]={{20,30}}};npcs[9].spawns={[97]={{-1,-1}}}
    npcs[6].spawns={[96]={{20,30}}};npcs[7].spawns={[12]={{30,40}}}
    s.quests={};eq(d:Target(q,s),nil)
    local descriptions,positions,complex,areas=d:ReferenceObjectiveTargets(q,s)
    eq(positions[1],nil);eq(areas[1],96);eq(positions[2].x,0.3)
    local stages,complete=B.TaskGuide.Stages(q,s,d,{kind="accept",questId=1,areaId=98})
    eq(complete,false);eq(#stages,4);eq(stages[1].areaId,98);eq(stages[2].areaId,96)
    eq(stages[2].position,nil);eq(stages[3].position.x,0.3);eq(stages[4].areaId,97);eq(stages[4].position,nil)
    eq(s.quests[1],nil)
    s.quests[1]={ready=true,objectives={}};eq(d:Target(q,s),nil)
    npcs[9].spawns={[12]={{10,20}}};eq(d:Target(q,s).x,0.1)
    s.quests={};rows.startedBy={nil,nil,{100}}
    d.db.Item.Get=function(_,key) if key=="objectDrops" then return {200} end end
    d.db.Object.Get=function(_,key) if key=="spawns" then return {[98]={{-1,-1}}} end end
    eq(d:Target(q,s),nil);eq(d:UnmappedTargetArea(q,s),98)
    s.bags[100]=1;eq(d:Target(q,s).startItemId,100);eq(d:UnmappedTargetArea(q,s),nil)
    local previous=s.position;s.position=nil
    local point,_,item=d:Target(q,s);eq(point,nil);eq(item.held,true);eq(item.id,100)
    s.position=previous
    s.bags[100]=nil;rows.startedBy={};rows.finishedBy={}
    s.clientVersion,s.clientBuild="1.60.1","70862"
    B.DungeonCatalog={version="1.60.1",build="70862",objectiveAreas={[1]={accept=98,turnin=98}}}
    eq(d:UnmappedTargetArea(q,s),98);s.quests[1]={ready=true};eq(d:UnmappedTargetArea(q,s),98)

end)
test("缺地图的物品来源保留友好商人并拒绝跨区域歧义",function()
    local B,q,s,rows,npcs=fixture();local d=B.Data;q.zoneOrSort=-1
    rows.objectives={[3]={{100}}};s.faction="Alliance";s.quests[1].objectives={{text="物品",type="item"}}
    d.db.Item.Get=function(_,key) if key=="vendors" then return {8,9} elseif key=="name" then return "物品" end end
    npcs[8].spawns={[98]={{20,30}}};npcs[8].friendlyToFaction="A"
    npcs[9].spawns={[97]={{20,30}}};npcs[9].friendlyToFaction="H"
    eq(d:UnmappedTargetArea(q,s),98);s.faction="Horde";eq(d:UnmappedTargetArea(q,s),97)
    npcs[8].friendlyToFaction="AH";eq(d:UnmappedTargetArea(q,s),nil)
end)
test("缺来源且副本无地图时沿用任务区域但不覆盖已知来源歧义",function()
    local B,q,s,rows,npcs=fixture();local d=B.Data;q.zoneOrSort=99
    rows.objectives={[3]={{100}}};s.quests[1].objectives={{text="宝石",type="item"}}
    d.db.Item.Get=function(_,key) if key=="name" then return "宝石" end end
    local area,index=d:UnmappedTargetArea(q,s);eq(area,99);eq(index,1)
    s.quests[1].objectives[1].finished=true;eq(d:UnmappedTargetArea(q,s),nil)
    s.quests[1].objectives[1].finished=false;q.zoneOrSort=-99;eq(d:UnmappedTargetArea(q,s),nil)
    q.zoneOrSort=12;eq(d:UnmappedTargetArea(q,s),nil);q.zoneOrSort=99
    d.db.Item.Get=function(_,key) if key=="npcDrops" then return {6,7} elseif key=="name" then return "宝石" end end
    npcs[6].spawns={[97]={{-1,-1}}};npcs[7].spawns={[98]={{-1,-1}}}
    eq(d:UnmappedTargetArea(q,s),nil)
    npcs[7].spawns={[97]={{-1,-1}}};eq(d:UnmappedTargetArea(q,s),97)
end)
test("特殊目标无地图时保留具体来源区域和原序号",function()
    local B,q,s,rows,npcs=fixture();local d=B.Data;q.zoneOrSort=99
    rows.objectives={[3]={{100}}};s.quests[1].objectives={{text="宝石",type="item"}}
    d.db.Item.Get=function(_,key) if key=="name" then return "宝石" end end
    rows.extraObjectives={{{[98]={{20,30}}},4,"取物",1}}
    eq(d:UnmappedTargetArea(q,s),98)
    s.quests[1].objectives[1].text="日志不同名";rows.objectives={[3]={{100},{101}}}
    eq(next(d:ObjectiveIdentities(q,s)),nil);eq(d:UnmappedTargetArea(q,s),98)
    rows.extraObjectives[2]=rows.extraObjectives[1];eq(d:UnmappedTargetArea(q,s),nil)
    rows.extraObjectives[2]=nil
    rows.extraObjectives={{nil,4,"取物",1,{{"monster",6}}}};npcs[6].spawns={[97]={{-1,-1}}}
    eq(d:UnmappedTargetArea(q,s),97)
    rows.extraObjectives[1][1]={[98]={{20,30}}};eq(d:UnmappedTargetArea(q,s),nil)
    rows.extraObjectives[1][1]={[12]={{20,30}}};eq(d:UnmappedTargetArea(q,s),nil)
    s.quests[1].objectives[1].finished=true;eq(d:UnmappedTargetArea(q,s),nil)
end)
test("区域中心覆盖全部未匹配目标和额外要求并参与完整移动比较",function()
    local B,q,s,rows=fixture();local d=B.Data
    s.quests[1].objectives[2]={text="另一项未匹配目标",numRequired=2,numFulfilled=0}
    local first={kind="objective",questId=1,position=d:Target(q,s)};first.objectiveIndex=first.position.objectiveIndex
    local stages,complete=B.TaskGuide.Stages(q,s,d,first)
    eq(complete,true);eq(#stages,3);eq(stages[1].need,3);eq(stages[2].need,2)
    for _,stage in ipairs(stages) do eq(stage.position.approximate,true) end
    local timing=B.TaskGuide.Timing(s.position,{stages=stages,stagesComplete=complete},s,B.Navigation)
    assert(timing.seconds>0);eq(s.quests[1].ready,nil);eq(s.completed[1],nil)
    B.Eligibility=A.Eligibility;assert(loadfile("Planner/Planner.lua"))("AiLeveling",B)
    d.GetQuest=function() return q end
    local candidates=B.Planner.TaskChoices(s,d,{1})
    eq(candidates[1].stagesComplete,true);assert(candidates[1].timing.seconds>0)
    local choices={{questId=1,stages=stages},{questId=2,stages={{kind="turnin",position=d:Target(q,{quests={[1]={ready=true}},completed={},position=s.position})}}}}
    s.quests[2]={};local groups=B.TaskGuide.DeliveryGroups(choices,s);eq(#groups,1)
    choices[2].stages[1].position.entityId=10;groups=B.TaskGuide.DeliveryGroups(choices,s);eq(#groups,0)
    s.quests={};rows.objectives={nil,nil,nil,{1}}
    stages,complete=B.TaskGuide.Stages(q,s,d,{kind="accept",position=d:Target(q,s)})
    eq(complete,false);eq(stages[1].position,nil);eq(#stages,3);eq(stages[2].position.approximate,true)
    rows.objectives={};stages,complete=B.TaskGuide.Stages(q,s,d,{kind="accept",position=d:Target(q,s)})
    eq(complete,false);eq(stages[1].position,nil);eq(#stages,3)
end)
test("职业分类缺目标位置时沿用发布者区域中心并保持真实目标身份",function()
    local B,q,s,rows,npcs=fixture();local d=B.Data
    q.zoneOrSort=-81;npcs[8].spawns={[12]={{20,30}}}
    local p=d:Target(q,s);assert(p);eq(p.map,1);eq(p.x,0.5);eq(p.y,0.5)
    eq(p.approximate,true);eq(p.entityId,nil);eq(p.objectiveIndex,1)
    s.quests[1].objectives={{text="怪物甲",type="monster"}}
    p=d:Target(q,s);eq(p.targetId,6);eq(p.entityId,nil)
    s.quests[1].objectives={};p=d:Target(q,s);eq(p.x,0.5)
    eq(s.quests[1].ready,nil);eq(s.completed[1],nil)
end)
test("发布者区域兜底覆盖参考阶段但不覆盖已知缺图目标或原生坐标",function()
    local B,q,s,rows,npcs=fixture();local d=B.Data
    q.zoneOrSort=-81;npcs[8].spawns={[12]={{20,30}}}
    rows.objectives={};s.quests={}
    local stages,complete=B.TaskGuide.Stages(q,s,d,{kind="accept",position=d:Target(q,s)})
    eq(complete,true);eq(#stages,3);eq(stages[2].position.x,0.5);eq(stages[3].position.entityId,9)
    s.quests[1]={objectives={{text="怪物甲",type="monster"}}};rows.objectives={{{6}}}
    npcs[6].spawns={[97]={{-1,-1}}};eq(d:Target(q,s),nil);eq(d:UnmappedTargetArea(q,s),97)
    C_QuestLog.GetNextWaypoint=function() return 1,0.1,0.2 end
    eq(d:Target(q,s).x,0.1);C_QuestLog.GetNextWaypoint=nil
    npcs[6].spawns=nil;npcs[8].spawns=nil;eq(d:Target(q,s),nil)
    npcs[8].spawns={[12]={{20,30}}};q.zoneOrSort=97;eq(d:Target(q,s),nil)
    -- Same-build quest text identifies this objective's dungeon even when all provider placements are absent.
    q.zoneOrSort=0;s.clientVersion,s.clientBuild="1.60.1","70862"
    B.DungeonCatalog={version="1.60.1",build="70862",objectiveAreas={[1]={["npc:6"]=97}}}
    eq(d:UnmappedTargetArea(q,s),97);eq(d:Target(q,s),nil)
    s.quests[1].ready=true;rows.finishedBy={};rows.startedBy={}
    C_QuestLog.GetNextWaypoint=function() return 1,0.8,0.9 end
    C_QuestLog.ReadyForTurnIn=function() return false end
    eq(d:Target(q,s),nil)
    C_QuestLog.ReadyForTurnIn=function() return true end
    local p=d:Target(q,s);eq(p.x,0.8);eq(p.y,0.9);eq(p.entityId,nil)
    eq(s.completed[1],nil)
end)
test("锻造门槛冲突时目录可预览，现场接取优先",function()
    local q={id=7653,requiredSkill={164,243},previewSkillRank=240}
    local state={level=60,skills={},quests={},completed={},completionKnown=true}
    for _,rank in ipairs({239,240,242,243,265}) do
        state.skills[164]=rank
        eq(A.Eligibility.Qualifications(q,state,"preview"),rank>=240)
        eq(A.Eligibility.Qualifications(q,state,"pin"),rank>=243)
    end
    state.skills[164]=241
    state.questOffers={[14624]={[7653]=true}}
    eq(A.Eligibility.Check(q,state),true)
end)
test("两阵营的战马审判在通灵学院做，完成后释放目标",function()
    local B=fixture()
    for _,step in ipairs({{7647,18799},{97185,276783}}) do
        local objective={type="item",targetId=step[2],finished=false}
        local state={quests={[step[1]]={objectives={objective}}}}
        local action=B.Data:DungeonObjectiveStep(step[1],state)
        eq(action.area,2057);eq(action.index,1)
        assert(action.text:find("水晶球"))
        objective.finished=true
        eq(B.Data:DungeonObjectiveStep(step[1],state),nil)
    end
end)
C_Map,C_QuestLog=savedMap,savedQuest
C_Reputation,C_Spell=savedReputation,savedSpell
end
