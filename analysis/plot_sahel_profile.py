"""North-south profile of nitrogen export change and cropland gain, West and Central Africa (0-25 N, 17 W-40 E).

Reads outputs/tables/change_map_stats_native/sahel_profile.csv (written by analysis/sahel_profile.R).
Top panel: share of land that became cropland. Bottom panel: share of land where nitrogen export fell
strongly (>= 20%, favourable) and rose strongly (>= 20%, adverse). The two bands discussed in the text are
shaded. Writes outputs/plots/sahel_profile_n_export.png. Run from the repo root.
"""
import pandas as pd
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

d = pd.read_csv("outputs/tables/change_map_stats_native/sahel_profile.csv")
n = d[d.service == "n_export"].sort_values("band").copy()
n["lat"] = n["band"] + 0.25  # band value is the southern edge of each half-degree strip

INK, MUTED, GRID = "#222222", "#6b6b6b", "#e6e6e6"
FALL, RISE, CROP = "#0072B2", "#D55E00", "#555555"
BANDS = [(8, 12, "8 to 12 N"), (15, 18, "15 to 18 N")]

plt.rcParams.update({"font.family": "sans-serif", "font.size": 10, "axes.edgecolor": MUTED,
                     "axes.labelcolor": INK, "xtick.color": MUTED, "ytick.color": MUTED})
fig, (a1, a2) = plt.subplots(2, 1, figsize=(7.2, 5.6), sharex=True, gridspec_kw={"height_ratios": [1, 1.25], "hspace": 0.12})

for ax in (a1, a2):
    for lo, hi, _ in BANDS:
        ax.axvspan(lo, hi, color="#f1ece2", zorder=0)
    ax.grid(axis="y", color=GRID, lw=0.8, zorder=0)
    for s in ("top", "right"):
        ax.spines[s].set_visible(False)
    ax.set_axisbelow(True)

a1.plot(n.lat, n.crop_gain_pct, color=CROP, lw=1.8)
a1.set_ylabel("Land that became\ncropland (%)")
a1.set_ylim(0, max(8, n.crop_gain_pct.max() * 1.1))
for lo, hi, lab in BANDS:
    a1.text((lo + hi) / 2, a1.get_ylim()[1] * 0.97, lab, ha="center", va="top", color=INK, fontsize=9)

a2.plot(n.lat, n.pct_strong_favourable, color=FALL, lw=1.8)
a2.plot(n.lat, n.pct_strong_adverse, color=RISE, lw=1.8)
a2.set_ylabel("Land with strong change in\nnitrogen export (%)")
a2.set_xlabel("Latitude (degrees north)")
a2.set_xlim(0, 25); a2.set_ylim(0, None)
a2.text(8.8, 21.2, "fell by 20% or more", color=FALL, fontsize=9, ha="center", va="bottom")
a2.text(16.5, 17.4, "rose by 20% or more", color=RISE, fontsize=9, ha="center", va="bottom")

fig.align_ylabels([a1, a2])
fig.savefig("outputs/plots/sahel_profile_n_export.png", dpi=200, bbox_inches="tight", facecolor="white")
print("ok")
