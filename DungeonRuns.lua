local _,A=...
local R={}
A.DungeonRuns=R
local limit=50
function R:Clear()
    A.char.dungeonRuns={}
    self.active,self.notice,self.before,self.enabled=nil,nil,nil,nil
    A.dirty=true
end

local function clock() return GetServerTime and GetServerTime() or time() end
local function valid(n) return type(n)=="number" and n>=0 and n<1e12 and n%1==0 end
local function money()
    local n=GetMoney and GetMoney()
    if (not issecretvalue or not issecretvalue(n)) and (not canaccessvalue or canaccessvalue(n)) and valid(n) then return n end
end

-- Keep only per-character observations; no party identifiers or wallet balances.
function R.Normalize(char)
    local rows={}
    for _,v in ipairs(type(char.dungeonRuns)=="table" and char.dungeonRuns or {}) do
        if type(v)=="table" and valid(v.id) and valid(v.difficulty) and valid(v.start) and valid(v.last)
            and v.last>=v.start and type(v.name)=="string" and #v.name<=200 and not v.name:find("[|%c]")
            and valid(v.seconds) and valid(v.deaths) and valid(v.xp) then
            local r={id=v.id,difficulty=v.difficulty,start=v.start,last=v.last,name=v.name,seconds=v.seconds,
                deaths=v.deaths,xp=v.xp,net=type(v.net)=="number" and valid(math.abs(v.net)) and v.net or nil,
                kills={},bosses=0,reset=v.reset==true}
            for id in pairs(type(v.kills)=="table" and v.kills or {}) do
                if valid(id) then r.kills[id]=true;r.bosses=r.bosses+1 end
                if r.bosses>=64 then break end
            end
            rows[#rows+1]=r
            if #rows>=limit then break end
        end
    end
    char.dungeonRuns=rows
end

local function duration(t)
    if t>=3600 then return ("%d:%02d:%02d"):format(math.floor(t/3600),math.floor(t/60)%60,t%60) end
    return ("%02d:%02d"):format(math.floor(t/60),t%60)
end

local function totals(r)
    local text=("%s · 首领 %d · 死亡 %d"):format(duration(r.seconds),r.bosses,r.deaths)
    if r.xp>0 then text=text.." · +"..r.xp.." 经验" end
    if r.net and r.net~=0 then
        local n=math.abs(r.net)
        text=text..(" · %s%d金%d银%d铜"):format(r.net<0 and "−" or "+",math.floor(n/10000),math.floor(n/100)%100,n%100)
    end
    return text
end

function R:Recent()
    local now,count=clock(),0
    for _,r in ipairs(A.char.dungeonRuns) do
        if r.start>now-3600 and r.start<=now then count=count+1 end
    end
    return ("近 1 小时 %d 趟"):format(count)
end

R.Duration=duration

-- A partial run counts as time spent, never as proof of a full clear.
function R:Summary()
    local rows=A.char.dungeonRuns
    local current=rows[1]
    local seconds,bosses,n,t,net=0,0,0,0,0
    for _,r in ipairs(rows) do
        seconds=seconds+r.seconds
        bosses=bosses+r.bosses
        if r.id==current.id and r.difficulty==current.difficulty and r~=self.active then
            n=n+1;t=t+r.seconds
            net=net and r.net and net+r.net
        end
    end
    local sample=n>0 and (current.name.." · 同难度已离本 "..n.." 趟 · 平均 "..duration(math.floor(t/n)))
    if net and t>=60 then
        sample=sample..(" · 每小时净变化 %+.2f 金"):format(net*3600/t/10000)
    end
    return #rows,seconds,bosses,sample
end

local function trackedXP()
    return A.LevelingTracker and A.LevelingTracker.sessionXP or 0
end

function R:Sample()
    local r=self.active
    if not r then return end
    local now,xp,cash=clock(),trackedXP(),money()
    r.seconds=r.seconds+math.max(0,now-r.last)
    r.last=now
    r.xp=r.xp+math.max(0,xp-self.xp)
    r.net=r.net and cash and self.cash and r.net+cash-self.cash
    self.cash,self.xp=cash,xp
end

function R:Notice(heading,title,body,id)
    if not A.settings.runAlerts or A.char.paused then return end
    local key=id and "reference:"..id
    local known=key and A.DungeonCatalog and A.DungeonCatalog.entries[key]
    self.notice={heading=heading,title=title,body=body,dungeonId=known and key,expires=GetTime()+15}
end

local function insert(r)
    local rows=A.char.dungeonRuns
    table.insert(rows,1,r)
    if #rows>limit then table.remove(rows) end
end

function R:World()
    local name,kind,difficulty,_,_,_,_,id=GetInstanceInfo()
    local inside=kind=="party" and valid(id) and id>0 and valid(difficulty)
    local r=self.active
    if not r and not inside then return end
    if r and inside and id==r.id and difficulty==r.difficulty then return end
    self:Sample()
    self.active,self.before,self.notice=nil,nil,nil
    if r then
        A.dirty=true
        if not UnitIsDeadOrGhost("player") and not inside and kind~="raid" then
            self:Notice("已离本 · "..self:Recent(),r.name,totals(r),r.id)
        end
    end
    if not inside or A.settings.runStats==false or UnitIsDeadOrGhost("player") then return end
    if A.Instances then A.Instances.entryError=nil end
    local now=clock()
    self.xp,self.cash=trackedXP(),money()
    -- The map ID identifies a dungeon, not a particular copy. Reuse the last
    -- record on a quick return unless a reset or a repeat kill proves otherwise.
    r=A.char.dungeonRuns[1]
    local resume=r and not r.reset and r.id==id and r.difficulty==difficulty and now>=r.last and now-r.last<1800
    if resume then
        self.before={seconds=r.seconds,xp=r.xp,deaths=r.deaths,net=r.net,last=r.last,start=now}
        r.last=now
    else
        r={name=name or ("副本 #"..id),id=id,difficulty=difficulty,start=now,last=now,
            seconds=0,xp=0,deaths=0,kills={},bosses=0,net=self.cash and 0}
        insert(r)
    end
    self.active=r
    A.dirty=true
    if not resume then
        local s=A.state
        local hint=s.freeSlots and ("背包剩余 "..s.freeSlots.." 格") or "已开始计时"
        if s.durability then hint=hint..(" · 最低耐久 %.0f%%"):format(s.durability*100) end
        self:Notice("开始刷本 · "..self:Recent(),r.name,hint,id)
    end
end

-- Called only for confirmed, matched encounter start/end events.
function R:Kill(instance,difficulty,id)
    local r=self.active
    if not r or r.id~=instance or r.difficulty~=difficulty then return end
    local base=self.before
    if base and r.kills[id] then
        self:Sample()
        local new={id=r.id,name=r.name,difficulty=r.difficulty,start=base.start,last=r.last,
            xp=r.xp-base.xp,seconds=r.seconds-base.seconds,deaths=r.deaths-base.deaths,
            net=r.net and base.net and r.net-base.net,kills={},bosses=0}
        r.xp,r.seconds,r.deaths,r.net,r.last=base.xp,base.seconds,base.deaths,base.net,base.last
        insert(new)
        r=new;self.active=r
    end
    self.before=nil
    if not r.kills[id] and r.bosses<64 then r.kills[id]=true;r.bosses=r.bosses+1 end
end

function R:Event(event,message)
    if event=="PLAYER_ENTERING_WORLD" then
        self:World()
        -- Allow one retry after the loading screen for a late instance ID.
        self.recheckAt=GetTime()+1
    elseif event=="PLAYER_LOGOUT" then self:Sample()
    elseif event=="PLAYER_DEAD" then
        if self.active and not self.dead then self.active.deaths=self.active.deaths+1 end
        self.dead=true
    elseif event=="PLAYER_ALIVE" or event=="PLAYER_UNGHOST" then
        self.dead=nil
        if not self.active and IsInInstance() then self:World() end
    elseif event=="CHAT_MSG_SYSTEM" and not self.active and INSTANCE_RESET_SUCCESS then
        local r=A.char.dungeonRuns[1]
        if r and (not issecretvalue or not issecretvalue(message)) and (not canaccessvalue or canaccessvalue(message))
            and message==INSTANCE_RESET_SUCCESS:format(r.name) then
            r.reset=true
            self:Notice("已重置 · "..self:Recent(),r.name,"下次进入将另计一趟。",r.id)
        end
    end
end

function R:Footer()
    local r=self.active
    if r then return ("在本 %s · 首领 %d · 死亡 %d"):format(duration(r.seconds),r.bosses,r.deaths) end
end

function R:Tick()
    local now=GetTime()
    if self.notice and (now>=self.notice.expires or not A.settings.runAlerts) then self.notice=nil end
    if self.nextTick and self.nextTick>now then return end
    self.nextTick=now+1
    local enabled=A.settings.runStats~=false
    if self.enabled~=enabled then
        self.enabled=enabled
        if not enabled then
            self:Sample()
            self.active,self.before,self.notice=nil,nil,nil
            A.dirty=true
        elseif not self.active and A.state.instanceType=="party" then self:World() end
    end
    if self.recheckAt and now>=self.recheckAt then
        self.recheckAt=nil
        if enabled then self:World() end
    end
    local ui=A.UI
    if self.active then
        self:Sample()
        if ui.tracker and ui.tracker.run then ui.tracker.pace:SetText(self:Footer()) end
    end
    if ui and ui.selectedTab==6 and ui.details:IsShown() and not ui.exporting and ui.RefreshRunValues then
        ui:RefreshRunValues()
    end
end
