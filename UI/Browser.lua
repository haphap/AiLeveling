local _,A=...
-- The main window: one list and one detail pane, backed by the existing task models.
A.UI.Browser={selection={}}
local B=A.UI.Browser
local gold,blue,green,muted=A.UI.hex.gold,A.UI.hex.blue,A.UI.hex.green,A.UI.hex.muted
local colors=A.UI.colors
local metrics=A.UI.metrics
local function color(c,s) return "|cff"..c..tostring(s).."|r" end
local function questLink(id,title,level,dimmed)
    local link="|Hquest:"..id..":0|h["..title.."]|h"
    if level then
        local r,g,b=A.UI.DungeonQuestColor(level,dimmed)
        return color(string.format("%02x%02x%02x",math.floor(r*255+.5),math.floor(g*255+.5),math.floor(b*255+.5)),link)
    end
    return A.UI.QuestName(link,dimmed)
end
local function itemLink(item)
    if item.link then return item.link end
    local name=item.name
    if A.QuestItemZhCN then name=A.QuestItemZhCN(item.id,name) end
    local caption="["..(name or "物品 #"..item.id).."]"
    return color(blue,"|Hitem:"..item.id.."|h"..caption.."|h"),caption
end
local function skillName(id)
    return A.Trainers and A.Trainers.skills[id] or ({[164]="锻造",[171]="炼金",[182]="草药学",[185]="烹饪",[186]="采矿",[202]="工程学",[356]="钓鱼",[762]="骑术"})[id] or "专业 #"..id
end
local questStatuses={
    ready={"可交付",colors.green},active={"进行中",colors.blue},
    accept={"待接取",colors.gold},done={"已交付",colors.muted},
}

local function rewardLines(q,itemGroups)
    local result,seen={},{}
    local rewards=q and q.taskFacts and q.taskFacts.rewards or {}
    local mount=q and q.taskFacts and q.taskFacts.mountReward
    if mount then
        seen[mount]=true
        local info=C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(mount)
        result[#result+1]=color(gold,"坐骑  |Hspell:"..mount.."|h["..(info and info.name or "坐骑技能 #"..mount).."]|h")
    end
    for _,key in ipairs({"spell","spellCast"}) do
        local id=rewards[key]
        if id and id>0 and not seen[id] then
            seen[id]=true
            local info=C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(id)
            result[#result+1]=color(gold,(key=="spell" and "学习：" or "获得：").."|Hspell:"..id.."|h["..(info and info.name or "技能 #"..id).."]|h")
        end
    end
    for _,key in ipairs({"items","choices"}) do
        local links={}
        for _,item in ipairs(rewards[key] or {}) do
            local name=A.Items.DisplayName(item.id)
            if not name and itemGroups and C_Item and C_Item.RequestLoadItemDataByID then
                name=A.Items.DisplayName(item.id,true)
            end
            local link,caption=itemLink({id=item.id,name=name})
            local count=(item.count or 1)>1 and " ×"..item.count or ""
            links[#links+1]=itemGroups and {id=item.id,link=link,caption=caption..count} or link..count
        end
        if #links>0 then
            local label=key=="choices" and "可选奖励" or "奖励"
            if itemGroups then itemGroups[#itemGroups+1]={label=label,links=links}
            else result[#result+1]=color(muted,label).."    "..table.concat(links,"  ") end
        end
    end
    return result
end

local function enableDetailLinks(frame)
    frame:SetHyperlinksEnabled(true)
    frame:SetScript("OnHyperlinkClick",function(owner,link,text,button)
        if link=="ailregionmap:select" then B:OpenRegionMapMenu(owner);return end
        local chain=tonumber(link:match("^ailchain:(%d+)$"))
        if chain then A.UI.Chains:Focus(chain);return end
        local source=link:match("^ailquesturl:(%d+)$")
        if source then
            local locale=GetLocale()=="zhCN" and "cn" or "www"
            A.UI:ShowText("https://"..locale..".wowhead.com/forever/quest="..source,"Wowhead 任务链接")
            return
        end
        local id=tonumber(link:match("^quest:(%d+)"))
        if id then A.UI:QuestClick(id,button) elseif SetItemRef then SetItemRef(link,text,button) end
    end)
    frame:SetScript("OnHyperlinkEnter",function(f,link)
        if link:match("^ailquesturl:") or link:match("^ailchain:") then return end
        GameTooltip:SetOwner(f,"ANCHOR_RIGHT")
        if link=="ailregionmap:select" then GameTooltip:SetText("切换任务地图") else GameTooltip:SetHyperlink(link) end
        GameTooltip:Show()
    end)
    frame:SetScript("OnHyperlinkLeave",function() GameTooltip:Hide() end)
end

function B:Create(parent)
    self.frame=CreateFrame("Frame",nil,parent);self.frame:SetPoint("TOPLEFT",194,-88);self.frame:SetSize(784,490)
    local divider=self.frame:CreateTexture(nil,"BACKGROUND")
    divider:SetPoint("TOPLEFT",410,0);divider:SetPoint("BOTTOMLEFT",410,0);divider:SetWidth(1)
    divider:SetColorTexture(unpack(colors.line));self.divider=divider
    self.summary=A.UI:Text(self.frame,"body",colors.muted);self.summary:SetPoint("TOPLEFT");self.summary:SetWidth(392)
    local directoryBackdrop=CreateFrame("Frame",nil,self.frame)
    directoryBackdrop:SetFrameLevel(parent:GetFrameLevel());directoryBackdrop:EnableMouse(false)
    directoryBackdrop:SetAllPoints(self.frame)
    self.directoryFill=directoryBackdrop:CreateTexture(nil,"BACKGROUND",nil,-7)
    self.directoryFill:SetPoint("TOPLEFT",-metrics.guidePadding,metrics.guidePadding)
    self.directoryFill:SetPoint("BOTTOMLEFT",-metrics.guidePadding,-metrics.bottom)
    A.UI:BindBackground(self.directoryFill,colors.sidebar,"detailTransparency",self.directoryFill.SetColorTexture)
    self.search=A.UI:Input(self.frame,{search=true},colors.surface)
    self.search:SetPoint("TOPLEFT",0,-32);self.search:SetSize(392,28);self.search:SetAutoFocus(false)
    A.UI:RegisterFont(self.search,"body")
    self.search:SetTextColor(unpack(colors.white))
    self.searchHint=A.UI:Text(self.frame,"caption",colors.muted);self.searchHint:SetPoint("TOPLEFT",A.UI.daylight and 26 or 10,-38);self.searchHint:SetText("搜索名称或任务编号")
    self.search:SetScript("OnEscapePressed",function(box) box:SetText("");box:ClearFocus() end)
    local onTextChanged=function(box)
        local query=box:GetText():lower()
        if self.query==query then return end
        self.query=query;self.searchHint:SetShown(query=="")
        self.selected=nil
        if self.mode then self.list:SetVerticalScroll(0);self:Refresh(self.mode,true) end
    end
    if A.UI.daylight then self.search:HookScript("OnTextChanged",onTextChanged)
    else self.search:SetScript("OnTextChanged",onTextChanged) end
    self.list,self.child=A.UI:ScrollPane(self.frame)
    self.list:SetPoint("TOPLEFT",0,-70);self.list:SetSize(382,420)
    self.child:SetSize(382,460)
    local fade=CreateFrame("Frame",nil,self.frame)
    fade:SetFrameLevel(self.list:GetFrameLevel()+4);fade:EnableMouse(false)
    fade:SetPoint("BOTTOMLEFT",self.list);fade:SetPoint("BOTTOMRIGHT",self.list);fade:SetHeight(metrics.button)
    local shade=fade:CreateTexture(nil,"OVERLAY")
    shade:SetAllPoints();shade:SetTexture("Interface\\Buttons\\WHITE8X8")
    if shade.SetGradient and CreateColor then
        A.UI:BindBackground(shade,colors.sidebar,"detailTransparency",function(t,r,g,b,alpha)
            t:SetGradient("VERTICAL",CreateColor(r,g,b,math.min(1,alpha*1.25)),CreateColor(r,g,b,0))
        end)
        self.listFade=fade
    end
    fade:Hide()
    self.list:SetScript("OnVerticalScroll",function(_,offset) self:DrawRows(offset) end)
    self.questHeader=CreateFrame("Frame",nil,self.frame)
    self.hero=CreateFrame("Frame",nil,self.frame)
    self.hero:SetFrameLevel(self.frame:GetFrameLevel());self.hero:EnableMouse(false)
    self.hero:SetPoint("TOPLEFT",self.questHeader,"TOPLEFT")
    self.hero:SetPoint("TOPRIGHT",self.questHeader,"TOPRIGHT")
    self.hero.layers={}
    for i=1,4 do
        local layer=self.hero:CreateTexture(nil,"BACKGROUND")
        layer:SetAllPoints(self.hero)
        self.hero.layers[i]=layer
    end
    self.hero.warm=self.hero:CreateTexture(nil,"BACKGROUND")
    self.hero.warm:SetAllPoints(self.hero)
    self.hero.warm:SetTexture("Interface\\AddOns\\AiLeveling\\Media\\hero-warm.tga")
    A.UI:BindBackground(self.hero,colors.bg,"detailTransparency",function(hero,_,_,_,alpha)
        local opacity=0.22*math.min(1,alpha/0.8)
        local perLayer=1-(1-opacity)^0.25
        for _,t in ipairs(hero.layers) do
            if t.SetGradient and CreateColor then
                t:SetGradient("VERTICAL",CreateColor(1,1,1,0),CreateColor(1,1,1,perLayer))
            else t:SetAlpha(perLayer) end
        end
        hero.warm:SetAlpha(opacity)
    end)
    self.hero:Hide()
    enableDetailLinks(self.questHeader)
    self.questStatus=A.UI:StatusPill(self.questHeader,"detailTransparency")
    self.questStatus.label=A.UI:Text(self.questStatus,"guideNote",colors.blue)
    self.questStatus.label:SetPoint("CENTER")
    self.questKPIs={}
    for i,label in ipairs({"预计经验","路程与耗时","交付对象"}) do
        local box=CreateFrame("Frame",nil,self.questHeader)
        A.UI:CardSurface(box,colors.surface,nil,"detailTransparency")
        box.label=A.UI:Text(box,"guideNote",colors.muted);box.label:SetText(label)
        box.metric=A.UI:Text(box,i==3 and "guideName" or "guideStat")
        box.metric:SetMaxLines(1)
        box:Hide()
        self.questKPIs[i]=box
    end
    self.questFooter=CreateFrame("Frame",nil,self.frame)
    self.headerRule=self.questHeader:CreateTexture(nil,"ARTWORK")
    self.headerRule:SetPoint("BOTTOMLEFT");self.headerRule:SetPoint("BOTTOMRIGHT");self.headerRule:SetHeight(1)
    self.headerRule:SetColorTexture(unpack(colors.line))
    self.info,self.infoChild=A.UI:ScrollPane(self.frame)
    self.info:SetPoint("TOPLEFT",434,-14);self.info:SetSize(326,368)
    self.infoChild:SetSize(330,382)
    enableDetailLinks(self.infoChild)
    self.rewardHeading=A.UI:Text(self.infoChild,"caption",colors.muted)
    self.rewardHeading:SetText("任务奖励")
    self.rewardTiles={}
    self.title=A.UI:Text(self.questHeader,"questHeading",colors.white);self.title:SetPoint("TOPLEFT");self.title:SetWidth(326)
    self.pageTitle=self.title
    self.dungeonTitle=A.UI:Text(self.questHeader,"dungeonHeading",colors.white)
    self.dungeonTitle:Hide()
    self.detailWrap=CreateFrame("Frame",nil,self.infoChild)
    self.detailCard=A.UI:CardSurface(self.detailWrap,colors.card,colors.cardBorder,"detailTransparency")
    self.detailWrap:Hide()
    self.detail=A.UI:Text(self.infoChild,"body",colors.white);self.detail:SetWidth(326)
    self.goalsWrap=CreateFrame("Frame",nil,self.infoChild)
    self.goalsCard=A.UI:FocusSurface(self.goalsWrap)
    self.goalsWrap:Hide()
    self.entryHeading=A.UI:Text(self.goalsWrap,"guideLabel",colors.gold)
    self.entryBody=A.UI:Text(self.goalsWrap,"guideBody",colors.white)
    self.goals=CreateFrame("Frame",nil,self.goalsWrap)
    self.goalHeading=A.UI:Text(self.infoChild,"caption",colors.muted);self.goalHeading:SetText("任务目标")
    self.buttons={}
    for i=1,5 do
        local b=A.UI:ListButton(self.infoChild,"",330,function() local f=self.buttons[i].run;if f then f() end end,"guideLabel")
        b.text:SetWordWrap(true)
        self.buttons[i]=b
    end
    self.statusFilter="all"
    self.statusFilters={}
    for i,spec in ipairs({{"all","全部"},{"active","进行中"},{"ready","可交付"},{"accept","待接取"}}) do
        local key,label=spec[1],spec[2]
        local b=A.UI:ListButton(self.frame,label,56,function()
            self.statusFilter=key;self.list:SetVerticalScroll(0);self:Refresh(self.mode,true)
        end,"guideNote")
        b.filterKey=key;b:Hide()
        self.statusFilters[i]=b
    end
    self.levelFilter=A.UI:ListButton(self.frame,"",190,function()
        self.levelOnly=not self.levelOnly;self.list:SetVerticalScroll(0);self:Refresh(4,true)
    end,"caption")
    A.UI:StyleButton(self.levelFilter,"secondary")
    self.levelFilter:SetPoint("TOPLEFT",0,-100);self.levelFilter:SetHeight(26);self.levelFilter:Hide()
    self.rows={};self.frame:Hide()
end

-- Membership comes from the database. Eligibility and progress are evaluated against the live character.
function B:CatalogQuests(mode,state)
    local ids=A.Data.ids
    local cache=self.catalog
    if not cache or cache.ids~=ids or cache.race~=state.raceMask or cache.class~=state.class or cache.mask~=state.classMask then
        cache={ids=ids,race=state.raceMask,class=state.class,mask=state.classMask}
        self.catalog=cache
    end
    if cache[mode] then return cache[mode] end
    local quests={}
    local enums=A.Data.db and A.Data.db.Enum or {}
    local professions={}
    for key in pairs(enums.professionKeys or {}) do
        local sort=(enums.sortKeys or {})[key]
        if sort then professions[sort]=true end
    end
    for _,id in ipairs(ids or {}) do
        if mode~=11 or self.mountQuests[id] then
            local q=A.Data:GetQuest(id)
            if q and A.Eligibility.InMask(q.requiredRaces,state.raceMask)==true and A.Eligibility.InMask(q.requiredClasses,state.classMask)==true then
                if mode==11 or mode==9 and A.TaskGuide.IsClassQuest(q,state,A.Data) or
                    mode==8 and (q.requiredSkill or q.requiredRanks or professions[q.zoneOrSort]) then
                    quests[#quests+1]=q
                end
            end
        end
    end
    cache[mode]=quests
    return quests
end

local function questEntry(choice,q,state,focused)
    local id=choice.questId
    local complete=(state.completed or {})[id] and not state.quests[id]
    if complete then q=q or A.Data:GetQuest(id,state);complete=not (q and q.repeatable) end
    local skipped=(A.char.skipped or {})[id]
    if complete and not skipped and not focused then return end
    local status=complete and "已交付" or A.UI.QuestStatus(state,id,A.plan)
    local allowed,why,pre=true
    if q then allowed,why,pre=A.Eligibility.Check(q,state,A.Data) end
    if complete then allowed,why,pre=false,nil,nil end
    if skipped then allowed,why,pre=false,skipped=="ignored" and "已忽略" or "已暂缓",nil
    elseif not allowed and status=="未接取" then status=why end
    local c=status=="可交付" and green or state.quests[id] and A.UI.hex.white or allowed and gold or muted
    local meta={color(c,status)}
    local prerequisite=A.UI.DungeonPrerequisite(id,state)
    if prerequisite then meta[#meta+1]=color(gold,prerequisite) end
    if skipped then table.insert(meta,1,color(muted,why)) end
    if choice.revisitLevel then meta[#meta+1]=color(muted,choice.revisitLevel.."级回访") end
    if choice.unlock then meta[#meta+1]=color(gold,A.TaskGuide.UnlockText(choice.unlock)) end
    if q and q.requiredLevel then meta[#meta+1]="接取 "..q.requiredLevel.."级" end
    if choice.remainingXP then meta[#meta+1]=color(gold,choice.remainingXP.." 经验") end
    if q and q.requiredSkill then
        local skill,rank=unpack(q.requiredSkill)
        local progress=" "..(state.skills[skill] or 0).."/"..rank
        if q.campSkill then progress=" · 接取点数待确认"
        elseif q.observedSkillRank then progress=" · "..rank.." 点已有实录"
        elseif q.previewSkillRank then progress=" · 接取点数待核" end
        meta[#meta+1]=skillName(skill)..progress
    end
    local statusKind=complete and "done" or status=="可交付" and "ready" or state.quests[id] and "active" or "accept"
    return {key="q:"..id,title=choice.title or q and q.title or "任务 #"..id,sub=table.concat(meta," · "),
        statusLabel=status,statusKind=statusKind,
        icon=complete and "done" or A.UI.QuestIcon(status=="可交付" and "turnin" or state.quests[id] and "objective" or "accept",
            choice.executionAction,state.quests[id] and state.quests[id].objectives),
        dimmed=skipped or complete or (not allowed and not state.quests[id]),
        choice=choice,q=q,allowed=allowed,reason=why,prerequisite=pre,questId=id}
end

function B:FocusedQuest(id)
    local state=A.state
    local q=A.Data:GetQuest(id,state)
    for _,choice in ipairs(A.plan and A.plan.taskChoices or {}) do
        if choice.questId==id then return questEntry(choice,q,state,true) end
    end
    local live=state.quests[id]
    local choice={id="task:"..id,questId=id,kind="task",title=live and live.title,actions={}}
    local entry=questEntry(choice,q,state,true)
    if not q and not live then entry.allowed=false;entry.reason="暂无这项任务的详细资料。" end
    return entry
end

function B:TaskRows(mode)
    local state=A.state
    local rows,seen,choices={},{},{}
    for _,c in ipairs(A.plan and A.plan.taskChoices or {}) do choices[c.questId]=c end
    local function add(choice,q)
        if seen[choice.questId] then return end
        seen[choice.questId]=true
        local entry=questEntry(choice,q,state)
        if entry then rows[#rows+1]=entry end
    end
    -- An unlock chain may start with a shared, unrestricted prerequisite.
    if mode==9 then
        for _,c in ipairs(A.plan and A.plan.taskChoices or {}) do
            if c.unlock and c.unlock.kind=="class" then
                local q=A.Data:GetQuest(c.questId)
                if q then add(c,q) end
            end
        end
    end
    for _,q in ipairs(self:CatalogQuests(mode,state)) do
        add(choices[q.id] or {id="task:"..q.id,kind="task",questId=q.id,title=q.title,level=q.questLevel,actions={},
            remainingXP=A.TaskGuide.XP(q,state.level,state)},q)
    end
    table.sort(rows,function(a,b)
        if a.allowed~=b.allowed then return a.allowed end
        local heldA,heldB=state.quests[a.questId]~=nil,state.quests[b.questId]~=nil
        if heldA~=heldB then return heldA end
        if (a.choice.unlock~=nil)~=(b.choice.unlock~=nil) then return a.choice.unlock~=nil end
        local al,bl=a.q.requiredLevel or 0,b.q.requiredLevel or 0
        if al~=bl then return al<bl end
        return a.questId<b.questId
    end)
    return rows
end

function B:DungeonRows()
    local rows={}
    local entries=A.Dungeon.Catalog()
    local state,batch=A.state,A.char and A.char.taskBatch
    local ranks={}
    if A.plan and A.plan.revision==state.revision and A.settings.dungeons~=false then
        for rank,candidate in ipairs(A.plan.dungeonChoices or {}) do ranks[candidate.dungeonId]=rank end
    end
    for id,d in pairs(entries) do
        local recommendation=ranks[id] and A.plan.dungeonChoices[ranks[id]]
        local rewards=recommendation and recommendation.rewards
        local range=A.DungeonCatalog.recommendedLevels and A.DungeonCatalog.recommendedLevels[d.instanceId]
        local low,high=range and range[1],range and range[2]
        local levels=low and string.format("推荐 %d—%d级",low,high) or "查看任务"
        local sub=rewards and (levels.." · "..color(gold,rewards.count.."项可安排")) or levels
        local here=state.inInstance and state.instanceId==d.instanceId
        local selected=batch and batch.id==id
        local priority=here and 1 or selected and 2 or ranks[id] and 3 or 5
        if here or selected then sub=color(green,here and "当前副本" or "整组指引中").." · "..sub
        elseif not ranks[id] then
            local refs=d.quests and d.quests[state.faction] or {}
            for questId in pairs(state.quests) do
                if refs[questId] then priority=4;break end
            end
            if priority==5 then
                for _,area in ipairs(d.areas or {}) do
                    for _,questId in ipairs(A.Data.byArea and A.Data.byArea[area] or {}) do
                        if state.quests[questId] then priority=4;break end
                    end
                    if priority==4 then break end
                end
            end
        end
        rows[#rows+1]={key=id,title=d.title,sub=sub,icon="entry",dungeon=d,levels=levels,low=low or math.huge,
            availableRewards=recommendation and recommendation.availableRewards,
            priority=priority,rank=ranks[id],levelGap=low and math.max(0,low-state.level,state.level-high) or math.huge}
    end
    table.sort(rows,function(a,b)
        if a.priority~=b.priority then return a.priority<b.priority end
        if a.rank and b.rank and a.rank~=b.rank then return a.rank<b.rank end
        if a.levelGap~=b.levelGap then return a.levelGap<b.levelGap end
        if a.low~=b.low then return a.low<b.low end
        return a.title<b.title
    end)
    return rows
end

-- Indexing and character updates can both change the membership of a dungeon.
function B:DungeonTasks(entry)
    local cache=self.dungeonCache
    if not cache or cache.state~=A.state or cache.revision~=A.state.revision or
        cache.index~=A.Data.byArea or cache.ready~=A.indexReady then
        cache={state=A.state,revision=A.state.revision,index=A.Data.byArea,ready=A.indexReady,rows={}}
        self.dungeonCache=cache
    end
    local saved=cache.rows[entry.key]
    if not saved then
        local rows,steps=A.Dungeon.Tasks(entry.dungeon,A.state,A.Data,nil,true,true)
        saved={rows=rows,steps=steps};cache.rows[entry.key]=saved
    end
    return saved.rows,saved.steps
end

-- Geographic quest-log categories are useful even when the route planner has no outdoor visit.
function B:RegionCatalog()
    local data,state=A.Data,A.state
    if not A.indexReady or not data.byArea then return {} end
    local cache=self.regionCatalog
    local confirmedQuests=A.Eligibility.ConfirmedQuestKey(state)
    if cache and cache.index==data.byArea and cache.race==state.raceMask and cache.class==state.classMask
        and cache.confirmedQuests==confirmedQuests then return cache.maps end
    local maps={}
    for area,ids in pairs(data.byArea) do
        local map=data.maps and data.maps[area]
        local info=map and map>0 and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
        if info and info.name and info.mapType==3 and not A.Dungeon.TaskInstance(nil,state,data,area)
            and not A.Dungeon.TaskPvP(nil,state,data,area) then
            for _,id in ipairs(ids) do
                local q=data:GetQuest(id)
                if q and not (q.taskFacts and q.taskFacts.hidden) and not A.Eligibility.UnconfirmedQuest(id,state)
                    and A.Eligibility.InMask(q.requiredRaces,state.raceMask)
                    and A.Eligibility.InMask(q.requiredClasses,state.classMask) then
                    local zone=maps[map]
                    if not zone then zone={title=info.name,quests={}};maps[map]=zone end
                    zone.quests[#zone.quests+1]=q
                end
            end
        end
    end
    for _,zone in pairs(maps) do
        table.sort(zone.quests,function(a,b)
            local al,bl=a.questLevel or 0,b.questLevel or 0
            if al~=bl then return al<bl end
            return a.id<b.id
        end)
    end
    self.regionCatalog={index=data.byArea,race=state.raceMask,class=state.classMask,confirmedQuests=confirmedQuests,maps=maps}
    return maps
end

function B:RegionRows()
    local rows,seen={},{}
    local catalog=self:RegionCatalog()
    local here=A.state.position and A.state.position.map
    local regions=not A.state.inInstance and A.plan and A.plan.regions
    for _,r in ipairs(regions or {}) do
        local revisits=#(r.revisit or {})
        if #r.choices>0 or revisits>0 then
            seen[r.map]=true
            local sub=string.format("本轮 %d 项任务 · 经验 %s",#r.choices,color(gold,A.UI.DungeonXPText(r)))
            rows[#rows+1]={key="map:"..r.map,title=r.title,icon="location",region=r,catalogZone=catalog[r.map],
                sub=sub..(r.map==here and " · 当前区域" or "")..(revisits>0 and (" · 回访 "..revisits.." 项") or "")}
        end
    end
    local target=A.char.regionTarget
    if target and not catalog[target.map] and not seen[target.map] then
        rows[#rows+1]={key="map:"..target.map,map=target.map,title=target.title,icon="location",sub="区域规划中"}
    end
    local other={}
    for map,zone in pairs(catalog) do
        if not seen[map] then
            other[#other+1]={key="map:"..map,title=zone.title,icon="location",catalogZone=zone,map=map,
                sub=(target and target.map==map and "区域规划中 · " or map==here and "当前区域 · " or "").."收录 "..#zone.quests.." 项任务"}
        end
    end
    table.sort(other,function(a,b)
        if target and (a.map==target.map)~=(b.map==target.map) then return a.map==target.map end
        if (a.map==here)~=(b.map==here) then return a.map==here end
        if a.title~=b.title then return a.title<b.title end
        return a.map<b.map
    end)
    for _,row in ipairs(other) do rows[#rows+1]=row end
    return rows
end

function B:ClearSearch()
    self.statusFilter="all"
    if self.query and self.query~="" then
        self.query=""
        self.search:SetText("")
        self.searchHint:Show()
        self.list:SetVerticalScroll(0)
    end
end

function B:Refresh(mode,reuse,opening)
    gold,blue,green,muted=A.UI.hex.gold,A.UI.hex.blue,A.UI.hex.green,A.UI.hex.muted
    reuse=reuse and self.mode==mode and self.entriesRevision==A.state.revision and self.entriesPlan==A.plan
    if self.entriesIndexReady~=A.indexReady then reuse=false end
    self.entriesIndexReady=A.indexReady
    local scale=A.UI:FontScale()
    local modeChanged=self.mode~=mode
    if modeChanged then self.message=nil;self.statusFilter="all" end
    local focused=mode=="quest"
    self.summary:SetShown(not focused);self.search:SetShown(not focused)
    self.searchHint:SetShown(not focused and (not self.query or self.query==""))
    self.directoryFill:SetShown(mode==4)
    self.list:SetShown(not focused);self.divider:SetShown(not focused)
    local hasStatusFilters=not focused and mode~=4 and mode~=10 and mode~=12
    for _,btn in ipairs(self.statusFilters) do
        if hasStatusFilters then A.UI:MarkChoice(btn,self.statusFilter==btn.filterKey) end
    end
    self.mode=mode
    if self.listFade and mode~=4 then self.listFade:Hide() end
    if focused then
        for _,button in ipairs(self.statusFilters) do button:Hide() end
        self.levelFilter:Hide()
        if not reuse or not self.selected or self.selected.questId~=self.questId then
            self.selected=self:FocusedQuest(self.questId)
        end
        self.entries=nil;self.filtered=nil
        self.entriesRevision,self.entriesPlan=A.state.revision,A.plan
        local width=A.UI.details:GetWidth()-metrics.detailInset-metrics.guidePadding
        A.UI:LayoutDetailRule(width)
        local gap=metrics.guidePadding*scale
        local top=metrics.guidePadding+math.max(A.UI.detailHeading:GetStringHeight(),A.UI.detailClose:GetHeight())+metrics.gap*scale+A.UI.detailRule:GetHeight()+gap
        self.frame:ClearAllPoints();self.frame:SetPoint("TOPLEFT",A.UI.detailRule,"BOTTOMLEFT",0,-gap)
        self.frame:SetSize(width,A.UI.details:GetHeight()-top-metrics.bottom)
        self.questHeader:ClearAllPoints();self.questHeader:SetPoint("TOPLEFT");self.questHeader:SetWidth(width)
        self.info:SetWidth(width);self.infoChild:SetWidth(width)
        self:Detail()
        return
    end
    local requested=mode==4 and A.UI.Dungeon.selected
    if requested then
        A.UI.Dungeon.selected=nil
        self.levelOnly=false
        self.selection[4]=requested
        self:ClearSearch()
    end
    local rows
    if reuse then rows=self.entries
    elseif mode==4 then rows=self:DungeonRows()
    elseif mode==10 then rows=self:RegionRows()
    elseif mode==12 then rows=self:AccessRows()
    else
        if mode==11 then self:IndexMounts() end
        rows=self:TaskRows(mode)
    end
    self.entries=rows
    self.entriesRevision,self.entriesPlan=A.state.revision,A.plan
    if self.query and self.query~="" then
        local filtered={}
        for _,row in ipairs(rows) do
            local id=row.questId
            if (row.title.." "..(row.searchText or "")):lower():find(self.query,1,true) or id and tostring(id):find(self.query,1,true) then filtered[#filtered+1]=row end
        end
        rows=filtered
    end
    if hasStatusFilters and self.statusFilter and self.statusFilter~="all" then
        local filtered={}
        for _,row in ipairs(rows) do
            if row.statusKind==self.statusFilter then filtered[#filtered+1]=row end
        end
        rows=filtered
    end
    if mode==4 then
        self.levelFilter.text:SetText(self.levelOnly and "只看适级  ✓" or "只看适级")
        if self.levelOnly then
            local matched={}
            for _,entry in ipairs(rows) do if entry.levelGap==0 then matched[#matched+1]=entry end end
            rows=matched
        end
    end
    local key=self.selection[mode]
    local selectedIndex=1
    for i,row in ipairs(rows) do if row.key==key then selectedIndex=i;break end end
    local previousKey=self.selected and self.selected.key
    self.selected=rows[selectedIndex]
    local summary=#rows..(mode==10 and " 个练级区域" or mode==4 and " 个地下城" or mode==12 and " 项指引" or " 项任务")
    if mode==10 and #rows==0 and #self.entries==0 then
        summary=A.error and "区域资料不可用" or not A.indexReady and "正在载入区域目录…" or "暂无区域资料"
    elseif #rows==0 and self.query and self.query~="" then
        summary="没有匹配的"..(({[4]="地下城",[10]="练级区域"})[mode] or "任务")
    end
    self.summary:SetText(summary)
    local frameWidth=A.UI.details:GetWidth()-metrics.detailInset-metrics.guidePadding
    local listWidth=mode==4 and math.min(184,math.max(156,156*scale)) or 256
    if mode==12 then listWidth=math.max(210,math.min(276,math.floor(frameWidth*.26))) end
    self.directoryFill:SetWidth(listWidth+2*metrics.guidePadding)
    self.summary:SetWidth(listWidth)
    local headingHeight=A.UI.detailHeading:GetStringHeight()
    A.UI:LayoutDetailRule(listWidth,headingHeight)
    local frameHeight=A.UI.details:GetHeight()-metrics.guidePadding-metrics.bottom
    if modeChanged or self.layoutScale~=scale or self.layoutHeadingHeight~=headingHeight or
        self.frame:GetWidth()~=frameWidth or self.frame:GetHeight()~=frameHeight then
        self.layoutScale,self.layoutHeadingHeight=scale,headingHeight
        local split=listWidth+metrics.guidePadding
        self.frame:ClearAllPoints();self.frame:SetPoint("TOPLEFT",metrics.detailInset,-metrics.guidePadding);self.frame:SetSize(frameWidth,frameHeight)
        local searchY=headingHeight+2*metrics.gap*scale+A.UI.detailRule:GetHeight()
        local searchHeight=math.max(metrics.button,math.ceil(metrics.hit*scale))
        self.search:ClearAllPoints();self.search:SetPoint("TOPLEFT",0,-searchY);self.search:SetSize(listWidth,searchHeight)
        self.searchHint:ClearAllPoints();self.searchHint:SetPoint("LEFT",self.search,"LEFT",A.UI.daylight and 26 or 10,0)
        self.searchHint:SetText(({[4]="搜索地下城名称",[10]="搜索区域名称",[12]="搜索副本、钥匙或用途"})[mode] or "搜索任务名称或编号")
        local filterY=searchY+searchHeight+metrics.gap
        local filterH=math.ceil(22*scale)
        local chipW=math.floor((listWidth-3*4)/4)
        for i,btn in ipairs(self.statusFilters) do
            btn:SetShown(hasStatusFilters)
            if hasStatusFilters then
                btn:ClearAllPoints();btn:SetPoint("TOPLEFT",(i-1)*(chipW+4),-filterY);btn:SetSize(chipW,filterH)
            end
        end
        local summaryY=hasStatusFilters and (filterY+filterH+metrics.gap) or filterY
        self.summary:ClearAllPoints();self.summary:SetPoint("TOPLEFT",0,-summaryY)
        self.summary:SetJustifyH("LEFT")
        self.levelFilter:SetShown(mode==4)
        local listY=summaryY+math.ceil(metrics.hit*scale)
        if mode==4 then
            self.levelFilter:ClearAllPoints();self.levelFilter:SetPoint("TOPLEFT",0,-listY)
            self.levelFilter:SetSize(math.min(listWidth,98*scale),searchHeight);listY=listY+searchHeight+metrics.tight
        end
        self.list:ClearAllPoints();self.list:SetPoint("TOPLEFT",0,-listY)
        self.list:SetSize(listWidth,self.frame:GetHeight()-listY);self.child:SetWidth(listWidth)
        self.divider:ClearAllPoints();self.divider:SetPoint("TOPLEFT",split,0);self.divider:SetPoint("BOTTOMLEFT",split,0)
        self.questHeader:ClearAllPoints();self.questHeader:SetPoint("TOPLEFT",split+metrics.guidePadding,0)
        local right=self.frame:GetWidth()-split-metrics.guidePadding
        self.questHeader:SetWidth(right);self.info:SetWidth(right);self.infoChild:SetWidth(right)
        if modeChanged then self.list:SetVerticalScroll(0);self.info:SetVerticalScroll(0) end
    end
    self.filtered=rows
    self.rowPitch=math.ceil(56*scale)+1
    local height=math.max(1,#rows*self.rowPitch)
    self.child:SetHeight(height)
    local offset=math.min(self.list:GetVerticalScroll(),math.max(0,height-self.list:GetHeight()))
    if self.selected and (opening or requested or previousKey~=self.selected.key) then
        offset=math.max(0,math.min(offset,(selectedIndex-1)*self.rowPitch))
        offset=math.max(offset,selectedIndex*self.rowPitch-self.list:GetHeight())
        self.info:SetVerticalScroll(0)
    end
    if offset~=self.list:GetVerticalScroll() then self.list:SetVerticalScroll(offset) end
    self:DrawRows(offset)
    self:Detail()
end

local function plainList(entry)
    return entry.dungeon~=nil or entry.guide~=nil or entry.accessNote~=nil or entry.catalogZone~=nil or entry.region~=nil
end

local function markRow(row,selected)
    row.baseColor=selected and (plainList(row.entry) and colors.elevated or colors.selected) or colors.panel
    row:SetBackdropColor(unpack(row.baseColor))
    row.marker:SetShown(selected)
    row.marker:SetWidth(plainList(row.entry) and 3 or 2.5)
    row.innerGold:SetShown(selected and plainList(row.entry))
    if row.selectRim then row.selectRim:SetShown(selected and not plainList(row.entry)) end
    if row.line then row.line:SetShown(not selected and not plainList(row.entry)) end
end

function B:DrawRows(offset)
    local rows,pitch=self.filtered,self.rowPitch
    if not rows or not pitch then return end
    local width=self.child:GetWidth()
    if self.listFade then
        self.listFade:SetHeight(self.list:GetHeight()*0.12)
        self.listFade:SetShown(self.mode==4 and offset+self.list:GetHeight()+1<#rows*pitch)
    end
    local first=math.max(1,math.floor(offset/pitch)+1)
    local last=math.min(#rows,math.ceil((offset+self.list:GetHeight())/pitch))
    local scale=A.UI:FontScale()
    for index=first,last do
        local i=index-first+1
        local entry,row=rows[index],self.rows[i]
        if not row then
            row=A.UI:ListButton(self.child,"",width,function() end,"task")
            row.text:SetMaxLines(1)
            row.icon=A.UI:Text(row,"guideNote",colors.muted)
            row.levelBg=A.UI:RoundedRegion(row)
            row.levelBg:SetBackdropColor(1,1,1,0.07)
            row.pillBg=A.UI:StatusPill(row,"detailTransparency");row.pillBg:Hide()
            row.pill=A.UI:Text(row,"guideNote",colors.muted);row.pill:SetJustifyH("CENTER");row.pill:SetMaxLines(1)
            row.sub=A.UI:Text(row,"guideNote",colors.muted);row.sub:SetMaxLines(1)
            row.line=row:CreateTexture(nil,"ARTWORK");row.line:SetPoint("BOTTOMLEFT",metrics.indent+metrics.gap,0);row.line:SetPoint("BOTTOMRIGHT",-8,0);row.line:SetHeight(1)
            row.line:SetColorTexture(unpack(colors.line))
            row.innerGold=row:CreateTexture(nil,"BORDER")
            row.innerGold:SetPoint("TOPLEFT",3,-2);row.innerGold:SetPoint("BOTTOMLEFT",3,2);row.innerGold:SetWidth(22)
            row.innerGold:SetColorTexture(1,1,1,1)
            if row.innerGold.SetGradient and CreateColor then
                row.innerGold:SetGradient("HORIZONTAL",CreateColor(0.96,0.78,0.36,0.12),CreateColor(0.96,0.78,0.36,0))
            else row.innerGold:SetColorTexture(0.96,0.78,0.36,0.04) end
            row.selectRim=A.UI:Hairline(row,colors.cardBorder)
            row.selectRim:SetShown(false)
            row.marker=row:CreateTexture(nil,"ARTWORK");row.marker:SetPoint("TOPLEFT",0,-metrics.controlRadius);row.marker:SetPoint("BOTTOMLEFT",0,metrics.controlRadius);row.marker:SetWidth(2.5)
            row:RegisterForClicks("LeftButtonUp","RightButtonUp")
            row:SetScript("OnClick",function(f,button)
                if button=="RightButton" and f.entry.questId then A.UI:TrackerMenu(f);return end
                if f.entry.questId and IsModifiedClick and IsModifiedClick("CHATLINK") then A.UI:QuestClick(f.entry.questId,button);return end
                self.message=nil
                local previous=self.selected
                self.selected=f.entry;self.selection[self.mode]=f.entry.key;self.info:SetVerticalScroll(0)
                for _,r in ipairs(self.rows) do
                    if r.entry==previous or r==f then markRow(r,r==f) end
                end
                self:Detail()
            end)
            row:HookScript("OnEnter",function(f)
                f:SetBackdropColor(unpack(plainList(f.entry) and colors.elevated or colors.rowHover))
                GameTooltip:SetOwner(f,"ANCHOR_RIGHT");GameTooltip:SetText(f.entry.questId and A.UI.QuestName(f.entry.title,f.entry.dimmed) or f.entry.title)
                GameTooltip:AddLine(f.entry.sub or "",0.85,0.9,1,true);GameTooltip:Show()
            end)
            row:HookScript("OnLeave",function(f) f:SetBackdropColor(unpack(f.baseColor));GameTooltip:Hide() end)
            self.rows[i]=row
        end
        if row.entry~=entry or row.pitch~=pitch or row.index~=index then
            row.entry,row.pitch,row.index=entry,pitch,index
            row.questId,row.candidate,row.revision=entry.questId,entry.choice,A.plan and A.plan.revision
            row.deferred=entry.questId and ((A.state.skipped or {})[entry.questId] or (A.state.chainDeferred or {})[entry.questId])
            local pad=metrics.padding*scale
            local inset=plainList(entry) and pad or pad+(21+metrics.iconGap)*scale
            local pillW=0
            local tag=questStatuses[entry.statusKind]
            if entry.progress and entry.guide and not entry.guide.closed then
                row.pill:SetText(entry.progress.count.." / "..entry.progress.total)
                row.pill:SetTextColor(unpack(entry.progress.done and colors.green or colors.muted))
                pillW=math.ceil(row.pill:GetStringWidth())+2
                row.pillBg:SetSize(pillW,row.pill:GetStringHeight())
                row.pill:ClearAllPoints();row.pill:SetPoint("CENTER",row.pillBg,"CENTER")
                row.pillBg:Hide();row.pill:Show()
            elseif tag and not entry.dimmed then
                row.pill:SetText(tag[1])
                pillW=math.ceil(row.pill:GetStringWidth())+2*metrics.iconGap*scale
                row.pillBg:SetTint(tag[2])
                row.pill:SetTextColor(unpack(tag[2]))
                row.pillBg:SetSize(pillW,math.max(15*scale,row.pill:GetStringHeight()+metrics.tight*scale))
                row.pill:ClearAllPoints();row.pill:SetPoint("CENTER",row.pillBg,"CENTER")
                row.pillBg:Show();row.pill:Show()
            else
                row.pillBg:Hide();row.pill:Hide()
            end
            row.text:SetWidth(math.max(1,width-inset-pad-(pillW>0 and pillW+6*scale or 0)))
            row.text:SetText(entry.questId and A.UI.QuestName(entry.title,entry.dimmed) or entry.dimmed and color(muted,entry.title) or entry.title)
            local choice=entry.choice
            local level=entry.questId and ((A.state.quests[entry.questId] or {}).level or (entry.q or {}).questLevel or choice and choice.level)
            row.levelBg:SetShown(level~=nil and level>0)
            row.levelBg:SetSize(21*scale,21*scale)
            row.icon:SetShown(not plainList(entry))
            row.icon:SetText(row.levelBg:IsShown() and tostring(level) or A.UI:Icon(entry.icon,metrics.icon))
            row.sub:SetText(entry.sub or "")
            row.sub:ClearAllPoints();row.sub:SetPoint("TOPLEFT",row.text,"BOTTOMLEFT",0,-metrics.tight*scale);row.sub:SetWidth(math.max(1,width-inset-pad))
            local titleHeight=row.text:GetStringHeight()
            local subHeight=row.sub:GetStringHeight()
            local textHeight=titleHeight+(subHeight>0 and metrics.tight*scale+subHeight or 0)
            local top=(pitch-row.line:GetHeight()-textHeight)/2
            row.text:ClearAllPoints();row.text:SetPoint("TOPLEFT",inset,-top)
            row.levelBg:ClearAllPoints();row.levelBg:SetPoint("RIGHT",row.text,"LEFT",-metrics.iconGap*scale,0)
            row.icon:ClearAllPoints()
            if row.levelBg:IsShown() then row.icon:SetPoint("CENTER",row.levelBg,"CENTER")
            else row.icon:SetPoint("RIGHT",row.text,"LEFT",-metrics.iconGap*scale,0) end
            row.pillBg:ClearAllPoints();row.pillBg:SetPoint("TOPRIGHT",-pad,-top+(row.pillBg:GetHeight()-titleHeight)/2)
            row.line:ClearAllPoints();row.line:SetPoint("BOTTOMLEFT",pad,0);row.line:SetPoint("BOTTOMRIGHT",-pad,0)
            row:ClearAllPoints();row:SetPoint("TOPLEFT",0,-(index-1)*pitch);row:SetSize(width,pitch)
            A.UI:FadeMark(row.marker,colors.gold)
            markRow(row,entry==self.selected)
        elseif row.marker:IsShown()~=(entry==self.selected) then
            markRow(row,entry==self.selected)
        end
        row:Show()
    end
    for i=math.max(1,last-first+2),#self.rows do self.rows[i]:Hide() end
end

function B:Action(index,label,run,enabled)
    local b=self.buttons[index];b.text:SetText(label);b.run=run;b:SetEnabled(enabled~=false);b:Show()
    local variant=index==1 and "primary" or index==5 and "ghost" or "secondary"
    A.UI:StyleButton(b,variant,enabled~=false)
end

function B:PlaceActions(y,rightAligned,rightInset)
    rightInset=rightInset or 0
    local width=self.info:GetWidth()-rightInset
    local actionGap=rightAligned and self.mode==4 and 10*A.UI:FontScale() or metrics.gap
    local x,bottom=0,y
    for _,button in ipairs(self.buttons) do
        if button:IsShown() then
            button.text:SetWidth(0)
            local w=math.min(width,math.ceil(button.text:GetStringWidth())+26)
            button.text:SetWidth(w-20)
            if x>0 and x+w>width then x=0;y=bottom end
            button:ClearAllPoints()
            if rightAligned then button:SetPoint("TOPRIGHT",-rightInset-x,-y) else button:SetPoint("TOPLEFT",x,-y) end
            button:SetSize(w,math.max(metrics.button,math.ceil(button.text:GetStringHeight())+10))
            x=x+w+actionGap;bottom=math.max(bottom,y+button:GetHeight()+metrics.gap)
        end
    end
    return bottom
end

function B:LayoutPageHeading(withActions)
    local close=A.UI.detailClose
    local scale=A.UI:FontScale()
    local dungeon=withActions and self.mode==4
    local actionGap=dungeon and 10*scale or metrics.gap
    local inset=close:GetWidth()+(dungeon and 29 or metrics.gap)*scale
    if not self.closeDivider then
        self.closeDivider=self.questHeader:CreateTexture(nil,"ARTWORK")
        self.closeDivider:SetColorTexture(unpack(colors.line))
    end
    self.closeDivider:SetPoint("RIGHT",close,"LEFT",-14*scale,0)
    self.closeDivider:SetSize(1,18*scale)
    self.closeDivider:Hide()
    local available=self.info:GetWidth()-inset
    self.title:SetWidth(available)
    local height=math.max(close:GetHeight(),self.title:GetStringHeight(),dungeon and 22*1.2*scale or 0)
    if withActions then
        local needed=0
        for _,button in ipairs(self.buttons) do
            if button:IsShown() then
                button.text:SetWidth(0)
                needed=needed+math.ceil(button.text:GetStringWidth())+26+actionGap
            end
        end
        if self.title:GetStringWidth()+needed<=available then
            self.closeDivider:SetShown(dungeon)
            self.title:SetWidth(available-needed)
            height=math.max(height,self:PlaceActions(0,true,inset)-metrics.gap)
        else
            height=self:PlaceActions(height+metrics.gap,true)-metrics.gap
        end
    end
    self.questHeader:SetHeight(height)
    self.info:SetHeight(self.frame:GetHeight()-height-metrics.gap*A.UI:FontScale())
end

local regionStates={
    {key="done",label="已交付",tint=colors.green},
    {key="ready",label="可交付",tint=colors.gold},
    {key="active",label="进行中",tint=colors.blue},
    {key="open",label="未接取",tint={0.54,0.60,0.70}},
}
local function regionProgress(zone,state)
    local stats={done={},ready={},active={},open={},closed={},xp=0,unknown=0}
    for _,q in ipairs(zone.quests) do
        local live=state.quests[q.id]
        local key
        if live then key=live.ready and "ready" or "active"
        elseif state.completed[q.id] and not (q.repeatable and A.Eligibility.Offered(q.id,state)) then key="done"
        elseif A.Eligibility.Closed(q,state) or ((q.requiredMaxLevel or 0)>0 and state.level>q.requiredMaxLevel) then key="closed"
        else key="open" end
        local group=stats[key];group[#group+1]=q
        if key~="done" and key~="closed" and state.level<60 then
            local xp=A.TaskGuide.XP(q,state.level,state)
            if xp~=nil then stats.xp=stats.xp+xp else stats.unknown=stats.unknown+1 end
            if key=="open" and q.exclusiveTo and #q.exclusiveTo>0 then stats.hasAlternatives=true end
        end
    end
    stats.total=#zone.quests-#stats.closed
    stats.remaining=stats.total-#stats.done
    return stats
end

local function newProgressChart(self,parent,states,labels,onFilter)
    local chart=CreateFrame("Frame",nil,parent)
    chart.states=states
    chart.splitUnits=onFilter~=nil
    chart.cards,chart.labels,chart.values,chart.segments,chart.legend={},{},{},{},{}
    for i,label in ipairs(labels) do
        local box=CreateFrame("Frame",nil,chart)
        A.UI:CardSurface(box,colors.surface,colors.cardBorder,"detailTransparency")
        chart.cards[i]=box
        chart.labels[i]=A.UI:Text(box,"guideNote",colors.muted);chart.labels[i]:SetText(label)
        chart.values[i]=A.UI:Text(box,"guideStat",colors.white)
    end
    chart.barTrack=chart:CreateTexture(nil,"BACKGROUND")
    chart.barTrack:SetColorTexture(1,1,1,0.08)
    if chart.CreateMaskTexture then
        chart.barMask=chart:CreateMaskTexture()
        chart.barMask:SetTexture("Interface\\AddOns\\AiLeveling\\Media\\bar-mask.tga","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
        chart.barMask:SetAllPoints(chart.barTrack)
        if chart.barMask.SetTextureSliceMargins then chart.barMask:SetTextureSliceMargins(4,3,4,3) end
        chart.barTrack:AddMaskTexture(chart.barMask)
    end
    local bevel=chart:CreateTexture(nil,"OVERLAY")
    bevel:SetAllPoints(chart.barTrack)
    bevel:SetTexture("Interface\\Buttons\\WHITE8X8")
    if bevel.SetGradient and CreateColor then
        bevel:SetGradient("VERTICAL",CreateColor(0,0,0,0.16),CreateColor(1,1,1,0.08))
    else bevel:Hide() end
    if chart.barMask then bevel:AddMaskTexture(chart.barMask) end
    for i,status in ipairs(states) do
        local key=status.key
        local segment=chart:CreateTexture(nil,"ARTWORK");segment:SetColorTexture(unpack(status.tint))
        if chart.barMask then segment:AddMaskTexture(chart.barMask) end
        local b=A.UI:ListButton(chart,"",100,function()
            chart.filter=chart.filter~=key and key or nil
            if onFilter then onFilter() else self.info:SetVerticalScroll(0) end
            self:Detail()
        end,"guideLabel",12)
        b.rim=A.UI:Hairline(b,{1,1,1,0.2},12);b.rim:SetShown(false)
        b:HookScript("OnEnter",function(button)
            GameTooltip:SetOwner(button,"ANCHOR_RIGHT")
            GameTooltip:SetText(chart.filter==key and "清除筛选" or not button:IsEnabled() and "暂无"..status.label.."任务" or "只看"..status.label.."任务")
            GameTooltip:Show()
        end)
        b:HookScript("OnLeave",function() GameTooltip:Hide() end)
        b.dot=b:CreateTexture(nil,"ARTWORK");b.dot:SetColorTexture(unpack(status.tint))
        b.dot:SetPoint("LEFT",4,0);b.dot:SetSize(7,7)
        b.text:ClearAllPoints();b.text:SetPoint("LEFT",b.dot,"RIGHT",6,0)
        chart.segments[i],chart.legend[i]=segment,b
    end
    chart.note=A.UI:Text(chart,"guideNote",colors.muted)
    chart.line=chart:CreateTexture(nil,"ARTWORK");chart.line:SetColorTexture(unpack(colors.line))
    chart.line:SetHeight(1);chart.line:SetPoint("BOTTOMLEFT");chart.line:SetPoint("BOTTOMRIGHT")
    return chart
end

local function drawProgressChart(chart,top,width,counts,total,values,note)
    local scale=A.UI:FontScale()
    local gap=metrics.gap*scale
    local padX,padY=10*scale,7*scale
    local cardWidth=math.floor((width-2*gap)/3)
    chart:SetPoint("TOPLEFT",0,-top);chart:SetWidth(width);chart:Show()
    local bottom=46*scale
    for i,value in ipairs(values) do
        local box,label,number=chart.cards[i],chart.labels[i],chart.values[i]
        label:ClearAllPoints();number:ClearAllPoints()
        local unit
        if chart.splitUnits then
            local digits,suffix=value:match("^([%d.,%%]+)%s*(.*)$")
            if digits and suffix~="" then
                box.unit=box.unit or A.UI:Text(box,"guideLabel",colors.muted)
                unit=box.unit;unit:SetText(suffix)
                value=digits
            end
            if box.unit then box.unit:SetShown(unit~=nil) end
        end
        number:SetText(value)
        label:SetWidth(0);number:SetWidth(0)
        local labelWidth=math.ceil(label:GetStringWidth())+1
        local valueWidth=math.ceil(number:GetStringWidth())+1+(unit and unit:GetStringWidth()+4*scale or 0)
        if labelWidth+padX+valueWidth<=cardWidth-2*padX then
            label:SetWidth(labelWidth);number:SetWidth(cardWidth-3*padX-labelWidth);number:SetJustifyH("LEFT")
            label:SetPoint("LEFT",padX,0);number:SetPoint("LEFT",label,"RIGHT",padX,0)
            bottom=math.max(bottom,2*padY+math.max(label:GetStringHeight(),number:GetStringHeight()))
        else
            label:SetPoint("TOPLEFT",padX,-padY);label:SetWidth(cardWidth-2*padX)
            number:SetJustifyH("LEFT");number:SetPoint("TOPLEFT",label,"BOTTOMLEFT",0,-metrics.tight*scale);number:SetWidth(cardWidth-2*padX)
            bottom=math.max(bottom,2*padY+label:GetStringHeight()+metrics.tight*scale+number:GetStringHeight())
        end
        if unit then
            number:SetWidth(math.ceil(number:GetStringWidth())+1)
            unit:ClearAllPoints();unit:SetPoint("LEFT",number,"RIGHT",4*scale,0)
        end
    end
    for i,box in ipairs(chart.cards) do
        box:ClearAllPoints();box:SetPoint("TOPLEFT",(i-1)*(cardWidth+gap),0);box:SetSize(cardWidth,bottom)
    end
    local barY=bottom+gap
    local barHeight=6*scale
    chart.barTrack:ClearAllPoints();chart.barTrack:SetPoint("TOPLEFT",0,-barY);chart.barTrack:SetSize(width,barHeight)
    local offset=0
    for i,status in ipairs(chart.states) do
        local count=counts[status.key]
        local segment,button=chart.segments[i],chart.legend[i]
        segment:SetShown(count>0)
        if count>0 then
            local span=width*count/total
            segment:SetPoint("TOPLEFT",offset,-barY);segment:SetSize(span,barHeight);offset=offset+span
        end
        button:SetPoint("TOPLEFT",(i-1)*width/#chart.states,-barY-barHeight-metrics.tight*scale)
        button:SetSize(width/#chart.states-metrics.tight,metrics.hit*scale);button.text:SetText(status.label.."  "..count)
        A.UI:MarkChoice(button,chart.filter==status.key)
        do
            local selected=chart.filter==status.key
            local enabled=count>0 or selected
            button:SetEnabled(enabled);button:SetAlpha(count>0 and 1 or 0.4)
            button.rim:SetShown(selected)
            button.baseColor=selected and colors.elevated or colors.surface
            button:SetBackdropColor(unpack(button.baseColor))
        end
    end
    chart.note:SetShown(note~=nil);chart.note:SetText(note or "");chart.note:SetWidth(width)
    local noteY=barY+barHeight+(metrics.tight+metrics.hit)*scale+gap
    chart.note:SetPoint("TOPLEFT",0,-noteY);chart:SetHeight(noteY+(note and chart.note:GetStringHeight()+gap or 0)+chart.line:GetHeight())
    return top+chart:GetHeight()+gap
end

function B:RegionChart(zone,top,stats,filter)
    local chart=self.regionChart or newProgressChart(self,self.infoChild,regionStates,{"区域完成度","剩余任务","预计剩余经验"})
    self.regionChart=chart;chart.zone,chart.filter=zone,filter
    local counts={}
    for _,status in ipairs(regionStates) do counts[status.key]=#stats[status.key] end
    local xp=BreakUpLargeNumbers and BreakUpLargeNumbers(stats.xp) or tostring(stats.xp)
    if stats.unknown>0 then xp=stats.unknown==stats.remaining and "待确认" or "≥ "..xp end
    local values={stats.total>0 and math.floor(#stats.done/stats.total*100).."%" or "—",stats.remaining.." 项",xp}
    local notes={A.state.level>=60 and "已满级" or ("按 "..A.state.level.." 级估算经验")}
    if self.selected.region then table.insert(notes,1,"收录 "..#zone.quests.." 项") end
    if stats.unknown>0 then notes[#notes+1]=stats.unknown.." 项经验待确认" end
    if #stats.closed>0 then notes[#notes+1]=#stats.closed.." 项已关闭，不计入进度" end
    if stats.hasAlternatives then notes[#notes+1]="含互斥备选奖励" end
    return drawProgressChart(chart,top,self.info:GetWidth(),counts,stats.total,values,table.concat(notes," · "))
end

local dungeonStates={
    {key=5,label="已交付",tint=colors.green},
    {key=1,label="可交付",tint=colors.gold},
    {key=2,label="进行中",tint=colors.blue},
    {key=3,label="未接取",tint=regionStates[4].tint},
    {key=4,label="受限",tint=colors.purple},
}

-- Keep each quest link and its wrapped description together in one column.
function B:LayoutRegionLists(groups,top)
    self.regionSections=self.regionSections or {}
    local scale,width=A.UI:FontScale(),self.info:GetWidth()
    local gutter=metrics.section*scale
    local half=math.floor((width-gutter)/2)
    local wide=half>=180*scale
    local function draw(i,x,y,span,split)
        local group,section=groups[i],self.regionSections[i]
        if not section then
            section=CreateFrame("Frame",nil,self.infoChild);self.regionSections[i]=section
            enableDetailLinks(section)
            section.heading=A.UI:Text(section,"guideAction",colors.white)
            section.heading:SetPoint("TOPLEFT")
            section.columns={A.UI:Text(section,"guideBody",colors.white),A.UI:Text(section,"guideBody",colors.white)}
        end
        section:SetPoint("TOPLEFT",x,-y);section:SetWidth(span);section:Show()
        section.heading:SetWidth(span)
        local count=#group.items
        section.heading:SetText(color(group.tint,group.label).."   "..color(muted,count.." 项"))
        local bodyY=section.heading:GetStringHeight()+metrics.gap*scale
        local cut=split and math.ceil(count/2) or count
        local height=0
        for col,body in ipairs(section.columns) do
            local first,last=col==1 and 1 or cut+1,col==1 and cut or count
            body:SetShown(first<=last)
            if first<=last then
                body:SetPoint("TOPLEFT",col==1 and 0 or half+gutter,-bodyY)
                body:SetWidth(cut<count and half or span)
                body:SetSpacing(metrics.tight*scale);body:SetWordWrap(true)
                body:SetText(table.concat(group.items,"\n",first,last))
                height=math.max(height,body:GetStringHeight())
            end
        end
        section:SetHeight(bodyY+height)
        return bodyY+height
    end
    local i=1
    while i<=#groups do
        local a,b=groups[i],groups[i+1]
        local paired=wide and a.pair and b and b.pair and #a.items<=6 and #b.items<=6
        local height
        if paired then
            height=math.max(draw(i,0,top,half),draw(i+1,half+gutter,top,half))
            i=i+2
        else
            height=draw(i,0,top,width,wide)
            i=i+1
        end
        top=top+height+gutter
    end
    return top
end

function B:Detail()
    for _,button in ipairs(self.buttons) do button:Hide() end
    for _,section in ipairs(self.regionSections or {}) do section:Hide() end
    self.detail:Show()
    if self.dungeonDetail then self.dungeonDetail:Hide() end
    self.entryHeading:Hide();self.entryBody:Hide()
    self.goals:Hide();self.goalsWrap:Hide();self.goalHeading:Hide();self.detailWrap:Hide();if self.meta then self.meta:Hide() end
    for _,box in ipairs(self.questKPIs or {}) do box:Hide() end
    local e=self.selected
    self.hero:Hide()
    if self.access then self.access:Hide();self.access.place:Hide();self.access.accessType:Hide();self.access.crest:Hide() end
    if self.closeDivider then self.closeDivider:Hide() end
    self.title=e and (e.dungeon or e.guide or e.catalogZone or e.region) and self.dungeonTitle or self.pageTitle
    self.dungeonTitle:SetShown(self.title==self.dungeonTitle)
    self.pageTitle:SetShown(self.title==self.pageTitle)
    local quest=e and e.choice
    local regionPage=e and self.mode==10
    local headerActions=e and (e.dungeon or regionPage or e.guide)
    local actionParent=quest and self.questFooter or headerActions and self.questHeader or self.infoChild
    for _,button in ipairs(self.buttons) do
        if button:GetParent()~=actionParent then button:SetParent(actionParent) end
    end
    self.questStatus:Hide()
    self.headerRule:SetShown(quest and true or false)
    self.questFooter:SetShown(quest and true or false)
    self.rewardHeading:Hide()
    for _,tile in ipairs(self.rewardTiles) do tile:Hide() end
    local detailGap=metrics.gap*A.UI:FontScale()
    self.info:ClearAllPoints();self.info:SetPoint("TOPLEFT",self.questHeader,"BOTTOMLEFT",0,-detailGap)
    self.title:ClearAllPoints();self.title:SetPoint("TOPLEFT")
    self.title:SetWidth(self.info:GetWidth())
    self.title:SetText(e and e.title or "")
    self.detail:SetWidth(self.info:GetWidth())
    local lines={}
    local regionLists
    local detailTop=0
    local stats,filter
    local showMap=regionPage and A.indexReady and A.state.completionKnown~=false
    if e and e.catalogZone and A.state.completionKnown~=false then
        stats=regionProgress(e.catalogZone,A.state)
        filter=self.regionChart and self.regionChart.zone==e.catalogZone and self.regionChart.filter or nil
    end
    local guiding=regionPage and A.char.regionTarget and A.char.regionTarget.map==(e.map or e.region and e.region.map)
    if regionPage then
        self:Action(1,guiding and "结束区域规划" or "开始区域规划",function()
            local ok,why
            if guiding then ok,why=A.Selection:Automatic() else ok,why=A.Selection:StartRegion(e) end
            if not ok then A:Message(why) end
            self:Refresh(10)
        end,(guiding or A.ready and A.indexReady and A.state.completionKnown~=false and not A.state.inInstance) and true or false)
        if showMap then self.title:SetText(self:RegionMapTitle(e,stats,filter)) end
        self:LayoutPageHeading(true)
    elseif not quest and not headerActions then
        self:LayoutPageHeading(false)
    end
    if stats then
        detailTop=self:RegionChart(e.catalogZone,detailTop,stats,filter)
    elseif self.regionChart then self.regionChart:Hide();self.regionChart.zone=nil end
    local locations
    if showMap then
        detailTop,locations=self:ShowRegionMap(detailTop)
    elseif self.regionMap then self.regionMap:Hide() end
    if guiding and not filter then
        local plan=A.plan
        if A.state.inInstance then lines[#lines+1]="出本后继续区域规划。"
        elseif plan and plan.regionTarget==A.char.regionTarget and plan.fallback then
            local steps={}
            local function step(action)
                if not action then return end
                local verb=({accept="接取",objective="完成",turnin="交付"})[action.kind]
                steps[#steps+1]=verb and action.questId and (verb.."  "..questLink(action.questId,action.title)) or action.title
            end
            step(plan.fallback)
            local queue=plan.taskQueue and plan.taskQueue.steps or {}
            local first=queue[1] and (queue[1].stage or queue[1].choice.actions[1])
            if first and plan.fallback.questId==first.questId and plan.fallback.kind==first.kind then
                for i=2,math.min(3,#queue) do step(queue[i].stage or queue[i].choice.actions[1]) end
            end
            lines[#lines+1]=color(blue,"区域行程").."\n"..table.concat(steps,"\n")
        elseif plan and plan.regionTarget==A.char.regionTarget and plan.maintenance then
            lines[#lines+1]="完成补给后继续区域规划。"
        else lines[#lines+1]="正在安排本区任务…" end
    end
    A.UI:BodyLeading(self.detail)
    if not e and self.mode==10 and #self.entries==0 then
        lines[1]=A.error
    elseif not e then lines[1]=self.query and self.query~="" and "清空搜索或换一个关键词。" or "角色状态更新后，相关内容会显示在这里。"
    elseif e.accessNote then
        lines={color(gold,e.accessNote.kind),e.accessNote.note}
    elseif e.guide then
        self:AccessDetail(e)
        return
    elseif e.choice then
        local q=e.q or A.Data:GetQuest(e.questId,A.state)
        self.title:SetText(A.UI.QuestName("|Hquest:"..e.questId..":0|h"..e.title.."|h",e.dimmed))
        local timing=e.choice.executionTiming or e.choice.timing
        local status=e.sub
        if not self.meta then self.meta=A.UI:Text(self.questHeader,"caption",colors.muted) end
        local active=(A.state.quests or {})[e.questId]
        local nextAction=e.choice.executionAction or e.choice.actions and e.choice.actions[1]
        local instruction=nextAction and nextAction.text
        if nextAction then
            local point=nextAction.recipient or nextAction.position
            local verb=({accept="接取于 ",turnin="交付给 "})[nextAction.kind]
            if verb and point and point.entityName then instruction=verb..color(blue,point.entityName) end
        end
        if instruction and nextAction.kind=="objective" and active then
            for _,goal in ipairs(active.objectives or {}) do
                if instruction==goal.text then instruction=nil;break end
            end
        end
        local scale=A.UI:FontScale()
        local badge=questStatuses[e.statusKind]
        local header=self.questStatus
        header:SetShown(badge~=nil)
        local x,h=0,0
        if badge then
            header.label:SetText(e.dimmed and e.statusLabel or badge[1]);header.label:SetTextColor(unpack(badge[2]))
            header:SetTint(badge[2]);header:SetPoint("TOPLEFT")
            h=header.label:GetStringHeight()+4*scale
            header:SetSize(header.label:GetStringWidth()+12*scale,h)
            x=header:GetWidth()+metrics.gap*scale
        end
        local parts={}
        local level=active and active.level or q and q.questLevel or e.choice.level
        if level and level>0 then parts[#parts+1]="等级 "..level end
        parts[#parts+1]="#"..e.questId
        local prerequisite=A.UI.DungeonPrerequisite(e.questId)
        if prerequisite then parts[#parts+1]=color(gold,prerequisite) end
        local point=nextAction and (nextAction.recipient or nextAction.position)
        local zone=point and (point.zoneName or point.map and C_Map and C_Map.GetMapInfo and (C_Map.GetMapInfo(point.map) or {}).name)
        if zone then parts[#parts+1]=zone end
        self.meta:ClearAllPoints();self.meta:SetPoint("TOPLEFT",x,-2*scale)
        self.meta:SetWidth(math.max(1,self.info:GetWidth()-x-A.UI.detailClose:GetWidth()-metrics.gap))
        self.meta:SetText(table.concat(parts," · ")..(instruction and ("\n"..instruction) or ""));self.meta:Show()
        h=math.max(h,self.meta:GetStringHeight()+2*scale,A.UI.detailClose:GetHeight())
        self.title:ClearAllPoints();self.title:SetPoint("TOPLEFT",0,-h-metrics.gap*scale)
        local headerTop=h+self.title:GetStringHeight()+2*metrics.gap*scale
        local recipient
        for _,stage in ipairs(e.choice.stages or {}) do
            if stage.kind=="turnin" then
                local p=stage.recipient or stage.position
                if p and p.entityName then recipient=p.entityName;break end
            end
        end
        if not recipient and q and A.Data.QuestContact then
            local p=A.Data:QuestContact(q.id,"finishedBy")
            recipient=p and p.entityName
        end
        local kpiValues={
            e.choice.remainingXP and ("+"..e.choice.remainingXP.." XP"),
            timing and timing.seconds and A.UI.ClockText(timing.seconds),
            recipient,
        }
        -- A catalog entry may have no route estimate until it is selected.
        -- In that case use the known eligibility and objective details below.
        local metricCount=0
        for i=1,3 do if kpiValues[i] then metricCount=metricCount+1 end end
        local kpiGap=metrics.gap*scale
        local kpiW=math.floor((self.info:GetWidth()+kpiGap)/math.max(1,metricCount))-kpiGap
        local kpiPadX,kpiPadY=metrics.padding*scale,metrics.cardY*scale
        local kpiH=46*scale
        local function measureMetric(box,i)
            local label,value=box.label,box.metric
            local room=kpiW-2*kpiPadX
            label:ClearAllPoints();value:ClearAllPoints()
            label:SetWidth(0);value:SetWidth(0);value:SetText(kpiValues[i])
            value:SetTextColor(unpack(i==1 and colors.gold or i==3 and colors.blue or colors.white))
            local inset=math.ceil(label:GetStringWidth())+kpiGap
            label:SetWidth(math.min(room,inset-kpiGap+1))
            if inset+value:GetStringWidth()+2<=room then
                value:SetWidth(room-inset)
                label:SetPoint("LEFT",kpiPadX,0)
                value:SetPoint("LEFT",kpiPadX+inset,0)
            else
                label:SetPoint("TOPLEFT",kpiPadX,-kpiPadY)
                value:SetPoint("TOPLEFT",label,"BOTTOMLEFT",0,-3*scale)
                value:SetWidth(room)
                kpiH=math.max(kpiH,2*kpiPadY+label:GetStringHeight()+3*scale+value:GetStringHeight())
            end
        end
        if metricCount>0 then
            for i,box in ipairs(self.questKPIs) do
                if kpiValues[i] then measureMetric(box,i) end
            end
            local left=0
            for i,box in ipairs(self.questKPIs) do
                if kpiValues[i] then
                    box:ClearAllPoints();box:SetPoint("TOPLEFT",left,-headerTop);box:SetSize(kpiW,kpiH);box:Show()
                    left=left+kpiW+kpiGap
                end
            end
            headerTop=headerTop+kpiH+metrics.gap*scale
        end
        detailTop=0
        local db=A.Data.db and A.Data.db.Quest
        local description,objective
        if A.State and A.State.QuestText then description,objective=A.State:QuestText(e.questId) end
        if not objective and not active and db then
            objective=table.concat(db.Get(e.questId,"objectivesText") or {},"\n")
        end
        local showRequirements=not active and q and (self.mode==8 or self.mode==9 or self.mode==11)
        local sourceLink=color(blue,"|Hailquesturl:"..e.questId.."|h[复制 Wowhead 链接]|h")
        lines[#lines+1]=color(gold,"任务原文").."    "..sourceLink.."\n"..(description or color(muted,
            active and "请在任务日志中查看原文。" or "打开接任务对话后，可在这里回看原文。"))
        if objective and objective~="" then lines[#lines+1]=color(gold,"任务目标").."\n"..objective end
        if q and q.requiredSkill then
            local skill,rank=unpack(q.requiredSkill)
            if q.campSkill then
                lines[#lines+1]="需要"..skillName(skill).."，具体点数待确认。"
            elseif q.observedSkillRank then
                lines[#lines+1]=skillName(skill).." "..rank.." 点已有任务记录，更低点数需向发布者确认。"
            elseif q.previewSkillRank then
                lines[#lines+1]=skillName(skill).."接取点数待核。两份任务库分别记为 "..q.previewSkillRank.." 和 "..rank.."。"
            elseif not showRequirements then
                lines[#lines+1]="需要 "..skillName(skill).." "..rank
            end
        end
        if e.prerequisite then
            local pre=A.Data:GetQuest(e.prerequisite)
            lines[#lines+1]="前置  "..questLink(e.prerequisite,pre and pre.title or "任务 #"..e.prerequisite)
        end
        local function addContact(verb,point,icon)
            if not point or not point.entityName then return end
            local contact=verb..color(blue,point.entityName)
            if contact~=instruction then lines[#lines+1]=A.UI:Icon(icon,16).." "..contact end
        end
        if not active and db and q and #(e.choice.stages or {})==0 and A.Data.QuestContact then
            addContact("接取于 ",A.Data:QuestContact(q.id,"startedBy",A.state),"accept")
            addContact("交付给 ",A.Data:QuestContact(q.id,"finishedBy"),"pending")
        end
        if showRequirements then
            local requirements={}
            if q.requiredLevel and q.requiredLevel>0 then
                requirements[#requirements+1]="需要 "..q.requiredLevel.." 级（当前 "..(A.state.level or "—").." 级）"
            end
            if q.requiredSkill and not (q.campSkill or q.observedSkillRank or q.previewSkillRank) then
                local skill,rank=unpack(q.requiredSkill)
                requirements[#requirements+1]=skillName(skill).." "..rank.." 点（当前 "..((A.state.skills or {})[skill] or 0).." 点）"
            end
            if e.reason then requirements[#requirements+1]=e.reason end
            if #requirements>0 then
                local pad,gap=metrics.padding*scale,metrics.iconGap*scale
                local width=self.info:GetWidth()
                self.goalsWrap:ClearAllPoints();self.goalsWrap:SetPoint("TOPLEFT",0,-detailTop)
                self.entryHeading:SetPoint("TOPLEFT",pad,-pad);self.entryHeading:SetText("接取条件");self.entryHeading:Show()
                self.entryBody:SetPoint("TOPLEFT",self.entryHeading,"BOTTOMLEFT",0,-gap)
                self.entryBody:SetWidth(width-2*pad);self.entryBody:SetText(table.concat(requirements,"    ·    "));self.entryBody:Show()
                self.goalsWrap:SetSize(width,2*pad+gap+self.entryHeading:GetStringHeight()+self.entryBody:GetStringHeight())
                self.goalsWrap:Show()
                detailTop=detailTop+self.goalsWrap:GetHeight()+metrics.padding
            end
        elseif active and active.objectives and #active.objectives>0 then
            self.goalHeading:ClearAllPoints();self.goalHeading:SetPoint("TOPLEFT",0,-detailTop);self.goalHeading:Show()
            detailTop=detailTop+self.goalHeading:GetStringHeight()+metrics.iconGap*scale
            local pad=metrics.padding*scale
            local padY=metrics.cardY*scale
            local wrapWidth=self.info:GetWidth()
            self.goalsWrap:ClearAllPoints();self.goalsWrap:SetPoint("TOPLEFT",0,-detailTop);self.goalsWrap:SetWidth(wrapWidth)
            self.goals:ClearAllPoints();self.goals:SetPoint("TOPLEFT",pad,-padY);self.goals:SetWidth(wrapWidth-2*pad)
            local h=A.UI:DetailObjectives(self.goals,e.choice,active.objectives,wrapWidth-2*pad)
            self.goals:SetHeight(h);self.goals:Show()
            self.goalsWrap:SetHeight(math.max(1,h-4*A.UI:FontScale())+2*padY);self.goalsWrap:Show()
            detailTop=detailTop+self.goalsWrap:GetHeight()+metrics.padding
        end
        for _,stage in ipairs(e.choice.stages or {}) do
            if not (active and active.objectives and active.objectives[stage.objectiveIndex or 0]) and stage.purchase and (not stage.need or stage.need<=0 or (stage.have or 0)<stage.need) then
                local item=A.Data.db and A.Data.db.Item.Get(stage.targetId,"name")
                if A.QuestItemZhCN then item=A.QuestItemZhCN(stage.targetId,item) end
                lines[#lines+1]=color(gold,(item or stage.text or "任务物品").." · "..A.UI.PurchaseText(stage.purchase))
            end
            local where=stage.recipient or stage.position
            if stage.kind~="objective" and where and where.entityName then
                addContact(stage.kind=="turnin" and "交付给 " or "接取于 ",where,A.UI.QuestIcon(stage.kind,stage))
            elseif not active and stage.kind=="objective" and stage.text then lines[#lines+1]=A.UI:Icon(A.UI.QuestIcon(stage.kind,stage),14).." "..stage.text end
        end
        if e.choice.lowValue then lines[#lines+1]=color(gold,e.choice.lowValue.suggestion).." · "..e.choice.lowValue.reason end
        if e.choice.entryBlocked then lines[#lines+1]=e.choice.entryBlocked end
        if e.reason and not showRequirements and not status:find(e.reason,1,true) then lines[#lines+1]=e.reason end
        local rewards=rewardLines(q)
        local copper=GetQuestLogRewardMoney and GetQuestLogRewardMoney(e.questId)
        if type(copper)=="number" and copper>0 then
            rewards[#rewards+1]=color(gold,GetCoinTextureString and GetCoinTextureString(copper) or copper.." 铜").."\n金钱奖励"
        end
        if #rewards>0 then
            self.rewardHeading:SetPoint("TOPLEFT",0,-detailTop);self.rewardHeading:Show()
            detailTop=detailTop+self.rewardHeading:GetStringHeight()+metrics.iconGap*scale
            local w=math.floor((self.info:GetWidth()-kpiGap)/2)
            for i=1,#rewards,2 do
                local h=0
                for j=i,math.min(i+1,#rewards) do
                    local tile=self.rewardTiles[j]
                    if not tile then
                        tile=CreateFrame("Frame",nil,self.infoChild)
                        A.UI:CardSurface(tile,colors.card,colors.cardBorder,"detailTransparency")
                        enableDetailLinks(tile)
                        tile.label=A.UI:Text(tile,"guideBody",colors.white)
                        self.rewardTiles[j]=tile
                    end
                    tile.label:SetPoint("TOPLEFT",kpiPadX,-kpiPadY);tile.label:SetWidth(w-2*kpiPadX)
                    tile.label:SetText(rewards[j])
                    tile:SetPoint("TOPLEFT",(j-i)*(w+kpiGap),-detailTop);tile:SetWidth(w);tile:Show()
                    h=math.max(h,tile.label:GetStringHeight()+2*kpiPadY)
                end
                for j=i,math.min(i+1,#rewards) do self.rewardTiles[j]:SetHeight(h) end
                detailTop=detailTop+h+kpiGap
            end
        end
        local planned=false
        for _,c in ipairs(A.plan and A.plan.taskChoices or {}) do if c==e.choice then planned=true;break end end
        local can=not planned or A.Selection.CanChoose(e.choice,A.plan.revision)
        self:Action(1,e.allowed==false and e.prerequisite and "查看前置任务" or self.mode==9 and "跟随这条职业任务线" or e.choice.unlock and "切换到解锁任务线" or "优先做此任务",function()
            if not e.allowed and e.prerequisite then A.UI.Chains:Focus(e.prerequisite);return end
            local ok,why
            if planned then ok,why=A.UI.Plan:Choose(e.choice,A.plan.revision)
            else ok,why=A.Selection:LockQuest(e.questId) end
            self.message=not ok and why or nil;self:Refresh(self.mode)
        end,(can and e.allowed) or e.prerequisite~=nil)
        local label,change,canIgnore=A.UI.QuestDeferral(e.questId)
        local function preference(method,ignore)
            method(A.Selection,e.questId,ignore);self:Refresh(self.mode)
        end
        if label then self:Action(2,label,function() preference(change) end) end
        if canIgnore then self:Action(5,"忽略此任务",function() preference(A.Selection.Skip,true) end) end
        self:Action(4,"查看任务链",function() A.UI.Chains:Focus(e.questId) end)
        if A.char.locked or A.char.regionTarget or A.char.taskBatch or A.char.gearTarget or A.Navigation.manual or A.char.serviceStop or A.char.paused then
            self:Action(3,"恢复练级导航",function() A.Selection:Automatic();self:Refresh(self.mode) end)
        end
        self.questHeader:SetHeight(headerTop)
        local footerHeight=self:PlaceActions(metrics.gap)
        self.questFooter:ClearAllPoints();self.questFooter:SetPoint("BOTTOMRIGHT",self.frame,"BOTTOMRIGHT",0,0)
        self.questFooter:SetSize(self.info:GetWidth(),footerHeight)
        self.info:SetHeight(math.max(1,self.frame:GetHeight()-headerTop-footerHeight-detailGap-metrics.gap))
    elseif e.dungeon then
        e.tasks,e.steps=self:DungeonTasks(e)
        local batch=A.char.taskBatch
        local current=batch and batch.id==e.key
        local preparable=current or false
        for _,task in ipairs(e.tasks) do if A.Dungeon.CanContinueTask(task) then preparable=true;break end end
        self:Action(1,current and "返回正常练级" or "开始整组指引",function()
            local ok,why
            if current then ok,why=A.Selection:Automatic() else ok,why=A.Dungeon:StartTaskBatch(e.key) end
            self.message=not ok and why or nil;self:Refresh(self.mode)
        end,current or A.ready and not A.refreshAt and preparable)
        if current then
            self:Action(2,batch.waiting and "出发去副本" or "等队做任务",function()
                local ok,why=A.Dungeon:ToggleTaskBatchWait()
                self.message=not ok and why or nil;self:Refresh(self.mode)
            end,A.ready and not A.refreshAt and not A.state.inInstance)
        end
        if A.state.instanceEntryError then
            self:Action(3,"重新检查",function()
                local ok,why=A.Instances:Retry()
                self.message=not ok and why or nil;self:Refresh(self.mode)
            end,not A.state.inInstance)
        end
        local hasEntrance=e.dungeon.entrances and #e.dungeon.entrances>0
        if not hasEntrance and e.dungeon.entryArea and A.Dungeon.WalkEntrance then
            local _,gate=A.Dungeon.WalkEntrance(e.dungeon,A.state,nil,A.Data)
            hasEntrance=gate~=nil
        end
        if not A.state.inInstance and e.dungeon.areas and e.dungeon.areas[1] and hasEntrance then
            self:Action(4,"导航至入口",function()
                local entry=A.Dungeon.TaskApproach({kind="dungeonEnter",title=e.title,areaId=e.dungeon.areas[1]},A.state,A.Data)
                if entry.position and A.Navigation:Navigate(entry) then A.UI.details:Hide();return end
                self.message="当前无法导航至该副本入口";self:Detail()
            end,not A.char.paused and not A.state.dead and not A.state.onTaxi and not A.state.instanceEntryError)
        end
        local access
        for _,entry in ipairs(A.DungeonAccessNotes or {}) do
            if entry.instance==e.dungeon.instanceId or entry.place==e.title then access=entry;break end
        end
        for _,g in ipairs(A.AttunementCatalog or {}) do
            if g.instance==e.dungeon.instanceId and A.Attunements.Find(g.id,A.state.faction) then
                access=g;break
            end
        end
        if access then
            self:Action(5,access.steps and "开门任务" or "入口说明",function()
                self.selection[12]=access.id
                A.UI:SelectTab(12)
            end)
        end
        self:DungeonDetail(e)
        return
    elseif e.catalogZone and (filter or not e.region) then
        if stats then
            regionLists={}
            local function add(status,tint,dimmed,pair)
                local key,label=status.key,status.label
                if filter and filter~=key then return end
                local items={}
                for _,q in ipairs(stats[key]) do
                    local live=A.state.quests[q.id]
                    local level=(q.questLevel or 0)>0 and color(muted,"["..q.questLevel.."]").."  " or ""
                    local place=locations and locations[q.id]
                    local prerequisite=A.UI.DungeonPrerequisite(q.id)
                    items[#items+1]=level..questLink(q.id,live and live.title or q.title,nil,dimmed)..
                        (prerequisite and ("\n"..color(gold,prerequisite)) or "")..
                        (place and ("\n"..color(muted,table.concat(place,"\n"))) or "")
                end
                if #items>0 then regionLists[#regionLists+1]={label=label,tint=tint,items=items,pair=pair}
                elseif filter then lines[#lines+1]="本区没有"..label.."的任务。" end
            end
            add(regionStates[2],gold,false,true)
            add(regionStates[3],blue,false,true)
            add(regionStates[4],muted)
            add(regionStates[1],green,true)
            add({key="closed",label="已关闭"},muted,true)
        else lines[#lines+1]="正在同步角色的交付记录，稍后会显示区域进度。" end
    elseif e.region then
        local r=e.region
        regionLists={}
        if e.catalogZone and not stats then lines[#lines+1]="正在同步角色的交付记录…" end
        local visit=A.plan and A.plan.regionPlan
        local nextStop=visit and visit.destination==r
        local function tasks(label,choices,kind)
            if #choices==0 then return end
            local items={}
            for _,entry in ipairs(choices) do
                local c=kind=="revisit" and entry.choice or entry
                local stage=kind=="turnin" and c.stages and c.stages[#c.stages] or c.actions and c.actions[1]
                local point=stage and (stage.recipient or stage.position)
                local status=A.state.quests[c.questId] and (A.state.quests[c.questId].ready and "可交付" or "已接取") or "未接取"
                local detail=kind=="revisit" and (entry.level.."级回访 · "..status) or
                    kind=="turnin" and (c.status=="turnin" and "现在交付" or "本轮完成后交付") or status
                local prerequisite=A.UI.DungeonPrerequisite(c.questId)
                if prerequisite then detail=detail.." · "..color(gold,prerequisite) end
                items[#items+1]=questLink(c.questId,c.title).."\n"..color(muted,detail..(kind~="revisit" and point and point.entityName and (" · "..point.entityName) or ""))
            end
            regionLists[#regionLists+1]={label=label,tint=kind=="turnin" and green or kind=="accept" and blue or muted,items=items,pair=true}
        end
        if nextStop then tasks("出发前交付",visit.handins,"turnin") end
        if r.seconds then lines[#lines+1]="前往首个任务  "..A.UI.ClockText(r.seconds) end
        tasks("到达后接取",r.pickups,"accept")
        local active={}
        for _,c in ipairs(r.choices) do if c.status=="objective" then active[#active+1]=c end end
        tasks("本轮继续完成",active,"objective")
        tasks("本轮集中交付",r.handins,"turnin")
        tasks("留待回访",r.revisit,"revisit")
        if nextStop and visit.current~=r then tasks("离开本区后留待回访",visit.revisit,"revisit") end
    end
    if self.message then lines[#lines+1]=color(gold,self.message) end
    local textContent=table.concat(lines,"\n\n")
    local height=detailTop
    if quest and #lines>0 then
        local pad=metrics.padding*A.UI:FontScale()
        local padY=metrics.cardY*A.UI:FontScale()
        local wrapWidth=self.info:GetWidth()
        if self.detail:GetParent()~=self.detailWrap then self.detail:SetParent(self.detailWrap) end
        self.detailWrap:ClearAllPoints();self.detailWrap:SetPoint("TOPLEFT",0,-detailTop);self.detailWrap:SetWidth(wrapWidth)
        self.detail:ClearAllPoints();self.detail:SetPoint("TOPLEFT",pad,-padY);self.detail:SetWidth(wrapWidth-2*pad)
        A.UI:FlowText(self.detail,textContent,self.detail:GetWidth())
        local wrapH=self.detail:GetStringHeight()+2*padY
        self.detailWrap:SetHeight(wrapH);self.detailWrap:Show()
        height=detailTop+wrapH+12
    else
        if self.detail:GetParent()~=self.infoChild then self.detail:SetParent(self.infoChild) end
        self.detail:ClearAllPoints();self.detail:SetPoint("TOPLEFT",0,-detailTop)
        self.detail:SetWidth(self.info:GetWidth());A.UI:FlowText(self.detail,textContent,self.detail:GetWidth())
        height=detailTop+(#lines>0 and self.detail:GetStringHeight()+12 or 0)
    end
    if regionLists then height=self:LayoutRegionLists(regionLists,height) end
    if not quest and not regionPage then height=self:PlaceActions(height) end
    self.infoChild:SetHeight(math.max(1,height))
end

local function lootSourceName(group)
    local db=A.Data.db
    local name=group.npc and db and db.Npc and db.Npc.Get(group.npc,"name") or group.name
    return name..(group.wing and " · "..group.wing or "")
end

local function dungeonScroll(parent)
    local scroll,content=A.UI:ScrollPane(parent)
    content:SetSize(1,1)
    enableDetailLinks(content)
    return scroll,content
end

-- Keep the client's displayed units, including percentage bonuses on Forever items.
local function dungeonItemDetails(link,tooltipIDs,lines)
    local types=Enum and Enum.TooltipDataLineType
    if not (types and C_TooltipInfo and C_TooltipInfo.GetHyperlink) then return end
    local tip=C_TooltipInfo.GetHyperlink(link)
    if not tip then return end
    if tip.dataInstanceID then tooltipIDs[tip.dataInstanceID]=true end
    for _,line in ipairs(tip.lines or {}) do
        local text=line.leftText
        if (not canaccessvalue or canaccessvalue(text)) and type(text)=="string" and text~="" then
            local plain=text:gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r","")
            local untyped=line.type==types.None
            local stat=untyped and (plain:match("^%s*[%d+%-]") or plain:match("^%s*%(.-%d") or plain:match("^%s*（.-%d")
                or plain:match("^每秒伤害%s*%d") or plain:match("^<.+>$"))
            local equipPrefix=untyped and ITEM_SPELL_TRIGGER_ONEQUIP and ITEM_SPELL_TRIGGER_ONEQUIP~=""
                and plain:sub(1,#ITEM_SPELL_TRIGGER_ONEQUIP)==ITEM_SPELL_TRIGGER_ONEQUIP
            local effect=line.type==types.ItemSpellTriggerOnEquip or line.type==types.ItemSpellTriggerOnProc or line.type==types.ItemSpellTriggerOnUse
            if stat or effect or equipPrefix or line.type==types.ItemEnchantmentPermanent then
                local right=line.rightText
                if (not canaccessvalue or canaccessvalue(right)) and type(right)=="string" and right~="" then
                    text=text.." · "..right
                end
                lines[#lines+1]=text
            end
        end
    end
end

-- Only the selected source loads item links and upgrade estimates.
function B:DungeonLoot(view,groups,x,top,width,maxHeight)
    local side=view.loot
    if not side then
        side=CreateFrame("Frame",nil,view);view.loot=side
        side.source=A.UI:ListButton(side,"",1,function(button)
            A.UI:Menu(button,function(_,menu)
                for i,g in ipairs(side.groups) do
                    menu:CreateButton(lootSourceName(g).." · "..#g.items.." 件",function()
                        view.boss=i;self:DungeonDetail(self.selected)
                    end)
                end
            end)
        end,"guideLabel")
        side.scroll,side.content=dungeonScroll(side)
        side.items=A.UI:Text(side.content,"guideBody",colors.white)
        side.items:SetPoint("TOPLEFT");side.items:SetWordWrap(true)
        side.items:SetSpacing(metrics.gap)
    end
    side.groups=groups;side:SetPoint("TOPLEFT",x,-top);side:SetWidth(width)
    side:Show()
    local y=0
    local group=groups[view.boss] or groups[1]
    side.source:SetShown(group~=nil)
    if group then
        side.source:SetEnabled(#groups>1);side.source:SetPoint("TOPLEFT",0,-y)
        side.source:SetWidth(width);side.source.text:SetWidth(width-8);side.source.text:SetWordWrap(true)
        side.source.text:SetText(lootSourceName(group).." · "..#group.items.." 件"..(#groups>1 and "  ▼" or ""))
        side.source:SetHeight(math.max(metrics.button,side.source.text:GetStringHeight()+6))
        y=y+side.source:GetHeight()+metrics.gap
    end
    if side.group~=group or side.tasks~=self.selected.tasks or side.revision~=A.state.revision or side.refresh then
        local changed=side.group~=group
        side.group,side.tasks,side.revision,side.refresh=group,self.selected.tasks,A.state.revision,nil
        side.pending,side.tooltipIDs={},{}
        local blocks={}
        if group then
            local ids,upgrades={},{}
            for _,id in ipairs(group.items) do ids[id]=true end
            for _,benefit in ipairs(A.Gear.DungeonBenefits(self.selected.dungeon,A.state,A.Data,ids)) do upgrades[benefit.item.id]=benefit end
            for _,id in ipairs(group.items) do
                local name,link,_,level,required,kind,subtype,stack,slot,icon
                if C_Item and C_Item.GetItemInfo then
                    name,link,_,level,required,kind,subtype,stack,slot,icon=C_Item.GetItemInfo(id)
                end
                if not link then
                    side.pending[id]=true
                    local db=A.Data.db
                    name=name or db and db.Item and db.Item.Get(id,"name")
                end
                icon=icon or C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
                local source=group.observed and group.observed[id] and "实录" or group.beta and group.beta[id] and "测试服" or "图鉴"
                local lines={(icon and ("|T"..icon..":16:16|t ") or "")..itemLink({id=id,name=name,link=link})..color(muted,"  "..source)}
                local meta={}
                local slotName=slot and _G[slot]
                if slotName and slotName~="" then meta[#meta+1]=slotName end
                local category=subtype and subtype~="" and subtype or kind
                if category and category~="" and category~=slotName then meta[#meta+1]=category end
                if slot and slot~="" and level and level>0 then meta[#meta+1]="装等 "..level end
                if required and required>0 then meta[#meta+1]="需 "..required.." 级" end
                if #meta>0 then lines[#lines+1]=color(muted,table.concat(meta," · ")) end
                if link then dungeonItemDetails(link,side.tooltipIDs,lines) end
                if upgrades[id] then lines[#lines+1]=A.Gear.UpgradeText(upgrades[id]) end
                blocks[#blocks+1]=table.concat(lines,"\n")
            end
        end
        side.items:SetText(#blocks>0 and table.concat(blocks,"\n\n") or "暂无收录的掉落")
        if changed then side.scroll:SetVerticalScroll(0) end
    end
    side.items:SetWidth(width);side.content:SetSize(width,side.items:GetStringHeight()+2)
    local height=math.min(side.content:GetHeight(),math.max(60,maxHeight-y))
    side.scroll:SetSize(width,height);side.scroll:SetPoint("TOPLEFT",0,-y)
    side:SetHeight(y+height)
    return top+side:GetHeight()
end

-- Only the open quest card reads contacts, objective text and reward links.
local function dungeonQuestText(task)
    local id=task.id
    local q=A.Data:GetQuest(id,A.state)
    local active=(A.state.quests or {})[id]
    local lines,goals={},{}
    for _,goal in ipairs(active and active.objectives or {}) do
        if goal.text then goals[#goals+1]=goal.text end
    end
    if #goals==0 then
        local _,objective
        if A.State and A.State.QuestText then _,objective=A.State:QuestText(id) end
        if objective and objective~="" then goals[1]=objective
        elseif A.Data.db and A.Data.db.Quest then goals=A.Data.db.Quest.Get(id,"objectivesText") or {} end
    end
    local function field(label,value)
        if value and value~="" then lines[#lines+1]={label=label,value=value} end
    end
    field("目标",table.concat(goals," / "))
    local function contact(group)
        local target=A.Data.db and A.Data.QuestContact and A.Data:QuestContact(id,group,A.state)
        return target and target.entityName
    end
    local point=task.group==3 and not task.pickupItem and task.position
    local giver=point and not point.areaOnly and point.entityName or contact("startedBy")
    local recipient=task.recipientName or contact("finishedBy")
    if giver and giver==recipient then field("接取与交付",giver)
    else field("接取",giver);field("交付",recipient) end
    local index=A.Data.chainIndex
    local hasChain=false
    if index and A.Chains then
        for _,related in ipairs(A.Chains.Related(id,index)) do
            local kind=related.edge.kind
            if kind=="all" or kind=="any" or kind=="next" then
                local other=A.Data:GetQuest(related.id,A.state)
                local label=related.incoming and (kind=="any" and "前置（任选）" or "前置") or "后续"
                local done=(A.state.completed or {})[related.id] and not (A.state.quests or {})[related.id]
                field(label,questLink(related.id,other and other.title or ("任务 #"..related.id),other and other.questLevel,done))
                hasChain=true
            end
        end
    end
    local itemGroups={}
    for _,reward in ipairs(rewardLines(q,itemGroups)) do lines[#lines+1]={value=reward} end
    local detailsLink=color(muted,"|Hquest:"..id..":0|h任务原文与详情 >|h")..
        (hasChain and "    "..color(blue,"|Hailchain:"..id.."|h完整任务链 >|h") or "")
    return lines,itemGroups,detailsLink
end

local function layoutQuestFields(row,fields,left,top,width,scale)
    if not row.facts then
        row.facts=CreateFrame("Frame",nil,row)
        row.facts.fields={}
        enableDetailLinks(row.facts)
    end
    local block=row.facts
    block:SetPoint("TOPLEFT",left,-top)
    local y=0
    for i,field in ipairs(fields) do
        local line=block.fields[i]
        if not line then
            line={label=A.UI:Text(block,"guideNote",colors.quiet),body=A.UI:Text(block,"guideBody",colors.white)}
            block.fields[i]=line
        end
        line.label:SetShown(field.label~=nil)
        if field.label then
            line.label:SetPoint("TOPLEFT",0,-y);line.label:SetText(field.label)
            y=y+line.label:GetStringHeight()+metrics.tight*scale
        end
        line.body:SetPoint("TOPLEFT",0,-y);line.body:SetWidth(width);line.body:Show()
        A.UI:BodyLeading(line.body,1.55);A.UI:FlowText(line.body,field.value,width)
        y=y+line.body:GetStringHeight()+metrics.gap*scale
    end
    for i=#fields+1,#block.fields do block.fields[i].label:Hide();block.fields[i].body:Hide() end
    block:SetSize(width,math.max(1,y));block:SetShown(#fields>0)
    return top+y
end

local function layoutQuestRewards(row,groups,link,left,top,width,scale)
    if not row.rewardBlock then
        row.rewardBlock=CreateFrame("Frame",nil,row)
        row.rewardBlock.headings={};row.rewardBlock.tags={}
        enableDetailLinks(row.rewardBlock)
        row.rewardBlock.link=A.UI:Text(row.rewardBlock,"caption",colors.blue)
    end
    local block=row.rewardBlock
    block:ClearAllPoints();block:SetPoint("TOPLEFT",left,-top);block:SetWidth(width);block:Show()
    local gap=metrics.tight*scale
    local pad=metrics.iconGap*scale
    local y,count=0,0
    for i,group in ipairs(groups) do
        local heading=block.headings[i] or A.UI:Text(block,"guideNote",colors.quiet)
        block.headings[i]=heading
        heading:SetPoint("TOPLEFT",0,-y);heading:SetText(group.label);heading:Show()
        y=y+heading:GetStringHeight()+gap
        local x,lineHeight=0,0
        for _,reward in ipairs(group.links) do
            count=count+1
            local tag=block.tags[count]
            if not tag then
                tag=A.UI:ListButton(block,"",1,function(button)
                    SetItemRef(button.item,button.link,"LeftButton")
                end,"guideLabel")
                tag.text:SetWordWrap(false);tag.text:SetMaxLines(1)
                tag.baseColor=colors.rareFill
                tag:SetBackdropColor(unpack(tag.baseColor));tag.text:SetTextColor(unpack(colors.rare))
                A.UI:Hairline(tag,{colors.rare[1],colors.rare[2],colors.rare[3],0.22})
                tag:HookScript("OnEnter",function(button)
                    GameTooltip:SetOwner(button,"ANCHOR_RIGHT");GameTooltip:SetHyperlink(button.item);GameTooltip:Show()
                end)
                tag:HookScript("OnLeave",function() GameTooltip:Hide() end)
                block.tags[count]=tag
            end
            tag.item="item:"..reward.id;tag.link=reward.link
            tag.text:SetWidth(0);tag.text:SetText(reward.caption)
            local textWidth=math.ceil(tag.text:GetStringWidth())+1
            tag.text:SetWidth(textWidth);tag.text:ClearAllPoints();tag.text:SetPoint("CENTER")
            local w,h=textWidth+2*pad,tag.text:GetStringHeight()+2*gap
            local fit=math.min(1,width/w)
            if x>0 and x+w*fit>width then y=y+lineHeight+gap;x,lineHeight=0,0 end
            tag:SetScale(fit);tag:ClearAllPoints();tag:SetPoint("TOPLEFT",block,"TOPLEFT",x/fit,-y/fit)
            tag:SetSize(w,h);tag:Show()
            x=x+w*fit+gap;lineHeight=math.max(lineHeight,h*fit)
        end
        y=y+lineHeight+2*gap
    end
    for i=count+1,#block.tags do block.tags[i]:Hide() end
    for i=#groups+1,#block.headings do block.headings[i]:Hide() end
    block.link:SetPoint("TOPLEFT",0,-y);block.link:SetWidth(width);block.link:SetText(link)
    block:SetHeight(y+block.link:GetStringHeight())
    return top+block:GetHeight()+2*gap
end

local dungeonPageSize=6

function B:DungeonDetail(e)
    local width=self.info:GetWidth()
    local view=self.dungeonDetail
    if not view then
        view=CreateFrame("Frame",nil,self.infoChild);view:SetWidth(width)
        self.dungeonDetail=view;view.rows={}
        view.levels=A.UI:Text(view,"body",colors.muted)
        view.questScroll,view.questContent=dungeonScroll(view)
        view.pager=CreateFrame("Frame",nil,view)
        view.pageLabel=A.UI:Text(view.pager,"guideLabel",colors.muted);view.pageLabel:SetPoint("CENTER")
        for _,delta in ipairs({-1,1}) do
            local previous=delta<0
            local button=A.UI:ListButton(view.pager,previous and "上一页" or "下一页",1,function()
                view.questPage=view.questPage+delta;view.expanded=false
                view.questScroll:SetVerticalScroll(0);self:DungeonDetail(self.selected)
            end,"guideLabel")
            button:SetPoint(previous and "LEFT" or "RIGHT")
            if previous then view.prevPage=button else view.nextPage=button end
        end
        view.tabs={}
        for i,label in ipairs({"任务","路线","装备掉落"}) do
            local tab=({"quests","route","loot"})[i]
            view.tabs[tab]=A.UI:ListButton(view,label,1,function()
                if view.tab==tab then return end
                view.tab=tab;view.questScroll:SetVerticalScroll(0);self:DungeonDetail(self.selected)
            end,"guideLabel")
        end
        view.chart=newProgressChart(self,view,dungeonStates,{"副本任务完成度","本次可做","任务经验"},function()
            view.tab="quests";view.questPage=1;view.expanded=false;view.mapWide=false;view.questScroll:SetVerticalScroll(0)
        end)
        view.hint=A.UI:Text(view,"body")
        view.note=CreateFrame("Frame",nil,view);view.note:EnableMouse(true)
        view.note:SetScript("OnEnter",function(f)
            GameTooltip:SetOwner(f,"ANCHOR_RIGHT");GameTooltip:SetText("当前安排")
            for _,line in ipairs(view.tip) do GameTooltip:AddLine(line,0.9,0.85,0.8,true) end
            GameTooltip:Show()
        end)
        view.note:SetScript("OnLeave",function() GameTooltip:Hide() end)
        view.pickups=A.UI:Text(view.questContent,"body",colors.white);view.pickups:SetWordWrap(true)
        view:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        if C_TooltipInfo and C_TooltipInfo.GetHyperlink then view:RegisterEvent("TOOLTIP_DATA_UPDATE") end
        view:SetScript("OnEvent",function(f,event,id,success)
            local side=f.loot
            if side and ((event=="GET_ITEM_INFO_RECEIVED" and success and side.pending[id]) or
                (event=="TOOLTIP_DATA_UPDATE" and side.tooltipIDs[id])) then
                side.refresh=true
                f:SetScript("OnUpdate",function()
                    f:SetScript("OnUpdate",nil)
                    if f.tab=="loot" and f:IsVisible() and self.selected and self.selected.dungeon then self:DungeonDetail(self.selected) end
                end)
            end
        end)
    end
    self.detail:Hide();view:Show();view:ClearAllPoints();view:SetWidth(width)
    self:LayoutPageHeading(true)
    view:SetPoint("TOPLEFT")
    local batch=A.char.taskBatch
    local current=batch and batch.id==e.key
    local plan=current and A.plan
    local choices=plan and plan.revision==A.state.revision and plan.taskBatch and plan.taskBatch.id==e.key and plan.taskChoices
    local rewards=A.Dungeon.TaskRewards(e.tasks,current and batch.baselines or nil,choices)
    local minimum=A.DungeonCatalog and A.DungeonCatalog.entryLevels and A.DungeonCatalog.entryLevels[e.dungeon.instanceId]
    local entry=e.dungeon.entrances and e.dungeon.entrances[1]
    local mapId=A.Data.maps and A.Data.maps[entry and entry[1] or e.dungeon.entryArea]
    local map=mapId and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mapId)
    view.levels:SetText(e.levels..(minimum and " · "..minimum.."级可进入" or "")..(map and map.name and " · "..map.name or ""))
    view.levels:ClearAllPoints();view.levels:SetPoint("TOPLEFT");view.levels:SetWidth(width)
    local y=view.levels:GetStringHeight()+metrics.gap
    local available=not current and e.availableRewards
    local displayed=available or rewards
    if view.instance~=e.dungeon.instanceId then
        view.instance=e.dungeon.instanceId;view.boss=1;view.expanded=false;view.mapPage=nil;view.chart.filter=nil
        view.tab="quests";view.questPage=1;view.mapWide=false;view.questScroll:SetVerticalScroll(0)
    end
    local known=A.indexReady and A.state.completionKnown~=false
    local counts={0,0,0,0,0}
    for _,task in ipairs(e.tasks) do counts[task.group]=counts[task.group]+1 end
    local total=#e.tasks
    local chart=view.chart
    if not known then chart.filter=nil end
    chart.labels[2]:SetText(current and "已安排" or available and "本次可做" or "可安排")
    local values={known and total>0 and math.floor(counts[5]*100/total).."%" or "—",
        known and displayed.count.." 项" or "—",known and A.UI.DungeonXPText(displayed) or "—"}
    -- Legend counts and pages refer to the same visible steps in a quest chain.
    local steps=e.steps or e.tasks
    local stepCounts={0,0,0,0,0}
    for _,task in ipairs(steps) do stepCounts[task.group]=stepCounts[task.group]+1 end
    local note
    if not known then note="正在核对副本任务…" end
    y=drawProgressChart(chart,y,width,stepCounts,#steps,values,note)
    self:PaintDungeonHeader(e.dungeon.instanceId,width,170*A.UI:FontScale())
    local hint=not A.state.inInstance and A.state.instanceEntryError or current and
        (batch.returning and "任务已交齐，离开副本后继续练级。" or batch.waiting and "等队时做附近任务；集合后点击「出发去副本」。")
    local journey=choices and plan.taskBatch.journey
    local nextStep=choices and plan.fallback and {action=plan.fallback} or
        journey and (journey.before[1] or journey.inside[1] or journey.after[1])
    if (not hint or hint=="") and nextStep then
        local action=nextStep.action
        local verb=({accept="接取 ",turnin="交付 ",objective="完成 "})[action.kind]
        hint=verb and (verb..A.UI.QuestName(action.title)) or A.UI.ActionText(action,A.settings)
    end
    if not hint or hint=="" or hint=="选择并准备关联任务。" then
        hint=rewards.count>0 and rewards.ready==rewards.count and "任务已完成，可安排交付" or nil
    end
    view.hint:ClearAllPoints();view.hint:SetPoint("TOPLEFT",0,-y)
    hint=self.message or hint
    view.hint:SetShown(hint~=nil)
    if hint then
        view.hint:SetWidth(width);view.hint:SetText(A.UI:Icon("entry",14).." "..hint)
        y=y+view.hint:GetStringHeight()+metrics.gap
    end
    view.note:ClearAllPoints();view.note:SetAllPoints(hint and view.hint or view.levels)
    local groups=self:DungeonDropGroups(view.instance)
    local _,group=A.Dungeon.GroupStatus(e.dungeon,A.state)
    view.tip={}
    if hint then view.tip[1]=hint end
    if known and total~=#steps then
        view.tip[#view.tip+1]=string.format("副本共 %d 项任务，已交 %d 项。当前任务链列出 %d 项。",total,counts[5],#steps)
    end
    if group then view.tip[#view.tip+1]=group end
    for _,line in pairs({A.Dungeon.EncounterProgress(e.dungeon,A.state),A.Dungeon:TaskActivityText(e.key)}) do
        view.tip[#view.tip+1]=line
    end
    local scale=A.UI:FontScale()
    local gap=metrics.gap*scale
    local sideWidth=math.ceil(316*scale)
    local mapWidth=width-gap-sideWidth
    local stacked=mapWidth<420
    local x=mapWidth+gap
    local mapBottom=self:DungeonMap(view,e,groups,y,stacked and width or mapWidth,chart.filter)
    view.stackedTabsTop=stacked and view.mapPage and mapBottom or nil
    if stacked or not view.mapPage then
        x,sideWidth,y=0,width,mapBottom
    end
    local tabHeight=metrics.button*A.UI:FontScale()
    local tabWidth=sideWidth/3
    for i,key in ipairs({"quests","route","loot"}) do
        local button=view.tabs[key]
        button:SetShown(not view.mapWide)
        button:SetPoint("TOPLEFT",x+(i-1)*tabWidth,-y);button:SetSize(tabWidth,tabHeight)
        A.UI:MarkChoice(button,view.tab==key)
    end
    local bodyTop=y+tabHeight+metrics.tight
    local bottom=mapBottom-metrics.gap -- The map already includes a gap after its legend.
    local available=self.info:GetHeight()
    local height=math.max(y+205*scale,available)-bodyTop
    view.questScroll:SetShown(not view.mapWide and view.tab~="loot")
    view.pager:Hide()
    if view.mapWide then
        if view.loot then view.loot:Hide() end
    elseif view.tab=="route" then
        if view.loot then view.loot:Hide() end
        for _,row in ipairs(view.rows) do row:Hide() end
        view.pickups:ClearAllPoints();view.pickups:SetPoint("TOPLEFT")
        local visit=A.Dungeon.encounterVisit
        local kills=visit and visit.count
        if view.routeId~=e.key or view.routeRevision~=A.state.revision or view.routeIndexed~=A.indexReady or
            view.routeVisit~=visit or view.routeKills~=kills or view.routeProgress~=A.state.questProgressRevision then
            view.routeText=A.Dungeon.RunOverview(e.dungeon,A.state,e.steps or e.tasks,A.Data)
            view.routeId,view.routeRevision,view.routeIndexed=e.key,A.state.revision,A.indexReady
            view.routeVisit,view.routeKills,view.routeProgress=visit,kills,A.state.questProgressRevision
        end
        view.pickups:Show();view.pickups:SetWidth(sideWidth);view.pickups:SetText(view.routeText)
        view.questContent:SetSize(sideWidth,view.pickups:GetStringHeight()+metrics.gap)
        height=math.min(height,view.questContent:GetHeight())
        view.questScroll:ClearAllPoints();view.questScroll:SetPoint("TOPLEFT",x,-bodyTop);view.questScroll:SetSize(sideWidth,height)
        bottom=math.max(bottom,bodyTop+height)
    elseif view.tab=="quests" then
        if view.loot then view.loot:Hide() end
        self:DungeonQuestList(view,e,sideWidth)
        local pagerSpace=view.pages>1 and tabHeight+metrics.tight or 0
        height=math.min(height-pagerSpace,view.questContent:GetHeight())
        bottom=math.max(bottom,bodyTop+height+pagerSpace)
        if view.pages>1 then
            view.pager:SetPoint("TOPLEFT",x,-(bodyTop+height+metrics.tight))
            view.pager:SetSize(sideWidth,tabHeight);view.pager:Show()
            view.prevPage:SetSize(sideWidth/3,tabHeight);view.nextPage:SetSize(sideWidth/3,tabHeight)
            view.prevPage:SetEnabled(view.questPage>1);view.nextPage:SetEnabled(view.questPage<view.pages)
            view.pageLabel:SetText(view.questPage.." / "..view.pages)
        end
        view.questScroll:SetPoint("TOPLEFT",x,-bodyTop);view.questScroll:SetSize(sideWidth,height)
        local limit=math.max(0,view.questContent:GetHeight()-height)
        if view.questScroll:GetVerticalScroll()>limit then view.questScroll:SetVerticalScroll(limit) end
    else
        bottom=math.max(bottom,self:DungeonLoot(view,groups,x,bodyTop,sideWidth,height))
    end
    view:SetHeight(bottom);self.infoChild:SetHeight(bottom)
end

function B:DungeonQuestList(view,e,width)
    local d,chart=A.UI.Dungeon,view.chart
    local y=0
    view.pickups:SetWidth(width)
    local tones={colors.turnin,colors.purple,colors.accept,colors.muted,colors.muted}
    view.pickups:ClearAllPoints();view.pickups:SetPoint("TOPLEFT",0,-y)
    local tasks,inside,other,preparation={},{},{},{}
    for _,task in ipairs(e.steps or e.tasks) do
        local group=other
        if task.relation=="preparation" then group=preparation
        elseif A.UI.DungeonPickupStatus(task,A.state)=="未接取" then
            group=A.UI.DungeonPickupLocation(task,A.state,e.dungeon)=="inside" and inside or tasks
        end
        if not chart.filter or chart.filter==task.group then group[#group+1]=task end
    end
    local insideFirst=#tasks+1
    for _,group in ipairs({inside,other,preparation}) do
        for _,task in ipairs(group) do tasks[#tasks+1]=task end
    end
    local summary
    if #tasks==0 and A.indexReady and A.state.completionKnown~=false then
        summary=chart.filter and "当前筛选下没有任务" or (#e.tasks==0 and "当前角色暂无收录的关联任务" or "当前没有可显示的任务步骤")
    end
    view.pickups:SetShown(summary~=nil);view.pickups:SetText(summary or "")
    local scale=A.UI:FontScale()
    local gap=metrics.gap*scale
    if summary then y=y+view.pickups:GetStringHeight()+gap end
    view.pages=math.max(1,math.ceil(#tasks/dungeonPageSize))
    if view.expanded then
        local id=view.expanded;view.expanded=false
        for i,task in ipairs(tasks) do
            if task.id==id then view.expanded=id;view.questPage=math.ceil(i/dungeonPageSize);break end
        end
    end
    view.questPage=math.max(1,math.min(view.questPage or 1,view.pages))
    local offset=(view.questPage-1)*dungeonPageSize
    local visible=math.min(dungeonPageSize,#tasks-offset)
    for slot=1,visible do
        local i=offset+slot
        local task,row=tasks[i],view.rows[slot]
        if not row then
            row=A.UI:ListButton(view.questContent,"",width,function() end,"dungeonQuest")
            enableDetailLinks(row)
            row.baseColor=colors.panel;row:SetBackdropColor(0,0,0,0)
            row.text:ClearAllPoints();row.text:SetWordWrap(true)
            row.icon=A.UI:Text(row,"guideNote",colors.muted)
            row.levelBg=A.UI:RoundedRegion(row)
            row.levelBg:SetBackdropColor(1,1,1,0.07)
            row.status=A.UI:Text(row,"caption");row.status:SetJustifyH("RIGHT")
            row.meta=A.UI:Text(row,"caption",colors.muted)
            row.line=row:CreateTexture(nil,"HIGHLIGHT");row.line:SetPoint("TOPLEFT",metrics.controlRadius,0);row.line:SetPoint("TOPRIGHT",-metrics.controlRadius,0);row.line:SetHeight(1)
            row.line:SetColorTexture(unpack(colors.cardBorder))
            row:RegisterForClicks("LeftButtonUp","RightButtonUp")
            row:SetScript("OnClick",function(f,button)
                if button=="RightButton" then A.UI:TrackerMenu(f)
                elseif IsModifiedClick and IsModifiedClick("CHATLINK") then A.UI:QuestClick(f.questId,button)
                else
                    if view.expanded==f.questId then view.expanded=false else view.expanded=f.questId end
                    self:DungeonDetail(self.selected)
                end
            end)
            row:HookScript("OnLeave",function(f) f:SetBackdropColor(unpack(f.baseColor));GameTooltip:Hide() end)
            row:HookScript("OnEnter",function(f)
                f:SetBackdropColor(unpack(colors.elevated))
                local task=f.task
                GameTooltip:SetOwner(f,"ANCHOR_RIGHT");GameTooltip:SetText(task.title,A.UI.DungeonQuestColor(task.questLevel,task.group==5 or f.deferred))
                GameTooltip:AddLine(A.UI.DungeonPickupStatus(task,A.state),unpack(tones[task.group]))
                if task.reason then GameTooltip:AddLine(task.reason,1,0.8,0.5,true) end
                if task.requireCheck then GameTooltip:AddLine("向任务发布者查看任务",0.8,0.8,0.8,true) end
                local prerequisite=A.UI.DungeonPrerequisite(task.id)
                if prerequisite then GameTooltip:AddLine(prerequisite,1,.82,.35,true)
                elseif task.relation=="preparation" then GameTooltip:AddLine("入本前准备",0.8,0.8,0.8,true) end
                if task.recipientName then GameTooltip:AddLine("交付给 "..task.recipientName,0.8,0.8,0.8,true) end
                local active=A.state.quests[task.id]
                for _,o in ipairs(active and active.objectives or {}) do if o.text then GameTooltip:AddLine(o.text,0.8,0.8,0.8,true) end end
                if task.gear then GameTooltip:AddLine("装备提升："..itemLink(task.gear.item),1,0.8,0.5,true) end
                if task.lowValue then GameTooltip:AddLine(task.lowValue.suggestion.." · "..task.lowValue.reason,0.8,0.8,0.8,true) end
                GameTooltip:Show()
            end)
            view.rows[slot]=row
        end
        row.task,row.questId=task,task.id
        local expanded=view.expanded==task.id
        if expanded and not row.route then
            row.route=A.UI:ListButton(row,"",width-36,function()
                GameTooltip:Hide()
                local ok,why=A.Dungeon:ContinueTask(self.selected.dungeon,row.questId,true)
                self.message=not ok and why or nil;self:Refresh(self.mode)
            end,"caption",12)
            row.route.text:ClearAllPoints()
            row.route.icon=A.UI:Text(row.route,"caption",colors.blue)
            row.route.icon:SetPoint("RIGHT",row.route.text,"LEFT",-metrics.tight,0)
            row.route.icon:SetText(A.UI:Icon("location",12))
            row.route.text:SetWordWrap(true);row.route.text:SetJustifyH("LEFT");row.route.text:SetTextColor(unpack(colors.blue))
            row.route:SetScript("OnEnter",function(f)
                if f:IsEnabled() then f:SetBackdropColor(unpack(colors.hover)) end
                GameTooltip:SetOwner(f,"ANCHOR_RIGHT");GameTooltip:SetText(row.direction or "任务指引")
                GameTooltip:AddLine("点击单独导航；接取后继续引导任务目标。",0.9,0.85,0.8,true);GameTooltip:Show()
            end)
            row.route:SetScript("OnLeave",function(f) f:SetBackdropColor(unpack(f.baseColor));GameTooltip:Hide() end)
        end
        row.deferred=(A.state.skipped or {})[task.id] or (A.state.chainDeferred or {})[task.id]
        row.revision=A.plan and A.plan.revision
        if expanded and task.group~=5 and not task.gearRead and A.Gear and A.Gear.TaskBenefits then
            local q=A.Data:GetQuest(task.id,A.state)
            if q then A.Gear.TaskBenefits(task,q,A.state,A.Data);task.gearRead=true end
        end
        row.baseColor=expanded and colors.surface or colors.panel;row:SetBackdropColor(unpack(row.baseColor))
        local rowTop=row.line:GetHeight()+gap
        row.icon:ClearAllPoints();row.icon:SetPoint("RIGHT",row.text,"LEFT",-metrics.iconGap*scale,0)
        local stacked=width<180*scale
        local statusWidth=math.min(width*.34,58*scale)
        local left=(14+metrics.iconGap)*scale
        local inner=width-left-gap
        row.text:SetWidth(inner-(stacked and 0 or statusWidth+gap));row.text:SetText(task.title);row.text:SetTextColor(unpack((task.group==5 or row.deferred) and colors.muted or colors.quest))
        local active=(A.state.quests or {})[task.id]
        local icon=task.group==5 and "done" or A.UI.QuestIcon(task.group==1 and "turnin" or task.group==2 and "objective" or "accept",nil,active and active.objectives)
        row.icon:SetText(A.UI:Icon(icon,14))
        row.status:ClearAllPoints()
        local titleGap=metrics.tight*scale
        if stacked then row.status:SetPoint("TOPLEFT",row.text,"BOTTOMLEFT",0,-titleGap) end
        row.status:SetJustifyH(stacked and "LEFT" or "RIGHT")
        row.status:SetWidth(stacked and inner or statusWidth);row.status:SetText(i>=insideFirst and i<insideFirst+#inside and "副本内接" or A.UI.DungeonPickupStatus(task,A.state))
        row.status:SetTextColor(unpack(tones[task.group]))
        local direction,seconds
        if expanded then direction,seconds=d:TaskDirection(task) end
        row.direction=direction
        local meta={}
        if task.questLevel and task.questLevel>0 then meta[1]=task.questLevel.."级" end
        local prerequisite=A.UI.DungeonPrerequisite(task.id)
        if prerequisite then meta[#meta+1]=color(gold,prerequisite)
        elseif task.relation=="preparation" then meta[#meta+1]="入本前准备" end
        if task.xp then meta[#meta+1]=color(gold,task.xp.." 经验") end
        if seconds then meta[#meta+1]="路程 "..A.UI.ClockText(seconds) end
        if task.gear then meta[#meta+1]="装备提升" end
        if task.lowValue then meta[#meta+1]=task.lowValue.suggestion end
        row.meta:SetShown(expanded)
        if expanded then row.meta:SetWidth(inner);row.meta:SetText(table.concat(meta," · ")) end
        local titleHeight,statusHeight=row.text:GetStringHeight(),row.status:GetStringHeight()
        local bandHeight=math.max(row.icon:GetStringHeight(),titleHeight,stacked and 0 or statusHeight)
        row.text:ClearAllPoints()
        row.text:SetPoint("TOPLEFT",left,-rowTop-(bandHeight-titleHeight)/2)
        if not stacked then
            row.status:SetPoint("TOPRIGHT",-metrics.gap*scale,-rowTop-(bandHeight-statusHeight)/2)
        end
        local h=rowTop+bandHeight+(stacked and titleGap+statusHeight or 0)+titleGap
        row.meta:ClearAllPoints();row.meta:SetPoint("TOPLEFT",left,-h)
        h=h+(expanded and #meta>0 and row.meta:GetStringHeight() or 0)+4
        if expanded then
            local fields,itemGroups,link=dungeonQuestText(task)
            h=layoutQuestFields(row,fields,left,h,inner,scale)
            h=layoutQuestRewards(row,itemGroups,link,left,h,inner,scale)
        elseif row.facts then row.facts:Hide();row.rewardBlock:Hide() end
        if row.route then row.route:SetShown(direction~=nil) end
        if direction then
            local canGuide=A.Dungeon.CanContinueTask(task) and not A.refreshAt
            row.route:SetEnabled(canGuide)
            row.route.baseColor=canGuide and colors.routeFill or colors.card
            row.route:SetBackdropColor(unpack(row.route.baseColor))
            local tone=task.allowed and task.group==3 and A.UI.StarterTone(task.pickupItem)
            row.route.text:SetTextColor(unpack(canGuide and (colors[tone] or colors.blue) or colors.muted))
            row.route.text:SetWidth(0);row.route.text:SetText(direction)
            local textWidth=math.min(inner-2*gap,math.ceil(row.route.text:GetStringWidth())+1)
            row.route.text:SetWidth(textWidth);row.route.text:SetPoint("LEFT",left,0)
            row.route:ClearAllPoints();row.route:SetPoint("TOPLEFT",0,-h)
            row.route:SetSize(textWidth+left+gap,math.max(metrics.hit*scale,row.route.text:GetStringHeight()+2*titleGap))
            h=h+row.route:GetHeight()
        end
        h=h+8
        row.scrollOffset=y
        row:ClearAllPoints();row:SetPoint("TOPLEFT",0,-y);row:SetSize(width,h);row:Show();y=y+h+metrics.tight
    end
    for i=visible+1,#view.rows do view.rows[i]:Hide() end
    view.questContent:SetSize(width,math.max(1,y))
end

function B:IndexMounts()
    if self.mountQuests and self.mountIds==A.Data.ids then return end
    self.mountIds=A.Data.ids
    self.mountQuests={}
    local journal=C_MountJournal
    for _,id in ipairs(A.Data.ids or {}) do
        local q=A.Data:GetQuest(id)
        local r=q and q.taskFacts and q.taskFacts.rewards or {}
        if q and q.taskFacts and q.taskFacts.mountReward then self.mountQuests[id]=true end
        for _,key in ipairs({"spell","spellCast"}) do
            if r[key] and r[key]>0 and journal and journal.GetMountFromSpell and journal.GetMountFromSpell(r[key]) then self.mountQuests[id]=true end
        end
        for _,key in ipairs({"items","choices"}) do
            for _,item in ipairs(r[key] or {}) do
                if journal and journal.GetMountFromItem and journal.GetMountFromItem(item.id) then self.mountQuests[id]=true end
            end
        end
    end
    -- Include the prerequisite chain, so the first pickup is visible before the final reward.
    local function parents(id,seen)
        if seen[id] then return end;seen[id]=true
        local q=A.Data:GetQuest(id);if not q then return end
        self.mountQuests[id]=true
        for _,key in ipairs({"preQuestGroup","preQuestSingle"}) do for _,pre in ipairs(q[key] or {}) do parents(math.abs(pre),seen) end end
    end
    local rewards={};for id in pairs(self.mountQuests) do rewards[#rewards+1]=id end
    for _,id in ipairs(rewards) do parents(id,{}) end
end
