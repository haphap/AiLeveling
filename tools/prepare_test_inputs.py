#!/usr/bin/env python3
"""Restore the pinned data used by the Python integration tests in a clean checkout."""
import hashlib
import json
from pathlib import Path
import subprocess
from tempfile import NamedTemporaryFile
from zipfile import ZipFile

from audit_dungeon_admission import BUILD, PINS as ADMISSION
from audit_playable import INPUTS as PLAYABLE

ROOT = Path(__file__).resolve().parents[1]
DEPS = ROOT / ".dependencies"


def restore(path, data, digest):
    if hashlib.sha256(data).hexdigest() != digest:
        raise ValueError(f"Invalid fixture for {path}")
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.exists():
        if path.read_bytes() != data:
            raise ValueError(f"Existing test input differs: {path}")
        return
    with NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
        tmp.write(data)
    Path(tmp.name).replace(path)


def main():
    census = json.loads((ROOT / "docs/DUNGEON_COVERAGE.json").read_text())
    sources = {r["path"]: r["sha256"] for r in census["sources"]}
    exports = json.loads((ROOT / "docs/QUEST_LOCATION_RECIPE.json").read_text())["exports"]
    pins = {ROOT / path: digest for path, digest in sources.items()
            if path.startswith(".dependencies/") and not path.endswith(".json")}
    pins.update({ROOT / path: digest for path, digest in PLAYABLE.items() if path.endswith(".csv")})
    pins.update({DEPS / f"{name}-{BUILD}-{locale}.csv": digest
                 for name, (locale, digest) in ADMISSION.items()})
    with ZipFile(ROOT / "tests/fixtures/forever-70862.zip") as fixtures:
        for path, digest in pins.items():
            restore(path, fixtures.read(path.name), digest)
        for row in exports:
            restore(ROOT / row["file"], fixtures.read(row["sha256"] + ".tsv"), row["sha256"])

    # This upstream cache is several MB and already has a pinned public source.
    name, digest = next((p, h) for p, h in sources.items() if p.endswith("/quests.enUS.json"))
    path = ROOT / name
    url = ("https://raw.githubusercontent.com/JIVESCORP/eg-link-output-wowf/"
           f"30c3bb9c8e792208feab362357471603dc51e12e/data/wowf/{BUILD}/quests.enUS.json")
    data = path.read_bytes() if path.exists() else subprocess.check_output(
        ["curl", "--fail", "--silent", "--show-error", "--location", "--retry", "3",
         "--max-time", "60", url])
    restore(path, data, digest)
    manifest = ROOT / "dist/quest-locations-export.json"
    manifest.parent.mkdir(exist_ok=True)
    if manifest.exists():
        if json.loads(manifest.read_text()) != exports:
            raise ValueError(f"Existing export manifest differs: {manifest}")
    else:
        manifest.write_text(json.dumps(exports, ensure_ascii=False, indent=2) + "\n")


if __name__ == "__main__":
    main()
