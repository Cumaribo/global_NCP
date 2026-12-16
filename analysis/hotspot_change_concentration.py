"""How much of the total change falls inside the hotspots, and how the hotspot sets depend on the change metric.

Answers the co-author questions: (1) what share of the change happens in the hotspots (concentration at 1, 5, 10, 20% of
cells); (2) would the plain proportion of change (S2020 - S1992) / S1992 give different hotspots than SPC; (3) how many
cells go from zero to a positive value (new provision) and how many of them are hotspots.
Inputs: data/processed/10k_change_calc.gpkg (per-cell abs and SPC change), hotspots/pct/global/hotspots_global_pct.gpkg (flags).
Outputs: outputs/tables/hotspot_change_concentration.csv, outputs/tables/hotspot_metric_proportion_check.csv
Run: .venv/bin/python analysis/hotspot_change_concentration.py
"""
import numpy as np, pandas as pd, pyogrio

SVC = {  # service: (abs col, spc col, adverse sign: +1 = an increase is adverse)
    'N_export': ('n_export_abs_chg', 'n_export_pct_chg', 1), 'Sed_export': ('sed_export_abs_chg', 'sed_export_pct_chg', 1),
    'C_Risk': ('c_risk_abs_chg', 'c_risk_pct_chg', 1), 'Pollination': ('pollination_abs_chg', 'pollination_pct_chg', -1),
    'Nature_Access': ('nature_access_abs_chg', 'nature_access_pct_chg', -1)}
cols = ['grid_fid', 'continent', 'WWF_biome'] + [c for a, s, _ in SVC.values() for c in (a, s)]
chg = pyogrio.read_dataframe('data/processed/10k_change_calc.gpkg', columns=cols, read_geometry=False)
chg = chg[~chg.continent.isin(['Antarctica', 'Seven seas (open ocean)', 'Seven seas (Open Ocean)']) & ~chg.WWF_biome.isin(['Lakes', 'Rock & Ice'])]
fl = pyogrio.read_dataframe('data/processed/hotspots/pct/global/hotspots_global_pct.gpkg', columns=['grid_fid'] + list(SVC), read_geometry=False)
d = chg.merge(fl, on='grid_fid', how='left')   # the flag file holds only cells that are a hotspot for at least one service
print(len(chg), len(d))
conc, prop = [], []
for k, (a, s, sg) in SVC.items():
    x = d[['grid_fid', a, s, k]].dropna(subset=[a, s]).copy()
    x = x.rename(columns={a: 'abs', s: 'spc', k: 'hot'}); x['hot'] = x.hot.fillna(0).astype(int) == 1
    x['adv_abs'] = np.where(sg * x['abs'] > 0, sg * x['abs'], 0.0)      # adverse change in service units per cell
    x['adv_spc'] = np.where(sg * x['spc'] > 0, sg * x['spc'], 0.0)      # adverse change in SPC points per cell
    n = len(x); nh = int(x.hot.sum()); tot_abs = x.adv_abs.sum(); tot_spc = x.adv_spc.sum()
    ch = x[x['abs'] != 0]
    row = dict(service=k, n_cells=n, n_changed=len(ch), n_adverse=int((x.adv_abs > 0).sum()), n_hot=nh, hot_share_of_cells_pct=100 * nh / n,
               hot_share_of_adverse_abs_pct=100 * x.loc[x.hot, 'adv_abs'].sum() / tot_abs,
               hot_share_of_adverse_spc_pct=100 * x.loc[x.hot, 'adv_spc'].sum() / tot_spc)
    # concentration: ranking all cells by SPC (most adverse first), share of adverse abs change held by the top p% of cells
    xs = x.assign(r=sg * x.spc).sort_values('r', ascending=False)
    for p in (1, 5, 10, 20):
        top = xs.head(int(round(n * p / 100)))
        row[f'top{p}pct_cells_share_adverse_abs'] = 100 * top.adv_abs.sum() / tot_abs
    # ceiling: top 5% ranked directly by adverse absolute change
    row['top5pct_by_abs_share_adverse_abs'] = 100 * x.adv_abs.nlargest(int(round(n * .05))).sum() / tot_abs
    conc.append(row)
    # proportion check. Reconstruct 1992 (a) and 2020 (b) levels from abs = b - a and SPC = 200 (b - a)/(a + b)
    ok = (x.spc != 0) & x.spc.notna()
    ssum = np.where(ok, 200 * x['abs'] / x.spc.where(ok, 1), np.nan)
    a92 = (ssum - x['abs']) / 2; b20 = (ssum + x['abs']) / 2
    x['a92'], x['b20'] = a92, b20
    eps = 1e-12 * max(np.nanmax(np.abs(ssum)), 1)
    x['zero92'] = ok & (x.a92.abs() <= eps) & (x.b20 > eps)       # new provision: zero to positive
    x['zero20'] = ok & (x.b20.abs() <= eps) & (x.a92 > eps)       # loss to zero
    base_ok = ok & (x.a92 > eps)
    x['prop'] = np.where(base_ok, (x.b20 - x.a92) / x.a92.where(base_ok, 1), np.nan)   # Juan's metric
    # rank-equivalence where defined: SPC is increasing in the proportion r (SPC = 200 r / (2 + r))
    both = x[base_ok]
    rho = both[['spc', 'prop']].corr(method='spearman').iloc[0, 1]
    # hotspots recomputed on the proportion, among cells with a defined proportion, same 5% rule
    hp = both.assign(r=sg * both.prop).nlargest(nh, 'r').grid_fid     # same number of hotspots as the SPC rule
    spc_h = x.loc[x.hot, 'grid_fid']
    prop.append(dict(service=k, n_cells=n, n_zero_to_positive=int(x.zero92.sum()), n_positive_to_zero=int(x.zero20.sum()),
                     n_hot_spc=nh, n_hot_spc_zero_baseline=int((x.hot & x.zero92).sum()), n_hot_spc_at_cap=int((x.hot & (x.spc.abs() >= 199.9)).sum()),
                     spearman_spc_vs_proportion=rho, n_defined_proportion=len(both), n_hot_proportion=len(hp),
                     overlap_pct_of_spc_hotspots=100 * spc_h.isin(hp).mean(),
                     hot_spc_with_defined_proportion_pct=100 * x.loc[x.hot, 'grid_fid'].isin(both.grid_fid).mean(),
                     max_proportion=both.prop.max() if len(both) else np.nan,
                     p99_proportion=both.prop.quantile(.99) if len(both) else np.nan))
c = pd.DataFrame(conc); p = pd.DataFrame(prop)
pd.set_option('display.width', 250); pd.set_option('display.max_columns', 30)
print(c.round(1).T); print(p.round(3).T)
c.to_csv('outputs/tables/hotspot_change_concentration.csv', index=False); p.to_csv('outputs/tables/hotspot_metric_proportion_check.csv', index=False)
