local _,A=...
local C=A.CombatXP
local function accessible(v)
    return not canaccessvalue or canaccessvalue(v)
end
local function rawRest()
    if not GetXPExhaustion then return end
    local n=GetXPExhaustion()
    if accessible(n) and (n==nil or type(n)=="number" and n>=0) then return n or 0 end
end
local function history()
    if type(A.char.combatHistory)~="table" then A.char.combatHistory={} end
    return A.char.combatHistory
end
local function validRecord(key,row)
    if type(key)~="string" or type(row)~="table" or #key>512 or type(row.n)~="number" or not (row.n>0 and row.n<math.huge) then return false end
    if key:sub(-6)==":visit" then
        return type(row.xp)=="number" and row.xp>0 and row.xp<math.huge and type(row.seconds)=="number" and row.seconds>0 and row.seconds<=4*3600
    end
    return type(row.mean)=="number" and row.mean>=0 and row.mean<math.huge
end
function C.NormalizeHistory(char)
    if char.restXPUnits~=1 and char.restXPUnits~=2 then char.restXPUnits=nil end
    if type(char.combatEpoch)~="string" or not char.combatEpoch:match("^%d+:%d+$") then char.combatEpoch=nil end
    if type(char.combatHistory)~="table" then char.combatHistory=nil;return end
    for key,row in pairs(char.combatHistory) do
        if not validRecord(key,row) then char.combatHistory[key]=nil end
    end
end
local function learn(key,value,weight)
    local store=history()
    local row=store[key]
    if not validRecord(key,row) then row=nil end
    local n=row and math.min(row.n,50) or 0
    store[key]={n=n+weight,mean=((row and row.mean or 0)*n+value*weight)/(n+weight)}
end

-- Use the client's own kill messages. Unnamed XP, quests and exploration cannot match.
local messages
local function formatPattern(fmt)
    local pattern,order,seq={}, {},0
    local i=1
    while i<=#fmt do
        local rest=fmt:sub(i)
        local slot,kind=rest:match("^%%(%d+)%$([ds])")
        local token=slot and ("%"..slot.."$"..kind) or rest:match("^%%[ds]")
        if token then
            seq=seq+1;order[tonumber(slot) or seq]=seq
            pattern[#pattern+1]=token:sub(-1)=="d" and "(%d+)" or "(.-)"
            i=i+#token
        else
            pattern[#pattern+1]=fmt:sub(i,i):gsub("(%W)","%%%1")
            i=i+1
        end
    end
    return {pattern="^"..table.concat(pattern).."$",order=order}
end
function C.ReadKill(message)
    if not accessible(message) or type(message)~="string" then return end
    if not messages then
        messages={}
        for _,kind in ipairs({"FIRSTPERSON","EXHAUSTION1","EXHAUSTION2","EXHAUSTION4","EXHAUSTION5"}) do
            for _,suffix in ipairs({"","_GROUP"}) do
                local fmt=_G["COMBATLOG_XPGAIN_"..kind..suffix]
                if type(fmt)=="string" then
                    local row=formatPattern(fmt)
                    row.rested=kind=="EXHAUSTION1" or kind=="EXHAUSTION2"
                    messages[#messages+1]=row
                end
            end
        end
    end
    for _,row in ipairs(messages) do
        local values={message:match(row.pattern)}
        if values[1] then
            local total=tonumber(values[row.order[2]])
            local bonus=0
            if row.rested then bonus=tonumber((values[row.order[3]] or ""):match("%d+")) end
            if total and bonus and bonus<=total and total>0 then return values[row.order[1]],total-bonus,bonus end
        end
    end
end

local function currentKey(s)
    return C.Context(s,s.inInstance and s.instanceId)
end

local function aura(id)
    return C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID and C_UnitAuras.GetPlayerAuraBySpellID(id)
end

local function restState(raw,maxXP)
    local bonus=raw and math.floor(raw/(A.char.restXPUnits==1 and 1 or 2))
    local resting=IsResting and IsResting() or aura(1229451) or aura(1325299)
    if not resting or not bonus or not maxXP or maxXP<=0 then return bonus,bonus or "?" end
    -- Re-evaluate at the ordinary and advanced tent caps, and at the exact value when rest ends.
    local band=bonus>=C.CampCap(maxXP,20) and 20 or bonus>=C.CampCap(maxXP,5) and 5 or bonus>0 and 1 or 0
    return bonus,"rest:"..band
end

function C.Snapshot(s)
    s.restedBonus,C.restKey=restState(rawRest(),s.maxXP)
    s.plannedDifficulty=GetDungeonDifficultyID and GetDungeonDifficultyID()
    local levels={}
    for i=1,s.groupSize do
        local unit=s.group and s.group.raid and ("raid"..i) or i==1 and "player" or "party"..(i-1)
        local level=UnitLevel(unit)
        if accessible(level) and type(level)=="number" and level>0 then
            levels[#levels+1]=level
            s.highestGroupLevel=math.max(s.highestGroupLevel or 0,level)
        end
    end
    table.sort(levels)
    s.partyLevelSum=0
    for _,level in ipairs(levels) do s.partyLevelSum=s.partyLevelSum+level end
    if #levels~=s.groupSize then s.partyLevelSum=nil end
    s.partyLevels=s.groupSize.."@"..table.concat(levels,",")
    local tent=C.Tent(s)
    s.tentPercent=tent and tent.percent
    local epoch=tostring(s.clientBuild)..":"..s.level
    if A.char.combatEpoch and epoch~=A.char.combatEpoch then
        -- Keep nearby levels for visit estimates. Never import samples from another build.
        for key in pairs(type(A.char.combatHistory)=="table" and A.char.combatHistory or {}) do
            local build,level=tostring(key):match("^(%d+):(%d+):")
            if build~=tostring(s.clientBuild) or not level or math.abs(tonumber(level)-s.level)>2 then
                A.char.combatHistory[key]=nil
            end
        end
    end
    A.char.combatEpoch=epoch
    C.AfterSnapshot(s)
    -- Records are replaced, never edited while a planner coroutine reads its snapshot.
    s.combatHistory={}
    for key,row in pairs(type(A.char.combatHistory)=="table" and A.char.combatHistory or {}) do
        if validRecord(key,row) then s.combatHistory[key]=row end
    end
    return table.concat({C.restKey,s.partyLevels,s.tentPercent or 0,C.revision or 0},":")
end

local function endVisit()
    local visit=C.visit
    if visit and visit.boss and visit.xp>0 and not visit.invalid then
        local seconds=GetTime()-visit.start
        if seconds>60 and seconds<=4*3600 then
            local store,key=history(),visit.key..":visit"
            local old=store[key]
            if not validRecord(key,old) then old=nil end
            local n=old and math.min(old.n,10) or 0
            store[key]={n=n+1,seconds=((old and old.seconds or 0)*n+seconds)/(n+1),
                xp=((old and old.xp or 0)*n+visit.xp)/(n+1)}
        end
    end
    C.visit=nil
end

-- A drop sample counts only kills while actively pursuing this NPC's item at this location.
local function drops(s)
    local action=A.plan and A.plan.fallback
    local choice=action and action.questId and A.plan.taskOrder
    local mob
    for _,task in ipairs(choice or {}) do
        if task.questId==action.questId then
            for _,step in ipairs(task.stages or {}) do
                if step.combat and step.combat.drop and action.kind=="objective" and
                    (step==action or action.objectiveIndex and step.objectiveIndex==action.objectiveIndex or
                    action.targetKind=="item" and action.targetId==step.combat.drop) then mob=step.combat;break end
            end
            break
        end
    end
    local old=C.drop
    if old then
        local count=(s.bags or {})[old.item] or 0
        if count<old.have then old.have=count end
        if count>old.have and (old.kills>0 or old.partial) and (old.looted or 0)>0 and currentKey(s)==old.context then
            local gained=math.min(count-old.have,old.looted)
            learn(old.key,old.kills/gained,gained)
            old.kills,old.have,old.looted=0,count,old.looted-gained
            old.partial=old.looted>0
            if not old.partial then old.sources=nil end
            C.revision=(C.revision or 0)+1
        end
    end
    if mob then
        local context=currentKey(s)
        local key=context..":drop:"..mob.id..":"..mob.drop
        if not old or old.key~=key or old.quest~=action.questId then
            C.drop={key=key,context=context,quest=action.questId,item=mob.drop,npc=mob.id,name=mob.name,kills=0,have=(s.bags or {})[mob.drop] or 0}
        end
    else C.drop=nil end
end
function C.AfterSnapshot(s)
    if A.settings.learn==false or A.char.paused then C.drop,C.entered,C.visit,C.pull,C.site=nil,nil,nil,nil,nil;return end
    drops(s)
    if C.entered and s.inInstance and s.instanceType=="party" and not C.visit then
        C.visit={instance=s.instanceId,key=currentKey(s),start=GetTime(),xp=0,
            group=s.group and s.group.members,size=s.groupSize,role=s.role,tree=s.talentTree,difficulty=s.instanceDifficultyId}
    end
    C.entered=nil
    local v=C.visit
    if v and (s.dead or UnitIsAFK and UnitIsAFK("player") or s.inInstance and
        (v.instance~=s.instanceId or v.group~=(s.group and s.group.members) or v.size~=s.groupSize or
         v.role~=s.role or v.tree~=s.talentTree or v.difficulty~=s.instanceDifficultyId)) then v.invalid=true end
end

local advanced,ordinary=288185,279978
local function ready(id)
    local get=C_Container and C_Container.GetItemCooldown or GetItemCooldown
    if not get then return false end
    local start,duration,enabled=get(id)
    return accessible(start) and accessible(duration) and type(start)=="number" and type(duration)=="number" and
        (enabled==true or enabled==1) and start+duration<=GetTime()
end
function C.OwnTent(s)
    if PlayerHasToy and PlayerHasToy(advanced) and ready(advanced) then return 20 end
    if ((s.bags or {})[ordinary] or 0)==0 or not ready(ordinary) then return end
    local leather=s.skills and s.skills[165]
    if leather==nil and C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID then
        local skill=C_SkillInfo.GetSkillLineInfoByID(165);leather=skill and skill.rank
    end
    if (leather or 0)>=20 then return 5 end
end

function C.Tent(s)
    if not s or s.inInstance or s.dead or s.onTaxi or s.group and s.group.raid or not s.restedBonus or
        InCombatLockdown and InCombatLockdown() or aura(1229451) or aura(1325299) then return end
    local best=C.OwnTent(s)
    local tent=best and {name=best==20 and "探险帐篷" or "营地帐篷",percent=best}
    local camp=C.placed
    if camp and GetTime()<camp.expires and (camp.unit=="player" or UnitGUID(camp.unit)==camp.guid) then
        local dist=s.position and A.Navigation and A.Navigation:Distance(s.position,camp.point,true)
        if dist and dist<=12 and camp.percent>=(best or 0) then return {placed=true,percent=camp.percent} end
    end
    for name,peer in pairs(A.settings.partySync and A.Party and A.Party.camps or {}) do
        local member=A.Party.members[name]
        if member and member.guid==peer.guid and peer.percent>(best or 0) and GetTime()-peer.seen<=25 and
            CheckInteractDistance and CheckInteractDistance(member.unit,3) then
            best=peer.percent;tent={peer=member.name,percent=best}
        end
    end
    if (not tent or tent.percent<=5) and aura(1229487) then return {placed=true,percent=5} end
    return tent
end

function C.Event(event,...)
    local s=A.state
    if event=="PLAYER_ENTERING_WORLD" then
        local login,reload=...
        local _,kind,_,_,_,_,_,instance=GetInstanceInfo()
        if login or reload then C.visit=nil
        elseif C.visit and (kind~="party" or instance~=C.visit.instance) then endVisit() end
        C.entered=not login and not reload and kind=="party" and C.previousInstance~=instance
        C.previousInstance=kind=="party" and instance or nil
        C.pull,C.lastEnd,C.placed,C.drop,C.site=nil,nil,nil,nil,nil
        C.lastRaw,C.pendingBonus=rawRest(),0
        return
    elseif event=="UNIT_SPELLCAST_SUCCEEDED" then
        local unit,_,spell=...
        if accessible(spell) and accessible(unit) and (spell==1325145 or spell==1307230) and (unit=="player" or unit and unit:match("^party[1-4]$")) then
            local map=C_Map.GetBestMapForUnit(unit)
            local pos=map and C_Map.GetPlayerMapPosition(map,unit)
            if pos then C.placed={unit=unit,guid=UnitGUID(unit),point={map=map,x=pos.x,y=pos.y},
                percent=spell==1325145 and 20 or 5,expires=GetTime()+15*60};A.dirty=true end
        end
        return
    elseif event=="UPDATE_EXHAUSTION" then
        C.settleAt=GetTime()+0.35
        return
    end
    if not s or not s.level or s.level>=60 or A.char.paused or A.settings.learn==false or s.group and s.group.raid then
        C.pull,C.visit,C.lastEnd=nil,nil,nil;return
    end
    local now=GetTime()
    if event=="PLAYER_REGEN_DISABLED" then
        local key=currentKey(s)
        local start=C.lastEnd and C.lastKey==key and now-C.lastEnd<=45 and C.lastEnd or now
        C.pull={start=start,key=key,count=0,base=0}
    elseif event=="PLAYER_REGEN_ENABLED" then
        if C.pull and C.pull.count>0 and now>C.pull.start and now-C.pull.start<300 then
            learn(C.pull.key..":pace",(now-C.pull.start)/C.pull.count,C.pull.count)
            if not s.inInstance and s.position then
                local site=C.site
                local dist=site and site.key==C.pull.key and A.Navigation:Distance(s.position,site.point,true)
                if not dist or dist>100 or now-site.last>120 then
                    site={point=s.position,key=C.pull.key,start=C.pull.start,pulls=0,base=0}
                end
                C.site={point=site.point,key=site.key,start=site.start,last=now,
                    pulls=site.pulls+1,base=site.base+C.pull.base}
            end
            C.lastEnd,C.lastKey=now,C.pull.key
            C.revision=(C.revision or 0)+1
            A:RequestRefresh(true)
        end
        C.pull=nil
    elseif event=="LOOT_OPENED" and C.drop and GetLootSourceInfo and GetNumLootItems and GetLootSlotLink then
        local observed={}
        for slot=1,GetNumLootItems() do
            local link=GetLootSlotLink(slot)
            if accessible(link) and type(link)=="string" and tonumber(link:match("item:(%d+)"))==C.drop.item then
                local sources={GetLootSourceInfo(slot)}
                for i=1,#sources,2 do
                    local guid,n=sources[i],sources[i+1]
                    if accessible(guid) and type(guid)=="string" and A.Merchant.NpcId(guid)==C.drop.npc and
                        accessible(n) and type(n)=="number" and n>0 then observed[guid]=(observed[guid] or 0)+n end
                end
            end
        end
        local drop=C.drop
        drop.sources=drop.sources or {}
        for guid,quantity in pairs(observed) do
            local previous=drop.sources[guid] or 0
            if quantity>previous then
                drop.looted=(drop.looted or 0)+quantity-previous
                drop.sources[guid]=quantity
            end
        end
    elseif event=="CHAT_MSG_COMBAT_XP_GAIN" then
        local name,base,bonus=C.ReadKill(...)
        if not name then return end
        local key=currentKey(s)
        learn(key..":mob:"..name,base,1)
        if C.pull and C.pull.key==key then C.pull.count=C.pull.count+1;C.pull.base=C.pull.base+base end
        if C.drop and C.drop.context==key and C.drop.name==name then C.drop.kills=C.drop.kills+1 end
        if C.visit and s.inInstance and C.visit.instance==s.instanceId then C.visit.xp=C.visit.xp+base end
        C.pendingBonus=(C.pendingBonus or 0)+bonus
        C.settleAt=now+0.35
    elseif event=="ENCOUNTER_END" then
        local id=...
        if C.visit and A.Dungeon.encounterVisit and A.Dungeon.encounterVisit.instanceId==C.visit.instance and
            A.Dungeon.encounterVisit.kills[id] then C.visit.boss=true end
    elseif event=="PLAYER_DEAD" or event=="PLAYER_LOGOUT" then
        C.pull,C.lastEnd,C.visit,C.site=nil,nil,nil,nil
    end
end

function C.Tick()
    local now=GetTime()
    if C.settleAt and now>=C.settleAt then
        local raw=rawRest()
        local bonus=C.pendingBonus or 0
        if raw and C.lastRaw and bonus>0 then
            local ratio=(C.lastRaw-raw)/bonus
            if (ratio==1 or ratio==2) and A.char.restXPUnits~=ratio then A.char.restXPUnits=ratio;A:RequestRefresh(true) end
        end
        if raw and C.lastRaw and raw>C.lastRaw and C.placed and C.placed.expires>now and A.state.maxXP and
            (aura(1229451) or aura(1325299)) then
            local nominal=C.CampCap(A.state.maxXP,C.placed.percent)
            for scale=1,2 do
                if math.abs(raw-nominal*scale)<=1 and A.char.restXPUnits~=scale then
                    A.char.restXPUnits=scale;A:RequestRefresh(true)
                end
            end
        end
        local _,key=restState(raw,A.state.maxXP)
        if key~=C.restKey then A:RequestRefresh(true) end
        C.lastRaw,C.pendingBonus,C.settleAt=raw,0,nil
    end
    if now<(C.nextTentCheck or 0) then return end
    C.nextTentCheck=now+2
    local s=A.state
    if type(C.restKey)=="string" and C.restKey:sub(1,5)=="rest:" then
        local _,key=restState(rawRest(),s.maxXP)
        if key~=C.restKey then A:RequestRefresh(true) end
    end
    if A.char.paused or A.settings.learn==false then C.site=nil end
    if A.settings.learn~=false and not A.char.paused and A.plan~=C.dropPlan then
        C.dropPlan=A.plan
        if s.partyLevels then drops(s) end
    end
    if C.visit and (A.char.paused or A.settings.learn==false or UnitIsAFK and UnitIsAFK("player")) then C.visit.invalid=true end
    local tent=not A.char.paused and not A.error and C.Tent(s)
    local percent=tent and tent.percent or nil
    if percent~=C.lastPercent then C.lastPercent=percent;A:RequestRefresh(true) end
    local plan=A.plan
    local grind=plan and not A.char.paused and not A.error and C.Grind(s,plan,C.site,now) or nil
    if grind~=C.grindHint then C.grindHint=grind;A.dirty=true end
    local hint=tent and plan and C.Reminder(s,plan,plan.fallback,tent) or nil
    if hint~=C.hint then C.hint=hint;A.dirty=true end
end
