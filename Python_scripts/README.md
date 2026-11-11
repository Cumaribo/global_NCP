# Python Scripts

Python pipeline and utility scripts for the Global NCP Hotspot Analysis.

## Active Pipeline

Run in this order when processing new data (e.g. adding a new year):

| Script | What it does |
|:---|:---|
| `build_master_grid.py` | Builds the canonical 10km IUCN AOO equal-area grid from source data |
| `enrich_grid.py` | Joins regional attributes to the grid (country, WB region, income group, WWF biome) |
| `coastal_protection_join.py` | Joins 1992 and 2020 coastal protection point files → `c_protection_1992_2020_joined.gpkg` |
| `rasterize_coastal.py` | Converts coastal protection shore points to 300m raster (spatial mean per pixel) |
| `summary_pipeline_landgrid.py` | **Main extraction pipeline** — runs `exactextract` zonal statistics for all ES and socioeconomic rasters against the 10km grid. Config: `analysis_configs/services_slim.yaml` |
| `calculate_bitemporal_change.py` | Computes absolute difference and Symmetric Percentage Change (SPC) for all service pairs (1992 vs 2020) |
| `calculate_ratios.py` | Computes ratio variables from raw extracted columns |
| `extraction_script.py` | Population in the downstream and travel-time beneficiary masks by hotspot overlap category |

## Other steps

| Script | What it does |
|:---|:---|
| `run_calculate_bitemporal_change.py` | Entry point for the change step in Python (`calculate_bitemporal_change_functions.py`, `_tasks.py`; tests in `Python_scripts_tests/`) |
| `zonal_extract_beneficiary_masks.py` | Summarizes the serviceshed (beneficiary) masks on the 10 km grid |
| `rerun_n_export_path_a.py`, `rerun_n_ret_ratio_path_a.py` | The 2026-10 nitrogen reruns of the Path A group summaries |
| `batch_raster_diff.py` | Batch raster differencing across the service rasters (Path A and C checks) |
| `verify_grid_area.py` | Confirms every grid cell is 100 km² after reprojection |

## Archive

Superseded scripts are in `archive/python/`, `archive/Python_scripts/` and `archive/inst/python/`
(older copies of these scripts, grid diagnostics, a column lister, and `extract_book_data_fills.py`,
which filled book placeholders from the June outputs).

## Coastal Protection Pipeline Note

The coastal protection data requires extra pre-processing because InVEST outputs are shore points, not rasters:

```
coastal_protection_join.py   →  rasterize_coastal.py   →  summary_pipeline_landgrid.py
(join 1992+2020 points)          (points → 300m raster)      (extract to 10km grid)
```

If adding new years, re-run all three steps.
