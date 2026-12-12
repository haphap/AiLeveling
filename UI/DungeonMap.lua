local _,A=...
local UI=A.UI
local B=UI.Browser

-- Forever 1.60.1.70862: Map.LoadingScreenID → LoadingScreens image FileDataID.
-- Some instances intentionally share their continent's loading screen.
local loadingArt={
    [33]=131869, -- 影牙城堡
    [34]=131870, -- 暴风城监狱
    [36]=131833, -- 死亡矿井
    [43]=131882, -- 哀嚎洞穴
    [47]=131865, -- 剃刀沼泽
    [48]=131823, -- 黑暗深渊
    [70]=131876, -- 奥达曼
    [90]=131841, -- 诺莫瑞根
    [109]=131872, -- 沉没的神庙
    [129]=131864, -- 剃刀高地
    [189]=131852, -- 血色修道院
    [209]=131885, -- 祖尔法拉克
    [229]=131825, -- 黑石塔
    [230]=131824, -- 黑石深渊
    [249]=131863, -- 奥妮克希亚的巢穴
    [269]=7963776, -- 时光之穴
    [289]=131868, -- 通灵学院
    [329]=131871, -- 斯坦索姆
    [349]=131850, -- 玛拉顿
    [389]=131862, -- 怒焰裂谷
    [409]=131851, -- 熔火之心
    [429]=131835, -- 厄运之槌
    [469]=131827, -- 黑翼之巢
    [533]=131854, -- 纳克萨玛斯
    [2720]=7963776, -- 灼热盆地
    [2784]=6213069, -- 屠魔峡谷
    [2806]=7963779, -- 暗影堡
    [2807]=131866, -- 燃烧的安多哈尔
    [2817]=7963779, -- 星陨兽穴
    [2853]=7963776, -- 逆风小径
    [2875]=6514589, -- 卡拉赞墓穴
    [2921]=131854, -- 纳克萨玛斯
    [2959]=7963775, -- 达拉然城
    [2970]=7963741, -- 沉没之城
    [2974]=7963784, -- 黑喉要塞
    [2994]=7963734, -- 奥卡兹监狱
    [2998]=7963777, -- 挖掘场：湿地
    [2999]=7963782, -- 洛丹伦废墟
    [3001]=7963783, -- 塑造者之台
    [3039]=7963780, -- 克罗多克要塞
    [3065]=7963781, -- 领主大厅
    [3109]=7963776, -- 密斯特曼托庄园
}

-- Sample the same crop at four two-unit offsets; all four layers share the hero's bounds.
local heroOffsets={{-1,-1},{1,-1},{-1,1},{1,1}}
function B:PaintDungeonHeader(instance,width,height)
    local file=loadingArt[instance]
    local hero=self.hero
    hero:SetHeight(height)
    hero.warm:SetShown(not file)
    local half=math.min(0.24,height/(2*math.max(1,width)))
    local dx,dy=2/math.max(1,width),4*half/height
    for i,layer in ipairs(hero.layers) do
        layer:SetShown(file~=nil)
        if file then
            if layer.file~=file then layer:SetTexture(file);layer.file=file end
            local x,y=heroOffsets[i][1]*dx,heroOffsets[i][2]*dy
            layer:SetTexCoord(dx+x,1-dx+x,0.53-half+y,0.53+half+y)
        end
    end
    hero:Show()
end

local wings,wingLabels=A.Dungeon.atlasWings,A.Dungeon.wingLabels
local function atlasIDs(instance,ns)
    return wings[instance] or {ns and ns.InstanceMap and ns.InstanceMap.inst and ns.InstanceMap.inst[instance]}
end

-- Keep the addon's sourced drops and supplement them with the installed Forever journal.
function B:DungeonDropGroups(instance)
    local catalog=A.DungeonCatalog.dropsByInstance
    local ns=_G.DF_NS
    local journal=ns and ns.DungeonLoot
    if not journal then return catalog and catalog[instance] or {} end
    local cache=self.dropCatalog
    if not cache or cache.journal~=journal or cache.catalog~=catalog then
        cache={journal=journal,catalog=catalog,groups={}};self.dropCatalog=cache
    end
    if cache.groups[instance] then return cache.groups[instance] end
    local groups,byNpc,byName,seen={},{},{},{}
    local function source(name,npc,items,wing,base,alias)
        local prefix=(wing or "").."/"
        local g=npc and byNpc[npc] or byName[prefix..name] or alias and byName[prefix..alias]
        if not g or npc and g.npc and npc~=g.npc then
            g={name=name,npc=npc,wing=wing,observed=base and base.observed,beta=base and base.beta,items={}}
            groups[#groups+1]=g;seen[g]={}
        end
        byName[prefix..name]=g
        if alias then byName[prefix..alias]=g;g.name=name;g.alias=alias end
        if npc then g.npc=npc;byNpc[npc]=g end
        for _,item in ipairs(items) do
            local id=base and item or item[1]
            if type(id)=="number" and id>0 and not seen[g][id] then
                seen[g][id]=true;g.items[#g.items+1]=id
            end
        end
    end
    for _,g in ipairs(catalog and catalog[instance] or {}) do source(g.name,g.npc,g.items,g.wing,g) end
    for _,id in ipairs(atlasIDs(instance,ns)) do
        for _,boss in ipairs(journal[id] or {}) do
            if boss[5] and #boss[5]>0 then
                local name=boss[1]=="Trash mobs" and "普通敌人" or boss[2] or boss[1]
                source(name,tonumber(boss[4]),boss[5],wingLabels[id],nil,boss[1])
            end
        end
    end
    cache.groups[instance]=groups
    return groups
end

local statusKeys={"ready","active","open"}
local function valid(x,y,limit)
    return type(x)=="number" and type(y)=="number" and x>=0 and y>=0 and x<=limit and y<=limit
end

-- Atlas pins use illustration percentages. Outdoor pages use normalized C_Map coordinates.
function B:DungeonMapPages(e,ns)
    local pages,outdoor,quests,targets={},{},{},{}
    local m=ns and ns.MapModule
    if m and m.LayersFor and m.CustomFor and m.CustomFloorFor and m.FloorNumAt and m.Layout and m.SetTile and m.PathAt then
        local ids=atlasIDs(e.dungeon.instanceId,ns)
        for _,id in ipairs(ids) do
            local layers=m.LayersFor(id)
            local count=layers and #layers or (m.CustomFor(id) and 1 or 0)
            for i=1,count do
                local floor=m.FloorNumAt(id,i)
                local name=m.FloorName and m.FloorName(id,floor) or nil
                local wing=wingLabels[id]
                local label=name or (count>1 and ("第 "..floor.." 层") or "全图")
                pages[#pages+1]={atlas=id,index=i,floor=floor,tiled=layers~=nil,
                    label=wing and (wing.." · "..label) or label}
            end
        end
    end
    local function zone(map)
        if not outdoor[map] then
            local info=C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
            outdoor[map]={map=map,label=info and info.name or ("地图 #"..map),pins={}}
        end
        return outdoor[map]
    end
    if #pages==0 then
        for _,area in ipairs(e.dungeon.areas or {}) do
            local map=A.Data.maps and A.Data.maps[area]
            local info=map and map>0 and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
            if info and info.mapType==4 then zone(map).interior=true end
        end
    end
    local approach=e.dungeon.entryArea and A.Data.maps and A.Data.maps[e.dungeon.entryArea]
    if approach and approach>0 then
        local page=zone(approach)
        page.entrance=true;page.hint=e.dungeon.entryHint
        if A.Dungeon and A.Dungeon.WalkEntrance and #(e.dungeon.entrances or {})==0 then
            local _,gate=A.Dungeon.WalkEntrance(e.dungeon,A.state,nil,A.Data)
            if gate and valid(gate.x,gate.y,1) then
                local dest=zone(gate.map)
                dest.entrance=true
                dest.pins[#dest.pins+1]={key="entry",id=1,label=gate.label,location=dest.label,point=gate,inspectOnly=true}
            end
        end
    end
    for i,entry in ipairs(e.dungeon.entrances or {}) do
        local map=A.Data.maps and A.Data.maps[entry[1]]
        if map and map>0 and valid(entry[2],entry[3],100) then
            local p=zone(map)
            p.entrance=true
            p.pins[#p.pins+1]={key="entry",id=i,label=e.title.."入口",location=p.label,
                point={x=entry[2]/100,y=entry[3]/100},inspectOnly=true}
        end
    end
    for _,task in ipairs(e.steps or e.tasks) do
        quests[task.id]=task
        local key=statusKeys[task.group]
        local p=task.position
        if key and p and p.map and p.map>0 and valid(p.x,p.y,1) and not (p.approximate or p.areaOnly or p.startItemId) then
            local page=zone(p.map)
            page.pins[#page.pins+1]={key=key,id=task.id,task=task,label=task.title,
                location=UI.DungeonPickupStatus(task,A.state).." · "..(p.entityName or page.label),point=p}
        end
        if #pages>0 and (task.group==2 or task.group==3) and A.Data.db and A.Data.ObjectiveEntries then
            local q=A.Data:GetQuest(task.id,A.state)
            local goals=q and A.Data:ObjectiveEntries(q,A.state)
            for _,npc in ipairs(goals and goals[1] or {}) do
                local id=npc[1]
                if id then
                    targets[id]=targets[id] or {};targets[id][#targets[id]+1]=task
                end
            end
        end
    end
    local zones={}
    for _,page in pairs(outdoor) do zones[#zones+1]=page end
    table.sort(zones,function(a,b)
        if a.interior~=b.interior then return a.interior==true end
        if a.entrance~=b.entrance then return a.entrance==true end
        return a.map<b.map
    end)
    for _,page in ipairs(zones) do
        if page.entrance then page.label="入口 · "..page.label end
        pages[#pages+1]=page
    end
    return pages,quests,targets
end

local function atlasPins(page,ns,quests,targets,groups)
    local pins={}
    local function add(key,id,x,y,label,location,task,boss)
        if valid(x,y,100) then
            pins[#pins+1]={key=key,id=id,point={x=x/100,y=y/100},label=label,location=location,
                task=task,boss=boss,inspectOnly=not (task or boss)}
        end
    end
    local markers=ns.MapPins and ns.MapPins[page.atlas] or {}
    for _,p in ipairs(markers.quest or {}) do
        local task=quests[p[3]]
        if task and (p[4] or 1)==page.floor then
            add("site",task.id,p[1],p[2],task.title,UI.DungeonPickupStatus(task,A.state)..
                (p[5] and p[5]~="" and (" · "..p[5]) or ""),task)
        end
    end
    for i,p in ipairs(markers.entrance or {}) do
        if (p[4] or 1)==page.floor then add("entry",i,p[1],p[2],"出入口",page.label) end
    end
    local m=ns.MapModule
    for _,p in ipairs(m.PinsFor and m.PinsFor(page.atlas,page.floor) or {}) do
        local npc=tonumber(p.npc)
        local name=p.zh or p.en
        local index
        for i,g in ipairs(groups) do
            if (npc and g.npc==npc) or (not g.wing or g.wing==wingLabels[page.atlas]) and (g.name==name or g.name==p.en or g.alias==p.en) then
                index=i;npc=npc or g.npc;break
            end
        end
        add("boss",npc or name,p.left,p.top,name,index and (#groups[index].items.." 件掉落") or "首领",nil,index)
        for _,task in ipairs(targets[npc] or {}) do
            add("site",task.id,p.left,p.top,task.title,"任务目标 · "..name,task)
        end
    end
    return pins
end

local function drawFloor(canvas,page,m,width)
    if canvas.floorPage==page and canvas:GetWidth()==width then return canvas:GetHeight() end
    local height=width*m.ART_H/m.ART_W
    canvas:SetSize(width,height);canvas.map=nil
    for _,t in ipairs(canvas.tiles) do t:Hide() end
    local function tile(i,x,y,w,h)
        local t=canvas.tiles[i] or canvas:CreateTexture(nil,"BACKGROUND")
        canvas.tiles[i]=t;t:SetDrawLayer("BACKGROUND");t:ClearAllPoints()
        t:SetPoint("TOPLEFT",canvas,"TOPLEFT",x,-y);t:SetSize(w,h);t:Show()
        return t
    end
    local id,i=page.atlas,page.index
    local file,v
    if page.tiled then file,v=m.CustomFloorFor(id,i) else file,v=m.CustomFor(id) end
    if file then
        local t=tile(1,0,0,width,height);t:SetTexture(file);t:SetTexCoord(0,1,0,v or 1)
    else
        local path=m.PathAt(id,i)
        if not path then return 0 end
        local fixed=m.TILE_FIX and m.TILE_FIX[id] and m.TILE_FIX[id][m.ArtIdx(id,i)]
        for _,p in ipairs(m.Layout(width,height)) do
            local t=tile(p.n,p.x,p.y,p.w,p.h)
            m.SetTile(t,id,i,path,p.n,fixed and fixed[p.n]);t:SetTexCoord(p.u0,p.u1,p.v0,p.v1)
        end
    end
    canvas.floorPage=page
    return height
end

function B:DungeonMap(view,e,groups,top,width,filter)
    local atlas=view.atlas
    if not atlas then
        atlas=CreateFrame("Frame",nil,view);view.atlas=atlas
        atlas.canvas=CreateFrame("Frame",nil,atlas);atlas.canvas.pins={};atlas.canvas.tiles={}
        local canvas=atlas.canvas
        if canvas.CreateMaskTexture then
            local mask=canvas:CreateMaskTexture()
            mask:SetTexture("Interface\\AddOns\\AiLeveling\\Media\\map-mask.tga","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(canvas)
            if mask.SetTextureSliceMargins then mask:SetTextureSliceMargins(8,8,8,8) end
            canvas.mapMask=mask
            canvas.maskedTiles=0
        end
        local vignette=canvas:CreateTexture(nil,"ARTWORK",nil,1)
        vignette:SetAllPoints(canvas)
        vignette:SetTexture("Interface\\AddOns\\AiLeveling\\Media\\map-vignette.tga")
        if vignette.SetTextureSliceMargins then vignette:SetTextureSliceMargins(42,42,42,42) end
        if canvas.mapMask then vignette:AddMaskTexture(canvas.mapMask) end
        local rim=UI:Hairline(canvas,{11/255,12/255,15/255,0.8},8)
        for _,edge in ipairs(rim.edges) do edge:SetDrawLayer("OVERLAY",0) end
        atlas.canvas.pinHeading="副本地点";atlas.canvas.clusterOnly=true
        atlas.canvas.pinOrder={"entry","ready","active","open","site","boss"}
        atlas.canvas.icons={entry="entry",site="target",boss="gear"}
        atlas.note=UI:Text(atlas,"guideNote",UI.colors.muted)
        atlas.resize=UI:ListButton(atlas,"放大地图",1,function()
            view.mapWide=not view.mapWide
            self:DungeonDetail(self.selected)
        end,"guideLabel")
        atlas.resize:SetPoint("TOPRIGHT")
        atlas.layer=UI:ListButton(atlas,"",1,function(button)
            UI:Menu(button,function(_,menu)
                for _,page in ipairs(atlas.pages) do
                    menu:CreateButton(page.label,function() view.mapPage=page;self:DungeonDetail(self.selected) end)
                end
            end)
        end)
    end
    local ns=_G.DF_NS
    local steps=e.steps or e.tasks
    if atlas.tasks~=steps or atlas.ns~=ns or atlas.instance~=e.dungeon.instanceId then
        local previous=view.mapPage
        atlas.pages,atlas.quests,atlas.targets=self:DungeonMapPages(e,ns)
        atlas.tasks,atlas.ns,atlas.instance=steps,ns,e.dungeon.instanceId
        view.mapPage=nil
        for _,page in ipairs(atlas.pages) do
            if previous and page.atlas==previous.atlas and page.index==previous.index and page.map==previous.map then view.mapPage=page;break end
        end
    end
    local page=view.mapPage or atlas.pages[1]
    view.mapPage=page
    local canExpand=page and width and width<view:GetWidth()
    if not canExpand then view.mapWide=false end
    width=(not page or view.mapWide) and view:GetWidth() or width or view:GetWidth()
    atlas:SetPoint("TOPLEFT",0,-top);atlas:SetWidth(width);atlas:Show()
    atlas.layer:SetShown(page~=nil)
    atlas.resize:SetShown(canExpand and true or false)
    local y,height=0,0
    if page then
        atlas.resize.text:SetText(view.mapWide and "还原地图" or "放大地图")
        local buttonWidth=math.ceil(atlas.resize.text:GetStringWidth())+2*UI.metrics.padding
        atlas.resize:SetWidth(buttonWidth)
        atlas.layer:SetPoint("TOPLEFT");atlas.layer:SetWidth(canExpand and width-buttonWidth-UI.metrics.tight or width)
        atlas.layer.text:SetWidth(atlas.layer:GetWidth()-UI.metrics.gap)
        atlas.layer.text:SetText(page.label..(#atlas.pages>1 and "  ▼" or ""))
        atlas.layer:SetEnabled(#atlas.pages>1)
        y=atlas.layer:GetHeight()+UI.metrics.tight
        local canvas=atlas.canvas
        canvas:SetPoint("TOPLEFT",0,-y)
        if page.atlas then
            height=drawFloor(canvas,page,ns.MapModule,width)
            if not page.pins then page.pins=atlasPins(page,ns,atlas.quests,atlas.targets,groups) end
        else canvas.floorPage=nil;height=UI.DrawMapArt(canvas,page.map,width) end
        if canvas.mapMask then
            for i=canvas.maskedTiles+1,#canvas.tiles do
                canvas.tiles[i]:AddMaskTexture(canvas.mapMask)
            end
            canvas.maskedTiles=#canvas.tiles
        end
        for _,pin in ipairs(page.pins) do
            if (pin.task or pin.boss) and not pin.select then
                pin.selectLabel=pin.task and "点击查看任务" or "点击查看装备掉落"
                pin.select=function()
                    GameTooltip:Hide()
                    view.mapWide=false
                    if pin.task then view.tab="quests";view.expanded=pin.task.id
                    else view.tab="loot";view.boss=pin.boss end
                    self:DungeonDetail(self.selected)
                    if view.stackedTabsTop then
                        local limit=math.max(0,view:GetHeight()-self.info:GetHeight())
                        self.info:SetVerticalScroll(math.min(view.stackedTabsTop,limit))
                    end
                    local row
                    if pin.task then
                        for _,r in ipairs(view.rows) do if r.questId==pin.task.id and r:IsShown() then row=r;break end end
                    end
                    if row then
                        local limit=math.max(0,view.questContent:GetHeight()-view.questScroll:GetHeight())
                        view.questScroll:SetVerticalScroll(math.min(row.scrollOffset,limit))
                    end
                end
            end
        end
        local pins=page.pins
        if filter then
            if page.filter~=filter then
                page.filter=filter;page.filteredPins={}
                for _,pin in ipairs(pins) do
                    if not pin.task or pin.task.group==filter then
                        page.filteredPins[#page.filteredPins+1]=pin
                    end
                end
            end
            pins=page.filteredPins
        end
        if height>0 then UI.PlaceMapPins(canvas,pins,width,height);y=y+height+UI.metrics.tight end
    end
    atlas.canvas:SetShown(height>0)
    atlas.resize:SetEnabled(height>0 or view.mapWide)
    local note
    if not page then note="此副本尚未收录地图与地点。"
    elseif height==0 then note="此图层的底图暂不可用。"
    elseif page.atlas then note=UI:Icon("target",13).." 任务地点    "..UI:Icon("gear",13).." 首领    "..UI:Icon("entry",13).." 出入口"
    else note=UI:Icon("accept",13).." 接取    "..UI:Icon("active",13).." 目标    "..UI:Icon("turnin",13).." 交付    "..UI:Icon("entry",13).." 副本入口" end
    if page and page.hint then note=note.."\n"..page.hint end
    if page and not (atlas.pages[1].atlas or atlas.pages[1].interior) then note=note.." · 暂无副本分层图" end
    atlas.note:SetPoint("TOPLEFT",0,-y);atlas.note:SetWidth(width);atlas.note:SetText(note)
    y=y+atlas.note:GetStringHeight()+UI.metrics.gap;atlas:SetHeight(y)
    return top+y
end
