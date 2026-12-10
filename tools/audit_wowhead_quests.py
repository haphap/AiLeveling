#!/usr/bin/env python3
"""Check every quest ID in an audit_quest_positions.py export against Wowhead Forever."""
import argparse
import csv
import json
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen


def url(quest_id):
    return f"https://nether.wowhead.com/forever/tooltip/quest/{quest_id}?locale=0"


def read_result(quest_id, response):
    status, data = response["status"], response["data"]
    if status == 200 and isinstance(data.get("name"), str) and data["name"].strip():
        return status, data["name"]
    if status == 404 and data.get("error") in {"Entity not found", "ID is out of range"}:
        return status, data["error"]
    raise ValueError(f"Unexpected response for quest {quest_id}: HTTP {status}")


def check(quest_id, cache):
    path = cache / f"{quest_id}.json"
    if path.exists():
        return read_result(quest_id, json.loads(path.read_text(encoding="utf-8")))
    for attempt in range(3):
        try:
            request = Request(url(quest_id), headers={"User-Agent": "AiLeveling quest catalogue audit"})
            with urlopen(request, timeout=30) as reply:
                result = {"status": reply.status, "data": json.load(reply)}
        except HTTPError as error:
            if error.code == 404:
                result = {"status": 404, "data": json.load(error)}
            elif attempt < 2 and (error.code == 429 or 500 <= error.code < 600):
                wait = error.headers.get("Retry-After", "")
                time.sleep(int(wait) if wait.isdecimal() else 2 ** (attempt + 1))
                continue
            else:
                raise
        except (URLError, TimeoutError):
            if attempt == 2:
                raise
            time.sleep(2 ** (attempt + 1))
            continue
        entry = read_result(quest_id, result)
        # Keep the name or explicit miss. A local cache need not retain quest text.
        payload = {"name": entry[1]} if entry[0] == 200 else {"error": entry[1]}
        temp = path.with_suffix(".tmp")
        temp.write_text(json.dumps({"status": entry[0], "data": payload}, ensure_ascii=False), encoding="utf-8")
        temp.replace(path)
        return entry


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("positions", type=Path)
    parser.add_argument("cache", type=Path, help="Use a fresh directory for a new snapshot")
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    with args.positions.open(encoding="utf-8-sig", newline="") as src:
        quests = {int(r["任务编号"]): r["任务名"] for r in csv.DictReader(src)}
    if not quests:
        parser.error("The position export contains no quests")
    args.cache.mkdir(parents=True, exist_ok=True)
    ids = sorted(quests)
    with ThreadPoolExecutor(max_workers=4) as workers:
        results = list(workers.map(lambda i: check(i, args.cache), ids))
    with args.output.open("w", encoding="utf-8-sig", newline="") as dest:
        writer = csv.writer(dest)
        writer.writerow(["任务编号", "插件任务名", "Forever状态", "Wowhead英文名", "编号核对", "Wowhead来源"])
        for quest_id, (status, name) in zip(ids, results):
            found = status == 200
            link = f"https://www.wowhead.com/forever/quest={quest_id}" if found else url(quest_id)
            verdict = "已收录" if found else {"Entity not found": "Forever 未收录该编号", "ID is out of range": "超出 Forever 接口编号范围"}[name]
            writer.writerow([quest_id, quests[quest_id], status, name if found else "", verdict, link])
    print(f"{len(ids)} quests; {sum(status == 404 for status, _ in results)} without a Forever tooltip")


if __name__ == "__main__":
    main()
