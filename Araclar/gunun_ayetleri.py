#!/usr/bin/env python3
"""Günün ayeti seçkisini mealleriyle uygulama paketine yazar (docs/meal'den; metne dokunmaz).

meal_guncelle.py bitince kendisi çalıştırır. Seçki değişirse Arapça metin için uygulamanın
indirdiği kuran-v2.json (Tanzil, Uthmani) verilir: python3 Araclar/gunun_ayetleri.py kuran-v2.json
"""
import json, pathlib, re, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
MEAL = ROOT / "docs" / "meal"
OUT = ROOT / "Apps/NamazKilidi/NamazKilidi/gunun-ayetleri.json"

def main(arabic_path=None):
    core = ROOT / "Packages/KilitKit/Sources/KilitCore"
    swift = (core / "Extras.swift").read_text(encoding="utf-8")
    block = swift[swift.index("static let curated"):]
    keys = [(int(a), int(b)) for a, b in re.findall(r"\((\d+), (\d+)\)", block[:block.index("\n    ]")])]
    counts = next(m for f in core.glob("*.swift")
                  if (m := re.search(r"ayahCounts[^=]*=\s*\[([\d,\s]+)\]", f.read_text(encoding="utf-8"))))
    counts = [int(x) for x in counts.group(1).split(",") if x.strip()]
    assert len(counts) == 114 and sum(counts) == 6236
    at = {k: sum(counts[:k[0] - 1]) + k[1] - 1 for k in keys}
    name = lambda k: f"{k[0]}:{k[1]}"
    if arabic_path:
        rows = json.loads(pathlib.Path(arabic_path).read_text(encoding="utf-8"))
        assert all((rows[i]["surah"], rows[i]["number"]) == k for k, i in at.items())
        arabic = {name(k): rows[i]["arabic"] for k, i in at.items()}
    else:
        arabic = json.loads(OUT.read_text(encoding="utf-8"))["arabic"]
    assert set(arabic) == {name(k) for k in keys}, "Seçki değişmiş; Arapça dosyayı verin"
    packs = []
    for p in json.loads((MEAL / "index.json").read_text(encoding="utf-8")):
        f = json.loads((MEAL / p["file"]).read_text(encoding="utf-8"))
        packs.append({"pack": p, "lines": {name(k): f["lines"][i] for k, i in at.items()},
                      "noted": [name(k) for k in keys if name(k) in f["notes"]]})
        print(p["language"], len(keys) - len(packs[-1]["noted"]), "dipnotsuz ayet")
    OUT.write_text(json.dumps({"arabic": arabic, "meals": packs}, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(OUT.name, OUT.stat().st_size, "bayt")

if __name__ == "__main__":
    main(*sys.argv[1:2])
