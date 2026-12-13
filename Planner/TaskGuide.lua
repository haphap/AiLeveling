local _,A=...
A.TaskGuide={}
local G=A.TaskGuide
local function cacheXP(state)
    local cache=A.TaskFacts and A.TaskFacts.cacheXP
    local version=state and state.clientVersion or A.clientVersion
    local interface=state and state.interface or A.interface
    if cache and version==cache.version and interface==cache.interface then return cache end
end
function G.Counts()
    local quests,rewards,xp=0,0,0
    local cache=cacheXP()
    for _,fact in pairs(cache and cache.quests or {}) do
        quests=quests+1
        if fact.rewards then rewards=rewards+1 end
        if fact.xp then xp=xp+1 end
    end
    return quests,rewards,xp
end

local function copy(value)
    local result={};for key,item in pairs(value) do result[key]=item end;return result
end

function G.XP(q,level,state)
    if level>=60 then return end
    local active=state and state.quests and state.quests[q.id]
    if active and active.rewardXPLevel==level and active.rewardXP~=nil then return active.rewardXP end
    local facts=q.taskFacts
    local cache=cacheXP(state)
    if cache and cache.quests[q.id] then facts=cache.quests[q.id] end
    if facts and facts.xp and facts.level==q.questLevel and type(facts.level)=="number" and
        (not facts.sourceItemId or facts.sourceItemId==(q.sourceItemId or 0)) then
        local value
        for _,change in ipairs(facts.xp) do if level>=change[1] then value=change[2] else break end end
        if value~=nil then return value end
    end
end

-- Keep item requirements even when the native log says this quest alone is ready.
function G.ItemRequirements(q,state,data,reference)
    local active=(state.quests or {})[q.id]
    local descriptions,positions,identities,areas,complex
    if active then
        local context=copy(state);context.quests=copy(state.quests)
        local log=copy(active);log.objectives={};log.ready=false;context.quests[q.id]=log
        local hasItems=false
        for index,o in ipairs(active.objectives or {}) do
            log.objectives[index]=copy(o)
            if o.type=="item" or o.targetKind=="item" then log.objectives[index].finished=false;hasItems=true end
        end
        if not hasItems then return {} end
        descriptions=log.objectives
        identities=data.ObjectiveIdentities and data:ObjectiveIdentities(q,context) or {}
        positions={}
        for _,point in ipairs(data.ObjectiveTargets and data:ObjectiveTargets(q,context) or {}) do positions[point.objectiveIndex]=point end
        areas={}
        for index,identity in pairs(identities) do
            if identity.kind=="item" and not positions[index] and data.UnmappedTargetArea then
                areas[index]=data:UnmappedTargetArea(q,context,index)
            end
        end
    elseif reference then
        descriptions,positions,areas=reference.descriptions,reference.positions,reference.areas
    elseif data.ReferenceObjectiveTargets then
        descriptions,positions,complex,areas=data:ReferenceObjectiveTargets(q,state)
    end
    local result,byId={},{}
    for index,o in ipairs(descriptions or {}) do
        local identity=active and identities[index] or {kind=o.targetKind,id=o.targetId}
        if identity and identity.kind=="item" and type(o.numRequired)=="number" and o.numRequired>0 and o.numRequired%1==0 then
            local need=o.numRequired
            local old=byId[identity.id]
            if not old then
                local areaId=areas and areas[index]
                local point=positions[index]
                if not point and not areaId then
                    point=data.QuestAreaTarget and data:QuestAreaTarget(q,state) or data.AreaTarget and data:AreaTarget(q)
                end
                old={kind="objective",questId=q.id,title=q.title,text=o.text,position=point,areaId=areaId,
                    objectiveIndex=active and index or nil,expected=not active,targetKind="item",targetId=identity.id,purchase=point and point.purchase,
                    need=need,providedOnAccept=o.providedOnAccept}
                if A.CombatXP then old.combat=A.CombatXP.Describe(old,state,data) end
                byId[identity.id]=old;result[#result+1]=old
            else old.need=math.max(old.need,need) end
        end
    end
    return result
end

function G.Stages(q,state,data,first)
    local active=state.quests[q.id]
    local deliveryOnly=data.DeliveryOnly and data:DeliveryOnly(q,state)
    local area=data.QuestAreaTarget and data:QuestAreaTarget(q,state) or data.AreaTarget and data:AreaTarget(q)
    local stages,complete,reference={},true,nil
    local function add(kind,position,text,index,expected,areaId)
        if not position and not areaId then position=area end
        local stage={kind=kind,questId=q.id,title=q.title,position=position,text=position and position.travelHint or text,
            objectiveIndex=index,expected=expected,areaId=areaId}
        stages[#stages+1]=stage
        if not position then complete=false end
        return stage
    end
    local function reward(stage)
        stage.itemRequirements=G.ItemRequirements(q,state,data,reference)
        if data.Recipient then stage.recipient=data:Recipient(q,stage.position) end
        return stage
    end
    if active and active.ready then return {reward(copy(first))},first.position~=nil end
    if not active then stages[#stages+1]=copy(first);if not first.position then complete=false end end
    local added,described=0,false
    if active then
        local located,purchases={},{}
        local identities=data.ObjectiveIdentities and data:ObjectiveIdentities(q,state) or {}
        if data.ObjectiveTargets then
            local targets,vendors=data:ObjectiveTargets(q,state)
            purchases=vendors or {}
            for _,point in ipairs(targets) do located[point.objectiveIndex]=point end
        end
        local currentIndex=first.objectiveIndex
        if not currentIndex and first.position and first.position.label=="客户端任务目标" then
            local only,count=nil,0
            for index,o in ipairs(active.objectives or {}) do if not o.finished then only,count=index,count+1 end end
            if count==1 then currentIndex=only end
        end
        if not currentIndex and first.position and first.position.label=="客户端任务目标" then
            add("objective",first.position,first.text,nil,false);added=added+1
            if not area then complete=false end
        end
        local function objective(index,o)
            if not o or o.finished then return end
            local position=(index==currentIndex and first.position) or located[index]
            local areaId=not position and data.UnmappedTargetArea and data:UnmappedTargetArea(q,state,index)
            local identity=identities[index]
            local hint=not position and not areaId and data.ItemObjectiveHint and data:ItemObjectiveHint(q,identity,state)
            local stage=add("objective",position,hint or o.text or "按任务日志完成目标",index,false,areaId)
            stage.itemHint=hint
            stage.have,stage.need=o.numFulfilled,o.numRequired
            stage.purchase=purchases[index]
            if identity then stage.targetKind,stage.targetId,stage.objectiveType,stage.npcIds=identity.kind,identity.id,identity.objectiveType,identity.npcIds end
            added=added+1
        end
        if currentIndex then objective(currentIndex,(active.objectives or {})[currentIndex]) end
        for index,o in ipairs(active.objectives or {}) do if index~=currentIndex then objective(index,o) end end
    elseif data.ReferenceObjectiveTargets then
        local descriptions,positions,complex,areas,purchases=data:ReferenceObjectiveTargets(q,state)
        reference={descriptions=descriptions,positions=positions,areas=areas}
        described=#descriptions>0
        for index,o in ipairs(descriptions) do
            -- A single copy used to start this quest was already located by the
            -- pickup step. Never suppress a second copy or change the live log.
            local starter=first.pickupItem and first.pickupItem.id
            local covered=starter and o.targetKind=="item" and o.targetId==starter and o.numRequired==1
            if not o.finished and not o.providedOnAccept and not covered then
                local hint=not positions[index] and not (areas and areas[index]) and data.ItemObjectiveHint and
                    data:ItemObjectiveHint(q,{kind=o.targetKind,id=o.targetId},state)
                local stage=add("objective",positions[index],hint or o.text,nil,true,areas and areas[index])
                stage.targetKind,stage.targetId=o.targetKind,o.targetId
                stage.purchase=purchases and purchases[index]
                stage.areaTriggerId=o.areaTriggerId
                stage.criteriaTreeId=o.criteriaTreeId
                stage.have,stage.need=o.numFulfilled,o.numRequired
                if not stage.need then
                    for _,fact in ipairs(q.taskFacts and q.taskFacts.objectives or {}) do
                        if fact.kind==o.targetKind and fact.id==o.targetId and (fact.count or 0)>0 then
                            if stage.need and stage.need~=fact.count then stage.need=nil;break end
                            stage.need=fact.count
                        end
                    end
                end
                added=added+1
            end
        end
        if complex then add("objective",nil,"接取后按日志核对额外的探索、技能或声望要求。",nil,true);added=added+1 end
    end
    if added==0 and not described and not (not active and deliveryOnly) then
        add("objective",active and first.position or nil,deliveryOnly and "前往任务交付者对话，按游戏提示完成任务。" or
            "按任务日志完成要求；完成后再交付。",first.objectiveIndex,not active,active and first.areaId)
    end
    local last=stages[#stages] and stages[#stages].position
    local lookup={position=last and not last.areaOnly and last or state.position,routeState=state,
        faction=state.faction,completed=state.completed,quests={[q.id]={ready=true}}}
    local finish=data:Target(q,lookup)
    local finishArea=not finish and data.UnmappedTargetArea and data:UnmappedTargetArea(q,lookup)
    reward(add("turnin",finish,"目标全部完成后，前往交付。",nil,true,finishArea))
    if A.CombatXP then
        for _,stage in ipairs(stages) do stage.combat=A.CombatXP.Describe(stage,state,data) end
    end
    return stages,complete
end

function G.SharedObjectives(action,choices,state)
    if not action or action.kind~="objective" then return end
    local active=(state.quests or {})[action.questId]
    if not active or active.ready then return end
    local index=action.objectiveIndex
    if not index then
        for i,objective in ipairs(active.objectives or {}) do
            if not objective.finished then if index then return end;index=i end
        end
    end
    local function included(choice)
        local quest=(state.quests or {})[choice.questId]
        return quest and not quest.ready and not choice.lowValue and not choice.entryBlocked and
            not (state.skipped or {})[choice.questId] and not (state.chainDeferred or {})[choice.questId]
    end
    local function usable(stage)
        if not stage.targetId then return end
        if stage.targetKind=="item" or stage.targetKind=="object" then return true end
        return (stage.targetKind=="npc" or stage.targetKind=="killcredit") and
            (not stage.objectiveType or stage.objectiveType=="monster" or stage.objectiveType=="killcredit")
    end
    local source
    for _,choice in ipairs(choices or {}) do
        if choice.questId==action.questId and included(choice) then
            for _,stage in ipairs(choice.stages or {}) do
                if stage.kind=="objective" and stage.objectiveIndex==index and usable(stage) then source=stage;break end
            end
        end
    end
    if not source then return end
    local npc=source.targetKind=="npc" and source.targetId or source.targetKind=="killcredit" and
        source.position and source.position.entityKind=="npc" and source.position.entityId
    local matches,seen={},{}
    for _,choice in ipairs(choices or {}) do
        if not seen[choice.questId] and included(choice) then
            for _,stage in ipairs(choice.stages or {}) do
                local objective=stage.objectiveIndex and (state.quests[choice.questId].objectives or {})[stage.objectiveIndex]
                if stage.kind=="objective" and objective and not objective.finished and usable(stage) then
                    local same=stage.targetKind==source.targetKind and stage.targetId==source.targetId or npc and stage.targetKind=="npc" and stage.targetId==npc
                    if not same and npc and stage.targetKind=="killcredit" then
                        for _,id in ipairs(stage.npcIds or {}) do if id==npc then same=true;break end end
                    end
                    if same then
                        local entry={questId=choice.questId,objectiveIndex=stage.objectiveIndex}
                        if choice.questId==action.questId then table.insert(matches,1,entry) else matches[#matches+1]=entry end
                        seen[choice.questId]=true;break
                    end
                end
            end
        end
    end
    if #matches>1 and seen[action.questId] then return matches,source.targetKind end
end

-- Group by the actual recipient, never by the quest giver or just a shared coordinate.
function G.ItemLimit(id,state)
    local reference=A.ItemLimits
    if reference and (state.clientVersion or A.clientVersion)==reference.version and
        (state.interface or A.interface)==reference.interface then
        return reference.counts[id]
    end
end

function G.ItemGainBlocked(action,state,bags)
    bags=bags or state.bags or {}
    local gains={}
    for id,count in pairs(action.gainItems or {}) do gains[id]=count end
    if action.itemGain and action.itemGain>0 then gains[action.targetId]=(gains[action.targetId] or 0)+action.itemGain end
    for id,count in pairs(gains) do
        local limit=G.ItemLimit(id,state)
        if limit and (bags[id] or 0)+count>limit then return true end
    end
    return false
end

function G.DeliveryGroups(choices,state,planned,includeAccepts)
    local groups,byKey,byQuest={},{},{}
    local shortages={}
    for _,choice in ipairs(planned or choices or {}) do shortages[choice.questId]=choice.itemShortage end
    for _,choice in ipairs(choices or {}) do
        local id=choice.questId
        local active=(state.quests or {})[id]
        local last=choice.stages and choice.stages[#choice.stages]
        local p=last and last.kind=="turnin" and (last.recipient or last.position)
        local accepting=includeAccepts and choice.stages and choice.stages[1] and choice.stages[1].kind=="accept"
        if (active or accepting) and not choice.lowValue and not choice.entryBlocked and not (state.skipped or {})[id] and not (state.chainDeferred or {})[id] and
            p and p.entityKind and p.entityId then
            local key=p.entityKind..":"..p.entityId
            -- Entry/prerequisite turn-ins must not wait for rewards earned behind that entry.
            if choice.preparingQuest or choice.dungeonPreparation then key=key..":preparation" end
            local group=byKey[key]
            if not group then
                group={key=key,title=p.entityName or ((p.entityKind=="npc" and "NPC #" or "对象 #")..p.entityId),choices={},ready=0,items={}}
                byKey[key]=group;groups[#groups+1]=group
            end
            group.choices[#group.choices+1]=choice
            for _,requirement in ipairs(last.itemRequirements or {}) do
                local item=requirement.targetId
                group.items[item]=(group.items[item] or 0)+requirement.need
                local limit=G.ItemLimit(item,state)
                if limit and group.items[item]>limit then group.splitDelivery=true end
            end
            if active and active.ready and not shortages[id] then group.ready=group.ready+1 end
            byQuest[id]=group
        end
    end
    local batches={}
    for _,group in ipairs(groups) do
        if #group.choices>1 then batches[#batches+1]=group
        else byQuest[group.choices[1].questId]=nil end
    end
    return batches,byQuest
end

-- Equal task execution costs cancel out when ordering the same tasks; compare movement only.
function G.Distance(origin,choice,navigation,state)
    if not choice.stagesComplete or not origin or not navigation then return end
    local geometric,seconds=0,0
    local position=origin
    for _,stage in ipairs(choice.stages or {}) do
        local target=stage.position
        if not target then return end
        local distance=navigation:Distance(position,target,true)
        if distance==nil then return end
        geometric=geometric+distance
        local time=A.Travel.Walk(position,target,state,navigation)
        if seconds and time then seconds=seconds+time else seconds=nil end
        position=target
    end
    return geometric,seconds
end

local function travelTiming(origin,choice,state,navigation)
    local cache=state.travelCache
    local key,noHearthKey,wait
    if cache and origin and choice.stagesComplete and A.Flights and not (state.dead or state.onTaxi or state.inInstance) then
        cache.points=cache.points or {};cache.timings=cache.timings or {}
        local function pointKey(p)
            if not p then return "missing" end
            if not cache.points[p] then cache.points[p]=string.format("%d:%.9f:%.9f",p.map,p.x,p.y) end
            return cache.points[p]
        end
        if A.Hearth and state.hearthPoint and state.hearthBindingKey and ((state.bags or {})[6948] or 0)>0 and
            state.hearthReady and state.hearthReady<math.huge then
            wait=math.max(0,state.hearthReady-(state.now or 0))
        end
        local points={pointKey(origin)}
        for _,stage in ipairs(choice.stages or {}) do points[#points+1]=pointKey(stage.position) end
        local journeyKey=table.concat(points,">")
        noHearthKey=journeyKey..":no-hearth"
        local noHearth=cache.timings[noHearthKey]
        local route=noHearth and noHearth.travelRoutes and noHearth.travelRoutes[1]
        -- A hearth still cooling after arrival cannot improve this journey.
        if wait and route and route.seconds<=wait then wait=nil end
        key=wait and journeyKey..":"..wait or noHearthKey
    end
    local saved=key and cache.timings[key]
    if not saved then
        local context=state
        if key then
            -- A shared journey is independent of predicted XP and the remaining time limit.
            context=copy(state);context.now=0;context.maxSeconds=nil;context.hearthReady=wait
        end
        local geometric,travel=G.Distance(origin,choice,navigation,context)
        saved={geometric=geometric,travel=travel}
        if choice.stagesComplete and A.Flights then
            saved.travelRoutes=A.Flights.Itinerary(origin,choice.stages,context,navigation)
        end
        if key then
            cache.timings[key]=saved
            local routes=saved.travelRoutes
            if routes and #routes==1 and routes[1].hearths==0 then cache.timings[noHearthKey]=saved end
        end
    end
    -- A journey without a hearth use has no arrival-time-dependent cooldown to restore.
    local reusable=saved.reusable
    if reusable and reusable.hearthReady==state.hearthReady and
        (not state.maxSeconds or reusable.seconds<=state.maxSeconds) then return reusable end
    local travel=saved.travel
    local result={geometric=saved.geometric,travel=travel,movementOnly=true}
    if choice.stagesComplete and A.Flights then
        result.travelRoutes=saved.travelRoutes
        if key and saved.travelRoutes then
            result.travelRoutes={}
            local function restore(original)
                local route=copy(original)
                route.hearthReady=route.hearths>0 and route.hearthReady+(state.now or 0) or state.hearthReady
                return route
            end
            for _,original in ipairs(saved.travelRoutes) do
                if not state.maxSeconds or original.seconds<=state.maxSeconds then
                    local route=restore(original)
                    route.firstRoute=original.firstRoute and restore(original.firstRoute)
                    result.travelRoutes[#result.travelRoutes+1]=route
                end
            end
        end
        result.travelPlan=result.travelRoutes and result.travelRoutes[1]
        local route=result.travelPlan
        travel=route and route.seconds or nil;result.travel=travel
        if route then
            result.travelLow,result.travelHigh=route.low,route.high
            result.flightCount=route.flights
            result.hearthReady,result.hearthCount=route.hearthReady,route.hearths
            result.initial,result.coarse=route.initial,route.coarse
        end
    else result.initial,result.coarse=travel and travel>0,travel and travel>0 end
    if travel and choice.stagesComplete and not state.dead and not state.onTaxi and not state.inInstance then
        result.seconds=travel
        result.low,result.high=result.travelLow or travel,result.travelHigh or travel
    end
    if key and result.seconds and saved.travelRoutes and #saved.travelRoutes==1 and result.hearthCount==0 then
        saved.reusable=result
    end
    return result
end

-- Geometry may be cached across quests. Combat depends on the actual objectives and route prefix.
function G.Timing(origin,choice,state,navigation,data)
    local route=travelTiming(origin,choice,state,navigation)
    if not A.CombatXP or not route or not route.seconds then return route end
    local base,seconds,ledger,uncertain=A.CombatXP.Project(choice,state,state.killLedger)
    if ledger==state.killLedger and seconds==0 then return route end
    local result=copy(route)
    result.baseKillXP,result.restBonus,result.killLedger=base,A.CombatXP.Bonus(base,state.restedBonus),ledger
    if state.tentPercent then
        local total=base+result.restBonus
        local reward=not choice.stageIndex and (choice.remainingXP or 0) or 0
        local gain,camp=A.CombatXP.CampScenario(state,base,total+reward,state.tentPercent)
        if camp then
            local rested=A.CombatXP.Project(choice,camp,state.killLedger)
            local withTent=rested+A.CombatXP.Bonus(rested,camp.restedBonus)
            local directLevel=A.Progression.Advance(state,total).level
            local campLevel=A.Progression.Advance(state,withTent).level
            local before,after=reward,reward
            if not choice.stageIndex and (directLevel~=state.level or campLevel~=state.level) then
                local quest=data and data.GetQuest and data:GetQuest(choice.questId)
                before=directLevel==60 and 0 or quest and G.XP(quest,directLevel,state)
                after=campLevel==60 and 0 or quest and G.XP(quest,campLevel,state)
            end
            gain=before and after and A.CombatXP.CampDifference(state,total+before,withTent+after) or 0
        end
        result.campGain=gain or 0
    end
    result.combatSeconds=seconds
    result.seconds,result.low,result.high=route.seconds+seconds,route.low+seconds,route.high+seconds
    if uncertain and uncertain>0 then
        result.estimatedCombat=true
        result.low,result.high=result.low-uncertain/2,result.high+uncertain
    end
    result.movementOnly=seconds==0
    return result
end

-- Price one optional stop for the route; forecasts keep the actual balance until the client grants it.
function G.RouteRate(s,seconds,xp,base,campGain)
    if seconds==nil or xp==nil then return end
    local rate=G.MovementRate(seconds,xp)
    if A.CombatXP and base and base>0 and s.tentPercent and (not s.maxSeconds or seconds+60<=s.maxSeconds) then
        if campGain==nil then campGain=A.CombatXP.CampScenario(s,base,xp,s.tentPercent,true) end
        if campGain and campGain>0 then rate=math.max(rate,(xp+campGain)/(seconds+60)) end
    end
    return rate
end

function G.ChoiceRate(state,timing,questXP)
    local xp=G.RouteXP(timing,questXP)
    return G.RouteRate(state,timing.seconds,xp,timing.baseKillXP,timing.campGain)
end

function G.RouteXP(timing,questXP)
    return questXP and questXP+(timing.baseKillXP or 0)+(timing.restBonus or 0)
end

function G.MovementRate(seconds,xp)
    if seconds==nil or xp==nil then return end
    if xp==0 then return 0 end
    return seconds==0 and math.huge or xp/seconds
end

function G.IsClassQuest(q,state,data)
    local sorts=data.db and data.db.Enum and data.db.Enum.sortKeys or {}
    return q and ((q.requiredClasses or 0)>0 or sorts[state.class] and sorts[state.class]==q.zoneOrSort)
end

local function unlocksFor(state,data,ids)
    local result={}
    local thread,main=coroutine.running()
    for index,id in ipairs(ids) do
        local q=data:GetQuest(id)
        local facts=q and q.taskFacts
        local classQuest=G.IsClassQuest(q,state,data)
        local spells=facts and (facts.mountReward and {facts.mountReward} or classQuest and facts.learnedSpells) or {}
        local missing
        for _,spell in ipairs(spells or {}) do if not (state.spells or {})[spell] then missing=spell;break end end
        if missing and not state.completed[id] and A.Eligibility.Check(q,state,data,true) then
            local unlock={questId=id,title=q.title,spell=missing,kind=facts.mountReward and "mount" or "class"}
            for _,frontier in ipairs(A.Chains.Preparation(id,data,state)) do
                result[frontier]=result[frontier] or unlock
            end
        end
        if thread and not main and index%100==0 then coroutine.yield() end
    end
    return result
end

function G.UnlockRecommendations(state,data,ids)
    if state.locked or state.regionTarget or state.preparingQuest or state.gearTarget or state.taskBatch or state.inInstance then return {} end
    return unlocksFor(state,data,ids)
end

-- Collect only this level's class starters, even when the selected region
-- excludes them. A spell chain can start with an unrestricted prerequisite.
function G.ClassOpenings(state,data,choices)
    local ids=data.classStarts and data.classStarts[state.level]
    if not ids or state.inInstance or state.taskBatch or state.completionKnown==false then return end
    local byId,frontier={},{}
    for _,choice in ipairs(choices or {}) do
        if choice.questId then byId[choice.questId]=choice end
        local unlock=choice.unlock
        if unlock and unlock.kind=="class" and not frontier[unlock.questId] then
            frontier[unlock.questId]=choice
        end
    end
    -- A region plan does not normally collect skill chains outside its map.
    if state.regionTarget or state.locked or state.gearTarget or not choices then
        for start,unlock in pairs(unlocksFor(state,data,ids)) do
            if unlock.kind=="class" and not frontier[unlock.questId] then
                frontier[unlock.questId]={questId=start,unlock=unlock}
            end
        end
    end
    local rows,seen,claimed={},{},{}
    local function branch(q)
        if q then
            local nextId=(q.nextQuestInChain or 0)>0 and q.nextQuestInChain or q.id
            return q.title.."#"..nextId
        end
    end
    for _,id in ipairs(ids) do
        if state.quests[id] or state.completed[id] then
            local key=branch(data:GetQuest(id,state))
            if key then claimed[key]=true end
        end
    end
    for _,id in ipairs(ids) do
        local goal=data:GetQuest(id,state)
        local first=frontier[id]
        local start=first and first.questId or id
        local choice=byId[start]
        local q=start==id and goal or data:GetQuest(start,state)
        if G.IsClassQuest(goal,state,data) and q and not claimed[branch(q)] and
            state.locked~=id and state.locked~=start and not state.quests[id] and not state.completed[id] and
            not state.quests[start] and not state.completed[start] and
            not (choice and (choice.requireCheck or choice.entryBlocked)) and
            A.Eligibility.InMask(goal.requiredClasses,state.classMask) and A.Eligibility.InMask(goal.requiredRaces,state.raceMask) and
            A.Eligibility.Check(q,state,data) and (start==id or A.Eligibility.Check(goal,state,data,true)) then
            local point,issue,item=data:Target(q,state)
            local facts=goal.taskFacts or {}
            local spells=facts.mountReward and {facts.mountReward} or facts.learnedSpells or {}
            local spell=first and first.unlock.spell
            for _,reward in ipairs(spells) do
                if not (state.spells or {})[reward] then spell=reward;break end
            end
            if not issue and (point or item and item.held) and (#spells==0 or spell) and
                not (q.taskFacts and q.taskFacts.hidden and not A.Eligibility.ConfirmedAt(start,state,point)) and
                not A.Eligibility.UnconfirmedQuest(start,state) then
                local distance=point and state.position and A.Navigation and A.Navigation.Distance and
                    A.Navigation:Distance(state.position,point)
                rows[#rows+1]={questId=start,goalId=id,title=q.title,point=point,spell=spell,
                    branch=branch(q),distance=distance or math.huge,itemText=item and item.text,
                    goalTitle=start~=id and goal.title~=q.title and goal.title or nil}
            end
        end
    end
    table.sort(rows,function(a,b)
        if (a.spell~=nil)~=(b.spell~=nil) then return a.spell~=nil end
        if a.distance~=b.distance then return a.distance<b.distance end
        return a.questId<b.questId
    end)
    local offers={}
    for _,row in ipairs(rows) do
        if not seen[row.questId] and not claimed[row.branch] then
            seen[row.questId]=true
            if row.branch then claimed[row.branch]=true end
            offers[#offers+1]=row
        end
    end
    return offers
end

function G.UnlockText(unlock)
    local spell=C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(unlock.spell)
    return (unlock.kind=="mount" and "解锁坐骑" or "解锁职业技能")..(spell and (" · "..spell.name) or "")
end

-- Only the live journal can establish that these recipients are actionable.
function G.ReadyTurnIns(state,data,arrival)
    local position=arrival or state.position
    local map=position and position.map
    if state.readyTurnIns and state.readyTurnInMap==map then return state.readyTurnIns end
    local actions={}
    local lookup=arrival and setmetatable({position=arrival},{__index=state}) or state
    for id,active in pairs(state.quests or {}) do
        if active.ready and not (state.skipped or {})[id] and not (state.chainDeferred or {})[id] then
            local q=data:GetQuest(id,state)
            local point
            if q then point=data:Target(q,lookup)
            elseif active.mapPin and active.mapPin.ready then point=active.mapPin end
            if point and point.map and not point.areaOnly and (not point.approximate or point.travelHint) then
                actions[id]={kind="turnin",questId=id,title=active.title or q and q.title,position=point,
                    text=point.travelHint or "前往任务交付者。"}
            end
        end
    end
    state.readyTurnIns,state.readyTurnInMap=actions,map
    return actions
end

function G.LowValue(q,state,data,choice,nearbyRate)
    if not q then return end
    local active=state.quests[q.id]
    if state.locked==q.id or active and active.ready then return end
    local rewards=q.taskFacts and q.taskFacts.rewards
    if not active and q.repeatable and state.completed[q.id] and G.XP(q,state.level,state)==0 and
        rewards and #(rewards.items or {})==0 and #(rewards.choices or {})==0 and not rewards.srcItem and (q.sourceItemId or 0)==0 then
        return {summary="已交付／无经验",reason="已交付过，本次没有经验或物品奖励，先继续其他任务。",suggestion="无需重做"}
    end
    local cache=not active and q.repeatable and state.completed[q.id] and data.CacheQuest and data:CacheQuest(q,state)
    if cache and cache.companionReward then
        local xp=G.XP(q,state.level,state)
        if xp==nil or xp==0 then return {summary="已获得宠物",reason="已交付过宠物奖励，先继续其他升级任务。",suggestion="无需重做"} end
    end
    if not active and q.repeatable and rewards and #(rewards.choices or {})==0 and
        data.DeliveryOnly and data:DeliveryOnly(q,state) then
        for _,item in ipairs(rewards.items or {}) do
            local limit=G.ItemLimit(item.id,state)
            if limit and (item.count or 0)>0 and ((state.bags or {})[item.id] or 0)>=limit then
                return {summary="道具已持有",reason="补领道具已在背包中，先继续其他任务。",suggestion="无需补领"}
            end
        end
    end
    if not q.questLevel or q.questLevel<=0 then return end
    local gap=state.level-q.questLevel
    local xp,base=G.XP(q,state.level,state),G.XP(q,q.questLevel,state)
    if not xp or not base or base<=0 then return end
    if state.regionTarget then return end -- Explicit region completion includes low-XP tasks.
    -- Count the whole remaining journey, including the return to the recipient.
    local timing=choice and choice.timing
    local travel=timing and (timing.travel or timing.seconds)
    if timing then xp=G.RouteXP(timing,xp) end
    local obsolete=gap>=6 and xp<=base*0.25
    -- For a cheaply screened quest, inspect its kill targets before discarding it on the hand-in alone.
    if obsolete and not choice and A.CombatXP and data.db and data.db.Npc and data.db.Npc.Get then
        for _,goal in ipairs(q.taskFacts and q.taskFacts.objectives or {}) do
            if goal.kind=="npc" and goal.id and A.CombatXP.CanEarn(state,data.db.Npc.Get(goal.id,"maxLevel")) then return end
        end
    end
    local lowXP=xp<=base*0.5 or type(state.maxXP)=="number" and state.maxXP>0 and xp<=state.maxXP*0.02
    local inefficient=travel and travel>=300 and nearbyRate and G.RouteRate(state,timing.seconds,xp,timing.baseKillXP,timing.campGain)<nearbyRate/3
    local distant=travel and travel>=300 and (lowXP or inefficient)
    if not obsolete and not distant then return end
    local index=data.chainIndex
    if not index or not index.nodes[q.id] then return end
    -- A completed predecessor or an unrelated/exclusive edge does not add value.
    for _,id in ipairs(A.Chains.Descendants(q.id,index).ids) do
        local nextQuest=id~=q.id and not state.completed[id] and data:GetQuest(id)
        if nextQuest and A.Eligibility.Check(nextQuest,state,data,true) and
            (nextQuest.questLevel or 0)<=state.level+2 then
            local nextXP=G.XP(nextQuest,state.level,state)
            local nextBase=G.XP(nextQuest,nextQuest.questLevel or state.level,state)
            if nextXP and nextBase and nextXP>0 and nextXP>nextBase*0.5 and
                (not state.maxXP or state.maxXP<=0 or nextXP>state.maxXP*0.02) then return end
        end
    end
    local source=A.Gear and A.Gear.GetSource and A.Gear.GetSource(state.gearTarget,data)
    if source and source.questId==q.id then return end
    if not rewards and not distant then return end
    rewards=rewards or {}
    if (rewards.spell or 0)>0 or (rewards.spellCast or 0)>0 then return end
    for _,list in ipairs({rewards.items or {},rewards.choices or {}}) do
        for _,entry in ipairs(list) do
            local id=entry.id
            if type(id)~="number" or id<=0 then return end
            local item=state.items and state.items[id]
            if not item and A.Items and C_Item and C_Item.GetItemInfo then item=A.Items:Read(id) end
            if not item or item.pending or item.equipLoc==nil then
                if not distant then return end
            elseif item.equipLoc~="" then
                if not A.Gear or not state.equipment then return end
                local future=copy(item);future.futureCopy=true
                local upgrade=A.Gear.Upgrade(future,state)
                if not upgrade or upgrade.provisional or upgrade.tradeoff or upgrade.delta>0 or #(upgrade.notes or {})>0 then return end
            end
        end
    end
    return {xp=xp,baseXP=base,obsolete=obsolete or nil,distant=distant and true or nil,
        summary=distant and "往返远／收益低" or "任务过级／收益低",
        reason=inefficient and "整趟跑路至少 5 分钟，经验与跑路时间之比不足附近可做任务的三分之一。" or
            distant and "完成目标并交付需要至少 5 分钟跑路，交付经验偏低。" or
            string.format("任务低于角色 %d 级，经验仅剩 %.0f%%，没有当前可推进的高收益后续。",gap,xp/base*100),
        suggestion=active and "建议放弃" or "建议跳过"}
end
