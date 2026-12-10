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
-- requiredRanks refers to trained tiers, not skill points. Positive entries
-- are alternatives. A negative entry excludes that exact tier.
local function ranksMatch(s,requirements,marker)
    local positive,met,unknown=false,false,false
    for _,r in ipairs(requirements) do
        local tier=s.ranks and s.ranks[r[1]]
        if r[2]<0 then
            if tier==-r[2] then return false end
        else
            positive=true
            if tier and tier>=r[2] then met=true end
            if not tier and (not s.skills or s.skills[r[1]]~=0) then unknown=true end
        end
    end
    return not positive or met or (marker and unknown)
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
local needsConfirmation={[8319]="此重复任务已停用"}
for _,id in ipairs({
    81716,81727,81728,81729,81986,82068,
    84011,84012,84013,84014,84015,84016, -- Repeatable gathering missions
    81730,81731,81732,81733,81734,81735,81736,81737,81738,81739,81740,81741,81742,81743,81744,81745,81746,81747,
    81768,81769,81770,81771,81772,81773,81774,81775,81776,81777,81778,81779,81780,81781,81782,81783,81784,81785,
    81786,81787,81788,81789,81817,81820,81826,81830,81832,81833,81834,81835,81837,81838,81839,81850,81851,81852,
    81855,81856,81857,81858,81859,81860,81861,81863,81864,81865,81866,81867,81868,81870,81871,81872,81873,81874,
}) do needsConfirmation[id]="梦魇入侵任务尚未在游戏内确认" end

-- Classic Dungeon Set 2 variants share names and prerequisites with the
-- Forever quests (84147–84210), but reference obsolete NPCs 16012/16013.
-- Keep live offers and log entries, including on servers using the old IDs.
for _,range in ipairs({{8905,8920},{8926,8927},{8931,8944},{8951,8959},{8999,9014},{9016,9022}}) do
    for id=range[1],range[2] do needsConfirmation[id]="旧版套装任务，等待游戏内确认" end
end

-- The remaining test-only rows exist only in the client cache and already lack a provider offer.
for _,id in ipairs({
    636,5669,5670,5671,5686,5687,5691,5692,5693,5704,5705,5706,
    5707,5708,5709,95056,98338,98426,
}) do needsConfirmation[id]="测试、停用或占位任务，等待游戏内确认" end

-- Classic battleground trophy quests have no Forever listing or observed offer.
for _,id in ipairs({7361,7362,7363,7364,7365,7366,7381,7382,7421,7422,7423,7424,7425,7426,7427,7428}) do
    needsConfirmation[id]="旧战场任务，等待游戏内确认"
end

-- Identical instructions, with separate IDs used by the live quest giver.
for _,id in ipairs({614,615,618,908,934,1318,3911,8869}) do
    needsConfirmation[id]="旧任务编号，等待游戏内确认"
end

-- These completion flags are awarded alongside playable quests.
for _,id in ipairs({620,909,7908,94779,99366}) do
    needsConfirmation[id]="关联任务的完成标记"
end
-- Forever source records for these IDs only establish a historical, staged or
-- unimplemented variant. A real item, offer or journal entry takes precedence.
for _,id in ipairs({96917,3381,8856,92454,93689,94825,94826,94901,94902,94969,95181,96027,96028,98914,98915,99145}) do
    needsConfirmation[id]="此任务的开放状态需要游戏内确认"
end

-- Forever field reports record closed quest windows for the Korrak, care
-- package and Molten Core quests. Historical PvP contacts remain searchable.
for _,id in ipairs({2358,87318,88757,88758,9415,9416,9419,9422,95771,7181,8263,6804,6805,6821,6822,6823,6824,7486,7487,7848,7367,7368,7873,7876,8080,8123}) do
    needsConfirmation[id]="此任务需由现场发布者确认"
end

function E.Offered(id,s)
    if s.offeredIds then return s.offeredIds[id]==true end
    if not s.questOffers then return false end
    for _,offers in pairs(s.questOffers) do
        if offers[id] then return true end
    end
    return false
end

function E.ConfirmedAt(id,s,point)
    if point and point.startItemId and s.itemOffers and s.itemOffers[id]==point.startItemId then return true end
    local list=point and point.entityKind=="npc" and s.questOffers and s.questOffers[point.entityId]
    return list and list[id]
end

function E.UnconfirmedQuest(id,s)
    if needsConfirmation[id] and not s.quests[id] and not (s.itemOffers and s.itemOffers[id]) and not E.Offered(id,s) then return needsConfirmation[id] end
end

-- Keep the geographic catalog cached across unrelated quest progress updates.
function E.ConfirmedQuestKey(s)
    local ids={}
    for id in pairs(needsConfirmation) do
        if not E.UnconfirmedQuest(id,s) then ids[#ids+1]=id end
    end
    return table.concat(ids,",")
end

function E.Closed(q,s)
    if s.quests[q.id] or E.Offered(q.id,s) then return end
    local unconfirmed=E.UnconfirmedQuest(q.id,s)
    if unconfirmed then return unconfirmed end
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

local repKeys={"requiredMinRep","requiredMaxRep"}

function E.Qualifications(q,s,marker)
    if marker~="preview" and s.level and s.level < (q.requiredLevel or 0) then return false, "等级不足" end
    if (q.requiredMaxLevel or 0)>0 and s.level and s.level>q.requiredMaxLevel then return false, "超过可接等级" end
    if q.requiredSkill then
        local value=s.skills and s.skills[q.requiredSkill[1]]
        local rank=marker=="preview" and q.previewSkillRank or q.requiredSkill[2]
        if value and value<math.max(1,rank) or not marker and not value then
            return false,"专业资格不足或未知"
        end
    end
    if q.requiredRanks and not ranksMatch(s,q.requiredRanks,marker) then return false,"专业等级条件不满足或未知" end
    for _,key in ipairs(repKeys) do
        local req=q[key]
        if req then
            local value=s.reputations and s.reputations[req[1]]
            if value==nil and not marker then return false,"声望资格未知" end
            if value and key=="requiredMinRep" and value<req[2] then return false,"声望不足" end
            if value and key=="requiredMaxRep" and value>=req[2] then return false,"超过声望上限" end
        end
    end
    local spell=q.requiredSpell or 0
    if spell~=0 then
        local known=s.spells and s.spells[math.abs(spell)]
        if spell<0 and known then return false,"已学会该技能" end
        if spell>0 and (known==false or not marker and not known) then return false,"所需技能未确认" end
    end
    local spec=q.requiredSpecialization or 0
    if spec>0 then
        local specs=s.specializations
        local known=specs and specs[spec]
        if spec==202 and specs and (specs[20219] or specs[20222]) then return false,"已选择工程学分支" end
        if known==false or not marker and not known then return false,"专业或专精条件未满足或未知" end
    end
    return true
end

-- Native pins survive unknown eligibility. The explicit region catalog can
-- also preview later levels and locked steps, with their reason in the tooltip.
local function available(q,s,data,ignorePrerequisites,marker)
    if q.taskFacts and q.taskFacts.hidden=="retired" then return false,"无限版已停用" end
    if q.id==96601 then return false,"先对野鸡多次使用 /chicken，等它变为友善" end
    local eligible,reason=E.Qualifications(q,s,marker)
    if not eligible then return false,reason end
    local race,class=E.InMask(q.requiredRaces,s.raceMask),E.InMask(q.requiredClasses,s.classMask)
    if race==false or not marker and not race then return false, "种族条件不满足或未知" end
    if class==false or not marker and not class then return false, "职业条件不满足或未知" end
    -- Camp quests also prove the player reached Elderwild without the breadcrumb.
    if q.westernPost and not ignorePrerequisites then
        local horde=s.faction=="Horde"
        local post=horde and 94782 or 91881
        if not s.completed[post] and not started(s,horde and 95026 or 92449)
            and not started(s,horde and 92592 or 92591) then
            return false,"先到长者之野营地报到",post
        end
        ignorePrerequisites=true
    end
    -- A real offer or the actual starter letter supersedes a missing historical turn-in.
    if q.aeonasLink and not ignorePrerequisites then
        local item=q.startedBy and q.startedBy[3] and q.startedBy[3][1]
        ignorePrerequisites=item and (s.bags and s.bags[item] or 0)>0
    end
    -- Missing database rows cannot disprove an offer from the client.
    local catalog=marker and data and data.cache
    for _, id in ipairs(not ignorePrerequisites and q.preQuestGroup or {}) do
        if (id==0 or not E.Prerequisite(id,s,data)) and
            (not catalog or catalog[math.abs(id)]) then
            return false,"前置未交付",math.abs(id)
        end
    end
    if not ignorePrerequisites and q.preQuestSingle and #q.preQuestSingle > 0 then
        local met = false
        for _,id in ipairs(q.preQuestSingle) do
            if s.completed[id] or catalog and not catalog[id] then met=true;break end
        end
        if not met then return false, "备选前置未交付", q.preQuestSingle[1] end
    end
    local closed=E.Closed(q,s)
    if closed then return false,closed end
    if not ignorePrerequisites and (q.parentQuest or 0) > 0 and not s.quests[q.parentQuest] then return false, "父任务未进行" end
    if not ignorePrerequisites and (q.availableStartingWith or 0) > 0 and not started(s, q.availableStartingWith) then return false, "尚未开放" end
    if (q.disabledByQuest or 0) > 0 and s.quests[q.disabledByQuest] then return false, "暂时不可接" end
    if s.questOffers and not (s.itemOffers and s.itemOffers[q.id]) and data and data.GiversUnavailable and data:GiversUnavailable(q,s) then
        return false,"任务发布者当前未提供"
    end
    if q.campSkill and marker~="preview" then return false,"专业接取点数待核，需向发布者确认" end
    return true
end

function E.Check(q, s, data, ignorePrerequisites)
    if s.skipped and s.skipped[q.id] then return false,s.skipped[q.id]=="ignored" and "已忽略" or "已暂缓" end
    if s.chainDeferred and s.chainDeferred[q.id] then return false,"整链已暂缓（起点 #"..s.chainDeferred[q.id].."）" end
    if s.quests[q.id] then return true end
    if s.completionKnown == false then return false, "已交付任务记录加载中" end
    if s.completed[q.id] and not q.repeatable then return false, "已交付" end
    if E.Offered(q.id,s) then return true end
    return available(q,s,data,ignorePrerequisites)
end

function E.OfferBlocked(q,s,data,preview)
    if not (q and s and s.quests and s.completed) then return false end
    if s.quests[q.id] or s.completed[q.id] and not q.repeatable then return true end
    if E.Offered(q.id,s) then return false end
    return not available(q,s,data,preview or s.completionKnown~=true,preview and "preview" or "pin")
end
