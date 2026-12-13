local _, A = ...
A.UI.Settings = {}
local S=A.UI.Settings

function S:Create(parent)
    self.frame=CreateFrame("Frame",nil,parent)
    self.frame:SetPoint("TOPLEFT",18,-94);self.frame:SetPoint("BOTTOMRIGHT",-18,18)
    self.groups,self.controls,self.groupTabs={},{},{}
    local names={"路线规划","界面显示","任务辅助","数据与兼容","背包整理","队伍协作","地图与导航"}
    self.sectionTitle=A.UI:Text(self.frame,"questHeading")
    self.sectionTitle:SetPoint("TOPLEFT",180,0)
    self.sectionNote=A.UI:Text(self.frame,"guideLabel",A.UI.colors.muted)
    self.sectionNote:SetPoint("TOPLEFT",180,-32)
    self.sections=names
    self.notes={"规划时长、组队职责和输出偏好","窗口、字体和背景透明度","接交任务、道具和交互提示",
        "角色配置、统计和诊断工具","背包空间与物品处理","队友状态与任务共享","路线、地图标记和导航提示"}
    for tab,i in ipairs({1,2,7,3,4,5,6}) do
        local group=CreateFrame("Frame",nil,self.frame)
        self.groups[i]=group
        local b=A.UI:ListButton(self.frame,names[i],158,function() self:SelectGroup(i) end,"body")
        b:SetPoint("TOPLEFT",0,-(tab-1)*36);b:SetHeight(34)
        b.text:ClearAllPoints();b.text:SetPoint("LEFT",12,0)
        b.rail=b:CreateTexture(nil,"ARTWORK")
        b.rail:SetColorTexture(unpack(A.UI.colors.gold))
        b.rail:SetPoint("TOPLEFT",0,-6);b.rail:SetSize(3,22)
        self.groupTabs[i]=b;group:SetShown(i==1)
    end
    local function position(row,rows)
        rows=rows or 8
        return math.floor(row/rows)*286,-(row%rows)*40
    end
    local function check(group,key,label,row)
        local api=A.UI.daylight
        local b=api and api.Switch(self.groups[group]) or A.UI:CheckButton(self.groups[group])
        if api then
            b.Text=A.UI:Text(self.groups[group],"body")
            b.Text:SetPoint("LEFT",b,"RIGHT",8,0)
            b.SetChecked=function(_,on) b.SetOn(on) end
        end
        b:SetPoint("TOPLEFT",position(row,group==3 and 9 or 8));b.Text:SetText(label);b.Text:SetWidth(238)
        if not api then A.UI:RegisterFont(b.Text,"body");b.Text:SetTextColor(unpack(A.UI.colors.white)) end
        b:SetScript("OnClick",function()
            local on=api and A.settings[key]~=true or not api and b:GetChecked()==true
            b:SetChecked(on);A:SetOption(key,on)
        end)
        self.controls[#self.controls+1]={button=b,key=key}
    end
    local function choice(group,key,label,values,names,row,menu)
        local function selectValue(value)
            A:SetOption(key,value)
            self:Refresh()
        end
        local b=A.UI:Button(self.groups[group],label,270,function(owner)
            if menu then
                A.UI:Menu(owner,function(_,list)
                    for i,value in ipairs(values) do
                        list:CreateButton(names[i],function() selectValue(value) end)
                    end
                end)
                return
            end
            local index=1
            for i,v in ipairs(values) do if A.settings[key]==v then index=i%#values+1;break end end
            selectValue(values[index])
        end)
        b:SetHeight(34);b.text:ClearAllPoints();b.text:SetPoint("LEFT",12,0)
        b.text:SetWidth(120);b.text:SetJustifyH("LEFT");b.text:SetMaxLines(2)
        b.readout=A.UI:Text(b,"guideLabel",A.UI.colors.gold)
        b.readout:SetPoint("RIGHT",-12,0);b.readout:SetJustifyH("RIGHT");b.readout:SetWidth(124);b.readout:SetMaxLines(2)
        b:SetPoint("TOPLEFT",position(row))
        self.controls[#self.controls+1]={button=b,key=key,label=label,values=values,names=names}
    end
    choice(1,"minutes","游戏时间",{15,30,45,60,90,120,180,240},{"15 分钟","30 分钟","45 分钟","60 分钟","90 分钟","120 分钟","180 分钟","240 分钟"},0)
    choice(1,"role","副本职责",{"DAMAGER","TANK","HEALER"},{"输出","坦克","治疗"},1)
    check(1,"dungeons","允许自动推荐副本",2)
    choice(1,"waitMinutes","等队估计",{0,5,10,15,20,30,45,60},{"0 分钟","5 分钟","10 分钟","15 分钟","20 分钟","30 分钟","45 分钟","60 分钟"},3)
    choice(1,"damageStyle","输出属性",{"auto","strength","agility","ranged","caster","hybrid"},{"自动","近战力量","近战敏捷","远程物理","施法输出","混合属性"},4)
    choice(1,"gearPreference","装备偏好",{"nearby","xp"},{"接近经验率时比较装备","按经验率选择"},5)
    local auto=A.UI:Button(self.groups[1],"恢复自动选择",270,function()
        local ok,why=A.Selection:Automatic();if not ok then A:Message(why) end
    end)
    auto:SetPoint("TOPLEFT",position(6))
    local hint=A.UI:Text(self.groups[1],"caption")
    hint:SetPoint("TOPLEFT",286,0);hint:SetWidth(268)
    hint:SetText("在练级区域选择任务地点，在任务链页锁定目标或暂缓整链。\n\n在副本页结束当前行程后，恢复自动升级。")
    local talents=A.UI:Button(self.groups[1],"打开天赋方案",270,function() A.Talents:Show() end)
    talents:SetPoint("TOPLEFT",hint,"BOTTOMLEFT",0,-A.UI.metrics.padding)
    check(1,"classAlerts","职业任务解锁时弹窗提醒",12)
    check(1,"dungeonAlerts","副本达到推荐等级时弹窗提醒",13)
    check(1,"runStats","记录小队副本统计",14)
    check(1,"runAlerts","进出副本与重置提醒",15)
    choice(2,"fontScale","字号",{0.85,1,1.1,1.2},{"85%","标准（100%）","110%","120%"},0)
    choice(2,"scale","界面缩放",{0.75,0.85,1,1.15,1.3,1.5},{"75%","85%","100%","115%","130%","150%"},1)
    choice(2,"alpha","导航箭头与距离不透明度",{0.2,0.5,0.75,0.85,0.94,1},{"20%","50%","75%","85%","94%","100%"},2)
    choice(2,"density","卡片密度",{"compact","normal","expanded"},{"紧凑","标准","展开"},3)
    check(2,"lockWindow","锁定窗口位置和大小",4)
    check(2,"combatFold","战斗中收起解释区",5)
    choice(2,"backgroundStyle","背景颜色",{"default","charcoal","navy","brown"},{"默认","炭黑","深蓝","暖棕"},8,true)
    local slider=CreateFrame("Slider",nil,self.groups[2])
    self.backgroundTransparency=slider
    local x,y=position(9)
    slider:SetPoint("TOPLEFT",x,y-21);slider:SetSize(270,16)
    slider:SetOrientation("HORIZONTAL");slider:SetMinMaxValues(0,100)
    slider:SetValueStep(1);slider:SetObeyStepOnDrag(true)
    local track=slider:CreateTexture(nil,"BACKGROUND");track:SetHeight(3)
    track:SetPoint("LEFT");track:SetPoint("RIGHT");track:SetColorTexture(unpack(A.UI.colors.muted))
    local thumb=slider:CreateTexture(nil,"ARTWORK");thumb:SetSize(10,16)
    thumb:SetColorTexture(unpack(A.UI.colors.gold));slider:SetThumbTexture(thumb)
    local label=A.UI:Text(slider,"caption");label:SetPoint("BOTTOMLEFT",slider,"TOPLEFT",0,1)
    label:SetText("全局背景透明度")
    slider.percent=A.UI:Text(slider,"caption");slider.percent:SetPoint("BOTTOMRIGHT",slider,"TOPRIGHT",0,1)
    local function apply(value)
        value=math.floor(value+0.5)
        A:SetBackgroundTransparency(value)
        slider.percent:SetText(value.."%")
    end
    slider:SetScript("OnValueChanged",function(_,value)
        if not slider.syncing then apply(value) end
    end)
    slider:SetScript("OnMouseUp",function(_,button)
        if button=="LeftButton" then apply(slider:GetValue()) end
    end)
    local backgroundHint=A.UI:Text(self.groups[2],"caption")
    backgroundHint:SetPoint("TOPLEFT",286,-88);backgroundHint:SetWidth(270)
    backgroundHint:SetText("拖动可同时调整所有面板的底色。0% 为实心，100% 为全透明。")
    choice(7,"mapTaskScope","AILeveling 任务标记",{"all","route","off"},{"全部候选任务","仅当前行程","关闭"},0)
    check(7,"pins","在大地图显示",1)
    check(7,"minimapPins","在小地图显示",2)
    check(7,"routes","显示目的地连线",3)
    check(7,"dangerMap","显示危险怪与巡逻位置",4)
    check(7,"arrow","显示内置方向箭头",8)
    check(7,"waypointUI","优先使用 WaypointUI 导航",9)
    choice(7,"distanceUnits","距离单位",{"yards","meters"},{"码","米"},10)
    check(7,"transportHints","显示交通使用说明",11)
    local mapHint=A.UI:Text(self.groups[7],"caption")
    mapHint:SetPoint("TOPLEFT",0,-224);mapHint:SetWidth(268)
    mapHint:SetText("全部候选：显示可接、可做、可交任务。\n\n仅当前行程：只显示已安排的步骤。\n\n关闭：任务标记交给其他插件显示。")
    local navHint=A.UI:Text(self.groups[7],"caption")
    navHint:SetPoint("TOPLEFT",286,-184);navHint:SetWidth(268)
    navHint:SetText("AILeveling 显示行程步骤。WaypointUI 显示方向和距离；地图不支持标点时可用内置箭头。")
    check(3,"items","在下一步框体显示任务物品按钮",0)
    check(3,"highlight","高亮背包任务物品",1)
    check(3,"quantity","显示物品数量",2)
    check(3,"missingChecks","显示物品缺失提醒",3)
    check(3,"rewardAdvice","显示装备与奖励建议",4)
    check(3,"sound","提示音（战斗外）",5)
    check(3,"worldHighlight","高亮附近可交互物件",6)
    check(3,"autoAccept","自动接取建议任务",7)
    check(3,"autoTurnIn","自动交付完成任务",8)
    check(3,"targets","显示 NPC 头像列表、目标与队长按钮",9)
    check(3,"autoTaxi","自动乘坐计划航线",10)
    check(3,"scanRares","发现附近稀有怪",11)
    check(3,"autoTrain","自动学习已选训练项目",12)
    check(3,"autoBind","自动确认已安排的炉石绑定",13)
    check(3,"emergency","低血量急救高亮与溺水提醒",14)
    check(3,"autoGossip","自动继续当前任务的单选对话",15)
    check(3,"markTargets","任务 NPC 姓名板与选中标记",16)
    local binding=A.UI:Text(self.groups[3],"caption")
    binding:SetPoint("TOPLEFT",0,-364);binding:SetWidth(554)
    binding:SetText("战斗外右键拖动物品图标，或左键拖动说明。目标按钮左键选中，右键标记，滚轮／中键切换。\n按住 Shift 临时手动操作，多选奖励由你选择。")
    check(4,"learn","本地记录耗时与任务地点",0)
    local reset=A.UI:Button(self.groups[4],"重置本地统计",270,function()
        A.char.samples={}
        if A.DungeonRuns then A.DungeonRuns:Clear() end
        A.char.combatHistory=nil
        A.char.siteObservations=nil
        if A.CombatXP then A.CombatXP.site,A.CombatXP.pull,A.CombatXP.drop,A.CombatXP.visit=nil,nil,nil,nil end
        A.Dungeon.runSample=nil;A.Dungeon.taskActivity=nil;A.Transport:InvalidateSample()
        if A.Hearth then A.Hearth:InvalidateSample() end
        if A.ready then A.State:Refresh(true) end
    end)
    reset:SetPoint("TOPLEFT",position(1))
    local resume=A.UI:Button(self.groups[4],"清除暂缓、忽略与锁定",270,function()
        A.char.skipped,A.char.locked={},nil;A.char.deferredChains={};A.Selection:Clear()
        if A.ready then A.State:Refresh(true) end
    end)
    resume:SetPoint("TOPLEFT",position(2))
    local diagnostic=A.UI:Button(self.groups[4],"查看可复制诊断",270,function() A.UI:ShowText(A:Diagnostics(),"运行诊断") end)
    diagnostic:SetPoint("TOPLEFT",position(3))
    local defaults=A.UI:Button(self.groups[4],"恢复设置与窗口位置",270,function() A:RestoreSettings() end)
    defaults:SetPoint("TOPLEFT",position(4))
    check(4,"levelingStats","记录练级时间与经验",5)
    local leveling=A.UI:Button(self.groups[4],"查看练级统计",270,function() A.UI:ShowText(A.LevelingTracker:Report(),"练级统计") end)
    leveling:SetPoint("TOPLEFT",position(6))
    local history=A.UI:Button(self.groups[4],"刷新并查看已完成任务",270,function() A.UI:ShowText(A:QuestHistory(),"已完成任务") end)
    history:SetPoint("TOPLEFT",position(7))
    self.profile=A.UI:Button(self.groups[4],"配置",270,function()
        local names={};for name in pairs(A.db.profiles) do names[#names+1]=name end
        table.sort(names)
        for i,name in ipairs(names) do if name==A.char.profile then A:SelectProfile(names[i%#names+1]);break end end
    end)
    self.profile:SetPoint("TOPLEFT",position(8));self.profile.text:SetWidth(258);self.profile.text:SetMaxLines(1)
    self.profileName=A.UI:Input(self.groups[4],{})
    self.profileName:SetSize(258,30);self.profileName:SetPoint("TOPLEFT",292,-40)
    self.profileName:SetAutoFocus(false);self.profileName:SetMaxLetters(32)
    A.UI:RegisterFont(self.profileName,"body")
    self.profileName:SetText("新配置")
    self.profileName:SetScript("OnEscapePressed",function(box) box:ClearFocus() end)
    local function copyProfile()
        local ok,why=A:CopyProfile(self.profileName:GetText())
        if ok then self.profileName:ClearFocus() else A:Message(why) end
    end
    local copy=A.UI:Button(self.groups[4],"以此名称复制当前配置",270,copyProfile)
    copy:SetPoint("TOPLEFT",position(10))
    self.profileName:SetScript("OnEnterPressed",copyProfile)
    local useDefault=A.UI:Button(self.groups[4],"设为新角色默认配置",270,function()
        A.db.defaultProfile=A.char.profile;self:Refresh()
    end)
    useDefault:SetPoint("TOPLEFT",position(11))
    self.deleteProfile=A.UI:Button(self.groups[4],"删除当前配置",270,function()
        local ok,why=A:DeleteProfile(A.char.profile);if not ok then A:Message(why) end
    end)
    self.deleteProfile:SetPoint("TOPLEFT",position(12))
    self.profileHint=A.UI:Text(self.groups[4],"caption");self.profileHint:SetPoint("TOPLEFT",286,-200);self.profileHint:SetWidth(268)
    self.summary=A.UI:Text(self.groups[4],"caption");self.summary:SetPoint("TOPLEFT",self.profileHint,"BOTTOMLEFT",0,-A.UI.metrics.gap);self.summary:SetWidth(268)
    check(5,"autoSellJunk","到店出售垃圾（灰色及手动标记）",0)
    choice(5,"maxSoulShards","灵魂碎片保留",{0,5,10,15,20,30,40,100},{"0","5","10","15","20","30","40","100"},1)
    self.bagSummary=A.UI:Text(self.groups[5],"body");self.bagSummary:SetPoint("TOPLEFT",286,-4);self.bagSummary:SetWidth(268)
    local instruction=A.UI:Text(self.groups[5],"caption");instruction:SetPoint("TOPLEFT",0,-96);instruction:SetWidth(554)
    instruction:SetText("拖入物品或输入物品 ID／链接，选择垃圾或保留。\n任务物品与炉石始终保留；灵魂袋内的碎片保留。")
    self.junkItem=A.UI:Input(self.groups[5],{})
    self.junkItem:SetSize(548,30);self.junkItem:SetPoint("TOPLEFT",instruction,"BOTTOMLEFT",6,-A.UI.metrics.gap)
    self.junkItem:SetAutoFocus(false);self.junkItem:SetMaxLetters(256);A.UI:RegisterFont(self.junkItem,"body")
    self.junkItem:SetScript("OnEscapePressed",function(box) box:ClearFocus() end)
    self.junkItem:SetScript("OnTextChanged",function() self:RefreshBags() end)
    self.junkItem:SetScript("OnReceiveDrag",function(box)
        local kind,id=GetCursorInfo()
        if kind=="item" then box:SetText(tostring(id));ClearCursor();self:RefreshBags() end
    end)
    local function mark(value)
        local ok,why=A.Merchant:MarkJunk(self:JunkItemID(),value)
        self.bagMessage=not ok and why or nil;self.junkItem:ClearFocus();self:RefreshBags()
    end
    local junk=A.UI:Button(self.groups[5],"标为垃圾",174,function() mark(true) end);junk:SetPoint("TOPLEFT",self.junkItem,"BOTTOMLEFT",-6,-A.UI.metrics.gap)
    local keep=A.UI:Button(self.groups[5],"保留此物品",174,function() mark(false) end);keep:SetPoint("TOPLEFT",self.junkItem,"BOTTOMLEFT",184,-A.UI.metrics.gap)
    local resetJunk=A.UI:Button(self.groups[5],"恢复此物品默认分类",174,function() mark(nil) end);resetJunk:SetPoint("TOPLEFT",self.junkItem,"BOTTOMLEFT",374,-A.UI.metrics.gap)
    self.junkLabel=A.UI:Text(self.groups[5],"body");self.junkLabel:SetPoint("TOPLEFT",junk,"BOTTOMLEFT",0,-A.UI.metrics.gap);self.junkLabel:SetWidth(554)
    self.discard=A.UI:Button(self.groups[5],"丢弃价值最低的一组垃圾",554,function()
        local ok,why=A.Merchant:Discard(self.discardItem)
        self.bagMessage=not ok and why or nil;self:RefreshBags()
    end)
    self.discard:SetPoint("TOPLEFT",self.junkLabel,"BOTTOMLEFT",0,-A.UI.metrics.padding);self.discard:SetHeight(42);self.discard.text:SetWidth(534);self.discard.text:SetMaxLines(2)
    self.groups[5]:SetScript("OnShow",function() self:RefreshBags() end)
    for _,event in ipairs({"BAG_UPDATE_DELAYED","GET_ITEM_INFO_RECEIVED","PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED"}) do self.groups[5]:RegisterEvent(event) end
    self.groups[5]:SetScript("OnEvent",function() if self.frame:IsShown() and self.groups[5]:IsShown() then self:RefreshBags() end end)
    check(6,"partySync","与队友同步任务与进度",0)
    check(6,"autoShareQuests","接取后自动共享任务",1)
    check(6,"partyAnnouncements","队伍聊天：升级、完成及飞行",2)
    local share=A.UI:Button(self.groups[6],"共享当前任务",270,function()
        local action=A.Navigation:Current()
        local _,why=A.Party:ShareQuest(action and action.questId)
        A:Message(why)
    end);share:SetPoint("TOPLEFT",position(3))
    local hint=A.UI:Text(self.groups[6],"caption");hint:SetPoint("TOPLEFT",0,-176);hint:SetWidth(268)
    hint:SetText("任务与进度在同样安装 AiLeveling 的队友之间显示。\n\n原生任务共享会向队友发送接取请求。按住 Shift 接任务可临时跳过自动共享。")
    self.partyText=A.UI:Text(self.groups[6],"body");self.partyText:SetPoint("TOPLEFT",286,0);self.partyText:SetWidth(268)
    self.groups[6]:SetScript("OnShow",function() if A.Party then A.Party:RefreshUI() end end)
    self.frame:Hide()
end

function S:SelectGroup(index)
    self.group=index
    local compact=A.UI.details:GetHeight()<620
    self.sectionNote:SetShown(not compact)
    local selected=self.groups[index]
    selected:ClearAllPoints()
    selected:SetPoint("TOPLEFT",180,compact and -38 or -68)
    selected:SetPoint("BOTTOMRIGHT")
    self.sectionTitle:SetText(self.sections[index])
    self.sectionNote:SetText(self.notes[index])
    for i,group in ipairs(self.groups) do
        self.groupTabs[i].rail:SetShown(i==index)
        group:SetShown(i==index);A.UI:MarkChoice(self.groupTabs[i],i==index)
    end
end

function S:ShowParty()
    A.UI.details:Show();A.UI:SelectTab(5)
    self:SelectGroup(6)
    A.Party:RefreshUI()
end

function S:JunkItemID()
    local text=self.junkItem:GetText()
    return tonumber(text:match("item:(%d+)")) or tonumber(text)
end

function S:ShowBags()
    A.UI.details:Show();A.UI:SelectTab(5)
    self:SelectGroup(5)
    self:RefreshBags()
end

function S:RefreshBags()
    if not A.Merchant or not A.ready then return end
    local id=self:JunkItemID()
    local name,_,quality
    if id and id>0 and id<2147483648 and id%1==0 then name,_,quality=C_Item.GetItemInfo(id) end
    self.junkLabel:SetText(self.bagMessage or (name and (name.." · "..(A.Merchant:IsJunk(id,quality) and "垃圾" or "保留")) or "请选择背包物品"))
    local free=0
    for bag=0,NUM_BAG_SLOTS or 4 do
        local count,family=C_Container.GetContainerNumFreeSlots(bag)
        if family==0 then free=free+(count or 0) end
    end
    self.bagSummary:SetText("通用背包空格："..free..(A.state.class=="WARLOCK" and ("\n灵魂碎片："..C_Item.GetItemCount(6265,false,false,false)) or ""))
    for _,control in ipairs(self.controls) do if control.key=="maxSoulShards" then control.button:SetShown(A.state.class=="WARLOCK") end end
    self.discardItem=A.Merchant:DiscardCandidate()
    local item=self.discardItem
    self.discard.text:SetText(item and ("丢弃："..(item.link or item.name).." ×"..item.count) or "暂无可丢弃的垃圾")
    self.discard:SetEnabled(item~=nil and not InCombatLockdown())
end

function S:Refresh()
    self:SelectGroup(self.group or 1)
    local slider,settings=self.backgroundTransparency,A.settings
    local value=settings.hudTransparency
    slider.syncing=true
    slider:SetValue(value)
    slider.syncing=nil
    local uniform=settings.trackerTransparency==value and settings.detailTransparency==value
    slider.percent:SetText(uniform and value.."%" or "沿用各面板设置")
    self.profile:SetEnabled(A.db~=nil)
    self.deleteProfile:SetEnabled(A.db~=nil and A.char.profile~=A.db.defaultProfile)
    self.profile.text:SetText("配置："..(A.char.profile or "默认").."  >")
    self.profileHint:SetText("更改自动保存 · 点击配置名切换\n新角色默认："..(A.db and A.db.defaultProfile or "默认"))
    for _,c in ipairs(self.controls) do
        if c.values then
            local value=tostring(A.settings[c.key])
            for i,v in ipairs(c.values) do if A.settings[c.key]==v then value=c.names[i] end end
            c.button.text:SetText(c.label);c.button.readout:SetText(value)
        else c.button:SetChecked(A.settings[c.key]) end
    end
    self.summary:SetText("版本："..A.version.."\n已索引任务："..(A.Data.count or 0)..
        "\n任务／奖励／经验："..(A.TaskGuide and table.concat({A.TaskGuide.Counts()},"／") or "0／0／0")..
        "\n服务 NPC："..(A.Data.serviceCount or 0))
    if self.groups[5]:IsShown() then self:RefreshBags() end
    if A.Party then A.Party:RefreshUI() end
end
