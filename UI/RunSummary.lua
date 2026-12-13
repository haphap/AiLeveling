local _,A=...
local UI,R=A.UI,A.DungeonRuns
local c=UI.colors
local fields={"进入时间","小队副本","在本时长","首领","死亡","经验","金币净变化"}
local widths={.19,.24,.13,.08,.08,.11,.17}

function UI:ShowRuns()
    self.details:Show()
    self:SelectTab(6)
    self.scroll:SetVerticalScroll(0)
end

local function balance(net)
    if not net then return "—" end
    local n=math.abs(net)
    local amount=n>=10000 and ("%.2f 金"):format(n/10000) or n>=100 and ("%.2f 银"):format(n/100) or n.." 铜"
    return (net>0 and "+" or net<0 and "−" or "")..amount
end

local function paint(row,r)
    row[1]:SetText(r==R.active and "进行中" or date("%m/%d  %H:%M",r.start))
    row[1]:SetTextColor(unpack(r==R.active and c.green or c.muted))
    row[2]:SetText(r.name)
    row[3]:SetText(R.Duration(r.seconds))
    row[4]:SetText(r.bosses)
    row[5]:SetText(r.deaths)
    row[6]:SetText(r.xp>0 and r.xp or "—")
    row[7]:SetText(balance(r.net))
    row[7]:SetTextColor(unpack(r.net and r.net<0 and c.red or c.gold))
end

local function create(panel)
    local f=CreateFrame("Frame",nil,panel)
    f:SetPoint("TOPLEFT")
    f.title=UI:Text(f,"questHeading",c.gold)
    f.title:SetPoint("TOPLEFT",12,-8)
    f.note=UI:Text(f,"guideLabel",c.muted)
    f.toggle=UI:ListButton(f,"",96,function()
        f.expanded=not f.expanded
        UI:ShowDiagnostics()
    end,"guideLabel")
    UI:StyleButton(f.toggle,"secondary")
    f.toggle:SetPoint("TOPRIGHT",-12,-5)
    f.totals=CreateFrame("Frame",nil,f)
    UI:CardSurface(f.totals,c.surface,c.cardBorder,"detailTransparency")
    f.metrics={}
    for i=1,3 do
        f.metrics[i]=UI:Text(f.totals,"guideAction",c.white)
        f.metrics[i]:SetMaxLines(1)
    end
    f.rows={}
    return f
end

function UI:RefreshRunValues()
    local f=self.runSummary
    if not f or not f:IsShown() then return end
    local count,seconds,bosses=R:Summary()
    f.metrics[1]:SetText(R:Recent())
    f.metrics[2]:SetText("在本合计  "..R.Duration(seconds))
    f.metrics[3]:SetText("击败首领  "..bosses)
    if count>0 and R.active and f.rows[1] then paint(f.rows[1],R.active) end
end

function UI:LayoutRuns(panel,width,k)
    local count,_,_,sample=R:Summary()
    local blocked=A.Instances.entryError
    if count==0 and not blocked and not A.settings.runStats then
        if self.runSummary then self.runSummary:Hide() end
        return 0
    end
    local f=self.runSummary or create(panel)
    self.runSummary=f
    f:Show()
    f.title:SetText(count>0 and "刷本统计 · 最近 "..count.." 趟" or "刷本统计")
    f.toggle:SetSize(110*k,26*k)
    f.toggle:SetShown(count>5)
    f.toggle.text:SetText(f.expanded and "收起" or "查看全部 "..count.." 趟")
    local y=44*k
    f.totals:SetPoint("TOPLEFT",0,-y)
    f.totals:SetSize(width,42*k)
    for i,t in ipairs(f.metrics) do
        t:SetPoint("LEFT",(i-1)*width/3+12,0)
        t:SetWidth(width/3-18)
    end
    y=y+54*k
    f.note:SetPoint("TOPLEFT",12,-y)
    f.note:SetWidth(width-24)
    f.note:SetTextColor(unpack(blocked and c.gold or c.muted))
    f.note:SetText(blocked or sample or (count>0 and "只计在本时间，离本不代表通关。" or "进入小队副本后自动开始记录。"))
    y=y+f.note:GetStringHeight()+10*k
    local shown=f.expanded and count or math.min(5,count)
    for i=0,shown do
        local row=f.rows[i]
        if not row then
            row=CreateFrame("Frame",nil,f)
            f.rows[i]=row
            for j,label in ipairs(fields) do
                local t=self:Text(row,i==0 and "guideLabel" or "guideBody",i==0 and c.muted or c.white)
                if j>=3 then t:SetJustifyH("RIGHT") end
                t:SetText(label)
                row[j]=t
            end
            row.line=row:CreateTexture(nil,"BACKGROUND")
            row.line:SetColorTexture(unpack(c.line))
            row.line:SetHeight(1)
            row.line:SetPoint("BOTTOMLEFT",12,0);row.line:SetPoint("BOTTOMRIGHT",-12,0)
        end
        row:SetShown(count>0)
        if i>0 then paint(row,A.char.dungeonRuns[i]) end
        local x,h=12,0
        for j,ratio in ipairs(widths) do
            local w=(width-24)*ratio
            row[j]:SetWidth(w-6)
            row[j]:SetPoint("LEFT",x,0)
            x=x+w
            h=math.max(h,row[j]:GetStringHeight()+14*k)
        end
        row:SetPoint("TOPLEFT",0,-y);row:SetSize(width,h)
        if count>0 then y=y+h end
    end
    for i=shown+1,#f.rows do f.rows[i]:Hide() end
    f:SetSize(width,y)
    self:RefreshRunValues()
    return y+18*k
end
