local _, A = ...
local B=A.UI.Browser
local G=A.Attunements

function B:AccessRows()
    local rows={}
    for _,g in ipairs(A.AttunementCatalog) do
        if G.Find(g.id,A.state.faction) then
            local progress=G.Progress(g,A.state,A.Data)
            rows[#rows+1]={key=g.id,title=g.title,guide=g,progress=progress,icon="chain",
                sub=g.place.." · "..(g.closed and "尚未开放" or progress.status),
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
    for _,entry in ipairs(A.DungeonAccessNotes) do
        rows[#rows+1]={key=entry.id,title=entry.place,accessNote=entry,sub=entry.kind,icon="entry",searchText=entry.note}
    end
    return rows
end

function B:AccessDetail(e)
    local g,p=e.guide,e.progress
    local active=A.state.attunement==g.id
    self:Action(1,active and "结束开门指引" or "指引下一步",function()
        local ok,why
        if active then ok,why=A.Selection:Automatic() else ok,why=G.Start(g.id) end
        if not ok then A:Message(why) end
        self:Refresh(12)
    end,active or A.ready and A.indexReady and A.state.completionKnown and not p.done and not g.closed)
    if p.next and p.next.id then
        self:Action(2,"查看任务详情",function() A.UI:QuestClick(p.next.id) end)
    end
    local showHistory=self.accessHistory==g.id
    if p.count>0 then
        self:Action(3,showHistory and "收起已完成" or ("已完成 · "..p.count),function()
            self.accessHistory=not showHistory and g.id or nil
            self:Detail()
        end)
    end
    self:LayoutPageHeading(true)
    self:PaintDungeonHeader(g.instance,self.info:GetWidth(),self.questHeader:GetHeight()+60)
    local scale=A.UI:FontScale()
    local gap=A.UI.metrics.gap*scale
    if not self.accessBar then
        self.accessSteps={}
        self.accessBar=CreateFrame("Frame",nil,self.infoChild)
        local fill=self.accessBar:CreateTexture(nil,"ARTWORK")
        fill:SetPoint("LEFT");fill:SetColorTexture(unpack(A.UI.colors.gold))
        self.accessBar.fill=fill
        local track=self.accessBar:CreateTexture(nil,"BACKGROUND")
        track:SetAllPoints();track:SetColorTexture(1,1,1,0.1)
        self.accessCaption=A.UI:Text(self.infoChild,"guideLabel",A.UI.colors.muted)
    end
    self.accessCaption:SetPoint("TOPLEFT")
    self.accessCaption:SetWidth(self.info:GetWidth())
    self.accessCaption:SetText(g.place.."  ·  "..g.kind.."  ·  "..(g.closed and "当前阶段尚未开放" or p.status).."     "..p.count.." / "..p.total)
    self.accessCaption:Show()
    local top=self.accessCaption:GetStringHeight()+gap
    self.accessBar:SetPoint("TOPLEFT",0,-top);self.accessBar:SetSize(self.info:GetWidth(),4*scale)
    self.accessBar.fill:SetSize(math.max(1,self.info:GetWidth()*p.count/p.total),self.accessBar:GetHeight())
    self.accessBar.fill:SetShown(p.count>0);self.accessBar:Show()
    local lines={g.note}
    if p.hint then lines[#lines+1]=p.hint end
    local width=self.info:GetWidth()
    top=top+self.accessBar:GetHeight()+2*gap
    self.detail:SetParent(self.infoChild);self.detail:ClearAllPoints();self.detail:SetPoint("TOPLEFT",0,-top)
    A.UI:FlowText(self.detail,table.concat(lines,"\n\n"),width)
    top=top+self.detail:GetStringHeight()+2*gap

    local statusWidth=64*scale
    local visible=0
    for i,row in ipairs(p.rows) do
        if showHistory or not row.done then
            visible=visible+1
            local line=self.accessSteps[visible]
            if not line then
                line={title=A.UI:Text(self.infoChild,"body"),status=A.UI:Text(self.infoChild,"guideLabel")}
                line.status:SetJustifyH("RIGHT")
                self.accessSteps[visible]=line
            end
            local tint=row.done and A.UI.colors.muted or row==p.next and A.UI.colors.gold or A.UI.colors.blue
            local title=row.id and ("|Hquest:"..row.id..":0|h"..row.title.."|h") or row.title
            line.title:SetTextColor(unpack(tint));line.title:SetPoint("TOPLEFT",0,-top)
            local current=row==p.next and not p.hint and not g.closed and A.state.completionKnown
            line.title:SetWidth(width-statusWidth-gap)
            line.title:SetText(("%02d   %s%s"):format(i,current and "下一步 · " or "",title))
            line.status:SetTextColor(unpack(row==p.next and tint or A.UI.colors.muted))
            line.status:SetPoint("TOPRIGHT",0,-top);line.status:SetWidth(statusWidth);line.status:SetText(current and p.status or row.status)
            line.title:Show();line.status:Show()
            top=top+math.max(A.UI.metrics.hit*scale,line.title:GetStringHeight(),line.status:GetStringHeight())+1.5*gap
        end
    end
    self.infoChild:SetHeight(top+gap)
end
