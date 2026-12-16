"""Figure 1 of the paper draft: panel A = native-pixel change maps (existing PNG), panel B = relative change by World Bank
region for the four land-based services (coastal risk is reported in the text of 2.1.2).
Inputs: outputs/plots/maps/global_change_native_spc.png, outputs/plots/output_plots_diff/region_wb_map_data.csv
Output: outputs/plots/maps/global_change_native_spc_with_regions.png
Run: .venv/bin/python analysis/plot_figure1_combined.py
"""
import numpy as np, pandas as pd, matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.patches import Patch
from PIL import Image, ImageDraw, ImageFont

MAPS = 'outputs/plots/maps/global_change_native_spc.png'
OUT = 'outputs/plots/maps/global_change_native_spc_with_regions.png'
r = pd.read_csv('outputs/plots/output_plots_diff/region_wb_map_data.csv')
order = [('N_export', 'Nitrogen export', 1), ('Sed_export', 'Sediment export', 1),
         ('Pollination', 'Pollination', -1), ('Nature_Access', 'Nature access', -1)]  # sign: +1 = a rise is adverse
regions = sorted(r.region_wb.unique())
ORANGE, TEAL = '#F07C00', '#009490'
W, DPI = 3520, 200
fig, axs = plt.subplots(2, 2, figsize=(W / DPI, 8.2), dpi=DPI)
for ax, (k, title, adv) in zip(axs.flat, order):
    v = r[r.service == k].set_index('region_wb').loc[regions].sym_pct_change.values
    ax.barh(range(len(regions))[::-1], v, color=[ORANGE if x * adv > 0 else TEAL for x in v], height=0.75)
    ax.set_yticks(range(len(regions))[::-1]); ax.set_yticklabels(regions, fontsize=9)
    ax.axvline(0, color='#555', lw=.8); ax.set_title(title, fontsize=12, fontweight='bold')
    ax.tick_params(axis='x', labelsize=9); ax.grid(axis='x', color='#e6e6e6', lw=.6); ax.set_axisbelow(True)
    for s in ax.spines.values(): s.set_visible(False)
    ax.set_xlabel('Relative change (%), 1992 to 2020', fontsize=9)
fig.legend(handles=[Patch(color=ORANGE, label='Adverse'), Patch(color=TEAL, label='Favourable')], loc='lower center',
           ncol=2, frameon=False, fontsize=10, title='Direction of change', title_fontsize=10)
fig.tight_layout(rect=(0, 0.07, 1, 1), h_pad=2, w_pad=3)
fig.savefig('/tmp/_fig1_bars.png', dpi=DPI)
a = Image.open(MAPS).convert('RGB'); b = Image.open('/tmp/_fig1_bars.png').convert('RGB')
b = b.resize((a.width, int(b.height * a.width / b.width)))
rows = np.where(np.array(a).min(axis=(1, 2)) < 250)[0]
a = a.crop((0, 0, a.width, min(rows.max() + 30, a.height)))
c = Image.new('RGB', (a.width, a.height + b.height), 'white'); c.paste(a, (0, 0)); c.paste(b, (0, a.height))
f = ImageFont.truetype('/System/Library/Fonts/Supplemental/Arial Bold.ttf', 90)
d = ImageDraw.Draw(c); d.text((30, 10), 'A', fill='black', font=f); d.text((30, a.height + 10), 'B', fill='black', font=f)
c.save(OUT); print(OUT, c.size)
