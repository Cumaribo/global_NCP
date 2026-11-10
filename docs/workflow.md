# Workflow: from model outputs to the paper

This is the production chain behind the paper (`docs/manuscript/paper_draft_5service.qmd`): which
script makes each table and figure, what it reads, and what to rerun after a change. Cell counts and
denominators are in `docs/cell_universe.md`; current and superseded data files in
`docs/data_versions.md`.

Most steps are standalone scripts that read files written by an earlier step, so a change only needs
the steps downstream of it (see [What to rerun](#what-to-rerun)). Run everything from the repository
root.

## Setup

| Need | What | Notes |
|---|---|---|
| Data | The data package, at `<clone>/data` or wherever `GLOBAL_NCP_DATA` points | Layout: `raw/`, `interim/`, `processed/`, `vector_basedata/`. The R helpers in `R/paths.R` (`data_dir()`) fall back to `<clone>/data` when the variable is unset. The package includes the outputs of stage 1 and of `native_spc.py`, so the raw base-year rasters (`raw/base_years/`) are needed only to redo those two steps. LandScan 2023 (`raw/Beneficiaries/Landscan/`) is needed for the two exposure scripts. |
| R | R 4.5, packages in `DESCRIPTION` | The notebooks load the repo's functions with `devtools::load_all()`; standalone scripts `source()` what they need. |
| Quarto | 1.8 | Notebooks, the paper and the book. |
| Python | `.venv` from `requirements.txt` | Native-pixel scripts, explorer tiles, small helpers. |
| Docker | `therealspring/global_ncp-computational-environment` | Zonal extraction (stage 1) only; see `docs/runbook.md`. |

## Stages

```
1 zonal extraction ──> 2 change on the 10 km grid ──> 3 hotspots ──> 5 results tables ──┐
   (Docker, Python)       process_data.qmd              hotspot_extraction.qmd          ├──> 7 paper
4 native-pixel change ──────────────────────────────────────────────> maps and stats ──┤
6 group summaries (Path A, zonal_stats_toolkit) ────────────────────> change by group ─┘
Supporting: land cover change (LC_change*.qmd), beneficiaries (serviceshed run), explorer
```

The 10 km grid (IUCN AOO, 1,522,073 cells; 1,372,621 evaluated) carries every result except the
native-pixel maps (stage 4) and the group change figures (stage 6), which summarize the 300 m model
outputs directly.

### 1. Zonal extraction

`Python_scripts/summary_pipeline_landgrid.py` with the configs in `analysis_configs/`
(`services_slim.yaml`, `beneficiaries_slim.yaml`, `c_protection_synth.yaml`), inside the Docker image.
Summarizes the 1992 and 2020 service rasters and the socioeconomic layers on the 10 km grid
(`vector_basedata/landgrid_1_clean_enriched_4326.gpkg`). Writes zonal GeoPackages to
`summary_pipeline_workspace_ha/`, copied to `interim/` as `10k_grid_synth_*.gpkg`. The extraction
takes several hours and its outputs ship with the data package, so the chain normally starts at
stage 2. Rerun it only for new or corrected input rasters; commands in `docs/runbook.md`.

### 2. Change on the 10 km grid

`analysis/process_data.qmd`: joins the zonal outputs to the grid, computes absolute change and
symmetric percentage change (SPC) per service, and writes `processed/10k_change_calc.gpkg`, the input
to everything downstream. New variables are added to an existing file with
`scripts/merge_new_variable_into_change_calc.py` instead of a full rerun.

### 3. Hotspots

`analysis/hotspot_extraction.qmd`: a hotspot is a cell in the 5% tail of a service's SPC in its
adverse direction (the steepest increase in nitrogen export, sediment export and coastal risk; the
steepest decline in pollination and nature access). The service list and directions come from
`R/service_config.R`, the only place they are defined.

Writes `processed/hotspots/pct/global/hotspots_global_pct.gpkg` (189,932 cells, the production set),
per-group hotspot files, `processed/plt_long.rds` (long table reused by later scripts), and the land
cover driver hotspots and their overlap tables (through the land cover crosswalk, see
[Land cover change](#land-cover-change)).

Check after any rerun: `Rscript analysis/verify_cell_universe.R` rebuilds the universe and each
service's 5% set and stops on any count mismatch.

### 4. Native-pixel change

Change maps and the "global patterns" numbers are computed on the native pixels (300 m; 2 km for
nature access), not on the 10 km grid.

| Step | Script | Writes |
|---|---|---|
| Per-pixel SPC, aggregated to display grids | `analysis/native_spc.py` | `processed/native_spc/<service>_spc_native.tif` |
| Link display blocks to 10 km cells | `analysis/native_grid_lookup.R` | `processed/native_spc/grid_fid_*.tif` |
| Numbers behind the maps and the text | `analysis/change_map_stats_native.R` | `outputs/tables/change_map_stats_native/*.csv` |
| Global change maps (Figure 1, Supplement) | `scripts/mapping/make_native_change_maps.py` | `outputs/plots/maps/global_change_native_{spc,abs}.png` |
| Inset windows, ranked | `analysis/find_change_insets.py` | `outputs/tables/change_map_stats_native/inset_candidates.csv` |
| Inset figure | `scripts/mapping/make_native_change_insets.py` | `outputs/plots/maps/native_change_insets.png` |
| West and Central Africa profile | `analysis/sahel_profile.R` | `outputs/tables/change_map_stats_native/sahel_profile.csv` |

### 5. Results tables

Each script reads the production hotspots (`hotspots_global_pct.gpkg`) and the grid
(`10k_change_calc.gpkg`) unless noted.

| Result | Script | Writes | Paper |
|---|---|---|---|
| Relative prevalence by group | `analysis/rebuild_hotspot_area_stats.R --replace` | `processed/tables/hotspot_area_stats.csv` | WHERE |
| Within-hotspot change, prevalence and change figures | `scripts/mapping/make_hotspot_summary_figures.R` | `outputs/tables/hotspot_spc_within_hotspots.csv`, `outputs/plots/intensity/`, `outputs/plots/boxplots_unified/` | WHERE |
| Hotspot count map | `scripts/mapping/make_hotspot_count_map.R` | `outputs/plots/maps/global_hotspot_count_heatmap_cap4_pct.png` | WHERE |
| Overlap with land cover conversion, null model | `analysis/attribution_null_model.R` | `outputs/tables/attribution_null_model.csv` | WHY |
| Overlap per driver and union | `scripts/compute_attribution_true_union.R` | `processed/tables/lcc_es_hotspot_*.csv` | WHY |
| Socioeconomic tests (KS, Cliff's delta) | `analysis/KS_tests_hotspots.qmd` | `processed/tables/ks_results_hot_vs_non.csv` | WHO |
| Same, within region and country | `analysis/ks_hotspots_stratified.R` | `outputs/tables/ks_hotspots_stratified.csv` | WHO |
| Exposure by number of overlapping hotspots | `scripts/mapping/make_exposure_bars.R` | `outputs/tables/exposure_by_overlap.csv`, `outputs/plots/exposure_by_overlap_bars.png` | WHO |
| Exposure by income group | `scripts/exposure_by_income.R` | `outputs/tables/exposure_by_income.csv` | WHO |
| Beneficiary-mask profiles | `analysis/beneficiary_mask_profile.R` | `outputs/tables/beneficiary_masks/` | WHO, Supplement |
| Annex figures (driver overlap and KS heatmaps) | `scripts/mapping/make_annex_figures.R` | `outputs/plots/drivers/`, `outputs/plots/ks/` | Supplement |
| Socioeconomic context map | `scripts/mapping/make_socieconomic_maps.R` | `outputs/plots/maps/global_socioeconomic_context_map.png` | Methods |
| Coastal risk zooms | `scripts/mapping/make_coastal_risk_zooms.R` | `outputs/plots/maps/coastal_risk_change_zooms.png` | Supplement |

### 6. Change by group (Path A)

Totals of absolute and relative change per biome, region, income group and country, summed from the
300 m rasters. The zonal summaries come from the separate
[zonal_stats_toolkit](https://github.com/springinnovate/zonal_stats_toolkit) repository and are kept
here as `outputs/plots/output_plots_diff/*_map_data.csv`; the 2026-10-01 nitrogen reruns
(`Python_scripts/rerun_n_export_path_a.py`, `rerun_n_ret_ratio_path_a.py`,
`analysis/update_n_ret_ratio_map_data.R`) updated those files. Figures:
`scripts/mapping/make_combined_diffs.R` -> `outputs/plots/output_plots_diff/<group>_combined_diffs*.png`.

### 7. Paper and book

```bash
quarto render docs/manuscript/paper_draft_5service.qmd   # paper (html, docx, pdf)
quarto render docs/manuscript                            # book
```

## Supporting chains

### Land cover change

ESA CCI 1992 and C3S 2020 (300 m), reclassified into 9 classes and into natural vs transformed
(`scripts/export_reclass_table.R` holds the classification). `analysis/LC_change_preparation.qmd`,
`LC_change.qmd` and `LC_change_granular.qmd` compute per-cell change metrics (diffeR: persistence,
gain, loss, quantity, exchange, shift) into `processed/10k_lcc_metrics.gpkg` and
`processed/10k_lcc_granular_metrics.gpkg`. Column definitions: `analysis/LCC_column_dictionary.md`.

These files sit on an older export of the same grid, so they reach the analysis grid through
`processed/lc_grid_fid_to_master_fid_crosswalk.csv` (`scripts/build_lc_grid_fid_crosswalk.R`, run
once). Never join them to other files on `grid_fid` directly.

### Beneficiaries (servicesheds)

The people downstream of or within one hour of each hotspot come from a run of the serviceshed
pipeline on rasterized hotspots (`scripts/gdal_rasterize_hotspots_5service.R`). The current run is
`processed/beneficiaries/run_2026-07-29_5service/` (LandScan 2023, with its own README). Its masks
are summarized on the grid by `Python_scripts/zonal_extract_beneficiary_masks.py`, which feeds
`analysis/beneficiary_mask_profile.R`.

### Explorer

Interactive maps of change, hotspots and land cover (`scripts/dashboard/`):
`prepare_dashboard_data.R` and `make_change_tiles.py` build its data, `app.R` is the Shiny app.
Run it locally with `Rscript -e 'shiny::runApp("scripts/dashboard")'`.

## What to rerun

| Change | Rerun |
|---|---|
| New or corrected service rasters | 1, 2, 3, then 4 to 7 for that service |
| A new variable on the grid (socioeconomic, coastal) | `merge_new_variable_into_change_calc.py`, then whatever reads it |
| Hotspot definition (threshold, direction, service list) | 3, `verify_cell_universe.R`, all of 5, 7; a new serviceshed run for the exposure results |
| Land cover metrics | crosswalk only if the grid file changed, then the WHY rows of 5 |
| Figure styling only | that figure's script, then 7 |

## Known problems in the chain (to fix)

1. `hotspot_extraction.qmd` and `hotspot_synthesis.qmd` overlap with the standalone scripts in stage
   5, and the synthesis notebook recomputes the hotspots from `plt_long` instead of reading the
   production file. Its multi-service and exposure sections predate the five-service set; its
   prevalence figures read the production table.
2. Book chapters 02, 03, 04, 06 and 09 still show figures from the June 8-variable exposure run
   (`archive/outputs/2026-06_exposure_8var/`) and other superseded outputs. The paper does not.
