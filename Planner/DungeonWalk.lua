local _,A=...
local D=A.Dungeon

-- Directions cover the approach after reaching the catalog's outdoor map pin.
local approaches={
    [33]="银松森林 · 从焚木村上坡穿过影牙城堡大门。进本到牢房找囚犯开门，再穿过庭院。",
    [34]="暴风城 · 从运河边的监狱入口下楼。大厅两翼是不同牢区，按任务目标清理。",
    [36]="西部荒野 · 从月溪镇进矿洞，沿矿道下行进入死亡矿井，再向铸造厂和码头推进。",
    [43]="贫瘠之地 · 从甜水绿洲的骷髅山洞进去。洞外上层有任务发布者，进本前先核对接取清单。",
    [47]="贫瘠之地南部 · 进入剃刀沼泽的荆棘通道，按任务安排分岔。",
    [48]="灰谷 · 从佐拉姆海岸的遗迹入水，潜过水下通道进入黑暗深渊。",
    [70]="荒芜之地 · 从北部挖掘场的正门进入奥达曼，沿矿道去矮人营地和遗迹大厅。",
    [90]="丹莫罗 · 从诺莫瑞根正门乘升降梯下去，走主入口进本。",
    [109]="悲伤沼泽 · 游到泪水之池中央，从水下遗迹沿楼梯进入神庙。下层祭坛和上层圣所是不同支线。",
    [129]="贫瘠之地南部 · 从高地一侧的荆棘入口进本，沿坡道向上层推进。",
    [189]="提瑞斯法林地 · 从血色修道院庭院选择任务所在的翼。",
    [209]="塔纳利斯 · 从地图西北的沙地城门进入祖尔法拉克。",
    [229]="黑石山 · 从山内通往黑石塔的高处平台进入，再在入口大厅选择上层或下层。",
    [230]="黑石山 · 沿中央锁链下到采石场，经矿道进入黑石深渊。禁闭室、竞技场和皇宫可以分别安排。",
    [289]="西瘟疫之地 · 到凯尔达隆岛，从建筑内下楼进入通灵学院。",
    [329]="东瘟疫之地 · 血色区从正门进入，亡灵区可从后门进入；后门需先具备通行条件。",
    [389]="奥格瑞玛 · 在暗影裂口底部进入怒焰裂谷。",
    [429]="菲拉斯 · 从厄运之槌庭院选择东、西或北区，分别检查门禁。",
    [2959]="奥特兰克山脉 · 到达拉然外的下水道入口，先核对入口处的任务再进城。",
    [2998]="湿地 · 从维尔加挖掘场进入，沿途先找失踪人员，拿到回信后再安排出本。",
    [2999]="提瑞斯法林地 · 从洛丹伦废墟的入口进入，按当前任务检查调查点和首领。",
    [3065]="铁炉堡 · 从城内入口进入领主大厅，先检查本内可接的任务。",
}
local library={[1951]=true,[1049]=true,[1050]=true,[1160]=true,[96800]=true}
-- Special interactions are attached to the objective phase only. Source identities
-- and live quest text further specialize multi-objective quests below.
local interactions={
    [971]="到黑暗深渊水域搜寻箱中的洛迦里斯手稿。",
    [3525]="找到贝尼斯特拉兹，和他交谈开始护送，到神像处守住他直到仪式结束。",
    [2770]="到水池边用祖尔法拉克之槌敲锣，击败加兹瑞拉后拾取鳞片。",
    [3802]="先从弗诺斯·达克维尔身上取得铁胆之锤，再到索瑞森神殿的雕像前完成供奉。",
    [5382]="在教授房间击败卡斯迪诺夫，并分别焚烧两具遗骸，离开前核对两项进度。",
    [95775]="对尚未拓印的石板使用任务提供的皮和木炭，每块分别计入日志。",
    [95787]="对尚未拓印的石板使用任务提供的皮和木炭，每块分别计入日志。",
}
-- Item-to-encounter links from the Forever quest objectives. A quest with
-- multiple items is matched by item ID, not by the quest title.
local questDrops={
    [7044]={[17702]=422,[17703]=424},
    [95646]={[270180]=3644}, [94968]={[267086]=3451}, [94982]={[267086]=3451},
    [94972]={[267104]=3449}, [94984]={[267104]=3449},
}
local localActions={
    [78261]="在影牙城堡内打开华丽的箱子，拾取号角。",
    [78676]="在血色修道院内寻找上锁的圣物箱，拾取波斯卡之眼。",
    [80411]="在祖尔法拉克内开箱，拾取卡兹多尔护符。",
    [79946]="进入大教堂，找到艾奥纳斯并交谈。",
    [79963]="将艾奥纳斯治疗至满血，在原地交付并接后续。",
    [98]="找到斯塔文·密斯特曼托，拾取密斯特曼托家族戒指。",
    [92456]="去达拉然中央花园采集植物样本。",
    [95788]="沿途清理巨魔并拾取任务所需的神像。",
    [95789]="沿途击败盐水先知海盗，拾取注入巫毒的神器。",
    [94983]="沿途清理暮光之锤成员，拾取任务手镯。",
    [96772]="在监狱深处寻找扎拉的日记。",
    [97173]="搜寻持有仪祭图腾的黑喉萨满，拾取图腾后核对日志。",
    [95928]="分别收集炽热、充能、有毒和潮湿的水晶，按日志核对尚缺的种类。",
}
local wingOrder={}
for _,wings in pairs(D.atlasWings) do
    for i,wing in ipairs(wings) do wingOrder[wing]=i end
end

local paths={}
local identities=setmetatable({},{__mode="k"})

-- The installed map guide may number its walking segments across several floors.
-- Preserve its explicit sequence (some dungeons start on floor two).
local function applyWalkOrder(path,d,ns)
    local atlases=D.atlasWings[d.instanceId] or {ns.InstanceMap and ns.InstanceMap.inst and ns.InstanceMap.inst[d.instanceId]}
    for i,atlas in ipairs(atlases) do
        local floors=ns.DungeonRoute[atlas]
        if type(floors)=="table" then
            local numbered=false
            for _,segments in pairs(floors) do
                if type(segments)=="table" then
                    for _,segment in ipairs(segments) do if tonumber(segment.no) then numbered=true;break end end
                end
            end
            for floor,segments in pairs(floors) do
                if type(floor)=="number" and type(segments)=="table" then
                    for n,segment in ipairs(segments) do
                        local stop=path.name[segment.to]
                        local order=tonumber(segment.no) or (not numbered and ((floor-1)*100+n))
                        if stop and order and (not stop.wing or stop.wing==atlas) then
                            local rank=(i-1)*1000+order
                            if not stop.walkOrder or rank<stop.rank then stop.rank,stop.walkOrder=rank,true end
                        end
                    end
                end
            end
        end
    end
end

-- Illustration coordinates belong to this atlas only. Never feed them to
-- the world waypoint API, even when the provider maps a dungeon to its gate.
local atlasAliases={[3453]="War Handler Ashka",[3451]="Overlord Mugg"}
local function atlasLocation(ns,d,record)
    local atlas=record.wing or ns and ns.InstanceMap and ns.InstanceMap.inst and ns.InstanceMap.inst[d.instanceId]
    local positions=atlas and ns and ns.BossPos and ns.BossPos[atlas]
    local markers=positions and (positions[record.alias] or positions[atlasAliases[record.id]])
    local p=type(markers)=="table" and #markers==1 and markers[1]
    if type(p)=="table" and type(p[1])=="number" and type(p[2])=="number"
        and p[1]>=0 and p[1]<=100 and p[2]>=0 and p[2]<=100 then
        return {atlas=atlas,floor=tonumber(p[3]) or 1,x=p[1]/100,y=p[2]/100}
    end
end
local function atlasLabel(stop)
    local p=stop and stop.illustration
    if not p then return "" end
    return string.format(" · 图册 %d 层 %.1f, %.1f",p.floor,p.x*100,p.y*100)
end

local function route(d,state)
    local catalog=A.DungeonCatalog
    if not d.instanceId or not catalog or not catalog.routeStops then return end
    local diff=d.difficultyId or (state.inInstance and state.instanceId==d.instanceId and state.instanceDifficultyId) or 1
    local key=d.instanceId..":"..diff
    local ns=_G.DF_NS
    local external=ns and ns.DungeonRoute
    local positions=ns and ns.BossPos
    if paths[key] and paths[key].external==external and paths[key].positions==positions then return paths[key] end
    local path={stops={},npc={},name={},byId={},external=external,positions=positions}
    local seen={}
    -- An exact difficulty replaces a wildcard encounter with the same name.
    for pass=1,2 do
        for index,record in ipairs(catalog.routeStops[d.instanceId] or {}) do
            local boss=catalog.encounters[record.id]
            if boss and boss.difficultyId==(pass==1 and diff or 0) and not seen[boss.title] then
                seen[boss.title]=true
                local stop={id=record.id,name=boss.title,wing=record.wing,npc=record.npc,map=record.map,x=record.x,y=record.y,
                    rank=((wingOrder[record.wing] or 1)-1)*1000+(record.stop or index),atlasOrder=record.stop~=nil}
                if not stop.map then stop.illustration=atlasLocation(ns,d,record) end
                path.stops[#path.stops+1]=stop
                path.name[stop.name]=stop
                path.name[record.alias]=stop
                if atlasAliases[stop.id] then path.name[atlasAliases[stop.id]]=stop end
                path.byId[stop.id]=stop
                if stop.npc then path.npc[stop.npc]=stop end
            end
        end
    end
    if type(external)=="table" then applyWalkOrder(path,d,ns) end
    table.sort(path.stops,function(l,r) return l.rank<r.rank or l.rank==r.rank and l.id<r.id end)
    paths[key]=path
    return path
end

local function nameFor(db,kind,id)
    local entities=db and (kind=="npc" and db.Npc or kind=="item" and db.Item or kind=="object" and db.Object)
    return id and entities and entities.Get and entities.Get(id,"name")
end

local function bossFor(path,db,npc)
    return npc and (path.npc[npc] or path.name[nameFor(db,"npc",npc)])
end

local function landmark(path,p,wing)
    if not (p.map and p.x and p.y) or p.areaOnly then return end
    local best,nearest=nil,.08^2
    for _,stop in ipairs(path.stops) do
        if stop.map==p.map and (not wing or wing==stop.wing) then
            local ds=(p.x-stop.x)^2+(p.y-stop.y)^2
            if ds<nearest then best,nearest=stop,ds end
        end
    end
    return best
end

local function defeated(d,state,id)
    local visit=D.encounterVisit
    return state.inInstance and state.instanceId==d.instanceId and visit and visit.instanceId==d.instanceId and
        visit.difficulty==state.instanceDifficultyId and visit.kills[id]
end

-- A single NPC drop is not exclusive if the item also comes from a chest,
-- container, quest reward or vendor.
local alternateSources={"objectDrops","itemDrops","questRewards","vendors"}
local function soleDropper(db,item)
    if not (db and db.Item and db.Item.Get) then return end
    local get=db.Item.Get
    local drops=get(item,"npcDrops")
    if not drops or #drops~=1 then return end
    for _,field in ipairs(alternateSources) do
        local sources=get(item,field)
        if sources and next(sources) then return end
    end
    return drops[1]
end

-- Item starters checked against Polestar, Forever QuestieDB and the local encounter atlas.
-- Index by item so faction variants resolve to their own quest.
local starterInstances={[2874]=36,[10441]=43,[17008]=47,[10454]=109,[12780]=229,[270866]=2998,[270865]=2998}
function D.StarterDrop(item,state,db)
    local instance=starterInstances[item]
    local d=instance and A.DungeonCatalog and A.DungeonCatalog.entries["reference:"..instance]
    if not d then return end
    local npc=soleDropper(db,item)
    local path=npc and route(d,state)
    local stop=path and bossFor(path,db,npc)
    if not stop then return end
    local name=nameFor(db,"item",item) or ("物品 #"..item)
    local loot="拾取「"..name.."」，打开背包使用它接取任务。"
    local dead=defeated(d,state,stop.id)
    local cue={instance=instance,npc=npc,encounter=stop.id,rank=stop.rank,door=D.wingLabels[stop.wing],atlas=stop.wing,
        lootEncounter=stop.id,lootText=stop.name.."已被击败，"..loot,lootPending=dead,
        text=dead and (stop.name.."已被击败，"..loot) or ("击败"..stop.name.."，"..loot)}
    if item==10441 and not dead then
        cue.text="清完四名尖牙德鲁伊后，回去与纳拉雷克斯的信徒交谈，护送他唤出穆坦努斯。"..cue.text
    end
    if item==2874 then
        cue.text=dead and "范克里夫已被击败，拾取信件后在背包内右键接取" or "击败艾德温·范克里夫并拾取信件，在背包内右键接取"
        cue.shortText=(dead and "从范克里夫身上拾信" or "击败范克里夫后拾信").."\n在背包内右键接取"
        cue.lootText="拾取范克里夫掉落的信件"
        cue.caution=dead and "出本前记得从范克里夫身上拾取信件" or "范克里夫会掉落「未寄出的信」"
    end
    local point
    if stop.map and stop.x and stop.y and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(stop.map) then
        point={map=stop.map,x=stop.x,y=stop.y,sourceAreaId=d.areas[1],label=stop.name}
    end
    return cue,point,d.areas[1]
end

function D.WalkCue(d,state,step)
    local path=route(d,state)
    if not path then return end
    local qid=step.questId
    local log=(state.quests or {})[qid]
    local p=step.position or {}
    local idx=step.objectiveIndex or p.objectiveIndex
    local goal=log and (log.objectives or {})[idx]
    local id=step.targetId or p.targetId
    if step.kind=="objective" and log and not goal and not idx then
        for i,o in ipairs(log.objectives or {}) do
            if not o.finished and (not id or id==o.targetId) and (not step.insideObjectives or step.insideObjectives[i]) then
                idx,goal=i,o;break
            end
        end
    end
    local db=A.Data and A.Data.db
    local kind=step.targetKind or p.targetKind or goal and (goal.targetKind or ({monster="npc",item="item",object="object"})[goal.type])
    id=id or goal and goal.targetId
    if not id and goal and db and A.Data.ObjectiveIdentities then
        local identified=identities[log]
        if not identified then
            local q=A.Data:GetQuest(qid,state)
            identified=q and A.Data:ObjectiveIdentities(q,state) or {}
            identities[log]=identified
        end
        if identified[idx] then kind,id=identified[idx].kind,identified[idx].id end
    end
    local source=p.entityKind=="npc" and p.entityId
    local exact=bossFor(path,db,source) or p.entityKind=="npc" and path.name[p.entityName]
    local wing,detail,along,lootEncounter,lootText,lootPending,count,contactAction
    if step.kind=="objective" then
        wing=A.DungeonCatalog.questWings[d.instanceId..":"..qid]
        local item=kind=="item" and id
        if kind=="npc" then exact=exact or bossFor(path,db,id) end
        local drop=questDrops[qid] and questDrops[qid][item]
        if drop then exact=exact or path.byId[drop] end
        if item and not exact and not p.entityId then exact=bossFor(path,db,soleDropper(db,item)) end
        -- Only the current objective establishes that this encounter is required.
        if exact and kind=="item" and p.sourceKind~="vendor" then
            local loot=nameFor(db,"item",id) or goal and goal.text or "任务物品"
            lootEncounter,lootText=exact.id,"拾取"..exact.name.."掉落的"..loot.."。"
            lootPending=defeated(d,state,exact.id)
            detail=lootPending and lootText or
                ("击败"..exact.name.."并拾取"..loot.."。")
        elseif exact and kind=="npc" and (not goal or goal.type=="monster") then
            detail="击败"..exact.name.."。"
        end
        if d.instanceId==189 and library[qid] then
            wing="sm_library"
            detail="走图书馆，在书架取"..(nameFor(db,"item",item) or goal and goal.text or "任务书籍").."。"
        end
        if interactions[qid] and not lootPending then detail=interactions[qid] end
        if qid==95036 and item==267361 then detail="在影牙城堡内收集附魔银锭。"
        elseif qid==97179 and item==13180 then detail="沿途打开斯坦索姆补给箱，收集圣水。"
        elseif qid==78261 and item==210183 then detail=localActions[qid] end
        detail=detail or p.travelHint or (qid~=78261 and localActions[qid] or nil)
        if not detail and p.entityName then
            if p.entityKind=="object" then detail="与「"..p.entityName.."」互动。"
            elseif p.sourceKind=="vendor" then detail="向「"..p.entityName.."」购买任务物品。"
            elseif kind=="item" and p.entityKind=="npc" then detail="击败「"..p.entityName.."」并拾取任务物品。" end
        end
        detail=detail or goal and goal.text or nameFor(db,kind,id)
        if not detail and A.State and A.State.QuestText then
            local _,objective=A.State:QuestText(qid)
            detail=objective
        end
        detail=detail or step.text
        if goal and not exact and (kind=="item" or kind=="npc" or kind=="object") then
            along=(tonumber(goal.numRequired) or 0)>1 or qid==95775 or qid==95787 or qid==95928
        end
        if (interactions[qid] or localActions[qid]) and goal and goal.text and detail and not detail:find(goal.text,1,true) then
            detail=detail.." · "..goal.text
        end
        if goal and type(goal.numFulfilled)=="number" and type(goal.numRequired)=="number" and goal.numRequired>0 then
            count=goal.numFulfilled.."/"..goal.numRequired
            if detail and not detail:find(count,1,true) then detail=detail.." · "..count end
        end
    elseif d.instanceId==2974 and qid==92067 and (step.kind=="accept" or step.kind=="turnin") then
        contactAction=true
        detail="到黑喉要塞后段的池塘边，找食肉鞭笞者"..(step.kind=="accept" and "接取任务。" or "交付「沾染邪能的肉」。")
    elseif d.instanceId==429 and qid==98830 and (step.kind=="accept" or step.kind=="turnin") then
        contactAction=true
        detail=step.kind=="accept" and "击败托塞德林王子后检查遗体旁的断刃，接取任务。" or "将断刃交给厄运之槌内的辛德拉古灵。"
    elseif d.instanceId==429 and qid==98685 and step.kind=="turnin" then
        contactAction=true
        detail="到厄运之槌的图书馆，向博学者莱德罗斯交付圣典和材料。"
    elseif d.instanceId==2999 and step.kind=="accept" and qid==92415 then
        contactAction=true
        exact=path.byId[3354]
        detail=A.Data.graveyardPaperHint
    elseif d.instanceId==2999 and qid==95250 and (step.kind=="accept" or step.kind=="turnin") then
        contactAction=true
        detail="进本后在入口左侧找特鲁曼上尉"..(step.kind=="accept" and "接取任务。" or "交付任务。")
    elseif (step.kind=="accept" or step.kind=="turnin") and p.entityName then
        detail="向「"..p.entityName.."」"..(step.kind=="accept" and "接取任务。" or "交付任务。")
    else return end
    local stop=exact or landmark(path,p,wing)
    if stop and not exact and detail then detail=stop.name.."附近 · "..detail end
    wing=stop and stop.wing or wing
    if not (detail or wing or stop) then return end
    if exact and exact.illustration and detail then detail=detail..atlasLabel(exact) end
    local rank=stop and stop.rank or wing and (wingOrder[wing]-1)*1000+1
    return {rank=rank,text=detail,door=D.wingLabels[wing],atlas=wing or exact and exact.illustration and exact.illustration.atlas,illustration=exact and exact.illustration,encounter=stop and stop.id,along=along,count=count,
        lootEncounter=lootEncounter,lootText=lootText,lootPending=lootPending,interaction=contactAction or step.kind=="objective" and interactions[qid]~=nil}
end

local function journalGate(d,map,confirmedZone)
    if not map or not (C_EncounterJournal and C_EncounterJournal.GetDungeonEntrancesForMap) then return end
    local ok,entries=pcall(C_EncounterJournal.GetDungeonEntrancesForMap,map)
    if not ok or type(entries)~="table" then return end
    local localized=GetRealZoneText and GetRealZoneText(d.instanceId)
    for _,entry in ipairs(entries) do
        local name=entry.name
        if (not canaccessvalue or canaccessvalue(name)) and type(name)=="string" and name~="" and
            (name==d.title or name==localized) and entry.position and entry.position.GetXY then
            local matches=confirmedZone
            if not matches and EJ_GetInstanceInfo and entry.journalInstanceID and A.Navigation and A.Navigation.hbd then
                local _,_,_,_,_,floor=EJ_GetInstanceInfo(entry.journalInstanceID)
                local hbd=A.Navigation.hbd
                if floor and hbd.GetWorldCoordinatesFromZone then
                    local _,_,instance=hbd:GetWorldCoordinatesFromZone(.5,.5,floor)
                    matches=instance==d.instanceId
                end
            end
            local read,x,y=pcall(entry.position.GetXY,entry.position)
            if matches and read and (not canaccessvalue or canaccessvalue(x) and canaccessvalue(y)) and
                type(x)=="number" and type(y)=="number" and x>0 and x<1 and y>0 and y<1 then
                return {map=map,x=x,y=y,label=name.."入口"}
            end
        end
    end
end

-- Outdoor map markers shared by OpenMap and DaylightUI. These identify the
-- vicinity for reminders, not the exact portal or a point inside the instance.
local approachesByMap={
    [1445]={2994,.753,.141}, [1434]={2970,.213,.278}, [2548]={3039,.375,.373},
    [1447]={2974,.386,.332}, [1449]={3001,.481,.061},
}

local function atlasGate(pin)
    return type(pin)=="table" and type(pin[1])=="number" and pin[1]>0 and
        type(pin[2])=="number" and pin[2]>0 and pin[2]<100 and type(pin[3])=="number" and pin[3]>0 and pin[3]<100
end

function D.WalkEntrance(d,state,wing,data)
    local entrances=d.entrances or {}
    local index=1
    if d.instanceId==329 and wing=="stratholme_service" then index=2 end
    local entry=entrances[index]
    local map=entry and data and data.maps and data.maps[entry[1]]
    -- Multiple Blackrock Mountain pins are outdoor approaches to the same dungeon.
    local fixed=d.instanceId==70 or d.instanceId==329 and wing
    local point=map and (fixed or #entrances==1) and {map=map,x=entry[2]/100,y=entry[3]/100,label=d.title.."入口"} or nil
    if #entrances==0 then
        local zone=d.entryArea and data and data.maps and data.maps[d.entryArea]
        local ns=_G.DF_NS
        local atlas=ns and ns.InstanceMap and ns.InstanceMap.inst and ns.InstanceMap.inst[d.instanceId]
        local pin=ns and ns.DungeonEntry and ns.DungeonEntry[atlas]
        if atlasGate(pin) then
            point={map=pin[1],x=pin[2]/100,y=pin[3]/100,label=d.title.."入口"}
        end
        point=point or journalGate(d,zone,true)
        local current=not state.inInstance and state.position and state.position.map
        if not point and current~=zone then point=journalGate(d,current) end
        local marker=approachesByMap[zone]
        if not point and marker and marker[1]==d.instanceId then
            point={map=zone,x=marker[2],y=marker[3],label=d.title.."入口附近",approximate=true}
        end
    end
    local text=d.entryHint or approaches[d.instanceId]
    if not text and entry then
        local info=map and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
        text=string.format("%s入口（%.1f，%.1f）",info and info.name or d.title,entry[2],entry[3])
    end
    if d.instanceId==2959 and not state.inInstance then
        if state.faction=="Alliance" then text=text.."若入口尚未解锁，在南海镇找使者雅克开始开门任务。"
        elseif state.faction=="Horde" then text=text.."若入口尚未解锁，在塔伦米尔找法师沃迪恩开始开门任务。" end
    end
    if not text and point then text=string.format("%s入口（%.1f，%.1f）",d.title,point.x*100,point.y*100) end
    return text,point
end

function D.NearEntrance(state,data)
    local p=state.position
    if state.inInstance or not p or not data.maps or not A.Navigation.Distance then return end
    local best,yards
    local function consider(d,x,y)
        local distance=A.Navigation:Distance(p,{map=p.map,x=x,y=y})
        if not distance or distance>150 then return end
        if not yards or distance<yards then
            best,yards=d,distance
        elseif distance==yards and d~=best then
            -- Blackrock Spire and Depths share both outdoor approaches.
            local manual=A.Navigation.manual
            if manual and manual.title==d.title then best=d
            elseif not manual or not best or manual.title~=best.title then best=nil end
        end
    end
    local ns=_G.DF_NS
    local gates=ns and ns.DungeonEntry
    local function atlas(d,key)
        local pin=gates[key]
        if atlasGate(pin) and pin[1]==p.map then consider(d,pin[2]/100,pin[3]/100) end
    end
    local marker=approachesByMap[p.map]
    local catalog=D.Catalog()
    local dungeon=marker and catalog["reference:"..marker[1]]
    if (p.map==1445 or p.map==1431) and GetSubZoneText then
        local sub=GetSubZoneText()
        if not canaccessvalue or canaccessvalue(sub) then
            if p.map==1445 and (sub=="奥卡兹岛" or sub=="Alcaz Island" or sub=="奧卡茲島") then return dungeon end
            if p.map==1431 and (sub=="密斯特曼托庄园" or sub=="Manor Mistmantle" or sub=="密斯特曼托莊園") then
                return catalog["reference:3109"]
            end
        end
    end
    if dungeon then consider(dungeon,marker[2],marker[3]) end
    for _,d in pairs(catalog) do
        if type(gates)=="table" then
            local key=ns.InstanceMap and ns.InstanceMap.inst and ns.InstanceMap.inst[d.instanceId]
            if key then atlas(d,key) end
            local wings=D.atlasWings[d.instanceId]
            if wings then for _,wing in ipairs(wings) do atlas(d,wing) end end
        end
        for _,entry in ipairs(d.entrances or {}) do
            if data.maps[entry[1]]==p.map then consider(d,entry[2]/100,entry[3]/100) end
        end
    end
    return best
end

-- Merge local quest actions into the relevant (possibly optional) waypoints.
-- Unlocated goals retain their real task text outside the ordered landmarks.
function D.WalkSections(d,state,wings,other,section,guideWings)
    local path=route(d,state)
    if not path then return other end
    local tasks,remaining={},{}
    for _,row in ipairs(other) do
        local matched=path.byId[row.encounter]
        if matched and not guideWings[matched.wing] then
            tasks[row.encounter]=tasks[row.encounter] or {}
            table.insert(tasks[row.encounter],row.text)
        else remaining[#remaining+1]=row end
    end
    local label,lines
    local function flush() if label then section(label,lines) end end
    for _,stop in ipairs(path.stops) do
        if not guideWings[stop.wing] and (not next(wings) or wings[stop.wing] or tasks[stop.id]) then
            local group=D.wingLabels[stop.wing] or ((stop.walkOrder or stop.atlasOrder) and "本内路线地标" or "首领手册顺序")
            if label~=group then flush();label,lines=group,{} end
            local todo=tasks[stop.id]
            local done=defeated(d,state,stop.id)
            lines[#lines+1]=stop.name..atlasLabel(stop)..(done and "（本次已击败）" or "")..(todo and ("\n   "..table.concat(todo,"\n   ")) or "")
        end
    end
    flush()
    if #path.stops==0 then
        local observed=D.EncounterProgress and D.EncounterProgress(d,state)
        if observed then section("本次首领", {observed}) end
    end
    return remaining
end
