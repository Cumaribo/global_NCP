# Hotspot selection for the targets pipeline (_targets.R). Reproduces the production hotspot set
# (hotspots_global_pct.gpkg) that analysis/hotspot_extraction.qmd used to write.
#
# Rule: for each service, a hotspot is an evaluated cell in the 5% tail of symmetric percentage
# change (SPC) in the service's adverse direction: the steepest increase for nitrogen export,
# sediment export and coastal risk, the steepest decline for pollination and nature access
# (directions from R/service_config.R). The tail size is ceiling(5% of the cells where the service
# has a value). Values tied at the cutoff are all left out (rank ties take the highest rank), and
# cells with zero change are never hotspots.

HOTSPOT_CUTOFF <- 0.05

# SPC clean-up shared by the hotspot rule and plt_long: infinite SPC (zero baseline) is clamped to
# +/-200, and SPC is set to 0 where the absolute change is below 1e-6, which removes floating-point
# residue from the raster overlay that would otherwise show up as large percentage change.
clean_spc <- function(pct, abs_chg) {
  pct[is.infinite(pct)] <- 200 * sign(pct[is.infinite(pct)])
  ifelse(!is.na(abs_chg) & abs(abs_chg) < 1e-6, 0, pct)
}

# Long table of SPC and absolute change for the hotspot services, on the evaluated cells.
# SPC goes through clean_spc().
read_service_change <- function(change_calc_path, services = SERVICE_AMOUNTS) {
  prefixes <- stats::setNames(vapply(services, `[[`, "", "col_prefix"), service_names(services))
  cols <- c(paste0(prefixes, "_pct_chg"), paste0(prefixes, "_abs_chg"))
  query <- sprintf('SELECT grid_fid, continent, WWF_biome, %s FROM "10k_change_calc"',
                   paste(cols, collapse = ", "))
  grid <- sf::st_drop_geometry(sf::st_read(change_calc_path, query = query, quiet = TRUE))
  grid <- dplyr::filter(grid,
                        is.na(continent) | !continent %in% EXCLUDED_CONTINENTS,
                        is.na(WWF_biome) | !WWF_biome %in% EXCLUDED_BIOMES)
  check_count(grid, EXPECTED_COUNTS$evaluated, "evaluated cells")
  dplyr::bind_rows(lapply(names(prefixes), function(s) {
    pct <- grid[[paste0(prefixes[[s]], "_pct_chg")]]
    abs_chg <- grid[[paste0(prefixes[[s]], "_abs_chg")]]
    dplyr::tibble(grid_fid = grid$grid_fid, service = s, pct_chg = clean_spc(pct, abs_chg),
                  abs_chg = abs_chg)
  })) |>
    dplyr::filter(!is.na(pct_chg))
}

# One row per (cell, service) hotspot: per service, the 5% of cells with the most adverse change in
# `metric` (pct_chg, the paper's set, or abs_chg). Ties at the cutoff are left out (ties.method =
# "max"), and cells with no change are never hotspots.
select_hotspots <- function(change, metric = "pct_chg", services = SERVICE_AMOUNTS,
                            cutoff = HOTSPOT_CUTOFF) {
  dirs <- hotspot_direction_lists(services, looking_for = "decline")
  change |>
    dplyr::mutate(value = .data[[metric]]) |>
    dplyr::filter(!is.na(value)) |>
    dplyr::group_by(service) |>
    dplyr::mutate(
      n_cut = ceiling(dplyr::n() * cutoff),
      worst_rank = ifelse(service %in% dirs$loss_services,
                          rank(value, ties.method = "max"),     # steepest decline
                          rank(-value, ties.method = "max"))    # steepest increase
    ) |>
    dplyr::ungroup() |>
    dplyr::filter(worst_rank <= n_cut, value != 0) |>
    dplyr::select(grid_fid, service)
}

# One row per hotspot cell: a 0/1 column per service, the count, and the service list.
# hotspot_types labels each service "damage" (an increase is adverse) or "loss" (a decline is
# adverse). count_deg_combo and count_rec_combo are kept for older readers; both equal
# hotspot_count since every service is in both combos.
summarise_hotspots <- function(hot, services = SERVICE_AMOUNTS) {
  svc <- service_names(services)
  dirs <- hotspot_direction_lists(services, looking_for = "decline")
  order_svc <- svc[order(tolower(svc))]   # order of names in hotspot_services
  hot <- dplyr::mutate(hot, service = factor(service, levels = order_svc)) |>
    dplyr::arrange(grid_fid, service)
  out <- hot |>
    dplyr::group_by(grid_fid) |>
    dplyr::summarise(
      hotspot_count = dplyr::n(),
      hotspot_services = paste(as.character(service), collapse = ", "),
      hotspot_types = paste(ifelse(as.character(service) %in% dirs$loss_services, "loss", "damage"),
                            collapse = ", "),
      .groups = "drop") |>
    dplyr::mutate(count_deg_combo = hotspot_count, count_rec_combo = hotspot_count)
  for (s in svc) out[[s]] <- as.integer(out$grid_fid %in% hot$grid_fid[hot$service == s])
  out
}

# Write the hotspot GeoPackage: grid geometry and attributes, four land cover driver magnitudes
# (reference only, from lc_drivers() in R/pipeline_attribution.R), and the hotspot columns.
# Returns the path, for a file target.
#
# grid_fid is the row number in the master grid (landgrid_1_clean_enriched_4326.gpkg), the id
# every 10 km table in the project uses.
write_hotspots_gpkg <- function(summary, cells, grid_path, drv, out_path) {
  grid <- sf::st_read(grid_path, quiet = TRUE)
  grid$grid_fid <- seq_len(nrow(grid))
  grid <- dplyr::select(grid, grid_fid, continent, region_un, subregion, region_wb, income_grp, WWF_biome)
  drivers <- c("Forest_Loss", "Urban_Exp", "Crop_Exp", "Grassland_Loss")
  lc <- dplyr::select(drv, grid_fid, dplyr::all_of(drivers))

  attrs <- dplyr::select(cells, grid_fid, c_fid, nev_name)
  out <- grid |>
    dplyr::inner_join(summary, by = "grid_fid") |>
    dplyr::left_join(lc, by = "grid_fid") |>
    dplyr::left_join(attrs, by = "grid_fid") |>
    dplyr::select(grid_fid, continent, region_un, subregion, region_wb, income_grp, WWF_biome,
                  dplyr::all_of(drivers), c_fid, nev_name, hotspot_count, hotspot_services,
                  hotspot_types, count_deg_combo, count_rec_combo, dplyr::all_of(service_names()))
  dir.create(dirname(out_path), recursive = TRUE, showWarnings = FALSE)
  sf::st_write(out, out_path, quiet = TRUE, delete_dsn = TRUE)
  out_path
}

# plt_long.rds: every change variable in 10k_change_calc.gpkg in long form (one row per cell and
# variable), on the evaluated cells, with the grouping and socioeconomic columns. Read by the KS
# notebook, the boxplot and summary-figure scripts and others. Variable names come from
# service_canonical_lookup() in R/service_config.R. Writes the RDS and returns its path (the table
# is too large to keep a second copy in the targets store).
write_plt_long <- function(change_calc_path, out_path) {
  x <- sf::st_drop_geometry(sf::st_read(change_calc_path, quiet = TRUE))
  x <- dplyr::filter(x,
                     is.na(continent) | !continent %in% EXCLUDED_CONTINENTS,
                     is.na(WWF_biome) | !WWF_biome %in% EXCLUDED_BIOMES)
  check_count(x, EXPECTED_COUNTS$evaluated, "evaluated cells")
  chg <- grep("_(abs|pct)_chg$", names(x), value = TRUE)
  bases <- unique(sub("_(abs|pct)_chg$", "", chg))
  lookup <- service_canonical_lookup()
  if (!all(bases %in% names(lookup))) {
    stop("change variables without a canonical name in service_canonical_lookup(): ",
         paste(setdiff(bases, names(lookup)), collapse = ", "))
  }
  other <- setdiff(names(x), c(chg, "c_fid"))
  long <- dplyr::bind_rows(lapply(bases, function(b) {
    abs_chg <- x[[paste0(b, "_abs_chg")]]
    dplyr::tibble(fid = x$grid_fid, c_fid = x$c_fid, service = unname(lookup[[b]]), abs_chg = abs_chg,
                  pct_chg = clean_spc(x[[paste0(b, "_pct_chg")]], abs_chg)) |>
      dplyr::bind_cols(x[other])
  })) |>
    dplyr::filter(!is.na(abs_chg) | !is.na(pct_chg)) |>
    dplyr::arrange(fid)   # one cell's rows together: the repeated covariates compress ~5x better
  dir.create(dirname(out_path), recursive = TRUE, showWarnings = FALSE)
  saveRDS(long, out_path)
  out_path
}
