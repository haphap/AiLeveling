local _,A=...
local E={}
A.Endgame=E

-- Only the three currently open Forever raids. Map IDs here are outdoor UI maps.
local raids={
    deeps={title="深穴",size=10,door={2482,68.87,62.47},winter={1452,49.79,47.16}},
    summit={title="海加尔峰",size=20,door={2482,89.81,32.68}},
    onyxia={title="奥妮克希亚的巢穴",size=40,door={1445,52.3,76.1},instanceId=249},
}
local function number(fn,index,...)
    if not fn then return end
    local ok,a,b,c=pcall(fn,...)
    if not ok then return end
    local n=a
    if index==2 then n=b elseif index==3 then n=c end
    if (issecretvalue and issecretvalue(n)) or (canaccessvalue and not canaccessvalue(n)) then return end
    if type(n)=="number" and math.abs(n)<1e9 then return n end
end

function E.ItemLevel(s)
    local api=number(GetAverageItemLevel,2)
    if api and api>0 then return api end
    local count,total=0,0
    for slot,item in pairs(s.equipment or {}) do
        if slot>=1 and slot<=18 and slot~=4 then
            if not item.itemLevel or item.pending then return end
            total=total+item.itemLevel;count=count+1
        end
    end
    if count>0 then return total/count,true end
end

function E.Profile(s,compact)
    local _,label,key,_,role=A.Gear.Model(s)
    role=role or key
    local level,estimated=E.ItemLevel(s)
    local title=level and ((estimated and "实穿平均装等  " or "装备等级  ")..("%.1f"):format(level)) or "装等待确认"
    local lines,flat={},{}
    local function line(...)
        local parts={}
        for i=1,select("#",...) do
            local part=select(i,...)
            if part then
                parts[#parts+1]=part
                if compact then flat[#flat+1]=part end
            end
        end
        if #parts>0 then lines[#lines+1]=table.concat(parts,"   ·   ") end
    end
    local function stat(text,value,rate)
        if value then return text.." "..(rate and ("%.1f%%"):format(value) or ("%.0f"):format(value)) end
    end
    local hp=stat("生命",number(UnitHealthMax,1,"player"))
    local function primary(name,id) return stat(name,number(UnitStat,2,"player",id)) end
    if role=="tank" then
        line(hp,stat("护甲",number(UnitArmor,2,"player")),primary("耐力",3))
        line(stat("躲闪",number(GetDodgeChance,1),true),stat("招架",number(GetParryChance,1),true),stat("格挡",number(GetBlockChance,1),true))
    elseif role=="caster" or role=="healer" or role=="hybrid" then
        line(hp,primary("智力",4),primary("精神",5))
        local best
        for school=2,7 do best=math.max(best or 0,number(GetSpellBonusDamage,1,school) or 0) end
        line(role=="healer" and stat("治疗加成",number(GetSpellBonusHealing,1)) or
            stat("最高法伤",best>0 and best or nil),stat("法术暴击",number(GetSpellCritChance,1),true))
    else
        local ranged=role=="ranged"
        local fn=ranged and UnitRangedAttackPower or UnitAttackPower
        local base,bonus,loss=number(fn,1,"player"),number(fn,2,"player"),number(fn,3,"player")
        line(hp,primary("力量",1),primary("敏捷",2))
        line(stat(ranged and "远程攻强" or "攻强",base and bonus and loss and base+bonus+loss),
             stat("暴击",number(ranged and GetRangedCritChance or GetCritChance,1),true))
    end
    if compact then
        lines={}
        for i=1,#flat,2 do lines[#lines+1]=table.concat(flat,"  ·  ",i,math.min(#flat,i+1)) end
    end
    return title,#lines>0 and table.concat(lines,"\n") or "角色属性暂不可读",label
end

-- The identity survives reloads and does not depend on display order.
function E.Index()
    if E.byID then return E.byID end
    local all,byID,sites,costs={},{},{},{}
    local function add(key,d,boss,items)
        local site=tostring(key)
        sites[site]=sites[site] or {}
        local pool=0
        for _,id in ipairs(items) do
            if not (boss.beta and boss.beta[id]) then pool=pool+1 end
        end
        if pool==0 then return end
        local cost=costs[site] or {bosses=0,wings={},extra=0}
        costs[site]=cost
        local trash=boss.kind=="trash" or boss.name=="小怪" or boss.name=="普通敌人"
        if not trash and boss.kind~="rare" and boss.kind~="object" then cost.bosses=cost.bosses+1 end
        if boss.wing and not cost.wings[boss.wing] then
            if next(cost.wings) then cost.extra=cost.extra+1 end
            cost.wings[boss.wing]=true
        end
        -- No known rate: one draw across the whole eligible table, never
        -- just the player's upgrades. Treat trash as one run-wide opportunity.
        local fallback=trash and math.min(.02,1/pool) or math.min(.25,1/pool)
        for _,id in ipairs(items) do
            local code="drop:end:"..key..":"..(boss.npc or boss.name)..":"..id
            if not byID[code] and not (boss.beta and boss.beta[id]) then
                local rate=boss.rates and boss.rates[id]
                local chance=(rate and rate/100 or fallback)*(boss.kind=="rare" and .25 or 1)
                local src={id=code,order=#all+1,kind="dungeon",reference=true,endgame=true,dungeonId=d.id,instanceId=d.instanceId,
                    chance=chance,referenceRate=rate,
                    itemId=id,siteKey=site,raid=raids[key] and key,site=d.title,boss=boss.name,wing=boss.wing,npc=boss.npc}
                local sources=sites[site][id] or {}
                sites[site][id]=sources
                sources[#sources+1]=src
                all[#all+1]=src
                byID[code]=src
            end
        end
    end
    local catalog=A.DungeonCatalog
    -- Use the same known dungeons and installed journal as the detail panel.
    -- A lower-level dungeon can still drop a useful high-level item.
    local ids={}
    for id in pairs(catalog.recommendedLevels or {}) do
        if catalog.entries["reference:"..id] then ids[#ids+1]=id end
    end
    table.sort(ids)
    for _,id in ipairs(ids) do
        local d=catalog.entries["reference:"..id]
        local groups=A.Dungeon and A.Dungeon.DropGroups and A.Dungeon.DropGroups(id)
            or (catalog.dropsByInstance or {})[id] or {}
        for _,boss in ipairs(groups) do add(id,d,boss,boss.items) end
    end
    for _,key in ipairs({"deeps","summit","onyxia"}) do
        for _,boss in ipairs(A.RaidLoot[key]) do add(key,raids[key],boss,boss.items) end
    end
    E.all,E.byID,E.sites,E.costs=all,byID,sites,costs
    return byID
end

local special={
    ["Balcony Minibosses"]={"阳台小首领","击败阳台小首领"},
    ["Fel Steed / Shadow Charger"]={"邪能战马、暗影战马","清理马厩中的战马"},
    ['Eric "The Swift"']={"迅捷的埃瑞克","击败迅捷的埃瑞克"},
    ["The Baron"]={"男爵","击败男爵"},
    ["Dark Coffer"]={"黑暗宝箱","打开黑暗宝箱"},
    ["Chest of The Seven"]={"七贤宝箱","打开七贤宝箱"},
    Guzzler={"黑铁酒吧","前往黑铁酒吧"},
    Tribute={"戈多克贡品","完成贡品路线，开启贡品箱"},
    ["普通敌人"]={"普通敌人","清理小怪"},
    ["小怪"]={"小怪","清理小怪"},
}
function E.Boss(src)
    if special[src.boss] then return special[src.boss][1] end
    local npc=A.Data and A.Data.db and A.Data.db.Npc
    return src.npc and npc and npc.Get and npc.Get(src.npc,"name") or src.boss
end

function E.Locked(src,s)
    if src.raid then
        for _,lock in ipairs(s.instanceLockouts or {}) do
            if lock.name==src.site and lock.resetAt>(s.now or 0) then return true end
        end
    end
end

function E.Access(src,s)
    if src.raid=="onyxia" then
        local where=(s.accessItems or {})[16309]
        if where=="bank" then return "先从银行取出龙火护符" end
        if where~="held" and (s.bags[16309] or 0)==0 then
            return "先完成龙火护符任务",s.faction=="Horde" and "onyxia-h" or "onyxia-a"
        end
    end
end

function E.DropAction(src,s,data,name)
    local raid=raids[src.raid]
    local action={kind="dungeonRun",title="获取「"..name.."」",siteName=src.site}
    local boss=E.Boss(src)
    local step=special[src.boss] and special[src.boss][2] or "击败"..boss
    local goal=src.site..(src.wing and " · "..src.wing or "").." · "..step
    if s.inInstance then
        if s.instanceName==src.site or src.instanceId and src.instanceId==s.instanceId then
            action.text=goal.."，拾取「"..name.."」。"
        else action.kind="dungeonLeave";action.text="离开当前副本后前往"..goal.."。" end
        return action
    end
    local need=E.Access(src,s)
    if need or s.instanceEntryError then
        action.kind="selectionBlocked"
        action.text=need or s.instanceEntryError
        return action
    end
    if raid then
        local door=raid.winter and s.position and s.position.map==1452 and raid.winter or raid.door
        action.kind="dungeonEnter"
        action.position={map=door[1],x=door[2]/100,y=door[3]/100,label=src.site.."入口"}
        action.text=raid.size.." 人团队 · "..step
        if E.Locked(src,s) then action.text=action.text.."\n已有进度，先确认目标首领是否仍在。" end
    else
        local d=A.DungeonCatalog.entries[src.dungeonId]
        action.areaId=d.areas[1]
        action=A.Dungeon.TaskApproach(action,s,data)
        if src.instanceId==329 and A.Dungeon.WalkEntrance then
            local wing=src.wing=="后门" and "stratholme_service" or "stratholme_main"
            local _,door=A.Dungeon.WalkEntrance(d,s,wing,data)
            if door then action.position=door end
        end
        if action.kind=="dungeonEnter" then
            action.siteName=d.title
            action.text=(src.wing and src.wing.." · " or "")..step
            if not action.position then action.text=action.text.."\n"..(d.entryHint or "入口位置待确认") end
        end
    end
    if action.position then
        local p=action.position
        local map=C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(p.map)
        local label=map and map.name or "入口"
        action.text=action.text..("\n%s  %.1f，%.1f"):format(label,p.x*100,p.y*100)
    end
    return action
end

-- A run is a snapshot of the chosen instance, independent of later ranking
-- changes. Only store catalog keys and item IDs, never cached names or scores.
function E.RunSource(id)
    local key,ids=id:match("^drop:run:(%w+):(%d[%d,]*)$")
    if not key then return end
    E.Index()
    local site=E.sites[key]
    if not site then return end
    local sources,seen={},{}
    for n in ids:gmatch("%d+") do
        local item=tonumber(n)
        if site[item] and not seen[item] then
            sources[#sources+1]=site[item][1]
            seen[item]=true
        end
    end
    if not sources[1] then return end
    return setmetatable({id=id,run=sources},{__index=sources[1]})
end

local function runID(key,ids)
    if #ids>0 then return "drop:run:"..key..":"..table.concat(ids,",") end
end

function E.Remaining(src,s)
    local ids,worn={},{}
    for _,item in pairs(s.equipment) do worn[item.id]=true end
    for _,v in ipairs(src.run) do
        if not worn[v.itemId] and (s.bags[v.itemId] or 0)==0 then ids[#ids+1]=v.itemId end
    end
    return runID(src.siteKey,ids)
end

function E.Track(group)
    local ids={}
    for _,v in ipairs(group.items) do ids[#ids+1]=v.item.id end
    local src=A.Gear.GetSource(runID(group.key,ids))
    local id=src and E.Remaining(src,A.state)
    if not id then return false,"目标已变化，请重新选择副本" end
    A.Selection:Clear()
    A.Navigation.manual=nil
    A.char.gearTarget,A.char.gearBaseline=id,0
    A.State:Refresh(true)
    return true
end

-- The unit is weighted gear score, not DPS or a percent. Missing a set
-- hand-in is useful even when the piece itself would never be equipped.
local function expectedGain(g)
    local slots={}
    local gain=0
    g.unknown,g.slots=0,{}
    for _,v in ipairs(g.items) do
        local miss,unknown=1,false
        for _,src in ipairs(E.sites[g.key][v.item.id]) do
            miss=miss*(1-src.chance)
            if not src.referenceRate then unknown=true end
        end
        v.chance=1-miss
        if unknown then g.unknown=g.unknown+1 end
        if v.set then gain=gain+20*v.chance end
        local u=v.upgrade
        if u and not u.alternative and u.delta>0 then
            local shield=v.item.equipLoc=="INVTYPE_SHIELD" and u.role=="tank"
            local weapon=u.slot==16 or u.slot==18 and u.role=="ranged" or
                u.slot==17 and (v.item.equipLoc=="INVTYPE_WEAPON" or v.item.equipLoc=="INVTYPE_WEAPONOFFHAND")
            v.value=u.delta*(shield and 1.35 or weapon and 1.2 or 1)
            local list=slots[u.slot] or {}
            slots[u.slot]=list
            list[#list+1]=v
        end
    end
    -- Count a drop only if no better replacement for that slot appeared.
    -- Use a separate list so the expanded view still follows encounter order.
    for slot=1,18 do
        local list=slots[slot]
        if list then
            table.sort(list,function(a,b)
                if a.value~=b.value then return a.value>b.value end
                return a.item.id<b.item.id
            end)
            local miss,slotGain=1,0
            for _,v in ipairs(list) do
                slotGain=slotGain+miss*v.chance*v.value
                miss=miss*(1-v.chance)
            end
            gain=gain+slotGain
            g.slots[#g.slots+1]={slot=slot,gain=slotGain,shield=list[1].item.equipLoc=="INVTYPE_SHIELD"}
        end
    end
    table.sort(g.slots,function(a,b)
        if a.gain~=b.gain then return a.gain>b.gain end
        return a.slot<b.slot
    end)
    return gain
end

-- Full catalogue run, including all wings. A short visit to the entrance
-- isn't evidence of a fast clear. Blend recent comparable runs with the prior.
local function runMinutes(src)
    local cost=E.costs[src.siteKey]
    local bosses=math.max(1,cost.bosses)
    local base=(src.raid and 12+6*bosses or 10+4*bosses)+cost.extra*8
    if src.raid or not A.char or A.settings and A.settings.runStats==false then return base,0 end
    local samples,total=0,0
    for _,r in ipairs(A.char.dungeonRuns or {}) do
        if r.id==src.instanceId and r.difficulty==1 and r.bosses>=bosses*.6 and r.seconds>=300
            and not (A.DungeonRuns and r==A.DungeonRuns.active) then
            local minutes=r.seconds/60*math.max(1,bosses/r.bosses)
            total=total+math.max(base*.5,math.min(base*2,minutes))
            samples=samples+1
            if samples==5 then break end
        end
    end
    return (2*base+total)/(2+samples),samples
end

local function groupMinutes(size,s)
    local group=s.group or {}
    local online=math.max(1,group.online or s.groupSize or 1)
    local tanks,healers=group.tank or 0,group.healer or 0
    if online==1 then
        tanks=s.role=="TANK" and 1 or 0
        healers=s.role=="HEALER" and 1 or 0
    end
    local gap=math.max(0,size-online)/(size-1)
    local need=(tanks==0 and .3 or 0)+.2*math.max(0,1-healers/math.ceil(size/5))
    local wait=A.settings and A.settings.waitMinutes or 10
    return wait*math.sqrt(size/5)*(.5*gap+need)
end

local function accessMinutes(src,s)
    local delay,hint=0,nil
    for _,gate in ipairs(A.AttunementCatalog or {}) do
        if gate.instance==src.instanceId and not gate.closed and (not gate.faction or gate.faction==s.faction)
            and (gate.kind=="队伍钥匙" or gate.kind=="可选通道") and
            (s.accessItems or {})[gate.item]~="held" and ((s.bags or {})[gate.item] or 0)==0 then
            -- A party member can open the door. Don't turn this into a
            -- personal lockout or stack delays for several optional shortcuts.
            if gate.kind=="队伍钥匙" then
                return 6,(s.accessItems or {})[gate.item]=="bank" and "钥匙在银行" or "确认队友有"..gate.title
            end
            delay=3
        end
    end
    return delay,hint
end

local function approachMinutes(src,s)
    local pos=s.position
    if not pos then return 8 end
    local best
    local function check(map,x,y)
        if map~=pos.map then return end
        local walk=A.Travel and A.Travel.Walk(pos,{map=map,x=x/100,y=y/100},s,A.Navigation)
        best=math.min(best or 8,walk and walk/60 or 4)
    end
    local raid=raids[src.raid]
    if raid then
        check(unpack(raid.door))
        if raid.winter then check(unpack(raid.winter)) end
    else
        local d=A.DungeonCatalog.entries[src.dungeonId]
        for _,door in ipairs(d.entrances or {}) do check(A.Data.maps and A.Data.maps[door[1]],door[2],door[3]) end
    end
    return best or 8
end

local function better(a,b)
    if a.blocked~=b.blocked then return not a.blocked end
    if a.hourly~=b.hourly then return a.hourly>b.hourly end
    if a.minutes~=b.minutes then return a.minutes<b.minutes end
    return a.key<b.key
end

function E.Rank(groups,s)
    for _,kind in ipairs({"party","raid"}) do
        for _,g in ipairs(groups[kind]) do
            local src=g.source
            local raid=raids[src.raid]
            local d=A.DungeonCatalog.entries[src.dungeonId]
            g.run,g.samples=runMinutes(src)
            -- MapDifficulty 1.60.1.70862: 229 allows ten. This is a
            -- recruiting assumption for the upper wing, not an entry gate.
            g.size=raid and raid.size or g.upper and 10 or d.groupSize or 5
            g.wait=groupMinutes(g.size,s)
            g.approach=approachMinutes(src,s)
            g.delay,g.keyHint=accessMinutes(src,s)
            g.blocked=E.Access(src,s)~=nil
            -- Recruiting and travelling can overlap. A saved raid doesn't
            -- establish which bosses are dead, so flag it without guessing.
            g.minutes=g.run+math.max(g.wait,g.approach)+g.delay
            g.hourly=g.blocked and 0 or g.gain*60/g.minutes
        end
        table.sort(groups[kind],better)
    end
    return groups
end

function E.Groups(rows,offer,state)
    local groups,bySite={party={},raid={}},{}
    local function add(src,item,upgrade,isSet)
        local key=src.siteKey
        local g=bySite[key]
        if not g then
            local list=src.raid and groups.raid or groups.party
            g={key=key,source=src,items={},byItem={},setCount=0,options=0}
            bySite[key]=g
            list[#list+1]=g
        end
        local v=g.byItem[item.id]
        if not v then
            v={source=src,item=item,set=isSet}
            if src.instanceId==229 and src.wing=="上层" then g.upper=true end
            g.items[#g.items+1]=v
            g.byItem[item.id]=v
            if isSet then g.setCount=g.setCount+1 end
        end
        if upgrade then
            v.item,v.upgrade=item,upgrade
            if upgrade.alternative and not v.set then g.options=g.options+1 end
        end
    end
    if offer and offer.setItems then
        for _,item in ipairs(offer.setItems) do
            for _,site in pairs(E.sites) do
                local sources=site[item.id]
                if sources then add(sources[1],item,nil,true) end
            end
        end
    end
    for _,kind in ipairs({"party","raid"}) do
        for _,v in ipairs(rows[kind]) do add(v.source,v.item,v.upgrade) end
        for _,group in ipairs(groups[kind]) do
            table.sort(group.items,function(a,b) return a.source.order<b.source.order end)
            group.gain=expectedGain(group)
        end
    end
    return E.Rank(groups,state or A.state)
end

local function runAction(src,s,data)
    local a=E.DropAction(src.run[1],s,data,src.site)
    if a.kind=="selectionBlocked" then return a end
    local byBoss,lines={},{}
    local wing=src.wing
    for _,drop in ipairs(src.run) do
        if drop.wing~=wing then wing=nil;break end
    end
    for _,drop in ipairs(src.run) do
        local boss=(not wing and drop.wing and drop.wing.." · " or "")..E.Boss(drop)
        local list=byBoss[boss]
        if not list then list={};byBoss[boss]=list;lines[#lines+1]=boss end
        local item=s.items and s.items[drop.itemId]
        local name=item and item.name or data.db and data.db.Item and data.db.Item.Get(drop.itemId,"name")
            or C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(drop.itemId)
        list[#list+1]=name or ("物品 #"..drop.itemId)
    end
    a.title=(wing and wing.." · " or "").."剩余 "..#src.run.." 件目标"
    if a.kind=="dungeonRun" then
        for i,boss in ipairs(lines) do lines[i]=boss.." · "..table.concat(byBoss[boss],"、") end
        a.text=table.concat(lines,"\n")
    elseif a.kind=="dungeonEnter" then
        local warning=E.Locked(src,s) and "\n已有进度，先确认目标首领是否仍在。" or ""
        local pos=a.position
        local map=pos and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(pos.map)
        local where=pos and ("\n%s  %.1f，%.1f"):format(map and map.name or "入口",pos.x*100,pos.y*100) or "\n入口位置待确认"
        for i,boss in ipairs(lines) do lines[i]=boss.." × "..#byBoss[boss] end
        a.text=table.concat(lines,"、")..where..warning
    elseif a.kind=="dungeonLeave" then a.text="离开当前副本后前往"..src.site.."。" end
    return a
end

function E.Plan(src,s,data,options)
    if not s.inInstance then
        local _,guide=E.Access(src,s)
        if guide and A.Attunements then
            local copy=setmetatable({attunement=guide},{__index=s})
            return A.Attunements.Plan(copy,data,options)
        end
    end
    local name=(s.items[src.itemId] or {}).name or ("物品 #"..src.itemId)
    local action=src.run and runAction(src,s,data) or E.DropAction(src,s,data,name)
    local result={revision=s.revision,origin=s.position,gearPlan=true,taskChoices={},fallback=action}
    local routes=action.position and s.position and A.Flights and A.Flights.Itinerary(s.position,{action},s,A.Navigation)
    local trip=routes and routes[1]
    if trip then result.travelActions,result.referenceJourney=A.Flights.Actions(trip.firstRoute,action,A.Navigation),trip end
    return result
end

local function signature(s)
    local key={s.class or "",s.role or "",s.damageStyle or "",s.gearSnapshot and s.gearSnapshot.key or s.talentTree or ""}
    for i=1,18 do
        local item=s.equipment[i]
        if item and i~=4 then
            if item.pending then return end
            key[#key+1]=i.."="..A.Items.Key(item)..":"..tostring(item.itemLevel)
        end
    end
    for _,item in ipairs(s.bagEquipment or {}) do key[#key+1]=item.link or item.id end
    return table.concat(key,"|")
end

-- Compare item level only for a direct replacement. A paired weapon swap
-- has a loadout score but no single comparable item-level difference.
local function classify(item,s,up)
    if not up or up.lostShield or up.provisional or up.slot==4 or up.slot==19 then return end
    local old=s.equipment[up.slot]
    local direct=old and old.itemLevel and old.itemLevel>0 and item.itemLevel and item.itemLevel>0
    for slot,replacement in pairs(up.replacements) do
        if slot~=up.slot and (replacement or s.equipment[slot]) then direct=false end
    end
    if direct then up.levelDelta=item.itemLevel-old.itemLevel end
    if A.Gear.IsImprovement(up) then return 2 end
    if not up.levelDelta or up.levelDelta<=0 then return end
    if up.tradeoff then
        up.alternative=up.singleDelta>0 and "偏单体" or "偏群体"
    elseif up.singleDelta==0 and (up.groupDelta or 0)==0 and (up.itemScore>0 or (up.groupScore or 0)>0) then
        up.alternative="仅装等"
    else return end
    return 1
end

local function recommendation(item,s)
    local paired=item.equipLoc=="INVTYPE_FINGER" or item.equipLoc=="INVTYPE_TRINKET"
    local bySlot=paired and {} or nil
    local best=A.Gear.Upgrade(item,s,bySlot)
    if not best or best.provisional then return best end
    local rank=classify(item,s,best)
    if bySlot then
        for _,slot in ipairs(A.Gear.Slots(item,s)) do
            local other=bySlot[slot]
            if type(other)=="table" and other~=best then
                local otherRank=classify(item,s,other)
                if otherRank and (not rank or otherRank>rank or otherRank==rank and other.delta==best.delta
                    and (other.levelDelta or 0)>(best.levelDelta or 0)) then
                    best,rank=other,otherRank
                end
            end
        end
    end
    return rank and best
end

-- Compare the same links and slot combinations as the equipment tooltip.
-- Only publish a result after finishing an entire snapshot, never mid-sort.
function E.Compare(s,read)
    E.Index()
    local seen,worn,upgrades={},{},{}
    for _,item in pairs(s.equipment) do worn[item.id]=true end
    local out={party={},raid={},pending=0}
    for i,src in ipairs(E.all) do
        local id=src.itemId
        if not worn[id] and (s.bags[id] or 0)==0 and not seen[id] then
            local item=read(id,i)
            if item and item.pending then
                out.pending=out.pending+1
            elseif item and item.equipLoc and item.equipLoc~="" and item.usable==nil then
                out.pending=out.pending+1
            elseif item and item.equipLoc and item.equipLoc~="" and item.usable and (item.quality or 0)>=2 then
                item.futureCopy=true
                local up=recommendation(item,s)
                if up and up.provisional then
                    out.pending=out.pending+1
                elseif up then
                    upgrades[id]={item=item,upgrade=up}
                end
            end
            seen[id]=true
        end
        -- Compare an item once, then retain each distinct instance where it drops.
        local value=upgrades[id]
        local range=A.DungeonCatalog.recommendedLevels[src.instanceId]
        if value and E.sites[src.siteKey][id][1]==src and
            (not range or range[2]>=60 or (value.upgrade.levelDelta or 0)>0) then
            local list=src.raid and out.raid or out.party
            list[#list+1]={source=src,item=value.item,upgrade=value.upgrade}
        end
    end
    local function better(a,b)
        if a.upgrade.delta~=b.upgrade.delta then return a.upgrade.delta>b.upgrade.delta end
        return a.source.id<b.source.id
    end
    table.sort(out.party,better);table.sort(out.raid,better)
    return out
end

local function readItem(id)
    if C_Item.GetItemInfoInstant then
        local known,_,_,slot=C_Item.GetItemInfoInstant(id)
        if known and slot=="" then return end
    end
    -- Avoid adding hundreds of speculative loot IDs to the planner refresh list.
    if not C_Item.GetItemInfo(id) then
        if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
        return {pending=true}
    end
    return A.Items:Read(id,nil,nil,true)
end

function E.Tick()
    local s=A.state
    if (s.level or 0)<60 or not A.indexReady or not s.equipment or A.char.paused or s.inInstance then
        A.jobs.endgame=nil
        return
    end
    if InCombatLockdown() then return end
    if not A.DungeonCatalog or s.clientVersion~=A.DungeonCatalog.version or not C_Item or not C_Item.GetItemInfo then
        E.unavailable=true
        return
    end
    E.unavailable=nil
    if not E.statsAt or GetTime()>=E.statsAt then
        E.statsAt=GetTime()+2
        local _,stats=E.Profile(s)
        if stats~=E.stats then E.stats=stats;A.dirty=true end
    end
    if E.state~=s then
        E.state=s
        local key=signature(s)
        if key~=E.key then
            E.key,E.rows,E.retryAt,E.tries=key,nil,nil,0
            A.jobs.endgame=nil
            A.dirty=true
        end
    end
    if not E.key or A.jobs.endgame or E.rows and (not E.retryAt or GetTime()<E.retryAt) then return end
    A:Queue("endgame",function()
        local start,n=debugprofilestop(),0
        local rows=E.Compare(s,function(id)
            if n>=10 or debugprofilestop()-start>=0.7 then
                repeat coroutine.yield() until not InCombatLockdown()
                start,n=debugprofilestop(),0
            end
            n=n+1
            return readItem(id)
        end)
        E.rows=rows
        E.tries=E.tries+1
        E.retryAt=rows.pending>0 and E.tries<3 and GetTime()+2 or nil
        A.dirty=true
    end)
end
