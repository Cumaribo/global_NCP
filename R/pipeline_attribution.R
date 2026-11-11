# Land cover conversion drivers and their overlap with ES hotspots, for the targets pipeline
# (_targets.R). Replaces the separate copies of the driver join in
# scripts/compute_attribution_true_union.R, analysis/attribution_null_model.R and
# scripts/mapping/make_annex_figures.R.

# Driver magnitudes (% of the cell, 1992-2020) and their columns in 10k_lcc_granular_metrics.gpkg
LC_DRIVERS <- c(Forest_Loss = "ForestLoss_Loss_Forest_2020_1992",
                Crop_Exp = "Expansion_Gain_Cropland_2020_1992",
                Urban_Exp = "Expansion_Gain_Urban_2020_1992",
                Grassland_Loss = "GrasslandLoss_Loss_Grassland_2020_1992",
                Grassland_Gain = "GrasslandLoss_Gain_Grassland_2020_1992")
DRIVER_CUTOFF <- 0.95   # a driver hotspot is a cell above the driver's 95th percentile

# Driver magnitudes on the master grid, one row per grid_fid.
# The land cover metrics sit on an older export of the grid (1,691,819 cells) whose grid_fid is
# unrelated to the master grid's. Each master cell takes its nearest valid crosswalk match (the
# crosswalk lists several land cover cells per master cell, since the older grid has more rows).
lc_drivers <- function(lc_path, crosswalk_path, drivers = LC_DRIVERS) {
  query <- sprintf('SELECT grid_fid, %s FROM "10k_lcc_granular_metrics"',
                   paste(sprintf("%s AS %s", drivers, names(drivers)), collapse = ", "))
  lc <- sf::st_drop_geometry(sf::st_read(lc_path, query = query, quiet = TRUE))
  crosswalk <- readr::read_csv(crosswalk_path, show_col_types = FALSE) |>
    dplyr::filter(valid_match) |>
    dplyr::select(lc_grid_fid, master_fid, match_dist_m)
  lc |>
    dplyr::inner_join(crosswalk, by = c("grid_fid" = "lc_grid_fid")) |>
    dplyr::select(-grid_fid) |>
    dplyr::rename(grid_fid = master_fid) |>
    dplyr::arrange(match_dist_m) |>
    dplyr::distinct(grid_fid, .keep_all = TRUE) |>
    dplyr::arrange(grid_fid) |>
    dplyr::select(-match_dist_m) |>
    tibble::as_tibble()
}

# TRUE/FALSE per driver: is the cell a hotspot of that driver.
driver_hotspot_flags <- function(drv, cutoff = DRIVER_CUTOFF) {
  out <- dplyr::select(drv, grid_fid)
  for (d in names(LC_DRIVERS)) {
    x <- drv[[d]]
    out[[d]] <- !is.na(x) & x > as.numeric(stats::quantile(x, cutoff, na.rm = TRUE))
  }
  out
}

# Overlap tables: driver magnitudes, per-driver risk ratios, and the union of all drivers, each
# against ES hotspot status (any service). Denominator: the master cells with land cover values.
attribution_tables <- function(drv, flags, es_fids, cutoff = DRIVER_CUTOFF) {
  n_grid <- nrow(drv)
  n_es <- length(es_fids)
  magnitude <- dplyr::bind_rows(lapply(names(LC_DRIVERS), function(d) {
    x <- drv[[d]]
    dplyr::tibble(driver = d, n_nonNA = sum(!is.na(x)), n_nonzero = sum(x > 0, na.rm = TRUE),
                  total_magnitude = sum(x, na.rm = TRUE), mean_magnitude = mean(x, na.rm = TRUE),
                  cutoff_p95 = as.numeric(stats::quantile(x, cutoff, na.rm = TRUE)),
                  n_hotspot_cells = sum(flags[[d]]))
  }))
  overlap_test <- function(in_driver) {
    drv_fids <- flags$grid_fid[in_driver]
    n_drv <- length(drv_fids)
    n_both <- length(intersect(es_fids, drv_fids))
    n_drv_only <- n_drv - n_both
    tab <- matrix(c(n_both, n_drv_only, n_es - n_both, n_grid - n_es - n_drv + n_both), nrow = 2)
    or <- stats::fisher.test(tab)
    list(n_drv = n_drv, n_both = n_both, n_drv_only = n_drv_only,
         rr = (n_both / n_es) / (n_drv_only / (n_grid - n_es)), or = or,
         p = suppressWarnings(stats::chisq.test(tab, correct = FALSE))$p.value)
  }
  per_driver <- dplyr::bind_rows(lapply(names(LC_DRIVERS), function(d) {
    t <- overlap_test(flags[[d]])
    dplyr::tibble(driver = d, n_driver_hotspot = t$n_drv, pct_grid = 100 * t$n_drv / n_grid,
                  n_overlap = t$n_both, pct_of_es_hotspots = 100 * t$n_both / n_es,
                  risk_ratio = t$rr, odds_ratio = unname(t$or$estimate),
                  or_ci_low = t$or$conf.int[1], or_ci_high = t$or$conf.int[2], p_value = t$p)
  }))
  u <- overlap_test(Reduce(`|`, flags[names(LC_DRIVERS)]))
  union <- dplyr::tibble(
    n_grid_cells = n_grid, n_es_hotspot_cells = n_es, n_driver_union_cells = u$n_drv,
    pct_driver_union_of_grid = 100 * u$n_drv / n_grid, n_overlap = u$n_both,
    pct_overlap_of_es_hotspots = 100 * u$n_both / n_es,
    pct_driver_union_among_non_es = 100 * u$n_drv_only / (n_grid - n_es), risk_ratio = u$rr,
    odds_ratio = unname(u$or$estimate), or_ci_low = u$or$conf.int[1], or_ci_high = u$or$conf.int[2],
    p_value = u$p)
  list(magnitude = magnitude, per_driver = per_driver, union = union)
}

# Cell centroids (lon/lat) of the master grid, from the change table's geometry. Planar centroids
# (s2 off), as in the original null-model script: the block assignment depends on them.
cell_centroids <- function(change_calc_path) {
  old <- sf::sf_use_s2()
  suppressMessages(sf::sf_use_s2(FALSE))
  on.exit(suppressMessages(sf::sf_use_s2(old)))
  g <- sf::st_read(change_calc_path, query = 'SELECT grid_fid, geom FROM "10k_change_calc"', quiet = TRUE)
  xy <- suppressWarnings(sf::st_coordinates(sf::st_centroid(sf::st_geometry(g))))
  dplyr::tibble(grid_fid = g$grid_fid, lon = xy[, 1], lat = xy[, 2])
}

# Stratified null model for the ES hotspot / driver-union overlap. ES hotspots are placed at random
# within lat/lon blocks of decreasing size, keeping each block's number of ES hotspots and of
# driver-union cells. Expected overlap E = sum over blocks of n_es_b * n_union_b / n_cells_b, with a
# hypergeometric variance per block (an underestimate under spatial autocorrelation, so the z-scores
# are indicative only). The observed / expected ratio says how much co-occurrence survives beyond
# co-location at that scale.
attribution_null_model <- function(flags, es_fids, centroids, blocks = c(Inf, 10, 5, 2, 1, 0.5)) {
  cells <- dplyr::tibble(grid_fid = flags$grid_fid, union = Reduce(`|`, flags[names(LC_DRIVERS)]),
                         es = flags$grid_fid %in% es_fids) |>
    dplyr::inner_join(centroids, by = "grid_fid")
  stopifnot(!anyDuplicated(cells$grid_fid))
  n_es <- sum(cells$es)
  obs <- sum(cells$es & cells$union)
  dplyr::bind_rows(lapply(blocks, function(block_deg) {
    b <- cells |>
      dplyr::mutate(block = if (is.infinite(block_deg)) "global" else
                      paste(floor(lon / block_deg), floor(lat / block_deg))) |>
      dplyr::group_by(block) |>
      dplyr::summarise(nb = dplyr::n(), es_b = sum(es), u_b = sum(union), .groups = "drop") |>
      dplyr::mutate(p = u_b / nb, e = es_b * p,
                    v = ifelse(nb > 1, es_b * p * (1 - p) * (nb - es_b) / (nb - 1), 0))
    E <- sum(b$e)
    dplyr::tibble(block_deg = block_deg, n_blocks = nrow(b), observed_overlap = obs,
                  expected_overlap = E, observed_pct_of_es = 100 * obs / n_es,
                  expected_pct_of_es = 100 * E / n_es, ratio_obs_exp = obs / E,
                  z_indicative = (obs - E) / sqrt(sum(b$v)))
  }))
}

# Write several tables with write.csv (row names off) and return the paths, for a file target.
write_csv_files <- function(tables, paths) {
  stopifnot(length(tables) == length(paths))
  for (i in seq_along(paths)) {
    dir.create(dirname(paths[[i]]), recursive = TRUE, showWarnings = FALSE)
    utils::write.csv(tables[[i]], paths[[i]], row.names = FALSE)
  }
  unname(unlist(paths))
}

# Share of each service's hotspot cells that are also a hotspot of each conversion driver (annex
# heatmap). hot: one row per hotspot cell with 0/1 service columns (summarise_hotspots()).
driver_overlap_by_service <- function(hot, flags, services = service_names(SERVICE_AMOUNTS)) {
  dplyr::bind_rows(lapply(services, function(s) {
    ids <- hot$grid_fid[hot[[s]] %in% 1]
    m <- flags[flags$grid_fid %in% ids, ]
    dplyr::tibble(service = s, driver = names(LC_DRIVERS), n_service_hotspots = length(ids),
                  n_overlap = vapply(names(LC_DRIVERS), function(d) sum(m[[d]]), numeric(1)),
                  pct = 100 * n_overlap / length(ids))
  }))
}
