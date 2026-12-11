#!/usr/bin/env python3
"""data/*.json dosyalarını doğrular.

1) JSON Şeması (data/schemas/<ad>.schema.json)
2) Şemanın yakalayamadığı mantık kontrolleri:
   - nöbet listesindeki eczane kimlikleri tanımlı mı, aynı gün iki kez var mı
   - tarife başlangıcı bitişten önce mi
   - vakitler gün içinde sıralı mı, aynı tarih iki kez var mı
   - kimlikler (id) tekil mi

Kullanım: python3 scripts/validate_data.py   (gereksinim: pip install jsonschema)
Hata varsa çıkış kodu 1 olur ve hatalar Türkçe listelenir.
"""
import json
import sys
from pathlib import Path

import jsonschema

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "data"
FILES = [
    "pharmacy", "prayer_times", "transport", "contacts", "announcements", "places", "history",
    "businesses", "social", "sea", "stories", "appearance", "events", "outages", "markets", "trips", "services",
    "app_config",
]

errors: list[str] = []


def err(file: str, msg: str) -> None:
    errors.append(f"{file}.json: {msg}")


def dupes(values):
    seen, out = set(), set()
    for v in values:
        (out if v in seen else seen).add(v)
    return sorted(out)


def check_pharmacy(d):
    ids = [p["id"] for p in d["pharmacies"]]
    for x in dupes(ids):
        err("pharmacy", f"eczane kimliği birden fazla kez tanımlı: {x}")
    for x in dupes([du["date"] for du in d["duties"]]):
        err("pharmacy", f"aynı nöbet günü iki kez yazılmış: {x}")
    known = set(ids)
    for du in d["duties"]:
        for pid in du["pharmacyIds"]:
            if pid not in known:
                err("pharmacy", f"{du['date']} nöbetinde tanımsız eczane kimliği: {pid}")


def check_prayer(d):
    order = ["imsak", "gunes", "ogle", "ikindi", "aksam", "yatsi"]
    for x in dupes([day["date"] for day in d["days"]]):
        err("prayer_times", f"aynı gün iki kez yazılmış: {x}")
    for day in d["days"]:
        times = [day[k] for k in order]
        if times != sorted(times):
            err("prayer_times", f"{day['date']}: vakitler sıralı değil {times}")


def check_transport(d):
    for x in dupes([r["id"] for r in d["routes"]]):
        err("transport", f"hat kimliği birden fazla kez tanımlı: {x}")
    for r in d["routes"]:
        for t in r["timetables"]:
            if t["validFrom"] > t["validTo"]:
                err("transport", f"{r['id']} / {t['name']}: başlangıç tarihi bitişten sonra")


def check_contacts(d):
    for x in dupes([c["id"] for c in d["categories"]]):
        err("contacts", f"kategori kimliği birden fazla kez tanımlı: {x}")


def check_announcements(d):
    for x in dupes([a["id"] for a in d["items"]]):
        err("announcements", f"duyuru kimliği birden fazla kez tanımlı: {x}")


def check_places(d):
    for x in dupes([p["id"] for p in d["places"]]):
        err("places", f"yer kimliği birden fazla kez tanımlı: {x}")


def check_history(d):
    for x in dupes([s["id"] for s in d["sections"]]):
        err("history", f"dönem kimliği birden fazla kez tanımlı: {x}")


def check_businesses(d):
    cat_ids = [c["id"] for c in d["categories"]]
    for x in dupes(cat_ids):
        err("businesses", f"kategori kimliği birden fazla kez tanımlı: {x}")
    for x in dupes([b["id"] for b in d["businesses"]]):
        err("businesses", f"işletme kimliği birden fazla kez tanımlı: {x}")
    known = set(cat_ids)
    for b in d["businesses"]:
        if b["categoryId"] not in known:
            err("businesses", f"{b['name']}: tanımsız kategori {b['categoryId']}")
        if ("latitude" in b) != ("longitude" in b):
            err("businesses", f"{b['name']}: enlem ve boylam birlikte girilmeli")


def check_social(d):
    pass


def check_stories(d):
    for x in dupes([s["id"] for s in d["stories"]]):
        err("stories", f"hikâye kimliği birden fazla kez tanımlı: {x}")
    for s in d["stories"]:
        if "startsAt" in s and "endsAt" in s and s["startsAt"] >= s["endsAt"]:
            err("stories", f"{s['title']}: bitiş başlangıçtan sonra olmalı")


def check_events(d):
    for x in dupes([e["id"] for e in d["events"]]):
        err("events", f"etkinlik kimliği birden fazla kez tanımlı: {x}")
    for e in d["events"]:
        if "endDate" in e and e["endDate"] < e["date"]:
            err("events", f"{e['title']}: bitiş günü başlangıçtan önce olamaz")
        if "endTime" in e and "startTime" not in e:
            err("events", f"{e['title']}: bitiş saati varsa başlangıç saati de girilmeli")
        if ("latitude" in e) != ("longitude" in e):
            err("events", f"{e['title']}: enlem ve boylam birlikte girilmeli")


def check_outages(d):
    for x in dupes([o["id"] for o in d["outages"]]):
        err("outages", f"kesinti kimliği birden fazla kez tanımlı: {x}")
    for o in d["outages"]:
        if "endsAt" in o and o["endsAt"] <= o["startsAt"]:
            err("outages", f"{o['id']}: bitiş başlangıçtan sonra olmalı")


def check_markets(d):
    for x in dupes([m["id"] for m in d["markets"]]):
        err("markets", f"pazar kimliği birden fazla kez tanımlı: {x}")
    for m in d["markets"]:
        if "endTime" in m and "startTime" in m and m["endTime"] <= m["startTime"]:
            err("markets", f"{m['name']}: bitiş saati başlangıçtan sonra olmalı")


def check_trips(d):
    for x in dupes([t["id"] for t in d["trips"]]):
        err("trips", f"rota kimliği birden fazla kez tanımlı: {x}")


SERVICE_TYPES = {"taksi", "atm", "otopark", "wc", "sarj", "akaryakit"}


def check_services(d):
    for x in dupes([p["id"] for p in d["points"]]):
        err("services", f"nokta kimliği birden fazla kez tanımlı: {x}")
    cats = [c["id"] for c in d.get("categories", [])]
    for x in dupes(cats):
        err("services", f"katman kimliği birden fazla kez tanımlı: {x}")
    for x in sorted(set(cats) & SERVICE_TYPES):
        err("services", f"katman kimliği hazır türle çakışıyor: {x}")
    known = SERVICE_TYPES | set(cats)
    for p in d["points"]:
        if p["type"] not in known:
            err("services", f"{p['id']}: bilinmeyen tür/katman: {p['type']}")


def check_sea(d):
    dates = [x["date"] for x in d["days"]]
    if dates != sorted(dates):
        err("sea", "günler tarihe göre sıralı olmalı")
    for x in dupes(dates):
        err("sea", f"aynı gün iki kez: {x}")


def check_app_config(d):
    def ver(v):
        return tuple(int(x) for x in v.split(".")) if v else None
    for plat in ("ios", "android"):
        p = d.get(plat) or {}
        lo, hi = ver(p.get("minVersion", "")), ver(p.get("latestVersion", ""))
        if lo and hi and lo > hi:
            err("app_config", f"{plat}: en düşük sürüm ({p['minVersion']}) güncel sürümden ({p['latestVersion']}) büyük olamaz")


CHECKS = {
    "pharmacy": check_pharmacy,
    "prayer_times": check_prayer,
    "transport": check_transport,
    "contacts": check_contacts,
    "announcements": check_announcements,
    "places": check_places,
    "history": check_history,
    "businesses": check_businesses,
    "social": check_social,
    "sea": check_sea,
    "stories": check_stories,
    "appearance": lambda d: None,
    "app_config": lambda d: check_app_config(d),
    "events": check_events,
    "outages": check_outages,
    "markets": check_markets,
    "trips": check_trips,
    "services": check_services,
}


def main() -> int:
    for name in FILES:
        path = DATA / f"{name}.json"
        try:
            doc = json.loads(path.read_text(encoding="utf-8"))
        except FileNotFoundError:
            err(name, "dosya bulunamadı")
            continue
        except json.JSONDecodeError as e:
            err(name, f"JSON yazım hatası, satır {e.lineno} sütun {e.colno}: {e.msg}")
            continue

        schema = json.loads((DATA / "schemas" / f"{name}.schema.json").read_text(encoding="utf-8"))
        validator = jsonschema.Draft202012Validator(
            schema, format_checker=jsonschema.FormatChecker()
        )
        schema_errors = sorted(validator.iter_errors(doc), key=lambda e: list(e.path))
        for e in schema_errors:
            where = "/".join(str(p) for p in e.path) or "(kök)"
            err(name, f"{where}: {e.message}")
        if schema_errors:
            continue

        CHECKS[name](doc["data"])
        if doc.get("isSample"):
            print(f"UYARI  {name}.json hâlâ ÖRNEK VERİ (isSample: true)")

    if errors:
        print("\nHATALAR:")
        for e in errors:
            print(f"  ✗ {e}")
        return 1
    print("\nTüm veri dosyaları geçerli ✓")
    return 0


if __name__ == "__main__":
    sys.exit(main())
