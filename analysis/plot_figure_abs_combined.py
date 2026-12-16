"""Supplement figure: absolute change. Panel A = native-pixel change maps (four land-based services),
panel B = absolute change per unit area by WWF biome (five services, including coastal risk).
Inputs: outputs/plots/maps/global_change_native_abs.png, outputs/plots/output_plots_diff/biome_abs.png
Output: outputs/plots/maps/global_change_native_abs_with_biomes.png
Run: .venv/bin/python analysis/plot_figure_abs_combined.py
"""
import numpy as np
from PIL import Image, ImageDraw, ImageFont

def trim(im, pad=30):
    m = np.array(im).min(axis=2) < 250
    ys, xs = np.where(m)
    return im.crop((max(xs.min() - pad, 0), max(ys.min() - pad, 0), min(xs.max() + pad, im.width), min(ys.max() + pad, im.height)))

a = trim(Image.open('outputs/plots/maps/global_change_native_abs.png').convert('RGB'))
b = trim(Image.open('outputs/plots/output_plots_diff/biome_abs.png').convert('RGB'))
b = b.resize((a.width, int(b.height * a.width / b.width)), Image.LANCZOS)
c = Image.new('RGB', (a.width, a.height + b.height), 'white'); c.paste(a, (0, 0)); c.paste(b, (0, a.height))
f = ImageFont.truetype('/System/Library/Fonts/Supplemental/Arial Bold.ttf', 90)
d = ImageDraw.Draw(c); d.text((30, 10), 'A', fill='black', font=f); d.text((30, a.height + 10), 'B', fill='black', font=f)
out = 'outputs/plots/maps/global_change_native_abs_with_biomes.png'
c.save(out); print(out, c.size)
