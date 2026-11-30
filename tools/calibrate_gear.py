"""Regenerate the shipped Forever gear calibration from a dated Archon snapshot."""
import json
import re
import statistics
import subprocess
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
INCOMING = ROOT / "tools/data/gear-incoming-2026-11-30.jsonl"
SAMPLES = ROOT / "tools/data/gear-throughput-2026-11-30.jsonl"
OUT = ROOT / "Data/GearLogMix.lua"
HOLDOUT = "cathedral"
PRIOR_PARSES = 25  # One full ranking page of weight for the reference rotation.
SPEC = {"protection/warrior": "prot_warrior", "protection/paladin": "prot_paladin",
        "holy/paladin": "holy_paladin", "holy/priest": "holy_priest",
        "feral/druid": "feral_cat", "guardian/druid": "feral_bear",
        "restoration/druid": "resto_druid", "restoration/shaman": "resto_shaman"}
ALIASES = {"SwipeBear": "Swipe", "CurseofAgony": "BaneOfAgony"}
# Approximate occupied seconds per cast. Instants, traps and totems use the GCD.
OCCUPANCY = dict(Fireball=3.5, Frostbolt=3, Blizzard=8, Flamestrike=3, ArcaneBlast=2.5,
                 ArcaneMissiles=5, Hurricane=10, Wrath=2, Starfire=3.5, ShadowBolt=3,
                 Immolate=2, RainOfFire=8, MindFlay=3, Smite=2.5, LightningBolt=3,
                 ChainLightning=2.5, HolyLight=2.5, PrayerOfHealing=3, Heal=3, GreaterHeal=3,
                 LesserHeal=2.5, Penance=2, HealingWave=3, HealingTouch=3.5, Regrowth=2,
                 ChainHeal=2.5)
# Logged hits per full single-target cast. For mixed direct/periodic effects
# with ambiguous rank rows we retain the reference yield.
AREA_TICKS = dict(Blizzard=8, Hurricane=10, RainOfFire=4, MagmaTotem=10, WildGrowth=7,
                  ArcaneExplosion=1, ConeOfCold=1, FireNova=1, PrayerOfHealing=1,
                  LightsVigil=1, PrayerOfMending=1, ChainHeal=1, ChainLightning=1)
DOT_TICKS = dict(ShadowWordPain=6, Corruption=6, BaneOfAgony=12, Rejuvenation=4, Renew=5)
# Hits per second implicit in the reference physical yields in GearSkills.lua.
PHYSICAL = dict(Cleave=1/12, Whirlwind=2/10, MortalStrike=1/6, Bloodthirst=1/6,
                ThunderClap=2/8, ShieldSlam=1/6, Maul=1/5, Swipe=2/3, Claw=1/5,
                Shred=1/5, Stormstrike=1/10, WindfuryWeapon=.4/2.5, MultiShot=2/10,
                AimedShot=1/6, SinisterStrike=1/5, Hemorrhage=1/5, Backstab=1/6,
                Ambush=1/24, Mutilate=1/6, Volley=12/60, ExplosiveTrap=2/30)
CAST_RATES = {"Whirlwind": 1/10, "Cleave": 1/12, "ThunderClap": 1/8,
              "Swipe": 1/3, "MultiShot": 1/10, "Volley": 1/60, "ExplosiveTrap": 1/30}
HOLY = {"seal": ("SealofFury", "SealofRighteousness"), "command": ("SealsofCommand",),
        "judgement": ("JudgementofFury", "JudgementofRighteousness", "JudgementofCommand"),
        "consecration": ("Consecration",), "strike": ("HolyStrike",),
        "shield": ("HolyShield",), "exorcism": ("Exorcism",)}


def profiles():
    # Keep the prior and the list of applicable spells in one place.
    lua = """
local a={}
assert(loadfile("Data/GearSkills.lua"))("AiLeveling",a)
for spec,p in pairs(a.GearSkillProfiles) do
    for _,c in ipairs(p.casts or {}) do print(spec,c.name,c.time,c.targets) end
    for _,ch in ipairs(p.channels or {}) do
        for _,a in ipairs(ch) do print(spec,a.name) end
    end
end"""
    output = subprocess.check_output(["lua5.1", "-"], input=lua, text=True, cwd=ROOT)
    values = defaultdict(dict)
    for line in output.splitlines():
        spec, key, *cast = line.split()
        values[spec][key] = (*map(float, cast), 1.) if cast else (1.,)
    for spec, speed in (("prot_paladin", 2.5), ("retribution", 3.3)):
        values[spec] = dict(seal=(1/speed,), judgement=(.1,), consecration=(1.,), strike=(1/8,))
        if spec == "prot_paladin":
            values[spec]["shield"] = (.25,)
        else:
            values[spec].update(command=(7/60,), exorcism=(1/30,))
    return values


def observed(spec, rows, prior):
    families = defaultdict(list)
    for name, share, casts, cpm, hits, loss in rows:
        key = re.sub(r"[^A-Za-z0-9]", "", name)
        key = ALIASES.get(key, key)
        # English name joins are only used in this offline importer.
        families[key.lower()].append((share, casts or 0, hits or 0, loss))
    result = {}
    if spec in ("prot_paladin", "retribution"):
        white = sum(r[2] for r in families["melee"])
        if not white:
            return result
        for key in prior:
            hits = sum(r[2] for name in HOLY[key] for r in families[name.lower()])
            if key == "consecration":
                # Eight ticks per cast, with spell-power scaling on at most four targets.
                casts = sum(r[1] for r in families["consecration"])
                if casts and hits:
                    speed = 2.5 if spec == "prot_paladin" else 3.3
                    result[key] = (min(1, min(hits, 8*casts) / white / speed),)
            elif hits:
                result[key] = (hits / white / (2.5 if spec == "prot_paladin" else 3.3),)
        return result

    # Use high-CPM rows to minimize rounding error in the implied run duration.
    durations = sorted(((r[3], 60*r[2]/r[3]) for r in rows if r[2] and r[3]), reverse=True)
    seconds = statistics.median(t for _, t in durations[:3]) if durations else None
    cast_budget = sum(v[0] for v in prior.values() if len(v) > 1)
    occupied = {}
    for key, baseline in prior.items():
        if key == "Hellfire":
            # Its channel can damage the caster. Only the enemy effect is usable;
            # its trigger counts do not tell us how many channels were started.
            events = sum(r[2] for r in families["hellfireeffect"])
            if events and seconds:
                targets = min(4, events/seconds * cast_budget/baseline[0])
                result[key] = (baseline[0], targets, min(1, targets))
            continue
        ranks = families[key.lower()]
        if not ranks:
            continue
        if len(baseline) == 1:
            if key not in PHYSICAL or not seconds:
                continue
            if key == "Whirlwind":  # Off-hand trigger is another row with no casts.
                ranks = [r for r in ranks if r[1]]
            hits = sum(r[2] for r in ranks)
            casts = sum(r[1] for r in ranks)
            # Target multiplicity is applied by the scenario, separately from cast frequency.
            if key in CAST_RATES:
                if casts:
                    result[key] = (casts / seconds / CAST_RATES[key],)
                continue
            if key == "Mutilate":  # Both weapon channels use one strike per cast.
                hits = casts or hits/2
            if hits:
                rate = 1/8 if (spec, key) == ("subtlety", "Backstab") else PHYSICAL[key]
                result[key] = (hits / seconds / rate,)
            continue

        ranks = [r for r in ranks if r[1] > 0]
        casts = sum(r[1] for r in ranks)
        if not casts:
            continue
        events = sum(r[2] for r in ranks)/casts
        targets = baseline[1]
        if key in AREA_TICKS:
            targets = events/AREA_TICKS[key]
            if key in ("ChainHeal", "ChainLightning"):
                bounce = .5 if key == "ChainHeal" else .7
                targets = min(targets, 1) + bounce*min(1, max(0, targets-1)) + bounce**2*min(1, max(0, targets-2))
            elif key in ("WildGrowth", "PrayerOfHealing", "PrayerOfMending"):
                targets = min(5, targets)
        elif key in DOT_TICKS:
            targets = min(1, events/DOT_TICKS[key])
        single = min(1, targets)
        if spec in ("resto_druid", "resto_shaman", "holy_paladin", "holy_priest", "discipline"):
            # Shares are effective healing. Recover raw healing before pooling ranks.
            retained = [r for r in ranks if r[3] is not None and r[3] < 100]
            effective = sum(r[0] for r in retained)
            raw = sum(r[0]/(1 - r[3]/100) for r in retained)
            retention = effective/raw if raw else 1
            single *= retention
            targets = min(5, targets) * retention
        else:
            targets = min(4, targets)
        occupied[key] = casts*OCCUPANCY.get(key, 1.5), targets, single

    # Redistribute only the modeled time of spells visible in this cohort.
    budget = sum(prior[k][0] for k in occupied)
    used = sum(v[0] for v in occupied.values())
    for k, (time, targets, single) in occupied.items():
        result[k] = (budget*time/used, targets, single)
    return result


def fit(prior, groups, paladin):
    output = {}
    for key, base in prior.items():
        measured = [(n, row[key]) for n, row in groups if key in row]
        if not measured and not paladin:
            continue
        # Missing spells keep their time allocation in that dungeon. Weight yields
        # by occupied time, so independently averaged time and targets do not inflate AoE.
        if len(base) > 1:
            weights = [(PRIOR_PARSES, base)] + [(n, row.get(key, base)) for n, row in groups]
            time = sum(n*v[0] for n, v in weights)
            output[key] = (time/sum(n for n, _ in weights),
                           *(sum(n*v[0]*v[i] for n, v in weights)/time for i in (1, 2)))
        else:
            weights = [(PRIOR_PARSES, base)] + measured
            output[key] = (sum(n*v[0] for n, v in weights)/sum(n for n, _ in weights),)
    return output


# These damage events bypass armor and the ordinary melee avoidance/block table.
# Leave ambiguous same-name attacks and unlisted mechanics at their reference value.
SPELL_DAMAGE = {"Fireball", "Fire Shield", "Arcane Explosion", "Holy Smite", "Frostbolt",
                "Retribution Aura", "Lightning Bolt", "Shadow Bolt", "Shadow Word: Pain",
                "Acid Spit", "Acid Breath", "Electrified Net"}


def tank_exposure():
    train, check = defaultdict(list), {}
    for line in INCOMING.read_text().splitlines():
        slug, dungeon, count, rows = json.loads(line)
        exposure = 1 - sum(percent for name, percent in rows if name in SPELL_DAMAGE)/100
        assert 0 < exposure < 1
        if dungeon == HOLDOUT:
            check[SPEC[slug]] = exposure
        else:
            train[SPEC[slug]].append((count, exposure))
    assert set(train) == set(check) == {"prot_paladin", "prot_warrior", "feral_bear"}
    fitted = {}
    for spec, groups in train.items():
        fitted[spec] = (PRIOR_PARSES + sum(n*x for n, x in groups))/(PRIOR_PARSES + sum(n for n, _ in groups))
        print(f"{spec:17s} melee defense exposure {fitted[spec]:.3f} (Cathedral {check[spec]:.3f})")
    return fitted


def main():
    prior = profiles()
    train, check = defaultdict(list), {}
    for line in SAMPLES.read_text().splitlines():
        slug, dungeon, source, n, rows = json.loads(line)
        spec = SPEC.get(slug, slug.split("/")[0].replace("-", "_"))
        assert source.split("/")[0] == dungeon and n > 0
        obs = observed(spec, rows, prior[spec])
        if dungeon == HOLDOUT:
            check[spec] = obs
        else:
            train[spec].append((n, obs))
    assert len(train) == len(check) == len(prior) == 28
    lines = ["-- Generated by tools/calibrate_gear.py. Cast entries are occupied time, effective group targets and effective single targets.",
             "local _, A = ...", "A.GearLogMix = {"]
    exposure = tank_exposure()
    improved = 0
    for spec in sorted(prior):
        base = prior[spec]
        model = fit(base, train[spec], spec in ("prot_paladin", "retribution"))
        assert any(value != base[k] for k, value in model.items()), spec
        fields = [f"defenseExposure={exposure[spec]:.5f}"] if spec in exposure else []
        for k, value in sorted(model.items()):
            literal = ", ".join(f"{v:.5f}".rstrip("0").rstrip(".") for v in value)
            fields.append(k+"="+("{"+literal+"}" if len(value) > 1 else literal))
        lines.append("    "+spec+"={"+", ".join(fields)+"},")
        # Scale each observed ability to its own reference units; compare equal
        # weight abilities, then count specs, so a common class cannot dominate.
        obs = check[spec]
        def error(candidate):
            return statistics.mean(abs(candidate.get(k, base[k])[i]-v)/base[k][i]
                                   for k, values in obs.items() for i, v in enumerate(values))
        old, new = error(base), error(model)
        improved += new < old
        print(f"{spec:17s} {old:.3f} -> {new:.3f}")
    OUT.write_text("\n".join(lines+["}", ""]))
    print(f"Cathedral held out: lower normalized usage error for {improved}/{len(check)} specs")


if __name__ == "__main__":
    main()
