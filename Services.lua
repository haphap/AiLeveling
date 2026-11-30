local _,A=...
A.Services={}
local S=A.Services
local bindingRadius=500
local function accessible(value) return not canaccessvalue or canaccessvalue(value) end
local function text(value) return accessible(value) and type(value)=="string" and value or nil end
local function number(value,min,max) return accessible(value) and type(value)=="number" and value>=min and value<=max and value%1==0 end
local function spellKnown(id)
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        local ok,known=pcall(C_SpellBook.IsSpellKnown,id)
        if ok and accessible(known) and known==false then return false end
        if ok and accessible(known) and known==true and C_SpellBook.IsSpellInSpellBook then
            local listed,inBook=pcall(C_SpellBook.IsSpellInSpellBook,id,nil,false)
            if listed and accessible(inBook) and inBook==true then return true end
        end
    end
end
local function trainerSpell(index)
    if not (C_TooltipInfo and C_TooltipInfo.GetTrainerService and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Spell~=nil) then return end
    local ok,tip=pcall(C_TooltipInfo.GetTrainerService,index)
    if ok and accessible(tip) and type(tip)=="table" and accessible(tip.type) and
        tip.type==Enum.TooltipDataType.Spell and number(tip.id,1,2147483647) then return tip.id end
end
local function position(p)
    return type(p)=="table" and number(p.map,1,2147483647) and type(p.x)=="number" and p.x>=0 and p.x<=1 and
        type(p.y)=="number" and p.y>=0 and p.y<=1
end
local function copy(p) return {map=p.map,x=p.x,y=p.y} end
local function alreadyBound(state,point)
    return state.hearthPoint and A.Navigation:Near(state.hearthPoint,point,bindingRadius) or
        state.bindName and state.bindName~="" and state.bindSubZone==state.bindName and A.Navigation:Near(state.position,point,bindingRadius)
end
local function requirements(row)
    row.requirements={}
    local function add(name,rank,met)
        name=text(name)
        if not name or name=="" then row.requirementsPending=true;return end
        if not accessible(met) or type(met)~="boolean" then met=nil;row.requirementsPending=true end
        row.requirements[#row.requirements+1]={name=name,rank=rank,met=met}
        if met==false then row.requirementsBlocked=true end
    end
    if GetTrainerServiceSkillReq then
        local skill,rank,met=GetTrainerServiceSkillReq(row.index)
        if not accessible(skill) then row.requirementsPending=true
        elseif skill~=nil then
            if not number(rank,0,10000) then rank=nil;row.requirementsPending=true end
            add(skill,rank,met)
        end
    else row.requirementsPending=true end
    local count=GetTrainerServiceNumAbilityReq and GetTrainerServiceNumAbilityReq(row.index)
    if not number(count,0,64) or count>0 and not GetTrainerServiceAbilityReq then row.requirementsPending=true
    else
        for i=1,count do
            local ability,met=GetTrainerServiceAbilityReq(row.index,i)
            add(ability,nil,met)
        end
    end
end
function S.TrainingNeeds(offer,state)
    local needs={}
    if offer.level and state.level and state.level<offer.level then needs[#needs+1]="等级 "..offer.level end
    for _,req in ipairs(offer.requirements or {}) do
        if req.met==false then needs[#needs+1]=req.name..(req.rank and (" "..req.rank) or "") end
    end
    return table.concat(needs,"、")
end
local function trainingRank(offer)
    if offer.status=="used" then return 4 end
    if offer.status=="unavailable" then return 3 end
    if not offer.playerTraining or offer.ambiguous or offer.requirementsBlocked then return 2 end
    return 0
end
local function taskStep(step)
    return type(step)=="table" and number(step.questId,1,2147483647) and type(step.title)=="string" and #step.title<=512 and
        (step.kind=="turnin" or step.kind=="objective" and number(step.objectiveIndex,1,1000))
end
function S.ValidStop(stop)
    return type(stop)=="table" and ((stop.kind=="train" or stop.kind=="bind") and number(stop.npcId,1,2147483647) or
        stop.kind=="unlockFlight" and number(stop.taxiId,1,2147483647)) and
        type(stop.title)=="string" and #stop.title>0 and #stop.title<=512 and position(stop.position) and
        (stop.learnKey==nil or stop.kind=="train" and type(stop.learnKey)=="string" and #stop.learnKey<=1024 and stop.learnKey:match("^[^\031]+")~=nil) and
        (stop.learnSpellId==nil or stop.kind=="train" and stop.learnKey~=nil and number(stop.learnSpellId,1,2147483647))
end

function S.CanAutomate(key,state)
    state=state or A.state
    return A.ready and A.settings and A.settings[key] and A.char and not A.char.paused and state and not state.dead and
        not (InCombatLockdown and InCombatLockdown()) and not (IsShiftKeyDown and IsShiftKeyDown()) and
        not (A.Navigation and A.Navigation.manual) and not (A.Transport and A.Transport:InFlight())
end

function S:GossipOption()
    if not self.gossip or A.refreshAt or A.jobs and A.jobs.plan or not C_GossipInfo or
        type(C_GossipInfo.GetOptions)~="function" then return end
    local guid=text(UnitGUID and UnitGUID("npc"))
    if not guid or guid~=self.gossip.guid then return end
    local npc=A.Merchant.NpcId(guid)
    if not npc then return end
    A.State:Position()
    local stop=A.char.serviceStop or S.CurrentAutomatic()
    local icon
    if stop and A.Navigation:Near(A.state.position,stop.position,25) then
        if stop.npcId==npc and stop.kind=="train" and S.CanAutomate("autoTrain") then icon=132058
        elseif stop.npcId==npc and stop.kind=="bind" and S.CanAutomate("autoBind") then icon=132052
        elseif stop.kind=="unlockFlight" and S.CanAutomate("autoTaxi") then icon=132057 end
    end
    if not icon and S.CanAutomate("autoTaxi") and A.Transport.PlannedFlight then
        local flight=A.Transport:PlannedFlight()
        if flight and A.Navigation:Near(A.state.position,flight.departure,flight.departureRadius or 12) then icon=132057 end
    end
    local available=Enum and Enum.GossipOptionStatus and Enum.GossipOptionStatus.Available
    if not icon or not number(available,0,2147483647) then return end
    local ok,options=pcall(C_GossipInfo.GetOptions)
    if not ok or not accessible(options) or type(options)~="table" then return end
    local chosen
    for _,option in ipairs(options) do
        if accessible(option) and type(option)=="table" and accessible(option.icon) and accessible(option.status) and option.status==available then
            local matches=option.icon==icon
            if icon==132052 and option.icon==136458 then
                local name,home=text(option.name),text(HOME)
                local upper=strupper or string.upper
                matches=name and home and home~="" and upper(name):find(upper(home),1,true)~=nil
            end
            if matches then
                if chosen then return end
                chosen=option
            end
        end
    end
    if not chosen then return end
    local method,value
    if number(chosen.gossipOptionID,1,2147483647) and type(C_GossipInfo.SelectOption)=="function" then
        method,value="SelectOption",chosen.gossipOptionID
    elseif number(chosen.orderIndex,0,2147483647) and type(C_GossipInfo.SelectOptionByIndex)=="function" then
        method,value="SelectOptionByIndex",chosen.orderIndex
    else return end
    return {key=table.concat({"service",guid,icon,method,value},":"),select=C_GossipInfo[method],value=value}
end

function S:AutoTrain(state)
    local stop,trainer=A.char.serviceStop,state.trainer
    if not S.CanAutomate("autoTrain",state) or not self.trainerOpen or not stop or stop.kind~="train" or not stop.learnKey or
        self.trainingAttempt==stop or not trainer or not trainer.playerTraining or trainer.npcId~=stop.npcId or
        not A.Navigation:Near(state.position,stop.position,25) or type(BuyTrainerService)~="function" then return end
    for _,row in ipairs(trainer.rows) do
        if row.key==stop.learnKey and row.status=="available" and not row.ambiguous and not row.requirementsBlocked then
            local spell=trainerSpell(row.index)
            if not spell or stop.learnSpellId and spell~=stop.learnSpellId then return end
            if not stop.learnSpellId then
                if spellKnown(spell)~=false then return end
                stop.learnSpellId=spell
            end
            self.trainingAttempt=stop
            pcall(BuyTrainerService,row.index)
            return
        end
    end
end

function S:AutoBind(seen)
    local api=C_PlayerInteractionManager
    local binder=Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.Binder
    if not S.CanAutomate("autoBind") or self.binding~=seen or not binder or not api or
        type(api.IsValidNPCInteraction)~="function" or type(api.ConfirmationInteraction)~="function" or
        type(api.ClearInteraction)~="function" then return end
    local stop=A.char.serviceStop or A.plan and A.plan.automaticService
    if not stop or stop.kind~="bind" or (seen.automatic and A.char.serviceStop or not seen.automatic and stop~=seen.stop) or
        S.BindingKey(stop)~=S.BindingKey(seen.stop) or GetTime()-seen.time>60 then return end
    A.State:Position()
    local id=UnitGUID and A.Merchant.NpcId(UnitGUID("npc"))
    if id~=stop.npcId or not A.Navigation:Near(A.state.position,stop.position,25) then return end
    local ok,valid=pcall(api.IsValidNPCInteraction,binder)
    if not ok or not accessible(valid) or valid~=true then return end
    if pcall(api.ConfirmationInteraction,binder) then pcall(api.ClearInteraction,binder) end
end

local function plannedBinding()
    local stop=A.char.serviceStop
    if not stop and not (A.char.declinedBinding and A.char.declinedBinding==A.state.bindingTaskKey) then
        stop=A.plan and A.plan.automaticService
    end
    if stop and stop.kind=="bind" then return stop end
end

-- A displayed walk can belong to the same inn as the final service action.
function S.BindingStep(action)
    local goal=action and (action.travelGoal or action)
    if not goal or goal.serviceKind~="bind" or A.char.paused or A.state.dead or A.Navigation.manual then return end
    local stop=plannedBinding()
    if stop and S.BindingKey(stop)==S.BindingKey(goal) then return stop end
end

local function finishBinding(stop)
    S.acknowledgedInn={key=S.BindingKey(stop),position=stop.position,tasks=A.state.bindingTaskKey}
    A.char.serviceStop=nil
    S.binding=nil
    S.message="炉石设置完成，继续原任务。"
end

function S:CompleteBindingStep(displayed)
    if not displayed then return end
    local stop=S.BindingStep(A.Navigation:Current())
    if not stop or S.BindingKey(stop)~=S.BindingKey(displayed) then return end
    finishBinding(stop)
    A.State:Refresh(true)
    return true
end

function S:Event(event,...)
    if event=="TRAINER_SHOW" then
        if not self.trainerOpen then self.trainingAttempt=nil end
        self.trainerOpen=true
    elseif event=="TRAINER_CLOSED" then self.trainerOpen=false;self.trainingAttempt=nil
    elseif event=="PLAYER_ENTERING_WORLD" then self.trainerOpen=false;self.trainingAttempt=nil;self.binding=nil;self.gossip=nil
    elseif event=="GOSSIP_CLOSED" then self.gossip=nil
    elseif event=="GOSSIP_SHOW" then
        local guid=text(UnitGUID and UnitGUID("npc"))
        local enabled=S.CanAutomate("autoTrain") or S.CanAutomate("autoBind") or S.CanAutomate("autoTaxi")
        self.gossip=enabled and guid and {guid=guid} or nil
    elseif event=="TOOLTIP_DATA_UPDATE" and self.trainerOpen and S.CanAutomate("autoTrain") then
        local stop=A.char.serviceStop
        if stop and stop.kind=="train" and stop.learnKey and self.trainingAttempt~=stop then A:RequestRefresh() end
    elseif event=="CONFIRM_BINDER" then
        self.binding=nil
        local stop=A.char.serviceStop or S.CurrentAutomatic()
        local id=UnitGUID and A.Merchant.NpcId(UnitGUID("npc"))
        A.State:Position()
        if stop and stop.kind=="bind" and id==stop.npcId and A.Navigation:Near(A.state.position,stop.position,25) then
            local area=text((...))
            if area and area~="" then
                local seen={stop=stop,area=area,time=GetTime(),automatic=A.char.serviceStop==nil}
                self.binding=seen
                if S.CanAutomate("autoBind") then A:Queue("service:bind",function() self:AutoBind(seen) end) end
            end
        end
    elseif event=="HEARTHSTONE_BOUND" then
        local seen=self.binding
        self.binding=nil
        A.State:Position()
        local point=A.state.position
        local name=text(GetBindLocation and GetBindLocation())
        if not name and seen and GetTime()-seen.time<=60 and point and A.Navigation:Near(point,seen.stop.position,25) then name=seen.area end
        if name and A.Hearth then A.Hearth:ConfirmBinding(A.state,name) end
        local stop=plannedBinding()
        if stop and point and A.Navigation:Near(point,stop.position,25) then
            finishBinding(stop)
        elseif self.acknowledgedInn and point and not A.Navigation:Near(point,self.acknowledgedInn.position,25) then
            self.acknowledgedInn=nil
        end
    end
end

-- Match the native spellbook's trainable FutureSpell rows, including missed ranks.
function S.TrainableSpells(state)
    local book,types=C_SpellBook,Enum and Enum.SpellBookItemType
    local bank=Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
    local rows,seen={},{}
    if not (book and types and bank and book.GetNumSpellBookSkillLines and book.GetSpellBookSkillLineInfo and
        book.GetSpellBookItemInfo and book.GetSpellBookItemLevelLearned) or
        IsCharacterNewlyBoosted and IsCharacterNewlyBoosted() then return rows end
    local count=book.GetNumSpellBookSkillLines()
    for index=1,count do
        local line=book.GetSpellBookSkillLineInfo(index)
        if line and not line.shouldHide and not line.isGuild then
            for slot=line.itemIndexOffset+1,line.itemIndexOffset+line.numSpellBookItems do
                local info=book.GetSpellBookItemInfo(slot,bank)
                local level=book.GetSpellBookItemLevelLearned(slot,bank)
                if info and info.itemType==types.FutureSpell and not info.isOffSpec and info.spellID and
                    level and level<=state.level and not seen[info.spellID] then
                    seen[info.spellID]=true
                    local label=info.name..(info.subName and info.subName~="" and (" · "..info.subName) or "")
                    rows[#rows+1]={id=info.spellID,name=label,level=level,
                        link="|cff9acbff|Hspell:"..info.spellID.."|h["..label.."]|h|r"}
                end
            end
        end
    end
    table.sort(rows,function(a,b) if a.level~=b.level then return a.level>b.level end return a.id<b.id end)
    return rows,count>0
end

local function nearbyInnDistance(state,stop)
    if state.position and state.position.map==stop.position.map then
        local yards=A.Navigation:Distance(state.position,stop.position)
        if yards and yards<=bindingRadius then return yards end
    end
end

function S:Snapshot(state)
    state.trainer=nil
    state.bindSubZone=text(GetSubZoneText and GetSubZoneText())
    local selected=A.char.serviceStop
    if selected and selected.learnSpellId and spellKnown(selected.learnSpellId)==true then
        A.char.serviceStop=nil;self.message="所选训练已确认完成，继续原任务。"
    end
    local key={"services",tostring(state.bindName~=nil and state.bindSubZone==state.bindName)}
    if state.taskBatch and not state.taskBatch.entered and not state.inInstance then
        for inn,hub in pairs(A.plan and A.plan.bindingChoices or {}) do
            if nearbyInnDistance(state,hub.stop) then key[#key+1]=inn end
        end
        table.sort(key)
    end
    local spellsReady
    state.trainableSpells,spellsReady=S.TrainableSpells(state)
    for _,spell in ipairs(state.trainableSpells) do key[#key+1]="learn:"..spell.id end
    if selected and selected.classTraining and spellsReady and #state.trainableSpells==0 then
        A.char.serviceStop=nil;self.message="本级可学技能已学完，继续原任务。"
    end
    local tasks={}
    for id in pairs(state.quests or {}) do tasks[#tasks+1]=id end
    table.sort(tasks)
    for i,id in ipairs(tasks) do tasks[i]=id..":"..((A.char.turnIns or {})[id] or 0) end
    state.bindingTaskKey=table.concat(tasks,",")
    local inn=self.acknowledgedInn
    if inn and (inn.tasks~=state.bindingTaskKey or alreadyBound(state,inn.position)) then self.acknowledgedInn=nil end
    state.acknowledgedInn=self.acknowledgedInn and self.acknowledgedInn.key
    key[#key+1]=state.acknowledgedInn or ""
    state.declinedBinding=A.char.declinedBinding
    key[#key+1]=state.bindingTaskKey;key[#key+1]=state.declinedBinding or ""
    if self.trainerOpen then
        local id=UnitGUID and A.Merchant.NpcId(UnitGUID("npc"))
        if id then
            local trainer={npcId=id,name=text(UnitName and UnitName("npc")),rows={},pending=false}
            state.trainer=trainer;key[#key+1]=id
            local kind=C_Trainer and C_Trainer.GetTrainerType and C_Trainer.GetTrainerType()
            local types=Enum and Enum.TrainerType
            local playerTraining=types and accessible(kind) and (kind==types.General or kind==types.Tradeskills)
            trainer.playerTraining=playerTraining==true
            local count=GetNumTrainerServices and GetNumTrainerServices()
            if not number(count,0,10000) or not GetTrainerServiceInfo then trainer.pending=true
            else
                local keys={}
                for index=1,count do
                    local name,status,_,level,sub,category=GetTrainerServiceInfo(index)
                    name,status,sub=text(name),text(status),text(sub)
                    if name and (status=="available" or status=="unavailable" or status=="used") then
                        local row={index=index,name=name,status=status,level=number(level,0,1000) and level or nil,sub=sub,playerTraining=trainer.playerTraining}
                        row.key=table.concat({name,sub or "",text(category) or ""},"\031")
                        requirements(row)
                        if row.level and state.level and state.level<row.level then row.requirementsBlocked=true end
                        keys[row.key]=(keys[row.key] or 0)+1
                        trainer.rows[#trainer.rows+1]=row
                        key[#key+1]=table.concat({row.key,status,tostring(row.level),
                            tostring(row.playerTraining),tostring(row.requirementsPending)},":")
                        for _,req in ipairs(row.requirements) do
                            key[#key+1]=table.concat({req.name,tostring(req.rank),tostring(req.met)},":")
                        end
                    else trainer.pending=true end
                end
                for _,row in ipairs(trainer.rows) do
                    row.ambiguous=keys[row.key]>1
                    local stop=A.char.serviceStop
                    if stop and stop.kind=="train" and stop.npcId==id and stop.learnKey==row.key and row.status=="used" and not row.ambiguous then
                        A.char.serviceStop=nil;self.message="所选训练已确认完成，继续原任务。"
                    end
                end
            end
            key[#key+1]=tostring(trainer.pending)
        end
    end
    self:AutoTrain(state)
    local stop=A.char.serviceStop
    if stop and stop.kind=="bind" and alreadyBound(state,stop.position) then
        A.char.serviceStop=nil;stop=nil;self.message="炉石已绑定，继续原任务。"
    end
    if stop and stop.kind=="unlockFlight" and (state.unlocked or {})["taxi:"..stop.taxiId]==true then
        A.char.serviceStop=nil;stop=nil;self.message="飞行点已开通，继续原任务。"
    end
    if stop then
        state.serviceStop={kind=stop.kind,npcId=stop.npcId,taxiId=stop.taxiId,title=stop.title,position=copy(stop.position),learnKey=stop.learnKey,learnSpellId=stop.learnSpellId,classTraining=stop.classTraining}
        key[#key+1]=table.concat({stop.kind,stop.npcId or stop.taxiId,stop.position.map,stop.position.x,stop.position.y,stop.learnKey or "",stop.learnSpellId or "",tostring(stop.classTraining)},":")
    else state.serviceStop=nil end
    return table.concat(key,"|")
end

function S.TaskDestination(plan)
    if not plan or plan.maintenance then return end
    local function task(action)
        return action and action.questId and position(action.position) and
            (action.kind=="accept" or action.kind=="objective" or action.kind=="turnin")
    end
    local action=plan.serviceResume or plan.fallback
    if task(action) then return action end
    for _,candidate in ipairs(plan.best and plan.best.actions or {}) do
        if task(candidate) then return candidate end
    end
end

function S.BindingKey(row)
    local p=row.position
    return string.format("%d:%d:%.9f:%.9f",row.npcId,p.map,p.x,p.y)
end

function S.ResumeBindingPlan(state)
    local plan=A.plan
    local goal=plan and plan.fallback
    if not goal or goal.serviceKind~="bind" or state.serviceStop or
        plan.afterBindingFocus~=state.routeFocus or not (state.acknowledgedInn==S.BindingKey(goal) or alreadyBound(state,goal.position)) then return end
    local resume=plan.serviceResume
    if resume and A.Navigation.StaleAction(resume,state,plan) then resume=nil end
    plan.serviceStop,plan.automaticService,plan.serviceResume=nil,nil,nil
    plan.travelActions,plan.referenceJourney,plan.referenceFlight=nil,nil,nil
    plan.routeFocus=state.routeFocus
    plan.fallback=resume or {kind="selectionBlocked",title="炉石设置完成",text="正在更新后续路线。"}
    A.Navigation:SetPlan(plan)
    A.dirty=true
end

function S.TrainerData(state)
    local data=A.Trainers
    if data and state.clientVersion==data.version and state.interface==data.interface then return data end
end

function S.ClassTrainer(state,row)
    local data=S.TrainerData(state)
    local profile=data and data.npcs[row.npcId]
    if profile and profile.classMask then return profile.classMask==state.classMask end
    return type(row.description)=="string" and type(state.className)=="string" and state.className~="" and
        row.description:find(state.className,1,true)~=nil
end

function S.TrainerFit(state,id,description)
    if S.ClassTrainer(state,{npcId=id,description=description}) then return 0,"本职业训练师" end
    local data=S.TrainerData(state)
    local profile=data and data.npcs[id]
    if not profile then return 1 end
    if profile.classMask and state.classMask and state.classMask>0 then
        if state.classMask==profile.classMask then return 0,"包含本职业的训练项目。" end
        return 3,"已知项目属于其他职业，优先查看本职业训练师。"
    end
    if profile.skill then
        local rank=(state.skills or {})[profile.skill]
        local name=data.skills[profile.skill]
        if rank and rank>0 then return 0,"已学习"..name.."，可到场查看后续训练。" end
        if rank==0 then return 2,"尚未学习"..name.."；需要学习这项技能时再前往。" end
    end
    return 1
end

function S.ServiceMaps(plan,state)
    local maps={}
    if not plan or plan.maintenance or state.inInstance then return maps end
    local function add(action)
        if action and position(action.position) then maps[action.position.map]=true end
    end
    add(S.TaskDestination(plan))
    local journey=plan.taskBatch and plan.taskBatch.journey
    for _,step in ipairs(journey and journey.after or {}) do
        if step.action.kind=="turnin" then add(step.action) end
    end
    for _,choice in ipairs(plan.taskOrder or {}) do
        if state.quests[choice.questId] and not choice.lowValue and not choice.entryBlocked and not choice.requireCheck and not choice.acceptBlocked then
            for _,stage in ipairs(choice.stages or {}) do add(stage) end
        end
    end
    return maps
end

local function taskStages(plan,state)
    if plan.best or plan.maintenance or state.dead or state.onTaxi or state.inInstance then return end
    local stages={}
    local function add(choice,stage)
        if choice.lowValue or choice.entryBlocked or choice.requireCheck or choice.acceptBlocked or not choice.stagesComplete then return false end
        for _,action in ipairs(stage and {stage} or choice.stages or {}) do
            if not position(action.position) then return false end
            stages[#stages+1]=action
        end
        return true
    end
    if plan.taskQueue then
        if (plan.taskQueue.remaining or 0)>0 then return end
        for _,step in ipairs(plan.taskQueue.steps) do if not add(step.choice,step.stage) then return end end
    else
        local choice
        for _,row in ipairs(plan.taskOrder or {}) do
            if state.quests[row.questId] and not row.lowValue then
                if choice then return end
                choice=row
            end
        end
        if not choice or not add(choice) then return end
    end
    if #stages==0 then return end
    return stages
end

local function betterHub(a,b)
    if a.deliveryCount~=b.deliveryCount then return a.deliveryCount>b.deliveryCount end
    if a.acceptCount~=b.acceptCount then return a.acceptCount>b.acceptCount end
    return a.deliveryDistance<b.deliveryDistance
end

function S.PlanBindings(plan,state,data)
    if state.serviceStop or plan.maintenance or state.inInstance or not data.AmenityPoints then return end
    local result={}
    for _,row in ipairs(data:AmenityPoints(state,"bind",S.ServiceMaps(plan,state))) do
        local hub={deliveryCount=0,acceptCount=0,pendingCount=0,deliveryDistance=0,
            stop={kind="bind",npcId=row.npcId,title=row.title,bindName=row.bindName,position=copy(row.position)}}
        local seen={}
        for _,choice in ipairs(plan.regionPlan and plan.regionPlan.choices or plan.taskOrder or plan.taskChoices or {}) do
            if not seen[choice.questId] and not choice.lowValue and not choice.entryBlocked and not choice.requireCheck and not choice.acceptBlocked then
                seen[choice.questId]=true
                local active=(state.quests or {})[choice.questId]
                local stages=choice.stages or {}
                local step=active and stages[#stages] or choice.actions and choice.actions[1]
                if step and (active and step.kind=="turnin" or not active and step.kind=="accept") and position(step.position) then
                    local distance=A.Navigation:Distance(row.position,step.position)
                    if distance and distance<=bindingRadius then
                        if active then
                            hub.deliveryCount=hub.deliveryCount+1;hub.deliveryDistance=hub.deliveryDistance+distance
                            if not active.ready then hub.pendingCount=hub.pendingCount+1 end
                        else
                            hub.acceptCount=hub.acceptCount+1
                            local delivery=stages[#stages]
                            if delivery and delivery.kind=="turnin" and position(delivery.position) and
                                A.Navigation:Near(row.position,delivery.position,bindingRadius) then
                                hub.pendingCount=hub.pendingCount+1
                            end
                        end
                    end
                end
            end
        end
        result[S.BindingKey(row)]=hub
    end
    return result
end

function S.AutomaticBinding(plan,state)
    if state.locked or state.regionTarget or state.gearTarget or state.taskBatch or state.serviceStop or state.dead or state.onTaxi or state.inInstance or
        plan.best or plan.maintenance or not state.bindingTaskKey or
        state.declinedBinding==state.bindingTaskKey or (state.bags or {})[6948]==nil or state.bags[6948]<=0 then return end
    local current=S.TaskDestination(plan)
    if current and current.kind=="turnin" then return end
    local best,bestKey
    for key,hub in pairs(plan.bindingChoices or {}) do
        if key~=state.acknowledgedInn and hub.pendingCount>0 and A.Navigation:Near(state.position,hub.stop.position,bindingRadius) and
            not alreadyBound(state,hub.stop.position) and
            (not best or betterHub(hub,best) or not betterHub(best,hub) and key<bestKey) then best,bestKey=hub,key end
    end
    if best then
        for _,choice in ipairs(plan.taskChoices or plan.taskOrder or {}) do
            local quest=(state.quests or {})[choice.questId]
            local delivery=quest and quest.ready and choice.stages and choice.stages[#choice.stages]
            if delivery and delivery.kind=="turnin" and delivery.position and not delivery.position.approximate and
                not (state.skipped or {})[choice.questId] and not (state.chainDeferred or {})[choice.questId] and
                A.Navigation:Near(state.position,delivery.position,100) then return end
        end
        local stop=best.stop
        return {kind="bind",npcId=stop.npcId,title=stop.title,position=copy(stop.position)}
    end
end

-- Price the same return visits with the actual hearth and with the inns currently in reach.
local function dungeonReturnBinding(journey,visits,state,nearby)
    if not (A.TaskQueue and A.Flights and state.hearthReady and state.hearthPoint and state.runSpeed and state.runSpeed>0) then return end
    local origin=journey.entry and journey.entry.position
    if not origin then
        -- When only the entrance zone is known, compare from its single local hand-in onward.
        for _,visit in ipairs(visits) do
            local p=visit.stages[1].position
            if p.map==journey.entryMap then
                if origin then return end
                origin=p
            end
        end
        if not origin then return end
    end
    local context={}
    for k,v in pairs(state) do context[k]=v end
    context.position,context.maxSeconds,context.currentTask=origin,nil,nil
    local function solve()
        -- Timing memoization depends on the binding. Only walking and transport geometry can be shared.
        local geometry=state.travelCache or {}
        context.travelCache={walks=geometry.walks or {},flights=geometry.flights or {},routes=geometry.routes or {}}
        local _,route=A.TaskQueue.Solve(visits,context,A.Navigation)
        if route and route.remaining==0 then return route end
    end
    local kept=solve()
    if not kept then return end
    local bestSeconds,route,inn=kept.seconds
    for _,candidate in ipairs(nearby) do
        local stop=candidate.stop
        context.hearthPoint,context.hearthBindingKey,context.bindName=stop.position,S.BindingKey(stop),stop.bindName or stop.title
        local changed=solve()
        if changed then
            local seconds=changed.seconds+2*candidate.distance/state.runSpeed
            if seconds<bestSeconds or inn and seconds==bestSeconds and S.BindingKey(stop)<S.BindingKey(inn) then
                bestSeconds,route,inn=seconds,changed,stop
            end
        end
    end
    if not route then return false end
    local labels,usesHearth={},false
    for _,step in ipairs(route.steps) do
        local visit=step.choice
        local point=visit.stages[1].position
        local place=visit.place
        local label=(place and ("在"..place.."找") or "找")..visit.title.."交"..visit.count.."项"
        if (step.timing.hearthCount or 0)>0 then
            usesHearth=true
            if A.Navigation:Near(inn.position,point,bindingRadius) then
                label="找"..visit.title.."交"..visit.count.."项"
            else
                local map=C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(point.map)
                local destination=place or map and map.name
                label=(destination and ("再去"..destination.."找") or "再前往")..visit.title.."交"..visit.count.."项"
            end
            label=(inn.bindName and ("炉石回"..inn.bindName) or "炉石回此地").."，"..label
        end
        labels[#labels+1]=label
    end
    if not usesHearth then return false end
    return "顺路找「"..inn.title.."」绑定炉石。出本后"..table.concat(labels," → ").."。"
end

function S.DungeonBindingReminder(plan,state)
    local journey=plan.taskBatch and plan.taskBatch.journey
    if not journey or state.inInstance or state.dead or state.onTaxi or state.serviceStop or plan.maintenance or state.taskBatch.entered or
        (plan.taskBatch.rewards.active==0 and #journey.inside==0) or
        (state.declinedBinding and state.declinedBinding==state.bindingTaskKey) then return end
    local pending,blocked=false,{}
    for _,phase in ipairs({journey.before,journey.inside}) do
        for _,step in ipairs(phase) do
            local action=step.action
            if step.blocked then blocked[action.questId]=true end
            if phase==journey.before and (action.kind=="accept" or action.kind=="turnin" or step.preparingQuest) then pending=true end
        end
    end
    local visits,byPoint={},{}
    local hasReturn,bound,missingRecipient,outdoorWork
    for _,step in ipairs(journey.after) do
        local action=step.action
        local point=action.position
        if action.kind=="turnin" and not blocked[action.questId] then
            hasReturn=true
            if position(point) and not (point.areaOnly or point.approximate) then
                local key=string.format("%d:%.8f:%.8f:%s",point.map,point.x,point.y,point.entityId or point.entityName or action.questId)
                local visit=byPoint[key]
                if not visit then
                    local stage={kind="turnin",questId=action.questId,position=point}
                    visit={questId=action.questId,title=point.entityName or action.title,stagesComplete=true,stages={stage},count=0}
                    visits[#visits+1]=visit;byPoint[key]=visit
                    bound=bound or alreadyBound(state,point)
                end
                visit.count=visit.count+1
            else missingRecipient=true end
        elseif action.kind~="turnin" and not blocked[action.questId] then outdoorWork=true end
    end
    if not hasReturn then return end
    if ((state.bags or {})[6948] or 0)<=0 then
        if not pending then return "进本前检查背包：未找到炉石。" end
        return
    end
    local nearby,localInn={},nil
    for _,hub in pairs(plan.bindingChoices or {}) do
        local stop=hub.stop
        local distance=nearbyInnDistance(state,stop)
        local closeCount=0
        for _,visit in ipairs(visits) do
            local point=visit.stages[1].position
            local offset=A.Navigation:Distance(stop.position,point)
            if offset and offset<=bindingRadius then
                closeCount=closeCount+1
                bound=bound or alreadyBound(state,stop.position)
                if stop.bindName and (not visit.innDistance or offset<visit.innDistance or
                    offset==visit.innDistance and stop.bindName<visit.place) then
                    visit.place,visit.innDistance=stop.bindName,offset
                end
            end
        end
        if distance then
            if alreadyBound(state,stop.position) or stop.bindName and stop.bindName==state.bindName or
                state.acknowledgedInn==S.BindingKey(stop) then return end
            nearby[#nearby+1]={stop=stop,distance=distance}
            if not missingRecipient and closeCount==#visits and closeCount>0 and (not localInn or distance<localInn.distance or
                distance==localInn.distance and S.BindingKey(stop)<S.BindingKey(localInn.stop)) then localInn=nearby[#nearby] end
        end
    end
    if #nearby>0 and not missingRecipient and not outdoorWork then
        local hint=dungeonReturnBinding(journey,visits,state,nearby)
        if hint~=nil then return hint or nil end
    end
    if pending or bound then return end
    if localInn then return "本次任务都在附近交付，进本前可找「"..localInn.stop.title.."」绑定炉石。" end
    return state.bindName and state.bindName~="" and ("进本前确认炉石：当前绑定「"..state.bindName.."」。") or "进本前确认炉石的绑定地点，方便出本后交任务。"
end

function S.CurrentAutomatic()
    local plan=A.plan
    if plan and plan.revision==A.state.revision and not A.char.serviceStop and not A.refreshAt and not (A.jobs and A.jobs.plan) then
        return plan.automaticService
    end
end

function S:Choices(kind)
    local state=A.state
    local current=A.plan and A.plan.revision==state.revision and not A.refreshAt and not (A.jobs and A.jobs.plan) and A.plan
    local rows={}
    if kind=="learn" then
        local trainer=state.trainer
        if trainer and position(state.position) then
            for _,offer in ipairs(trainer.rows) do
                rows[#rows+1]={kind="train",npcId=trainer.npcId,title=trainer.name or ("NPC #"..trainer.npcId),
                    position=copy(state.position),learnKey=offer.key,offer=offer}
            end
        end
    elseif kind=="unlockFlight" then
        local maps=S.ServiceMaps(current,state);if state.position then maps[state.position.map]=true end
        if A.Flights then rows=A.Flights.UnlockCandidates(state,maps,A.Navigation) end
    elseif A.Data.AmenityPoints then
        local maps=S.ServiceMaps(current,state)
        if kind=="classTrain" then
            for map in pairs(A.Data.amenitiesByMap or {}) do maps[map]=true end
        end
        local points=A.Data:AmenityPoints(state,kind=="classTrain" and "train" or kind,maps)
        for _,row in ipairs(points) do
            if kind~="classTrain" or S.ClassTrainer(state,row) then
                row.classTraining=kind=="classTrain" or nil;rows[#rows+1]=row
            end
        end
    end
    local resume=kind~="learn" and kind~="classTrain" and current and S.TaskDestination(current)
    local bindings=kind=="bind" and current and current.bindingChoices
    for _,row in ipairs(rows) do
        row.trainingRank,row.trainingText=nil,nil
        if kind=="train" then row.trainingRank,row.trainingText=S.TrainerFit(state,row.npcId,row.description) end
        row.distance=A.Navigation:Distance(state.position,row.position)
        row.journeyDistance,row.resumeTitle=nil,nil
        local binding=bindings and bindings[S.BindingKey(row)]
        row.bindingHub=binding
        if resume then
            local onward=A.Navigation:Distance(row.position,resume.position)
            row.journeyDistance=row.distance and onward and row.distance+onward
            row.resumeTitle=row.journeyDistance and resume.title
        end
    end
    table.sort(rows,function(a,b)
        if kind=="learn" and trainingRank(a.offer)~=trainingRank(b.offer) then return trainingRank(a.offer)<trainingRank(b.offer) end
        if kind=="train" and a.trainingRank~=b.trainingRank then return a.trainingRank<b.trainingRank end
        if a.bindingHub and b.bindingHub then
            if betterHub(a.bindingHub,b.bindingHub) then return true end
            if betterHub(b.bindingHub,a.bindingHub) then return false end
        end
        if resume and a.journeyDistance~=b.journeyDistance then
            return (a.journeyDistance or math.huge)<(b.journeyDistance or math.huge)
        end
        local da,db=a.distance,b.distance
        if da~=db then return (da or math.huge)<(db or math.huge) end
        if (a.npcId or a.taxiId)~=(b.npcId or b.taxiId) then return (a.npcId or a.taxiId)<(b.npcId or b.taxiId) end
        if a.offer and b.offer then return a.offer.index<b.offer.index end
        if a.position.map~=b.position.map then return a.position.map<b.position.map end
        if a.position.x~=b.position.x then return a.position.x<b.position.x end
        return a.position.y<b.position.y
    end)
    self.choices,self.revision=rows,state.revision
    return rows
end

function S:CanPick(row,revision)
    if not A.ready or not A.indexReady then return false,"任务数据尚未就绪" end
    if A.refreshAt or A.jobs and A.jobs.plan or revision~=A.state.revision or revision~=self.revision then return false,"状态正在更新，请稍后重选" end
    if A.state.inInstance then return false,"离开副本后再前往服务点" end
    if A.state.dead or A.Transport:InFlight() then return false,"请在存活且落地后安排服务" end
    local found=false;for _,candidate in ipairs(self.choices or {}) do if candidate==row then found=true;break end end
    if not found or not S.ValidStop(row) then return false,"请重新选择当前服务点" end
    if row.kind=="unlockFlight" and (not A.Flights.Matches(A.state) or (A.state.unlocked or {})["taxi:"..row.taxiId]~=false) then return false,"飞行点状态已变化，请重新选择" end
    if row.offer and (row.offer.status~="available" or row.offer.ambiguous or not row.offer.playerTraining or row.offer.requirementsBlocked) then return false,"请选择当前可学且可明确识别的角色训练项目" end
    return true
end

function S:Pick(row,revision)
    local ok,why=self:CanPick(row,revision);if not ok then return false,why end
    A.char.serviceStop={kind=row.kind,npcId=row.npcId,taxiId=row.taxiId,title=row.title,position=copy(row.position),learnKey=row.learnKey,classTraining=row.classTraining}
    if row.offer and self.trainerOpen and GetTrainerServiceInfo and
        UnitGUID and A.Merchant.NpcId(UnitGUID("npc"))==row.npcId then
        local name,_,_,_,sub,category=GetTrainerServiceInfo(row.offer.index)
        local currentKey=table.concat({text(name) or "",text(sub) or "",text(category) or ""},"\031")
        if currentKey==row.learnKey then
            local spell=trainerSpell(row.offer.index)
            if spell and spellKnown(spell)==false then A.char.serviceStop.learnSpellId=spell end
        end
    end
    self.binding,self.message=nil,nil
    A.char.paused=false;A.Navigation.manual=nil
    A.State:Refresh(true)
    return true
end
function S:Cancel()
    local stop=A.char.serviceStop or S.CurrentAutomatic()
    if stop and stop.kind=="bind" then A.char.declinedBinding=A.state.bindingTaskKey end
    A.char.serviceStop=nil;self.binding=nil;self.message="已取消服务安排，继续原任务。"
    A.State:Refresh(true)
end

function S.Build(state,plan,automatic)
    local stop=state.serviceStop or automatic
    if not stop then return end
    if plan then plan.serviceDeferred=nil end
    if stop.kind=="unlockFlight" and (not A.Flights or not A.Flights.Matches(state) or not A.FlightData.nodes[stop.taxiId]) then
        return {fallback={kind="selectionBlocked",title="飞行点资料与当前客户端不匹配",text="可取消此服务安排，继续原任务。"}}
    end
    local instruction=stop.kind=="bind" and "与旅店老板交谈，设置炉石。" or
        stop.kind=="unlockFlight" and "与飞行管理员交谈，开通此飞行点。" or
        stop.learnKey and ("向训练师学习「"..stop.learnKey:match("^[^\031]+").."」；学会后继续原任务。") or
        stop.classTraining and "与训练师交谈，学习可用技能；学完后继续原任务。" or
        "与训练师交谈，在服务页选择要学习的项目。"
    if stop.kind=="train" and stop.learnKey and state.trainer and state.trainer.npcId==stop.npcId then
        for _,offer in ipairs(state.trainer.rows) do
            if offer.key==stop.learnKey and not offer.ambiguous and offer.status~="used" then
                local needs=S.TrainingNeeds(offer,state)
                if needs~="" then instruction="学习「"..offer.name.."」还需："..needs.."。可取消服务安排，继续任务。"
                elseif offer.status=="unavailable" then instruction="「"..offer.name.."」当前无法学习，请查看训练窗口中的条件。" end
                break
            end
        end
    end
    local action={kind="service",serviceKind=stop.kind,npcId=stop.npcId,taxiId=stop.taxiId,title=stop.title,position=copy(stop.position),text=instruction}
    if automatic then return {fallback=action,travelActions={action}} end
    local stages=stop.kind~="bind" and A.Flights and plan and taskStages(plan,state)
    local route={action}
    if stages then
        route[1]={kind=stop.kind,title=stop.title,position=action.position}
        for _,stage in ipairs(stages) do route[#route+1]=stage end
    end
    local routes=A.Flights and A.Flights.Itinerary(state.position,route,state,A.Navigation)
    local journey=routes and routes[1]
    local trainLater=stages and stop.kind=="train" and not stop.learnKey and not A.Navigation:Near(state.position,stop.position,25)
    if trainLater then
        for _,stage in ipairs(stages) do
            if not state.quests[stage.questId] then trainLater=false;break end
        end
    end
    if trainLater then
        local best,after=journey and journey.seconds or math.huge,nil
        for insertion=1,#stages do
            if taskStep(stages[insertion]) then
                local sequence={}
                for i=1,insertion do sequence[#sequence+1]=stages[i] end
                sequence[#sequence+1]=route[1]
                for i=insertion+1,#stages do sequence[#sequence+1]=stages[i] end
                local paths=A.Flights.Itinerary(state.position,sequence,state,A.Navigation)
                if paths and paths[1].seconds<best-1 then best,after=paths[1].seconds,stages[insertion] end
            end
            local thread,main=coroutine.running();if thread and not main then coroutine.yield() end
        end
        if after then
            plan.serviceDeferred=(after.kind=="turnin" and "先交付「" or "先完成「")..after.title.."」，再前往"..stop.title.."训练"
            return
        end
    end
    if journey then return {fallback=action,travelActions=A.Flights.Actions(journey.firstRoute,action,A.Navigation),referenceJourney=journey} end
    if stages then
        return {fallback={kind="selectionBlocked",title="服务后的任务行程暂不可衔接",
            text="当前交通或行程时间无法接续剩余任务。可取消服务安排，继续原任务。"}}
    end
    local flight=A.Flights and A.Flights.Guide(action,state,A.Navigation)
    return {fallback=action,travelActions=flight and flight.actions or {action},referenceFlight=flight}
end
