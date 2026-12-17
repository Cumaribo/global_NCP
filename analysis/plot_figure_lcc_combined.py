"""Supplement Figure 12: (A) map of the land cover conversion hotspots, (B) share of each service's hotspot
cells that fall in a conversion hotspot. Stacks the two existing figures: the map is redrawn without title and Antarctica
by scripts/mapping/make_lcc_driver_map_paper.R, the heat map is unchanged.
Output: outputs/plots/maps/lcc_conversion_hotspots_with_overlap.png
"""
from PIL import Image, ImageDraw, ImageFont
root = __file__.rsplit('/analysis/', 1)[0]
m = Image.open(f'{root}/outputs/plots/maps/lcc_conversion_hotspots_paper.png').convert('RGB')    # 2400 px wide, redrawn
h = Image.open(f'{root}/outputs/plots/drivers/heatmap_driver_overlap_pct.png').convert('RGB')    # 2400 x 1020
W = 2400
mp = m if m.width == W else m.resize((W, round(m.height * W / m.width)), Image.LANCZOS)
pad = 70
out = Image.new('RGB', (W, pad + mp.height + pad + h.height), 'white')
out.paste(mp, (0, pad)); out.paste(h, (0, pad + mp.height + pad))
d = ImageDraw.Draw(out)
f = ImageFont.truetype('/System/Library/Fonts/Helvetica.ttc', 56, index=1)
d.text((10, 5), 'A', font=f, fill='black'); d.text((10, pad + mp.height + 5), 'B', font=f, fill='black')
out.save(f'{root}/outputs/plots/maps/lcc_conversion_hotspots_with_overlap.png', dpi=(300, 300))
print(out.size)
