# Analysis pipeline (R targets). Run from the repository root:
#   Rscript -e 'targets::tar_make()'          # build whatever is out of date
#   Rscript -e 'targets::tar_visnetwork()'    # dependency graph
#   Rscript -e 'targets::tar_outdated()'      # what would rerun, without running it
#
# Inputs from outside R (the zonal extraction, the grid, the land cover metrics) are file targets:
# targets hashes them, so a changed file reruns everything downstream. Outputs written to disk are
# file targets too, so an output changed by anything else gets rebuilt. The store lives in
# _targets/ (git-ignored). Stage-by-stage map of the chain: docs/workflow.md.

library(targets)

tar_option_set(
  packages = c("sf", "dplyr", "readr", "tibble"),
  format = "qs"   # fast serialization (qs2) for stored objects
)

tar_source(c("R/paths.R", "R/service_config.R", "R/pipeline_cells.R", "R/pipeline_hotspots.R",
             "R/pipeline_attribution.R", "R/ks_hotspots.R", "R/pipeline_ks.R", "R/pipeline_scripts.R"))

processed <- function(...) file.path(data_dir(), "processed", ...)
tables <- function(...) file.path("outputs", "tables", ...)
plots <- function(...) file.path("outputs", "plots", ...)

list(
  # ---- inputs ---------------------------------------------------------------------------------
  tar_target(change_calc_file, processed("10k_change_calc.gpkg"), format = "file"),
  tar_target(grid_file, file.path(data_dir(), "vector_basedata", "landgrid_1_clean_enriched_4326.gpkg"),
             format = "file"),
  tar_target(lc_metrics_file, processed("10k_lcc_granular_metrics.gpkg"), format = "file"),
  tar_target(lc_crosswalk_file, processed("lc_grid_fid_to_master_fid_crosswalk.csv"), format = "file"),

  # ---- cell universe and land cover drivers ---------------------------------------------------
  tar_target(cells, read_evaluated_cells(change_calc_file)),
  tar_target(drivers, lc_drivers(lc_metrics_file, lc_crosswalk_file)),

  # ---- stage 3: hotspots ----------------------------------------------------------------------
  tar_target(service_change, read_service_change(change_calc_file)),
  tar_target(hotspot_cells, select_hotspots(service_change)),
  tar_target(hotspots,
             summarise_hotspots(check_service_counts(service_change, hotspot_cells)) |>
               check_count(EXPECTED_COUNTS$hotspot, "hotspot cells")),
  tar_target(hotspots_gpkg,
             write_hotspots_gpkg(hotspots, cells, grid_file, drivers,
                                 processed("hotspots", "pct", "global", "hotspots_global_pct.gpkg")),
             format = "file"),

  # same rule on absolute change: supplementary set, read by the count maps and the book
  tar_target(hotspot_cells_abs, select_hotspots(service_change, metric = "abs_chg")),
  tar_target(hotspots_abs,
             summarise_hotspots(check_service_counts(service_change, hotspot_cells_abs)) |>
               check_count(EXPECTED_COUNTS$hotspot_abs, "absolute-change hotspot cells")),
  tar_target(hotspots_abs_gpkg,
             write_hotspots_gpkg(hotspots_abs, cells, grid_file, drivers,
                                 processed("hotspots", "abs", "global", "hotspots_global_abs.gpkg")),
             format = "file"),

  # long table of all change variables, read by the KS notebook and several figure scripts
  tar_target(plt_long_rds, write_plt_long(change_calc_file, processed("plt_long.rds")), format = "file"),

  # ---- stage 5 results: WHERE -----------------------------------------------------------------
  tar_target(prevalence, hotspot_prevalence(cells, hotspots)),
  tar_target(prevalence_csv, write_csv_file(prevalence, processed("tables", "hotspot_area_stats.csv")),
             format = "file"),

  # ---- stage 5 results: WHY (overlap with land cover conversion) ------------------------------
  tar_target(driver_flags, driver_hotspot_flags(drivers)),
  tar_target(attribution, attribution_tables(drivers, driver_flags, hotspots$grid_fid)),
  tar_target(attribution_csv,
             write_csv_files(attribution, processed("tables", c("lcc_driver_magnitude_summary.csv",
                                                                "lcc_es_hotspot_per_driver_risk.csv",
                                                                "lcc_es_hotspot_true_union.csv"))),
             format = "file"),
  tar_target(driver_overlap, driver_overlap_by_service(hotspots, driver_flags)),
  tar_target(driver_overlap_csv,
             write_csv_file(driver_overlap, tables("hotspot_driver_overlap_by_service.csv")),
             format = "file"),
  tar_target(centroids, cell_centroids(change_calc_file)),
  tar_target(null_model, attribution_null_model(driver_flags, hotspots$grid_fid, centroids)),
  tar_target(null_model_csv, write_csv_files(list(null_model), tables("attribution_null_model.csv")),
             format = "file"),

  # ---- stage 5 results: WHO (socioeconomic profile) -------------------------------------------
  # Kept in the store only (tar_read(ks_results), tar_read(ks_strat)) until the background
  # definition is settled; the files the paper reads are still those from the notebook and
  # analysis/ks_hotspots_stratified.R:
  #   processed/tables/ks_results_hot_vs_non.csv, outputs/tables/ks_hotspots_stratified.csv
  tar_target(ks_input, ks_data(plt_long_rds, hotspot_cells)),
  tar_target(ks_results, ks_tests(ks_input)),
  tar_target(ks_strat, ks_stratified(ks_input)),

  # ---- figures (scripts run as steps; see R/pipeline_scripts.R) -------------------------------
  # input not yet built by the pipeline: the KS table the paper reads (see the WHO section above)
  tar_target(ks_results_file, processed("tables", "ks_results_hot_vs_non.csv"), format = "file"),
  tar_target(basemap_file, file.path(data_dir(), "vector_basedata", "cartographic_ee_r264_correspondence.gpkg"),
             format = "file"),

  # sensitivity of the hotspot rule to the change metric (Methods, @tbl-hotspot-metric-overlap)
  tar_target(metric_overlap_script, "analysis/hotspot_metric_overlap.R", format = "file"),
  tar_target(metric_overlap,
             run_r_script(metric_overlap_script, outputs = tables("hotspot_metric_overlap.csv"),
                          hotspots_gpkg, hotspots_abs_gpkg, change_calc_file),
             format = "file"),

  tar_target(summary_figs_script,"scripts/mapping/make_hotspot_summary_figures.R", format = "file"),
  tar_target(summary_figs,
             run_r_script(summary_figs_script,
                          outputs = c(plots("intensity", paste0("hotspot_relative_intensity_",
                                                                c("wwf_biome", "region_wb", "income_grp",
                                                                  "coastal_risk"), ".png")),
                                      plots("boxplots_unified", c("WWF_biome", "region_wb", "income_grp",
                                                                  "coastal_risk"), "boxplots_pct.png"),
                                      tables("hotspot_spc_within_hotspots.csv")),
                          prevalence_csv, hotspots_gpkg, change_calc_file),
             format = "file"),

  tar_target(count_map_script, "scripts/mapping/make_hotspot_count_map.R", format = "file"),
  tar_target(count_maps,
             run_r_script(count_map_script,
                          outputs = plots("maps", c("first_look_map_pct.png", "first_look_map_abs.png",
                                                    paste0("global_hotspot_count_heatmap_",
                                                           rep(c("cap4", "3plus", "cap3"), 2), "_",
                                                           rep(c("pct", "abs"), each = 3), ".png"))),
                          hotspots_gpkg, hotspots_abs_gpkg, basemap_file),
             format = "file"),

  tar_target(annex_figs_script, "scripts/mapping/make_annex_figures.R", format = "file"),
  tar_target(annex_figs,
             run_r_script(annex_figs_script,
                          outputs = plots(c("drivers/heatmap_driver_overlap_pct.png", "ks/ks_heatmap.png")),
                          driver_overlap_csv, ks_results_file),
             format = "file")
)
