local _, A = ...
A.Gear = {}
local G = A.Gear
-- Reference weights compare attributes only; calibrated execution models remain separate.
local weights = {
    strength={STRENGTH=1,AGILITY=0.4,STAMINA=0.25,ATTACK_POWER=0.5,CRIT_RATING=0.5},
    agility={AGILITY=1,STRENGTH=0.3,STAMINA=0.25,ATTACK_POWER=0.5,CRIT_RATING=0.5},
    ranged={AGILITY=1,STAMINA=0.25,ATTACK_POWER=0.5,RANGED_ATTACK_POWER=0.5,CRIT_RATING=0.5},
    caster={INTELLECT=1,SPIRIT=0.4,STAMINA=0.25,SPELL_POWER=1,CRIT_RATING=0.3},
    healer={INTELLECT=1,SPIRIT=0.8,STAMINA=0.25,HEALING=1},
    tank={STAMINA=1,STRENGTH=0.4,AGILITY=0.4,DEFENSE_SKILL_RATING=1,DODGE_RATING=1,BLOCK_RATING=1},
    hybrid={STRENGTH=0.5,AGILITY=0.5,INTELLECT=0.5,STAMINA=0.25,SPIRIT=0.25},
}
weights.strength.MAIN_DPS,weights.agility.MAIN_DPS,weights.ranged.RANGED_DPS,weights.tank.ARMOR=3,3,3,0.02
local default = {WARRIOR="strength",PALADIN="hybrid",ROGUE="agility",HUNTER="ranged",MAGE="caster",
    PRIEST="caster",WARLOCK="caster",DRUID="hybrid",SHAMAN="hybrid"}
local labels={strength="近战力量",agility="近战敏捷",ranged="远程物理",caster="施法输出",healer="治疗续航",tank="坦克生存",hybrid="混合属性"}
local slots={INVTYPE_HEAD={1},INVTYPE_NECK={2},INVTYPE_SHOULDER={3},INVTYPE_BODY={4},INVTYPE_CHEST={5},INVTYPE_ROBE={5},
    INVTYPE_WAIST={6},INVTYPE_LEGS={7},INVTYPE_FEET={8},INVTYPE_WRIST={9},INVTYPE_HAND={10},INVTYPE_FINGER={11,12},
    INVTYPE_TRINKET={13,14},INVTYPE_CLOAK={15},INVTYPE_WEAPONMAINHAND={16},INVTYPE_WEAPONOFFHAND={17},
    INVTYPE_SHIELD={17},INVTYPE_HOLDABLE={17},INVTYPE_RANGED={18},INVTYPE_RANGEDRIGHT={18},INVTYPE_THROWN={18},INVTYPE_RELIC={18},INVTYPE_TABARD={19}}

local function selectedSpec(state)
    if state.gearSpec then return state.gearSpec end
    local role=state.role=="TANK" and "tank" or state.role=="HEALER" and "healer"
    if not role and state.damageStyle and state.damageStyle~="auto" then return end
    local roleDefault,matches=nil,0
    for _,spec in ipairs(A.GearSpecs and A.GearSpecs[state.class] or {}) do
        if not role or role==spec.role then
            if spec.tree==state.talentTree then return spec end
            if role then roleDefault,matches=spec,matches+1 end
        end
    end
    if matches==1 then return roleDefault end
end

local function levelWeights(spec,level)
    if not level or level>=60 then return spec.weights end
    if spec.lastLevel==level then return spec.levelWeights end
    local f=math.min(1,(60-level)/30)
    local w={}
    for stat,weight in pairs(spec.weights) do w[stat]=weight end
    if w.HIT_RATING and spec.key~="prot_paladin" then w.HIT_RATING=w.HIT_RATING*(1-0.5*f) end
    if w.EXPERTISE_RATING then w.EXPERTISE_RATING=w.EXPERTISE_RATING*(1-0.5*f) end
    if spec.role~="tank" then w.STAMINA=w.STAMINA+math.max(0,0.4-w.STAMINA)*f end
    if spec.role=="caster" or spec.role=="healer" then
        local spirit=w.SPIRIT or 0
        w.SPIRIT=spirit+math.max(0,0.2-spirit)*f
    end
    spec.lastLevel,spec.levelWeights=level,w
    return w
end

function G.Model(state)
    local spec=selectedSpec(state)
    if spec then return levelWeights(spec,state.level),spec.label,spec.key end
    local style=state.damageStyle or "auto"
    local key=state.role=="HEALER" and "healer" or state.role=="TANK" and "tank" or
        (style~="auto" and style or default[state.class])
    return weights[key],labels[key],key
end

local function weaponWeight(item,model,slot)
    local loc=item.equipLoc
    if loc=="INVTYPE_RANGED" or loc=="INVTYPE_RANGEDRIGHT" or loc=="INVTYPE_THROWN" then return model.RANGED_DPS end
    if loc=="INVTYPE_WEAPON" or loc=="INVTYPE_2HWEAPON" or loc=="INVTYPE_WEAPONMAINHAND" or loc=="INVTYPE_WEAPONOFFHAND" then
        if slot==17 or loc=="INVTYPE_WEAPONOFFHAND" then return model.OFF_DPS or (model.MAIN_DPS and model.MAIN_DPS*0.5) end
        return model.MAIN_DPS
    end
end

function G.WeaponSkill(item,state)
    local data=A.WeaponSkills
    if not item or item.classID~=2 or not data or state.clientVersion~=data.version or
        state.interface~=data.interface then return end
    local reference=data.subclasses[item.subClassID]
    return reference,reference and (state.weaponSkills or {})[reference.skill],true
end

local function skillNote(item,old,state,model,slot)
    if not weaponWeight(item,model,slot) then return end
    local reference,skill,enabled=G.WeaponSkill(item,state)
    if not enabled then return end
    if not reference then return "在技能面板查看武器熟练度。" end
    local previous,previousSkill=G.WeaponSkill(old,state)
    if previous and previous.skill==reference.skill then return end
    if not skill then return reference.name.."熟练度：在技能面板查看。" end
    local effective=skill.rank+skill.modifier+skill.tempPoints
    if old and weaponWeight(old,model,slot) and not previousSkill then return "在技能面板查看当前武器熟练度。" end
    local before=previousSkill and previousSkill.rank+previousSkill.modifier+previousSkill.tempPoints or skill.maxRank
    if effective<before then
        return string.format("%s熟练度 %d/%d（有效 %d），低于%s %d；换装后需先练习。",
            reference.name,skill.rank,skill.maxRank,effective,previousSkill and "当前武器" or "当前上限",before)
    end
end

local survivalStats={STAMINA="耐力",ARMOR="护甲",DEFENSE_SKILL_RATING="防御等级",DODGE_RATING="躲闪等级",
    PARRY_RATING="招架等级",BLOCK_RATING="格挡等级",BLOCK_VALUE="格挡值",AGILITY="敏捷"}
local survivalOrder={"STAMINA","ARMOR","DEFENSE_SKILL_RATING","DODGE_RATING","PARRY_RATING","BLOCK_RATING","BLOCK_VALUE","AGILITY"}
local mixedNote="坦克属性有取舍，按本次拉怪需要选择"
local areaSkills={
    prot_paladin={level=20,label="奉献（前4只）",unit=" 仇恨/秒/只（开启正义之怒时）"},
    prot_warrior={level=6,label="雷霆一击",unit=" 攻强"},
    feral_bear={level=16,label="横扫",unit=" 伤害/击/只"},
}
local consecrationDamage={level=20,label="奉献（前4只）",unit=" 伤害/秒/只"}
function G.HolyThreatMultiplier(build)
    local ok,description
    if C_Spell and C_Spell.GetSpellDescription then ok,description=pcall(C_Spell.GetSpellDescription,25780) end
    if ok and (not canaccessvalue or canaccessvalue(description)) and type(description)=="string" then
        description=description:gsub("％","%%")
        if description:match("%f[%d]33%s*%%") then
            if description:match("%f[%d]90%s*%%") then return 1.33*1.90 end
            if description:match("%f[%d]60%s*%%") then return 1.33*1.60 end
        end
    end
    -- Righteous Fury, SpellEffect indices 0 and 4 in the verified Forever builds.
    if tonumber(build)==70862 or tonumber(build)==71139 then return 1.33*1.90 end
end

-- Forever 1.60.1: Holy Strike applies its weapon percentage to the spell-power term.
local holyStrikeRanks={679,678,1866,680,2495,5569,10332,10333}
local holyStrikePercent={25,29,32,36,39,43,46,50}
function G.PaladinSpells(version)
    local known=C_SpellBook and C_SpellBook.IsSpellKnown
    if version~="1.60.1" or not known then return end
    local spells={judgement=known(20271),righteousFury=known(25780),righteous=known(20154) or known(21084),fury=known(1311649),
        consecration=known(26573) or known(20116) or known(20922) or known(20923) or known(20924),
        shield=known(20925) or known(20927) or known(20928) or known(1239570)}
    for rank=#holyStrikeRanks,1,-1 do
        if known(holyStrikeRanks[rank]) then spells.strike=holyStrikePercent[rank]/100;break end
    end
    -- Improved Seals is one trait with five ranks, all sharing the same spell ID.
    local config=C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_ClassTalents.GetActiveConfigID()
    local node=config and C_Traits and C_Traits.GetNodeInfo and C_Traits.GetNodeInfo(config,105334)
    if node and node.activeEntry and node.activeEntry.entryID==130028 and node.activeRank and node.activeRank>0 and node.maxRanks==5 then
        spells.sealBonus=3*node.activeRank -- TraitDefinition 134829, curve 82975.
    end
    return spells
end

local function tankAxes(key,state)
    local skill=areaSkills[key]
    if not skill and key~="tank" then return end
    local multiplier=state.holyThreatMultiplier
    if key=="prot_paladin" then
        if state.paladinSpells and not state.paladinSpells.righteousFury then multiplier=nil end
        if not multiplier then skill=consecrationDamage end
        if state.paladinSpells and not state.paladinSpells.consecration then skill=nil end
    end
    if skill and (state.level or 0)<skill.level then skill=nil end
    return {key=key,survival=0,single=0,area=0,skill=skill,multiplier=multiplier,
        holy=0,weapon=0,defenses={},spells=state.paladinSpells}
end

local function areaContribution(tank,stats,holy)
    if tank.key=="prot_paladin" then
        -- Model the spell damage bonus on the first four targets, once per second.
        return holy*0.042*(tank.multiplier or 1)
    end
    local ap=(stats.ITEM_MOD_ATTACK_POWER_SHORT or 0)+2*(stats.ITEM_MOD_STRENGTH_SHORT or 0)
    if tank.key=="feral_bear" then return (ap+(stats.ITEM_MOD_FERAL_ATTACK_POWER_SHORT or 0))*0.03 end
    return ap
end

function G.TankText(tank,delta)
    local fmt=delta and "%+.2f" or "%.2f"
    local function number(n) return string.format(fmt,math.abs(n)<0.005 and 0 or n) end
    local parts={}
    for _,stat in ipairs(survivalOrder) do
        local value=tank.defenses[stat]
        if value and value~=0 then parts[#parts+1]=survivalStats[stat].." "..string.format("%+g",value) end
    end
    local text=table.concat(parts," · ")
    if tank.key=="prot_paladin" then
        if tank.weapon~=0 then text=text.." · 武器秒伤 "..number(tank.weapon) end
        if tank.holy~=0 then text=text.." · 神圣法伤 "..number(tank.holy) end
        local spells=tank.spells
        if spells and tank.holy~=0 then
            local sealPower=tank.holy*(1+(spells.sealBonus or 0)/100)
            local seal=spells.righteous and spells.fury and "正义或愤怒" or spells.righteous and "正义" or spells.fury and "愤怒"
            if seal and spells.judgement then
                local damage=sealPower*0.429
                text=text.."\n    "..seal.."审判 "..number(damage).." 伤害/次"
                if tank.multiplier then text=text.." · "..number(damage*tank.multiplier).." 仇恨/次（开启正义之怒时）" end
                text=text..(spells.sealBonus and (" · 强化圣印 "..spells.sealBonus.."%") or " · 基础")
            end
            local hits={}
            if spells.righteous and tank.sealCoeff then hits[#hits+1]="正义圣印 "..number(sealPower*tank.sealCoeff) end
            if spells.fury then hits[#hits+1]="愤怒圣印 "..number(sealPower*0.10) end
            if spells.strike then hits[#hits+1]="神圣打击 "..number(tank.holy*0.429*spells.strike) end
            if spells.shield and tank.hasShield then hits[#hits+1]="神圣之盾 "..number(tank.holy*0.08) end
            if #hits>0 then text=text.."\n    每击法伤贡献 · "..table.concat(hits," · ") end
        end
    end
    if tank.skill and tank.area~=0 then
        text=text.."\n    群拉·"..tank.skill.label.." "..number(tank.area)..tank.skill.unit
    end
    return (text:gsub("^ · ",""):gsub("^\n    ",""))
end

-- A trade-off requires the player's choice even if one large gain lifts the total.
local function tankOrder(a,b)
    local survival=a.survival-(b and b.survival or 0)
    local single=a.single-(b and b.single or 0)
    local area=a.area-(b and b.area or 0)
    local weapon=a.weapon-(b and b.weapon or 0)
    local holy=a.holy-(b and b.holy or 0)
    local gain=math.max(survival,single,area,weapon,holy)>0.00001
    local loss=math.min(survival,single,area,weapon,holy)<-0.00001
    -- A gain in armor cannot establish that losing health or avoidance is safe.
    for _,stat in ipairs(survivalOrder) do
        local change=(a.defenses[stat] or 0)-(b and b.defenses[stat] or 0)
        gain=gain or change>0.00001
        loss=loss or change< -0.00001
    end
    if gain and loss then return nil end
    return gain and 1 or loss and -1 or 0
end

function G.IsImprovement(upgrade)
    if upgrade.lostShield or upgrade.provisional then return false end
    if upgrade.tank then return tankOrder(upgrade.tank)==1 end
    return upgrade.delta>0
end

local function statValue(stats,stat)
    local value=stats["ITEM_MOD_"..stat.."_SHORT"] or 0
    if stat=="SPELL_POWER" then return value+(stats.ITEM_MOD_SPELL_DAMAGE_DONE_SHORT or 0) end
    if stat=="HEALING" then return (stats.ITEM_MOD_SPELL_HEALING_DONE_SHORT or 0)+(stats.ITEM_MOD_SPELL_POWER_SHORT or 0) end
    if stat=="ARMOR" then return stats.RESISTANCE0_NAME or value end
    return value
end

local function scoreItem(item,model,slot,tank,sign)
    if not item or not item.stats or not model then return end
    local stats,score,guard,shared=item.stats,0,0,0
    local holy,holyPoints=0,0
    for stat,weight in pairs(model) do
        local value=statValue(stats,stat)
        local points=value*weight
        score=score+points
        if tank and tank.key=="prot_paladin" and (stat=="SPELL_POWER" or stat=="HOLY_DAMAGE_DONE") then
            holy,holyPoints=holy+value,holyPoints+points
        end
        if tank and survivalStats[stat] then
            if value~=0 then tank.defenses[stat]=(tank.defenses[stat] or 0)+sign*value end
            guard=guard+points
            if stat=="AGILITY" then shared=shared+points end
        end
    end
    local dps=stats.ITEM_MOD_DAMAGE_PER_SECOND_SHORT or item.weaponDPS
    local weaponPoints=(dps or 0)*(weaponWeight(item,model,slot) or 0)
    score=score+weaponPoints
    if tank then
        if tank.key=="prot_paladin" and not model.BLOCK_VALUE then
            tank.defenses.BLOCK_VALUE=(tank.defenses.BLOCK_VALUE or 0)+sign*statValue(stats,"BLOCK_VALUE")
        end
        tank.survival=tank.survival+sign*guard
        local offense=score-guard+shared
        if tank.key=="prot_paladin" then
            if weaponPoints~=0 then tank.weapon=tank.weapon+sign*dps end
            tank.holy=tank.holy+sign*holy
            offense=offense-weaponPoints-holyPoints
        end
        tank.single=tank.single+sign*offense
        if tank.skill then tank.area=tank.area+sign*areaContribution(tank,stats,holy) end
    end
    return score
end

local function missingWeapon(item,model,slot)
    return item and model and item.stats and weaponWeight(item,model,slot) and not (item.weaponDPS or item.stats.ITEM_MOD_DAMAGE_PER_SECOND_SHORT)
end

local function sealCoefficient(weapon)
    if not weapon then return end
    if weapon.equipLoc=="INVTYPE_2HWEAPON" then return 0.12 end
    if weapon.equipLoc=="INVTYPE_WEAPON" or weapon.equipLoc=="INVTYPE_WEAPONMAINHAND" then return 0.10 end
end

function G.Score(item,state,slot)
    local model,_,key=G.Model(state)
    local tank=tankAxes(key,state)
    if tank and tank.spells and key=="prot_paladin" then
        local worn=state.equipment or {}
        tank.sealCoeff=sealCoefficient(item) or sealCoefficient(worn[16])
        tank.hasShield=item and item.equipLoc~="INVTYPE_2HWEAPON" and
            (item.equipLoc=="INVTYPE_SHIELD" or worn[17] and worn[17].equipLoc=="INVTYPE_SHIELD")
    end
    return scoreItem(item,model,slot,tank,1),missingWeapon(item,model,slot),tank
end

function G.Usable(item,state)
    if item.quality==0 then return false,"粗糙品质装备不推荐" end
    if item.pending then return nil,"装备属性加载中" end
    if item.requiredLevel and item.requiredLevel>state.level then return false,"等级不足" end
    if item.classes and not item.classes[state.class] then return false,"职业不适配" end
    if item.roles and not item.roles[state.role] then return false,"职责不适配" end
    if item.usable==false then return false,"客户端确认当前无法使用" end
    if item.usable~=true and not (item.classes and item.classes[state.class]) then return nil,"装备可用性待确认" end
    if item.usable~=true and item.requiredSkill then
        local skill=state.skills and state.skills[item.requiredSkill[1]]
        if not skill or skill<item.requiredSkill[2] then return false,"装备技能不足或未知" end
    end
    return true
end

local function isOffWeapon(item)
    return item.equipLoc=="INVTYPE_WEAPON" or item.equipLoc=="INVTYPE_WEAPONOFFHAND" or item.equipLoc=="INVTYPE_2HWEAPON"
end
function G.Slots(item,state)
    local cap=state.capabilities or {}
    if item.equipLoc=="INVTYPE_WEAPON" then return cap.dualWield and {16,17} or {16} end
    if item.equipLoc=="INVTYPE_2HWEAPON" then return cap.titanGrip and {16,17} or {16} end
    return slots[item.equipLoc] or (item.slot and {item.slot}) or {}
end

function G.Compare(candidate,equipped,state,slot)
    local ok,reason=G.Usable(candidate,state)
    if not ok then return nil,reason end
    local new,old=G.Score(candidate,state,slot),G.Score(equipped,state,slot)
    if not equipped then old=0 end
    if not new or old==nil then return nil,"装备属性加载中" end
    return {delta=new-old,qualitative=true,label="属性评分变化"}
end

function G.Loadout(replacements,state)
    local model,_,key=G.Model(state)
    local tank=tankAxes(key,state)
    local after,removed,added,setUnknown={},0,0
    for slot,item in pairs(state.equipment) do
        if item.pending then return nil,"当前装备属性加载中" end
        if item.setUnknown then setUnknown=true end
        after[slot]=item
    end
    for slot,item in pairs(replacements) do
        if after[slot] then
            local score=scoreItem(after[slot],model,slot,tank,-1)
            if not score then return nil,"当前装备属性加载中" end
            removed=removed+score
        end
        if item~=false then
            local ok,reason=G.Usable(item,state)
            if not ok then return nil,reason end
            local score=scoreItem(item,model,slot,tank,1)
            if not score then return nil,"候选装备属性加载中" end
            added=added+score
            if item.setUnknown then setUnknown=true end
            after[slot]=item
        else after[slot]=nil end
    end
    local cap=state.capabilities or {}
    if tank and tank.spells and key=="prot_paladin" then
        local coeff=sealCoefficient(after[16])
        if not state.equipment[16] or sealCoefficient(state.equipment[16])==coeff then tank.sealCoeff=coeff end
        tank.hasShield=after[17] and after[17].equipLoc=="INVTYPE_SHIELD"
    end
    if after[16] and after[16].equipLoc=="INVTYPE_2HWEAPON" and after[17] and not cap.titanGrip then return nil,"双手武器占用主副手" end
    if after[17] and isOffWeapon(after[17]) and not cap.dualWield then return nil,"双持技能未确认" end
    local categories,limits,unique={},{},{}
    for _,item in pairs(after) do
        if item.uniqueEquip then
            if unique[item.id] then return nil,"唯一装备冲突" end
            unique[item.id]=true
        end
        if item.uniqueCategory and item.uniqueCategory>0 then
            local category=item.uniqueCategory
            categories[category]=(categories[category] or 0)+1
            limits[category]=math.min(limits[category] or math.huge,item.uniqueLimit or 1)
            if categories[category]>limits[category] then return nil,"唯一装备类别冲突" end
        end
    end
    local notes,sets={},{}
    local lostShield=replacements[17]~=nil and state.equipment[17] and state.equipment[17].equipLoc=="INVTYPE_SHIELD" and
        not (after[17] and after[17].equipLoc=="INVTYPE_SHIELD") and (key=="prot_paladin" or key=="prot_warrior")
    if lostShield then notes[#notes+1]="换装会卸下盾牌，失去格挡" end
    local mixed=tank and not tankOrder(tank)
    if mixed then notes[#notes+1]=mixedNote end
    if setUnknown then notes[#notes+1]="查看套装效果" end
    local function effects(item,verb)
        if not item then return end
        local prefix=(item.link or item.name or ("物品 #"..item.id)).." · "..verb.."："
        if item.effectText then notes[#notes+1]=prefix..item.effectText end
        local hasUse
        for _,effect in ipairs(item.effects or {}) do
            notes[#notes+1]=prefix..effect.text
            if effect.kind=="use" then hasUse=true end
        end
        if item.useSpell and not hasUse then notes[#notes+1]=prefix.."主动效果 #"..item.useSpell end
        if item.effectsPending then notes[#notes+1]=prefix.."效果资料待加载" end
        if item.setId then sets[item.setId]=item.setInfo or sets[item.setId] or true end
    end
    for slot,item in pairs(replacements) do
        local old=state.equipment[slot]
        if old~=item then
            effects(old,"失去")
            if item~=false then effects(item,"获得") end
            local note=item~=false and skillNote(item,old,state,model,slot)
            if note then notes[#notes+1]=(item.link or item.name or ("物品 #"..item.id)).." · "..note end
        end
    end
    for id,info in pairs(sets) do
        local beforeCount,afterCount=0,0
        for _,item in pairs(state.equipment) do if item.setId==id then beforeCount=beforeCount+1 end end
        for _,item in pairs(after) do if item.setId==id then afterCount=afterCount+1 end end
        if beforeCount~=afterCount then
            if type(info)~="table" or not info.bonuses then
                notes[#notes+1]="套装 #"..id.."："..beforeCount.." → "..afterCount.." 件"
            else
                local rank=info.skill and (state.skills or {})[info.skill]
                for _,bonus in ipairs(info.bonuses) do
                    local count,spell=bonus[1],bonus[2]
                    if (beforeCount>=count)~=(afterCount>=count) then
                        if info.skill and rank==nil then
                            notes[#notes+1]=info.name.."：需要 "..info.rank.." 点技能"
                        elseif not info.skill or rank>=info.rank then
                            local text=info.name.."："..(afterCount>=count and "获得 " or "失去 ")..count.." 件套效果"
                            local description=A.Items and A.Items.SpellText and A.Items:SpellText(spell)
                            if description then text=text.." · "..description end
                            notes[#notes+1]=text
                        end
                    end
                end
            end
        end
    end
    local missing
    for slot,item in pairs(replacements) do
        if missingWeapon(state.equipment[slot],model,slot) or missingWeapon(item,model,slot) then missing=true;break end
    end
    if missing then notes[#notes+1]="武器伤害加载中" end
    return {tank=tank,mixed=mixed,lostShield=lostShield,delta=added-removed,oldScore=removed,newScore=added,replacements=replacements,provisional=missing,
        qualitative=true,notes=notes,label="属性评分变化"}
end

function G.Upgrade(candidate,state)
    local ok,reason=G.Usable(candidate,state)
    if not ok then return nil,reason end
    local best,lastReason
    local function compare(replacements)
        local result,why=G.Loadout(replacements,state)
        if not result then lastReason=why or lastReason;return end
        if best and result.tank then
            local clear=G.IsImprovement(result) and #result.notes==0
            local previous=G.IsImprovement(best) and #best.notes==0
            if clear~=previous then
                if clear then best=result end
                return
            end
        end
        if not best or result.delta>best.delta then best=result end
    end
    for _,slot in ipairs(G.Slots(candidate,state)) do
        local replacements={[slot]=candidate}
        if slot==16 and candidate.equipLoc=="INVTYPE_2HWEAPON" and not (state.capabilities or {}).titanGrip then replacements[17]=false end
        compare(replacements)
        -- Compare a two-hand swap with an actually owned compatible companion.
        local main=state.equipment[16]
        if (slot==16 or slot==17) and main and main.equipLoc=="INVTYPE_2HWEAPON" and
            candidate.equipLoc~="INVTYPE_2HWEAPON" and not (state.capabilities or {}).titanGrip then
            local other=slot==16 and 17 or 16
            local companions={}
            if state.bagEquipment then companions=state.bagEquipment
            else for id,count in pairs(state.bags or {}) do if count>0 and state.items and state.items[id] then companions[#companions+1]=state.items[id] end end end
            for _,item in ipairs(companions) do
                local distinct=item.id~=candidate.id or candidate.futureCopy or
                    (candidate.instanceKey and item.instanceKey and candidate.instanceKey~=item.instanceKey) or
                    (not candidate.instanceKey and (state.bags[item.id] or 0)>1)
                if distinct then
                    for _,supported in ipairs(G.Slots(item,state)) do
                        if supported==other then compare({[slot]=candidate,[other]=item}) end
                    end
                end
            end
        end
    end
    return best,lastReason or "槽位或搭配未确认"
end

function G.RewardSources(q)
    local sources={}
    local facts=q and q.taskFacts
    if not facts or type(facts.level)~="number" or facts.level~=q.questLevel or not facts.rewards then return sources end
    for _,kind in ipairs({"items","choices"}) do
        for _,reward in ipairs(facts.rewards[kind] or {}) do
            local id=reward.id
            if type(id)=="number" and id>0 and id%1==0 then
                local key="reward:"..q.id..":"..id
                sources[key]={id=key,kind="quest",questId=q.id,itemId=id,title=q.title,
                    reference=true,choice=kind=="choices"}
            end
        end
    end
    return sources
end

function G:ScanBagOffers(state)
    if (A.settings or {}).rewardAdvice==false then self.bagCounts,self.bagOffers=nil,{};return end
    local counts,worn,queued={},{},{}
    self.bagOffers=self.bagOffers or {}
    for id,count in pairs(state.bags or {}) do counts[id]=count end
    for _,item in pairs(state.equipment or {}) do worn[item.link or item.id]=true end
    for _,id in ipairs(self.bagOffers) do queued[id]=true end
    for _,item in ipairs(state.bagEquipment or {}) do
        local id,key=item.id,item.link or item.id
        if self.bagCounts and (counts[id] or 0)>(self.bagCounts[id] or 0) and
            not worn[key] and not (self.wornGear or {})[key] and not queued[id] then
            self.bagOffers[#self.bagOffers+1]=id;queued[id]=true
        end
    end
    self.bagCounts,self.wornGear=counts,worn
end

local function wearUpgrade(item,state)
    local best
    for _,slot in ipairs(G.Slots(item,state)) do
        local replacements={[slot]=item}
        if slot==16 and not (state.capabilities or {}).titanGrip then
            if item.equipLoc=="INVTYPE_2HWEAPON" then replacements[17]=false
            elseif state.equipment[16] and state.equipment[16].equipLoc=="INVTYPE_2HWEAPON" then replacements[17]=false end
        end
        local upgrade=G.Loadout(replacements,state)
        if upgrade and G.IsImprovement(upgrade) and not upgrade.provisional and #upgrade.notes==0 and
            (not best or upgrade.delta>best.upgrade.delta) then
            best={item=item,upgrade=upgrade,slot=slot,key=tostring(item.link or item.id)}
        end
    end
    return best
end

function G.BagUpgrade(state,ignored)
    if not A.indexReady or not G.bagOffers or #G.bagOffers==0 then return end
    local keep={}
    for id in pairs(state.quests or {}) do
        for _,item in ipairs(A.QuestAssist.Requirements({kind="objective",questId=id},state,A.Data)) do keep[item.id]=true end
    end
    for _,step in ipairs(A.plan and A.plan.taskQueue and A.plan.taskQueue.steps or {}) do
        for _,item in ipairs(step.stage and step.stage.itemRequirements or {}) do keep[item.targetId]=true end
    end
    local items={}
    for _,id in ipairs(G.bagOffers) do items[id]={} end
    for _,item in ipairs(state.bagEquipment or {}) do
        if items[item.id] then table.insert(items[item.id],item) end
    end
    local remaining,first={},nil
    for _,id in ipairs(G.bagOffers or {}) do
        local best,pending
        if not keep[id] and not (ignored or {})["item:"..id] then
            for _,item in ipairs(items[id] or {}) do
                if not (ignored or {})[tostring(item.link or id)] and not (A.Merchant and A.Merchant:IsJunk(id,item.quality)) then
                    local value=wearUpgrade(item,state)
                    if value and (not best or value.upgrade.delta>best.upgrade.delta) then best=value end
                    pending=pending or item.pending or item.effectsPending
                end
            end
        end
        if best or pending then remaining[#remaining+1]=id end
        first=first or best
    end
    G.bagOffers=remaining
    return first
end

function G:DismissAdvice(value)
    for i,id in ipairs(self.bagOffers or {}) do
        if value and value.item.id==id then table.remove(self.bagOffers,i);return end
    end
end

-- Called for the expanded comparison only. Report actual item units in the changed slots.
local statLabels={STRENGTH="力量",AGILITY="敏捷",STAMINA="耐力",INTELLECT="智力",SPIRIT="精神",
    SPELL_POWER="法伤",HEALING="治疗强度",ARMOR="护甲",HIT_RATING="命中等级",CRIT_RATING="暴击等级",
    HASTE_RATING="急速等级",EXPERTISE_RATING="精准等级",ATTACK_POWER="攻强",RANGED_ATTACK_POWER="远程攻强",
    ARMOR_PENETRATION_RATING="护甲穿透等级",MANA_REGENERATION="每5秒回蓝",HOLY_DAMAGE_DONE="神圣法伤",
    FIRE_DAMAGE_DONE="火焰法伤",FROST_DAMAGE_DONE="冰霜法伤",ARCANE_DAMAGE_DONE="奥术法伤",
    SHADOW_DAMAGE_DONE="暗影法伤",NATURE_DAMAGE_DONE="自然法伤"}

local function attributeText(upgrade,state)
    local model=G.Model(state)
    local parts={}
    for stat,label in pairs(statLabels) do
        if model[stat] and not (upgrade.tank and (survivalStats[stat] or upgrade.tank.key=="prot_paladin" and
                (stat=="SPELL_POWER" or stat=="HOLY_DAMAGE_DONE"))) then
            local change=0
            for slot,item in pairs(upgrade.replacements) do
                local old=state.equipment[slot]
                change=change+(item and statValue(item.stats,stat) or 0)-(old and statValue(old.stats,stat) or 0)
            end
            if change~=0 then parts[#parts+1]=string.format("%s %+g",label,change) end
        end
    end
    if not (upgrade.tank and upgrade.tank.key=="prot_paladin") then
        for slot,item in pairs(upgrade.replacements) do
            local old=state.equipment[slot]
            local function dps(weapon)
                if weapon and weaponWeight(weapon,model,slot) then return weapon.stats.ITEM_MOD_DAMAGE_PER_SECOND_SHORT or weapon.weaponDPS or 0 end
                return 0
            end
            local change=dps(item)-dps(old)
            if change~=0 then parts[#parts+1]=string.format("%s秒伤 %+.2f",slot==17 and "副手" or slot==18 and "远程" or "主手",change) end
        end
    end
    table.sort(parts)
    return table.concat(parts," · ")
end

function G.UpgradeText(value,state)
    local upgrade=value.upgrade
    local tank=upgrade.tank
    local verdict
    if upgrade.provisional then return "等待武器属性" end
    if upgrade.lostShield then
        verdict="坦克建议保留盾牌"
    elseif upgrade.notes and #upgrade.notes>(upgrade.mixed and 1 or 0) then
        verdict="需比较装备效果"
    elseif upgrade.mixed then
        if tank.key=="prot_paladin" and tank.spells and tank.spells.consecration and tank.skill and tank.area*tank.weapon<0 then
            verdict=tank.area>0 and "奉献群拉可备选，重视平砍时保留当前" or "重视平砍可备选，奉献群拉保留当前"
        else
            verdict="按场景选用"
        end
    elseif G.IsImprovement(upgrade) then
        verdict="建议换装"
    elseif upgrade.delta< -0.00001 or tank and tankOrder(tank)==-1 then
        verdict="保留当前装备"
    else
        verdict="已比较的属性相当"
    end
    if state then
        local lines={verdict}
        if tank then
            local text=G.TankText(tank,true)
            if text~="" then lines[#lines+1]=text end
        end
        local attributes=attributeText(upgrade,state)
        if attributes~="" then lines[#lines+1]=attributes end
        for _,note in ipairs(upgrade.notes or {}) do
            if note~=mixedNote then lines[#lines+1]=note end
        end
        return table.concat(lines,"\n    ")
    end
    return verdict
end

function G:EquipAdvice(value)
    if InCombatLockdown() then return false,"脱离战斗后再换装" end
    A.State:Refresh(true)
    local current=G.BagUpgrade(A.state,A.char.ignoredGear)
    if not current or not value or current.key~=value.key then return false,"装备建议已更新" end
    C_Item.EquipItemByName(current.item.link or current.item.id,current.slot)
    self:DismissAdvice(current)
    return true
end

function G.BetterReward(value,best,state)
    if not best then return true end
    local up,old=G.IsImprovement(value.upgrade),G.IsImprovement(best.upgrade)
    if up~=old then return up end
    if value.upgrade.tank then
        local a,b=value.upgrade.tank,best.upgrade.tank
        local order=tankOrder(a,b)
        if order and order~=0 then return order>0 end
    end
    local score,oldScore=G.Score(value.item,state),G.Score(best.item,state)
    local gain,oldGain=up and value.upgrade.delta or score,old and best.upgrade.delta or oldScore
    if gain~=oldGain then return gain>oldGain end
    if score~=oldScore then return score>oldScore end
    return value.item.id<best.item.id
end

function G.RewardTradeoff(best,choices)
    if not (best and best.upgrade.tank) then return false end
    for _,value in pairs(choices) do
        if not tankOrder(best.upgrade.tank,value.upgrade.tank) then return true end
    end
    return false
end

function G.DungeonSources(state,instanceId)
    local catalog=A.DungeonCatalog
    if not catalog or not state or state.clientVersion~=catalog.version then return {} end
    local sources={}
    for id,source in pairs(catalog.loot or {}) do
        if not instanceId or source.instanceId==instanceId then sources[id]=source end
    end
    return sources
end

function G.GetSource(id,data,state)
    data=data or A.Data
    if type(id)~="string" then return end
    if id:match("^drop:") then return G.DungeonSources(state or A.state)[id] end
    if not data or not data.GetQuest then return end
    local quest,item=id:match("^reward:(%d+):(%d+)$")
    if quest and item then return G.RewardSources(data:GetQuest(tonumber(quest)))[id] end
end

function G.Source(source,state,data)
    local reference=source.reference and G.GetSource(source.id,data,state)
    if not reference or not reference.reference or reference.kind~=source.kind or reference.questId~=source.questId or
        reference.itemId~=source.itemId or reference.dungeonId~=source.dungeonId or reference.encounterId~=source.encounterId then
        return nil,"当前暂无可用的装备来源"
    end
    source=reference
    local item=state.items and state.items[source.itemId]
    if not item and source.reference and A.Items and C_Item and C_Item.GetItemInfo then item=A.Items:Read(source.itemId) end
    if not item then return nil,"物品数据加载中" end
    local future={}
    for key,value in pairs(item) do future[key]=value end
    future.futureCopy=true
    local upgrade,reason=G.Upgrade(future,state)
    if not upgrade then return nil,reason,item end
    local low,high
    if source.kind=="quest" then low,high=1,1
    else
        low,high=source.chanceLow or source.chance,source.chanceHigh or source.chance
        if not low or not high then low,high=0,1 end
        if source.shareChance then low,high=low*source.shareChance,high*source.shareChance else low=0 end
    end
    if low~=low or high~=high or low<0 or high>1 or low>high then return nil,"来源概率无效" end
    return {source=source,item=item,upgrade=upgrade,chanceLow=low,chanceHigh=high,
        owned=(state.bags[item.id] or 0)>0,expectedAttemptsLow=high>0 and 1/high or nil,
        expectedAttemptsHigh=low>0 and 1/low or nil}
end

function G:SetTarget(id)
    local source=G.GetSource(id)
    if not source then return false,"装备来源不存在" end
    local value,reason=G.Source(source,A.state,A.Data)
    if not value then return false,reason end
    if source.reference and source.kind=="quest" then
        local q=A.Data:GetQuest(source.questId)
        if A.state.completed[source.questId] and not A.state.quests[source.questId] and not q.repeatable then return false,"该奖励任务已经交付" end
        if A.state.skipped[source.questId] or (A.state.chainDeferred or {})[source.questId] then return false,"请先恢复来源任务的推荐或取消整链暂缓" end
    end
    if value.owned then return false,"已经携带目标物品，可直接比较装备" end
    if value.chanceHigh<=0 then return false,"当前来源无法获得目标物品" end
    if value.upgrade.provisional then return false,"武器属性加载中" end
    if not G.IsImprovement(value.upgrade) and #(value.upgrade.notes or {})==0 then return false,"这件装备没有提升" end
    A.char.gearTarget=id
    local count=0
    for _,item in pairs(A.state.equipment) do if item.id==source.itemId then count=count+1 end end
    A.char.gearBaseline=count
    A.char.locked=nil
    if A.Selection then A.Selection:Clear();A.Navigation.manual=nil end
    A.State:Refresh(true)
    return true
end

function G:SyncTarget(state)
    local id=A.char.gearTarget
    if not id then return end
    local source=G.GetSource(id,nil,state)
    if source then
        local count=state.bags[source.itemId] or 0
        for _,item in pairs(state.equipment) do if item.id==source.itemId then count=count+1 end end
        if count>(A.char.gearBaseline or 0) then A.char.gearTarget,A.char.gearBaseline=nil,nil;state.gearAcquired=source.itemId
        elseif source.reference and source.kind=="quest" then
            local q=A.Data:GetQuest(source.questId)
            if state.completed[source.questId] and not state.quests[source.questId] and not q.repeatable then
                A.char.gearTarget,A.char.gearBaseline=nil,nil
            end
        end
    end
    state.gearTarget=A.char.gearTarget
end

function G.DungeonBenefits(d,state,data)
    local values={}
    for id,source in pairs(G.DungeonSources(state,d.instanceId)) do
        local value=G.Source(source,state,data)
        if value and not value.owned and (G.IsImprovement(value.upgrade) or #(value.upgrade.notes or {})>0) then
            value.sourceId=id;values[#values+1]=value
        end
    end
    table.sort(values,function(a,b)
        if a.upgrade.delta~=b.upgrade.delta then return a.upgrade.delta>b.upgrade.delta end
        return a.sourceId<b.sourceId
    end)
    return values
end

-- An explicit equipment target guides the visit; only actually receiving the item settles it.
function G.PlanDungeonTarget(plan,source,state,data)
    local d=A.DungeonCatalog.entries[source.dungeonId]
    local boss=A.Dungeon.EncounterIdentity(source.encounterId,state)
    if not d or not boss then return end
    local item=state.items and state.items[source.itemId]
    local name=item and (item.link or item.name) or ("物品 #"..source.itemId)
    local action={kind="dungeonRun",title="获取「"..name.."」",areaId=d.areas[1],
        text="在"..d.title.."击败"..boss.title.."，拾取「"..name.."」。"}
    local visit=A.Dungeon.encounterVisit
    if state.inInstance and state.instanceId==d.instanceId and visit and visit.instanceId==d.instanceId and
        visit.difficulty==state.instanceDifficultyId and visit.kills[source.encounterId] then
        action.text=boss.title.."已击败，先拾取装备。未获得时可结束本轮，或出本重置后再刷。"
    end
    action=A.Dungeon.TaskApproach(action,state,data)
    if action.kind=="dungeonEnter" then action.text=action.text.." 击败"..boss.title.."，拾取「"..name.."」。" end
    plan.best,plan.gearTargetBlocked=nil,nil
    plan.gearPlan,plan.preferenceApplied=true,true
    plan.fallback=action
    local routes=action.position and A.Flights and A.Flights.Itinerary(state.position,{action},state,A.Navigation)
    local journey=routes and routes[1]
    local actions=journey and A.Flights.Actions(journey.firstRoute,action,A.Navigation)
    if actions then plan.travelActions,plan.referenceJourney=actions,journey end
end

function G.TaskBenefits(choice,q,state,data)
    choice.gearSources,choice.rewardPick={},nil
    local rewardPending,rewardManual,tankChoices
    for id,source in pairs(G.RewardSources(q)) do
        local value,_,item=G.Source(source,state,data)
        if source.choice then
            item=value and value.item or item
            if not item or item.pending or item.usable==nil or value and value.upgrade.provisional then rewardPending=true end
            if value and #value.upgrade.notes>0 then rewardManual=true end
            if value and value.upgrade.tank then
                tankChoices=tankChoices or {}
                tankChoices[#tankChoices+1]=value
            end
            if value and G.BetterReward(value,choice.rewardPick,state) then choice.rewardPick=value end
        end
        if value and not value.owned and (G.IsImprovement(value.upgrade) or #(value.upgrade.notes or {})>0) then
            value.sourceId=id;choice.gearSources[id]=value
            if not value.upgrade.provisional and #(value.upgrade.notes or {})==0 and
                (not choice.gear or value.upgrade.delta>choice.gear.upgrade.delta) then choice.gear=value end
        end
    end
    if rewardPending or rewardManual or tankChoices and G.RewardTradeoff(choice.rewardPick,tankChoices) then choice.rewardPick=nil end
end

function G.PreferTask(choices,state,options)
    if state.locked or state.gearTarget or options.gearPreference=="xp" then return end
    local base,best,gain,rate
    for _,choice in ipairs(choices) do
        if not choice.lowValue and not choice.acceptBlocked and not choice.entryBlocked and not choice.requireCheck then
            if choice.status~="accept" then return end
            local seconds=choice.timing and choice.timing.seconds
            if not seconds or choice.remainingXP==nil then return end
            local current=A.TaskGuide.MovementRate(seconds,choice.remainingXP)
            if not base then base,best,rate=choice,choice,current;gain=choice.gear and choice.gear.upgrade.delta or 0 end
            local delta=choice.gear and choice.gear.upgrade.delta or 0
            if current>=rate*0.95 and delta>gain then best,gain=choice,delta end
        end
    end
    if best~=base then return best end
end
