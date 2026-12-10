"""Compare every distinct manual/automatic replay position against independent Forever observations.

Pass directories of TSV exports from check_quest_markers.lua (one file per persona),
the per-build npcs/objectives/quests.enUS JSON exports from eg-link-output-wowf,
and a HereBeDragons map geometry table (map ID -> instance, left, top, width, height).
This checks locations. Neither a quest description nor a nearby NPC proves eligibility.
"""
import argparse
import csv
import json
import math
import re
from collections import Counter, defaultdict
from pathlib import Path


def positions(record):
    return {(p["uiMap"], p["mapX"], p["mapY"]) for p in record.get("positions", [])
            if all(p.get(k) is not None for k in ("uiMap", "mapX", "mapY"))}


def references(root):
    contacts, gains, definitions = defaultdict(set), defaultdict(set), defaultdict(set)
    for path in sorted(root.glob("*/*.json")):
        if path.name not in {"npcs.json", "objectives.json", "quests.enUS.json"}:
            continue
        data = json.loads(path.read_text())
        if path.name == "npcs.json":
            for group, kind in (("npcs", "npc"), ("objects", "object")):
                for entity, record in data.get(group, {}).items():
                    for field, phase in (("offers", "accept"), ("takes", "turnin")):
                        for quest in record.get(field, {}):
                            contacts[quest, phase, kind, entity].update(positions(record))
        elif path.name == "objectives.json":
            for quest, goals in data["quests"].items():
                for idx, goal in goals.items():
                    if goal.get("gains") and goal.get("sources"):
                        gains[quest, idx, goal.get("type"), str(goal.get("required"))].update(positions(goal))
        else:
            for quest, desc in data["quests"].items():
                for idx, goal in enumerate(desc.get("objectives", []), 1):
                    definitions[quest, str(idx)].add((goal.get("type"), str(goal.get("objectId")), str(goal.get("amount"))))
    if not all((contacts, gains, definitions)):
        raise ValueError("缺少 NPC、目标进度或任务目标定义资料")
    return contacts, gains, definitions


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for arg in ("automatic", "manual", "observations", "geometry", "output"):
        parser.add_argument(arg, type=Path)
    args = parser.parse_args()
    scales = {int(i): list(map(float, v.split(",")))[3:5] for i, v in
              re.findall(r"\[(\d+)\]\s*=\s*\{([^}]+)\}", args.geometry.read_text())}
    if not scales:
        parser.error("无法读取地图比例")
    offers, gains, defs = references(args.observations)
    variants = defaultdict(lambda: defaultdict(list))
    files = sorted(p.name for p in args.automatic.glob("*.tsv"))
    if not files or files != sorted(p.name for p in args.manual.glob("*.tsv")):
        parser.error("自动和指定查找需要成对的配置导出")
    stages = None
    for mode, directory in (("自动", args.automatic), ("指定查找", args.manual)):
        for name in files:
            seen = set()
            with (directory / name).open() as f:
                for row in csv.reader(f, delimiter="\t", quoting=csv.QUOTE_NONE):
                    q, title, phase, idx, kind, target, loc, m, x, y, ek, eid, _, origin, _, count = row
                    key = (q, phase, idx, kind, target)
                    if key in seen:
                        raise ValueError(f"重复步骤 {name} {key}")
                    seen.add(key)
                    variants[key][title, mode, loc, m, x, y, ek, eid, origin, count].append(name[:-4])
            if stages is not None and seen != stages:
                raise ValueError(f"配置覆盖不完整 {name}")
            stages = seen
    results = Counter()
    with args.output.open("w", encoding="utf-8-sig", newline="") as f:
        out = csv.writer(f)
        out.writerow("任务编号 任务名 阶段 序号 目标类型 目标编号 模式 配置 定位 地图 X百分比 Y百分比 实体类型 实体编号 数据来源 证据分类 核对结果 最近样本距离码".split())
        for key, choices in sorted(variants.items(), key=lambda kv: (int(kv[0][0]),kv[0][1],int(kv[0][2]))):
            q, phase, idx, kind, target = key
            for (title, mode, loc, m, x, y, ek, eid, origin, count), personas in choices.items():
                m, x, y = int(m), float(x), float(y)
                tp = {"npc": "monster", "item": "item", "object": "object"}.get(kind)
                if phase == "objective":
                    pts = gains.get((q,idx,tp,count), ()) if defs.get((q,idx)) == {(tp,target,count)} else ()
                else:
                    pts = offers.get((q,phase,ek,eid), ())
                dist = None
                if loc in ("zone", "areaId", "unknown"):
                    tier, why = "缺失或冲突", "此步骤没有独立导航点"
                elif not pts or m not in scales:
                    tier, why = "推测或单一来源", "无匹配位置样本" if not pts else "缺地图比例"
                else:
                    w, h = scales[m]
                    dist = min((math.hypot((px-x)*w, (py-y)*h) for pm,px,py in pts if pm==m), default=None)
                    if dist is None or dist > 75:
                        tier, why = "缺失或冲突", "样本在其他地图" if dist is None else "附近75码无匹配样本"
                    elif phase == "objective":
                        tier, why = "已实证", "该目标有玩家进度记录落在75码内"
                    else:
                        tier, why = "已交叉验证", "任务发布或交付关系及同一实体位置分别有记录"
                results[tier] += 1
                out.writerow([q,title,phase,idx,kind,target,mode," ".join(personas),loc,m,
                              round(100*x,3) if loc in ("located","approximate","spawnArea") else "",
                              round(100*y,3) if loc in ("located","approximate","spawnArea") else "",ek,eid,origin,tier,why,
                              "" if dist is None else round(dist,1)])
    print(f"{len({k[0] for k in variants})} 个任务，{len(variants)} 个步骤，{len(files)} 组配置 × 2 种模式")
    print(dict(results))


if __name__ == "__main__":
    main()
