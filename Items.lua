local _, A = ...
A.Items = {}
local I = A.Items

local function chineseName(name)
    return type(name)=="string" and name:find("[\228-\233][\128-\191][\128-\191]")
end

-- Quest panels may open before the client has cached the item's localized name.
function I.DisplayName(id,request)
    local name=C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    if canaccessvalue and not canaccessvalue(name) then name=nil end
    if not name and request and not A.requestedItems[id] then
        A.requestedItems[id]=true
        C_Item.RequestLoadItemDataByID(id)
    end
    if A.QuestItemZhCN then name=A.QuestItemZhCN(id,name) end
    if name and (not A.QuestItemZhCN or chineseName(name)) then return name end
    local items=A.Data and A.Data.db and A.Data.db.Item
    local provider=items and items.Get(id,"name")
    if chineseName(provider) then return provider end
    return name or provider
end

function I:SpellText(id)
    if not (C_Spell and C_Spell.GetSpellDescription) then return end
    local ok,text=pcall(function()
        local value=C_Spell.GetSpellDescription(id)
        if type(value)=="string" and value~="" then return value end
    end)
    self.spellData=self.spellData or {}
    if ok and text then self.spellData[id]=nil;return text end
    self.spellData[id]=true
end

-- Forever also renders some permanent item stats as localized Equip lines.
local spellStats={TOOLTIP_ITEM_STAT_SPELL_POWER_INCREASE="ITEM_MOD_SPELL_POWER_SHORT",
    TOOLTIP_ITEM_STAT_SPELL_DAMAGE_INCREASE="ITEM_MOD_SPELL_DAMAGE_DONE_SHORT",
    TOOLTIP_ITEM_STAT_HEALING_INCREASE="ITEM_MOD_SPELL_HEALING_DONE_SHORT",
    ITEM_MOD_SPELL_POWER="ITEM_MOD_SPELL_POWER_SHORT",ITEM_MOD_SPELL_DAMAGE_DONE="ITEM_MOD_SPELL_DAMAGE_DONE_SHORT",
    ITEM_MOD_SPELL_HEALING_DONE="ITEM_MOD_SPELL_HEALING_DONE_SHORT"}
local schools={["神圣"]="HOLY",["火焰"]="FIRE",["冰霜"]="FROST",["自然"]="NATURE",["暗影"]="SHADOW",["奥术"]="ARCANE"}
for _,school in pairs(schools) do
    local stat="ITEM_MOD_"..school.."_DAMAGE_DONE_SHORT"
    spellStats["TOOLTIP_ITEM_STAT_"..school.."_DAMAGE_INCREASE"]=stat
    spellStats["ITEM_MOD_"..school.."_DAMAGE_DONE"]=stat
end
local function equipBody(text)
    local prefix=ITEM_SPELL_TRIGGER_ONEQUIP
    if prefix and text:sub(1,#prefix)==prefix then text=text:sub(#prefix+1) end
    return (text:match("^%s*(.-)%s*$"))
end
local function tooltipSpellStat(text)
    local amount=text:match("%d+")
    if not amount then return end
    text=equipBody(text)
    -- Some zhCN spell descriptions use the longer wording instead of the item-stat format.
    if text:match("^提高所有法术和魔法效果所造成的伤害和治疗效果，最多%s*%d+%s*点。$") then
        return "ITEM_MOD_SPELL_POWER_SHORT",tonumber(amount)
    end
    local school=text:match("^提高(.-)法术和效果所造成的伤害，最多%s*%d+%s*点。$")
        or text:match("^使(.-)法术和效果所造成的伤害提高最多%s*%d+%s*点。$")
    if schools[school] then return "ITEM_MOD_"..schools[school].."_DAMAGE_DONE_SHORT",tonumber(amount) end
    if text:match("^提高法术所造成的治疗效果，最多%s*%d+%s*点。$") then
        return "ITEM_MOD_SPELL_HEALING_DONE_SHORT",tonumber(amount)
    end
    for key,stat in pairs(spellStats) do
        local template=_G[key]
        if template and equipBody(template):gsub("%%1%$d",amount):gsub("%%[ds]",amount)==text then
            return stat,tonumber(amount)
        end
    end
end

local function tooltipDPS(text)
    local body=text:match("^%s*%((.-)%)%s*$") or text:match("^%s*（(.-)）%s*$") or text
    local value=body:match("^%s*([%d%.,]+)%s*每秒伤害%s*$") or body:match("^%s*每秒伤害%s*([%d%.,]+)%s*$")
        or body:match("^%s*([%d%.,]+)%s*每秒傷害%s*$") or body:match("^%s*每秒傷害%s*([%d%.,]+)%s*$")
        or body:match("^%s*([%d%.,]+)%s+damage per second%s*$")
    return value and tonumber((value:gsub(",",".")))
end

local function effects(item,link,displayed,background)
    local types=Enum and Enum.TooltipDataLineType
    local passive,flat,equipLines={},{},0
    if types and (displayed or C_TooltipInfo and C_TooltipInfo.GetHyperlink) then
        local ok,result=pcall(function()
            local data=displayed or C_TooltipInfo.GetHyperlink(link)
            if type(data)~="table" then return end
            if not displayed and not background and type(data.dataInstanceID)=="number" then
                I.tooltipData=I.tooltipData or {};I.tooltipData[data.dataInstanceID]=true
            end
            if type(data.lines)~="table" or #data.lines==0 then return end
            local found={}
            for _,line in ipairs(data.lines) do
                local kind=types.ItemSpellTriggerOnUse and line.type==types.ItemSpellTriggerOnUse and "use" or
                    types.ItemSpellTriggerOnProc and line.type==types.ItemSpellTriggerOnProc and "proc"
                if kind then
                    local text=line.leftText
                    found[#found+1]={kind=kind,text=type(text)=="string" and text~="" and text or
                        (kind=="use" and "主动效果" or "命中触发效果")}
                else
                    local text=type(line.leftText)=="string" and line.leftText:gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r","") or ""
                    local equip=types.ItemSpellTriggerOnEquip and line.type==types.ItemSpellTriggerOnEquip
                    if item.classID==2 and not item.weaponDPS and not (item.stats and item.stats.ITEM_MOD_DAMAGE_PER_SECOND_SHORT) then
                        item.weaponDPS=tooltipDPS(text)
                    end
                    if equip or ITEM_SPELL_TRIGGER_ONEQUIP and text:sub(1,#ITEM_SPELL_TRIGGER_ONEQUIP)==ITEM_SPELL_TRIGGER_ONEQUIP then
                        local stat,amount=tooltipSpellStat(text)
                        if stat then flat[stat]=(flat[stat] or 0)+amount end
                        if equip or stat then equipLines=equipLines+1 end
                        if equip and not stat then passive[#passive+1]={kind="equip",text=text~="" and text or "装备被动效果"} end
                    end
                end
            end
            return found
        end)
        if ok and result then item.effects=result else item.effectsPending=true end
    end
    if item.stats and next(flat) then
        local stats={}
        for key,value in pairs(item.stats) do stats[key]=value end
        -- Some clients mirror the displayed all-spells Equip bonus into the component fields.
        local power=flat.ITEM_MOD_SPELL_POWER_SHORT
        if power then
            for _,key in ipairs({"ITEM_MOD_SPELL_DAMAGE_DONE_SHORT","ITEM_MOD_SPELL_HEALING_DONE_SHORT"}) do
                if stats[key]==power+(flat[key] or 0) then stats[key]=flat[key] end
            end
        end
        for key,value in pairs(flat) do stats[key]=math.max(stats[key] or 0,value) end
        item.stats=stats
    end
    local reference=A.ItemEffects
    local record=reference and A.clientVersion==reference.version and
        A.interface==reference.interface and reference.items[item.id]
    local covered=record and not record.complex
    if covered then
        for stat,amount in pairs(record.stats) do
            local value=item.stats and item.stats["ITEM_MOD_"..stat.."_SHORT"]
            if item.stats and (stat=="SPELL_DAMAGE_DONE" or stat=="SPELL_HEALING_DONE") then
                value=(value or 0)+(item.stats.ITEM_MOD_SPELL_POWER_SHORT or 0)
            end
            if type(value)~="number" or value~=value or value<amount then covered=false;break end
        end
    end
    if covered and equipLines>#record.spells then covered=false end
    if not covered then
        item.effects=item.effects or {}
        if #passive>0 then
            for _,effect in ipairs(passive) do item.effects[#item.effects+1]=effect end
        elseif record then
            for _,spell in ipairs(record.spells) do
                local text=I:SpellText(spell)
                item.effects[#item.effects+1]={kind="equip",text=(record.conditional and "条件被动：" or "装备被动：")..
                    (text or ("效果 #"..spell))}
            end
            if #record.spells==0 then item.effects[#item.effects+1]={kind="equip",text="被动效果"} end
        end
    end
end

function I:Read(id,link,displayed,background)
    local item={id=id,link=link}
    local sets=A.ItemSets
    if sets and A.clientVersion==sets.version and A.interface==sets.interface then
        item.setId=item.setId or sets.items[id]
        item.setInfo=item.setId and sets.sets[item.setId]
        item.setUnknown=not item.setId and sets.ambiguous[id] or nil
    end
    local name,fullLink,quality,itemLevel,requiredLevel,_,_,_,equipLoc,icon,_,classID,subClassID=C_Item.GetItemInfo(link or id)
    if name then
        fullLink=fullLink or link or id
        item.name,item.link,item.quality,item.itemLevel,item.requiredLevel=name,fullLink,quality,itemLevel,requiredLevel
        item.equipLoc,item.icon,item.classID,item.subClassID=equipLoc,icon,classID,subClassID
        item.stats=C_Item.GetItemStats(fullLink) or item.stats
        if equipLoc=="" then item.stats=item.stats or {} end
        if C_PlayerInfo and C_PlayerInfo.CanUseItem then item.usable=C_PlayerInfo.CanUseItem(id) end
        if C_Item.GetItemUniqueness then
            local category,limit=C_Item.GetItemUniqueness(fullLink)
            if category and category>0 then item.uniqueCategory,item.uniqueLimit=category,limit end
        end
        if C_Item.GetItemSpell then item.useSpell=select(2,C_Item.GetItemSpell(fullLink)) end
        if equipLoc and equipLoc~="" then effects(item,fullLink,displayed,background) end
    elseif C_Item.GetItemInfoInstant then
        local _,_,_,loc,texture,cls,sub=C_Item.GetItemInfoInstant(id)
        item.equipLoc,item.icon,item.classID,item.subClassID=loc,texture,cls,sub
    end
    if not displayed and not background and (not name or not item.stats) and not A.requestedItems[id] then
        A.requestedItems[id]=true
        C_Item.RequestLoadItemDataByID(id)
    end
    item.pending=not name or not item.stats
    return item
end

function I.Key(item)
    local parts={"item:"..tostring(item.link or item.id),"pending:"..tostring(item.pending),
        "usable:"..tostring(item.usable),"effectsPending:"..tostring(item.effectsPending),"weaponDPS:"..tostring(item.weaponDPS)}
    for key,value in pairs(item.stats or {}) do parts[#parts+1]=key.."="..tostring(value) end
    for _,effect in ipairs(item.effects or {}) do parts[#parts+1]=effect.kind..":"..effect.text end
    table.sort(parts)
    return table.concat(parts,"\031")
end

function I:Snapshot(state)
    self.tooltipData,self.spellData={},{}
    state.items,state.bagEquipment={},{}
    for slot,worn in pairs(state.equipment) do
        local item=self:Read(worn.id,worn.link)
        state.equipment[slot],state.items[item.id]=item,item
    end
    local ids={}
    for _,entry in ipairs(state.bagEntries or {}) do
        local id=entry.id
        local _,_,_,equipLoc=C_Item.GetItemInfoInstant(id)
        if equipLoc and equipLoc~="" then
            local item=self:Read(id,entry.link)
            item.instanceKey=entry.key
            state.bagEquipment[#state.bagEquipment+1]=item
        end
    end
    local target=A.char and A.char.gearTarget and A.Gear and A.Gear.GetSource and A.Gear.GetSource(A.char.gearTarget,nil,state)
    if target then ids[target.itemId]=true end
    for id in pairs(ids) do state.items[id]=self:Read(id) end
    local known=C_SpellBook and C_SpellBook.IsSpellKnown
    state.capabilities={titanGrip=known and known(46917)}
    if CanDualWield then state.capabilities.dualWield=CanDualWield() else state.capabilities.dualWield=known and known(674) end
end
