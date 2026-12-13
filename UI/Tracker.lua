local _,A=...
local UI=A.UI
local palette=UI.colors
local hud=UI.hudMaterial
local dungeonGroupTones={
    accept="gold", objective="gold", turnin="gold", related="purple",
}
local function starterHint(text,item)
    local tone=UI.StarterTone(item)
    return tone and "|cff"..UI.hex[tone]..text.."|r" or text
end
local spacing=UI.metrics
local media="Interface\\AddOns\\AiLeveling\\Media\\"

local function trackerDivider(parent)
    local rule=parent:CreateTexture(nil,"BACKGROUND")
    rule:SetColorTexture(unpack(palette.line))
    rule:SetHeight(1)
    return rule
end

local function roundBar(frame,texture,radius)
    if not frame.CreateMaskTexture or not texture.AddMaskTexture then return end
    local mask=frame:CreateMaskTexture()
    mask:SetTexture(media.."bar-mask.tga","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
    if mask.SetTextureSliceMargins then mask:SetTextureSliceMargins(radius,radius,radius,radius) end
    mask:SetAllPoints(texture)
    texture:AddMaskTexture(mask)
end

-- Only the tips are round. Stretching a circular mask along a thin rail bows its sides.
local function focusMark(parent)
    local mark=CreateFrame("Frame",nil,parent)
    local function tip(anchor)
        local cap=mark:CreateTexture(nil,"BACKGROUND")
        cap:SetTexture(media.."pill.tga")
        cap:SetPoint(anchor)
        return cap
    end
    mark.upper=tip("TOPLEFT")
    mark.lower=tip("BOTTOMLEFT")
    mark.fill=mark:CreateTexture(nil,"ARTWORK")
    mark.fill:SetPoint("TOPLEFT",mark.upper,"LEFT")
    mark.fill:SetPoint("BOTTOMRIGHT",mark.lower,"RIGHT")
    UI:BindBarColor(function(_,light,dark)
        mark.upper:SetVertexColor(unpack(light))
        mark.lower:SetVertexColor(unpack(dark))
        UI:HUDGradient(mark.fill,"VERTICAL",dark,light)
    end)
    return mark
end

local function placeFocusMark(mark,top,height,scale)
    local width=3*scale
    mark:ClearAllPoints()
    mark:SetPoint("TOPLEFT",0,-top-6*scale)
    mark:SetSize(width,math.max(width,height-12*scale))
    mark.upper:SetSize(width,width)
    mark.lower:SetSize(width,width)
end

local function updateFocusHeight(T,offset)
    local mark=T.currentMark
    if not mark.headerHeight then return end
    local visible=math.max(0,math.min(mark.bodyHeight-offset,T.currentScroll:GetHeight()))
    mark:SetHeight(mark.headerHeight+visible)
end

local function formatRate(rate)
    return ("%.0f"):format(rate):reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,","")
end

local function setHUDIcon(texture,icon,muted)
    texture:SetTexture(UI.IconTexture(icon))
    texture:SetAlpha(muted and 0.72 or 1)
end

local function nearbyDistance(yards)
    local meters=A.settings.distanceUnits=="meters"
    return string.format("%d %s",math.floor(yards*(meters and 0.9144 or 1)/5+0.5)*5,meters and "米" or "码")
end

local function metrics(choice,xpOnly)
    local xp=choice and choice.remainingXP
    local reward="经验 "..(xp and string.format("%.0f",xp) or "—")
    if xpOnly then return reward end
    local timing=choice and choice.timing
    if timing and (timing.baseKillXP or 0)>0 then
        reward=reward..string.format(" · 击杀约 %d",timing.baseKillXP+(timing.restBonus or 0))
    end
    local seconds=timing and (timing.travel or timing.seconds)
    local time="—"
    if seconds then
        seconds=math.ceil(seconds)
        if seconds>=3600 then time=string.format("%d小时%02d分",math.floor(seconds/3600),math.floor(seconds/60)%60)
        elseif seconds>=60 then time=string.format("%d分%02d秒",math.floor(seconds/60),seconds%60)
        else time=string.format("%d秒",seconds) end
    end
    return reward.." · 路程 "..time
end

local function placeLabel(name)
    return "|cff"..UI.hex.place..name.."|r"
end

local function mapLocation(point)
    if not point or point.approximate or point.areaOnly or not (point.map and point.x and point.y) then return end
    local map=C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(point.map)
    if map and map.name then
        local prefix=point.sourceKind=="escortStart" and "护送起点 · " or point.spawnArea and "出没区域 · " or ""
        return placeLabel(("%s%s %.1f，%.1f"):format(prefix,map.name,100*point.x,100*point.y))
    end
end

local function destination(action,styled)
    local point=action and action.position
    if A.Navigation and A.Navigation.Target then point=A.Navigation.Target(action) end
    point=point or action and action.recipient
    if not point then
        local instance=action and action.areaId and A.Data and A.Dungeon and A.Dungeon.TaskInstance and
            A.Dungeon.TaskInstance(nil,A.state,A.Data,action.areaId)
        local name=instance and instance.title
        if styled and name then name=placeLabel(name) end
        return name,name
    end
    local map=point.map and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(point.map)
    local name=point.siteName or point.entityName or action.kind=="turnin" and action.recipient and action.recipient.entityName
    local zone=map and map.name
    local area=name and zone~=name and zone
    if styled then
        if point.siteName then name=placeLabel(point.siteName) end
        if zone then zone=placeLabel(zone) end
        if area then area=zone end
    end
    return name and (name..(area and " · "..area or "")) or zone,name or zone,area
end

function UI.ClockText(seconds)
    if seconds==nil then return "—" end
    seconds=math.max(0,math.ceil(seconds))
    return string.format("%d:%02d",math.floor(seconds/60),seconds%60)
end

local clockText=UI.ClockText

local function placeName(point,fallback)
    local map=point and point.map and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(point.map)
    if point and point.entityName then return point.entityName,point.siteName end
    if point and point.siteName then return point.siteName,point.siteName end
    local name=fallback or map and map.name
    return name or "任务地点",map and map.name
end

-- Match only the named endpoints of this step. Prefer the longer name when stops overlap.
local function placeText(text,origin,destination)
    if not text or not (origin or destination) or text:find("|",1,true) then return text end
    local start,parts=1
    while true do
        local first,last
        if origin and origin~="" then first,last=text:find(origin,start,true) end
        if destination and destination~="" then
            local left,right=text:find(destination,start,true)
            if left and (not first or left<first or left==first and right>last) then first,last=left,right end
        end
        if not first then break end
        parts=parts or {}
        parts[#parts+1]=text:sub(start,first-1)..placeLabel(text:sub(first,last))
        start=last+1
    end
    return parts and table.concat(parts)..text:sub(start) or text
end

local function routeSequence(state)
    local nav=A.Navigation
    if nav and (nav.manual or not nav.RouteStatus or not nav:RouteStatus(A.plan,state)) then
        return nav.Sequence and nav:Sequence() or nav
    end
end

local function trackerPlan(state)
    local nav=A.Navigation
    return nav and nav.TrackerPlan and nav:TrackerPlan(A.plan,state) or A.plan or {}
end

local function sameQuestStop(a,b)
    if not (a and b and a.questId==b.questId and a.kind==b.kind and a.position and b.position) then return false end
    local p,q=a.position,b.position
    return p.map==q.map and p.x==q.x and p.y==q.y
end

local function finalQuestWalk(action,journey)
    if action and action.questId and (action.kind=="accept" or action.kind=="turnin") and journey and
        journey.action==action and #journey.steps==2 and journey.steps[1].kind=="walk" and journey.steps[2].action==action then return action end
end

function UI.TrackerJourney(state,action)
    local nav=A.Navigation
    if UI.arrivedQuest and not sameQuestStop(UI.arrivedQuest,action) then UI.arrivedQuest=nil end
    if A.ShortestPath and A.ShortestPath:For(action) then
        local trip=A.ShortestPath.journey
        if trip then
            if UI.arrivedQuest and finalQuestWalk(action,trip) and nav:Near(state.position,UI.arrivedFrom,80) then return end
            UI.arrivedQuest=nil
            local finalWalk=trip.steps[1].kind=="walk" and (#trip.steps==1 or trip.steps[2].task)
            if not finalWalk or not nav:Near(state.position,trip.goal.position,trip.goal.arrival) then return trip end
        end
        return
    end
    if not action or not nav or not A.Travel then return end
    local sequence=routeSequence(state)
    if not sequence or not sequence.actions then return end
    local index=sequence.index or 1
    local current=sequence.actions[index]
    local flight=A.Transport and A.Transport.flight
    local hearth=A.Hearth and (A.Hearth.cast or A.Hearth.pending)
    local flying=action.kind=="flight" and flight and flight.action==current
    local returning=action.kind=="hearthCast" and hearth and hearth.action==current
    if not current or current~=action and not flying and not returning then return end
    local result={steps={},seconds=0,distance=0,action=action,atDeparture=action.atDeparture}
    local position,transport=state.position,false
    local function add(kind,title,seconds,detail,place)
        seconds=seconds and math.max(0,math.ceil(seconds))
        result.steps[#result.steps+1]={kind=kind,title=title,seconds=seconds,detail=detail,place=place}
        result.seconds=result.seconds and seconds and result.seconds+seconds or nil
    end
    local function walk(point,name,radius,place)
        local seconds,distance=A.Travel.Walk(position,point,state,nav)
        if seconds~=0 and (not distance or distance>(radius or 12)) then
            local label,site=placeName(point,name)
            add("walk","走到 "..label,seconds,nil,place or site)
            result.distance=result.distance and distance and result.distance+distance or nil
        end
        position=point
    end
    for i=index,#sequence.actions do
        local step=sequence.actions[i]
        if nav.StaleAction and nav.StaleAction(step,state,sequence.plan) then return end
        if step.kind=="transit" then
            transport=true
            local boarded=i==index and (flying or returning or step.atDeparture)
            local from=step.fromTaxi and ((state.taxiNames or {})[step.fromTaxi] or
                A.FlightData and A.FlightData.nodes[step.fromTaxi] and A.FlightData.nodes[step.fromTaxi].name)
            if not boarded and step.mode~="hearth" then
                from=step.fromName or from
                walk(step.departure,from,step.departureRadius,step.fromPlace or from)
            end
            local seconds,detail=step.travelSeconds,nil
            if flying and i==index and flight.duration and flight.observedStart then
                seconds=math.max(0,flight.duration-(GetTime()-flight.started));detail="飞行中"
            elseif returning and i==index then
                seconds=step.travelRide and math.max(0,step.travelRide-(GetTime()-hearth.started));detail="炉石返回中"
            elseif step.publicTransit and step.travelWait and step.travelRide then
                detail="平均等候 "..clockText(step.travelWait).." · 乘坐 "..clockText(step.travelRide)
            end
            local title,place=step.title,step.toName
            if not title then
                local label,site=placeName(step.position,place)
                title,place="前往 "..label,place or site
            end
            add(step.mode,title,seconds,detail,place)
            position=step.position
        elseif step.kind=="move" or step.kind=="approach" then
            walk(step.position,step.title~="前往下一目的地" and step.title or nil,step.arrival)
        else
            result.goal=step
            walk(step.position,nil,step.arrival)
            local verb=({accept="接取",objective="完成",turnin="交付"})[step.kind]
            if verb then
                result.steps[#result.steps+1]={kind=step.kind,title=verb.." "..(step.title or "任务"),task=true,action=step}
            end
            break
        end
    end
    if transport and result.goal then return result end
end

local function nextAction(action,plan,state,rows,batchSteps)
    if not action or action.kind=="manual" then return end
    local navigation=routeSequence(state)
    local function listed(stage,id)
        if A.Navigation and A.Navigation.StaleAction and A.Navigation.StaleAction(stage,state,
            navigation and navigation.plan or plan) then return true end
        if id and id==action.questId then
            if stage.kind==action.kind or stage.kind=="accept" then return true end
            if stage.kind=="objective" and action.kind~="accept" then return true end
        end
        for _,row in ipairs(rows) do
            if (row.atStop or row.along) and row.questId==id and row.kind==stage.kind and
                (stage.kind~="objective" or stage.objectiveIndex==(row.sharedObjective or row.sideAction and row.sideAction.objectiveIndex)) then return true end
        end
    end
    if navigation and navigation.actions and navigation.actions[navigation.index]==action then
        for i=navigation.index+1,#navigation.actions do
            local stage=navigation.actions[i]
            if stage.kind~="move" and not listed(stage,stage.questId) then return stage,stage.questId,stage.title end
        end
    end
    if A.Navigation and A.Navigation.manual then return end
    if batchSteps then
        for _,step in ipairs(batchSteps) do
            local stage=step.action
            if stage.questId~=action.questId and not listed(stage,stage.questId) then
                return stage,stage.questId,stage.title
            end
        end
    end
    local after=action.kind=="service" or action.kind=="flight" or action.kind=="hearthCast"
    local steps=plan.taskQueue and plan.taskQueue.steps or plan.taskOrder or {}
    for _,step in ipairs(steps) do
        local choice=step.choice or step
        for _,stage in ipairs(step.stage and {step.stage} or choice.stages or {}) do
            local id=stage.questId or choice.questId
            if not state.locked or id==state.locked then
                if after and not listed(stage,id) then return stage,id,choice.title end
                if id==action.questId and stage.kind==action.kind and
                    (not action.objectiveIndex or action.objectiveIndex==stage.objectiveIndex) then after=true end
            end
        end
    end
end

local function deliveryAdvice(state,plan,action,choices,byQuest)
    local advice,ordered,seen,immediate={},{},{},{}
    local leading=true
    local function title(choice)
        return (state.quests[choice.questId] or {}).title or choice.title or ("任务 #"..choice.questId)
    end
    local function recipient(choice)
        local last=choice and choice.stages and choice.stages[#choice.stages]
        local point=last and last.kind=="turnin" and (last.recipient or last.position)
        return point and point.entityName
    end
    local function waiting(id)
        local group=byQuest[id]
        return group and not group.splitDelivery and group.ready<#group.choices and state.locked~=id and group
    end
    for id,choice in pairs(choices) do
        local active=(state.quests or {})[id]
        local name=recipient(choice)
        if active and active.ready and name and not choice.itemShortage and not choice.lowValue and not choice.revisitLevel and not choice.entryBlocked and
            not (state.skipped or {})[id] and not (state.chainDeferred or {})[id] then
            local group=waiting(id)
            if group then
                local pending=0
                for _,other in ipairs(group.choices) do
                    if not (state.quests[other.questId] or {}).ready or (choices[other.questId] or {}).itemShortage then
                        pending=pending+1
                    end
                end
                advice[id]="同组还差 "..pending.." 项，做完一起交"
            else
                local together=byQuest[id]
                advice[id]=together and not together.splitDelivery and together.ready==#together.choices and
                    ("一起交给"..name.."（"..#together.choices.."项）") or ("交付给"..name)
            end
        end
    end
    local function add(choice,stage)
        local id=choice and choice.questId
        if not stage or stage.kind~="turnin" or not id or not (state.quests[id] or {}).ready then leading=false end
        if id and advice[id] and not waiting(id) and not seen[id] and stage and stage.kind=="turnin" then
            ordered[#ordered+1]=choice;seen[id]=true;immediate[id]=leading
        end
    end
    if plan.taskQueue and plan.taskQueue.steps then
        for _,step in ipairs(plan.taskQueue.steps) do
            local choice=step.choice
            add(choice,step.stage or choice and choice.stages and choice.stages[#choice.stages])
        end
    else
        for _,choice in ipairs(plan.taskOrder or {}) do add(choice,choice.stages and choice.stages[#choice.stages]) end
    end
    local current=action and choices[action.questId]
    if not current then return advice end
    local task=current.executionAction or (current.actions or {})[1]
    local turning=action.kind=="turnin" or action.kind=="transit" and task and task.kind=="turnin"
    local summary
    local group=byQuest[current.questId]
    if turning and advice[current.questId] and not waiting(current.questId) then
        local name=recipient(current)
        local batch=not state.locked and group and not group.splitDelivery and group.ready==#group.choices and #group.choices>1
        local nearest=current.distance~=nil
        for id,choice in pairs(choices) do
            if id~=current.questId and advice[id] and not waiting(id) and
                (choice.distance==nil or current.distance==nil or choice.distance<current.distance) then nearest=false end
        end
        summary=batch and ("一起交付：到"..name.."交 "..#group.choices.." 项任务") or
            ((nearest and "就近交付：到" or "顺路先交：到")..name.."交「"..title(current).."」")
        advice[current.questId]=(batch and "本次一起交给" or "现在交给")..name
        local nextName
        for _,choice in ipairs(ordered) do
            local target=recipient(choice)
            if choice.questId==current.questId or batch and byQuest[choice.questId]==group then
                advice[choice.questId]=(batch and "本次一起交给" or "现在交给")..name
            else
                advice[choice.questId]="之后交给"..target.." · 先交「"..title(current).."」"
                if not nextName and target~=name and immediate[choice.questId] then nextName=target end
            end
        end
        if nextName then summary=summary.."；再去"..nextName end
    elseif action.kind=="objective" and (not (state.quests[current.questId] or {}).ready or current.itemShortage) then
        if group and group.ready>0 and waiting(current.questId) then
            summary="同组还差 "..(#group.choices-group.ready).." 项，做完一起交"
        elseif ordered[1] then
            summary="完成当前任务后，到"..recipient(ordered[1]).."交付"
            for _,choice in ipairs(ordered) do advice[choice.questId]="先做「"..title(current).."」，之后交给"..recipient(choice) end
        end
    end
    return advice,summary
end

local function alongTasks(state,plan,action,paused,byQuest)
    local quests=state.quests or {}
    byQuest=byQuest or {}
    -- Nearby work is optional: compare the extra straight-line walk without changing navigation.
    local along={}
    local navigation=A.Navigation
    local target=action and action.position
    if action and navigation and navigation.Target then target=navigation.Target(action) end
    local direct=not paused and not A.error and action and action.questId and
        (action.kind=="accept" or action.kind=="objective" or action.kind=="turnin") and navigation and navigation.Distance and
        navigation:Distance(state.position,target,true)
    local speed=state.runSpeed
    if direct and speed and speed>0 then
        for _,choice in ipairs(plan.taskChoices or {}) do
            local id=choice.questId
            local q=quests[id]
            if id~=action.questId and not (state.skipped or {})[id] and not (state.chainDeferred or {})[id] and
                not choice.lowValue and (not choice.revisitLevel or not q and choice.pickupAction) and
                not choice.acceptBlocked and not choice.entryBlocked and not choice.requireCheck then
                local kind=not q and "accept" or q.ready and not choice.itemShortage and "turnin" or "objective"
                local step=not q and choice.pickupAction or choice.executionAction or (choice.actions or {})[1]
                for _,stage in ipairs(choice.stages or {}) do
                    local objective=q and stage.objectiveIndex and (q.objectives or {})[stage.objectiveIndex]
                    if stage.kind==kind and (not (objective and objective.finished) or stage.itemGain and stage.itemGain>0) then step=stage;break end
                end
                local group=byQuest[id]
                local waiting=kind=="turnin" and group and not group.splitDelivery and group.ready<#group.choices
                local objective=q and step and step.objectiveIndex and (q.objectives or {})[step.objectiveIndex]
                if step and step.kind==kind and step.position and not step.position.areaOnly and not waiting and
                    (not (objective and objective.finished) or step.itemGain and step.itemGain>0) then
                    local approach=navigation:Distance(state.position,step.position,true)
                    local onward=navigation:Distance(step.position,target,true)
                    local atHub=kind=="accept" and (action.kind=="accept" or action.kind=="turnin") and
                        direct<=180 and approach and approach<=180 and onward and onward<=180
                    if approach and onward and approach<=math.max(direct,180) and onward<=math.max(direct,180) and
                        (kind~="objective" or approach<=180) and (atHub or math.max(0,approach+onward-direct)/speed<=20) then
                        along[id]={action=step,distance=approach}
                    end
                end
            end
        end
    end
    if state.position and not paused and not A.error and not state.dead and not state.onTaxi and not state.inInstance and navigation and navigation.Distance then
        local ignored=UI.tracker and UI.tracker.nearby and UI.tracker.nearby.map==state.position.map and UI.tracker.nearby.ignored or {}
        for _,stop in ipairs(plan.flightUnlocks or {}) do
            local key="taxi:"..stop.taxiId
            local distance=navigation:Distance(state.position,stop.position,true)
            if distance and distance<=180 and (state.unlocked or {})[key]==false and not ignored[key] and
                not (state.serviceStop and state.serviceStop.kind=="unlockFlight" and state.serviceStop.taxiId==stop.taxiId) then
                along[key]={action=stop,distance=distance}
            end
        end
    end
    return along
end

function UI.TrackerModel(state,plan,action,paused,along)
    state,plan=state or {},plan or {}
    local tram=action and action.kind=="tram" and action
    if tram then plan,along={},{} end
    local quests=state.quests or {}
    local journey=not paused and not A.error and UI.TrackerJourney(state,action) or nil
    local flight=action and action.kind=="flight" and A.Transport and A.Transport.flight
    local node=flight and A.FlightData and A.FlightData.nodes[flight.toTaxi]
    local flightName=flight and (flight.name or (state.taxiNames or {})[flight.toTaxi] or flight.action and flight.action.toName)
    local town=flightName and (flightName:gsub("，",",")..","):match("^%s*(.-)%s*,")
    local arrival=tram and tram.arrivalPoint or action and action.kind=="hearthCast" and state.hearthPoint or action and action.kind=="transit" and action.position or
        (journey and journey.goal or action or {}).position
    action=journey and journey.goal or action
    if A.Navigation and A.Navigation.StaleAction and A.Navigation.StaleAction(action,state,plan) or
        action and action.questId and UI.QuestStatus(state,action.questId,plan)=="已交付" then action=nil end
    local model={journey=journey,action=action,rows={},objectives={},acceptedCount=0,unacceptedCount=0,title=action and action.title or "正在寻找下一步",kind=action and action.kind,
        instruction=action and UI.ActionText(action,A.settings or {}) or "",questId=action and action.questId}
    local active=action and quests[action.questId]
    if active then
        model.title=active.title or model.title
        for _,objective in ipairs(active.objectives or {}) do
            model.objectives[#model.objectives+1]={text=objective.text or "任务目标",done=objective.finished==true,type=objective.type,targetKind=objective.targetKind,areaTriggerId=objective.areaTriggerId,
                have=objective.numFulfilled,need=objective.numRequired}
        end
    end
    local point
    if A.Navigation and A.Navigation.Target then point=A.Navigation.Target(action)
    else point=action and action.position end
    if point then
        local recipient=action.kind=="turnin" and action.recipient
        model.destination=point.entityName or recipient and recipient.entityName
    end
    if action and action.itemGain and action.itemGain>0 then
        local have=(state.bags or {})[action.targetId] or 0
        local total,seen=0,{}
        for _,choice in ipairs(plan.taskOrder or plan.taskChoices or {}) do
            local id=choice.questId
            if quests[id] and not seen[id] and not choice.lowValue and not choice.revisitLevel and not choice.entryBlocked and
                not (state.skipped or {})[id] and not (state.chainDeferred or {})[id] and (not state.locked or state.locked==id) then
                seen[id]=true
                local last=choice.stages and choice.stages[#choice.stages]
                for _,requirement in ipairs(last and last.itemRequirements or {}) do
                    if requirement.targetId==action.targetId then total=total+(requirement.need or 0) end
                end
            end
        end
        local stock=plan.itemStock and (plan.itemStock[action.targetId] or 0) or have
        local need=math.max(stock+action.itemGain,total)
        local limit=A.TaskGuide and A.TaskGuide.ItemLimit and A.TaskGuide.ItemLimit(action.targetId,state)
        if limit then need=math.min(need,limit) end
        local objective=action.objectiveIndex and model.objectives[action.objectiveIndex]
        if objective and objective.type=="item" then
            objective.done,objective.have,objective.need=false,have,need
            objective.purchase=action.purchase
        else
            model.objectives[#model.objectives+1]={text=action.position and action.position.targetName or action.text or "本次所需物品",
                type="item",done=false,have=have,need=need,purchase=action.purchase}
        end
    end
    if plan.preparingQuest then model.hint="先完成「"..plan.preparingQuest.title.."」的前置准备"
    elseif action and action.pickupResume then model.hint="顺路接取，与「"..action.pickupResume.."」一并安排"
    elseif action and action.referenceFlight then model.hint="从当前飞行点前往任务区域，落地后继续目标指引"
    elseif plan.serviceDeferred then model.hint=plan.serviceDeferred
    elseif plan.taskBatch and plan.taskBatch.waiting then model.hint="等队时先做附近任务；队伍就绪后继续副本"
    elseif plan.taskBatch then model.hint=plan.taskBatch.title.." · 任务安排剩余 "..plan.taskBatch.remaining.." 项"
    elseif state.locked and action and state.locked==action.questId then model.hint="按你锁定的任务继续" end
    if action and action.kind=="objective" and A.Data and A.Data.DungeonObjectiveStep then
        model.dungeonStep=A.Data:DungeonObjectiveStep(action.questId,state)
        if model.dungeonStep then model.hint=model.dungeonStep.text end
    end
    local groups,byQuest={},{}
    local choices={}
    for _,choice in ipairs(plan.taskOrder or {}) do choices[choice.questId]=choice end
    for _,choice in ipairs(plan.taskChoices or {}) do
        choices[choice.questId]=choices[choice.questId] or choice
    end
    if action and choices[action.questId] then
        local choice=choices[action.questId]
        model.choice=choice
        model.metrics=metrics(choice,journey)
        model.unlock=choice.unlock
        local pick=choice.rewardPick
        if (A.settings or {}).rewardAdvice~=false and not paused and not (state.skipped or {})[action.questId] and
            not (state.chainDeferred or {})[action.questId] and pick and
            (model.kind=="turnin" or model.kind=="accept" and A.Gear.IsImprovement(pick.upgrade)) then model.reward=pick end
    end
    if A.TaskGuide then groups,byQuest=A.TaskGuide.DeliveryGroups(plan.taskPool or plan.taskChoices,state,plan.taskOrder) end
    local currentGroup=action and byQuest[action.questId]
    model.includesCurrent=currentGroup~=nil
    if currentGroup and not state.locked then
        model.hint=currentGroup.splitDelivery and "物品持有上限限制：先交付已备齐任务，再继续收集" or
            currentGroup.ready==#currentGroup.choices and "整组已完成，前往 "..currentGroup.title.." 集中交付" or
            string.format("同组已完成 %d/%d，先做完剩余任务再集中交付",currentGroup.ready,#currentGroup.choices)
    end
    local shared,sharedKind
    if not paused and A.TaskGuide and A.TaskGuide.SharedObjectives then shared,sharedKind=A.TaskGuide.SharedObjectives(action,plan.taskChoices,state) end
    local sharedByQuest={}
    if shared then
        local titles={}
        for _,entry in ipairs(shared) do
            sharedByQuest[entry.questId]=entry.objectiveIndex
            if entry.questId~=action.questId then titles[#titles+1]="「"..(quests[entry.questId].title or (choices[entry.questId] or {}).title or ("任务 #"..entry.questId)).."」" end
        end
        local summary=(sharedKind=="item" and "一并收集：" or "一起推进：")..table.concat(titles,"、",1,math.min(2,#titles))..(#titles>2 and ("等 "..#titles.." 项任务") or "")
        model.hint=(model.hint and (model.hint.."\n") or "")..summary
    end
    local planned={}
    for i,step in ipairs(plan.taskQueue and plan.taskQueue.steps or plan.taskOrder or {}) do
        local choice=step.choice or step
        if choice.questId and not planned[choice.questId] then planned[choice.questId]=i end
    end
    local batchSteps=plan.taskBatch and A.Dungeon.TaskBatchFrontier(plan,choices)
    local batchPhases={}
    for i,step in ipairs(batchSteps or {}) do
        planned[step.action.questId]=i
        batchPhases[step.action.questId]=step.phase
    end
    model.batchPhases=batchPhases
    local batchMembers=plan.taskBatch and not plan.taskBatch.waiting and state.taskBatch and
        plan.taskBatch.id==state.taskBatch.id and state.taskBatch.baselines
    local seen={}
    if action and action.questId and not currentGroup then seen[action.questId]=true end
    local function add(id,source)
        if not id or seen[id] or state.regionTarget and not choices[id] then return end
        seen[id]=true
        local q=quests[id]
        local status=UI.QuestStatus(state,id,plan)
        if status=="已交付" then return end
        local candidate=choices[id]
        if candidate and candidate.lowValue and not (q and batchMembers and batchMembers[id]) then return end
        if q then model.acceptedCount=model.acceptedCount+1 else model.unacceptedCount=model.unacceptedCount+1 end
        if not q and not (planned[id] or along and along[id] or batchMembers and batchMembers[id]) then return end
        local step=source or (candidate and candidate.actions[1]) or {}
        local deferred=(state.skipped or {})[id] or (state.chainDeferred or {})[id]
        local pickup=candidate and candidate.actions[1] or step
        for _,stage in ipairs(candidate and candidate.stages or {}) do
            if stage.kind=="accept" then pickup=stage;break end
        end
        local pickupPlace=not q and destination(pickup)
        local counts={}
        for index,objective in ipairs(q and q.objectives or {}) do
            if (not sharedByQuest[id] or sharedByQuest[id]==index) and objective.numRequired and objective.numRequired>0 then
                local count=string.format("%d/%d",objective.numFulfilled or 0,objective.numRequired)
                local label=objective.text
                counts[#counts+1]=label and label~="" and (label:find("%d+%s*/%s*%d+") and label or label.." · "..count) or count
            end
        end
        model.rows[#model.rows+1]={questId=id,title=q and q.title or candidate and candidate.title or step.title or ("任务 #"..id),
            kind=q and (q.ready and "turnin" or "objective") or "accept",
            accepted=q~=nil,status=status,metrics=metrics(candidate),
            progress=q and (q.ready and "目标已完成，前往交付" or (#counts>0 and table.concat(counts," · ") or "查看任务日志中的目标")) or
                (candidate and candidate.acceptBlocked or candidate and candidate.requireCheck and "先确认任务当前是否开放" or
                    (pickup.startItemId or pickup.position and pickup.position.startItemId) and pickup.text or pickupPlace and ("接取："..pickupPlace) or "先接取，再推进任务目标"),deferred=deferred,candidate=candidate,
            shared=sharedByQuest[id] and true,sharedObjective=sharedByQuest[id]}
        if sharedByQuest[id] then
            local row=model.rows[#model.rows]
            row.progress=(sharedKind=="item" and "一并收集 · " or "一起推进 · ")..row.progress
        end
        if candidate and candidate.entryBlocked then
            model.rows[#model.rows].progress=candidate.entryBlocked
        end
        if not q and batchPhases[id] and not (candidate and candidate.acceptBlocked) then
            local prefix=batchPhases[id]=="inside" and "副本内接取" or "入本前接取"
            model.rows[#model.rows].progress=prefix.." · "..(pickupPlace or pickup.text or "任务发布者")
        end
    end
    if plan.best then
        for i=A.Navigation and A.Navigation.index or 1,#(plan.best.actions or {}) do
            local step=plan.best.actions[i]
            if step.questId then planned[step.questId]=planned[step.questId] or i end
            if step.kind~="move" then add(step.questId,step) end
        end
    end
    along=along or alongTasks(state,plan,action,paused,byQuest)
    model.along,model.deliveryGroups=along,byQuest
    for _,choice in ipairs(plan.taskChoices or {}) do
        local side=along[choice.questId]
        if side then add(choice.questId,side.action) end
    end
    for _,choice in ipairs(plan.taskOrder or plan.taskChoices or {}) do
        add(choice.questId,choice.executionAction or choice.actions[1])
    end
    local rest={}
    for id in pairs(quests) do if not seen[id] then rest[#rest+1]=id end end
    table.sort(rest);for _,id in ipairs(rest) do add(id) end
    for _,choice in ipairs(plan.taskChoices or {}) do add(choice.questId,choice.actions[1]) end
    local ranked=model.rows
    local grouped,emitted={},{}
    local function emit(group)
        if not group or emitted[group] then return end
        emitted[group]=true
        local first=true
        for _,row in ipairs(ranked) do
            if byQuest[row.questId]==group then
                if first then
                    row.groupTitle=string.format("%s · 已完成 %d/%d",group.title,group.ready,#group.choices)
                    first=false
                end
                if quests[row.questId] and quests[row.questId].ready then
                    row.progress=group.splitDelivery and (row.candidate and row.candidate.itemShortage and
                        "等待前项交付后再收集" or "已备齐 · 可先交付") or
                        row.candidate and row.candidate.itemShortage and "共用物品不足 · 先补齐再一起交付" or
                        (group.ready==#group.choices and "全部完成 · 一起交付" or "已完成 · 等同组任务一起交付")
                end
                grouped[#grouped+1]=row
            end
        end
    end
    emit(currentGroup)
    for _,row in ipairs(ranked) do
        if byQuest[row.questId] then emit(byQuest[row.questId]) else grouped[#grouped+1]=row end
    end
    model.rows=grouped
    if model.kind=="flight" or model.kind=="hearthCast" then model.hint=nil end
    local deliveries,summary=deliveryAdvice(state,plan,action,choices,byQuest)
    model.deliverySummary=summary
    local handins=not (paused or A.error) and (tram or not (state.inInstance or state.taskBatch)) and A.TaskGuide and
        A.TaskGuide.ReadyTurnIns and A.Data and A.Data.Target and A.TaskGuide.ReadyTurnIns(state,A.Data,tram and arrival) or {}
    local arrivalRow
    for _,row in ipairs(model.rows) do
        row.delivery=deliveries[row.questId]
        local handin=handins[row.questId]
        if handin and not row.deferred and not (row.candidate and (row.candidate.itemShortage or row.candidate.entryBlocked)) then
            local point=handin.position
            local zone=town and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(point.map)
            local landing=node and A.Navigation.hbd and A.Flights.Position(node,point.map,A.Navigation.hbd)
            local distance=landing and A.Navigation.Distance and A.Navigation:Distance(landing,point,true)
            -- Adjacent zones overlap on the world map. A city name or the landing's immediate vicinity identifies a stop.
            local flyingHere=zone and zone.name==town or distance and distance<=180
            local here=not flight and not tram and state.position and point.map==state.position.map
            local arriving=flyingHere or not node and arrival and arrival.map==point.map and not here
            if tram and arriving then distance=A.Navigation:Distance(arrival,point,true) end
            row.turnInAction=handin
            row.deliveryPriority=arriving and 1 or here and 2 or 3
            if arriving or not planned[row.questId] and not byQuest[row.questId] then
                row.delivery=(arriving and "抵达后交付" or "可交付").." · "..(destination(handin) or row.title)
            end
            if arriving and (flight or tram) and not state.locked and (not arrivalRow or
                (distance or math.huge)<arrivalRow.distance or (distance or math.huge)==arrivalRow.distance and row.questId<arrivalRow.questId) then
                arrivalRow={questId=row.questId,action=handin,title=row.title,distance=distance or math.huge}
            end
        end
        row.atStop=not paused and not A.error and not state.locked and not row.deferred and
            model.kind=="turnin" and row.kind=="turnin" and currentGroup~=nil and byQuest[row.questId]==currentGroup and
            not (row.candidate and row.candidate.itemShortage)
        local side=along[row.questId]
        row.along=not paused and not A.error and not row.deferred and row.questId~=model.questId and not row.atStop and
            (row.shared or side~=nil) or false
        row.sideAction=side and side.action
        if row.along and side then row.kind=side.action.kind end
        row.alongDistance=row.shared and 0 or side and side.distance
        row.planOrder=planned[row.questId]
    end
    if action and not paused and not A.error then
        if arrivalRow then
            model.nextOnArrival=tram and "下车后" or "落地后"
            model.nextStep,model.nextId,model.nextTitle=arrivalRow.action,arrivalRow.questId,arrivalRow.title
        else model.nextStep,model.nextId,model.nextTitle=nextAction(action,plan,state,model.rows,batchSteps) end
        model.nextChoice=choices[model.nextId]
    end
    local visible={}
    for _,row in ipairs(model.rows) do
        local candidate=row.candidate or {}
        local eligible=not row.deferred and not candidate.lowValue and not candidate.revisitLevel and not candidate.acceptBlocked and
            not candidate.entryBlocked and not candidate.requireCheck
        local member=batchMembers and batchMembers[row.questId] and not row.deferred and
            (row.accepted or candidate.acceptBlocked and not candidate.requireCheck and not candidate.entryBlocked)
        local point=row.turnInAction and row.turnInAction.position
        local station=not tram or point and (arrival and point.map==arrival.map or not arrival and A.Transport.IsTramStation(point.map))
        if station and (row.questId==model.questId or row.atStop or row.along or row.questId~=model.nextId and
            (member or eligible and (row.planOrder or row.turnInAction or not action and not batchMembers and row.accepted))) then
            visible[#visible+1]=row
        end
    end
    for _,stop in ipairs(plan.flightUnlocks or {}) do
        local side=along["taxi:"..stop.taxiId]
        if side then
            visible[#visible+1]={kind="unlockFlight",title="开通飞行点 · "..stop.title,status="未开通",along=true,
                alongDistance=side.distance,serviceStop=stop,progress="与飞行管理员交谈"}
        end
    end
    table.sort(visible,function(a,b)
        local function order(row)
            return row.questId and row.questId==model.questId and 0 or row.atStop and 1 or row.along and 2 or 3
        end
        local ar,br=order(a),order(b)
        if ar~=br then return ar<br end
        if ar==3 and a.deliveryPriority~=b.deliveryPriority then return (a.deliveryPriority or 4)<(b.deliveryPriority or 4) end
        if ar==2 and a.alongDistance~=b.alongDistance then return (a.alongDistance or 0)<(b.alongDistance or 0) end
        if a.planOrder~=b.planOrder then return (a.planOrder or math.huge)<(b.planOrder or math.huge) end
        return (a.questId or -a.serviceStop.taxiId)<(b.questId or -b.serviceStop.taxiId)
    end)
    -- Only actionable stops belong between the current step and the end of this route.
    local needsPreview=not model.nextStep
    model.otherCount=0
    for _,row in ipairs(visible) do
        local other=row.accepted and row.questId~=model.questId and not (row.atStop or row.along or
            row.deliveryPriority==1 or batchMembers and batchMembers[row.questId])
        if other and needsPreview and (row.planOrder or not action) then other=false;needsPreview=false end
        row.otherAccepted=other
        if other then model.otherCount=model.otherCount+1 end
    end
    model.rows=visible
    if plan.taskBatch and state.taskBatch and plan.taskBatch.id==state.taskBatch.id and
        not (paused or A.error or state.inInstance or state.dead) and plan.revision==state.revision then
        model.bindingReminder=plan.taskBatch.bindingReminder
    end
    if not action then
        if plan.complete then model.title="已达到 60 级";model.instruction="本次升级目标已完成。"
        elseif A.planningResumeAt then
            model.title="停下后更新行程";model.instruction="脱离战斗并停下后，自动安排下一步。"
        elseif (A.jobs and A.jobs.plan) or (plan.revision and plan.revision~=state.revision) then
            model.title="正在安排行程";model.instruction="下方显示已接任务与进度。"
        elseif plan.selectionBlocked then model.title="所选行程等待处理";model.instruction=plan.selectionBlocked
        elseif not A.indexReady then model.title="正在整理任务";model.instruction="任务数据加载后显示当前步骤。"
        else model.title="选择下一项任务";model.instruction="右键任务可选择优先做，左键查看详情。" end
    end
    if paused then model.instruction="引导已暂停，右键标题栏可继续引导。";model.hint=nil;model.deliverySummary=nil end
    if A.error then model.title="需要处理";model.instruction=A.error;model.hint=nil;model.deliverySummary=nil end
    return model
end

local function text(parent,size,color)
    return UI:Text(parent,size,color or palette.white,"OUTLINE")
end

local function gearLinks(value)
    local links={}
    for slot=1,19 do
        local item=value.upgrade.replacements[slot]
        if item then links[#links+1]=item.link or item.name or ("物品 #"..item.id) end
    end
    return table.concat(links," + ")
end

local function noticeLine(parent,size,color)
    local line=CreateFrame("Frame",nil,parent)
    line.text=text(line,size or "body",color or palette.green);line.text:SetPoint("TOPLEFT");line.text:SetPoint("TOPRIGHT")
    line:SetHyperlinksEnabled(true)
    line:SetScript("OnHyperlinkClick",function(_,link,label,button)
        local id=link:match("^quest:(%d+)")
        if id then UI:QuestClick(tonumber(id),button) else SetItemRef(link,label,button) end
    end)
    local function showLink(owner,link)
        GameTooltip:SetOwner(owner,"ANCHOR_LEFT");GameTooltip:SetHyperlink(link)
        if owner.advice then
            local _,label=A.Gear.Model(A.state)
            GameTooltip:AddLine((label or "装备").." · "..A.Gear.UpgradeText(owner.advice,A.state),0.42,0.85,0.60,true)
            local links=gearLinks(owner.advice)
            if links~=owner.advice.item.link then GameTooltip:AddLine("换装搭配："..links,1,1,1,true) end
        end
        if owner.hint then GameTooltip:AddLine(owner.hint,unpack(palette.muted)) end
        GameTooltip:Show()
        if link:match("^item:") and GameTooltip_ShowCompareItem then GameTooltip_ShowCompareItem(GameTooltip) end
    end
    line:SetScript("OnHyperlinkEnter",showLink)
    line:SetScript("OnEnter",function(owner)
        if owner.details then
            GameTooltip:SetOwner(owner,"ANCHOR_LEFT");GameTooltip:SetText(owner.details,1,1,1,true);GameTooltip:Show()
        elseif owner.advice then showLink(owner,owner.advice.item.link or ("item:"..owner.advice.item.id)) end
    end)
    line:SetScript("OnLeave",function() GameTooltip:Hide() end)
    line:SetScript("OnHyperlinkLeave",function() GameTooltip:Hide() end)
    return line
end

function UI:ClassReminderMenu(owner)
    GameTooltip:Hide()
    self:Menu(owner,function(_,menu)
        for _,spell in ipairs(A.state.trainableSpells or {}) do
            menu:CreateButton(spell.name.." · "..spell.level.."级",function() SetItemRef("spell:"..spell.id,spell.link,"LeftButton") end)
        end
        menu:CreateButton("查看职业任务",function() self.details:Show();self:SelectTab(9) end)
    end)
end

function UI.RegionDungeonHints(map)
    local plan=A.plan
    if not map or A.settings.dungeons==false or not plan or plan.revision~=A.state.revision or
        A.state.inInstance or A.state.taskBatch or A.char.taskBatch or A.state.completionKnown==false then return end
    return plan.regionDungeons and plan.regionDungeons[map]
end

function UI.RegionDungeonText(hint)
    local row=hint.row
    local verb=hint.inside and "本内目标" or row.group==1 and "交付" or row.group==2 and "继续" or
        row.pickupItem and (row.pickupItem.held and "使用物品开启" or "拾取物品开启") or "接取"
    local info=hint.remote and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(row.position.map)
    local where=hint.remote and ((info and info.name or "跨区").." · ") or ""
    return hint.title.." · "..(hint.pre and "前置 · " or "")..where..verb.."《"..row.title.."》"
end

function UI:RegionDungeonMenu(owner,map)
    GameTooltip:Hide()
    local hints=self.RegionDungeonHints(map)
    if not hints then return end
    self:Menu(owner,function(_,menu)
        for _,hint in ipairs(hints) do
            local caption=hint.inside and (hint.title.." · 进本做任务") or self.RegionDungeonText(hint)
            menu:CreateButton("副本指引 · "..caption,function()
                if self.RegionDungeonHints(map)~=hints then A:Message("任务状态已更新，请重新选择。");return end
                local ok,why=A.Dungeon:StartTaskBatch(hint.dungeonId,hint.row.id)
                if ok then self.details:Hide() else A:Message(why) end
            end)
        end
        local seen={}
        for _,hint in ipairs(hints) do
            if not seen[hint.dungeonId] then
                seen[hint.dungeonId]=true
                menu:CreateButton("查看"..hint.title.."任务",function()
                    self.Dungeon.selected=hint.dungeonId;self.details:Show();self:SelectTab(4)
                end)
            end
        end
        if self.tracker and owner==self.tracker.dungeons then
            menu:CreateButton("本级稍后提醒",function()
                owner.dismissedLevel=A.state.level;self:RenderTracker()
            end)
        end
    end)
end

function UI.DungeonReminders(state,plan)
    if A.settings.dungeons==false or A.char.paused or A.error or state.inInstance or state.taskBatch or state.gearTarget then return {} end
    if state.regionTarget then return UI.RegionDungeonHints(state.regionTarget.map) or {} end
    return plan.dungeonChoices or (plan.suggestedDungeon and {plan.suggestedDungeon}) or {}
end

local function dungeonRewardSummary(candidate)
    local rewards=candidate.availableRewards
    if not rewards or rewards.count==0 then return candidate.rewards.count.."项任务" end
    return rewards.count.."项任务 · 经验 "..UI.DungeonXPText(rewards)..
        (candidate.killXP and string.format(" · 清怪约 %d",candidate.killXP) or "")
end

function UI:DungeonReminderMenu(owner)
    GameTooltip:Hide()
    self:Menu(owner,function(_,menu)
        for _,candidate in ipairs(self.DungeonReminders(A.state,A.plan or {})) do
            local d=A.DungeonCatalog and A.DungeonCatalog.entries[candidate.dungeonId]
            local range=d and A.DungeonCatalog.recommendedLevels and A.DungeonCatalog.recommendedLevels[d.instanceId]
            local levels=range and string.format(" · %d—%d级",range[1],range[2]) or ""
            menu:CreateButton(candidate.title..levels.." · "..dungeonRewardSummary(candidate)..
                (candidate.recommendation and " · "..candidate.recommendation or ""),function()
                self.Dungeon.selected=candidate.dungeonId;self.details:Show();self:SelectTab(4)
            end)
        end
        menu:CreateButton("查看全部地下城",function() self.details:Show();self:SelectTab(4) end)
        menu:CreateButton("本级稍后提醒",function()
            self.tracker.dungeons.dismissedLevel=A.state.level;self:RenderTracker()
        end)
    end)
end

local function questTooltip(owner)
    GameTooltip:SetOwner(owner,"ANCHOR_RIGHT")
    if owner==UI.tracker.questTitle and UI.tracker.instanceRoster then
        GameTooltip:SetText(UI.tracker.model.dungeonName)
        GameTooltip:AddLine("点击查看任务详情",1,1,1,true);GameTooltip:Show();return
    end
    if owner.serviceStop then
        GameTooltip:SetText("开通飞行点 · "..owner.serviceStop.title)
        GameTooltip:AddLine("左键：导航到飞行管理员\n右键：导航或暂不提示",1,1,1,true)
        GameTooltip:Show();return
    end
    if owner.dungeonId then
        GameTooltip:SetText("左键：查看副本任务")
        GameTooltip:AddLine("右键：安排整组任务",1,1,1,true);GameTooltip:Show();return
    end
    local quest=owner.questId and (A.state.quests or {})[owner.questId]
    GameTooltip:SetText(quest and quest.title or owner.candidate and owner.candidate.title or "当前步骤")
    local prerequisite=UI.DungeonPrerequisite(owner.questId)
    if prerequisite then GameTooltip:AddLine(prerequisite,1,.82,.35,true) end
    if owner.detail then GameTooltip:AddLine(owner.detail,0.94,0.91,0.83,true)
    elseif owner.progress then GameTooltip:AddLine(owner.progress:GetText(),0.94,0.91,0.83,true) end
    if owner.metrics then GameTooltip:AddLine(owner.metrics,1,0.83,0.45,true) end
    if owner.questId then GameTooltip:AddLine("左键查看任务详情\n右键导航或选择任务操作\nShift+左键插入任务链接",1,1,1,true) end
    GameTooltip:Show()
end

function UI:PickTrackerFlight(target)
    for _,stop in ipairs(A.Services:Choices("unlockFlight")) do
        if stop.taxiId==target.taxiId then
            local ok,why=A.Services:Pick(stop,A.state.revision)
            if not ok then A:Message(why) end
            return
        end
    end
    self:RenderTracker()
end

function UI:TrackerMenu(owner)
    local id,candidate,revision=owner.questId,owner.candidate,owner.revision
    local serviceStop=owner.serviceStop
    local action=owner==self.tracker.questTitle and not self.tracker.instanceRoster and self.tracker.action
    GameTooltip:Hide()
    self:Menu(owner,function(_,menu)
        if serviceStop then
            menu:CreateButton("导航到飞行管理员",function() self:PickTrackerFlight(serviceStop) end)
            menu:CreateButton("暂不提示此飞行点",function()
                self.tracker.nearby.ignored["taxi:"..serviceStop.taxiId]={count=2}
                self:RenderTracker()
            end)
        elseif owner.dungeonId then
            menu:CreateButton("安排整组任务",function()
                local ok,why=A.Selection.CanChoose(candidate,revision)
                if ok then ok,why=A.Dungeon:StartTaskBatch(owner.dungeonId) end
                if not ok then A:Message(why) end
            end)
        elseif action and A.Navigation.manual then
            menu:CreateButton("返回任务",function() A.Navigation:ClearManual() end)
        elseif action and action.kind=="service" and action.serviceKind=="repair" then
            menu:CreateButton("忽略维修",function() A.Supplies:IgnoreRepair() end)
        elseif id then
            local step=owner.mapAction or owner.pickupAction or owner.dungeonAction or owner.turnInAction
            local point=owner.mapAction and A.Navigation.Target and A.Navigation.Target(owner.mapAction)
            if point and C_Map and C_Map.OpenWorldMap then
                menu:CreateButton("在地图上查看位置",function() C_Map.OpenWorldMap(point.map) end)
            end
            menu:CreateButton("导航到此任务",function()
                if step and A.Navigation:Navigate(step) then return end
                if not A.Navigation:NavigateQuest(id) then self:QuestClick(id,"RightButton") end
            end):SetEnabled(not owner.deferred)
            menu:CreateButton("查看任务详情",function() self:QuestClick(id,"RightButton") end)
            local choose=menu:CreateButton(candidate and candidate.unlock and "切换到解锁任务线" or "优先做此任务",function()
                local ok,why
                if candidate then ok,why=A.Selection:Lock(candidate,revision)
                else ok,why=A.Selection:LockQuest(id) end
                if not ok then A:Message(why) end
            end)
            choose:SetEnabled(not owner.deferred and (not candidate or A.Selection.CanChoose(candidate,revision)==true))
        end
        local label,change,canIgnore=self.QuestDeferral(id)
        if label then menu:CreateButton(label,function() change(A.Selection,id) end) end
        if canIgnore then menu:CreateButton("忽略此任务",function() A.Selection:Skip(id,true) end) end
        if A.char.attunement or A.char.taskBatch or A.char.regionTarget or A.char.locked or A.char.gearTarget then
            menu:CreateButton(A.char.attunement=="t05" and "结束套装指引" or A.char.gearTarget and (A.state.level or 0)>=60 and "取消装备追踪" or A.char.taskBatch and "返回正常练级" or "恢复自动安排",function()
                local ok,why=A.Selection:Automatic();if not ok then A:Message(why) end
            end)
        end
        if A.char.serviceStop then
            menu:CreateButton("取消服务，继续任务",function() A.Services:Cancel() end)
        end
        if owner==self.frame or not id and not owner.dungeonId then
            menu:CreateButton(A.char.paused and "继续引导" or "暂停引导",function() A:TogglePause() end)
            menu:CreateButton("详细面板"..(self.tracker.experience:IsShown() and "" or " · "..(self.tracker.experience:GetText() or "")),function() self:ToggleDetails() end)
            if next(A.char.ignoredGear or {}) then
                menu:CreateButton("恢复装备提醒",function() A.char.ignoredGear={};self:RenderTracker() end)
            end
            if self.ShowRuns then menu:CreateButton("查看刷本统计",function() self:ShowRuns() end) end
            if self.LevelAlerts and self.LevelAlerts:HasOffers() then
                menu:CreateButton("查看本级解锁",function() self.LevelAlerts:Reopen() end)
            end
            if A.char.classReminderLevel then
                menu:CreateButton("恢复职业提醒",function() A.char.classReminderLevel=nil;self:RenderTracker() end)
            end
            menu:CreateButton(A.settings.targets~=false and "隐藏目标辅助" or "显示目标辅助",function()
                A:SetOption("targets",A.settings.targets==false)
            end)
            local scale=A.settings.fontScale or 1
            local smaller,larger
            for _,value in ipairs({0.85,1,1.1,1.2}) do
                if value<scale then smaller=value
                elseif value>scale and not larger then larger=value end
            end
            local function fontOption(label,value)
                menu:CreateButton(label..(value and string.format(" · %d%%",math.floor(value*100+0.5)) or ""),function()
                    A:SetOption("fontScale",value)
                    self.Settings:Refresh()
                end):SetEnabled(value~=nil)
            end
            fontOption("放大字体",larger)
            fontOption("缩小字体",smaller)
            menu:CreateButton("对齐小地图",function()
                A.settings.trackerDocked=true;A.settings.position=nil;self:LayoutCard()
            end)
            menu:CreateButton("恢复自动尺寸",function()
                A.settings.trackerWidth=0;A.settings.trackerHeight=0;self:LayoutTracker()
            end)
            menu:CreateButton(self.folded and "展开任务列表" or "收起任务列表",function()
                self.folded=not self.folded;self:LayoutCard()
            end)
        end
    end)
end

local function completionStep(action,journey)
    return A.Services and A.Services.BindingStep(action) or
        A.settings.transportHints~=false and finalQuestWalk(action,journey) or nil
end

local function completionCheckbox(parent)
    local button=UI:CheckButton(parent)
    button:SetScript("OnClick",function(self)
        self:SetChecked(false)
        local step=self.step
        if not step or A.char.paused or A.state.dead then return end
        if step.kind=="bind" then
            if A.Services:CompleteBindingStep(step) then self:Hide() end
        else
            local action=A.Navigation:Current()
            local walk=finalQuestWalk(action,UI.TrackerJourney(A.state,action))
            if not sameQuestStop(step,walk) or not A.state.position then return end
            UI.arrivedQuest,UI.arrivedFrom=walk,A.state.position
            UI:RenderTracker()
            UI:SetTrackerNavigation(nil,nil,nil,action)
        end
    end)
    button:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        local bind=self.step and self.step.kind=="bind"
        GameTooltip:SetText(bind and "完成炉石设置" or "已到达")
        GameTooltip:AddLine(bind and "已在这家旅店绑定炉石？点击继续下一步。" or "结束这段步行，显示当前任务的交接指引。",1,1,1,true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave",function() GameTooltip:Hide() end)
    button:Hide()
    return button
end

function UI:PlaceNearby()
    local notice=self.tracker and self.tracker.nearby
    if not notice then return end
    notice.finishMove(false)
    local p=A.settings.nearbyPosition
    notice:ClearAllPoints()
    if p then notice:SetPoint(p[1],UIParent,p[2],p[3],p[4])
    else notice:SetPoint("TOP",UIParent,"TOP",0,-150) end
end

function UI:CreateTracker()
    local f=CreateFrame("Frame","AiLevelingMain",UIParent)
    self.frame,self.tracker=f,{}
    f:SetSize(280,280);f:SetPoint("TOPRIGHT",UIParent,"TOPRIGHT",-24,-260)
    local p=A.settings.position
    if p and A.settings.trackerDocked==false then f:ClearAllPoints();f:SetPoint(p[1],UIParent,p[2],p[3],p[4]) end
    self:Movable(f,"position")
    f:SetScript("OnMouseUp",function(_,button) if button=="RightButton" then self:TrackerMenu(f) end end)
    f:SetScript("OnEnter",function()
        GameTooltip:SetOwner(f,"ANCHOR_TOP");GameTooltip:SetText("AILeveling")
        GameTooltip:AddLine("左键拖动面板，右下角调整宽高\n右键：字号、暂停、收起与详细面板",1,1,1,true);GameTooltip:Show()
    end)
    f:SetScript("OnLeave",function() GameTooltip:Hide() end)
    local T=self.tracker
    T.background=self:HUDWindow(f,"trackerTransparency")
    T.nearby=CreateFrame("Button",nil,f)
    local notice=T.nearby
    notice:SetClampedToScreen(true);notice:SetFrameStrata("HIGH")
    notice.finishMove=self:Movable(notice,"nearbyPosition")
    self:PlaceNearby()
    notice:SetScript("OnMouseDown",function() notice.dragged=nil end)
    notice:HookScript("OnDragStart",function()
        notice.dragged=true
        GameTooltip:Hide()
    end)
    notice.fill=self:HUDWindow(notice,"hudTransparency",true)
    notice.mark=notice:CreateTexture(nil,"ARTWORK")
    self:BindBarColor(function(_,light,dark) self:HUDGradient(notice.mark,"VERTICAL",dark,light) end)
    notice.iconBox=CreateFrame("Frame",nil,notice)
    notice.icon=notice.iconBox:CreateTexture(nil,"ARTWORK")
    notice.heading=text(notice,"guideNote",hud.focus);notice.heading:SetText("顺便完成")
    notice.body=text(notice,"guideBody",hud.primary);notice.body:SetMaxLines(1)
    notice.ignored={};notice:RegisterForClicks("LeftButtonUp","RightButtonUp")
    notice:SetScript("OnEnter",function()
        GameTooltip:SetOwner(notice,"ANCHOR_BOTTOM");GameTooltip:SetText(notice.heading:GetText())
        GameTooltip:AddLine(notice.title or "",1,1,1,true)
        GameTooltip:AddLine(notice.entryDungeon and "左键切换到本副本的整组指引" or notice.dungeonSteps and "左键查看首项任务详情" or notice.worldObject and (notice.action.questId and "左键查看任务" or "右键忽略提醒") or "左键点击指路",unpack(palette.gold))
        GameTooltip:AddLine(A.settings.lockWindow and "窗口位置已锁定" or "按住左键拖动提示条",1,1,1)
        GameTooltip:AddLine(notice.entryDungeon and "右键关闭本次入口提醒" or notice.dungeonSteps and "右键：本趟副本忽略首项提醒。" or "右键：在这附近忽略（忽略两次后，本地区内不再提示）。",palette.muted[1],palette.muted[2],palette.muted[3],true)
        GameTooltip:Show()
    end)
    notice:SetScript("OnLeave",function() GameTooltip:Hide() end)
    notice:SetScript("OnHide",function() notice.finishMove();if GameTooltip.IsOwned and GameTooltip:IsOwned(notice) then GameTooltip:Hide() end end)
    local function clickNotice(_,button)
        if notice.dragged then return end
        if notice.dungeonSteps then
            local roster=notice.dungeonRoster
            if roster and (roster==T.instanceRoster or roster==T.cavernRoster) then
                if button=="RightButton" then
                    roster.dismissed[notice.dungeonSteps[1].key]=true
                else
                    self:QuestClick(notice.dungeonSteps[1].step.questId,"LeftButton")
                end
            end
            GameTooltip:Hide();self:UpdateNearby()
            return
        end
        if notice.entryDungeon then
            local dungeon,key=notice.entryDungeon,notice.key
            self:UpdateNearby()
            if dungeon~=notice.entryDungeon or key~=notice.key then return end
            if button=="RightButton" then notice.entryDismissed=dungeon
            else
                local ok,why=A.Dungeon:StartTaskBatch(dungeon.id,notice.entryRow.id)
                if not ok then A:Message(why) end
            end
            GameTooltip:Hide();self:UpdateNearby()
            return
        end
        local key=notice.key
        self:UpdateNearby()
        if not key or notice.key~=key then return end
        local position=A.state.position
        if button=="RightButton" then
            local old=notice.ignored[key]
            notice.ignored[key]={count=(old and old.count or 0)+1,position={map=position.map,x=position.x,y=position.y}}
        elseif notice.worldObject then
            if notice.action.questId then self:QuestClick(notice.action.questId,"LeftButton") end
        else
            A.Navigation:Navigate(notice.action)
        end
        GameTooltip:Hide();self:UpdateNearby()
    end
    notice:SetScript("OnClick",clickNotice)
    notice.dismiss=self:ListButton(notice,"×",20,function()
        notice.dragged=nil
        clickNotice(notice,"RightButton")
    end,"guideAction")
    notice.dismiss:SetPoint("RIGHT",-12,0)
    notice:Hide()
    f:SetScript("OnUpdate",function(_,elapsed)
        T.nearbyElapsed=(T.nearbyElapsed or 0)+elapsed
        if T.nearbyElapsed>=1 then T.nearbyElapsed=0;self:UpdateTrackerDynamic() end
    end)
    f:RegisterEvent("DISPLAY_SIZE_CHANGED");f:RegisterEvent("UI_SCALE_CHANGED")
    f:SetScript("OnEvent",function()
        local scale=self:WindowScale()
        f:SetScale(scale)
        if self.sidebar then self:LayoutDetails() end
        self:PlaceNavigation()
        self:LayoutTracker()
    end)
    f:SetResizable(true);f:SetClampedToScreen(true)
    T.resize=self:ResizeHandle(f)
    local function finishSizing()
        if not T.resizing then return end
        f:StopMovingOrSizing();T.resizing=nil;T.resize:SetScript("OnUpdate",nil)
        A.settings.trackerWidth,A.settings.trackerHeight=f:GetSize()
        local point,_,relative,x,y=f:GetPoint()
        A.settings.position={point,relative,x,y}
        self:LayoutTracker()
    end
    T.resize:SetScript("OnMouseDown",function(_,button)
        if button~="LeftButton" or A.settings.lockWindow or self.folded or InCombatLockdown() then return end
        GameTooltip:Hide();A.settings.trackerDocked=false;T.resizing=true;f:StartSizing("BOTTOMRIGHT")
        T.resize:SetScript("OnUpdate",function()
            if A.settings.lockWindow or InCombatLockdown() then finishSizing() else self:LayoutTracker() end
        end)
    end)
    T.resize:SetScript("OnMouseUp",finishSizing);T.resize:SetScript("OnHide",finishSizing)
    T.content=CreateFrame("Frame",nil,f)
    T.chapter=text(T.content,"guideNote",palette.muted);T.chapter:SetMaxLines(1)
    T.chapterRule=trackerDivider(T.content)
    T.footerRule=trackerDivider(f)
    T.pace=text(f,"guideNote",palette.muted);T.pace:SetMaxLines(1)
    T.location=text(T.content,"hudHeading",hud.primary)
    T.location.fontEntry.heading=true;self:StyleFont(T.location.fontEntry)
    T.location:SetJustifyV("MIDDLE");T.location:SetMaxLines(2)
    T.placeIconBox=CreateFrame("Frame",nil,T.content)
    T.placeIconBox:Hide()
    T.placeIcon=T.content:CreateTexture(nil,"ARTWORK")
    setHUDIcon(T.placeIcon,"location")
    T.area=text(T.content,"guideNote",palette.muted);T.area:SetMaxLines(1)
    T.experience=text(T.content,"guideNote",palette.muted);T.experience:SetJustifyH("RIGHT");T.experience:SetMaxLines(1)
    T.collapse=self:Button(T.content,"-",20,function() self.folded=not self.folded;self:LayoutTracker() end,"guideAction")
    T.menu=self:Button(T.content,"≡",22,function() self:TrackerMenu(f) end,"guideAction")
    for _,button in ipairs({T.collapse,T.menu}) do
        button.baseColor=palette.panel
        button:SetBackdropColor(unpack(button.baseColor))
        button.text:SetTextColor(unpack(palette.muted))
        button:HookScript("OnEnter",function()
            GameTooltip:SetOwner(button,"ANCHOR_TOP");GameTooltip:SetText(button==T.menu and "行程菜单" or "收起／展开")
            GameTooltip:Show()
        end)
        button:HookScript("OnLeave",function() GameTooltip:Hide() end)
    end
    T.divider=trackerDivider(T.content)
    T.headerLine=T.content:CreateTexture(nil,"ARTWORK")
    T.headerLine:SetPoint("TOPLEFT",T.divider,"TOPLEFT")
    T.career=noticeLine(T.content,"guideBody",palette.white)
    T.career.heading=text(T.career,"guideNote",palette.gold)
    T.career.view=self:Button(T.career,"查看",48,function() self:ClassReminderMenu(T.career) end,"guideNote")
    T.career.train=self:Button(T.career,"去训练",64,function()
        local rows=A.Services:Choices("classTrain")
        local ok,why
        if rows[1] then ok,why=A.Services:Pick(rows[1],A.state.revision)
        else why="没有找到本职业训练师的位置" end
        if not ok then A:Message(why) end
    end,"guideNote")
    T.career.later=self:Button(T.career,"稍后",48,function()
        A.char.classReminderLevel=A.state.level;self:RenderTracker()
    end,"guideNote")
    for _,button in ipairs({T.career.view,T.career.train,T.career.later}) do
        button.baseColor={0,0,0,0};button:SetBackdropColor(0,0,0,0)
    end
    T.career.later:HookScript("OnEnter",function(button)
        GameTooltip:SetOwner(button,"ANCHOR_TOP");GameTooltip:SetText("本级不再提醒；可在行程菜单恢复");GameTooltip:Show()
    end)
    T.career.later:HookScript("OnLeave",function() GameTooltip:Hide() end)
    T.dungeons=CreateFrame("Button",nil,T.content)
    T.dungeonsCard=self:CardSurface(T.dungeons,palette.card,palette.cardBorder,"trackerTransparency",6)
    T.dungeons.heading=text(T.dungeons,"guideNote",palette.muted)
    T.dungeons.text=text(T.dungeons,"guideBody",palette.blue)
    T.dungeons.text:SetMaxLines(2)
    T.dungeons:SetScript("OnClick",function()
        if A.char.taskBatch then
            local ok,why=A.Selection:Automatic()
            if not ok then A:Message(why) end
            self:RenderTracker()
        elseif A.state.regionTarget then self:RegionDungeonMenu(T.dungeons,A.state.regionTarget.map)
        else self:DungeonReminderMenu(T.dungeons) end
    end)
    T.dungeons:SetScript("OnEnter",function()
        GameTooltip:SetOwner(T.dungeons,"ANCHOR_LEFT")
        if A.char.taskBatch then
            GameTooltip:SetText("返回正常练级")
            GameTooltip:AddLine("结束这次副本行程，按当前位置重新安排练级任务。已接任务和进度保留。",1,1,1,true)
            GameTooltip:Show();return
        end
        GameTooltip:SetText("副本建议")
        local candidate=T.dungeons.candidate
        if candidate and candidate.row then
            GameTooltip:SetText(self.RegionDungeonText(candidate))
            local row=candidate.row
            local p=row.position or {}
            local detail=row.pickupItem and row.pickupItem.text or p.travelHint or p.entityName
            if detail then GameTooltip:AddLine(detail,1,1,1,true) end
            GameTooltip:AddLine("点击查看全部提示。选择指引后切换为副本行程。",unpack(palette.gold))
            GameTooltip:Show();return
        end
        if candidate and candidate.recommendation then
            GameTooltip:AddLine(candidate.recommendation.." · 当前可做 "..candidate.availableTasks.."项",1,1,1,true)
        end
        if candidate and candidate.rewards.prepare>0 then
            GameTooltip:AddLine(candidate.rewards.prepare.."项任务需先完成前置。",unpack(palette.gold))
        end
        GameTooltip:AddLine("点击选择副本，查看待接任务与前置，再安排整组行程。",1,1,1,true);GameTooltip:Show()
    end)
    T.dungeons:SetScript("OnLeave",function() GameTooltip:Hide() end)
    T.card=CreateFrame("Frame",nil,T.content)
    T.activeCard=CreateFrame("Frame",nil,T.card)
    T.activeCardSurface=self:HUDFocus(T.activeCard)
    T.activeCard:Hide()
    T.dungeonDetails=self:ListButton(T.card,"查看详情与掉落",96,function()
        if T.model and T.model.dungeonId then
            self.Dungeon.selected=T.model.dungeonId;self.details:Show();self:SelectTab(4)
        end
    end,"guideNote")
    T.dungeonDetails.text:SetTextColor(unpack(palette.blue))
    T.dungeonBar=CreateFrame("Frame",nil,T.card);T.dungeonBar:SetHeight(4);T.dungeonBar:Hide()
    local function barPiece(color)
        local piece=self:RoundedRegion(T.dungeonBar,2)
        piece:SetBackdropColor(unpack(color))
        return piece
    end
    T.dungeonBar.back=barPiece({1,1,1,0.09});T.dungeonBar.back:SetAllPoints()
    T.dungeonBar.done=barPiece(hud.done)
    T.dungeonBar.ready=barPiece(palette.green)
    local transition=T.dungeonBar.ready:CreateTexture(nil,"ARTWORK")
    self:HUDGradient(transition,"HORIZONTAL",hud.done,palette.green)
    T.dungeonBar.transition=transition
    T.dungeonBar.active=barPiece(palette.blue)
    T.dungeonBar.accept=barPiece(palette.gold)
    T.focusLabel=text(T.card,"guideNote",palette.gold)
    T.focusLabel:SetText("当前追踪")
    T.actionIcon=T.card:CreateTexture(nil,"ARTWORK")
    T.primaryPill=self:StatusPill(T.card,"trackerTransparency")
    T.primaryPill:Hide()
    T.primaryLabel=text(T.card,"guideNote",palette.blue)
    self.title=text(T.card,"hudHeading",hud.primary)
    T.questTitle=CreateFrame("Button",nil,T.card);T.questTitle:SetAllPoints(self.title)
    T.questTitle:RegisterForClicks("LeftButtonUp","RightButtonUp")
    T.questTitle:SetScript("OnClick",function(_,mouse)
        if mouse=="RightButton" then self:TrackerMenu(T.questTitle)
        elseif T.questTitle.questId then self:QuestClick(T.questTitle.questId,mouse)
        elseif T.model and T.model.dungeonName then
            self.Dungeon.selected=T.model.dungeonId
            self.details:Show();self:SelectTab(4)
        end
    end)
    T.questTitle:SetScript("OnEnter",questTooltip)
    T.questTitle:SetScript("OnLeave",function() GameTooltip:Hide() end)
    T.stepComplete=completionCheckbox(T.card)
    T.skip=self:ListButton(T.card,"暂时不做",64,function() A.Selection:Skip(T.questTitle.questId) end,"guideNote")
    T.skip.text:SetTextColor(unpack(palette.muted))
    T.skip:HookScript("OnEnter",function(button)
        GameTooltip:SetOwner(button,"ANCHOR_TOP");GameTooltip:SetText("升级后重新推荐")
        GameTooltip:AddLine("右键点任务名可选择「忽略此任务」。",1,1,1);GameTooltip:Show()
    end)
    T.skip:HookScript("OnLeave",function() GameTooltip:Hide() end)
    T.currentScroll,T.currentChild=self:ScrollPane(T.card)
    T.activeCardBody=CreateFrame("Frame",nil,T.currentChild)
    T.activeCardBodySurface=self:HUDFocus(T.activeCardBody)
    T.activeCardBodySurface:SetJoined(true,true)
    -- One rail bridges the fixed title and the visible part of the scrolling body.
    T.currentMark=focusMark(T.card)
    T.currentMark:SetFrameLevel(T.currentChild:GetFrameLevel()+1)
    T.currentScroll:SetScript("OnVerticalScroll",function(_,offset) updateFocusHeight(T,offset) end)
    T.activeCardBody:Hide()
    T.career:SetParent(T.currentChild)
    T.camp=CreateFrame("Frame",nil,T.currentChild)
    T.camp.icon=T.camp:CreateTexture(nil,"ARTWORK")
    T.camp.icon:SetTexture(media.."hud-tent.tga")
    T.camp.bonus=text(T.camp,"guideNote",palette.gold)
    T.camp.text=text(T.camp,"guideLabel",hud.body)
    T.gear=noticeLine(T.currentChild,"guideNote",hud.gearText)
    T.gear.hint="右键换装 · 点击 × 忽略这件"
    T.gear.summary=text(T.gear,"guideNote",hud.gearText)
    T.gear.verdict=text(T.gear,"guideNote",hud.gearText)
    T.gear:EnableMouse(true);T.gear.text:SetMaxLines(0)
    T.gear.icon=T.gear:CreateTexture(nil,"ARTWORK");T.gear.icon:SetTexture(media.."hud-equip.tga")
    T.gear.icon:SetVertexColor(unpack(hud.gearText))
    local function ignoreGear(advice)
        if not advice then return end
        A.char.ignoredGear=A.char.ignoredGear or {};A.char.ignoredGear["item:"..advice.item.id]=true
        GameTooltip:Hide();self:RenderTracker()
    end
    local function gearMenu()
        local advice=T.gear.advice
        if not advice then return end
        GameTooltip:Hide()
        self:Menu(T.gear,function(_,menu)
            menu:CreateButton("装备这件",function()
                local ok,why=A.Gear:EquipAdvice(advice)
                if not ok then A:Message(why) end
                self:RenderTracker()
            end):SetEnabled(not InCombatLockdown())
            menu:CreateButton("忽略这件",function() ignoreGear(advice) end)
        end)
    end
    T.gear:SetScript("OnMouseUp",function(_,button) if button=="RightButton" then gearMenu() end end)
    T.gear:SetScript("OnHyperlinkClick",function(_,link,label,button)
        if button=="RightButton" then gearMenu() else SetItemRef(link,label,button) end
    end)
    T.gear.close=self:Button(T.gear,"",spacing.hit,function() ignoreGear(T.gear.advice) end)
    T.gear.close.baseColor=palette.panel;T.gear.close:SetBackdropColor(0,0,0,0)
    T.gear.close.icon=T.gear.close:CreateTexture(nil,"ARTWORK");T.gear.close.icon:SetPoint("CENTER")
    T.gear.close.icon:SetTexture(media.."hud-close.tga");T.gear.close.icon:SetVertexColor(unpack(palette.muted))
    T.gear.close:HookScript("OnEnter",function(button)
        GameTooltip:SetOwner(button,"ANCHOR_TOP");GameTooltip:SetText("忽略这件装备，不再提醒");GameTooltip:Show()
    end)
    T.gear.close:HookScript("OnLeave",function() GameTooltip:Hide() end)
    T.reward=noticeLine(T.currentChild,"guideNote",palette.gearText)
    T.reward:EnableMouse(true)
    T.reward.text:SetMaxLines(1)
    T.reward.text:SetNonSpaceWrap(false)
    T.reward.icon=T.reward:CreateTexture(nil,"ARTWORK");T.reward.icon:SetTexture(media.."hud-chevron-up.tga")
    T.reward.icon:SetVertexColor(unpack(palette.green))
    T.objectiveFrame=CreateFrame("Frame",nil,T.currentChild)
    T.dungeonTip=CreateFrame("Frame",nil,T.currentChild)
    T.dungeonTip:SetFrameLevel(T.currentChild:GetFrameLevel())
    T.dungeonTip:Hide()
    self.textMeasure=T.currentChild:CreateFontString(nil,"ARTWORK");self.textMeasure:Hide()
    self.body=text(T.currentChild,"guideNote",palette.muted);self.body:SetMaxLines(2)
    T.objectives={}
    T.footer=text(T.currentChild,"guideNote",hud.note)
    T.journey=CreateFrame("Frame",nil,T.currentChild)
    T.journeyRule=trackerDivider(T.journey)
    T.journeyRule:SetPoint("TOPLEFT");T.journeyRule:SetPoint("TOPRIGHT")
    T.journeyHeader=CreateFrame("Button",nil,T.journey)
    T.journeyLabel=text(T.journeyHeader,"guideNote",palette.muted);T.journeyLabel:SetPoint("LEFT");T.journeyLabel:SetText("行程")
    T.journeySummary=text(T.journeyHeader,"guideLabel",palette.white);T.journeySummary:SetPoint("RIGHT");T.journeySummary:SetJustifyH("RIGHT")
    T.journeyHeader:SetScript("OnClick",function() T.journeyClosed=not T.journeyClosed;self:LayoutTracker() end)
    T.journeyClosed=false
    T.journeyDestination=text(T.journey,"guideLabel",palette.muted)
    T.journeyRows={}
    T.questTitle.progress=self.body
    T.thenText=text(T.currentChild,"guideLabel",palette.muted)
    T.thenDivider=trackerDivider(T.currentChild)
    T.thenButton=self:TrackerRow(nil,T.currentChild)
    T.thenButton.place=text(T.thenButton,"guideNote",palette.blue)
    T.thenButton.place:SetJustifyH("RIGHT")
    T.region=CreateFrame("Button",nil,T.currentChild)
    T.region.heading=text(T.region,"guideNote",palette.muted)
    T.region.heading:SetText("本轮收尾")
    T.region.rule=trackerDivider(T.region)
    T.region.more=T.region:CreateTexture(nil,"ARTWORK")
    T.region.more:SetTexture(media.."hud-chevron-right.tga")
    T.region.more:SetVertexColor(unpack(palette.muted))
    T.region.rows={}
    for i=1,3 do
        local row={label=text(T.region,"guideNote",palette.muted),value=text(T.region,"guideBody",palette.white)}
        row.label:SetMaxLines(1);row.value:SetMaxLines(1)
        T.region.rows[i]=row
    end
    T.region:SetScript("OnEnter",function() T.region.more:SetVertexColor(unpack(palette.white)) end)
    T.region:SetScript("OnLeave",function() T.region.more:SetVertexColor(unpack(palette.muted)) end)
    T.region:SetScript("OnClick",function()
        local region=T.region.region
        if region then self.Browser.selection[10]="map:"..region.map;self.Browser:ClearSearch() end
        self.details:Show();self:SelectTab(10)
    end)
    T.queuePanel=CreateFrame("Frame",nil,T.currentChild)
    T.queueLabel=text(T.currentChild,"guideNote",palette.muted);T.queueLabel:SetText("后续行程")
    T.queueScroll=CreateFrame("Frame",nil,T.queuePanel)
    T.queueScroll:SetPoint("TOPLEFT",0,0)
    T.queueChild=CreateFrame("Frame",nil,T.queueScroll);T.queueChild:SetPoint("TOPLEFT")
    T.alongLabel=text(T.currentChild,"guideNote",palette.blue)
    T.alongScroll=CreateFrame("Frame",nil,T.currentChild)
    T.alongChild=CreateFrame("Frame",nil,T.alongScroll);T.alongChild:SetPoint("TOPLEFT")
    T.queueRule=trackerDivider(T.currentChild)
    T.alongRule=trackerDivider(T.currentChild)
    T.otherHeader=CreateFrame("Button",nil,T.currentChild)
    T.otherLabel=text(T.otherHeader,"guideNote",palette.muted);T.otherLabel:SetPoint("LEFT")
    T.otherToggle=text(T.otherHeader,"guideNote",palette.muted);T.otherToggle:SetPoint("RIGHT")
    T.otherHeader:SetScript("OnClick",function() T.otherOpen=not T.otherOpen;self:RenderTracker() end)
    T.otherChild=CreateFrame("Frame",nil,T.currentChild)
    T.rows={}
    T.progress=CreateFrame("Frame",nil,f)
    T.progress:SetHeight(14);T.progress:EnableMouse(true)
    T.progress:SetScript("OnEnter",function()
        GameTooltip:SetOwner(T.progress,"ANCHOR_TOP");GameTooltip:SetText("当前等级经验")
        local state=A.state or {}
        if state.xp and state.maxXP and state.maxXP>0 then GameTooltip:AddLine(("%d / %d"):format(state.xp,state.maxXP),1,1,1) end
        GameTooltip:Show()
    end)
    T.progress:SetScript("OnLeave",function() GameTooltip:Hide() end)
    T.progressBack=T.progress:CreateTexture(nil,"BACKGROUND");T.progressBack:SetColorTexture(1,1,1,0.10)
    T.progressFill=T.progress:CreateTexture(nil,"ARTWORK")
    roundBar(T.progress,T.progressBack,2)
    roundBar(T.progress,T.progressFill,2)
    self:BindBarColor(function(_,light,dark)
        self:HUDGradient(T.progressFill,"HORIZONTAL",dark,light)
        self:HUDGradient(T.headerLine,"HORIZONTAL",dark,light)
    end)
    T.progressLabel=text(T.progress,"guideNote",palette.muted);T.progressLabel:SetPoint("LEFT");T.progressLabel:SetText("本级经验")
    T.progressText=text(T.progress,"guideNote",palette.white);T.progressText:SetPoint("RIGHT");T.progressText:SetWidth(40);T.progressText:SetJustifyH("RIGHT")
    -- The secure item buttons and the freely resizable card share a fixed lower edge.
    local anchor=CreateFrame("Frame",nil,UIParent)
    self.navAnchor=anchor;anchor:SetSize(spacing.navigationWidth,48);anchor:SetClampedToScreen(true)
    self:PlaceNavigation(true)
    local nav=CreateFrame("Button","AiLevelingNavigation",anchor)
    self.navFrame=nav;nav:SetPoint("BOTTOM",anchor,"BOTTOM")
    self:Movable(nav,"navigationPosition",anchor)
    nav:RegisterForClicks("LeftButtonUp","RightButtonUp")
    nav:SetScript("OnMouseDown",function(button) button.dragged=nil end)
    nav:HookScript("OnDragStart",function(button) button.dragged=true end)
    nav:SetScript("OnClick",function(button,mouse)
        if button.dragged then return end
        if mouse=="RightButton" and button.questId then self:TrackerMenu(button)
        else self:QuestClick(button.questId,mouse) end
    end)
    nav:SetSize(spacing.navigationWidth,48)
    T.navBackground=self:HUDWindow(nav,"hudTransparency")
    T.navIconBox=CreateFrame("Frame",nil,nav)
    self:CardSurface(T.navIconBox,hud.arrow,palette.cardBorder,"hudTransparency",6)
    T.navIcon=T.navIconBox:CreateTexture(nil,"ARTWORK")
    T.navTitle=text(nav,"hudHeading",hud.primary)
    T.navComplete=completionCheckbox(nav)
    T.navETA=text(nav,"guideNote",palette.muted);T.navETA:SetJustifyH("CENTER")
    T.navDetail=text(nav,"guideLabel",hud.body)
    T.navRule=nav:CreateTexture(nil,"ARTWORK")
    T.navNextIcon=nav:CreateTexture(nil,"ARTWORK")
    T.navNext=text(nav,"guideLabel",palette.muted)
    T.navCount=text(nav,"guideNote",palette.muted);T.navCount:SetJustifyH("RIGHT")
    self.nav=text(nav,"hudHeading",hud.primary);self.nav:SetJustifyH("RIGHT")
    T.navBearing=T.navIconBox:CreateTexture(nil,"ARTWORK")
    T.navBearing:SetTexture(media.."bearing.tga")
    nav:Hide()
end

local function questTitle(id,title,candidate)
    local quest=(A.state.quests or {})[id]
    local level=quest and quest.level or candidate and candidate.level
    return (level and level>0 and ("["..level.."] ") or "")..title
end

local function renderObjectives(owner,parent,pool,objectives,sharedIndex,detail,dungeonRow)
    for i,objective in ipairs(objectives) do
        local row=pool[i]
        if not row then
            row=CreateFrame("Button",nil,parent)
            row:RegisterForClicks("LeftButtonUp","RightButtonUp")
            row:SetScript("OnClick",function(_,button)
                if button=="RightButton" then UI:TrackerMenu(owner) else UI:QuestClick(owner.questId,button) end
            end)
            row:SetScript("OnEnter",function(f)
                questTooltip(owner)
                if f.purchase then GameTooltip:AddLine(f.purchase,1,0.82,0.35,true);GameTooltip:Show() end
            end)
            row:SetScript("OnLeave",function() GameTooltip:Hide() end)
            local role=detail and "body" or "guideBody"
            row.text=text(row,role,palette.white);row.text:SetPoint("TOPLEFT");row.text:SetNonSpaceWrap(false)
            row.purchaseText=text(row,detail and "caption" or "guideNote",palette.gold);row.purchaseText:SetMaxLines(1)
            row.icon=row:CreateTexture(nil,"ARTWORK")
            row.count=text(row,role,palette.white);row.count:SetJustifyH("RIGHT");row.count:SetMaxLines(1)
            row.check=text(row,detail and "task" or "guideLabel",palette.muted);row.check:SetJustifyH("RIGHT")
            row.active=row:CreateTexture(nil,"ARTWORK")
            row.barBack=row:CreateTexture(nil,"BACKGROUND");row.barBack:SetColorTexture(1,1,1,0.09);row.barBack:Hide()
            row.barFill=row:CreateTexture(nil,"ARTWORK");row.barFill:Hide()
            UI:BindBarColor(function(base)
                row.barColor=base
                row.active:SetColorTexture(unpack(base))
                row.barFill:SetColorTexture(unpack(row.highlightBar and hud.gold or base))
            end)
            if not detail then roundBar(row,row.barBack,2);roundBar(row,row.barFill,2) end
            pool[i]=row
        end
        local done=objective.done or objective.finished==true
        local need,have=objective.need or objective.numRequired,objective.have or objective.numFulfilled or 0
        row.known=type(need)=="number" and need>0
        row.ratio=done and 1 or row.known and math.max(0,math.min(1,have/need)) or 0
        local icon=UI.ObjectiveIcon(objective)
        local purchase=objective.purchase
        for _,stage in ipairs(owner.candidate and owner.candidate.stages or {}) do
            if stage.kind=="objective" and stage.objectiveIndex==(sharedIndex or i) then
                icon=icon or UI.ObjectiveIcon(stage);purchase=purchase or stage.purchase;break
            end
        end
        row.purchase=not done and (not row.known or have<need) and UI.PurchaseText(purchase) or nil
        local label=objective.text or "任务目标"
        if row.known then label=label:gsub("%s*%d+%s*/%s*%d+",""):match("^%s*(.-)%s*$") end
        row.text:SetText(label)
        row.purchaseText:SetText(row.purchase and ("可购买 · "..(purchase.name or ("商人 #"..purchase.npcId))) or "")
        row.purchaseText:SetShown(row.purchase~=nil)
        row.primary=UI.tracker and owner==UI.tracker.questTitle and UI.tracker.focusGoal and not done
        if UI.tracker and owner==UI.tracker.questTitle then
            local size=row.primary and 16 or 13
            if row.text.fontEntry.size~=size then
                row.text.fontEntry.size=size;row.count.fontEntry.size=size
                UI:StyleFont(row.text.fontEntry);UI:StyleFont(row.count.fontEntry)
            end
        end
        row.highlightBar=row.primary or (dungeonRow and owner.focusMark and owner.focusMark:IsShown() and not done)
        row.barFill:SetColorTexture(unpack(row.highlightBar and hud.gold or row.barColor))
        local bodyColor=row.highlightBar and hud.primary or detail and (done and hud.done or palette.white) or (done and hud.completeText or dungeonRow and hud.dungeonGoal or hud.body)
        row.text:SetTextColor(unpack(bodyColor))
        setHUDIcon(row.icon,done and "done" or icon or "target")
        row.icon:SetShown(not row.primary and not dungeonRow and not (UI.tracker and owner==UI.tracker.thenButton))
        if done then row.icon:SetVertexColor(unpack(hud.done)) else row.icon:SetVertexColor(1,1,1) end
        row.count:SetText(row.known and string.format("%d/%d",have,need) or "")
        local countColor=row.highlightBar and hud.primary or done and (detail and palette.green or hud.completeText) or dungeonRow and (have>0 and hud.primary or hud.emptyCount) or palette.gold
        row.count:SetTextColor(unpack(countColor))
        row.check:SetText(done and "✓" or "");row.check:SetShown(done and (not row.icon:IsShown() or not row.known));row.check:SetTextColor(unpack(hud.done))
        row.active:SetShown(detail and not done and owner.activeObjective==i)
        local showBar=row.known and not done and (need or 0)>1
        row.showBar=showBar
        row.barBack:SetShown(showBar)
        row.barFill:SetShown(showBar and row.ratio>0)
        row:Show()
    end
    for i=#objectives+1,#pool do pool[i]:Hide() end
end

local function layoutObjectives(pool,width,scale,mergedTitle,alignLabel)
    local y,contentBottom=0,0
    for _,row in ipairs(pool) do
        if row:IsShown() then
            row.count:SetWidth(0) -- Measure without the previous count's width after reuse or a font change.
            local countWidth=(row.count:GetText() or "")~="" and math.ceil(row.count:GetStringWidth())+6*scale or 0
            row:SetWidth(width);row.text:SetWidth(math.max(1,width-countWidth-(row.primary and 4 or row.check:IsShown() and 42 or 20)*scale));row.count:SetWidth(countWidth)
            row.text:SetShown(not mergedTitle)
            row.count:ClearAllPoints()
            if mergedTitle then row.count:SetPoint("LEFT",mergedTitle,"RIGHT",spacing.gap*scale,0)
            else row.count:SetPoint("TOPRIGHT",0,0) end
            row.check:ClearAllPoints();row.check:SetPoint("TOPRIGHT",-countWidth,0);row.check:SetWidth(18*scale)
            local indent=(row.primary or alignLabel) and 0 or (row.icon:IsShown() and 20 or 18)*scale
            row.text:ClearAllPoints();row.text:SetPoint("TOPLEFT",indent,0)
            row.icon:ClearAllPoints();row.icon:SetPoint("TOPLEFT",0,-2);row.icon:SetSize(14*scale,14*scale)
            row.active:ClearAllPoints();row.active:SetWidth(2*scale)
            row.active:SetPoint("TOPLEFT",-10*scale,0);row.active:SetPoint("BOTTOMLEFT",-10*scale,6*scale)
            row:ClearAllPoints();row:SetPoint("TOPLEFT",0,-y)
            local height=mergedTitle and 0 or math.max((row.primary and 22 or 18)*scale,row.text:GetStringHeight(),row.count:GetStringHeight())
            if row.showBar then
                local barX=mergedTitle and 0 or indent
                local barW=math.max(1,width-barX)
                row.barBack:ClearAllPoints();row.barBack:SetPoint("TOPLEFT",barX,-height-1*scale);row.barBack:SetSize(barW,3*scale)
                row.barFill:ClearAllPoints();row.barFill:SetPoint("TOPLEFT",barX,-height-1*scale);row.barFill:SetSize(math.max(1,barW*(row.ratio or 0)),3*scale)
                height=height+(row.primary and 8 or 5)*scale
            end
            row.purchaseText:ClearAllPoints();row.purchaseText:SetPoint("TOPLEFT",20*scale,-height)
            row.purchaseText:SetWidth(width-20*scale)
            if row.purchaseText:IsShown() then height=height+row.purchaseText:GetStringHeight()+spacing.tight*scale end
            contentBottom=y+height
            height=height+(UI.daylight and 3 or 6)*scale
            row:SetHeight(height);y=y+height
        end
    end
    return y,contentBottom
end

function UI:DetailObjectives(frame,choice,goals,width)
    frame.candidate,frame.questId,frame.revision=choice,choice.questId,A.plan and A.plan.revision
    frame.deferred=(A.state.skipped or {})[choice.questId] or (A.state.chainDeferred or {})[choice.questId]
    frame.rows=frame.rows or {}
    renderObjectives(frame,frame,frame.rows,goals,nil,true)
    return layoutObjectives(frame.rows,width,self:FontScale())
end

function UI:TrackerRow(index,parent)
    local T=self.tracker
    if index and T.rows[index] then return T.rows[index] end
    local row=CreateFrame("Button",nil,parent or T.queueChild,"BackdropTemplate")
    self:Rounded(row,spacing.controlRadius);row:SetBackdropColor(0,0,0,0)
    if row.material then row.material:Hide() end
    row.icon=row:CreateTexture(nil,"ARTWORK")
    row.title=text(row,"guideLabel",palette.gold)
    row.progress=text(row,"guideNote",palette.muted)
    row.objectiveFrame=CreateFrame("Frame",nil,row);row.objectives={}
    row:RegisterForClicks("LeftButtonUp","RightButtonUp")
    row:SetScript("OnEnter",function() row:SetBackdropColor(unpack(palette.rowHover));questTooltip(row) end)
    row:SetScript("OnLeave",function() row:SetBackdropColor(0,0,0,0);GameTooltip:Hide() end)
    row:SetScript("OnClick",function(_,button)
        if button=="RightButton" then self:TrackerMenu(row)
        elseif row.serviceStop then self:PickTrackerFlight(row.serviceStop)
        elseif row.dungeonId then self.Dungeon.selected=row.dungeonId;self.details:Show();self:SelectTab(4)
        else self:QuestClick(row.questId,button) end
    end)
    if index then T.rows[index]=row end
    return row
end

local function showNearby(notice,distance)
    local scale=UI:FontScale()
    local width,inset,left=374*scale,12*scale,44*scale
    notice.mark:ClearAllPoints();notice.mark:SetPoint("TOPLEFT",0,-spacing.radius);notice.mark:SetPoint("BOTTOMLEFT",0,spacing.radius);notice.mark:SetWidth(3*scale)
    notice.iconBox:SetSize(24*scale,24*scale);notice.iconBox:SetPoint("LEFT",inset,0)
    notice.icon:SetPoint("CENTER");notice.icon:SetSize(18*scale,18*scale)
    notice.heading:SetPoint("TOPLEFT",left,-12*scale)
    if distance then
        notice.heading:SetText("顺便完成 · |cff8b919e"..nearbyDistance(distance).."|r")
    end
    notice.body:ClearAllPoints();notice.body:SetPoint("TOPLEFT",left,-12*scale-notice.heading:GetStringHeight()-spacing.tight*scale)
    notice.body:SetWidth(width-left-40*scale)
    notice:SetSize(width,math.max(68*scale,24*scale+notice.heading:GetStringHeight()+spacing.tight*scale+notice.body:GetStringHeight()))
    notice:Show()
end

local dungeonUnits={"target","softinteract","mouseover","boss1","boss2","boss3","boss4","boss5"}
local function dungeonNotice(notice,roster)
    local matches,seen={},{}
    local function include(entries)
        if not entries then return end
        for _,entry in ipairs(entries) do
            if not seen[entry.key] and not roster.dismissed[entry.key] then
                seen[entry.key]=true
                matches[#matches+1]=entry
            end
        end
    end
    local here=roster.map and not A.state.inInstance and A.state.position and roster.map==A.state.position.map
        or A.state.inInstance and roster.visit==(A.state.instanceId or A.state.instanceName)
    if here and roster.encounters and (next(roster.encounters) or next(roster.afterKill or {})) and UnitGUID and A.Merchant and
        not A.char.paused and not A.state.dead and not A.error then
        local visit=roster.visit and A.Dungeon.encounterVisit
        if visit and visit.instanceId==roster.visit and visit.difficulty==A.state.instanceDifficultyId then
            for id in pairs(visit.kills) do include(roster.afterKill[id]) end
        end
        local function match(unit)
            local guid=UnitGUID(unit)
            local npc=A.Merchant.NpcId(guid)
            if npc then include(roster.encounters[npc])
            elseif (not canaccessvalue or canaccessvalue(guid)) and type(guid)=="string" then
                local object=guid:match("^GameObject%-[^-]+%-[^-]+%-[^-]+%-[^-]+%-(%d+)%-")
                if object then include(roster.encounters["object:"..object]) end
            end
        end
        for _,unit in ipairs(dungeonUnits) do match(unit) end
        if C_NamePlate and C_NamePlate.GetNamePlates then
            for _,plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
                if not (plate.IsForbidden and plate:IsForbidden()) and plate.namePlateUnitToken then match(plate.namePlateUnitToken) end
            end
        end
    end
    notice.key,notice.action=nil,nil
    if #matches==0 then
        notice.dungeonSteps,notice.dungeonRoster=nil,nil
        if not roster.map then notice:Hide() end
        return false
    end
    notice.dungeonRoster=roster
    table.sort(matches,function(a,b) return a.order<b.order end)
    local lines={}
    for i,entry in ipairs(matches) do
        lines[i]=starterHint(entry.text,entry.step.kind=="accept" and entry.step.pickupItem)
    end
    local title=table.concat(lines,"\n")
    local unchanged=notice.dungeonSteps and notice.title==title and notice.dungeonSteps[1]==matches[1]
    notice.dungeonSteps,notice.title=matches,title
    if unchanged and notice:IsShown() then return true end
    notice.heading:SetText(#matches>2 and ("副本任务提醒 · "..#matches.." 项") or "副本任务提醒")
    notice.body:SetMaxLines(0);notice.body:SetText(table.concat(lines,"\n",1,math.min(#lines,2)))
    UI.PanelIcon(notice.icon,UI.QuestIcon(matches[1].step.kind,matches[1].step),palette.gold)
    showNearby(notice)
    return true
end

local function entranceNotice(notice,state)
    if not (A.Dungeon and A.Dungeon.NearEntrance and A.Dungeon.EntrancePreparation) then return end
    local dungeon=A.Dungeon.NearEntrance(state,A.Data)
    if notice.entryDismissed~=dungeon then notice.entryDismissed=nil end
    if not dungeon or notice.entryDismissed or A.Navigation.manual and A.Navigation.manual.title~=dungeon.title then return end
    -- Movement changes the distance, not the quest frontier.
    if notice.entrySource~=dungeon or notice.entryRevision~=state.revision or notice.entryProgress~=state.questProgressRevision then
        notice.entrySource,notice.entryRevision,notice.entryProgress=dungeon,state.revision,state.questProgressRevision
        notice.entryRow,notice.entryRequired=A.Dungeon.EntrancePreparation(dungeon,state,A.Data)
    end
    local row=notice.entryRow
    if not row then return end
    local p=row.position
    local location=mapLocation(p) or p.siteName or ""
    if p.entityName then location=location..(location~="" and " · " or "")..p.entityName end
    local step=row.group==1 and "先交" or row.group==2 and "继续" or row.pickupItem and "开启" or "先接"
    local detail=row.pickupItem and row.pickupItem.text or p.travelHint or location
    local full=row.group==3 and state.questLimit and state.questCount and state.questCount>=state.questLimit
    notice.entryDungeon,notice.key=dungeon,"entry:"..row.id..":"..row.group
    notice.title=(full and "日志已满，腾出位置后" or "")..step.."《"..row.title.."》"..(detail~="" and ("\n"..detail) or "")
    notice.heading:SetText(dungeon.title..(notice.entryRequired and " · 进本前置" or " · 进本前待接").." · 点击指引")
    notice.body:SetMaxLines(0);notice.body:SetText(notice.title)
    UI.PanelIcon(notice.icon,"entry",palette.gold)
    showNearby(notice)
    return true
end

function UI:NearbyAllowed(key,position)
    local notice=self.tracker and self.tracker.nearby
    local ignored=notice and notice.map==position.map and notice.ignored and notice.ignored[key]
    if not ignored then return true end
    local away=ignored.count<2 and A.Navigation:Distance(position,ignored.position)
    return away and away>180
end

function UI:UpdateNearby(along)
    local notice=self.tracker and self.tracker.nearby
    if not notice then return end
    local previousObject=notice.worldObject and notice.action
    notice.entryDungeon,notice.worldObject=nil,nil
    if self.tracker.instanceRoster then
        notice.entryDismissed=nil
        self.tracker.cavernRoster=nil
        dungeonNotice(notice,self.tracker.instanceRoster)
        return
    end
    local cavern=self:CavernQuestRoster(A.state)
    if cavern and dungeonNotice(notice,cavern) then return end
    notice.dungeonSteps,notice.dungeonRoster=nil,nil
    local state,navigation=A.state,A.Navigation
    local position=state.position
    local map=position and position.map
    if notice.map~=map then notice.map=map;notice.ignored={} end
    notice.key,notice.action=nil,nil
    local function allowed(key)
        return self:NearbyAllowed(key,position)
    end
    if position and not (A.char.paused or state.dead or state.onTaxi or A.error) and A.WorldInteract then
        local obj,distance=A.WorldInteract:NearbyObjective(state,allowed)
        -- Keep the reminder clickable when the cursor moves from the world onto it.
        if not obj and previousObject and previousObject.questId and notice.IsMouseOver and notice:IsMouseOver() then
            local id,i=previousObject.questId,previousObject.objectiveIndex
            local q=(state.quests or {})[id]
            local o=q and (q.objectives or {})[i]
            if o and not q.ready and not o.finished and not (o.numRequired and o.numRequired>0 and (o.numFulfilled or 0)>=o.numRequired)
                and not (state.skipped or {})[id] and not (state.chainDeferred or {})[id] and allowed(id..":"..i) then obj=previousObject end
        end
        if obj then
            local current=self.tracker.action
            if current and current.nearbyObjective and current.questId==obj.questId and current.objectiveIndex==obj.objectiveIndex then
                notice:Hide()
                return
            end
            local q=(state.quests or {})[obj.questId]
            local name=obj.objectName and ("「"..obj.objectName.."」") or "附近的任务物件"
            local o=obj.objective
            local title
            if obj.useItem then
                local item=C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(obj.useItem)
                if A.QuestItemZhCN then item=A.QuestItemZhCN(obj.useItem,item) end
                title="在"..name.."旁使用"..(item and ("「"..item.."」") or "任务道具")
            elseif obj.instruction then
                title=obj.instruction
            elseif o and o.type=="item" then
                title="在"..name.."处拾取 · "..(o.text or "任务物品")
            elseif o then
                title=name.." · "..(o.text or "与物件互动")
            else title="与"..name.."互动，查看任务目标" end
            notice.key=obj.questId and (obj.questId..":"..obj.objectiveIndex) or ("object:"..obj.objectName)
            notice.action,notice.title,notice.worldObject=obj,title,true
            notice.heading:SetText((q and q.title or "附近任务物件")..(distance and (" · "..nearbyDistance(distance)) or ""))
            notice.body:SetMaxLines(2);notice.body:SetText(title)
            UI.PanelIcon(notice.icon,obj.useItem and "interact" or UI.ObjectiveIcon(o or obj) or "target",palette.gold)
            showNearby(notice)
            return
        end
    end
    if position and A.indexReady and A.settings.dungeons~=false and not (A.char.paused or A.error or state.dead or state.onTaxi or
        state.inInstance or state.taskBatch or A.char.taskBatch or state.serviceStop or state.gearTarget or state.locked) and
        state.completionKnown~=false and (state.level or 0)<60 and entranceNotice(notice,state) then return end
    local best,goal,bestKey
    if position and not A.char.paused and not state.dead and not state.onTaxi and not navigation.manual and not A.error then
        if not along then
            local action=navigation:Current()
            local journey=self.TrackerJourney(state,action)
            along=alongTasks(state,trackerPlan(state),journey and journey.goal or action,false,self.tracker.model and self.tracker.model.deliveryGroups)
        end
        for id,side in pairs(along) do
            local q=(state.quests or {})[id]
            local objective=q and (q.objectives or {})[side.action.objectiveIndex]
            if side.action.kind=="objective" and objective and not objective.finished and side.distance<=180 and
                (not objective.numRequired or objective.numRequired<=0 or (objective.numFulfilled or 0)<objective.numRequired) then
                local key=id..":"..side.action.objectiveIndex
                if allowed(key) and
                    (not best or side.distance<best.distance or side.distance==best.distance and key<bestKey) then
                    best,goal,bestKey=side,objective,key
                end
            end
        end
    end
    if not best then notice:Hide();return end
    local title=(goal.text or "完成任务目标"):gsub("%s*%d+%s*/%s*%d+",""):gsub("：%s*$",""):gsub(":%s*$","")
    local step,point=best.action,best.action.position
    local db=A.Data and A.Data.db
    local entity=db and (point.entityKind=="npc" and db.Npc or point.entityKind=="object" and db.Object)
    local source=point.entityName or entity and point.entityId and entity.Get(point.entityId,"name")
    local kind,id=step.targetKind or point.targetKind,step.targetId or point.targetId
    local item=point.targetName or kind=="item" and db and db.Item and id and db.Item.Get(id,"name")
    if kind=="item" and A.QuestItemZhCN then item=A.QuestItemZhCN(id,item) end
    if not item and goal.type=="item" then item=title:gsub("^收集%s*","") end
    if point.useItem then title=point.travelHint
    elseif item then
        if point.sourceKind=="vendor" then title="购买 "..item
        elseif source and source~=item then
            title="从"..source.."收集"..item
        else title="收集 "..item end
    elseif source and (kind=="npc" or goal.type=="monster") then title="击杀 "..source end
    local need,have=goal.numRequired,goal.numFulfilled or 0
    if not point.useItem and type(need)=="number" and need>0 then title=string.format("%s，还差 %d",title,math.max(0,need-have)) end
    notice.key,notice.action,notice.title=bestKey,best.action,title
    notice.heading:SetText("顺便完成");notice.body:SetMaxLines(2)
    notice.body:SetText(title)
    UI.PanelIcon(notice.icon,point.useItem and "interact" or UI.ObjectiveIcon(goal) or UI.ObjectiveIcon(step) or "target",palette.gold)
    showNearby(notice,best.distance)
end

local function stepIcon(step)
    local task=step.action or step
    local quest=(A.state.quests or {})[task.questId]
    local icon=UI.QuestIcon(task.kind,task,quest and quest.objectives)
    return icon=="compass" and "location" or icon
end

function UI:RenderJourney(journey,dynamic)
    local T=self.tracker
    if not dynamic then
        local name
        if journey and journey.goal then
            local place,target,area=destination(journey.goal,true)
            name=area and area~=T.area:GetText() and place or target
        end
        T.journeyDestination:SetText(name and ("前往 "..name) or "")
    end
    T.journeyTime=journey and clockText(journey.seconds) or ""
    if journey and journey.distance and journey.distance>0 then
        local meters=A.settings.distanceUnits=="meters"
        local distance=journey.distance*(meters and 0.9144 or 1)
        T.journeyTime=T.journeyTime.." · 步行 "..(distance>=1000 and string.format("%.1f",distance/1000)..(meters and "公里" or "k码") or string.format("%.0f",distance)..(meters and "米" or "码"))
    end
    for i,step in ipairs(journey and journey.steps or {}) do
        local row=T.journeyRows[i]
        if not row then
            row=CreateFrame("Frame",nil,T.journey)
            row.mark=row:CreateTexture(nil,"ARTWORK")
            self:BindBarColor(function(base) self:FadeMark(row.mark,base) end)
            row.mark:SetShown(i==1)
            row.number=text(row,"guideLabel",palette.muted);row.number:SetJustifyH("RIGHT")
            row.icon=row:CreateTexture(nil,"ARTWORK")
            row.title=text(row,"guideLabel",palette.white)
            row.time=text(row,"guideLabel",palette.white);row.time:SetJustifyH("RIGHT")
            row.detail=text(row,"guideNote",palette.muted)
            T.journeyRows[i]=row
        end
        if not dynamic then
            row.number:SetText(i)
            local icon=stepIcon(step)
            setHUDIcon(row.icon,icon)
            row.title:SetText(placeText(step.title,step.place));row.title:SetTextColor(unpack(i==1 and palette.white or palette.muted))
            row.detail:SetText(step.detail or "")
            row:SetShown(i==1 or not T.journeyClosed and not step.task)
        end
        row.time:SetText(step.task and "" or clockText(step.seconds))
    end
    for i=#(journey and journey.steps or {})+1,#T.journeyRows do T.journeyRows[i]:Hide() end
    T.journeySummary:SetText((T.journeyTime or "")..(T.journeyClosed and "  +" or "  -"))
end

local function trackerMoved(T,position)
    local map,x,y=position and position.map,position and position.x,position and position.y
    local moved=map~=T.lastMap or x~=T.lastX or y~=T.lastY
    T.lastMap,T.lastX,T.lastY=map,x,y
    return moved
end

local function navigationStep(action)
    if action and action.kind=="manual" then return A.Navigation.manual or action end
    if action and action.kind=="flight" then return A.Transport and A.Transport.flight or action end
    if action and action.kind=="hearthCast" then return A.Hearth and (A.Hearth.cast or A.Hearth.pending) or action end
    return action
end

function UI:UpdateTrackerXP(state)
    local T=self.tracker
    if not T or not T.progressText then return end
    local capped=(state.level or 0)>=60
    T.progressRatio=capped and 1 or (state.maxXP or 0)>0 and type(state.xp)=="number"
        and math.max(0,math.min(1,state.xp/state.maxXP)) or nil
    if capped and (T.run or T.outdoor) then T.progressRatio=nil end
    if T.foldedHeader then
        T.headerLine:SetWidth(math.max(1,T.divider:GetWidth()*(T.progressRatio or 0)))
        T.headerLine:SetShown((T.progressRatio or 0)>0)
    end
    T.progressText:SetText(capped and "满级" or T.progressRatio and ("%.0f%%"):format(T.progressRatio*100) or "")
    if T.progress:GetWidth()>0 then
        T.progressFill:SetWidth(math.max(1,T.progress:GetWidth()*(T.progressRatio or 0)))
        T.progressFill:SetShown((T.progressRatio or 0)>0)
    end
end

function UI:UpdateTrackerDynamic()
    local T=self.tracker
    if not T or not T.model then return end
    if T.model.dungeonName then self:UpdateNearby();return end
    local state=A.state
    local action=A.Navigation:Current()
    if navigationStep(action)~=T.lastStep then self:RenderTracker();return end
    if action and action.kind=="tram" then return end
    if not trackerMoved(T,state.position) then
        if T.cavernRoster or A.WorldInteract then self:UpdateNearby(T.model.along) end
        if T.model.journey and action and (action.kind=="flight" or action.kind=="hearthCast") then
            T.model.journey=self.TrackerJourney(state,action)
            self:RenderJourney(T.model.journey,true)
        end
        return
    end
    local journey=not A.char.paused and not A.error and self.TrackerJourney(state,action)
    local goal=journey and journey.goal or action
    local along=alongTasks(state,trackerPlan(state),goal,A.char.paused,T.model.deliveryGroups)
    local previous=T.model.along or {}
    for id,side in pairs(along) do
        if not previous[id] or previous[id].action~=side.action then self:RenderTracker(along);return end
    end
    for id in pairs(previous) do if not along[id] then self:RenderTracker(along);return end end
    T.model.along=along
    self:UpdateNearby(along)
    local old=T.model.journey
    local layout=(journey~=nil)~=(old~=nil) or #(journey and journey.steps or {})~=#(old and old.steps or {})
    for _,row in ipairs(T.rows) do
        local side=along[row.questId or row.serviceStop and ("taxi:"..row.serviceStop.taxiId)]
        if row.along and side and row:IsShown() and row.progress:IsShown() then
            local height=row.progress:GetStringHeight()
            row.distance=side.distance
            if row.briefPickup and row.right and row.right:IsShown() then
                row.right:SetText(nearbyDistance(side.distance))
                layout=layout or row.right:GetStringWidth()>row.right:GetWidth()
            else
                row.progress:SetText(row.progressBase.." · "..nearbyDistance(side.distance))
                layout=layout or height~=row.progress:GetStringHeight()
            end
        end
    end
    for i,step in ipairs(journey and journey.steps or {}) do
        local before=old and old.steps[i]
        if not before or before.title~=step.title or before.detail~=step.detail or before.place~=step.place then layout=true end
    end
    T.model.journey=journey
    self:RenderJourney(journey,not layout)
    if layout then self:LayoutTracker() end
end

function UI:RenderTracker(along)
    local T=self.tracker
    if not T then return end
    self:RefreshBarColors()
    local state=A.state or {}
    local plan=trackerPlan(state)
    local action=A.Navigation:Current()
    if action and action.kind=="tram" then plan={} end
    local model=self:DungeonTrackerModel(state,action) or UI.TrackerModel(state,plan,action,A.char.paused,along)
    T.outdoor=(state.level or 0)>=60 and not state.inInstance and A.Endgame~=nil
    T.showGear=T.outdoor and plan.complete and not (action or A.char.paused or A.error or state.dead or
        state.taskBatch or state.regionTarget or state.locked or state.gearTarget or state.attunement or state.serviceStop)
    if T.showGear then
        local width=A.settings.trackerWidth or 0
        model.title,model.instruction,model.spec=A.Endgame.Profile(state,width>0 and width<340*self:FontScale())
    end
    trackerMoved(T,state.position)
    T.model,T.action,T.lastStep=model,action,navigationStep(action)
    self:UpdateNearby(model.along)
    local spells=not model.dungeonName and state.trainableSpells or {}
    local links={}
    if #spells>0 and A.char.classReminderLevel~=state.level then
        T.career.heading:SetText(self:Icon("class",12).." "..state.level.."级 · 可学技能")
        for i=1,math.min(2,#spells) do links[i]=spells[i].link end
    end
    T.career.text:SetText(#links>0 and table.concat(links,"、")..(#spells>2 and (" 等"..#spells.."项") or "") or "")
    local training=state.serviceStop and state.serviceStop.kind=="train"
    T.career.train:SetShown(#spells>0)
    T.career.train.text:SetText(training and "已安排" or "去训练")
    T.career.train:SetEnabled(not training and not state.inInstance and not state.dead and not state.onTaxi)
    local dungeons=not model.dungeonName and self.DungeonReminders(state,plan) or {}
    local suggested=dungeons[1]
    T.dungeons.candidate=suggested
    local batch=A.char.taskBatch
    local dungeon=batch and A.DungeonCatalog and A.DungeonCatalog.entries[batch.id]
    T.dungeons.heading:SetText(batch and ("副本行程"..(dungeon and " · "..dungeon.title or "")) or
        state.regionTarget and ("本区副本任务 · "..#dungeons.." 项  >") or ("副本建议 · "..#dungeons.."处  >"))
    T.dungeons.text:SetText(batch and "返回正常练级  >" or suggested and suggested.row and self.RegionDungeonText(suggested) or suggested and
        (self:Icon("entry",16).." "..suggested.title.." · "..dungeonRewardSummary(suggested)..
        (suggested.recommendation and " · "..suggested.recommendation or "")) or "")
    local bag=A.settings.rewardAdvice~=false and A.Gear and A.Gear.BagUpgrade(state,A.char.ignoredGear) or nil
    T.gear.advice=bag
    local gearName=bag and (bag.item.link or bag.item.name or ""):gsub("^|cff1eff00","|cff5be584")
    local advice=bag and A.Gear.UpgradeText(bag) or ""
    local score,verdict=advice:match("^(.*) · (建议换装)$")
    T.gear.text:SetText(bag and (gearName.."  "..advice) or "")
    T.gear.summary:SetText(score and (gearName.."  |cff"..UI.hex.muted..score.."|r") or "")
    T.gear.verdict:SetText(verdict or "")
    local rewardLines=A.QuestAssist and A.QuestAssist.rewardLines or {}
    T.reward.advice=not rewardLines[1] and model.reward or nil
    T.reward.details=rewardLines[1] and table.concat(rewardLines,"\n") or nil
    local dialogQuest=A.QuestAssist and (state.quests or {})[A.QuestAssist.rewardQuest]
    if T.reward.details and dialogQuest and dialogQuest.title then T.reward.details=dialogQuest.title.."\n"..T.reward.details end
    local reward=model.reward and model.reward.item
    local upgrade=reward and A.Gear.IsImprovement(model.reward.upgrade)
    T.reward.icon:SetShown(not rewardLines[1] and upgrade and model.kind=="turnin" or false)
    local prefix=model.kind=="accept" and "奖励：" or upgrade and "" or "选择 "
    T.reward.text:SetText(rewardLines[1] or reward and (prefix..(reward.link or reward.name)..
        (" |cff"..(upgrade and UI.hex.green or UI.hex.muted)..A.Gear.UpgradeText(model.reward).."|r")) or "")
    action=model.action
    T.questTitle.questId=model.questId
    T.questTitle.activeObjective=action and action.objectiveIndex
    T.questTitle.candidate,T.questTitle.revision=model.choice,plan.revision
    T.questTitle.deferred=model.questId and ((state.skipped or {})[model.questId] or (state.chainDeferred or {})[model.questId])
    local guide=model.action and not model.dungeonName and not A.char.paused and not A.error
    T.guide=guide
    local current=(state.quests or {})[model.questId]
    local batchPlan,exit=plan.taskBatch,plan.fallback
    local exitStep=batchPlan and batchPlan.exitReason and exit and exit.questId==model.questId and exit.kind==model.kind and
        not (A.char.paused or A.error or plan.maintenance or plan.serviceStop or batchPlan.waiting or A.Navigation.manual)
    local count=0;for _ in pairs(state.quests or {}) do count=count+1 end
    T.experience:SetText(A.char.paused and "已暂停" or model.dungeonName and (#model.rows.." 项") or "已接 "..count.." 项")
    local sequence=guide and routeSequence(state)
    if sequence and sequence.actions and sequence.actions[sequence.index]==T.action and #sequence.actions>1 then
        T.experience:SetText(("步骤 %d / %d"):format(sequence.index,#sequence.actions))
    end
    local position=state.position
    local map=guide and position and position.map and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(position.map)
    T.chapter:SetText(dungeon and dungeon.title or map and map.name and (state.gearTarget and "当前 · " or "")..map.name or "练级行程")
    local stats=A.settings.levelingStats and A.LevelingTracker
    local rate=guide and stats and (stats.sessionSeconds or 0)>0 and (stats.sessionXP or 0)>0 and
        stats.sessionXP*3600/stats.sessionSeconds
    local remaining=(state.maxXP or 0)-(state.xp or 0)
    T.run=A.DungeonRuns and A.DungeonRuns.active
    local profile=T.outdoor and not T.showGear and A.Endgame.Profile(state)
    T.pace:SetText(T.run and A.DungeonRuns:Footer() or profile or not T.outdoor and rate and (formatRate(rate).." 经验/小时"..(remaining>0 and (" · 约 %d 分钟升级"):format(math.ceil(remaining*60/rate)) or "")) or "")
    local hasActiveStep=not model.dungeonName and (model.questId~=nil or (model.title or "")~="")
    T.currentMark:SetShown(hasActiveStep)
    local currentIcon=T.showGear and "gear" or model.dungeonName and not model.questId and "entry" or UI.QuestIcon(model.kind,action,model.objectives)
    self.title:SetText(questTitle(model.questId,model.title))
    T.focusGoal=guide and model.kind=="objective" and model.questId and not model.journey and model.objectives and #model.objectives>0
    self.title:SetTextColor(unpack(T.focusGoal and palette.gold or hud.primary))
    T.focusLabel:SetTextColor(unpack(palette.gold))
    local place,name,area
    if model.kind and not A.error then place,name,area=destination(action,true) end
    if exitStep and model.kind=="dungeonEnter" and action.siteName then
        name=placeLabel((action.position or {}).label or (action.siteName.."入口"))
    end
    if state.gearTarget and model.kind=="dungeonEnter" and action.siteName then
        name,area=action.siteName,nil
    end
    name=model.dungeonName or name
    T.location:SetText(T.showGear and "满级装备" or name or "当前行程");T.hasPlace=name~=nil
    setHUDIcon(T.actionIcon,currentIcon)
    UI.PanelIcon(T.placeIcon,model.dungeonName and "entry" or "location",model.dungeonName and palette.purple or palette.blue)
    T.area:SetText(model.levelRange or area or "")
    T.openLocation,T.openArea,T.openCount=T.location:GetText(),T.area:GetText(),T.experience:GetText()
    local zone=GetRealZoneText and GetRealZoneText() or map and map.name or area
    local sub=GetSubZoneText and GetSubZoneText()
    T.foldedLocation=model.dungeonName or sub and sub~="" and sub or zone or T.openLocation
    T.foldedArea=zone~=T.foldedLocation and zone or ""
    T.foldedCount=A.char.paused and "已暂停" or ("已接 %d 项"):format(count)
    local nextStep,nextId,nextTitle=model.nextStep,model.nextId,model.nextTitle
    local region=state.regionTarget
    local goal=plan.fallback
    local outside=region and goal and goal.questId and goal.position and goal.position.map~=region.map
    local label=outside and (plan.preparingQuest and "跨区前置" or goal.kind=="turnin" and "跨区交付" or "跨区任务") or "区域规划"
    local focusLabel=state.attunement and "开门指引" or region and (label.." · "..region.title) or plan.taskBatch and plan.preparingQuest and "副本前置" or "当前追踪"
    local prerequisite=self.DungeonPrerequisite(model.questId,state)
    if prerequisite and not A.char.paused then
        focusLabel=region and not A.Navigation.manual and (focusLabel.."\n"..prerequisite) or prerequisite
    elseif A.Navigation.manual then focusLabel="当前追踪" end
    if plan.setSection and not A.Navigation.manual then focusLabel=plan.setSection
    elseif T.showGear then focusLabel="60 级 · "..(model.spec or "角色属性")
    elseif state.gearTarget and not model.dungeonName then focusLabel=plan.attunement and "装备前置" or "装备获取" end
    T.focusLabel:SetText(focusLabel)
    local statusTag=model.questId and (model.kind=="objective" and current and not current.ready and "进行中" or self.QuestStatus(state,model.questId,plan))
        or (model.kind=="flight" and "交通中") or ""
    T.primaryLabel:SetText(statusTag)
    local pillText=model.kind=="turnin" and palette.green or model.kind=="accept" and palette.gold or palette.blue
    T.primaryLabel:SetTextColor(unpack(statusTag=="进行中" and hud.active or pillText))
    T.primaryPill:SetTint(statusTag=="进行中" and hud.activeFill or pillText)
    local nextRow=T.thenButton
    nextRow.site=nil
    local nextQuest=(state.quests or {})[nextId]
    local taskStep=nextStep and (nextStep.kind=="accept" or nextStep.kind=="objective" or nextStep.kind=="turnin")
    local sameQuest=taskStep and nextId==model.questId
    local tone=not taskStep and "white" or nextQuest and (nextQuest.ready and "green" or "white") or "gold"
    nextRow.questId,nextRow.candidate,nextRow.revision=nextId,model.nextChoice,plan.revision
    nextRow.mapAction=taskStep and nextStep or nil
    if A.Navigation.SetUpcomingQuest then A.Navigation:SetUpcomingQuest(nextRow.mapAction) end
    nextRow.pickupAction=taskStep and nextStep.kind=="accept" and nextStep or nil
    nextRow.turnInAction=model.nextOnArrival and nextStep or nil
    nextRow.status=taskStep and nextId and self.QuestStatus(state,nextId,plan)
    local following,title,instruction="","",""
    if nextStep then
        title=taskStep and nextId and questTitle(nextId,nextQuest and nextQuest.title or nextTitle or nextStep.title or ("任务 #"..nextId),model.nextChoice)
            or self.ActionText(nextStep,A.settings)
        local verb=({accept="接取",objective="前往",turnin="交付"})[nextStep.kind] or "前往"
        if nextStep.kind=="turnin" and not (nextQuest and nextQuest.ready) then verb="完成后交付" end
        local target=destination(nextStep,true)
        local phase=nextStep.kind=="accept" and model.batchPhases[nextId]
        if phase then verb=phase=="inside" and "副本内接取" or "入本前接取" end
        instruction=target and (verb.." · "..target) or (nextStep.kind=="turnin" or phase) and verb or ""
        local point=taskStep and A.Navigation.Target and A.Navigation.Target(nextStep)
        local location=mapLocation(point)
        if location then
            local npc=point.entityName or point.siteName
            if npc and not sameQuest and nextStep.kind=="objective" and not point.spawnArea and
                not model.nextOnArrival and not model.dungeonName and position and point.map==position.map and not point.travelHint then
                nextRow.site=("%s · %.1f，%.1f"):format(npc,100*point.x,100*point.y)
            end
            instruction=npc and (verb.." · "..npc) or verb
        end
        following=(model.nextOnArrival or "接下来")..(nextRow.status and (" · |cff"..self.hex[tone]..nextRow.status.."|r") or "")
        if sameQuest then
            following="接下来"
            if nextStep.kind=="objective" then
                local site=nextStep.position and (nextStep.position.siteName or nextStep.position.entityName)
                title=nextStep.text or site and ("前往"..site) or "完成任务目标"
                if site and instruction==("前往 · "..site) and title:find(site,1,true) then instruction="" end
                local instance=A.Dungeon and A.Dungeon.TaskInstance and A.Dungeon.TaskInstance(nextStep.position,state,A.Data,nextStep.areaId)
                instruction=instance and ("副本 · "..placeLabel(instance.title)) or instruction
                if model.kind=="accept" then following="接取后" end
            else title=instruction;instruction="" end
        end
        if location then instruction=location..(instruction~="" and ("\n"..instruction) or "") end
    end
    T.thenText:SetText(following)
    nextRow.heading,nextRow.instruction=following,instruction
    nextRow.title:SetText(title);nextRow.title:SetTextColor(unpack(taskStep and nextId and not sameQuest and palette.quest or palette[tone]))
    local nextIcon=UI.QuestIcon(nextStep and nextStep.kind,nextStep,nextQuest and nextQuest.objectives)
    setHUDIcon(nextRow.icon,nextIcon);nextRow.progress:SetText(instruction)
    nextRow.detail=(nextRow.status or "").."\n"..instruction
    renderObjectives(nextRow,nextRow.objectiveFrame,nextRow.objectives,taskStep and not sameQuest and nextQuest and not nextQuest.ready and nextQuest.objectives or {})
    local visit=not model.dungeonName and plan.regionPlan
    local region=visit and (visit.destination or visit.current)
    local rows=T.region.rows
    local handins=visit and visit.handins or {}
    local ready=true
    for _,c in ipairs(handins) do ready=ready and (state.quests[c.questId] or {}).ready and not c.itemShortage end
    rows[1].label:SetText(ready and "先交付" or "做完再交")
    rows[1].label:SetTextColor(unpack(palette[ready and "green" or "gold"]))
    rows[1].value:SetText(handins[1] and ((#handins>1 and #handins.."项 · " or "")..handins[1].title) or "")

    local nextRegion=visit and visit.destination
    rows[2].label:SetText("下一站")
    if nextRegion then
        local pickup=nextRegion.pickups[1]
        local task=pickup or nextRegion.choices[1]
        rows[2].value:SetText(nextRegion.title..(task and ((pickup and " · 接 " or " · 做 ")..task.title) or ""))
    else rows[2].value:SetText("") end

    local revisit=visit and visit.revisit or {}
    rows[3].label:SetText("回访")
    local first=revisit[1]
    rows[3].value:SetText(first and (first.level.."级"..(#revisit>1 and ("起 · "..#revisit.."项任务") or (" · "..first.choice.title))) or "")
    T.region.region=(#handins>0 or nextRegion or first) and region or nil

    local instruction=model.instruction
    local contact=(model.kind=="accept" or model.kind=="turnin") and action.position
    local contactHint=contact and not A.char.paused and not A.error and contact.travelHint
    if model.kind=="accept" then
        for _,stage in ipairs(model.choice and model.choice.stages or {}) do
            local instance=stage.kind=="objective" and A.Dungeon and A.Dungeon.TaskInstance and
                A.Dungeon.TaskInstance(stage.position,state,A.Data,stage.areaId)
            if instance then instruction=(state.taskBatch and "副本任务 · " or "先接备用 · ")..instance.title;break end
        end
    end
    local hasProgress=model.kind=="objective" and #model.objectives>0 and not A.char.paused and not A.error and
        not (action.position and action.position.sourceKind=="vendor")
    if hasProgress then instruction=action.position and action.position.travelHint end
    local lines={contactHint or model.deliverySummary or instruction}
    if model.deliverySummary and instruction and model.kind~="turnin" and instruction~=lines[1] then lines[#lines+1]=instruction end
    if model.destination and model.kind~="objective" and not model.deliverySummary and
        not (lines[1] and lines[1]:find(model.destination,1,true)) then lines[#lines+1]=model.destination end
    local location=(model.kind=="turnin" or contact and contact.sourceKind=="escortStart") and mapLocation(contact)
    local footer=location and (location..(model.metrics and ("\n"..model.metrics) or "")) or model.metrics
    if T.focusGoal and footer then footer=footer:gsub("^经验 (%d+) · 路程 ","%1 经验 · ") end
    T.footer:SetText(guide and model.journey and not location and footer and ("当前任务 · "..footer) or footer or "");T.footer:SetMaxLines(location and 0 or 1);T.questTitle.metrics=footer
    if #lines==0 and model.hint and not A.char.paused and state.locked~=model.questId then lines[#lines+1]=model.hint end
    if plan.selectionBlocked then lines[#lines+1]=plan.selectionBlocked end
    if plan.gearTargetBlocked then lines[#lines+1]=plan.gearTargetBlocked end
    if plan.supplyIssue then lines[#lines+1]=plan.supplyIssue end
    if action and action.kind=="service" then
        local function items(map,label)
            local ids={};for id in pairs(map or {}) do ids[#ids+1]=id end;table.sort(ids)
            for _,id in ipairs(ids) do
                local item=state.itemMetadata and state.itemMetadata[id]
                lines[#lines+1]=label..(item and item.name or ("#"..id)).." ×"..map[id]
            end
        end
        local goal=action.serviceGoal or {}
        items(goal.items,"需携带：");items(action.consumeItems,"整理／出售：");items(goal.capacityItems,"预留容量：")
        if goal.freeSlots and goal.freeSlots>0 then lines[#lines+1]="通用空格至少 "..goal.freeSlots.." 格" end
        if A.Merchant then for _,line in ipairs(A.Merchant.Lines(action,state)) do lines[#lines+1]=line end end
    end
    local guidance=table.concat(lines,"\n")
    if hasProgress then
        -- Counts are rendered separately. Keep the action needed to advance them.
        guidance=instruction or model.deliverySummary or model.hint or ""
        if instruction and model.deliverySummary and instruction~=model.deliverySummary then
            guidance=instruction.."\n"..model.deliverySummary
        end
    end
    if model.unlock then guidance=A.TaskGuide.UnlockText(model.unlock)..(guidance~="" and (" · "..guidance) or "") end
    if model.dungeonName then
        guidance=model.instruction or ""
        if model.feedback then guidance=model.feedback..(guidance~="" and ("\n"..guidance) or "") end
    end
    local exitPrompt
    if exitStep then
        if exit.kind=="turnin" and current and current.ready then
            exitPrompt=contactHint or model.destination and ("找"..model.destination.."交任务。")
        elseif exit.kind=="dungeonEnter" and exit.siteName then
            exitPrompt="回"..exit.siteName.."，"..(batchPlan.exitObjective or "完成剩余目标。")
        end
        if exitPrompt then
            guidance=exitPrompt
            lines[#lines+1]=batchPlan.exitReason
        end
    end
    local reminder=model.bindingReminder
    local camp=A.CombatXP and A.CombatXP.hint
    camp=not A.char.paused and not model.dungeonName and camp or ""
    local lead,gain=camp:match("^(.-)，本段预计多获 (%d+) 经验。$")
    if lead then
        T.camp.text:SetText(lead)
        T.camp.bonus:SetText("预计 +"..gain.." 经验")
    else
        local label,value=camp:match("^(.-) · (.+)$")
        T.camp.text:SetText(label or camp)
        T.camp.bonus:SetText(value and value:gsub("多获 %+(%d+) XP"," +%1 经验") or "")
    end
    if reminder then guidance=reminder..(guidance~="" and ("\n"..guidance) or "") end
    local grind=A.CombatXP and A.CombatXP.grindHint
    if grind and not A.char.paused and not model.dungeonName then guidance=guidance..(guidance~="" and "\n" or "")..grind end
    if plan.setTip and not (A.char.paused or A.Navigation.manual or state.dead or A.error) and
        not guidance:find(plan.setTip,1,true) then
        guidance=guidance..(guidance~="" and "\n" or "")..plan.setTip
    end
    self.body:SetMaxLines((plan.setTip or T.showGear or state.gearTarget or reminder or grind or model.dungeonStep or model.runRoute or hasProgress and instruction) and 0 or 2)
    T.guidance,T.exitPrompt=guidance,exitPrompt~=nil
    self.body:SetText(guidance)
    self.body:SetTextColor(unpack((model.feedback or model.kind=="turnin") and palette.green or guide and model.deliverySummary and guidance==model.deliverySummary and hud.note or not exitPrompt and guide and palette.muted or palette.white))
    T.questTitle.detail=model.dungeonName and "点击查看副本任务详情" or (place and (place.."\n") or "")..table.concat(lines,"\n")
    renderObjectives(T.questTitle,T.objectiveFrame,T.objectives,
        (model.kind=="objective" or current and not current.ready) and model.objectives or {})
    self:UpdateTrackerXP(state)
    self:RenderJourney(model.journey)
    local rows={}
    for _,item in ipairs(model.rows) do
        if not item.otherAccepted or T.otherOpen then rows[#rows+1]=item end
    end
    local groups={}
    for _,item in ipairs(rows) do
        if item.group then groups[item.group]=(groups[item.group] or 0)+1 end
    end
    T.displayRows=rows
    for i,item in ipairs(rows) do
        local row=self:TrackerRow(i)
        local isCurrent=item.questId and item.questId==model.questId
        local title=questTitle(item.questId,item.title,item.candidate)
        row.questHeadline=title
        local group=item.group
        local groupColor=palette[dungeonGroupTones[group]]
        local tone=item.kind=="turnin" and "green" or item.kind=="accept" and "gold" or group and "purple" or "white"
        local color=(item.deferred or item.candidate and item.candidate.lowValue) and palette.muted or item.questId and palette.quest or palette[tone]
        row.title:SetText(group and (title..(group=="focus" and "  |cff"..self.hex[tone]..item.status.."|r" or "")) or title)
        if group=="objective" and color~=palette.muted then row.title:SetTextColor(unpack(hud.dungeonTitle))
        elseif group and color~=palette.muted then row.title:SetTextColor(UI.DungeonQuestColor(item.questLevel))
        else row.title:SetTextColor(unpack(color)) end
        if group and item.number==1 then
            if not row.section then
                row.section=text(row,"guideNote",palette.muted)
                row.section:SetPoint("TOPLEFT")
            end
            local section=item.runOrder and "本内任务顺序" or ({focus="当前追踪",objective="进行中",turnin="本内可交",accept="本内待接",outside="出本后处理",outsideAccept="需在本外接取",beforePortal="入口洞穴待完成",unknown="地点待确认",related="其他关联任务"})[group]
            row.section:SetText(section..(not item.runOrder and group~="focus" and (" · "..groups[group]) or ""))
            row.section:SetTextColor(unpack(groupColor or (group=="focus" and palette.gold or palette[tone])))
            row.section:Show()
        elseif row.section then
            row.section:Hide()
        end
        if group=="focus" then
            if not row.focusMark then
                row.focusMark=focusMark(row)
            end
            if not row.focusBg then
                row.focusBg=CreateFrame("Frame",nil,row)
                self:HUDFocus(row.focusBg)
            end
            row.focusMark:Show();row.focusBg:Show()
        else
            if row.focusMark then row.focusMark:Hide() end
            if row.focusBg then row.focusBg:Hide() end
        end
        if group then
            if not row.groupCard then
                row.groupCard=CreateFrame("Frame",nil,row)
                row.groupCard:SetFrameLevel(math.max(0,row:GetFrameLevel()-1))
                row.groupAccent=row.groupCard:CreateTexture(nil,"ARTWORK")
                row.groupAccent:SetPoint("TOPLEFT",0,-spacing.controlRadius)
                row.track=CreateFrame("Button",nil,row)
                row.track:SetScript("OnClick",function()
                    local roster=T.instanceRoster
                    if roster and roster.dungeon and A.Dungeon.ContinueTask then
                        local ok,why=A.Dungeon:ContinueTask(roster.dungeon,row.questId,true)
                        if not ok and why then A:Message(why) end
                    end
                end)
                row.track:SetScript("OnEnter",function()
                    GameTooltip:SetOwner(row.track,"ANCHOR_RIGHT");GameTooltip:SetText("点击切换追踪");GameTooltip:Show()
                end)
                row.track:SetScript("OnLeave",function() GameTooltip:Hide() end)
                row.trackHint=text(row,"guideNote",palette.muted);row.trackHint:SetText("点进度切换追踪")
                row.trackHint:SetPoint("TOPRIGHT");row.trackHint:SetJustifyH("RIGHT")
                row.badge=self:StatusPill(row,"trackerTransparency")
                row.badgeLabel=text(row.badge,"guideNote",palette.blue);row.badgeLabel:SetPoint("CENTER")
            end
            row.groupCard:SetShown(group~="focus")
            row.groupAccent:SetShown(group=="related" and groupColor~=nil)
            if groupColor then
                self:FadeMark(row.groupAccent,groupColor,0.8)
            end
            local switchable=group=="objective" and T.instanceRoster and T.instanceRoster.dungeon and A.Dungeon.ContinueTask~=nil
            row.track:SetShown(switchable==true)
            row.trackHint:SetShown(switchable==true and item.number==1)
            local ready=item.kind=="turnin"
            row.badge:SetShown(ready or group=="focus" or group=="accept")
            if row.badge:IsShown() then
                local accept=group=="accept"
                local tint=ready and palette.green or accept and palette.gold or palette.blue
                row.badgeLabel:SetText(ready and "待交付" or accept and "本内" or item.status)
                row.badgeLabel:SetTextColor(unpack(item.status=="进行中" and hud.active or tint))
                row.badge:SetTint(item.status=="进行中" and hud.activeFill or tint)
            end
            row.title:SetText(title)
        elseif row.groupCard then row.groupCard:Hide();row.badge:Hide();row.track:Hide();row.trackHint:Hide() end
        row.status=item.deferred and ((item.accepted and "已接" or "未接")..(item.deferred=="ignored" and "·忽略" or "·暂缓")) or item.status
        local progress=item.delivery or item.progress
        row.briefPickup=nil
        if item.along and not item.serviceStop then
            local verb=({accept="顺路接取",turnin="顺路交付",objective="顺路完成"})[item.kind]
            if item.shared then
                local objective=state.quests[item.questId].objectives[item.sharedObjective]
                progress="同一目标"..(objective.numRequired and objective.numRequired>0 and
                    string.format(" · %d/%d",objective.numFulfilled or 0,objective.numRequired) or "")
            elseif item.kind=="objective" then progress=item.candidate and item.candidate.itemShortage and item.sideAction.text or item.progress
            else
                local _,name=destination(item.sideAction,true)
                progress=verb.." · "..(name or item.progress)
                if item.kind=="accept" and item.candidate and item.candidate.revisitLevel then
                    progress=progress.." · "..item.candidate.revisitLevel.."级再做"
                elseif item.kind=="accept" and item.alongDistance and not model.dungeonName and item.sideAction and
                    item.sideAction.position and item.sideAction.position.entityKind~="object" then
                    row.briefPickup=name
                end
            end
        end
        row.distance=item.alongDistance
        row.progressBase=progress
        if item.alongDistance then progress=progress.." · "..nearbyDistance(item.alongDistance) end
        row.progress:SetText(progress)
        local starter=item.kind=="accept" and item.dungeonAction and item.dungeonAction.pickupItem
        row.progress:SetTextColor(unpack(palette[UI.StarterTone(starter)] or (item.kind=="turnin" and palette.green or palette.muted)))
        row.metrics=item.metrics
        row.candidate,row.revision,row.questId=item.candidate,plan.revision,item.questId
        row.deferred,row.dungeonId,row.serviceStop=item.deferred,item.dungeonId,item.serviceStop
        row.atStop,row.along=item.atStop,item.along
        row.repeatItem=group=="related" and item.related=="可重复" and item.dungeonAction and item.dungeonAction.pickupItem or nil
        row.dungeonAction=item.dungeonAction
        row.turnInAction=item.turnInAction
        row.pickupAction=item.kind=="accept" and (item.dungeonAction or item.along and item.sideAction) or nil
        row:SetParent(item.atStop and T.currentChild or item.along and T.alongChild or item.otherAccepted and T.otherChild or T.queueChild)
        local native=(state.quests or {})[item.questId]
        local objectives=item.objectives or item.accepted and item.kind~="turnin" and not item.deferred and
            not (item.candidate and (item.candidate.lowValue or item.candidate.entryBlocked)) and native and native.objectives or {}
        if item.sharedObjective then objectives={objectives[item.sharedObjective]} end
        local step=item.sideAction or item.dungeonAction or item.candidate and item.candidate.executionAction
        local icon=item.serviceStop and "flight" or item.dungeonId and not item.questId and "entry" or UI.QuestIcon(item.kind,step,objectives)
        setHUDIcon(row.icon,icon,color==palette.muted)
        renderObjectives(row,row.objectiveFrame,row.objectives,objectives,item.sharedObjective,nil,group~=nil)
        local first=row.objectives[1]
        row.mergedGoal=group=="focus" and #objectives==1 and first.known and first.text:GetText()==item.title
        if row.mergedGoal then row.badge:Hide() end
        -- A pooled row can alternate between a title with a count and a separate objective.
        if first then
            local size=(row.mergedGoal and row.title or first.text).fontEntry.size
            local entry=first.count.fontEntry
            if entry.size~=size then entry.size=size;self:StyleFont(entry) end
        end
        if #objectives>0 and not item.objectives and not item.delivery and not (item.candidate and item.candidate.itemShortage) then row.progress:SetText("") end
        row.detail=table.concat({row.status,item.groupTitle or "",item.delivery or item.progress},"\n")
        if isCurrent then T.questTitle.candidate=item.candidate;T.questTitle.revision=plan.revision end
        row:SetEnabled(true);row:Show()
    end
    for i=#rows+1,#T.rows do T.rows[i]:Hide() end
    self:LayoutTracker()
end

-- Measure both columns before replacing the full instruction. On resize,
-- restore the same action text, coordinates and objective controls.
local function layoutBriefRow(T,row,y,width,scale,gap)
    if row.right then row.right:Hide() end
    local upcoming=row==T.thenButton
    local goal=row.objectives[1]
    local brief=upcoming and row.site and goal and goal:IsShown() and goal.known and
        not goal.purchase and goal.ratio<1 and not (row.objectives[2] and row.objectives[2]:IsShown())
    if upcoming then
        row.place:Hide()
        row.progress:SetTextColor(unpack(palette.muted))
        row.progress:SetText(row.instruction or "")
        T.thenText:SetText(row.heading)
    elseif row.briefPickup then
        row.progress:SetText(row.progressBase.." · "..nearbyDistance(row.distance))
    end
    if not (brief or row.briefPickup) then return end
    if not row.right then
        row.right=text(row,"guideLabel",palette.muted)
        row.right:SetJustifyH("RIGHT")
    end
    local right=row.right
    right:SetText(brief and goal.count:GetText() or nearbyDistance(row.distance))
    right:SetTextColor(unpack(brief and hud.primary or palette.muted))
    right:SetWidth(0)
    local reserve=math.max(62*scale,math.ceil(right:GetStringWidth())+2)
    local available=width-4*scale
    row.title:SetWidth(0)
    local fits=row.title:GetStringWidth()+reserve+gap<=available
    local subWidth=available
    if brief then
        row.place:SetText(row.site);row.place:SetWidth(0)
        local w=math.ceil(row.place:GetStringWidth())+2
        row.place:SetWidth(w);subWidth=subWidth-gap-w
        row.progress:SetText(goal.text:GetText());row.progress:SetWidth(0)
        fits=fits and row.progress:GetStringWidth()<=subWidth
        if not fits then row.progress:SetText(row.instruction) end
        row.title:SetTextColor(unpack(fits and hud.primary or palette.quest))
    end
    if not fits then return end
    if brief then
        T.thenText:SetText("接下来")
        row.progress:SetTextColor(unpack(hud.body))
    else row.progress:SetText(row.briefPickup) end
    row.icon:Hide();row.objectiveFrame:Hide()
    row.title:SetWidth(available-reserve-gap);row.title:ClearAllPoints();row.title:SetPoint("TOPLEFT",2*scale,0)
    right:SetWidth(reserve);right:SetPoint("TOPRIGHT",-2*scale,0);right:Show()
    local h=math.max(row.title:GetStringHeight(),right:GetStringHeight())+5*scale
    row.progress:ClearAllPoints();row.progress:SetPoint("TOPLEFT",2*scale,-h)
    row.progress:SetWidth(subWidth);row.progress:Show()
    if brief then row.place:SetPoint("TOPRIGHT",-2*scale,-h);row.place:Show() end
    h=h+math.max(row.progress:GetStringHeight(),brief and row.place:GetStringHeight() or 0)+gap
    row:ClearAllPoints();row:SetPoint("TOPLEFT",0,-y);row:SetHeight(h)
    return h
end

function UI:LayoutTracker()
    local T=self.tracker
    if not T then return end
    if ObjectiveTrackerFrame and not T.nativeHider and not InCombatLockdown() then
        T.nativeHider=CreateFrame("Frame",nil,UIParent);T.nativeHider:Hide()
        ObjectiveTrackerFrame:SetParent(T.nativeHider)
    end
    local dungeon=T.model and T.model.dungeonName
    local minimap=MinimapCluster and MinimapCluster:IsShown() and MinimapCluster or Minimap
    local width=280
    if minimap then width=math.max(260,math.min(300,minimap:GetWidth()*minimap:GetEffectiveScale()/self.frame:GetEffectiveScale())) end
    if A.settings.trackerDocked~=false then
        self.frame:ClearAllPoints()
        if minimap then self.frame:SetPoint("TOPRIGHT",minimap,"BOTTOMRIGHT",0,-12)
        else self.frame:SetPoint("TOPRIGHT",UIParent,"TOPRIGHT",-24,-260) end
    end
    local frameScale=self.frame:GetEffectiveScale()
    local available=UIParent:GetHeight()*UIParent:GetEffectiveScale()/frameScale
    if A.settings.trackerDocked~=false then
        if minimap then
            local _,center=minimap:GetCenter()
            if center then available=(center-minimap:GetHeight()/2)*minimap:GetEffectiveScale()/frameScale-12 end
        else available=available-260 end
    end
    if T.guide then
        local screen=UIParent:GetWidth()*UIParent:GetEffectiveScale()/frameScale
        width=math.max(width,math.min(340*self:FontScale(),screen-2*spacing.padding))
    end
    local requestedWidth=T.resizing and self.frame:GetWidth() or A.settings.trackerWidth or 0
    if requestedWidth>0 then width=math.max(260,math.min(800,requestedWidth)) end
    local requestedHeight=T.resizing and self.frame:GetHeight() or A.settings.trackerHeight or 0
    self.frame:SetWidth(width)
    local scale=self:FontScale()
    local pad=spacing.padding*scale
    width=width-2*pad
    local indent=spacing.guideIndent*scale
    local bodyWidth=width-indent
    local collapsed=self.folded or (self.inCombat and A.settings.combatFold)
    if T.openLocation then
        T.location:SetText(collapsed and T.foldedLocation or T.openLocation)
        T.area:SetText(collapsed and T.foldedArea or T.openArea)
        T.experience:SetText(collapsed and T.foldedCount or T.openCount)
    end
    local density=A.settings.density or "normal"
    T.resize:SetShown(not collapsed and not A.settings.lockWindow and not InCombatLockdown())
    T.content:SetWidth(width);T.card:SetWidth(width);T.queuePanel:SetWidth(width)
    T.menu:ClearAllPoints();T.menu:SetSize(spacing.hit*scale,spacing.hit*scale)
    T.collapse:ClearAllPoints();T.collapse:SetSize(spacing.hit*scale,spacing.hit*scale)
    T.collapse.text:SetText(collapsed and "+" or "-")
    local guide=T.guide and not collapsed
    local controlGap=spacing.iconGap
    local headerRoom=width-(2*spacing.hit+controlGap+spacing.tight)*scale
    T.location:SetWidth(0);T.area:SetWidth(0);T.experience:SetWidth(0)
    local placeWidth=math.ceil(T.location:GetStringWidth())
    local areaWidth=math.ceil(T.area:GetStringWidth())
    local gap=spacing.gap*scale
    local cardTop
    T.chapter:SetShown(guide==true);T.chapterRule:Hide()
    T.chapter:ClearAllPoints();T.chapterRule:ClearAllPoints();T.divider:ClearAllPoints()
    T.location:ClearAllPoints();T.area:ClearAllPoints();T.experience:ClearAllPoints()
    local chapterPlace=guide and placeLabel(T.chapter:GetText())
    local showPlace=not guide or (T.location:GetText() or "")~=""
    T.location:SetShown(showPlace);T.placeIcon:SetShown(T.hasPlace and showPlace)
    local hasIcon=T.placeIcon:IsShown()
    local boxSize=hasIcon and spacing.headerIcon*scale or 0
    local locationInset=hasIcon and boxSize+gap or 0
    local countRoom=collapsed and math.ceil(T.experience:GetStringWidth())+gap or 0
    local nameRoom=math.max(1,headerRoom-locationInset-countRoom)
    T.chapter:SetWidth(0)
    local inline=guide and showPlace and (T.model.questId or (self.title:GetText() or "")~="") and (T.area:GetText()==chapterPlace or (T.area:GetText() or "")=="") and
        placeWidth+gap+T.chapter:GetStringWidth()+2<=nameRoom and T.focusLabel:GetText()=="当前追踪" and
        T.experience:GetStringWidth()+112*scale<=width
    T.location:SetWidth(guide and not inline and nameRoom or math.max(1,math.min(placeWidth+1,nameRoom)))
    local nameHeight=T.location:GetStringHeight()
    local titleHeight=math.max(boxSize,nameHeight)
    T.location:SetPoint("TOPLEFT",locationInset,-(titleHeight-nameHeight)/2)
    T.placeIconBox:SetShown(hasIcon)
    if hasIcon then
        T.placeIconBox:ClearAllPoints();T.placeIconBox:SetSize(boxSize,boxSize)
        T.placeIconBox:SetPoint("RIGHT",T.location,"LEFT",-gap,0)
        T.placeIcon:ClearAllPoints();T.placeIcon:SetPoint("CENTER",T.placeIconBox,"CENTER");T.placeIcon:SetSize(14*scale,14*scale)
    end
    local dungeonSummary=T.model and T.model.dungeonName and T.model.queueLabel and T.model.queueLabel~="" and not collapsed
    T.divider:SetShown(not dungeonSummary and not inline)
    T.foldedHeader=collapsed
    T.divider:SetHeight(collapsed and 2*scale or 1)
    if collapsed then T.divider:SetColorTexture(37/255,40/255,48/255,1)
    else T.divider:SetColorTexture(unpack(palette.line)) end
    T.headerLine:SetShown(collapsed and (T.progressRatio or 0)>0)
    local controlOffset=(T.menu:GetHeight()-titleHeight)/2
    T.menu:SetPoint("TOPRIGHT",-(spacing.hit+controlGap)*scale,controlOffset)
    T.collapse:SetPoint("TOPRIGHT",0,controlOffset)
    if inline then
        T.content:ClearAllPoints();T.content:SetPoint("TOPLEFT",pad,-pad)
        T.toolbarY=0
        T.area:Hide()
        T.chapter:SetWidth(math.ceil(T.chapter:GetStringWidth())+1)
        T.experience:SetWidth(math.ceil(T.experience:GetStringWidth())+1)
        T.chapter:SetPoint("LEFT",T.location,"RIGHT",gap,0)
        T.experience:SetPoint("LEFT",T.focusLabel,"RIGHT",gap,0)
        T.experience:SetJustifyH("LEFT");T.experience:Show()
        cardTop=math.max(titleHeight,T.menu:GetHeight())+gap
    elseif guide then
        T.content:ClearAllPoints();T.content:SetPoint("TOPLEFT",pad,-pad)
        T.toolbarY=0
        local textGap=spacing.tight*scale
        local subY=math.max(titleHeight,T.menu:GetHeight()-2)+gap
        local showArea=(T.area:GetText() or "")~="" and T.area:GetText()~=chapterPlace
        T.chapter:SetPoint("TOPLEFT",locationInset,-subY);T.chapter:SetWidth(math.max(1,width-locationInset-84*scale-textGap))
        T.experience:SetPoint("TOPRIGHT",0,-subY);T.experience:SetWidth(84*scale);T.experience:SetJustifyH("RIGHT");T.experience:Show()
        local headerBottom=subY+math.max(T.experience:GetStringHeight(),T.chapter:GetStringHeight())
        T.area:SetShown(showArea)
        if showArea then
            T.area:SetPoint("TOPLEFT",locationInset,-headerBottom-textGap);T.area:SetWidth(width-locationInset)
            headerBottom=headerBottom+T.area:GetStringHeight()+textGap
        end
        headerBottom=headerBottom+gap
        T.divider:SetPoint("TOPLEFT",0,-headerBottom)
        T.headerLine:SetSize(math.max(1,width*(T.progressRatio or 0)),2*scale)
        cardTop=headerBottom+T.divider:GetHeight()+gap
    else
        T.content:ClearAllPoints();T.content:SetPoint("TOPLEFT",pad,-pad)
        placeWidth=math.min(placeWidth,nameRoom)+locationInset
        local showArea=(T.area:GetText() or "")~="" and placeWidth+gap+areaWidth+countRoom<=headerRoom
        local used=math.min(headerRoom,placeWidth)+(showArea and gap+areaWidth or 0)
        T.area:SetPoint("TOPLEFT",placeWidth+gap,-3*scale);T.area:SetWidth(math.max(1,areaWidth));T.area:SetShown(showArea)
        T.experience:SetPoint("TOPRIGHT",headerRoom-width,-3*scale);T.experience:SetJustifyH("RIGHT")
        local countWidth=math.ceil(T.experience:GetStringWidth())
        T.experience:SetWidth(math.max(1,countWidth));T.experience:SetShown(not dungeonSummary and (collapsed or used+gap+countWidth<=headerRoom))
        local headerHeight=math.max(titleHeight,T.menu:GetHeight()-2,
            showArea and 3*scale+T.area:GetStringHeight() or 0,
            T.experience:IsShown() and 3*scale+T.experience:GetStringHeight() or 0)
        T.divider:SetPoint("TOPLEFT",0,-headerHeight-gap)
        T.headerLine:SetSize(math.max(1,width*(T.progressRatio or 0)),2*scale)
        if dungeonSummary then
            cardTop=titleHeight+gap
        else
            cardTop=headerHeight+gap+T.headerLine:GetHeight()+gap
        end
    end
    local function layoutRow(row,y,lead,padRight)
        row:SetWidth(width)
        local shortHeight=layoutBriefRow(T,row,y,width,scale,gap)
        if shortHeight then return shortHeight end
        local dungeonRow=dungeon and row.groupCard and (row.groupCard:IsShown() or row.focusMark and row.focusMark:IsShown())
        local before=dungeonRow and y>0 and (row.section and row.section:IsShown() and 14 or 8)*scale or 0
        local top=0
        if row.section and row.section:IsShown() then
            row.section:SetWidth(width)
            top=row.section:GetStringHeight()+(dungeonRow and 6 or spacing.tight)*scale
        end
        local focused=row.focusMark and row.focusMark:IsShown()
        local grouped=row.groupCard and row.groupCard:IsShown()
        local inset=dungeonRow and spacing.padding*scale or 0
        local rightPad=padRight or inset
        local rowTop=top+(dungeonRow and spacing.cardY*scale or 0)
        local rowIndent=(spacing.icon+spacing.iconGap)*scale
        local textX=lead or rowIndent+inset
        local avail=math.max(1,width-textX-rightPad)
        local iconSize=16*scale
        local subText=row.progressBase
        local subX,subWidth=textX,avail
        local repeatItem=dungeonRow and row.repeatItem
        if repeatItem and repeatItem.name and not repeatItem.cue then
            local measure=self.textMeasure
            measure:SetFont(row.progress:GetFont());measure:SetText(subText)
            if measure:GetStringWidth()>subWidth then
                subText="可重复 · 用"..repeatItem.name.."接取"
                measure:SetText(subText)
                if measure:GetStringWidth()>subWidth then subX,subWidth=inset,width-2*inset end
            end
            local useBadge=measure:GetStringWidth()>subWidth
            row.badge:SetShown(useBadge)
            if useBadge then
                row.badgeLabel:SetText("可重复")
                local tint=palette[dungeonGroupTones.related]
                row.badgeLabel:SetTextColor(unpack(tint))
                row.badge:SetTint(tint)
                subText="使用"..repeatItem.name.."接取"
            end
        end
        local titleWidth,badgeHeight=avail,0
        row.icon:SetShown(not lead)
        if not lead then
            row.icon:ClearAllPoints()
            row.icon:SetSize(iconSize,iconSize)
            row.icon:SetPoint("RIGHT",row.title,"LEFT",iconSize-rowIndent,0)
        end
        if row.badge and row.badge:IsShown() then
            local badgeWidth=row.badgeLabel:GetStringWidth()+12*scale
            badgeHeight=row.badgeLabel:GetStringHeight()+4*scale
            row.badge:ClearAllPoints()
            row.badge:SetSize(badgeWidth,badgeHeight)
            row.badge:SetPoint("LEFT",row.title,"RIGHT",gap,0)
            titleWidth=math.max(1,avail-badgeWidth-gap)
        end
        if row.mergedGoal then
            local count=row.objectives[1].count
            count:SetWidth(0)
            titleWidth=math.max(1,titleWidth-math.ceil(count:GetStringWidth())-6*scale-gap)
        end
        row.title:SetWidth(titleWidth);row.title:SetMaxLines(2)
        if row.questHeadline then self:FlowText(row.title,row.questHeadline,titleWidth) end
        local titleHeight=row.title:GetStringHeight()
        local bandHeight=math.max(titleHeight,lead and 0 or iconSize,badgeHeight)
        row.title:ClearAllPoints()
        row.title:SetPoint("TOPLEFT",textX,-rowTop-(bandHeight-titleHeight)/2)
        local height=rowTop+bandHeight+spacing.tight*scale
        row.objectiveFrame:ClearAllPoints();row.objectiveFrame:SetPoint("TOPLEFT",textX,-height);row.objectiveFrame:SetWidth(avail)
        local goals,lastGoalBottom=layoutObjectives(row.objectives,avail,scale,row.mergedGoal and row.title,row==T.thenButton)
        local contentBottom=goals>0 and height+lastGoalBottom or height-spacing.tight*scale
        row.objectiveFrame:SetHeight(math.max(1,goals));row.objectiveFrame:SetShown(goals>0)
        height=height+goals
        row.progress:SetShown(not row.atStop and (row.progress:GetText() or "")~="")
        row.progress:ClearAllPoints();row.progress:SetPoint("TOPLEFT",subX,-height);row.progress:SetWidth(subWidth);row.progress:SetMaxLines((dungeonRow or row.dungeonAction and row.dungeonAction.runHint) and 0 or 2)
        if row.progress:IsShown() then
            if dungeonRow then
                local cue=row.dungeonAction and row.dungeonAction.routeCue
                self:FlowText(row.progress,subText,subWidth,cue and subText==cue.text and cue.shortText or nil)
            end
            contentBottom=height+row.progress:GetStringHeight()
            height=contentBottom+spacing.tight*scale
        end
        if dungeonRow then height=contentBottom+spacing.cardY*scale end
        if focused then
            local cardH=height-top
            placeFocusMark(row.focusMark,top,cardH,scale)
            if row.focusBg then
                row.focusBg:ClearAllPoints();row.focusBg:SetPoint("TOPLEFT",0,-top);row.focusBg:SetSize(width,cardH)
            end
        end
        if grouped then
            row.groupCard:SetPoint("TOPLEFT",0,-top);row.groupCard:SetSize(width,height-top)
            row.groupAccent:SetSize(2*scale,height-top-2*spacing.controlRadius)
        end
        if not dungeonRow and not lead then height=height+gap end
        if row.track and row.track:IsShown() then
            row.track:SetPoint("TOPRIGHT",0,-top);row.track:SetSize(math.min(58*scale,width/4),height-top)
        end
        row:ClearAllPoints();row:SetPoint("TOPLEFT",0,-y-before);row:SetHeight(height)
        return before+height
    end
    T.divider:SetWidth(width)
    T.career:SetWidth(width)
    T.career.heading:ClearAllPoints();T.career.heading:SetPoint("TOPLEFT");T.career.heading:SetWidth(width)
    local noticeHeight=T.career.heading:GetStringHeight()+spacing.tight*scale
    T.career.text:ClearAllPoints();T.career.text:SetPoint("TOPLEFT",indent,-noticeHeight);T.career.text:SetWidth(bodyWidth)
    noticeHeight=noticeHeight+T.career.text:GetStringHeight()+spacing.tight*scale
    local noticeX=indent
    for _,button in ipairs({T.career.view,T.career.train,T.career.later}) do
        local buttonWidth=(button==T.career.train and 64 or 48)*scale
        button:ClearAllPoints();button:SetPoint("TOPLEFT",noticeX,-noticeHeight);button:SetSize(buttonWidth,20*scale)
        if button:IsShown() then noticeX=noticeX+buttonWidth+8*scale end
    end
    T.career:SetHeight(noticeHeight+24*scale);T.career:SetShown(not collapsed and (T.career.text:GetText() or "")~="")
    local batch=A.char.taskBatch
    local dungeonParent=batch and T.content or T.currentChild
    if dungeonParent~=T.dungeonParent then T.dungeons:SetParent(dungeonParent);T.dungeonParent=dungeonParent end
    T.dungeons:SetWidth(width)
    local dPadX,dPadY=batch and 10*scale or 0,batch and 7*scale or 0
    T.dungeonsCard:SetShown(batch~=nil)
    T.dungeons.heading:ClearAllPoints();T.dungeons.heading:SetPoint("TOPLEFT",dPadX,-dPadY);T.dungeons.heading:SetWidth(width-2*dPadX)
    local dungeonTop=dPadY+T.dungeons.heading:GetStringHeight()+spacing.tight*scale
    T.dungeons.text:ClearAllPoints();T.dungeons.text:SetPoint("TOPLEFT",dPadX,-dungeonTop);T.dungeons.text:SetWidth(width-2*dPadX)
    T.dungeons:SetHeight(dungeonTop+T.dungeons.text:GetStringHeight()+dPadY)
    T.dungeons:SetShown(not collapsed and not (T.model and T.model.dungeonName) and (A.char.taskBatch~=nil or T.dungeons.dismissedLevel~=A.state.level) and (T.dungeons.text:GetText() or "")~="")
    if batch and T.dungeons:IsShown() then
        T.dungeons:ClearAllPoints();T.dungeons:SetPoint("TOPLEFT",0,-cardTop)
        cardTop=cardTop+T.dungeons:GetHeight()+gap
    end
    local showActive=not collapsed and T.model and not T.model.dungeonName and (T.model.questId~=nil or (self.title:GetText() or "")~="")
    local cardPad=showActive and spacing.padding*scale or 0
    T.card:ClearAllPoints();T.card:SetPoint("TOPLEFT",0,-cardTop)
    T.primaryLabel:SetShown(showActive and (T.primaryLabel:GetText() or "")~="")
    if T.skipParent~=T.card then T.skip:SetParent(T.card);T.skipParent=T.card end
    T.skip:SetShown(showActive and self.QuestDeferral(T.questTitle.questId)=="暂时不做")
    if T.skip:IsShown() then
        local w=math.ceil(T.skip.text:GetStringWidth())+gap
        T.skip:ClearAllPoints()
        T.skip:SetPoint("TOPRIGHT",0,2*scale)
        T.skip:SetSize(w,18*scale)
    end
    T.focusLabel:SetWidth(math.max(1,width-2*scale-(T.skip:IsShown() and T.skip:GetWidth()+gap or 0)))
    if inline then T.focusLabel:SetWidth(math.ceil(T.focusLabel:GetStringWidth())+1) end
    T.focusLabel:SetShown(showActive)
    T.focusLabel:ClearAllPoints();T.focusLabel:SetPoint("TOPLEFT",2*scale,0)
    local sectionH=T.focusLabel:IsShown() and (T.focusLabel:GetStringHeight()+6*scale) or 0
    local titleY=sectionH+(showActive and spacing.cardY*scale or 0)
    local iconSize=spacing.icon*scale
    local titleX=(showActive and cardPad or gap)+(T.focusGoal and 0 or (spacing.icon+spacing.iconGap)*scale)
    T.actionIcon:ClearAllPoints();T.actionIcon:SetSize(iconSize,iconSize)
    T.actionIcon:SetPoint("RIGHT",self.title,"LEFT",-spacing.iconGap*scale,0)
    local titleWidth=width-titleX-cardPad
    local complete=T.stepComplete
    complete.step=not collapsed and not A.char.paused and completionStep(T.action,T.model and T.model.journey) or nil
    complete:SetShown(complete.step~=nil)
    if complete.step then
        complete:SetSize(spacing.hit*scale,spacing.hit*scale)
        titleWidth=titleWidth-complete:GetWidth()-gap
    end
    T.primaryPill:SetShown(T.primaryLabel:IsShown() and not T.focusGoal)
    if T.primaryLabel:IsShown() then
        local pillW=math.ceil(T.primaryLabel:GetStringWidth())+(T.focusGoal and 0 or 12*scale)
        local pillH=math.max(16*scale,T.primaryLabel:GetStringHeight()+4*scale)
        titleWidth=titleWidth-pillW-gap
        T.primaryPill:ClearAllPoints();T.primaryPill:SetPoint("LEFT",self.title,"RIGHT",gap,0);T.primaryPill:SetSize(pillW,pillH)
        T.primaryLabel:ClearAllPoints();T.primaryLabel:SetPoint("CENTER",T.primaryPill,"CENTER",0,0)
    end
    self.title:SetWidth(math.max(1,titleWidth));self.title:SetMaxLines(2)
    local titleH=self.title:GetStringHeight()
    local bandH=math.max(iconSize,titleH,T.primaryPill:IsShown() and T.primaryPill:GetHeight() or 0,
        complete.step and complete:GetHeight() or 0)
    self.title:ClearAllPoints();self.title:SetPoint("TOPLEFT",titleX,-titleY-(bandH-titleH)/2)
    if complete.step then
        complete:ClearAllPoints();complete:SetPoint("TOPRIGHT",-cardPad,-titleY-(bandH-complete:GetHeight())/2)
    end
    local top=titleY+bandH+(showActive and spacing.cardY or spacing.iconGap)*scale
    self.title:SetShown(not dungeonSummary)
    T.actionIcon:SetShown(not dungeonSummary and not T.focusGoal)
    if dungeonSummary then top=0 end
    local activeTop=sectionH
    local activeHeight=top-activeTop
    local travelling=guide and T.model.journey~=nil
    T.activeCard:SetShown(showActive)
    if showActive then
        T.activeCard:ClearAllPoints();T.activeCard:SetPoint("TOPLEFT",0,-activeTop);T.activeCard:SetSize(width,activeHeight)
        if travelling and (self.body:GetText() or "")~="" then top=top+gap end
    end
    local labelParent=dungeonSummary and T.card or T.currentChild
    if T.queueLabelParent~=labelParent then T.queueLabel:SetParent(labelParent);T.queueLabelParent=labelParent end
    T.dungeonDetails:SetShown(dungeonSummary and T.model.dungeonId~=nil)
    T.dungeonBar:SetShown(dungeonSummary)
    if dungeonSummary then
        T.queueLabel:ClearAllPoints();T.queueLabel:SetPoint("TOPLEFT",0,-top)
        T.queueLabel:SetMaxLines(1);T.queueLabel:SetWidth(0);T.queueLabel:SetText(T.model.queueLabel);T.queueLabel:Show()
        local summaryWidth=math.ceil(T.queueLabel:GetStringWidth())
        if summaryWidth>width then
            T.queueLabel:SetText((T.model.queueLabel:gsub(" ","")))
            summaryWidth=math.ceil(T.queueLabel:GetStringWidth())
        end
        T.queueLabel:SetWidth(width)
        local lineHeight=T.queueLabel:GetStringHeight()
        if T.dungeonDetails:IsShown() then
            local link=T.dungeonDetails
            link.text:SetText("查看详情与掉落")
            if summaryWidth+link.text:GetStringWidth()+2*gap>width then link.text:SetText("详情") end
            local w=math.ceil(link.text:GetStringWidth())+gap
            if summaryWidth+w+gap<=width then
                T.queueLabel:SetWidth(width-w-gap)
            else
                top=top+lineHeight+6*scale
            end
            link:SetPoint("TOPRIGHT",0,-top);link:SetSize(w,lineHeight)
        end
        top=top+lineHeight+10*scale
        local readyN,activeN,acceptN=0,0,0
        for _,item in ipairs(T.displayRows or {}) do
            if item.group~="related" and not item.related then
                if item.kind=="turnin" then readyN=readyN+1
                elseif item.kind=="accept" then acceptN=acceptN+1
                elseif item.kind=="objective" then activeN=activeN+1 end
            end
        end
        local counts=T.instanceRoster and T.instanceRoster.counts
        local doneN=counts and counts["已交付"] or 0
        if counts then
            readyN,activeN,acceptN=counts["可交付"] or 0,counts["已接取"] or 0,counts["未接取"] or 0
        end
        local totalN=doneN+readyN+activeN+acceptN
        local transition=T.dungeonBar.transition
        transition:SetShown(doneN>0 and readyN>0)
        if transition:IsShown() then
            transition:SetPoint("TOPLEFT")
            transition:SetSize(math.min(3*scale,width*readyN/totalN),4*scale)
        end
        T.dungeonBar:ClearAllPoints();T.dungeonBar:SetPoint("TOPLEFT",0,-top);T.dungeonBar:SetSize(width,4*scale)
        local bw,ox=width,0
        for _,seg in ipairs({{T.dungeonBar.done,doneN},{T.dungeonBar.ready,readyN},{T.dungeonBar.active,activeN},{T.dungeonBar.accept,acceptN}}) do
            local tex,cnt=seg[1],seg[2]
            tex:SetShown(totalN>0 and cnt>0)
            if totalN>0 and cnt>0 then
                local sw=bw*cnt/totalN
                tex:ClearAllPoints();tex:SetPoint("TOPLEFT",ox,0);tex:SetSize(sw,4*scale)
                local first,last=ox==0,math.abs(ox+sw-bw)<0.01
                if tex.first~=first or tex.last~=last then
                    for _,edge in ipairs({"TOP","BOTTOM"}) do
                        tex.fill[edge.."LEFT"]:SetTexture(first and "Interface\\AddOns\\AiLeveling\\Media\\corner.tga" or "Interface\\Buttons\\WHITE8X8")
                        tex.fill[edge.."RIGHT"]:SetTexture(last and "Interface\\AddOns\\AiLeveling\\Media\\corner.tga" or "Interface\\Buttons\\WHITE8X8")
                    end
                    tex.first,tex.last=first,last
                end
                ox=ox+sw
            end
        end
        top=top+14*scale
    end
    T.currentScroll:SetWidth(width);T.currentChild:SetWidth(width)
    local function layoutItinerary(childHeight)
        T.journey:ClearAllPoints();T.journey:SetPoint("TOPLEFT",0,-childHeight-spacing.gap*scale);T.journey:SetWidth(width)
        T.journey:SetShown(not collapsed and T.model~=nil and T.model.journey~=nil)
        T.journeyHeader:ClearAllPoints();T.journeyHeader:SetPoint("TOPLEFT",T.journeyRule,"BOTTOMLEFT")
        T.journeySummary:SetWidth(width-36*scale);T.journeySummary:SetMaxLines(1)
        T.journeySummary:SetText((T.journeyTime or "")..(T.journeyClosed and "  +" or "  -"))
        local headerHeight=math.max(T.journeyLabel:GetStringHeight(),T.journeySummary:GetStringHeight())+2*gap
        T.journeyHeader:SetSize(width,headerHeight)
        local journeyHeight=T.journeyRule:GetHeight()+headerHeight
        local destinationText=T.journeyDestination:GetText()
        local showDestination=not T.journeyClosed and destinationText and destinationText~=""
            and destinationText~="前往 "..(T.location:GetText() or "")
        T.journeyDestination:SetShown(showDestination)
        if showDestination then
            T.journeyDestination:ClearAllPoints();T.journeyDestination:SetPoint("TOPLEFT",indent,-journeyHeight-2*scale)
            T.journeyDestination:SetWidth(width-indent)
            journeyHeight=journeyHeight+math.max(22*scale,T.journeyDestination:GetStringHeight()+4*scale)
        end
        for i,row in ipairs(T.journeyRows) do
            local step=T.model and T.model.journey and T.model.journey.steps[i]
            local shown=step and (i==1 or not T.journeyClosed and not step.task)
            row:SetShown(shown==true)
            if shown then
                row:ClearAllPoints();row:SetPoint("TOPLEFT",0,-journeyHeight);row:SetWidth(width)
                local inset=spacing.tight*scale
                local numberWidth,iconWidth,timeWidth=12*scale,13*scale,56*scale
                local iconX=numberWidth+gap
                local lineX=iconX+iconWidth+spacing.iconGap*scale
                row.title:SetWidth(math.max(1,width-lineX-timeWidth-gap))
                row.number:SetWidth(numberWidth);row.icon:SetSize(iconWidth,iconWidth);row.time:SetWidth(timeWidth)
                local bandH=math.max(16*scale,row.title:GetStringHeight(),row.time:GetStringHeight(),row.number:GetStringHeight())
                local center=inset+bandH/2
                row.title:ClearAllPoints();row.title:SetPoint("TOPLEFT",lineX,-center+row.title:GetStringHeight()/2)
                row.icon:ClearAllPoints();row.icon:SetPoint("RIGHT",row.title,"LEFT",-spacing.iconGap*scale,0)
                row.number:ClearAllPoints();row.number:SetPoint("TOPLEFT",0,-center+row.number:GetStringHeight()/2)
                row.time:ClearAllPoints();row.time:SetPoint("TOPRIGHT",0,-center+row.time:GetStringHeight()/2)
                local height=bandH+2*inset
                row.detail:ClearAllPoints();row.detail:SetPoint("TOPLEFT",lineX,-height+2*scale);row.detail:SetWidth(width-lineX)
                row.detail:SetShown((row.detail:GetText() or "")~="")
                if row.detail:IsShown() then height=height+math.max(14*scale,row.detail:GetStringHeight()+2*scale) end
                row.mark:ClearAllPoints();row.mark:SetPoint("TOPLEFT",0,-3*scale);row.mark:SetSize(2*scale,height-6*scale)
                row:SetHeight(height);journeyHeight=journeyHeight+height
            end
        end
        T.journey:SetHeight(journeyHeight)
        if T.journey:IsShown() then childHeight=childHeight+gap+journeyHeight end
        local bottom=childHeight+(dungeonSummary and (childHeight>0 and 14*scale or 0) or gap)
        T.thenDivider:ClearAllPoints();T.thenDivider:SetPoint("TOPLEFT",0,-bottom);T.thenDivider:SetWidth(width)
        T.thenText:SetShown(not collapsed and (T.thenText:GetText() or "")~="");T.thenButton:SetShown(T.thenText:IsShown())
        T.thenDivider:SetShown(T.thenText:IsShown())
        if T.thenText:IsShown() then
            bottom=bottom+T.thenDivider:GetHeight()+gap
            T.thenText:ClearAllPoints();T.thenText:SetPoint("TOPLEFT",2*scale,-bottom);T.thenText:SetWidth(width-4*scale)
            local cardY=bottom+T.thenText:GetStringHeight()+6*scale
            local cardPadX,cardPadY=spacing.padding*scale,spacing.cardY*scale
            local rowH=layoutRow(T.thenButton,cardY+cardPadY,cardPadX,cardPadX)
            local cardH=rowH+cardPadY*2-gap
            bottom=cardY+math.max(24*scale,cardH)+gap
        end
        return bottom
    end
    local bodyIndent=showActive and not travelling and titleX or indent
    local activeBodyW=showActive and not travelling and math.max(1,width-bodyIndent-cardPad) or bodyWidth
    local function placeBody(y)
        local body=self.body
        local visible=(body:GetText() or "")~=""
        local tip=dungeonSummary and visible
        T.dungeonTip:SetShown(tip==true)
        body:ClearAllPoints()
        body:SetPoint("TOPLEFT",tip and spacing.padding*scale or bodyIndent,-y-(tip and spacing.cardY*scale or 0))
        body:SetWidth(tip and width-2*spacing.padding*scale or activeBodyW);body:SetShown(visible)
        if visible and T.guidance then
            self:BodyLeading(body,1.45)
            self:FlowText(body,T.guidance,body:GetWidth())
        end
        if not visible then return y end
        if tip then
            local h=body:GetStringHeight()+2*spacing.cardY*scale
            T.dungeonTip:ClearAllPoints();T.dungeonTip:SetPoint("TOPLEFT",0,-y);T.dungeonTip:SetSize(width,h)
            return y+h
        end
        return y+body:GetStringHeight()+5
    end
    local preceding=0
    if travelling then
        preceding=layoutItinerary(placeBody(0))
    elseif T.exitPrompt then
        preceding=placeBody(0)
    end
    T.reward:ClearAllPoints();T.reward:SetPoint("TOPLEFT",bodyIndent,-preceding);T.reward:SetWidth(activeBodyW)
    local rewardInset=T.reward.icon:IsShown() and 14*scale or 0
    T.reward.icon:ClearAllPoints();T.reward.icon:SetPoint("TOPLEFT",0,-2*scale);T.reward.icon:SetSize(11*scale,11*scale)
    T.reward.text:ClearAllPoints();T.reward.text:SetPoint("TOPLEFT",rewardInset,0);T.reward.text:SetWidth(activeBodyW-rewardInset)
    T.reward:SetHeight(T.reward.text:GetStringHeight()+8*scale);T.reward:SetShown((T.reward.text:GetText() or "")~="")
    local childHeight=preceding+(T.reward:IsShown() and T.reward:GetHeight() or 0)
    T.objectiveFrame:ClearAllPoints();T.objectiveFrame:SetPoint("TOPLEFT",bodyIndent,-childHeight);T.objectiveFrame:SetWidth(activeBodyW)
    local goals=layoutObjectives(T.objectives,activeBodyW,scale)
    T.objectiveFrame:SetHeight(math.max(1,goals));childHeight=childHeight+goals
    local queueHeight,alongHeight,alongCount,pickups,otherHeight=0,0,0,0,0
    for i,item in ipairs(T.displayRows or {}) do
        local row=T.rows[i]
        local current=item.questId and item.questId==T.model.questId
        row:SetShown(not current)
        if not current then
            if row.atStop then childHeight=childHeight+layoutRow(row,childHeight+4,nil,cardPad)+4
            elseif row.along then
                alongHeight=alongHeight+layoutRow(row,alongHeight);alongCount=alongCount+1
                if item.kind=="accept" then pickups=pickups+1 end
            elseif item.otherAccepted then otherHeight=otherHeight+layoutRow(row,otherHeight)
            else queueHeight=queueHeight+layoutRow(row,queueHeight) end
        end
    end
    T.footer:ClearAllPoints();T.footer:SetWidth(0);T.footer:SetJustifyH("LEFT")
    T.footer:SetShown((T.footer:GetText() or "")~="")
    local paired=false
    if not travelling and not T.exitPrompt then
        if T.focusGoal and T.footer:IsShown() and T.guidance and T.guidance~="" and not T.guidance:find("\n") then
            self.body:SetWidth(0);self.body:SetText(T.guidance)
            paired=self.body:GetStringWidth()+gap+T.footer:GetStringWidth()<=activeBodyW
        end
        if paired then
            T.dungeonTip:Hide()
            T.footer:SetWidth(math.ceil(T.footer:GetStringWidth())+1)
            self.body:SetWidth(activeBodyW-gap-T.footer:GetWidth())
            self.body:ClearAllPoints();self.body:SetPoint("TOPLEFT",bodyIndent,-childHeight-4*scale);self.body:Show()
            T.footer:SetJustifyH("RIGHT");T.footer:SetPoint("TOPRIGHT",-cardPad,-childHeight-4*scale)
            childHeight=childHeight+math.max(self.body:GetStringHeight(),T.footer:GetStringHeight())+6*scale
        else childHeight=placeBody(childHeight) end
    end
    if T.footer:IsShown() and not paired then
        if childHeight>0 then childHeight=childHeight+6*scale end
        T.footer:SetPoint("TOPLEFT",bodyIndent,-childHeight);T.footer:SetWidth(activeBodyW)
        childHeight=childHeight+math.max(18*scale,T.footer:GetStringHeight()+spacing.gap*scale)
    end
    local cardBodyH=not travelling and showActive and childHeight>0 and (childHeight+6*scale) or 0
    placeFocusMark(T.currentMark,activeTop,activeHeight,scale)
    T.currentMark.headerHeight=T.currentMark:GetHeight()
    T.currentMark.bodyHeight=cardBodyH
    T.activeCardBody:SetShown(cardBodyH>0)
    T.activeCardSurface:SetJoined(false,cardBodyH>0)
    if cardBodyH>0 then
        T.activeCardBody:ClearAllPoints();T.activeCardBody:SetPoint("TOPLEFT",0,0);T.activeCardBody:SetSize(width,cardBodyH)
        childHeight=cardBodyH
    end
    local noticeGap=2*scale
    T.camp:SetShown((T.camp.text:GetText() or "")~="")
    T.gear:SetShown(T.gear.advice~=nil)
    if T.camp:IsShown() then
        if childHeight>0 or showActive then childHeight=childHeight+10*scale end
        T.camp:ClearAllPoints();T.camp:SetPoint("TOPLEFT",0,-childHeight);T.camp:SetWidth(width)
        local camp=T.camp
        camp.icon:SetSize(16*scale,16*scale);camp.icon:SetPoint("LEFT",noticeGap,0)
        local inset=noticeGap+16*scale+gap
        local room=width-inset-noticeGap
        camp.text:SetWidth(0);camp.bonus:SetWidth(0)
        local stacked=camp.text:GetStringWidth()+gap+camp.bonus:GetStringWidth()>room
        local value=(camp.bonus:GetText() or "")~=""
        camp.bonus:SetShown(value)
        camp.text:ClearAllPoints();camp.bonus:ClearAllPoints()
        if stacked and value then
            camp.text:SetWidth(room);camp.bonus:SetWidth(room)
            camp.text:SetPoint("TOPLEFT",inset,0)
            camp.bonus:SetPoint("TOPLEFT",camp.text,"BOTTOMLEFT",0,-4*scale)
            camp:SetHeight(camp.text:GetStringHeight()+4*scale+camp.bonus:GetStringHeight())
        else
            camp.bonus:SetWidth(math.ceil(camp.bonus:GetStringWidth())+1)
            camp.text:SetWidth(value and room-camp.bonus:GetStringWidth()-gap or room)
            camp.text:SetPoint("LEFT",inset,0);camp.bonus:SetPoint("RIGHT",-noticeGap,0)
            camp:SetHeight(math.max(20*scale,camp.text:GetStringHeight(),camp.bonus:GetStringHeight()))
        end
        childHeight=childHeight+T.camp:GetHeight()
    end
    if T.gear:IsShown() then
        if childHeight>0 or showActive then childHeight=childHeight+10*scale end
        local iconSize=16*scale
        local closeSize=spacing.hit*scale
        local textX=noticeGap+iconSize+gap
        T.gear:ClearAllPoints();T.gear:SetPoint("TOPLEFT",0,-childHeight);T.gear:SetWidth(width)
        T.gear.icon:ClearAllPoints();T.gear.icon:SetPoint("LEFT",noticeGap,0);T.gear.icon:SetSize(iconSize,iconSize)
        T.gear.text:ClearAllPoints();T.gear.text:SetPoint("LEFT",textX,0)
        local room=math.max(1,width-textX-closeSize-gap)
        T.gear.text:SetWidth(room)
        local summary,verdict=T.gear.summary,T.gear.verdict
        summary:SetWidth(0)
        local split=(verdict:GetText() or "")~="" and summary:GetStringWidth()+gap+verdict:GetStringWidth()<=room
        summary:SetWidth(math.max(1,room-gap-verdict:GetStringWidth()))
        summary:SetShown(split);verdict:SetShown(split);T.gear.text:SetShown(not split)
        summary:SetPoint("LEFT",textX,0)
        verdict:SetPoint("RIGHT",-closeSize-gap,0)
        T.gear.close:ClearAllPoints();T.gear.close:SetPoint("RIGHT",-gap/2,0);T.gear.close:SetSize(closeSize,closeSize)
        T.gear.close.icon:SetSize(iconSize,iconSize)
        T.gear:SetHeight(math.max(closeSize,28*scale,T.gear.text:GetStringHeight()+8*scale))
        childHeight=childHeight+T.gear:GetHeight()
    end
    if T.gear:IsShown() or T.camp:IsShown() or cardBodyH>0 then childHeight=childHeight+spacing.tight*scale end
    local clipped=math.max(0,childHeight-preceding-({compact=100,normal=200,expanded=280})[density]*scale)
    local bottom=travelling and childHeight+gap or layoutItinerary(childHeight)
    if self.LayoutGearGuide then bottom=self:LayoutGearGuide(T,bottom,width,scale,gap) end
    local regional=not batch and A.state.regionTarget and T.dungeons:IsShown()
    if regional then
        T.dungeons:ClearAllPoints();T.dungeons:SetPoint("TOPLEFT",0,-bottom)
        bottom=bottom+T.dungeons:GetHeight()+gap
    end
    local function sectionHeading(rule,label,visible)
        rule:SetShown(visible);label:SetShown(visible)
        if not visible then return end
        rule:ClearAllPoints();rule:SetPoint("TOPLEFT",0,-bottom);rule:SetWidth(width)
        label:ClearAllPoints();label:SetPoint("TOPLEFT",rule,"BOTTOMLEFT",0,-gap);label:SetWidth(width)
        bottom=bottom+rule:GetHeight()+gap+label:GetStringHeight()+gap
    end
    if dungeonSummary then
        T.queueRule:Hide()
    else
        T.queueLabel:SetMaxLines(0)
        T.queueLabel:SetText(T.model and T.model.queueLabel or T.model and T.model.action and "后续行程" or "已接任务")
        sectionHeading(T.queueRule,T.queueLabel,not collapsed and queueHeight>0)
    end
    T.queuePanel:ClearAllPoints();T.queuePanel:SetPoint("TOPLEFT",0,-bottom)
    T.queueScroll:SetWidth(width);T.queueChild:SetWidth(width)
    T.queueChild:SetHeight(math.max(1,queueHeight))
    clipped=clipped+math.max(0,queueHeight-({compact=100,normal=160,expanded=240})[density]*scale)
    local visible=queueHeight
    T.queueScroll:SetHeight(math.max(1,visible));T.queueScroll:SetShown(not collapsed and queueHeight>0)
    T.queuePanel:SetHeight(visible);T.queuePanel:SetShown(not collapsed and queueHeight>0)
    bottom=bottom+(not collapsed and queueHeight>0 and visible+(dungeonSummary and 0 or 4) or 0)
    T.alongLabel:SetText((pickups==alongCount and "顺路可接" or pickups==0 and "顺路可做" or "顺路机会").." · "..alongCount)
    sectionHeading(T.alongRule,T.alongLabel,not collapsed and alongCount>0)
    T.alongScroll:ClearAllPoints();T.alongScroll:SetPoint("TOPLEFT",0,-bottom);T.alongScroll:SetWidth(width)
    T.alongChild:SetWidth(width);T.alongChild:SetHeight(math.max(1,alongHeight))
    clipped=clipped+math.max(0,alongHeight-({compact=75,normal=120,expanded=180})[density]*scale)
    local alongVisible=alongHeight
    T.alongScroll:SetHeight(math.max(1,alongVisible));T.alongScroll:SetShown(not collapsed and alongCount>0)
    if T.alongScroll:IsShown() then bottom=bottom+alongVisible+spacing.gap*scale end
    T.region:SetShown(not collapsed and T.region.region~=nil)
    if T.region:IsShown() then
        T.region:ClearAllPoints();T.region:SetPoint("TOPLEFT",0,-bottom);T.region:SetWidth(width)
        T.region.rule:ClearAllPoints();T.region.rule:SetPoint("TOPLEFT");T.region.rule:SetWidth(width)
        T.region.heading:ClearAllPoints();T.region.heading:SetPoint("TOPLEFT",T.region.rule,"BOTTOMLEFT",0,-gap)
        T.region.more:ClearAllPoints();T.region.more:SetPoint("TOPRIGHT",T.region.rule,"BOTTOMRIGHT",0,-gap);T.region.more:SetSize(spacing.smallIcon*scale,spacing.smallIcon*scale)
        local height=T.region.rule:GetHeight()+gap+T.region.heading:GetStringHeight()+gap
        local labelWidth=0
        for _,row in ipairs(T.region.rows) do labelWidth=math.max(labelWidth,math.ceil(row.label:GetStringWidth())) end
        for _,row in ipairs(T.region.rows) do
            local visible=(row.value:GetText() or "")~=""
            row.label:SetShown(visible);row.value:SetShown(visible)
            if visible then
                row.label:ClearAllPoints();row.label:SetPoint("TOPLEFT",0,-height)
                row.value:ClearAllPoints();row.value:SetPoint("TOPLEFT",labelWidth+gap,-height);row.value:SetWidth(math.max(1,width-labelWidth-gap))
                height=height+math.max(row.label:GetStringHeight(),row.value:GetStringHeight())+spacing.tight*scale
            end
        end
        T.region:SetHeight(height);bottom=bottom+height+gap
    end
    for _,notice in ipairs({T.career,T.dungeons}) do
        if notice:IsShown() and (notice~=T.dungeons or not (batch or regional)) then
            notice:ClearAllPoints();notice:SetPoint("TOPLEFT",0,-bottom)
            bottom=bottom+notice:GetHeight()+gap
        end
    end
    T.otherHeader:SetShown(not collapsed and T.model and (T.model.otherCount or 0)>0)
    T.otherChild:SetShown(T.otherHeader:IsShown() and otherHeight>0)
    if T.otherHeader:IsShown() then
        T.otherLabel:SetText("其他已接任务 · "..T.model.otherCount)
        T.otherToggle:SetText(T.otherOpen and "收起" or "展开")
        T.otherHeader:ClearAllPoints();T.otherHeader:SetPoint("TOPLEFT",0,-bottom);T.otherHeader:SetSize(width,spacing.hit*scale)
        T.otherChild:ClearAllPoints();T.otherChild:SetPoint("TOPLEFT",T.otherHeader,"BOTTOMLEFT",0,0)
        T.otherChild:SetSize(width,math.max(1,otherHeight))
        bottom=bottom+T.otherHeader:GetHeight()+otherHeight+gap
        clipped=clipped+math.max(0,otherHeight-160*scale)
    end
    T.progress:SetShown(not collapsed and T.progressRatio~=nil)
    local labelWidth=40*scale
    T.progressText:SetWidth(labelWidth);T.progressText:SetMaxLines(1)
    local hasPace=(guide or (T.run or T.outdoor) and not collapsed) and (T.pace:GetText() or "")~=""
    T.pace:SetShown(hasPace==true);T.progressLabel:SetShown(not hasPace)
    local lineHeight=math.max(16*scale,T.progressText:GetStringHeight(),hasPace and T.pace:GetStringHeight() or 0)
    T.progress:ClearAllPoints();T.progress:SetPoint("BOTTOMLEFT",pad,spacing.padding*scale)
    T.progress:SetSize(width,lineHeight+6*scale)
    T.progressLabel:ClearAllPoints();T.progressLabel:SetPoint("TOPLEFT")
    T.progressText:ClearAllPoints();T.progressText:SetPoint("TOPRIGHT")
    T.progressBack:ClearAllPoints();T.progressBack:SetPoint("BOTTOMLEFT");T.progressBack:SetSize(width,4*scale)
    T.progressFill:ClearAllPoints();T.progressFill:SetPoint("BOTTOMLEFT");T.progressFill:SetSize(math.max(1,width*(T.progressRatio or 0)),4*scale)
    T.progressFill:SetShown(T.progressRatio~=nil and T.progressRatio>0)
    T.pace:ClearAllPoints()
    if T.progress:IsShown() then T.pace:SetPoint("TOPLEFT",T.progress,"TOPLEFT")
    else T.pace:SetPoint("BOTTOMLEFT",pad,spacing.padding*scale) end
    T.pace:SetWidth(width-(T.progress:IsShown() and labelWidth+gap or 0))
    local hasFooter=not collapsed and (T.progress:IsShown() or T.pace:IsShown())
    local footerHeight=hasFooter and (spacing.padding*scale+lineHeight+gap+(T.progress:IsShown() and 6*scale or 0)) or 0
    T.footerRule:SetShown(hasFooter)
    if hasFooter then
        T.footerRule:ClearAllPoints();T.footerRule:SetPoint("BOTTOMLEFT",pad,footerHeight);T.footerRule:SetWidth(width)
    end
    T.card:SetShown(not collapsed)
    local fixed=cardTop+top+pad+spacing.bottom*scale+footerHeight
    if collapsed then
        fixed=38*scale
        T.content:ClearAllPoints();T.content:SetPoint("TOPLEFT",pad,-(fixed-titleHeight)/2)
        T.divider:ClearAllPoints();T.divider:SetPoint("BOTTOMLEFT",self.frame,"BOTTOMLEFT",pad,1)
    end
    available=math.max(fixed+1,math.floor(available))
    local minHeight=math.min(available,math.max(200,fixed+40*scale))
    self.frame:SetResizeBounds(260,collapsed and fixed or minHeight,800,math.max(1200,minHeight))
    local total=collapsed and fixed or requestedHeight>0 and math.max(minHeight,requestedHeight) or fixed+bottom-(T.model and T.model.dungeonName and 0 or clipped)
    total=math.min(total,available)
    T.currentScroll:ClearAllPoints();T.currentScroll:SetPoint("TOPLEFT",0,-top)
    T.currentScroll:SetHeight(math.max(1,total-fixed));T.currentScroll:SetShown(not collapsed)
    T.currentChild:SetHeight(math.max(1,bottom))
    T.currentScroll:SetVerticalScroll(math.min(T.currentScroll:GetVerticalScroll(),math.max(0,bottom-(total-fixed))))
    updateFocusHeight(T,T.currentScroll:GetVerticalScroll())
    T.card:SetHeight(top+(collapsed and 0 or total-fixed))
    T.content:SetHeight(collapsed and titleHeight or total-20);self.frame:SetHeight(total)
    if A.QuestAssist then A.QuestAssist:LayoutTarget() end
end

-- Stage instructions checked against Forever Dungeon Journal's Maraudon entries.
local runHints={
    [349]={
        [7044]={items={[17702]="诺克赛恩掉落魔棒",[17703]="维利塔恩掉落钻石"},
            turnin="击败被诅咒的塞雷布拉斯后，向赎罪的塞雷布拉斯交付，再接节杖任务。"},
        [7046]={accept="向赎罪的塞雷布拉斯接取节杖任务，留在原地协助仪式。",
            objective="协助塞雷布拉斯完成仪式，然后再次与他交谈。"},
        [7066]={accept="击败瑟莱德丝公主后，找扎尔塔的灵魂接取，再离开副本。",boss=12201,afterEncounter=429},
    },
}

-- Bind alerts to actual units for this quest stage, including item drops with no map pin.
local function dungeonEncounters(inside,state,hints,dungeon)
    local byNpc,afterKill={},{}
    local order=0
    for _,step in ipairs(inside) do
        local id,kind=step.questId,step.kind
        local guide=hints and hints[id] or {}
        step.runHint=step.dungeonStep and step.dungeonStep.text or guide[kind]
        local function entry(index,hint)
            order=order+1
            local label=({accept="接取",turnin="交付",objective="完成"})[kind]
            local text=label.."《"..step.title.."》"
            return {step=step,key=id..":"..kind..":"..(index or 0),order=order,
                text=hint and text.." · "..hint or text}
        end
        local function add(npc,index,hint)
            if not npc then return end
            byNpc[npc]=byNpc[npc] or {}
            byNpc[npc][#byNpc[npc]+1]=entry(index,hint)
        end
        local registered={}
        local function after(encounter,index,hint)
            if not encounter then return end
            local key=encounter..":"..(index or 0)
            if registered[key] or not index and registered[encounter] then return end
            registered[key],registered[encounter]=true,true
            local list=afterKill[encounter] or {}
            list[#list+1]=entry(index,hint)
            afterKill[encounter]=list
        end
        local p=step.position
        if step.dungeonStep then
            for _,source in ipairs(step.dungeonStep.sources or {}) do
                local hint=source.gem and ("对"..source.label.."使用灵魂坠饰，击败后拾取宝石。") or step.runHint
                local key=source.gem or source.object or source.npc
                add(source.npc,key,hint)
                add(source.spirit,key,hint)
                if source.object then add("object:"..source.object,key,hint) end
            end
        elseif kind=="objective" then
            local active=state.quests[id]
            if active and A.Data.db and A.Data.ObjectiveIdentities then
                local q=A.Data:GetQuest(id,state) or {id=id}
                local identities=A.Data:ObjectiveIdentities(q,state)
                local sources={}
                for i,o in ipairs(active.objectives or {}) do
                    local goal=identities[i]
                    if goal and not o.finished and (not step.insideObjectives or step.insideObjectives[i]) then
                        if goal.kind=="npc" then add(goal.id,i,o.text)
                        elseif goal.kind=="object" then add("object:"..goal.id,i,o.text)
                        elseif goal.kind=="killcredit" then
                            for _,npc in ipairs(goal.npcIds or {}) do add(npc,i,o.text) end
                        elseif goal.kind=="item" then
                            if dungeon and A.Dungeon.WalkCue then
                                local cue=A.Dungeon.WalkCue(dungeon,state,{kind="objective",questId=id,objectiveIndex=i,
                                    targetKind="item",targetId=goal.id,position=i==step.objectiveIndex and p or nil})
                                if cue then after(cue.lootEncounter,i,cue.lootText) end
                            end
                            if guide.items and guide.items[goal.id] then sources[#sources+1]=guide.items[goal.id] end
                            for _,npc in ipairs(A.Data.db.Item.Get(goal.id,"npcDrops") or {}) do add(npc,i,o.text) end
                            for _,object in ipairs(A.Data.db.Item.Get(goal.id,"objectDrops") or {}) do add("object:"..object,i,o.text) end
                        end
                    end
                end
                if #sources>0 then step.runHint=table.concat(sources,"；") end
            end
            local cue=step.routeCue
            local selected=active and (active.objectives or {})[step.objectiveIndex]
            if cue and cue.lootEncounter and (not selected or not selected.finished) then
                after(cue.lootEncounter,step.objectiveIndex,cue.lootText)
            end
        else
            local npc=p and p.entityKind=="npc" and p.entityId or step.targetKind=="npc" and step.targetId
            add(npc,nil,step.runHint or step.text)
            if kind=="accept" and guide.afterEncounter then
                add(guide.boss,nil,step.runHint)
                after(guide.afterEncounter,nil,step.runHint)
            elseif kind=="accept" and step.pickupItem and step.pickupItem.cue then
                local cue=step.pickupItem.cue
                add(cue.npc,nil,cue.text)
                after(cue.lootEncounter,nil,cue.lootText)
            end
        end
    end
    return byNpc,afterKill
end

-- The outer cave uses the Desolace map. Show cues only for visible quest entities.
local cavernQuests={7067,7029,7041}
function UI:CavernQuestRoster(state)
    local tracker=self.tracker
    local log=state.quests
    if state.inInstance or not state.position or state.position.map~=1443 or not log or
        not (log[7067] or log[7029] or log[7041]) or not A.Data or not A.Data.DungeonObjectiveStep then
        tracker.cavernRoster=nil
        return
    end
    local roster=tracker.cavernRoster or {map=1443,dismissed={}}
    if not roster.encounters or roster.revision~=state.revision then
        local steps={}
        for _,id in ipairs(cavernQuests) do
            if log[id] and not (state.skipped or {})[id] and not (state.chainDeferred or {})[id] then
                local detail=A.Data:DungeonObjectiveStep(id,state)
                if detail and detail.area==405 then
                    steps[#steps+1]={kind="objective",questId=id,title=log[id].title,dungeonStep=detail,
                        objectiveIndex=detail.index,runHint=detail.text}
                end
            end
        end
        roster.encounters=dungeonEncounters(steps,state)
        roster.revision=state.revision
    end
    tracker.cavernRoster=roster
    return roster
end

-- Keep the catalog lookup off ordinary progress updates. Counts come from the live quest log.
local function dungeonGuideSteps(d,state)
    local inside,other={},{}
    local rows=A.Dungeon.Tasks(d,state,A.Data,nil,true)
    for _,row in ipairs(rows) do
        local status=UI.DungeonPickupStatus(row,state)
        if status=="需前置" or status=="待确认" then
            local names={}
            for _,id in ipairs(row.preparation or {}) do
                local q=A.Data:GetQuest(id,state)
                names[#names+1]=q and q.title or ("#"..id)
            end
            other[#other+1]={kind="accept",questId=row.id,title=row.title,questLevel=row.questLevel,stageLabel=status,related=status,
                text=#names>0 and table.concat(names,"、") or row.reason}
        elseif row.group<=2 and not row.allowed then
            other[#other+1]={kind=row.group==1 and "turnin" or "objective",questId=row.id,title=row.title,questLevel=row.questLevel,
                stageLabel=status,text=row.reason,blocked=true,related=row.relation=="preparation" and "入本前准备"}
        elseif row.allowed and row.group<=3 then
            local point,item=row.position,row.pickupItem
            local area,index=row.areaId,row.objectiveIndex
            local hits=row.insideObjectives
            if hits and (hits.rank or not hits[index]) then point,area,index=hits.point,hits.area,hits.first end
            local kind=({"turnin","objective","accept"})[row.group]
            local instance=A.Dungeon.TaskInstance(point,state,A.Data,area)
            local detail=kind=="objective" and d.instanceId==349 and A.Data.DungeonObjectiveStep and A.Data:DungeonObjectiveStep(row.id,state)
            local here=instance==d or item and item.held
            if detail then here=detail.area==2100 or detail.inventory end
            local action={kind=kind,questId=row.id,title=row.title,questLevel=row.questLevel,position=point,areaId=area,
                objectiveIndex=index,insideObjectives=hits,pickupItem=item,text=item and item.text}
            local group=other
            if here then
                group=inside
                if not item then action=A.Dungeon.TaskApproach(action,state,A.Data) end
            else
                local map=point and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(point.map)
                local elsewhere=instance or map and (map.mapType==2 or map.mapType==3) and (not point.areaOnly or point.sourceAreaId)
                if elsewhere then
                    action.stageLabel=({"本外交付","本外目标","本外接取"})[row.group]
                    local place=instance and instance.title or map and map.name
                    local contact=point and point.entityName or row.group==1 and row.recipientName
                    action.text=item and item.text or (place and contact and (place.." · "..contact) or contact or place)
                else
                    action.stageLabel=row.status
                    action.text=item and item.text or "地点待确认"
                end
            end
            if detail then
                action.dungeonStep,action.runHint=detail,detail.text
                if not here and detail.area==405 then action.stageLabel="本外目标";action.beforePortal=true end
            end
            action.related=row.relation=="preparation" and "入本前准备" or status=="可重复" and status or nil
            group[#group+1]=action
        end
    end
    if A.Dungeon.SortRunSteps then A.Dungeon.SortRunSteps(inside,d,state) end
    local summary,counts=UI.DungeonPickupSummary(rows,state,d,true)
    local encounters,afterKill=dungeonEncounters(inside,state,runHints[d.instanceId],d)
    return inside,other,summary,encounters,afterKill,counts
end

local function questStepHint(action)
    if action.kind=="objective" and A.Data and A.Data.DungeonObjectiveStep then
        local detail=A.Data:DungeonObjectiveStep(action.questId,A.state)
        if detail then return detail.text end
    end
    local point=action.position
    if not action.stageLabel and point and point.entityName and not point.travelHint and not point.startItemId then
        if action.kind=="accept" then return "向「"..point.entityName.."」接取任务。" end
        if action.kind=="turnin" then return "到「"..point.entityName.."」交付任务。" end
    end
    return point and point.travelHint or action.text
end

function UI:DungeonTurnedIn(id)
    local roster=self.tracker and self.tracker.instanceRoster
    local s=A.state
    if not roster or not s.inInstance or roster.visit~=(s.instanceId or s.instanceName) or A.char.paused or s.dead then return end
    local title=roster.displayed and roster.displayed[id]
    if not title then return end
    roster.receipts=roster.receipts or {}
    roster.receipts[id]="已交付 · "..title
    A.dirty=true
end

local function dungeonFeedback(roster,state)
    local changes=roster.receipts or {}
    roster.receipts=nil
    if roster.lastLog and roster.lastLog~=state.quests then
        for id,title in pairs(roster.displayed or {}) do
            local old,now=roster.lastLog[id],state.quests[id]
            if old and now and not changes[id] then
                if now.ready and not old.ready then
                    local where="可交付"
                    for _,step in ipairs(roster.inside) do
                        if step.questId==id and step.kind=="turnin" then where="本内可交";break end
                    end
                    for _,step in ipairs(roster.other) do
                        if step.questId==id and step.stageLabel=="本外交付" then where="出本后交";break end
                    end
                    changes[id]="任务完成 · "..title.."（"..where.."）"
                elseif not now.ready then
                    local done={}
                    for i,o in ipairs(now.objectives or {}) do
                        local before=(old.objectives or {})[i]
                        if o.finished and before and not before.finished then done[#done+1]=o.text or title end
                    end
                    if #done>0 then changes[id]="目标完成 · "..table.concat(done,"、") end
                end
            end
        end
    end
    if next(changes) then
        for id,line in pairs(roster.recent or {}) do changes[id]=changes[id] or line end
        roster.recent=changes
        local lines={}
        for _,line in pairs(changes) do lines[#lines+1]=line end
        table.sort(lines)
        roster.feedback=table.concat(lines,"\n")
        C_Timer.After(7,function()
            if UI.tracker.instanceRoster==roster and roster.recent==changes then
                roster.recent,roster.feedback=nil,nil
                A.dirty=true
            end
        end)
    end
    roster.lastLog=state.quests
end

function UI:DungeonTrackerModel(state,action)
    local tracker=self.tracker
    local dungeon=state.inInstance and A.DungeonCatalog and A.DungeonCatalog.entries["reference:"..tostring(state.instanceId)]
    if state.attunement or not state.inInstance or not (dungeon or state.instanceType=="party" or state.instanceType=="raid") then
        if tracker.instanceRoster then
            tracker.currentScroll:SetVerticalScroll(tracker.instanceRoster.outdoorScroll)
            tracker.instanceRoster=nil
        end
        return
    end
    local visit=state.instanceId or state.instanceName
    local roster=tracker.instanceRoster
    if not roster or roster.visit~=visit then
        roster={visit=visit,dismissed={},outdoorScroll=roster and roster.outdoorScroll or tracker.currentScroll:GetVerticalScroll()}
        tracker.instanceRoster=roster
        tracker.currentScroll:SetVerticalScroll(0)
    end
    local encounter=A.Dungeon.encounterVisit
    local kills=encounter and encounter.instanceId==visit and encounter.count or 0
    local rebuild=not roster.inside or roster.dungeon~=dungeon or roster.revision~=state.revision or roster.indexReady~=A.indexReady or roster.kills~=kills
    local progressChanged=roster.progressRevision~=state.questProgressRevision
    if not rebuild and progressChanged then
        for _,step in ipairs(roster.inside) do
            local quest=step.kind=="objective" and state.quests[step.questId]
            local goal=quest and (quest.objectives or {})[step.objectiveIndex]
            if goal and goal.finished then rebuild=true;break end
        end
    end
    if rebuild then
        if dungeon and A.indexReady then
            roster.inside,roster.other,roster.pickups,roster.encounters,roster.afterKill,roster.counts=dungeonGuideSteps(dungeon,state)
        else roster.inside,roster.other,roster.pickups,roster.encounters,roster.afterKill,roster.counts={},{},nil,nil,nil,nil end
        roster.dungeon,roster.revision,roster.indexReady,roster.kills=dungeon,state.revision,A.indexReady,kills
        roster.byQuest={}
        for _,step in ipairs(roster.inside) do roster.byQuest[step.questId]=step end
    elseif progressChanged and dungeon and A.Dungeon.RunCue then
        for _,step in ipairs(roster.inside) do
            if step.kind=="objective" then step.routeCue=A.Dungeon.RunCue(dungeon,state,step) end
        end
        roster.encounters,roster.afterKill=dungeonEncounters(roster.inside,state,runHints[dungeon.instanceId],dungeon)
    end
    roster.progressRevision=state.questProgressRevision
    local model={dungeonName=state.instanceName or dungeon and dungeon.title or "地下城",dungeonId=dungeon and dungeon.id,
        levelRange=dungeon and dungeon.minLevel and dungeon.maxLevel and (dungeon.minLevel.."–"..dungeon.maxLevel),
        title="副本任务",rows={},objectives={},along={}}
    local statuses={accept="未接取",objective="进行中",turnin="可交付"}
    local seen={}
    local focus=not A.char.paused and not state.dead and (A.Navigation.manual or A.Navigation.planInstance==state.instanceId and state.instanceId) and action
    if focus and focus.kind=="objective" and (state.quests[focus.questId] or {}).ready then focus=nil end
    local function add(step,fallbackHint,inside)
        local id=step.questId
        if not id or seen[id] or not statuses[step.kind] then return end
        local active=state.quests[id]
        local kind=active and (active.ready and "turnin" or "objective") or step.kind
        local status=statuses[kind]
        local hint=questStepHint(step) or fallbackHint
        if step.stageLabel=="本外接取" or step.stageLabel=="本外目标" or step.stageLabel=="本外交付" then
            hint=step.stageLabel..(hint and (" · "..hint) or "")
        end
        if step.related then hint=step.related..(hint and (" · "..hint) or "") end
        local goals={}
        for i,o in ipairs(kind=="objective" and active and active.objectives or {}) do
            if o.finished or not step.insideObjectives or step.insideObjectives[i] then goals[#goals+1]=o end
        end
        if #goals>0 and not step.stageLabel and not (step.position and step.position.travelHint) then hint=nil end
        hint=step.runHint or step.routeCue and step.routeCue.text or hint
        if kind=="accept" and not step.related and state.questLimit and state.questCount and state.questCount>=state.questLimit then
            hint=(hint and hint.." · " or "").."任务日志已满"
        end
        local outside=step.stageLabel=="本外接取" or step.stageLabel=="本外目标" or step.stageLabel=="本外交付"
        local group=(step.related or step.blocked) and "related" or inside and kind or step.beforePortal and "beforePortal" or step.stageLabel=="本外接取" and "outsideAccept" or outside and "outside" or "unknown"
        if focus and focus.questId==id and (A.Navigation.manual or inside or not dungeon or not A.indexReady) then group="focus" end
        if step.related=="可重复" and step.pickupItem and step.pickupItem.name and not step.pickupItem.cue then
            hint="可重复 · 使用「"..step.pickupItem.name.."」触发接取"
        end
        seen[id]=step.title or ("任务 #"..id)
        model.rows[#model.rows+1]={group=group,questId=id,title=seen[id]:gsub("……$","..."),questLevel=active and active.level or step.questLevel,kind=kind,status=status,accepted=active~=nil,related=step.related,
            progress=hint or "",routeCue=step.routeCue,objectives=goals,dungeonAction=(step.position or step.areaId or step.pickupItem or step.dungeonStep or not step.stageLabel and step.text) and step or nil}
    end
    if focus and statuses[focus.kind] then
        local focusStep,focusInside
        for _,list in ipairs({roster.inside,roster.other}) do
            for _,step in ipairs(list) do
                if step.questId==focus.questId then focusStep,focusInside=step,list==roster.inside;break end
            end
            if focusStep then break end
        end
        if focusStep then
            add(focusStep,focusStep.kind==focus.kind and focus.text,focusInside)
        elseif not A.indexReady or not dungeon then add(focus) end
    elseif focus and (focus.kind=="dungeonLeave" or focus.kind=="dungeonRun" or focus.kind=="selectionBlocked") then
        model.instruction=focus.text or focus.title
    end
    for _,step in ipairs(roster.inside) do
        add(step,nil,true)
        if focus and focus.kind=="dungeonLeave" and not A.Navigation.manual and step.kind=="turnin" and not step.related then
            model.instruction="离开前可在本内交付《"..step.title.."》。"
            focus=nil
        end
    end
    for _,step in ipairs(roster.other) do add(step) end
    dungeonFeedback(roster,state);roster.displayed=seen
    model.queueLabel=roster.pickups or ""
    -- Group the display only. Keep the guide's ordering within each section.
    local ordered={}
    local tracking=focus and state.quests[focus.questId]
    for _,kind in ipairs({"focus","turnin",tracking and "objective" or "accept",tracking and "accept" or "objective","beforePortal","outside","outsideAccept","unknown","related"}) do
        local number=0
        for _,row in ipairs(model.rows) do
            if row.group==kind then
                number=number+1
                row.number=number
                ordered[#ordered+1]=row
            end
        end
    end
    -- Interleave pickups, kills and hand-ins in walk order, retaining manual focus.
    if dungeon and A.Dungeon.SortRunSteps and #roster.inside>0 then
        local remaining,byId={},{}
        for _,row in ipairs(ordered) do byId[row.questId]=row end
        for _,step in ipairs(roster.inside) do
            local row=byId[step.questId]
            if row and not step.related and not step.blocked then remaining[#remaining+1]=row;byId[step.questId]=nil end
        end
        if #remaining>0 then
            if focus and A.Navigation.manual and byId[focus.questId] then
                table.insert(remaining,1,byId[focus.questId]);byId[focus.questId]=nil
            elseif focus and (A.Navigation.manual or state.locked==focus.questId) then
                for i,row in ipairs(remaining) do
                    if row.questId==focus.questId then table.remove(remaining,i);table.insert(remaining,1,row);break end
                end
            end
            if not A.char.paused and not state.dead then
                local first,second=remaining[1],remaining[2]
                model.runRoute=true
                local pickup=first.kind=="accept" and first.dungeonAction and first.dungeonAction.pickupItem
                if pickup and (pickup.held or pickup.cue) then
                    local hint
                    if pickup.held then
                        hint=pickup.id==2874 and "信件已在背包，可右键接取任务" or "任务物品已在背包，接取后再继续行程"
                    else
                        hint=pickup.cue.caution or (pickup.cue.lootPending and "出本前记得拾取首领掉落的任务物品" or "击败首领可获得任务物品")
                    end
                    model.instruction=starterHint(hint,pickup)
                else
                    model.instruction="先"..({accept="接取",turnin="交付",objective="做"})[first.kind].."《"..first.title.."》"
                    if first.routeCue and first.routeCue.text then model.instruction=model.instruction.." · "..first.routeCue.text
                    elseif first.progress~="" then model.instruction=model.instruction.." · "..first.progress
                    elseif first.objectives[1] then model.instruction=model.instruction.." · "..(first.objectives[1].text or "") end
                end
                local along
                for _,step in ipairs(roster.inside) do
                    local c=step.routeCue
                    if c and c.along and step.questId~=first.questId and not step.related and not step.blocked and
                        (not c.atlas or not first.routeCue or not first.routeCue.atlas or c.atlas==first.routeCue.atlas) then
                        along=step;break
                    end
                end
                local sameQuest
                local active=state.quests[first.questId]
                if first.routeCue and first.routeCue.encounter and active then
                    local selected=roster.byQuest[first.questId]
                    for i,o in ipairs(active.objectives or {}) do
                        if selected and not o.finished and (not selected.insideObjectives or selected.insideObjectives[i]) and
                            i~=selected.objectiveIndex and (tonumber(o.numRequired) or 0)>1 then
                            sameQuest=o.text;break
                        end
                    end
                end
                if sameQuest then model.instruction=model.instruction.."\n沿途 · "..sameQuest
                elseif along then model.instruction=model.instruction.."\n沿途 · "..along.title.." · "..along.routeCue.text
                elseif second then model.instruction=model.instruction.."\n接下来 · "..second.title end
            end
            for i,row in ipairs(remaining) do row.number=i;row.runOrder=row.group~="focus" end
            for _,row in ipairs(ordered) do if byId[row.questId] then remaining[#remaining+1]=row end end
            ordered=remaining
        end
    end
    model.rows=ordered
    if not model.instruction and not A.char.paused and not state.dead then
        for _,row in ipairs(ordered) do
            if row.group=="beforePortal" or row.group=="outside" and row.kind=="turnin" then
                model.instruction=(row.group=="beforePortal" and "入口洞穴待完成 · " or "出本交付 · ")..row.title.."\n"..row.progress
                model.runRoute=true
                break
            end
        end
    end
    if model.runRoute and dungeon and not A.Navigation.manual and not state.locked then
        for _,step in ipairs(roster.other) do
            local detail=step.beforePortal and step.dungeonStep
            local source=detail and detail.sources and detail.sources[1]
            if source and (source.object==178907 or source.npc==13718) and not (model.instruction or ""):find(detail.text,1,true) then
                model.instruction="进门前漏项 · "..detail.text.."\n"..model.instruction
                break
            end
        end
    end
    if state.gearTarget and focus and focus.kind=="dungeonRun" and focus.text and model.instruction~=focus.text then
        model.instruction=focus.text..(model.instruction and ("\n"..model.instruction) or "")
    end
    if #model.rows==0 and not model.instruction then
        model.instruction=A.indexReady and "当前没有可显示的副本任务。" or "正在读取副本任务。"
    end
    model.feedback=roster.feedback
    return model
end

local questVerbs={accept="接取",objective="完成",turnin="交付"}
local stepLabels={accept="接取任务",objective="任务目标",turnin="交付任务",move="步行",approach="步行",
    dungeonEnter="进入副本",dungeonLeave="离开副本",flight="飞行",hearthCast="使用炉石"}
local vehicles={boat="船",tram="地铁",zeppelin="飞艇"}
local transitLabels={boat="乘船",tram="乘地铁",zeppelin="乘飞艇",hearth="使用炉石",portal="穿过传送门",flight="搭乘航班"}

local function navigationInstruction(action,journey)
    local nav=A.Navigation
    if journey and journey.action==action and action.kind~="flight" and action.kind~="hearthCast" and journey.atDeparture==action.atDeparture and
        nav.atTransitDestination~=action and A.settings.transportHints~=false then
        -- The tracker already expands transport legs into walks and connections.
        local first,second=journey.steps[1],journey.steps[2]
        return placeText(first.title,first.place),nil,second and placeText(second.title,second.place),stepIcon(first),second and stepIcon(second)
    end
    local heading=transitLabels[action.mode] or stepLabels[action.kind] or "当前步骤"
    local sequence=routeSequence(A.state)
    local index=sequence and sequence.index
    local nextStep,counter
    local leg=action.kind=="flight" and A.Transport and A.Transport.flight or
        action.kind=="hearthCast" and A.Hearth and (A.Hearth.cast or A.Hearth.pending)
    if sequence and sequence.actions and #sequence.actions>1 and sequence.actions[index]==(leg and leg.action or action) then
        counter=string.format("%d/%d",index,#sequence.actions)
        nextStep=sequence.actions[index+1]
    end
    local target=nav.Target(action)
    local hint=target and target.spawnArea and " · 出没区域" or target and not target.useItem and target.approximate and (target.sourceKind=="patrol" and " · 巡逻路线" or " · 区域参考点") or ""
    local title=action.title or heading
    if action.title and (action.kind=="accept" or action.kind=="turnin") then title=questVerbs[action.kind].."「"..UI.QuestName(title).."」" end
    local detail=questStepHint(action)
    if action.kind=="objective" and target and target.sourceKind=="vendor" then
        detail=UI.ActionText(action,A.settings)
    elseif action.kind=="objective" and action.objectiveIndex and not (target and target.travelHint) then
        local quest=(A.state.quests or {})[action.questId]
        local goal=quest and (quest.objectives or {})[action.objectiveIndex]
        detail=goal and goal.text or detail
    elseif action.kind=="transit" then
        if nav.atTransitDestination==action then title,detail="已抵达本段终点",nil
        elseif A.settings.transportHints==false then detail=nil
        elseif action.atDeparture and vehicles[action.mode] and action.toName then
            title,detail="搭乘开往"..action.toName.."的"..vehicles[action.mode],nil
        end
    end
    if detail==title then detail=nil end
    local loggedQuest=(A.state.quests or {})[action.questId]
    if action.kind=="objective" and loggedQuest and title==loggedQuest.title then title=UI.QuestName(title) end
    local following
    if nextStep and nextStep.title and not (nav.StaleAction and nav.StaleAction(nextStep,A.state,sequence.plan)) then
        local verb=questVerbs[nextStep.kind]
        local quest=(A.state.quests or {})[nextStep.questId]
        local name=(nextStep.kind=="accept" or nextStep.kind=="turnin" or quest and quest.title==nextStep.title) and UI.QuestName(nextStep.title) or nextStep.title
        following=verb and verb.."「"..name.."」" or placeText(nextStep.title,nextStep.toName,nextStep.position and nextStep.position.siteName)
    end
    local place=action.toName or action.siteName or target and target.siteName
    if not questVerbs[action.kind] and not (action.questAction and action.title==action.questAction.title) then
        title=placeText(title,place,action.fromName)
    end
    detail=placeText(detail,place,action.fromPlace or action.fromName or action.roomName)
    local location=(action.kind=="turnin" or target and target.sourceKind=="escortStart") and mapLocation(target)
    if location then
        if target.entityName and not (action.stageLabel or target.travelHint or action.roomName) then
            detail=target.entityName.." · "..location
        else
            detail=location..(detail and ("\n"..detail) or "")
        end
    end
    local roster=UI.tracker and UI.tracker.instanceRoster
    local step=roster and roster.visit==A.state.instanceId and roster.byQuest and roster.byQuest[action.questId]
    if step and step.kind==action.kind and step.routeCue and step.routeCue.text and
        (not action.objectiveIndex or not step.objectiveIndex or action.objectiveIndex==step.objectiveIndex) then
        detail=starterHint(step.routeCue.text,step.kind=="accept" and step.pickupItem)
    end
    return title..hint,detail,following,stepIcon(action),following and stepIcon(nextStep),counter
end

function UI:SetTrackerNavigation(distance,angle,unverified,action)
    if not self.navFrame then return end
    action=action or distance and A.Navigation:Current()
    local guide=action~=nil and not A.char.paused
    local complete=self.tracker.navComplete
    complete.step=guide and completionStep(action,self.tracker.model and self.tracker.model.journey) or nil
    complete:SetShown(complete.step~=nil)
    self.navFrame.questId=guide and questVerbs[action.kind] and action.questId or nil
    local itemHeight=A.QuestAssist and A.QuestAssist:NavigationItems(action,guide) or 0
    local shown=guide or itemHeight>0
    if self.navFrame:IsShown()~=shown then
        self.navFrame:SetShown(shown)
        self:ClampNavigation()
    end
    if not guide and itemHeight==0 then return end
    local T=self.tracker
    local title,detail,following,icon,nextIcon,meta
    if guide then title,detail,following,icon,nextIcon,meta=navigationInstruction(action,T.model and T.model.journey)
    else title,icon="任务物品","collect" end
    angle=A.settings.arrow and angle or nil
    local bearing=angle~=nil and distance~=nil and not A.state.inInstance
    local trip=bearing and T.model and T.model.journey
    local eta=trip and trip.action==action and trip.seconds
    local showETA=not not eta
    if T.navSeconds~=eta then
        T.navSeconds=eta
        T.navETA:SetText(eta and ("全程 "..clockText(eta)) or "")
    end
    local stepCount=following and meta and A.settings.arrow and distance and (meta.." 步") or ""
    if A.settings.arrow and distance then
        local meters=A.settings.distanceUnits=="meters"
        local value=string.format("%.0f %s",meters and distance*0.9144 or distance,meters and "米" or "码")
        meta=value
    end
    local scale=self:FontScale()
    if T.navScale~=scale or (self.nav:GetText() or "")~=(meta or "") then
        self.nav:SetText(meta or "")
        T.navMetaWidth=meta and math.ceil(self.nav:GetStringWidth())+spacing.gap*scale or 0
    end
    local nextText=following and ("下一步  "..following) or ""
    local inset=spacing.padding*scale
    local checkWidth=complete.step and (spacing.hit+spacing.tight)*scale or 0
    local metaRight=inset+checkWidth
    local reserved=T.navMetaWidth+metaRight
    local width=self.navAnchor:GetWidth()
    if T.navCount:GetText()~=stepCount or T.navCentered~=bearing or T.navHasETA~=showETA or T.navCheckWidth~=checkWidth or T.navScale~=scale or T.navReserved~=reserved or T.navWidth~=width or T.navItemHeight~=itemHeight or T.navRawTitle~=title or
        T.navRawDetail~=detail or T.navRawNext~=nextText or T.navKind~=icon or T.navNextKind~=nextIcon then
        T.navScale,T.navReserved,T.navKind,T.navNextKind=scale,reserved,icon,nextIcon
        T.navWidth,T.navItemHeight=width,itemHeight
        T.navCentered,T.navHasETA,T.navCheckWidth=bearing,showETA,checkWidth
        T.navRawTitle,T.navRawDetail,T.navRawNext=title,detail,nextText
        local boxSize=34*scale
        local left=inset+boxSize+spacing.gap*scale
        local textWidth=width-left-inset
        local function place(widget,x,y)
            widget:ClearAllPoints();widget:SetPoint("TOPLEFT",self.navFrame,"TOPLEFT",x,-y)
        end
        setHUDIcon(T.navIcon,icon)
        T.navIcon:SetShown(angle==nil)
        T.navBearing:ClearAllPoints();self.nav:ClearAllPoints()
        local y=inset
        local titleWidth=math.max(1,width-left-reserved)
        T.navTitle:SetJustifyH("LEFT");T.navTitle:SetWidth(titleWidth)
        self:FlowText(T.navTitle,title,titleWidth)
        local bandH=math.max(boxSize,T.navTitle:GetStringHeight(),self.nav:GetStringHeight(),complete.step and spacing.hit*scale or 0)
        local center=y+bandH/2
        T.navIconBox:SetSize(boxSize,boxSize);place(T.navIconBox,inset,center-boxSize/2)
        T.navIcon:SetSize(14*scale,14*scale);T.navIcon:SetPoint("CENTER")
        T.navBearing:SetSize(21*scale,21*scale);T.navBearing:SetPoint("CENTER")
        T.navBearing:SetVertexColor(unpack(hud.gold))
        self.nav:SetPoint("TOPRIGHT",self.navFrame,"TOPRIGHT",-metaRight,-center+self.nav:GetStringHeight()/2)
        self.nav:SetJustifyH("RIGHT");self.nav:SetTextColor(unpack(hud.primary))
        if complete.step then
            complete:SetSize(spacing.hit*scale,spacing.hit*scale)
            complete:ClearAllPoints();complete:SetPoint("TOPRIGHT",-inset,-center+complete:GetHeight()/2)
        end
        place(T.navTitle,left,center-T.navTitle:GetStringHeight()/2)
        y=y+bandH
        T.navETA:SetShown(showETA)
        if eta then
            y=y+spacing.tight*scale
            T.navETA:SetWidth(textWidth);place(T.navETA,left,y);y=y+T.navETA:GetStringHeight()
        end
        T.navDetail:SetText(detail or "");T.navDetail:SetShown(detail~=nil and detail~="")
        if T.navDetail:IsShown() then
            T.navDetail:SetJustifyH("LEFT")
            y=y+spacing.tight*scale
            T.navDetail:SetWidth(textWidth);self:BodyLeading(T.navDetail,1.45);self:FlowText(T.navDetail,detail,textWidth)
            place(T.navDetail,left,y);y=y+T.navDetail:GetStringHeight()
        end
        T.navCount:SetText(stepCount);T.navCount:SetShown(stepCount~="")
        T.navNext:SetText(nextText);T.navNext:SetShown(following~=nil)
        T.navRule:SetShown(following~=nil);T.navNextIcon:SetShown(following~=nil)
        if following then
            y=y+spacing.gap*scale
            T.navRule:SetColorTexture(unpack(palette.line));T.navRule:SetSize(width-2*inset,1);place(T.navRule,inset,y)
            local rowPadding=spacing.padding*scale
            local rowTop=y+1+rowPadding
            local iconSize=spacing.smallIcon*scale
            setHUDIcon(T.navNextIcon,nextIcon,true);T.navNextIcon:SetSize(iconSize,iconSize)
            local nextLeft=inset+iconSize+spacing.iconGap*scale
            local countWidth=stepCount~="" and T.navCount:GetStringWidth()+spacing.gap*scale or 0
            T.navNext:SetWidth(math.max(1,width-nextLeft-inset-countWidth))
            self:FlowText(T.navNext,nextText,T.navNext:GetWidth())
            local textHeight=T.navNext:GetStringHeight()
            local countHeight=stepCount~="" and T.navCount:GetStringHeight() or 0
            local rowHeight=math.max(iconSize,textHeight,countHeight)
            local center=rowTop+rowHeight/2
            place(T.navNextIcon,inset,center-iconSize/2)
            place(T.navNext,nextLeft,center-textHeight/2)
            T.navCount:SetPoint("TOPRIGHT",self.navFrame,"TOPRIGHT",-inset,-(center-countHeight/2))
            y=rowTop+rowHeight+rowPadding
        else
            y=y+inset
        end
        local height=y+itemHeight
        if self.navFrame:GetWidth()~=width or self.navFrame:GetHeight()~=height then
            self.navFrame:SetSize(width,height)
            self:ClampNavigation()
        end
    end
    T.navBearing:SetShown(angle~=nil)
    if angle then T.navBearing:SetRotation(-angle) end
end
