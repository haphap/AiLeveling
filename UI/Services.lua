local _,A=...
A.UI.Services={kind="bind",index=1}
local U=A.UI.Services
U.bodyOffset=196

local function location(row)
    local p=row.position
    if not p then return "" end
    local map=C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(p.map)
    local place=string.format("%s · %.1f, %.1f",map and map.name or ("地图 #"..p.map),p.x*100,p.y*100)
    return place..(row.distance and string.format("    ·    距离约 %.0f 码",row.distance) or "")
end
local labels={bind="旅店／设置炉石",train="训练师位置",learn="当前训练项目",unlockFlight="开通飞行点"}
function U:Create(parent)
    self.frame=CreateFrame("Frame",nil,parent);self.frame:SetPoint("TOPLEFT",18,-94);self.frame:SetSize(570,72)
    self.tabs={}
    for i,kind in ipairs({"bind","train","learn","unlockFlight"}) do
        local tab=A.UI:ListButton(self.frame,labels[kind],138,function()
            self.kind=kind;self.index=1;self.message=nil;A.UI.scroll:SetVerticalScroll(0);A.UI:SelectTab(7)
        end)
        tab:SetPoint("TOPLEFT",(i-1)*144,0);self.tabs[kind]=tab
    end
    local focus=CreateFrame("Frame",nil,self.frame)
    focus:SetPoint("TOPLEFT",0,-42)
    focus:SetPoint("TOPRIGHT",0,-42)
    focus:SetHeight(98)
    A.UI:FocusSurface(focus)
    self.kindText=A.UI:Text(focus,"guideLabel",A.UI.colors.gold)
    self.kindText:SetPoint("TOPLEFT",18,-11)
    self.name=A.UI:Text(focus,"questHeading")
    self.name:SetPoint("LEFT",18,0)
    self.place=A.UI:Text(focus,"guideLabel",A.UI.colors.muted)
    self.place:SetPoint("BOTTOMLEFT",18,11)
    for _,field in ipairs({self.name,self.place}) do field:SetMaxLines(1);field:SetWordWrap(false) end
    self.previous=A.UI:Button(self.frame,"上一项",84,function() self:Move(-1) end);self.previous:SetPoint("TOPLEFT",0,-152)
    self.label=A.UI:Text(self.frame,"caption");self.label:SetPoint("LEFT",self.previous,"RIGHT",A.UI.metrics.gap,0);self.label:SetJustifyH("CENTER")
    self.next=A.UI:Button(self.frame,"下一项",84,function() self:Move(1) end);self.next:SetPoint("TOPLEFT",166,-152)
    self.label:SetPoint("RIGHT",self.next,"LEFT",-A.UI.metrics.gap,0)
    self.choose=A.UI:Button(focus,"安排此服务",196,function()
        local ok,why=A.Services:Pick(self.preview,self.revision)
        self.message=ok and "已安排服务。" or why;A.UI:SelectTab(7)
    end);self.choose:SetPoint("RIGHT",-16,0);self.choose:SetHeight(36)
    self.cancel=A.UI:Button(self.frame,"取消服务，继续原任务",200,function() A.Services:Cancel();A.UI:SelectTab(7) end)
    self.cancel:SetPoint("TOPRIGHT",0,-152);self.frame:Hide()
end
function U:Move(delta)
    local count=#(self.rows or {});if count>0 then self.index=(self.index-1+delta)%count+1 end
    self.message=nil;A.UI.scroll:SetVerticalScroll(0);A.UI:SelectTab(7)
end
function U:Refresh()
    self.rows=A.Services:Choices(self.kind);self.index=math.max(1,math.min(self.index,#self.rows))
    self.preview,self.revision=self.rows[self.index],A.state.revision
    for kind,tab in pairs(self.tabs) do A.UI:MarkChoice(tab,kind==self.kind) end
    self.label:SetText(string.format("%d / %d",#self.rows>0 and self.index or 0,#self.rows))
    self.previous:SetEnabled(#self.rows>1);self.next:SetEnabled(#self.rows>1)
    local ok,why=A.Services:CanPick(self.preview,self.revision);self.choose:SetEnabled(ok==true);self.blocked=not ok and why or nil
    self.choose.text:SetText(self.kind=="learn" and "安排学习此项后继续" or "安排此服务")
    A.UI:StyleButton(self.choose,"primary",ok==true)
    local active=A.ready==true and (A.char.serviceStop~=nil or A.Services.CurrentAutomatic()~=nil)
    self.cancel:SetEnabled(active);self.cancel:SetShown(active)
    local row=self.preview
    self.kindText:SetText(labels[self.kind])
    local width=math.max(100,self.frame:GetWidth()-248)
    self.name:SetWidth(width);self.place:SetWidth(width)
    self.name:SetText(row and row.title or (self.kind=="learn" and "尚未选择训练项目" or "附近暂无此类服务点"))
    self.place:SetText(row and location(row) or "可切换上方服务类型")
end
function U:Lines()
    local s,row=A.state,self.preview
    local lines={"当前炉石绑定："..(s.bindName or "尚未读取")}
    if A.char.serviceStop then lines[#lines+1]="已安排："..A.char.serviceStop.title.." · "..labels[A.char.serviceStop.kind] end
    local automatic=A.Services.CurrentAutomatic()
    if automatic then lines[#lines+1]="当前建议："..automatic.title.." · 设置炉石" end
    local plan=A.plan
    if plan and plan.revision==s.revision and not A.refreshAt and not (A.jobs and A.jobs.plan) and plan.serviceDeferred then lines[#lines+1]=plan.serviceDeferred end
    if self.message or A.Services.message then lines[#lines+1]=self.message or A.Services.message end
    if self.blocked then lines[#lines+1]=self.blocked end
    if not row then
        if self.kind=="learn" then lines[#lines+1]="与训练师交谈，选择要学习的项目。" end
        return lines
    end
    if row.description then lines[#lines+1]=row.description end
    if row.trainingText then lines[#lines+1]=row.trainingText end
    if row.resumeTitle then lines[#lines+1]="服务后继续："..row.resumeTitle end
    if row.bindingHub and row.bindingHub.deliveryCount>0 then
        lines[#lines+1]="有 "..row.bindingHub.deliveryCount.." 个已接任务完成后可在附近交付。"
        if row.bindingHub.acceptCount>0 then lines[#lines+1]="附近还有 "..row.bindingHub.acceptCount.." 个可接任务。" end
        lines[#lines+1]="经过这里时再设置炉石。"
    end
    if row.offer then
        local offer=row.offer
        lines[#lines+1]=offer.name..(offer.sub and (" · "..offer.sub) or "").." · "..({available="可学习",unavailable="条件未满足",used="已学会"})[offer.status]
        if offer.level and offer.level>0 then lines[#lines+1]="要求等级："..offer.level end
        for _,req in ipairs(offer.requirements or {}) do
            local status=req.met==true and "已满足" or req.met==false and "未满足" or "待确认"
            lines[#lines+1]="需要："..req.name..(req.rank and (" "..req.rank) or "").." · "..status
        end
        if offer.requirementsPending then lines[#lines+1]="在训练窗口查看学习条件。" end
        if offer.ambiguous then lines[#lines+1]="在训练窗口选择具体项目。" end
        lines[#lines+1]="学习所选技能后继续任务。"
    elseif self.kind=="unlockFlight" then lines[#lines+1]="与飞行管理员交谈，开通此飞行点。"
    elseif self.kind=="train" then lines[#lines+1]="与训练师交谈，选择要学习的项目。"
    else lines[#lines+1]="与旅店老板交谈，设置炉石。" end
    return lines
end
