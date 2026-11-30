-- Forever 1.60.1 spellbook ranks. Magic coefficients are per second of casting and per target (including periodic ticks).
-- Data sources and the leveling reference mix are documented in docs/SOURCES.json.
local _, A = ...
local spells = {
    MortalStrike={ranks={12294, 21551, 21552, 21553}},
    Whirlwind={ranks={1680}},
    Cleave={ranks={845, 7369, 11608, 11609, 20569}},
    Bloodthirst={ranks={23881, 23892, 23893, 23894}},
    ShieldSlam={ranks={23922,23923,23924,23925}},
    ThunderClap={ranks={6343, 8198, 8204, 8205, 11580, 11581}},
    HolyLight={ranks={635, 639, 647, 1026, 1042, 3472, 10328, 10329, 25292}, coefficient=0.2856,
        healingRate={17.2, 33.2, 62, 114.8, 180.8, 258.4, 359.6, 486.8, 632}, manaRate={14, 24, 44, 76, 110, 146, 186, 232, 264}},
    FlashOfLight={ranks={19750, 19939, 19940, 19941, 19942, 19943}, coefficient=0.286,
        healingRate={30.67, 44, 67.33, 100.67, 148.67, 202}, manaRate={23.33, 33.33, 46.67, 60, 76.67, 93.33}},
    LightsVigil={ranks={1310911,1311590,1311595}, coefficient=0.143/1.5,
        healingRate={216,324.67,469.33}, manaRate={486.67,666.67,893.33}},
    HolyShock={ranks={1311606, 20473, 20929, 20930}, coefficient=0.286,
        healingRate={76, 104, 153.33, 213.33}, manaRate={106.67, 150, 183.33, 216.67}},
    Smite={ranks={585, 591, 598, 984, 1004, 6060, 10933, 10934}, coefficients={0.286, 0.2855, 0.2856, 0.2856, 0.2856, 0.2856, 0.2856, 0.2856}},
    MindBlast={ranks={8092, 8102, 8103, 8104, 8105, 8106, 10945, 10946, 10947}, coefficient=0.286},
    MindFlay={ranks={15407, 17311, 17312, 17313, 17314, 18807}, coefficient=0.167},
    ShadowWordPain={refreshSeconds=18, ranks={589, 594, 970, 992, 2767, 10892, 10893, 10894}, coefficient=0.8},
    LesserHeal={ranks={2050, 2052, 2053}, coefficients={0.286, 0.2855, 0.2856},
        healingRate={34, 47, 65.2}, manaRate={20, 22.5, 30}},
    Heal={ranks={2054, 2055, 6063, 6064}, coefficient=0.28567,
        healingRate={90, 125, 174.33, 217}, manaRate={51.67, 68.33, 85, 101.67}},
    GreaterHeal={ranks={2060, 10963, 10964, 10965, 25314}, coefficient=0.28567,
        healingRate={281.33, 366.33, 467.67, 594, 653.33}, manaRate={123.33, 151.67, 181.67, 218.33, 236.67}},
    FlashHeal={ranks={2061, 9472, 9473, 9474, 10915, 10916, 10917}, coefficient=0.286,
        healingRate={129.33, 166, 208, 255.33, 338, 429.33, 550}, manaRate={83.33, 103.33, 123.33, 143.33, 176.67, 210, 253.33}},
    PowerWordShield={ranks={17, 592, 600, 3747, 6065, 6066, 10898, 10899, 10900, 10901}, coefficient=0.06667,
        healingRate={29.33, 57.33, 102.67, 150.67, 194, 245.33, 313.33, 394, 499.33, 618.67}, manaRate={30, 53.33, 86.67, 116.67, 140, 166.67, 200, 236.67, 283.33, 333.33}},
    Penance={ranks={402174, 1240720, 1240721, 1316995}, coefficient=0.285,
        healingRate={189, 300, 402, 637.5}, manaRate={75, 110, 135, 192.5}},
    PrayerOfMending={ranks={401859,1240826,1240827}, coefficient=0.286,
        healingRate={114.67,198.67,275.33}, manaRate={140,203.33,260}},
    PrayerOfHealing={ranks={596, 996, 10960, 10961, 25316}, coefficient=0.09533,
        healingRate={59.33, 88.33, 133.67, 194.33, 216.33}, manaRate={136.67, 186.67, 256.67, 343.33, 356.67}},
    Renew={ranks={139, 6074, 6075, 6076, 6077, 6078, 10927, 10928, 10929, 25315}, coefficient=0.66667,
        healingRate={30, 50, 83.33, 106.67, 136.67, 180, 246.67, 340, 446.67, 553.33}, manaRate={20, 43.33, 70, 93.33, 113.33, 136.67, 166.67, 203.33, 243.33, 273.33}},
    Wrath={ranks={5176, 5177, 5178, 5179, 5180, 6780, 8905, 9912}, coefficients={0.286, 0.28588, 0.2855, 0.2855, 0.2855, 0.2855, 0.2855, 0.2855}},
    Moonfire={ranks={8921, 8924, 8925, 8926, 8927, 8928, 8929, 9833, 9834, 9835}, coefficients={0.36, 0.44667, 0.44667, 0.44667, 0.44667, 0.44667, 0.44667, 0.44667, 0.44667, 0.44667}},
    Starfire={ranks={2912, 8949, 8950, 8951, 9875, 9876, 25298}, coefficient=0.28571},
    Hurricane={ranks={16914, 17401, 17402}, coefficient=0.03},
    HealingTouch={ranks={5185, 5186, 5187, 5188, 5189, 6778, 8903, 9758, 9888, 9889, 25297}, coefficients={0.286, 0.2855, 0.2856, 0.28567, 0.28571, 0.28571, 0.28571, 0.28571, 0.28571, 0.28571, 0.28571},
        healingRate={29.33, 50, 80.4, 120.67, 156, 202, 256.57, 335.14, 433.14, 548.57, 666.29}, manaRate={16.67, 27.5, 44, 63.33, 80, 100, 121.43, 148.57, 180, 215.71, 240}},
    Rejuvenation={ranks={774, 1058, 1430, 2090, 2091, 3627, 8910, 9839, 9840, 9841, 25299}, coefficient=0.53333,
        healingRate={21.33, 32, 61.33, 85.33, 112, 136, 189.33, 250.67, 330.67, 429.33, 517.33}, manaRate={16.67, 26.67, 50, 70, 90, 106.67, 130, 156.67, 186.67, 223.33, 240}},
    Regrowth={ranks={8936, 8938, 8939, 8940, 8941, 9750, 9856, 9857, 9858}, coefficient=0.3915,
        healingRate={89, 159, 229.5, 302.5, 379, 490, 630.5, 804, 1007.5}, manaRate={35, 62.5, 85, 105, 125, 152.5, 185, 222.5, 262.5}},
    WildGrowth={ranks={408120, 1238214, 1238215}, coefficient=0.154,
        healingRate={93.33, 140, 226.33}, manaRate={183.33, 251.67, 350}},
    Claw={ranks={1082, 3029, 5201, 9849, 9850}},
    Shred={ranks={5221, 6800, 8992, 9829, 9830}},
    Maul={ranks={6807,6808,6809,8972,9745,9880,9881}},
    Swipe={ranks={779, 780, 769, 9754, 9908}},
    LightningBolt={ranks={403, 529, 548, 915, 943, 6041, 10391, 10392, 15207, 15208}, coefficients={0.286, 0.2855, 0.2856, 0.2856, 0.2856, 0.2856, 0.2856, 0.2856, 0.2856, 0.2856}},
    FireNova={ranks={408341,408342,408343,408344,408345}, coefficient=0.09533},
    MagmaTotem={ranks={8190,10585,10586,10587}, coefficient=0.22},
    ChainLightning={ranks={421, 930, 2860, 10605}, coefficient=0.2856},
    EarthShock={ranks={8042, 8044, 8045, 8046, 10412, 10413, 10414}, coefficient=0.25733},
    FlameShock={ranks={8050, 8052, 8053, 10447, 10448, 29228}, coefficient=0.40933},
    HealingWave={ranks={331, 332, 547, 913, 939, 959, 8005, 10395, 10396, 25357}, coefficients={0.286, 0.2855, 0.2856, 0.28567, 0.28567, 0.28567, 0.28567, 0.28567, 0.28567, 0.28567},
        healingRate={26, 35.5, 52.4, 85.33, 114, 161.33, 228.33, 324, 448, 538.33}, manaRate={16.67, 22.5, 32, 51.67, 66.67, 88.33, 113.33, 146.67, 186.67, 206.67}},
    LesserHealingWave={ranks={8004, 8008, 8010, 10466, 10467, 10468}, coefficient=0.286,
        healingRate={102, 149.33, 202.67, 284, 405.33, 546.67}, manaRate={70, 96.67, 123.33, 156.67, 203.33, 253.33}},
    ChainHeal={ranks={1064, 10622, 10623}, coefficient=0.2856,
        healingRate={100.4, 134, 196}, manaRate={104, 126, 162}},
    Stormstrike={ranks={17364}},
    WindfuryWeapon={ranks={8232, 8235, 10486, 16362}},
    Volley={ranks={1510,14294,14295}},
    MultiShot={ranks={2643}},
    AimedShot={ranks={19434, 20900, 20901, 20902, 20903, 20904}},
    CallPet={ranks={883}},
    ExplosiveTrap={ranks={13813, 14316, 14317}},
    SinisterStrike={ranks={1752, 1757, 1758, 1759, 1760, 8621, 11293, 11294}},
    Backstab={ranks={53, 2589, 2590, 2591, 8721, 11279, 11280, 11281, 25300}},
    Mutilate={ranks={399956, 1241582, 1241584}},
    BladeFlurry={ranks={13877}},
    Ambush={ranks={8676, 8724, 8725, 11267, 11268, 11269}},
    Hemorrhage={ranks={16511}},
    Fireball={ranks={133, 143, 145, 3140, 8400, 8401, 8402, 10148, 10149, 10150, 10151, 25306}, coefficients={0.286, 0.2855, 0.2856, 0.28567, 0.28571, 0.28571, 0.28571, 0.28571, 0.28571, 0.28571, 0.28571, 0.28571}},
    FireBlast={ranks={2136, 2137, 2138, 8412, 8413, 10197, 10199}, coefficient=0.286},
    Frostbolt={ranks={116, 205, 837, 7322, 8406, 8407, 8408, 10179, 10180, 10181, 25304}, coefficients={0.27133, 0.27167, 0.27136, 0.27154, 0.27133, 0.27133, 0.27133, 0.27133, 0.27133, 0.27133, 0.27133}},
    ArcaneBlast={ranks={400574, 1239696, 1239697, 1239699, 1239700}, coefficient=0.286},
    ArcaneMissiles={ranks={5143, 5144, 5145, 8416, 8417, 10211, 10212, 25345}, coefficient=0.286},
    ArcaneExplosion={ranks={1449, 8437, 8438, 8439, 10201, 10202}, coefficient=0.09533},
    ConeOfCold={ranks={120,8492,10159,10160,10161}, coefficient=0.086},
    Blizzard={ranks={10, 6141, 8427, 10185, 10186, 10187}, coefficient=0.042},
    Flamestrike={ranks={2120, 2121, 8422, 8423, 10215, 10216}, coefficient=0.095},
    ShadowBolt={ranks={686, 695, 705, 1088, 1106, 7641, 11659, 11660, 11661, 25307}, coefficients={0.28588, 0.28591, 0.28571, 0.28567, 0.28567, 0.28567, 0.28567, 0.28567, 0.28567, 0.28567}},
    Corruption={ranks={172, 6222, 6223, 7648, 11671, 11672, 25311}, coefficients={0.4, 0.5, 0.6, 0.6, 0.6, 0.6, 0.6}},
    Immolate={ranks={348, 707, 1094, 2941, 11665, 11667, 11668, 25309}, coefficient=0.425},
    BaneOfAgony={ranks={980, 1014, 6217, 11711, 11712, 11713}, coefficient=1.064},
    Hellfire={ranks={1949,11683,11684}, coefficient=0.022},
    RainOfFire={ranks={5740, 6219, 11677, 11678}, coefficient=0.0415},
    Conflagrate={ranks={1293817, 1293818, 17962, 18930, 18931, 18932}, coefficient=0.286},
    SummonDemon={ranks={688, 697, 712, 713, 691}},
}

spells.LightsVigil.requires=spells.HolyShock.ranks

-- Reference casting time before log calibration, with the effective number of targets
-- as the third field. Chain spells count the reduced bounce on a second target.
local function cast(name, school, time, targets)
    return {name=name, spell=spells[name], stat=school, time=time, targets=targets or 1}
end
local fire, frost, arcane = "FIRE_DAMAGE_DONE", "FROST_DAMAGE_DONE", "ARCANE_DAMAGE_DONE"
local nature, shadow, holy = "NATURE_DAMAGE_DONE", "SHADOW_DAMAGE_DONE", "HOLY_DAMAGE_DONE"
local heal = "HEALING"

-- For attacks, each term is the extra marginal yield relative to the base component
-- (e.g. two hits every ten seconds with a 2.5-second reference weapon).
-- Original yields include reference targets. Scale only the part attributable to that attack.
local function attack(name, yield, singleFactor, groupFactor)
    return {name=name, spell=spells[name], yield=yield, singleFactor=singleFactor, groupFactor=groupFactor}
end
local function channel(stat, base, ...)
    return {stat=stat, base=base, ...}
end
local main, off, ranged, ap = "MAIN_DPS", "OFF_DPS", "RANGED_DPS", "ATTACK_POWER"
local volley = attack("Volley", 0.03*14*6*2/60, 0.5, 2)
local trap = attack("ExplosiveTrap", 0.10*2*14/30, 0.5, 2)
local hunterPower = channel("RANGED_ATTACK_POWER", 1, attack("CallPet", 0.10), volley, trap)
local multiShot = attack("MultiShot", 2*2.8/10, 0.5, 1.5)
local bladeFlurry = attack("BladeFlurry", 15/120, 0, 1)
local cleave = attack("Cleave", 2.5/12, 0, 1)
local whirlwind = attack("Whirlwind", 2*2.5/10, 0.5, 2)

A.GearSkillProfiles = {
    arms={channels={channel(main,1,attack("MortalStrike",3.3/6),whirlwind,cleave)}},
    fury={channels={channel(main,1,whirlwind,cleave),channel(off,1,whirlwind),channel(ap,1,attack("Bloodthirst",0.45*14/6))}},
    prot_warrior={channels={channel(main,1,cleave),channel("BLOCK_VALUE",1,attack("ShieldSlam",2*2.5/6)),channel(ap,1,attack("ThunderClap",0.07*2*14/8,0.5,2))}},
    holy_paladin={casts={cast("HolyLight",heal,5),cast("FlashOfLight",heal,4),cast("HolyShock",heal,1),cast("LightsVigil",heal,0.25,2)}},
    discipline={casts={cast("LesserHeal",heal,1),cast("Heal",heal,1),cast("FlashHeal",heal,2),
        cast("PowerWordShield",heal,4),cast("Penance",heal,3),cast("PrayerOfHealing",heal,1,2),cast("Renew",heal,1),cast("PrayerOfMending",heal,1,2)}},
    holy_priest={casts={cast("LesserHeal",heal,1),cast("Heal",heal,1),cast("GreaterHeal",heal,4),
        cast("Renew",heal,2),cast("FlashHeal",heal,2),cast("PrayerOfHealing",heal,3,2),cast("PowerWordShield",heal,1),cast("PrayerOfMending",heal,1,2)}},
    shadow={casts={cast("Smite",holy,1),cast("MindBlast",shadow,3),cast("MindFlay",shadow,5),cast("ShadowWordPain",shadow,2)}},
    balance={casts={cast("Wrath",nature,3),cast("Starfire",arcane,5),cast("Moonfire",arcane,1),cast("Hurricane",nature,1,2)}},
    feral_cat={channels={channel(main,1,attack("Claw",1.4/5),attack("Shred",2/5)),channel(ap,1,attack("Swipe",0.03*2*14/3,0.5,1.5))}},
    feral_bear={channels={channel(main,1,attack("Maul",0.75*2.5/5)),channel(ap,1,attack("Swipe",0.03*2*14*1.75/3,0.5,1.5))}},
    resto_druid={casts={cast("HealingTouch",heal,4),cast("Rejuvenation",heal,3),cast("Regrowth",heal,2),cast("WildGrowth",heal,2,2)}},
    elemental={casts={cast("LightningBolt",nature,7),cast("ChainLightning",nature,2,1.7),cast("FireNova",fire,1,2),cast("MagmaTotem",fire,1,2),cast("FlameShock",fire,1)}},
    enhancement={channels={channel(main,1,attack("Stormstrike",2.5/10),attack("WindfuryWeapon",0.2*2))},
        casts={cast("EarthShock",nature,2),cast("FireNova",fire,1,2),cast("MagmaTotem",fire,1,2),cast("FlameShock",fire,1),cast("ChainLightning",nature,1,1.7)}},
    resto_shaman={casts={cast("HealingWave",heal,4),cast("LesserHealingWave",heal,3),cast("ChainHeal",heal,3,1.5)}},
    beast_mastery={channels={channel(ranged,1,multiShot),hunterPower}},
    marksmanship={channels={channel(ranged,1,attack("AimedShot",2.8/6),multiShot),hunterPower}},
    survival={channels={channel(ranged,1,multiShot),
        hunterPower}},
    assassination={channels={channel(main,1,attack("Backstab",1.5*1.7/6),attack("Mutilate",1.7/6),bladeFlurry),
        channel(off,1,attack("Mutilate",1.7/6),bladeFlurry)}},
    combat={channels={channel(main,1,attack("SinisterStrike",2.4/5),bladeFlurry),
        channel(off,1,bladeFlurry)}},
    subtlety={channels={channel(main,1,attack("Ambush",2.5*1.7/24),attack("Hemorrhage",2.4/5),
        attack("Backstab",1.5*1.7/8),bladeFlurry),channel(off,1,bladeFlurry)}},
    arcane={casts={cast("Fireball",fire,1),cast("ArcaneMissiles",arcane,5),cast("ArcaneBlast",arcane,5),cast("Blizzard",frost,1,2),cast("ArcaneExplosion",arcane,1,2)}},
    fire={casts={cast("Fireball",fire,7),cast("FireBlast",fire,1),cast("Blizzard",frost,1,2),cast("Flamestrike",fire,2,2),cast("ArcaneExplosion",arcane,1,2)}},
    frost={casts={cast("Fireball",fire,1),cast("Frostbolt",frost,8),cast("ConeOfCold",frost,1,2),cast("Blizzard",frost,2,2),cast("ArcaneExplosion",arcane,1,2)}},
    affliction={casts={cast("ShadowBolt",shadow,4),cast("Corruption",shadow,3),cast("BaneOfAgony",shadow,2),
        cast("Immolate",fire,1),cast("Hellfire",fire,1,2),cast("RainOfFire",fire,1,2)}},
    demonology={channels={channel("SPELL_POWER",1,attack("SummonDemon",0.10))},casts={cast("ShadowBolt",shadow,6),cast("Corruption",shadow,2),cast("Immolate",fire,2),cast("Hellfire",fire,1,2),cast("RainOfFire",fire,1,2)}},
    destruction={casts={cast("ShadowBolt",shadow,4),cast("Immolate",fire,3),cast("Conflagrate",fire,2),cast("Hellfire",fire,1,2),cast("RainOfFire",fire,2,2)}},
}
