local _,A=...
-- Character-local evidence only. Player coordinates are observations, not NPC
-- spawns. Keep no character names, GUIDs, chat, inventory or quest text.
local O={}
A.Observations=O
local limit=384
local phases={accept="接取",objective="进度",turnin="交付",boss="首领",enter="进本"}
local function number(v)
    return (not canaccessvalue or canaccessvalue(v)) and type(v)=="number" and v>=0 and v<2147483648
end
local function valid(row)
    return type(row)=="table" and phases[row.kind] and number(row.id) and row.id>0 and
        number(row.map) and row.map>0 and number(row.x) and row.x<=1 and number(row.y) and row.y<=1 and
        number(row.index) and number(row.instance) and number(row.count) and row.count>0 and
        (not row.delta or number(row.delta)) and (not row.entity or number(row.entity)) and (not row.item or number(row.item))
end
function O.Normalize(char)
    local rows=char.siteObservations
    if type(rows)~="table" then char.siteObservations=nil;return end
    local clean={}
    for i=math.max(1,#rows-limit+1),#rows do
        if valid(rows[i]) then clean[#clean+1]=rows[i] end
    end
    char.siteObservations=clean
end

function O.Add(s,kind,id,index,entity,point)
    if not (A.settings and A.settings.learn and A.char and not A.char.paused and s and not s.dead and not s.onTaxi and
        number(id) and id>0 and phases[kind]) then return end
    local p=point or s.position
    if not p or not number(p.map) or not number(p.x) or not number(p.y) or p.map==0 or p.x>1 or p.y>1 then return end
    if s.inInstance then
        local info=C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(p.map)
        if not info or info.mapType~=4 then return end
    end
    local row={kind=kind,id=id,index=index or 0,entity=number(entity) and entity or nil,count=1,
        instance=s.inInstance and s.instanceId or 0,map=p.map,x=p.x,y=p.y,build=s.clientBuild,level=s.level}
    -- A linked quest item is context, not proof of a successful item cast.
    local quest=kind=="objective" and s.quests and s.quests[id]
    row.item=quest and number(quest.itemId) and quest.itemId or nil
    local objective=quest and quest.objectives and quest.objectives[index]
    row.solo=objective and s.groupSize==1 and objective.type or nil
    local goal=A.plan and A.plan.fallback
    goal=goal and (goal.questAction or goal.travelGoal or goal)
    if goal and goal.questId==id and goal.kind==kind and (not index or index==goal.objectiveIndex) then
        local ref=goal.position
        if ref and ref.map==p.map and ref.x and ref.y and not ref.areaOnly and A.Navigation and A.Navigation.Distance then
            local delta=A.Navigation:Distance(p,ref)
            if number(delta) then row.delta=math.floor(delta+0.5) end
        end
    end
    local rows=A.char.siteObservations or {}
    A.char.siteObservations=rows
    for i=#rows,math.max(1,#rows-31),-1 do
        local old=rows[i]
        if row.id==old.id and row.index==old.index and row.kind==old.kind and row.map==old.map and
            row.build==old.build and row.instance==old.instance and row.entity==old.entity and row.item==old.item and row.solo==old.solo and
            math.abs(row.x-old.x)<0.003 and math.abs(row.y-old.y)<0.003 then
            row.count=math.min(9999,old.count+1)
            row.delta=row.delta or old.delta
            table.remove(rows,i)
            break
        end
    end
    if #rows>=limit then table.remove(rows,1) end
    rows[#rows+1]=row
end

-- Only repeated personal progress on the same objective can fill a missing
-- outdoor hint. Snapshot the index so later events cannot mutate a running plan.
function O.Snapshot(s)
    if not A.settings.learn or s.inInstance or not s.position or not s.clientBuild then return end
    for _,row in ipairs(A.char.siteObservations or {}) do
        local q=s.quests[row.id]
        local o=q and q.objectives and q.objectives[row.index]
        if o and row.kind=="objective" and row.solo and row.solo==o.type and row.entity and
            row.entity==o.targetId and row.count>=2 and row.build==s.clientBuild and
            row.instance==0 and row.map==s.position.map then
            s.observedSites=s.observedSites or {}
            local byIndex=s.observedSites[row.id] or {}
            byIndex[row.index]=row
            s.observedSites[row.id]=byIndex
        end
    end
end

function O.Contact(kind,id)
    if not (A.ready and A.settings.learn and A.state and A.State and C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return end
    local location={}
    A.State:Position(location)
    local npc=A.Merchant and A.Merchant.NpcId and UnitGUID and A.Merchant.NpcId(UnitGUID("npc"))
    if location.position then O.Add(A.state,kind,id,nil,npc,location.position) end
end

function O.Report(lines)
    local rows=A.char and A.char.siteObservations or {}
    lines[#lines+1]="本地地点记录 "..#rows.." / "..limit.." · 偏差仅供复核"
    local shown=0
    for i=#rows,1,-1 do
        local r=rows[i]
        if shown<8 or r.delta and r.delta>=100 then
            lines[#lines+1]=string.format("%s #%d.%d 地图 %d (%.1f, %.1f) ×%d%s%s%s",
                phases[r.kind],r.id,r.index,r.map,r.x*100,r.y*100,r.count,
                r.entity and (" 对象 "..r.entity) or "",r.item and (" 关联物品 "..r.item) or "",r.delta and (" 偏差 "..r.delta.."码") or "")
            shown=shown+1
            if shown>=24 then break end
        end
    end
end
