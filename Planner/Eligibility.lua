local _, A = ...
A.Eligibility = {}
local E = A.Eligibility

function E.InMask(mask, member)
    if not mask or mask == 0 then return true end
    if not member or member <= 0 then return nil end
    -- Division preserves the 33rd/34th bits used by Forever race masks.
    return math.floor(mask / member) % 2 == 1
end

local function started(s, id) return s.quests[id] ~= nil or s.completed[id] == true end
local function rank(s, requirement)
    if not requirement then return true end
    local value = s.skills and s.skills[requirement[1]]
    if value == nil then return nil end
    return value >= requirement[2]
end

function E.Prerequisite(id, s, data)
    if s.completed[math.abs(id)] then return true end
    -- Questie group negatives require that exact turn-in; positives accept an exclusive alternative.
    if id > 0 and data then
        local required = data:GetQuest(id)
        for _, alternative in ipairs(required and required.exclusiveTo or {}) do
            if s.completed[alternative] then return true end
        end
    end
    return false
end

-- QuestieDB carries Season of Discovery Nightmare Incursions in ordinary
-- Forever zones. Only a quest log entry or an observed NPC offer confirms one.
-- Field reports, event quests, then missions in Duskwood, Ashenvale, Hinterlands and Feralas.
local incursions={}
for _,id in ipairs({
    81716,81727,81728,81729,81986,82068,
    84011,84012,84013,84014,84015,84016, -- Repeatable gathering missions
    81730,81731,81732,81733,81734,81735,81736,81737,81738,81739,81740,81741,81742,81743,81744,81745,81746,81747,
    81768,81769,81770,81771,81772,81773,81774,81775,81776,81777,81778,81779,81780,81781,81782,81783,81784,81785,
    81786,81787,81788,81789,81817,81820,81826,81830,81832,81833,81834,81835,81837,81838,81839,81850,81851,81852,
    81855,81856,81857,81858,81859,81860,81861,81863,81864,81865,81866,81867,81868,81870,81871,81872,81873,81874,
}) do incursions[id]=true end

local function offered(id,s)
    if not s.questOffers then return false end
    for _,offers in pairs(s.questOffers) do
        if offers[id] then return true end
    end
    return false
end

-- Map offers can outlive the route. Only suppress a known mismatch, never
-- an unknown skill, a partial dialog or a different possible starter.
function E.OfferBlocked(q,s,data)
    if not q or s.quests[q.id] then return false end
    local mismatch=rank(s,q.requiredSkill)==false
    local refused=s.questOffers and data and data.GiversUnavailable and data:GiversUnavailable(q,s)
    return (mismatch or refused) and not offered(q.id,s)
end

function E.ConfirmedAt(id,s,point)
    local list=point and point.entityKind=="npc" and s.questOffers and s.questOffers[point.entityId]
    return list and list[id]
end

function E.UnconfirmedIncursion(id,s)
    return incursions[id]==true and not s.quests[id] and not offered(id,s)
end

-- Keep the geographic catalog cached across unrelated quest progress updates.
function E.IncursionKey(s)
    local ids={}
    for id in pairs(incursions) do
        if not E.UnconfirmedIncursion(id,s) then ids[#ids+1]=id end
    end
    return table.concat(ids,",")
end

function E.Closed(q,s)
    if s.quests[q.id] then return end
    if E.UnconfirmedIncursion(q.id,s) then return "梦魇入侵任务尚未在游戏内确认" end
    if q.id==81944 then
        local materials=s.quests[81790]
        if (s.bags and s.bags[220169] or 0)>0 or materials and materials.ready then return "已取得信仰的象征" end
        for _,o in ipairs(materials and materials.objectives or {}) do
            if o.finished and (o.targetId==220169 or o.text and o.text:find("信仰的象征",1,true)) then
                return "已取得信仰的象征"
            end
        end
    end
    for _, id in ipairs(q.exclusiveTo or {}) do if started(s, id) then return "互斥任务已开始" end end
    if (q.nextQuestInChain or 0) > 0 and started(s, q.nextQuestInChain) then return "后续任务已开始" end
    if (q.breadcrumbForQuestId or 0) > 0 and started(s, q.breadcrumbForQuestId) then return "指向任务已开始" end
    if (q.availableUntilCompleted or 0) > 0 and s.completed[q.availableUntilCompleted] then return "可接窗口结束" end
end

function E.Check(q, s, data, ignorePrerequisites)
    if s.skipped and s.skipped[q.id] then return false,s.skipped[q.id]=="ignored" and "已忽略" or "已暂缓" end
    if s.chainDeferred and s.chainDeferred[q.id] then return false,"整链已暂缓（起点 #"..s.chainDeferred[q.id].."）" end
    if s.quests[q.id] then return true end
    if q.taskFacts and q.taskFacts.hidden=="retired" then return false,"无限版已停用" end
    if s.completionKnown == false then return false, "已交付任务记录加载中" end
    if s.completed[q.id] and not q.repeatable then return false, "已交付" end
    if s.level < (q.requiredLevel or 0) then return false, "等级不足" end
    if (q.requiredMaxLevel or 0) > 0 and s.level > q.requiredMaxLevel then return false, "超过可接等级" end
    if E.InMask(q.requiredRaces, s.raceMask) ~= true then return false, "种族条件不满足或未知" end
    if E.InMask(q.requiredClasses, s.classMask) ~= true then return false, "职业条件不满足或未知" end
    local campOffer=(q.campPrerequisite or q.campSkill) and offered(q.id,s)
    if campOffer and q.campPrerequisite then ignorePrerequisites=true end
    if q.id==96601 and not offered(q.id,s) then
        return false,"先对野鸡多次使用 /chicken，等它变为友善"
    end
    -- Camp quests also prove the player reached Elderwild without the breadcrumb.
    -- Never hide an actual offer behind this inferred route prerequisite.
    if q.westernPost and not ignorePrerequisites then
        local horde=s.faction=="Horde"
        local post=horde and 94782 or 91881
        if not s.completed[post] and not started(s,horde and 95026 or 92449)
            and not started(s,horde and 92592 or 92591) and not offered(q.id,s) then
            return false,"先到长者之野营地报到",post
        end
        ignorePrerequisites=true
    end
    -- A real offer or the actual starter letter supersedes a missing historical turn-in.
    if q.aeonasLink and not ignorePrerequisites then
        local item=q.startedBy and q.startedBy[3] and q.startedBy[3][1]
        ignorePrerequisites=offered(q.id,s) or item and (s.bags and s.bags[item] or 0)>0
    end
    for _, id in ipairs(not ignorePrerequisites and q.preQuestGroup or {}) do
        if id == 0 or not E.Prerequisite(id, s, data) then return false, "前置未交付", math.abs(id) end
    end
    if not ignorePrerequisites and q.preQuestSingle and #q.preQuestSingle > 0 then
        local met = false
        for _, id in ipairs(q.preQuestSingle) do if s.completed[id] then met = true end end
        if not met then return false, "备选前置未交付", q.preQuestSingle[1] end
    end
    local closed=E.Closed(q,s)
    if closed then return false,closed end
    if not ignorePrerequisites and (q.parentQuest or 0) > 0 and not s.quests[q.parentQuest] then return false, "父任务未进行" end
    if not ignorePrerequisites and (q.availableStartingWith or 0) > 0 and not started(s, q.availableStartingWith) then return false, "尚未开放" end
    if (q.disabledByQuest or 0) > 0 and s.quests[q.disabledByQuest] then return false, "暂时不可接" end
    if not (campOffer and q.campSkill) and rank(s, q.requiredSkill) ~= true then return false, "专业资格不足或未知" end
    if q.requiredRanks then
        local met = false
        for _, r in ipairs(q.requiredRanks) do if rank(s, r) == true then met = true end end
        if not met then return false, "备选专业资格不足或未知" end
    end
    for _, key in ipairs({"requiredMinRep", "requiredMaxRep"}) do
        local req = q[key]
        if req then
            local value = s.reputations and s.reputations[req[1]]
            if value == nil then return false, "声望资格未知" end
            if key == "requiredMinRep" and value < req[2] then return false, "声望不足" end
            if key == "requiredMaxRep" and value >= req[2] then return false, "超过声望上限" end
        end
    end
    if (q.requiredSpell or 0) > 0 and not (s.spells and s.spells[q.requiredSpell]) then return false, "所需技能未确认" end
    if (q.requiredSpecialization or 0) > 0 and not (s.specializations and s.specializations[q.requiredSpecialization]) then
        return false, "专业或专精条件未满足或未知"
    end
    if s.questOffers and data and data.GiversUnavailable and data:GiversUnavailable(q,s) and not offered(q.id,s) then
        return false,"任务发布者当前未提供"
    end
    return true
end
