#!/usr/bin/env python3
"""Erdek açıkları deniz bilgisi → data/sea.json

Kaynak: E.U. Copernicus Marine Service (ücretsiz, ticari kullanıma izinli;
kaynak gösterilmesi şart). Hesap bilgileri GitHub secrets'ta:
  COPERNICUSMARINE_SERVICE_USERNAME / COPERNICUSMARINE_SERVICE_PASSWORD

  * Deniz suyu sıcaklığı: Karadeniz modelinin Marmara Denizi alt alanı
    (500 m çözünürlük), günlük ortalama, yüzey katmanı.
  * Dalga yüksekliği: Copernicus küresel dalga modeli (1/12°), 3 saatlik;
    Erdek günü (UTC+3) içindeki en yüksek ve ortalama belirgin dalga yüksekliği.
  * Saatlik (3 saatte bir) seri `hours`: dalga yüksekliği, geldiği yön, tepe
    periyodu (aynı dalga modeli) + ani rüzgâr (OpenWeather 5 gün/3 saat tahmini;
    OPENWEATHER_API_KEY yoksa atlanır). "Detaylı tahmin" ekranı bunu kullanır.

Kullanım:
  python3 scripts/fetch_sea.py            # data/sea.json yazar
  python3 scripts/fetch_sea.py --dry-run  # yalnızca ekrana yazar
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import math
import os
import sys

TARGET_LAT, TARGET_LON = 40.40, 27.78  # Erdek Körfezi (iskele açığı)
TZ = dt.timezone(dt.timedelta(hours=3))  # Türkiye, yıl boyu UTC+3

TEMP_DATASET = "cmems_mod_blk_phy-tem_anfc_mrm-500m_P1D-m"
TEMP_VAR = "thetao"
WAVE_DATASET = "cmems_mod_glo_wav_anfc_0.083deg_PT3H-i"
WAVE_VAR = "VHM0"
WAVE_DIR_VAR = "VMDR"  # ortalama dalga yönü (geldiği yön, derece)
WAVE_PERIOD_VAR = "VTPK"  # tepe periyodu (s)
OWM_URL = "https://api.openweathermap.org/data/2.5/forecast"
HOURS_DAYS = 5

OUT = os.path.join(os.path.dirname(__file__), "..", "data", "sea.json")
SOURCE = "E.U. Copernicus Marine Service Information"


def nearest_series(ds, var: str, box: float):
    """Hedefe en yakın, verisi olan (kara olmayan) hücrenin zaman serisi."""
    import numpy as np

    da = ds[var]
    if "depth" in da.dims:
        da = da.isel(depth=0)
    da = da.transpose("time", "latitude", "longitude")
    arr = np.asarray(da.values, dtype=float)  # tek seferde indir
    lats = np.asarray(da["latitude"].values, dtype=float)
    lons = np.asarray(da["longitude"].values, dtype=float)
    has_data = ~np.all(np.isnan(arr), axis=0)
    if not has_data.any():
        raise RuntimeError(f"{var}: ±{box}° içinde deniz hücresi yok")
    lat_grid, lon_grid = np.meshgrid(lats, lons, indexing="ij")
    dist = np.hypot(lat_grid - TARGET_LAT, (lon_grid - TARGET_LON) * math.cos(math.radians(TARGET_LAT)))
    dist[~has_data] = np.inf
    i, j = np.unravel_index(np.argmin(dist), dist.shape)
    print(f"{var}: en yakın hücre {lats[i]:.3f}N {lons[j]:.3f}E", file=sys.stderr)
    return da["time"].values, arr[:, i, j]


def to_local_date(t) -> str:
    import numpy as np

    ts = (t - np.datetime64("1970-01-01T00:00:00")) / np.timedelta64(1, "s")
    return dt.datetime.fromtimestamp(float(ts), tz=dt.timezone.utc).astimezone(TZ).date().isoformat()


def fetch(var: str, dataset: str, start: dt.datetime, end: dt.datetime, box: float, depth: bool):
    import copernicusmarine

    kwargs = dict(
        dataset_id=dataset,
        variables=[var],
        minimum_latitude=TARGET_LAT - box,
        maximum_latitude=TARGET_LAT + box,
        minimum_longitude=TARGET_LON - box,
        maximum_longitude=TARGET_LON + box,
        start_datetime=start.strftime("%Y-%m-%dT%H:%M:%S"),
        end_datetime=end.strftime("%Y-%m-%dT%H:%M:%S"),
    )
    if depth:
        kwargs.update(minimum_depth=0, maximum_depth=3)
    ds = copernicusmarine.open_dataset(**kwargs)
    return nearest_series(ds, var, box)


def to_local_iso(t) -> str:
    import numpy as np

    ts = (t - np.datetime64("1970-01-01T00:00:00")) / np.timedelta64(1, "s")
    return dt.datetime.fromtimestamp(float(ts), tz=dt.timezone.utc).astimezone(TZ).replace(microsecond=0).isoformat()


def fetch_gusts() -> dict[str, dict]:
    """OpenWeather 5 gün / 3 saat tahmini → {yerel ISO saat: {gustMs, windMs}}."""
    import urllib.parse
    import urllib.request

    key = os.environ.get("OPENWEATHER_API_KEY", "").strip()
    if not key:
        print("UYARI OPENWEATHER_API_KEY yok; ani rüzgâr atlandı", file=sys.stderr)
        return {}
    query = urllib.parse.urlencode({"lat": TARGET_LAT, "lon": TARGET_LON, "units": "metric", "appid": key})
    with urllib.request.urlopen(f"{OWM_URL}?{query}", timeout=30) as res:
        body = json.loads(res.read().decode("utf-8"))
    out: dict[str, dict] = {}
    for item in body.get("list", []):
        wind = item.get("wind") or {}
        when = dt.datetime.fromtimestamp(int(item["dt"]), tz=dt.timezone.utc).astimezone(TZ).isoformat()
        row = {}
        if isinstance(wind.get("gust"), (int, float)):
            row["gustMs"] = round(float(wind["gust"]), 1)
        if isinstance(wind.get("speed"), (int, float)):
            row["windMs"] = round(float(wind["speed"]), 1)
        if row:
            out[when] = row
    return out


def build(today: dt.date) -> dict:
    import numpy as np

    start = dt.datetime.combine(today - dt.timedelta(days=1), dt.time(0, 0))
    end = dt.datetime.combine(today + dt.timedelta(days=7), dt.time(0, 0))
    days: dict[str, dict] = {}
    errors = []

    try:
        times, values = fetch(TEMP_VAR, TEMP_DATASET, start, end, box=0.15, depth=True)
        for t, v in zip(times, values):
            if np.isnan(v):
                continue
            # Günlük ortalama: zaman damgası günün ortası (UTC) → tarih.
            date = str(np.datetime_as_string(t, unit="D"))
            days.setdefault(date, {})["waterTempC"] = round(float(v), 1)
    except Exception as e:  # noqa: BLE001
        errors.append(f"sıcaklık: {e}")

    try:
        times, values = fetch(WAVE_VAR, WAVE_DATASET, start, end, box=0.35, depth=False)
        per_day: dict[str, list[float]] = {}
        for t, v in zip(times, values):
            if np.isnan(v):
                continue
            per_day.setdefault(to_local_date(t), []).append(float(v))
        for date, hs in per_day.items():
            d = days.setdefault(date, {})
            d["waveHeightM"] = round(sum(hs) / len(hs), 1)
            d["waveMaxM"] = round(max(hs), 1)
    except Exception as e:  # noqa: BLE001
        errors.append(f"dalga: {e}")

    # 3 saatlik seri (Detaylı tahmin ekranı)
    hours: dict[str, dict] = {}
    for var, key, digits, box in (
        (WAVE_VAR, "waveHeightM", 1, 0.35),
        (WAVE_DIR_VAR, "waveFromDeg", 0, 0.35),
        (WAVE_PERIOD_VAR, "wavePeriodS", 1, 0.35),
    ):
        try:
            times, values = fetch(var, WAVE_DATASET, start, end, box=box, depth=False)
            for t, v in zip(times, values):
                if np.isnan(v):
                    continue
                value = round(float(v), digits)
                hours.setdefault(to_local_iso(t), {})[key] = int(value) % 360 if key == "waveFromDeg" else value
        except Exception as e:  # noqa: BLE001
            errors.append(f"{var}: {e}")
    try:
        for when, row in fetch_gusts().items():
            hours.setdefault(when, {}).update(row)
    except Exception as e:  # noqa: BLE001
        errors.append(f"ani rüzgâr: {e}")

    if not days:
        raise RuntimeError("Hiç veri alınamadı: " + "; ".join(errors))
    for e in errors:
        print(f"UYARI {e}", file=sys.stderr)

    first = today.isoformat()
    rows = [{"date": k, **v} for k, v in sorted(days.items()) if k >= first][:7]
    last = (today + dt.timedelta(days=HOURS_DAYS)).isoformat()
    hour_rows = [{"time": k, **v} for k, v in sorted(hours.items()) if first <= k[:10] < last][:48]
    return {
        "schemaVersion": 1,
        "isSample": False,
        "updatedAt": dt.datetime.now(TZ).replace(microsecond=0).isoformat(),
        "source": SOURCE,
        "data": {"location": "Erdek Körfezi", "days": rows, "hours": hour_rows},
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    doc = build(dt.datetime.now(TZ).date())
    text = json.dumps(doc, ensure_ascii=False, indent=2) + "\n"
    if args.dry_run:
        print(text)
        return 0
    with open(OUT, "w", encoding="utf-8") as f:
        f.write(text)
    print(f"{len(doc['data']['days'])} gün, {len(doc['data']['hours'])} saat yazıldı → data/sea.json")
    return 0


if __name__ == "__main__":
    sys.exit(main())
