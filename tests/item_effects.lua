return function(test,eq,F,A,plan)
local function fixture()
    local B={};for k,v in pairs(A) do B[k]=v end
    B.requestedItems={};B.char={}
    B.clientVersion,B.build,B.interface="1.60.1","70862",16001
    for _,f in ipairs({"Data/ItemEffects.lua","Items.lua","Planner/Gear.lua"}) do assert(loadfile(f))("AiLeveling",B) end
    return B,F.State()
end
local function native(run)
    local saved={}
    local names={"C_Item","C_PlayerInfo","C_TooltipInfo","C_Spell","C_SpellBook","Enum","ITEM_SPELL_TRIGGER_ONEQUIP",
        "TOOLTIP_ITEM_STAT_SPELL_POWER_INCREASE","TOOLTIP_ITEM_STAT_HOLY_DAMAGE_INCREASE","C_ClassTalents","C_Traits",
        "TooltipDataProcessor","TooltipUtil","GameTooltip","ShoppingTooltip1","ShoppingTooltip2"}
    for _,name in ipairs(names) do saved[name]=_G[name] end
    C_Item={GetItemInfo=function(id) return "物品",tostring(id),2,1,1,nil,nil,1,"INVTYPE_CHEST" end,
        GetItemStats=function() return {ITEM_MOD_STRENGTH_SHORT=5} end}
    C_PlayerInfo={CanUseItem=function() return true end}
    Enum={TooltipDataLineType={ItemSpellTriggerOnUse=44,ItemSpellTriggerOnEquip=45,ItemSpellTriggerOnProc=46}}
    C_TooltipInfo={GetHyperlink=function() return {dataInstanceID=9,lines={{type=45,leftText="装备：有一定几率获得额外攻击。"}}} end}
    C_Spell={GetSpellDescription=function(id) return "效果说明 #"..id end}
    local ok,err=pcall(run)
    for _,name in ipairs(names) do _G[name]=saved[name] end
    assert(ok,err)
end

test("角树柄的常驻法伤在防骑背包和交付奖励比较中只计一次",function() native(function()
    local B,s=fixture()
    assert(loadfile("QuestAssist.lua"))("AiLeveling",B)
    local raw={ITEM_MOD_STRENGTH_SHORT=6,ITEM_MOD_DAMAGE_PER_SECOND_SHORT=11.5}
    C_Item.GetItemInfo=function() return "角树柄","item:271664",2,33,0,nil,nil,1,"INVTYPE_WEAPON" end
    C_Item.GetItemStats=function() return raw end
    ITEM_SPELL_TRIGGER_ONEQUIP="装备："
    TOOLTIP_ITEM_STAT_SPELL_POWER_INCREASE="装备：提高法术和魔法效果所造成的伤害和治疗效果，最多%1$d点。"
    TOOLTIP_ITEM_STAT_HOLY_DAMAGE_INCREASE="装备：使神圣法术和效果所造成的伤害提高最多%1$d点。"
    local lines={{type=0,leftText="装备：提高所有法术和魔法效果所造成的伤害和治疗效果，最多26点。"}}
    C_TooltipInfo.GetHyperlink=function() return {lines=lines} end
    s.class,s.role,s.talentTree="PALADIN","DAMAGER",267
    local axe=B.Items:Read(271664)
    eq(B.Gear.Score(axe,s),89.93);eq(raw.ITEM_MOD_SPELL_POWER_SHORT,nil);eq(#axe.effects,0)
    raw.ITEM_MOD_SPELL_POWER_SHORT=26;raw.ITEM_MOD_SPELL_DAMAGE_DONE_SHORT=26
    eq(B.Gear.Score(B.Items:Read(271664),s),89.93)
    local strength={id=100,usable=true,equipLoc="INVTYPE_WEAPON",stats={ITEM_MOD_STRENGTH_SHORT=6,ITEM_MOD_DAMAGE_PER_SECOND_SHORT=11.5}}
    s.equipment={[16]=strength,[17]={id=101,equipLoc="INVTYPE_SHIELD",stats={ITEM_MOD_STAMINA_SHORT=5}}}
    local best=B.QuestAssist.CompareRewards({strength,axe},s)
    eq(best.index,2);eq(best.upgrade.replacements[17],nil)
    B.indexReady=true;B.Gear:ScanBagOffers(s)
    s.bags[axe.id]=1;s.bagEquipment={axe};B.Gear:ScanBagOffers(s)
    eq(B.Gear.BagUpgrade(s).item.id,axe.id)
    local twoHand=B.Gear.Upgrade({id=102,usable=true,equipLoc="INVTYPE_2HWEAPON",stats={ITEM_MOD_SPELL_POWER_SHORT=65}},s)
    assert(table.concat(twoHand.notes):find("失去格挡",1,true))
    raw={ITEM_MOD_FIRE_DAMAGE_DONE_SHORT=20,ITEM_MOD_SPELL_HEALING_DONE_SHORT=30}
    lines={{type=45,leftText="使神圣法术和效果所造成的伤害提高最多8点。"},
        {type=46,leftText="触发时增加26点法术强度"}}
    local holy=B.Items:Read(103);eq(B.Gear.Score(holy,s),8);eq(#holy.effects,1)
    s.role="TANK";eq(B.Gear.Score(axe,s),89.93)
    s.class="WARRIOR";eq(B.Gear.Score(axe,s),35.56)
end) end)

test("激流堡兜帽的命中等级进入防骑背包和奖励评分",function() native(function()
    local B,s=fixture()
    assert(loadfile("QuestAssist.lua"))("AiLeveling",B)
    local stats={
        [278567]={ITEM_MOD_STAMINA_SHORT=8,RESISTANCE0_NAME=152,ITEM_MOD_HIT_RATING_SHORT=5},
        [252456]={ITEM_MOD_STAMINA_SHORT=13,RESISTANCE0_NAME=84,ITEM_MOD_SPELL_POWER_SHORT=12},
    }
    C_Item.GetItemInfo=function(id)
        local hood=id==278567
        return hood and "激流堡兜帽" or "图腾师的皮头盔","item:"..id,hood and 2 or 3,hood and 39 or 30,0,nil,nil,1,"INVTYPE_HEAD"
    end
    C_Item.GetItemStats=function(link) return stats[tonumber(link:match("item:(%d+)"))] end
    C_TooltipInfo.GetHyperlink=function(link)
        return {lines={{type=0,leftText=link=="item:278567" and "+0.5% 命中几率" or "+12 法术强度"}}}
    end
    local hood,helm=B.Items:Read(278567),B.Items:Read(252456)
    s.class,s.role,s.level="PALADIN","TANK",39
    eq(math.floor(B.Gear.Score(hood,s)*100+0.5),1489)
    s.equipment={[1]=hood}
    local bag=B.Gear.Upgrade(helm,s)
    eq(math.floor(bag.delta*100+0.5),1179)
    s.role,s.talentTree="DAMAGER",267
    local reward,_,choices=B.QuestAssist.CompareRewards({hood,helm},s)
    eq(reward.index,2);eq(reward.upgrade.delta,bag.delta);eq(choices,nil)
end) end)

test("防骑单体与群体评分在背包、已装备和奖励中一致",function() native(function()
    local B,s=fixture()
    s.class,s.role,s.level="PALADIN","TANK",39
    s.clientVersion,s.clientBuild=B.clientVersion,"71139"
    local learned={[6603]=true,[20271]=true,[25780]=true,[20154]=true,[1311649]=true,[20116]=true,[2495]=true,[679]=true,[20925]=true}
    C_SpellBook={IsSpellKnown=function(id) return learned[id]==true end}
    B.Gear.snapshot=nil;s.gearSnapshot=B.Gear.Snapshot(s)
    local helm={id=252456,link="item:252456",instanceKey="0:2",usable=true,equipLoc="INVTYPE_HEAD",
        stats={ITEM_MOD_STAMINA_SHORT=13,RESISTANCE0_NAME=84,ITEM_MOD_SPELL_POWER_SHORT=12}}
    local hoodStats={ITEM_MOD_STAMINA_SHORT=8,RESISTANCE0_NAME=152,ITEM_MOD_HIT_RATING_SHORT=5}
    s.bagEquipment={helm};s.equipment={[1]={id=278567,equipLoc="INVTYPE_HEAD",stats=hoodStats}}
    B.UI,B.state,B.settings={},s,{}
    local post,link
    local lines={}
    local info={getterName="GetBagItem",getterArgs={0,2}}
    Enum.TooltipDataType={Item=0}
    TooltipDataProcessor={AddTooltipPostCall=function(kind,callback) eq(kind,0);post=callback end}
    TooltipUtil={GetDisplayedItem=function() return "装备",link end}
    GameTooltip={GetPrimaryTooltipInfo=function() return info end,GetProcessingTooltipInfo=function() return info end,
        IsForbidden=function() return false end,AddLine=function(_,text) lines[#lines+1]=text end}
    ShoppingTooltip1=setmetatable({},{__index=GameTooltip})
    ShoppingTooltip2=setmetatable({},{__index=GameTooltip})
    C_Item.GetItemInfoInstant=function(value) return tonumber(value:match("%d+")),nil,nil,"INVTYPE_HEAD" end
    C_Item.GetItemInfo=function(value) return "激流堡兜帽",value,2,39,0,nil,nil,1,"INVTYPE_HEAD" end
    C_Item.GetItemStats=function() return hoodStats end
    local scans=0
    C_TooltipInfo.GetHyperlink=function() scans=scans+1 end
    assert(loadfile("UI/Gear.lua"))("AiLeveling",B)
    local data={lines={{type=0,leftText="头部"}}}
    link=helm.link;post(GameTooltip,data)
    eq(#lines,3);assert(lines[2]:find("AILeveling · 防骑",1,true))
    assert(lines[3]:find("群拉综合 19.75（+8.31） · 建议换装",1,true));eq(s.role,"TANK")
    B.UI.tracker={gear={advice={}}}
    GameTooltip.GetOwner=function() return B.UI.tracker.gear end
    lines={};post(GameTooltip,data);eq(#lines,0)
    B.UI.tracker=nil
    -- The bag slot changed before the next character snapshot.
    link="item:278567";lines={};post(GameTooltip,data);assert(lines[3]:find("评分持平",1,true));eq(scans,0)
    local function ring(id,stamina)
        return {id=id,link="item:"..id,equipLoc="INVTYPE_FINGER",usable=true,stats={ITEM_MOD_STAMINA_SHORT=stamina}}
    end
    local candidate=ring(3,15);candidate.instanceKey="0:2"
    s.equipment={[11]=ring(1,10),[12]=ring(2,20)};s.bagEquipment={candidate};link=candidate.link;lines={}
    post(GameTooltip,data)
    local function plain() return (lines[3]:gsub("|cff%x%x%x%x%x%x",""):gsub("|r","")) end
    eq(#lines,3);assert(not lines[2]:find("均含",1,true))
    assert(plain():find("戒指 1 · item:1 · 建议替换\n    单体 +5.00 · 群拉 +5.00",1,true))
    assert(plain():find("戒指 2 · item:2\n    单体 -5.00 · 群拉 -5.00",1,true))
    s.equipment[11],s.equipment[12]=s.equipment[12],nil
    B.state=setmetatable({},{__index=s});lines={};post(GameTooltip,data)
    assert(plain():find("戒指 2 · 空位 · 建议装备\n    单体 +15.00 · 群拉 +15.00",1,true))
    -- A defensive ring improves the combined group score without gaining any threat.
    local black=ring(17713,6)
    black.name="黑石戒指";black.stats.ITEM_MOD_ATTACK_POWER_SHORT=20;black.stats.ITEM_MOD_HIT_RATING_SHORT=10
    candidate.stats={ITEM_MOD_STAMINA_SHORT=13,ITEM_MOD_DEFENSE_SKILL_RATING_SHORT=3}
    s.level=51;learned[20923]=true;s.gearSnapshot=B.Gear.Snapshot(s)
    s.equipment={[11]=black,[12]=ring(2,20)}
    B.state=s;lines={};post(GameTooltip,data)
    assert(plain():find("单体综合 16.00 · 群拉综合 16.00",1,true))
    assert(plain():find("戒指 1 · 黑石戒指\n    单体 -5.90 · 群拉 +7.15 · 奉献仇恨 -2.85",1,true),plain())
    assert(not plain():find("建议替换",1,true))
    eq(B.Gear.UpgradeText({item=candidate,upgrade=B.Gear.Upgrade(candidate,s)},s),lines[3]:sub(5))
    -- The same pair with no verified Holy threat multiplier (the photographed deltas).
    learned[25780]=false;B.Gear.snapshot=nil;s.gearSnapshot=B.Gear.Snapshot(s)
    lines={};post(GameTooltip,data)
    assert(plain():find("单体 -5.90 · 群拉 +8.50 · 奉献仇恨 -1.50",1,true),plain())
    learned[25780]=true;learned[20923]=nil
    candidate.equipLoc="INVTYPE_TRINKET";candidate.uniqueEquip=true
    local same=ring(3,10);same.uniqueEquip=true;same.equipLoc=candidate.equipLoc
    s.equipment={[13]=same,[14]=ring(4,8)};s.equipment[14].equipLoc=candidate.equipLoc
    B.state=setmetatable({},{__index=s});lines={};post(GameTooltip,data)
    assert(plain():find("饰品 1 · item:3 · 建议替换",1,true))
    assert(plain():find("饰品 2 · item:4 · 唯一装备冲突",1,true))
    -- The Daylight bag and comparison tooltips for Hand of Righteousness and Sword of Serenity.
    s.level=38;s.gearSnapshot=B.Gear.Snapshot(s)
    local mace={id=7721,link="item:7721",instanceKey="0:2",equipLoc="INVTYPE_WEAPONMAINHAND",classID=2,
        usable=false,requiredLevel=39,weaponDPS=19.8,stats={ITEM_MOD_STAMINA_SHORT=7,ITEM_MOD_SPIRIT_SHORT=8,
        ITEM_MOD_SPELL_HEALING_DONE_SHORT=94,ITEM_MOD_SPELL_DAMAGE_DONE_SHORT=31}}
    local sword={id=6829,link="item:6829",equipLoc="INVTYPE_WEAPON",classID=2,weaponDPS=30,
        stats={ITEM_MOD_STAMINA_SHORT=9,ITEM_MOD_SPIRIT_SHORT=4}}
    s.equipment={[16]=sword,[17]={id=101,equipLoc="INVTYPE_SHIELD",stats={}}};s.bagEquipment={mace}
    B.state=s;link=mace.link;lines={"BIS 评分"};post(GameTooltip,data)
    eq(lines[1],"BIS 评分");assert(lines[3]:find("AILeveling · 防骑 · 需39级",1,true))
    assert(lines[4]:find("单体综合 147.11",1,true));eq(#lines,4);eq(B.Gear.Upgrade(mace,s),nil)
    info={getterName="GetInventoryItem",getterArgs={"player",16}}
    link=sword.link;lines={};post(ShoppingTooltip1,data);assert(lines[3]:find("单体综合 169.50",1,true))
    lines={};post(GameTooltip,data);eq(#lines,3)
    info={getterName="GetHyperlink"};link=nil;lines={};post(ShoppingTooltip2,{hyperlink=sword.link,lines=data.lines})
    assert(lines[3]:find("单体综合 169.50",1,true))
    learned[20922]=true
    s.level=40;s.gearSnapshot=B.Gear.Snapshot(s);mace.usable=true;B.state=setmetatable({},{__index=s})
    info={getterName="GetBagItem",getterArgs={0,2}};link=mace.link;lines={};post(GameTooltip,data)
    assert(lines[3]:find("群拉综合 20.23（+11.23） · 群体提升，单体下降",1,true));eq(#lines,3)
    local swap=B.Gear.Upgrade(mace,s);eq(swap.singleDelta,-22.39);eq(swap.groupDelta,11.23);eq(#swap.notes,0)
    assert(loadfile("QuestAssist.lua"))("AiLeveling",B)
    sword.usable=true
    local chosen,_,choices=B.QuestAssist.CompareRewards({sword,mace},s)
    eq(chosen,nil);eq(#choices,2)
    local halfway={id=901,equipLoc=sword.equipLoc,usable=true,weaponDPS=27.5,stats=sword.stats}
    s.equipment[16]=halfway
    local mixed=B.Gear.Upgrade(mace,s)
    assert(mixed.singleDelta<0 and mixed.groupDelta>0 and not B.Gear.IsImprovement(mixed))
    assert(B.Gear.UpgradeText({upgrade=mixed}):find("群体提升，单体下降",1,true))
    -- Both beat an empty slot, but each wins a different scenario.
    s.equipment[16]=nil
    chosen,_,choices=B.QuestAssist.CompareRewards({mace,halfway},s)
    eq(chosen,nil);eq(#choices,2)
    s.equipment[16]=sword
    C_ClassTalents={GetActiveConfigID=function() return 1 end}
    C_Traits={GetNodeInfo=function(config,id) eq(config,1);eq(id,105334);return {activeRank=5,currentRank=1,maxRanks=5,activeEntry={entryID=130028}} end}
    B.Gear.snapshot=nil;s.gearSnapshot=B.Gear.Snapshot(s)
    eq(B.Gear.Score(mace,s),149.99)
    eq(select(3,B.Gear.Score(mace,s)),20.23)
    learned[20116],learned[20922]=false,false;B.Gear.snapshot=nil;s.gearSnapshot=B.Gear.Snapshot(s)
    eq(B.Gear.Score(mace,s),144.69)
    eq(B.Gear.UpgradeText({upgrade=B.Gear.Upgrade(mace,s)}),"单体综合 144.69（-24.81） · 群拉综合 7.00（-2.00） · 保留当前装备")
    s.equipment={[1]={id=51,equipLoc="INVTYPE_HEAD",stats={ITEM_MOD_STAMINA_SHORT=10}}}
    local armor={id=52,usable=true,equipLoc="INVTYPE_HEAD",stats={RESISTANCE0_NAME=1000}}
    local defensiveSwap=B.Gear.Upgrade(armor,s)
    eq(defensiveSwap.delta,9.31);assert(B.Gear.IsImprovement(defensiveSwap))
    local shield={id=53,usable=true,equipLoc="INVTYPE_SHIELD",stats={ITEM_MOD_BLOCK_VALUE_SHORT=15}}
    s.equipment={[17]={id=54,usable=true,equipLoc="INVTYPE_SHIELD",stats={}}}
    assert(B.Gear.IsImprovement(B.Gear.Upgrade(shield,s)))
    s.equipment={}
    chosen,_,choices=B.QuestAssist.CompareRewards({helm,{id=55,equipLoc="INVTYPE_HEAD",usable=true,
        stats={ITEM_MOD_STAMINA_SHORT=25}}},s)
    eq(chosen,nil);eq(#choices,2)
    C_Spell.GetSpellDescription=function() return "所有威胁提高33％，神圣伤害威胁提高60％" end
    eq(B.Gear.HolyThreatMultiplier(0),1.33*1.60)
    C_Spell.GetSpellDescription=function() return "" end
    eq(B.Gear.HolyThreatMultiplier(0),nil)
    B.settings.rewardAdvice=false;lines={};post(GameTooltip,data);eq(#lines,0)
end) end)

test("自动评分采用已应用的防护天赋，切换配置及手动选择生效",function() native(function()
    local B,s=fixture();assert(loadfile("Talents.lua"))("AiLeveling",B)
    local config,staged,spent,reads=1,false,15,0
    C_ClassTalents={GetActiveConfigID=function() return config end}
    C_Traits={ConfigHasStagedChanges=function() return staged end,GetConfigInfo=function() return {treeIDs={22}} end,
        GetGroupDisplayInfoByTreeID=function() return {{groupID=8,skillLineID=267},{groupID=7,skillLineID=184},{groupID=9,skillLineID=56}} end,
        GetGroupCurrencyInfo=function()
            reads=reads+1
            return {{traitNodeGroupID=7,currencyInfos={{spent=10}}},{traitNodeGroupID=8,currencyInfos={{spent=spent}}},{traitNodeGroupID=9,currencyInfos={{spent=0}}}}
        end}
    s.class="PALADIN";s.talentTree=B.Talents:MainTree();eq(select(3,B.Gear.Model(s)),"prot_paladin")
    eq(B.Talents:MainTree(),267);eq(reads,1)
    B.Talents.treeDirty=true;staged=true;spent=5;eq(B.Talents:MainTree(),267);eq(reads,1)
    staged=false;spent=10;eq(B.Talents:MainTree(),nil)
    config=2;spent=20;eq(B.Talents:MainTree(),267)
    s.role="HEALER";eq(select(3,B.Gear.Model(s)),"holy_paladin")
    s.role,s.damageStyle="DAMAGER","strength";eq(select(3,B.Gear.Model(s)),"strength")
end) end)

test("专精决定单系法伤、治疗与武器栏位的收益",function() native(function()
    local B,s=fixture()
    local function points(item) return math.floor(B.Gear.Score(item,s)*100+0.5) end
    s.class,s.level,s.talentTree="MAGE",60,8
    C_TooltipInfo.GetHyperlink=function() return {lines={
        {type=45,leftText="提高火焰法术和效果所造成的伤害，最多12点。"},
        {type=46,leftText="提高火焰法术和效果所造成的伤害，最多30点。"}}} end
    local fire=B.Items:Read(1)
    eq(points(fire),1152);s.talentTree=6;eq(points(fire),0)
    s.class,s.talentTree="WARLOCK",355
    local shadow={stats={ITEM_MOD_SHADOW_DAMAGE_DONE_SHORT=12}}
    eq(points(shadow),1092);s.talentTree=593;eq(points(shadow),960)
    s.class,s.talentTree="PRIEST",594
    local mixed={stats={ITEM_MOD_SPELL_POWER_SHORT=10,ITEM_MOD_SPELL_HEALING_DONE_SHORT=15}}
    eq(points(mixed),2500);s.talentTree=78;eq(points(mixed),1000)
    s.class,s.talentTree="ROGUE",38
    C_Item.GetItemInfo=function() return "短剑","item:2",2,30,1,nil,nil,1,"INVTYPE_WEAPON",nil,nil,2,15 end
    C_Item.GetItemStats=function() return {} end
    C_TooltipInfo.GetHyperlink=function() return {lines={{type=0,leftText="(每秒伤害10.0)"}}} end
    local sword=B.Items:Read(2);eq(sword.weaponDPS,10)
    eq(B.Gear.Score(sword,s,17),15);eq(points(sword),5310)
    s.equipment={[16]={id=3,equipLoc="INVTYPE_WEAPONMAINHAND",weaponDPS=12,stats={}}}
    s.bagEquipment={{id=4,usable=true,equipLoc="INVTYPE_SHIELD",stats={ITEM_MOD_AGILITY_SHORT=99}}}
    assert(B.Gear.Upgrade(sword,s).delta<0)
    s.class,s.talentTree="DRUID",134
    eq(select(3,B.Gear.Model(s)),"feral_cat")
    s.role="TANK";eq(select(3,B.Gear.Model(s)),"feral_bear")
    local strength={stats={ITEM_MOD_STRENGTH_SHORT=10,ITEM_MOD_ATTACK_POWER_SHORT=30}}
    eq(B.Gear.Score(strength,s),38)
    eq(B.Gear.Score({stats={ITEM_MOD_FERAL_ATTACK_POWER_SHORT=30}},s),21.9)
    s.class="WARRIOR";eq(B.Gear.Score(strength,s),23.2)
    s.class,s.level="DRUID",60
    eq(points({stats={ITEM_MOD_PARRY_RATING_SHORT=20,ITEM_MOD_BLOCK_RATING_SHORT=5}}),0)
    local old={id=5,link="item:5:old",equipLoc="INVTYPE_HEAD",stats={ITEM_MOD_AGILITY_SHORT=5},usable=true}
    local improved={id=5,link="item:5:new",equipLoc="INVTYPE_HEAD",stats={ITEM_MOD_AGILITY_SHORT=10},usable=true}
    s.equipment={[1]=old};s.bagEquipment={old};s.bags={[5]=1}
    B.indexReady=true;B.Gear:ScanBagOffers(s)
    s.bagEquipment[2]=improved;s.bags[5]=2;B.Gear:ScanBagOffers(s)
    eq(B.Gear.BagUpgrade(s).item.link,improved.link)
end) end)

test("28 个专精按已学技能更新同一装备评分",function() native(function()
    local B,s=fixture()
    local learned,all,reads={},false,0
    C_SpellBook={IsSpellKnown=function(id)
        reads=reads+1
        return all or id==6603 or learned[id]==true
    end}
    s.clientVersion,s.clientBuild,s.level=B.clientVersion,B.build,40
    local function refresh()
        B.Gear.snapshot=nil
        s.gearSnapshot=assert(B.Gear.Snapshot(s))
        return B.Gear.Model(s)
    end
    local n=0
    for class,specs in pairs(B.GearSpecs) do
        for _,spec in ipairs(specs) do
            n=n+1
            s.class,s.talentTree=class,spec.tree
            s.role=spec.role=="tank" and "TANK" or spec.role=="healer" and "HEALER" or "DAMAGER"
            all=false
            local starter,_,key=refresh()
            eq(key,spec.key)
            assert(next(B.GearLogMix[key]),key)
            local old=s.gearSnapshot
            all=true
            local trained,_,_,group,role=refresh()
            eq(role,spec.role);eq(group.STAMINA,trained.STAMINA)
            local differs=false
            assert(old.key~=s.gearSnapshot.key,spec.key)
            eq(starter.STAMINA,trained.STAMINA)
            if spec.role=="tank" then
                local factor=B.GearLogMix[key].defenseExposure
                assert(factor>0 and factor<1)
                eq(group.ARMOR,trained.ARMOR)
                eq(trained.ARMOR,spec.weights.ARMOR*factor)
                eq(trained.DODGE_RATING,spec.weights.DODGE_RATING*factor)
                eq(trained.STAMINA,spec.weights.STAMINA)
            end
            for stat,weight in pairs(trained) do
                assert(weight>=0 and weight<math.huge and group[stat]>=0 and group[stat]<math.huge,spec.key.." "..stat)
                if math.abs(weight-group[stat])>1e-8 then differs=true end
            end
            assert(differs,spec.key.." has identical fully trained scenarios")
            local readCount=reads
            eq(B.Gear.Snapshot(s),s.gearSnapshot)
            B.Gear.Score({stats={ITEM_MOD_STAMINA_SHORT=10}},s)
            eq(reads,readCount)
        end
    end
    eq(n,28)
    all=false
    s.class,s.talentTree,s.role="MAGE",6,"DAMAGER"
    learned={[133]=true}
    local fire={id=1,usable=true,equipLoc="INVTYPE_HEAD",stats={ITEM_MOD_FIRE_DAMAGE_DONE_SHORT=12}}
    local frost={id=2,usable=true,equipLoc="INVTYPE_HEAD",stats={ITEM_MOD_FROST_DAMAGE_DONE_SHORT=12}}
    refresh()
    eq(B.Gear.Score(frost,s),0)
    s.equipment={}
    eq(B.QuestAssist.CompareRewards({fire,frost},s).index,1)
    learned[10181]=true -- only the trained higher rank is exposed
    refresh()
    assert(B.Gear.Score(frost,s)>B.Gear.Score(fire,s))
    eq(B.Gear.Upgrade(frost,s).itemScore,B.Gear.Score(frost,s))
    eq(B.QuestAssist.CompareRewards({fire,frost},s).index,2)
    s.class,s.talentTree,s.role="WARRIOR",257,"TANK"
    learned={}
    local tank,_,_,baseGroup=refresh()
    learned[23922],learned[6343]=true,true
    local trained,_,_,group=refresh()
    assert(trained.BLOCK_VALUE>tank.BLOCK_VALUE and trained.ATTACK_POWER>tank.ATTACK_POWER)
    eq(trained.ARMOR,tank.ARMOR)
    eq(group.BLOCK_VALUE,baseGroup.BLOCK_VALUE);eq(group.MAIN_DPS,0)
    assert(group.ATTACK_POWER>0);eq(group.EXPERTISE_RATING,0)
    learned[845]=true
    group=select(4,refresh())
    assert(group.MAIN_DPS>0 and group.MAIN_DPS<trained.MAIN_DPS)
    s.class,s.talentTree,s.role="DRUID",134,"TANK"
    learned={[6807]=true}
    group=select(4,refresh())
    eq(group.MAIN_DPS,0);eq(group.ATTACK_POWER,0)
    learned[779]=true
    group=select(4,refresh())
    eq(group.MAIN_DPS,0);assert(group.ATTACK_POWER>0);eq(group.FERAL_ATTACK_POWER,group.ATTACK_POWER)
    s.class,s.talentTree,s.role="DRUID",134,"DAMAGER"
    learned={}
    local cat=refresh()
    learned[9830]=true
    trained=refresh()
    assert(trained.ATTACK_POWER>cat.ATTACK_POWER)
    eq(trained.FERAL_ATTACK_POWER,trained.ATTACK_POWER)
    s.class,s.talentTree,s.role="SHAMAN",374,"HEALER"
    learned={[331]=true}
    local first=refresh()
    learned[25357],learned[1064]=true,true
    local later=refresh()
    assert(later.MANA_REGENERATION>first.MANA_REGENERATION)
    eq(B.Gear.Score(frost,s),0)
    C_SpellBook.GetNumSpellBookSkillLines=function() return 0 end
    B.Gear.snapshot=nil;s.gearSnapshot=B.Gear.Snapshot(s)
    eq(s.gearSnapshot,nil);eq(B.Gear.Model(s).HEALING,1)
end) end)

test("原生装备后被动触发进入新旧装备效果比较且不重复附加数据库说明",function() native(function()
    local B,s=fixture();local c=B.Items:Read(11815)
    eq(#c.effects,1);eq(c.effects[1].kind,"equip");assert(c.effects[1].text:find("额外攻击",1,true))
    s.equipment={[5]=c}
    local plain={id=999,usable=true,equipLoc="INVTYPE_CHEST",stats={ITEM_MOD_STRENGTH_SHORT=6}}
    local r=B.Gear.Upgrade(plain,s);eq(r.delta,1);assert(r.notes[1]:find("失去",1,true));assert(r.notes[1]:find("额外攻击",1,true))
    s.equipment={[5]=plain};r=B.Gear.Upgrade(c,s);eq(r.delta,-1);assert(r.notes[1]:find("获得",1,true))
end) end)

test("固定被动属性须在原生属性完整出现才算已覆盖，评分不重复相加",function() native(function()
    local B,s=fixture();C_Item.GetItemStats=function() return {ITEM_MOD_SPIRIT_SHORT=16} end
    C_TooltipInfo.GetHyperlink=function() return {lines={{type=45,leftText="装备：精神提高16点。"}}} end
    local c=B.Items:Read(18470);eq(#c.effects,0);s.class="MAGE";s.damageStyle="caster";s.equipment={}
    eq(B.Gear.Score(c,s),6.4)
    C_Item.GetItemStats=function() return {ITEM_MOD_SPIRIT_SHORT=15} end
    c=B.Items:Read(18470);eq(#c.effects,1);assert(c.effects[1].text:find("精神",1,true))
    C_Item.GetItemStats=function() return {ITEM_MOD_SPIRIT_SHORT=16} end
    C_TooltipInfo.GetHyperlink=function() return {lines={{type=45,leftText="精神"},{type=45,leftText="另有未知效果"}}} end
    c=B.Items:Read(18470);eq(#c.effects,2)
end) end)

test("纯属性多条法术汇总核对，攻击与远程攻击属性分别处理",function() native(function()
    local B=fixture();local stats={ITEM_MOD_ATTACK_POWER_SHORT=42,ITEM_MOD_RANGED_ATTACK_POWER_SHORT=42}
    C_Item.GetItemStats=function() return stats end
    C_TooltipInfo.GetHyperlink=function() return {lines={{type=45,leftText="攻击强度"},{type=45,leftText="远程攻击强度"}}} end
    eq(#B.Items:Read(19120).effects,0)
    stats.ITEM_MOD_RANGED_ATTACK_POWER_SHORT=41;assert(#B.Items:Read(19120).effects>0)
end) end)

test("提示接口缺失或未列被动时从当前构建效果表保留说明，缺表关系保留未知",function() native(function()
    local B=fixture();C_TooltipInfo=nil
    local c=B.Items:Read(11815);eq(#c.effects,1);assert(c.effects[1].text:find("15600",1,true))
    c=B.Items:Read(167648);assert(c.effects[1].text:find("被动效果",1,true))
    C_TooltipInfo={GetHyperlink=function() return {lines={{type=0,leftText="物品名"}}} end}
    c=B.Items:Read(11815);eq(#c.effects,1)
    for _,key in ipairs({"clientVersion","interface"}) do
        local value=B[key];B[key]="other";eq(#B.Items:Read(11815).effects,0);B[key]=value
    end
end) end)

test("未知物品仍读取原生被动类型，不依赖固定库覆盖",function() native(function()
    local B=fixture();local c=B.Items:Read(999999);eq(c.effects[1].kind,"equip")
    C_TooltipInfo.GetHyperlink=function() return {lines={{type=45}}} end
    c=B.Items:Read(999999);eq(c.effects[1].text,"装备被动效果")
end) end)

test("被动说明异步加载保留法术身份并只跟踪本轮待加载文本",function() native(function()
    local B,s=fixture();C_TooltipInfo=nil;C_Spell.GetSpellDescription=function() return "" end
    local c=B.Items:Read(11815);assert(c.effects[1].text:find("15600",1,true));eq(B.Items.spellData[15600],true)
    C_Spell.GetSpellDescription=function() return "完整被动说明" end
    c=B.Items:Read(11815);assert(c.effects[1].text:find("完整被动说明",1,true));eq(B.Items.spellData[15600],nil)
    C_Spell.GetSpellDescription=function() error("尚未加载") end
    assert(B.Items:Read(11815));eq(B.Items.spellData[15600],true)
    s.equipment={};s.bagEntries={};B.Items:Snapshot(s);eq(next(B.Items.spellData),nil)
end) end)
test("群体被动即使本人的属性已有数值仍保留独立效果",function() native(function()
    local B=fixture();C_Item.GetItemStats=function() return {ITEM_MOD_SPIRIT_SHORT=4} end
    assert(B.ItemEffects.items[6182].complex);eq(#B.Items:Read(6182).effects,1)
end) end)

test("交任务时列出低属性被动奖励与普通提升的权衡，不直接选属性最高项",function() native(function()
    local B,s=fixture();assert(loadfile("QuestAssist.lua"))("AiLeveling",B)
    local quest,choices,link=GetQuestID,GetNumQuestChoices,GetQuestItemLink
    local first=11815;GetQuestID=function() return 42 end;GetNumQuestChoices=function() return 2 end
    GetQuestItemLink=function(_,i) return "item:"..(i==1 and first or 999) end
    C_Item.GetItemStats=function(value) return {ITEM_MOD_STRENGTH_SHORT=value:find("11815",1,true) and 1 or 6} end
    C_TooltipInfo.GetHyperlink=function(value)
        return {lines=value:find("11815",1,true) and {{type=45,leftText="装备：额外攻击"}} or {{type=0,leftText="普通装备"}}}
    end
    s.equipment={[5]={id=998,usable=true,equipLoc="INVTYPE_CHEST",stats={ITEM_MOD_STRENGTH_SHORT=5}}}
    B.state,B.settings=s,{};B.QuestAssist.rewardQuest=42
    local lines=table.concat(B.QuestAssist:RewardLines(),"\n")
    GetQuestID,GetNumQuestChoices,GetQuestItemLink=quest,choices,link
    assert(lines:find("额外攻击",1,true));assert(lines:find("第 1 项",1,true));assert(lines:find("第 2 项",1,true))
    assert(lines:find("基础评分 1.00",1,true));assert(lines:find("基础评分 6.00",1,true));assert(lines:find("交付奖励：悬停比较",1,true))
    local a=B.Items:Read(11815,"item:11815");local b=B.Items:Read(999,"item:999")
    local best,unknown,comparisons=B.QuestAssist.CompareRewards({a,b},s)
    eq(best,nil);eq(unknown,nil);eq(#comparisons,2)
    a.effects={};a.stats.ITEM_MOD_STRENGTH_SHORT=5
    best,unknown,comparisons=B.QuestAssist.CompareRewards({a,b},s);eq(best.index,2);eq(comparisons,nil)
end) end)
test("法术强度按伤害与治疗加成分别核对，不能用较低伤害值覆盖治疗效果",function() native(function()
    local B=fixture();local stats={ITEM_MOD_SPELL_POWER_SHORT=22}
    C_Item.GetItemStats=function() return stats end
    eq(B.ItemEffects.items[279863].stats.SPELL_DAMAGE_DONE,8)
    eq(B.ItemEffects.items[279863].stats.SPELL_HEALING_DONE,22)
    eq(#B.Items:Read(279863).effects,0)
    stats.ITEM_MOD_SPELL_POWER_SHORT=8;assert(#B.Items:Read(279863).effects>0)
end) end)
end
