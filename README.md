# Global change in nature's contributions to people, 1992–2020

This repository holds the analysis behind a global assessment of how five ecosystem services changed
between 1992 and 2020, where that change concentrates, how it relates to land cover conversion, and
who lives with it. It continues the global modeling of Chaplin-Kramer et al. (2019, *Science*) with a
second time point.

The services, modeled with InVEST at 300 m (nature access at 2 km) for 1992 and 2020:

| Service | Adverse direction |
|---|---|
| Nitrogen export | increase |
| Sediment export | increase |
| Coastal risk | increase |
| Pollination | decrease |
| Nature access | decrease |

The analysis runs on the IUCN 10 km equal-area land grid (1,522,073 cells; 1,372,621 after excluding
Antarctica, open ocean, lakes and rock and ice), with global change maps computed on the native
pixels. A hotspot is a cell in the 5% tail of a service's symmetric percentage change (SPC) in its
adverse direction. The results are organised as four questions:

- **What** changed: global patterns of change, on the native pixels and summed by region, income
  group and biome.
- **Where** change concentrates: hotspots, and how over- or under-represented they are in each region,
  income group and biome compared with its land area.
- **Why**: how often hotspots coincide with land cover conversion (forest loss, cropland and urban
  expansion, grassland loss and gain), tested against a spatial null model.
- **Who**: the socioeconomic profile of hotspot cells (population, GDP, HDI, income
  inequality) compared with background cells, and the people living in or connected to hotspots.

Products built from this repository: the paper (`docs/manuscript/paper_draft_5service.qmd`), a
longer Quarto book (`docs/manuscript/`) and an interactive explorer of the change and hotspot maps
(`scripts/dashboard/`; hosting in `deploy/explorer/`). The paper is in preparation: the shared draft is the master version, and the paper source in `docs/manuscript/` follows it.

## How the analysis is built

```mermaid
flowchart LR
    A["InVEST outputs 1992, 2020<br/>socioeconomic layers"] --> B["Zonal extraction<br/>on the 10 km grid"]
    B --> C["Change per cell<br/>process_data.qmd"]
    L["ESA CCI land cover<br/>1992, 2020"] --> D["Land cover change<br/>LC_change*.qmd"]
    C --> P["targets pipeline<br/>_targets.R"]
    D --> P
    P --> T["Tables and figures"]
    A --> N["Native-pixel change<br/>maps and statistics"]
    T --> M["Paper and book"]
    N --> M
```

The steps from the change table to the paper's tables and figures form an R
[`targets`](https://docs.ropensci.org/targets/) pipeline (`_targets.R`). It records how every result
depends on its inputs and code, reruns only what a change affects, and checks the cell counts at each
stage so a silent change in the data stops the run. The earlier stages (zonal extraction, change per
cell, land cover change) take hours on the full rasters; their outputs ship with the data package and
the pipeline treats them as inputs.

Stage-by-stage map (which script makes each table and figure): [`docs/workflow.md`](docs/workflow.md).

## Reproducing the results

You need:

1. **The data package**, placed at `<clone>/data` or anywhere else with `GLOBAL_NCP_DATA` pointing to
   it. It holds the zonal extraction outputs, the grid and the land cover metrics
   ([`docs/data_versions.md`](docs/data_versions.md) lists what is current). It is shared with project
   collaborators on request.
2. **R 4.5** with the packages in `DESCRIPTION` (including `targets` and `qs2`), and **Quarto 1.8** for
   the notebooks, the paper and the book.
3. **Python** (a `.venv` from `requirements.txt`) only for the native-pixel maps, the explorer tiles
   and a few helpers.

Then, from the repository root:

```bash
Rscript -e 'targets::tar_make()'        # build everything that is out of date
Rscript -e 'targets::tar_outdated()'    # list what would rerun, without running it
Rscript -e 'targets::tar_visnetwork()'  # dependency graph in the browser
```

A first run builds every step; later runs only redo what changed. Results land in
`data/processed/` (hotspot sets, tables) and `outputs/` (figures and tables for the paper). To read a
result without rerunning anything, use `targets::tar_read(<name>)`, for example
`tar_read(prevalence)`.

Render the paper and the book with:

```bash
quarto render docs/manuscript/paper_draft_5service.qmd
quarto render docs/manuscript
```

Running the upstream stages from raw rasters (zonal extraction in Docker, change per cell, land
cover change, native-pixel change) is covered in [`docs/runbook.md`](docs/runbook.md).

## Repository layout

| Path | Contents |
|---|---|
| `_targets.R` | The pipeline: one entry per step, with its inputs and outputs |
| `R/` | Functions. `pipeline_*.R` are the pipeline steps; `service_config.R` is the single definition of the services, their columns and adverse directions; `paths.R` resolves the data directory. Also loadable as a small package (`devtools::load_all()`) |
| `analysis/` | Quarto notebooks and scripts for the upstream stages, the native-pixel analysis and exploratory work |
| `scripts/` | Figure and table scripts (`mapping/`), the explorer (`dashboard/`), data utilities |
| `Python_scripts/` | Zonal extraction and raster helpers |
| `analysis_configs/` | Configurations for the zonal extraction |
| `deploy/` | Container files and step-by-step instructions to host the explorer on a server behind a password (`deploy/explorer/DEPLOY.md`) |
| `docs/` | Methods, runbook, data dictionaries, the paper and book (`manuscript/`), presentations |
| `outputs/` | Figures and tables read by the paper and book |
| `archive/` | Superseded code and documents, kept for reference |

## Documentation

| File | What it covers |
|---|---|
| [`docs/workflow.md`](docs/workflow.md) | Each stage, the script or pipeline step behind every table and figure, and what to rerun after a change |
| [`docs/runbook.md`](docs/runbook.md) | Setup, running and checking the pipeline, the upstream stages, known pitfalls |
| [`docs/methodology.md`](docs/methodology.md) | The analytical framework: change metrics, hotspot rule, overlap tests, socioeconomic profiling |
| [`docs/cell_universe.md`](docs/cell_universe.md) | Cell counts and denominators |
| [`docs/data_versions.md`](docs/data_versions.md) | Current and superseded data files |
| [`docs/data_dictionary.md`](docs/data_dictionary.md) | Columns of the output tables |
| [`docs/ncp_data_catalog.md`](docs/ncp_data_catalog.md) | Sources of the modeled service layers and their units |
| [`docs/how_to_extend.md`](docs/how_to_extend.md) | Adding a grouping, service, metric, threshold or scale |

## Extending the analysis

The grid, the time points, the service list and the hotspot threshold are settings, not fixed parts of
the design. A new service is added in `R/service_config.R` (name, column prefix, adverse direction)
and becomes eligible for hotspots everywhere downstream; a regional study can use a finer grid with
locally calibrated model inputs. [`docs/how_to_extend.md`](docs/how_to_extend.md) walks through each
case.

## Related repositories

- [zonal_stats_toolkit](https://github.com/springinnovate/zonal_stats_toolkit): zonal summaries of the
  300 m rasters by biome, region, income group and country (the group totals of change).
- [swy_parameterization](https://github.com/springinnovate/swy_parameterization): Seasonal Water Yield
  parameterization from global data, developed here until September 2026.

## Contributors

Jeronimo Rodriguez-Escobar (analysis and pipeline) and Richard P. Sharp (modeling infrastructure,
zonal extraction, servicesheds), WWF Global Science, with Rebecca Chaplin-Kramer as principal
investigator.

## License

Apache License 2.0.
