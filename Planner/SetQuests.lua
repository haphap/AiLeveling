local _,A=...
local S={}
A.SetQuests=S

-- Forever QuestieDB. Exchange IDs differ by faction, including the two new
-- class/faction combinations. Material and summon branches regroup on the right.
-- First exchange (A/H), left and right branches (zero-based), T0 inputs in order.
local classes={
    DRUID={84147,84155,1,0,16714,16716,16717,16715,16719,16718,16720,16706},
    HUNTER={84148,84156,2,3,16681,16680,16676,16675,16678,16679,16677,16674},
    MAGE={84149,84157,0,2,16683,16685,16684,16682,16687,16689,16686,16688},
    PALADIN={84150,97411,3,0,16722,16723,16724,16725,16728,16729,16727,16726},
    PRIEST={84151,84158,3,2,16697,16696,16692,16691,16694,16695,16693,16690},
    ROGUE={84152,84159,2,1,16710,16713,16712,16711,16709,16708,16707,16721},
    SHAMAN={97447,84160,3,0,16671,16673,16672,16670,16668,16669,16667,16666},
    WARLOCK={84153,84161,1,3,16703,16702,16705,16704,16699,16701,16698,16700},
    WARRIOR={84154,84162,0,1,16735,16736,16737,16734,16732,16733,16731,16730},
}
local setSlots={[5]=9,[6]=6,[7]=10,[8]=8,[9]=7,[10]=3,[11]=1,[12]=5}
local stages={
    {last=1,firstItem=5,lastItem=5,label="护腕"},
    {last=8,firstItem=6,lastItem=7,label="腰带、手套"},
    {last=17,firstItem=8,lastItem=10,label="长靴、护腿、肩甲"},
    {last=29,firstItem=11,lastItem=12,label="头盔、胸甲"},
}
local rightMaterials={8986,8985,8987,8988}
function S.Guide(s)
    local c=classes[s.class]
    if not c or (s.faction~="Alliance" and s.faction~="Horde") then return end
    local h=s.faction=="Horde"
    local first=c[h and 2 or 1]
    local stride=first>=97000 and 1 or 16
    -- 9032 is present in old Horde records. Only follow it with live evidence.
    local alternate=h and (s.quests[9032] or s.completed[9032] or A.Eligibility.Offered(9032,s))
    local steps={first,h and 8923 or 8922,8921,8924,8925,8928,h and 8978 or 8977,first+stride,
        h and 8930 or 8929,8945,8946,8947,8948,8949,8950,9015,first+2*stride,
        alternate and 9032 or 8960,8961,8962+c[3],8966+c[3],8970,rightMaterials[c[4]+1],8989+c[4],
        8994,8995,8996,h and 8998 or 8997,first+3*stride}
    return {id="t05",set=true,kind="套装升级",place=h and "奥格瑞玛" or "铁炉堡",title="T0.5 地下城套装",
        steps=steps,items=c,npc=h and "莫克瓦尔" or "德莉亚娜",
        note="四次交付依次升级护腕、腰手、鞋腿肩、头胸。只需准备本阶段的 T0，多余的同名装备先存银行。"}
end

function S.Snapshot(s)
    if (s.level or 0)<58 then return end
    local g=S.Guide(s)
    if not g then return end
    if s.completionKnown and s.completed[g.steps[#g.steps]] then
        if A.char.attunement==g.id then A.char.attunement=nil end
        return
    end
    local key={}
    for i=5,12 do
        local id=g.items[i]
        local held=(s.bags[id] or 0)>0
        for _,item in pairs(s.equipment) do if item.id==id then held=true;break end end
        if held then s.accessItems[id]="held"
        elseif C_Item and C_Item.GetItemCount and (C_Item.GetItemCount(id,true) or 0)>0 then s.accessItems[id]="bank" end
        key[#key+1]=s.accessItems[id] or "-"
    end
    return table.concat(key,",")
end

local hints={
    [8921]="备 40 金、精密奥金转换器 ×1、强效不灭精华 ×4、石鳞鱼油 ×10。到燃烧平原拾取 25 份火山灰。",
    [8924]="放下提纯器，在 20 码内击败幽灵。东瘟疫、冬泉谷、希利苏斯各收集 12 份灵质。冬泉谷可顺买恶魔元素之杖。",
    [8925]="燃烧平原灰烬之柱西侧，击败熔岩领主博奥克并拾取核心。",
    [8928]="到冬泉谷暗语峡谷洞内找维尔，购买恶魔元素之杖。",
    [8929]="在斯坦索姆正门外使用超维度幽灵显形器，找安泰恩。",
    [8945]="从斯坦索姆后门进亡灵区，限时救出伊思达。交付后当场接「生命的证据」。",
    [8946]="在男爵房间接任务，再回斯坦索姆正门外找安泰恩。",
    [8947]="备黑铁锭 ×3、魔化皮 ×20、月布 ×3、熟化毛皮 ×4。",
    [8948]="从厄运之槌北区或西区进入图书馆，找法尔林·树影。",
    [8949]="在厄运北区收集食人魔珠串，回图书馆交付。",
    [8950]="到厄运西区收集游荡鬼灵的精华，另备黑暗符文 ×4、大块魔光碎片 ×8。",
    [9015]="在黑石深渊竞技场放下挑衅之旗，击败塞尔德林并拾取饰品上瓣。",
    [8960]="到黑石塔入口外，使用超维度幽灵显形器找伯德雷。",
    [8961]="黑石深渊黑铁砧找伊森迪奥斯，黑石塔上层找艾博希尔，燃烧平原找阿沙雷尔。银色黎明尊敬后向军需官购买空火盆。",
    [8962]="前往希利苏斯雷戈虫巢寻找德鲁伊的遗骸。",
    [8963]="在冬泉谷霜语峡谷寻找星风村遗物。",
    [8964]="在东瘟疫之地提尔之手收集狂热光芒之剑。",
    [8965]="前往希尔斯布莱德丘陵赎罪岛，收集放逐者的灵魂灰烬。",
    [8966]="黑石塔下层，沃恩房间用火盆召唤莫尔·灰蹄。",
    [8967]="厄运之槌东区，奥兹恩房间用火盆召唤伊萨莉恩。",
    [8968]="斯坦索姆正门，巴纳扎尔房间用火盆召唤亚雷恩和索托斯。",
    [8969]="通灵学院，莱斯·霜语房间用火盆召唤库尔莫克。",
    [8970]="在尘泥沼泽奥卡兹岛收集 20 份血藻。",
    [8994]="在黑石塔收集 40 副黑石护腕，另备超级能量合剂 ×1。",
    [8995]="黑石塔上层，在比斯巨兽房间召唤瓦塔拉克公爵。击败后使用饰品，与灵魂交谈。",
    [8996]="离开比斯巨兽房间前，向公爵之魂接任务，再回入口外找伯德雷。",
}
hints[9032]=hints[8960]
hints[8930]=hints[8929]
for i,id in ipairs(rightMaterials) do
    hints[id]=hints[8961+i]
    hints[8988+i]=hints[8965+i].." 拾取右瓣并合成饰品。"
end
local function itemName(data,id)
    local db=data.db and data.db.Item
    return db and db.Get(id,"name") or C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(id) or "物品 #"..id
end
local function sourceFor(id,s)
    if not A.Endgame or not A.DungeonCatalog or s.clientVersion~=A.DungeonCatalog.version then return end
    A.Endgame.Index()
    local first
    for _,src in ipairs(A.Endgame.all) do
        if src.itemId==id and not src.raid then
            first=first or src
            if src.boss=="普通敌人" and not src.wing then return src end
        end
    end
    return first
end

function S.Describe(g,p,s,data)
    if not p.next then return end
    local i=p.count+1
    local stage
    for n,v in ipairs(stages) do
        if i<=v.last then stage=v;p.stage=n;break end
    end
    p.section="T0.5 · "..p.stage.."/4 · "..stage.label
    local hint=hints[p.next.id]
    if i==1 then
        hint=(s.faction=="Horde" and "在希利苏斯击杀蜘蛛或蝎子，收集 15 份毒液样品。" or "在冬泉谷击杀豹或熊，收集 15 份血样。").."另备 20 金。"
    end
    -- Show farming opportunities throughout this phase. Only the actual
    -- exchange may interrupt the quest chain to fetch a missing piece.
    local exchange=i==stage.last
    if (s.level or 0)>=58 and not (exchange and p.status=="可交付") then
        local missing={}
        for index=stage.firstItem,stage.lastItem do
            local id=g.items[index]
            local where=(s.accessItems or {})[id]
            if where~="held" then
                local name=itemName(data,id)
                missing[#missing+1]=name..(where=="bank" and "（银行）" or "")
                if where~="bank" then
                    p.setItems=p.setItems or {}
                    p.setItems[#p.setItems+1]={id=id,name=name,slot=setSlots[index]}
                end
                if exchange and not p.missing then p.missing,p.bank,p.itemName=id,where=="bank",name end
            end
        end
        if p.missing then
            local src=not p.bank and sourceFor(p.missing,s)
            p.source=src
            local from=src and " · "..src.site.." · "..A.Endgame.Boss(src) or ""
            p.shortage="还缺"..table.concat(missing,"、")
            p.missingText=p.shortage..from
            if #missing>1 then p.missingText=p.shortage.."\n先取"..p.itemName..from end
            if p.bank then p.missingText=p.missingText.."，从银行取出"
            elseif p.stage<=2 then p.missingText=p.missingText.."，也可查拍卖行" end
        end
    end
    if p.status=="可交付" then
        hint=i==stage.last and "交付前将多余的同名 T0 存入银行。" or nil
        if p.next.id==8945 then hint="在男爵房间交付后，原地接「生命的证据」再出本。" end
        if p.next.id==8995 then hint="在比斯巨兽房间向公爵之魂交付，原地接下一步再出本。" end
    elseif p.next.id==9015 and not s.quests[9015] then
        hint="先在厄运之槌图书馆找法尔林·树影接取，带上挑衅之旗再去黑石深渊。"
    end
    p.tip=hint
    if p.missingText then p.tip=(hint and hint.."\n" or "")..p.missingText end
    if (s.level or 0)<58 then p.status="58 级可接" end
end

function S.Offer(s,data)
    if not s or (s.level or 0)<58 or not s.completionKnown or s.attunement or s.taskBatch or s.locked or s.gearTarget
        or s.regionTarget or s.serviceStop or s.inInstance then return end
    local g=S.Guide(s)
    if not g or s.completed[g.steps[29]] then return end
    local p=A.Attunements.Progress(g,s,data)
    if not p.next then return end
    local id=p.next.id
    if (s.skipped or {})[id] or (s.chainDeferred or {})[id] then return end
    local start=p.count==0 and not s.quests[id] and g.place.." · "..g.npc or p.status
    return {set=true,questId=id,title=p.section,body=p.next.title.." · "..start,
        setItems=p.setItems,summary=p.source and p.shortage and (p.shortage..(p.stage<=2 and "，也可查拍卖行" or "")),
        hint=p.missingText or p.tip or g.note}
end

-- Room objectives have no outdoor coordinates. Do not point at synthetic
-- instance map centres or let a different active dungeon quest choose the door.
local deliveries={
    [8922]=true,[8923]=true,[8977]=true,[8978]=true,[8929]=true,[8930]=true,[8946]=true,
    [8960]=true,[9032]=true,[8996]=true,[8997]=true,[8998]=true,
}
local rooms={
    [8945]={objective=329,turnin=329},[8946]={accept=329},
    [8948]={objective=429,turnin=429},[8949]={accept=429,objective=429,turnin=429},
    [8950]={accept=429,objective=429,turnin=429},[9015]={accept=429,objective=230},
    [8994]={objective=229},[8995]={objective=229,turnin=229},[8996]={accept=229},
}
for i,instance in ipairs({229,429,329,289}) do
    rooms[8965+i]={objective=instance}
    rooms[8988+i]={objective=instance}
end

function S.Action(g,p,s,data)
    local row=p.next
    local id=row.id
    local log=s.quests[id]
    local kind=not log and "accept" or log.ready and "turnin" or "objective"
    local action={kind=kind,title=row.title,questId=id}
    local room=rooms[id] and rooms[id][kind]
    local exchange=p.count+1==stages[p.stage].last
    if kind=="accept" and A.Supplies then
        local issue=A.Supplies.AcceptIssue(s)
        if issue then return {kind="selectionBlocked",title=row.title,text=issue} end
    end
    if kind=="objective" and exchange and p.missing then
        local samples=s.faction=="Horde" and 22381 or 21928
        if p.stage>1 or (s.bags[samples] or 0)>=15 then
            if p.source then
                local target=A.Endgame.DropAction(p.source,s,data,p.itemName)
                target.title="取得「"..p.itemName.."」"
                return target
            end
            return {kind="attunement",title="取得「"..p.itemName.."」",text=p.missingText}
        end
    end
    if room then
        local d=A.DungeonCatalog.entries["reference:"..room]
        action.areaId=d.areas[1]
        if kind~="objective" then
            local who=room==429 and "法尔林·树影" or room==329 and "伊思达·哈尔蒙" or "瓦塔拉克公爵之魂"
            action.text="找"..who..(kind=="accept" and "接任务" or "交任务")
        else action.text=p.tip end
        local target=A.Dungeon.TaskApproach(action,s,data)
        if target.kind=="dungeonEnter" and room==429 then
            target.text=kind=="objective" and action.text or "从厄运之槌北区或西区进图书馆，"..action.text.."。"
        elseif target.kind=="dungeonEnter" and room==229 and kind=="objective" then
            target.text=action.text
        elseif target.kind=="dungeonEnter" and room==329 then
            local service=id==8945 or id==8946
            local _,door=A.Dungeon.WalkEntrance(d,s,service and "stratholme_service" or "stratholme_main",data)
            if door then target.position=door end
            target.text=kind=="objective" and action.text or "后门 · 亡灵区 · "..action.text
        elseif s.inInstance and s.instanceId==room and kind=="objective" then
            target.text=action.text
        end
        return target
    end
    local routing=s
    -- A delivery can still be marked in progress before the player speaks to
    -- the recipient. Resolve that contact without changing the live log.
    if kind=="objective" and (deliveries[id] or exchange and not p.missing and
        (p.stage>1 or (s.bags[s.faction=="Horde" and 22381 or 21928] or 0)>=15)) then
        local quests=setmetatable({[id]={ready=true}},{__index=s.quests})
        routing=setmetatable({quests=quests},{__index=s})
    end
    local point,why=data:Target(row.quest,routing)
    if not point and why and kind=="accept" then return {kind="selectionBlocked",title=row.title,text=why} end
    action.position=point
    action.objectiveIndex=point and point.objectiveIndex
    action.text=point and point.entityName and
        ((kind=="accept" and "接取" or kind=="turnin" and "交付" or "目标").." · "..point.entityName) or p.tip
    if point and point.entityId==16033 then action.text=hints[8960] end
    if not point and data.UnmappedTargetArea then action.areaId,action.objectiveIndex=data:UnmappedTargetArea(row.quest,s) end
    return A.Dungeon.TaskApproach(action,s,data)
end
