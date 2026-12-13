local _,A=...
local D=A.Dungeon
local sparklematicObjects={[142487]=true,[175084]=true,[175085]=true}

local function pvpFor(state)
    local catalog=A.PvPCatalog
    if catalog and state.clientVersion==catalog.version then return catalog.entries end
end

function D.TaskPvP(position,state,data,areaId)
    if position and position.areaOnly then areaId,position=position.sourceAreaId or areaId,nil end
    local entries=pvpFor(state)
    if not entries then return end
    local area=position and position.sourceAreaId or areaId
    for _,entry in pairs(entries) do
        for _,id in ipairs(entry.areas) do if id==area then return entry end end
    end
    local map,seen=position and position.map,{}
    while map and map>0 and not seen[map] do
        seen[map]=true
        for _,entry in pairs(entries) do
            for _,id in ipairs(entry.maps) do if id==map then return entry end end
        end
        local info=C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
        map=info and info.parentMapID
    end
end

-- Resolve the actual map or an unambiguous source area, never the quest category.
function D.TaskInstance(position,state,data,areaId)
    if position and position.areaOnly then areaId,position=position.sourceAreaId or areaId,nil end
    local catalog=A.DungeonCatalog
    if not catalog or not data.maps then return end
    local hbd=A.Navigation and A.Navigation.hbd
    if position and hbd and hbd.GetWorldCoordinatesFromZone then
        local _,_,mapId=hbd:GetWorldCoordinatesFromZone(position.x,position.y,position.map)
        if mapId then
            for _,d in pairs(catalog.entries) do if d.instanceId==mapId then return d end end
        end
    end
    local sourceArea=position and position.sourceAreaId or not position and areaId
    if sourceArea or not position then
        if not sourceArea then return end
        local instance
        for _,d in pairs(catalog.entries) do
            for _,area in ipairs(d.areas or {}) do
                if area==sourceArea then
                    if instance and instance~=d then return end
                    instance=d
                end
            end
        end
        return instance
    end
    local map,seen,instance=position.map,{},nil
    if state.inInstance and state.position and map and map==state.position.map then
        local floor=C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
        local current=catalog.entries["reference:"..tostring(state.instanceId)]
        if current and floor and floor.mapType==4 then return current end
    end
    while map and map>0 and not seen[map] do
        seen[map]=true
        -- Some dungeon areas use their outdoor entrance map; that map alone cannot identify the instance.
        for _,d in pairs(catalog.entries) do
            for _,entry in ipairs(d.entrances or {}) do if data.maps[entry[1]]==map then return end end
        end
        for _,d in pairs(catalog.entries) do
            for _,area in ipairs(d.areas or {}) do
                if data.maps[area]==map then
                    if instance and instance~=d then return end
                    instance=d
                end
            end
        end
        if instance then break end
        local info=C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
        map=info and info.parentMapID
    end
    return instance
end

-- Finish objectives in the current instance/outdoors before crossing its boundary.
function D.OrderTaskObjectives(stages,state,data)
    local first=stages[1]
    if not first or first.kind~="objective" or not A.DungeonCatalog then return end
    -- An unassociated native waypoint may describe a prerequisite to the logged objectives.
    if first.position and first.position.label=="客户端任务目标" and not first.objectiveIndex then return end
    local nearby,remaining={},{}
    local hasInstance=false
    for _,stage in ipairs(stages) do
        local instance=stage.kind=="objective" and (D.TaskInstance(stage.position,state,data,stage.areaId) or D.TaskPvP(stage.position,state,data,stage.areaId))
        hasInstance=hasInstance or not not instance
        local map=stage.position and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(stage.position.map)
        local here=stage.kind=="objective" and (state.inInstance and instance and instance.instanceId==state.instanceId or
            not state.inInstance and not instance and map and (map.mapType==2 or map.mapType==3))
        local target=here and nearby or remaining
        target[#target+1]=stage
    end
    if not hasInstance or #nearby==0 then return end
    if D.SortRunSteps and state.inInstance then
        local d=D.Catalog()["reference:"..tostring(state.instanceId)]
        if d then D.SortRunSteps(nearby,d,state) end
    end
    for _,stage in ipairs(remaining) do nearby[#nearby+1]=stage end
    local changed=false
    for i,stage in ipairs(nearby) do if stages[i]~=stage then changed=true;break end end
    if not changed then return end
    for i,stage in ipairs(nearby) do stages[i]=stage end
    return stages[1]
end

local function outdoorPoint(point,info)
    return point and (not point.areaOnly or point.sourceAreaId) and info and (info.mapType==2 or info.mapType==3)
end

function D.TaskApproach(action,state,data)
    if not action or action.startItemId or action.position and action.position.startItemId then return action end
    local questAction=action.questId and action
    local point=action.position
    local info=point and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(point.map)
    if point and point.areaOnly then
        local guide={};for k,v in pairs(action) do guide[k]=v end
        guide.position,guide.areaId=nil,point.sourceAreaId or action.areaId
        if (action.kind=="accept" or action.kind=="turnin") and point.entityId then
            guide.targetKind,guide.targetId=point.entityKind,point.entityId
        end
        if point.entityName and action.kind=="turnin" then
            guide.text="寻找「"..point.entityName.."」交付任务。"
        else
            guide.text=action.text or "按任务日志继续任务。"
        end
        if info and info.name and point.sourceAreaId then guide.text=info.name.." · "..guide.text end
        action=guide
    end
    local pvp=D.TaskPvP(action.position,state,data,action.areaId)
    if pvp then
        local weekly=action.questId==96917 and action.kind=="objective"
        if state.inInstance and state.instanceId==pvp.instanceId then
            if weekly then
                local battle={};for key,value in pairs(action) do battle[key]=value end
                battle.text="完成 3 场暗矛群岛战斗，进度以任务日志为准。"
                return battle
            end
            return action
        end
        return {kind="pvpEnter",questAction=questAction,questId=action.questId,title=action.title,
            text=(state.inInstance and "离开当前实例后，" or "").."通过游戏战场界面或战场军官排队进入「"..pvp.title.."」，"..(weekly and "完成 3 场战斗。" or "进入后继续任务。")}
    end
    local currentPvP=state.inInstance and pvpFor(state) and pvpFor(state)[state.instanceId]
    local knownOutdoor=point and (not point.areaOnly or point.sourceAreaId)
    if currentPvP and knownOutdoor then
        return {kind="pvpLeave",questAction=questAction,questId=action.questId,title=action.title,
            text="离开「"..currentPvP.title.."」后，"..(action.kind=="turnin" and "前往任务交付者交付任务。" or "继续野外任务。")}
    end
    if not A.DungeonCatalog then return action end
    local instance=D.TaskInstance(action.position,state,data,action.areaId)
    if not instance and state.inInstance and outdoorPoint(point,info) then
        local destination=point.entityName or info.name or "任务目的地"
        if point.entityName and info.name then destination=info.name.."的"..point.entityName end
        return {kind="dungeonLeave",questAction=questAction,questId=action.questId,title=action.title,siteName=info.name,
            text="离开当前副本后，前往"..destination..(action.kind=="turnin" and "交付任务。" or "继续任务。")}
    end
    if not instance then return action end
    local contact,encounter
    if action.questId and data.QuestContact and (action.kind=="accept" or action.kind=="turnin") then
        contact=data:QuestContact(action.questId,action.kind=="accept" and "startedBy" or "finishedBy",state)
        encounter=contact and contact.entityKind=="npc" and data.summonedContacts and data.summonedContacts[contact.entityId]
        if encounter and encounter.instance~=instance.instanceId then encounter=nil end
    end
    if state.inInstance and state.instanceId==instance.instanceId then
        if encounter and (not action.position or action.position.sourceKind=="encounter") then
            local inside={};for key,value in pairs(action) do inside[key]=value end
            inside.targetKind,inside.targetId=contact.entityKind,contact.entityId
            inside.siteName,inside.roomName=encounter.room,encounter.room
            inside.text=encounter.hint..(action.kind=="accept" and "在此接取任务。" or "在此交付任务。")
            return inside
        end
        if action.position then return action end
        local inside={};for k,v in pairs(action) do inside[k]=v end
        if instance.instanceId==189 and (action.questId==79946 or action.questId==79963 or action.questId==79970) then
            inside.siteName="血色修道院 · 大教堂"
            inside.text="在血色修道院大教堂内找到艾奥纳斯，"..(action.kind=="accept" and "接取任务。" or
                action.kind=="turnin" and "交付任务。" or action.questId==79963 and "将他的生命值恢复至全满。" or "与他交谈。")
            return inside
        end
        inside.siteName=instance.title
        inside.text="在"..instance.title.."内，"..(action.text or "按任务日志继续任务。")
        if contact and contact.entityName then
            inside.targetKind,inside.targetId=contact.entityKind,contact.entityId
            local object=contact.entityKind=="object"
            local room=object and sparklematicObjects[contact.entityId] and "清洁区" or "内"
            inside.text="在"..instance.title..room.."，"..(object and "使用" or "找到").."「"..contact.entityName.."」"..
                (action.kind=="accept" and "接取任务。" or "交付任务。")
            if room=="清洁区" then
                inside.roomName=room
                if action.sameMachine then inside.text="继续使用清洁区的同一台「"..contact.entityName.."」接取后续任务。"
                else inside.text=inside.text.."从齿轮大厅上层走西南通道，岔路向北下楼。" end
            end
        end
        return inside
    end
    if state.inInstance then
        return {kind="dungeonLeave",questAction=questAction,questId=action.questId,title=action.title,siteName=instance.title,
            text="目标位于"..instance.title.."，先离开当前副本，再前往入口。"}
    end
    if state.instanceEntryError then
        return {kind="dungeonBlocked",questId=action.questId,title=action.title,
            text=state.instanceEntryError.."；可在副本页重新检查。"}
    end
    local nearest,best,fastest,bestSeconds
    for _,entry in ipairs(instance.entrances or {}) do
        local entryMap=data.maps[entry[1]]
        if entryMap and entryMap>0 then
            local point={map=entryMap,x=entry[2]/100,y=entry[3]/100,label=instance.title.."入口"}
            local distance=A.Navigation and A.Navigation:Distance(state.position,point,true)
            if not nearest or distance and (not best or distance<best) then nearest,best=point,distance end
            if #instance.entrances>1 and A.Flights and A.Flights.Routes then
                for _,route in ipairs(A.Flights.Routes(state.position,point,state,A.Navigation) or {}) do
                    if not bestSeconds or route.seconds<bestSeconds then fastest,bestSeconds=point,route.seconds end
                end
            end
        end
    end
    local hint,door
    if encounter and encounter.entrance and data.maps[encounter.entrance[1]] then
        local entry=encounter.entrance
        door={map=data.maps[entry[1]],x=entry[2]/100,y=entry[3]/100,label="厄运之槌西区入口附近",approximate=true}
        hint="从菲拉斯的厄运之槌西区入口进入，前往庭院找特迪斯·扭木。"
    elseif D.RunEntrance then
        hint,door=D.RunEntrance(instance,state,action,data)
    end
    nearest=door or fastest or nearest
    return {kind="dungeonEnter",questAction=questAction,questId=action.questId,title=action.title,position=nearest,siteName=instance.title,
        text=hint or instance.entryHint or "前往"..instance.title.."入口，进入副本后继续任务。"}
end

function D.TaskEntryIssue(choice,state,data,options)
    if state.locked~=choice.questId and not state.preparingQuest and not state.taskBatch then
        for _,stage in ipairs(choice.stages or choice.actions) do
            local pvp=D.TaskPvP(stage.position,state,data,stage.areaId)
            if pvp and not (state.inInstance and state.instanceId==pvp.instanceId) then
                return "任务需要进入「"..pvp.title.."」；可手动选择后排队进入。"
            end
        end
    end
    if state.instanceEntryError then
        local approach=D.TaskApproach(choice.actions[1],state,data)
        if approach.kind=="dungeonBlocked" then return approach.text end
    end
    if not options or options.dungeons~=false or state.locked==choice.questId or state.preparingQuest or
        state.taskBatch or choice.currentInstance then return end
    -- Check the remaining journey, so an outdoor giver cannot bypass the preference.
    for _,stage in ipairs(choice.stages or choice.actions) do
        local instance=D.TaskInstance(stage.position,state,data,stage.areaId)
        if instance and not (state.inInstance and state.instanceId==instance.instanceId) then
            return "已关闭副本建议；可手动选择此任务继续。"
        end
    end
end

function D.Catalog()
    local catalog=A.DungeonCatalog
    return catalog and catalog.entries or {}
end

-- Follow prerequisite edges backwards from confirmed dungeon steps. Category,
-- breadcrumb and next-in-chain links alone do not establish a requirement.
local function prerequisiteLabels(index,state,data)
    local labels={}
    local function matches(id)
        local q=data:GetQuest(id)
        return q and not (q.taskFacts and q.taskFacts.hidden=="retired") and
            A.Eligibility.InMask(q.requiredRaces,state.raceMask) and A.Eligibility.InMask(q.requiredClasses,state.classMask)
    end
    for _,d in pairs(D.Catalog()) do
        local seen={}
        local function visit(id,optional,root)
            if not matches(id) then return end
            local rank=optional and 1 or 2
            if not root then
                local names=labels[id] or {}
                labels[id]=names
                names[d.title]=math.max(names[d.title] or 0,rank)
            end
            if (seen[id] or 0)>=rank then return end
            seen[id]=rank
            for _,edge in ipairs(index.incoming[id] or {}) do
                local kind=edge.kind
                if kind=="all" or kind=="any" or kind=="alternative" or kind=="parent" or kind=="opens" then
                    local choice=kind=="alternative"
                    if kind=="any" then choice=#data:GetQuest(id).preQuestSingle>1 end
                    if kind=="all" and not edge.exact then
                        local parent=data:GetQuest(edge.from)
                        choice=parent and next(parent.exclusiveTo or {})~=nil
                    end
                    visit(edge.from,optional or choice)
                end
            end
        end
        for id,kind in pairs(d.quests[state.faction] or {}) do
            if kind=="preparation" then visit(id,false)
            elseif (kind=="inside" or kind=="alternative") and index.incoming[id] then
                visit(id,kind=="alternative",true)
            end
        end
        if d.instanceId==189 then
            for id in pairs(data.cathedralSteps or {}) do visit(id,false,true) end
        end
    end
    for id,names in pairs(labels) do
        local list={}
        for name,rank in pairs(names) do list[#list+1]=name..(rank==1 and "（可选）" or "") end
        table.sort(list)
        labels[id]=#list>0 and ("副本前置 · "..table.concat(list,"、")) or nil
    end
    return labels
end

function D.PrerequisiteLabel(id,state,data)
    local index=data and data.chainIndex
    if not id or not index or not index.incoming or not state or not state.faction then return end
    local cache=index.dungeonPrerequisites
    if not cache or cache.faction~=state.faction or cache.race~=state.raceMask or cache.class~=state.classMask then
        cache={faction=state.faction,race=state.raceMask,class=state.classMask,labels=prerequisiteLabels(index,state,data)}
        index.dungeonPrerequisites=cache
    end
    return cache.labels[id]
end

local function taskRow(id,relation,state,data,localObjectives,deferGear)
    local active=state.quests[id]
    local q=data:GetQuest(id,state) or active and {id=id,title=active.title,questLevel=active.level}
    if q and (active or A.Eligibility.InMask(q.requiredRaces,state.raceMask)==true and
        A.Eligibility.InMask(q.requiredClasses,state.classMask)==true) then
        local status=A.State.Status(state,id)
        local allowed,reason=A.Eligibility.Check(q,state,data)
        local group=status=="ready" and 1 or status=="active" and 2 or
            status=="turnedIn" and not q.repeatable and 5 or allowed and 3 or 4
        local point,unavailable,pickupItem,areaId,objectiveIndex
        if allowed then point,unavailable,pickupItem=data:Target(q,state) end
        areaId=pickupItem and pickupItem.areaId
        if allowed and not areaId and not point and not unavailable and data.UnmappedTargetArea then
            local area,index=data:UnmappedTargetArea(q,state)
            if D.TaskInstance(nil,state,data,area) then areaId,objectiveIndex=area,index end
        end
        local preparation=not allowed and group~=5 and A.Chains and A.Chains.Preparation and A.Chains.Preparation(id,data,state)
        local recipient,recipientPoint
        if active then
            recipientPoint=data:Target(q,{position=state.position,faction=state.faction,completed=state.completed,quests={[id]={ready=true}}})
            recipient=data.Recipient and data:Recipient(q,recipientPoint) or recipientPoint
        end
        local key=recipient and recipient.entityId and (recipient.entityKind..":"..recipient.entityId)
        local rewards={}
        if not deferGear and group~=5 and A.Gear and A.Gear.TaskBenefits then A.Gear.TaskBenefits(rewards,q,state,data) end
        return {id=id,title=q.title,group=group,allowed=allowed,reason=reason,position=point,areaId=areaId,pickupItem=pickupItem,
            objectiveIndex=point and point.objectiveIndex or objectiveIndex,insideObjectives=localObjectives[id],
            xp=group~=5 and A.TaskGuide and A.TaskGuide.XP(q,state.level,state) or nil,
            gear=rewards.gear,gearSources=rewards.gearSources,
            requireCheck=not active and (unavailable or q.taskFacts and q.taskFacts.hidden and not A.Eligibility.ConfirmedAt(id,state,point)) or nil,
            lowValue=group~=5 and A.TaskGuide and A.TaskGuide.LowValue(q,state,data) or nil,
            recipientPoint=recipientPoint,relation=relation,recipient=key,recipientName=recipient and recipient.entityName,
            status=group==1 and "可交付" or group==2 and "已接取" or group==3 and "未接取" or group==5 and "已交付" or "未接取",
            questLevel=q.questLevel,preparation=preparation and #preparation>0 and preparation or nil}
    end
end

local function taskOrder(a,b)
    if a.group~=b.group then return a.group<b.group end
    if (a.recipient or "")~=(b.recipient or "") then return (a.recipient or "")<(b.recipient or "") end
    return a.id<b.id
end

-- A next-in-chain link orders the cards when both ends are offered. Explicit
-- prerequisites and the character's quest log take precedence over that hint.
local function currentSteps(rows,state,data)
    local byId,linked,later={},{},{}
    local kinds={all=true,any=true,parent=true,opens=true,next=true,alternative=true}
    for _,row in ipairs(rows) do
        local id=row.id
        byId[id]=row
        local q=data:GetQuest(id) or {}
        local successor=q.nextQuestInChain or 0
        if successor>0 and successor~=id then
            linked[id],linked[successor]=true,true
            if row.group<=3 and not state.completed[id] then later[successor]=true end
        end
        for _,deps in pairs({q.preQuestGroup,q.preQuestSingle,{q.parentQuest,q.availableStartingWith}}) do
            for _,dep in pairs(deps) do
                if dep~=0 then linked[id],linked[math.abs(dep)]=true,true end
            end
        end
    end
    local result,seen={},{}
    local function add(row)
        if row and not seen[row.id] then seen[row.id]=true;result[#result+1]=row end
    end
    local index=data.chainIndex
    for _,row in ipairs(rows) do
        local q=data:GetQuest(row.id) or {}
        local inChain=linked[row.id] or row.relation=="preparation"
        if not inChain and index and (row.group>=4 or state.completed[row.id]) then
            for _,edges in pairs({index.outgoing[row.id],index.incoming[row.id]}) do
                for _,edge in ipairs(edges) do if kinds[edge.kind] then inChain=true;break end end
            end
        end
        local explicit=#(q.preQuestGroup or {})>0 or #(q.preQuestSingle or {})>0 or
            (q.parentQuest or 0)>0 or (q.availableStartingWith or 0)>0
        local currentPickup=row.group==3 and not (inChain and state.completed[row.id]) and (explicit or not later[row.id])
        if row.group<=2 or currentPickup then
            add(row)
        elseif row.group==4 and (inChain or row.preparation) then
            local steps=A.Chains.Preparation(row.id,data,state,true)
            for _,id in ipairs(steps) do
                if id~=row.id and not seen[id] then
                    add(byId[id] or taskRow(id,"preparation",state,data,{},true))
                end
            end
        elseif not inChain and row.group>=4 then add(row) end
    end
    table.sort(result,taskOrder)
    return result
end

-- This encounter moved outside Razorfen Downs. Older logs and saved runs
-- can still list it under the instance.
local function outsideInstance(d,id)
    -- Dalaran city quests can also carry the same header as the instance.
    return d.instanceId==129 and id==93604 or
        d.instanceId==2959 and (id==96609 or id==96812 or id==96603)
end

function D.Tasks(d,state,data,targets,deferGear,withSteps)
    targets=targets or {}
    local refs={}
    for id,kind in pairs(d.quests[state.faction] or {}) do refs[id]=kind end
    for _,area in ipairs(d.areas or {}) do
        for _,id in ipairs(data.byArea and data.byArea[area] or {}) do refs[id]=refs[id] or "category" end
    end
    if state.taskBatch and state.taskBatch.id==d.id then
        for id in pairs(state.taskBatch.baselines) do refs[id]=refs[id] or "selected" end
    end
    local localObjectives={}
    for id,active in pairs(state.quests) do
        if active.header and active.header==d.title then refs[id]=refs[id] or "category" end
        -- One quest can span several maps; its nearest objective alone cannot establish dungeon membership.
        local goals=active.objectives or {}
        if state.inInstance and state.instanceId==d.instanceId and not active.ready and data.ObjectiveTargets and
            (#goals>1 or goals[1] and (goals[1].type=="item" or goals[1].targetKind=="item")) then
            local q=data:GetQuest(id,state) or {id=id,title=active.title}
            local points={}
            for _,point in ipairs(data:ObjectiveTargets(q,state)) do
                if point.objectiveIndex then points[point.objectiveIndex]=point end
            end
            for index,objective in ipairs(goals) do
                if not objective.finished then
                    local point=points[index]
                    local area=not point and data.UnmappedTargetArea and data:UnmappedTargetArea(q,state,index)
                    local localGoal=D.TaskInstance(point,state,data,area)==d
                    -- A quest filed under an outdoor zone can have an unlocated boss drop.
                    if not localGoal and (not point or point.approximate or point.areaOnly) and D.WalkCue then
                        local loot=D.WalkCue(d,state,{kind="objective",questId=id,objectiveIndex=index})
                        if loot and loot.lootEncounter then point,area,localGoal=nil,d.areas[1],true end
                    end
                    if localGoal then
                        local hits=localObjectives[id] or {}
                        hits[index]=true
                        local cue=D.RunCue and D.RunCue(d,state,{kind="objective",questId=id,position=point,objectiveIndex=index})
                        local rank=cue and cue.rank
                        if not hits.first or rank and (not hits.rank or rank<hits.rank) then
                            hits.first,hits.point,hits.area,hits.rank=index,point,area,rank
                        end
                        localObjectives[id]=hits;refs[id]=refs[id] or "inside"
                    end
                end
            end
        end
        if not refs[id] then
            local instance=targets[id]
            if instance==nil then
                local q=data:GetQuest(id) or {id=id,title=active.title,questLevel=active.level}
                local position=data:Target(q,state)
                local area=not position and data.UnmappedTargetArea and data:UnmappedTargetArea(q,state)
                instance=D.TaskInstance(position,state,data,area)
                targets[id]=instance or false
            end
            if instance and instance.instanceId==d.instanceId then refs[id]="inside" end
        end
    end
    local rows={}
    for id,relation in pairs(refs) do
        local row=not outsideInstance(d,id) and taskRow(id,relation,state,data,localObjectives,deferGear)
        if row then rows[#rows+1]=row end
    end
    table.sort(rows,taskOrder)
    if withSteps then return rows,currentSteps(rows,state,data) end
    return rows
end

function D.CanContinueTask(row)
    return row~=nil and (row.allowed and (row.position~=nil or row.areaId~=nil or row.insideObjectives~=nil or row.pickupItem and row.pickupItem.held) or row.preparation~=nil)
end

local function belongsInTrip(row,state)
    return row.relation~="followup" and not row.lowValue and not row.requireCheck and
        (row.allowed and state.quests[row.id]~=nil or D.CanContinueTask(row))
end

-- The entrance notice and the region page must agree on the current prerequisite,
-- including chains catalogued under a different zone.
local function outdoorSteps(rows,steps,state,data,visit)
    local required={}
    for _,row in ipairs(rows) do
        if belongsInTrip(row,state) then
            if row.relation=="preparation" then required[row.id]=true end
            for _,id in ipairs(row.preparation or {}) do required[id]=true end
        end
    end
    local first,pickup,direct
    for _,row in ipairs(steps) do
        local p=row.position
        if row.relation~="followup" and row.allowed and not row.requireCheck and p and not p.areaOnly and
            not D.TaskInstance(p,state,data,row.areaId) and not D.TaskPvP(p,state,data,row.areaId) then
            local pre=required[row.id] and row.relation~="inside"
            if pre then first=first or row end
            if row.group==3 and not row.lowValue and not state.completed[row.id] then
                local q=data:GetQuest(row.id,state)
                if q and (next(q.preQuestGroup or {}) or next(q.preQuestSingle or {})) then pickup=pickup or row end
                local areas=A.DungeonCatalog.objectiveAreas
                if q and not q.repeatable and (row.relation=="inside" or areas and areas[row.id]) then direct=direct or row end
            end
            if visit and (pre or not row.lowValue and (row.group<=2 or not state.completed[row.id])) then visit(row,pre) end
        end
    end
    return first or pickup or direct,first~=nil
end

function D.EntrancePreparation(d,state,data)
    local rows,steps=D.Tasks(d,state,data,nil,true,true)
    return outdoorSteps(rows,steps,state,data)
end

-- Index optional stops separately: never put a remote dungeon in the user's
-- outdoor queue or count its XP twice in the geographic quest catalogue.
local function regionStops(maps,d,rows,state,data,appropriate)
    local gates,localStops={},{}
    local function gate(area)
        local map=data.maps and data.maps[area]
        if map then gates[map]=true end
    end
    gate(d.entryArea)
    for _,entry in ipairs(d.entrances or {}) do gate(entry[1]) end
    local function add(map,row,pre,remote,inside)
        if not map then return end
        local list=maps[map] or {}
        maps[map]=list
        list[#list+1]={dungeonId=d.id,title=d.title,row=row,pre=pre,remote=remote,inside=inside,gate=gates[map]}
    end
    local steps=currentSteps(rows,state,data)
    local function eligible(row)
        return state.quests[row.id] or appropriate
    end
    local nextRow,pre=outdoorSteps(rows,steps,state,data,function(row,required)
        if not eligible(row) then return end
        local map=row.position.map
        if map then localStops[map]=true;add(map,row,required) end
    end)
    local inside
    for _,row in ipairs(steps) do
        if row.allowed and row.group==2 and D.TaskInstance(row.position,state,data,row.areaId)==d then
            inside=row;break
        end
    end
    for map in pairs(gates) do
        if nextRow and eligible(nextRow) and nextRow.position.map~=map and (pre or not localStops[map]) then
            add(map,nextRow,pre,true)
        elseif not localStops[map] and inside then add(map,inside,false,false,true) end
    end
    return steps
end

local function regionRank(x)
    if x.inside then return 6 end
    if not x.remote and x.row.group==1 then return 1 end
    if x.gate and x.pre then return x.remote and 3 or 2 end
    if x.remote then return 7 end
    return x.pre and 4 or 5
end

local function regionOrder(a,b)
    local x,y=regionRank(a),regionRank(b)
    if x~=y then return x<y end
    if a.dungeonId~=b.dungeonId then return a.dungeonId<b.dungeonId end
    return taskOrder(a.row,b.row)
end

local function levelingPenalty(low)
    return low and (low.obsolete or low.distant)
end

-- Report task rewards separately from dungeon kills and future prerequisite rewards.
function D.TaskRewards(rows,baselines,choices)
    local result={count=0,xp=0,unknownXP=0,ready=0,active=0,prepare=0,blocked=0,excluded=0,upgrades=0}
    local seen,byId={},{}
    for _,choice in ipairs(choices or {}) do byId[choice.questId]=choice end
    for _,row in ipairs(rows) do
        if not seen[row.id] and row.group~=5 and (not baselines or baselines[row.id]~=nil) then
            seen[row.id]=true
            local choice=byId[row.id]
            local low=row.lowValue
            if baselines and levelingPenalty(low) then low=nil end
            if row.relation=="followup" or low or choice and choice.lowValue then result.excluded=result.excluded+1
            elseif not row.requireCheck and (D.CanContinueTask(row) or baselines and row.allowed and row.group<=2) then
                result.count=result.count+1
                if row.xp==nil then result.unknownXP=result.unknownXP+1 else result.xp=result.xp+row.xp end
                if row.group==1 then result.ready=result.ready+1
                elseif row.group==2 then result.active=result.active+1
                elseif row.preparation then result.prepare=result.prepare+1 end
                if row.gear then result.upgrades=result.upgrades+1 end
            else result.blocked=result.blocked+1 end
        end
    end
    return result
end

-- Compare a complete, currently executable trip. Do not borrow locked
-- follow-up XP. Unknown exits or rewards leave the catalogue ranking intact.
function D.ProjectTrip(d,rows,entry,state,data,options,run)
    if not (run and entry and state.position and A.Progression) or state.level>=60 then return end
    local s={}
    for k,v in pairs(state) do s[k]=v end
    s.now=state.now or 0
    local start=s.now
    local pickups,returns,inside={},{},{}
    for _,row in ipairs(rows) do
        local q=data:GetQuest(row.id,state)
        if not q or row.xp==nil then return end
        if row.group==3 then
            local instance=D.TaskInstance(row.position,s,data,row.areaId)
            if instance and instance~=d then return end
            if not instance then
                if not row.position or row.position.areaOnly then return end
                pickups[#pickups+1]={point=row.position}
            end
        elseif row.group==2 and D.TaskInstance(row.position,s,data,row.areaId)~=d then
            return -- an outdoor objective or another wing still has to be priced
        end
        local dest=row.recipientPoint
        local context=setmetatable({quests={[row.id]={ready=true}}},{__index=state})
        if not dest then dest=data:Target(q,context) end
        local area=not dest and data.UnmappedTargetArea and data:UnmappedTargetArea(q,context)
        local instance=D.TaskInstance(dest,s,data,area)
        local stop={point=dest,q=q}
        if instance==d then inside[#inside+1]=stop
        elseif instance or not dest or dest.areaOnly then return
        else returns[#returns+1]=stop end
    end
    local total=0
    local function credit(xp)
        if s.level==60 then return true end
        total=total+xp
        local nextLevel=A.Progression.Advance(s,xp)
        s.level,s.xp,s.maxXP=nextLevel.level,nextLevel.xp,nextLevel.maxXP
        if nextLevel.level==60 then total=A.CombatXP.UsableXP(state,total) end
        return not nextLevel.uncertain
    end
    local function turnin(stop)
        local xp=s.level>=60 and 0 or A.TaskGuide.XP(stop.q,s.level,state)
        return xp and credit(xp)
    end
    local origin=state.position
    local function visit(stops)
        while #stops>0 do
            local best,index
            for i,stop in ipairs(stops) do
                if A.Flights and A.Flights.Routes then
                    for _,leg in ipairs(A.Flights.Routes(origin,stop.point,s,A.Navigation) or {}) do
                        if not best or leg.seconds<best.seconds then best,index=leg,i end
                    end
                else
                    local time=A.Travel.Walk(origin,stop.point,s,A.Navigation)
                    if time and (not best or time<best.seconds) then best,index={seconds=time},i end
                end
            end
            if not best then return end
            local stop=table.remove(stops,index)
            origin=stop.point
            s.now=s.now+best.seconds
            s.hearthReady=best.hearthReady or s.hearthReady
            if stop.q and not turnin(stop) then return end
        end
        return true
    end
    if not visit(pickups) or not visit({{point=entry}}) then return end
    local approach=s.now-start
    local wait=D.GroupStatus(d,state) and 0 or math.max(0,(options.waitMinutes or 0)*60-approach)
    s.now=s.now+wait+run.seconds
    local kills=run.xp+A.CombatXP.Bonus(run.xp,state.restedBonus)
    if not credit(kills) then return end
    kills=total
    for _,stop in ipairs(inside) do if not turnin(stop) then return end end
    if not visit(returns) then return end
    local seconds=s.now-start
    return {xp=total,killXP=kills,questXP=total-kills,wait=wait,approach=approach,
        seconds=seconds,returnTime=seconds-approach-wait-run.seconds,estimated=run.estimated,
        rate=A.TaskGuide.RouteRate(state,seconds,total,run.xp)}
end

-- Recommend a task group before the player opens the dungeon tab.
function D.SuggestTaskBatch(state,data,options)
    if not options.dungeons or state.inInstance or state.taskBatch or state.gearTarget then return end
    local candidates,targets,regions,openings={},{},{},{}
    for _,d in pairs(D.Catalog()) do
        if d.reference then
            local range=A.DungeonCatalog.recommendedLevels and A.DungeonCatalog.recommendedLevels[d.instanceId]
            local below=range and state.level<range[1]
            local above=range and state.level>range[2]
            local entryLevel=A.DungeonCatalog.entryLevels and A.DungeonCatalog.entryLevels[d.instanceId] or d.minLevel
            local entryLocked=entryLevel and state.level<entryLevel
            local early=below or entryLocked
            local rows,current={},{}
            local ongoing=false
            local all=D.Tasks(d,state,data,targets,state.regionTarget~=nil)
            local steps=regionStops(regions,d,all,state,data,not above and (not below or state.level>=range[1]-2))
            -- An alert is a choice, never a route override. Reuse the classified
            -- rows even when a manual region keeps this run out of the ranking.
            if range and state.level==math.max(range[1],entryLevel or 0) and not above and not state.instanceEntryError then
                local pickups,eligible={},{}
                for _,row in ipairs(all) do
                    if belongsInTrip(row,state) then
                        eligible[row.id]=true
                        for _,id in ipairs(row.preparation or {}) do eligible[id]=true end
                    end
                end
                for _,row in ipairs(steps) do
                    if eligible[row.id] and row.group==3 and not state.completed[row.id] and belongsInTrip(row,state) then
                        pickups[#pickups+1]=row
                    end
                end
                if #pickups>0 then
                    openings[#openings+1]={dungeonId=d.id,title=d.title,rewards=D.TaskRewards(pickups),
                        low=range[1],high=range[2]}
                end
            end
            -- An explicit region has its own route. Only collect hints for the map and HUD.
            for _,row in ipairs(not state.regionTarget and all or {}) do
                if row.relation~="followup" and not row.lowValue and not row.requireCheck and row.group~=5 and D.CanContinueTask(row) then
                    local later=row.group~=1 and (row.questLevel or state.level)>state.level+2
                    local prepare=false
                    for _,id in ipairs(row.preparation or {}) do
                        local q=data:GetQuest(id,state)
                        if q and ((state.quests[id] or {}).ready or (q.questLevel or state.level)<=state.level+2) then
                            local point=early and data:Target(q,state)
                            if not early or point and not D.TaskInstance(point,state,data) then
                                prepare=true
                                if state.quests[id] then ongoing=true;break end
                            end
                        end
                    end
                    local destination=(early or row.group==1) and D.TaskInstance(row.position,state,data,row.areaId)
                    local insideDelivery=row.group==1 and destination and destination.instanceId==d.instanceId
                    if prepare or (not later and not row.preparation and
                        (not early or not destination or insideDelivery and not entryLocked)) then
                        rows[#rows+1]=row
                        if row.group==2 then ongoing=true end
                        -- Rank only tasks ready to do inside; locked rewards and outdoor hand-ins do not justify a run.
                        if (not early or insideDelivery) and not row.preparation and row.relation~="preparation" and
                            (row.group~=1 or insideDelivery) then
                            current[#current+1]=row
                        end
                    end
                end
            end
            local rewards=D.TaskRewards(rows)
            local available=D.TaskRewards(current)
            if rewards.count>rewards.ready or available.count>0 then
                local entry=D.TaskApproach({kind="dungeonEnter",title=d.title,areaId=d.areas[1]},state,data)
                local seconds
                if entry.position then
                    if A.Flights then
                        for _,route in ipairs(A.Flights.Routes(state.position,entry.position,state,A.Navigation) or {}) do
                            if not seconds or route.seconds<seconds then seconds=route.seconds end
                        end
                    else seconds=A.Travel.Walk(state.position,entry.position,state,A.Navigation) end
                end
                local preparationOnly=available.count==0
                local xp=not preparationOnly and available.unknownXP==0 and available.xp or nil
                local entryMap=entry.position and entry.position.map or data.maps and data.maps[d.entryArea]
                local nearby=entryMap~=nil and state.position~=nil and entryMap==state.position.map
                local lastRecommendedLevel=range~=nil and state.level==range[2] and state.level<60 and available.count>available.ready
                local priority,recommendation=1,"当前可做"
                if early then
                    priority=3
                    recommendation=(preparationOnly and "先做准备" or "本内可交")..
                        (below and " · 推荐"..range[1].."级起" or " · "..entryLevel.."级可进入")
                elseif above then priority,recommendation=4,"补做剩余任务"
                elseif preparationOnly then
                    if not (ongoing and nearby) then priority=2 end
                    recommendation="先做准备"
                elseif available.count==available.ready and not (ongoing and nearby) then
                    priority,recommendation=2,"顺路进本交付"
                elseif ongoing or available.ready>0 then recommendation="继续任务线"
                elseif lastRecommendedLevel then recommendation="推荐至"..range[2].."级"
                end
                local run=not early and not above and not preparationOnly and available.count>available.ready and
                    A.CombatXP and A.CombatXP.Run(state,d.instanceId)
                local combatXP=run and run.xp+A.CombatXP.Bonus(run.xp,state.restedBonus)
                local trip=run and D.ProjectTrip(d,current,entry.position,state,data,options,run)
                candidates[#candidates+1]={killXP=combatXP,trip=trip,runRate=trip and trip.rate,
                    id=d.id,kind="dungeon",reference=true,dungeonId=d.id,title=d.title,
                    requiresAcceptance=true,actions={entry},rewards=rewards,remainingXP=xp,
                    priority=priority,ongoing=ongoing or available.ready>0,nearby=nearby,recommendation=recommendation,
                    availableRewards=available,availableTasks=available.count,lastRecommendedLevel=lastRecommendedLevel,
                    timing={seconds=seconds}}
            end
        end
        coroutine.yield()
    end
    for _,list in pairs(regions) do table.sort(list,regionOrder) end
    table.sort(candidates,function(a,b)
        if a.priority~=b.priority then return a.priority<b.priority end
        if a.ongoing~=b.ongoing then return a.ongoing end
        if a.nearby~=b.nearby then return a.nearby end
        if a.lastRecommendedLevel~=b.lastRecommendedLevel then return a.lastRecommendedLevel end
        -- Entrance travel does not measure time spent completing tasks inside.
        if a.availableRewards.xp~=b.availableRewards.xp then return a.availableRewards.xp>b.availableRewards.xp end
        local aa,bb=a.timing.seconds or math.huge,b.timing.seconds or math.huge
        if aa~=bb then return aa<bb end
        return tostring(a.id)<tostring(b.id)
    end)
    -- Compare measured runs within the same eligibility tier. Keep the catalog order for missing samples.
    local first=candidates[1]
    if first and first.runRate then
        local best=1
        for i,c in ipairs(candidates) do
            if c.priority==first.priority and c.ongoing==first.ongoing and c.nearby==first.nearby and
                c.lastRecommendedLevel==first.lastRecommendedLevel and c.runRate and c.runRate>candidates[best].runRate then best=i end
        end
        if best>1 then table.insert(candidates,1,table.remove(candidates,best)) end
    end
    table.sort(openings,function(a,b)
        if a.rewards.count~=b.rewards.count then return a.rewards.count>b.rewards.count end
        return a.dungeonId<b.dungeonId
    end)
    return candidates[1],candidates,regions,openings
end

function D:ContinueTask(d,id,currentOnly)
    if not A.ready or A.refreshAt then return false,"任务状态正在更新" end
    local rows,steps=D.Tasks(d,A.state,A.Data,nil,true,currentOnly)
    for _,row in ipairs(steps or rows) do
        if row.id==id then
            if not row.allowed and not row.preparation then return false,row.reason end
            if not D.CanContinueTask(row) then return false,"请先查看任务说明确认目的地" end
            local paused=A.char.paused;A.char.paused=false
            if currentOnly and A.state.inInstance and A.state.instanceId==d.instanceId and row.group==2 and
                (row.insideObjectives or D.TaskInstance(row.position,A.state,A.Data,row.areaId)==d) then
                local step={kind="objective",questId=id,title=row.title,position=row.position,areaId=row.areaId,
                    objectiveIndex=row.objectiveIndex,text="按副本任务目标继续。"}
                local localGoal=row.insideObjectives
                if localGoal then
                    step.position,step.areaId,step.objectiveIndex=localGoal.point,localGoal.area,localGoal.first
                end
                local cue=D.RunCue and D.RunCue(d,A.state,step)
                if cue and cue.text then step.text=cue.text end
                if A.Navigation:Navigate(step) then return true end
                A.char.paused=paused
                return false,"当前目标已变化，请查看最新任务步骤"
            end
            local ok,why=A.Selection:LockQuest(id)
            if not ok then A.char.paused=paused end
            return ok,why
        end
    end
    return false,"当前角色没有这项关联任务"
end


function D.ValidTaskBatch(batch)
    if type(batch)~="table" or (type(batch.id)~="string" and type(batch.id)~="number") or
        type(batch.baselines)~="table" or (batch.waiting~=nil and type(batch.waiting)~="boolean") or
        (batch.returning~=nil and type(batch.returning)~="boolean") or
        (batch.handinsOnly~=nil and type(batch.handinsOnly)~="boolean") or
        (batch.exitOnly~=nil and type(batch.exitOnly)~="boolean") or
        (batch.entered~=nil and type(batch.entered)~="boolean") then return false end
    if type(batch.id)=="string" and (#batch.id==0 or #batch.id>128) or
        type(batch.id)=="number" and (batch.id<=0 or batch.id>=math.huge or batch.id%1~=0) then return false end
    local count=0
    for id,n in pairs(batch.baselines) do
        if type(id)~="number" or id<=0 or id>=2147483648 or id%1~=0 or
            type(n)~="number" or n<0 or n>=math.huge or n%1~=0 then return false end
        count=count+1
        if count>512 then return false end
    end
    return count>0 or batch.returning==true
end

-- A sample covers this whole task trip, including preparation, travel and delivery.
-- It lives only for this login; reloading must not turn a partial trip into a full sample.
function D:UpdateTaskActivity(state)
    local sample=self.taskActivity
    if not sample then return end
    if sample.batch~=A.char.taskBatch or A.settings.learn==false then self.taskActivity=nil;return end
    local grouped=(state.groupSize or 1)>1
    if state.dead or UnitIsAFK("player") or A.char.paused or A.Navigation.manual or
        sample.grouped and not grouped then sample.valid=false end
    sample.grouped=sample.grouped or grouped
    if state.inInstance then
        if state.instanceId~=sample.instance or sample.difficulty and sample.difficulty~=state.difficulty then
            sample.valid=false
        elseif not sample.difficulty then
            sample.difficulty=state.difficulty
            sample.key=sample.key..":"..tostring(state.difficulty)
        end
    end
end

function D:FinishTaskActivity()
    local batch,sample=A.char.taskBatch,self.taskActivity
    self.lastTaskTrip={id=batch.id}
    if sample and sample.batch==batch and sample.valid and sample.difficulty and A.settings.learn~=false then
        local seconds=GetTime()-sample.started
        if seconds>0 then
            A.char.samples=A.char.samples or {}
            A.State.Observe(A.char.samples,sample.key,seconds/60)
            if A.char.samples[sample.key] then A.char.samples[sample.key].unit="minutes" end
            self.lastTaskTrip.seconds=seconds
        end
    end
    self.taskActivity=nil
end

function D:TaskActivityText(id)
    local sample=self.taskActivity
    if sample and sample.batch==A.char.taskBatch and sample.batch.id==id then
        local text=string.format("本次行程 %.1f 分钟",math.max(0,GetTime()-sample.started)/60)
        local previous=sample.difficulty and (A.char.samples or {})[sample.key]
        if previous then text=text..string.format(" · 同组历史平均 %.1f 分钟",previous.mean) end
        return text
    end
    local last=self.lastTaskTrip
    if last and last.id==id then
        return "本次行程已结束，已恢复自动路线"..(last.seconds and string.format(" · 本次 %.1f 分钟",last.seconds/60) or "")
    end
end

local function visitHandin(d,id,state,data,point)
    local active=state.quests[id]
    if not (active and active.ready) or outsideInstance(d,id) then return end
    local q=data:GetQuest(id,state)
    if not q or not A.Eligibility.Check(q,state,data) then return end
    local relation=(d.quests[state.faction] or {})[id] or (active.header==d.title and "category")
    if not relation then
        for _,area in ipairs(d.areas or {}) do if area==q.zoneOrSort then relation="category";break end end
    end
    if not relation or relation=="preparation" then return end
    point=point or data:Target(q,state)
    local info=point and C_Map.GetMapInfo(point.map)
    return outdoorPoint(point,info) and not D.TaskInstance(point,state,data)
end

-- Finish work in the instance first. Once it is done, guide to this run's recipients.
function D.InstanceHandins(choices,state,data)
    local d=D.Catalog()["reference:"..tostring(state.instanceId)]
    if not d or D.dismissedHandins==d.instanceId then return end
    for _,choice in ipairs(choices) do
        if choice.currentInstance and state.quests[choice.questId] and not (choice.lowValue or choice.entryBlocked) then return end
    end
    local handins={}
    for _,choice in ipairs(choices) do
        if choice.status=="turnin" and visitHandin(d,choice.questId,state,data,choice.actions[1].position) then
            handins[#handins+1]=choice
        end
    end
    if #handins>0 then return handins end
end

local function exitHandins(d,state)
    local baselines={}
    for id in pairs(state.quests) do
        if visitHandin(d,id,state,A.Data) then baselines[id]=(A.char.turnIns or {})[id] or 0 end
    end
    if not next(baselines) then return end
    local mixed=false
    if A.settings.dungeons~=false then
        for id,live in pairs(state.quests) do
            local q=not live.ready and A.Data:GetQuest(id,state)
            if q and A.Eligibility.Check(q,state,A.Data) then
                local point=A.Data:Target(q,state)
                local area=not point and A.Data.UnmappedTargetArea and A.Data:UnmappedTargetArea(q,state)
                if D.TaskInstance(point,state,A.Data,area)==d then
                    baselines[id]=(A.char.turnIns or {})[id] or 0
                    mixed=true
                end
            end
        end
    end
    if mixed then return {id=d.id,baselines=baselines,exitOnly=true,entered=true} end
    return {id=d.id,baselines=baselines,handinsOnly=true,entered=true}
end

function D:TaskBatchSnapshot(state,previous)
    state.taskBatch=nil
    self:UpdateTaskActivity(state)
    local batch=A.char.taskBatch
    if previous and previous.inInstance and not state.inInstance then
        local d=D.Catalog()["reference:"..tostring(previous.instanceId)]
        if d and not batch and not (self.dismissedHandins==d.instanceId or A.char.paused or A.char.locked or A.char.attunement or
            A.char.serviceStop or A.char.regionTarget or A.char.gearTarget or A.Navigation.manual or state.dead) then
            batch=exitHandins(d,next(state.quests) and state or previous)
            A.char.taskBatch=batch
        end
        local sameDungeon=d and batch and batch.id==d.id
        self.exitParty=sameDungeon and previous.group and previous.group.members or nil
        self.exitDifficulty=sameDungeon and previous.instanceDifficultyId or nil
        self.dismissedHandins=nil
    end
    if not batch or state.inInstance then self.exitParty,self.exitDifficulty=nil,nil end
    if self.exitParty and self.exitParty~=(state.group and state.group.members) then self.exitParty=nil end
    if not batch then return "" end
    if not D.ValidTaskBatch(batch) or A.char.locked or (batch.handinsOnly or batch.exitOnly) and state.inInstance then A.char.taskBatch=nil;return "" end
    if (batch.handinsOnly or batch.exitOnly) and state.questCount==0 and (not A.indexReady or previous and previous.inInstance) then return "" end
    local ids,baselines={},{}
    local hasHandin=false
    for id,n in pairs(batch.baselines) do
        local q=A.Data:GetQuest(id)
        local done=(A.char.turnIns[id] or 0)>n or
            (not state.quests[id] and state.completed[id] and q and not q.repeatable)
        local excluded=(state.skipped or {})[id] or (state.chainDeferred or {})[id] or q and A.Eligibility.Closed(q,state)
        local live=state.quests[id]
        if (batch.handinsOnly and not (live and live.ready)) or (batch.exitOnly and not live) then excluded=true end
        if not done and not excluded and q then
            local low=A.TaskGuide.LowValue(q,state,A.Data)
            excluded=low and not levelingPenalty(low)
        end
        -- Drop a deferred branch only when no alternative preparation remains executable.
        if not done and not excluded and q and not A.Eligibility.Check(q,state,A.Data) then
            local frontier,closed=A.Chains.Preparation(id,A.Data,state)
            excluded=#frontier==0 and closed
        end
        if excluded and self.taskActivity then self.taskActivity.valid=false end
        if done or excluded then batch.baselines[id]=nil
        else
            ids[#ids+1]=id;baselines[id]=n
            if live and live.ready then hasHandin=true end
        end
    end
    -- Reconcile the saved trip with the log and newly available pickups after each turn-in.
    local d=D.Catalog()[batch.id]
    for _,row in ipairs(not (batch.handinsOnly or batch.exitOnly) and d and D.Tasks(d,state,A.Data) or {}) do
        if baselines[row.id]==nil and not (A.State.confirmed and A.State.confirmed[row.id]) and
            belongsInTrip(row,state) and (state.quests[row.id] or
                not batch.returning and (row.group==3 or row.preparation) and not state.completed[row.id] and (A.char.turnIns[row.id] or 0)==0) then
            local n=(A.char.turnIns or {})[row.id] or 0
            batch.baselines[row.id],baselines[row.id]=n,n;ids[#ids+1]=row.id
            batch.returning=nil
        end
    end
    if #ids==0 or batch.exitOnly and not hasHandin then
        if state.inInstance then batch.returning=true
        else self:FinishTaskActivity();A.char.taskBatch=nil;return "" end
    end
    table.sort(ids)
    if state.inInstance then
        batch.waiting=nil
        if d and state.instanceId==d.instanceId then batch.entered=true end
    end
    local entry=batch.entryQuest
    if entry and (type(entry)~="number" or state.inInstance or state.completed[entry] or
        (state.skipped or {})[entry] or (state.chainDeferred or {})[entry]) then batch.entryQuest=nil end
    state.taskBatch={id=batch.id,baselines=baselines,entryQuest=batch.entryQuest,waiting=batch.waiting,returning=batch.returning,entered=batch.entered,exitOnly=batch.exitOnly,sameParty=self.exitParty~=nil,visitDifficulty=self.exitDifficulty}
    return "dungeonTasks:"..tostring(batch.id)..":"..tostring(batch.entryQuest)..":"..tostring(batch.waiting)..":"..tostring(batch.returning)..":"..tostring(batch.entered)..":"..table.concat(ids,",")
end

function D:StartTaskBatch(id,entryQuest)
    if not A.ready or A.refreshAt then return false,"任务状态正在更新" end
    if A.Transport and A.Transport:InFlight() then return false,"落地后再安排任务" end
    local d=D.Catalog()[id]
    if not d then return false,"当前构建没有这项副本目录" end
    local baselines={}
    for _,row in ipairs(D.Tasks(d,A.state,A.Data)) do
        if belongsInTrip(row,A.state) then
            baselines[row.id]=(A.char.turnIns or {})[row.id] or 0
        end
    end
    if not next(baselines) then return false,"当前没有可准备的关联任务" end
    A.Selection:Clear()
    A.char.taskBatch={id=id,baselines=baselines,entryQuest=entryQuest}
    A.char.gearTarget,A.char.gearBaseline,A.char.serviceStop=nil,nil,nil
    A.char.paused=false;A.Navigation.manual=nil
    self.lastTaskTrip=nil
    if A.settings.learn~=false then
        local ids={};for questId in pairs(baselines) do ids[#ids+1]=questId end;table.sort(ids)
        self.taskActivity={batch=A.char.taskBatch,instance=d.instanceId,started=GetTime(),valid=not A.state.inInstance,
            key="dungeontrip:"..tostring(A.state.clientBuild)..":"..tostring(d.instanceId)..":"..table.concat(ids,",")}
    end
    A.State:Refresh(true)
    return true
end

function D:ToggleTaskBatchWait()
    if not A.ready or A.refreshAt then return false,"任务状态正在更新" end
    if not A.char.taskBatch then return false,"请先安排副本关联任务" end
    if A.state.inInstance or A.Transport and A.Transport:InFlight() then return false,"离开副本并落地后再切换" end
    A.char.taskBatch.waiting=not A.char.taskBatch.waiting or nil
    A.State:Refresh(true)
    return true
end

-- Waiting is an explicit choice; nearby outdoor objectives never join the dungeon's reward batch.
function D.TaskBatchWaitPlan(plan,state,data,options)
    local batch=state.taskBatch
    local entry=plan.fallback
    if not (batch and batch.waiting and entry and entry.kind=="dungeonEnter") or
        state.inInstance or state.dead or state.onTaxi or state.serviceStop then return end
    local ids={}
    for id,active in pairs(state.quests) do
        if not batch.baselines[id] and not active.ready then ids[#ids+1]=id end
    end
    table.sort(ids)
    local context={};for key,value in pairs(state) do context[key]=value end
    context.taskBatch=nil
    local wait=math.min(options.waitMinutes or 0,options.minutes or 0)*60
    local speed=state.runSpeed or 7
    local choices=A.Planner.TaskChoices(context,data,ids,true)
    local action
    for _,choice in ipairs(choices) do
        local step=(choice.stages or choice.actions)[1]
        local objective=(state.quests[choice.questId].objectives or {})[step.objectiveIndex]
        local kind=step.objectiveType or objective and objective.type
        if step.targetKind=="item" and step.need then step.itemGain=math.max(0,step.need-(step.have or 0)) end
        local map=step.position and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(step.position.map)
        local instance=D.TaskInstance(step.position,state,data,step.areaId) or D.TaskPvP(step.position,state,data,step.areaId)
        if step.kind=="objective" and step.position and not step.position.areaOnly and (kind=="monster" or kind=="item") and not choice.lowValue and
            not choice.entryBlocked and not choice.requireCheck and not (A.TaskGuide and A.TaskGuide.ItemGainBlocked(step,state)) and map and (map.mapType==2 or map.mapType==3) and not instance and entry.position and speed>0 then
            local outward=A.Navigation:Distance(state.position,step.position,true)
            local back=A.Navigation:Distance(step.position,entry.position,true)
            if outward and back and (outward+back)/speed<=wait then action=step;break end
        end
    end
    plan.taskBatch.waiting=true
    plan.fallback=action or {kind="dungeonWait",title=plan.taskBatch.title,text="等待队伍；准备好后在副本页点击“队伍就绪”。"}
    plan.travelActions={plan.fallback}
    plan.referenceJourney,plan.referenceFlight=nil,nil
end

-- Expand only today's executable prerequisites; real turn-ins unlock the next frontier.
function D.TaskBatchChoices(state,data)
    local batch=state.taskBatch
    local d=D.Catalog()[batch.id]
    local info={id=batch.id,title=d and d.title or "所选副本",remaining=0,blocked={},returning=batch.returning}
    if batch.returning then return {},info end
    local ids,roots,seen={},{},{}
    local members={}
    local rows=d and D.Tasks(d,state,data) or {}
    for _,row in ipairs(rows) do members[row.id]=row end
    local selected={}
    for id in pairs(batch.baselines) do selected[#selected+1]=id end
    table.sort(selected)
    for _,id in ipairs(selected) do
        info.remaining=info.remaining+1
        local row=members[id]
        local frontier=row and (row.allowed and {id} or row.preparation) or {}
        if not frontier or #frontier==0 then info.blocked[#info.blocked+1]=row and row.reason or "任务目录暂不可用" end
        for _,nextId in ipairs(frontier or {}) do
            if not seen[nextId] then seen[nextId]=true;ids[#ids+1]=nextId end
            if nextId~=id and (not roots[nextId] or id<roots[nextId].id) then roots[nextId]={id=id,title=row.title} end
        end
    end
    table.sort(ids)
    local context={};for k,v in pairs(state) do context[k]=v end
    context.preparingQuest=true
    local choices=A.Planner.TaskChoices(context,data,ids,true)
    local detours,hasStep={},false
    for _,choice in ipairs(choices) do
        choice.preparingQuest=roots[choice.questId]
        choice.dungeonPreparation=members[choice.questId] and members[choice.questId].relation=="preparation"
        if levelingPenalty(choice.lowValue) then
            if choice.preparingQuest or choice.dungeonPreparation or choice.questId==batch.entryQuest then choice.lowValue=nil
            else detours[#detours+1]=choice end
        end
        if not (choice.lowValue or choice.entryBlocked or choice.acceptBlocked or choice.requireCheck) then hasStep=true end
    end
    -- Do nearby work first, then resume the selected trip even if the remaining journey is long.
    if not hasStep then
        for _,choice in ipairs(detours) do choice.lowValue=nil end
    end
    if batch.entered and not state.inInstance then
        local required={}
        for _,row in ipairs(rows) do
            if row.group==4 and not row.allowed then
                for _,id in ipairs(row.preparation or {}) do required[id]=true end
            end
        end
        for _,choice in ipairs(choices) do choice.unlocksRunTask=required[choice.questId] end
    end
    info.rewards=D.TaskRewards(rows,batch.baselines,choices)
    info.journey=d and D.TaskJourney(d,choices,state,data) or nil
    return choices,info
end

-- Show the remaining executable frontier; future prerequisites unlock only after real turn-ins.
function D.TaskJourney(d,choices,state,data)
    local journey={before={},inside={},after={},entryMap=data.maps and data.maps[d.entryArea]}
    local here=state.inInstance and state.instanceId==d.instanceId
    for _,choice in ipairs(choices) do
        if not choice.lowValue and not choice.entryBlocked and not choice.requireCheck then
            local crossed=here
            for _,stage in ipairs(choice.stages or choice.actions) do
                local instance=D.TaskInstance(stage.position,state,data,stage.areaId)
                local inside=instance and instance.instanceId==d.instanceId
                local phase=inside and "inside" or (crossed or stage.kind=="turnin" and not
                    (choice.preparingQuest or choice.dungeonPreparation)) and "after" or "before"
                if inside then crossed=true end
                local step={action=stage,preparingQuest=choice.preparingQuest,
                    recipient=stage.kind=="turnin" and (stage.recipient or stage.position),
                    instance=instance and instance.title,blocked=stage.kind=="accept" and choice.acceptBlocked}
                journey[phase][#journey[phase]+1]=step
            end
        end
    end
    if D.SortRunSteps then D.SortRunSteps(journey.inside,d,state) end
    -- Return visits to the same actual recipient stay adjacent even across different quests.
    local function recipientKey(step)
        local p=step.recipient
        return p and p.entityKind and p.entityId and (p.entityKind..":"..p.entityId)
    end
    local grouped,turnins,used={},{},{}
    for _,step in ipairs(journey.after) do
        if step.action.kind=="turnin" then turnins[#turnins+1]=step else grouped[#grouped+1]=step end
    end
    for index,step in ipairs(turnins) do
        if not used[index] then
            grouped[#grouped+1]=step;used[index]=true
            local key=recipientKey(step)
            if key then
                for i=index+1,#turnins do
                    if not used[i] and recipientKey(turnins[i])==key then
                        grouped[#grouped+1]=turnins[i];used[i]=true
                    end
                end
            end
        end
    end
    journey.after=grouped
    if #journey.inside>0 and not here then
        local action=journey.inside[1].action
        journey.entry=D.TaskApproach(action,state,data)
    end
    journey.leave=(here or #journey.inside>0) and #journey.after>0
    return journey
end

-- Share the remaining trip steps between the HUD and map, beyond the active solver phase.
function D.TaskBatchFrontier(plan,choices)
    local journey=plan.taskBatch and plan.taskBatch.journey
    if not journey or plan.taskBatch.waiting then return end
    if not choices then
        choices={}
        for _,choice in ipairs(plan.taskChoices or {}) do choices[choice.questId]=choice end
        for _,choice in ipairs(plan.taskOrder or {}) do choices[choice.questId]=choice end
    end
    local steps,seen,ordered={},{},{}
    for i,choice in ipairs(plan.taskOrder or {}) do ordered[choice.questId]=i end
    for phaseIndex,phase in ipairs({"before","inside","after"}) do
        for _,step in ipairs(journey[phase] or {}) do
            local action=step.action
            local choice=choices[action.questId]
            local first=choice and choice.actions[1]
            if first and not seen[action.questId] and first.kind==action.kind and
                (not first.objectiveIndex or first.objectiveIndex==action.objectiveIndex) and
                not choice.acceptBlocked and not choice.revisitLevel then
                seen[action.questId]=true
                local rank=phase=="before" and (action.kind=="accept" and 0 or
                    (choice.preparingQuest or choice.dungeonPreparation) and 1 or 2) or (action.kind=="accept" and 1 or 0)
                steps[#steps+1]={action=action,phase=phase,rank=phaseIndex*10+rank,index=#steps+1}
            end
        end
    end
    table.sort(steps,function(a,b)
        local ai,bi=ordered[a.action.questId],ordered[b.action.questId]
        if ai~=bi then return (ai or math.huge)<(bi or math.huge) end
        if a.rank~=b.rank then return a.rank<b.rank end
        return a.index<b.index
    end)
    return steps
end

-- Compare the next collection of earned rewards with another visit and its subsequent deliveries.
local function afterExit(choices,state,data)
    local batch=state.taskBatch
    if not batch or not batch.entered or state.inInstance or batch.waiting or state.dead or state.onTaxi then return end
    local d=D.Catalog()[batch.id]
    if not d then return end
    local handins,runs,priority={},{},{}
    for _,c in ipairs(choices) do
        local step=c.actions[1]
        local where=D.TaskInstance(step.position,state,data,step.areaId)
        if not (c.lowValue or c.acceptBlocked or c.requireCheck or c.revisitLevel or c.itemShortage) then
            if c.status=="turnin" and not where and step.position and not step.position.areaOnly and
                outdoorPoint(step.position,C_Map.GetMapInfo(step.position.map)) then
                handins[#handins+1]=c
                local distance=A.Navigation:Distance(state.position,step.position,true)
                if c.preparingQuest or c.dungeonPreparation or c.unlocksRunTask or distance and distance<=40 then
                    priority[#priority+1]=c
                end
            elseif c.status=="objective" and where==d and not c.entryBlocked and
                not A.TaskGuide.ItemGainBlocked(step,state) then
                runs[#runs+1]=c
            end
        end
    end
    if #handins==0 or #runs==0 then return end
    if #priority>0 then return priority,"先交任务 · 就近交付或解锁本趟前置" end
    if state.instanceEntryError or batch.exitOnly and A.settings.dungeons==false then
        return handins,"先交任务 · 当前无法安排回本"
    end
    local ready=D.GroupStatus(d,state)
    if not ready then
        local wait=(A.settings.waitMinutes or 0)*60
        local duringWait={}
        for _,c in ipairs(handins) do
            if c.timing and c.timing.seconds and c.timing.seconds<=wait then duringWait[#duringWait+1]=c end
        end
        if #duringWait>0 then return duringWait,"先交任务 · 等队期间可先去交付" end
        return handins,"先交任务 · 队伍尚未确认就绪"
    end

    -- Keep prerequisite pickups ahead of a second entry, just as on the initial trip.
    for _,c in ipairs(choices) do
        local step=c.actions[1]
        if c.status=="accept" and not (c.acceptBlocked or c.entryBlocked or c.lowValue or c.requireCheck) and
            step.position and not D.TaskInstance(step.position,state,data,step.areaId) then return end
    end
    local ordered=A.Planner.TaskOrder(state,handins,data)
    local stops,xp={},0
    for _,c in ipairs(ordered) do
        stops[#stops+1]=c.actions[1]
        xp=xp and c.remainingXP and xp+c.remainingXP or nil
    end
    local direct=A.TaskGuide.Timing(state.position,{stages=stops,stagesComplete=true},state,A.Navigation)
    local historyState=setmetatable({plannedDifficulty=batch.visitDifficulty},{__index=state})
    local sample=A.CombatXP and A.CombatXP.Run(historyState,d.instanceId)
    local doors={}
    for _,c in ipairs(runs) do
        local entry=D.TaskApproach(c.actions[1],state,data)
        local p=entry.position
        if p then
            local key=table.concat({p.map,p.x,p.y},":")
            local door=doors[key]
            if not door then
                door={entry=entry,choices={},deliveries={},xp=0}
                doors[key]=door
            end
            door.choices[#door.choices+1]=c
            local stages=c.stages or {}
            local last=stages[#stages]
            -- Credit only quests this visit can finish; include travel to each new recipient.
            local finishable=last and last.kind=="turnin"
            for _,stage in ipairs(stages) do
                if stage.kind=="objective" and D.TaskInstance(stage.position,state,data,stage.areaId)~=d then finishable=false end
            end
            if finishable and c.remainingXP then
                local recipient=D.TaskInstance(last.position,state,data,last.areaId)
                if recipient==d or last.position and not last.position.areaOnly and not recipient then
                    door.xp=door.xp+c.remainingXP
                    if not recipient then door.deliveries[#door.deliveries+1]=last end
                end
            end
        end
    end
    local best,bestRate,nearby,nearest
    for _,door in pairs(doors) do
        local p=door.entry.position
        local distance=A.Navigation:Distance(state.position,p,true)
        if distance and distance<=100 and (not nearest or distance<nearest or distance==nearest and door.choices[1].questId<nearby.choices[1].questId) then
            nearby,nearest=door,distance
        end
        if sample and xp and direct.seconds then
            local route={door.entry}
            for _,step in ipairs(stops) do route[#route+1]=step end
            for _,step in ipairs(door.deliveries) do route[#route+1]=step end
            local trip=A.TaskGuide.Timing(state.position,{stages=route,stagesComplete=true},state,A.Navigation)
            if trip.seconds then
                local total=xp+door.xp+sample.xp+A.CombatXP.Bonus(sample.xp,state.restedBonus)
                local rate=total/(trip.seconds+sample.seconds)
                if not bestRate or rate>bestRate or rate==bestRate and door.choices[1].questId<best.choices[1].questId then best,bestRate=door,rate end
            end
        end
    end
    -- A group still at the door can resume pending objectives without budgeting a fresh clear.
    if nearby and batch.sameParty then return nearby.choices,"先回本补目标 · 原队仍在，入口就在附近" end
    if direct.seconds==0 then return handins,"先交任务 · 已到交付地点" end
    if bestRate then
        local rates=string.format(" · 预计经验/小时  回本 %.0f · 交付 %.0f",bestRate*3600,xp/direct.seconds*3600)
        if bestRate*direct.seconds>xp then return best.choices,"先回本"..rates end
        return handins,"先交任务"..rates
    end
    if nearby then return nearby.choices,"先回本 · 队伍已就绪，入口就在附近，还有本内目标" end
    return handins,"先交任务 · 回本收益或路程待确认"
end

function D.TaskBatchStage(choices,state,data)
    local selected,reason=afterExit(choices,state,data)
    if selected then return selected,reason end
    -- A click on an entrance or region hint commits to the displayed outdoor step.
    -- Keep the whole batch, releasing the priority on hand-in or entry.
    local entry=not state.inInstance and state.taskBatch and state.taskBatch.entryQuest
    if entry then
        for _,choice in ipairs(choices) do
            if choice.questId==entry and not (choice.lowValue or choice.requireCheck or choice.entryBlocked) then
                local action=choice.actions[1]
                if not D.TaskInstance(action.position,state,data,action.areaId) then return {choice} end
            end
        end
    end
    if state.inInstance and D.PendingRunChoices then choices=D.PendingRunChoices(choices) or choices end
    local preferred,here,pickups,preparation,prerequisites={},{},{},{},{}
    local handins,insideHandins,unfinished={},{},false
    local groups={}
    if A.TaskGuide then local list;list,groups=A.TaskGuide.DeliveryGroups(choices,state) end
    for _,choice in ipairs(choices) do
        local position=choice.actions[1].position
        local instance=D.TaskInstance(position,state,data,choice.actions[1].areaId)
        local localStep=state.inInstance and choice.currentInstance or
            not state.inInstance and position and not instance
        local group=groups[choice.questId]
        local waiting=choice.status=="turnin" and group and not group.splitDelivery and group.ready<#group.choices
        if choice.status=="objective" and not choice.preparingQuest and not choice.dungeonPreparation and not choice.entryBlocked then
            unfinished=true
        end
        if choice.status=="turnin" and position and not (instance or choice.preparingQuest or choice.dungeonPreparation or waiting or choice.lowValue) then
            if outdoorPoint(position,C_Map.GetMapInfo(position.map)) then handins[#handins+1]=choice end
        end
        if localStep and not waiting and not choice.lowValue and not choice.requireCheck and not choice.acceptBlocked then
            preferred[#preferred+1]=choice
            local kind=choice.actions[1].kind
            if kind=="turnin" and state.inInstance then insideHandins[#insideHandins+1]=choice end
            local distance=position and state.position and A.Navigation:Distance(state.position,position,true)
            if (kind=="turnin" or kind=="accept") and distance and distance<=40 then here[#here+1]=choice end
            -- Collect this region's dungeon quests before leaving to work on already accepted ones.
            if kind=="accept" and (state.inInstance and (not position or distance and distance<=140) or
                not state.inInstance and state.position and position.map==state.position.map) then
                pickups[#pickups+1]=choice
            end
            if not state.inInstance and (choice.actions[1].kind=="accept" or choice.preparingQuest or choice.dungeonPreparation) then
                preparation[#preparation+1]=choice
                if choice.preparingQuest or choice.dungeonPreparation then prerequisites[#prerequisites+1]=choice end
            end
        end
    end
    -- After finishing the run, collect its rewards before starting another set of pickups.
    if #handins>0 and not unfinished then
        return #insideHandins>0 and insideHandins or handins
    end
    if D.FirstRunChoices and state.inInstance and state.taskBatch then
        local d=D.Catalog()[state.taskBatch.id]
        if d and d.instanceId==state.instanceId then
            local ranked=D.FirstRunChoices(#here>0 and here or preferred,d,state)
            if ranked then return ranked end
        end
    end
    if #here>0 then return here end
    if #pickups>0 then return pickups end
    if #prerequisites>0 then return prerequisites end
    if #preparation>0 then return preparation end
    return #preferred>0 and preferred or choices
end
