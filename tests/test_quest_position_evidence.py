import csv
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


class QuestPositionEvidence(unittest.TestCase):
    def test_quest_identity_and_nonnavigable_points(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build = root / "refs" / "1.60.1.71309"
            build.mkdir(parents=True)
            spot = {"uiMap": 1, "mapX": .1, "mapY": .2}
            def put(name, value):
                (build / (name + ".json")).write_text(json.dumps(value))
            put("npcs", {"npcs": {"42": {"offers": {"17": {}}, "positions": [spot]}}})
            put("objectives", {"quests": {"17": {str(i): {"gains": 1, "sources": 1, "positions": [spot],
                                                       "type": "item", "required": 1} for i in (1, 2)}}})
            other = build.parent / "another-build"
            other.mkdir()
            (other / "objectives.json").write_text(json.dumps({"quests": {"17": {"3": {
                "gains": 1, "sources": 1, "positions": [spot], "type": "item", "required": 1}}}}))
            put("quests.enUS", {"quests": {"17": {"objectives": [{"objectId": 9, "type": "item", "amount": 1}] * 3}}})
            (root / "maps.lua").write_text("return {[1]={0,0,0,1000,1000}}")
            mode = root / "export"
            mode.mkdir()
            rows = [("accept", 0, "-", 0, "located", 0), ("objective", 1, "item", 9, "located", 1),
                    ("objective", 2, "item", 8, "located", 1), ("objective", 3, "item", 9, "located", 1), ("turnin", 0, "-", 0, "zone", 0)]
            with (mode / "Alliance-WARRIOR.tsv").open("w") as f:
                for phase,idx,kind,target,location,count in rows:
                    print(17, "任务", phase, idx, kind, target, location, 1, .1, .2, "npc", 42,
                          "-", "db", 1, count, sep="\t", file=f)
            tool = Path(__file__).resolve().parents[1] / "tools/audit_quest_positions.py"
            output = root / "report.csv"
            subprocess.run([sys.executable,tool,mode,mode,build.parent,root/"maps.lua",output], check=True, capture_output=True)
            with output.open(encoding="utf-8-sig") as f:
                results = {(r["阶段"],r["序号"]): r for r in csv.DictReader(f)}
            self.assertEqual(results["accept","0"]["证据分类"], "已交叉验证")
            self.assertEqual(results["objective","1"]["证据分类"], "已实证")
            self.assertEqual(results["objective","2"]["证据分类"], "推测或单一来源")
            self.assertEqual(results["objective","3"]["证据分类"], "推测或单一来源")
            self.assertEqual(results["turnin","0"]["X百分比"], "")
            recipe = root / "recipe.json"
            recipe.write_text(json.dumps({"exports": [{"persona": ["Alliance", "WARRIOR"]},
                                                       {"persona": ["Horde", "WARRIOR"]}]}))
            missing = subprocess.run([sys.executable, tool, mode, mode, build.parent, root/"maps.lua",
                                      output, "--recipe", recipe], capture_output=True, text=True)
            self.assertNotEqual(missing.returncode, 0)
            self.assertIn("完整配置", missing.stderr)
