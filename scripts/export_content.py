#!/usr/bin/env python3
"""Paneldeki (Supabase) güncel içerikleri uygulamayla gelen yedek kopyalara yazar.

Mağaza derlemesinden ÖNCE çalışır (codemagic.yaml). Böylece uygulama ilk kez
internetsiz açılsa bile ÖRNEK veri değil, panelde girilen gerçek bilgiler görünür.

  SUPABASE_URL=... SUPABASE_ANON_KEY=... python3 scripts/export_content.py

- Yalnızca herkese açık get_content(id) çağrılır (publishable anahtar; secret YOK).
- Belge yoksa, bozuksa, isSample=true ise ya da "ÖRNEK VERİ" içeriyorsa o dosyaya
  dokunulmaz ve uyarı yazılır.
- Hata olursa derleme DURMAZ (yedek kopya eskisi gibi kalır); --strict ile durur.
- Ardından `python3 scripts/validate_data.py` şemayla kontrol eder.
"""
from __future__ import annotations

import json
import os
import sys
import urllib.request
from pathlib import Path

DOCS = [
    "contacts", "announcements", "pharmacy", "transport", "places", "history",
    "businesses", "social", "stories", "appearance", "events", "outages",
    "markets", "trips", "services",
]
ROOT = Path(__file__).resolve().parent.parent
SAMPLE_MARKERS = ("ÖRNEK VERİ", "+900000000000")


def fetch(base: str, key: str, doc_id: str):
    req = urllib.request.Request(
        f"{base.rstrip('/')}/rest/v1/rpc/get_content",
        data=json.dumps({"p_id": doc_id}).encode(),
        headers={"apikey": key, "Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=30) as res:
        return json.loads(res.read().decode("utf-8"))


def main() -> int:
    strict = "--strict" in sys.argv
    base = os.environ.get("SUPABASE_URL", "")
    key = os.environ.get("SUPABASE_ANON_KEY", "")
    if not base.startswith("https://") or not key:
        print("SUPABASE_URL / SUPABASE_ANON_KEY yok; yedek kopyalar değiştirilmedi.")
        return 1 if strict else 0

    problems = 0
    for doc_id in DOCS:
        path = ROOT / "data" / f"{doc_id}.json"
        try:
            doc = fetch(base, key, doc_id)
        except Exception as e:  # noqa: BLE001
            print(f"! {doc_id}: indirilemedi ({e}); eski kopya kaldı")
            problems += 1
            continue
        if not isinstance(doc, dict) or doc.get("schemaVersion") != 1 or not isinstance(doc.get("data"), dict):
            print(f"- {doc_id}: panelde kayıt yok; eski kopya kaldı")
            continue
        text = json.dumps(doc, ensure_ascii=False)
        if doc.get("isSample") or any(m in text for m in SAMPLE_MARKERS):
            print(f"! {doc_id}: panelde hâlâ ÖRNEK veri var; eski kopya kaldı")
            problems += 1
            continue
        path.write_text(json.dumps(doc, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        print(f"✓ {doc_id}: panelden güncellendi ({doc.get('updatedAt', '?')})")

    return 1 if (strict and problems) else 0


if __name__ == "__main__":
    sys.exit(main())
