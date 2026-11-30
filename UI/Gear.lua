local _, A = ...

-- Reuse the exact bag instance, including its enchant and random suffix.
local function bagItem(state,key,link)
    for _,item in ipairs(state.bagEquipment or {}) do
        if item.instanceKey==key and item.link==link and not item.pending then return item end
    end
end

local function comparison(item,state)
    local upgrade,reason=A.Gear.Upgrade(item,state)
    if not upgrade then return reason or "暂时无法比较" end
    local color="e3c785"
    if not upgrade.provisional and not upgrade.tradeoff and #upgrade.notes==0 then
        color=A.Gear.IsImprovement(upgrade) and "78d973" or upgrade.delta<0 and "eb6b61" or "a8adbd"
    end
    local text=A.Gear.UpgradeText({upgrade=upgrade},true)
    if A.Gear.IsImprovement(upgrade) and (item.equipLoc=="INVTYPE_FINGER" or item.equipLoc=="INVTYPE_TRINKET") then
        local ring=item.equipLoc=="INVTYPE_FINGER"
        text=text..string.format("（%s栏 %d）",ring and "戒指" or "饰品",upgrade.slot-(ring and 10 or 12))
    end
    return "|cff"..color..text.."|r"
end

local lastBagItem,lastState,lastSnapshot,lastText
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
    local text
    if not compare then
        local score,missing,group,role=A.Gear.Score(item,state,wornSlot or slots[1])
        text=score and not missing and A.Gear.ScoreText(score,group,role) or "等待装备属性"
    elseif bag and bag==lastBagItem and state==lastState and lastSnapshot==state.gearSnapshot then text=lastText
    else
        if key and not bag then item.instanceKey=key end
        text=comparison(item,state)
        if bag then lastBagItem,lastState,lastSnapshot,lastText=bag,state,state.gearSnapshot,text end
    end
    local _,label,_,group,role=A.Gear.Model(state)
    local note=future and (" · 需"..item.requiredLevel.."级") or ""
    if group and role=="tank" then note=note.." · 均含生存，群拉看副目标" end
    tip:AddLine(" ")
    tip:AddLine("|TInterface\\AddOns\\AiLeveling\\Media\\gear:16:16|t AILeveling · "..(label or "当前职责")..note,0.66,0.68,0.74)
    tip:AddLine("    "..text:gsub(" · 群体","\n    群体",1),0.90,0.90,0.94,true)
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType
    and TooltipUtil and TooltipUtil.GetDisplayedItem then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item,addScore)
end
