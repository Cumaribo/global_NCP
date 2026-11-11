# scripts/

Standalone scripts, run from the repository root. Each reads its data through `data_dir()`
(`R/paths.R`) and writes to `outputs/`. Scripts marked **pipeline** are run by `targets::tar_make()`
(see `_targets.R`); run the others directly with `Rscript` or `.venv/bin/python`. Which table or
figure in the paper each one makes: `docs/workflow.md`.

## Figures and maps (`mapping/`)

| Script | Makes | Run by |
|---|---|---|
| `make_hotspot_summary_figures.R` | Relative prevalence by group, SPC within hotspots (boxplots), `outputs/tables/hotspot_spc_within_hotspots.csv` | pipeline |
| `make_hotspot_count_map.R` | Hotspot count maps (number of services per cell), SPC and absolute change | pipeline |
| `make_annex_figures.R` | Supplement heatmaps: hotspot overlap with land cover drivers, KS statistics | pipeline |
| `make_native_change_maps.py` | Global change maps on the native pixels (Figure 1, Supplement) | by hand |
| `make_native_change_insets.py` | Inset figure for the change maps | by hand |
| `make_combined_diffs.R` | Change totals by biome, region, income group and country (Path A) | by hand |
| `make_exposure_bars.R` | People living in cells with 1 to 5 overlapping hotspots | by hand (needs LandScan) |
| `make_coastal_risk_zooms.R` | Coastal risk change, regional zooms (Supplement) | by hand |
| `make_socieconomic_maps.R` | Socioeconomic context map: population, HDI, GDP, Gini (Methods) | by hand |
| `make_faceted_maps.R` | Change maps faceted by region, income group and biome (book) | by hand |
| `make_lcc_driver_map.R`, `make_lcc_overview_map.R`, `make_lcc_true_overlap_map.R` | Land cover conversion maps and their overlap with hotspots (book, chapter 5) | by hand |
| `make_global_change_5panel.R` | Five-panel global change figure in presentation style | by hand |
| `make_deck_metric_overlap.R` | SPC vs absolute-change hotspots, for the general presentation | by hand |
| `make_deck_pollination_cropland.R` | Pollination and nature access change by cropland expansion, for the general presentation | by hand |

## Tables and data

| Script | Does | When to rerun |
|---|---|---|
| `exposure_by_income.R` | People in hotspot cells by income group (`outputs/tables/exposure_by_income.csv`) | After the hotspot set or LandScan changes |
| `build_lc_grid_fid_crosswalk.R` | Maps the land cover metrics' grid numbering to the analysis grid | Only if either grid file changes |
| `export_reclass_table.R` | The land cover classification (ESA CCI classes to 9 classes to natural or transformed) | Only if the classification changes |
| `merge_new_variable_into_change_calc.py` | Adds a newly extracted variable to `10k_change_calc.gpkg` without rerunning stage 2 | When adding a variable |
| `gdal_rasterize_hotspots_5service.R` | Rasterizes the hotspot flags for the serviceshed (beneficiaries) run | Before a new serviceshed run; update its column names first (`docs/workflow.md`, Known gaps) |

## Checks

| Script | Does |
|---|---|
| `audit_hotspot_geography.R` | Where hotspots concentrate within a country (by admin-1 unit, counts and rates, clusters). Use before stating where hotspots are in a place. |
| `audit_claims.R` | Older checks of headline numbers against the output tables; several checks predate the current hotspot set. |

## Explorer (`dashboard/`)

`prepare_dashboard_data.R` and `make_change_tiles.py` build the data, `app.R` is the Shiny app:
`Rscript -e 'shiny::runApp("scripts/dashboard")'`.

## Other

`compare_docx_tracked.ps1` turns two versions of the paper (`.docx`) into one Word document with the
differences as tracked changes. Windows with Word installed.

Superseded scripts are in `archive/scripts/`; venue and country-report scripts are on the
`colombia` branch.
