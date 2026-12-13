local _,A=...
local UI=A.UI
local L={}
UI.LevelAlerts=L

-- Offers belong to the published plan. Never run eligibility or dungeon scans
-- on the HUD tick, or dispatch a button against a newer snapshot.
function L:HasOffers()
    local p,s,c=A.plan,A.state,A.settings
    if not p or not s or p.revision~=s.revision or
        (p.origin and p.origin.map and (not s.position or p.origin.map~=s.position.map)) then return false end
    if self.plan~=p or self.classes~=c.classAlerts or self.dungeons~=c.dungeonAlerts or self.enabled~=c.dungeons then
        local old=self.level==s.level and self.rows and self.rows[self.index]
        self.plan,self.classes,self.dungeons,self.enabled=p,c.classAlerts,c.dungeonAlerts,c.dungeons
        self.rows,self.index={},1
        local function add(list)
            for _,row in ipairs(list or {}) do
                self.rows[#self.rows+1]=row
                if old and row.questId==old.questId and row.dungeonId==old.dungeonId then self.index=#self.rows end
            end
        end
        if self.classes~=false then
            if s.level==58 and p.setOffer then add({p.setOffer}) end
            for _,row in ipairs(p.classOpenings or {}) do
                if s.level~=58 or not p.setOffer or row.questId~=p.setOffer.questId then add({row}) end
            end
        end
        if self.enabled~=false and self.dungeons~=false then add(p.dungeonOpenings) end
    end
    return #self.rows>0
end

local function available(notice)
    local s=A.state
    if not A.ready or not s or s.dead or A.char.paused or InCombatLockdown()
        or not UI.frame or not UI.frame:IsShown() or UI.details and UI.details:IsShown() then return false end
    if notice then return true end
    return A.indexReady and not A.awaitLevel and s.completionKnown~=false
        and not (s.inInstance or s.onTaxi or s.taskBatch or A.char.serviceStop)
        and not (A.Navigation and A.Navigation.manual)
        and not (A.Transport and (A.Transport.tram or A.Transport:InFlight())) and not (A.Hearth and A.Hearth:InTransit())
end

function L:Dismiss()
    if self.frame.offer.heading then
        if A.DungeonRuns.notice==self.frame.offer then A.DungeonRuns.notice=nil end
    else A.char.alertDismissedLevel=self.level end
    self.frame:Hide()
end

function L:Reopen()
    if A.DungeonRuns then A.DungeonRuns.notice=nil end
    A.char.alertDismissedLevel=nil
    self:Update()
end

function L:Choose(details)
    local f=self.frame
    if f.offer.heading then
        if not available(true) or not f:IsShown() or f.offer~=A.DungeonRuns.notice then return end
        self:Dismiss()
        if details and f.offer.dungeonId then
            UI.details:Show()
            UI.Browser:ClearSearch()
            UI.Dungeon.selected=f.offer.dungeonId
            UI:SelectTab(4)
        else
            UI:ShowRuns()
        end
        return
    end
    if not f:IsShown() or not available() or not self:HasOffers() or f.offer~=self.rows[self.index]
        or A.refreshAt or self.level~=A.state.level then
        A:Message("任务状态正在更新，请稍后再试")
        return
    end
    local row=f.offer
    if details then
        self:Dismiss()
        UI.Browser:ClearSearch()
        if row.set then
            UI:ShowSetQuests()
        elseif row.dungeonId then
            UI.Dungeon.selected=row.dungeonId
            UI.details:Show()
            UI:SelectTab(4)
        else
            UI:QuestClick(row.questId,"LeftButton")
        end
        return
    end
    local ok,why
    if row.set then
        ok,why=A.Attunements.Start("t05")
    elseif row.dungeonId then
        ok,why=A.Dungeon:StartTaskBatch(row.dungeonId)
    else
        local q=A.Data:GetQuest(row.questId,A.state)
        if not q or A.state.quests[row.questId] or A.state.completed[row.questId] then
            A:RequestRefresh(true)
            return
        end
        ok,why=A.Eligibility.Check(q,A.state,A.Data)
        if ok then
            why=A.Supplies.AcceptIssue(A.state)
            if why then A:Message(why);return end
            ok,why=A.Selection:LockQuest(row.goalId or row.questId)
        end
    end
    if ok then self:Dismiss() else A:Message(why or "任务暂不可用") end
end

function L:Create()
    local f=CreateFrame("Frame","AiLevelingLevelAlert",UI.frame)
    self.frame=f
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    UI:HUDWindow(f,"hudTransparency")
    f.rail=f:CreateTexture(nil,"ARTWORK")
    f.rail:SetWidth(3)
    f.rail:SetPoint("TOPLEFT",0,-8)
    f.rail:SetPoint("BOTTOMLEFT",0,8)
    f.icon=f:CreateTexture(nil,"ARTWORK")
    f.heading=UI:Text(f,"guideLabel",UI.colors.gold)
    f.title=UI:Text(f,"questHeading",UI.hudMaterial.primary)
    f.body=UI:Text(f,"guideBody",UI.hudMaterial.body)
    f.title:SetNonSpaceWrap(true)
    f.body:SetNonSpaceWrap(true)
    f.cycle=UI:ListButton(f,"",70,function()
        self.index=self.index%#self.rows+1
        self:Update()
    end,"guideLabel")
    f.start=UI:ListButton(f,"",120,function() self:Choose(false) end,"guideBody")
    f.details=UI:ListButton(f,"查看详情",100,function() self:Choose(true) end,"guideBody")
    f.later=UI:ListButton(f,"稍后",68,function() self:Dismiss() end,"guideLabel")
    UI:StyleButton(f.cycle,"secondary")
    UI:StyleButton(f.start,"primary")
    UI:StyleButton(f.details,"secondary")
    UI:StyleButton(f.later,"ghost")
end

local function description(row)
    if row.dungeonId then
        local summary=string.format("推荐 %d–%d 级 · 可接 %d 项",row.low,row.high,row.rewards.count)
        if row.rewards.xp>0 then summary=summary.." · 经验 "..UI.DungeonXPText(row.rewards) end
        return summary
    end
    local p=row.point or {}
    local map=p.map and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(p.map)
    local zone=p.zoneName or map and map.name
    local npc=p.entityName or p.siteName
    local text=row.itemText or (zone and npc and zone.." · "..npc) or zone or npc or ""
    if text=="" then text="前往任务起点接取" end
    local spell=row.spell and C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(row.spell)
    if spell and spell.name then return text.."  ·  可学「"..spell.name.."」" end
    if row.goalTitle then return text.."  ·  解锁「"..row.goalTitle.."」" end
    return text
end

function L:Update()
    local notice=A.DungeonRuns and A.DungeonRuns.notice
    if not available(notice) or not notice and (A.char.alertDismissedLevel==A.state.level or not self:HasOffers()) then
        if self.frame and self.frame:IsShown() then self.frame:Hide() end
        return
    end
    if not self.frame then self:Create() end
    local f,row,k=self.frame,notice or self.rows[self.index],UI:FontScale()
    local width=math.max(344*k,math.min(UI.frame:GetWidth(),400*k))
    local right=UI.frame.GetLeft and (UI.frame:GetLeft() or 0)<width+12
    if f:IsShown() and f.offer==row and f.width==width and f.scaleKey==k and f.right==right then return end
    f.right=right
    self.level=A.state.level
    f.offer,f.width,f.scaleKey=row,width,k
    f:SetWidth(width)
    f:ClearAllPoints()
    if right then
        f:SetPoint("TOPLEFT",UI.frame,"TOPRIGHT",10,0)
    else
        f:SetPoint("TOPRIGHT",UI.frame,"TOPLEFT",-10,0)
    end
    local color=(notice or row.dungeonId) and UI.colors.gold or {UI:ClassColor()}
    f.rail:SetColorTexture(color[1],color[2],color[3],1)
    UI.PanelIcon(f.icon,row.set and "gear" or (notice or row.dungeonId) and "entry" or "class",color)
    f.icon:SetSize(18*k,18*k)
    f.icon:SetPoint("TOPLEFT",16*k,-15*k)
    f.heading:SetPoint("LEFT",f.icon,"RIGHT",7*k,0)
    f.heading:SetTextColor(unpack(color))
    f.heading:SetText(row.set and "58 级  ·  套装任务" or row.heading or self.level..(row.dungeonId and " 级  ·  地下城推荐" or " 级  ·  职业任务"))
    f.cycle:SetSize(76*k,24*k)
    f.cycle:SetPoint("TOPRIGHT",-14*k,-12*k)
    if not notice then f.cycle.text:SetText(self.index.." / "..#self.rows.."  >") end
    f.cycle:SetShown(not notice and #self.rows>1)
    f.title:SetWidth(width-32*k)
    f.title:SetPoint("TOPLEFT",16*k,-45*k)
    f.title:SetText(row.title)
    f.body:SetWidth(width-32*k)
    f.body:SetPoint("TOPLEFT",f.title,"BOTTOMLEFT",0,-8*k)
    f.body:SetText(row.set and (row.body.."\n"..row.hint) or row.body or description(row))
    f:SetHeight(115*k+f.title:GetStringHeight()+f.body:GetStringHeight())
    f.later.text:SetText(notice and "收起" or "稍后")
    f.details.text:SetText(notice and "副本详情" or "查看详情")
    f.details:SetShown(not notice or row.dungeonId~=nil)
    f.start.text:SetText(notice and "查看统计" or row.dungeonId and "开始整组指引" or "开始指引")
    f.start:SetSize(width-(f.details:IsShown() and 206 or 102)*k,32*k)
    f.start:SetPoint("BOTTOMLEFT",16*k,14*k)
    f.details:SetSize(96*k,32*k)
    f.details:SetPoint("LEFT",f.start,"RIGHT",8*k,0)
    f.later:SetSize(62*k,32*k)
    f.later:SetPoint("BOTTOMRIGHT",-16*k,14*k)
    f:Show()
end
