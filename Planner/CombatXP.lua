local _,A=...
local C={}
A.CombatXP=C

local function copy(t)
    local out={}
    for k,v in pairs(t or {}) do out[k]=v end
    return out
end

local function grey(level)
    if level<=5 then return 0 end
    if level<40 then return level-5-math.floor(level/10) end
    return level-1-math.floor(level/5)
end

function C.CanEarn(s,level)
    return type(level)=="number" and level>grey(s.highestGroupLevel or s.level)
end

-- Bootstrap for ordinary outdoor kills. Prefer the player's actual personal share.
local zeroDiff={{8,5},{10,6},{12,7},{16,8},{20,9},{30,11},{40,12},{45,13},{50,14},{55,15},{60,16},{101,17}}
local function normalXP(level,mob)
    if mob<=grey(level) then return 0 end
    local base=45+5*level
    if mob>=level then return base*(1+0.05*math.min(4,mob-level)) end
    for _,row in ipairs(zeroDiff) do
        if level<row[1] then return base*(1-(level-mob)/row[2]) end
    end
end

function C.Context(s,instance)
    local difficulty=s.instanceDifficultyId or s.plannedDifficulty
    if not difficulty or difficulty==0 then difficulty=1 end
    return table.concat({s.clientBuild or "",s.level or 0,s.talentTree or 0,s.role or "",
        s.partyLevels or tostring(s.groupSize or 1),instance or 0,
        instance and difficulty or 0},":")
end

local groupBonus={1,1,7/6,1.3,1.4}

local function estimateUnit(mob,level)
    local highest=math.max(mob.highest or level,level)
    if mob.hi<=grey(highest) then return 0 end
    if mob.rank~=0 and mob.rank~=1 then return end
    if mob.size>1 and (not groupBonus[mob.size] or not mob.highest or not mob.levelSum or mob.levelSum<=0) then return end
    local xp=(normalXP(highest,mob.lo)+normalXP(highest,mob.hi))/2
    if mob.rank==1 then xp=xp*(mob.instance and 2.5 or 2) end
    if mob.size>1 then xp=xp*groupBonus[mob.size]*level/(mob.levelSum+level-mob.playerLevel) end
    return xp
end

-- Keep the target facts so later kills can be priced at the level reached on the route.
function C.Describe(stage,s,data)
    if stage.kind~="objective" or not stage.need or stage.need<=0 or s.level>=60 or
        not data.db or not data.db.Npc or not data.db.Npc.Get or s.group and s.group.raid then return end
    local point=stage.position
    if not point or point.areaOnly or point.sourceKind=="vendor" or point.sourceKind=="trigger" then return end
    local id,drop
    if stage.targetKind=="killcredit" and stage.objectiveType=="monster" and point.entityKind=="npc" and stage.npcIds and #stage.npcIds==1 then id=point.entityId
    elseif stage.targetKind=="npc" and (not stage.objectiveType or stage.objectiveType=="monster") then id=stage.targetId
    elseif stage.targetKind=="item" and point.entityKind=="npc" then id,drop=point.entityId,stage.targetId
    elseif stage.targetKind=="item" and not point.entityKind and data.db.Item and stage.targetId then
        local get=data.db.Item.Get
        local sources=get(stage.targetId,"npcDrops")
        if sources and #sources==1 and not next(get(stage.targetId,"objectDrops") or {}) and
            not next(get(stage.targetId,"vendors") or {}) then id,drop=sources[1],stage.targetId end
    else return end
    if not id then return end
    local npc=data.db.Npc.Get
    local name=npc(id,"name")
    if not name or name=="" or A.UI and A.UI.ObjectiveIcon and A.UI.ObjectiveIcon(stage)=="talk" then return end
    local friendly=npc(id,"friendlyToFaction")
    if friendly=="AH" or friendly=="A" and s.faction=="Alliance" or friendly=="H" and s.faction=="Horde" then return end
    local lo,hi,rank=npc(id,"minLevel"),npc(id,"maxLevel"),npc(id,"rank")
    if type(lo)~="number" or type(hi)~="number" or lo<1 or hi<lo or hi>100 then return end
    local instance=A.Dungeon and A.Dungeon.TaskInstance and A.Dungeon.TaskInstance(point,s,data,stage.areaId)
    local key=C.Context(s,instance and instance.instanceId)
    local history=s.combatHistory or {}
    local xp=history[key..":mob:"..name]
    local pace=history[key..":pace"]
    local cost=pace and pace.mean
    local size=s.groupSize or 1
    local mob={key=tostring(point.map)..":"..id,id=id,name=name,drop=drop,lo=lo,hi=hi,rank=rank,
        playerLevel=s.level,size=size,highest=size>1 and s.highestGroupLevel or nil,
        levelSum=s.partyLevelSum,instance=not not instance}
    mob.unit=xp and xp.mean or estimateUnit(mob,s.level)
    local yield=drop and history[key..":drop:"..id..":"..drop]
    mob.perItem=yield and yield.mean
    mob.seconds=cost or (mob.unit and (rank==1 and 45 or 20)*1.16^math.max(-5,math.min(5,hi-s.level))/math.sqrt(size) or nil)
    return mob
end

-- Immutable prefix ledger. An acceptance snapshots kills up to that instant.
-- A shared drop must be looted again when its physical items are reserved for another hand-in.
function C.Project(choice,s,prior)
    local kills,accepted,used=prior and prior.kills,prior and prior.accepted,prior and prior.used
    local base,seconds=0,0
    local level,rest=s.level,s.restedBonus or 0
    local nextLevelXP=not s.xpUncertain and s.maxXP and s.maxXP>0 and s.maxXP-(s.xp or 0)
    local curve
    for _,stage in ipairs(choice.stages or {}) do
        local mob=stage.combat
        if stage.kind=="accept" and kills then
            accepted=copy(accepted);accepted[choice.questId]=kills
        elseif mob and mob.unit and mob.seconds and (not mob.drop or mob.perItem) then
            local need=stage.itemGain or math.max(0,(stage.need or 0)-(stage.have or 0))
            local priorKills=kills and kills[mob.key] or 0
            local start=accepted and accepted[choice.questId]
            local baseline=start and start[mob.key] or 0
            local itemKey=mob.drop and (mob.key..":"..mob.drop)
            if itemKey then baseline=math.max(baseline,used and used[itemKey] or 0) end
            local amount=need*(mob.perItem or 1)
            local extra=math.max(0,baseline+amount-priorKills)
            if amount>0 and itemKey then used=copy(used);used[itemKey]=baseline+amount end
            if extra>0 then
                kills=copy(kills);kills[mob.key]=priorKills+extra
                seconds=seconds+extra*mob.seconds
                while extra>0 and level<60 do
                    local unit=mob.unit
                    if mob.playerLevel and level~=mob.playerLevel then unit=estimateUnit(mob,level) end
                    if not unit or unit<=0 then break end
                    local count=extra
                    local possible=math.floor(base+count*unit+0.5)
                    if nextLevelXP and possible+C.Bonus(possible,rest)>=nextLevelXP then
                        -- Only the kill that crosses the threshold is priced at the old level.
                        local required=math.ceil(math.max(nextLevelXP/2,nextLevelXP-rest))
                        count=math.min(extra,math.max(1,math.ceil((required-0.5-base)/unit)))
                    end
                    base=base+count*unit
                    extra=extra-count
                    local rounded=math.floor(base+0.5)
                    local earned=rounded+C.Bonus(rounded,rest)
                    while nextLevelXP and earned>=nextLevelXP and level<60 do
                        level=level+1
                        curve=curve or A.Progression and A.Progression.Curve(s)
                        nextLevelXP=curve and curve[level] and nextLevelXP+curve[level]
                    end
                end
            end
        end
    end
    local ledger=prior
    if (kills or accepted or used) and (not prior or kills~=prior.kills or accepted~=prior.accepted or used~=prior.used) then
        ledger={kills=kills,accepted=accepted,used=used}
    end
    return math.floor(base+0.5),seconds,ledger
end

function C.Bonus(base,rest)
    return math.min(base,rest or 0)
end

-- The tent grants a budget of *extra* kill XP. Raw exhaustion units only matter at the API boundary.
function C.CampCap(maxXP,percent)
    return math.floor(maxXP*percent/100)
end

function C.CampGain(s,base,percent)
    if not percent or not s.restedBonus or not s.maxXP then return 0 end
    local cap=C.CampCap(s.maxXP,percent)
    return math.max(0,C.Bonus(base,cap)-C.Bonus(base,s.restedBonus))
end

function C.Reminder(s,plan,action,tent)
    if not tent or not s.restedBonus or not s.maxXP or s.maxXP<=0 or s.level>=60 or
        s.dead or s.onTaxi or s.inInstance or s.group and s.group.raid or not action or plan.maintenance or plan.serviceStop then return end
    if C.CampGain(s,math.huge,tent.percent)<=0 then return end
    local entry=action.kind=="dungeonWait"
    local suggested=plan.suggestedDungeon
    if not entry and not (s.locked or s.taskBatch or s.regionTarget or s.gearTarget) and (s.groupSize or 1)>1 and suggested and suggested.priority==1 then
        local target=suggested.actions and suggested.actions[1]
        local yards=target and target.position and A.Navigation:Distance(s.position,target.position,true)
        entry=yards and yards<=100
    end
    if action.kind=="dungeonEnter" and action.position and A.Navigation then
        local distance=A.Navigation:Distance(s.position,action.position,true)
        entry=distance and distance<=100
    end
    local run=plan.taskBatch and plan.taskBatch.id or suggested and (not action.siteName or action.siteName==suggested.title) and suggested.dungeonId
    local dungeon=run and A.DungeonCatalog and A.DungeonCatalog.entries[run]
    local sample=dungeon and C.Run(s,dungeon.instanceId)
    local queue=plan.taskQueue
    local base=entry and sample and sample.xp or not entry and queue and queue.baseKillXP
    if entry and not sample and plan.taskBatch then
        local expected=0
        for _,choice in ipairs(plan.taskChoices or {}) do
            if choice.status=="objective" then
                local xp=C.Project(choice,s)
                expected=math.max(expected,xp)
            end
        end
        if expected>0 then base=expected end
    end
    local text=tent.placed and "在附近的帐篷坐满1分钟" or tent.peer and
        ("请"..tent.peer.."在营火旁搭帐篷，一起坐满1分钟") or "在营火旁搭"..tent.name.."，坐满1分钟"
    if not base then
        if entry and s.restedBonus==0 then return "进本前休息 · "..text.."，补充休息经验。" end
        return
    end
    local gain=C.CampGain(s,base,tent.percent)
    if gain<=0 then return end
    -- During an explicit group wait the minute overlaps the existing wait.
    if action.kind~="dungeonWait" then
        local rate=entry and sample and sample.xp/sample.seconds or queue and queue.seconds>0 and queue.xp/queue.seconds
        if rate and gain<=rate*60 or not rate and not entry then return end
    end
    return string.format("%s · %s，本段预计多获 %d 击杀经验。",entry and "进本前休息" or "打怪前休息",text,gain)
end

-- Offer another short pull only from recent, nearby evidence on this character.
function C.Grind(s,plan,site,now)
    if not site or site.pulls<3 or site.last-site.start<60 or now-site.last>90 or
        s.level>=60 or s.inInstance or s.dead or s.onTaxi or s.locked or s.regionTarget or s.gearTarget or s.taskBatch or
        s.serviceStop or plan.maintenance or plan.serviceStop or site.key~=C.Context(s) then return end
    local action=plan.fallback
    if action and (action.kind=="turnin" or action.kind=="dungeonEnter" or action.kind=="service") then return end
    local yards=A.Navigation:Distance(s.position,site.point,true)
    if not yards or yards>100 then return end
    local queue=plan.taskQueue
    if not queue or not queue.xpKnown or queue.seconds<=0 then return end
    local span=math.min(300,queue.seconds)
    local base=site.base/(site.last-site.start)*span
    local gain=base+C.Bonus(base,s.restedBonus)
    local routeRate=A.TaskGuide.RouteRate(s,queue.seconds,queue.xp,queue.baseKillXP)
    if gain/span<=routeRate*1.1 then return end
    return string.format("附近清怪 · 按刚才 %d 波估算，每分钟 %d 经验，当前任务路线约 %d。",site.pulls,
        math.floor(gain/span*60+0.5),math.floor(routeRate*60+0.5))
end

function C.Run(s,instance)
    local sample=s.combatHistory and s.combatHistory[C.Context(s,instance)..":visit"]
    return sample and sample.seconds>0 and sample or nil
end
