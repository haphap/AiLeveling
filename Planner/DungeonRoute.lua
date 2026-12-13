local _,A=...
local D=A.Dungeon

-- The map browser and travel planner must refer to the same physical wings.
D.atlasWings={
    [189]={"sm_graveyard","sm_library","sm_armory","sm_cathedral"},
    [229]={"lower_blackrock_spire","upper_blackrock_spire"},
    [329]={"stratholme_main","stratholme_service"},
    [429]={"dire_maul_east","dire_maul_west","dire_maul_north"},
}
D.wingLabels={
    sm_graveyard="墓地",sm_library="图书馆",sm_armory="军械库",sm_cathedral="大教堂",
    lower_blackrock_spire="下层",upper_blackrock_spire="上层",stratholme_main="正门",stratholme_service="后门",
    dire_maul_east="东区",dire_maul_west="西区",dire_maul_north="北区",
}

function D.AtlasIDs(instance,ns)
    local inst=ns and ns.InstanceMap and ns.InstanceMap.inst
    return D.atlasWings[instance] or {inst and inst[instance] or (instance==3001 and "shapers_terrace" or nil)}
end

-- Keep the addon's sourced drops and supplement them with the installed Forever journal.
function D.DropGroups(instance)
    local catalog=A.DungeonCatalog.dropsByInstance
    local ns=_G.DF_NS
    local journal=ns and ns.DungeonLoot
    if type(journal)~="table" then return catalog and catalog[instance] or {} end
    local cache=D.dropCatalog
    if not cache or cache.journal~=journal or cache.catalog~=catalog then
        cache={journal=journal,catalog=catalog,groups={}};D.dropCatalog=cache
    end
    if cache.groups[instance] then return cache.groups[instance] end
    local groups,byNpc,byName,seen={},{},{},{}
    local function source(name,npc,items,wing,base,alias)
        local prefix=(wing or "").."/"
        local g=npc and byNpc[npc] or byName[prefix..name] or alias and byName[prefix..alias]
        if not g or npc and g.npc and npc~=g.npc then
            g={name=name,npc=npc,wing=wing,observed=base and base.observed,beta=base and base.beta,
                kind=base and base.kind,rates=base and base.rates,items={}}
            groups[#groups+1]=g;seen[g]={}
        end
        byName[prefix..name]=g
        if alias then byName[prefix..alias]=g;g.name=name;g.alias=alias end
        if npc then g.npc=npc;byNpc[npc]=g end
        for _,item in ipairs(items) do
            local id=base and item or type(item)=="table" and item[1]
            if type(id)=="number" and id>0 and not seen[g][id] then
                seen[g][id]=true;g.items[#g.items+1]=id
            end
        end
    end
    for _,g in ipairs(catalog and catalog[instance] or {}) do source(g.name,g.npc,g.items,g.wing,g) end
    for _,id in ipairs(D.AtlasIDs(instance,ns)) do
        for _,boss in ipairs(journal[id] or {}) do
            if type(boss)=="table" and type(boss[5])=="table" and #boss[5]>0 and type(boss[2] or boss[1])=="string" then
                local name=boss[1]=="Trash mobs" and "普通敌人" or boss[2] or boss[1]
                source(name,tonumber(boss[4]),boss[5],D.wingLabels[id],nil,boss[1])
            end
        end
    end
    cache.groups[instance]=groups
    return groups
end

-- Rank only identifiable steps in the installed guide. Keep the original walking
-- and combat directions, but never use a reference to a quest to infer eligibility.
local flowCache=setmetatable({},{__mode="k"})
local function flowIndex(sections)
    if flowCache[sections] then return flowCache[sections] end
    local index={objective={},accept={},turnin={},item={},npc={}}
    local rank=0
    for _,section in ipairs(sections) do
        if section.hd=="本内" then
            for _,line in ipairs(section.st or {}) do
                rank=rank+1
                local words,refs,questIDs={},{},{}
                local prefix=""
                for _,token in ipairs(line) do
                    local word=token.t or token.q or token.n or token.i
                    if type(word)=="string" then
                        words[#words+1]=word
                        if type(token.id)=="number" then
                            local kind
                            if token.q then
                                kind=prefix:match("接$") or prefix:match("接取$") or prefix:match("接到$")
                                kind=kind and "accept" or (prefix:match("交$") or prefix:match("交付$")) and "turnin" or "objective"
                                questIDs[token.id]=true
                            elseif token.n then kind="npc" elseif token.i then kind="item" end
                            if kind then refs[#refs+1]={kind,token.id} end
                        end
                        prefix=word
                    end
                end
                local cue={rank=rank,text=table.concat(words),quests=questIDs}
                for _,ref in ipairs(refs) do
                    local pool=index[ref[1]]
                    pool[ref[2]]=pool[ref[2]] or cue
                end
            end
        end
    end
    flowCache[sections]=index
    return index
end

local function sectionsFor(flow,side)
    if type(flow)~="table" or not side then return end
    return flow["sec"..side] or (not flow.side or flow.side==side) and flow.sec
end

local function guideCue(d,state,step)
    local ns=_G.DF_NS
    if not ns then return end
    local flows=ns.DungeonQuestFlow
    if not flows and type(ns.EnsureDungeonQuestFlow)=="function" then flows=ns.EnsureDungeonQuestFlow() end
    if type(flows)~="table" then flows={} end
    local side=state.faction=="Alliance" and "A" or state.faction=="Horde" and "H"
    if not side then return end
    local wings=D.atlasWings[d.instanceId]
    local single=ns.InstanceMap and ns.InstanceMap.inst and ns.InstanceMap.inst[d.instanceId]
    if not wings and not single then return end
    local point=step.position or {}
    local id=step.questId
    local goal=id and state.quests and state.quests[id]
    local objective=goal and (goal.objectives or {})[step.objectiveIndex or point.objectiveIndex]
    if goal and step.kind=="objective" and not objective and not step.targetId and not point.targetId then
        for _,o in ipairs(goal.objectives or {}) do
            if not o.finished then objective=o;break end
        end
    end
    local target=step.targetId or point.targetId or objective and objective.targetId
    local kind=step.targetKind or point.targetKind or objective and (objective.targetKind or
        ({monster="npc",item="item",object="object"})[objective.type])
    local found,wing,ambiguous
    for i,atlas in ipairs(wings or {single}) do
        local flow=flows[atlas]
        local sections=sectionsFor(flow,side)
        if type(sections)=="table" then
            local index=flowIndex(sections)
            local cue=index[step.kind] and index[step.kind][id]
            if step.kind=="objective" then
                local exact=index[kind] and index[kind][target]
                cue=exact or cue
            end
            if cue then
                local text=cue.text
                for other in pairs(cue.quests) do
                    if other~=id then text=nil;break end
                end
                -- The cathedral guide also describes the full four-wing run.
                -- An explicit match in a smaller wing identifies the actual door.
                if not (atlas=="sm_cathedral" and found) then
                    if found then ambiguous=true
                    else found={rank=(i-1)*1000+cue.rank,text=text,door=D.wingLabels[atlas],atlas=atlas} end
                end
            end
        end
        if wings and ns.DungeonQuests then
            for _,q in ipairs(ns.DungeonQuests[atlas] or {}) do
                if q[1]==id and (q[2]==side or q[2]~="A" and q[2]~="H") then
                    wing=wing==nil and atlas or false
                    break
                end
            end
        end
    end
    if found and not ambiguous then return found end
    if wing then return {door=D.wingLabels[wing],atlas=wing} end
end

local locations={orange="橙门",purple="紫门"}
local function wingStep(state,wing,rank,text)
    -- When already on the opposite wing, finish its actionable objectives first.
    local offset=state.maraudonWing and state.maraudonWing~=wing and 25 or 0
    return {rank=rank+offset,text=text,door=locations[wing]}
end
local orangeRooms={["毒水谷"]=true,["Foulspore Cavern"]=true,["The Noxious Hollow"]=true,["毒菇洞穴"]=true}
local purpleRooms={["The Wicked Grotto"]=true,["Vyletongue Seat"]=true,["邪恶洞穴"]=true,["草藤之座"]=true}
function D.MaraudonWing(name)
    if orangeRooms[name] then return "orange" end
    if purpleRooms[name] then return "purple" end
end

local function killed(state,encounter)
    local visit=D.encounterVisit
    return state.inInstance and visit and visit.instanceId==state.instanceId and visit.difficulty==state.instanceDifficultyId and visit.kills[encounter]
end

local function hasQuestItem(state,quest,id)
    if ((state.bags or {})[id] or 0)>0 then return true end
    local active=(state.quests or {})[quest]
    for _,o in ipairs(active and active.objectives or {}) do
        if o.targetId==id and o.finished then return true end
    end
    return false
end

local function maraudon(state,action)
    local id,kind=action.questId,action.kind
    local active=state.quests and state.quests[id]
    if kind=="objective" and active and not active.ready then
        if id==7067 or id==7041 or id==7029 then
            local step=A.Data and A.Data.DungeonObjectiveStep and A.Data:DungeonObjectiveStep(id,state)
            if not step then return end
            local src=step.nextSource or step.sources and step.sources[1]
            if step.inventory then return {rank=1,text=step.text} end
            if id~=7067 then
                return wingStep(state,"orange",src and src.object==178907 and 4 or 12,step.text)
            elseif src and src.gem then
                local wing=(src.gem==17762 or src.gem==17764) and "purple" or "orange"
                local cue=wingStep(state,wing,({[17761]=2,[17762]=6,[17763]=5,[17764]=22,[17765]=10})[src.gem],
                    src.label.."：对可汗之魂使用灵魂坠饰，击败后拾取宝石。")
                if src.gem==17761 then cue.door=nil end
                return cue
            end
            return {rank=1,text=step.text}
        elseif id==7044 then
            local point=action.position or {}
            local wanted=action.targetId or point.targetId
            wanted=wanted or D.PreferredScepterItem(state)
            if wanted==17702 then
                return wingStep(state,"orange",15,killed(state,422) and "拾取诺克赛恩掉落的塞雷布拉斯魔棒。" or "走橙门一侧，击败诺克赛恩并拾取塞雷布拉斯魔棒。")
            elseif wanted==17703 then
                return wingStep(state,"purple",24,killed(state,424) and "拾取维利塔恩掉落的塞雷布拉斯钻石。" or "走紫门一侧，击败维利塔恩并拾取塞雷布拉斯钻石。")
            end
        elseif id==7068 or id==7070 then
            return wingStep(state,"purple",7,"在紫门外的洞穴击杀暗影碎片元素，收集暗影残片。")
        elseif id==7064 or id==7065 then
            return {rank=80,text="从两翼汇合处下到地歌瀑布，前往扎尔塔之墓击败瑟莱德丝公主。"}
        elseif id==93404 then
            return {rank=74,text="在地歌瀑布下层，前往洛特格里普和工匠吉兹洛克之间的水面，取大地之歌之水。"}
        end
    end
    if id==7044 and kind=="accept" then return {rank=3,door="橙门",text="进橙门前在水池边找凯雯德拉接取《玛拉顿的传说》。"} end
    if id==7044 and kind=="turnin" then return {rank=60,text=killed(state,425) and "在两翼汇合处找赎罪的塞雷布拉斯交付。" or "到两翼汇合处击败被诅咒的塞雷布拉斯，再找赎罪的塞雷布拉斯交付。"} end
    if id==7046 then
        return {rank=61,text=kind=="accept" and "留在塞雷布拉斯身边，接取节杖任务。" or
            kind=="turnin" and "向身旁的塞雷布拉斯交付，领取节杖。" or "协助塞雷布拉斯完成节杖仪式，再与他交谈。"}
    end
    if id==7066 and kind=="accept" then return {rank=killed(state,429) and 1 or 81,text=killed(state,429) and "离开前找刚出现的扎尔塔的灵魂接取《生命之种》。" or "击败瑟莱德丝公主后，离开前找扎尔塔的灵魂接取《生命之种》。"} end
end

function D.PreferredScepterItem(state)
    local active=state.quests and state.quests[7044]
    if not active or active.ready then return end
    local rod,diamond=hasQuestItem(state,7044,17702),hasQuestItem(state,7044,17703)
    if not rod and (state.maraudonWing~="purple" or diamond) then return 17702 end
    if not diamond then return 17703 end
end

function D.RunCue(d,state,step)
    if not d or not step or not step.questId then return end
    local item=step.kind=="accept" and step.pickupItem
    if item and item.held then return {text=item.text} end
    if item and item.cue and item.cue.instance==d.instanceId then return item.cue end
    local cue=d.instanceId==349 and maraudon(state,step)
    if cue then return cue end
    local guide=guideCue(d,state,step)
    cue=D.WalkCue and D.WalkCue(d,state,step)
    if cue and guide then
        if not cue.lootPending and not cue.interaction and not cue.illustration and guide.text then
            cue.text=guide.text
            if cue.count and not cue.text:find(cue.count,1,true) then cue.text=cue.text.." · "..cue.count end
        end
        cue.rank=guide.rank or cue.rank
        cue.door=guide.door or cue.door
        cue.atlas=guide.atlas or cue.atlas
    end
    if cue or guide then return cue or guide end
    local p=step.position
    if step.kind=="objective" and p and p.entityName then
        local kind=step.targetKind or p.targetKind
        local hint=p.travelHint
        if not hint then
            if p.entityKind=="object" then hint="与「"..p.entityName.."」互动。"
            elseif p.entityKind=="npc" then
                local active=(state.quests or {})[step.questId]
                local goal=active and (active.objectives or {})[step.objectiveIndex or p.objectiveIndex]
                if kind=="item" and p.sourceKind=="vendor" then hint="向「"..p.entityName.."」购买任务物品。"
                elseif kind=="item" then hint="击败「"..p.entityName.."」并拾取任务物品。"
                elseif goal and goal.type=="monster" then hint="击败「"..p.entityName.."」。"
                else hint="前往「"..p.entityName.."」，按任务日志完成目标。" end
            end
        end
        if hint then return {text=hint} end
    end
end

-- Explicit entrance navigation has no quest ID. Select a wing from unfinished
-- quests; quest-specific navigation uses its own source and respects player locks.
function D.RunEntrance(d,state,action,data)
    data=data or A.Data
    local cue=D.RunCue(d,state,action)
    if (D.atlasWings[d.instanceId] or d.instanceId==349) and (not action.questId or d.instanceId==349) and not (cue and cue.door) then
        local best
        for id,active in pairs(state.quests or {}) do
            if (d.quests and (d.quests[state.faction] or {})[id]) and not active.ready and
                not (state.skipped or {})[id] and not (state.chainDeferred or {})[id] then
                local c=D.RunCue(d,state,{questId=id,kind="objective"})
                if c and c.door and (not best or (c.rank or math.huge)<(best.rank or math.huge) or c.rank==best.rank and id<best.id) then
                    c.id=id;best=c
                end
            end
        end
        cue=best or cue
    end
    if d.instanceId==349 then
        local inner={ [7064]=true,[7065]=true,[93404]=true,[7066]=true }
        local shortcut=(state.bags or {})[17191]
        local toFalls=inner[action.questId]
        for id,log in pairs(state.quests or {}) do
            if not log.ready and d.quests and (d.quests[state.faction] or {})[id] and not (state.skipped or {})[id] and not (state.chainDeferred or {})[id] then
                if not inner[id] then shortcut=nil;break end
                toFalls=true
            end
        end
        if shortcut and shortcut>0 and toFalls then
            return "走长矛谷洞穴中路，在祭坛使用塞雷布拉斯节杖传送到地歌瀑布。"
        end
        local door=cue and cue.door or "橙门"
        return "从凄凉之地长矛谷进洞，三岔口走"..(door=="紫门" and "左侧紫门" or "右侧橙门").."。"..(cue and cue.text or "")
    end
    local approach,gate
    if D.WalkEntrance then approach,gate=D.WalkEntrance(d,state,cue and cue.atlas,data) end
    if cue and cue.text and not cue.door then return (approach or d.entryHint or ("从"..d.title.."入口进入。"))..cue.text,gate end
    if cue and cue.door then
        local ns=_G.DF_NS
        local entry=ns and ns.DungeonEntry and ns.DungeonEntry[cue.atlas]
        local point
        if type(entry)=="table" and type(entry[1])=="number" and type(entry[2])=="number" and type(entry[3])=="number"
            and entry[2]>=0 and entry[2]<=100 and entry[3]>=0 and entry[3]<=100 then
            point={map=entry[1],x=entry[2]/100,y=entry[3]/100,label=d.title.." · "..cue.door}
        end
        return (approach or "").."从"..d.title.."的"..cue.door.."进入。"..(cue.text or ""),point or gate
    end
    return approach,gate
end

-- Use the same ranks for the tracker, the group itinerary and its next action.
-- While objectives remain, defer live hand-ins. Preserve walk order within each group.
function D.SortRunSteps(steps,d,state)
    local order,handins={},{}
    local pending=false
    for i,step in ipairs(steps) do
        order[step]=i
        local action=step.action or step
        step.routeCue=D.RunCue(d,state,action)
        handins[step]=action.kind=="turnin" and (state.quests[action.questId] or {}).ready==true
        if action.kind=="objective" and not (action.expected or action.related or action.blocked) then pending=true end
    end
    table.sort(steps,function(a,b)
        if pending and handins[a]~=handins[b] then return handins[b] end
        local x,y=a.routeCue and a.routeCue.rank or math.huge,b.routeCue and b.routeCue.rank or math.huge
        if x~=y then return x<y end
        return order[a]<order[b]
    end)
end

local function availableRunAction(choice,localOnly)
    local action=choice.executionAction or choice.actions[1]
    if (not localOnly or choice.currentInstance) and not (action.expected or choice.itemShortage or choice.lowValue or
        choice.revisitLevel or choice.entryBlocked or choice.acceptBlocked or choice.requireCheck) then return action end
end

-- Queue hand-ins until the remaining accepted objectives in this instance are done.
function D.PendingRunChoices(choices)
    local work,hasObjective={},false
    for _,choice in ipairs(choices) do
        local action=availableRunAction(choice,true)
        if action and (action.kind=="objective" or action.kind=="accept") then
            work[#work+1]=choice
            if action.kind=="objective" then hasObjective=true end
        end
    end
    return hasObjective and work or nil
end

function D.FirstRunChoices(choices,d,state,localOnly)
    local best,result
    for _,choice in ipairs(choices) do
        local action=availableRunAction(choice,localOnly)
        if action then
            local cue=D.RunCue(d,state,action)
            if cue and cue.rank then
                if not best or cue.rank<best then best,result=cue.rank,{} end
                if cue.rank==best then result[#result+1]=choice end
            end
        end
    end
    return result
end

local function maraWalk(state,relevant)
    local steps={}
    local bags=state.bags or {}
    local function pending(id)
        return relevant[id] and not ((state.quests or {})[id] or {}).ready
    end
    local function add(text) steps[#steps+1]=text end
    local khans=pending(7067) and (bags[17758] or 0)==0
    local function khan(gem,text)
        if khans and (bags[gem] or 0)==0 then add(text.."：用灵魂坠饰显形，击败后拾取宝石。") end
    end
    if khans and (bags[17757] or 0)==0 then add("在入口洞穴找无名预言者，击败后拾取灵魂坠饰。") end
    khan(17761,"本外中路找第一可汗")
    local plant=pending(7041) and 7041 or pending(7029) and 7029
    local function orange()
        if plant and not hasQuestItem(state,plant,17696) then add("橙门外先在橙色水晶池用天蓝水瓶装水。") end
        khan(17763,"橙门外找第三可汗")
        khan(17765,"进橙门后找第五可汗")
        if plant then
            local detail=A.Data:DungeonObjectiveStep(plant,state)
            add(detail and detail.sources and detail.sources[1].object==178908 and detail.text or
                "沿橙门一侧给藤蔓浇水，击杀出现的诺克赛恩幼体，直到日志显示 8/8。")
        end
        if pending(7044) and not hasQuestItem(state,7044,17702) then add("在橙门一侧击败诺克赛恩，拾取塞雷布拉斯魔棒。") end
    end
    local function purple()
        if pending(7068) or pending(7070) then add("在紫门外击杀暗影碎片元素，收集暗影残片。") end
        khan(17762,"紫门外找第二可汗")
        khan(17764,"进紫门后找第四可汗")
        if pending(7044) and not hasQuestItem(state,7044,17703) then add("在紫门一侧击败维利塔恩，拾取塞雷布拉斯钻石。") end
    end
    if pending(7028) then add("沿途清怪时拾取瑟莱德丝水晶雕像，随任务日志核对数量。") end
    if state.maraudonWing=="purple" then purple();orange() else orange();purple() end
    if khans then add("五颗宝石集齐后，与灵魂坠饰合成联合坠饰。") end
    if relevant[7044] or relevant[7046] then
        add("到两翼汇合处找塞雷布拉斯。交齐节杖部件后，在原地接后续，与他交谈并阅读石旁的书，完成仪式。")
    end
    if pending(93404) then add("到地歌瀑布下层取大地之歌之水。") end
    if pending(7064) or pending(7065) then add("深入扎尔塔之墓，击败瑟莱德丝公主。") end
    if pending(7066) and not (state.quests or {})[7066] then add("公主倒地后，在原地向扎尔塔的灵魂接取《生命之种》。") end
    return steps
end

-- The detail panel can show connecting passages and boss-only stops that the
-- quest log cannot advance automatically. Live reminders still use quest state.
function D.RunOverview(d,state,rows,data)
    local before,inside,insideHandins,after,unlocated={},{},{},{},{}
    local relevant,wings={},{}
    local entryAction,entryRank
    local function noteWing(cue,action)
        if not cue or not cue.atlas then return end
        wings[cue.atlas]=true
        local rank=cue.rank or math.huge
        if not entryAction or rank<entryRank then entryAction,entryRank=action,rank end
    end
    local needsVisit=false
    for _,row in ipairs(rows) do
        local id=row.id
        if row.allowed and row.group<=3 and not (state.skipped or {})[id] and not (state.chainDeferred or {})[id] then
            relevant[id]=true
            local kind=({"turnin","objective","accept"})[row.group]
            local action={kind=kind,questId=id,title=row.title,position=row.position,objectiveIndex=row.objectiveIndex,pickupItem=row.pickupItem}
            local here=D.TaskInstance(row.position,state,data,row.areaId)==d or row.insideObjectives~=nil or row.pickupItem and row.pickupItem.held
            local cue=D.RunCue(d,state,action)
            if here or kind~="turnin" then needsVisit=true end
            if here then noteWing(cue,action) end
            local who=row.position and row.position.entityName or kind=="turnin" and row.recipientName
            local text=({turnin="交付",accept="接取",objective="完成"})[kind].."《"..row.title.."》"
            local hint=cue and cue.text or who or (row.position and row.position.travelHint)
            local located=row.areaId or row.position and (not row.position.areaOnly or row.position.sourceAreaId)
            local dest=here and inside or kind=="turnin" and (located and after or unlocated) or before
            dest[#dest+1]={encounter=cue and cue.encounter,rank=cue and cue.rank or math.huge,text=text..(hint and " · "..hint or ""),id=id}
            if kind~="turnin" and data.db and data.GetQuest then
                local q=data:GetQuest(id,state)
                local readyState=setmetatable({quests={[id]={ready=true}}},{__index=state})
                local pos=q and data:Target(q,readyState)
                local contact=q and data:Recipient(q,pos)
                if contact and contact.entityName then
                    local area=not pos and data.UnmappedTargetArea and data:UnmappedTargetArea(q,readyState)
                    local recipientInstance=D.TaskInstance(pos,state,data,area)
                    local zone=pos and pos.map and C_Map and C_Map.GetMapInfo(pos.map)
                    local located=area or pos and (not pos.areaOnly or pos.sourceAreaId)
                    local dest=recipientInstance==d and insideHandins or located and after or unlocated
                    dest[#dest+1]={id=id,rank=math.huge,text="交《"..row.title.."》 · "..
                        (zone and zone.name and zone.name.." · " or "")..contact.entityName}
                    if recipientInstance==d then needsVisit=true end
                end
                if q and d.instanceId~=349 then
                    local goals,points,areas
                    if kind=="accept" and data.ReferenceObjectiveTargets then
                        local unused
                        goals,points,unused,areas=data:ReferenceObjectiveTargets(q,state)
                    elseif kind=="objective" and data.ObjectiveTargets then
                        goals=(state.quests[id] or {}).objectives
                        points,areas={},{}
                        if goals and #goals>1 then
                            for _,p in ipairs(data:ObjectiveTargets(q,state)) do
                                if p.objectiveIndex then points[p.objectiveIndex]=p end
                            end
                        else goals=nil end
                    end
                    for i,o in ipairs(goals or {}) do
                        local point=points and points[i]
                        local area=areas and areas[i]
                        if kind=="objective" and not o.finished and not (point or area) and data.UnmappedTargetArea then
                            area=data:UnmappedTargetArea(q,state,i)
                        end
                        if not o.finished and D.TaskInstance(point,state,data,area)==d then
                            local target={kind="objective",questId=id,objectiveIndex=i,position=point,targetId=o.targetId,targetKind=o.targetKind,text=o.text}
                            local run=D.RunCue(d,state,target)
                            noteWing(run,target)
                            inside[#inside+1]={id=id,objective=i,encounter=run and run.encounter,rank=run and run.rank or math.huge,
                                text=row.title.." · "..(run and run.text or o.text or "完成任务目标")}
                        end
                    end
                end
            end
        end
    end
    local function ordered(list)
        table.sort(list,function(a,b)
            if a.rank~=b.rank then return a.rank<b.rank end
            if a.id~=b.id then return a.id<b.id end
            return (a.objective or 0)<(b.objective or 0)
        end)
        local text={}
        for _,step in ipairs(list) do text[#text+1]=step.text end
        return text
    end
    local preview=not next(relevant)
    local hint=(needsVisit or preview) and D.RunEntrance(d,state,entryAction or {kind="dungeonEnter"},data)
    local entrance=d.entrances and d.entrances[1]
    local map=entrance and data.maps and data.maps[entrance[1]]
    local info=map and C_Map and C_Map.GetMapInfo(map)
    local entryText=hint or d.entryHint or (info and info.name and string.format("%s（%.1f，%.1f）",info.name,entrance[2],entrance[3])) or ("前往"..d.title.."入口")
    local steps={}
    local function section(title,lines)
        if #lines==0 then return end
        steps[#steps+1]="|cffffcf76"..title.."|r"
        for i,line in ipairs(lines) do steps[#steps+1]=i..". "..line end
    end
    section("进本前",ordered(before))
    if needsVisit or preview then
        section("入口",{(hint or entrance or d.entryHint) and entryText or "当前版本暂无已核实的入口位置。"})
    end
    local ns=_G.DF_NS
    local flows=ns and (ns.DungeonQuestFlow or ns.EnsureDungeonQuestFlow and ns.EnsureDungeonQuestFlow())
    local single=ns and ns.InstanceMap and ns.InstanceMap.inst and ns.InstanceMap.inst[d.instanceId]
    local side=state.faction=="Alliance" and "A" or state.faction=="Horde" and "H"
    local covered,guideWings={},{}
    local atlases=D.atlasWings[d.instanceId] or {single}
    if d.instanceId==349 then
        section("洞穴与两翼",maraWalk(state,relevant))
        local extra={}
        for _,row in ipairs(inside) do
            if row.id~=7028 and not maraudon(state,{questId=row.id,kind=state.quests[row.id] and
                (state.quests[row.id].ready and "turnin" or "objective") or "accept"}) then extra[#extra+1]=row end
        end
        inside=extra
        atlases={}
    end
    for _,atlas in ipairs(atlases) do
        local flow=flows and flows[atlas]
        local sections=needsVisit and (not next(wings) or wings[atlas]) and sectionsFor(flow,side)
        for _,part in ipairs(sections or {}) do
            if part.hd=="本内" then
                local lines={}
                for _,row in ipairs(part.st or {}) do
                    local text,hasQuest,wanted={},false,false
                    for _,token in ipairs(row) do
                        text[#text+1]=token.t or token.n or token.q or token.i
                        if token.q then
                            hasQuest=true
                            if relevant[token.id] then wanted=true;covered[token.id]=true end
                        end
                    end
                    if #text>0 and (not hasQuest or wanted) then lines[#lines+1]=table.concat(text) end
                end
                if #lines>0 then section(D.wingLabels[atlas] or "本内走法",lines);guideWings[atlas]=true end
            end
        end
    end
    local other,expanded={},{}
    for _,row in ipairs(inside) do if row.objective then expanded[row.id]=true end end
    for _,row in ipairs(inside) do
        if row.objective or not (covered[row.id] or expanded[row.id]) then other[#other+1]=row end
    end
    if D.WalkSections and (needsVisit or preview) and (d.instanceId~=349 or preview) and
        (not single or not guideWings[single]) then
        other=D.WalkSections(d,state,wings,other,section,guideWings)
    end
    section("本内任务",ordered(other))
    if preview then
        local refs=d.quests and d.quests[state.faction]
        section("任务清单",{refs and next(refs) and "当前没有可执行的副本任务。" or
            "当前阵营暂无预收录任务。接到本内任务后，按任务日志安排目标与交付。"})
    end
    local batch=A.plan and A.plan.taskBatch
    local journey=batch and batch.id==d.id and batch.journey
    if journey then
        local byId={}
        for i,step in ipairs(journey.after or {}) do
            if step.action.kind=="turnin" then byId[step.action.questId]=i end
        end
        for _,row in ipairs(after) do row.rank=byId[row.id] or row.rank end
    end
    section("目标完成后在本内交付",ordered(insideHandins))
    section("出本交付",ordered(after))
    section("交付地点待确认",ordered(unlocated))
    return #steps>0 and table.concat(steps,"\n\n") or "当前没有可安排的副本任务。"
end
