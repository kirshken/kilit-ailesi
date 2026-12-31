#!/usr/bin/env python3
"""QuranEnc.com meallerini indirip docs/meal/ altına yazar.

Koşullar (quranenc.com): metin değiştirilmez, kaynak ve sürüm numarası gösterilir,
yeni sürüm çıkınca güncellenir. Metne ve dipnotlara bu betik de uygulama da dokunmaz.
Kullanım: python3 Araclar/meal_guncelle.py   (yalnızca sürümü değişenler iner)
"""
import json, pathlib, sys, time, urllib.request
from concurrent.futures import ThreadPoolExecutor

API = "https://quranenc.com/api/v1/translation"
OUT = pathlib.Path(__file__).resolve().parent.parent / "docs" / "meal"
# QuranEnc anahtarı, dil, ad, yayıncı notu
PACKS = [
    ("turkish_shahin", "tr", "Dr. Ali Özek ve diğerleri", "Rowwad Tercüme Merkezi gözetiminde geliştirilmiştir."),
    ("english_rwwad", "en", "Rowwad Translation Center", None),
    ("german_bubenheim", "de", "Frank Bubenheim, Nadeem Elyas", None),
    ("french_rashid", "fr", "Rachid Maach", None),
    ("spanish_garcia", "es", "Muhammad Isa García", None),
    ("indonesian_affairs", "id", "Kementerian Agama Republik Indonesia", "Dikembangkan di bawah pengawasan Rowwad Translation Center."),
    ("urdu_junagarhi", "ur", "محمد ابراہیم جوناگڑھی", "Rowwad Translation Center کی نگرانی میں تیار کیا گیا۔"),
    ("chinese_makin", "zh", "马坚", "在 Rowwad Translation Center 监督下修订。"),
]

def get(url):
    for i in range(6):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
            return json.load(urllib.request.urlopen(req, timeout=60))
        except Exception as e:
            err = e
            time.sleep(3 * (i + 1))
    raise err

versions = {t["key"]: t["version"] for t in get(f"{API}s/list")["translations"]}
index_path = OUT / "index.json"
old = {p["id"]: p for p in json.loads(index_path.read_text(encoding="utf-8"))}
index = []
for key, lang, name, note in PACKS:
    pid, version = key.replace("_", "-"), versions[key]
    path = OUT / f"{pid}.json"
    if not (path.exists() and old.get(pid, {}).get("version") == version):
        with ThreadPoolExecutor(3) as pool:
            suras = list(pool.map(lambda s: get(f"{API}/sura/{key}/{s}")["result"], range(1, 115)))
        rows = [a for s in suras for a in s]
        order = [(int(a["sura"]), int(a["aya"])) for a in rows]
        if len(rows) != 6236 or order != sorted(set(order)) or any(not a["translation"].strip() for a in rows):
            sys.exit(f"{key}: eksik ya da sırasız metin, yazılmadı")
        notes = {f"{a['sura']}:{a['aya']}": a["footnotes"] for a in rows if (a.get("footnotes") or "").strip()}
        path.write_text(json.dumps({"lines": [a["translation"] for a in rows], "notes": notes},
                                   ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
        print(f"{pid}: {old.get(pid, {}).get('version', 'yok')} -> {version}, {len(notes)} dipnotlu ayet")
    index.append({k: v for k, v in dict(id=pid, language=lang, name=name, note=note, source="QuranEnc.com",
                                        version=version, file=path.name, bytes=path.stat().st_size).items() if v is not None})
index_path.write_text(json.dumps(index, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
print(len(index), "meal hazır")

# Uygulamayla gelen günün ayeti mealleri de aynı sürümde kalsın.
import gunun_ayetleri
gunun_ayetleri.main()
