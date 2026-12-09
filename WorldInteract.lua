local _,A=...
A.WorldInteract={plates={}}
local W=A.WorldInteract
local unit="softinteract"
local colors={quest={1,0.78,0.25},herb={0.35,0.9,0.5},ore={1,0.5,0.18},loot={0.35,0.7,1}}
local blockedColor={0.5,0.5,0.5}
local labels={quest="任务物件",herb="草药",ore="矿点",loot="可拾取物件"}
local cursors={Quest="quest",QuestInteract="quest",QuestTurnIn="quest",QuestRepeatable="quest",
    Mine="ore",GatherHerbs="herb",Pickup="loot",LootAll="loot",PickLock="loot"}
local profile={SoftTargetInteract="3",SoftTargetNameplateInteract="1",SoftTargetIconGameObject="1",
    SoftTargetInteractRange="15",SoftTargetInteractOnlyInRange="0",nameplateGameObjectMaxDistance="60"}

local function read(fn,...)
    if type(fn)~="function" then return end
    local ok,value=pcall(fn,...)
    if ok and not (issecretvalue and issecretvalue(value)) then return value end
end
local function get(name) return read(C_CVar and C_CVar.GetCVar or GetCVar,name) end
local function same(a,b)
    return a==b or tonumber(a)~=nil and tonumber(a)==tonumber(b)
end
local function set(name,value)
    local fn=C_CVar and C_CVar.SetCVar or SetCVar
    if type(fn)~="function" then return false end
    local ok=pcall(fn,name,value)
    return ok and same(get(name),value)
end

-- Off-route pickups use the active log. A possible spawn is only a location hint;
-- the world tooltip can identify the actual object even without a database spawn.
local function public(value)
    if (not canaccessvalue or canaccessvalue(value)) and not (issecretvalue and issecretvalue(value)) then return value end
end
local function unfinished(o)
    return o and not o.finished and not (o.numRequired and o.numRequired>0 and (o.numFulfilled or 0)>=o.numRequired)
end
local function actionable(s,id)
    local q=(s.quests or {})[id]
    if q and not q.ready and not (s.skipped or {})[id] and not (s.chainDeferred or {})[id] then return q end
end
local function plain(s)
    return type(s)=="string" and s:gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r",""):gsub("%d+%s*/%s*%d+",""):gsub("%s+$",""):gsub("：$",""):gsub(":$","")
end

local function gameObjectID(guid)
    return type(guid)=="string" and tonumber(guid:match("^GameObject%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")) or nil
end
local function worldObject()
    local data=read(C_TooltipInfo and C_TooltipInfo.GetWorldCursor)
    if not data and GameTooltip and read(GameTooltip.IsShown,GameTooltip) then
        data=read(GameTooltip.GetTooltipData,GameTooltip)
    end
    local types=Enum and Enum.TooltipDataType
    local soft=read(UnitIsGameObject,unit)==true
    if types and data and public(data.type)==types.Object then
        local lines=public(data.lines)
        local first=lines and public(lines[1])
        local name=first and public(first.leftText)
        if type(name)=="string" and name~="" then
            local id=gameObjectID(public(data.guid)) or public(data.id)
            local same=soft and read(UnitName,unit)==name
            return name,lines,same and read(C_QuestLog and C_QuestLog.UnitIsRelatedToActiveQuest,unit),id
        end
    end
    if soft then
        local name=read(UnitName,unit)
        if type(name)=="string" and name~="" then
            local tip=read(C_TooltipInfo and C_TooltipInfo.GetUnit,unit)
            return name,tip and public(tip.lines),read(C_QuestLog and C_QuestLog.UnitIsRelatedToActiveQuest,unit),gameObjectID(read(UnitGUID,unit))
        end
    end
end

local function sources(s,map,hunts)
    local D=A.Data
    local out,briefs={},{}
    local dbReady=A.indexReady and D and D.db and D.db.Object and D.ObjectiveIdentities
    for id,q in pairs(s.quests or {}) do
        if actionable(s,id) then
            if q.logIndex and GetQuestLogQuestText and #(q.objectives or {})==1 then
                local ok,_,brief=pcall(GetQuestLogQuestText,q.logIndex)
                if ok and type(public(brief))=="string" then briefs[id]=brief end
            end
            if D and D.ItemUseSite then
                for index,objective in ipairs(q.objectives or {}) do
                    local site=D:ItemUseSite(id,objective)
                    if site and site.map==map then
                        out[#out+1]={id=id,index=index,name=site.siteName,points={site},item=site.useItem}
                    end
                end
            end
            local record=dbReady and D:GetQuest(id,s)
            if record then
                local ids=D:ObjectiveIdentities(record,s)
                local function add(index,obj,item)
                    local name=D.db.Object.Get(obj,"name")
                    local points={}
                    for _,p in ipairs(D:EntityPoints(D.db.Object,obj,false)) do
                        if p.map==map and not p.approximate then points[#points+1]=p end
                    end
                    out[#out+1]={id=id,index=index,name=name,objectID=obj,points=points,item=item}
                end
                for index,target in pairs(ids) do
                    if target.kind=="object" then add(index,target.id)
                    elseif target.kind=="item" then
                        for _,obj in ipairs(D.db.Item.Get(target.id,"objectDrops") or {}) do add(index,obj) end
                    end
                    local npcs=target.kind=="npc" and {target.id} or target.kind=="killcredit" and target.npcIds
                        or target.kind=="item" and D.db.Item.Get(target.id,"npcDrops")
                    if npcs and #npcs>0 and unfinished(q.objectives[index]) then
                        local row={id=id,index=index}
                        for _,npc in ipairs(npcs) do
                            hunts[npc]=hunts[npc] or {}
                            table.insert(hunts[npc],row)
                        end
                    end
                end
                local facts=D:CacheQuest(record,s)
                for item,use in pairs(facts and facts.itemUses or {}) do
                    for _,t in ipairs(use.targets or {}) do
                        if t.kind=="object" then
                            for i,o in ipairs(q.objectives or {}) do
                                if unfinished(o) and (#q.objectives==1 or ids[i] and ids[i].kind=="object" and ids[i].id==t.id) then add(i,t.id,item) end
                            end
                        end
                    end
                end
            end
        end
    end
    return out,briefs
end

local interactionRadius=35

local function itemStep(row,point,quest)
    if not point.useItem then
        local name=A.Items and A.Items.DisplayName(row.item)
        local item=name and ("「"..name.."」") or "任务道具"
        point={map=point.map,x=point.x,y=point.y,siteName=row.name,sourceKind="itemUse",useItem=row.item,
            travelHint="在「"..(row.name or "任务物件").."」旁使用"..item.."。"}
    end
    return {kind="objective",questId=row.id,objectiveIndex=row.index,title=quest.title,
        position=point,text=point.travelHint,nearbyObjective=true}
end

local function objectSources(self,s)
    local pos=s.position
    local cache=self.objectSources
    if not cache or cache.revision~=s.revision or cache.map~=pos.map or cache.db~=(A.Data and A.Data.db) or cache.ready~=A.indexReady then
        cache={revision=s.revision,map=pos.map,db=A.Data and A.Data.db,ready=A.indexReady,uses={}}
        cache.hunts={}
        cache.rows,cache.briefs=sources(s,pos.map,cache.hunts)
        for _,row in ipairs(cache.rows) do
            if row.item then
                for _,point in ipairs(row.points) do
                    cache.uses[#cache.uses+1]=itemStep(row,point,s.quests[row.id])
                end
            end
        end
        self.objectSources=cache
    end
    return cache
end

local function huntQuest(s,id,index)
    local q=actionable(s,id)
    if not q or not unfinished(q.objectives[index]) or A.State and A.State.confirmed and A.State.confirmed[id] then return end
    local ids=s.regionTarget and s.regionTarget.ids
    if not ids then return q end
    for _,allowed in ipairs(ids) do if allowed==id then return q end end
end

-- Resolve only a live match, reusing the same spawn corrections and hints as the planner.
local function huntStep(s,id,index)
    local q=huntQuest(s,id,index)
    if not q then return end
    local record=A.Data:GetQuest(id,s)
    if not record then return end
    for _,p in ipairs(A.Data:ObjectiveTargets(record,s)) do
        if p.objectiveIndex==index and p.entityKind=="npc"
            and p.map==s.position.map and not (p.useItem or p.areaOnly or p.sourceKind=="vendor")
            and (p.targetKind=="npc" or p.targetKind=="killcredit" or p.targetKind=="item") then
            return {kind="objective",questId=id,objectiveIndex=index,title=q.title,position=p,
                targetKind=p.targetKind,targetId=p.targetId,text=p.travelHint,nearbyObjective=true}
        end
    end
end

-- Keep the HUD on the fight through looting and short gaps between pulls.
-- Neither a stale target nor a partially filled counter renews the grace period.
local huntGrace,huntRadius,siteRadius=25,100,200
function W:NearbyHunt(s)
    if not (A.Data and A.Data.ObjectiveTargets) then return end
    local now=GetTime()
    local npc=public(read(UnitAffectingCombat,"player")) and A.Merchant and A.Merchant.NpcId(public(read(UnitGUID,"target")))
    if npc and not public(read(UnitIsDeadOrGhost,"target"))
        and public(read(UnitCanAttack,"player","target")) then
        local best
        for _,row in ipairs(objectSources(self,s).hunts[npc] or {}) do
            if huntQuest(s,row.id,row.index) then
                -- Several NPCs can share a drop. Resolve the site once per area, then
                -- compare its NPC each time the player changes targets.
                if not A.Navigation:Near(s.position,row.origin,huntRadius) then
                    row.origin=s.position
                    row.step=huntStep(s,row.id,row.index)
                end
                if row.step and row.step.position.entityId==npc and A.Navigation:Near(s.position,row.step.position,siteRadius) and
                    (not best or row.id<best.questId or row.id==best.questId and row.index<best.objectiveIndex) then
                    best=row.step
                end
            end
        end
        if best then
            self.hunt=best
            self.huntAt=now
            self.huntOrigin=s.position
            return best
        end
    end
    local gain=s.lastObjectiveGain
    if gain and gain~=self.lastGain and now-gain.at<=huntGrace and A.Navigation:Near(s.position,gain,huntRadius) then
        self.lastGain=gain
        if not self.huntAt or gain.at>=self.huntAt then
            local step=huntStep(s,gain.id,gain.index)
            if step and A.Navigation:Near(s.position,step.position,siteRadius) then
                self.hunt,self.huntAt,self.huntOrigin=step,gain.at,gain
            end
        end
    end
    local step=self.hunt
    if step and now-self.huntAt<=huntGrace and A.Navigation:Near(s.position,self.huntOrigin,huntRadius)
        and huntQuest(s,step.questId,step.objectiveIndex) then return step end
    self.hunt=nil
end

-- After the first use, finish the local group if it is closer than the planned pickup.
local function inRange(s,quest,point,distance,goal)
    if distance<=interactionRadius then return true end
    if not point.groupRadius or distance>point.groupRadius then return false end
    for _,objective in ipairs(quest.objectives) do
        if not unfinished(objective) then
            local pickup=goal and goal.position and A.Navigation:Distance(s.position,goal.position,true)
            return not pickup or distance<pickup
        end
    end
end

function W:NearbyItemAction(s,goal)
    local best,distance
    for _,step in ipairs(objectSources(self,s).uses) do
        local quest=actionable(s,step.questId)
        local point=step.position
        if quest and unfinished(quest.objectives[step.objectiveIndex]) and
            (quest.itemId==point.useItem or ((s.bags or {})[point.useItem] or 0)>0) then
            local d=A.Navigation:Distance(s.position,point,true)
            if d and (not best or d<distance or d==distance and step.questId<best.questId) and inRange(s,quest,point,d,goal) then
                best,distance=step,d
            end
        end
    end
    return best
end

function W:NearbyObjective(s,allowed)
    local pos=s.position
    if not pos then return end
    local object,lines,related,objectID=worldObject()
    local cache=objectSources(self,s)
    local best,priority,distance,matchedObject
    local function offer(id,index,rank,d,name,item,point,instruction)
        if rank<3 then matchedObject=true end
        local q=actionable(s,id)
        local o=q and q.objectives[index]
        if not unfinished(o) or not allowed(id..":"..index) then return end
        if best then
            if rank>priority or rank==priority and d>distance then return end
            if rank==priority and d==distance then
                if id>best.questId or id==best.questId and index>best.objectiveIndex then return end
                if id==best.questId and index==best.objectiveIndex and (best.useItem or not item) then return end
            end
        end
        priority,distance=rank,d
        best={kind="objective",questId=id,objectiveIndex=index,objectName=name,useItem=item,position=point,objective=o,instruction=instruction}
    end
    local section,hasSection
    local kinds=Enum and Enum.TooltipDataLineType
    for _,line in ipairs(kinds and lines or {}) do
        if public(line) then
            local typ=public(line.type)
            local content=plain(public(line.leftText))
            if typ==kinds.QuestTitle then
                hasSection=true;section=nil
                local native=public(line.questID)
                for id,q in pairs(s.quests or {}) do
                    if native==id or not native and content==q.title then
                        section=id
                        if #(q.objectives or {})==1 then offer(id,1,1,0,object) end
                        break
                    end
                end
            elseif section and typ==kinds.QuestObjective and content and content~="" then
                for i,o in ipairs(s.quests[section].objectives or {}) do
                    local t=plain(o.text)
                    if t and t~="" and (content==t or content:find(t,1,true)) then offer(section,i,1,0,object) end
                end
            end
        end
    end
    if object then
        for id,brief in pairs(cache.briefs) do
            if brief:find(object,1,true) then offer(id,1,2,0,object,nil,nil,brief) end
        end
        for id,q in pairs(s.quests or {}) do
            for i,o in ipairs(q.objectives or {}) do
                if type(o.text)=="string" and o.text:find(object,1,true) then offer(id,i,1,0,object) end
            end
        end
    end
    local siteObjects=A.Data and A.Data.itemUseObjects and A.Data.itemUseObjects[pos.map]
    local siteQuest=siteObjects and siteObjects[object]
    for _,row in ipairs(cache.rows) do
        local sharedName=row.id==siteQuest
        if object and (objectID and objectID==row.objectID or not objectID and row.name==object) then
            offer(row.id,row.index,row.item and 0 or 1,0,object,row.item)
        elseif sharedName or not best or priority>=3 then
            for _,p in ipairs(row.points) do
                local d=A.Navigation:Distance(pos,p)
                if d and d<=interactionRadius and A.Navigation:Distance(pos,p,true) then
                    -- A shared tooltip only identifies the objective together with the site.
                    offer(row.id,row.index,sharedName and 0 or 3,d,row.name,row.item,p)
                end
            end
        end
    end
    if related and not siteQuest and not matchedObject and not hasSection and allowed("object:"..object) then
        for id,q in pairs(s.quests or {}) do
            if actionable(s,id) then
                for _,o in ipairs(q.objectives or {}) do
                    if unfinished(o) then return {kind="objective",objectName=object} end
                end
            end
        end
    end
    -- A single native objective pin can give a useful local hint without naming a guessed object.
    if not best then
        for id,q in pairs(s.quests or {}) do
            local pin,o=q.mapPin,(q.objectives or {})[1]
            if pin and not pin.ready and pin.map==pos.map and #(q.objectives or {})==1 and unfinished(o) and
                (q.itemId or o.type=="object" or o.type=="item") then
                local d=A.Navigation:Distance(pos,pin,true)
                if d and d<=interactionRadius then offer(id,1,4,d,nil,nil,pin,cache.briefs[id] or o.text) end
            end
        end
    end
    if best then
        local q=s.quests[best.questId]
        if not best.useItem and q.itemId and q.logIndex and ((object and priority<3) or priority==4) then
            local inRange=read(IsQuestLogSpecialItemInRange,q.logIndex)
            if inRange==true or inRange==1 then best.useItem=q.itemId end
        end
        return best,best.position and distance
    end

end

function W:Restore()
    if InCombatLockdown() then return end
    if type(A.char.interactCVars)~="table" then A.char.interactCVars=nil;return end
    for name,saved in pairs(A.char.interactCVars or {}) do
        if profile[name] and type(saved)=="table" and type(saved.before)=="string" then
            local current=get(name)
            -- Leave subsequent changes by the player or another addon in place.
            if current and (not same(current,saved.applied) or set(name,saved.before)) then A.char.interactCVars[name]=nil end
        else A.char.interactCVars[name]=nil end
    end
    if not next(A.char.interactCVars or {}) then A.char.interactCVars=nil end
end

function W:Refresh()
    if not self.events or not A.settings or not A.char then return end
    local other=read(C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded,"Lueur")
    local enabled=not self.leaving and A.settings.worldHighlight and not A.char.paused and not other
    if not enabled then
        self.enabled=false;self.events:Hide();self.glow:Hide();self:Restore();return
    end
    if InCombatLockdown() then self.events:Hide();self.glow:Hide();return end
    if not self.enabled then
        self:Restore()
        A.char.interactCVars=A.char.interactCVars or {}
        for name,value in pairs(profile) do
            local before=get(name)
            if type(before)=="string" and not same(before,value) and not A.char.interactCVars[name] then
                A.char.interactCVars[name]={before=before,applied=value}
                set(name,value)
            end
        end
        self.enabled=true
    end
    self:Update()
end

function W:Category()
    self.probe:SetTexture(nil)
    local hasCursor=read(SetUnitCursorTexture,self.probe,unit,nil,true)
    local texture=read(self.probe.GetTexture,self.probe)
    local info=texture and self.cursorIDs[texture]
    local category,blocked=info and info.kind,info and info.blocked
    if not info and type(texture)=="string" then
        local name=texture:match("([^\\/]+)$") or texture
        name=name:gsub("%.%w+$","")
        blocked=name:find("Unable",1,true)~=nil
        category=cursors[(name:gsub("Unable", ""))]
    end
    if read(C_QuestLog and C_QuestLog.UnitIsRelatedToActiveQuest,unit)==true then category="quest" end
    if not hasCursor and not category then return end
    return category,blocked
end

function W:Update()
    local glow=self.glow
    if not glow then return end
    if not self.enabled or self.leaving or InCombatLockdown() or A.char.paused or
        read(UnitIsGameObject,unit)~=true then self.events:Hide();glow:Hide();return end
    self.events:Show()
    local plate=read(C_NamePlate.GetNamePlateForUnit,unit)
    if not plate then
        local guid=read(UnitGUID,unit)
        for token in pairs(self.plates) do
            if read(UnitIsUnit,token,unit)==true or guid and read(UnitGUID,token)==guid then
                plate=read(C_NamePlate.GetNamePlateForUnit,token);if plate then break end
            end
        end
    end
    if not plate or read(plate.IsForbidden,plate)==true or read(plate.IsShown,plate)==false then glow:Hide();return end
    local category,blocked=self:Category()
    if not colors[category] then glow:Hide();return end
    local range=read(UnitIsInInteractRange,unit)
    local status=range==false and "far" or blocked and "blocked" or range==true and "ready" or "unknown"
    local color=status=="blocked" and blockedColor or colors[category]
    if self.plate~=plate then
        self.plate=plate;glow:ClearAllPoints();glow:SetPoint("CENTER",plate,"CENTER",0,0)
    end
    glow.ring:SetVertexColor(unpack(color))
    if status=="ready" then
        glow.ring:SetAlpha(1)
        if not self.pulse:IsPlaying() then self.pulse:Play() end
    else
        if self.pulse:IsPlaying() then self.pulse:Stop() end
        glow.ring:SetAlpha(status=="far" and 0.3 or 0.5)
    end
    local name=read(UnitName,unit) or labels[category]
    local key=status=="ready" and read(GetBindingKey,"INTERACTTARGET")
    glow.label:SetText(name..(key and ("  ["..key.."]") or ""))
    glow.label:SetTextColor(unpack(color));glow:Show()
end

function W:Initialize()
    if self.events or not C_NamePlate or not C_NamePlate.GetNamePlateForUnit or
        not UnitIsGameObject or not SetUnitCursorTexture then return end
    local f=CreateFrame("Frame")
    self.events=f
    local glow=CreateFrame("Frame",nil,UIParent)
    glow:SetSize(64,64);glow:EnableMouse(false);glow:SetFrameStrata("BACKGROUND")
    glow.ring=glow:CreateTexture(nil,"OVERLAY");glow.ring:SetAllPoints()
    glow.ring:SetTexture("Interface\\Buttons\\UI-ActionButton-Border");glow.ring:SetBlendMode("ADD")
    self.pulse=glow.ring:CreateAnimationGroup()
    self.pulse:SetLooping("BOUNCE")
    local alpha=self.pulse:CreateAnimation("Alpha")
    alpha:SetFromAlpha(0.5);alpha:SetToAlpha(0.9);alpha:SetDuration(0.8);alpha:SetSmoothing("IN_OUT")
    glow.label=glow:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
    A.UI:RegisterFont(glow.label,"guideLabel")
    glow.label:SetPoint("TOP",glow,"BOTTOM",0,-4);glow.label:SetWidth(240)
    glow.label:SetShadowColor(0,0,0,1);glow.label:SetShadowOffset(1,-1)
    glow:Hide();self.glow=glow
    self.probe=f:CreateTexture();self.probe:Hide();self.cursorIDs={}
    for name,kind in pairs(cursors) do
        for _,suffix in ipairs({"","Unable"}) do
            self.probe:SetTexture("Interface\\Cursor\\"..name..suffix)
            local id=read(self.probe.GetTexture,self.probe)
            if type(id)=="number" then self.cursorIDs[id]={kind=kind,blocked=suffix~=""} end
        end
    end
    for _,event in ipairs({"PLAYER_SOFT_INTERACT_CHANGED","NAME_PLATE_UNIT_ADDED","NAME_PLATE_UNIT_REMOVED",
        "PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED","PLAYER_ENTERING_WORLD","PLAYER_LOGOUT","ADDON_LOADED"}) do
        pcall(f.RegisterEvent,f,event)
    end
    f:SetScript("OnEvent",function(_,event,token)
        if event=="PLAYER_LOGOUT" then self.leaving=true;self:Refresh()
        elseif event=="PLAYER_REGEN_DISABLED" then f:Hide();glow:Hide()
        elseif event=="NAME_PLATE_UNIT_ADDED" then self.plates[token]=true;self:Update()
        elseif event=="NAME_PLATE_UNIT_REMOVED" then self.plates[token]=nil;glow:Hide()
        elseif event=="PLAYER_ENTERING_WORLD" then self.plates={};self:Refresh()
        elseif event=="PLAYER_SOFT_INTERACT_CHANGED" then self:Update()
        else self:Refresh() end
    end)
    local elapsed=0
    f:SetScript("OnUpdate",function(_,delta)
        elapsed=elapsed+delta
        if elapsed>=0.1 then elapsed=0;self:Update() end
    end)
    self:Refresh()
end
