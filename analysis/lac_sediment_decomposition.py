"""Why the Latin America & Caribbean sediment export total fell while strong increases are widespread there.

Splits the region's 100 km² grid cells (Path B, data/processed/10k_change_calc.gpkg) by type of change in
sediment export (relative change >= +20%, > 0, < 0, <= -20%, none) and reports each group's share of cells,
its share of the region's 1992 sediment export, its median 1992 export, and its contribution to the change in
the regional total. Supports the Discussion 3.1 statement that strong increases occurred mostly where little
sediment was exported in 1992, while small decreases where most sediment originates outweighed them.

Grid-based, so the regional total change (about -2.1%) differs from the paper's native-pixel -1.4% (Path A);
use for the direction of the argument, not as numbers in the text.

Usage: .venv/bin/python analysis/lac_sediment_decomposition.py
"""
from pathlib import Path

import numpy as np
import pyogrio

ROOT = Path(__file__).resolve().parents[1]
df = pyogrio.read_dataframe(ROOT / "data" / "processed" / "10k_change_calc.gpkg",
                            columns=["region_wb", "sed_export_raw_1992", "sed_export_raw_2020", "sed_export_pct_chg"],
                            read_geometry=False)
d = df[df.region_wb == "Latin America & Caribbean"].dropna(subset=["sed_export_raw_1992", "sed_export_raw_2020"])
d = d[(d.sed_export_raw_1992 > 0) | (d.sed_export_raw_2020 > 0)]
spc = d.sed_export_pct_chg
d = d.assign(group=np.select([spc >= 20, spc <= -20, spc > 0, spc < 0],
                             ["strong increase", "strong decrease", "small increase", "small decrease"], "no change"),
             delta=d.sed_export_raw_2020 - d.sed_export_raw_1992)
t92, t20 = d.sed_export_raw_1992.sum(), d.sed_export_raw_2020.sum()
print(f"cells {len(d)}, regional total change {100 * (t20 - t92) / t92:.2f}%")
s = d.groupby("group").agg(cells=("group", "size"), base=("sed_export_raw_1992", "sum"),
                           change=("delta", "sum"), median_1992=("sed_export_raw_1992", "median"))
s["pct_cells"] = 100 * s.cells / len(d)
s["pct_of_1992_export"] = 100 * s.base / t92
s["change_pct_of_1992_total"] = 100 * s.change / t92
print(s[["pct_cells", "pct_of_1992_export", "median_1992", "change_pct_of_1992_total"]].round(2).to_string())
print(f"median 1992 export, all cells: {d.sed_export_raw_1992.median():.3f}")
