"""Check: are Middle East & North Africa nature-access hotspots at -200% driven by ESA CCI sparse vegetation -> bare?

Co-author question (2026-11): MENA nature-access hotspots have a median relative change of -200% (half lost access
entirely); since the region is mostly desert, is that an artefact of ESA CCI reclassifying sparse vegetation
(classes 150-153) as bare areas (200-202) between 1992 and 2020?

For every MENA nature-access hotspot cell (100 km² grid, relative-change hotspots), this reads the ESA CCI 1992 and
2020 maps (300 m) inside the cell and reports the share of the cell's land in each transition group, separately for
cells at -200% (access lost entirely) and the other hotspot cells. A random sample of non-hotspot MENA cells is the
comparison.

Usage: .venv/bin/python analysis/mena_nature_access_check.py
Writes: outputs/tables/checks/mena_nature_access_lc_transitions.csv
"""
from pathlib import Path

import numpy as np
import pandas as pd
import pyogrio
import rasterio
from rasterio.features import geometry_mask
from rasterio.windows import from_bounds

ROOT = Path(__file__).resolve().parents[1]
LC = ROOT / "data" / "processed" / "dashboard" / "lc_src"


def group(c):
    g = np.full(c.shape, "other", dtype=object)
    g[(c >= 10) & (c <= 40)] = "cropland"
    g[((c >= 50) & (c <= 100)) | (c == 160) | (c == 170)] = "forest"
    g[(c == 110) | ((c >= 120) & (c <= 122)) | (c == 130)] = "shrub/grass"
    g[(c >= 150) & (c <= 153)] = "sparse"
    g[c == 180] = "wetland"
    g[c == 190] = "urban"
    g[(c >= 200) & (c <= 202)] = "bare"
    g[c == 210] = "water"
    g[c == 220] = "snow/ice"
    return g


hot = pyogrio.read_dataframe(ROOT / "data/processed/hotspots/pct/global/hotspots_global_pct.gpkg",
                             columns=["grid_fid", "region_wb", "Nature_Access"])
chg = pyogrio.read_dataframe(ROOT / "data/processed/10k_change_calc.gpkg",
                             columns=["grid_fid", "region_wb", "nature_access_pct_chg"])
mena_hot = hot[(hot.region_wb == "Middle East & North Africa") & (hot.Nature_Access == 1)].merge(
    chg[["grid_fid", "nature_access_pct_chg"]].drop_duplicates("grid_fid"), on="grid_fid", how="left")
mena_hot["set"] = np.where(mena_hot.nature_access_pct_chg <= -199.9, "hotspot, -200%", "hotspot, other")
rng = np.random.default_rng(1)
bg = chg[(chg.region_wb == "Middle East & North Africa") & ~chg.grid_fid.isin(mena_hot.grid_fid)]
bg = bg.iloc[rng.choice(len(bg), size=min(3000, len(bg)), replace=False)].copy()
bg["set"] = "non-hotspot sample"
cells = pd.concat([mena_hot[["grid_fid", "set", "geometry"]], bg[["grid_fid", "set", "geometry"]]])
cells = cells.set_crs(hot.crs, allow_override=True).to_crs("EPSG:4326") if cells.crs else cells

rows = []
with rasterio.open(LC / "esa_1992.tif") as r92, rasterio.open(LC / "esa_2020.tif") as r20:
    for gid, s, geom in zip(cells.grid_fid, cells["set"], cells.geometry):
        win = from_bounds(*geom.bounds, transform=r92.transform).round_offsets().round_lengths()
        a = r92.read(1, window=win); b = r20.read(1, window=win)
        m = geometry_mask([geom], out_shape=a.shape, transform=r92.window_transform(win), invert=True)
        a, b = a[m], b[m]
        land = (a != 210) & (a != 0)
        a, b = a[land], b[land]
        if a.size == 0:
            continue
        ga, gb = group(a), group(b)
        n = a.size
        rows.append(dict(grid_fid=gid, set=s,
                         sparse_to_bare=np.mean((ga == "sparse") & (gb == "bare")),
                         bare_to_sparse=np.mean((ga == "bare") & (gb == "sparse")),
                         shrubgrass_to_sparse_or_bare=np.mean((ga == "shrub/grass") & np.isin(gb, ["sparse", "bare"])),
                         natural_to_crop_or_urban=np.mean(np.isin(ga, ["sparse", "shrub/grass", "forest", "wetland"])
                                                          & np.isin(gb, ["cropland", "urban"])),
                         any_change=np.mean(a != b),
                         bare_1992=np.mean(ga == "bare"), sparse_1992=np.mean(ga == "sparse")))
df = pd.DataFrame(rows)
out = ROOT / "outputs" / "tables" / "checks" / "mena_nature_access_lc_transitions.csv"
out.parent.mkdir(parents=True, exist_ok=True)
df.to_csv(out, index=False)
cols = ["sparse_to_bare", "bare_to_sparse", "shrubgrass_to_sparse_or_bare", "natural_to_crop_or_urban", "any_change",
        "bare_1992", "sparse_1992"]
summ = df.groupby("set")[cols].mean().mul(100).round(1)
summ.insert(0, "cells", df.groupby("set").size())
print("Mean share of each cell's land (%), ESA CCI 1992 -> 2020")
print(summ.to_string())
dom = df.assign(dominant=df[["sparse_to_bare", "natural_to_crop_or_urban", "shrubgrass_to_sparse_or_bare"]].idxmax(axis=1))
print("\nCells at -200%: largest of the three transitions")
print(dom[dom.set == "hotspot, -200%"].dominant.value_counts(normalize=True).mul(100).round(1).to_string())
print("\nwrote", out)
