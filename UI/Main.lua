local _, A = ...
A.UI = {fonts={},daylightFonts={},shells={}}
local UI = A.UI
local backgroundAlpha=0.40 -- 60% transparent controls/hover
local panelAlpha=0.80 -- 20% transparent obsidian panels
UI.colors={
    bg={11/255,12/255,15/255,panelAlpha},
    sidebar={16/255,18/255,22/255}, surface={22/255,24/255,30/255,0.92},
    elevated={30/255,33/255,41/255,0.96}, quiet={96/255,103/255,117/255},
    rare={88/255,180/255,1}, rareFill={88/255,180/255,1,0.12}, routeFill={1,1,1,0.05},
    panel={0,0,0,0}, button={22/255,24/255,30/255,backgroundAlpha}, buttonBorder={1,1,1,0.14},
    primary={0.93,0.76,0.41,1}, primaryHover={0.98,0.84,0.52,1}, primaryBorder={1,0.91,0.68,0.55}, ink={20/255,16/255,6/255},
    hover={30/255,33/255,41/255,backgroundAlpha}, selected={30/255,33/255,41/255,backgroundAlpha},
    rowHover={30/255,33/255,41/255,backgroundAlpha}, ghostHover={0.95,0.56,0.56,0.12},
    hud={11/255,12/255,15/255,panelAlpha},
    navigation={11/255,12/255,15/255,panelAlpha},
    focusFill={.92,.66,.29,.105}, card={1,1,1,0.05}, cardBorder={1,1,1,0.08},
    cardActive={0.24,0.52,0.63,0.16}, cardActiveBorder={0.38,0.66,0.79,0.26},
    inputBorder={1,1,1,0.08},
    pillActive={0.49,0.77,0.98,0.16}, pillReady={0.43,0.91,0.66,0.16}, pillGold={0.95,0.79,0.42,0.16},
    white={236/255,238/255,242/255}, muted={156/255,163/255,176/255},
    quest={242/255,201/255,76/255}, gold={0.95,0.79,0.42}, green={0.43,0.91,0.66}, blue={0.49,0.77,0.98}, purple={0.81,0.65,1},
    focus={0.27,0.78,0.90}, red={0.95,0.58,0.58},
    line={1,1,1,0.06}, border={1,1,1,0.12},
    gearText={0.765,0.793,0.868},
}
UI.hudMaterial={
    canvas={17/255,18/255,22/255}, card={27/255,29/255,35/255,1},
    raised={32/255,35/255,43/255,1}, arrow={30/255,33/255,40/255,1}, rim={1,1,1,0.12},
    primary={243/255,244/255,246/255}, body={198/255,203/255,212/255}, note={139/255,145/255,158/255},
    dungeonTitle={234/255,236/255,239/255}, dungeonGoal={155/255,161/255,174/255},
    emptyCount={123/255,130/255,144/255}, completeText={126/255,134/255,148/255}, done={0.49,0.67,0.54},
    focus={234/255,185/255,73/255}, gold={245/255,211/255,120/255,1}, bronze={194/255,146/255,46/255,1},
    active={121/255,184/255,1}, activeFill={88/255,166/255,1},
    camp={234/255,185/255,73/255,0.09}, gear={74/255,222/255,128/255,0.09},
    gearText={91/255,229/255,132/255}, itemHint={148/255,155/255,168/255},
    hostile={252/255,165/255,165/255}, hostileFill={239/255,68/255,68/255},
    friendly={253/255,224/255,71/255},
}
local colors=UI.colors
colors.place=colors.blue
UI.daylight=DaylightUI and DaylightUI.API and DaylightUI.API.major==1 and DaylightUI.API
colors.accent=colors.gold
colors.accept=colors.gold;colors.objective=colors.white;colors.turnin=colors.green
colors.collect=colors.purple
UI.hex={}
for name,color in pairs(colors) do
    UI.hex[name]=string.format("%02x%02x%02x",math.floor(color[1]*255+0.5),math.floor(color[2]*255+0.5),math.floor(color[3]*255+0.5))
end
function UI.QuestName(text,dimmed)
    return "|cff"..(dimmed and UI.hex.muted or UI.hex.quest)..text.."|r"
end

function UI.StarterTone(item)
    if not item then return end
    if item.held then return "green" end
    if item.cue and item.cue.lootEncounter then
        return item.cue.lootPending and "gold" or "blue"
    end
end

function UI.DungeonQuestColor(level,dimmed)
    if dimmed then return unpack(colors.muted) end
    local c=type(level)=="number" and level>0 and GetQuestDifficultyColor and GetQuestDifficultyColor(level)
    if c then return c.r,c.g,c.b end
    return unpack(colors.quest)
end

UI.fontSizes={caption=12,body=14,task=15,heading=18,brand=18,title=20}
local guideSizes={questHeading=19,dungeonHeading=22,dungeonQuest=14,guideMetric=21,guideStat=18,guideName=15,hudHeading=14,guideAction=14,guideBody=13,guideLabel=12,guideNote=11}
local detailRoles={title="guideName",heading="guideName",task="guideAction",body="guideBody",caption="guideLabel"}
local function inDetails(frame)
    if not UI.details then return false end
    while frame and frame~=UI.details do frame=frame:GetParent() end
    return frame~=nil
end
local daylightRoles={caption="small",body="body",task="body",heading="head",brand="title",title="title"}
UI.metrics={tight=4,gap=8,padding=12,section=16,indent=24,icon=16,smallIcon=12,
    cardY=10,iconGap=6,headerIcon=22,bottom=18,guidePadding=14,guideIndent=25,navigationWidth=314,detailInset=184,button=28,hit=24,radius=8,controlRadius=6}
local metrics=UI.metrics
local media="Interface\\AddOns\\AiLeveling\\Media\\"
local function playerClassColor()
    local class=A.state and A.state.class
    if not class and UnitClass then local _,playerClass=UnitClass("player");class=playerClass end
    return RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
end

function UI:ClassColor()
    local color=playerClassColor()
    if color then return color.r,color.g,color.b end
    return 1,1,1
end

-- The tracker can be created before the first player snapshot is available.
local barPainters={}
local barSource,barBase,barLight,barDark
function UI:RefreshBarColors()
    local color=playerClassColor()
    if barBase and barSource==color then return end
    barSource=color
    if color then
        barBase={color.r,color.g,color.b,1}
        barLight={0,0,0,1}
        barDark={0,0,0,1}
        for i=1,3 do
            barLight[i]=barBase[i]*0.82+0.18
            barDark[i]=barBase[i]*0.82
        end
    else
        barBase,barLight,barDark=self.hudMaterial.focus,self.hudMaterial.gold,self.hudMaterial.bronze
    end
    for _,paint in ipairs(barPainters) do paint(barBase,barLight,barDark) end
end

function UI:BindBarColor(paint)
    if not barBase then self:RefreshBarColors() end
    barPainters[#barPainters+1]=paint
    paint(barBase,barLight,barDark)
end

function UI:Accent()
    if self.daylight then return self.daylight.Accent() end
    return self:ClassColor()
end

function UI:FontScale()
    return (A.settings.fontScale or 1)*(self.daylight and self.daylight.GetSetting("general","fontScale") or 1)
end

-- Keep Chinese closing punctuation with the previous character. Measure in the
-- actual skin font and reflow only when the text, font or available width changes.
local glyphPattern="[%z\1-\127\194-\244][\128-\191]*"
local opening,closing={},{}
for c in ("「《（【“"):gmatch(glyphPattern) do opening[c]=true end
for c in ("」》，。；：！？、）】”…."):gmatch(glyphPattern) do closing[c]=true end
local function wrapParagraph(raw,width,measure)
    -- Let the client render inline color codes, icons and clickable links intact.
    if raw:find("|",1,true) then return raw end
    measure:SetText(raw)
    if measure:GetStringWidth()<=width then return raw end
    local comma=raw:find("，",1,true)
    if comma then
        local split=comma+#"，"-1
        local left,right=raw:sub(1,split),raw:sub(split+1)
        measure:SetText(left);local fits=measure:GetStringWidth()<=width
        measure:SetText(right)
        if fits and right~="" and measure:GetStringWidth()<=width then return left.."\n"..right end
    end
    local words,lines={},{}
    local prefix,line="",""
    local ascii=false
    for c in raw:gmatch(glyphPattern) do
        if opening[c] then
            prefix=prefix..c
        elseif #words>0 and (closing[c] or ascii and c:match("^[%w#]$")) and prefix=="" then
            words[#words]=words[#words]..c
        else
            words[#words+1]=prefix..c;prefix=""
        end
        ascii=c:match("^[%w#]$")~=nil
    end
    if prefix~="" then words[#words+1]=prefix end
    for _,word in ipairs(words) do
        measure:SetText(line..word)
        if line~="" and word~=" " and measure:GetStringWidth()>width then
            lines[#lines+1]=line:gsub("%s+$","")
            line=""
        end
        if line~="" or word~=" " then line=line..word end
    end
    lines[#lines+1]=line:gsub("%s+$","")
    return table.concat(lines,"\n")
end

function UI:FlowText(label,raw,width,compact)
    local measure=self.textMeasure
    local face,size,flags=label:GetFont()
    local cache=label.flowWrap
    if not cache or cache.raw~=raw or cache.compact~=compact or cache.width~=width or cache.face~=face or cache.size~=size or cache.flags~=flags then
        measure:SetFont(face,size,flags)
        local paragraphs={}
        for line in (raw.."\n"):gmatch("(.-)\n") do
            -- A single colored paragraph can use the same Chinese line breaks as plain text.
            local tint,plain=line:match("^(|c%x%x%x%x%x%x%x%x)([^|]*)|r$")
            local wrapped=wrapParagraph(plain or line,width,measure)
            paragraphs[#paragraphs+1]=tint and tint..wrapped.."|r" or wrapped
        end
        local result=table.concat(paragraphs,"\n")
        if compact then
            label:SetText(result);measure:SetText("国\n国")
            if label:GetStringHeight()>measure:GetStringHeight()+0.01 then result=compact end
        end
        cache={raw=raw,compact=compact,width=width,face=face,size=size,flags=flags,text=result}
        label.flowWrap=cache
    end
    if label:GetText()~=cache.text then label:SetText(cache.text) end
end

function UI:BodyLeading(label,multiplier)
    local measure=self.textMeasure
    local face,size,flags=label:GetFont()
    measure:SetFont(face,size,flags)
    measure:SetText("国")
    label:SetSpacing(math.max(0,math.floor(size*(multiplier or 1.4)+0.5)-measure:GetStringHeight()))
end

function UI:WindowScale()
    local factor=1
    if GetPhysicalScreenSize then
        local _,height=GetPhysicalScreenSize()
        if height and height>0 then
            factor=math.max(0.85,math.min(1,0.85+0.15*(height-1080)/360))
        end
    end
    return (A.settings.scale or 1)*factor
end

local function nativeFace(text)
    if GetLocale and GetLocale()=="zhCN" and inDetails(text) then
        local registry=LibStub and LibStub("LibSharedMedia-3.0",true)
        return registry and (registry:Fetch("font","PingFang SC",true) or registry:Fetch("font","Microsoft YaHei",true)) or "Fonts\\ARHei.ttf"
    end
    return STANDARD_TEXT_FONT
end

-- Sample Daylight's active face again after a skin change, even at the same size.
local function skinSample(ui,role)
    local sample=ui.daylightFonts[role]
    if not sample then
        sample=ui.daylight.Text(ui.details or ui.frame or UIParent,role);sample:Hide()
        ui.daylightFonts[role]=sample
    end
    return sample
end

function UI:StyleFont(entry)
    local api=self.daylight
    local face,size,flags
    if api then
        local sample=skinSample(self,entry.daylightRole)
        face,size,flags=sample:GetFont()
        entry.text:SetShadowOffset(sample:GetShadowOffset())
        entry.text:SetShadowColor(sample:GetShadowColor())
    else
        face,size,flags=nativeFace(entry.text),entry.size,entry.flags or ""
    end
    if entry.guide then
        size=entry.size*(api and api.GetSetting("general","fontScale") or 1)
        flags=""
        if entry.text.SetSpacing then entry.text:SetSpacing(0) end
        entry.text:SetShadowOffset(1,-1)
        entry.text:SetShadowColor(0,0,0,0.6)
    elseif entry.flags=="OUTLINE" then
        size=math.max(size,(entry.size+2)*(api and api.GetSetting("general","fontScale") or 1))
        flags=entry.flags or ""
        entry.text:SetShadowOffset(1,-1)
        entry.text:SetShadowColor(0,0,0,1)
    end
    if entry.heading then
        -- Add a subpixel stroke in the glyph colour while retaining the localized skin face.
        entry.text:SetShadowOffset(0.65,0)
        if entry.text.GetTextColor then
            local r,g,b=entry.text:GetTextColor()
            entry.text:SetShadowColor(r or 1,g or 1,b or 1,0.72)
        end
    end
    local applied=entry.text:SetFont(face,size*(A.settings.fontScale or 1),flags or "")
    if not applied and entry.text:GetFont()~=face then entry.text:SetFont(STANDARD_TEXT_FONT,size*(A.settings.fontScale or 1),flags or "") end
end

local function daylightRole(size)
    return daylightRoles[size] or (type(size)=="number" and size<=12 and "small" or "body")
end

function UI:RegisterFont(text,size,role,flags)
    local skinRole=daylightRole(size)
    local guide=guideSizes[size] or (inDetails(text) and guideSizes[detailRoles[size]])
    local heading=size=="dungeonHeading" or size=="dungeonQuest" or size=="hudHeading"
    size=guide or self.fontSizes[size] or size
    self.fonts[#self.fonts+1]={text=text,size=size,role=role,flags=flags,daylightRole=skinRole,guide=guide,heading=heading}
    text.fontEntry=self.fonts[#self.fonts]
    self:StyleFont(text.fontEntry)
end

local objectiveIcons={item="collect",monster="objective",talkto="talk",object="interact",spell="spell",
    areaTrigger="location",areaTriggerEnter="location",reputation="reputation"}
local travelIcons={walk="location",move="location",approach="location",manual="location",zeppelin="boat",flight="flight",
    boat="boat",tram="tram",lift="location",passage="entry",teleport="entry",hearth="hearth",hearthCast="hearth",portal="entry",dungeonEnter="entry",dungeonLeave="entry",dungeonRun="entry"}

function UI.ObjectiveIcon(goal)
    if not goal then return end
    if goal.areaTriggerId and goal.areaTriggerId>0 then return "location" end
    local kind=goal.type or goal.objectiveType
    if A.ObjectiveAction then kind=A.ObjectiveAction(goal) end
    return objectiveIcons[kind] or objectiveIcons[goal.targetKind]
end

function UI.QuestIcon(kind,step,goals)
    if kind=="accept" and step and step.position and step.position.offerTrigger then return "target" end
    if kind=="turnin" and step and step.kind=="turnin" then
        local quest=(A.state.quests or {})[step.questId]
        return quest and quest.ready and "turnin" or "pending"
    end
    if kind=="accept" or kind=="turnin" then return kind end
    if kind~="objective" then return travelIcons[kind] or step and travelIcons[step.mode] or "compass" end
    if step and step.kind=="objective" then
        if step.position and step.position.useItem then return "interact" end
        local quest=(A.state.quests or {})[step.questId]
        local selected=quest and (quest.objectives or {})[step.objectiveIndex]
        if not (selected and (selected.finished or selected.done)) then
            local icon=step.areaTriggerId and step.areaTriggerId>0 and "location" or UI.ObjectiveIcon(selected) or UI.ObjectiveIcon(step) or UI.ObjectiveIcon(step.position)
            if icon then return icon end
        end
    end
    for _,goal in ipairs(goals or {}) do
        if not (goal.finished or goal.done) then return UI.ObjectiveIcon(goal) or "target" end
    end
    return "target"
end

function UI.IconTexture(name)
    return media..name..".tga"
end

local panelSlots={compass=0,entry=1,class=2,location=3,profession=4,mount=5,
    chain=6,talk=7,settings=8,xp=9,collect=10,bearing=11}
function UI.PanelIcon(texture,name,color)
    local slot=panelSlots[name]
    if slot then
        texture:SetTexture(media.."panel-icons.tga")
        texture:SetTexCoord(slot/16,(slot+1)/16,0,1)
    else
        texture:SetTexture(UI.IconTexture(name));texture:SetTexCoord(0,1,0,1)
    end
    texture:SetVertexColor(unpack(color))
end

function UI:Icon(name,size)
    size=math.floor((size or metrics.icon)*self:FontScale()+0.5)
    return "|T"..UI.IconTexture(name)..":"..size..":"..size..":0:0|t"
end

local corners={{"TOPLEFT",0,1,0,1},{"TOPRIGHT",1,0,0,1},
    {"BOTTOMLEFT",0,1,1,0},{"BOTTOMRIGHT",1,0,1,0}}
local whiteTexture="Interface\\Buttons\\WHITE8X8"

local function cornerTexture(frame,radius,corner,file,layer,level)
    local t=frame:CreateTexture(nil,layer,nil,level)
    t:SetPoint(corner[1]);t:SetSize(radius,radius)
    t:SetTexture(media..file);t:SetTexCoord(unpack(corner,2))
    return t
end

local function roundedFill(frame,radius,layer,level)
    layer,level=layer or "BACKGROUND",level or -7
    local surface={}
    for _,corner in ipairs(corners) do
        local t=cornerTexture(frame,radius,corner,"corner.tga",layer,level)
        surface[#surface+1]=t
        surface[corner[1]]=t
    end
    local function texture()
        local t=frame:CreateTexture(nil,layer,nil,level)
        t:SetTexture(whiteTexture)
        surface[#surface+1]=t
        return t
    end
    local center=texture();center:SetPoint("TOPLEFT",radius,0);center:SetPoint("BOTTOMRIGHT",-radius,0)
    local left=texture();left:SetPoint("TOPLEFT",0,-radius);left:SetPoint("BOTTOMRIGHT",frame,"BOTTOMLEFT",radius,radius)
    local right=texture();right:SetPoint("TOPLEFT",frame,"TOPRIGHT",-radius,-radius);right:SetPoint("BOTTOMRIGHT",0,radius)
    return surface
end

local function tintFill(surface,...)
    for _,t in ipairs(surface) do t:SetVertexColor(...) end
end

function UI:RoundedHighlight(frame,alpha)
    tintFill(roundedFill(frame,metrics.controlRadius,"HIGHLIGHT",0),1,1,1,alpha)
end

function UI:CheckButton(parent)
    local b=CreateFrame("CheckButton",nil,parent,"UICheckButtonTemplate")
    -- Keep the template's text, check mark and native toggle behavior.
    for _,get in ipairs({"GetNormalTexture","GetPushedTexture","GetHighlightTexture"}) do
        local texture=b[get] and b[get](b)
        if texture then texture:SetAlpha(0) end
    end
    local box=CreateFrame("Frame",nil,b)
    box:SetSize(16,16);box:SetPoint("CENTER");box:EnableMouse(false)
    box:SetFrameLevel(b:GetFrameLevel())
    self:CardSurface(box,colors.button,colors.inputBorder)
    self:RoundedHighlight(b,0.12)
    return b
end

function UI:Rounded(frame,radius,border)
    frame.surface=roundedFill(frame,radius)
    if self.daylight then
        frame.SetBackdropColor=function(self,...) tintFill(self.surface,...) end
        return
    end
    local material=frame:CreateTexture(nil,"BACKGROUND",nil,-6)
    material:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock")
    material:SetHorizTile(true);material:SetVertTile(true)
    material:SetPoint("TOPLEFT",radius/2,-radius/2);material:SetPoint("BOTTOMRIGHT",-radius/2,radius/2)
    frame.material=material
    local trim={}
    if border then
        local function edge()
            local t=frame:CreateTexture(nil,"BACKGROUND",nil,-5)
            t:SetTexture("Interface\\Buttons\\WHITE8X8");trim[#trim+1]=t;return t
        end
        for _,corner in ipairs({{"TOPLEFT",0,1,0,1},{"TOPRIGHT",1,0,0,1},
            {"BOTTOMLEFT",0,1,1,0},{"BOTTOMRIGHT",1,0,1,0}}) do
            local t=edge();t:SetSize(radius,radius);t:SetPoint(corner[1])
            t:SetTexture(media.."rim.tga");t:SetTexCoord(unpack(corner,2))
        end
        for _,side in ipairs({{"TOPLEFT","TOPRIGHT",radius,0,-radius,0},
            {"BOTTOMLEFT","BOTTOMRIGHT",radius,0,-radius,0}}) do
            local t=edge();t:SetPoint(side[1],side[3],side[4]);t:SetPoint(side[2],side[5],side[6]);t:SetHeight(2)
            t:SetTexture("Interface\\FrameGeneral\\UIFrameSimpleMetal");t:SetTexCoord(0,1,4/256,9/256)
        end
        for _,side in ipairs({{"TOPLEFT","BOTTOMLEFT"},{"TOPRIGHT","BOTTOMRIGHT"}}) do
            local t=edge();t:SetPoint(side[1],0,-radius);t:SetPoint(side[2],0,radius);t:SetWidth(2)
            t:SetTexture("Interface\\FrameGeneral\\UIFrameSimpleMetalVertical");t:SetTexCoord(4/128,9/128,0,1)
        end
    end
    frame.SetBackdropColor=function(self,...)
        tintFill(self.surface,...)
        local _,_,_,alpha=...
        material:SetVertexColor(0.72,0.70,0.66,(alpha or 1)*0.12)
        if border then
            for _,t in ipairs(trim) do t:SetVertexColor(border[1],border[2],border[3],(alpha or 1)*border[4]) end
        end
    end
end

local backgroundTints={charcoal={0.035,0.035,0.035},navy={0.035,0.075,0.14},brown={0.12,0.075,0.045}}
local function background(key)
    local settings=A.settings or {}
    local percent=settings[key] or A.defaults[key]
    return backgroundTints[settings.backgroundStyle],(100-percent)/100
end

function UI:Hairline(frame,borderColor,radius)
    radius=radius or metrics.controlRadius
    local handle={edges={}}
    local function edge()
        local t=frame:CreateTexture(nil,"BORDER",nil,-3)
        t:SetTexture(whiteTexture)
        handle.edges[#handle.edges+1]=t
        return t
    end
    local top,bottom,left,right=edge(),edge(),edge(),edge()
    top:SetPoint("TOPLEFT",radius,0);top:SetPoint("TOPRIGHT",-radius,0);top:SetHeight(1)
    bottom:SetPoint("BOTTOMLEFT",radius,0);bottom:SetPoint("BOTTOMRIGHT",-radius,0);bottom:SetHeight(1)
    local function sides(topInset,bottomInset)
        left:ClearAllPoints();left:SetPoint("TOPLEFT",0,-topInset);left:SetPoint("BOTTOMLEFT",0,bottomInset);left:SetWidth(1)
        right:ClearAllPoints();right:SetPoint("TOPRIGHT",0,-topInset);right:SetPoint("BOTTOMRIGHT",0,bottomInset);right:SetWidth(1)
    end
    sides(radius,radius)
    for _,corner in ipairs(corners) do
        local t=cornerTexture(frame,radius,corner,"rim.tga","BORDER",-3)
        handle[corner[1]]=t
        handle.edges[#handle.edges+1]=t
    end
    function handle:SetColor(r,g,b,a)
        for i,t in ipairs(self.edges) do
            t:SetVertexColor(r,g,b,(self.topOnly and i~=1) and 0 or (a or 1))
        end
    end
    function handle:SetShown(shown)
        for _,t in ipairs(self.edges) do t:SetShown(shown) end
    end
    function handle:Join(atTop,joined)
        local part=atTop and "TOP" or "BOTTOM"
        self[part.."LEFT"]:SetShown(not joined)
        self[part.."RIGHT"]:SetShown(not joined)
        self.edges[atTop and 1 or 2]:SetShown(not joined)
        self[part.."Joined"]=joined
        sides(self.TOPJoined and 0 or radius,self.BOTTOMJoined and 0 or radius)
    end
    handle:SetColor(unpack(borderColor or colors.border))
    return handle
end

local function slicedTexture(frame,file,margin,inset,level,offsetY)
    local t=frame:CreateTexture(nil,"BACKGROUND",nil,level)
    t:SetTexture(media..file)
    if t.SetTextureSliceMargins then t:SetTextureSliceMargins(margin,margin,margin,margin) end
    offsetY=offsetY or 0
    t:SetPoint("TOPLEFT",-inset,inset+offsetY);t:SetPoint("BOTTOMRIGHT",inset,-inset+offsetY)
    return t
end

local function topLight(frame,radius)
    local t=frame:CreateTexture(nil,"OVERLAY",nil,-1)
    t:SetPoint("TOPLEFT",radius,0);t:SetPoint("TOPRIGHT",-radius,0);t:SetHeight(1)
    t:SetColorTexture(1,1,1,1)
    return t
end

function UI:FadeMark(t,color,upper,lower)
    upper,lower=upper or 1,lower or 0.18
    if t.fadeColor==color and t.fadeUpper==upper and t.fadeLower==lower then return end
    t.fadeColor,t.fadeUpper,t.fadeLower=color,upper,lower
    local r,g,b=unpack(color)
    if t.SetGradient and CreateColor then
        t:SetTexture(whiteTexture)
        t:SetGradient("VERTICAL",CreateColor(r,g,b,lower),CreateColor(r,g,b,upper))
    else t:SetColorTexture(r,g,b,upper) end
end

function UI:HUDWindow(frame,key,toast)
    local fill=self:PanelBackground(frame,self.hudMaterial.canvas,key)
    local color=toast and self.hudMaterial.focus or {1,1,1}
    local rim=self:Hairline(frame,nil,metrics.radius)
    local light=topLight(frame,metrics.radius)
    self:BindBackground(rim,color,key,function(_,_,_,_,alpha)
        local opacity=math.min(1,alpha/0.4)
        rim:SetColor(color[1],color[2],color[3],(toast and 0.35 or 0.10)*opacity)
        light:SetVertexColor(1,1,1,0.12*opacity)
    end)
    function fill:Join(atTop,joined)
        local part=atTop and "TOP" or "BOTTOM"
        local path=joined and whiteTexture or media.."corner.tga"
        self[part.."LEFT"]:SetTexture(path)
        self[part.."RIGHT"]:SetTexture(path)
        rim:Join(atTop,joined)
        if atTop then light:SetShown(not joined) end
    end
    return fill
end

function UI:HUDGradient(texture,direction,first,last)
    if texture.SetGradient and CreateColor then
        texture:SetTexture(whiteTexture)
        texture:SetGradient(direction,CreateColor(first[1],first[2],first[3],first[4] or 1),
            CreateColor(last[1],last[2],last[3],last[4] or 1))
    else
        texture:SetColorTexture(first[1],first[2],first[3],first[4] or 1)
    end
end

function UI:HUDFocus(frame)
    frame:SetFrameLevel(math.max(0,frame:GetParent():GetFrameLevel()-1))
    local material=self.hudMaterial
    local surface=self:CardSurface(frame,material.card,colors.cardBorder,"trackerTransparency",5)
    local wash=frame:CreateTexture(nil,"BACKGROUND",nil,-4)
    surface.wash=wash
    wash:SetPoint("TOPLEFT",3,-1);wash:SetPoint("BOTTOMRIGHT",-3,1)
    self:BindBarColor(function(base)
        self:HUDGradient(wash,"HORIZONTAL",{base[1],base[2],base[3],0.10},{base[1],base[2],base[3],0})
    end)
    self:BindBackground(wash,material.card,"trackerTransparency",function(t,_,_,_,alpha)
        t:SetAlpha(math.min(1,alpha/0.4))
    end)
    return surface
end

function UI:StatusPill(parent,transparencyKey,opacity)
    local pill=CreateFrame("Frame",nil,parent)
    pill:SetFrameLevel(parent:GetFrameLevel())
    pill:EnableMouse(false)
    pill.fillTexture=slicedTexture(pill,"pill.tga",7,0,-7)
    function pill:SetTint(color)
        self.tint=color
        self.fillTexture:SetVertexColor(color[1],color[2],color[3],self.tintAlpha)
    end
    self:BindBackground(pill,colors.card,transparencyKey,function(target,_,_,_,alpha)
        target.tintAlpha=(opacity or 0.14)*math.min(1,alpha/0.4)
        target:SetTint(target.tint or colors.muted)
    end)
    return pill
end

-- A separately positioned background stays below the parent's artwork and labels.
function UI:RoundedRegion(parent,radius)
    local region=CreateFrame("Frame",nil,parent)
    region:SetFrameLevel(parent:GetFrameLevel())
    region:EnableMouse(false)
    region.fill=roundedFill(region,radius or metrics.controlRadius)
    region.SetBackdropColor=function(self,...) tintFill(self.fill,...) end
    return region
end

function UI:CardSurface(frame,fillColor,borderColor,transparencyKey,radius)
    fillColor=fillColor or colors.card
    borderColor=borderColor or colors.cardBorder
    local fill=roundedFill(frame,radius or metrics.controlRadius)
    tintFill(fill,unpack(fillColor))
    local card={fill=fill,fillColor=fillColor,borderColor=borderColor}
    if borderColor==colors.cardBorder then
        card.light=topLight(frame,radius or metrics.controlRadius)
        card.light:SetVertexColor(unpack(borderColor))
    else
        card.rim=self:Hairline(frame,borderColor,radius)
        card.rim.topOnly=borderColor==colors.inputBorder
        card.rim:SetColor(unpack(borderColor))
    end
    function card:SetFill(...) tintFill(self.fill,...) end
    function card:SetBorder(...)
        if self.light then self.light:SetVertexColor(...) else self.rim:SetColor(...) end
    end
    function card:SetShown(shown)
        for _,t in ipairs(self.fill) do t:SetShown(shown) end
        if self.light then self.light:SetShown(shown and not self.TOPJoined);return end
        self.rim:SetShown(shown)
        if shown and self.TOPJoined then self.rim:Join(true,true) end
        if shown and self.BOTTOMJoined then self.rim:Join(false,true) end
    end
    function card:SetJoined(atTop,joined)
        local part=atTop and "TOP" or "BOTTOM"
        if self[part.."Joined"]==joined then return end
        self[part.."Joined"]=joined
        local path=joined and whiteTexture or media.."corner.tga"
        self.fill[part.."LEFT"]:SetTexture(path)
        self.fill[part.."RIGHT"]:SetTexture(path)
        if self.wash then
            self.wash:ClearAllPoints()
            self.wash:SetPoint("TOPLEFT",3,self.TOPJoined and 0 or -1)
            self.wash:SetPoint("BOTTOMRIGHT",-3,self.BOTTOMJoined and 0 or 1)
        end
        if self.rim then self.rim:Join(atTop,joined)
        elseif atTop then self.light:SetShown(not joined) end
    end
    if transparencyKey then
        self:BindBackground(card,fillColor,transparencyKey,function(target,_,_,_,alpha)
            local ratio=math.min(1,alpha/0.4)
            local fc,bc=target.fillColor,target.borderColor
            target:SetFill(fc[1],fc[2],fc[3],(fc[4] or 1)*ratio)
            target:SetBorder(bc[1],bc[2],bc[3],(bc[4] or 1)*ratio)
        end)
    end
    return card
end

function UI:BindBackground(frame,base,key,setColor)
    setColor=setColor or frame.SetBackdropColor
    local function paint()
        local tint,alpha=background(key)
        local rgb=tint or base
        setColor(frame,rgb[1],rgb[2],rgb[3],alpha)
    end
    self.shells[#self.shells+1]={key=key,refresh=paint}
    paint()
end

function UI:PanelBackground(frame,base,key)
    local fill=roundedFill(frame,metrics.radius)
    self:BindBackground(fill,base,key,tintFill)
    return fill
end

function UI:Panel(name, parent, width, height,background,key)
    local f = CreateFrame("Frame", name, parent or UIParent, "BackdropTemplate")
    f:SetSize(width, height)
    if self.daylight then self:PanelBackground(f,background or colors.bg,key or "detailTransparency")
    else
        self:Rounded(f,metrics.radius,colors.border)
        local base=background or colors.bg
        if key then self:BindBackground(f,base,key) else f:SetBackdropColor(unpack(base)) end
    end
    return f
end

function UI:Text(parent, size, color, flags)
    local text = self.daylight and self.daylight.Text(parent,daylightRole(size)) or parent:CreateFontString(nil, "OVERLAY")
    self:RegisterFont(text,size,color=="accent" and "accent" or nil,flags)
    if color=="accent" then text:SetTextColor(self:Accent()) else text:SetTextColor(unpack(color or colors.white)) end
    self.fonts[#self.fonts].color=color~="accent" and (color or colors.white) or nil
    text:SetJustifyH("LEFT")
    text:SetJustifyV("TOP")
    return text
end

function UI:SetMapPinNumber(pin,value,mapWidth,current,quantity)
    local field=quantity and "countBadge" or "badge"
    local badge=pin[field]
    if not value then
        if badge then badge:Hide() end
        return
    end
    if not badge then
        badge=CreateFrame("Frame",nil,pin);pin[field]=badge
        badge:EnableMouse(false)
        local disc=badge:CreateTexture(nil,"BACKGROUND")
        disc:SetTexture(media.."map-markers.tga");disc:SetTexCoord(0,.5,0,1);disc:SetAllPoints()
        disc:SetVertexColor(.055,.075,.12)
        badge.rim=badge:CreateTexture(nil,"BORDER")
        badge.rim:SetTexture(media.."map-markers.tga");badge.rim:SetTexCoord(.5,1,0,1);badge.rim:SetAllPoints()
        badge.number=badge:CreateFontString(nil,"OVERLAY");badge.number:SetPoint("CENTER")
        badge.number:SetTextColor(1,1,1)
        if not quantity then pin.number=badge.number end
    end
    local scale=self:FontScale()
    local size=quantity and math.max(11,math.floor(12*scale+.5)) or math.max(13,math.floor(15*scale+.5))
    local face=self.daylight and skinSample(self,"body"):GetFont() or nativeFace(badge.number)
    if badge.fontSize~=size or badge.fontFace~=face then
        badge.number:SetFont(face,size,"OUTLINE")
        badge.fontSize,badge.fontFace=size,face
    end
    badge.number:SetText(quantity and "×"..value or tostring(value))
    local h=size+(quantity and 3 or 5)
    local w=math.max(h,math.ceil(badge.number:GetStringWidth())+(quantity and 5 or 8))
    local dx,dy=pin:GetWidth()/2-2*scale,pin:GetHeight()/2-2*scale
    -- Turn the badge inward at the edge without moving the quest pin.
    if quantity then
        dx,dy=0,-(pin:GetHeight()+h)/2+2*scale
    elseif mapWidth then
        dx,dy=math.max(dx,w/2),math.max(dy,h/2)
        if pin.x+dx+w/2>mapWidth then dx=-dx end
        if pin.y-dy-h/2<0 then dy=-dy end
    end
    badge:ClearAllPoints();badge:SetPoint("CENTER",pin,"CENTER",dx,dy);badge:SetSize(w,h)
    if current then badge.rim:SetVertexColor(1,.78,.32) else badge.rim:SetVertexColor(.64,.72,.84) end
    badge:Show()
end

-- Keep the native label, focus ring and input handlers above a single local fill.
local function daylightControlFill(frame)
    frame:DisableDrawLayer("BACKGROUND")
    return roundedFill(frame,metrics.controlRadius,"BORDER",-8)
end

function UI:Input(parent,opts,color)
    color=color or colors.button
    if self.daylight then
        local input=self.daylight.Input(parent,opts)
        tintFill(daylightControlFill(input),unpack(color))
        return input
    end
    local input=CreateFrame("EditBox",nil,parent,"BackdropTemplate")
    local card=self:CardSurface(input,color,colors.inputBorder)
    input.SetBackdropColor=function(_,...) card:SetFill(...) end
    input.inputCard=card
    input:HookScript("OnEditFocusGained",function() card.rim.topOnly=false;card:SetBorder(colors.gold[1],colors.gold[2],colors.gold[3],0.55) end)
    input:HookScript("OnEditFocusLost",function() card.rim.topOnly=true;card:SetBorder(unpack(colors.inputBorder)) end)
    local inset=opts.search and 10 or 6
    input:SetTextInsets(inset,inset,0,0)
    if opts.numeric then input:SetNumeric(true) end
    return input
end

function UI:Button(parent, label, width, callback, fontSize)
    if inDetails(parent) then
        local button=self:ListButton(parent,label,width,callback,fontSize or "guideLabel")
        self:StyleButton(button,"secondary")
        return button
    end
    if self.daylight then
        local b=self.daylight.Button(parent,label,metrics.button)
        b:SetWidth(width);b:SetScript("OnClick",callback)
        self:RegisterFont(b.text,fontSize or "caption")
        local fill=daylightControlFill(b)
        b.SetBackdropColor=function(_,...) tintFill(fill,...) end
        b:SetBackdropColor(unpack(colors.button))
        b:HookScript("OnEnter",function()
            local base=b.baseColor or colors.button
            b:SetBackdropColor(unpack(base==colors.primary and colors.primaryHover or base[4]==0 and colors.rowHover or colors.hover))
        end)
        b:HookScript("OnLeave",function() b:SetBackdropColor(unpack(b.baseColor or colors.button)) end)
        return b
    end
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(width,metrics.button)
    self:Rounded(b,metrics.controlRadius,colors.border)
    b:SetBackdropColor(unpack(colors.button))
    b.text = self:Text(b, fontSize or "caption")
    b.text:SetPoint("CENTER")
    b.text:SetText(label)
    b:SetScript("OnClick", callback)
    b:SetScript("OnEnter", function()
        b:SetBackdropColor(unpack(b.baseColor==colors.primary and colors.primaryHover or b.baseColor==colors.panel and colors.rowHover or colors.hover))
    end)
    b:SetScript("OnLeave", function()
        b:SetBackdropColor(unpack(b.baseColor or colors.button))
    end)
    return b
end

-- Flat list, sidebar and link controls share the same hover and selection surface.
function UI:ListButton(parent,label,width,callback,role,radius)
    local b=CreateFrame("Button",nil,parent)
    b:SetSize(width,metrics.button)
    local fill=roundedFill(b,radius or metrics.controlRadius)
    b.SetBackdropColor=function(_,...) tintFill(fill,...) end
    b.baseColor=colors.panel;b:SetBackdropColor(unpack(colors.panel))
    b.text=self:Text(b,role or "body");b.text:SetPoint("CENTER");b.text:SetText(label)
    b:SetScript("OnClick",callback)
    b:SetScript("OnEnter",function()
        if b.hoverColor then b:SetBackdropColor(unpack(b.hoverColor))
        else b:SetBackdropColor(unpack(b.baseColor==colors.primary and colors.primaryHover or b.baseColor==colors.button and colors.hover or colors.rowHover)) end
        if b.hoverTextColor and b:IsEnabled() then b.text:SetTextColor(unpack(b.hoverTextColor)) end
    end)
    b:SetScript("OnLeave",function()
        b:SetBackdropColor(unpack(b.baseColor))
        if b.restTextColor and b:IsEnabled() then b.text:SetTextColor(unpack(b.restTextColor)) end
    end)
    return b
end

function UI:ScrollPane(parent)
    local scroll=CreateFrame("ScrollFrame",nil,parent)
    local content=CreateFrame("Frame",nil,scroll)
    scroll:SetScrollChild(content)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel",function(frame,delta)
        local limit=math.max(0,content:GetHeight()-frame:GetHeight())
        local offset=frame:GetVerticalScroll()-delta*metrics.hit*self:FontScale()
        frame:SetVerticalScroll(math.max(0,math.min(limit,offset)))
    end)
    scroll:SetScript("OnScrollRangeChanged",function(frame,_,range)
        if frame:GetVerticalScroll()>range then frame:SetVerticalScroll(range) end
    end)
    return scroll,content
end

function UI:StyleButton(b,variant,enabled)
    enabled=enabled~=false
    if variant=="primary" and enabled and not b.metal then
        b.shadow=slicedTexture(b,"button-glow.tga",25,16,-8,-2)
        b.shadow:SetVertexColor(0,0,0,0.5)
        b.glow=slicedTexture(b,"button-glow.tga",25,16,-7,-4)
        b.glow:SetVertexColor(232/255,180/255,65/255,0.22)
        b.metal=slicedTexture(b,"pill.tga",7,0,-1)
        if b.metal.SetGradient and CreateColor then
            b.metal:SetGradient("VERTICAL",CreateColor(200/255,147/255,43/255,1),CreateColor(246/255,216/255,123/255,1))
        else b.metal:SetVertexColor(unpack(colors.primary)) end
        local function release()
            if b.pressScale then b:SetScale(b.pressScale);b.pressScale=nil end
        end
        b:HookScript("OnMouseDown",function(_,button)
            if button=="LeftButton" and b.metal:IsShown() and not b.pressScale then
                b.pressScale=b.GetScale and b:GetScale() or 1
                b:SetScale(b.pressScale*0.98)
            end
        end)
        b:HookScript("OnMouseUp",release)
        b:HookScript("OnHide",release)
        b:HookScript("OnEnter",function() b.metal:SetAlpha(0.8) end)
        b:HookScript("OnLeave",function() release();b.metal:SetAlpha(1) end)
    end
    if b.metal then
        local showFinish=enabled and variant=="primary"
        b.shadow:SetShown(showFinish);b.glow:SetShown(showFinish);b.metal:SetShown(showFinish)
    end
    b.hoverColor,b.hoverTextColor,b.restTextColor=nil,nil,nil
    local lit=variant=="secondary" or (variant=="primary" and not enabled)
    if lit and not b.buttonLight then
        b.buttonLight=topLight(b,metrics.controlRadius)
        b.buttonLight:SetVertexColor(unpack(colors.cardBorder))
    end
    if b.buttonLight then b.buttonLight:SetShown(lit) end
    if not enabled then
        b.baseColor=colors.card
        b:SetBackdropColor(unpack(b.baseColor))
        b.text:SetTextColor(unpack(colors.muted))
        return
    end
    if variant=="primary" then
        b.baseColor=colors.primary
        b:SetBackdropColor(unpack(colors.primary))
        b.text:SetTextColor(unpack(colors.ink))
        b.restTextColor=colors.ink
    elseif variant=="secondary" then
        b.baseColor=colors.button
        b:SetBackdropColor(unpack(colors.button))
        b.text:SetTextColor(unpack(colors.white))
        b.restTextColor=colors.white
    elseif variant=="ghost" then
        b.baseColor=colors.panel
        b.hoverColor=colors.ghostHover
        b.restTextColor=colors.muted
        b.hoverTextColor=colors.red
        b:SetBackdropColor(unpack(colors.panel))
        b.text:SetTextColor(unpack(colors.muted))
    end
end

-- The active task, service and access step share one visual hierarchy.
function UI:FocusSurface(frame)
    local card=self:CardSurface(frame,colors.focusFill,nil,"detailTransparency",8)
    local rail=frame:CreateTexture(nil,"ARTWORK")
    rail:SetColorTexture(unpack(colors.gold))
    rail:SetPoint("TOPLEFT",0,-8)
    rail:SetPoint("BOTTOMLEFT",0,8)
    rail:SetWidth(3)
    return card,rail
end

function UI:MarkChoice(button,active)
    button.baseColor=active and colors.elevated or colors.panel
    button:SetBackdropColor(unpack(button.baseColor))
    button.text:SetTextColor(unpack(active and colors.gold or colors.muted))
end

function UI:Movable(handle,key,frame,button)
    frame=frame or handle
    local moving
    frame:SetMovable(true);handle:EnableMouse(true);handle:RegisterForDrag(button or "LeftButton")
    handle:SetScript("OnDragStart",function()
        if not A.settings.lockWindow and (frame~=self.navAnchor or not InCombatLockdown()) then
            if key=="position" then A.settings.trackerDocked=false end
            if frame==self.navAnchor then self.navDragging=handle end
            frame:StartMoving()
            moving=frame~=self.navAnchor
        end
    end)
    local function finish(save)
        if frame==self.navAnchor then
            if self.navDragging~=handle then return end
            if InCombatLockdown() then return end
            self.navDragging=nil
        elseif not moving then return end
        moving=nil
        frame:StopMovingOrSizing()
        if save==false then return end
        local point,_,relative,x,y=frame:GetPoint()
        A.settings[key]={point,relative,x,y}
        if key=="position" and A.QuestAssist then A.QuestAssist:LayoutTarget() end
    end
    handle:SetScript("OnDragStop",function() finish() end)
    return finish
end

function UI:ClampNavigation()
    if not self.navFrame or InCombatLockdown() then return end
    local list=A.QuestAssist and A.QuestAssist.targetList
    local top=self.navFrame:IsShown() and math.max(0,self.navFrame:GetHeight()-self.navAnchor:GetHeight()) or 0
    local bottom=list and list:IsShown() and list:GetHeight() or 0
    self.navAnchor:SetClampRectInsets(0,0,top,-bottom)
end

function UI:PlaceNavigation(restore)
    local anchor=self.navAnchor
    if not anchor then return end
    if restore then self.restoreNavPosition=true end
    if InCombatLockdown() then return end
    if self.navDragging and (self.restoreNavPosition or A.settings.lockWindow or self.navDragDeferred) then
        anchor:StopMovingOrSizing();self.navDragging=nil
        if not self.restoreNavPosition then
            local point,_,relative,x,y=anchor:GetPoint();A.settings.navigationPosition={point,relative,x,y}
        end
    end
    self.navDragDeferred=nil
    anchor:SetScale(self:WindowScale());anchor:SetWidth(metrics.navigationWidth*self:FontScale())
    local list=A.QuestAssist and A.QuestAssist.targetList
    if list then A.QuestAssist:LayoutTargetList(list.mark) end
    self:ClampNavigation()
    if self.restoreNavPosition then
        self.restoreNavPosition=nil
        anchor:ClearAllPoints()
        local p=A.settings.navigationPosition
        if p then anchor:SetPoint(p[1],UIParent,p[2],p[3],p[4])
        else anchor:SetPoint("CENTER",UIParent,"CENTER",0,-110) end
    end
end

function UI:Menu(owner,build)
    if not self.daylight then return MenuUtil.CreateContextMenu(owner,build) end
    local entries={}
    build(owner,{CreateButton=function(_,label,callback)
        local entry={label=label,callback=callback,enabled=true}
        function entry:SetEnabled(enabled) self.enabled=enabled end
        entries[#entries+1]=entry;return entry
    end})
    local keys,labels={},{}
    for i,entry in ipairs(entries) do
        if entry.enabled then keys[#keys+1]=i;labels[i]=entry.label end
    end
    self.daylight.Menu(owner,keys,labels,nil,function(key) entries[key].callback() end,220,{atCursor=true})
end

function UI:ShowStartupError(message)
    if self.frame then self.frame:Hide() end
    if self.details then self.details:Hide() end
    if self.navFrame then self.navFrame:Hide() end
    local f=self.startupPanel
    if not f then
        f=self:Panel("AiLevelingStartupError",UIParent,560,240,nil,"detailTransparency")
        self.startupPanel=f
        f:SetPoint("CENTER");f:SetFrameStrata("DIALOG")
        -- Use native fonts directly, even if custom text creation caused the failure.
        local title=f:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
        title:SetPoint("TOPLEFT",16,-16);title:SetText("AILeveling 加载失败")
        local close=CreateFrame("Button",nil,f,"UIPanelCloseButton")
        close:SetPoint("TOPRIGHT");close:SetScript("OnClick",function() f:Hide() end)
        f.copy=CreateFrame("EditBox",nil,f)
        f.copy:SetPoint("TOPLEFT",16,-52);f.copy:SetPoint("BOTTOMRIGHT",-16,16)
        f.copy:SetMultiLine(true);f.copy:SetAutoFocus(false);f.copy:SetFontObject(GameFontHighlight)
        f.copy:SetScript("OnEscapePressed",function(box) box:ClearFocus() end)
    end
    f.copy:SetText("版本："..A.version.."\n\n"..message.."\n\n请点击文字，Ctrl+A、Ctrl+C 复制报错反馈。\n关闭后可用 /ail 再次打开。")
    f:Show()
end

function UI:Create()
    self:CreateTracker()
    self.details=CreateFrame("Frame","AiLevelingDetails",UIParent)
    self.details:SetResizable(true)
    self:SizeDetails()
    self.details:SetClampedToScreen(true)
    self.detailBackground=self:PanelBackground(self.details,colors.hud,"detailTransparency")
    self.detailWash=self.details:CreateTexture(nil,"ARTWORK")
    self.detailWash:SetPoint("TOPLEFT",170,0);self.detailWash:SetPoint("TOPRIGHT",-8,0)
    self.detailWash:SetHeight(164);self.detailWash:SetTexture(media.."hero-warm.tga")
    self:BindBackground(self.detailWash,colors.bg,"detailTransparency",function(t,_,_,_,alpha)
        t:SetAlpha(0.16*alpha)
    end)
    self.details:SetPoint("CENTER")
    local p=A.settings.detailPosition
    if p then self.details:ClearAllPoints();self.details:SetPoint(p[1],UIParent,p[2],p[3],p[4]) end
    self:Movable(self.details,"detailPosition")
    self.details:SetFrameStrata("DIALOG")
    self.details:Hide()
    self.tabs = {}
    local side=CreateFrame("Frame",nil,self.details);self.sidebar=side;side:SetSize(168,self.details:GetHeight())
    side:SetPoint("TOPLEFT",0,0)
    local sideFill=roundedFill(side,metrics.radius)
    side.fill=sideFill
    self:BindBackground(sideFill,colors.sidebar,"detailTransparency",tintFill)
    local divider=self.details:CreateTexture(nil,"BACKGROUND")
    divider:SetPoint("TOPLEFT",169,0);divider:SetPoint("BOTTOMLEFT",169,0);divider:SetWidth(1)
    divider:SetColorTexture(unpack(colors.line))
    local brandBox=CreateFrame("Frame",nil,side)
    brandBox:SetSize(28,28);brandBox:SetPoint("TOPLEFT",14,-14)
    self:CardSurface(brandBox,colors.pillGold,colors.cardActiveBorder,"detailTransparency")
    self.detailMark=brandBox:CreateTexture(nil,"ARTWORK")
    self.PanelIcon(self.detailMark,"compass",colors.gold);self.detailMark:SetSize(16,16);self.detailMark:SetPoint("CENTER")
    local brandTitle=self:Text(side,"guideAction",colors.gold)
    brandTitle:SetPoint("TOPLEFT",50,-13);brandTitle:SetText("AILeveling")
    local brandSub=self:Text(side,"guideNote",colors.muted)
    brandSub:SetPoint("TOPLEFT",brandTitle,"BOTTOMLEFT",0,-metrics.tight);brandSub:SetText("少跑路 · 多经验")
    local brandRule=side:CreateTexture(nil,"ARTWORK")
    self.brandSub,self.brandRule=brandSub,brandRule
    brandRule:SetSize(side:GetWidth()-24,1)
    brandRule:SetColorTexture(unpack(colors.line))
    local pages={
        {10,"练级区域","location"}, {4,"地下城","entry"}, {12,"开门与套装","chain"}, {9,"职业任务","class"},
        {8,"专业任务","profession"}, {11,"坐骑任务","mount"},
        {2,"任务链","chain"}, {7,"附近服务","talk","附近服务"}, {5,"设置","settings"}, {6,"运行数据","xp","运行数据"},
    }
    for n,page in ipairs(pages) do
        local id,label,icon,heading=unpack(page)
        local b=self:ListButton(side,label,152,function() self:SelectTab(id) end,"guideBody")
        b.heading=heading or label
        if n>1 then
            local groupGap=(id==9 or id==2) and 6 or 0
            b:SetPoint("TOPLEFT",self.tabs[pages[n-1][1]],"BOTTOMLEFT",0,-metrics.tight-groupGap)
        end
        b:SetHeight(34)
        b.icon=b:CreateTexture(nil,"ARTWORK");b.icon:SetPoint("LEFT",12,0);b.icon:SetSize(16,16)
        self.PanelIcon(b.icon,icon,colors.muted)
        b.text:ClearAllPoints();b.text:SetPoint("LEFT",34,0);b.text:SetJustifyH("LEFT")
        self.tabs[id]=b
    end
    self.tabMark=side:CreateTexture(nil,"ARTWORK");self.tabMark:SetWidth(2.5)
    local charFooter=CreateFrame("Frame",nil,side)
    charFooter:SetPoint("BOTTOMLEFT",0,0);charFooter:SetPoint("BOTTOMRIGHT",0,0);charFooter:SetHeight(62)
    local charRule=charFooter:CreateTexture(nil,"ARTWORK")
    charRule:SetPoint("TOPLEFT",12,0);charRule:SetPoint("TOPRIGHT",-12,0);charRule:SetHeight(1)
    charRule:SetColorTexture(unpack(colors.line))
    charFooter.label=self:Text(charFooter,"guideNote",colors.white)
    charFooter.label:SetPoint("TOPLEFT",14,-12);charFooter.label:SetWidth(104);charFooter.label:SetMaxLines(1)
    charFooter.pct=self:Text(charFooter,"guideNote",colors.gold)
    charFooter.pct:SetPoint("TOPRIGHT",-14,-12);charFooter.pct:SetJustifyH("RIGHT");charFooter.pct:SetWidth(44);charFooter.pct:SetMaxLines(1)
    charFooter.barBack=charFooter:CreateTexture(nil,"BACKGROUND")
    charFooter.barBack:SetPoint("TOPLEFT",14,-32);charFooter.barBack:SetSize(140,4)
    charFooter.barBack:SetColorTexture(1,1,1,0.10)
    charFooter.barFill=charFooter:CreateTexture(nil,"ARTWORK")
    self:BindBarColor(function(base) charFooter.barFill:SetColorTexture(unpack(base)) end)
    charFooter.barFill:SetPoint("TOPLEFT",14,-32);charFooter.barFill:SetSize(1,4)
    self.charFooter=charFooter
    self.detailHeading=self:Text(self.details,"title",colors.white)
    self.detailHeading:SetPoint("TOPLEFT",metrics.detailInset,-metrics.guidePadding)
    self.detailRule=self.details:CreateTexture(nil,"ARTWORK")
    self.detailRule:SetHeight(1);self.detailRule:SetColorTexture(unpack(colors.line))
    local underline=self.details:CreateTexture(nil,"ARTWORK",nil,1)
    underline:SetPoint("TOPLEFT",self.detailRule,"TOPLEFT");underline:SetSize(48,2);underline:SetColorTexture(unpack(colors.gold))
    self.scroll,self.scrollChild=self:ScrollPane(self.details)
    self.scroll:SetPoint("TOPLEFT", 18, -96); self.scroll:SetPoint("BOTTOMRIGHT", -36, 18)
    self.scrollChild:SetSize(560, 380)
    self.detailText = self:Text(self.scrollChild,"body", colors.white)
    self.detailText:SetPoint("TOPLEFT"); self.detailText:SetWidth(552)
    self.copyBox = CreateFrame("EditBox", nil, self.scrollChild)
    self.copyBox:SetPoint("TOPLEFT"); self.copyBox:SetSize(552, 380)
    self.copyBox:SetMultiLine(true); self.copyBox:SetAutoFocus(false)
    self.copyBox:SetFontObject(GameFontHighlight)
    self:RegisterFont(self.copyBox,"body")
    self.copyBox:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
    self.copyBox:Hide()
    self.Settings:Create(self.details)
    self.Chains:Create(self.details)
    self.Services:Create(self.details)
    self.Browser:Create(self.details)
    local close=self:ListButton(self.details,"×",metrics.button,function() self.details:Hide() end,"guideName")
    close:SetPoint("TOPRIGHT",-metrics.guidePadding,-metrics.guidePadding)
    close:SetFrameLevel(self.Browser.frame:GetFrameLevel()+1)
    self:StyleButton(close,"secondary")
    self.detailClose=close
    self:CreateDetailResize()
    self.selectedTab = 10
    self.inCombat=InCombatLockdown()
    self:ApplyStyle()
    if self.daylight then
        local function refresh()
            self:ApplyStyle();self:RenderTracker()
            if self.exporting then self:SizeReport()
            elseif self.details:IsShown() then self:SelectTab(self.selectedTab,true) end
        end
        self.daylight.On("StyleChanged",refresh,"AiLeveling")
        self.daylight.On("Login",refresh,"AiLeveling")
    end
end

function UI:ApplyBackgrounds(key)
    for _,shell in ipairs(self.shells) do
        if not key or shell.key==key then shell.refresh() end
    end
end

function UI:ApplyStyle()
    if not self.frame then return end
    self:ApplyBackgrounds()
    self.frame:SetScale(self:WindowScale())
    self.frame:SetAlpha(1)
    if self.sidebar then self:SizeDetails() end
    self.details:SetAlpha(1)
    for _,entry in ipairs(self.fonts) do
        self:StyleFont(entry)
        if entry.role=="accent" then entry.text:SetTextColor(self:Accent())
        elseif entry.color then entry.text:SetTextColor(unpack(entry.color)) end
    end
    if self.selectedTab==5 and self.details:IsShown() and not self.exporting then
        self:LayoutDetailRule(self.details:GetWidth()-metrics.detailInset-2*metrics.guidePadding)
    end
    if self.accent then local r,g,b=self:Accent();self.accent:SetColorTexture(r,g,b,1) end
    if self.detailMark then self.detailMark:SetVertexColor(unpack(colors.gold)) end
    if A.settings.lockWindow then self.frame:StopMovingOrSizing();self.details:StopMovingOrSizing() end
    if self.navFrame then
        self.tracker.navScale=nil
        if A.QuestAssist and A.QuestAssist.targetList then A.QuestAssist.targetList.scaleUsed=nil end
        self:PlaceNavigation()
        self.tracker.navBearing:SetAlpha(A.settings.alpha)
        self.nav:SetAlpha(A.settings.alpha)
    end
    self:LayoutCard()
end

function UI:LayoutCard()
    if self.tracker then self:LayoutTracker() end
end

function UI:ToggleDetails()
    self.details:SetShown(not self.details:IsShown())
    if self.details:IsShown() then self:SelectTab(self.tabs[self.selectedTab] and self.selectedTab or self.lastCatalogTab) end
end

function UI:SizeReport()
    local width=self.details:GetWidth()-metrics.detailInset-40
    self.scrollChild:SetWidth(width);self.detailText:SetWidth(width);self.copyBox:SetWidth(width)
    self:BodyLeading(self.detailText)
    local height=math.max(380,self.detailText:GetStringHeight()+20)
    self.scrollChild:SetHeight(height);self.copyBox:SetHeight(height)
end

function UI:LayoutDetailRule(width,height)
    local gap=metrics.gap*self:FontScale()
    self.brandRule:SetPoint("TOPLEFT",self.brandSub,"BOTTOMLEFT",-38,-gap)
    self.tabs[10]:SetPoint("TOPLEFT",self.brandRule,"BOTTOMLEFT",-4,-gap)
    local headingHeight=height or math.max(self.detailHeading:GetStringHeight(),self.detailClose:GetHeight())
    self.detailRule:SetPoint("TOPLEFT",self.detailHeading,"TOPLEFT",0,-headingHeight-gap)
    self.detailRule:SetWidth(width)
end

function UI:ResizeHandle(f,alpha)
    local grip=CreateFrame("Button",nil,f);grip:SetSize(18,18);grip:SetPoint("BOTTOMRIGHT",-2,2)
    grip.lines={}
    for _,length in ipairs({5,10}) do
        local line=grip:CreateLine(nil,"OVERLAY");line:SetThickness(1.2);line:SetColorTexture(1,1,1,alpha or 0)
        line:SetStartPoint("BOTTOMRIGHT",grip,-length,2);line:SetEndPoint("BOTTOMRIGHT",grip,-2,length)
        grip.lines[#grip.lines+1]=line
    end
    grip:SetScript("OnEnter",function()
        for _,line in ipairs(grip.lines) do line:SetColorTexture(colors.gold[1],colors.gold[2],colors.gold[3],0.85) end
        GameTooltip:SetOwner(grip,"ANCHOR_LEFT");GameTooltip:SetText("调整宽高")
        local hint=A.settings.lockWindow and "在设置的界面显示中解除锁定后可调整" or
            InCombatLockdown() and "战斗结束后可调整" or "按住左键拖动，松开保存尺寸"
        GameTooltip:AddLine(hint,1,1,1,true);GameTooltip:Show()
    end)
    grip:SetScript("OnLeave",function()
        for _,line in ipairs(grip.lines) do line:SetColorTexture(1,1,1,alpha or 0) end
        GameTooltip:Hide()
    end)
    return grip
end

function UI:SizeDetails()
    local frame=self.details
    if not self.detailResizing then
        local sw,sh=UIParent:GetWidth(),UIParent:GetHeight()
        local margin=2*metrics.guidePadding
        -- Keep the two settings columns and the sidebar usable even on small screens.
        local defaultW=A.defaults and A.defaults.detailWidth or 1280
        local defaultH=A.defaults and A.defaults.detailHeight or 800
        local wantedW,wantedH=A.settings.detailWidth or defaultW,A.settings.detailHeight or defaultH
        local standard=wantedW==defaultW and wantedH==defaultH
        local minHeight=standard and 600 or 560
        local scale=math.min(self:WindowScale(),sw/(960+margin),sh/(minHeight+margin))
        local width=math.max(960,math.floor(sw/scale)-margin)
        local height=math.max(560,math.floor(sh/scale)-margin)
        frame:SetScale(scale)
        frame:SetResizeBounds(960,560,width,height)
        if standard then
            local fit=math.min(1,width/wantedW,height/wantedH)
            frame:SetSize(math.floor(wantedW*fit+.5),math.floor(wantedH*fit+.5))
        else
            frame:SetSize(math.min(wantedW,width),math.min(wantedH,height))
        end
    end
    if self.sidebar then self.sidebar:SetHeight(frame:GetHeight()) end
    return frame:GetWidth()
end

function UI:LayoutDetails()
    if not self.details:IsShown() then self:SizeDetails();return end
    if self.exporting then
        local width=self:SizeDetails()
        self:LayoutDetailRule(width-metrics.detailInset-2*metrics.guidePadding)
        self:SizeReport()
    else
        self:SelectTab(self.selectedTab,true)
    end
end

function UI:CreateDetailResize()
    local frame=self.details
    local grip=self:ResizeHandle(frame,0.35)
    self.detailResize=grip
    grip:SetFrameLevel(self.detailClose:GetFrameLevel())
    local startWidth,startHeight
    local function finish()
        if not self.detailResizing then return end
        frame:StopMovingOrSizing()
        self.detailResizing=nil
        grip:SetScript("OnUpdate",nil)
        -- Keep a temporarily screen-clamped dimension when only the other axis was dragged.
        local width,height=frame:GetSize()
        if width~=startWidth then A.settings.detailWidth=math.floor(width+0.5) end
        if height~=startHeight then A.settings.detailHeight=math.floor(height+0.5) end
        local point,_,relative,x,y=frame:GetPoint()
        A.settings.detailPosition={point,relative,x,y}
        self:LayoutDetails()
    end
    grip:SetScript("OnMouseDown",function(_,button)
        if button~="LeftButton" or A.settings.lockWindow or InCombatLockdown() then return end
        GameTooltip:Hide()
        self.detailResizing=true
        startWidth,startHeight=frame:GetSize()
        frame:StartSizing("BOTTOMRIGHT")
        local width,height=startWidth,startHeight
        local elapsed=0
        grip:SetScript("OnUpdate",function(_,dt)
            if A.settings.lockWindow or InCombatLockdown() then finish();return end
            -- Reflow the visible page at most ten times a second during a drag.
            elapsed=elapsed+dt
            if elapsed<0.1 then return end
            elapsed=0
            if width~=frame:GetWidth() or height~=frame:GetHeight() then
                width,height=frame:GetSize()
                self:LayoutDetails()
            end
        end)
    end)
    grip:SetScript("OnMouseUp",finish)
    grip:SetScript("OnHide",finish)
end

-- Keep the original, copyable diagnostics intact. The read-only view uses
-- measured rows so long paths, add-on versions and translated values can wrap.
local displayValues={["true"]="是",["false"]="否",["nil"]="未读取"}
function UI:ShowDiagnostics()
    if not self.diagnosticRows then
        self.diagnosticRows=CreateFrame("Frame",nil,self.scrollChild)
        self.diagnosticRows:SetPoint("TOPLEFT")
        self.diagnosticRows.rows={}
    end
    local panel=self.diagnosticRows
    self.detailText:Hide();panel:Show()
    local width=self.scrollChild:GetWidth()
    local scale=self:FontScale()
    local column=math.min(240*scale,width*.38)
    local y,i=self.LayoutRuns and self:LayoutRuns(panel,width,scale) or 0,0
    for line in (A:Diagnostics().."\n运行 /ail audit 查看数据库覆盖情况。"):gmatch("[^\n]+") do
        i=i+1
        local row=panel.rows[i]
        if not row then
            row=CreateFrame("Frame",nil,panel)
            row.key=self:Text(row,"guideLabel",colors.muted)
            row.key:SetPoint("TOPLEFT",12,-7)
            row.readout=self:Text(row,i==1 and "questHeading" or "guideBody")
            row.line=row:CreateTexture(nil,"BACKGROUND")
            row.line:SetColorTexture(unpack(colors.line))
            row.line:SetPoint("BOTTOMLEFT");row.line:SetPoint("BOTTOMRIGHT");row.line:SetHeight(1)
            panel.rows[i]=row
        end
        local key,value=line:match("^(.-):%s+(.*)$")
        row:Show();row:SetPoint("TOPLEFT",0,-y)
        row.key:SetWidth(column-24);row.key:SetText(key or "")
        local x=key and column or 12
        row.readout:SetPoint("TOPLEFT",x,-7);row.readout:SetWidth(width-x-12)
        row.readout:SetTextColor(unpack(i==1 and colors.gold or key and colors.white or colors.muted))
        if key=="最低装备耐久" and tonumber(value) then value=string.format("%.0f%%",tonumber(value)*100) end
        row.readout:SetText(displayValues[value] or value or line)
        local h=math.max(row.key:GetStringHeight(),row.readout:GetStringHeight())+16
        row:SetSize(width,h)
        y=y+h
    end
    for j=i+1,#panel.rows do panel.rows[j]:Hide() end
    panel:SetSize(width,y)
    self.scrollChild:SetHeight(y+12)
end

function UI:ShowText(text,heading)
    if self.diagnosticRows then self.diagnosticRows:Hide() end
    self.detailWash:Show()
    self.details:Show(); self.Settings.frame:Hide(); self.scroll:Show()
    self:SizeDetails()
    self.Browser.frame:Hide()
    self.scroll:ClearAllPoints()
    self.detailHeading:SetText(heading or "报告");self:LayoutDetailRule(self.details:GetWidth()-metrics.detailInset-2*metrics.guidePadding)
    self.Chains.frame:Hide()
    self.Services.frame:Hide()
    self.scroll:SetPoint("TOPLEFT",self.detailRule,"BOTTOMLEFT",0,-metrics.guidePadding)
    self.scroll:SetPoint("BOTTOMRIGHT",-36,18)
    self.exporting = true
    self.detailText:SetText(text)
    self:SizeReport();self.detailText:Hide()
    self.copyBox:SetText(text);self.copyBox:Show()
    self.copyBox:SetFocus();self.copyBox:HighlightText();self.scroll:SetVerticalScroll(0)
end

function UI:UpdateDetailSidebar()
    local footer=self.charFooter
    if not footer then return end
    local state=A.state or {}
    local level=state.level
    local className=state.className or (UnitClass and UnitClass("player")) or ""
    footer.label:SetText(level and (level.." 级 "..className) or "角色信息")
    local maxXP=state.maxXP or 0
    local ratio=level and level>=60 and 1 or (maxXP>0 and math.max(0,math.min(1,(state.xp or 0)/maxXP)) or 0)
    footer.pct:SetText(level and level>=60 and "满级" or maxXP>0 and string.format("%.0f%%",ratio*100) or "")
    footer.barFill:SetSize(math.max(1,140*ratio),4)
    footer.barFill:SetShown(ratio>0)
end

function UI:SelectTab(index,reuse)
    local questDetail=index=="quest" and self.Browser.questId
    if not questDetail and not self.tabs[index] then index=10 end
    if not questDetail then self.lastCatalogTab=index end
    self:UpdateDetailSidebar()
    self.exporting = false
    self.copyBox:ClearFocus(); self.copyBox:Hide(); self.detailText:Show()
    if self.selectedTab~=index then self.Browser:ClearSearch();self.scroll:SetVerticalScroll(0) end
    self.selectedTab = index
    for i,tab in pairs(self.tabs) do
        tab.baseColor=i==index and colors.selected or {0,0,0,0}
        tab:SetBackdropColor(unpack(tab.baseColor))
        local ink=i==index and colors.gold or colors.muted
        tab.text:SetTextColor(unpack(ink));tab.icon:SetVertexColor(unpack(ink))
    end
    local selected=self.tabs[index]
    self.tabMark:SetShown(selected~=nil)
    if selected then
        self.tabMark:ClearAllPoints();self.tabMark:SetPoint("TOPLEFT",selected,"TOPLEFT",0,-metrics.controlRadius);self.tabMark:SetPoint("BOTTOMLEFT",selected,"BOTTOMLEFT",0,metrics.controlRadius)
        self:FadeMark(self.tabMark,colors.gold)
    end
    self.detailHeading:SetText(selected and selected.heading or "任务详情")
    local browse=questDetail or index==4 or index>=8
    local width=self:SizeDetails()
    self.detailWash:SetShown(index~=4 and index~=12)
    if self.diagnosticRows then self.diagnosticRows:Hide() end
    if not browse then self:LayoutDetailRule(self.details:GetWidth()-metrics.detailInset-2*metrics.guidePadding) end
    self.scroll:ClearAllPoints();self.scrollChild:SetWidth(width-metrics.detailInset-40);self.detailText:SetWidth(self.scrollChild:GetWidth())
    self.Settings.frame:SetShown(index==5)
    self.Chains.frame:SetShown(index==2)
    self.Services.frame:SetShown(index==7)
    for _,panel in ipairs({self.Settings.frame,self.Chains.frame,self.Services.frame}) do
        local panelGap=metrics.padding*self:FontScale()
        panel:ClearAllPoints();panel:SetPoint("TOPLEFT",self.detailRule,"BOTTOMLEFT",0,-panelGap);panel:SetPoint("BOTTOMRIGHT",-metrics.guidePadding,metrics.bottom)
    end
    self.Browser.frame:SetShown(browse)
    self.scroll:SetShown(not browse and index~=5 and index~=2)
    self.scroll:SetPoint("TOPLEFT",self.detailRule,"BOTTOMLEFT",0,-metrics.guidePadding*self:FontScale()-(index==7 and self.Services.bodyOffset or 0))
    self.scroll:SetPoint("BOTTOMRIGHT",-36,18)
    if browse then
        self.Browser:Refresh(index,reuse,not reuse)
        return
    end
    if index == 5 then self.Settings:Refresh(); return end
    if index == 2 then self.Chains:Refresh();return end
    if index==6 then self:ShowDiagnostics();return end
    self.Services:Refresh()
    local lines=self.Services:Lines()
    self:BodyLeading(self.detailText)
    self:FlowText(self.detailText,table.concat(lines, "\n\n"),self.detailText:GetWidth())
    self.scrollChild:SetHeight(math.max(380, self.detailText:GetStringHeight() + 20))
end

function UI:Combat(inCombat)
    self.inCombat=inCombat
    self:LayoutCard()
end

function UI:RefreshDetails()
    if self.details:IsShown() and self.selectedTab ~= 5 and not self.exporting then self:SelectTab(self.selectedTab,true) end
end

function UI.DungeonXPText(rewards)
    if rewards.unknownXP==0 then return tostring(rewards.xp) end
    if rewards.xp>0 then return "至少 "..rewards.xp end
    return "待确认"
end

function UI.DungeonPickupStatus(row,state)
    if row.group==1 then return "可交付" end
    if row.group==2 then return "已接取" end
    if row.group==5 then return "已交付" end
    if row.group==3 then
        if state.completed[row.id] then return "可重复" end
        return row.requireCheck and "待确认" or "未接取"
    end
    if row.preparation or row.reason=="前置未交付" or row.reason=="备选前置未交付" then return "需前置" end
    return "不可接"
end

function UI.DungeonPickupLocation(row,state,dungeon)
    local point=row.position
    local instance=A.Dungeon.TaskInstance and A.Dungeon.TaskInstance(point,state,A.Data,row.areaId)
    if instance and instance.instanceId==dungeon.instanceId or row.pickupItem and row.pickupItem.held then return "inside" end
    local map=point and point.map and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(point.map)
    if instance or map and (map.mapType==2 or map.mapType==3) and (not point.areaOnly or point.sourceAreaId) then return "outside" end
    return "unknown"
end

function UI.DungeonPickupSummary(rows,state,dungeon,compact)
    if not A.indexReady or state.completionKnown==false then return "正在核对副本任务…" end
    local counts={}
    local locations={inside=0,outside=0,unknown=0}
    for _,row in ipairs(rows) do
        if row.relation~="preparation" then
            local status=UI.DungeonPickupStatus(row,state)
            counts[status]=(counts[status] or 0)+1
            if dungeon and not compact and status=="未接取" then
                local location=UI.DungeonPickupLocation(row,state,dungeon)
                locations[location]=locations[location]+1
            end
        end
    end
    local held=(counts["已接取"] or 0)+(counts["可交付"] or 0)
    local missing=counts["未接取"] or 0
    if compact then
        if held+missing==0 and not counts["已交付"] then
            if counts["待确认"] then return "接取资格待核实" end
            if counts["需前置"] then return "需前置 "..counts["需前置"] end
            return "当前无待接任务"
        end
        return string.format("已接 %d/%d · 待接 %d · 已交 %d",held,held+missing,missing,counts["已交付"] or 0),counts
    end
    local parts={}
    if held+missing>0 then
        parts[1]=string.format("已接 %d/%d",held,held+missing)
        if missing>0 and dungeon then
            if locations.inside>0 then parts[#parts+1]="本内待接 "..locations.inside end
            if locations.outside>0 then parts[#parts+1]="本外待接 "..locations.outside end
            if locations.unknown>0 then parts[#parts+1]="接取地待确认 "..locations.unknown end
        elseif missing>0 then parts[2]="还差 "..missing.." 项"
        elseif not counts["待确认"] then parts[2]="当前可接已接齐" end
    else
        parts[1]=counts["待确认"] and "接取资格待核实" or "当前无待接任务"
    end
    for _,status in ipairs({"需前置","待确认","可交付","已交付","可重复"}) do
        if counts[status] then parts[#parts+1]=status.." "..counts[status] end
    end
    return table.concat(parts," · ")
end

function UI.PurchaseText(purchase)
    if not purchase then return end
    local map=purchase.map and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(purchase.map)
    return "可购买 · "..(purchase.name or ("商人 #"..purchase.npcId))..(map and map.name and (" · "..map.name) or "")
end

function UI.ActionText(action,settings)
    local point=action.position
    if action.kind=="objective" and point and point.sourceKind=="vendor" then
        return "向"..(point.entityName or "商人").."购买"..(point.targetName or "任务物品").."。"
    end
    if action.kind=="transit" then
        if settings.transportHints==false then return "前往下一交通目的地" end
        return action.text or ({flight="与出发点飞行管理员交谈，手动选择目的地。",boat="在出发点等候并搭乘对应船只。",
            hearth="使用炉石返回当前绑定地点。"})[action.mode] or "按当前交通段的使用条件前往下一地点"
    end
    return action.text or ({move="前往下一目的地",accept="接取任务",objective="完成任务目标",turnin="交付任务"})[action.kind] or "继续当前行动"
end

function UI.DungeonPrerequisite(id,state)
    if A.Dungeon and A.Dungeon.PrerequisiteLabel then
        return A.Dungeon.PrerequisiteLabel(id,state or A.state,A.Data)
    end
end

function UI.QuestStatus(state,id,plan)
    local q=(state.quests or {})[id]
    if q then return q.ready and "可交付" or "已接取" end
    if plan and plan.revision and plan.revision~=state.revision and (state.completed or {})[id] then return "已交付" end
    return "未接取"
end

function UI.QuestDeferral(id)
    if not id then return end
    local skipped=(A.char.skipped or {})[id]
    if skipped then return "恢复推荐",A.Selection.ResumeQuest,skipped~="ignored" end
    if (A.state.chainDeferred or {})[id] then return end
    if (A.state.completed or {})[id] and not (A.state.quests or {})[id] then
        local q=A.Data:GetQuest(id,A.state)
        if not (q and q.repeatable) then return end
    end
    return "暂时不做",A.Selection.Skip,true
end

function UI:QuestClick(id,button)
    if type(id)~="number" or id<=0 or id%1~=0 then return end
    if button~="RightButton" and IsModifiedClick and IsModifiedClick("CHATLINK") then
        local link=GetQuestLink and GetQuestLink(id)
        if (not canaccessvalue or canaccessvalue(link)) and type(link)=="string" and link~="" and
            ChatFrameUtil and ChatFrameUtil.InsertLink and ChatFrameUtil.OpenChat then
            if not ChatFrameUtil.InsertLink(link) then ChatFrameUtil.OpenChat(link) end
        end
        return true
    end
    local index=C_QuestLog and C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(id)
    if (not canaccessvalue or canaccessvalue(index)) and type(index)=="number" and index>0 and QuestMapFrame_OpenToQuestDetails then
        if A.State and A.State.QuestText then A.State:QuestText(id) end
        self.details:Hide()
        QuestMapFrame_OpenToQuestDetails(id)
        return true
    end
    self.details:Show()
    self.Browser:ClearSearch()
    self.Browser.info:SetVerticalScroll(0)
    self.Browser.message=nil
    for _,choice in ipairs(A.plan and A.plan.taskChoices or {}) do
        if choice.questId==id then
            local career=choice.unlock and choice.unlock.kind=="class" or
                (A.Data.db or A.indexReady) and A.TaskGuide and A.TaskGuide.IsClassQuest and A.TaskGuide.IsClassQuest(A.Data:GetQuest(id,A.state),A.state,A.Data)
            if career then
                self.Browser.selection[9]="q:"..id
                self:SelectTab(9)
                if self.Browser.selected and self.Browser.selected.questId==id then return true end
            end
            break
        end
    end
    self.Browser.questId=id
    self:SelectTab("quest")
    return true
end

function UI:TaskLines(compact)
    local state=A.state or {}
    local plan=A.Navigation and A.Navigation.TrackerPlan and A.Navigation:TrackerPlan(A.plan,state) or A.plan or {}
    local quests,ids,seen=state.quests or {},{},{}
    local function add(id)
        if quests[id] and not seen[id] then ids[#ids+1]=id;seen[id]=true end
    end
    for _,choice in ipairs(plan.taskOrder or plan.taskChoices or {}) do add(choice.questId) end
    local rest={}
    for id in pairs(quests) do if not seen[id] then rest[#rest+1]=id end end
    table.sort(rest);for _,id in ipairs(rest) do add(id) end
    local pending,pendingSeen={},{}
    for _,choice in ipairs(plan.taskChoices or {}) do
        if choice.questId and not quests[choice.questId] and not pendingSeen[choice.questId] and UI.QuestStatus(state,choice.questId,plan)~="已交付" then
            pending[#pending+1]=choice;pendingSeen[choice.questId]=true
        end
    end
    if #ids==0 and #pending==0 then return {} end
    local ready=0
    for _,id in ipairs(ids) do if quests[id].ready then ready=ready+1 end end
    local lines={string.format("任务总览 · 已接取 %d 项 · 可交付 %d 项 · 未接取 %d 项",#ids,ready,#pending)}
    local action=A.Navigation and A.Navigation:Current()
    if A.Navigation and A.Navigation.StaleAction and A.Navigation.StaleAction(action,state,plan) then action=nil end
    local suspended=(A.char and A.char.paused) or (A.Navigation and A.Navigation.manual) or
        (A.Transport and A.Transport.InFlight and A.Transport:InFlight())
    local recommended=not suspended and action and quests[action.questId] and action.questId
    if recommended and ((state.skipped or {})[recommended] or (state.chainDeferred or {})[recommended]) then recommended=nil end
    if recommended then
        local reason
        if action.referenceFlight then reason="当前飞行点可达任务区域，先乘飞行再继续目标"
        elseif state.locked==recommended then reason="按你锁定的任务继续"
        elseif plan.best then reason="按当前完整行程顺序推进"
        elseif quests[recommended].ready then reason="当前建议先到此目标交付，并释放任务栏位"
        elseif action.position then reason="优先当前地图内较近的已接目标"
        elseif action.areaId then reason=UI.ActionText(action,A.settings or {}):gsub("。$","")
        else reason="继续当前任务目标" end
        lines[#lines+1]="建议先做："..(quests[recommended].title or action.title or ("任务 #"..recommended)).."；"..reason.."。"
    elseif plan.selectionBlocked then lines[#lines+1]="所选行程条件不足，先处理行程页列出的条件。"
    elseif action and action.kind=="service" then lines[#lines+1]="建议先处理当前补给服务，再继续任务。" end
    if not suspended and plan.taskOrder and #plan.taskOrder>1 then
        local titles={}
        for _,choice in ipairs(plan.taskOrder) do
            local status=UI.QuestStatus(state,choice.questId,plan)
            if status~="已交付" and not (state.skipped or {})[choice.questId] and not (state.chainDeferred or {})[choice.questId] then
                titles[#titles+1]="["..status.."] "..(choice.title or ("任务 #"..choice.questId))
            end
        end
        if #titles>0 then lines[#lines+1]="建议顺序："..table.concat(titles," → ").."。" end
    end
    local shared=A.TaskGuide and A.TaskGuide.SharedObjectives and A.TaskGuide.SharedObjectives(action,plan.taskChoices,state)
    if not suspended and shared then
        local titles={}
        for _,objective in ipairs(shared) do
            local q=quests[objective.questId]
            titles[#titles+1]=q and q.title or ("任务 #"..objective.questId)
        end
        lines[#lines+1]="可一起推进："..table.concat(titles,"、").."；当前行动共用同一目标。"
    end
    if #ids>0 then lines[#lines+1]="已接取任务 · 按当前日志推进" end
    for i,id in ipairs(ids) do
        local q=quests[id]
        local deferred=(state.skipped or {})[id] or (state.chainDeferred or {})[id]
        local label=UI.QuestStatus(state,id)..(deferred=="ignored" and "·忽略" or deferred and "·暂缓" or "")
        lines[#lines+1]=string.format("%d. %s[%s] %s",i,id==recommended and "★ " or "",label,q.title or ("任务 #"..id))
        local counts={}
        for _,objective in ipairs(q.objectives or {}) do
            if compact then
                if objective.numRequired and objective.numRequired>0 then
                    counts[#counts+1]=string.format("%d/%d",objective.numFulfilled or 0,objective.numRequired)
                end
            elseif objective.text then lines[#lines+1]="  "..(objective.finished and "✓ " or "· ")..objective.text end
        end
        if #counts>0 then lines[#lines]=lines[#lines].." · "..table.concat(counts," / ") end
    end
    if #pending>0 then
        lines[#lines+1]="未接取任务 · 先到发布者处接取"
        for i,choice in ipairs(pending) do
            local deferred=(state.skipped or {})[choice.questId] or (state.chainDeferred or {})[choice.questId]
            lines[#lines+1]=string.format("%d. [未接取%s] %s",i,deferred=="ignored" and "·忽略" or deferred and "·暂缓" or "",choice.title or ("任务 #"..choice.questId))
            lines[#lines+1]=choice.acceptBlocked and ("  "..choice.acceptBlocked) or choice.requireCheck and "  先向发布者确认任务是否开放，再接取。" or "  先接取，再推进任务目标。"
        end
    end
    if compact and recommended then
        for _,objective in ipairs(quests[recommended].objectives or {}) do
            if objective.text then lines[#lines+1]=(objective.finished and "✓ " or "· ")..objective.text end
        end
    end
    return lines
end

function UI:Render()
    self:RenderTracker()
    self:RefreshDetails()
end

function UI:SetNavigation(distance, angle, unverified, guide)
    self:SetTrackerNavigation(distance,angle,unverified,guide)
end
