# vendor/ — snapshots of the canonical source data

These two files are COPIES (snapshots) of the canonical sources, so the
GitHub repo (which is just this `standalone/` folder) is self-contained
and builds on a macOS runner that has no `../files/` folder.

- `gaujing.dict.yaml` — copy of `../files/jiuxing.dict.yaml`
  (the 九形 code table; 24,246 entries, 3-digit codes).
- `associate_data.lua` — copy of `../files/lua/associate_data.lua`
  (關聯字 data; 5,712 first-characters).

The canonical sources live in the goal folder (`../files/`). The
converter (`tools/convert_dict.py`) prefers the canonical files when
they exist and falls back to these snapshots.

**When the canonical dictionary changes** (a code fix, a new character,
a weight change), re-copy the changed file(s) here AND re-run the
converter, so the repo snapshot and the generated JSON stay in sync:
```
cp ../files/jiuxing.dict.yaml vendor/gaujing.dict.yaml
cp ../files/lua/associate_data.lua vendor/
python3 tools/convert_dict.py
```

Do NOT hand-edit the snapshots, and do NOT regenerate the dictionary
from `gen_q9.py` — that would lose manual fixes (成 dual code 220/740,
嘅 boost, 為/爲 order, Cantonese re-weighting).
