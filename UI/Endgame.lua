local _,A=...
local UI,E=A.UI,A.Endgame
local c=UI.colors
local slots={"头部","颈部","肩部","","胸部","腰部","腿部","脚部","手腕","手部","戒指","戒指","饰品","饰品","披风","主手","副手","远程"}
local pageSize=2

local function createItem(parent)
    local row=CreateFrame("Frame",nil,parent)
    row:EnableMouse(true)
    row:SetScript("OnEnter",function(self)
        if self.offer and GameTooltip.SetItemByID then
            GameTooltip:SetOwner(self,"ANCHOR_LEFT")
            GameTooltip:SetItemByID(self.offer.item.id)
        end
    end)
    row:SetScript("OnLeave",function() GameTooltip:Hide() end)
    row.icon=row:CreateTexture(nil,"ARTWORK")
    row.name=UI:Text(row,"guideBody",c.blue)
    row.info=UI:Text(row,"guideNote",c.muted)
    row.gain=UI:Text(row,"guideNote",c.green)
    for _,v in ipairs({row.name,row.info,row.gain}) do v:SetNonSpaceWrap(true) end
    return row
end

local function createRow(parent)
    local row=CreateFrame("Frame",nil,parent)
    local header=CreateFrame("Button",nil,row)
    row.header=header
    header:SetPoint("TOPLEFT")
    local hover=header:CreateTexture(nil,"BACKGROUND")
    hover:SetAllPoints();hover:SetColorTexture(1,1,1,.04);hover:Hide()
    header:SetScript("OnEnter",function(self)
        hover:Show()
        local g=row.group
        if not g then return end
        GameTooltip:SetOwner(self,"ANCHOR_LEFT")
        GameTooltip:SetText(g.source.site.." · 整趟估算")
        GameTooltip:AddLine(("本内 %.0f 分钟 · %d 人等队 %.0f 分钟 · 路程 %.0f 分钟"):format(g.run,g.size,g.wait,g.approach),1,1,1)
        GameTooltip:AddLine("可边赶路边组队，两者取较长时间。")
        if g.delay>0 then GameTooltip:AddLine("钥匙或绕行另计 "..g.delay.." 分钟。") end
        if g.blocked then GameTooltip:AddLine("未满足个人入场条件，暂不计每小时收益。") end
        if g.samples>0 then GameTooltip:AddLine("已参考本人 "..g.samples.." 趟记录。") end
        GameTooltip:AddLine("按经典版参考掉率或掉落池估算同部位最佳提升，套装缺件、武器和坦克盾牌加权。",.8,.8,.8,true)
        if g.unknown>0 then GameTooltip:AddLine(g.unknown.." 件含估算掉率。") end
        GameTooltip:AddLine("假设掉落可拿，未计竞争分配。")
        GameTooltip:Show()
    end)
    header:SetScript("OnLeave",function() hover:Hide();GameTooltip:Hide() end)
    header:SetScript("OnClick",function()
        if not row.group then return end
        parent.open=parent.open~=row.group.key and row.group.key or nil
        parent.offset=0
        UI:LayoutTracker()
    end)
    row.name=UI:Text(header,"guideName",c.white)
    row.count=UI:Text(header,"guideLabel",c.blue)
    row.info=UI:Text(header,"guideNote",c.muted)
    row.name:SetNonSpaceWrap(true);row.info:SetNonSpaceWrap(true)
    row.track=UI:ListButton(row,"追踪",52,function()
        if InCombatLockdown() or A.refreshAt or not UI.tracker.showGear or not row.group or
            row.snapshot~=E.rows or not A.plan or row.offer~=A.plan.setOffer then return end
        local ok,why=E.Track(row.group)
        if not ok then A:Message(why) end
    end,"guideLabel")
    UI:StyleButton(row.track,"secondary")
    row.items={}
    for i=1,3 do row.items[i]=createItem(row) end
    row.more=UI:ListButton(row,"",120,function()
        parent.offset=(parent.offset+3>=#row.group.items) and 0 or parent.offset+3
        UI:LayoutTracker()
    end,"guideLabel")
    UI:StyleButton(row.more,"ghost")
    return row
end

local function comparison(u,item,narrow)
    local slot=slots[u.slot] or "装备"
    if u.slot>=11 and u.slot<=14 then slot=slot..((u.slot-11)%2+1) end
    local level=tostring(item.itemLevel or "—")
    if u.levelDelta and u.levelDelta~=0 then level=(item.itemLevel-u.levelDelta).." → "..level end
    local detail=slot.." · 装等 "..level
    if u.alternative then detail=detail.." · |cffeac06d"..u.alternative.."|r" end
    local function score(label,delta)
        return (delta<0 and "|cffff9388" or delta>0 and "|cff5be584" or "|ff9ca3b0")..label..(" %+.1f|r"):format(delta)
    end
    if u.alternative~="仅装等" then
        local scores=u.groupDelta and (score("单体",u.singleDelta).." · "..score("群体",u.groupDelta)) or score("评分",u.delta)
        detail=detail..((narrow or u.groupDelta or u.alternative) and "\n" or " · ")..scores
    end
    if #u.notes>0 then detail=detail.." · 需复核" end
    return detail
end

local function paintItem(row,value,w,k)
    local src,u,item=value.source,value.upgrade,value.item
    row.offer=value
    local inset=24*k
    row.icon:SetTexture(item.icon or UI.IconTexture("gear"))
    row.icon:SetSize(17*k,17*k);row.icon:SetPoint("TOPLEFT")
    row.name:SetText(item.name)
    local quality=item.quality or 3
    row.name:SetTextColor(unpack(quality>=4 and c.purple or quality==3 and c.blue or c.green))
    row.name:SetPoint("TOPLEFT",inset,0)
    row.name:SetWidth(w-inset)
    local y=math.max(18*k,row.name:GetStringHeight())+3*k
    local bosses={}
    for _,v in ipairs(E.sites and E.sites[src.siteKey] and E.sites[src.siteKey][item.id] or {src}) do
        bosses[#bosses+1]=(v.wing and v.wing.." · " or "")..E.Boss(v)
    end
    local sourceText=table.concat(bosses,"、")
    if #bosses>2 then sourceText=bosses[1].." 等 "..#bosses.." 处掉落" end
    row.info:SetText((value.set and "|cffeac06dT0.5 材料|r · " or "")..sourceText)
    row.info:SetWidth(w-inset);row.info:SetPoint("TOPLEFT",inset,-y)
    y=y+row.info:GetStringHeight()+3*k
    row.gain:SetShown(u~=nil)
    if u then
        row.gain:SetTextColor(unpack(c.muted))
        row.gain:SetText(comparison(u,item,w/k<300))
        row.gain:SetWidth(w-inset);row.gain:SetPoint("TOPLEFT",inset,-y)
        y=y+row.gain:GetStringHeight()
    end
    row:SetSize(w,y+10*k)
end

local function paint(row,group,w,k,f)
    local src=group.source
    local need,guide=E.Access(src,A.state)
    local open=f.open==group.key
    row.snapshot,row.group,row.offer=E.rows,group,A.plan and A.plan.setOffer
    row.track.text:SetText(guide and "去开门" or "追踪")
    row.track:SetSize(54*k,26*k);row.track:SetPoint("TOPRIGHT")
    local available=w-62*k
    row.count:SetText(#group.items.." 件 · "..(open and "收起" or "展开"))
    row.count:SetPoint("TOPRIGHT",0,-5*k)
    row.name:SetWidth(math.max(1,available-row.count:GetStringWidth()-6*k))
    row.name:SetPoint("TOPLEFT",0,-4*k);row.name:SetText(src.site)
    local y=math.max(26*k,row.name:GetStringHeight()+7*k)
    local labels,seen={},{}
    local setSlots={}
    for _,v in ipairs(group.items) do
        local label=slots[v.upgrade and v.upgrade.slot or v.item.slot]
        if v.set and label then setSlots[#setSlots+1]=label;seen[label]=true end
    end
    if group.setCount>0 then
        local parts=#setSlots>0 and table.concat(setSlots,"、") or "× "..group.setCount
        labels[1]="|cffeac06dT0.5 "..parts.."|r"
    end
    for _,v in ipairs(group.slots) do
        local label=v.shield and "盾牌" or slots[v.slot]
        if label and not seen[label] then
            seen[label]=true
            labels[#labels+1]=label
            if #labels==3 then break end
        end
    end
    if group.options>0 then labels[#labels+1]="|cffeac06d高装等备选 "..group.options.."|r" end
    if E.Locked(src,A.state) then labels[#labels+1]="|cffeac06d已有进度|r" end
    if need then labels[#labels+1]="|cffeac06d"..need.."|r" end
    local estimate
    if not group.blocked then
        local prefix=group.unknown==#group.items and "粗估" or "预计"
        estimate=group.gain>0 and ("|cff83dcba%s %.1f 分/小时|r"):format(prefix,group.hourly) or "仅有备选"
        estimate=estimate.." · 约 "..math.floor(group.minutes+.5).." 分钟 · "..group.size.." 人"
        if group.keyHint then labels[#labels+1]=group.keyHint end
    end
    row.info:SetText((estimate and estimate.."\n" or "")..table.concat(labels," · "))
    -- The caption starts below the track button, so it can use the whole row.
    row.info:SetWidth(w);row.info:SetPoint("TOPLEFT",0,-y)
    y=y+row.info:GetStringHeight()+10*k
    row.header:SetSize(available,y)
    if (f.offset or 0)>=#group.items and open then f.offset=0 end
    for i,item in ipairs(row.items) do
        local value=open and group.items[(f.offset or 0)+i] or nil
        item:SetShown(value~=nil)
        if value then
            item:SetPoint("TOPLEFT",8*k,-y)
            paintItem(item,value,w-8*k,k)
            y=y+item:GetHeight()
        else item.offer=nil end
    end
    row.more:SetShown(open and #group.items>3)
    if open and #group.items>3 then
        row.more.text:SetText(("换一页   %d / %d"):format(math.floor(f.offset/3)+1,math.ceil(#group.items/3)))
        row.more:SetSize(118*k,24*k);row.more:SetPoint("TOPRIGHT",0,-y)
        y=y+32*k
    end
    row:SetSize(w,y)
end

local function section(parent)
    local f=CreateFrame("Frame",nil,parent)
    f.rule=f:CreateTexture(nil,"BACKGROUND");f.rule:SetHeight(1);f.rule:SetColorTexture(unpack(c.line))
    f.rule:SetPoint("TOPLEFT");f.rule:SetPoint("TOPRIGHT")
    f.title=UI:Text(f,"guideLabel",c.gold)
    f.index=UI:Text(f,"guideNote",c.muted)
    f.note=UI:Text(f,"guideNote",c.muted)
    local function turn(delta)
        f.page=(f.page-1+delta)%f.pages+1
        UI:LayoutTracker()
    end
    f.prev=UI:ListButton(f,"<",24,function() turn(-1) end,"guideBody")
    f.next=UI:ListButton(f,">",24,function() turn(1) end,"guideBody")
    UI:StyleButton(f.prev,"ghost");UI:StyleButton(f.next,"ghost")
    f.rows={}
    for i=1,pageSize do f.rows[i]=createRow(f) end
    return f
end

local function layout(f,list,title,width,k,gap)
    local count=list and #list or 0
    f.pages=math.max(1,math.ceil(count/pageSize))
    if f.key~=E.key then f.key,f.page,f.open,f.offset=E.key,1,nil,0 end
    f.page=math.min(f.page or 1,f.pages)
    f.title:SetText(title..(count>0 and " · "..count or ""))
    f.title:SetPoint("LEFT",f,"TOPLEFT",0,-19*k)
    f.index:SetText(f.page.." / "..f.pages)
    f.index:SetPoint("RIGHT",f,"TOPRIGHT",-32*k,-19*k)
    f.prev:SetSize(26*k,26*k);f.next:SetSize(26*k,26*k)
    f.prev:SetPoint("RIGHT",f.index,"LEFT",-4*k,0)
    f.next:SetPoint("RIGHT",f,"TOPRIGHT",0,-19*k)
    f.prev:SetShown(f.pages>1);f.next:SetShown(f.pages>1);f.index:SetShown(f.pages>1)
    local y=38*k
    f.note:SetShown(count==0)
    if count==0 then
        f.note:SetText(E.unavailable and "当前客户端暂无匹配的装备数据" or not list and "正在比较已穿装备与掉落…" or E.rows.pending>0 and "部分掉落属性待确认" or "已收录掉落中暂无明确提升")
        f.note:SetWidth(width);f.note:SetPoint("TOPLEFT",0,-y)
        y=y+f.note:GetStringHeight()+gap
    end
    for i,row in ipairs(f.rows) do
        local value=list and list[(f.page-1)*pageSize+i]
        row:SetShown(value~=nil)
        if value then
            row:SetPoint("TOPLEFT",0,-y)
            paint(row,value,width,k,f)
            y=y+row:GetHeight()
        else row.group,row.offer=nil,nil end
    end
    f:SetSize(width,y)
    return y
end

function UI:ShowSetQuests()
    self.Browser:ClearSearch()
    self.Browser.selection[12]="t05"
    self.details:Show()
    self:SelectTab(12)
end

local function setLine(parent)
    local f=CreateFrame("Frame",nil,parent)
    f.title=UI:Text(f,"guideLabel",c.gold)
    f.body=UI:Text(f,"guideBody",c.white)
    f.hint=UI:Text(f,"guideNote",c.muted)
    f.body:SetNonSpaceWrap(true)
    f.hint:SetNonSpaceWrap(true)
    f.open=UI:ListButton(f,"详情",52,function()
        UI:ShowSetQuests()
    end,"guideLabel")
    f.start=UI:ListButton(f,"指引",52,function()
        if InCombatLockdown() or A.refreshAt or not UI.tracker.showGear or not A.plan or A.plan.setOffer~=f.offer then return end
        local ok,why=A.Attunements.Start("t05")
        if not ok then A:Message(why) end
    end,"guideLabel")
    UI:StyleButton(f.open,"ghost")
    UI:StyleButton(f.start,"secondary")
    return f
end

local function layoutSet(f,offer,width,k,gap)
    f:SetShown(offer~=nil)
    if not offer then return 0 end
    f.offer=offer
    f.title:SetPoint("TOPLEFT",0,-6*k)
    f.title:SetWidth(width-96*k)
    f.title:SetText(offer.title)
    f.open:SetSize(42*k,27*k);f.open:SetPoint("TOPRIGHT",-46*k,0)
    f.start:SetSize(46*k,27*k);f.start:SetPoint("TOPRIGHT")
    local y=math.max(27*k,6*k+f.title:GetStringHeight())+5*k
    f.body:SetPoint("TOPLEFT",0,-y);f.body:SetWidth(width);f.body:SetText(offer.body)
    y=y+f.body:GetStringHeight()+5*k
    f.hint:SetPoint("TOPLEFT",0,-y);f.hint:SetWidth(width);f.hint:SetText(offer.summary or offer.hint)
    y=y+f.hint:GetStringHeight()+gap
    f:SetSize(width,y)
    return y
end

function UI:LayoutGearGuide(T,bottom,width,k,gap)
    if not T.showGear then
        if T.loot then T.loot:Hide() end
        return bottom
    end
    if not T.loot then
        T.loot=CreateFrame("Frame",nil,T.currentChild)
        T.loot.set=setLine(T.loot)
        T.loot.party=section(T.loot);T.loot.raid=section(T.loot)
    end
    local f=T.loot
    f:Show()
    f:SetPoint("TOPLEFT",0,-bottom)
    f.set:SetPoint("TOPLEFT")
    local h=layoutSet(f.set,A.plan and A.plan.setOffer,width,k,gap)
    local offer=A.plan and A.plan.setOffer
    local runs=A.char.dungeonRuns
    if f.snapshot~=E.rows or f.offer~=offer then
        f.snapshot,f.offer=E.rows,offer
        f.groups=E.rows and E.Groups(E.rows,offer)
    elseif f.groups and (f.revision~=A.state.revision or f.runs~=runs or f.stats~=A.settings.runStats) then
        E.Rank(f.groups,A.state)
    end
    f.revision,f.runs,f.stats=A.state.revision,runs,A.settings.runStats
    f.party:SetPoint("TOPLEFT",0,-h)
    h=h+layout(f.party,f.groups and f.groups.party,"地下城",width,k,gap)
    f.raid:SetPoint("TOPLEFT",0,-h)
    h=h+layout(f.raid,f.groups and f.groups.raid,"团队副本",width,k,gap)
    f:SetSize(width,h)
    return bottom+h
end
