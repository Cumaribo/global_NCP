# Workflow: from model outputs to the paper

This is the production chain behind the paper (`docs/manuscript/paper_draft_5service.qmd`): which
step makes each table and figure, what it reads, and what to rerun after a change. Cell counts and
denominators are in `docs/cell_universe.md`; current and superseded data files in
`docs/data_versions.md`; how to run each stage in `docs/runbook.md`.

Stages 3 and 5 run as an R `targets` pipeline (`_targets.R`, steps in `R/pipeline_*.R`). It tracks
which inputs and code each result depends on, so `targets::tar_make()` reruns exactly what a change
affects. The other stages are notebooks and scripts run by hand; their outputs ship with the data
package, so the chain normally starts at the pipeline. Run everything from the repository root.

## Setup

| Need | What | Notes |
|---|---|---|
| Data | The data package, at `<clone>/data` or wherever `GLOBAL_NCP_DATA` points | Layout: `raw/`, `interim/`, `processed/`, `vector_basedata/`. `data_dir()` (`R/paths.R`) falls back to `<clone>/data` when the variable is unset. The package includes the outputs of stages 1, 2 and 4 and of the land cover chain, so the raw base-year rasters (`raw/base_years/`) are needed only to redo those. LandScan 2023 (`raw/Beneficiaries/Landscan/`) is needed for the two exposure scripts. |
| R | R 4.5, packages in `DESCRIPTION` (including `targets`, `qs2`) | Notebooks load the repo's functions with `devtools::load_all()`; standalone scripts `source()` what they need. |
| Quarto | 1.8 | Notebooks, the paper and the book. |
| Python | `.venv` from `requirements.txt` | Native-pixel scripts, explorer tiles, small helpers. |
| Docker | `therealspring/global_ncp-computational-environment` | Zonal extraction (stage 1) only. |

## Stages

```
1 zonal extraction ──> 2 change on the 10 km grid ──> [ 3 hotspots ──> 5 results ] ──┐
   (Docker, Python)       process_data.qmd                targets pipeline             ├──> 7 paper
4 native-pixel change ──────────────────────────────────────────> maps and stats ──────┤
6 group summaries (Path A, zonal_stats_toolkit) ─────────────────> change by group ────┘
Supporting: land cover change (LC_change*.qmd, feeds 5), beneficiaries (serviceshed run), explorer
```

The 10 km grid (IUCN AOO, 1,522,073 cells; 1,372,621 evaluated) carries every result except the
native-pixel maps (stage 4) and the group change figures (stage 6), which summarize the 300 m model
outputs directly.

### 1. Zonal extraction

`Python_scripts/summary_pipeline_landgrid.py` with the configs in `analysis_configs/`
(`services_slim.yaml`, `beneficiaries_slim.yaml`, `c_protection_synth.yaml`), inside the Docker image.
Summarizes the 1992 and 2020 service rasters and the socioeconomic layers on the 10 km grid
(`vector_basedata/landgrid_1_clean_enriched_4326.gpkg`) and writes zonal GeoPackages, copied to
`interim/` as `10k_grid_synth_*.gpkg`. Takes several hours; rerun only for new or corrected input
rasters.

### 2. Change on the 10 km grid

`analysis/process_data.qmd`: joins the zonal outputs to the grid, computes absolute change and
symmetric percentage change (SPC) per service, and writes `processed/10k_change_calc.gpkg`, the input
to everything downstream. New variables are added to an existing file with
`scripts/merge_new_variable_into_change_calc.py` instead of a full rerun.

### 3. Hotspots (pipeline)

A hotspot is a cell in the 5% tail of a service's SPC in its adverse direction (the steepest increase
in nitrogen export, sediment export and coastal risk; the steepest decline in pollination and nature
access). Ties at the cutoff are left out and cells with no change are never hotspots. The service
list and directions come from `R/service_config.R`, the only place they are defined.

| Pipeline step | Writes | Notes |
|---|---|---|
| `cells` | (store) | The evaluated cells; stops if the count is not 1,372,621 |
| `hotspot_cells`, `hotspots` | (store) | One row per cell and service; one row per hotspot cell. Stops if a service's cell or hotspot count changes |
| `hotspots_gpkg` | `processed/hotspots/pct/global/hotspots_global_pct.gpkg` | The production set, 189,932 cells |
| `hotspots_abs_gpkg` | `processed/hotspots/abs/global/hotspots_global_abs.gpkg` | Same rule on absolute change, for the sensitivity table |
| `plt_long_rds` | `processed/plt_long.rds` | Long table of every change variable, read by the KS notebook and several scripts |
| `drivers` | (store) | Land cover driver magnitudes on the analysis grid, through the crosswalk (see [Land cover change](#land-cover-change)) |

`analysis/hotspot_extraction.qmd` still writes the per-group hotspot sets (a separate 5% cut within
each region, income group, biome and country, under `processed/hotspots/{pct,abs}/<group>/`), which
only exploratory and venue scripts read.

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

### 5. Results

Pipeline steps (rebuilt by `tar_make()` whenever an input or the code changes):

| Result | Pipeline step | Writes | Paper |
|---|---|---|---|
| Relative prevalence by group | `prevalence_csv` | `processed/tables/hotspot_area_stats.csv` | WHERE |
| Prevalence and within-hotspot change figures | `summary_figs` (`scripts/mapping/make_hotspot_summary_figures.R`) | `outputs/plots/intensity/`, `outputs/plots/boxplots_unified/`, `outputs/tables/hotspot_spc_within_hotspots.csv` | WHERE |
| Hotspot count maps | `count_maps` (`scripts/mapping/make_hotspot_count_map.R`) | `outputs/plots/maps/global_hotspot_count_heatmap_*`, `first_look_map_*` | WHERE |
| Sensitivity to the change metric | `metric_overlap` (`analysis/hotspot_metric_overlap.R`) | `outputs/tables/hotspot_metric_overlap.csv` | Methods |
| Overlap with land cover conversion, per driver and union | `attribution_csv` | `processed/tables/lcc_*.csv` | WHY |
| Same, against the spatial null model | `null_model_csv` | `outputs/tables/attribution_null_model.csv` | WHY |
| Overlap per service and driver | `driver_overlap_csv` | `outputs/tables/hotspot_driver_overlap_by_service.csv` | Supplement |
| Annex heatmaps (driver overlap, KS) | `annex_figs` (`scripts/mapping/make_annex_figures.R`) | `outputs/plots/drivers/`, `outputs/plots/ks/` | Supplement |

The socioeconomic tests are also pipeline steps (`ks_results`, `ks_strat`), kept in the store
(`tar_read(ks_results)`) until the definition of the background cells is settled. Until then the
files the paper reads come from the notebook and its companion script:

| Result | Script | Writes | Paper |
|---|---|---|---|
| Socioeconomic tests (KS, Cliff's delta) | `analysis/KS_tests_hotspots.qmd` | `processed/tables/ks_results_hot_vs_non.csv` | WHO |
| Same, within region and country | `analysis/ks_hotspots_stratified.R` | `outputs/tables/ks_hotspots_stratified.csv` | WHO |

Standalone scripts not yet in the pipeline:

| Result | Script | Writes | Paper |
|---|---|---|---|
| Exposure by number of overlapping hotspots | `scripts/mapping/make_exposure_bars.R` | `outputs/tables/exposure_by_overlap.csv`, `outputs/plots/exposure_by_overlap_bars.png` | WHO |
| Exposure by income group | `scripts/exposure_by_income.R` | `outputs/tables/exposure_by_income.csv` | WHO |
| Beneficiary-mask profiles | `analysis/beneficiary_mask_profile.R` | `outputs/tables/beneficiary_masks/` | WHO, Supplement |
| Socioeconomic context map | `scripts/mapping/make_socieconomic_maps.R` | `outputs/plots/maps/global_socioeconomic_context_map.png` | Methods |
| Coastal risk zooms | `scripts/mapping/make_coastal_risk_zooms.R` | `outputs/plots/maps/coastal_risk_change_zooms.png` | Supplement |

The paper's provenance notes still name three scripts the pipeline now replaces
(`analysis/rebuild_hotspot_area_stats.R`, `analysis/attribution_null_model.R`,
`analysis/ks_hotspots_stratified.R`); they stay until those notes are updated.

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
`LC_change.qmd` and `LC_change_granular.qmd` compute per-cell change metrics with `diffeR`
(persistence, gain, loss, quantity, exchange, shift) into `processed/10k_lcc_metrics.gpkg` and
`processed/10k_lcc_granular_metrics.gpkg`. Column definitions: `analysis/LCC_column_dictionary.md`.

These files sit on an older export of the same grid, so they reach the analysis grid through
`processed/lc_grid_fid_to_master_fid_crosswalk.csv` (`scripts/build_lc_grid_fid_crosswalk.R`, run
once). The pipeline's `drivers` step does that join; never join the land cover files to other tables on
`grid_fid` directly.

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
| New or corrected service rasters | 1, 2, then `tar_make()`; 4 and 6 for that service; 7 |
| A new variable on the grid (socioeconomic, coastal) | `merge_new_variable_into_change_calc.py`, then `tar_make()` |
| Hotspot definition (threshold, direction, service list) | `tar_make()` (update `EXPECTED_COUNTS` in `R/pipeline_cells.R` first: the count checks stop the run otherwise); the KS notebook and exposure scripts; a new serviceshed run for the exposure results; 7 |
| Land cover metrics | the crosswalk only if the grid file changed, then `tar_make()` |
| Styling of a pipeline figure | edit its script, then `tar_make()` |
| Styling of any other figure | that figure's script, then 7 |

## Known gaps

1. Exposure, the native-pixel stage and the group change figures are not in the pipeline yet; the
   KS outputs move into it once the background definition is settled.
2. `scripts/gdal_rasterize_hotspots_5service.R` (input to the serviceshed run) still asks for column
   names from the retention-era hotspot files; update it before the next beneficiary run.
3. Book chapters 02, 03, 04, 06 and 09 still show figures from the June 8-variable run
   (`archive/outputs/2026-06_exposure_8var/`) and other superseded outputs. The paper does not.
