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
    if spec then
        local snapshot=state.gearSnapshot
        local model=snapshot and snapshot.spec==spec and snapshot.level==state.level and snapshot.weights
        return model or levelWeights(spec,state.level),spec.label,spec.key,model and snapshot.groupWeights,spec.role
    end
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
local righteousRanks={20154,21084,20287,20288,20289,20290,20291,20292,20293}
local furyRanks={1311649,1311656,20163,20419,20421,20422,20423}
local consecrationRanks={26573,20116,20922,20923,20924}
-- Combined base tick on each of the first four enemies (triggered spells 1280345–1280349).
local consecrationTick={6,10,17,28,39}
local consecrationCoeff=0.042
local function learnedRank(ranks,known)
    for rank=#ranks,1,-1 do
        if known(ranks[rank]) then return rank end
    end
end

function G.PaladinSpells(version)
    local known=C_SpellBook and C_SpellBook.IsSpellKnown
    if version~="1.60.1" or not known then return end
    local spells={judgement=known(20271),righteousFury=known(25780),righteous=learnedRank(righteousRanks,known),fury=learnedRank(furyRanks,known),
        consecration=learnedRank(consecrationRanks,known),
        shield=known(20925) or known(20927) or known(20928) or known(1239570)}
    spells.command=known(20375) or known(20915) or known(20918) or known(20919) or known(20920)
    spells.exorcism=known(879) or known(5614) or known(5615) or known(10312) or known(10313) or known(10314)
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

-- Convert the marginal Holy damage from one spell-power point to the same scale as weapon DPS.
local function holyWeight(key,model,spells,threatMultiplier,targets)
    local ret=key=="retribution"
    local rates=A.GearLogMix[key]
    local holyPerSecond=0
    if spells.righteous or spells.fury or ret and spells.command then
        local seal=(ret and 0.12 or 0.10)*rates.seal
        if ret and spells.command then seal=0.29*0.70*rates.command end
        if spells.judgement then seal=seal+0.429*rates.judgement end
        holyPerSecond=seal*(1+(spells.sealBonus or 0)/100)
    end
    if spells.strike then holyPerSecond=holyPerSecond+0.429*spells.strike*rates.strike end
    if ret and spells.exorcism then holyPerSecond=holyPerSecond+0.429*rates.exorcism end
    if not ret and spells.shield then holyPerSecond=holyPerSecond+0.08*rates.shield*1.20 end
    if spells.consecration then holyPerSecond=holyPerSecond+consecrationCoeff*rates.consecration*targets end
    -- The 33% all-threat modifier also applies to white hits and cancels in this comparison.
    local relativeThreat=not ret and spells.righteousFury and threatMultiplier and threatMultiplier/1.33 or 1
    return model.MAIN_DPS*holyPerSecond*relativeThreat
end

local function castWeights(model,casts,role,known,mix,group)
    local rates,availableTime,totalTime,referenceRate={},0,0,0
    local mana,healing,referenceMana,referenceHealing=0,0,0,0
    local ranks={}
    for i,cast in ipairs(casts) do
        local spell=cast.spell
        if not spell.requires or learnedRank(spell.requires,known) then ranks[i]=learnedRank(spell.ranks,known) end
        local sample=mix[cast.name]
        local time=sample and sample[1] or cast.time
        totalTime=totalTime+time
        if ranks[i] then availableTime=availableTime+time end
    end
    for i,cast in ipairs(casts) do
        local spell=cast.spell
        local maximum=spell.coefficient or spell.coefficients[#spell.ranks]
        local rank=ranks[i]
        local sample=mix[cast.name]
        local time=sample and sample[1] or cast.time
        local targets=sample and sample[group and 2 or 3] or (group and cast.targets or 1)
        -- Reapplying a DoT to the same enemy replaces its remaining ticks.
        if spell.refreshSeconds then
            targets=math.min(targets,availableTime*1.5*(group and 4 or 1)/(time*spell.refreshSeconds))
        end
        local yield=time*targets
        local referenceYield=cast.time*cast.targets
        referenceRate=referenceRate+referenceYield*maximum
        if spell.manaRate then
            local last=#spell.ranks
            referenceMana=referenceMana+cast.time*spell.manaRate[last]
            referenceHealing=referenceHealing+referenceYield*spell.healingRate[last]
            if rank then
                mana=mana+time*spell.manaRate[rank]
                healing=healing+yield*spell.healingRate[rank]
            end
        end
        rates[cast.stat]=rates[cast.stat] or 0
        if rank then
            rates[cast.stat]=rates[cast.stat]+yield*(spell.coefficient or spell.coefficients[rank])
        end
    end
    if mana>0 then
        model.MANA_REGENERATION=model.MANA_REGENERATION*(healing/mana)/(referenceHealing/referenceMana)
    end
    local stat=role=="healer" and "HEALING" or "SPELL_POWER"
    local scale=model[stat]/referenceRate
    -- Dedicated casters fill freed casting time with their remaining spells.
    if availableTime>0 and role~="melee" then scale=scale*totalTime/availableTime end
    model[stat]=0
    for school,rate in pairs(rates) do
        model[stat]=model[stat]+rate*scale
        if school~=stat then model[school]=rate*scale end
    end
end

local function physicalWeights(model,profile,known,class,spec,group)
    local meleeDelta,rangedDelta=0,0
    for _,channel in ipairs(profile.channels or {}) do
        local available,total=channel.base,channel.base
        if channel.stat=="BLOCK_VALUE" then
            -- Shield Slam also scales with block value regardless of incoming attacks.
            available=available*A.GearLogMix[spec].defenseExposure
        end
        for _,action in ipairs(channel) do
            total=total+action.yield
            if learnedRank(action.spell.ranks,known) then
                local factor=group and action.groupFactor or action.singleFactor
                available=available+action.yield*(A.GearLogMix[spec][action.name] or 1)*(factor or 1)
            end
        end
        local stat=channel.stat
        local before=model[stat]
        model[stat]=before*available/total
        local delta=model[stat]-before
        -- 14 AP contributes one weapon DPS before each attack's multiplier.
        if stat=="MAIN_DPS" or stat=="OFF_DPS" then
            meleeDelta=meleeDelta+delta/14
        elseif stat=="RANGED_DPS" then
            rangedDelta=rangedDelta+delta/14
        elseif stat=="RANGED_ATTACK_POWER" then
            rangedDelta=rangedDelta+delta
            model[stat]=before
        elseif stat=="ATTACK_POWER" then
            meleeDelta=meleeDelta+delta
            model[stat]=before
        elseif stat=="SPELL_POWER" and before>0 then
            for _,school in ipairs({"SHADOW_DAMAGE_DONE","FIRE_DAMAGE_DONE"}) do
                if model[school] then model[school]=model[school]*available/total end
            end
        end
    end
    if meleeDelta~=0 then
        model.ATTACK_POWER=model.ATTACK_POWER+meleeDelta
        model.STRENGTH=model.STRENGTH+(class=="ROGUE" and 1 or 2)*meleeDelta
        if class=="ROGUE" or spec=="feral_cat" then model.AGILITY=model.AGILITY+meleeDelta end
        if model.FERAL_ATTACK_POWER then model.FERAL_ATTACK_POWER=model.ATTACK_POWER end
    end
    if rangedDelta~=0 then
        model.ATTACK_POWER=model.ATTACK_POWER+rangedDelta
        model.RANGED_ATTACK_POWER=model.RANGED_ATTACK_POWER+rangedDelta
        model.AGILITY=model.AGILITY+2*rangedDelta
    end
end

-- Average threat on one of the three other enemies while establishing a four-mob pull.
-- White hits and attacks aimed only at the selected enemy cannot hold these targets.
local function secondaryThreatWeights(model,spec,profile,known,spells,multiplier)
    local mix=A.GearLogMix[spec.key]
    if spells then
        local scale=model.MAIN_DPS*(spells.righteousFury and multiplier and multiplier/1.33 or 1)
        local tick=consecrationTick[spells.consecration] or 0
        model.SPELL_POWER=spells.consecration and scale*consecrationCoeff or 0
        model.HOLY_DAMAGE_DONE=model.SPELL_POWER
        -- One tick per second. Each tick rolls spell hit and spell crit (1.5x).
        model.HIT_RATING=scale*tick/1000
        model.CRIT_RATING=scale*tick*0.5/1400
        model.MAIN_DPS,model.ATTACK_POWER=0,0
        model.EXPERTISE_RATING,model.ARMOR_PENETRATION_RATING,model.HASTE_RATING=0,0,0
    else
        local weaponShare,powerShare=0,0
        for _,channel in ipairs(profile.channels) do
            local secondary,total=0,channel.base
            for _,action in ipairs(channel) do
                total=total+action.yield
                local extra=(action.groupFactor or 1)-(action.singleFactor or 1)
                if extra>0 and learnedRank(action.spell.ranks,known) then
                    secondary=secondary+action.yield*(mix[action.name] or 1)*extra/3
                end
            end
            if channel.stat=="MAIN_DPS" then weaponShare=secondary/total end
            if channel.stat=="ATTACK_POWER" then powerShare=secondary/total end
            if channel.stat=="BLOCK_VALUE" then model.BLOCK_VALUE=model.BLOCK_VALUE*channel.base/total end
        end
        model.MAIN_DPS=model.MAIN_DPS*weaponShare
        model.ATTACK_POWER=model.ATTACK_POWER*powerShare+model.MAIN_DPS/14
        if model.FERAL_ATTACK_POWER then model.FERAL_ATTACK_POWER=model.ATTACK_POWER end
        local physicalShare=weaponShare+powerShare
        model.HIT_RATING=model.HIT_RATING*physicalShare
        model.CRIT_RATING=model.CRIT_RATING*physicalShare
        model.ARMOR_PENETRATION_RATING=model.ARMOR_PENETRATION_RATING*physicalShare
        -- Thunder Clap rolls spell hit; Swipe and Cleave can be dodged.
        model.EXPERTISE_RATING=model.EXPERTISE_RATING*(spec.key=="feral_bear" and powerShare or weaponShare)
        model.HASTE_RATING=model.HASTE_RATING*weaponShare
    end
    if model.BLOCK_VALUE then model.BLOCK_VALUE=model.BLOCK_VALUE*mix.defenseExposure end
    model.STRENGTH=2*model.ATTACK_POWER+0.05*(model.BLOCK_VALUE or 0)
end

local function scenarioWeights(state,spec,known,spells,multiplier,group)
    local model={}
    for stat,weight in pairs(levelWeights(spec,state.level)) do model[stat]=weight end
    local profile=A.GearSkillProfiles and A.GearSkillProfiles[spec.key]
    if group and spec.role=="tank" then
        secondaryThreatWeights(model,spec,profile,known,spells,multiplier)
    elseif profile then
        if profile.casts then castWeights(model,profile.casts,spec.role,known,A.GearLogMix[spec.key],group) end
        physicalWeights(model,profile,known,state.class,spec.key,group)
    elseif spells then
        local holy=holyWeight(spec.key,model,spells,multiplier,group and 4 or 1)
        model.SPELL_POWER,model.HOLY_DAMAGE_DONE=holy,holy
    end
    local exposure=A.GearLogMix[spec.key].defenseExposure
    if exposure then
        for _,stat in ipairs({"ARMOR","DODGE_RATING","PARRY_RATING","BLOCK_RATING"}) do
            if model[stat] then model[stat]=model[stat]*exposure end
        end
        if not group and spec.key=="prot_paladin" then model.BLOCK_VALUE=model.BLOCK_VALUE*exposure end
    end
    return model
end

-- Collected once per character/spec/level or spellbook change, never in an item tooltip.
function G.Snapshot(state)
    local spec=selectedSpec(state)
    local known=C_SpellBook and C_SpellBook.IsSpellKnown
    if not spec or state.clientVersion~="1.60.1" or not known then return end
    if G.snapshot and G.snapshot.spec==spec and G.snapshot.level==state.level and G.snapshot.build==state.clientBuild then
        return G.snapshot
    end
    if C_SpellBook.GetNumSpellBookSkillLines then
        if (C_SpellBook.GetNumSpellBookSkillLines() or 0)==0 then return end
    elseif not known(6603) then return end
    local snapshot={spec=spec,level=state.level,build=state.clientBuild}
    local spells,multiplier
    if spec.key=="prot_paladin" or spec.key=="retribution" then
        spells=G.PaladinSpells(state.clientVersion)
        if spec.role=="tank" then multiplier=G.HolyThreatMultiplier(state.clientBuild) end
    end
    local learned={}
    local function isKnown(id)
        if learned[id]==nil then learned[id]=known(id) or false end
        return learned[id]
    end
    local model=scenarioWeights(state,spec,isKnown,spells,multiplier,false)
    local group=scenarioWeights(state,spec,isKnown,spells,multiplier,true)
    snapshot.groupWeights=group
    if spec.key=="prot_paladin" and spells.consecration then
        -- The secondary-target model prices only these stats through Consecration.
        snapshot.consecrationWeights={SPELL_POWER=group.SPELL_POWER,HOLY_DAMAGE_DONE=group.HOLY_DAMAGE_DONE,
            HIT_RATING=group.HIT_RATING,CRIT_RATING=group.CRIT_RATING}
    end
    local signature={}
    for stat,weight in pairs(model) do signature[#signature+1]=stat.."="..string.format("%.6f,%.6f",weight,group[stat]) end
    table.sort(signature)
    snapshot.weights,snapshot.key=model,spec.key..":"..table.concat(signature,",")
    G.snapshot=snapshot
    return snapshot
end

function G.IsImprovement(upgrade)
    return not upgrade.lostShield and not upgrade.provisional and not upgrade.tradeoff and upgrade.delta>0
end

local function statValue(stats,stat)
    local value=stats["ITEM_MOD_"..stat.."_SHORT"] or 0
    if stat=="SPELL_POWER" then return value+(stats.ITEM_MOD_SPELL_DAMAGE_DONE_SHORT or 0) end
    if stat=="HEALING" then return (stats.ITEM_MOD_SPELL_HEALING_DONE_SHORT or 0)+(stats.ITEM_MOD_SPELL_POWER_SHORT or 0) end
    if stat=="ARMOR" then return stats.RESISTANCE0_NAME or value end
    return value
end

local function scoreItem(item,model,slot)
    if not item or not item.stats or not model then return end
    local stats=item.stats
    local dps=stats.ITEM_MOD_DAMAGE_PER_SECOND_SHORT or item.weaponDPS or 0
    local score=dps*(weaponWeight(item,model,slot) or 0)
    for stat,weight in pairs(model) do
        score=score+statValue(stats,stat)*weight
    end
    return math.floor(score*100+0.5)/100
end

local function missingWeapon(item,model,slot)
    return item and model and item.stats and weaponWeight(item,model,slot) and not (item.weaponDPS or item.stats.ITEM_MOD_DAMAGE_PER_SECOND_SHORT)
end

function G.Score(item,state,slot)
    local model,_,_,group,role=G.Model(state)
    return scoreItem(item,model,slot),missingWeapon(item,model,slot),scoreItem(item,group,slot),role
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
    local new,_,group=G.Score(candidate,state,slot)
    local old,_,oldGroup=G.Score(equipped,state,slot)
    if not equipped then old,oldGroup=0,0 end
    if not new or old==nil then return nil,"装备属性加载中" end
    return {delta=new-old,groupDelta=group and group-oldGroup,qualitative=true,label="属性评分变化"}
end

function G.Loadout(replacements,state,candidateSlot)
    local model,_,key,group,role=G.Model(state)
    local itemScore,groupScore
    local groupRemoved,groupAdded=0,0
    local after,removed,added,setUnknown={},0,0
    for slot,item in pairs(state.equipment) do
        if item.pending then return nil,"当前装备属性加载中" end
        if item.setUnknown then setUnknown=true end
        after[slot]=item
    end
    for slot,item in pairs(replacements) do
        if after[slot] then
            local score=scoreItem(after[slot],model,slot)
            if not score then return nil,"当前装备属性加载中" end
            removed=removed+score
            if group then groupRemoved=groupRemoved+scoreItem(after[slot],group,slot) end
        end
        if item~=false then
            local ok,reason=G.Usable(item,state)
            if not ok then return nil,reason end
            local score=scoreItem(item,model,slot)
            if not score then return nil,"候选装备属性加载中" end
            added=added+score
            local other=scoreItem(item,group,slot)
            if other then groupAdded=groupAdded+other end
            if slot==candidateSlot then itemScore,groupScore=score,other end
            if item.setUnknown then setUnknown=true end
            after[slot]=item
        else after[slot]=nil end
    end
    local cap=state.capabilities or {}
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
    local singleDelta=math.floor((added-removed)*100+0.5)/100
    local groupDelta=group and math.floor((groupAdded-groupRemoved)*100+0.5)/100
    -- The mean only orders alternatives. A mixed result always requires a choice.
    return {lostShield=lostShield,delta=group and (singleDelta+groupDelta)/2 or singleDelta,oldScore=removed,newScore=added,
        singleDelta=singleDelta,groupDelta=groupDelta,groupScore=group and (groupScore or groupAdded),role=role,
        tradeoff=groupDelta and singleDelta*groupDelta<0,
        itemScore=itemScore or added,slot=candidateSlot,replacements=replacements,provisional=missing,
        qualitative=true,notes=notes,label="属性评分变化"}
end

function G.Upgrade(candidate,state,bySlot)
    local ok,reason=G.Usable(candidate,state)
    if not ok then return nil,reason end
    local best,lastReason
    local function compare(replacements,slot)
        local result,why=G.Loadout(replacements,state,slot)
        if bySlot then bySlot[slot]=result or why end
        if not result then lastReason=why or lastReason;return end
        if best then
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
        compare(replacements,slot)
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
                        if supported==other then compare({[slot]=candidate,[other]=item},slot) end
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
        local upgrade=G.Loadout(replacements,state,slot)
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

local scenarioLabels={tank="综合",healer="治疗"}
function G.ScoreText(score,group,role,singleDelta,groupDelta)
    if not group then return string.format("基础评分 %.2f",score) end
    local label=scenarioLabels[role] or "输出"
    local singleText=string.format("单体%s %.2f",label,score)
    local groupText=string.format("%s%s %.2f",role=="tank" and "群拉" or "群体",label,group)
    if groupDelta then
        singleText=singleText..string.format("（%+.2f）",singleDelta)
        groupText=groupText..string.format("（%+.2f）",groupDelta)
    end
    return singleText.." · "..groupText
end

local function change(label,delta)
    local color=delta>0 and "78d973" or delta<0 and "eb6b61" or "a8adbd"
    return string.format("%s |cff%s%+.2f|r",label,color,delta)
end

function G.PairedText(item,state)
    local ring=item.equipLoc=="INVTYPE_FINGER"
    if not ring and item.equipLoc~="INVTYPE_TRINKET" then return end
    local bySlot={}
    local best,reason=G.Upgrade(item,state,bySlot)
    if not best and not next(bySlot) then return reason end
    local _,_,_,group,role=G.Model(state)
    local consecration=group and state.gearSnapshot.consecrationWeights
    local lines={}
    if best then lines[1]=G.ScoreText(best.itemScore,best.groupScore,role) end
    for i,slot in ipairs(G.Slots(item,state)) do
        local old=state.equipment[slot]
        local name=old and (old.name or old.link or ("#"..old.id)) or "空位"
        local row=bySlot[slot]
        local title=(ring and "戒指 " or "饰品 ")..i.." · "..name
        if type(row)~="table" then
            lines[#lines+1]=title.." · "..(row or reason)
        else
            if row==best and G.IsImprovement(row) and #row.notes==0 then
                title=title..(old and " · |cff78d973建议替换|r" or " · |cff78d973建议装备|r")
            end
            lines[#lines+1]=title
            local delta=change(group and "单体" or "评分",row.singleDelta)
            if group then
                delta=delta.." · "..change(role=="tank" and "群拉" or "群体",row.groupDelta)
                if consecration then
                    local diff=scoreItem(item,consecration,slot)-(scoreItem(old,consecration,slot) or 0)
                    delta=delta.." · "..change("奉献仇恨",diff)
                end
            end
            lines[#lines+1]=delta
            for _,note in ipairs(row.notes) do lines[#lines+1]=note end
        end
    end
    return table.concat(lines,"\n    ")
end

function G.UpgradeText(value,details)
    if type(details)=="table" and value.item then
        local pair=G.PairedText(value.item,details)
        if pair then return pair end
    end
    local upgrade=value.upgrade
    if upgrade.provisional then return "等待武器属性" end
    local verdict
    if upgrade.lostShield then verdict="保留盾牌"
    elseif upgrade.notes and #upgrade.notes>0 then verdict="特殊效果需确认"
    elseif upgrade.tradeoff then verdict=upgrade.singleDelta>0 and "单体提升，群体下降" or "群体提升，单体下降"
    elseif G.IsImprovement(upgrade) then verdict="建议换装"
    elseif upgrade.delta<0 then verdict="保留当前装备"
    else verdict="评分持平" end
    local text=G.ScoreText(upgrade.itemScore or upgrade.newScore,upgrade.groupScore,upgrade.role,upgrade.singleDelta,upgrade.groupDelta).." · "..verdict
    if details and upgrade.notes and #upgrade.notes>0 then
        text=text.."\n    "..table.concat(upgrade.notes,"\n    ")
    end
    return text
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

function G.BetterReward(value,best)
    if not best then return true end
    local a,b=value.upgrade,best.upgrade
    if a.delta~=b.delta then return a.delta>b.delta end
    if a.itemScore~=b.itemScore then return a.itemScore>b.itemScore end
    return value.item.id<best.item.id
end

function G.RewardTradeoff(best,choices)
    if not best or not best.upgrade.groupDelta then return false end
    local a=best.upgrade
    if a.tradeoff then return true end
    for _,choice in ipairs(choices) do
        local b=choice.upgrade
        if (a.singleDelta-b.singleDelta)*(a.groupDelta-b.groupDelta)<0 then return true end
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
    if id:match("^drop:") then
        local catalog=A.DungeonCatalog
        state=state or A.state
        if not state or not catalog or state.clientVersion~=catalog.version then return end
        if A.Endgame and id:match("^drop:run:") then return A.Endgame.RunSource(id) end
        if A.Endgame and id:match("^drop:end:") then return A.Endgame.Index()[id] end
        return catalog.loot and catalog.loot[id] or nil
    end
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
    if not G.IsImprovement(value.upgrade) and not value.upgrade.tradeoff and #(value.upgrade.notes or {})==0 then return false,"这件装备没有提升" end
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
    if source and source.run then
        A.char.gearTarget=A.Endgame.Remaining(source,state)
        if not A.char.gearTarget then A.char.gearBaseline=nil end
    elseif source then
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

function G.DungeonBenefits(d,state,data,items)
    local values={}
    for id,source in pairs(G.DungeonSources(state,d.instanceId)) do
        local value=(not items or items[source.itemId]) and G.Source(source,state,data)
        if value and not value.owned and (G.IsImprovement(value.upgrade) or value.upgrade.tradeoff or #(value.upgrade.notes or {})>0) then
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
    local rewardPending,rewardManual
    local choices={}
    for id,source in pairs(G.RewardSources(q)) do
        local value,_,item=G.Source(source,state,data)
        if source.choice then
            item=value and value.item or item
            if not item or item.pending or item.usable==nil or value and value.upgrade.provisional then rewardPending=true end
            if value and #value.upgrade.notes>0 then rewardManual=true end
            if value then
                choices[#choices+1]=value
                if G.BetterReward(value,choice.rewardPick) then choice.rewardPick=value end
            end
        end
        if value and not value.owned and (G.IsImprovement(value.upgrade) or value.upgrade.tradeoff or #(value.upgrade.notes or {})>0) then
            value.sourceId=id;choice.gearSources[id]=value
            if G.IsImprovement(value.upgrade) and #(value.upgrade.notes or {})==0 and
                (not choice.gear or value.upgrade.delta>choice.gear.upgrade.delta) then choice.gear=value end
        end
    end
    if rewardPending or rewardManual or G.RewardTradeoff(choice.rewardPick,choices) then choice.rewardPick=nil end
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
