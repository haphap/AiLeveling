local _, A = ...
A.Data = { ids = {}, cache = {}, count = 0 }
local D = A.Data
local fields = { "name", "requiredLevel", "questLevel", "requiredRaces", "requiredClasses",
    "preQuestGroup", "preQuestSingle", "exclusiveTo", "parentQuest", "nextQuestInChain",
    "requiredMaxLevel", "availableUntilCompleted", "availableStartingWith", "disabledByQuest",
    "requiredSkill", "requiredRanks", "requiredMinRep", "requiredMaxRep", "requiredSpell",
    "requiredSpecialization", "sourceItemId", "requiredSourceItems", "specialFlags", "questFlags", "zoneOrSort", "breadcrumbForQuestId", "startedBy" }

local function usableSpawn(p)
    return type(p[1])=="number" and type(p[2])=="number" and p[1]>=0 and p[1]<=100 and p[2]>=0 and p[2]<=100 and
        (not p[3] or p[3]==0)
end

local function areaOnlySpawn(p)
    return p[1]==-1 and p[2]==-1 and (not p[3] or p[3]==0)
end

-- Outdoor loot observations supplement QuestieDB's chest-only cloth sources.
-- Skins and instances are handled separately: neither is an ordinary outdoor drop.
local clothSources={
    [2589]={3101,38,1506,1537,504},
    [2592]={3260,202,3762,3263,3278,203,3924,1939},
    [4306]={256798,256952,2893,255772,1096,254560,671,2555},
    [4338]={4466,5615,5616,5618,256797},
    [14047]={7440,7439,7438,1784,8532,7158,6199,249228},
}

-- Forever quest text and item sources identify the creatures carrying these starters.
local arenaRares={[11497]=true,[11447]=true}
local cliffs={6146,6147,6148}
local questStarterDrops={
    [243203]=cliffs,[246888]=cliffs,[280390]={5974,5975,5976,5977,5978},
    [257126]={222546},[263930]={257079},[271612]={263141},
    [277556]={11497},[277557]={11498},[277558]={11447},
}
function D:NpcDrops(item)
    local ids=self.db.Item.Get(item,"npcDrops") or {}
    if #ids==0 and questStarterDrops[item] then return questStarterDrops[item] end
    if clothSources[item] and #ids==0 then return clothSources[item] end
    -- Forever's Mature Paletusk drops the same boar meat as the starter-zone boars.
    if item~=769 or not self.db.Npc.Get(255851,"spawns") then return ids end
    for _,id in ipairs(ids) do if id==255851 then return ids end end
    local copy={unpack(ids)}
    copy[#copy+1]=255851
    return copy
end

-- These materials list random loot containers, not dedicated gathering nodes.
local randomContainerLoot={[2997]=true,[929]=true,[2455]=true,[2842]=true,[3577]=true,[6037]=true,[14048]=true,[3385]=true}
local skinSources={
    [2318]={113,547,565,213,3245,3256}, [2319]={2408,2248,683,2249,2559},
    [4234]={14123,687,255851,690,258331,259055}, [4304]={14123,2505,687,5300,255851},
    [8170]={2505,11736,9164,8601,6514}, [15408]={11736,11737},
}
local function skinRank(self,id)
    local level=self.db.Npc.Get(id,"maxLevel")
    if level and level>0 then return math.max(1,math.min((level-10)*10,level*5)) end
end

-- Only filter the known material/object pairs. A quest can legitimately ask
-- for a specific chest even when that chest also contains unrelated loot.
local gathering={}
for _,item in ipairs({1206,1529,3864,7910,12361,12363,12364,12800}) do gathering[item]=186 end
for _,item in ipairs({765,2447,2449,3356,3357,3820,3821,4625,8153,8831,8836,8846}) do gathering[item]=182 end
local nodes={}
for _,id in ipairs({324,1732,1733,1734,1735,2040,2047,2054,3764,73939,73941,103711,105569,123309,
    123310,123848,150079,150080,150081,150082,175404,176643,176645,177388,180215,181068,181069,
    181108,181109,181249}) do nodes[id]=186 end
for _,id in ipairs({1617,1618,1619,1624,2041,2045,2046,2866,3724,3725,3726,142140,142141,142145,
    176637,176642,180165,657380,657382}) do nodes[id]=182 end
local function materialNode(item,id,state)
    local skill=gathering[item]
    if not skill then return true end
    return nodes[id]==skill and (not state.skills or state.skills[skill]~=0)
end

local function fixedVendor(id)
    return id~=14846 -- Lhara travels with the Darkmoon Faire.
end

-- A drop available in the current dungeon takes precedence over outdoor alternatives.
local function eachItemDrop(self,item,state,visit)
    local sources={{self.db.Npc,"npcDrops","npc"},{self.db.Object,"objectDrops","object"}}
    local current=state.inInstance and state.instanceId and A.DungeonCatalog and
        A.DungeonCatalog.entries["reference:"..state.instanceId]
    local function scan(insideOnly)
        local found=false
        for _,source in ipairs(sources) do
            local ids=source[3]=="npc" and self:NpcDrops(item) or self.db.Item.Get(item,source[2])
            if source[3]=="object" and (randomContainerLoot[item] or clothSources[item]) then ids=nil end
            for _,id in ipairs(ids or {}) do
                local spawns=(source[3]~="object" or materialNode(item,id,state)) and source[1].Get(id,"spawns")
                if not spawns and source[3]=="npc" and arenaRares[id] then spawns={} end
                if insideOnly then
                    local localSpawns={}
                    for _,area in ipairs(current.areas) do
                        local points=spawns and spawns[area]
                        if points and A.Dungeon.TaskInstance(nil,state,self,area)==current then
                            for _,p in ipairs(points) do
                                if usableSpawn(p) or areaOnlySpawn(p) then localSpawns[area]=points;break end
                            end
                        end
                    end
                    spawns=next(localSpawns) and localSpawns
                end
                if spawns then visit(source[1],id,source[3],spawns);found=true end
            end
        end
        return found
    end
    if current and current.areas and A.Dungeon and A.Dungeon.TaskInstance and scan(true) then return end
    scan(false)
end

-- Parse only numeric map entries from the provider's documented Lua data string.
-- No user content or upstream source string is executed.
function D.ParseMap(source)
    local result = {}
    if type(source) ~= "string" then return result end
    source = source:gsub("%-%-[^\n]*", "")
    for area, map in source:gmatch("%[(%d+)%]%s*=%s*(%d+)") do result[tonumber(area)] = tonumber(map) end
    return result
end

-- These Forever quests have client objectives but no Questie quest row.
-- The provider takes precedence as soon as it includes its own record.
local catalogDetails={
    [96917]={60,440,"荣誉之地：第6周"},
    [93163]={40,51,"湮灭者之心"},[96087]={60,33,"悬赏：瘟疫记录"},
    [96265]={60,618,"深穴的秘密"},[98830]={52,2557,"破碎的战刃"},
}

function D:Connect(db)
    if not db or type(db.RequireContract) ~= "function" then return false, "请安装 QuestieDB v1.1.5 无限版或兼容版本。" end
    local ok, message = db.RequireContract(4)
    if not ok then return false, message end
    if not db.flavor or db.flavor.expansion~="Forever" then return false, "请安装无限版 QuestieDB。" end
    self.db = db
    self.cache,self.chainIndex,self.byArea={},nil,{}
    self.servicesByMap,self.serviceCount={},0
    self.amenitiesByMap,self.amenityCount={},0
    self.innkeepers,self.bindLookup=nil,nil
    self.ids={}
    for _,id in ipairs(db.Quest.GetAllIds()) do self.ids[#self.ids+1]=id end
    for id in pairs(catalogDetails) do
        if self:CacheQuest({id=id,questLevel=-1},A) and not db.Quest.GetAll(id,fields) then
            self.ids[#self.ids+1]=id
        end
    end
    table.sort(self.ids)
    local zones = db.Support.Get("ZoneDB")
    self.maps = D.ParseMap(zones and zones.private and zones.private.areaIdToUiMapId)
    for area, map in pairs(D.ParseMap(zones and zones.private and zones.private.areaIdToUiMapIdOverride)) do
        self.maps[area] = map
    end
    return true
end

local function indexThreshold(group,requirement)
    if not requirement or type(requirement[1])~="number" or type(requirement[2])~="number" then return end
    local id=requirement[1]
    group[id]=group[id] or {}
    group[id][requirement[2]]=true
end

function D:BuildIndex()
    self.byArea, self.byGiver, self.count = {}, {}, 0
    self.classStarts={}
    self.requirements = {ranks = {}, skills = {}, reputations = {}, spells = {}, specializations = {}, startItems = {}, pickupItems = {}}
    for _,ids in pairs(skinSources) do
        for _,id in ipairs(ids) do indexThreshold(self.requirements.skills,{393,skinRank(self,id)}) end
    end
    for _,id in ipairs({182,186}) do indexThreshold(self.requirements.skills,{id,1}) end
    indexThreshold(self.requirements.pickupItems,{220169,1}) -- Symbol of Faith
    local sets=A.ItemSets
    if sets and sets.version==A.clientVersion and sets.interface==A.interface then
        for _,set in pairs(sets.sets) do
            if set.skill then indexThreshold(self.requirements.skills,{set.skill,set.rank}) end
        end
    end
    local chainIndex=A.Chains.NewIndex()
    for i, id in ipairs(self.ids) do
        local q=self:GetQuest(id)
        if q and q.zoneOrSort and q.zoneOrSort>0 then
            self.byArea[q.zoneOrSort]=self.byArea[q.zoneOrSort] or {}
            table.insert(self.byArea[q.zoneOrSort],id)
        end
        if q and A.TaskGuide and A.TaskGuide.IsClassQuest and A.TaskGuide.IsClassQuest(q,A.state or {},self) then
            local level=(q.requiredLevel or 0)>1 and q.requiredLevel or q.questLevel
            if level and level>1 then
                self.classStarts[level]=self.classStarts[level] or {}
                table.insert(self.classStarts[level],id)
            end
        end
        self.count = self.count + 1
        local function get(key) return q and q[key] end
        indexThreshold(self.requirements.skills,get("requiredSkill"))
        for _,r in ipairs(get("requiredRanks") or {}) do
            self.requirements.ranks[r[1]]=true
            indexThreshold(self.requirements.skills,{r[1],1})
        end
        for _,key in ipairs({"requiredMinRep","requiredMaxRep"}) do indexThreshold(self.requirements.reputations,get(key)) end
        local objectives=self.db.Quest.Get(id,"objectives") or {}
        indexThreshold(self.requirements.reputations,objectives[4])
        for _,item in ipairs(q and q.startedBy and q.startedBy[3] or {}) do
            self.requirements.startItems[item]=true
            for _,container in ipairs(self.db.Item.Get(item,"itemDrops") or {}) do
                indexThreshold(self.requirements.pickupItems,{container,1})
            end
        end
        -- Some quest markers point at the loot itself. The NPC can still offer the quest after pickup.
        local starters=q and q.startedBy or {}
        for _,npc in ipairs(starters[1] or {}) do
            self.byGiver[npc]=self.byGiver[npc] or {}
            table.insert(self.byGiver[npc],q)
        end
        local objectives=q and q.taskFacts and q.taskFacts.objectives or {}
        local item=objectives[1]
        if next(starters[1] or {}) and next(starters[2] or {}) and #objectives==1 and
            item.kind=="item" and (item.count or 0)>0 then
            for _,drop in ipairs(self.db.Item.Get(item.id,"objectDrops") or {}) do
                for _,object in ipairs(starters[2]) do
                    if drop==object then
                        q.pickupLoot=q.pickupLoot or {}
                        q.pickupLoot[object]=item
                        indexThreshold(self.requirements.pickupItems,{item.id,item.count})
                    end
                end
            end
        end
        local spell, spec = get("requiredSpell"), get("requiredSpecialization")
        if spell and spell ~= 0 then self.requirements.spells[math.abs(spell)] = true end
        for _,reward in ipairs(q and q.taskFacts and q.taskFacts.learnedSpells or {}) do self.requirements.spells[reward]=true end
        local mount=q and q.taskFacts and q.taskFacts.mountReward
        if mount then self.requirements.spells[mount]=true end
        if spec and spec > 0 then self.requirements.specializations[spec] = true end
        if spec==202 then -- Engineering branch selection requires neither specialization.
            self.requirements.specializations[20219],self.requirements.specializations[20222]=true,true
        end
        A.Chains.IndexQuest(chainIndex,q,self)
        if i % 25 == 0 then coroutine.yield() end
    end
    self.chainIndex=chainIndex
    self:BuildServices()
end

local function flag(value,mask)
    return type(value)=="number" and type(mask)=="number" and mask>0 and math.floor(value/mask)%2==1
end

function D:BuildServices()
    self.servicesByMap,self.serviceCount={},0
    self.amenitiesByMap,self.amenityCount={},0
    local npc,flags=self.db.Npc,self.db.Enum.npcFlags
    local innkeepers={}
    self.dangerNames,self.dangerIDs={},{}
    for _,faction in ipairs({"Alliance","Horde"}) do
        for _,rows in pairs(A.DangerData and A.DangerData[faction] or {}) do
            for _,row in ipairs(rows) do self.dangerNames[row.name]=false end
        end
    end
    for index,id in ipairs(npc.GetAllIds()) do
        if npc.GetRaw then
            local name=npc.GetRaw(id,"name")
            if self.dangerNames[name]~=nil then
                self.dangerNames[name]=npc.Get(id,"name")
                self.dangerIDs[name]=self.dangerIDs[name]==nil and id or false
            end
        end
        local value=npc.Get(id,"npcFlags")
        local service=flag(value,flags.VENDOR) or flag(value,flags.REPAIR)
        local amenity=flag(value,flags.TRAINER) or flag(value,flags.INNKEEPER)
        if service or amenity then
            local maps={}
            for area,spawns in pairs(npc.Get(id,"spawns") or {}) do
                local map=self.maps[area]
                if map and map>0 then
                    for _,point in ipairs(spawns) do if usableSpawn(point) then maps[map]=true;break end end
                end
            end
            if next(maps) then
                if service then self.serviceCount=self.serviceCount+1 end
                if amenity then self.amenityCount=self.amenityCount+1 end
                if flag(value,flags.INNKEEPER) then innkeepers[#innkeepers+1]=id end
            end
            for map in pairs(maps) do
                if service then
                    self.servicesByMap[map]=self.servicesByMap[map] or {}
                    self.servicesByMap[map][#self.servicesByMap[map]+1]=id
                end
                if amenity then
                    self.amenitiesByMap[map]=self.amenitiesByMap[map] or {}
                    self.amenitiesByMap[map][#self.amenitiesByMap[map]+1]=id
                end
            end
        end
        if index%100==0 then coroutine.yield() end
    end
    self.innkeepers,self.bindLookup=innkeepers,nil
end

-- Outdoor inn subareas at the QuestieDB spawns, from Forever 1.60.1.70862 terrain.
-- Area names come from the client even when the exploration overlay is unavailable.
local innAreas={
    [295]=87,[1247]=131,[1464]=150,[2352]=271,[2388]=272,[3934]=380,[5688]=159,[5814]=117,
    [6272]=513,[6727]=69,[6734]=144,[6735]=1659,[6736]=186,[6737]=442,[6738]=415,[6739]=228,
    [6747]=222,[6790]=42,[6791]=392,[6807]=35,[6928]=362,[6930]=75,[7714]=378,[7731]=460,
    [7733]=976,[7736]=1116,[7737]=1099,[7744]=349,[8931]=108,[9356]=340,[9501]=321,[11103]=608,
    [11106]=2408,[11116]=484,[11118]=2255,[12196]=431,[14731]=3317,[15174]=3425,[16256]=2268,[16458]=467,
    [28687]=279,[32413]=279,[240482]=3137,[243815]=16849,[244512]=16848,[254089]=16624,[255894]=16727,[255940]=16638,
    [256675]=16743,[257595]=16724,[258380]=16848,
}

-- GetBindLocation gives a localized name. Match it to a friendly inn on the client map.
function D:BindPoint(name,faction)
    if not self.innkeepers or not (faction=="Alliance" or faction=="Horde") or not C_Map then return end
    local lookup=self.bindLookup
    if lookup and lookup.name==name and lookup.faction==faction then return lookup.point end
    lookup={name=name,faction=faction};self.bindLookup=lookup
    local npc=self.db.Npc
    local explored=C_MapExplorationInfo and C_MapExplorationInfo.GetExploredAreaIDsAtPosition
    for _,id in ipairs(self.innkeepers) do
        local side=npc.Get(id,"friendlyToFaction")
        if side=="AH" or side==(faction=="Alliance" and "A" or "H") then
            for _,p in ipairs(self:EntityPoints(npc,id)) do
                local map=C_Map.GetMapInfo(p.map)
                local area=innAreas[id]
                local matches=map and map.name==name or area and C_Map.GetAreaInfo and C_Map.GetAreaInfo(area)==name
                if not matches and explored and CreateVector2D and C_Map.GetAreaInfo then
                    for _,area in ipairs(explored(p.map,CreateVector2D(p.x,p.y)) or {}) do
                        if C_Map.GetAreaInfo(area)==name then matches=true;break end
                    end
                end
                if matches then
                    if lookup.point and not (lookup.point.map==p.map and lookup.point.x==p.x and lookup.point.y==p.y)
                        and not A.Navigation:Near(lookup.point,p,50) then
                        lookup.point=nil;return
                    end
                    lookup.point=lookup.point or p
                end
            end
        end
    end
    return lookup.point
end

function D:AmenityPoints(state,kind,maps)
    local points={}
    if not state.position or (kind~="train" and kind~="bind") then return points end
    local npc,flags=self.db.Npc,self.db.Enum.npcFlags
    local allowed={[state.position.map]=true}
    for map,selected in pairs(maps or {}) do
        local info=C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
        if selected and info and (info.mapType==2 or info.mapType==3) then allowed[map]=true end
    end
    local ids,seen={},{}
    for map in pairs(allowed) do
        for _,id in ipairs((self.amenitiesByMap or {})[map] or {}) do
            if not seen[id] then seen[id]=true;ids[#ids+1]=id end
        end
    end
    table.sort(ids)
    for _,id in ipairs(ids) do
        local faction=npc.Get(id,"friendlyToFaction")
        local friendly=faction=="AH" or faction==(state.faction=="Alliance" and "A" or state.faction=="Horde" and "H")
        if friendly and flag(npc.Get(id,"npcFlags"),kind=="train" and flags.TRAINER or flags.INNKEEPER) then
            for _,position in ipairs(self:EntityPoints(npc,id)) do
                if allowed[position.map] and not (A.Dungeon and A.Dungeon.TaskInstance and A.Dungeon.TaskInstance(position,state,self)) then
                    points[#points+1]={kind=kind,npcId=id,title=npc.Get(id,"name") or ("NPC #"..id),
                        description=npc.Get(id,"subName"),position=position,
                        bindName=kind=="bind" and innAreas[id] and C_Map.GetAreaInfo and C_Map.GetAreaInfo(innAreas[id]) or nil}
                end
            end
        end
    end
    return points
end

function D:ServicePoints(state,kind,missing)
    local result={}
    if not state.position then return result end
    local npc,flags=self.db.Npc,self.db.Enum.npcFlags
    local stock={}
    if kind=="supply" then
        for item,count in pairs(missing or {}) do
            for _,id in ipairs(self.db.Item.Get(item,"vendors") or {}) do
                if fixedVendor(id) then
                    stock[id]=stock[id] or {};stock[id][item]=(state.bags[item] or 0)+count
                end
            end
        end
    end
    for index,id in ipairs((self.servicesByMap or {})[state.position.map] or {}) do
        local friendly=npc.Get(id,"friendlyToFaction")
        local allowed=friendly=="AH" or (state.faction=="Alliance" and friendly=="A") or (state.faction=="Horde" and friendly=="H")
        local value=npc.Get(id,"npcFlags")
        local capable=kind=="repair" and flag(value,flags.REPAIR) or
            (kind=="vendor" or kind=="supply") and flag(value,flags.VENDOR)
        if allowed and capable and (kind~="supply" or stock[id]) then
            for _,point in ipairs(self:EntityPoints(npc,id)) do
                if point.map==state.position.map then
                    point.label="QuestieDB 服务 NPC 位置"
                    result[#result+1]={npcId=id,title=npc.Get(id,"name") or ("NPC #"..id),position=point,targets=stock[id]}
                end
            end
        end
        local thread,main=coroutine.running()
        if index%25==0 and thread and not main then coroutine.yield() end
    end
    return result
end

local function chineseTitle(value)
    return (not canaccessvalue or canaccessvalue(value)) and type(value)=="string"
        and value~="未知" and not value:match("^任务 #%d+$") and value:find("[\228-\233][\128-\191][\128-\191]")
end

function D:QuestTitle(id,native,database)
    if not A.questTitlesZhCN then return database or native end
    local record=self.cache[id]
    database=database or record and record.title
    if canaccessvalue and not canaccessvalue(native) then native=nil end
    if not chineseTitle(native) and not chineseTitle(database) and HaveQuestData and HaveQuestData(id)
        and C_QuestLog and C_QuestLog.GetTitleForQuestID then
        local name=C_QuestLog.GetTitleForQuestID(id)
        if chineseTitle(name) then native=name end
    end
    if chineseTitle(native) then
        if record then record.title=native else A.questTitlesZhCN[id]=native end
        return native
    end
    if chineseTitle(database) then return database end
    return A.questTitlesZhCN[id] or native or database
end

-- Forever splits the Aeonas story across three quest chains. Keep explicit DB
-- prerequisites when present. 81944 supplies a material during 81790, not after 82135.
local aeonasPrevious={
    [96438]=78093,[79939]=96438,[79940]=79939,[96449]=79940,[79945]=96449,
    [79946]=79945,[79963]=79946,[79970]=79963,[81762]=79970,[81764]=81762,
    [81765]=81764,[81766]=81765,[96476]=81766,[81790]=96476,[81885]=81790,[82135]=81885,
}
local aeonasNext={}
for child,parent in pairs(aeonasPrevious) do aeonasNext[parent]=child end
-- The dropped letters start the quests. Their sourceItemIds are the post-accept copies.
local letters={
    [79945]={item=215468,source=217957,text="在避难所击败血色十字军刺客，拾取「大十字军战士谕令」并在背包中使用。"},
    [81766]={item=219930,source=221575,text="在塞拉摩旅店拾取艾尔利克的「染血信函」，在背包中使用它接取任务。"},
}

-- Some contacts are missing or include a different step's NPC in the provider.
local correctedStarters={
    [311]={[2]={270,269}},[1194]={[2]={20805}},[5511]={{11057}},
    [1962]={{4576}},[5542]={{1855}},[5543]={{1855}},[5544]={{1855}},[6121]={{4217}},
    [79360]={{5905}},[79361]={{5905}},[79366]={{5905}},[93226]={{5396}},
    [94375]={{5891}},[94912]={{270459}},[96561]={[3]={274800}},
}
local correctedRecipients={
    [3505]={{247449}},[5511]={{11057}},
    [5944]={{12126}},[8152]={{16284}},[79358]={{259023}},[79360]={{4722}},[79361]={{5905}},
    [97287]={{269127}},[98287]={{11026}},
}
-- Named plants share an interaction for pickup and hand-in. Only draw an exact
-- static point when the quest-specific location is corroborated (see QUEST_SITES).
local plantSites={
    [996]={174600,57.54,20.00},
    [998]={174599,55.80,6.96},
    [1514]={173327,55.22,23.48},
    [2523]={171942,48.26,75.65},
    [4113]={164886,52.90,87.83},
    [4114]={174596,55.80,10.44},
    [4115]={164887,50.00,80.00},
    [4116]={174597,50.58,13.92},
    [4118]={174598,34.41,52.21},
    [4221]={174604,38.99,59.13},
    [4222]={174603,34.35,48.70},
    [4343]={174602,38.79,21.95},
    [4401]={171939,45.94,85.22},
    [4464]={174712,40.18,56.62},
    [4465]={174713,40.13,44.40},
    [4466]={174708,36.56,61.97},
    [4467]={174709,44.78,41.74},
}
for id,site in pairs(plantSites) do
    local contact={[2]={site[1]}}
    correctedStarters[id],correctedRecipients[id]=contact,contact
end
-- Supplement an absent phase without masking newer provider evidence.
-- The seven dwarf priest letters all end with Rohan in Ironforge.
for id=5634,5640 do correctedRecipients[id]={{11406}} end
local missingStarters={
    [98914]={{263569}},
    [8259]={{13417}},[9032]={{16012}},[98685]={{14368}},
    [84124]={{208841}},[86747]={{235903}},[98919]={{275276}},
    [93163]={[3]={257126}},[96087]={{227853}},[96265]={[3]={277154}},
    [97270]={[3]={277556}},[99233]={[3]={277557}},[99234]={[3]={277558}},
    [96917]={{267525}},[92067]={{249717}},[97183]={{14566}},
    [7367]={{13598}},[7368]={{13597}},[7873]={{14733}},[7876]={{14781}},[8080]={{14984}},[8123]={{15022}},
    [79098]={[3]={211813}},[87451]={[3]={280390}},[90813]={[3]={243203}},
    [91607]={[3]={246888}},[93971]={[3]={263930}},[95599]={[3]={221497}},
    [95935]={[3]={271612}},[95250]={{265701}},
    [98910]={{263570}},[98912]={{263570}},[98913]={{263569}},[99367]={{2357}},
}
local missingRecipients={
    [95181]={{256418}},[98914]={{263569}},
    [96917]={{267525}},[97182]={{14566}},[97185]={{14568}},
    [98918]={{275273}},[98919]={{275276}},[94357]={{258908}},[96087]={{227853}},[96265]={{268606}},[98830]={{14358}},
    [97270]={{14395}},[99233]={{14395}},[99234]={{14395}},[97271]={{14395}},
    [92067]={{249717}},[94825]={{258785}},[94826]={{258785}},[98685]={{14368}},
    [94330]={{14348}},[94343]={{257425}},[95250]={{265701}},[98910]={{263570}},[98912]={{263570}},
    [98913]={{263569}},[99367]={{2357}},
}
-- The profession is documented for these Elderwild offers. The skill points
-- required to accept them are unknown. A live NPC offer can confirm access.
-- Conflicting profession minima remain visible in manual lookup. The eight
-- Imperial Plate offers were recorded at Blacksmithing 243 on build 70959.
local professionPreviewRank={
    [1580]=1,[1582]=70,[2848]=200,[2849]=200,[2850]=200,[2851]=200,[2852]=200,[2853]=200,
    [2855]=200,[2856]=200,[2857]=200,[2858]=200,[2859]=200,[2860]=200,[3402]=1,[4104]=1,
    [4105]=1,[4106]=1,[4107]=1,[4109]=1,[4110]=1,[4111]=1,[4112]=1,[5883]=1,
    [5884]=1,[5885]=1,[5886]=1,[5888]=1,[5889]=1,[5890]=1,[5891]=1,[7652]=240,
    [7653]=240,[7654]=240,[7655]=240,[7656]=240,[7657]=240,[7658]=240,[7659]=240,[8228]=150,
    [8229]=150,[8798]=1,
}
local campSkills={[91564]=202,[92189]=164,[92433]=185,[97119]=185}
local campPrerequisites={
    [91564]={92449},[92189]={92449},[95769]={95026},[96674]={92449,92591},
}
-- Account rewards and fishing contest exchanges have regular levels but
-- no reliable availability window in the database. Keep manual lookup.
local conditionalOffers={
    [96917]=true,[8259]=true,[60860]=true,[60870]=true,[96087]=true,[98830]=true,
    [8193]=true,[8194]=true,[8221]=true,[8224]=true,[8225]=true,
    [97065]=true,[97066]=true,[97067]=true,
}
local function resolvedContacts(id,group,provider)
    local starts=group=="startedBy"
    local override=(starts and correctedStarters or correctedRecipients)[id]
    if override then return override end
    local missing=(starts and missingStarters or missingRecipients)[id]
    if not missing then return provider end
    for kind=1,3 do
        if provider and provider[kind] and #provider[kind]>0 then return provider end
    end
    return missing
end
local function contactSources(self,id,group)
    return resolvedContacts(id,group,self.db.Quest.Get(id,group))
end

function D:GetQuest(id,state)
    if self.cache[id] then return self.cache[id] end
    local values = self.db.Quest.GetAll(id, fields)
    if not values then
        for _,offers in pairs(state and state.questOffers or {}) do
            if type(offers[id])=="table" then return offers[id] end
        end
        local item=state and state.itemOffers and state.itemOffers[id]
        local details=catalogDetails[id]
        if item or details then
            local facts=self:CacheQuest({id=id,questLevel=-1},state or A)
            if facts or item then
                local title=state and state.quests and state.quests[id] and state.quests[id].title
                return {id=id,title=self:QuestTitle(id,title) or (details and details[3]) or (item and self.db.Item.Get(item,"name")) or ("任务 #"..id),
                    questLevel=facts and facts.level,requiredLevel=facts and facts.requiredLevel or details and details[1],
                    zoneOrSort=details and details[2],sourceItemId=id==98830 and 284660 or nil,taskFacts=facts,startedBy=item and {[3]={item}} or missingStarters[id],
                    finishedBy=missingRecipients[id]}
            end
        end
        return nil
    end
    local q = { id = id }
    for i, key in ipairs(fields) do q[key] = values and values[i] end
    q.startedBy=resolvedContacts(id,"startedBy",q.startedBy)
    if id==93604 and q.zoneOrSort==722 then q.zoneOrSort=16651 end
    if id>=5634 and id<=5640 then q.requiredRaces=4 end
    -- Ends Meet gives the scabbard at pickup. It is not a second outdoor errand.
    if id==93567 and (q.sourceItemId or 0)==0 then q.sourceItemId=274795 end
    if (id==7644 or id==97183) and (q.sourceItemId or 0)==0 then q.sourceItemId=18792 end
    q.taskFacts=self:CacheQuest(q,A)
    -- Rapid Escape is a level-zero stub in QuestieDB 1.1.5. The clue is provided
    -- at pickup. Forever's quest log and QuestXP traces agree on level and XP.
    if id==8152 and q.questLevel==0 and not q.taskFacts then
        q.taskFacts={level=57,requiredLevel=53,complex=false,objectives={},xp={{1,3000}}}
    end
    local catalog=A.DungeonCatalog
    local parent=id==86747 and 86746 or q.taskFacts and q.taskFacts.prerequisite or
        catalog and catalog.version==A.clientVersion and catalog.prerequisites and catalog.prerequisites[id]
    if parent and not next(q.preQuestGroup or {}) and not next(q.preQuestSingle or {}) then
        q.preQuestGroup=type(parent)=="table" and parent or {parent}
    end
    if campPrerequisites[id] and not next(q.preQuestGroup or {}) and not next(q.preQuestSingle or {}) then
        q.preQuestGroup=campPrerequisites[id]
    end
    if id==97183 and not next(q.preQuestGroup or {}) and not next(q.preQuestSingle or {}) then
        q.preQuestGroup={97182}
    end
    if id==9032 and not next(q.preQuestGroup or {}) and not next(q.preQuestSingle or {}) then
        q.preQuestSingle={84187,84188,84189,84190,84191,84192,84193,84194,97413}
    end
    local preview=professionPreviewRank[id]
    if preview and q.requiredSkill and preview<q.requiredSkill[2] then
        if id>=7652 and id<=7659 and q.requiredSkill[1]==164 and q.requiredSkill[2]>243 then
            q.requiredSkill={164,243}
            q.observedSkillRank=243
        end
        q.previewSkillRank=preview
    end
    if campSkills[id] and not q.requiredSkill and not next(q.requiredRanks or {}) then
        q.requiredSkill={campSkills[id],1}
        q.campSkill=true
    end
    -- The western camp introduces both encounters. Keep the two faction
    -- breadcrumbs as alternatives so the chain view can follow either route.
    if (id==90865 or id==92100) and not next(q.preQuestGroup or {}) and not next(q.preQuestSingle or {}) then
        q.preQuestSingle={91881,94782}
        q.westernPost=true
    end
    -- All three Sparklematics accept the same three first cleanings.
    -- The third machine references absent 2955 instead of 2952 in 1.1.12.
    if id==4604 and q.preQuestSingle and q.preQuestSingle[1]==2955 then
        q.preQuestSingle={unpack(q.preQuestSingle)}
        q.preQuestSingle[1]=2952
    end
    -- Both versions of Praise converge at the broken cannon.
    if id==93567 and q.preQuestSingle and #q.preQuestSingle==1 and q.preQuestSingle[1]==92102 then
        q.preQuestSingle={92102,93551}
    end
    if aeonasPrevious[id] and not next(q.preQuestGroup or {}) and not next(q.preQuestSingle or {}) then
        q.preQuestGroup={aeonasPrevious[id]}
        q.aeonasLink=true
    end
    if aeonasNext[id] and (q.nextQuestInChain or 0)==0 then q.nextQuestInChain=aeonasNext[id] end
    if id==81944 then q.parentQuest=81790;q.availableUntilCompleted=81790 end
    if letters[id] and not next(q.startedBy or {}) then q.startedBy={[3]={letters[id].item}} end
    if (id==92065 or id==92066) and catalog and catalog.version==A.clientVersion then
        q.requiredMinRep=q.requiredMinRep or {576,0} -- Timbermaw Hold, Neutral
    end
    q.repeatable = math.floor((q.specialFlags or 0) / 1) % 2 == 1
    local quests=state and state.quests or A.state and A.state.quests
    q.title = self:QuestTitle(id,quests and quests[id] and quests[id].title,q.name) or ("任务 #" .. id)
    if q.taskFacts and q.taskFacts.requiredLevel~=nil then
        q.questLevel,q.requiredLevel=q.taskFacts.level,q.taskFacts.requiredLevel
    end
    local sorts=A.TaskFacts and A.TaskFacts.cacheXP and A.TaskFacts.cacheXP.eventSorts
    if not q.taskFacts and sorts and sorts[-(q.zoneOrSort or 0)] then q.taskFacts={hidden="event"} end
    self.cache[id] = q
    return q
end

function D:Candidates(snapshot)
    local ids, seen = {}, {}
    local function add(id) if not seen[id] then ids[#ids + 1], seen[id] = id, true end end
    for id in pairs(snapshot.quests) do add(id) end
    for id in pairs(snapshot.itemOffers or {}) do add(id) end
    for _,offers in pairs(snapshot.questOffers or {}) do
        for id,available in pairs(offers) do if type(id)=="number" and available then add(id) end end
    end
    if self.db and self.db.Item then
        for item,count in pairs(snapshot.bags or {}) do
            local id=count>0 and self.db.Item.Get(item,"startQuest")
            if id and id>0 then add(id) end
        end
    end
    for _,id in ipairs(self.ids) do
        local q=self:GetQuest(id)
        if q and (q.requiredLevel or 0)<=snapshot.level and
            (not (snapshot.completed or {})[id] or q.repeatable) then add(id) end
    end
    if snapshot.locked then add(snapshot.locked) end
    table.sort(ids)
    return ids
end

-- Outdoor farming areas use a recorded spawn nearest the center of each populated patch.
local huntPatches=setmetatable({}, {__mode="k"})
local function patchesFor(spawns)
    if huntPatches[spawns]~=nil then return huntPatches[spawns] end
    local cells,seen={},{}
    local peak=0
    for _,p in ipairs(spawns) do
        if usableSpawn(p) then
            local x,y=p[1],p[2]
            local key=x..","..y
            if not seen[key] then
                seen[key]=true
                -- Outdoor zone maps have a 3:2 aspect ratio.
                local cellId=math.floor(x/3)*32+math.floor(y/4.5)
                local cell=cells[cellId] or {x=0,y=0}
                cells[cellId]=cell
                cell[#cell+1]=p
                cell.x,cell.y=cell.x+x,cell.y+y
                peak=math.max(peak,#cell)
            end
        end
    end
    local result=peak>=3 and {peak=peak,cells={}} or false
    if result then
        for cellId,cell in pairs(cells) do
            local x,y=cell.x/#cell,cell.y/#cell
            local best,distance
            for _,p in ipairs(cell) do
                local d=((p[1]-x)*1.5)^2+(p[2]-y)^2
                if not best or d<distance then best,distance=p,d end
            end
            result.cells[cellId]={point=best,count=#cell}
        end
    end
    huntPatches[spawns]=result
    return result
end

local function useHuntPatch(cells,cellId,minimum)
    if cells[cellId].count>=minimum then return true end
    -- Suppress a fringe point only in favour of a neighbouring patch. A smaller,
    -- separate camp can still be the best place for a player already beside it.
    local nearby=0
    for dx=-1,1 do
        for dy=-1,1 do
            local cell=cells[cellId+32*dx+dy]
            if cell then
                if cell.count>=minimum then return false end
                nearby=nearby+cell.count
            end
        end
    end
    return nearby>=3
end

D.summonedContacts={
    [14566]={instance=429,boss=11489,area=10024,room="厄运之槌西区庭院",entrance={357,60.3,30.2},
        hint="清理厄运之槌西区庭院，击败特迪斯·扭木，再与出现的上古圣马之魂交谈。"},
    [14568]={instance=289,boss=11622,area=2057,room="通灵学院尸骨储藏所",
        hint="在通灵学院尸骨储藏所完成审判事件，击败死亡骑士达克雷尔，拾取失落的灵魂并对战马使用，然后交付。"},
}

function D:EntityPoints(entity, id, allowArea, spawns, huntCount)
    spawns=spawns or entity.Get(id,"spawns")
    local points=self:SpawnPoints(spawns,allowArea,huntCount)
    if entity==self.db.Npc and arenaRares[id] and #points==0 and self.maps[357] then
        return {{map=self.maps[357],x=.625,y=.3037,sourceAreaId=357,spawnArea=true,approximate=true,
            siteName="厄运之槌露天竞技场",label="竞技场稀有首领活动区域"}}
    end
    if entity==self.db.Npc and id==14395 and #points==0 and self.maps[357] then
        return {{map=self.maps[357],x=.619,y=.301,sourceAreaId=357,siteName="厄运之槌竞技场上方"}}
    end
    -- These spirits appear after a boss encounter. The guide's outdoor pin is
    -- the instance door. Use the encounter room when the provider has no pin.
    local encounter=entity==self.db.Npc and self.summonedContacts[id]
    if encounter and (#points==0 or #points==1 and points[1].areaOnly) then
        local stops=A.DungeonCatalog and A.DungeonCatalog.routeStops
        for _,stop in ipairs(stops and stops[encounter.instance] or {}) do
            if stop.npc==encounter.boss and stop.map and C_Map.GetMapInfo(stop.map) then
                return {{map=stop.map,x=stop.x,y=stop.y,sourceAreaId=encounter.area,approximate=true,
                    sourceKind="encounter",label=encounter.room,siteName=encounter.room,travelHint=encounter.hint}}
            end
        end
    end
    -- The same spirit is a quest giver, an event target and a recipient.
    if entity==self.db.Npc and id==11957 and #points==1 and points[1].sourceAreaId==493 then
        points[1].x,points[1].y=.5463,.7509
    end
    -- 71091 recorded the soldier kill and the veteran offer at the same spot.
    -- Mark the search area, not a permanent quest giver at the old spawn.
    if entity==self.db.Npc and #points==1 and points[1].sourceAreaId==616 then
        local p=points[1]
        if id==255009 then
            p.x,p.y,p.spawnArea=.2577,.5113,true
            p.offerTrigger="击败士兵后接取"
            p.siteName,p.label="被遗忘的士兵","战争精英触发区域"
            p.travelHint="在废墟击败被遗忘的士兵，战争精英出现后与他交谈接取。"
        elseif id==249237 then
            p.x,p.y,p.spawnArea=.2657,.5384,true
            p.siteName,p.label="石像鬼雕像","永恒哨兵活动区域"
            p.travelHint="靠近废墟里的石像鬼雕像，等永恒哨兵苏醒后击败它。"
        end
    end
    -- Sergeant Riftan's fixed camp. The Riverglades terrain here is 165.76 yd
    -- (1.60.1 build 70862); the walking mesh has a single surface at 166 yd.
    if entity==self.db.Npc and id==258023 then
        for _,p in ipairs(points) do
            if p.map==2548 and math.abs(p.x-.3071)<.00001 and math.abs(p.y-.4906)<.00001 then p.z=165.76 end
        end
    end
    if entity==self.db.Npc and id==12126 and self.maps[28] and (#points==0 or #points==1 and points[1].areaOnly) then
        return {{map=self.maps[28],x=.539,y=.245,sourceAreaId=28,approximate=true,sourceKind="encounter",
            siteName="壁炉谷护送终点",label="护送终点附近",travelHint="随泰兰离开壁炉谷，在塔楼旁等剧情结束，再与出现的提里奥交谈。"}}
    end
    -- Pyron's synthetic continent pin misses the quarry. Forever kill credit locates
    -- the search area near the BRD portal, not a fixed spawn for this patrol.
    if entity==self.db.Npc and id==9026 and #points==1 and points[1].sourceAreaId==10074 and C_Map.GetMapInfo(1427) then
        points[1]={map=1427,x=0.2615,y=0.7413,sourceAreaId=1445,approximate=true,sourceKind="observation",
            siteName="黑石山采石场",label="任务目标附近",travelHint="进入黑石山，在黑石深渊入口外的采石场寻找巡逻的征服者派隆。"}
    end
    -- The two tram quests have no zone map. Guide to the existing entrance, then name the platform.
    local map=entity==self.db.Npc and ({[12997]=1455,[13016]=1455,[13018]=1453})[id]
    if #points==0 and map and spawns and spawns[2257] then
        for _,leg in ipairs(A.PublicTransitData and A.PublicTransitData.legs or {}) do
            if leg.kind=="tram" and leg.from.map==map then
                local city=map==1455 and "铁炉堡" or "暴风城"
                points[1]={map=map,x=leg.from.x,y=leg.from.y,sourceAreaId=2257,approximate=true,
                    label=leg.fromName,travelHint="进入地铁，在"..city.."一侧站台寻找"..(entity.Get(id,"name") or "任务目标").."。"}
                break
            end
        end
    end
    return points
end

function D:SpawnPoints(spawnList,allowArea,huntCount)
    local points,areas = {},{}
    for area, spawns in pairs(spawnList or {}) do
        local map = self.maps[area]
        local info=map and map>0 and C_Map.GetMapInfo(map)
        local patches=info and huntCount and huntCount>=1 and #spawns>=8 and
            (not info.mapType or info.mapType==3) and patchesFor(spawns)
        if patches and (huntCount>1 or patches.peak>=8) then
            -- Even one quest drop can take repeated kills. Only group these for well-sampled common mobs.
            local minimum=math.max(3,huntCount==1 and math.ceil(patches.peak/2) or math.min(huntCount,patches.peak))
            for cellId,patch in pairs(patches.cells) do
                if useHuntPatch(patches.cells,cellId,minimum) then
                    local p=patch.point
                    points[#points+1]={map=map,x=p[1]/100,y=p[2]/100,sourceAreaId=area,spawnArea=true}
                end
            end
        elseif info then
            for _, p in ipairs(spawns) do
                if usableSpawn(p) then
                    points[#points + 1] = { map = map, x = p[1] / 100, y = p[2] / 100, sourceAreaId=area }
                elseif allowArea and areaOnlySpawn(p) then
                    if areas[map]==nil then areas[map]=area elseif areas[map]~=area then areas[map]=false end
                end
            end
        end
    end
    if #points==0 then
        for map,area in pairs(areas) do points[#points+1]={map=map,x=0.5,y=0.5,sourceAreaId=area or nil,areaOnly=true,approximate=true,label="区域参考点"} end
    end
    table.sort(points,function(a,b)
        if a.map~=b.map then return a.map<b.map end
        if a.x~=b.x then return a.x<b.x end
        return a.y<b.y
    end)
    return points
end

-- Compare actual journeys only when competing locations are on separate land.
-- A more distant walk can still beat the ferry, or an unlocked flight can win.
local function nearerSource(state,point,distance,best,bestDistance,preferredMap)
    if not best then return true end
    local map=preferredMap or state.browseMap
    if map then
        if (point.map==map)~=(best.map==map) then return point.map==map end
        return distance and (not bestDistance or distance<bestDistance)
    end
    local travel=state.routeState or state
    local region=travel.regionTarget
    if region and (point.map==region.map)~=(best.map==region.map) then return point.map==region.map end
    if state.position and travel.runSpeed and travel.clientVersion and not travel.inInstance and
        not point.areaOnly and not best.areaOnly and A.Flights and A.Flights.Routes and
        A.Travel.Separated(point,best,A.Navigation) then
        local a=A.Flights.Routes(state.position,point,travel,A.Navigation)
        local b=A.Flights.Routes(state.position,best,travel,A.Navigation)
        local first=a and a[1].seconds or math.huge
        local second=b and b[1].seconds or math.huge
        if first~=second then return first<second end
    end
    if distance then return not bestDistance or distance<bestDistance end
    return not bestDistance and state.position and point.map==state.position.map and best.map~=point.map
end

-- Compare travel to a known patrol and a fixed spawn on equal terms.
local function preferObjective(state,point,distance,best,bestDistance)
    if best then
        local located=not point.approximate or point.sourceKind=="patrol"
        local bestLocated=not best.approximate or best.sourceKind=="patrol"
        if located~=bestLocated then return located end
    end
    return nearerSource(state,point,distance,best,bestDistance)
end

-- Felflick is in the southern cage. Both the turn-in POI and the provider
-- can point at an empty northern cage. See the interaction records in docs/QUEST_SITES.md.
local felflick={49.30,77.27}

-- In these quests the non-spawning credit NPC and triggerEnd refer to the
-- same interaction. The client may report it as either a monster or an event.
-- Use a landmark, not the player's location when the scripted credit arrived.
-- Fields: credit ID, UI map, area, x, y, landmark, instruction, usable item ID.
local creditSites={
    [3912]={271897,1446,440,.539,.290,"加基森城外墓地","在加基森城外的墓地使用视灵药剂，再向北到山脚石缝中找加里杨。",11243},
    [96085]={263615,2548,16591,.5942,.2930,"河流上游","沿河向北找到污染水源的生物并击败它。",entityKind="npc",entityId=263615},
    [98252]={271182,1440,331,.4079,.5764,"灰谷大道","在视野消失前引导基尔罗格之眼回到北边的大路，随后与它交谈。",entityKind="npc",entityId=271181},
    [984]={277995,1439,148,.3986,.5389,"熊怪营地","进入奥伯丁以南的熊怪营地，等日志确认已发现营地。"},
    [86813]={236987,1447,16,.4529,.223,"营地","在营地找到任务指定的病患，对其使用万灵药。",235510},
    [92646]={256634,2521,16593,.7487,.5302,"高塔平台","先在 65.4，50.5 进传送门，穿过风桥，到对面平台与同伴交谈后再挑战洛苏娜。"},
    [92872]={269668,1417,45,.176,.719,"激流堡后方海崖","从激流堡后方的崖边向大海撒墓尘包里的尘土。",278543},
    [92959]={268220,2482,616,.6343,.7414,"腐化的树","先点击腐化的树召出古树，击败后在遗骸上种下种子。"},
    [93567]={255777,2482,616,.2756,.5087,"损坏的火炮","在损坏的火炮旁与老兵交谈，听他讲完往事。"},
    [95006]={278309,1450,493,.4145,.4363,"奥洛凯","与奥洛凯交谈，等幻象结束后再离开。"},
    [95611]={262049,2482,616,.666,.841,"双石神龛","在两块立石之间使用包裹，埋葬遗骸。",269998},
    [96550]={255038,2482,616,.088,.4648,"长者之野瞭望台","在瞭望台内使用刺绣剑鞘，与出现的战争精英交谈并听完故事。",274795,
        entityKind="npc",entityId=255038},
    [96322]={264707,2482,616,felflick[1]/100,felflick[2]/100,"南侧牢笼","留在南侧牢笼旁，再与邪击交谈并作出选择。",
        entityKind="npc",entityId=263757},
    [96435]={266513,2482,616,.407,.802,"骸骨堆","在软泥池旁的骨堆前使用术士骸骨袋。准备好迎战 58 级精英后再点击骨堆交付。",
        273296,entityKind="object",entityId=652449},
    [96302]={264528,2482,616,.7063,.4039,"巨型遗骸","到山顶巨大骸骨的头骨前使用熏香。",273801},
    [96449]={273097,1437,11,.0965,.6216,"旧小艇","从米奈希尔港接任务处往南走，点击岸边的旧小艇前往避难所。"},
    [96979]={267213,2482,616,.4146,.4499,"瀑布桥头","到瀑布中段的桥头，右键使用饮水葫芦装水。",275991},
    [97010]={267462,2482,616,.5345,.3338,"部落法师塔","登上部落法师塔顶，向地面投掷爆炸符文碎片，等待对话结束。",276145},
    [98059]={270424,1424,267,.299,.416,"市政厅账桌","进入市政厅，在大厅中央摆有书卷的桌子旁使用密封的申请书。",279386},
}
creditSites[93835]=creditSites[92646]
creditSites[93551]={265375,2482,616,.2756,.5087,"损坏的火炮","回海加尔山，在损坏的火炮旁使用刺绣剑鞘召出战争精英。",274795,
    entityKind="npc",entityId=265375}
creditSites[92102]=creditSites[93551]

local function creditSite(id)
    local row=creditSites[id]
    return {map=row[2],sourceAreaId=row[3],x=row[4],y=row[5],siteName=row[6],travelHint=row[7],
        entityKind=row.entityKind,entityId=row.entityId,useItem=row[8],sourceKind=row[8] and "itemUse" or "interaction",approximate=true,label="任务地点附近"}
end

-- The rift is faction-specific. Some providers only list the Horde event.
local rifts={Alliance={area=40,x=53.18,y=40.02,name="西部荒野哨兵岭"},
    Horde={area=85,x=53.85,y=57.01,name="提瑞斯法林地"}}

function D:TriggerTarget(q,state)
    if creditSites[q.id] then return creditSite(q.id) end
    local trigger=self.db.Quest.Get(q.id,"triggerEnd")
    -- The 1.1.12 export omits the excavation camp trigger (45628).
    if q.id==273 and not trigger and self.maps[38] then
        return {map=self.maps[38],sourceAreaId=38,x=.5116,y=.6896,sourceKind="trigger",approximate=true,
            label="挖掘场营地附近",travelHint="到洛克莫丹东南的挖掘场营地，再与胡达尔交谈。"}
    end
    local rift=q.id==84213 and rifts[state.faction]
    if rift then
        return {map=self.maps[rift.area],x=rift.x/100,y=rift.y/100,sourceAreaId=rift.area,
            sourceKind="interaction",approximate=true,label="任务地点附近",
            travelHint="在"..rift.name.."附近使用任务道具，完成事件后与机械臂互动。"}
    end
    local best,bestDistance
    for _,point in ipairs(self:SpawnPoints(trigger and trigger[2],true)) do
        local distance=A.Navigation:Distance(state.position,point)
        if preferObjective(state,point,distance,best,bestDistance) then
            best,bestDistance=point,distance
        end
    end
    if best then best.sourceKind="trigger";best.label=best.approximate and "区域参考点" or "任务事件地点" end
    return best
end

function D:AreaTarget(q)
    local area=q.zoneOrSort
    local map=type(area)=="number" and area>0 and self.maps and self.maps[area]
    if map and map>0 and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map) then
        return {map=map,x=0.5,y=0.5,label="区域参考点",areaOnly=true,approximate=true}
    end
end

-- Class/race categories are not geographic areas; the giver's area is the last reference.
function D:QuestAreaTarget(q,state)
    local point=self:AreaTarget(q)
    if point or type(q.zoneOrSort)=="number" and q.zoneOrSort>0 then return point end
    local giver=self:Target(q,{quests={},completed={},position=state.position,faction=state.faction,locked=q.id})
    if giver then
        return {map=giver.map,x=0.5,y=0.5,label="区域参考点",areaOnly=true,approximate=true}
    end
end

local function nativeWaypoint(id)
    if C_QuestLog and C_QuestLog.GetNextWaypoint then
        local map, x, y = C_QuestLog.GetNextWaypoint(id)
        if map and map > 0 and x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
            return { map = map, x = x, y = y, label = "客户端任务目标" }
        end
    end
end

local function contactName(self,entity,id)
    local name=entity.Get(id,"name")
    if entity==self.db.Item and A.QuestItemZhCN then return A.QuestItemZhCN(id,name) end
    if entity==self.db.Object and A.contactObjectsZhCN and not chineseTitle(name) then return A.contactObjectsZhCN[id] or name end
    return name
end

local function soleContact(self,sources)
    if not sources or #(sources[1] or {})+#(sources[2] or {})~=1 then return end
    local npc=#(sources[1] or {})==1
    local id=sources[npc and 1 or 2][1]
    return {entityKind=npc and "npc" or "object",entityId=id,
        entityName=contactName(self,npc and self.db.Npc or self.db.Object,id)}
end

local function oppositeGiver(entity,id,faction)
    local side=entity.Get(id,"friendlyToFaction")
    return side=="H" and faction=="Alliance" or side=="A" and faction=="Horde"
end

-- Only rule out the whole quest after checking every usable NPC. Item and
-- object starts have independent availability checks in Target.
function D:GiversUnavailable(q,state)
    local sources=q.startedBy
    if not (sources and sources[1] and sources[1][1]) or
        sources[2] and sources[2][1] or sources[3] and sources[3][1] then return false end
    local refused=false
    for _,npc in ipairs(sources[1]) do
        if A.State.OfferMissing(state.questOffers[npc],q.id) then
            refused=true
        elseif #sources[1]==1 or not oppositeGiver(self.db.Npc,npc,state.faction) then
            return false
        end
    end
    return refused
end

local function hasFriendlyRecipient(entity,sources,faction)
    local npcs=sources[1] or {}
    if #npcs<2 then return false end
    local friendly=faction=="Alliance" and "A" or faction=="Horde" and "H"
    for _,id in ipairs(npcs) do
        local side=entity.Get(id,"friendlyToFaction")
        if side=="AH" or friendly and side==friendly then return true end
    end
    return false
end

-- Ghostmaw's two Riverglades bounties share this NPC. The provider has sightings
-- but no ordered path. These bends trace the reported river corridor on the zone map.
local ghostmawRiver = { [16591] = {{
    {63.4,37.2},{62.3,38.6},{62.3,40.1},{61.8,40.9},{60.3,42.1},{58.2,42.1},
    {57.1,42.9},{55.9,44.2},{55.4,45.6},{55.3,47.2},{54.7,49.3},{54.1,50.9},
    {53.1,52.1},{52.2,52.5},{50.3,52.4},{49.6,52.4},{48.8,53.4},{47.6,53.9},
    {47.1,54.8},{46.7,56.4},{46.4,57.6},{45.4,58.5},{44.0,59.6},{43.0,61.0},
    {42.4,62.5},{42.3,64.6},{42.6,66.0},{43.4,67.3},{44.5,68.2},{46.0,68.8},
    {47.5,68.8},{49.2,68.3},{50.5,67.4},{51.5,66.8},{52.7,66.9},{53.6,67.6},
    {53.8,68.9},{53.7,70.5},{53.2,71.7},{52.3,72.9},{51.2,73.5},{50.1,74.4},
    {49.7,75.6},{49.5,77.4},{49.6,78.6},{50.1,79.8},
}} }

local function npcPatrols(self,id)
    local paths=self.db.Npc.Get(id,"waypoints")
    if id==263380 and not (paths and paths[16591] and #paths[16591]>0) then return ghostmawRiver end
    return paths
end

-- Short movements within speaking distance of the listed contact use the same
-- meeting point. Compare the whole path; a near first waypoint can lead far away.
local function localContactMovement(point,paths,maps)
    if type(paths)~="table" then return false end
    local measured=false
    for area,segments in pairs(paths) do
        if maps[area]~=point.map or type(segments)~="table" then return false end
        for _,segment in ipairs(segments) do
            if type(segment)~="table" then return false end
            for _,node in ipairs(segment) do
                if type(node)~="table" or not usableSpawn(node) then return false end
                local d=A.Navigation:Distance(point,{map=point.map,x=node[1]/100,y=node[2]/100})
                if not d or d>18 then return false end
                measured=true
            end
        end
    end
    return measured
end

-- Prefer a node on the player's map; when planning from elsewhere, use the
-- patrol node closest to the selected spawn on its own map.
local function patrolTarget(point,paths,origin,maps,phase,pin)
    if type(paths)~="table" or (phase~="objective" and localContactMovement(point,paths,maps)) then return end
    local best,bestMap,bestArea,bestRank,nearest
    for area,segments in pairs(paths) do
        local map=maps[area]
        local reference=origin and origin.map==map and origin or point
        if map and type(segments)=="table" and (phase~="objective" or area==point.sourceAreaId) then
            for _,path in ipairs(segments) do
                for _,node in ipairs(type(path)=="table" and path or {}) do
                    if type(node)=="table" and usableSpawn(node) then
                        local x,y=node[1]/100,node[2]/100
                        if pin and pin.map==map and A.Navigation:Near(pin,{map=map,x=x,y=y},30) then return true end
                        if reference.map==map then
                            local rank=reference==origin and 2 or 1
                            local d=((x-reference.x)*1.5)^2+(y-reference.y)^2
                            if not best or rank>bestRank or rank==bestRank and (d<nearest or
                                d==nearest and area<bestArea) then
                                best,bestMap,bestArea,bestRank,nearest=node,map,area,rank,d
                            end
                        end
                    end
                end
            end
        end
    end
    if not best then return end
    point.map,point.x,point.y,point.sourceAreaId,point.z=bestMap,best[1]/100,best[2]/100,bestArea,nil
    point.sourceKind="patrol"
    point.approximate,point.label=true,"巡逻路线参考点"
    point.travelHint="沿巡逻路线寻找「"..(point.entityName or "任务目标").."」"..
        (phase=="objective" and "。" or phase=="turnin" and "交付任务。" or "接取任务。")
end

local function matchesSourceMap(waypoint,target)
    return not (target and target.areaOnly and target.sourceAreaId) or waypoint.map==target.map
end

local function waypointFitsTarget(self,q,state,waypoint,target,turnin)
    if not matchesSourceMap(waypoint,target) then return false end
    local instanceFor=(state.inInstance or turnin) and A.Dungeon and A.Dungeon.TaskInstance
    if not instanceFor then return true end
    local area=not target and self:UnmappedTargetArea(q,state)
    local destination=instanceFor(target,state,self,area)
    if not destination or (not turnin and destination.instanceId~=state.instanceId) then return true end
    return instanceFor(waypoint,state,self)==destination
end

local function collectedLoot(loot,state)
    return loot and ((state.bags or {})[loot.id] or 0)>=loot.count
end

-- Verified fixed contacts. The two Argent Medics share one provider record.
local contactSpawns={
    [263757]={[616]={felflick}},
    [16284]={[139]={{70.88,48.21}}}, -- chapel
    [2614]={[139]={{40.52,35.35}}}, -- field camp
    [11701]={[490]={{71.46,73.86}}}, -- Mor'vek at the crater's southeast entrance
    [228956]={[440]={{59.2,99.6}}}, -- Sebastian's offshore platform
    [253096]={[405]={{35.46,92.23}}}, -- Halea in Gelkis Village
    [2543]={[36]={{14.16,59.73}}}, -- Ansirem in Forever Dalaran
}
-- Restrict only verified quest contacts, never the entity's other uses. Some
-- records repeat the departure point on a different map from the hand-in.
local npcAreas={
    [263757]=616, -- Felflick
    [16284]=139,[2614]=139, -- Light's Hope Chapel and the field camp
    [228216]=618, -- Numi, Everlook
    [256222]=616, -- Ketharas, Mount Hyjal
    [248840]=130, -- Trevan Rol, the Sepulcher
    [259023]=45,  -- Veyric Thunderhame, Arathi Highlands
}
-- The spirit is summoned beside the shrine. Its normal spawn is in Silverpine.
local waterShrine={[40]={{45.59,59.91}}}
local earthAreas={[1517]=14,[1518]=14,[1520]=215,[1521]=215,[94374]=1,[94375]=1}
local fireAreas={[1526]=14,[1527]=14,[94467]=38,[94468]=38}
-- Older releases collected several unrelated locations for a named mob.
-- Use the reviewed Forever spawn only for those legacy clouds, not for patrols.
local namedHunts={
    [218032]={45,69.60,81.57}, [252863]={16593,47.82,77.81},
    [255906]={16591,16.00,73.20}, [256881]={16591,25.95,44.24},
    [256891]={16591,29.95,41.61}, [256899]={16591,44.85,51.20},
    [260211]={16591,75.51,34.37}, [260235]={16591,84.38,51.20},
    [260244]={16591,74.42,72.63}, [260973]={16591,73.86,26.67},
    [263141]={16591,31.48,73.20}, [263315]={16591,59.41,53.89},
    [269057]={357,48.99,46.27}, [270772]={47,24.49,65.32},
}

-- A journal category is not a general-purpose map restriction. These specific
-- branches share drops with another continent or a different starting zone.
local itemAreas={
    [1525]={[5026]=17,[6652]=14}, [94466]={[5026]=38,[6652]=38},
    [1526]={[6655]=14}, [94467]={[6655]=38},
    [96087]={[272023]=2057,[272024]=2017,[272025]=2017},
    [92014]={[274586]=616}, [93833]={[262816]=616},
    [92609]={[253341]=616}, [95027]={[253341]=616},
}
local function contactArea(sources,id,faction,turnin)
    local npcs,objects=sources[1],sources[2]
    local npc,obj=npcs and npcs[1],objects and objects[1]
    if npc and not npcs[2] and not obj then
        if npc==275276 and id==98919 or npc==275273 and id==98918 then return 17 end
        if npc==258785 and turnin and (id==94825 or id==94826) then return 1537 end
        if npc==5891 then return earthAreas[id] end
        if npc==5895 and (id==94503 or id==94505) then return 40 end
        if npc==258043 and id==94505 and turnin then return 38 end
        if npc==13816 and turnin then
            if id==7221 then return 2597 end -- Dun Baldar garrison
            if id==7141 then return 36 end -- outside the valley
        end
        return npcAreas[npc]
    elseif obj and not objects[2] and not npc then
        if obj==61934 then return fireAreas[id] end
        if obj==668183 then return 139 end -- Argent Wayfinder, upstream from the fallen elves
        if obj==459259 and id==84213 and rifts[faction] then return rifts[faction].area end
    end
end

local function contactHint(point,spawn,turnin,questId)
    if questId==311 and not turnin and (point.entityId==269 or point.entityId==270) then
        point.travelHint="给地下室的守卫一杯雷霆麦酒，趁他走开时点击酒桶接取后续。"
    elseif questId==1194 and not turnin and point.entityId==20805 then
        point.travelHint="先找扎米克引开瑞兹尔，再进小屋点击无人看守的图表。"
    elseif point.entityKind=="npc" and point.entityId==302 and point.map==1431 then
        point.travelHint="到暮色森林东部的小屋内找盲眼玛丽。"
    end
    -- Forever quests 657 and 660 share Kinelory, who leaves Quae during the escort.
    if point.entityKind=="npc" and point.entityId==2713 and not point.travelHint then
        point.travelHint="若只看到奎艾，可在奎艾处等基恩洛护送结束后返回。"
        if spawn then point.sourceKind,point.label="escortStart","护送起点" end
    elseif point.entityKind=="object" and point.entityId==654121 then
        point.travelHint=turnin and "去长者之野西侧的瞭望台，点击刺绣剑鞘交付。" or "点击刺绣剑鞘接取，再在瞭望台内使用它。"
    elseif turnin and (questId==93551 or questId==92102) then
        point.travelHint="到损坏的火炮旁，若看不到战争精英，使用刺绣剑鞘召出他。"
    elseif questId==86614 and point.entityId==665289 then
        point.spawnArea,point.label,point.travelHint=true,"工具箱出没区域","先在湖岸 48.1，39.7 寻找废弃的钓鱼工具箱。若未找到，再看 45.7，43.3。"
    elseif turnin and questId==98252 then
        point.spawnArea,point.label,point.travelHint=true,"道路交付区","在灰谷大道上寻找刚引导回来的基尔罗格之眼。"
    elseif not turnin and questId==84124 and point.entityId==208841 then
        point.approximate,point.spawnArea,point.offerTrigger=true,true,"召唤后接取"
        point.travelHint="先在燃烧平原黑石要塞击败兽人，获得战争节奏效果后，到北侧祭坛输入 /salute。击败现身的勇士接取任务。"
    elseif turnin and point.entityId==14395 then
        point.travelHint="在菲拉斯厄运之槌露天竞技场上方找格林比克斯交付。"
    elseif turnin and questId==96558 then
        point.travelHint="在废墟上方的战斗储物箱交付，随后在背包中使用「钓鱼之旅」接取后续。"
    elseif point.entityKind=="npc" and point.entityId==263757 then
        point.siteName="南侧牢笼"
        point.travelHint="去南侧牢笼找邪击。若在空笼旁，继续往南走。"
    elseif point.entityKind=="object" and point.entityId==652449 then
        point.siteName="骸骨堆"
        point.travelHint=turnin and "先清理周围小怪，再向骨堆交付。交付时可能立即出现 58 级精英软泥怪。"
            or "点击骨堆接「融合的骨髓」，留意前一步交付时已经出现的精英软泥怪。"
    elseif point.entityKind=="npc" and point.entityId==228216 then
        point.siteName="永望镇"
        point.travelHint=turnin and "去冬泉谷永望镇找努米交付任务。" or "在冬泉谷永望镇向努米接取任务。"
    elseif point.entityKind=="npc" and point.entityId==228956 then
        point.travelHint="从塔纳利斯南岸向南，经过海岛后继续到海上平台找塞巴斯迪安。"
    elseif point.entityKind=="npc" and point.entityId==5895 and point.map==1436 then
        point.travelHint="在西部荒野被遗忘的神龛旁喝下水之灵契，到池塘中央与水之魂交谈。"
        if spawn then point.approximate,point.label=true,"神龛附近" end
    elseif point.entityKind=="npc" and point.entityId==5891 and turnin then
        point.travelHint="在"..(point.map==1412 and "科多石" or "灵魂石").."旁喝下大地灵契，再与大地之魂交谈。"
    elseif point.entityKind=="npc" and point.entityId==16284 then
        point.siteName,point.travelHint="圣光之愿礼拜堂","去圣光之愿礼拜堂找银色医师。"
    elseif point.entityKind=="npc" and point.entityId==2614 then
        point.siteName,point.travelHint="黑木湖西北营地","去黑木湖西北方的银色黎明营地找银色医师。"
    elseif point.entityKind=="object" and point.entityId==668183 then
        point.travelHint=turnin and "沿索多里尔河向北，在东瘟疫之地一侧找到银色寻路者。" or "在银色寻路者处接取后续任务。"
    elseif turnin and point.entityKind=="object" and point.entityId==177491 then
        -- Both factions place the quest barrel on crate 177490 at the same mill.
        point.travelHint="在北山伐木场的箱子上放置白蚁桶，再与桶互动交付。"
    end
    return point
end

-- Some scripted Forever approaches have no objective pin.
-- Use the contact's spawn as a landmark only after checking the live waypoint.
local scriptedSteps={
    [92432]={map=1421,269127,"达拉然城入口","前往达拉然城门口，找大法师茉德拉的影像交付。"},
    [92434]={map=1421,269127,"达拉然城入口","沿洛丹伦湖岸找到达拉然城入口，再与大法师茉德拉的影像交谈。"},
    [95194]={260146,"塞拉摩旅店","去塞拉摩旅店里屋找萨利·麦克利里。"},
    [95196]={260271,"塞拉摩城外","到塞拉摩城外墓地后方与萨利·麦克利里会合。"},
    [95198]={4968,"塞拉摩法师塔","在塞拉摩法师塔使用军情七处伪装套件，替换守卫，听完密谈后解除伪装。"},
    [95284]={260383,"奥卡兹岛滩头","到奥卡兹岛西南侧的营地找乌尔卡中士。"},
    [95285]={260383,"奥卡兹岛滩头","与乌尔卡中士交谈，了解岛上的情况。"},
}

-- Each camp has a different host. The fire shares an object ID across all seven.
local campHosts={[95998]=263399,[96101]=263664,[96604]=265809,[96605]=265810,
    [96606]=265811,[96607]=265812,[96608]=265813}
-- Client criteria are skill checks, not additional map events.
local campCriteria={}
for _,id in ipairs({227814,231050,231080,231102,231124,231148,231168}) do campCriteria[id]="制皮" end
for _,id in ipairs({227800,231023,231066,231090,231136}) do campCriteria[id]="锻造" end
for _,id in ipairs({227798,231021,231064,231110,231134}) do campCriteria[id]="炼金术" end
for _,id in ipairs({227816,231052,231082,231104,231150,231170}) do campCriteria[id]="采矿" end
for _,id in ipairs({227808,231031,231074,231096,231118,231142,231162}) do campCriteria[id]="急救" end
for _,id in ipairs({227810,231033,231076,231098,231120,231144,231164}) do campCriteria[id]="钓鱼" end
for _,id in ipairs({227812,231035,231078,231100,231122,231146,231166}) do campCriteria[id]="草药学" end
for _,id in ipairs({227818,231054,231084,231106,231128,231152,231172}) do campCriteria[id]="剥皮" end
for _,id in ipairs({225132,225219,231086,231108,231130,231154,231174,231176}) do campCriteria[id]="裁缝" end
for _,id in ipairs({227806,231029,231072,231094,231116,231140,231649,231653}) do campCriteria[id]="工程学" end
for _,id in ipairs({231027,231070,231092,231114,231647,231651}) do campCriteria[id]="附魔" end
local campActions={"在营火旁坐下。","保持坐姿，等到获得休息加速效果。"}
-- Successful uses of item 267079, spanning the summit rather than the quest giver.
local staffSites={{.7299,.4253},{.7769,.3272},{.745,.2702},{.6914,.247}}
local pylons={
    [39990]={"西部水晶塔",.4368,.3474},
    [39991]={"东部水晶塔",.7362,.2307},
    [39992]={"神殿水晶塔",.4754,.7689},
}
local function scriptedLandmark(self,id,state,o,index)
    if id==92914 then
        local trigger=o and o.areaTriggerId
        if not trigger and index and o and o.type=="event" and #(state.quests[id].objectives or {})==3 then trigger=39989+index end
        local site=pylons[trigger]
        if site and self.maps[16651] then
            return {map=self.maps[16651],sourceAreaId=16651,x=site[2],y=site[3],sourceKind="trigger",approximate=true,
                siteName=site[1],travelHint="靠近"..site[1].."，确认探索进度。"}
        end
    elseif id==92169 and self.maps[616] then
        local nearest,distance
        for _,site in ipairs(staffSites) do
            local d=A.Navigation:Distance(state.position,{map=self.maps[616],x=site[1],y=site[2]})
            if not nearest or d and (not distance or d<distance) then nearest,distance=site,d end
        end
        return {map=self.maps[616],sourceAreaId=616,x=nearest[1],y=nearest[2],
            siteName="黑棘契约成员",approximate=true,spawnArea=true,
            travelHint="先对黑棘契约成员使用任务法杖解除结界，再击败他们。"}
    elseif id==95885 then
        local p=self:EntityPoints(self.db.Object,645153,false)[1]
        if p then
            p.siteName,p.approximate="供奉石",true
            p.travelHint="在供奉石旁使用被折磨的灵魂，按提示献血并释放灵魂。"
            return p
        end
    end
    local host=campHosts[id]
    if host then
        local p=self:EntityPoints(self.db.Npc,host,false)[1]
        if p then
            p.siteName,p.approximate="营火",true
            p.travelHint="在"..(contactName(self,self.db.Npc,host) or "任务发布者").."旁的营火边坐下，等到获得休息加速效果。"
            return p
        end
    end
    local cue=scriptedSteps[id]
    if not cue then return end
    for _,p in ipairs(self:EntityPoints(self.db.Npc,cue[1],false)) do
        if p.map==(cue.map or 1445) then
            p.siteName,p.travelHint,p.approximate=cue[2],cue[3],true
            return p
        end
    end
end

-- Client on-use spells that produce quest starters (1.60.1.70862).
local starterPreparation={
    [277154]="集齐深穴的腐化碎片，在背包中使用碎片合成宝石。",
    [9254]="集齐上、中、下三块地图碎片，在背包中右键合成藏宝图。",
    [18769]="集齐《高级铸甲技术》第一卷的上、下半部，在背包中合订。",
    [18770]="集齐《高级铸甲技术》第二卷的上、下半部，在背包中合订。",
    [18771]="集齐《高级铸甲技术》第三卷的上、下半部，在背包中合订。",
    [22727]="收集 40 块埃提耶什的碎片，右键合成杖柄。",
    [216880]="先解译神秘的巨魔卷轴。",
    [280179]="按货物箱上的清单补齐物资，封箱后检查背包中的货运标签。",
    [280180]="按货物箱上的清单补齐物资，封箱后检查背包中的货运标签。",
}
for item,suit in pairs({[19228]="野兽",[19257]="督军",[19267]="元素",[19277]="入口"}) do
    starterPreparation[item]="集齐"..suit.."之一至八，在背包中右键合成套牌。"
end

-- A container or an earlier quest reward is a way to obtain a starter,
-- not a guaranteed offer at a location. Do not invent a map pin for it.
local welcomeVoucher={[14646]=true,[14647]=true,[14648]=true,[14649]=true,[14650]=true,[14651]=true,[251900]=true}
D.graveyardPaperHint="到洛丹伦废墟的拉斯玛尔墓地，在爱德华·织心的遗体旁拾取揉皱的纸，再使用背包中的信件接取任务。"
local function starterHint(data,q,state,item)
    local db=data.db
    if item.id==274800 then
        item.text="在海加尔山完成「士兵的慰藉」，从战斗储物箱领取「"..item.name.."」，再在背包中使用。"
        return
    elseif welcomeVoucher[item.id] then
        item.text="持有典藏版礼品券时，在背包中右键「"..item.name.."」接取。"
        return
    elseif item.id==22723 then
        item.text="在邮箱查收名单登记员的来信，取出后在背包中使用。"
        return
    elseif q.id==92415 then
        item.areaId,item.text=16611,D.graveyardPaperHint
        return
    end
    if starterPreparation[item.id] then
        item.text=starterPreparation[item.id].."使用「"..item.name.."」接取任务。"
        return
    end
    local names,carried={},{}
    for _,id in ipairs(db.Item.Get(item.id,"itemDrops") or {}) do
        local name=contactName(data,db.Item,id) or ("物品 #"..id)
        names[#names+1]=name
        if ((state.bags or {})[id] or 0)>0 then carried[#carried+1]=name end
    end
    if #names>0 then
        item.text=(#carried>0 and "打开背包中的「" or "打开「")..
            table.concat(#carried>0 and carried or names,"」或「").."」，有机会获得「"..item.name.."」，再使用它接取任务。"
        return
    end
    for _,id in ipairs(db.Item.Get(item.id,"questRewards") or {}) do
        if id~=q.id then
            local source=data:GetQuest(id)
            if source and source.title then names[#names+1]=source.title end
        end
    end
    if #names==0 then
        -- The reverse item index may omit a documented reward. Match the
        -- actual item ID in the direct prerequisite's guaranteed rewards.
        for _,group in ipairs({q.preQuestGroup or {},q.preQuestSingle or {}}) do
            for _,id in ipairs(group) do
                local source=id>0 and id~=q.id and data:GetQuest(id)
                local rewards=source and source.taskFacts and source.taskFacts.rewards
                for _,reward in ipairs(rewards and rewards.items or {}) do
                    if reward.id==item.id and source.title then names[#names+1]=source.title;break end
                end
            end
        end
    end
    if #names>0 then
        item.text="「"..item.name.."」来自任务「"..table.concat(names,"」或「").."」的奖励，取得后在背包中使用。"
    elseif q.zoneOrSort==16941 then
        item.text="这份工匠文书可从世界掉落或向其他玩家购买，拿到后在背包中使用。"
    elseif q.id==708 and item.id==4613 then
        item.text="旧资料记载荒芜之地的稀有精英扎里科特掉落「"..item.name.."」。当前版本掉落待核。"
    elseif q.id==7508 and item.id==18513 then
        item.text="先向厄运之槌的博学者莱德罗斯交付屠龙纲要，再检查背包中是否有「"..item.name.."」。"
    else
        -- Some event or summoned sources have a name but no fixed spawn.
        -- Keep the action visible without routing to a made-up coordinate.
        for _,key in ipairs({"objectDrops","npcDrops"}) do
            local object=key=="objectDrops"
            local ids=object and (db.Item.Get(item.id,key) or {}) or data:NpcDrops(item.id)
            for _,id in ipairs(ids or {}) do
                local name=contactName(data,object and db.Object or db.Npc,id)
                if name then names[#names+1]=name end
                if #names==3 then break end
            end
            if #names>0 then
                local action=object and "查看" or "击败"
                local more=#ids>#names and "等目标" or ""
                item.text=action.."「"..table.concat(names,"」或「").."」"..more.."，有机会拾取「"..item.name.."」，再使用接取。"
                return
            end
        end
    end
end

-- Item starts have no quest giver. Resolve the drop only for an explicit lookup,
-- so a random drop never becomes an automatic pickup or an observed NPC offer.
local function starterSource(data,state,item,pickupMap)
    local best,distance
    eachItemDrop(data,item.id,state,function(entity,id,kind,spawns)
        for _,p in ipairs(data:EntityPoints(entity,id,false,spawns,kind=="npc" and 1 or nil)) do
            local d=A.Navigation:Distance(state.position,p)
            if nearerSource(state,p,d,best,distance,pickupMap) then
                p.entityKind,p.entityId,p.entityName=kind,id,contactName(data,entity,id)
                best,distance=p,d
            end
        end
    end)
    if not best then
        for _,id in ipairs(data.db.Item.Get(item.id,"vendors") or {}) do
            if fixedVendor(id) and not oppositeGiver(data.db.Npc,id,state.faction) then
                for _,p in ipairs(data:EntityPoints(data.db.Npc,id,false)) do
                    local d=A.Navigation:Distance(state.position,p)
                    if nearerSource(state,p,d,best,distance,pickupMap) then
                        p.entityKind,p.entityId,p.entityName="npc",id,contactName(data,data.db.Npc,id)
                        best,distance=p,d
                    end
                end
            end
        end
        if best then
            item.text="向「"..(best.entityName or "商人").."」购买「"..item.name.."」，再在背包中使用。"
            best.offerTrigger,best.travelHint,best.label="购买任务物品",item.text,best.entityName
            return best
        end
    end
    if not best then return end
    local npc=best.entityKind=="npc"
    if npc then patrolTarget(best,npcPatrols(data,best.entityId),state.position,data.maps,"objective") end
    local source=best.entityName or (npc and "目标生物" or "任务物件")
    local action=npc and (best.sourceKind=="patrol" and "沿巡逻路线寻找并击败" or "击败") or "查看"
    if npc and (arenaRares[best.entityId] or best.entityId==11498) then action="在露天竞技场寻找并击败" end
    item.text=action.."「"..source.."」，拾取「"..item.name.."」后在背包中使用。"
    best.starterDrop=true
    best.offerTrigger,best.travelHint,best.label="物品触发",item.text,source
    return best
end

function D:Target(q, state, pickupMap)
    local status = A.State.Status(state, q.id)
    local active = state.quests[q.id]
    local observations=not active and state.questOffers
    local speaker=observations and observations[state.questNPC]
    local offer=speaker and speaker[q.id]
    if type(offer)=="table" and offer.nativeOffer then return offer.nativeOffer end
    if q.id==92100 and observations then
        local veteran=observations[255009] and observations[255009][q.id]
        if type(veteran)=="table" and veteran.nativeOffer then return veteran.nativeOffer end
    end
    local sources=contactSources(self,q.id,active and "finishedBy" or "startedBy") or {}
    local carriedOffer=not active and state.itemOffers and state.itemOffers[q.id]
    if carriedOffer then sources={[3]={carriedOffer}} end
    local area=contactArea(sources,q.id,state.faction,active)
    local contactMap=area and self.maps[area]
    -- A delivery may have a departure waypoint before the quest log reports ready.
    local carriedBarding=(q.id==7644 or q.id==97183) and ((state.bags or {})[18792] or 0)>0
    local direct=status=="active" and (carriedBarding or area and (q.id==92008 or q.id==84138 or q.id==94503 or q.id==95320 or
        q.id==94505 and ((state.bags or {})[7813] or 0)>0 or self:DeliveryOnly(q,state)))
    if status=="active" and not direct then
        local target=self:ObjectiveTarget(q,state)
        if not target or target.approximate then
            local step=self:DungeonObjectiveStep(q.id,state)
            -- The native pin describes the final log objective, not the current material.
            if step and step.index then return target end
        end
        if not target and #(active.objectives or {})==0 then target=self:TriggerTarget(q,state) end
        if target and (target.useItem or target.sourceKind=="interaction" or not target.approximate or target.sourceKind=="patrol") then return target end
        local waypoint=nativeWaypoint(q.id)
        if waypoint and waypointFitsTarget(self,q,state,waypoint,target) then return waypoint end
        if not target or target.areaOnly then target=scriptedLandmark(self,q.id,state) or target end
        if waypoint or target then return target end
        if self:DeliveryOnly(q,state) then
            return self:Target(q,{position=state.position,faction=state.faction,completed=state.completed,
                routeState=state.routeState or state,browseMap=state.browseMap,quests={[q.id]={ready=true}}})
        end
        if not self:UnmappedTargetArea(q,state) then return self:QuestAreaTarget(q,state) end
        return
    end
    if not active and letters[q.id] and not next(sources) then sources=q.startedBy or sources end
    local pickupItem
    if not active then
        for _,item in ipairs(sources[3] or {}) do
            local held=((state.bags or {})[item] or 0)>0
            if held or not pickupItem and not next(sources[1] or {}) and not next(sources[2] or {}) then
                local name=contactName(self,self.db.Item,item) or ("物品 #"..item)
                pickupItem={id=item,name=name,held=held,text=(held and "使用「" or "获得并使用「")..name.."」接取任务。"}
                if held then
                    local p=state.position
                    return p and {map=p.map,x=p.x,y=p.y,node=p.node,startItemId=item,label=name},nil,pickupItem
                end
            end
        end
    end
    local best, bestDistance, sourceCount, unavailable = nil, nil, 0, 0
    local pin=active and active.ready and active.mapPin
    if pin and (not pin.ready or area and pin.map~=contactMap) then pin=nil end
    -- Localized 81944 text can describe 79970. A live hand-in pin takes priority over either static source.
    if q.id==81944 and active and active.ready and not pin and C_QuestLog and C_QuestLog.ReadyForTurnIn and
        C_QuestLog.ReadyForTurnIn(q.id) then pin=nativeWaypoint(q.id) end
    local plant=plantSites[q.id]
    if plant then
        local map=self.maps[361]
        if active and active.ready and not pin and C_QuestLog and C_QuestLog.ReadyForTurnIn and C_QuestLog.ReadyForTurnIn(q.id) then
            pin=nativeWaypoint(q.id)
        end
        if not map then return end
        local point={map=map,x=plant[2]/100,y=plant[3]/100,label="植物位置",
            entityKind="object",entityId=plant[1],entityName=contactName(self,self.db.Object,plant[1])}
        if pin and pin.map==map then point.x,point.y,point.label=pin.x,pin.y,"客户端任务交付点" end
        return point
    end
    local bestPriority=0
    local function nearer(point,priority)
        if priority<bestPriority or area and point.map~=contactMap then return false end
        local distance=A.Navigation:Distance(state.position,point)
        if best and priority==bestPriority and not nearerSource(state,point,distance,best,bestDistance,pickupMap) then return false end
        best,bestDistance,bestPriority=point,distance,priority
        return true
    end
    if observations then
        for _,offers in pairs(observations) do
            local observed=offers[q.id]
            if type(observed)=="table" and observed.nativeOffer then nearer(observed.nativeOffer,2) end
        end
    end
    local offeredOnly=not active and ((q.questLevel==0 or conditionalOffers[q.id]) and state.locked~=q.id and
        not state.preparingQuest and not state.taskBatch or best and q.taskFacts and q.taskFacts.hidden)
    local filterFaction=not active or hasFriendlyRecipient(self.db.Npc,sources,state.faction)
    for kind = 1, 2 do
        local entity = kind == 1 and self.db.Npc or self.db.Object
        for _, id in ipairs(sources[kind] or {}) do
            sourceCount=sourceCount+1
            local offers=not active and kind==1 and state.questOffers and state.questOffers[id]
            local loot=not active and kind==2 and q.pickupLoot and q.pickupLoot[id]
            if collectedLoot(loot,state) or A.State.OfferMissing(offers,q.id) or not (offers and offers[q.id]) and
                (offeredOnly or filterFaction and kind==1 and oppositeGiver(entity,id,state.faction)) then
                unavailable=unavailable+1
            else
                local spawns=kind==1 and contactSpawns[id] or nil
                if kind==1 and id==16012 and q.id==9032 and not entity.Get(id,"spawns") then
                    spawns={[1637]={{34.95,38.29}}}
                end
                if kind==2 and id==665289 and q.id==86614 then
                    local known=(entity.Get(id,"spawns") or {})[38]
                    if known and #known==1 then spawns={[38]={{48.12,39.72}}} end
                end
                if kind==1 and id==271181 and q.id==98252 then spawns={[331]={{38.23,57.95},{40.79,57.64}}} end
                if kind==1 and id==5895 and area==40 then spawns=waterShrine end
                if kind==2 and id==459259 and area and not (entity.Get(id,"spawns") or {})[area] then
                    local rift=rifts[state.faction]
                    spawns={[area]={{rift.x,rift.y}}}
                end
                for _, point in ipairs(self:EntityPoints(entity,id,active~=nil,spawns)) do
                    -- Current giver, known location, then area fallback.
                    local priority=offer and kind==1 and id==state.questNPC and 3 or point.approximate and 1 or 2
                    -- A quest-wide marker may identify one of several eligible recipients.
                    if pin and not point.approximate and A.Navigation:Near(pin,point,30) then priority=4 end
                    if nearer(point,priority) then
                        best.label=best.travelHint and best.label or best.approximate and "区域参考点" or (kind==1 and "QuestieDB NPC 位置" or "QuestieDB 对象位置")
                        best.entityKind,best.entityId=kind==1 and "npc" or "object",id
                        best.entityName=contactName(self,entity,id)
                        best.pickupLoot=loot or nil
                    end
                end
            end
        end
    end
    local matchesRecipient=bestPriority==4
    if best and not best.approximate and best.entityKind=="npc" and best.sourceAreaId and not matchesRecipient then
        matchesRecipient=patrolTarget(best,self.db.Npc.Get(best.entityId,"waypoints"),state.position,self.maps,active and "turnin" or "accept",pin)
    end
    if q.id==81944 and pin and not matchesRecipient then
        return {map=pin.map,x=pin.x,y=pin.y,label="任务交付点"}
    end
    if pin and (matchesRecipient or not best or best.areaOnly) and waypointFitsTarget(self,q,state,pin,best,true) then
        local point={map=pin.map,x=pin.x,y=pin.y,label="任务交付点"}
        -- A nearby quest POI confirms the recipient. Keep the surveyed 3D spawn
        -- instead of transplanting its height to the POI's slightly different XY.
        if bestPriority==4 and best.z then return contactHint(best,true,true,q.id) end
        local recipient=matchesRecipient and best or self:Recipient(q)
        if recipient then point.entityKind,point.entityId,point.entityName=recipient.entityKind,recipient.entityId,recipient.entityName end
        return contactHint(point,false,true,q.id)
    end
    if best and not best.approximate then return contactHint(best,best.sourceAreaId~=nil,active,q.id) end
    -- Forecast turn-ins use a virtual ready state; only a genuinely ready quest has a native recipient waypoint.
    if active and active.ready and C_QuestLog and C_QuestLog.ReadyForTurnIn and C_QuestLog.ReadyForTurnIn(q.id) then
        local point=nativeWaypoint(q.id)
        if point and (not area or point.map==contactMap) and waypointFitsTarget(self,q,state,point,best,true) then return point end
    end
    if best then return best end
    if (sourceCount>0 or offeredOnly) and unavailable==sourceCount then return nil,true end
    -- The journal category and a starter item's drop area are not the quest giver's position.
    if not active then
        local letter=letters[q.id]
        if letter and pickupItem and pickupItem.id==letter.item then
            pickupItem.text=letter.text
            local point=self:EntityPoints(self.db.Npc,letter.source,false)[1]
            if point then
                point.travelHint,point.approximate=letter.text,true
                point.siteName=q.id==81766 and "塞拉摩旅店" or "艾奥纳斯的秘密避难所"
                return point,nil,pickupItem
            end
        end
        -- The fishing invitation is a reward from the soldier's cache.
        if pickupItem and pickupItem.id==274800 and (state.locked==q.id or state.preparingQuest) and
            not (state.completed and state.completed[96558]) then
            local point=self:EntityPoints(self.db.Object,613848,false)[1]
            if point then
                point.entityKind,point.entityId,point.travelHint="object",613848,pickupItem.text
                point.siteName="战斗储物箱"
                return point,nil,pickupItem
            end
        end
        -- The Hall of Thanes prerequisite starts with a field drop, not a quest giver.
        if pickupItem and pickupItem.id==274268 then
            for _,npc in ipairs(self.db.Item.Get(pickupItem.id,"npcDrops") or {}) do
                for _,p in ipairs(self:EntityPoints(self.db.Npc,npc,false,nil,1)) do
                    if p.map==1426 then
                        pickupItem.text="到丹莫罗铁环营地击败黑铁间谍，拾取「黑铁地图」后在背包中使用。"
                        p.travelHint,p.approximate,p.siteName=pickupItem.text,true,"铁环营地"
                        return p,nil,pickupItem
                    end
                end
            end
        end
        if pickupItem and #sources[3]==1 and A.Dungeon and A.Dungeon.StarterDrop then
            local cue,point,area=A.Dungeon.StarterDrop(pickupItem.id,state,self.db)
            if cue then
                pickupItem.cue,pickupItem.text,pickupItem.areaId=cue,cue.text,area
                return point,nil,pickupItem
            end
        end
        if pickupItem then starterHint(self,q,state,pickupItem) end
        if pickupItem and (state.locked==q.id or pickupMap or state.preparingQuest) then
            for _,id in ipairs(sources[3]) do
                local item=id==pickupItem.id and pickupItem or {id=id,name=contactName(self,self.db.Item,id) or ("物品 #"..id)}
                local point=starterSource(self,state,item,pickupMap)
                if point then return point,nil,item end
            end
        end
        return nil,nil,pickupItem
    end
    if area then
        if contactMap and contactMap>0 then
            return {map=contactMap,x=.5,y=.5,areaOnly=true,approximate=true,sourceAreaId=area,label="区域参考点"}
        end
        return
    end
    if self:UnmappedTargetArea(q,state) then return end
    local point=self:QuestAreaTarget(q,state)
    if point then
        if active and q.id==93163 then point.travelHint="把湮灭者之心带到灼热峡谷的瑟银哨塔。到达后查看当地 NPC 的交付问号。" end
        local contact=soleContact(self,sources)
        if contact then
            point.entityKind,point.entityId,point.entityName=contact.entityKind,contact.entityId,contact.entityName
        end
    end
    return point
end

function D:QuestContact(id,group,state)
    if not self.db then return end
    local point=soleContact(self,contactSources(self,id,group))
    if point and point.entityKind=="npc" and group=="startedBy" and state and not state.quests[id] and
        state.questOffers and A.State.OfferMissing(state.questOffers[point.entityId],id) then return end
    return point
end

-- A recipient's identity remains useful for batching even without a usable map.
function D:Recipient(q,point)
    if point and point.entityKind and point.entityId then
        return {entityKind=point.entityKind,entityId=point.entityId,entityName=point.entityName}
    end
    return soleContact(self,contactSources(self,q.id,"finishedBy"))
end

local function requirementName(kind,id)
    if kind==4 and C_Reputation and C_Reputation.GetFactionDataByID then
        local faction=C_Reputation.GetFactionDataByID(id)
        return faction and faction.name
    elseif kind==6 and C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
end

function D:CacheQuest(q,state)
    local cache=A.TaskFacts and A.TaskFacts.cacheXP
    if not cache or (state.clientVersion or A.clientVersion)~=cache.version or
        (state.interface or A.interface)~=cache.interface then return end
    local facts=cache.quests[q.id]
    -- Week six postdates the shipped quest cache. It grants PvP currency.
    if not facts and q.id==96917 then
        return {level=60,requiredLevel=60,complex=true,objectives={},xp={}}
    end
    -- The audited Forever directory supplies both level fields by quest ID.
    if facts and (facts.requiredLevel~=nil or facts.hidden=="retired" or facts.level==q.questLevel or q.questLevel==-1) and
        (not facts.sourceItemId or facts.sourceItemId==(q.sourceItemId or 0)) then return facts end
end

-- Aeonas has no world spawn in the Cathedral wing of Scarlet Monastery.
D.cathedralSteps={[79946]={objective=796,turnin=796},[79963]={accept=796,objective=796,turnin=796},[79970]={accept=796}}
local function dungeonAreas(q,state)
    if q.id==96917 then return {objective=16606} end
    if D.cathedralSteps[q.id] then return D.cathedralSteps[q.id] end
    local catalog=A.DungeonCatalog
    return catalog and (state.clientVersion or A.clientVersion)==catalog.version and
        catalog.objectiveAreas and catalog.objectiveAreas[q.id]
end

-- Some scripted quests have a final trigger or server criteria beyond the visible counters.
function D:HasUnlistedObjectives(id,state,count)
    local q=self:GetQuest(id,state)
    local facts=q and q.taskFacts
    return id==84213 or self.db.Quest.Get(id,"triggerEnd")~=nil or
        facts and (facts.complex or #(facts.objectives or {})>count)
end

function D:DeliveryOnly(q,state)
    local active=state.quests[q.id]
    if q.id==84213 or active and #(active.objectives or {})>0 or math.floor((q.specialFlags or 0)/2)%2==1 or
        next((self:ObjectiveEntries(q,state))) or self.db.Quest.Get(q.id,"triggerEnd") or
        next(q.requiredSourceItems or {}) then return false end
    local cache=self:CacheQuest(q,state)
    if cache and next(cache.itemUses or {}) then return false end
    -- Unindexed travel hints do not add completion requirements to a cache-confirmed delivery.
    for _,extra in pairs(self.db.Quest.Get(q.id,"extraObjectives") or {}) do
        if not cache or extra[4]~=0 then return false end
    end
    local facts=cache or q.taskFacts
    local recipients=contactSources(self,q.id,"finishedBy") or {}
    local areas=dungeonAreas(q,state)
    return facts~=nil and (facts.level==q.questLevel or q.questLevel==-1 and cache~=nil) and facts.complex==false and
        facts.objectives~=nil and #facts.objectives==0 and (#(recipients[1] or {})+#(recipients[2] or {})>0 or
        areas~=nil and areas.turnin~=nil)
end

function D:ItemUseRules(q,state)
    local facts=self:CacheQuest(q,state)
    local rules={}
    for id,use in pairs(facts and facts.itemUses or {}) do
        local names,seen={},{}
        for _,target in ipairs(use.targets or {}) do
            local entity=target.kind=="npc" and self.db.Npc or self.db.Object
            local name=entity.Get(target.id,"name")
            if type(name)=="string" and name~="" and not seen[name] then names[#names+1]=name;seen[name]=true end
        end
        rules[id]={kind="use",target=#names>0 and ("使用目标："..table.concat(names,"、")) or nil}
    end
    return rules
end

function D:ObjectiveEntries(q,state)
    local entries=self.db.Quest.Get(q.id,"objectives") or {}
    if next(entries) then return entries end
    local facts=self:CacheQuest(q,state)
    if not facts then return entries end
    local result={}
    for _,o in ipairs(facts.objectives or {}) do
        local kind=({npc=1,object=2,item=3})[o.kind]
        if kind then
            result[kind]=result[kind] or {}
            result[kind][#result[kind]+1]={o.id,count=o.count}
        end
    end
    return result,facts.complex
end

function D:ObjectiveIdentities(q,state)
    local active=state.quests[q.id]
    if not active then return {} end
    local objectives,complex=self:ObjectiveEntries(q,state)
    local entries={}
    for kind=1,3 do
        for _,row in ipairs(objectives[kind] or {}) do entries[#entries+1]={kind=kind,id=row[1]} end
    end
    local reputation=objectives[4]
    if reputation and type(reputation[1])=="number" and type(reputation[2])=="number" then
        entries[#entries+1]={kind=4,id=reputation[1]}
    end
    for _,row in ipairs(objectives[5] or {}) do entries[#entries+1]={kind=5,id=row[2],npcIds=row[1],text=row[3]} end
    for _,row in ipairs(objectives[6] or {}) do entries[#entries+1]={kind=6,id=row[1],text=row[2]} end
    local only=not complex and #entries==1 and #(active.objectives or {})==1 and
        not self.db.Quest.Get(q.id,"triggerEnd")
    local identities={}
    for index,objective in ipairs(active.objectives or {}) do
        local found,count=nil,0
        for _,entry in ipairs(entries) do
            local kind=({"npc","object","item","reputation","killcredit","spell"})[entry.kind]
            local entity=(entry.kind==1 or entry.kind==5) and self.db.Npc or (entry.kind==2 and self.db.Object or self.db.Item)
            local name
            if entry.kind==4 or entry.kind==6 then name=requirementName(entry.kind,entry.id)
            else name=entity.Get(entry.id,"name") end
            local nativeKind=({monster="npc",object="object",item="item",reputation="reputation",spell="spell"})[objective.type]
            local typed=objective.type~="event" and (not nativeKind or nativeKind==kind)
            local matched=objective.targetId and objective.targetId==entry.id and objective.targetKind==kind or
                not objective.targetId and (only or type(name)=="string" and name~="" and type(objective.text)=="string" and objective.text:find(name,1,true))
            if entry.kind==4 or entry.kind==6 then
                typed=not objective.type or objective.type==kind or objective.type=="event" and
                    (only or entry.kind==6 and not self.db.Quest.Get(q.id,"triggerEnd"))
                if not objective.targetId and type(objective.text)=="string" and type(entry.text)=="string" and entry.text~="" and
                    objective.text:find(entry.text,1,true) then matched=true end
            elseif entry.kind==5 then
                typed=not objective.type or objective.type=="monster" or objective.type=="killcredit" or objective.type=="event" and only
                local ids={entry.id};for _,id in ipairs(entry.npcIds or {}) do ids[#ids+1]=id end
                for _,id in ipairs(ids) do
                    local alias=self.db.Npc.Get(id,"name")
                    if objective.targetId then
                        if objective.targetId==id and (objective.targetKind=="npc" or objective.targetKind=="killcredit") then matched=true end
                    elseif type(objective.text)=="string" and type(alias)=="string" and alias~="" and objective.text:find(alias,1,true) then matched=true end
                end
                if not objective.targetId and type(objective.text)=="string" and type(entry.text)=="string" and entry.text~="" and
                    objective.text:find(entry.text,1,true) then matched=true end
            end
            if not objective.finished and typed and matched then
                found,count={kind=kind,id=entry.id,npcIds=entry.npcIds,objectiveType=objective.type},count+1
            end
        end
        if count==1 then identities[index]=found end
    end
    return identities
end

-- Resolve only the selected, unfinished objectives. Spawn and kill locations have no travel order.
function D:QuestPatrolSegments(id,state,map,focus,out)
    local seen={}
    local function add(npc)
        if not npc or seen[npc] then return end
        seen[npc]=true
        local before=#out
        for area,paths in pairs(npcPatrols(self,npc) or {}) do
            if self.maps[area]==map then
                for _,path in ipairs(paths) do
                    local prev
                    for _,p in ipairs(path) do
                        if usableSpawn(p) then
                            if prev and (prev[1]~=p[1] or prev[2]~=p[2]) then
                                out[#out+1]={prev[1]/100,prev[2]/100,p[1]/100,p[2]/100}
                            end
                            prev=p
                        else prev=nil end
                    end
                end
            end
        end
        -- Some named outdoor mobs have an ordered route only in the danger map.
        if #out==before and self.dangerIDs and self.db.Npc.GetRaw then
            local name=self.db.Npc.GetRaw(npc,"name")
            local zones=A.DangerData and A.DangerData[state.faction]
            if self.dangerIDs[name]==npc then
                for _,row in ipairs(zones and zones[map] or {}) do
                    if row.name==name then
                        for _,path in ipairs(row.paths) do
                            for i=3,#path,2 do out[#out+1]={path[i-2],path[i-1],path[i],path[i+1]} end
                        end
                    end
                end
            end
        end
    end
    local point=focus and focus.position
    if point and (point.sourceKind=="vendor" or point.entityKind=="object") then return end
    if point and point.entityKind=="npc" and point.entityId then
        add(point.entityId)
        return
    end
    local quest=self:GetQuest(id,state) or {id=id}
    for index,goal in pairs(self:ObjectiveIdentities(quest,state)) do
        if not focus or not focus.objectiveIndex or focus.objectiveIndex==index then
            if goal.kind=="npc" then add(goal.id)
            elseif goal.kind=="killcredit" then
                for _,npc in ipairs(goal.npcIds or {}) do add(npc) end
            elseif goal.kind=="item" then
                local drops=self.db.Item.Get(goal.id,"npcDrops")
                if drops and #drops==1 then add(drops[1]) end
            end
        end
    end
end

function D:ObjectiveExtras(q,state)
    local active=state.quests[q.id]
    local extras=self.db.Quest.Get(q.id,"extraObjectives") or {}
    local byIndex,counts={},{}
    for _,extra in ipairs(extras) do
        local index=extra[4]
        if index==0 and #extras==1 and #(active.objectives or {})==1 and not state.referenceIndexUnknown then index=1 end
        if type(index)=="number" and index>0 and index%1==0 and not state.referenceIndexUnknown then
            counts[index]=(counts[index] or 0)+1;byIndex[index]=extra
        end
    end
    return byIndex,counts
end

function D:ObservedObjectiveTarget(q,state,identity,objective)
    if not identity or not objective.numRequired then return end
    local facts=self:CacheQuest(q,state)
    local best,bestDistance
    for _,entry in ipairs(facts and facts.objectives or {}) do
        if entry.kind==identity.kind and entry.id==identity.id and entry.count==objective.numRequired then
            for _,p in ipairs(entry.locations or {}) do
                if C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(p.map) then
                    local distance=A.Navigation:Distance(state.position,p)
                    if nearerSource(state,p,distance,best,bestDistance) then
                        best,bestDistance=p,distance
                    end
                end
            end
        end
    end
    -- These are positions of players receiving progress, not exact target spawns.
    if best then return {map=best.map,x=best.x,y=best.y,approximate=true,sourceKind="observation",label="任务目标附近"} end
end

-- Native event text can locate a related NPC without inventing a completion objective.
function D:EventNPC(q,objective)
    if objective.type~="event" or objective.finished or objective.targetId or type(objective.text)~="string" then return end
    local found
    for _,field in ipairs({"finishedBy","startedBy"}) do
        for _,id in ipairs((self.db.Quest.Get(q.id,field) or {})[1] or {}) do
            local name=self.db.Npc.Get(id,"name")
            if type(name)=="string" and name~="" and objective.text:find(name,1,true) then
                if found and found~=id then return end
                found=id
            end
        end
    end
    return found
end

-- Ordinary centaur in the opposing clan's village. The quest extras also list a friendly bodyguard.
local centaurHunts={
    [92]={camp="玛格拉姆村",hint="击败玛格拉姆半人马，提升吉尔吉斯声望。",npcs={4638,4639,4640,4641,4642,4643,4644,4645}},
    [93]={camp="吉尔吉斯村",hint="击败吉尔吉斯半人马，提升玛格拉姆声望。",npcs={4646,4647,4648,4649,4651,4652,4653}},
}

-- A few Forever exports reduce an entire hunting ground to one spawn or put
-- the sole source on the parent map. These are sampled areas, not fixed NPCs.
-- Keep patrols and richer provider data. See docs/QUEST_SITES.md for evidence.
local fieldHunts={
    [249491]={area=616,{69.18,23.16},{75.47,27.57},{82.47,41.13},{80.11,44.92},{78.56,37.79},
        hint="在海加尔山东北侧山脊一带寻找高山攀风者，收集羽毛。"},
    [243509]={area=616,{44.15,83.24},{44.66,74.99},{48.48,80.21},
        hint="在海加尔山西南侧的软泥池一带击败毒性软泥怪，收集软泥。"},
    [249053]={area=616,missingFrom=618,{36.56,70.98},{33.16,69.29},{19.89,67.98},{19.50,63.11},{26.61,76.94},{24.29,68.58}},
    [249230]={area=616,{62.01,27.07},{58.08,36.73},{59.17,29.90},{50.83,34.17},{53.26,41.03},{59.67,43.97}},
    [249229]={area=616,{59.75,24.94},{46.20,33.00},{50.09,31.83},{56.75,42.19},{64.01,38.07}},
    [264570]={area=616,{72.33,42.75},{76.79,32.46},{68.74,23.57},{75.06,27.09},{73.11,38.93}},
    [249551]={area=616,{72.87,42.57},{76.58,32.36},{75.00,39.59},{68.01,23.29}},
    [252116]={area=616,{35.72,67.78},{38.21,68.86},{32.65,83.20}},
    [249247]={area=616,{25.77,51.13},{23.36,49.14},{20.62,56.90}},
    [251245]={area=16593,{43.37,37.87},{39.27,44.40},{43.23,40.85},{42.97,49.49}},
    [251284]={area=16593,{36.25,52.28},{35.86,55.08}},
    [251291]={area=16593,{37.84,51.81},{38.24,55.36},{40.10,57.93}},
    [251676]={area=16593,{57.78,32.11},{58.87,34.54},{57.25,29.54}},
    [251707]={area=16593,{49.55,79.30},{50.17,83.64},{50.47,75.53},{53.77,72.98}},
    [251727]={area=16593,{63.89,75.82},{61.84,74.00}},
    [252664]={area=16593,{63.24,38.00},{65.18,37.68},{61.15,39.26},{64.00,35.81}},
    [252665]={area=16593,{63.97,37.03},{62.36,39.29}},
    [252802]={area=16593,{46.61,79.26},{48.88,83.46}},
    [252820]={area=16593,{44.90,75.45},{45.41,77.96},{47.98,75.01},{51.00,74.55}},
    [253195]={area=16593,{65.84,64.55},{62.43,60.63}},
    [253511]={area=16593,{65.24,65.15}},
    [254588]={area=16593,{53.71,78.13},{51.43,70.08},{51.26,50.40},{56.34,49.03}},
    [254596]={area=16593,{65.41,65.79},{66.77,68.29}},
    [254626]={area=16593,{55.84,59.91}},
    [256092]={area=16593,{61.43,38.07},{60.05,36.51},{57.30,38.50},{63.06,39.03}},
    [270201]={area=16593,{65.06,66.74},{66.94,67.80},{63.95,68.89},{65.51,70.21}},
    [2967]={area=215,quest=99080,limit=6,{59.57,61.17}},
    [2968]={area=215,quest=99080,limit=6,{59.69,60.94}},
    [270094]={area=400,{54.72,45.02},{57.03,56.21},{54.12,53.47}},
    [11559]={area=16651,quest=93037,missingFrom=405,{33.01,69.47},{35.63,62.99},{37.39,72.59}},
    [2937]={area=15,{64.23,12.24}},
    [8977]={area=46,quest=3822,{80.18,42.16}},
    [1559]={area=33,quest=630,{40.16,82.57}},
    [268624]={area=17,quest=95774,{49.87,50.55},{48.18,53.10},{51.72,50.86},{48.67,49.81},{49.88,53.72},{51.24,52.60}},
    [4016]={area=406,quest=1058,limit=2,{36.64,18.82},{39.77,13.76}},
    [5622]={area=8,quest=1373,{65.55,20.23}},
}

local function fieldHuntPoints(data,entity,id,q,raw)
    local hunt=fieldHunts[id]
    if not hunt or hunt.quest and hunt.quest~=q.id or id==249053 and not itemAreas[q.id] then return end
    raw=raw or entity.Get(id,"spawns") or {}
    local known=raw[hunt.area]
    if known then
        if #known>(hunt.limit or 1) then return end
    elseif not (hunt.missingFrom and raw[hunt.missingFrom]) then return end
    if next(entity.Get(id,"waypoints") or {}) then return end
    local points=data:SpawnPoints({[hunt.area]=hunt},false)
    if #points==0 then return end
    for _,p in ipairs(points) do
        p.spawnArea,p.label,p.travelHint=true,"目标活动区域",hunt.hint
    end
    return points
end

-- Recorded hunting sites in Riverglades. The nearest coastal sighting can be outside the quest area.
local rivergladesHunts={
    [257001]={x=.77,y=.73,siteName="鱼人小岛",label="老腐块出没区域",hint="在河林东南的鱼人小岛及周围水域寻找老腐块。"},
    [257901]={x=.8633,y=.3860,siteName="爆破引线港北侧海盗营地"}, -- Eastsea Buccaneer
    [257910]={x=.8695,y=.3914,siteName="爆破引线港北侧海盗营地"}, -- Eastsea Musketeer
    [257915]={questId=95122,x=.7924,y=.3214,siteName="爆破引线港北侧海盗营地"}, -- Eastsea Raider
    [257916]={questId=95122,x=.7985,y=.3232,siteName="爆破引线港北侧海盗营地"}, -- Eastsea Bombardier
    [257861]={questId=95124,x=.9062,y=.2919,siteName="东侧海盗船",label="拉莫拉所在的上层甲板",
        hint="登上东侧海盗船，在上层甲板寻找拉莫拉。"},
}

-- The log tracks the combined amulet, but each gem is carried separately.
local khans={
    {gem=17761,npc=12240,spirit=13742,area=405,label="第一可汗（本外中路）"},
    {gem=17762,npc=12239,spirit=13741,area=405,label="第二可汗（紫门外）"},
    {gem=17763,npc=12241,spirit=13740,area=405,label="第三可汗（橙门外）"},
    {gem=17764,npc=12242,spirit=13739,area=2100,label="第四可汗（紫门内）"},
    {gem=17765,npc=12243,spirit=13738,area=2100,label="第五可汗（橙门内）"},
}
local prophet={npc=13718,area=405}
local orangePool={object=178907,area=405}
local vine={object=178908,area=405}
local scion={npc=13696,object=178908,area=2100}

function D.DungeonStepItem(id,quests)
    return quests and ((quests[7067] and (id==17757 or id==17758 or id>=17761 and id<=17765))
        or ((quests[7029] or quests[7041]) and id==17696) or (quests[7044] and (id==17702 or id==17703)))
end

function D:DungeonObjectiveStep(id,state)
    if id~=7067 and id~=7029 and id~=7041 and id~=7647 and id~=97185 then return end
    local active=state.quests and state.quests[id]
    if not active or active.ready then return end
    local bags=state.bags or {}
    if id==7647 or id==97185 then
        local soul=id==7647 and 18799 or 276783
        for index,objective in ipairs(active.objectives or {}) do
            if objective.targetId==soul and not objective.finished then
                return {index=index,area=2057,sources={{npc=14568}},
                    text="清理通灵学院尸骨储藏所，在房间中央使用预言水晶球。击败达克雷尔，拾取失落的灵魂，对战马使用。"}
            end
        end
        return
    end
    local inside=state.inInstance==true and state.instanceId==349
    if id==7067 then
        local index
        for i,o in ipairs(active.objectives or {}) do
            if o.targetId==17758 or o.type=="item" or #active.objectives==1 then
                if o.finished then return end
                index=i;break
            end
        end
        if (bags[17758] or 0)>0 then
            return {index=index,inventory=true,text="联合坠饰已合成，回凄凉之地南部找半人马贱民交付。"}
        end
        if (bags[17757] or 0)==0 then
            return {index=index,sources={prophet},area=405,text="先在副本门外的洞穴击败无名预言者，拾取灵魂坠饰。"}
        end
        local missing,localSources,others={},{},{}
        for _,k in ipairs(khans) do
            if (bags[k.gem] or 0)==0 then
                missing[#missing+1]=k.label
                local list=(inside==(k.area==2100)) and localSources or others
                list[#list+1]=k
            end
        end
        if #missing==0 then
            return {index=index,inventory=true,text="五颗宝石已齐，在背包中使用宝石，与灵魂坠饰合成联合坠饰。"}
        end
        local sources=#localSources>0 and localSources or others
        local nextSource=sources[1]
        if nextSource.gem~=17761 then
            local preferred=nextSource.area==405 and 17763 or state.maraudonWing=="purple" and 17764 or 17765
            for _,k in ipairs(sources) do
                if k.gem==preferred then nextSource=k;break end
            end
        end
        return {index=index,sources=sources,nextSource=nextSource,area=nextSource.area,
            text="对可汗之魂使用灵魂坠饰，击败后拾取宝石。还缺"..table.concat(missing,"、").."。"}
    end
    local plants,plantIndex,water,waterIndex
    for i,o in ipairs(active.objectives or {}) do
        if o.targetId==13696 or o.numRequired==8 or o.type=="monster" then plants,plantIndex=o,i
        elseif o.targetId==17696 or o.type=="item" then water,waterIndex=o,i end
    end
    if (bags[17696] or 0)==0 and not (water and water.finished) then
        return {index=waterIndex,sources={orangePool},area=405,text="先在橙色入口的传送门外，到橙色水晶池使用天蓝水瓶装水。"}
    end
    if plants and (plants.finished or (plants.numFulfilled or 0)>=8) then return end
    local count=plants and plants.numFulfilled
    local progress=type(count)=="number" and ("还差 "..(8-count).." 株。") or "共需治疗 8 株。"
    local source=inside and scion or vine
    return {index=plantIndex,sources={source},area=source.area,
        text="在橙色一侧对维利斯塔姆藤蔓使用装满水的天蓝水瓶，再击杀出现的诺克赛恩幼体。"..progress}
end

local function dungeonStepPoints(data,step,state)
    local best,bestDistance
    if step.inventory and state.position and state.position.map and state.position.x and state.position.y then
        local p=state.position
        best={map=p.map,x=p.x,y=p.y,label="当前任务物品"}
    end
    for _,source in ipairs(step.nextSource and {step.nextSource} or step.sources or {}) do
        local kind=source.npc and "npc" or "object"
        local entity=source.npc and data.db.Npc or data.db.Object
        local id=source.npc or source.object
        for _,p in ipairs(data:EntityPoints(entity,id,true)) do
            if p.sourceAreaId==step.area then
                local distance=A.Navigation:Distance(state.position,p)
                if not best or not p.approximate and best.approximate or
                    p.approximate==best.approximate and distance and (not bestDistance or distance<bestDistance) then
                    p.entityKind,p.entityId=kind,id
                    p.entityName=source==vine and "维利斯塔姆藤蔓" or entity.Get(id,"name")
                    best,bestDistance=p,distance
                end
            end
        end
    end
    if not best then return {} end
    best.objectiveIndex,best.travelHint=step.index,step.text
    return {best}
end

-- Only a resolved object drop identifies a loot source. Extra POIs may just
-- mark a nearby landmark, and instance routes have their own interactions.
function D:ObjectLootHint(point)
    -- Ordinary materials can be random chest loot. The sea lion pendant's
    -- object is a combination site, not a container holding the pendant.
    if self.db.Item.Get(point.targetId,"class")~=12 or point.targetId==15885 then return end
    local source=point.entityName
    local item=contactName(self,self.db.Item,point.targetId)
    if not chineseTitle(source) or not chineseTitle(item) then return end
    if point.entityId==149036 and point.targetId==10556 then
        return ("棘齿城车间 · %.1f，%.1f\n打开「%s」取出%s。"):format(point.x*100,point.y*100,source,item)
    end
    if source==item then return "拾取「"..item.."」。" end
    return "从「"..source.."」拾取"..item.."。"
end

-- Scripted credit IDs often have no spawn, or belong to an actor somewhere else.
-- Key by quest and target, never by display order. See docs/QUEST_SITES.md.
D.itemUseObjects={[2482]={["损坏的战争机械"]=93747,["Ruined War Machinery"]=93747}}
local sites={
    [95108]={action="进入死木巢穴，在洞内找%s并摧毁。标记为洞穴附近。",
        [260373]={"第一口锅","First Cauldron",.2613,.5985,"第一个大锅"},
        [260374]={"第二口锅","Second Cauldron",.2613,.5985,"第二个大锅"}},
    [96873]={single="item",map=1411,area=14,action="在回音群岛击败巨魔，分解其掉落的被诅咒的坠饰，获得发光的残渣。",
        [247884]={"回音群岛","Luminous Residue",.673,.832}},
    [93747]={item=269944,radius=300,action="在%s残骸旁使用「一袋附魔种子」。",suffix="残骸",
        [262036]={"弩车","Ballista",.663,.790},
        [266887]={"投石车","Catapult",.628,.828},
        [266886]={"飞行器","Flying Machine",.662,.833}},
    [92328]={action="拉动工坊的拉杆升起投刃车，转动两侧齿轮，分别连接同侧后方的电池。",
        [251340]={"电池","Battery",.6064,.6115,"电缆"},
        [267917]={"齿轮","gears",.6067,.6141}},
    [93127]={suffix="哨兵石",action="激活%s哨兵石。",
        [651979]={"北","Northern",.8304,.2667},
        [651987]={"西","Western",.6842,.2721},
        [651986]={"南","Southern",.8468,.3659}},
    [93547]={item=259268,action="在%s旁找到灰烬土堆，种下荆棘种子。",
        [613773]={"旅店","inn",.713,.488,"客栈"},
        [659199]={"储藏塔","storage tower",.693,.455,"储","仓"},
        [659200]={"树丛","group of trees",.701,.486,"树"}},
    [95316]={suffix="工作台",item=273323,action="在%s工作台旁使用任务松果。",
        [263806]={"容器","Vessel",.496,.697,"器皿"},
        [263808]={"疾病","Disease",.464,.677,"瘟疫"},
        [263807]={"炼金","Alchemy",.444,.685},
        [264352]={"软泥","Slime",.428,.720,"粘液","黏液"}},
    [96959]={suffix="篝火",action="点燃%s篝火。",
        [656668]={"南部","South Bonfire",.490,.360,"南边","南方"},
        [656669]={"东南","Southeast",.548,.400}},
    [94843]={single="object",map=2548,area=16591,action="到伐木场西北的小坡，在树桩和蜘蛛旁点击松软的土堆，种下 5 棵树苗。",
        [621767]={"伐木场西北坡","Sapling planted",.38,.62,"树苗"}},
    [95615]={single="object",map=2548,area=16591,action="到礼拜堂外的墓地，点击墓前熄灭的蜡烛，替换 3 支。",
        [642517]={"礼拜堂墓地","Candles replaced",.619,.837,"蜡烛"}},
    [86667]={single="item",map=1432,area=38,item=279380,action="在洛克莫丹南门附近的积雪上使用陶罐，无需穿过大门。",
        [279379]={"南门积雪","Jar of Snow",.199,.632}},
    [96084]={single="item",map=2548,area=16591,item=281229,action="在淡水喷口旁使用空瓶取水。",
        [281228]={"淡水喷口","Filled Freshwater Phial",.620,.562}},
    [95951]={single="item",map=2548,area=16591,action="在特纳伐木场的树桩旁收集木柴堆，再使用木捆制作长矛。",
        [271630]={"特纳伐木场","Makeshift Stickin' Spear",.3983,.6314}},
    [94505]={map=1436,area=40,action="接任务时获得水灵碎片，带去洛克莫丹北岸交付。",
        [7813]={"水灵碎片","Shard of Water",.4559,.5991}},
    [94502]={map=1436,area=40,action="在西部荒野月溪镇东北的池塘边喝下水之灵契，击败堕落的水之魂，拾取护腕。",
        [7812]={"被遗忘的神龛","Corrupt Manifestation's Bracers",.4559,.5991,"护腕"}},
}

local function objectiveSite(questId,o)
    local credit=creditSites[questId]
    -- Some versions replace the invisible credit with the actual NPC/object.
    if credit and (o.targetId==credit[1] or credit.entityId and o.targetId==credit.entityId or
        not o.targetId and (o.type=="monster" or o.type=="event" or o.type=="object" and credit.entityKind=="object")) then
        return creditSite(questId)
    end
    local group=sites[questId]
    if not group or group.single=="object" and o.type=="item" then return end
    local id=o.targetId
    if not id then
        local text=o.text or ""
        for key,row in pairs(group) do
            if type(key)=="number" then
                local match=group.single and o.type==group.single or text:find(row[1],1,true) or text:find(row[2],1,true)
                for i=5,#row do match=match or text:find(row[i],1,true) end
                if match and not (key==656668 and text:find("东南",1,true)) then
                    if id then return end
                    id=key
                end
            end
        end
    end
    local site=type(id)=="number" and group[id]
    if not site then return end
    return {map=group.map or 2482,x=site[3],y=site[4],sourceAreaId=group.area or 616,approximate=true,
        sourceKind=group.item and "itemUse" or "interaction",useItem=group.item,groupRadius=group.radius,
        siteName=site[1]..(group.suffix or ""),label=questId==93747 and "播种地点附近" or "任务地点附近",
        travelHint=string.format(group.action,site[1])}
end

function D:InteractionSite(questId,o,state)
    if questId==84213 and state and (o.type=="event" or not o.type) then
        return self:TriggerTarget({id=questId},state)
    end
    return objectiveSite(questId,o)
end

-- The log counts approved specimens. Only the untested samples have drops.
local tanarisSamples={[9440]=9437,[9441]=9439,[9438]=9442}

-- Quest materials with a verified create-item spell and profession (see docs/QUEST_SITES.md).
-- A crafting option is not a spawn, and does not imply the character knows the recipe.
local craftByItem={[3577]="熔炼或炼金术",[6037]="熔炼或炼金术",[18258]="制皮或裁缝"}
local function craft(profession,ids)
    for _,id in ipairs(ids) do craftByItem[id]=profession end
end
craft("锻造",{2845,2851,2857,2865,2868,3240,3241,3470,3482,3483,3484,3485,3486,3491,
    3835,3836,3837,3842,3848,3851,3853,3855,5540,5541,6040,6041,6214,7922,
    7926,7927,7928,7929,7930,7931,7933,7935,7936,7937,7941,7942,7943,7945,
    7947,7956,7957,7958,7963,7964,7966,7969,9060,9366,11128,11144,12404,12416,
    12417,12422,12643,12644,12775,12792,15869,15872,20549,217281})
craft("制皮",{2309,2310,2314,2317,2318,2319,3719,4231,4234,4239,4252,4254,4265,4304,
    5739,5958,5965,7284,7349,7358,7371,7378,7391,8170,8173,8174,8175,8176,
    8185,8187,8189,8191,8192,8193,8197,8198,8200,8201,8203,8204,8210,8211,
    8214,8217,8218,15053,15071,15075,15080,15084,15086,15087,15088,15092,15094,15095,
    15407,15564,18662})
craft("炼金术",{2454,2455,2458,3383,3385,3387,3388,3390,3391,3823,3824,3825,3827,3829,
    4623,5633,5634,5996,5997,6048,6049,6050,6052,7068,7078,7080,8949,8951,
    8956,9061,9088,9144,9224,9233,9264,10592,12190,12360,13423,13444,13457,13459,
    13461,13506,13512,13513,18253,246948})
craft("熔炼",{2840,2841,2842,3575,3576,3860,11371,12359,17771})
craft("裁缝",{2997,4245,4313,4317,4321,4329,5766,5770,6263,6264,7048,7061,7063,9998,
    10004,10008,10009,10023,10025,10036,10042,10048,10050,10052,13858,13864,14046,14048,
    14104,14108,14130,14141,14342,21340,22246,22251})
craft("工程学",{4358,4363,4369,4371,4373,4375,4380,4381,4383,4384,4389,4392,4393,4394,
    4395,4396,4405,4407,4852,5507,6712,7506,8069,9313,10498,10500,10501,10504,
    10507,10514,10548,10559,10560,10561,10562,10646,10725,11590,15992,15993,15994,15996,
    15997,16000,16005,16006,16023,18232,18587,18631,18645,21277,21557,21558,21559,21571,
    21574,21576})
craft("急救",{929,1251,3530,6450,6451,8544,8545,13446,14529,14530,19440})
craft("烹饪",{4457,5095,6887,12209,12210,13935,17197,20452,250065,274971})
craft("附魔",{12655,12810})

local function materialHint(self,id,point)
    local skill=craftByItem[id]
    local skin=skinSources[id]
    local gather=gathering[id]
    if not skill and not skin and not gather then return end
    local name=contactName(self,self.db.Item,id) or ("物品 #"..id)
    if point and point.sourceKind=="vendor" then
        return "向"..(point.entityName or "商人").."询问「"..name.."」库存。"..(skill and ("也可通过"..skill.."制作。") or "")
    end
    if gather and (not point or point.areaOnly or point.entityKind=="object") then
        local resource=point and point.entityName or (gather==186 and "矿脉" or "草药")
        local profession=gather==186 and "采矿" or "草药学"
        return "掌握"..profession.."后采集「"..resource.."」有机会获得「"..name.."」，也可向其他玩家购买。"
    end
    if point and point.sourceKind=="skinning" then
        return "击败「"..(point.entityName or "目标生物").."」后剥皮，有机会获得「"..name.."」。"
    end
    if point and point.entityKind=="npc" and skill and not skin then
        return "可从「"..(point.entityName or "任务目标").."」获取「"..name.."」，也可通过"..skill.."制作。"
    end
    if point and not point.areaOnly and not point.approximate then return end
    if skin then return "可通过剥皮"..(skill and ("或"..skill) or "").."获取「"..name.."」，也可向其他玩家购买。" end
    return "通过"..skill.."制作「"..name.."」，或请掌握配方的玩家协助。"
end

function D:ItemObjectiveHint(q,identity,state)
    if not identity or identity.kind~="item" then return end
    local id=identity.id
    if id==274964 then
        local prefix=q.id==96603 and "先使用任务香炉，" or q.id==98477 and "先使用元素吸引器，" or ""
        return prefix.."在黑喉要塞、黑石塔或斯坦索姆等副本收集不稳定的魔法微粒。"
    end
    if id==22056 and q.id==8996 then return "把召唤火盆带回黑石山，交给伯德雷。" end
    local hint=materialHint(self,id)
    if hint then return hint end
    local item=self.db.Item
    local containers=item.Get(id,"itemDrops") or {}
    local rewards=item.Get(id,"questRewards") or {}
    if #containers==1 and item.Get(id,"class")==12 and (state.bags or {})[containers[1]] and state.bags[containers[1]]>0 then
        local name=contactName(self,item,containers[1])
        if name then return "打开「"..name.."」，查看其中的任务物品。" end
    end
    if #rewards==1 and rewards[1]~=q.id and not (state.completed or {})[rewards[1]] and not (state.skipped or {})[rewards[1]] then
        local source=self:GetQuest(rewards[1])
        if source and source.title and source.title~="" and (not source.taskFacts or not source.taskFacts.hidden)
            and (not state.level or not A.Eligibility or A.Eligibility.Check(source,state,self)) then
            return "可通过任务「"..source.title.."」获取「"..(contactName(self,item,id) or ("物品 #"..id)).."」。"
        end
    end
end

function D:ObjectiveTargets(q,state,liveNpc)
    local active=state.quests[q.id]
    if not active then return {} end
    -- Shared only by the immutable snapshot of one planning pass.
    local cache=not liveNpc and state.objectiveTargets
    local cached=cache and cache[active]
    if cached and cached.position==state.position then return cached.points,cached.purchases end
    local step=self:DungeonObjectiveStep(q.id,state)
    if step and step.index then
        local points=dungeonStepPoints(self,step,state)
        if cache then cache[active]={position=state.position,points=points} end
        return points
    end
    local identities=self:ObjectiveIdentities(q,state)
    local chosen,distances,purchases={},{},{}
    -- Only a single objective can safely use an unindexed client POI. Let it
    -- select a recorded camp, never replace a spawn with an arbitrary marker.
    local pin=#(active.objectives or {})==1 and active.mapPin
    local confirmed=false
    local thread,main=coroutine.running()
    local work=0
    local function checkpoint()
        work=work+1
        if work==100 and thread and not main then work=0;coroutine.yield() end
    end
    local areas=dungeonAreas(q,state)
    local outdoor=not state.inInstance and not (areas and areas.objective)
    local function consider(entity,id,label,index,kind,identity,sourceKind,points,spawns)
        -- A live target can be a different valid drop source than the closest one.
        if liveNpc and (kind~="npc" or id~=liveNpc or sourceKind=="vendor") then return end
        local site=outdoor and kind=="npc" and not sourceKind and self.maps[16591] and rivergladesHunts[id]
        if outdoor and kind=="npc" and id==263380 and not sourceKind and self.maps[16591] then
            local path=npcPatrols(self,id)[16591][1]
            if path and path[1] and usableSpawn(path[1]) then
                points={{map=self.maps[16591],sourceAreaId=16591,x=path[1][1]/100,y=path[1][2]/100}}
            end
        elseif site and (not site.questId or site.questId==q.id) then
            points={{map=self.maps[16591],sourceAreaId=16591,x=site.x,y=site.y,spawnArea=true,
                siteName=site.siteName,label=site.label,travelHint=site.hint}}
        end
        if outdoor and kind=="npc" and not sourceKind and not points and namedHunts[id] then
            local hunt=namedHunts[id]
            local a,x,y=hunt[1],hunt[2],hunt[3]
            local raw=spawns or entity.Get(id,"spawns")
            if raw and raw[a] and #raw[a]>1 and not next(entity.Get(id,"waypoints") or {}) then
                spawns={[a]={{x,y}}}
            end
        end
        if outdoor and kind=="npc" and not sourceKind and not points then
            points=fieldHuntPoints(self,entity,id,q,spawns)
        end
        if not points then
            local hunt=outdoor and kind=="npc" and not sourceKind and active.objectives[index].numRequired
            if hunt==1 and (identity.kind~="item" or (entity.Get(id,"rank") or 0)~=0 or next(entity.Get(id,"waypoints") or {})) then
                hunt=nil
            end
            points=self:EntityPoints(entity,id,true,spawns,hunt)
        end
        if outdoor and kind=="npc" and not sourceKind and #points==1 and not points[1].approximate and not points[1].spawnArea then
            local paths=npcPatrols(self,id)
            if paths and paths[points[1].sourceAreaId] then
                points[1].entityName=entity.Get(id,"name")
                patrolTarget(points[1],paths,state.position,self.maps,"objective")
                if id==2611 then
                    points[1].travelHint="弗兹鲁克在阿拉希的禁锢法阵之间巡逻。可先到东部法阵西北侧等候，或沿法阵之间的道路寻找。"
                elseif id==7847 then
                    points[1].travelHint="从塔纳利斯东部（61.8，38.2）附近开始，沿废土强盗营地的水塔寻找卡利夫。"
                elseif paths==ghostmawRiver then points[1].travelHint="沿洛格玛北侧瀑布至南部农场的河道寻找幽魂之颚。金线为巡逻参考河段。" end
            end
        end
        local area=identity.kind=="item" and itemAreas[q.id] and itemAreas[q.id][identity.id]
        for _,point in ipairs(points) do
            local best,bestDistance=chosen[index],distances[index]
            local distance=A.Navigation:Distance(state.position,point)
            if sourceKind=="vendor" then
                local old=purchases[index]
                if not old or not old.map or distance and (not old.distance or distance<old.distance) then
                    purchases[index]={npcId=id,name=entity.Get(id,"name"),map=point.map,distance=distance}
                end
            end
            local matches=outdoor and pin and not pin.ready and not point.approximate and not sourceKind
                and point.map==pin.map and A.Navigation:Near(pin,point,75) or false
            if (not area or point.sourceAreaId==area) and (matches and not confirmed or
                matches==confirmed and preferObjective(state,point,distance,best,bestDistance)) then
                confirmed=matches
                chosen[index],distances[index]=point,distance
                point.label,point.objectiveIndex=point.travelHint and point.label or point.approximate and "区域参考点" or label,index
                point.entityKind,point.entityId=kind,id
                point.targetKind,point.targetId=identity.kind,identity.id
                point.sourceKind=sourceKind or point.sourceKind
                if sourceKind=="vendor" then point.targetName=contactName(self,self.db.Item,identity.id) end
            end
            checkpoint()
        end
        checkpoint()
    end
    for index,entry in pairs(identities) do
        local hunt=entry.kind=="reputation" and centaurHunts[entry.id]
        if hunt then
            for _,id in ipairs(hunt.npcs) do
                consider(self.db.Npc,id,hunt.camp,index,"npc",entry,"reputation",self:EntityPoints(self.db.Npc,id,false))
            end
            local point=chosen[index]
            if point then point.siteName,point.travelHint=hunt.camp,hunt.hint end
        elseif entry.kind=="killcredit" then
            for _,id in ipairs(entry.npcIds or {}) do
                consider(self.db.Npc,id,"任务目标分布",index,"npc",entry)
            end
        elseif entry.kind=="npc" or entry.kind=="object" then
            consider(entry.kind=="npc" and self.db.Npc or self.db.Object,entry.id,"QuestieDB 任务目标分布",index,entry.kind,entry)
        elseif entry.kind=="item" and q.id==96301 and entry.id==274163 then
            -- The heart changes at the well. The preceding quest supplies the original.
            chosen[index]=self:TriggerTarget(q,state)
        elseif entry.kind=="item" and q.id==81790 and entry.id==220169 then
            -- The symbol is a quest reward, not a drop. Respect a skipped or completed errand.
            local live=state.routeState or state
            local errand=self:GetQuest(81944,live)
            if live.quests[81790] and errand and A.Eligibility.Check(errand,live,self) then
                local target=self:Target(errand,live)
                if target then
                    local point={}
                    for k,v in pairs(target) do point[k]=v end
                    point.objectiveIndex,point.targetKind,point.targetId=index,"item",entry.id
                    point.travelHint="完成「发现使命之人……」，领取「信仰的象征」。"
                    chosen[index]=point
                end
            end
        elseif entry.kind=="item" and q.id==3845 and ((state.bags or {})[11107] or 0)>0 and state.position then
            local p=state.position
            chosen[index]={map=p.map,x=p.x,y=p.y,sourceKind="itemUse",useItem=11107,
                label="当前任务物品",travelHint="打开背包里的小背包，取出指南针、地图和钥匙。"}
        elseif entry.kind=="item" and q.id==470 and entry.id==3349 then
            -- Sida specifies Ironbeard's Tomb. Crimson Ooze spawns there; Black Ooze also spawns across Wetlands.
            consider(self.db.Npc,1031,"铁须之墓",index,"npc",entry)
            if chosen[index] then chosen[index].siteName="铁须之墓" end
        elseif entry.kind=="item" then
            local skin=skinSources[entry.id]
            if skin and outdoor and state.skills and (state.skills[393] or 0)>0 then
                for _,id in ipairs(skin) do
                    local required=skinRank(self,id)
                    if required and state.skills[393]>=required then
                        consider(self.db.Npc,id,"剥皮材料来源",index,"npc",entry,"skinning")
                    end
                end
            end
            local sample=q.id==654 and tanarisSamples[entry.id]
            eachItemDrop(self,sample or entry.id,state,function(entity,id,kind,spawns)
                consider(entity,id,"QuestieDB 任务物品来源分布",index,kind,entry,nil,nil,spawns)
            end)
            if sample and chosen[index] then
                chosen[index].travelHint="击败目标取得未化验的样本，再用野外实验工具包进行化验。"
            end
            for _,id in ipairs(self.db.Item.Get(entry.id,"vendors") or {}) do
                local faction=self.db.Npc.Get(id,"friendlyToFaction")
                if fixedVendor(id) and
                    (faction=="AH" or faction==(state.faction=="Alliance" and "A" or state.faction=="Horde" and "H")) then
                    purchases[index]=purchases[index] or {npcId=id,name=self.db.Npc.Get(id,"name")}
                    consider(self.db.Npc,id,"任务物品商人",index,"npc",entry,"vendor")
                end
            end
        end
    end
    local eventIndex,eventCount=nil,0
    for index,o in ipairs(active.objectives or {}) do
        if o.type=="event" then eventIndex,eventCount=index,eventCount+1 end
    end
    local objectives=self:ObjectiveEntries(q,state)
    if eventCount==0 and #(active.objectives or {})==1 and (q.id==84213 or not active.objectives[1].type and not next(objectives)) then
        eventIndex,eventCount=1,1
    end
    if eventCount==1 and not active.objectives[eventIndex].finished then
        chosen[eventIndex]=self:TriggerTarget(q,state) or chosen[eventIndex]
    end
    local byIndex,counts=self:ObjectiveExtras(q,state)
    for index,extra in pairs(byIndex) do
        local o=(active.objectives or {})[index]
        if counts[index]==1 and o and not o.finished and (not chosen[index] or chosen[index].approximate) then
            local identity=identities[index] or {}
            consider(nil,nil,"任务目标地点",index,nil,identity,"extra",self:SpawnPoints(extra[1],true))
            for _,ref in ipairs(extra[5] or {}) do
                local entity=ref[1]=="monster" and self.db.Npc or ref[1]=="object" and self.db.Object
                if entity then
                    consider(entity,ref[2],"任务目标地点",index,ref[1]=="monster" and "npc" or "object",identity,"extra")
                end
            end
        end
    end
    for index,o in ipairs(active.objectives or {}) do
        local id=not chosen[index] and not identities[index] and self:EventNPC(q,o)
        if id then consider(self.db.Npc,id,"任务事件地点",index,"npc",{},"event") end
    end
    local result={}
    local inside=areas and areas.objective and A.Dungeon and A.Dungeon.TaskInstance and
        A.Dungeon.TaskInstance(nil,state,self,areas.objective)
    for index,o in ipairs(active.objectives or {}) do
        if not o.finished then
            local identity=identities[index]
            local point=objectiveSite(q.id,o)
            if not point and not o.targetId and identity then point=objectiveSite(q.id,{targetId=identity.id}) end
            point=point or chosen[index]
            -- Sally moves from the inn to the cemetery after the pickup.
            if q.id==95196 and point and point.entityId==260146 then point=nil end
            if not point or point.approximate and not point.useItem and point.sourceKind~="interaction" and point.sourceKind~="patrol" then
                point=self:ObservedObjectiveTarget(q,state,identity,o) or point
            end
            -- Some instance mobs are also plotted on the outdoor entrance map by the provider.
            local targetArea=areas and identity and identity.kind and identity.id and areas[identity.kind..":"..identity.id]
            local required=inside or targetArea and A.Dungeon and A.Dungeon.TaskInstance and
                A.Dungeon.TaskInstance(nil,state,self,targetArea)
            if point and required and A.Dungeon.TaskInstance(point,state,self)~=required then point=nil end
            local unmapped=not point and self:UnmappedTargetArea(q,state,index)
            if not point and not unmapped then point=self:QuestAreaTarget(q,state) end
            if pin and not pin.ready and not inside and not unmapped and (not point or point.areaOnly) and matchesSourceMap(pin,point) then
                point={map=pin.map,x=pin.x,y=pin.y,label="客户端任务标记"}
            end
            if not point or point.areaOnly then point=scriptedLandmark(self,q.id,state,o,index) or point end
            local observations=state.observedSites and state.observedSites[q.id]
            local site=observations and observations[index]
            if site and not required and not unmapped and not liveNpc and not state.inInstance and
                (not point or point.areaOnly and point.map==site.map) and state.position and state.position.map==site.map then
                point={map=site.map,x=site.x,y=site.y,approximate=true,sourceKind="observation",label="上次取得进度附近"}
            end
            if point and campHosts[q.id] and point.siteName=="营火" and o.criteriaTreeId then
                point.travelHint=campActions[index] or point.travelHint
            end
            if point then
                if point.entityId then
                    local entity=point.entityKind=="npc" and self.db.Npc or self.db.Object
                    point.entityName=entity.Get(point.entityId,"name")
                end
                if identity then point.targetKind,point.targetId=identity.kind,identity.id end
                if q.id==96301 and point.sourceKind=="trigger" then
                    point.travelHint="带着奇美拉的心脏进入永恒之井的水中，洗去腐化后向任务发布者复命。"
                end
                if q.id==90865 and point.entityId==249237 then
                    point.travelHint="靠近石像鬼雕像，击败苏醒的永恒哨兵，拾取 8 只观察者之眼。"
                end
                if q.id==93604 and (point.entityId==614524 or point.entityId==255669) then
                    point.travelHint="沿剃刀高地入口外的山路上坡，使用锅炉，击败召出的精英并拾取鲜血。"
                end
                if q.id==96255 and point.entityKind=="npc" and point.entityId==264306 then
                    point.siteName="骸骨堆"
                    point.travelHint="在骨堆旁击败已被唤醒的精英软泥怪，再回南侧牢笼找邪击。"
                end
                if outdoor and point.entityKind=="object" and point.targetKind=="item" and not gathering[point.targetId] and not point.sourceKind
                    and not point.approximate and not point.travelHint then
                    point.travelHint=self:ObjectLootHint(point)
                end
                if identity and identity.kind=="item" and not point.travelHint then
                    point.travelHint=materialHint(self,identity.id,point)
                    if point.areaOnly and not point.travelHint then point.travelHint=self:ItemObjectiveHint(q,identity,state.routeState or state) end
                end
                point.objectiveIndex=index;point.purchase=purchases[index];result[#result+1]=point
            end
        end
    end
    if cache then cache[active]={position=state.position,points=result,purchases=purchases} end
    return result,purchases
end

function D:ObjectiveTarget(q,state)
    local best,bestDistance
    local preferred=q.id==7044 and A.Dungeon and A.Dungeon.PreferredScepterItem and A.Dungeon.PreferredScepterItem(state)
    for _,point in ipairs(self:ObjectiveTargets(q,state)) do
        if preferred and point.targetId==preferred then return point end
        local distance=A.Navigation:Distance(state.position,point)
        if preferObjective(state,point,distance,best,bestDistance) then
            best,bestDistance=point,distance
        end
    end
    return best
end

-- The same item drops in different instances. Use the quest-specific source,
-- not whichever instance happens to be first in the drop table.
local instanceDrops={
    [96087]={[272023]=2057,[272024]=2017,[272025]=2017},
    [6569]={[16786]=1583}, -- Blackrock Spire, not the raid.
    [8966]={[21984]=1583}, [8967]={[21984]=10027},
    [8968]={[21984]=2017}, [8969]={[21984]=2057},
}

-- Preserve a destination's known area when no UI-map coordinate can be produced.
function D:UnmappedTargetArea(q,state,objectiveIndex)
    local step=self:DungeonObjectiveStep(q.id,state)
    if step then
        if not objectiveIndex or step.index==objectiveIndex then return step.area,step.index end
        return
    end
    local objectiveAreas=dungeonAreas(q,state)
    local function areaOf(lists,pickup)
        local found
        for _,spawns in ipairs(lists) do
            for area,points in pairs(spawns) do
                for _,p in ipairs(points) do
                    if usableSpawn(p) or areaOnlySpawn(p) then
                        local map=self.maps[area]
                        if (not pickup or usableSpawn(p)) and map and map>0 and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map) then return end
                        if found and found~=area then
                            -- Different floors can still identify one instance even without a pin.
                            local instanceFor=A.Dungeon and A.Dungeon.TaskInstance
                            local instance=instanceFor and instanceFor(nil,state,self,found)
                            if not instance or instanceFor(nil,state,self,area)~=instance then return end
                            found=math.min(found,area)
                        else
                            found=area
                        end
                        if not pickup then break end
                    end
                end
            end
        end
        return found
    end
    local function add(lists,entity,id)
        local spawns=entity.Get(id,"spawns")
        if spawns then lists[#lists+1]=spawns end
    end
    local active=state.quests[q.id]
    if not active or active.ready or self:DeliveryOnly(q,state) then
        local sources=contactSources(self,q.id,active and "finishedBy" or "startedBy") or {}
        local filterFaction=not active or hasFriendlyRecipient(self.db.Npc,sources,state.faction)
        local lists={}
        for kind=1,2 do
            local entity=kind==1 and self.db.Npc or self.db.Object
            for _,id in ipairs(sources[kind] or {}) do
                local offers=not active and kind==1 and state.questOffers and state.questOffers[id]
                local loot=not active and kind==2 and q.pickupLoot and q.pickupLoot[id]
                if not collectedLoot(loot,state) and
                    (kind==2 or (offers and offers[q.id]) or not A.State.OfferMissing(offers,q.id) and (not filterFaction or not oppositeGiver(entity,id,state.faction))) then
                    add(lists,entity,id)
                end
            end
        end
        if not active then
            for _,item in ipairs(sources[3] or {}) do
                if (state.bags or {})[item] and state.bags[item]>0 then return end
                for _,id in ipairs(self.db.Item.Get(item,"npcDrops") or {}) do add(lists,self.db.Npc,id) end
                for _,id in ipairs(self.db.Item.Get(item,"objectDrops") or {}) do add(lists,self.db.Object,id) end
            end
        end
        return areaOf(lists,not active) or #lists==0 and objectiveAreas and objectiveAreas[active and "turnin" or "accept"] or nil
    end
    if objectiveAreas and objectiveAreas.objective then
        for index,o in ipairs(active.objectives or {}) do
            if not o.finished and (not objectiveIndex or objectiveIndex==index) then return objectiveAreas.objective,index end
        end
        if #(active.objectives or {})==0 and not objectiveIndex then return objectiveAreas.objective end
    end
    local trigger=self.db.Quest.Get(q.id,"triggerEnd")
    local eventIndex,eventCount=nil,0
    for index,o in ipairs(active.objectives or {}) do if o.type=="event" then eventIndex,eventCount=index,eventCount+1 end end
    if eventCount==0 and #(active.objectives or {})==1 and not active.objectives[1].type and
        not next((self:ObjectiveEntries(q,state))) then eventIndex,eventCount=1,1 end
    if (not objectiveIndex or objectiveIndex==eventIndex) and (eventCount==1 and not active.objectives[eventIndex].finished or #(active.objectives or {})==0) then
        local area=trigger and areaOf({trigger[2] or {}})
        if area then return area,eventIndex end
    end
    local identities=self:ObjectiveIdentities(q,state)
    local extras,counts=self:ObjectiveExtras(q,state)
    for index,o in ipairs(active.objectives or {}) do
        local entry=identities[index]
        local eventNpc=not entry and self:EventNPC(q,o)
        if (not objectiveIndex or index==objectiveIndex) and not o.finished and (entry or counts[index]==1 or eventNpc) then
            local lists={}
            if eventNpc then add(lists,self.db.Npc,eventNpc)
            elseif entry and (entry.kind=="npc" or entry.kind=="object") then add(lists,entry.kind=="npc" and self.db.Npc or self.db.Object,entry.id)
            elseif entry and entry.kind=="killcredit" then for _,id in ipairs(entry.npcIds or {}) do add(lists,self.db.Npc,id) end
            elseif entry and entry.kind=="item" then
                eachItemDrop(self,entry.id,state,function(_,_,_,spawns) lists[#lists+1]=spawns end)
                for _,id in ipairs(self.db.Item.Get(entry.id,"vendors") or {}) do
                    local faction=self.db.Npc.Get(id,"friendlyToFaction")
                    if fixedVendor(id) and (faction=="AH" or faction==(state.faction=="Alliance" and "A" or state.faction=="Horde" and "H")) then add(lists,self.db.Npc,id) end
                end
            end
            local extra=extras[index]
            if counts[index]==1 then
                if extra[1] then lists[#lists+1]=extra[1] end
                for _,ref in ipairs(extra[5] or {}) do
                    local entity=ref[1]=="monster" and self.db.Npc or ref[1]=="object" and self.db.Object
                    if entity then add(lists,entity,ref[2]) end
                end
            end
            local preferred=entry and entry.kind=="item" and instanceDrops[q.id] and instanceDrops[q.id][entry.id]
            if preferred then
                for _,spawns in ipairs(lists) do
                    if spawns[preferred] then return preferred,index end
                end
            end
            local area=entry and objectiveAreas and objectiveAreas[entry.kind..":"..entry.id] or areaOf(lists)
            if area then return area,index end
            -- A missing source still has the quest's area; retain it when that area has no UI map.
            local material=entry and entry.kind=="item" and (craftByItem[entry.id] or skinSources[entry.id]
                or gathering[entry.id] or entry.id==274964 or entry.id==22056 and q.id==8996)
            if entry and not material and #lists==0 and type(q.zoneOrSort)=="number" and q.zoneOrSort>0 and not self:AreaTarget(q) then
                return q.zoneOrSort,index
            end
        end
    end
end

function D:ReferenceObjectiveTargets(q,state)
    local entries,complex=self:ObjectiveEntries(q,state)
    local cache=self:CacheQuest(q,state)
    complex=complex or false
    local order=self.db.ObjectiveFirst or {}
    local descriptions,creditLocated={},false
    for kind=1,3 do
        local entity=kind==1 and self.db.Npc or (kind==2 and self.db.Object or self.db.Item)
        for _,row in ipairs(entries[kind] or {}) do
            local name=contactName(self,entity,row[1])
            local description={text=name or ("目标 #"..row[1]),finished=false,
                targetKind=({"npc","object","item"})[kind],targetId=row[1]}
            local site=objectiveSite(q.id,description)
            if site then
                description.text=site.travelHint
                if creditSites[q.id] then creditLocated=true end
            end
            local need=row.count
            if not need then
                local count
                for _,fact in ipairs(cache and cache.objectives or {}) do
                    if fact.kind==description.targetKind and fact.id==row[1] then
                        if count and count~=fact.count then count=false;break end
                        count=fact.count
                    end
                end
                need=count or nil
            end
            if type(need)=="number" and need>0 then
                description.numRequired=need
                if kind==3 then
                    local have=(state.bags or {})[row[1]] or 0
                    description.numFulfilled=have;description.finished=have>=need
                    local starters=q.startedBy or {}
                    local supplied=#(starters[1] or {})+#(starters[2] or {})+#(starters[3] or {})>0
                    for _,id in ipairs(starters[3] or {}) do if id==row[1] then supplied=false;break end end
                    description.providedOnAccept=not state.quests[q.id] and need==1 and q.sourceItemId==row[1] and supplied or nil
                end
            end
            local first=kind==2 and order.objectObjectiveFirst or kind==3 and order.itemObjectiveFirst
            if first and first[q.id] then table.insert(descriptions,1,description)
            else descriptions[#descriptions+1]=description end
        end
    end
    local reputation=entries[4]
    if reputation and next(reputation) then
        local id,need=reputation[1],reputation[2]
        if type(id)=="number" and id>0 and type(need)=="number" then
            local have=state.reputations and state.reputations[id]
            local standing=({[0]="中立",[3000]="友善",[9000]="尊敬",[21000]="崇敬",[42000]="崇拜"})[need] or tostring(need)
            descriptions[#descriptions+1]={text=(requirementName(4,id) or "任务指定阵营").."声望达到"..standing,
                type="reputation",targetKind="reputation",targetId=id,numRequired=need,numFulfilled=have,
                finished=type(have)=="number" and have>=need}
        else complex=true end
    end
    for _,row in ipairs(entries[5] or {}) do
        local name=self.db.Npc.Get(row[2],"name")
        local description={text=name or "按任务日志完成目标",finished=false,targetKind="killcredit",targetId=row[2]}
        if order.killCreditObjectiveFirst and order.killCreditObjectiveFirst[q.id] then table.insert(descriptions,1,description)
        else descriptions[#descriptions+1]=description end
    end
    for _,row in ipairs(entries[6] or {}) do
        if type(row[1])=="number" and row[1]>0 then
            local name=requirementName(6,row[1])
            local description={text=name and ("按任务要求施放"..name) or "按任务日志施放指定法术",type="spell",
                finished=false,targetKind="spell",targetId=row[1]}
            if order.spellObjectiveFirst and order.spellObjectiveFirst[q.id] then table.insert(descriptions,1,description)
            else descriptions[#descriptions+1]=description end
        else complex=true end
    end
    local trigger=self.db.Quest.Get(q.id,"triggerEnd")
    local events={}
    for _,fact in ipairs(cache and cache.objectives or {}) do
        if fact.kind=="areaTrigger" or fact.kind=="areaTriggerEnter" or fact.kind=="criteriaTree" then events[#events+1]=fact end
    end
    -- Questie lists the same campfire twice as a landmark. The two client
    -- criteria are the actual steps, with independent completion flags.
    local camp=campHosts[q.id] and #events==2 and events[1].kind=="criteriaTree" and events[2].kind=="criteriaTree"
    if camp and #descriptions==2 and descriptions[1].targetId==460003 and descriptions[2].targetId==460003 then
        descriptions={}
    end
    if q.id==92914 and #events==3 and events[1].id==39990 and events[2].id==39991 and events[3].id==39992
        and #descriptions==2 and descriptions[1].targetId==577959 and descriptions[2].targetId==577960 then
        descriptions={}
    end
    if q.id==95885 and #events==2 and #descriptions==2 and descriptions[1].targetId==645153 and descriptions[2].targetId==212753 then
        table.remove(descriptions,1) -- The stone is the site of the offering, not a fourth requirement.
    end
    for i,fact in ipairs(events) do
        local criteria=fact.kind=="criteriaTree"
        local description={text=criteria and "按任务日志完成事件" or "探索任务指定区域，按日志完成探索要求。",
            type="event",finished=false,numRequired=fact.count>0 and fact.count or nil}
        if camp then description.text=campActions[i] end
        if criteria and fact.id==229464 then description.text="赢得 10 场决斗。" end
        if criteria and campCriteria[fact.id] then description.text="将"..campCriteria[fact.id].."技能提升到 20 点。" end
        if q.id==92914 and pylons[fact.id] then description.text="找到"..pylons[fact.id][1] end
        if q.id==95885 then description.text=fact.id==224929 and "在供奉石献血" or "释放被折磨的灵魂" end
        description[criteria and "criteriaTreeId" or "areaTriggerId"]=fact.id
        if order.eventObjectiveFirst and order.eventObjectiveFirst[q.id] then table.insert(descriptions,1,description)
        else descriptions[#descriptions+1]=description end
    end
    if q.id==96917 and #descriptions==0 then
        descriptions[1]={text="完成 3 场暗矛群岛战斗",type="event",numRequired=3,finished=false}
        complex=false
    end
    -- The provider's single event point locates the cached event; do not add it twice.
    if (trigger or q.id==84213 and rifts[state.faction]) and #events==0 and not creditLocated then
        local description={text="按任务日志完成事件",type="event",finished=false}
        if order.eventObjectiveFirst and order.eventObjectiveFirst[q.id] then table.insert(descriptions,1,description)
        else descriptions[#descriptions+1]=description end
    end
    -- Query reference placements only; this temporary lookup never becomes a character snapshot.
    -- Malformed requirements leave their native indices unknown.
    local virtual={position=state.position,faction=state.faction,inInstance=state.inInstance,instanceId=state.instanceId,skills=state.skills,
        referenceIndexUnknown=complex,routeState=state,quests={[q.id]={objectives=descriptions}},
        clientVersion=state.clientVersion,clientBuild=state.clientBuild,interface=state.interface}
    local positions={}
    local targets,purchases=self:ObjectiveTargets(q,virtual)
    for _,point in ipairs(targets) do positions[point.objectiveIndex]=point end
    local areas={}
    for index in ipairs(descriptions) do
        if not positions[index] then areas[index]=self:UnmappedTargetArea(q,virtual,index) end
    end
    return descriptions,positions,complex,areas,purchases
end

function D:Audit()
    return A.Audit.Text(A.Audit.Build(self, false))
end
