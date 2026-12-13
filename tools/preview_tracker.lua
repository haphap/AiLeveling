-- Executes the actual tracker UI on a small native-widget mock. Example data, never game state.
local nodes={}
function CreateColor(r,g,b,a) return {r,g,b,a} end
local box,boxes
local function clean(s) return (s or ""):gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r",""):gsub("|T.-|t","　"):gsub("|H.-|h(.-)|h","%1") end
local function width(s,size)
    size=math.floor(size*2+0.5)/2 -- Match the 2x preview font rasterization.
    local total=0
    for c in clean(s):gmatch("[%z\1-\127\194-\244][\128-\191]*") do total=total+(#c>1 and size or size*0.55) end
    return total
end
local function widget(kind,parent)
    local w={kind=kind,parent=parent,shown=true,points={},size=12,children={}}
    nodes[#nodes+1]=w;w.id=#nodes
    if parent then parent.children[#parent.children+1]=w end
    function w:SetSize(x,y) self.width,self.height=x,y end
    function w:SetTextureSliceMargins(...) self.sliceMargins={...} end
    function w:SetGradient(direction,startColor,endColor) self.gradient={direction,startColor,endColor} end
    function w:SetWidth(x) self.width=x end;function w:SetHeight(y) self.height=y end
    function w:GetWidth() return self.width or math.ceil(width(self.value,self.size))+2 end
    function w:GetStringWidth() return width(self.value,self.size) end
    function w:GetHeight() return self.height or self:GetStringHeight() end
    function w:SetPoint(point,a,b,c,d)
        local relative,relativePoint,x,y
        if type(a)=="table" then relative,relativePoint,x,y=a,b,c,d
        else relative,relativePoint,x,y=self.parent,point,a,b end
        for i,anchor in ipairs(self.points) do
            if anchor.point==point then table.remove(self.points,i);break end
        end
        self.points[#self.points+1]={point=point,relative=relative,rpoint=relativePoint or point,x=x or 0,y=y or 0}
    end
    function w:ClearAllPoints() self.points={} end
    function w:SetAllPoints(other) self.all=other or self.parent end
    function w:SetText(value) self.value=tostring(value or "") end;function w:GetText() return self.value or "" end
    function w:SetFont(face,size,flags) self.fontFace,self.size,self.fontFlags=face,size,flags end
    function w:SetSpacing(value) self.spacing=value end
    function w:GetEffectiveScale() return 1 end
    function w:GetFrameLevel() return self.frameLevel or (self.parent and self.parent:GetFrameLevel()+1) or 0 end
    function w:SetFrameLevel(level) self.frameLevel=level end
    function w:GetCenter()
        boxes={};local r=box(self)
        return r.x+r.w/2,UIParent:GetHeight()-r.y-r.h/2
    end
    function w:GetStringHeight()
        local count=0
        for line in (clean(self.value).."\n"):gmatch("(.-)\n") do
            local used=0
            count=count+1
            for char in line:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
                local length=width(char,self.size)
                if used>0 and used+length>(self.width or math.huge) then count=count+1;used=0 end
                used=used+length
            end
        end
        count=self.maxLines and self.maxLines>0 and math.min(count,self.maxLines) or count
        return count*(self.size+4)+math.max(0,count-1)*(self.spacing or 0)
    end
    function w:GetFont() return self.fontFace or "preview",self.size,self.fontFlags or "" end
    function w:GetShadowOffset() return 1,-1 end
    function w:GetShadowColor() return 0,0,0,0.6 end
    function w:HookScript(event,fn)
        local previous=self.scripts and self.scripts[event]
        self:SetScript(event,function(...) if previous then previous(...) end;fn(...) end)
    end
    function w:SetMinMaxValues() end
    function w:SetStatusBarColor(...) self.barColor={...} end
    function w:SetValue(value) self.barValue=value end
    function w:SetTextColor(...) self.color={...} end;w.SetColorTexture=w.SetTextColor
    function w:SetAlpha(alpha) self.alpha=alpha end
    w.SetVertexColor=w.SetTextColor
    function w:SetTexture(path) self.texture=path end
    function w:SetRotation(radians) self.rotation=radians end
    function w:SetHorizTile(value) self.tileX=value end
    function w:SetVertTile(value) self.tileY=value end
    function w:SetHighlightTexture(texture) texture:Hide() end
    function w:SetTexCoord(...) self.uv={...} end
    function w:DisableDrawLayer(layer)
        if layer=="BACKGROUND" then self.background=nil end
    end
    function w:SetBackdropColor(...) self.background={...} end
    function w:SetBackdropBorderColor(...) self.border={...} end
    function w:SetJustifyH(value) self.justify=value end
    function w:SetShown(value) self.shown=value end;function w:IsShown() return self.shown end
    function w:Hide() self.shown=false end;function w:Show() self.shown=true end
    function w:IsEnabled() return self.enabled~=false end
    function w:Click() if self.enabled~=false and self.scripts and self.scripts.OnClick then self.scripts.OnClick(self,"LeftButton") end end
    function w:GetParent() return self.parent end
    function w:SetParent(parent)
        for i,child in ipairs(self.parent and self.parent.children or {}) do if child==self then table.remove(self.parent.children,i);break end end
        self.parent=parent;parent.children[#parent.children+1]=self
    end
    function w:SetMaxLines(value) self.maxLines=value end
    function w:SetNonSpaceWrap(value) self.nonSpaceWrap=value end
    function w:SetScript(event,fn) self.scripts=self.scripts or {};self.scripts[event]=fn end;function w:SetEnabled(value) self.enabled=value end
    function w:GetVerticalScroll() return 0 end
    function w:SetScrollChild(child) self.scrollChild=child;child:SetPoint("TOPLEFT",self,"TOPLEFT",0,0) end
    function w:CreateMaskTexture()
        return widget("Mask")
    end
    function w:SetDrawLayer(layer) self.layer=layer end
    function w:AddMaskTexture(mask) self.mask=mask end
    function w:CreateTexture(name,layer,template,sublevel)
        local n=widget("Texture",self);n.layer,n.sublevel=layer,sublevel or 0;return n
    end
    function w:CreateFontString(_,layer) local n=widget("Text",self);n.layer=layer;return n end
    function w:CreateLine(_,layer) local n=widget("Line",self);n.layer=layer;return n end
    function w:SetThickness(value) self.thickness=value end
    function w:SetStartPoint(point,relative,x,y) self.start={point=point,relative=relative,x=x,y=y} end
    function w:SetEndPoint(point,relative,x,y) self.finish={point=point,relative=relative,x=x,y=y} end
    for _,name in ipairs({"RegisterEvent","SetResizable","SetResizeBounds","SetClampedToScreen","SetClampRectInsets","SetJustifyV","SetBackdrop","SetShadowColor","SetShadowOffset","SetMovable","EnableMouse","EnableMouseWheel","RegisterForDrag","SetHyperlinksEnabled","SetWordWrap",
        "SetFrameStrata","SetVerticalScroll","SetFontObject","SetMultiLine","SetAutoFocus","SetTextInsets","SetNumeric","SetMaxLetters","ClearFocus","SetFocus","HighlightText","RegisterForClicks","SetAttribute","SetScale","SetDesaturated","SetCooldown","ClearModel","SetCreature","Clear"}) do w[name]=function() end end
    return w
end
local accessPreview=arg[1]=="attunements"
local dungeonPreview=arg[1]=="dungeon" or accessPreview
local planPreview=arg[1]=="plan"
local regionDetail=arg[1]=="region-detail"
local dungeonHUD=arg[1]=="dungeon-hud"
local sevenQuests=dungeonHUD and arg[2]=="seven"
local canvasWidth=arg[1]=="nearby" and 1080 or 560
local canvasHeight=1100
if dungeonPreview or planPreview or regionDetail then canvasWidth,canvasHeight=1920,1080 end
if dungeonHUD then canvasWidth,canvasHeight=490,sevenQuests and 850 or 735 end
if not dungeonPreview and not planPreview and not regionDetail and arg[2]=="large" then canvasHeight=1450 end
UIParent=widget("Root");UIParent:SetSize(canvasWidth,canvasHeight)
CreateFrame=function(kind,_,parent) return widget(kind,parent) end
if not dungeonPreview and not planPreview and not regionDetail then
    MinimapCluster=widget("Frame",UIParent);MinimapCluster:SetSize(280,160)
    MinimapCluster:SetPoint("TOPRIGHT",UIParent,"TOPRIGHT",-100,-88)
    MinimapCluster:SetBackdropColor(0.1,0.18,0.18,0.6)
    local label=MinimapCluster:CreateFontString();label:SetFont("preview",14,"")
    label:SetPoint("CENTER");label:SetText("小地图 · 对齐示意")
end
STANDARD_TEXT_FONT="preview"
InCombatLockdown=function() return false end
GameFontHighlight={}
GameTooltip={Hide=function() end}
C_Map={GetMapInfo=function() return {name="艾尔文森林"} end}
RAID_CLASS_COLORS={PALADIN={r=0.96,g=0.55,b=0.73}}
if os.getenv("AILEVELING_PREVIEW_DAYLIGHT")=="1" then
    local sizes={small=12,body=13,head=15,title=18}
    local ink={TEXT={.949,.933,.902},VALUE={1,1,1},LABEL={.76,.71,.62},GOOD={.55,.85,.55},WARN={.95,.72,.32},BAD={.93,.36,.30}}
    local api={major=1,Colors=function() return ink end,Accent=function() local c=RAID_CLASS_COLORS.PALADIN;return c.r,c.g,c.b end,
        GetSetting=function(_,key) return key=="fontScale" and 1 or nil end,On=function() end}
    api.Text=function(parent,role)
        local fs=parent:CreateFontString(nil,"OVERLAY");fs:SetFont("preview",sizes[role],"");return fs
    end
    api.Skin=function(frame,opts)
        local rgb=opts.bgColor or {.078,.078,.09}
        frame:SetBackdropColor(rgb[1],rgb[2],rgb[3],opts.bgAlpha or .85)
        if not opts.noBorder then frame:SetBackdropBorderColor(.024,.024,.027,1) end
    end
    api.Button=function(parent,label,height)
        local b=CreateFrame("Button",nil,parent);b:SetHeight(height);b:SetBackdropColor(.133,.133,.153,.94)
        b.text=api.Text(b,"body");b.text:SetPoint("CENTER");b.text:SetText(label);return b
    end
    api.Close=function(parent,fn,size)
        local b=api.Button(parent,"×",size);b:SetWidth(size);b:SetScript("OnClick",fn);return b
    end
    api.Input=function(parent) local b=CreateFrame("EditBox",nil,parent);b:SetBackdropColor(.055,.055,.063,.94);return b end
    api.Bar=function(parent)
        local b=CreateFrame("StatusBar",nil,parent)
        b.track=b:CreateTexture(nil,"BACKGROUND");b.track:SetColorTexture(.2,.2,.22,1);b.track:SetAllPoints()
        b.fill=b:CreateTexture(nil,"ARTWORK");b.fill:SetPoint("LEFT");b.fill:SetHeight(4)
        function b:SetValue(value) self.fill:SetWidth(self:GetWidth()*value);self.fill:SetColorTexture(unpack(self.barColor)) end
        return b
    end
    DaylightUI={API=api}
end

local A={settings={fontScale=1,density="normal",arrow=true,distanceUnits="yards",trackerTransparency=6,hudTransparency=6,detailTransparency=20},char={},indexReady=true,
    state={completed={},class="PALADIN",level=8,xp=3200,maxXP=5040,runSpeed=7,position={map=1429,x=0.46,y=0.42},quests={
        [7]={title="狗头人的威胁",level=8,objectives={{text="消灭狗头人歹徒",type="monster",numFulfilled=6,numRequired=10},{text="消灭狗头人苦力",type="monster",numFulfilled=4,numRequired=4,finished=true}}},
        [33]={title="林中的群狼",level=9,objectives={{type="item",text="收集狼肉",numFulfilled=3,numRequired=8}}},
        [18]={title="矿工归来",level=10,ready=true,objectives={}},
        [47]={title="把收集的金砂交给治安官",level=10,objectives={{type="item",text="收集金砂",numFulfilled=5,numRequired=10}}},
    }},Selection={CanChoose=function() return true end}}
if arg[2]=="large" then A.settings.fontScale=1.2 end
local action={kind="objective",questId=7,title="狗头人的威胁",text="清理矿洞外的狗头人，完成后返回北郡修道院。",position={map=1429,x=0.5,y=0.5,entityName="北郡矿洞"}}
assert(loadfile("Items.lua"))("AiLeveling",A)
assert(loadfile("Navigation.lua"))("AiLeveling",A)
A.Navigation.Current=function() return action end
A.Navigation.Distance=function(_,a,b)
    if a and b and a.map==b.map and a.x and b.x then return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2)*4000 end
end
A.plan={revision=1,unverified=true,taskChoices={},taskOrder={}}
for _,id in ipairs({7,18,33,47}) do
    local q=A.state.quests[id]
    local c={questId=id,title=q.title,kind="task",actions={{kind=q.ready and "turnin" or "objective",title=q.title}}}
    c.remainingXP=({[7]=480,[18]=760,[33]=625,[47]=900})[id]
    c.timing={seconds=({[7]=135,[18]=48,[33]=265,[47]=380})[id]}
    if id==7 then c.orderBasis="movement-xp" end
    A.plan.taskChoices[#A.plan.taskChoices+1]=c;A.plan.taskOrder[#A.plan.taskOrder+1]=c
end
for _,choice in ipairs(A.plan.taskChoices) do
    choice.stages={{kind="turnin",position={map=1429,x=0.5,y=0.5,entityKind="npc",entityId=197,entityName="治安官玛克布莱德"}}}
end
assert(loadfile("Planner/TaskGuide.lua"))("AiLeveling",A)
A.plan.taskChoices[#A.plan.taskChoices+1]={lowValue={suggestion="建议跳过"},questId=62,title="西泉要塞的委托",kind="task",
    actions={{kind="accept",title="西泉要塞的委托"}}}
A.plan.taskQueue={stagePlan=true,steps={{choice=A.plan.taskChoices[1],stage=action}}}
for _,choice in ipairs(A.plan.taskOrder) do
    if choice.questId~=7 and not A.state.quests[choice.questId].ready then
        local stage=choice.actions[1];stage.questId=choice.questId
        stage.position={map=1429,x=0.4,y=0.4,entityName=choice.questId==33 and "北郡树林" or "金砂河岸"}
        A.plan.taskQueue.steps[#A.plan.taskQueue.steps+1]={choice=choice,stage=stage}
    end
end
for _,choice in ipairs(A.plan.taskOrder) do A.plan.taskQueue.steps[#A.plan.taskQueue.steps+1]={choice=choice,stage=choice.stages[1]} end
local pickup={questId=63,title="米莉的葡萄",level=9,kind="task",remainingXP=625,timing={seconds=65},
    actions={{kind="accept",questId=63,title="米莉的葡萄",position={map=1429,x=0.48,y=0.42,entityKind="npc",entityName="米莉·奥斯沃斯"}}}}
pickup.stages=pickup.actions
A.plan.taskChoices[#A.plan.taskChoices+1]=pickup
A.plan.taskOrder[#A.plan.taskOrder+1]=pickup
A.plan.taskQueue.steps[#A.plan.taskQueue.steps+1]={choice=pickup,stage=pickup.actions[1]}
if arg[1]=="purchase" then
    action.objectiveIndex=1;action.targetId=2455;action.itemGain=4;action.text="收集初级法力药水"
    A.state.quests[7].title="失职+药剂=快乐";A.state.quests[7].level=21
    A.state.quests[7].objectives={{text="初级法力药水",type="item",numRequired=4,numFulfilled=0},
        {text="初级坚韧药剂",type="item",numRequired=2,numFulfilled=0}}
    local choice=A.plan.taskChoices[1];choice.title=A.state.quests[7].title;choice.remainingXP=1650
    choice.stages={action,{kind="objective",questId=7,objectiveIndex=2},
        {kind="turnin",questId=7,position={entityKind="npc",entityId=4081,entityName="洛玛克·链带"}}}
    action.purchase={npcId=958,name="当恩·布赖特斯塔",map=1429}
    action.position={map=1433,x=.2443,y=.3788}
    table.insert(A.plan.taskQueue.steps,2,{choice=choice,stage=choice.stages[2]})
end
if arg[1]=="nearby" then
    for _,choice in ipairs(A.plan.taskChoices) do
        if choice.questId==33 then
            choice.actions[1].position={map=1429,x=0.47875,y=0.42,entityKind="npc",entityName="灰狼",targetName="狼肉"}
            choice.actions[1].objectiveIndex=1
        end
    end
end
assert(loadfile("UI/Main.lua"))("AiLeveling",A)
assert(loadfile("UI/Tracker.lua"))("AiLeveling",A)
local anchors={TOPLEFT={0,0},TOP={0.5,0},TOPRIGHT={1,0},LEFT={0,0.5},CENTER={0.5,0.5},RIGHT={1,0.5},BOTTOMLEFT={0,1},BOTTOM={0.5,1},BOTTOMRIGHT={1,1}}
boxes={}
box=function(w)
    if boxes[w] then return boxes[w] end
    if w==UIParent then return {x=0,y=0,w=canvasWidth,h=canvasHeight} end
    if w.all then local value=box(w.all);boxes[w]=value;return value end
    local ww,hh=w:GetWidth(),w:GetHeight()
    local x,y=0,0
    for i,p in ipairs(w.points) do
        local relative=box(p.relative or UIParent)
        local a,b=anchors[p.point],anchors[p.rpoint]
        local rx,ry=relative.x+relative.w*b[1]+p.x,relative.y+relative.h*b[2]-p.y
        if i==1 then x,y=rx-ww*a[1],ry-hh*a[2]
        else
            if a[1]==1 then ww=rx-x end
            if a[2]==1 then hh=ry-y end
        end
    end
    local value={x=x,y=y,w=ww,h=hh};boxes[w]=value;return value
end
if dungeonPreview then
    A.ready=true
    if arg[2]=="entry-blocked" then A.state.instanceEntryError="客户端提示近期进入实例次数过多，待限制解除后重新检查" end
    A.state.clientVersion,A.state.clientBuild,A.state.faction="1.60.1","70888","Alliance"
    A.state.level=20;A.state.raceMask=1;A.state.classMask=1
    A.state.completed={};A.state.skipped={};A.state.quests={[167]={ready=true},[166]={}}
    local quests={
        [166]={id=166,title="迪菲亚兄弟会",questLevel=22},
        [167]={id=167,title="啊，兄弟……",questLevel=20},
        [168]={id=168,title="收集记忆",questLevel=18},
        [214]={id=214,title="红色丝质面罩",questLevel=17,preQuestSingle={155}},
    }
    A.state.equipment,A.state.bags,A.state.skills={},{},{}
    A.state.items={[100]={id=100,name="示例任务奖励",usable=true,equipLoc="INVTYPE_HEAD",stats={ITEM_MOD_STRENGTH_SHORT=7}}}
    for _,quest in pairs(quests) do quest.taskFacts={level=quest.questLevel,xp={{1,1500}},rewards={}} end
    quests[166].taskFacts.rewards.choices={{id=100,count=1}}
    quests[168].taskFacts.xp={{1,1350}}
    quests[168].taskFacts.rewards.choices={{id=2037},{id=2036},{id=270007}}
    A.state.position={map=1453,x=0.5,y=0.5};A.state.runSpeed=7
    C_Map.GetMapInfo=function(id) return {name=({[1453]="暴风城",[1436]="西部荒野",[9999]="死亡矿井"})[id] or "任务区域",mapType=id==9999 and 4 or 3} end
    A.Navigation.Distance=function() return 1400 end
    C_Map.OpenWorldMap=function(id) A.previewMap=id end
    local giver="维尔德·蓟草"
    GetLocale=function() return "zhCN" end
    assert(loadfile("Data/QuestTitles_zhCN.lua"))("AiLeveling",A)
    local rewardNames={[2037]="掘地工之靴",[2036]="陈旧的矿工手套",[270007]="Worn Miner's Waistcord"}
    A.Data={maps={[40]=1436,[1581]=9999},GetQuest=function(_,id) return quests[id] end,
        db={Quest={Get=function(id,field)
            if id==168 and field=="objectivesText" then return {"给暴风城的维尔德·蓟草带回4张矿业工会会员卡。"} end
        end},Npc={Get=function() end},Item={Get=function(id) return rewardNames[id] end}},
        QuestContact=function(_,id)
            if id==168 or id==167 then return {entityName=giver} end
        end,
        Target=function(_,q,state)
            local active=state.quests[q.id]
            return {map=active and not active.ready and 9999 or 1453,x=0.6,y=0.5,entityKind="npc",entityId=q.id,
                entityName=(q.id==168 or q.id==167) and giver or active and (active.ready and "示例交付人" or "副本目标") or "示例接取人"}
        end}
    A.Data.Recipient=A.Data.QuestContact
    for _,file in ipairs({"State.lua","Data/Dungeons.lua","Data/DungeonLoot.lua","Planner/Eligibility.lua","Planner/Travel.lua","Planner/Dungeon.lua","Planner/DungeonTasks.lua","Planner/DungeonRoute.lua","Planner/Gear.lua","Planner/TaskGuide.lua","Planner/Chains.lua","UI/Dungeon.lua"}) do
        assert(loadfile(file))("AiLeveling",A)
    end
    if arg[2]=="journey" then
        A.state.revision=1
        A.Data.maps={[40]=1436}
        A.Navigation.Distance=function() return nil end
        A.state.quests[166].objectives={{text="击败范克里夫",numRequired=1,numFulfilled=0}}
        A.char.taskBatch={id="reference:36",baselines={[166]=0,[167]=0,[168]=0}}
        local choices={}
        for _,id in ipairs({166,167,168}) do
            local q=quests[id]
            local first={kind=id==167 and "turnin" or id==168 and "accept" or "objective",questId=id,title=q.title,
                text=id==166 and "击败范克里夫" or "按任务日志完成目标",position={map=1429,x=0.5,y=0.5}}
            local stages=A.TaskGuide.Stages(q,A.state,A.Data,first)
            for _,stage in ipairs(stages) do if stage.kind=="objective" then stage.position=nil;stage.areaId=1581 end end
            choices[#choices+1]={questId=id,stages=stages,actions={first}}
        end
        local d=A.Dungeon.Catalog()["reference:36"]
        A.plan={revision=1,fallback=choices[3].actions[1],taskChoices=choices,
            taskBatch={id=d.id,journey=A.Dungeon.TaskJourney(d,choices,A.state,A.Data)}}
    end
    local selected="reference:36"
    if arg[2]=="loot" then
        A.previewLootNames={[872]="切石者",[5187]="拉克佐之锤",[273289]="食人魔腰布"}
        C_Item=C_Item or {}
        A.requestedItems={}
        C_Item.RequestLoadItemDataByID=function() end
        C_Item.GetItemStats=function() return {} end
        C_Item.GetItemInfo=function(id)
            local name=A.previewLootNames[id]
            if name then return name,(id==5187 and "|cffffffff" or "|cff1eff00").."|Hitem:"..id.."|h["..name.."]|h|r" end
        end
    end
    A.previewTab=4;A.previewSelected=selected
elseif planPreview then
    assert(loadfile("UI/Plan.lua"))("AiLeveling",A)
    A.state.revision=1;A.state.level=14;A.state.xp=6800;A.state.maxXP=10000;A.state.className="圣骑士"
    local titles={[12]="西部荒野人民军",[18]="迪菲亚兄弟会",[33]="雷矛的包裹",[45]="向格里安·斯托曼报到"}
    A.state.quests={
        [12]={title=titles[12],level=14,objectives={
            {text="消灭迪菲亚抢劫者",type="monster",numFulfilled=8,numRequired=15},
            {text="消灭迪菲亚巡路者",type="monster",numFulfilled=10,numRequired=10,finished=true}}},
        [18]={title=titles[18],level=15,ready=true,objectives={}},
        [33]={title=titles[33],level=12,ready=true,objectives={}}}
    A.plan.taskChoices={};A.plan.taskOrder={}
    for i,id in ipairs({12,18,33,45}) do
        local active=A.state.quests[id]
        local kind=active and (active.ready and "turnin" or "objective") or "accept"
        local point={map=1436,zoneName=({"哨兵岭","哨兵岭","闪金镇","法布隆南瓜农场"})[i],entityKind="npc",
            entityId=id==33 and 200 or 100,entityName=id==33 and "巡山人卡尔·雷矛" or "格里安·斯托曼"}
        local stage={kind=kind,questId=id,position=point}
        local c={id="task:"..id,level=active and active.level or 14,questId=id,title=titles[id],kind="task",
            actions={stage},stages={{kind="turnin",position=point}},remainingXP=({975,1350,950,620})[i],timing={seconds=({85,35,42,50})[i]}}
        A.plan.taskChoices[i]=c;A.plan.taskOrder[i]=c
    end
    action=A.plan.taskChoices[1].actions[1];A.plan.best=A.plan.taskChoices[1]
    A.plan.taskQueue={taskCount=4,xpKnown=true,xp=3895,steps={}}
    for _,c in ipairs(A.plan.taskOrder) do A.plan.taskQueue.steps[#A.plan.taskQueue.steps+1]={choice=c,stage=c.actions[1]} end
    A.Data={GetQuest=function(_,id)
        return {id=id,title=titles[id],taskFacts={rewards=id==12 and {items={{id=7100}}} or {}}}
    end}
    A.Items.DisplayName=function(id) if id==7100 then return "哨兵岭轻甲手套" end end
    A.State={QuestText=function(_,id)
        if id==12 then return "迪菲亚兄弟会的劫匪正在不断侵袭西部荒野的农场。如果你愿意协助民兵组织，请去清除南部的迪菲亚抢劫者，事成之后回到哨兵岭向我复命。" end
    end}
    GetQuestLogRewardMoney=function(id) return id==12 and 350 or 0 end
    GetCoinTextureString=function() return "3 银 50 铜" end
    A.previewTab="quest"

else
if arg[1]=="journey" then
    A.Data={GetQuest=function() return nil end}
    assert(loadfile("Planner/Travel.lua"))("AiLeveling",A)
    assert(loadfile("Planner/Flights.lua"))("AiLeveling",A)
    assert(loadfile("Data/PublicTransit.lua"))("AiLeveling",A)
    local tram
    for _,leg in ipairs(A.PublicTransitData.legs) do if leg.key=="public:tram:0" then tram=leg end end
    local goal={kind="accept",questId=63,title="肮脏的爪子",text="与巡山人卡尔·雷矛交谈，接取任务。",
        position={map=1432,x=0.248,y=0.184,entityKind="npc",entityName="巡山人卡尔·雷矛"}}
    local nextGoal={kind="objective",questId=63,title="肮脏的爪子",position={map=1432,x=0.356,y=0.246,entityName="银泉矿洞"}}
    local choice={questId=63,title=goal.title,kind="task",remainingXP=1350,actions={goal},stages={goal,nextGoal}}
    A.state.level=17;A.state.position={map=1453,x=0.6,y=0.5}
    local side={kind="accept",questId=64,title="保卫国王的领土",
        position={map=1432,x=0.258,y=0.184,entityKind="npc",entityName="拉格·加玛森"}}
    local sideChoice={questId=64,title=side.title,kind="task",remainingXP=900,actions={side},stages={side}}
    local later={kind="objective",questId=65,title="西部荒野人民军",objectiveIndex=1,
        position={map=1436,x=0.45,y=0.6,entityName="月溪镇"}}
    local delivery={kind="turnin",questId=66,title="迪菲亚兄弟会",
        position={map=1436,x=0.56,y=0.47,entityKind="npc",entityId=234,entityName="格里安·斯托曼"}}
    local laterChoice={questId=65,title=later.title,kind="task",remainingXP=975,actions={later},stages={later}}
    local deliveryChoice={questId=66,title=delivery.title,kind="task",remainingXP=1350,actions={delivery},stages={delivery}}
    A.state.quests={[65]={title=later.title,objectives={{text="消灭迪菲亚抢劫者",numFulfilled=8,numRequired=15}}},
        [66]={title=delivery.title,ready=true,objectives={}}};A.state.completed={}
    C_Map.GetMapInfo=function(id) return {name=({[1453]="暴风城",[1455]="铁炉堡",[1432]="洛克莫丹",[1436]="西部荒野"})[id]} end
    -- Example cross-zone distance; transit timing comes from the shipped table.
    A.Navigation.Distance=function(_,from,to)
        if from and to then return from.map==to.map and math.sqrt((from.x-to.x)^2+(from.y-to.y)^2)*4000 or 2850 end
    end
    local actions=A.Flights.Actions({legs={tram}},goal,A.Navigation)
    A.plan={taskChoices={choice,sideChoice,laterChoice,deliveryChoice},taskOrder={choice,sideChoice,laterChoice,deliveryChoice},
        travelActions=actions,taskQueue={steps={{choice=choice,stage=goal},{choice=sideChoice,stage=side},
            {choice=choice,stage=nextGoal},{choice=laterChoice,stage=later},{choice=deliveryChoice,stage=delivery}}}}
    A.Navigation.actions,A.Navigation.index,A.Navigation.plan=actions,1,A.plan
    action=actions[1]
end
if arg[1]=="gear" or arg[1]=="class" or arg[1]=="tracker" then
    assert(loadfile("Planner/Gear.lua"))("AiLeveling",A)
    local function item(id,name,strength)
        return {id=id,name=name,link="|cff1eff00|Hitem:"..id.."|h["..name.."]|h|r",usable=true,
            equipLoc="INVTYPE_CHEST",stats={ITEM_MOD_STRENGTH_SHORT=strength}}
    end
    -- Example attributes exercise the real comparison and widgets, not a live reward table.
    local bag=item(100,"粗制锁甲护胸",6)
    local reward=item(101,"卫兵胸甲",8)
    A.state.class,A.state.role,A.state.damageStyle="PALADIN","DAMAGER","auto"
    A.state.equipment={[5]=item(99,"旧链甲",4)};A.state.bagEquipment={};A.state.bags={}
    A.Gear:ScanBagOffers(A.state)
    A.state.bagEquipment={bag};A.state.bags[100]=1;A.Gear:ScanBagOffers(A.state)
    A.QuestAssist={Requirements=function() return {} end,LayoutTarget=function() end,NavigationItems=function() return 0 end}
    A.plan.taskChoices[1].rewardPick={item=reward,upgrade=A.Gear.Upgrade(reward,A.state)}
    if arg[1]=="tracker" then
        A.CombatXP={hint="附近有探险帐篷 · 坐 1 分钟多获 +195 XP"}
        A.settings.levelingStats=true
        A.LevelingTracker={sessionSeconds=3600,sessionXP=24800}
    end
    if arg[1]=="gear" then
        action.kind="accept";action.text="与治安官玛克布莱德交谈，接取任务。"
        action.position.entityName="治安官玛克布莱德";A.state.quests[7]=nil
    end
end
if arg[1]=="class" then
    A.state.level,A.state.revision=22,1
    A.Data={GetQuest=function() return nil end}
    A.state.trainableSpells={{id=101,level=22,name="圣光术 · 等级 4",link="|cff9acbff|Hspell:101|h[圣光术 · 等级 4]|h|r"},
        {id=102,level=22,name="奉献 · 等级 2",link="|cff9acbff|Hspell:102|h[奉献 · 等级 2]|h|r"}}
    A.plan.taskChoices[#A.plan.taskChoices+1]={questId=1641,title="圣洁之书",level=12,kind="task",actions={},
        unlock={kind="class",spell=7328,questId=1788,title="生命符记"}}
end
if arg[1]=="region" or arg[1]=="region-detail" then
    local current={map=1429,title="艾尔文森林",current=true,choices=A.plan.taskChoices,handins={},pickups={},revisit={},xp=1850,unknownXP=0}
    for _,c in ipairs(A.plan.taskChoices) do
        local live=A.state.quests[c.questId]
        c.status=live and (live.ready and "turnin" or "objective") or "accept"
        if live then current.handins[#current.handins+1]=c end
    end
    local nextChoice={questId=12,title="西部荒野人民军",status="accept",remainingXP=975,
        actions={{kind="accept",position={map=1436,entityName="格里安·斯托曼"}}}}
    nextChoice.stages=nextChoice.actions
    local nextRegion={map=1436,title="西部荒野",choices={nextChoice},pickups={nextChoice},handins={nextChoice},
        revisit={},xp=975,unknownXP=0,seconds=210,first=nextChoice}
    current.revisit={{choice={questId=76,title="玉石矿洞",status="accept"},level=10}}
    A.plan.regions={current,nextRegion}
    A.plan.regionPlan={current=current,destination=nextRegion,handins=current.handins,revisit=current.revisit}
    A.Data={GetQuest=function(_,id) return {id=id,title="示例任务"} end,
        Target=function(_,q)
            for _,c in ipairs(nextRegion.choices) do if c.questId==q.id then return c.actions[1].position end end
        end}
    if arg[1]=="region-detail" then A.previewTab=10;A.previewRegion="map:1436" end
end
if arg[1]=="flight" then
    A.state.position.map=1413
    C_Map.GetMapInfo=function() return {name="贫瘠之地"} end
    action={kind="flight",title="飞行中",text="已飞行 3:38\n落地后继续任务。"}
    A.plan={revision=1,taskChoices={},taskOrder={}}
    A.state.quests={}
end
if not regionDetail then A.UI:CreateTracker();A.UI:RenderTracker();A.UI:SetTrackerNavigation(285,0.25,true) end
if arg[1]=="class" then
    assert(A.UI.tracker.career:IsShown() and A.UI.tracker.career.text:GetText():find("圣光术",1,true))
end
if arg[1]=="gear" then
    local T=A.UI.tracker
    assert(T.gear:IsShown() and T.reward:IsShown() and T.objectiveFrame:IsShown())
    assert(T.gear.parent==T.currentChild and T.gear:GetHeight()>=math.max(28*A.UI:FontScale(),T.gear.text:GetStringHeight()+8*A.UI:FontScale()))
    assert(T.gear.text:GetText():find(A.Gear.UpgradeText(T.gear.advice),1,true))
    assert(T.reward.text:GetText():find("卫兵胸甲",1,true))
end
if arg[1]=="purchase" then
    local T=A.UI.tracker
    assert(#T.model.objectives==2 and T.model.nextId~=T.model.questId)
    assert(T.objectives[1].count:GetText()=="0/4" and T.objectives[2].count:GetText()=="0/2")
    assert(T.objectives[1].purchaseText:IsShown() and not T.objectives[2].purchaseText:IsShown())
end
if arg[1]=="journey" then
    local T=A.UI.tracker
    -- WaypointUI draws the bearing for this leg. Render the companion instructions.
    A.UI:SetTrackerNavigation(nil,nil,nil,action)
    local place="|cff"..A.UI.hex.place
    assert(A.UI.navFrame:IsShown() and T.navTitle:GetText()=="走到 "..place.."暴风城地铁入口|r")
    assert(T.navNext:GetText()=="下一步  乘地铁前往"..place.."铁炉堡地铁入口|r")
    assert(T.journey:IsShown() and T.alongLabel:IsShown() and T.thenText:IsShown() and not T.queuePanel:IsShown())
    assert(T.model.rows[1].questId==64 and T.model.rows[1].along and T.model.rows[1].status=="未接取")
    assert(T.otherHeader:IsShown() and T.otherLabel:GetText()=="其他已接任务 · 2" and not T.otherChild:IsShown())
    assert(T.model.rows[2].questId==65 and T.model.rows[2].status=="已接取")
    assert(T.model.rows[3].questId==66 and T.model.rows[3].status=="可交付")
end
if not regionDetail then A.UI.navFrame:ClearAllPoints();A.UI.navFrame:SetPoint("TOP",A.UI.frame,"BOTTOM",0,-54) end
if dungeonHUD then
    A.Data=A.Data or {}
    A.state.inInstance,A.state.instanceType,A.state.instanceId,A.state.instanceName=true,"party",90,"诺莫瑞根"
    A.Navigation.planInstance=90
    action={kind="turnin",questId=4601,title="超级清洁器5200型！",text="在诺莫瑞根清洁区，使用「超级清洁器5200型」交付任务。从齿轮大厅上层走西南通道，岔路向北下楼。"}
    A.DungeonCatalog={entries={["reference:90"]={id="reference:90",instanceId=90,title="诺莫瑞根",minLevel=29,maxLevel=38}}}
    local d=A.DungeonCatalog.entries["reference:90"]
    A.state.quests[4601]={title=action.title,ready=false}
    A.state.quests[2924]={objectives={{text="基础模组",type="item",numFulfilled=2,numRequired=12}}}
    A.state.quests[2929]={objectives={{text="麦克尼尔·瑟玛普拉格",type="monster",numFulfilled=0,numRequired=1}}}
    local rows={
        {id=4601,title=action.title,group=1,allowed=true},
        {id=2924,title="基础模组",allowed=true,group=2},
        {id=2929,title="大叛徒",group=2,allowed=true},
        {id=2904,title="一团混乱",group=3,allowed=true,position={entityName="克努比"}},
    }
    if sevenQuests then
        rows[1].group=2
        A.state.quests[4601].objectives={{text="脏兮兮的东西",type="item",numFulfilled=0,numRequired=1}}
        for _,q in ipairs({{2922,"拯救尖端机器人！","尖端机器人的存储器核心",0,1},
            {2928,"陀螺式挖掘机","机械内胆",7,24},{2930,"抢救数据","彩色穿孔卡片",0,1}}) do
            table.insert(rows,#rows,{id=q[1],title=q[2],group=2,allowed=true})
            A.state.quests[q[1]]={title=q[2],objectives={{text=q[3],type="item",numFulfilled=q[4],numRequired=q[5]}}}
        end
        action={kind="objective",questId=2924,title="基础模组"}
    end
    A.Dungeon={Tasks=function() return rows end,TaskInstance=function() return d end,TaskApproach=function(a) return a end,
        ContinueTask=function(_,instance,id) assert(instance==d);A.previewTracked=id;return true end}
    A.settings.arrow=false
    A.UI:SetTrackerNavigation(nil);A.UI:RenderTracker()
    local T=A.UI.tracker
    if sevenQuests then
        assert(T.location:GetText():find("诺莫瑞根",1,true) and T.queueLabel:GetText()=="已接 6/7 · 待接 1 · 已交 0")
        assert(#T.model.rows==7 and T.rows[7].progress:GetText():find("克努比",1,true))
        assert(T.rows[7]:IsShown() and T.rows[7].parent==T.queueChild)
        assert(not A.UI.title:IsShown() and T.rows[2].track:IsShown() and not T.rows[7].track:IsShown())
        T.rows[2].track:Click();assert(A.previewTracked==T.rows[2].questId)
        for i=1,6 do
            assert(T.rows[i].icon:IsShown() and not T.rows[i].objectives[1].icon:IsShown())
            local row=T.rows[i]
            local goal=row.objectives[1]
            local label=row.mergedGoal and row.title or goal.text
            assert(goal.count.fontFace==label.fontFace and goal.count.size==label.size and goal.count.fontFlags==label.fontFlags)
        end
        local focus=T.rows[1]
        local goal=focus.objectives[1]
        assert(focus.mergedGoal and not goal.text:IsShown() and not focus.badge:IsShown())
        assert(goal.count:GetText()=="2/12" and goal.barFill:IsShown() and goal.barFill:GetHeight()==3*A.UI:FontScale())
        assert(not T.rows[2].mergedGoal and T.rows[2].objectives[1].text:IsShown())
        local last=T.rows[7]
        local function checkGroupColor(expected)
            assert(last.section:IsShown() and last.groupAccent:IsShown()==(expected==A.UI.colors.purple))
            for channel=1,3 do
                assert(last.section.color[channel]==expected[channel])
                if last.groupAccent:IsShown() then assert(last.groupAccent.fadeColor[channel]==expected[channel]) end
            end
        end
        checkGroupColor(A.UI.colors.gold)
        rows[7].relation="preparation"
        A.state.revision=(A.state.revision or 0)+1
        A.UI:RenderTracker()
        assert(last.section:GetText():find("其他关联任务",1,true))
        checkGroupColor(A.UI.colors.purple)
        rows[7].relation=nil
        A.state.revision=A.state.revision+1
        A.UI:RenderTracker()
        checkGroupColor(A.UI.colors.gold)
        assert(T.rows[1].focusMark:IsShown() and not T.rows[1].groupAccent:IsShown())
    else
        local log={}
        for id,q in pairs(A.state.quests) do log[id]=q end
        log[4601]={title=action.title,ready=true};A.state.quests=log
        C_Timer={After=function() end}
        A.UI:RenderTracker()
    end
    assert(A.UI.frame:IsShown() and not A.UI.navFrame:IsShown())
end
if arg[1]=="assist" then
    A.settings.targets=true;A.settings.markTargets=true;A.settings.items=true
    InCombatLockdown=function() return false end
    action.objectiveIndex=1
    action.position.entityKind,action.position.entityId="npc",10
    A.state.quests[7].objectives[2]={text="与治安官麦布莱德交谈",type="event",numFulfilled=0,numRequired=1}
    action.targetKind,action.targetId="npc",10
    table.insert(A.plan.taskChoices[1].stages,1,action)
    local shared=A.plan.taskChoices[3]
    A.state.quests[33].title="矿洞守卫"
    A.state.quests[33].objectives={{text="消灭狗头人歹徒",type="monster",numFulfilled=3,numRequired=8}}
    local stage=shared.actions[1];stage.objectiveIndex=1;stage.targetKind="npc";stage.targetId=10;stage.position=action.position
    table.insert(shared.stages,1,stage)
    local names={[10]="狗头人歹徒",[20]="治安官麦布莱德"}
    A.Data={GetQuest=function() return {id=7} end,db={Npc={Get=function(id,key)
        if key=="name" then return names[id] end
        if key=="friendlyToFaction" and id==20 then return "AH" end
    end}},
        ObjectiveTargets=function() return {{objectiveIndex=1,entityKind="npc",entityId=10},{objectiveIndex=2,entityKind="npc",entityId=20}} end}
    A.state.bags={}
    assert(loadfile("QuestAssist.lua"))("AiLeveling",A)
    A.QuestAssist:Create();A.QuestAssist:Update()
    -- Drive the same navigation/item stack that the live bag update fills.
    local assist=A.QuestAssist
    assist.itemAction,assist.itemSummary,assist.itemPages=action,"矿工的信号灯",1
    assist.active={7727};assist.buttons[1].icon:SetTexture(A.UI.IconTexture("spell"));assist.buttons[1]:Show()
    local seq={actions={action,{kind="objective",questId=33,title="林中的群狼"}},index=1,plan=A.plan}
    A.Navigation.Sequence=function() return seq end
    MinimapCluster:Hide()
    A.UI:RenderTracker()
    A.UI.navAnchor:ClearAllPoints();A.UI.navAnchor:SetPoint("TOPLEFT",80,-135)
    A.UI.navFrame:ClearAllPoints();A.UI.navFrame:SetPoint("BOTTOM",A.UI.navAnchor,"BOTTOM")
    A.UI:SetTrackerNavigation(128,0.25,true,action)
    assert(assist.targetList:IsShown() and assist.info:IsShown() and A.UI.navFrame:IsShown())
end
end
if A.previewTab then
    for _,file in ipairs({"Plan","Gear","Chains","Services","Dungeon","Browser"}) do assert(loadfile("UI/"..file..".lua"))("AiLeveling",A) end
    A.UI.Settings={Create=function(self,parent) self.frame=CreateFrame("Frame",nil,parent);self.frame:Hide() end}
    A.settings.scale,A.settings.alpha=1,1
    A.UI:Create();A.UI.frame:Hide();A.UI.details:Show()
    if regionDetail or A.previewTab=="quest" then assert(loadfile("Planner/Eligibility.lua"))("AiLeveling",A) end
    if dungeonPreview or regionDetail then assert(loadfile("UI/RegionMap.lua"))("AiLeveling",A) end
    if dungeonPreview then assert(loadfile("UI/DungeonMap.lua"))("AiLeveling",A) end
    A.UI.Dungeon.selected=A.previewSelected
    if A.previewRegion then A.UI.Browser.selection[10]=A.previewRegion end
    if accessPreview then
        for _,file in ipairs({"Data/Attunements.lua","Planner/Attunements.lua","UI/Attunements.lua"}) do
            assert(loadfile(file))("AiLeveling",A)
        end
        A.state.level,A.state.completionKnown=58,true
        A.state.completed={[4182]=true,[4183]=true,[4184]=true,[4185]=true,[4186]=true,
            [4223]=true,[4224]=true,[4241]=true,[4242]=true}
        local names={[4182]="黑龙的威胁",[4241]="温德索尔元帅",[4242]="被遗弃的希望",
            [4264]="弄皱的便笺",[4282]="一丝希望",[4322]="冲破牢笼！",[6402]="集合在暴风城",
            [6403]="潜藏者",[6501]="巨龙之眼",[6502]="龙火护符"}
        for _,id in ipairs({4183,4184,4185,4186,4223,4224}) do names[id]="真正的主人" end
        local previous=A.Data.GetQuest
        function A.Data:GetQuest(id,...)
            if names[id] then return {id=id,title=names[id],requiredLevel=50} end
            return previous(self,id,...)
        end
        assert(loadfile("Planner/SetQuests.lua"))("AiLeveling",A)
        A.state.class,A.state.classMask="PALADIN",2
        A.UI.Browser.selection[12]="onyxia-a";A.previewTab=12
        if arg[2]=="t05" then
            A.state.level=60
            A.state.quests={[8969]={title="瓦塔拉克饰品的左瓣"}}
            A.state.completed={}
            local guide=A.SetQuests.Guide(A.state)
            local titles={"热心的建议","超自然的设备","灵质提纯器","猎取灵质","便携的能量源","小巧的商人",
                "向德莉亚娜回复","小小的补偿","寻找安泰恩","死人的请求","生命的证据","安泰恩的奇怪请求",
                "安泰恩的老朋友","法尔林的复仇","旗帜上的附魔","挑战","告别安泰恩","伯德雷的不幸",
                "烈焰之王","重要的材料","瓦塔拉克饰品的左瓣","奥卡兹岛在你前方……","更多重要的材料",
                "瓦塔拉克饰品的右瓣","最后的准备","瓦塔拉克公爵","向伯德雷回复","回到起点","最后的奖赏"}
            for i,id in ipairs(guide.steps) do names[id]=titles[i] end
            A.UI.Browser.selection[12]="t05"
        end
    end
    if A.previewTab=="quest" then A.UI:QuestClick(12,"LeftButton") else A.UI:SelectTab(A.previewTab) end
    if accessPreview and arg[2]=="t05" then
        local a=A.UI.Browser.access
        assert(a.current.id==8969 and a.focus.hint:GetText():find("通灵学院"))
        assert(a.rows[1].quest==8970 and a.rows[8].quest==84198)
    elseif accessPreview then
        local b=A.UI.Browser
        local a=b.access
        assert(a:IsShown() and a.fill:IsShown() and b.selected.progress.next.step.item==11446)
        assert(a.focus.step:GetText()=="第 10 步  ·  黑石深渊" and a.focus.title:GetText()=="拾取弄皱的便笺")
        assert(a.focus.title:GetWidth()<b.info:GetWidth() and b.buttons[1]:GetParent()==a.focus)
        assert(a.focus:IsShown() and a.future:IsShown() and a.rows[1].quest==4264)
        a.history:Click()
        assert(a.rows[8].index:GetText()=="1" and a.rows[8].status:GetText():find("已"))
        assert(a.rows[16]:IsShown() and not a.rows[7].status:GetText():find("待接取"))
        a.history:Click()
        assert(not a.rows[8]:IsShown() and a.rows[7]:IsShown())
        local inventory=A.state.accessItems
        A.state.accessItems={[11446]="held"}
        b:Refresh(12)
        assert(a.current.id==4264 and a.focus.title:GetText()=="弄皱的便笺" and b.buttons[2]:IsShown())
        assert(not a.focus.hint:IsShown() and a.rows[1].quest==4282)
        A.state.accessItems={[16309]="bank"}
        b:Refresh(12)
        assert(a.focus.hint:GetText():find("银行") and not a.future:IsShown() and not b.buttons[2]:IsShown())
        A.state.accessItems={[16309]="held"}
        b:Refresh(12)
        assert(not a.focus:IsShown() and not b.buttons[1]:IsShown() and a.history:IsShown())
        A.state.accessItems=inventory
        b:Refresh(12)
        assert(a.current.step.item==11446 and a.focus:IsShown() and a.rows[1].quest==4264)
    elseif dungeonPreview then
        local browser=A.UI.Browser
        local view=browser.dungeonDetail
        assert(view:IsShown() and not browser.detail:IsShown())
        local tasks={}
        for _,task in ipairs(browser.selected.steps or browser.selected.tasks) do tasks[task.id]=task end
        local pickup
        for _,row in ipairs(view.rows) do
            if row:IsShown() then
                assert(tasks[row.questId] and row.text:GetText()==tasks[row.questId].title)
                assert(row.status:GetText()~="")
                if row.questId==168 then pickup=row end
            end
        end
        assert(pickup and view.pages>=1)
        if not pickup.facts or not pickup.facts:IsShown() then pickup:Click() end
        assert(pickup.facts.fields[1].body:GetText():gsub("\n",""):find("矿业工会会员卡",1,true))
        assert(pickup.facts.fields[2].body:GetText():find("维尔德·蓟草",1,true))
        local tags=pickup.rewardBlock.tags
        assert(#tags==3 and tags[2].item=="item:2036" and tags[2].text:GetText()=="[陈旧的矿工手套]")
        assert(tags[2].text:GetStringWidth()<=tags[2]:GetWidth() and view.questScroll:GetWidth()>=315)
        assert(view.atlas:GetWidth()>=500)
        assert(not view.pickups:IsShown() and not browser.rows[1].icon:IsShown())
        local original,opened=SetItemRef
        SetItemRef=function(id,link) opened=id;assert(link:find("陈旧的矿工手套",1,true)) end
        tags[2]:Click();assert(opened=="item:2036");SetItemRef=original
        assert(browser.listFade:IsShown())
        browser:DrawRows(math.max(0,browser.child:GetHeight()-browser.list:GetHeight()))
        assert(not browser.listFade:IsShown())
        browser:DrawRows(0)
        if arg[2]=="loot" then
            view.tabs.loot:Click()
            assert(view.loot:IsShown() and view.loot.items:GetText():find("|Hitem:5187",1,true))
            assert(not view.questScroll:IsShown())
        elseif arg[2]=="journey" then
            view.tabs.route:Click()
            assert(view.questScroll:IsShown() and view.pickups:GetText()~="")
        end
    end
end
local function json(value)
    if type(value)=="string" then return '"'..value:gsub('[%z\1-\31\\"]',function(c) return string.format('\\u%04x',c:byte()) end)..'"' end
    if type(value)=="number" or type(value)=="boolean" then return tostring(value) end
    if value==nil then return "null" end
    local parts={}
    if #value>0 then for i,v in ipairs(value) do parts[i]=json(v) end;return '['..table.concat(parts,',')..']' end
    for k,v in pairs(value) do parts[#parts+1]=json(k)..':'..json(v) end
    return '{'..table.concat(parts,',')..'}'
end
boxes={}
local function verticalGap(upper,lower)
    local top,bottom=box(upper),box(lower)
    return bottom.y-(top.y+top.h)
end
local function checkCenter(first,second)
    local a,b=box(first),box(second)
    assert(math.abs(a.y+a.h/2-b.y-b.h/2)<0.01,"图标或标签与标题中线偏移")
end
if arg[1]=="assist" then
    checkCenter(A.UI.tracker.navIconBox,A.UI.tracker.navTitle)
    checkCenter(A.UI.nav,A.UI.tracker.navTitle)
    local info=A.QuestAssist.info
    assert(math.abs(verticalGap(info.text,info.hint)-A.UI.metrics.tight*A.UI:FontScale())<0.01)
    local nav=A.UI.tracker
    for _,part in ipairs({nav.navNext,nav.navNextIcon,nav.navCount}) do
        if part:IsShown() then
            local above=verticalGap(nav.navRule,part)
            local below=verticalGap(part,info.rule)
            assert(math.abs(above-below)<0.01,("下一步上下间距 %.2f / %.2f"):format(above,below))
        end
    end
elseif arg[1]=="tracker" and not A.UI.folded then
    local tracker=A.UI.tracker
    checkCenter(tracker.actionIcon,A.UI.title)
    if tracker.primaryPill:IsShown() then checkCenter(tracker.primaryPill,A.UI.title) end
    local expected=10*A.UI:FontScale()
    assert(math.abs(verticalGap(tracker.activeCardBody,tracker.camp)-expected)<0.01)
    assert(math.abs(verticalGap(tracker.camp,tracker.gear)-expected)<0.01)
end
local minimum=A.UI.metrics.gap*A.UI:FontScale()
local function checkRuleGap(upper,lower)
    assert(verticalGap(upper,lower)>=minimum-0.01,
        ("分隔线与文字净距 %.2f，要求 %.2f"):format(verticalGap(upper,lower),minimum))
end
if arg[1]=="assist" then
    local targets=A.QuestAssist.targetList
    checkRuleGap(targets.rule,targets.rows[1].label)
    if targets.rows[1].marker:IsShown() then checkRuleGap(targets.rule,targets.rows[1].marker) end
end
local tracker=A.UI.tracker
if tracker then
    if tracker.model and tracker.model.dungeonName then
        local scale=A.UI:FontScale()
        local previous
        for _,row in ipairs(tracker.rows) do
            if row:IsShown() and row.groupCard then
                local card=row.groupCard:IsShown() and row.groupCard or row.focusBg
                if row.section and row.section:IsShown() then
                    assert(math.abs(verticalGap(row.section,card)-6*scale)<0.01)
                    if previous then assert(math.abs(verticalGap(previous,row.section)-14*scale)<0.01) end
                elseif previous then assert(math.abs(verticalGap(previous,card)-8*scale)<0.01) end
                local icon,title=box(row.icon),box(row.title)
                assert(math.abs(icon.y+icon.h/2-title.y-title.h/2)<0.01)
                previous=card
            end
        end
    end
    for rule,label in pairs({[tracker.queueRule]=tracker.queueLabel,[tracker.alongRule]=tracker.alongLabel}) do
        if rule:IsShown() then
            assert(math.abs(verticalGap(rule,label)-A.UI.metrics.gap*A.UI:FontScale())<0.01)
        end
    end
end
local browser=A.UI.Browser
if A.previewTab and browser.frame:IsShown() then
    checkRuleGap(A.UI.brandSub,A.UI.brandRule)
    for _,row in ipairs(browser.rows) do
        if row:IsShown() and row.line:IsShown() and row.sub:GetText()~="" then
            if row.icon:IsShown() then checkCenter(row.levelBg:IsShown() and row.levelBg or row.icon,row.text) end
            if row.pillBg:IsShown() then checkCenter(row.pillBg,row.text) end
            local above=box(row.text).y-box(row).y
            local below=verticalGap(row.sub,row.line)
            assert(math.abs(above-below)<1 and below>=A.UI.metrics.gap*A.UI:FontScale()-1)
        end
    end
end
if arg[1]=="folded" then
    GetSubZoneText=function() return "北郡矿洞" end
    GetRealZoneText=function() return "艾尔文森林" end
    A.UI.folded=true
    A.UI:RenderTracker()
    local tracker=A.UI.tracker
    assert(not tracker.card:IsShown() and tracker.headerLine:IsShown() and tracker.experience:IsShown())
    assert(math.abs(A.UI.frame:GetHeight()-38*A.UI:FontScale())<0.01)
    assert(tracker.location:GetText()=="北郡矿洞" and tracker.area:GetText()=="艾尔文森林")
end

if arg[1]=="tracker" or arg[1]=="flight" then
    local t=A.UI.tracker
    assert(t.activeCardBody:IsShown())
    local header,body=box(t.activeCardSurface.wash),box(t.activeCardBodySurface.wash)
    assert(math.abs(header.y+header.h-body.y)<0.01,"gap between tracked title and objectives")
    local mark=t.currentMark
    local fill=box(mark.fill)
    assert(not mark.fill.mask and fill.y<body.y and fill.y+fill.h>body.y)
    for _,cap in ipairs({box(mark.upper),box(mark.lower)}) do
        assert(cap.x==fill.x and math.abs(cap.w-fill.w)<0.01 and cap.w==cap.h)
    end
    local scroll=t.currentScroll
    local height=mark:GetHeight()
    scroll.scripts.OnVerticalScroll(scroll,t.activeCardBody:GetHeight())
    assert(math.abs(mark:GetHeight()-(t.activeCard:GetHeight()-12*A.UI:FontScale()))<0.01)
    scroll.scripts.OnVerticalScroll(scroll,0)
    assert(mark:GetHeight()==height)
end
local records={}
local function visit(w,visible,clip,parentAlpha)
    visible=visible and w.shown and w.layer~="HIGHLIGHT"
    if not visible then return end
    local rect=box(w)
    local record={gradient=w.gradient,sliceMargins=w.sliceMargins,kind=w.kind,rect=rect,text=w.value,size=w.size,fontFlags=w.fontFlags,heading=w.fontEntry and w.fontEntry.heading or nil,spacing=w.spacing,color=w.color,background=w.background,border=w.border,justify=w.justify,maxLines=w.maxLines,nonSpaceWrap=w.nonSpaceWrap,clip=clip,layer=type(w.layer)=="string" and w.layer or nil,texture=w.texture,uv=w.uv,tileX=w.tileX,tileY=w.tileY}
    local opacity=(parentAlpha or 1)*(w.alpha or 1)
    if opacity<1 then record.opacity=opacity end
    if w.mask then record.mask={rect=box(w.mask),radius=w.mask.sliceMargins and w.mask.sliceMargins[1] or 6} end
    record.rotation=w.rotation
    if w.kind=="Line" then
        local function point(p)
            local r=box(p.relative);local a=anchors[p.point]
            return {r.x+r.w*a[1]+p.x,r.y+r.h*a[2]-p.y}
        end
        record.start,record.finish,record.thickness=point(w.start),point(w.finish),w.thickness
    end
    records[#records+1]=record
    local children={};for _,child in ipairs(w.children) do children[#children+1]=child end
    table.sort(children,function(a,b)
        local order={BACKGROUND=0,ARTWORK=1,OVERLAY=3}
        local aa,bb=order[a.layer] or 2,order[b.layer] or 2
        if a.frameLevel and a.frameLevel<w:GetFrameLevel() then aa=-1 end
        if b.frameLevel and b.frameLevel<w:GetFrameLevel() then bb=-1 end
        if aa~=bb then return aa<bb end
        if (a.sublevel or 0)~=(b.sublevel or 0) then return (a.sublevel or 0)<(b.sublevel or 0) end
        return a.id<b.id
    end)
    for _,child in ipairs(children) do visit(child,visible,w.kind=="ScrollFrame" and rect or clip,opacity) end
end
visit(UIParent,true)
io.write(json(records))
