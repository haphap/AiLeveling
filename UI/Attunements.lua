local _, A = ...
local B=A.UI.Browser
local G=A.Attunements

function B:AccessRows()
    local rows={}
    for _,g in ipairs(A.AttunementCatalog) do
        if G.Find(g.id,A.state.faction) then
            local progress=G.Progress(g,A.state,A.Data)
            rows[#rows+1]={key=g.id,title=g.title,guide=g,progress=progress,icon="chain",
                sub=g.place..(g.closed and " · 尚未开放" or progress.hint and " · "..progress.status or ""),
                searchText=g.place.." "..g.kind,dimmed=progress.done}
        end
    end
    table.sort(rows,function(a,b)
        if a.guide.closed~=b.guide.closed then return not a.guide.closed end
        if a.progress.done~=b.progress.done then return not a.progress.done end
        if a.guide.raid~=b.guide.raid then return a.guide.raid==true end
        if a.guide.place~=b.guide.place then return a.guide.place<b.guide.place end
        return a.key<b.key
    end)
    local set=A.SetQuests and A.SetQuests.Guide(A.state)
    if set then
        local p=G.Progress(set,A.state,A.Data)
        table.insert(rows,1,{key=set.id,title=set.title,guide=set,progress=p,icon="gear",
            sub=p.done and "已完成" or p.section,searchText="套装升级 "..set.place,dimmed=p.done})
    end
    for _,entry in ipairs(A.DungeonAccessNotes) do
        rows[#rows+1]={key=entry.id,title=entry.place,accessNote=entry,sub=entry.kind,icon="entry",searchText=entry.note}
    end
    return rows
end

local UI=A.UI
local colors=UI.colors

local function createAccess(browser)
    local panel=CreateFrame("Frame",nil,browser.infoChild)
    panel:SetPoint("TOPLEFT")
    panel.place=UI:Text(browser.questHeader,"guideLabel",colors.gold)
    panel.accessType=UI:StatusPill(browser.questHeader,"detailTransparency")
    panel.accessType:SetTint(colors.gold)
    panel.accessType.label=UI:Text(panel.accessType,"guideNote",colors.gold)
    panel.accessType.label:SetPoint("CENTER")
    panel.crest=browser.hero:CreateTexture(nil,"ARTWORK")
    panel.crest:SetTexture("Interface\\AddOns\\AiLeveling\\Media\\access-crest.tga")
    panel.crest:SetAlpha(.6)
    panel.progress=UI:Text(panel,"guideBody")
    panel.remaining=UI:Text(panel,"guideLabel",colors.muted)
    panel.track=panel:CreateTexture(nil,"BACKGROUND")
    panel.track:SetColorTexture(1,1,1,.1)
    panel.fill=panel:CreateTexture(nil,"ARTWORK")
    panel.fill:SetColorTexture(unpack(colors.gold))
    panel.fill:SetPoint("LEFT",panel.track,"LEFT")
    local focus=CreateFrame("Frame",nil,panel)
    panel.focus=focus
    focus.surface,focus.rail=UI:FocusSurface(focus)
    focus.step=UI:Text(focus,"guideLabel",colors.gold)
    focus.title=UI:Text(focus,"questHeading")
    focus.hint=UI:Text(focus,"guideBody",UI.hudMaterial.body)
    UI:BodyLeading(focus.hint)
    panel.future=UI:Text(panel,"guideName")
    panel.rule=UI:Text(panel,"guideLabel",colors.muted)
    panel.history=UI:ListButton(panel,"",1,function()
        browser.accessHistory=browser.accessHistory~=browser.selected.key and browser.selected.key or nil
        browser:Detail()
    end,"guideBody")
    panel.check=panel.history:CreateTexture(nil,"ARTWORK")
    panel.check:SetTexture(UI.IconTexture("done"))
    panel.check:SetPoint("LEFT")
    panel.divider=panel:CreateTexture(nil,"ARTWORK")
    panel.divider:SetColorTexture(unpack(colors.line))
    panel.history.text:ClearAllPoints()
    panel.history.text:SetTextColor(unpack(colors.muted))
    panel.expand=UI:Text(panel.history,"guideLabel",colors.muted)
    panel.expand:SetPoint("RIGHT")
    panel.note=UI:Text(panel,"guideLabel",colors.muted)
    UI:BodyLeading(panel.note)
    panel.rows={}
    return panel
end

local function accessRow(panel,index)
    if panel.rows[index] then return panel.rows[index] end
    local row=UI:ListButton(panel,"",1,function(b)
        if b.quest then UI:QuestClick(b.quest) end
    end,"guideAction")
    row.number=UI:StatusPill(row,"detailTransparency",.10)
    row.index=UI:Text(row.number,"guideLabel")
    row.index:SetPoint("CENTER")
    row.stem=row:CreateTexture(nil,"BACKGROUND")
    row.stem:SetColorTexture(1,1,1,.13)
    row.status=UI:Text(row,"guideLabel")
    row.status:SetJustifyH("RIGHT")
    row.more=row:CreateTexture(nil,"ARTWORK")
    row.more:SetTexture("Interface\\AddOns\\AiLeveling\\Media\\hud-chevron-right.tga")
    row.more:SetVertexColor(unpack(colors.muted))
    row.more:SetPoint("RIGHT")
    panel.rows[index]=row
    return row
end

local function layoutRows(panel,p,history,top,used,scale)
    local width=panel:GetWidth()
    local gap,diameter=10*scale,24*scale
    local previous
    for i,step in ipairs(p.rows) do
        if (not not step.done)==history and step~=panel.current then
            used=used+1
            local row=accessRow(panel,used)
            local tint=history and colors.green or step.future and colors.muted or colors.blue
            row.quest=step.id
            row:EnableMouse(step.id~=nil)
            row.index:SetText(i)
            row.index:SetTextColor(unpack(tint))
            row.number:SetSize(diameter,diameter)
            row.number:SetTint(tint)
            row.number:SetPoint("LEFT")
            row.status:SetWidth(width*.29)
            row.status:SetTextColor(unpack(tint))
            row.more:SetShown(step.id~=nil)
            row.more:SetSize(12*scale,12*scale)
            local iconWidth=step.id and 20*scale or 0
            row.status:SetPoint("RIGHT",-iconWidth,0)
            row.status:SetText(step.future and "" or step.status)
            local reserve=math.min(row.status:GetWidth(),row.status:GetStringWidth())+iconWidth+gap
            row.text:ClearAllPoints();row.text:SetPoint("LEFT",diameter+gap,0)
            row.text:SetTextColor(unpack(history and colors.muted or colors.white))
            row.text:SetWidth(math.max(1,width-diameter-gap-reserve))
            row.text:SetText(step.title)
            local height=math.max(43*scale,math.max(row.text:GetStringHeight(),row.status:GetStringHeight())+gap)
            row:SetPoint("TOPLEFT",0,-top);row:SetSize(width,height)
            row.stem:SetShown(previous~=nil)
            if previous then
                row.stem:SetPoint("BOTTOM",row.number,"TOP",0,2*scale)
                row.stem:SetSize(1,(previous+height)/2-diameter-4*scale)
            end
            row:Show()
            previous=height
            top=top+height
        end
    end
    return top,used
end

local function layoutFocus(browser,panel,g,p,top,scale)
    local f,nextStep=panel.focus,panel.current
    local active=A.state.attunement==g.id
    f:SetShown(nextStep~=nil or active or p.hint~=nil)
    if not f:IsShown() then return top end
    local step=nextStep and nextStep.step
    local place=step and step.place
    local number
    for i,row in ipairs(p.rows) do if row==nextStep then number=i end end
    local context=p.section and (p.section.." · "..p.status) or place or p.status
    f.step:SetText(number and ("第 "..number.." 步  ·  "..context) or p.status)
    f.title:SetText(step and (step.heading or "取得任务物品") or nextStep and nextStep.title or g.title)
    local hint=p.hint or p.tip or step and (step.instruction or step.text)
    local gap,pad=8*scale,18*scale
    local width=panel:GetWidth()
    local inner=width-2*pad
    local enabled=active or (A.ready and A.indexReady and A.state.completionKnown and not p.done and not g.closed and (not g.set or A.state.level>=58))
    browser:Action(1,active and (g.set and "结束套装指引" or "结束开门指引") or "指引下一步",function()
        local ok,why
        if active then ok,why=A.Selection:Automatic() else ok,why=G.Start(g.id) end
        if not ok then A:Message(why) end
        browser:Refresh(12)
    end,enabled==true)
    if nextStep and nextStep.id then
        browser:Action(2,"查看任务详情",function() UI:QuestClick(nextStep.id) end)
    end
    local stacked=inner<420*scale
    local textWidth=inner-(stacked and 0 or 146*scale)
    f:SetPoint("TOPLEFT",0,-top)
    f.step:SetPoint("TOPLEFT",pad,-pad);f.step:SetWidth(textWidth)
    f.title:SetPoint("TOPLEFT",f.step,"BOTTOMLEFT",0,-gap);f.title:SetWidth(textWidth)
    local content=f.step:GetStringHeight()+gap+f.title:GetStringHeight()
    f.hint:SetShown(hint~=nil)
    if hint then
        f.hint:SetPoint("TOPLEFT",f.title,"BOTTOMLEFT",0,-gap)
        UI:FlowText(f.hint,hint,textWidth)
        content=content+gap+f.hint:GetStringHeight()
    end
    local actionHeight=0
    for i=1,2 do
        local b=browser.buttons[i]
        if b:IsShown() then
            b:SetParent(f);b:ClearAllPoints()
            local w=math.min(inner,124*scale)
            b.text:SetWidth(0)
            b.text:SetWidth(math.min(w-12*scale,math.ceil(b.text:GetStringWidth())+2))
            b:SetSize(w,math.max(34*scale,b.text:GetStringHeight()+gap))
            if i==2 then actionHeight=actionHeight+gap end
            actionHeight=actionHeight+b:GetHeight()
        end
    end
    local height=2*pad+(stacked and content+2*gap+actionHeight or math.max(content,actionHeight))
    local y=stacked and pad+content+2*gap or (height-actionHeight)/2
    for i=1,2 do
        local b=browser.buttons[i]
        if b:IsShown() then
            if stacked then b:SetPoint("TOPLEFT",pad,-y) else b:SetPoint("TOPRIGHT",-pad,-y) end
            y=y+b:GetHeight()+gap
        end
    end
    f:SetSize(width,height)
    f.rail:SetWidth(3*scale)
    return top+height+22*scale
end

function B:AccessDetail(e)
    local g,p=e.guide,e.progress
    if not self.access then self.access=createAccess(self) end
    local panel=self.access
    self.detail:Hide()
    local scale,width=UI:FontScale(),self.info:GetWidth()
    local gap=8*scale
    panel:Show();panel:SetWidth(width)
    panel.place:SetPoint("TOPLEFT",0,-gap)
    local room=width-UI.detailClose:GetWidth()-gap
    panel.accessType.label:SetText(g.kind)
    panel.accessType:SetSize(math.ceil(panel.accessType.label:GetStringWidth())+14*scale,21*scale)
    panel.accessType:SetPoint("LEFT",panel.place,"RIGHT",gap,0)
    panel.accessType:Show()
    panel.place:SetWidth(0);panel.place:SetText(g.place);panel.place:Show()
    panel.place:SetWidth(math.max(1,math.min(room-gap-panel.accessType:GetWidth(),math.ceil(panel.place:GetStringWidth())+2)))
    local first=math.max(panel.accessType:GetHeight(),panel.place:GetStringHeight())
    self.title:SetPoint("TOPLEFT",0,-first-2*gap)
    self.title:SetWidth(room)
    local header=first+self.title:GetStringHeight()+3*gap
    self.questHeader:SetHeight(header)
    self.info:SetHeight(self.frame:GetHeight()-header-gap)
    self:PaintDungeonHeader(g.instance,width,header+72*scale)
    panel.crest:SetPoint("TOPRIGHT",-42*scale,0)
    panel.crest:SetSize(216*scale,81*scale)
    panel.crest:SetShown(width>math.max(self.title:GetStringWidth(),panel.place:GetWidth()+gap+panel.accessType:GetWidth())+290*scale)
    panel.progress:SetPoint("TOPLEFT")
    panel.progress:SetText("已完成  "..p.count.." / "..p.total.." 步")
    panel.remaining:SetText(g.closed and "当前阶段尚未开放" or
        (p.done or p.hint or not A.state.completionKnown) and p.status or "还剩 "..(p.total-p.count).." 步")
    local split=panel.progress:GetStringWidth()+panel.remaining:GetStringWidth()+gap>width
    local top=panel.progress:GetStringHeight()
    panel.remaining:SetPoint("TOPRIGHT",0,split and -top-gap or 0)
    top=(split and top+gap+panel.remaining:GetStringHeight() or math.max(top,panel.remaining:GetStringHeight()))+gap
    panel.track:SetPoint("TOPLEFT",0,-top);panel.track:SetSize(width,4*scale)
    panel.fill:SetSize(math.max(1,width*p.count/p.total),4*scale);panel.fill:SetShown(p.count>0)
    panel.current=not g.closed and A.state.completionKnown and not p.hint and p.next or nil
    top=layoutFocus(self,panel,g,p,top+24*scale,scale)
    local used=0
    local pending=p.total-p.count-(panel.current and 1 or 0)
    panel.future:SetShown(pending>0)
    panel.rule:Hide()
    if pending>0 then
        panel.future:SetText(panel.current and "后续步骤" or "任务步骤")
        panel.future:SetPoint("TOPLEFT",0,-top)
        local sequential=panel.current~=nil
        for _,row in ipairs(p.rows) do
            if not row.done and row~=panel.current and not row.future then sequential=false end
        end
        local parallel=false
        for _,group in ipairs(g.steps) do
            if type(group)=="table" and group.parallel then parallel=true;break end
        end
        panel.rule:SetText(parallel and "同组任务可一起做" or "完成前一步后解锁")
        panel.rule:SetPoint("TOPRIGHT",0,-top)
        panel.rule:SetShown(sequential and width>panel.future:GetStringWidth()+panel.rule:GetStringWidth()+gap)
        top,used=layoutRows(panel,p,false,top+panel.future:GetStringHeight()+gap,used,scale)
    end
    panel.history:SetShown(p.count>0)
    panel.divider:SetShown(p.count>0 and used>0)
    if p.count>0 then
        panel.check:SetSize(14*scale,14*scale)
        panel.history.text:SetPoint("LEFT",22*scale,0)
        panel.divider:SetPoint("TOPLEFT",0,-top-gap)
        panel.divider:SetSize(width,1)
        if used>0 then top=top+gap end
        local expanded=self.accessHistory==g.id
        panel.history.text:SetText((expanded and "已完成的 " or "查看已完成的 ")..p.count.." 步")
        panel.expand:SetText(expanded and "收起" or "展开")
        panel.history:SetPoint("TOPLEFT",0,-top-gap)
        panel.history:SetSize(width,36*scale)
        top=top+44*scale
        if expanded then top,used=layoutRows(panel,p,true,top,used,scale) end
    end
    for i=used+1,#panel.rows do panel.rows[i]:Hide() end
    panel.note:SetPoint("TOPLEFT",0,-top-2*gap)
    UI:FlowText(panel.note,g.note,width)
    local height=top+panel.note:GetStringHeight()+4*gap
    panel:SetHeight(height);self.infoChild:SetHeight(height)
end
