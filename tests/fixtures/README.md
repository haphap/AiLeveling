# Forever 1.60.1.70862 audit inputs

Run `python3 tools/prepare_test_inputs.py` from a clean checkout, then
`python3 -m unittest discover -s tests -p 'test_*.py'`. The preparation
step restores the audit inputs under `.dependencies/` and writes the
18-persona export manifest under `dist/`. It fetches the pinned Efficient
Games quest cache if absent. Existing inputs must match their recorded hashes.

The ZIP contains the fixed client tables, the QuestieDB dungeon map/alias
export, and one numeric quest-location TSV per distinct export hash. Sources
and hashes are recorded in `docs/DUNGEON_COVERAGE.json`,
`docs/DUNGEON_ADMISSION.json`, `docs/PLAYABLE_COVERAGE.json`, and
`docs/QUEST_LOCATION_RECIPE.json`. Each ZIP entry uses the original filename,
except that the two location exports use their SHA-256 followed by `.tsv`.
The build excludes this test data from the add-on.

The HTML fixture contains the two race/class tables from Blizzard's
[Forever playable character announcement](https://wow.blizzard.cn/news/24304075/index.html).
The playable coverage tests use the full pinned announcement when available.
