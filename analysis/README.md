# analysis/

Notebooks and scripts for the stages before and around the `targets` pipeline, the native-pixel
analysis and exploratory work. Run from the repository root. The stage each file belongs to and what
it writes: `docs/workflow.md`; how to run the upstream stages: `docs/runbook.md`.

## Upstream stages

| File | Stage |
|---|---|
| `process_data.qmd` | 2: change per cell on the 10 km grid, writes `processed/10k_change_calc.gpkg` |
| `LC_change_preparation.qmd`, `LC_change.qmd`, `LC_change_granular.qmd` | Land cover change: `diffeR` metrics per cell |
| `LC_change_rasters.qmd`, `viz_granular_lcc.qmd` | Land cover change rasters and visual checks of the metrics |
| `services_raster.yaml` | Zonal extraction config using a raster of cell ids instead of the vector grid |

## Hotspots and results

| File | Does |
|---|---|
| `hotspot_extraction.qmd` | Per-group hotspot sets (a separate 5% cut within each region, income group, biome and country) and exploratory plots. The global sets, `plt_long.rds` and the boxplots come from the pipeline. |
| `hotspot_synthesis.qmd` | Exploratory synthesis: coverage and share figures, multi-service summaries, per-group CSV subsets for the regional report template |
| `hotspot_metric_overlap.R` | Sensitivity of the hotspot set to the change metric (run by the pipeline) |
| `KS_tests_hotspots.qmd` | Socioeconomic tests (KS, Cliff's delta), writes the table the paper reads |
| `ks_hotspots_stratified.R` | The same within region and country |
| `KS_tests_beneficiary_masks.qmd`, `beneficiary_mask_profile.R` | Socioeconomic profile of the people connected to hotspots (serviceshed masks) |
| `rebuild_hotspot_area_stats.R`, `attribution_null_model.R` | Earlier versions of pipeline steps (`prevalence_csv`, `null_model_csv`), kept while the paper's provenance notes cite them |

## Native-pixel change

| File | Does |
|---|---|
| `native_spc.py` | SPC per pixel at 300 m (2 km for nature access), aggregated to display grids |
| `native_grid_lookup.R` | Links display blocks to 10 km cells |
| `change_map_stats_native.R` | Numbers behind the change maps and the paper's text |
| `find_change_insets.py`, `best_change_area.py` | Ranking and placing the inset windows |
| `sahel_profile.R` | West and Central Africa profile |
| `change_geography.R` | Change in a few landscapes that dominate the maps; cropland expansion by continent |
| `change_map_stats.R` | The same statistics on the 10 km grid (earlier version) |

## Other

| File | Does |
|---|---|
| `update_n_ret_ratio_map_data.R` | Applies the 2026-10 nitrogen reruns to the Path A group tables |
| `paper_numbers_inventory.py` | Lists every number in the paper's text, for checking each against its source |

Superseded notebooks and scripts are in `archive/analysis/`.
