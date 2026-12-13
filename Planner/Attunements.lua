local _, A = ...
local G = {}
A.Attunements = G
local byId, items = {}, {}
for _,guide in ipairs(A.AttunementCatalog) do
    byId[guide.id]=guide
    if guide.item then items[guide.item]=true end
    for _,step in ipairs(guide.steps) do
        if type(step)=="table" and step.item then items[step.item]=true end
    end
end

function G.Find(id,faction,state)
    if id=="t05" and A.SetQuests then return A.SetQuests.Guide(state or A.state) end
    local guide=byId[id]
    if guide and (not guide.faction or guide.faction==faction) then return guide end
end

function G.Snapshot(s)
    s.accessItems={}
    local key={}
    for item in pairs(items) do
        local carried=(s.bags or {})[item] or 0
        local owned=carried
        if C_Item and C_Item.GetItemCount then
            carried=math.max(carried,C_Item.GetItemCount(item,false) or 0)
            owned=math.max(carried,C_Item.GetItemCount(item,true) or 0)
        end
        if owned>0 then
            s.accessItems[item]=carried>0 and "held" or "bank"
            key[#key+1]=item..s.accessItems[item]
        end
    end
    table.sort(key)
    if A.SetQuests then key[#key+1]=A.SetQuests.Snapshot(s) end
    local guide=G.Find(A.char.attunement,s.faction,s)
    s.attunement=guide and guide.id
    return table.concat(key,",").."/"..(s.attunement or "")
end

local function stock(item,s)
    return item and ((s.accessItems or {})[item] or ((s.bags or {})[item] or 0)>0 and "held")
end

local function questRow(id,s,data)
    local log=(s.quests or {})[id]
    local q=data and data.GetQuest and (data.db or data.cache and data.cache[id]) and data:GetQuest(id,s)
    local done=(s.completed or {})[id]
    local state=done and "已交付" or log and (log.ready and "可交付" or "进行中") or "待接取"
    return {id=id,title=log and log.title or q and q.title or (A.questTitlesZhCN or {})[id] or ("任务 #"..id),
        status=state,done=done,known=done or log,quest=q}
end

local function rowsFor(step,s,data)
    if type(step)=="number" then return {questRow(step,s,data)} end
    if step.item then
        local owned=stock(step.item,s)
        return {{title=step.text,step=step,done=owned=="held",known=owned,status=owned=="held" and "已取得" or owned=="bank" and "在银行" or "待取得"}}
    end
    local rows={}
    for _,id in ipairs(step.parallel or step.any) do rows[#rows+1]=questRow(id,s,data) end
    if step.parallel then return rows end
    for _,row in ipairs(rows) do if row.known then return {row} end end
    for _,row in ipairs(rows) do
        if row.quest and A.Eligibility.Check(row.quest,s,data) then return {row} end
    end
    return {rows[1]}
end

function G.Progress(g,s,data)
    local result={rows={},count=0}
    local held=stock(g.item,s)
    local later=false
    -- Later accepted quests prove earlier prerequisites, including consumed quest starters.
    -- A key picked up early does not prove any quest that precedes its acquisition.
    local groups={}
    for i=#g.steps,1,-1 do
        local rows=rowsFor(g.steps[i],s,data)
        groups[i]=rows
        local proof=false
        for _,row in ipairs(rows) do
            if row.id and row.known then proof=true end
            if later or held=="held" or held=="bank" then
                if not row.done then row.status="已达成" end
                row.done=true
            end
        end
        later=later or proof
    end
    for _,rows in ipairs(groups) do
        local candidate
        for _,row in ipairs(rows) do
            -- A guide can contain several parallel tasks in a single checkpoint.
            row.future=not row.done and not row.known and result.next~=nil
            result.rows[#result.rows+1]=row
            if row.done then result.count=result.count+1
            elseif not candidate or row.known and not candidate.known then candidate=row end
        end
        result.next=result.next or candidate
    end
    result.total=#result.rows
    result.done=held=="held" or not g.item and not result.next and s.completionKnown==true
    if result.done then result.status=g.item and "已持有" or "已解锁"
    elseif held=="bank" then result.status="在银行";result.hint="从银行取出「"..g.title.."」，随身携带后继续。"
    elseif s.completionKnown~=true then result.status="正在读取角色进度"
    elseif not result.next then
        result.status="待取回";result.hint="开门任务已交付，当前未找到「"..g.title.."」。检查银行或向最终交付人查询补领。"
    elseif g.onAccept and result.next.id==g.onAccept and s.quests[g.onAccept] then
        result.status="待取回";result.hint="保留已接任务，检查背包、钥匙链及银行中的钥匙。"
    elseif result.next.quest and not result.next.known then
        local ok,reason=A.Eligibility.Check(result.next.quest,s,data)
        result.status=ok and "待接取" or reason
        if not ok and reason=="等级不足" then result.status=(result.next.quest.requiredLevel or "?").." 级可接" end
    else result.status=result.next.status end
    if g.set then A.SetQuests.Describe(g,result,s,data) end
    return result
end

function G.Start(id)
    local g=G.Find(id,A.state.faction)
    if not (g and A.ready and A.indexReady and A.state.completionKnown) then return false,"角色与任务资料正在载入" end
    if g.set then
        if A.state.level<58 then return false,"58 级可接" end
        local p=G.Progress(g,A.state,A.Data)
        if p.done then return false,"套装任务已完成" end
        if not p.next then return false,"套装任务资料正在载入" end
        if (A.state.skipped or {})[p.next.id] or (A.state.chainDeferred or {})[p.next.id] then
            return false,"请先恢复「"..p.next.title.."」"
        end
    end
    if g.closed then return false,"当前阶段团本尚未开放" end
    A.Selection:Clear()
    A.char.gearTarget,A.char.gearBaseline,A.char.serviceStop=nil,nil,nil
    if A.Services then A.Services.binding=nil end
    A.char.attunement,A.char.paused,A.Navigation.manual=id,false,nil
    A.State:Refresh(true)
    return true
end

local function itemAction(row,s,data,guide)
    local step=row.step
    local itemName=data.db and data.db.Item and data.db.Item.Get(step.item,"name")
    local action={kind="attunement",title=itemName or guide.title,text=row.title,targetId=step.npc or step.object,
        targetKind=step.npc and "npc" or step.object and "object"}
    if row.status=="在银行" then
        action.text="从银行取出此步所需的物品。";action.targetId,action.targetKind=nil,nil
        return action
    end
    if step.point then
        action.position={map=step.point[1],x=step.point[2]/100,y=step.point[3]/100}
    elseif data.db and data.EntityPoints then
        local entity=step.npc and data.db.Npc or step.object and data.db.Object
        if entity then
            for _,p in ipairs(data:EntityPoints(entity,action.targetId,false)) do
                local d=step.instance and A.Dungeon.TaskInstance(p,s,data)
                if not step.instance or d and d.instanceId==step.instance then action.position=p;break end
            end
        end
    end
    local instance=step.instance and A.DungeonCatalog.entries["reference:"..step.instance]
    if instance then action.areaId=instance.areas and instance.areas[1] end
    local approach=A.Dungeon.TaskApproach(action,s,data)
    if approach~=action and approach.kind=="dungeonEnter" then approach.text=approach.text.." "..step.text end
    return approach
end

function G.Plan(s,data,options)
    local g=G.Find(s.attunement,s.faction,s)
    local p=G.Progress(g,s,data)
    local result={revision=s.revision,origin=s.position,attunement=g.id,taskChoices={}}
    if s.serviceStop and A.Services then
        local stop=A.Services.Build(s,result)
        if stop then
            stop.revision,stop.origin,stop.attunement,stop.taskChoices=s.revision,s.position,g.id,{}
            stop.serviceStop=true
            return stop
        end
    end
    local row=p.next
    local why=p.hint
    if p.done then why="已完成「"..g.title.."」指引。"
    elseif s.completionKnown~=true or g.closed then why=g.closed and "当前阶段团本尚未开放。" or "正在读取任务记录。"
    elseif not why and row and row.step then result.fallback=itemAction(row,s,data,g)
    elseif not why and row then
        local id=row.id
        local q=data:GetQuest(id,s)
        local allowed
        if q then allowed,why=A.Eligibility.Check(q,s,data)
        else why="任务资料尚未载入，查看游戏任务日志。" end
        if not g.set and q and not allowed and not (s.skipped or {})[id] then
            local frontier=A.Chains.Preparation(id,data,s,true)
            if frontier[1] and frontier[1]~=id then id,allowed=frontier[1],true end
        end
        if g.set then
            result.setSection=p.section
            if allowed then
                result.fallback=A.SetQuests.Action(g,p,s,data)
                result.setTip=p.tip
            end
        elseif allowed then
            s.locked=id
            result.taskChoices=A.Planner.TaskChoices(s,data,{id},true,options)
            local c=result.taskChoices[1]
            local action=c and (c.executionAction or c.actions[1])
            if c and c.acceptBlocked then why=c.acceptBlocked
            elseif c and c.entryBlocked then why=c.entryBlocked
            elseif action then
                result.fallback=A.Dungeon.TaskApproach(action,s,data)
                if g.id=="shadowforge" and ((id==3801 or id==3802) and action.kind=="accept" or id==3801 and action.kind=="turnin") then
                    result.fallback.ghostGuide=true
                    result.fallback.text="以灵魂形态找黑石山的弗兰克罗恩·铸铁"..(action.kind=="accept" and "接取" or "交付").."任务。"
                end
            end
        end
    end
    if not result.fallback then
        result.fallback={kind="attunement",title=g.title,text=why or p.status}
    end
    local action=result.fallback
    if action.position and s.position and A.Flights then
        local routes=A.Flights.Itinerary(s.position,{action},s,A.Navigation)
        local route=routes and routes[1]
        result.travelActions=route and A.Flights.Actions(route.firstRoute,action,A.Navigation)
        result.referenceJourney=route
    end
    return result
end
