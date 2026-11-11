# Runbook

How to set up, run and check the analysis. Which step produces which table or figure is in
[`workflow.md`](workflow.md); this file covers how to run them and what to watch for.

## Setup

1. **Data.** Put the data package at `<clone>/data`, or anywhere else and set `GLOBAL_NCP_DATA` to its
   path (in `~/.Renviron` for R, and in the shell for Python). `data_dir()` in `R/paths.R` resolves it
   and falls back to `<clone>/data` with a message when the variable is unset.
2. **R.** R 4.5 with the packages in `DESCRIPTION`. The pipeline needs `targets` and `qs2`;
   `visNetwork` draws its graph. Notebooks load the repo's functions with `devtools::load_all()`.
3. **Python.** `python -m venv .venv && .venv/bin/pip install -r requirements.txt`. GDAL comes with the
   `rasterio`, `pyogrio` and `sf`/`terra` binary packages; no system GDAL is needed.
4. **Quarto 1.8** for the notebooks, the paper and the book.
5. **Docker**, only for the zonal extraction (see below).

## Running the pipeline

The pipeline (`_targets.R`) covers the hotspots, the results tables and the figures that depend on
them. From the repository root:

```bash
Rscript -e 'targets::tar_make()'                 # build what is out of date
Rscript -e 'targets::tar_outdated()'             # what would rerun, without running it
Rscript -e 'targets::tar_visnetwork()'           # dependency graph (browser)
Rscript -e 'targets::tar_read(prevalence)'       # read a stored result
Rscript -e 'targets::tar_meta(fields = warnings, complete_only = TRUE)'   # warnings from the last run
```

How it decides what to run:

- Each step (a *target*) is a function call in `_targets.R`, with the functions in `R/pipeline_*.R`.
  A target reruns when its code, a function it calls or one of its inputs changes. If the rerun gives
  the same result as before, the targets downstream are left alone.
- Inputs from outside R (`10k_change_calc.gpkg`, the grid, the land cover metrics and crosswalk) are
  file targets: their contents are hashed, so replacing one reruns everything that depends on it.
- Outputs written to disk are file targets too. A figure or table that is deleted or changed by
  anything else is rebuilt on the next run, so outputs are never edited by hand.
- Figure scripts stay ordinary scripts (`run_r_script()`, `R/pipeline_scripts.R`). The pipeline runs
  them when the script or the results it reads change. To restyle a figure, edit its script and run
  `tar_make()`.
- Stored results live in `_targets/` (git-ignored). Deleting it forces a full rebuild.

### Count checks

The pipeline stops if the evaluated cells, the hotspot cells or any service's cell or hotspot count
differ from `EXPECTED_COUNTS` in `R/pipeline_cells.R` (definitions in `docs/cell_universe.md`). A
stop means the input data or the hotspot rule changed. If the change is intended, update
`EXPECTED_COUNTS` and say why in the commit; otherwise find what changed before going on.

### Adding a step

Write the step as a function in an `R/pipeline_*.R` file (or keep it as a script and wrap it in
`run_r_script()`), add a `tar_target()` to `_targets.R`, and mark anything it writes to disk with
`format = "file"`, returning the path. Read inputs through upstream targets, not by path, so the
dependency is recorded.

## Upstream stages

These produce the pipeline's inputs. Their outputs ship with the data package; rerun them only for new
or corrected source data.

### Zonal extraction (stage 1)

`Python_scripts/summary_pipeline_landgrid.py` summarizes the service and socioeconomic rasters on the
10 km grid, one run per config in `analysis_configs/` (`services_slim.yaml`,
`beneficiaries_slim.yaml`, `c_protection_synth.yaml`). It runs in the project's Docker image:

```bash
docker run --rm \
  -v "$(pwd):/workspace" -v "/path/to/data:/data" -w /workspace \
  -e GLOBAL_NCP_DATA=/data -e ENV_NAME=geopy311 \
  therealspring/global_ncp-computational-environment:latest \
  python Python_scripts/summary_pipeline_landgrid.py --data-root /data analysis_configs/<config>.yaml
```

- `ENV_NAME=geopy311` is required: the image has two micromamba environments and activates the one
  named there. Without it `python` is not found, which looks like a broken image.
- On Windows under Git Bash, `export MSYS_NO_PATHCONV=1` first, or container paths get rewritten as
  host paths.
- Check that every raster a config names exists before running it; a stale path fails only when that
  raster is reached.
- Every config must point to `vector_basedata/landgrid_1_clean_enriched_4326.gpkg`, the grid all
  stages use.
- Outputs go to `summary_pipeline_workspace_ha/`. After changing the grid or a config, clear its cache
  (`*.gpkg` and `taskgraph_data.db` in that folder) so old results are not reused. Copy the outputs to
  `interim/` as `10k_grid_synth_*.gpkg`, wrapping the dateline:
  `ogr2ogr -wrapdateline -datelineoffset 180 <out> <in>`.
- The coastal risk rasters are built from the model's shoreline points by
  `Python_scripts/rasterize_coastal.py` (`COASTAL_INCLUDE_CH=1` also rasterizes the change columns).

### Change on the grid (stage 2)

`quarto render analysis/process_data.qmd` joins the zonal outputs to the grid and writes
`processed/10k_change_calc.gpkg`. A new extracted variable must be added to the notebook's keep lists
(look for `[MANUAL UPDATE REQUIRED]`), and a new service also to `R/service_config.R`. To add one
variable to an existing file without a full rerun, use
`scripts/merge_new_variable_into_change_calc.py`.

### Land cover change

`analysis/LC_change_preparation.qmd`, then `LC_change.qmd` and `LC_change_granular.qmd` (the `diffeR`
metrics per cell), writing `processed/10k_lcc_metrics.gpkg` and `10k_lcc_granular_metrics.gpkg`.
These sit on an older export of the grid; `scripts/build_lc_grid_fid_crosswalk.R` maps them to the
analysis grid (`processed/lc_grid_fid_to_master_fid_crosswalk.csv`). Rerun the crosswalk only if
either grid file changes. A future rebuild should run the land cover stage on the analysis grid
directly, which removes the crosswalk.

### Native-pixel change (stage 4)

`.venv/bin/python analysis/native_spc.py`, then the scripts listed in `workflow.md` (stage 4). It
needs the base-year rasters in `raw/base_years/`.

### Group change totals (stage 6)

The zonal summaries come from the zonal_stats_toolkit repository; `make_combined_diffs.R` draws the
figures from the `*_map_data.csv` files kept in `outputs/plots/output_plots_diff/`.

## Regional reports

`docs/templates/regional_report_template.qmd` renders a self-contained HTML report for one region,
income group, biome or country, from the per-group subsets of `hotspot_area_stats.csv` (the full
table if the subsets are missing):

```bash
quarto render docs/templates/regional_report_template.qmd \
  -P grouping_var:region_wb -P group_val:"Sub-Saharan Africa" -P report_title:"Sub-Saharan Africa"
```

`grouping_var` is one of `region_wb`, `income_grp`, `WWF_biome`, `nev_name`; `group_val` must match
the table exactly. The exposure section reads `hotspot_pop_exposure.csv`, which predates the current
hotspot set; treat it as indicative until exposure is rebuilt.

## Pitfalls

### Grid cell identifiers

`grid_fid` is the row number in `landgrid_1_clean_enriched_4326.gpkg`, and every 10 km table in the
project uses it. Files built on any other export of the grid (the land cover metrics, old zonal
intermediates) have their own numbering and must go through the crosswalk; joining them on
`grid_fid` pairs cells at random without any error. In Python, GeoPackage `fid` columns can come back
as the DataFrame index rather than a column depending on the library version; when `fid` is the join
key, read the attributes with SQL (`sqlite3`), as `scripts/merge_new_variable_into_change_calc.py`
does.

### One definition of the services

Service names, column prefixes and adverse directions are defined only in `R/service_config.R`.
Copies of the list elsewhere drifted apart once and gave wrong results without any error, so new code
reads it from there.

### Files written by notebooks

`analysis/hotspot_extraction.qmd` writes the per-group hotspot sets; the global sets and the
boxplots are the pipeline's, and the notebook leaves them alone. When adding output to any notebook
or script, make sure it does not write a file the pipeline owns (the outputs listed in `_targets.R`)
and does not clear output folders other scripts write to.

### Reading retention amounts

Sediment retention is USLE minus sediment export, and USLE rises when forest is converted to cropland
or pasture. An increase in the retention amount can therefore mean more erosion with part of it still
retained, not better retention. Check the decomposition into USLE and export change before reading a
retention increase as an improvement; the retention ratio (retention over USLE) does not have this
problem. Nitrogen retention is modeled under a fixed load for both years and is not affected.
