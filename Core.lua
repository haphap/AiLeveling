local addonName, A = ...
_G.AiLeveling = A
A.name = addonName
A.version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName,"Version") or "dev"
A.defaults = { minutes = 60, dungeons = true, classAlerts=true, dungeonAlerts=true, runStats=true, runAlerts=true, role = "DAMAGER",
    scale = 1, alpha = 0.94, arrow = true, pins = true, items = true, highlight = true, worldHighlight = true, scanRares = true,
    combatFold = true, learn = true, waitMinutes = 10, damageStyle = "auto",
    fontScale=1,density="normal",lockWindow=false,trackerDocked=true,trackerWidth=0,trackerHeight=0,detailWidth=1280,detailHeight=800,detailSizeVersion=2,routes=true,minimapPins=true,mapTaskScope="all",waypointUI=true,maxSoulShards=100,
    backgroundStyle="default",trackerTransparency=6,hudTransparency=6,detailTransparency=20,
    partySync=true,autoShareQuests=false,partyAnnouncements=false,dangerMap=true,emergency=true,markTargets=true,
    distanceUnits="yards",transportHints=true,quantity=true,missingChecks=true,rewardAdvice=true,sound=false,gearPreference="nearby",autoAccept=true,autoTurnIn=true,autoGossip=true,autoTaxi=true,autoTrain=true,autoBind=true,autoSellJunk=false,targets=true,levelingStats=true }
A.jobs, A.dirty, A.requestedItems = {}, false, {}

function A:NormalizeSettings(settings)
    if settings.detailSizeVersion~=2 and settings.detailWidth==1260 and settings.detailHeight==660 then
        settings.detailWidth,settings.detailHeight=nil,nil
    end
    settings.detailSizeVersion=2
    settings.accent=nil
    if settings.mode=="fast" then settings.gearPreference="xp" end
    settings.mode=nil
    local choices={role={DAMAGER=true,TANK=true,HEALER=true},
        damageStyle={auto=true,strength=true,agility=true,ranged=true,caster=true,hybrid=true},
        density={compact=true,normal=true,expanded=true},mapTaskScope={all=true,route=true,off=true},
        backgroundStyle={default=true,charcoal=true,navy=true,brown=true},
        distanceUnits={yards=true,meters=true},gearPreference={nearby=true,xp=true}}
    local bounds={scale={0.75,1.5},alpha={0.2,1},minutes={15,240},waitMinutes={0,60},fontScale={0.85,1.2},maxSoulShards={0,100},trackerWidth={0,800},trackerHeight={0,1200},
        detailWidth={960,16384},detailHeight={560,16384}}
    local percent={0,100}
    bounds.trackerTransparency,bounds.hudTransparency,bounds.detailTransparency=percent,percent,percent
    settings.trackerButtonTransparency=nil
    for key,default in pairs(self.defaults) do
        local value=settings[key]
        local invalid=type(value)~=type(default)
        if not invalid and type(value)=="number" then
            local range=bounds[key]
            invalid=value~=value or value==math.huge or value==-math.huge or (range and (value<range[1] or value>range[2]))
        end
        if choices[key] and not choices[key][value] then invalid=true end
        if invalid then settings[key]=default end
    end
    settings.maxSoulShards=math.floor(settings.maxSoulShards)
    for _,key in ipairs({"position","detailPosition","navigationPosition","nearbyPosition"}) do
    local p=settings[key]
    if p then
        local points={TOPLEFT=true,TOP=true,TOPRIGHT=true,LEFT=true,CENTER=true,RIGHT=true,BOTTOMLEFT=true,BOTTOM=true,BOTTOMRIGHT=true}
        if type(p)~="table" or not points[p[1]] or not points[p[2]] or type(p[3])~="number" or type(p[4])~="number" or
            p[3]~=p[3] or p[4]~=p[4] or math.abs(p[3])>10000 or math.abs(p[4])>10000 then settings[key]=nil end
    end
    end
end

function A:NormalizeCharacter(char)
    if self.LevelingTracker then self.LevelingTracker.Normalize(char) end
    if self.DungeonRuns then self.DungeonRuns.Normalize(char) end
    if self.State and self.State.NormalizeQuestText then self.State.NormalizeQuestText(char) end
    if self.CombatXP and self.CombatXP.NormalizeHistory then self.CombatXP.NormalizeHistory(char) end
    if self.Observations then self.Observations.Normalize(char) end
    if type(char.alertDismissedLevel)~="number" or char.alertDismissedLevel<1 or char.alertDismissedLevel>60 then char.alertDismissedLevel=nil end
    char.ignoreRepair=char.ignoreRepair==true or nil
    if type(char.classReminderLevel)~="number" or char.classReminderLevel<1 or char.classReminderLevel>1000 then char.classReminderLevel=nil end
    if type(char.junk)~="table" then char.junk={} end
    for id,value in pairs(char.junk) do
        if type(id)~="number" or id<=0 or id>=2147483648 or id%1~=0 or type(value)~="boolean" then char.junk[id]=nil end
    end
    char.sampleContext=nil
    for _,key in ipairs({"skipped","deferredChains","samples","turnIns","ignoredGear"}) do if type(char[key])~="table" then char[key]={} end end
    for key,value in pairs(char.ignoredGear) do
        if type(key)~="string" or #key>1024 or value~=true then char.ignoredGear[key]=nil end
    end
    for _,key in ipairs({"skipped","deferredChains"}) do
        for id,value in pairs(char[key]) do
            local valid=value==true or key=="skipped" and (value=="ignored" or
                type(value)=="number" and value>=1 and value<=1000 and value%1==0)
            if type(id)~="number" or id<=0 or id>=2147483648 or id%1~=0 or not valid then char[key][id]=nil end
        end
    end
    local flightCount,hearthCount=0,0
    for kind,sample in pairs(char.samples) do
        local valid=type(kind)=="string" and type(sample)=="table" and type(sample.n)=="number" and
            sample.n>=0 and sample.n<=100 and sample.n%1==0 and type(sample.mean)=="number" and
            sample.mean>0 and sample.mean<math.huge and type(sample.m2)=="number" and sample.m2>=0 and sample.m2<math.huge
        if valid and (kind=="quest" or kind=="move" or kind=="recovery" or kind:sub(1,4)=="task") then valid=false end
        if valid and kind:sub(1,11)=="flighttime:" then
            local route,speed=kind:match("^(.-):speed:([^:]+)$")
            valid=#kind<=128 and sample.unit=="seconds" and sample.mean>=1 and sample.mean<=7200 and
                (not speed or speed=="1" or speed=="1.2") and
                (route or kind):match("^flighttime:[%w%.:%-]+:%d+:%d+$")~=nil
            if valid then flightCount=flightCount+1;valid=flightCount<=128 end
        end
        if valid and kind:sub(1,11)=="hearthtime:" then
            valid=kind:match("^hearthtime:v1:%d+$")~=nil and sample.unit=="seconds" and sample.mean>=1 and sample.mean<=120
            if valid then hearthCount=hearthCount+1;valid=hearthCount<=8 end
        end
        if not valid then char.samples[kind]=nil end
    end
    for id,count in pairs(char.turnIns) do
        if type(id)~="number" or id<=0 or type(count)~="number" or count<0 or count%1~=0 then char.turnIns[id]=nil end
    end
    char.dungeon,char.pendingResets=nil,nil
    if not (self.Hearth and self.Hearth.ValidBinding(char.hearthBinding)) then char.hearthBinding=nil end
    local target=char.gearTarget
    if (type(target)~="string" or target=="") and (type(target)~="number" or target<=0 or target>=math.huge or target%1~=0) then char.gearTarget=nil end
    if type(char.gearBaseline)~="number" or char.gearBaseline<0 or char.gearBaseline>19 or char.gearBaseline%1~=0 then char.gearBaseline=nil;char.gearTarget=nil end
    if type(char.attunement)~="string" then char.attunement=nil end
    local region=char.regionTarget
    if region and (type(region)~="table" or type(region.map)~="number" or type(region.title)~="string" or
        type(region.ids)~="table" or #region.ids==0) then char.regionTarget=nil end
    if char.itinerary then char.itinerary=nil;char.locked=nil end
    if char.taskBatch and (not self.Dungeon.ValidTaskBatch or not self.Dungeon.ValidTaskBatch(char.taskBatch)) then char.taskBatch=nil end
    if type(char.serviceStop)=="table" then char.serviceStop.afterTask=nil end
    if char.serviceStop and (not self.Services or not self.Services.ValidStop(char.serviceStop)) then char.serviceStop=nil end
    if type(char.declinedBinding)~="string" or #char.declinedBinding>4096 then char.declinedBinding=nil end
    if char.locked~=nil and (type(char.locked)~="number" or char.locked<=0 or char.locked>=math.huge or char.locked%1~=0) then char.locked=nil end
end

function A:InitializeProfiles(db, char)
    if type(db.profiles)~="table" then
        local previous={}
        for key,value in pairs(db) do previous[key]=value;db[key]=nil end
        db.profiles={["默认"]=previous};db.defaultProfile="默认"
    end
    for name,settings in pairs(db.profiles) do
        if type(name)~="string" or type(settings)~="table" then db.profiles[name]=nil end
    end
    if not db.profiles[db.defaultProfile] then
        db.defaultProfile="默认";db.profiles["默认"]=db.profiles["默认"] or {}
    end
    if not db.profiles[char.profile] then char.profile=db.defaultProfile end
    self.db,self.char,self.settings=db,char,db.profiles[char.profile]
    self:NormalizeSettings(self.settings)
end

function A:SelectProfile(name)
    if not self.db.profiles[name] then return false,"请选择已有配置" end
    if self.LevelingTracker then self.LevelingTracker:Update("profile") end
    self.char.profile,self.settings=name,self.db.profiles[name]
    self:NormalizeSettings(self.settings)
    self:ApplySettings()
    if self.LevelingTracker then self.LevelingTracker:Update("profile") end
    return true
end

function A:CopyProfile(name)
    name=(name or ""):match("^%s*(.-)%s*$")
    if name=="" then return false,"请输入新配置名称" end
    if self.db.profiles[name] then return false,"已有同名配置，请换一个名称" end
    local settings={}
    for key in pairs(self.defaults) do settings[key]=self.settings[key] end
    for _,key in ipairs({"position","detailPosition","navigationPosition","nearbyPosition"}) do
        if self.settings[key] then settings[key]={unpack(self.settings[key])} end
    end
    self.db.profiles[name]=settings
    return self:SelectProfile(name)
end

function A:DeleteProfile(name)
    if name==self.db.defaultProfile then return false,"请先将其他配置设为默认" end
    if self.char.profile==name then self:SelectProfile(self.db.defaultProfile) end
    self.db.profiles[name]=nil
    self.UI.Settings:Refresh()
    return true
end

function A:QuestHistory()
    if not self.ready then return "任务数据正在加载" end
    self.State:Refresh()
    local ids={}
    for id in pairs(self.state.completed) do ids[#ids+1]=id end
    table.sort(ids)
    local lines={"已完成任务 · "..#ids}
    for _,id in ipairs(ids) do
        local q=self.Data:GetQuest(id)
        lines[#lines+1]=id.." · "..(q and q.title or "任务 #"..id)
    end
    return table.concat(lines,"\n")
end

function A:Message(text)
    DEFAULT_CHAT_FRAME:AddMessage("|cff53d6c7AILeveling|r  " .. text)
end

function A:Queue(key, callback)
    self.jobs[key] = coroutine.create(callback)
end

function A:RequestRefresh(redraw)
    self.refreshAt = self.refreshAt or (GetTime() + 0.1)
    if redraw then
        self.redrawAfterRefresh=true
    end
end

local function inTransit()
    return A.Transport and (A.Transport.tram and not A.state.dead or A.Transport:InFlight()) or A.Hearth and A.Hearth:InTransit()
end

function A:Replan(force, manual)
    if not self.ready then return end
    if inTransit() then self.jobs.plan=nil;return end
    local map=self.state.position and self.state.position.map
    -- Progress updates share the running calculation; explicit choices and zone changes replace it.
    if self.jobs.plan and coroutine.status(self.jobs.plan)~="dead" and not force and self.planningMap==map then return end
    if not self.jobs.plan or self.planningMap~=map then self.planMovingAt=nil end
    self.planningManual=manual==true
    if manual then self.planningResumeAt=nil end
    local snapshot,revision={},self.state.revision
    self.planStartXP=self.state.xp
    for key,value in pairs(self.state) do snapshot[key]=value end
    local previous=self.plan
    snapshot.currentTask=previous and previous.routeFocus==snapshot.routeFocus and previous.unverified and previous.origin and previous.origin.map==map and
        previous.fallback and previous.fallback.questId or nil
    snapshot.completed={}
    for id,value in pairs(self.state.completed or {}) do snapshot.completed[id]=value end
    self.planningMap,self.planningRevision=map,revision
    local options={}
    for key,value in pairs(self.settings or {}) do options[key]=value end
    self:Queue("plan", function()
        -- Use the position where planning actually starts, even if the job waited for a stop.
        local pos=self.state.position
        if (pos and pos.map)~=map or snapshot.routeFocus~=self.state.routeFocus then self:Replan(true,manual);return end
        snapshot.position=nil
        if pos then
            snapshot.position={}
            for k,v in pairs(pos) do snapshot.position[k]=v end
        end
        snapshot.runSpeed,snapshot.swimSpeed=self.state.runSpeed,self.state.swimSpeed
        if self.ShortestPath and self.ShortestPath.BeginCosts then self.ShortestPath:BeginCosts(snapshot) end
        local result = self.Planner.Build(snapshot, self.Data, options)
        if inTransit() then return end
        if snapshot.routeFocus~=self.state.routeFocus or map~=(self.state.position and self.state.position.map) then
            self:Replan(true);return
        end
        result.routeFocus=snapshot.routeFocus
        result.itemStock=snapshot.bags
        if self.TaskQueue and self.TaskQueue.StockChanged(result,snapshot.bags,self.state.bags) then
            self:Replan(true);return
        end
        local fresh=self.state.revision==revision
        local goal=result.fallback
        local quest=not fresh and goal and goal.questId and self.Data:GetQuest(goal.questId,self.state)
        if not quest and goal and (self.state.quests or {})[goal.questId] then quest={id=goal.questId} end
        local usable=not fresh and quest and self.Eligibility and
            self.Eligibility.Check(quest,self.state,self.Data) and self.Navigation.StaleAction and
            (goal.kind=="accept" or goal.kind=="objective" or goal.kind=="turnin") and
            not self.Navigation.StaleAction(goal,self.state,result) and
            snapshot.dead==self.state.dead and snapshot.inInstance==self.state.inInstance and snapshot.instanceId==self.state.instanceId and
            (not self.Transport or not self.Transport.Key or self.Transport.Key(snapshot)==self.Transport.Key(self.state))
        if fresh or usable then
            self.plan = result
            self.dirty = true
            self.Navigation:SetPlan(self.plan)
            if fresh and snapshot.walkSearch then self.ShortestPath:RequestCosts(snapshot.walkSearch) end
        end
        -- Finish once, then rebuild from the latest snapshot instead of restarting on every kill.
        if not fresh then self:Replan(true)
        elseif snapshot.xp and self.state.xp and snapshot.maxXP and snapshot.maxXP>0 and
            self.state.xp-snapshot.xp>=snapshot.maxXP*0.02 then self:Replan(true) end
    end)
end

function A:SetBackgroundTransparency(value)
    local settings=self.settings
    if settings.trackerTransparency==value and settings.hudTransparency==value and settings.detailTransparency==value then return end
    settings.trackerTransparency,settings.hudTransparency,settings.detailTransparency=value,value,value
    self.UI:ApplyBackgrounds()
end

function A:SetOption(key, value)
    if key=="levelingStats" and self.LevelingTracker then self.LevelingTracker:Update("option") end
    self.settings[key] = value
    if key=="backgroundStyle" then
        self.UI:ApplyBackgrounds()
        return
    end
    if key=="trackerTransparency" or key=="hudTransparency" or key=="detailTransparency" then
        self.UI:ApplyBackgrounds(key)
        return
    end
    if key=="levelingStats" and self.LevelingTracker then self.LevelingTracker:Update("option") end
    if key=="learn" then
        self.Dungeon.taskActivity=nil;self.Transport:InvalidateSample()
        if self.Hearth then self.Hearth:InvalidateSample() end
    end
    self.UI:ApplyStyle()
    if self.WorldInteract then self.WorldInteract:Refresh() end
    if self.RareScanner then self.RareScanner:Refresh() end
    self.Navigation:RefreshPins()
    if self.QuestAssist then self.QuestAssist:Update(true) end
    if self.Routes then self.Routes:Update(true) end
    if self.ready and (key=="role" or key=="minutes" or key=="dungeons" or key=="waitMinutes" or key=="damageStyle" or key=="gearPreference") then self.State:Refresh(true)
    else self:RequestRefresh() end
    self.dirty = true
end

function A:RestoreSettings()
    if self.LevelingTracker then self.LevelingTracker:Update("settings") end
    for key in pairs(self.settings) do self.settings[key]=nil end
    for key,value in pairs(self.defaults) do self.settings[key]=value end
    self:ApplySettings()
    if self.LevelingTracker then self.LevelingTracker:Update("settings") end
end

function A:ApplySettings()
    self.UI:PlaceNavigation(true)
    self.UI:PlaceNearby()
    for _,entry in ipairs({{self.UI.frame,"position","RIGHT","RIGHT",-60,100},
        {self.UI.details,"detailPosition","CENTER","CENTER",0,0}}) do
        local frame,p=entry[1],self.settings[entry[2]]
        if frame then
            frame:ClearAllPoints()
            if p then frame:SetPoint(p[1],UIParent,p[2],p[3],p[4])
            else frame:SetPoint(entry[3],UIParent,entry[4],entry[5],entry[6]) end
        end
    end
    self.UI:ApplyStyle()
    self.UI.Settings:Refresh()
    self.Transport:InvalidateSample()
    if self.Hearth then self.Hearth:InvalidateSample() end
    if self.ready then self.State:Refresh(true) end
    if self.WorldInteract then self.WorldInteract:Refresh() end
    if self.RareScanner then self.RareScanner:Refresh() end
    self.Navigation:RefreshPins()
    if self.QuestAssist then self.QuestAssist:Update() end
    if self.Routes then self.Routes:Update(true) end
    self.dirty=true
end

function A:TogglePause()
    if self.LevelingTracker then self.LevelingTracker:Update("pause") end
    self.char.paused = not self.char.paused
    if self.char.paused then self.Dungeon.taskActivity=nil end
    if self.LevelingTracker then self.LevelingTracker:Update("pause") end
    self.Transport:InvalidateSample()
    if self.Hearth then self.Hearth:InvalidateSample() end
    if self.WorldInteract then self.WorldInteract:Refresh() end
    if self.RareScanner then self.RareScanner:Refresh() end
    self.Navigation:RefreshPins()
    if self.QuestAssist then self.QuestAssist:Update(true) end
    self.dirty = true
end

function A:Diagnostics()
    local lines = { "AILeveling " .. self.version, "Interface: " .. tostring(self.interface),
        "客户端构建: " .. tostring(self.build),
        "QuestieDB: " .. tostring(C_AddOns.GetAddOnMetadata("QuestieDB", "Version")),
        "QuestieDB contract: " .. tostring(LibQuestieDB and LibQuestieDB.contractVersion),
        "HereBeDragons: " .. tostring(C_AddOns.GetAddOnMetadata("HereBeDragons", "Version")),
        "角色决策版本: " .. tostring(self.state and self.state.revision),
        "已索引任务: " .. tostring(self.Data.count or 0),
        "参考服务 NPC: " .. tostring(self.Data.serviceCount or 0),
        "地面移动估时: 同图步行寻路，缺少路径时按直线估算",
        "参考任务／奖励／经验模型: " .. (self.TaskGuide and table.concat({self.TaskGuide.Counts()},"／") or "0／0／0"),
        "副本锁定信息: " .. tostring(self.state and self.state.instanceLocksKnown),
        "原生保存进度条数: " .. tostring(self.state and self.state.instanceLockouts and #self.state.instanceLockouts or 0),
        "任务日志: "..tostring(self.state and self.state.questCount).."/"..tostring(self.state and self.state.questLimit),
        "通用背包空格: "..tostring(self.state and self.state.freeSlots),
        "最低装备耐久: "..tostring(self.state and self.state.durability),
        "原生飞行状态: "..tostring(self.state and self.state.onTaxi) }
    if self.Observations then self.Observations.Report(lines) end
    local edge=self.Navigation and self.Navigation.edgePin
    lines[#lines+1]="AiLeveling 小地图方向箭头: "..(edge and edge.arrow:IsVisible() and "显示中" or "未显示")
    if self.Navigation and self.Navigation.WorldMarkerStatus then
        lines[#lines+1]="实景导航距离: "..self.Navigation:WorldMarkerStatus()
    end
    local waypoint=WaypointUIAPI and WaypointUIAPI.Navigation
    local pin=waypoint and waypoint.GetUserNavigation and waypoint.GetUserNavigation()
    if pin then lines[#lines+1]="WaypointUI 路点来源: "..tostring(pin.flags or "未标明") end
    local spf=ShortestPathForever and ShortestPathForever.API
    local trip=spf and spf.JourneyState and spf.JourneyState()
    if trip and trip.owner then lines[#lines+1]="Shortest Path Forever 路线来源: "..tostring(trip.owner) end
    if self.Progression and self.state and self.Experience then
        local curve,source=self.Progression.Curve(self.state)
        lines[#lines+1]="升级经验门槛: "..(curve and "参考表与当前门槛已匹配" or source)
    end
    for _, missing in ipairs(self.missing or {}) do lines[#lines + 1] = "缺少接口: " .. missing end
    return table.concat(lines, "\n")
end

function A:Initialize()
    local version, build, _, interface = GetBuildInfo()
    self.clientVersion=version
    self.build = build
    self.interface = interface
    AiLevelingDB = type(AiLevelingDB)=="table" and AiLevelingDB or {}
    AiLevelingCharDB = type(AiLevelingCharDB)=="table" and AiLevelingCharDB or {}
    self:InitializeProfiles(AiLevelingDB,AiLevelingCharDB)
    self:NormalizeCharacter(self.char)
    self.Transport:RestoreFlights(self.char)
    self.state = { revision = 0, completed = {}, quests = {} }
    self.UI:Create()
    self.QuestAssist:Create()
    self.Navigation:Initialize()
    self.missing = {}
    local capabilities = {
        {"C_QuestLog.GetInfo", C_QuestLog and C_QuestLog.GetInfo},
        {"C_QuestLog.GetAllCompletedQuestIDs", C_QuestLog and C_QuestLog.GetAllCompletedQuestIDs},
        {"C_QuestLog.GetQuestObjectives", C_QuestLog and C_QuestLog.GetQuestObjectives},
        {"C_QuestLog.ReadyForTurnIn", C_QuestLog and C_QuestLog.ReadyForTurnIn},
        {"C_Map.GetPlayerMapPosition", C_Map and C_Map.GetPlayerMapPosition},
        {"C_Container.GetContainerItemInfo", C_Container and C_Container.GetContainerItemInfo},
        {"C_Item.GetItemInfo", C_Item and C_Item.GetItemInfo},
        {"C_Item.GetItemInfoInstant", C_Item and C_Item.GetItemInfoInstant},
        {"C_Item.GetItemStats", C_Item and C_Item.GetItemStats},
        {"C_Item.RequestLoadItemDataByID", C_Item and C_Item.RequestLoadItemDataByID},
        {"UnitOnTaxi", UnitOnTaxi},
    }
    for _, c in ipairs(capabilities) do if type(c[2]) ~= "function" then self.missing[#self.missing + 1] = c[1] end end
    if WOW_PROJECT_ID ~= WOW_PROJECT_CAMELOT or not WOW_PROJECT_CAMELOT or interface ~= 16001 then
        self.error = "此开发构建仅适配 Forever（Interface 16001）。"
    elseif #self.missing > 0 then
        self.error = "关键接口缺失，请打开数据页查看。"
    else
        local ok, message = self.Data:Connect(LibQuestieDB)
        if not ok then self.error = message end
    end
    if self.error then self.UI:Render(); return end
    if self.WorldInteract then self.WorldInteract:Initialize() end
    self.ready = true
    if self.RareScanner then self.RareScanner:Initialize() end
    if self.Party then self.Party:Initialize() end
    self.State:Refresh(true,false)
    self:Queue("index", function()
        self.Data:BuildIndex()
        self.indexReady = true
        self.State:Refresh(true,false)
    end)
    self:Message("开发构建已加载。/ail 打开详情，/ail status 查看状态。")
end

function A:Start()
    local ok,message=xpcall(function() self:Initialize() end,function(err)
        geterrorhandler()(err)
        return tostring(err)
    end)
    if not ok then
        self.ready=false
        self.jobs={}
        self.startupError=message
        self:Message("加载失败："..message)
        if self.UI then self.UI:ShowStartupError(message) end
    end
    return ok
end

local frame = CreateFrame("Frame")
A.frame = frame
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(_, event, ...)
    if event:sub(1,15)=="UNIT_SPELLCAST_" then
        if A.ready and A.Hearth and A.Hearth:Event(event,...) then
            A.dirty=true
            A:RequestRefresh()
        end
        if A.ready and A.CombatXP and event=="UNIT_SPELLCAST_SUCCEEDED" then A.CombatXP.Event(event,...) end
        return
    end
    if event=="CHAT_MSG_SYSTEM" then
        if A.ready and A.DungeonRuns then A.DungeonRuns:Event(event,...) end
        return
    end
    if A.ready and A.Party then A.Party:Event(event,...) end
    if A.ready and A.LevelingTracker and (event=="PLAYER_ENTERING_WORLD" or event=="PLAYER_XP_UPDATE" and (...)=="player" or
        event=="PLAYER_FLAGS_CHANGED" and (...)=="player" or event=="PLAYER_LEVEL_UP" or event=="PLAYER_DEAD" or
        event=="PLAYER_ALIVE" or event=="PLAYER_UNGHOST" or event=="PLAYER_LOGOUT") then A.LevelingTracker:Update(event) end
    if A.ready and A.DungeonRuns and (event=="PLAYER_ENTERING_WORLD" or event=="PLAYER_DEAD" or
        event=="PLAYER_ALIVE" or event=="PLAYER_UNGHOST" or event=="PLAYER_LOGOUT") then A.DungeonRuns:Event(event) end
    if A.ready and A.State and A.State.QuestOffersEvent then A.State:QuestOffersEvent(event,...) end
    local hearthChanged=A.ready and A.Hearth and A.Hearth:Event(event,...)
    if hearthChanged then A.dirty=true end
    if A.ready and A.Services then A.Services:Event(event,...) end
    if A.ready and A.Dungeon and A.Dungeon.EncounterEvent then A.Dungeon:EncounterEvent(event,...) end
    if A.ready and A.CombatXP and (event=="UPDATE_EXHAUSTION" or event=="CHAT_MSG_COMBAT_XP_GAIN" or event=="LOOT_OPENED" or
        event=="PLAYER_REGEN_DISABLED" or event=="PLAYER_REGEN_ENABLED" or event=="PLAYER_ENTERING_WORLD" or
        event=="ENCOUNTER_END" or event=="PLAYER_DEAD" or event=="PLAYER_LOGOUT") then
        A.CombatXP.Event(event,...)
    end
    if event == "ADDON_LOADED" then
        if ... ~= addonName then return end
        A:Start()
        if not A.ready then return end
        for _, name in ipairs({"PLAYER_ENTERING_WORLD", "QUEST_LOG_UPDATE", "QUEST_WATCH_UPDATE", "QUEST_ACCEPTED",
            "QUEST_DATA_LOAD_RESULT", "QUEST_REMOVED", "QUEST_TURNED_IN", "QUEST_COMPLETE", "QUEST_PROGRESS", "QUEST_FINISHED", "GOSSIP_SHOW", "GOSSIP_CLOSED", "QUEST_GREETING", "QUEST_DETAIL", "PLAYER_LEVEL_UP", "PLAYER_XP_UPDATE",
            "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "PLAYER_MONEY", "GROUP_ROSTER_UPDATE", "CHAT_MSG_ADDON", "PARTY_LEADER_CHANGED", "UNIT_CONNECTION", "UNIT_NAME_UPDATE", "PLAYER_ROLES_ASSIGNED", "UNIT_SPEED", "PLAYER_TARGET_CHANGED", "PLAYER_FLAGS_CHANGED", "PLAYER_LOGOUT",
            "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "PLAYER_UPDATE_RESTING", "UPDATE_EXHAUSTION", "LOOT_OPENED", "CHAT_MSG_COMBAT_XP_GAIN", "MINIMAP_UPDATE_TRACKING", "PLAYER_DIFFICULTY_CHANGED", "PLAYER_ALIVE", "PLAYER_DEAD", "PLAYER_UNGHOST", "PLAYER_REGEN_ENABLED",
            "PLAYER_REGEN_DISABLED", "GET_ITEM_INFO_RECEIVED", "BAG_UPDATE_COOLDOWN", "BAG_OPEN", "BAG_CLOSED", "UPDATE_INVENTORY_DURABILITY", "MERCHANT_SHOW", "MERCHANT_CLOSED"}) do
            frame:RegisterEvent(name)
        end
        for _, name in ipairs({"SKILL_LINES_CHANGED", "UPDATE_FACTION", "SPELLS_CHANGED"}) do
            frame:RegisterEvent(name)
        end
        frame:RegisterEvent("TRAIT_CONFIG_UPDATED")
        frame:RegisterEvent("ACTIVE_COMBAT_CONFIG_CHANGED")
        for _,name in ipairs({"TAXIMAP_OPENED","TAXIMAP_CLOSED","TAXI_NODE_STATUS_CHANGED","HEARTHSTONE_BOUND","UPDATE_INSTANCE_INFO","UI_ERROR_MESSAGE","UI_INFO_MESSAGE"}) do frame:RegisterEvent(name) end
        for _,name in ipairs({"TRAINER_SHOW","TRAINER_UPDATE","TRAINER_CLOSED","TRAINER_DESCRIPTION_UPDATE","TRAINER_SERVICE_INFO_NAME_UPDATE","CONFIRM_BINDER"}) do frame:RegisterEvent(name) end
        for _,name in ipairs({"ENCOUNTER_START","ENCOUNTER_END","CHAT_MSG_SYSTEM"}) do frame:RegisterEvent(name) end
        for _,name in ipairs({"UNIT_SPELLCAST_START","UNIT_SPELLCAST_SUCCEEDED","UNIT_SPELLCAST_FAILED","UNIT_SPELLCAST_FAILED_QUIET","UNIT_SPELLCAST_INTERRUPTED"}) do
            frame:RegisterUnitEvent(name,"player")
        end
        local partyCasts=CreateFrame("Frame")
        partyCasts:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED","party1","party2","party3","party4")
        partyCasts:SetScript("OnEvent",function(_,event,...)
            if A.ready and A.CombatXP then A.CombatXP.Event(event,...) end
        end)
        if C_TooltipInfo and (C_TooltipInfo.GetHyperlink or C_TooltipInfo.GetTrainerService) then frame:RegisterEvent("TOOLTIP_DATA_UPDATE") end
        if C_Spell and C_Spell.GetSpellDescription then frame:RegisterEvent("SPELL_TEXT_UPDATE") end
        A.Instances:Request()
    elseif event=="PLAYER_LEVEL_UP" then
        local level=...
        -- UnitLevel may still reflect the old level when the event arrives.
        if type(level)=="number" then A.awaitLevel=level;A.levelDeadline=GetTime()+5 end
        A:RequestRefresh(true)
    elseif event=="ZONE_CHANGED" or event=="ZONE_CHANGED_INDOORS" or event=="PLAYER_UPDATE_RESTING" then
        local batch=A.state.taskBatch
        if event=="PLAYER_UPDATE_RESTING" or A.state.inInstance and A.state.instanceId==349 or batch and not (batch.entered or A.state.inInstance) then A:RequestRefresh() end
    elseif event=="MINIMAP_UPDATE_TRACKING" then
        A.Navigation:DrawPins()
    elseif event=="LOOT_OPENED" or event=="CHAT_MSG_COMBAT_XP_GAIN" or event=="UPDATE_EXHAUSTION" or event=="CHAT_MSG_ADDON" then
        return
    elseif event=="QUEST_COMPLETE" then
        A.QuestAssist:RewardDialog(true)
    elseif event=="QUEST_FINISHED" then
        A.QuestAssist:RewardDialog(false)
    elseif event=="UPDATE_INSTANCE_INFO" then
        A.Instances:Capture();A:RequestRefresh()
    elseif event=="UI_ERROR_MESSAGE" or event=="UI_INFO_MESSAGE" then
        A.Instances:Error(...)
    elseif event == "QUEST_ACCEPTED" then
        local id = ...
        if A.Observations then A.Observations.Contact("accept",id) end
        if A.State.confirmed then A.State.confirmed[id] = nil end
        A:RequestRefresh()
    elseif event=="QUEST_DATA_LOAD_RESULT" then
        local id,success=...
        if success and A.state.quests and A.state.quests[id] then A:RequestRefresh() end
    elseif event == "QUEST_TURNED_IN" then
        local id=...
        local before=A.char.turnIns[id] or 0
        A.State:TurnedIn(id)
        if (A.char.turnIns[id] or 0)>before then
            if A.Observations then A.Observations.Contact("turnin",id) end
            if A.LevelingTracker then A.LevelingTracker:QuestTurnedIn() end
            if A.UI and A.UI.DungeonTurnedIn then A.UI:DungeonTurnedIn(id) end
        end
        A:RequestRefresh()
    elseif event=="UNIT_SPEED" then
        if (...)=="player" then A.State.Movement(A.state) end
    elseif event == "PLAYER_REGEN_ENABLED" then
        A.UI:PlaceNavigation()
        A.QuestAssist:ApplyPending()
        A.UI:Combat(false)
    elseif event=="PLAYER_TARGET_CHANGED" then
        A.QuestAssist:TargetStatus()
    elseif event == "PLAYER_REGEN_DISABLED" then
        if A.UI.navDragging then A.UI.navDragDeferred=true end
        A.UI:Combat(true)
    elseif event=="PLAYER_MONEY" then
        if A.state.inInstance then A:RequestRefresh() end
    elseif event == "BAG_UPDATE_COOLDOWN" then
        A.QuestAssist:Cooldowns()
        if (A.state.bags[6948] or 0)>0 and C_Container and C_Container.GetItemCooldown then
            local start,duration,enabled=C_Container.GetItemCooldown(6948)
            local now,old=GetTime(),A.state.hearthReady
            local ready=start and duration and (enabled==1 or enabled==true) and start+duration or nil
            if ready and ready<=now then ready=0 end
            if old and old<=now then old=0 end
            if ready~=old then A:RequestRefresh() end
        end
    elseif event == "PLAYER_XP_UPDATE" then
        if (...)=="player" then
            A.state.xp,A.state.maxXP=UnitXP("player"),UnitXPMax("player")
            if A.UI and A.UI.UpdateTrackerXP then A.UI:UpdateTrackerXP(A.state) end
            if UnitLevel("player")~=A.state.level then A:RequestRefresh()
            elseif A.indexReady and A.planStartXP and A.state.maxXP>0 and
                A.state.xp-A.planStartXP>=A.state.maxXP*0.02 then
                -- Include XP earned away from quest objectives without restarting on every kill.
                A:Replan()
            end
        end
    elseif event=="TAXIMAP_OPENED" then
        A.Transport:CaptureTaxi(false,...);A:RequestRefresh()
        A.Navigation:RefreshTaxiMarker()
        -- The game creates or repositions its node buttons during this same event.
        C_Timer.After(0,A.Navigation.TaxiMapDrawn)
    elseif event=="TRAIT_CONFIG_UPDATED" or event=="ACTIVE_COMBAT_CONFIG_CHANGED" then
        A.Talents.treeDirty=true
        A.Gear.snapshot=nil
        A:RequestRefresh()
    elseif event=="TAXIMAP_CLOSED" then
        A.Transport:CloseTaxiMap()
    elseif event=="HEARTHSTONE_BOUND" then
        A.State:Refresh(true)
    elseif event == "BAG_OPEN" or event == "BAG_CLOSED" then
        A.QuestAssist:Highlight()
    elseif event == "TOOLTIP_DATA_UPDATE" or event == "SPELL_TEXT_UPDATE" then
        local id=...
        local pending=A.Items and (event=="TOOLTIP_DATA_UPDATE" and A.Items.tooltipData or event=="SPELL_TEXT_UPDATE" and A.Items.spellData)
        if id and pending and pending[id] then
            pending[id]=nil
            A:RequestRefresh(true)
        end
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        local id = ...
        if A.requestedItems[id] then
            A.requestedItems[id] = nil
            A:RequestRefresh(true)
        end
    else
        if event=="SPELLS_CHANGED" or event=="PLAYER_ENTERING_WORLD" then A.Gear.snapshot=nil end
        if A.Merchant then A.Merchant:Event(event) end
        if event=="TAXI_NODE_STATUS_CHANGED" or event=="PLAYER_ENTERING_WORLD" or event=="UPDATE_FACTION" then
            A.Transport.dirty=true
            if event=="TAXI_NODE_STATUS_CHANGED" then
                A.Transport:InvalidateFlights()
                if A.Transport.taxiMapOpen then A.Transport:CaptureTaxi(true);A.Navigation:RefreshTaxiMarker() end
            end
        end
        if event=="PLAYER_ENTERING_WORLD" then A.Instances:Request();A.Transport:World() end
        if (event=="SKILL_LINES_CHANGED" or event=="UPDATE_FACTION" or event=="SPELLS_CHANGED") and A.UI.Browser then
            A.UI.Browser.entriesRevision=nil
        end
        A:RequestRefresh(event=="BAG_UPDATE_DELAYED" or event=="SKILL_LINES_CHANGED" or event=="UPDATE_FACTION")
    end
    if A.ready and A.QuestAssist and A.QuestAssist.DialogEvent then A.QuestAssist:DialogEvent(event) end
end)

local jobOrder={"index","plan","quest:dialog","service:bind","endgame"}
local tick = 0
frame:SetScript("OnUpdate", function(_, elapsed)
    if not A.ready then return end
    if inTransit() then A.jobs.plan=nil end
    if A.refreshAt and GetTime() >= A.refreshAt then
        A.refreshAt = nil
        A.State:Refresh()
        if A.awaitLevel then
            if (A.state.level or 0)<A.awaitLevel and GetTime()<A.levelDeadline then
                A.refreshAt=GetTime()+0.4
            else A.awaitLevel,A.levelDeadline=nil,nil end
        end
        if A.redrawAfterRefresh then
            A.redrawAfterRefresh=nil;A.dirty=true
            local browser=A.UI.Browser
            if browser and browser.mode==4 then browser.entriesRevision=nil end
        end
        if A.Merchant then A.Merchant:SellJunk() end
    end
    local start = debugprofilestop()
    local budget=2
    for _, key in ipairs(jobOrder) do
        if key=="plan" then
            local busy=A.jobs.plan and (InCombatLockdown() or GetUnitSpeed and GetUnitSpeed("player")>0)
            if not A.jobs.plan then A.planningResumeAt,A.planMovingAt=nil,nil
            elseif not A.planningManual then
                -- Debounce bursts, but do not reset the deadline every moving frame.
                -- Keep a small budget until movement/combat ends.
                if busy then
                    budget=0.7
                    local now=GetTime()
                    A.planMovingAt=A.planMovingAt or now+0.3
                    if now<A.planMovingAt then
                        if not A.planningResumeAt then A.dirty=true end
                        A.planningResumeAt=A.planMovingAt
                    elseif A.planningResumeAt then
                        A.planningResumeAt=nil
                        A.State:Position()
                        local pos=A.state.position
                        if A.planningMap~=(pos and pos.map) or A.planningRevision~=A.state.revision then A:Replan(true) end
                    end
                elseif A.planningResumeAt and GetTime()>=A.planningResumeAt then
                    A.planningResumeAt=nil
                    A.State:Position()
                    local pos=A.state.position
                    if A.planningMap~=(pos and pos.map) or A.planningRevision~=A.state.revision then A:Replan(true) end
                    A.dirty=true
                end
            end
            if A.jobs.plan and not A.planningResumeAt and not busy then A.planMovingAt=nil;budget=6 end
        end
        local job = A.jobs[key]
        if key=="plan" and A.planningResumeAt then job=nil end
        while job do
            local ok, err = coroutine.resume(job)
            if not ok then
                A.jobs[key] = nil
                A.error = "计算失败：" .. tostring(err)
                A.dirty = true
                geterrorhandler()(err)
                break
            elseif coroutine.status(job) == "dead" then
                if A.jobs[key] == job then A.jobs[key] = nil end
                break
            end
            if (key~="index" and key~="plan") or A.jobs[key]~=job or debugprofilestop()-start>=budget then break end
        end
        if debugprofilestop() - start >= budget then break end
    end
    tick = tick + elapsed
    if tick >= 0.2 then
        tick = 0
        A.State:Position()
        A.Transport:Update()
        if A.Hearth then A.Hearth:Update() end
        A.Instances:Update()
        if A.CombatXP then A.CombatXP.Tick() end
        A.Dungeon:UpdateTaskActivity(A.state)
        if A.LevelingTracker then A.LevelingTracker:Update() end
        if A.DungeonRuns then A.DungeonRuns:Tick() end
        if A.Endgame then A.Endgame.Tick() end
        A.Navigation:Update()
        if A.Party then A.Party:Update() end
        if A.Routes then A.Routes:Update() end
        if A.Dangers then A.Dangers:Update() end
        if A.dirty then A.UI:Render(); A.dirty = false end
        if A.UI.LevelAlerts then A.UI.LevelAlerts:Update() end
    end
end)

SLASH_AILEVELING1, SLASH_AILEVELING2 = "/ail", "/aileveling"
SlashCmdList.AILEVELING = function(command)
    if A.startupError then A.UI:ShowStartupError(A.startupError);return end
    if not A.UI.frame then return end
    if command == "status" then A.UI:ShowText(A:Diagnostics(),"运行诊断")
    elseif command=="runs" then A.UI:ShowRuns()
    elseif command=="t05" then A.UI:ShowSetQuests()
    elseif command=="keys" then A.UI.details:Show();A.UI:SelectTab(12)
    elseif command=="history" then A.UI:ShowText(A:QuestHistory(),"已完成任务")
    elseif command=="stats" and A.LevelingTracker then A.UI:ShowText(A.LevelingTracker:Report(),"练级统计")
    elseif command=="bags" then A.UI.Settings:ShowBags()
    elseif command=="party" then A.UI.Settings:ShowParty()
    elseif command=="talents" then A.Talents:Show()
    elseif command == "pause" then A:TogglePause()
    elseif command == "resume" then
        A.Selection:Clear()
        A.char.serviceStop=nil
        if A.Services then A.Services.binding=nil end
        if A.LevelingTracker then A.LevelingTracker:Update("resume") end
        A.char.paused=false
        if A.LevelingTracker then A.LevelingTracker:Update("resume") end
        A.Navigation.manual=nil
        A.State:Refresh(true)
    elseif command:match("^way ") then
        local map, x, y = command:match("^way (%d+) ([%d.]+) ([%d.]+)$")
        map, x, y = tonumber(map), tonumber(x), tonumber(y)
        if map and x and y and x <= 100 and y <= 100 and C_Map.GetMapInfo(map) then
            A.Navigation.manual = {map=map,x=x/100,y=y/100}
            A.Transport:InvalidateSample()
            if A.Hearth then A.Hearth:InvalidateSample() end
            A.QuestAssist:Update()
            A.Navigation:RefreshPins(true); A.dirty = true
        else A:Message("格式：/ail way 地图ID 横坐标 纵坐标（0—100）") end
    elseif command == "audit" then
        if not A.ready then return end
        if not A.indexReady then A:Message("任务索引尚未完成，请稍后盘点。"); return end
        A:Queue("index", function()
            local report = A.Data:Audit()
            A.UI:ShowText(report,"数据库覆盖情况")
        end)
    else A.UI:ToggleDetails() end
end
