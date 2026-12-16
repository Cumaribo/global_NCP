"""Coastal risk figure (Figure 3 of the paper draft): existing locator map + six zooms (make_coastal_risk_zooms.R)
with an added panel H: mean coastal risk change by World Bank region, placed in the empty space under the locator map.
Inputs: outputs/plots/maps/coastal_risk_change_zooms.png, outputs/plots/output_plots_diff/region_wb_map_data.csv
Output: outputs/plots/maps/coastal_risk_change_zooms_with_regions.png
Run: .venv/bin/python analysis/plot_figure_coastal_with_regions.py
"""
import numpy as np, pandas as pd, matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib import font_manager as fm
fm.fontManager.addfont('/System/Library/Fonts/Supplemental/Arial.ttf'); fm.fontManager.addfont('/System/Library/Fonts/Supplemental/Arial Bold.ttf')
plt.rcParams['font.family'] = 'Arial'
from PIL import Image

SRC = 'outputs/plots/maps/coastal_risk_change_zooms.png'
OUT = 'outputs/plots/maps/coastal_risk_change_zooms_with_regions.png'
r = pd.read_csv('outputs/plots/output_plots_diff/region_wb_map_data.csv')
d = r[r.service == 'C_Risk'].sort_values('region_wb')
ORANGE, TEAL = '#F07D00', '#009191'
im = Image.open(SRC).convert('RGB'); W, H = im.size
DPI = 300
x0, x1, y0, y1 = 170, 2500, 1960, 2620          # empty area under the locator map (pixels of the 4800x2850 original)
fig = plt.figure(figsize=((x1 - x0) / DPI, (y1 - y0) / DPI), dpi=DPI)
ax = fig.add_axes([0.33, 0.25, 0.60, 0.58])
v = d.sym_pct_change.values; n = len(v)
ax.barh(range(n)[::-1], v, color=[ORANGE if x > 0 else TEAL for x in v], height=0.7)
ax.set_yticks(range(n)[::-1]); ax.set_yticklabels(d.region_wb, fontsize=10)
for i, x in zip(range(n)[::-1], v):
    ax.text(x + (0.006 if x > 0 else -0.006), i, f'{x:+.2f}%', va='center', ha='left' if x > 0 else 'right', fontsize=11)
ax.axvline(0, color='#555', lw=.8); ax.set_xlim(-0.2, 0.16)
ax.tick_params(axis='x', labelsize=11); ax.grid(axis='x', color='#e6e6e6', lw=.6); ax.set_axisbelow(True)
for s in ax.spines.values(): s.set_visible(False)
ax.set_xlabel('Mean change in coastal risk (SPC, %), 1992 to 2020', fontsize=11.5)
fig.text(0.0, 0.93, 'H  Mean change by World Bank region', fontsize=13.2, fontweight='bold')
fig.savefig('/tmp/_coast_bars.png', dpi=DPI, facecolor='white')
b = Image.open('/tmp/_coast_bars.png').convert('RGB')
a = np.array(im)[y0:y1, x0:x1]
assert a.min() > 250, 'target area is not empty'
im.paste(b.resize((x1 - x0, y1 - y0)), (x0, y0)); im.save(OUT); print(OUT, im.size)
