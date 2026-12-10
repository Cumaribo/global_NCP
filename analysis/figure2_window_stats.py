"""Share of land with strong change in each Figure 2 window, for every service.

Figure 2 (scripts/mapping/make_native_change_insets.py) draws four windows of equal ground size:
4 degrees of latitude by the same distance in longitude (4 / cos(lat) degrees). This script reports,
for exactly those windows, the area-weighted share of native pixels with strong adverse and strong
favourable change (relative change of 20% or more), from the native aggregates written by
analysis/native_spc.py (band 3 = share strong adverse, band 4 = share strong favourable, band 5 = valid
pixels), weighted as in analysis/find_change_insets.py. Nitrogen export, sediment export and
pollination use the 0.05-degree aggregates; nature access the Eckert IV aggregate, whose block centres
are converted to lon/lat to test membership.

Check: with --check, the 4 x 4 degree ranking window for nitrogen export centred at 28S 63W must give
the 32.5% strong adverse share listed in outputs/tables/change_map_stats_native/inset_candidates.csv.

Usage: .venv/bin/python analysis/figure2_window_stats.py [--check]
Writes: outputs/tables/change_map_stats_native/figure2_windows.csv
"""
import sys
from pathlib import Path

import numpy as np
import pandas as pd
import rasterio
from rasterio.warp import transform as warp

ROOT = Path(__file__).resolve().parents[1]
NAT = ROOT / "data" / "processed" / "native_spc"
WINDOWS = [  # same as make_native_change_insets.py
    ("A", "Southern Amazon (Mato Grosso, Pará)", -11.0, -55.98),
    ("B", "Argentine Chaco", -28.0, -62.73),
    ("C", "Benin, Togo", 9.0, 2.02),
    ("D", "Northern Kazakhstan", 51.2, 75.6),
]
DEG = {"n_export": "n_export_agg_f18.tif", "sed_export": "sed_export_agg_f18.tif",
       "pollination": "pollination_agg_f18.tif"}
HALF = 2.0


def bounds(lat, lon, equal_ground=True):
    hx = HALF / np.cos(np.radians(lat)) if equal_ground else HALF
    return lon - hx, lat - HALF, lon + hx, lat + HALF


def shares_deg(f, b):
    with rasterio.open(NAT / f) as r:
        T = r.transform
        c0, c1 = int(np.floor((b[0] - T.c) / T.a)), int(np.ceil((b[2] - T.c) / T.a))
        r0, r1 = int(np.floor((b[3] - T.f) / T.e)), int(np.ceil((b[1] - T.f) / T.e))
        win = rasterio.windows.Window(c0, r0, c1 - c0, r1 - r0)
        adv, fav, n = (np.nan_to_num(r.read(i, window=win)) for i in (3, 4, 5))
    lat = T.f + (r0 + np.arange(n.shape[0]) + 0.5) * T.e
    lon = T.c + (c0 + np.arange(n.shape[1]) + 0.5) * T.a
    inside = ((lat >= b[1]) & (lat <= b[3]))[:, None] & ((lon >= b[0]) & (lon <= b[2]))[None, :]
    w = n * np.cos(np.radians(lat))[:, None] * inside
    return 100 * (adv * w).sum() / w.sum(), 100 * (fav * w).sum() / w.sum()


def shares_natacc(b):
    with rasterio.open(NAT / "nature_access_agg_f3.tif") as r:
        T, crs = r.transform, r.crs
        # read a generous projected window around the box, then test block centres in lon/lat
        xs, ys = warp("EPSG:4326", crs, [b[0], b[2], b[0], b[2], (b[0] + b[2]) / 2],
                      [b[1], b[1], b[3], b[3], b[3]])
        x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
        pad = 50000
        c0, c1 = int((x0 - pad - T.c) / T.a), int((x1 + pad - T.c) / T.a) + 1
        r0, r1 = int((T.f - (y1 + pad)) / -T.e), int((T.f - (y0 - pad)) / -T.e) + 1
        win = rasterio.windows.Window(c0, r0, c1 - c0, r1 - r0)
        adv, fav, n = (np.nan_to_num(r.read(i, window=win)) for i in (3, 4, 5))
    cx = T.c + (c0 + np.arange(n.shape[1]) + 0.5) * T.a
    cy = T.f + (r0 + np.arange(n.shape[0]) + 0.5) * T.e
    X, Y = np.meshgrid(cx, cy)
    lon, lat = warp(crs, "EPSG:4326", X.ravel(), Y.ravel())
    lon, lat = np.array(lon).reshape(X.shape), np.array(lat).reshape(X.shape)
    inside = (lon >= b[0]) & (lon <= b[2]) & (lat >= b[1]) & (lat <= b[3])
    w = n * inside   # equal-area blocks
    return 100 * (adv * w).sum() / w.sum(), 100 * (fav * w).sum() / w.sum()


if "--check" in sys.argv:
    a, f = shares_deg(DEG["n_export"], bounds(-28.0, -63.0, equal_ground=False))
    print(f"check n_export 28S 63W 4x4 deg: adverse {a:.1f}% (expected 32.5), favourable {f:.1f}% (expected 2.6)")
    sys.exit()

rows = []
for key, name, lat, lon in WINDOWS:
    b = bounds(lat, lon)
    for svc, f in DEG.items():
        a, fv = shares_deg(f, b)
        rows.append(dict(panel=key, area=name, service=svc, pct_strong_adverse=round(a, 1),
                         pct_strong_favourable=round(fv, 1)))
    a, fv = shares_natacc(b)
    rows.append(dict(panel=key, area=name, service="nature_access", pct_strong_adverse=round(a, 1),
                     pct_strong_favourable=round(fv, 1)))
df = pd.DataFrame(rows)
out = ROOT / "outputs" / "tables" / "change_map_stats_native" / "figure2_windows.csv"
df.to_csv(out, index=False)
print(df.pivot(index=["panel", "area"], columns="service",
               values=["pct_strong_adverse", "pct_strong_favourable"]).to_string())
print("wrote", out)
