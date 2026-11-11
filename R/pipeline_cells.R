# Evaluated cell universe, hotspot flags and hotspot prevalence for the targets pipeline
# (_targets.R). Counts and exclusions are documented in docs/cell_universe.md.
#
# The constants below are the single place these rules live. A new model run that legitimately
# changes the universe updates EXPECTED_COUNTS here, and the pipeline reruns everything downstream.

EXCLUDED_CONTINENTS <- c("Antarctica", "Seven seas (Open Ocean)")
EXCLUDED_BIOMES <- c("Lakes", "Rock & Ice")

# Grouping variables for the prevalence tables, and group values left out of them
GROUPINGS <- c("income_grp", "region_wb", "WWF_biome", "nev_name")
EXCLUDED_GROUPS <- c("Seven seas (Open Ocean)", "Seven seas (open ocean)", "Antarctica", "Lakes",
                     "Rock & Ice", "2. High income: nonOECD")

EXPECTED_COUNTS <- list(
  grid = 1522073,       # cells in 10k_change_calc.gpkg
  evaluated = 1372621,  # after the continent and biome exclusions
  hotspot = 189932,     # production hotspot cells, any service
  hotspot_abs = 191759, # same rule on absolute change (supplementary set)
  # evaluated cells where each service has a value, and its hotspot cells
  service_cells = c(N_export = 1372621, Sed_export = 1372621, C_Risk = 79473, Pollination = 1372621,
                    Nature_Access = 1354611),
  service_hotspots = c(N_export = 68632, Sed_export = 68632, C_Risk = 3974, Pollination = 68632,
                       Nature_Access = 67731)
)

# Stop unless each service has the expected number of cells and hotspots; returns the hotspots.
check_service_counts <- function(change, hot) {
  got_cells <- table(change$service)
  got_hot <- table(hot$service)
  bad <- character(0)
  for (s in names(EXPECTED_COUNTS$service_cells)) {
    if (!identical(as.numeric(got_cells[s]), EXPECTED_COUNTS$service_cells[[s]]))
      bad <- c(bad, sprintf("%s cells %s (expected %s)", s, got_cells[s], EXPECTED_COUNTS$service_cells[[s]]))
    if (!identical(as.numeric(got_hot[s]), EXPECTED_COUNTS$service_hotspots[[s]]))
      bad <- c(bad, sprintf("%s hotspots %s (expected %s)", s, got_hot[s], EXPECTED_COUNTS$service_hotspots[[s]]))
  }
  if (length(bad)) stop("service counts changed: ", paste(bad, collapse = "; "),
                        " (update EXPECTED_COUNTS in R/pipeline_cells.R if intended)")
  hot
}

# Named vector service name -> SPC column, from R/service_config.R
service_pct_cols <- function(services = SERVICE_AMOUNTS) {
  stats::setNames(paste0(vapply(services, `[[`, "", "col_prefix"), "_pct_chg"),
                  service_names(services))
}

# Stop unless a table has the expected number of rows; returns the table so it can sit in a chain.
check_count <- function(x, expected, label) {
  if (nrow(x) != expected) {
    stop(sprintf("%s: %s rows, expected %s (update EXPECTED_COUNTS in R/pipeline_cells.R if the change is intended)",
                 label, format(nrow(x), big.mark = ","), format(expected, big.mark = ",")))
  }
  x
}

# Evaluated cells: grouping columns and SPC per service, no geometry.
read_evaluated_cells <- function(change_calc_path, services = SERVICE_AMOUNTS, groupings = GROUPINGS) {
  cols <- service_pct_cols(services)
  query <- sprintf('SELECT grid_fid, continent, c_fid, %s, %s FROM "10k_change_calc"',
                   paste(groupings, collapse = ", "), paste(cols, collapse = ", "))
  grid <- sf::st_drop_geometry(sf::st_read(change_calc_path, query = query, quiet = TRUE))
  check_count(grid, EXPECTED_COUNTS$grid, "grid cells")
  cells <- dplyr::filter(grid,
                         is.na(continent) | !continent %in% EXCLUDED_CONTINENTS,
                         is.na(WWF_biome) | !WWF_biome %in% EXCLUDED_BIOMES)
  tibble::as_tibble(check_count(cells, EXPECTED_COUNTS$evaluated, "evaluated cells"))
}

# One row per hotspot cell, one 0/1 column per service.
read_hotspot_flags <- function(hotspots_path, services = SERVICE_AMOUNTS) {
  query <- sprintf('SELECT grid_fid, %s FROM "hotspots_global_pct"',
                   paste(service_names(services), collapse = ", "))
  hot <- sf::st_drop_geometry(sf::st_read(hotspots_path, query = query, quiet = TRUE))
  tibble::as_tibble(check_count(hot, EXPECTED_COUNTS$hotspot, "hotspot cells"))
}

# Hotspot prevalence by group (the paper's relative prevalence). Each service's denominator is the
# evaluated cells where that service has a value, so coastal risk is compared with coastal cells only.
# Shares are among cells that have a group: about 45% of coastal risk hotspots sit in coastal cells
# with no biome or income group, which would otherwise pull every coastal ratio below 1.
hotspot_prevalence <- function(cells, hot, services = SERVICE_AMOUNTS, groupings = GROUPINGS,
                               exclude_groups = EXCLUDED_GROUPS) {
  cols <- service_pct_cols(services)
  long <- dplyr::bind_rows(lapply(names(cols), function(s) {
    dplyr::tibble(grid_fid = cells$grid_fid, service = s, value = cells[[cols[[s]]]]) |>
      dplyr::bind_cols(cells[groupings]) |>
      dplyr::filter(!is.na(value)) |>
      dplyr::mutate(is_hot = grid_fid %in% hot$grid_fid[hot[[s]] %in% 1])
  }))
  dplyr::bind_rows(lapply(groupings, function(g) {
    long |>
      dplyr::filter(!is.na(.data[[g]]), !.data[[g]] %in% exclude_groups) |>
      dplyr::group_by(service, group = .data[[g]]) |>
      dplyr::summarise(n_total = dplyr::n(), n_hot = sum(is_hot), .groups = "drop") |>
      dplyr::mutate(pct_area = 100 * n_hot / n_total) |>
      dplyr::group_by(service) |>
      dplyr::mutate(global_n_hot = sum(n_hot),
                    pct_share = 100 * n_hot / global_n_hot,
                    grouping_var = g,
                    expected_share = 100 * n_total / sum(n_total),
                    relative_intensity = ifelse(expected_share > 0, pct_share / expected_share, NA)) |>
      dplyr::ungroup() |>
      dplyr::arrange(dplyr::desc(pct_area))
  })) |>
    dplyr::select(service, group, n_total, n_hot, pct_area, global_n_hot, pct_share, grouping_var,
                  expected_share, relative_intensity)
}

# Write a table to CSV and return the path, for file targets.
write_csv_file <- function(x, path) {
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  readr::write_csv(x, path)
  path
}
