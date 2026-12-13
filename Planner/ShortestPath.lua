local _,A=...
local P={}
A.ShortestPath=P
local owner="AiLeveling"
local verbs={accept="接取",objective="完成",turnin="交付"}

local function destination(action)
    if not action or action.nearbyObjective then return end
    local goal=action.travelGoal or action.kind=="transit" and action.questAction or action
    local p=goal and goal.position
    if p and p.map and p.x and p.y and (verbs[goal.kind] or goal.kind=="manual" or goal.kind=="service" or goal.kind=="dungeonEnter") and
        A.Navigation.Target(goal) then return goal end
end

local function sameGoal(a,b)
    if not a or not b then return a==b end
    local p,q=a.position,b.position
    return a.kind==b.kind and a.questId==b.questId and a.objectiveIndex==b.objectiveIndex and
        p.map==q.map and p.x==q.x and p.y==q.y and p.z==q.z
end

-- Hand-ins affect SPF's map pins only. Its questIDs field also changes arrival detection.
local function handins(goal,state)
    if not (goal and goal.kind=="turnin" and goal.questId and (state.quests[goal.questId] or {}).ready) then return end
    local ids={goal.questId}
    local p=goal.position
    if A.indexReady then
        for id,step in pairs(A.TaskGuide.ReadyTurnIns(state,A.Data)) do
            local q=step.position
            if id~=goal.questId and p.map==q.map and (p.x==q.x and p.y==q.y or
                p.entityId and p.entityId==q.entityId and p.entityKind==q.entityKind and A.Navigation:Near(p,q)) then
                ids[#ids+1]=id
            end
        end
    end
    table.sort(ids)
    return ids,table.concat(ids,",")
end

-- The public multi-target query returns walking yards, not seconds or map
-- fractions. Never send navigation commands to price a candidate.
local function walkKey(p)
    return string.format("%d:%.5f:%.5f",p.map,p.x,p.y)
end

function P:BeginCosts(s)
    local api=ShortestPathForever and ShortestPathForever.API
    if s.inInstance or s.dead or s.onTaxi or A.char.paused or not (s.position and s.runSpeed and s.runSpeed>0 and api and api.EstimateWalks) then return end
    local old=self.costs
    local same=old and old.map==s.position.map and old.focus==s.routeFocus and
        (s.now or 0)-old.at<45 and (A.Navigation:Distance(s.position,old.origin) or math.huge)<35
    s.walkSearch={origin=s.position,map=s.position.map,at=s.now or 0,focus=s.routeFocus,
        yards=same and old.yards or {},cached=same,seen={},points={}}
end

function P:WalkSeconds(a,b,s,direct)
    local batch=s.walkSearch
    if not batch or a.map~=b.map or a.map~=batch.map or direct<4 or
        a.x~=batch.origin.x or a.y~=batch.origin.y or not s.runSpeed or s.runSpeed<=0 then return end
    local key=walkKey(b)
    local cost=batch.yards[key]
    if cost then return cost/s.runSpeed end
    if not batch.cached and cost==nil and not batch.seen[key] and #batch.points<256 then
        batch.seen[key]=true
        batch.points[#batch.points+1]={map=b.map,x=b.x,y=b.y}
    end
end

function P:RequestCosts(batch)
    local api=ShortestPathForever and ShortestPathForever.API
    if not batch or #batch.points==0 or not (api and api.EstimateWalks)
        or InCombatLockdown and InCombatLockdown() then return end
    local pending=self.pendingCosts
    if pending then
        if batch.map==pending.map and batch.focus==pending.focus and batch.at-pending.at<10 and
            (A.Navigation:Distance(batch.origin,pending.origin) or math.huge)<35 then return end
        self.pendingCosts=nil
        if type(pending.cancel)=="function" then pcall(pending.cancel) end
    end
    self.pendingCosts=batch
    local function complete(values,reason)
        if self.pendingCosts~=batch then return end
        self.pendingCosts=nil
        batch.cancel=nil
        local s=A.state
        if reason or type(values)~="table" or not s or s.routeFocus~=batch.focus or not s.position
            or s.position.map~=batch.map or s.inInstance or s.dead or s.onTaxi or A.char.paused
            or (A.Navigation:Distance(s.position,batch.origin) or math.huge)>=35 then return end
        local yards,changed={},false
        for i,p in ipairs(batch.points) do
            local v=values[i]
            if type(v)=="number" and v>0 and v<math.huge then
                yards[walkKey(p)]=v
                local direct=A.Navigation:Distance(batch.origin,p)
                if direct and v>direct+10 then changed=true end
            else yards[walkKey(p)]=false end
        end
        -- One bounded batch per origin. Never mix costs measured at different starts.
        batch.yards=yards
        self.costs=batch
        if changed then A:Replan(true) end
    end
    local ok,cancel=pcall(api.EstimateWalks,owner..".Costs",batch.origin,batch.points,complete)
    if self.pendingCosts==batch then
        if ok and cancel then batch.cancel=cancel else self.pendingCosts=nil end
    end
end

function P:Read()
    local api=self.api
    self.guidancePoint=nil
    self.journey,self.flight=nil,nil
    if self.owned and api.CurrentStop(owner) then
        local state=api.JourneyState()
        if state and state.failure and not (state.pending or state.settling or state.blocked) then
            self.owned=nil
            api.Cancel(owner)
            A.dirty=true
            return
        end
        local trip=api.Journey()
        if trip and trip.owner==owner then
            local steps={}
            for _,leg in ipairs(trip.legs) do
                steps[#steps+1]={kind=leg.mode,title=leg.text,seconds=leg.seconds,from=leg.from,to=leg.to}
                if self.flight==nil and leg.mode~="walk" then
                    self.flight=leg.mode=="flight" and leg or false
                end
            end
            if #steps>0 then
                local goal=self.goal
                if verbs[goal.kind] then
                    steps[#steps+1]={kind=goal.kind,title=verbs[goal.kind].." "..(self.title or "任务"),action=goal,task=true}
                end
                self.journey={steps=steps,seconds=trip.secondsLeft,goal=goal,action=goal}
            end
        end
    else
        self.owned=nil
    end
    if A.Transport and A.Transport.taxiMapOpen then A.Navigation:RefreshTaxiMarker() end
    A.dirty=true
end

local function bypassedCrossing(self,state)
    local pos=state.position
    if not (self.owned and self.journey and pos and self.crossingMap~=pos.map) or state.onTaxi then return end
    for _,step in ipairs(self.journey.steps) do
        if (step.kind=="boat" or step.kind=="zeppelin" or step.kind=="tram" or step.kind=="portal") and
            A.Travel.ReachedCrossing(pos,step.from,step.to,A.Navigation) then return true end
    end
    self.crossingMap=pos.map
end

function P:Sync(action)
    local api=ShortestPathForever and ShortestPathForever.API
    if not (api and api.NavigateRoute and api.JourneyState and api.CurrentStop and api.Journey and api.Subscribe and api.Cancel) then return end
    if not self.api then
        self.api=api
        api.Subscribe(function(changes)
            if changes.guidance then self.guidancePoint=nil end
            if self.owned and (changes.leg or changes.replan or changes.ended or changes.stop or changes.changed or changes.active) then
                self:Read()
            elseif self.waiting and changes.ended then
                self.goal,self.waiting=nil,nil
            end
        end)
    end
    local state=A.state
    local goal=not (A.char.paused or state.dead or state.inInstance) and destination(action) or nil
    local title=goal and goal.title
    if goal and verbs[goal.kind] and goal.questId then
        local quest=(state.quests or {})[goal.questId]
        local cached=A.Data and A.Data.cache and A.Data.cache[goal.questId]
        title=quest and quest.title or title or cached and cached.title
    end
    local same=sameGoal(self.goal,goal)
    local ids,key=self.handinIDs,self.handinKey
    if not same or goal and goal.kind=="turnin" and self.handinState~=state then ids,key=handins(goal,state) end
    local reroute=same and goal and bypassedCrossing(self,state)
    if not reroute and same and key==self.handinKey and (goal or not api.CurrentStop(owner)) then
        local renamed=title~=self.title
        self.title=title
        if renamed and title and self.owned and api.RenameStop then
            local index=api.CurrentStop(owner)
            if index then api.RenameStop(owner,index,title) end
        end
        self.handinState=state
        self.goal=goal
        if self.journey then
            self.journey.goal,self.journey.action=goal,goal
            local last=self.journey.steps[#self.journey.steps]
            if last.task then
                last.action=goal
                if renamed then last.title=verbs[goal.kind].." "..(title or "任务");A.dirty=true end
            end
        end
        return
    end
    -- Wait for the next normal navigation update after loading or combat.
    if goal and (InCombatLockdown() or not state.position) then return end
    local status=api.JourneyState()
    if not status then return end
    local ours=status.owner==owner
    -- Resubmitting an identical stop only relabels it in ShortestPathForever.
    -- Release our stale route first, without taking a player's replacement route.
    if reroute and (not ours or not api.Cancel(owner)) then return end
    self.owned,self.journey,self.flight,self.guidancePoint=nil,nil,nil,nil
    self.crossingMap=state.position and state.position.map
    self.goal,self.title=goal,title
    self.handinState,self.handinIDs,self.handinKey=state,ids,key
    self.waiting=goal and status.busy and not ours
    if goal and not self.waiting then
        local p=goal.position
        local stop={map=p.map,x=p.x,y=p.y,z=p.z,title=title,hold=true,handins=ids,
            kind=goal.kind=="accept" and "pickup" or goal.kind=="dungeonEnter" and "dungeon" or goal.kind}
        self.owned=api.NavigateRoute(owner,{stop})
        if self.owned then self:Read()
        elseif ours then api.Cancel(owner) end
    elseif ours then
        api.Cancel(owner)
    end
end

-- Guidance copies the whole walk. Read it only when a displayed bend needs its height.
function P:GuidancePoint()
    if self.guidancePoint==nil and self.owned and self.api.Guidance then
        local guide=self.api.Guidance()
        self.guidancePoint=guide and guide.owner==owner and guide.point or false
    end
    return self.guidancePoint
end

function P:For(action)
    if self.owned and sameGoal(self.goal,destination(action)) then return self.goal end
end

-- Only the flight master's live offers may be highlighted or selected for boarding.
function P:TaxiLeg(choices)
    local flight,nav=self.flight,A.Navigation
    if not (flight and choices and flight.from and flight.to and A.FlightData and nav.hbd) then return end
    local function close(id,point)
        local node=A.FlightData.nodes[id]
        local position=node and A.Flights.Position(node,point.map,nav.hbd)
        local distance=position and nav:Distance(position,point)
        return distance and distance<=60
    end
    if not close(choices.from,flight.from) then return end
    local match
    for _,node in pairs(choices.slots) do
        if close(node.id,flight.to) then
            if match then return end
            match={kind="transit",mode="flight",fromTaxi=choices.from,toTaxi=node.id,position=flight.to,departure=flight.from}
        end
    end
    return match
end
