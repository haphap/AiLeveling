local _, A = ...

-- Reuse the exact bag instance, including its enchant and random suffix.
local function bagItem(state,key,link)
    for _,item in ipairs(state.bagEquipment or {}) do
        if item.instanceKey==key and item.link==link and not item.pending then return item end
    end
end

local function comparison(item,state,slot,details)
    local upgrade,reason
    if slot then upgrade,reason=A.Gear.Loadout({[slot]=item},state)
    else upgrade,reason=A.Gear.Upgrade(item,state) end
    if not upgrade then return reason or "暂时无法比较" end
    local text=A.Gear.UpgradeText({upgrade=upgrade},details and state)
    local color="e3c785"
    if not upgrade.provisional and #upgrade.notes==0 then
        color=A.Gear.IsImprovement(upgrade) and "78d973" or upgrade.delta<0 and "eb6b61" or "a8adbd"
    end
    return "|cff"..color..text.."|r"
end

local function scoreRows(item,state)
    local paired=item.equipLoc=="INVTYPE_FINGER" or item.equipLoc=="INVTYPE_TRINKET"
    local function row(view,label,details)
        if not paired then return label.."  "..comparison(item,view,nil,details) end
        local parts={}
        for n,slot in ipairs(A.Gear.Slots(item,view)) do
            parts[n]="#"..n.." "..comparison(item,view,slot,details)
        end
        return label.."  "..table.concat(parts,details and "\n    " or " · ")
    end
    local _,label,key=A.Gear.Model(state)
    local rows={row(state,label or "当前职责",true)}
    for _,spec in ipairs(A.GearSpecs[state.class] or {}) do
        if spec.key~=key then
            local role=spec.role=="tank" and "TANK" or spec.role=="healer" and "HEALER" or "DAMAGER"
            local view=setmetatable({gearSpec=spec,role=role},{__index=state})
            rows[#rows+1]=row(view,spec.label,false)
        end
    end
    return rows
end

local lastBagItem,lastState,lastRows
local function addScore(tip,data)
    if tip~=GameTooltip and tip~=ShoppingTooltip1 and tip~=ShoppingTooltip2 then return end
    local state=A.state
    if not (state and state.class and state.equipment and A.settings and A.settings.rewardAdvice~=false) or tip:IsForbidden() then return end
    local info=tip:GetPrimaryTooltipInfo()
    if not info or tip:GetProcessingTooltipInfo()~=info then return end
    local tracker=A.UI.tracker
    if tracker and tip==GameTooltip then
        local owner=tip:GetOwner()
        if owner and (owner==tracker.gear or owner==tracker.reward) and owner.advice then return end
    end
    local args=info.getterArgs
    if canaccessvalue and (not canaccessvalue(data.guid) or not canaccessvalue(data.hyperlink)) then return end
    local _,link=TooltipUtil.GetDisplayedItem(tip)
    if canaccessvalue and not canaccessvalue(link) then return end
    if not link then link=data.hyperlink end
    if type(link)~="string" then return end
    local id,_,_,loc=C_Item.GetItemInfoInstant(link)
    if not id or not loc or loc=="" then return end
    local key=tip==GameTooltip and info.getterName=="GetBagItem" and args and args[1] and args[2] and (args[1]..":"..args[2])
    local bag=key and bagItem(state,key,link)
    local wornSlot=info.getterName=="GetInventoryItem" and args and args[1]=="player" and args[2]
    local equipped=wornSlot and state.equipment[wornSlot]
    if not wornSlot and tip~=GameTooltip then
        for slot,worn in pairs(state.equipment) do
            if worn.link==link then
                if equipped then wornSlot=nil;break end
                wornSlot,equipped=slot,worn
            end
        end
    end
    local item=bag or (equipped and equipped.link==link and not equipped.pending and equipped)
    if not item or (item.classID==2 and not (item.weaponDPS or item.stats.ITEM_MOD_DAMAGE_PER_SECOND_SHORT)) then
        item=A.Items:Read(id,link,data)
        bag=nil
    end
    local slots=A.Gear.Slots(item,state)
    if not slots[1] or item.pending or item.quality==0 then return end
    local future=item.requiredLevel and item.requiredLevel>(state.level or 0)
    local compare=tip==GameTooltip and not wornSlot and not future
    local rows
    if not compare then rows={future and "达到所需等级后比较换装" or "当前已装备，作为换装比较基准"}
    elseif bag and bag==lastBagItem and state==lastState then rows=lastRows
    else
        if key and not bag then item.instanceKey=key end
        rows=scoreRows(item,state)
        if bag then lastBagItem,lastState,lastRows=bag,state,rows end
    end
    if not rows then return end
    tip:AddLine(" ")
    local note=future and (" · 需"..item.requiredLevel.."级") or ""
    tip:AddLine("|TInterface\\AddOns\\AiLeveling\\Media\\gear:16:16|t AILeveling 换装建议"..note,0.66,0.68,0.74)
    for _,row in ipairs(rows) do tip:AddLine("    "..row,0.66,0.68,0.74,true) end
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType
    and TooltipUtil and TooltipUtil.GetDisplayedItem then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item,addScore)
end
