# Socioeconomic profile of hotspots (paper WHO section) for the targets pipeline (_targets.R).
# Ports analysis/KS_tests_hotspots.qmd (KS tests and Cliff's delta) and
# analysis/ks_hotspots_stratified.R (Cliff's delta pooled, within region, within country).
#
# Groups: for each service, its hotspot cells against background cells, the non-hotspot cells
# inside the 47.5th-52.5th percentile band of that service's SPC. Both percentiles are 0 for all five
# services, so in practice the background is the cells with no change in the service.

KS_VARS <- c("rast_gdpTot_1990_2020_30arcsec_2020_sum", "GHS_POP_E2020_GLOBE_sum",
             "fields_mehrabi_2017_mean", "hdi_raster_predictions_2020_mean",
             "rast_adm1_gini_disp_2020_mean")

# Hotspot and background rows (one per cell and service) with the covariates.
# hot: one row per (grid_fid, service) hotspot. Row order follows plt_long (by cell), and service
# is a factor in service_names() order: run_ks_hot_vs_non() samples the background per service in
# that order, so both orders are part of what makes the seeded result reproducible.
ks_data <- function(plt_long_path, hot, services = SERVICE_AMOUNTS, vars = KS_VARS) {
  svc <- service_names(services)
  pl <- readRDS(plt_long_path) |>
    dplyr::filter(service %in% svc,
                  !continent %in% EXCLUDED_CONTINENTS, !WWF_biome %in% EXCLUDED_BIOMES) |>
    dplyr::select(fid, service, pct_chg, dplyr::all_of(vars), region_wb, nev_name) |>
    dplyr::mutate(is_hot = paste(fid, service) %in% paste(hot$grid_fid, hot$service),
                  service = factor(service, levels = svc))
  background <- pl |>
    dplyr::filter(!is_hot) |>
    dplyr::group_by(service) |>
    dplyr::filter(pct_chg >= stats::quantile(pct_chg, 0.475, na.rm = TRUE),
                  pct_chg <= stats::quantile(pct_chg, 0.525, na.rm = TRUE)) |>
    dplyr::ungroup()
  list(hot = dplyr::filter(pl, is_hot), background = background)
}

# KS tests and Cliff's delta per service and covariate; the background is sampled to the hotspot
# count per service (seed 42 inside run_ks_hot_vs_non(), R/ks_hotspots.R).
ks_tests <- function(d, vars = KS_VARS) {
  run_ks_hot_vs_non(hotspots_df = d$hot, inverse_df = d$background, vars = vars,
                    include_services = levels(d$hot$service), sampling = "match_hot",
                    nonhot_cap = 100000L, permute_n = 0, compute_one_sided = TRUE,
                    adjust_method = "BH")
}

# Cliff's delta (ties count 0), O(n log n)
cliffs_delta <- function(x, y) {
  x <- x[is.finite(x)]; y <- y[is.finite(y)]
  if (length(x) < 2 || length(y) < 2) return(NA_real_)
  ys <- sort(y)
  lt <- findInterval(x, ys, left.open = TRUE); le <- findInterval(x, ys)
  mean(lt - (length(ys) - le)) / length(ys)
}

# Within-stratum Cliff's delta, strata combined with weights n_hot * n_background.
cliffs_delta_within <- function(val, hot, stratum) {
  per <- dplyr::tibble(val, hot, s = stratum) |>
    dplyr::filter(is.finite(val), !is.na(s)) |>
    dplyr::group_by(s) |>
    dplyr::summarise(nh = sum(hot), nb = sum(!hot),
                     dl = if (nh >= 2 && nb >= 2) cliffs_delta(val[hot], val[!hot]) else NA_real_,
                     .groups = "drop") |>
    dplyr::filter(!is.na(dl))
  w <- as.numeric(per$nh) * per$nb
  sum(per$dl * w) / sum(w)
}

# Robustness to geography: Cliff's delta for Gini, HDI and GDP per capita pooled, within World Bank
# region and within country. A pooled signal that vanishes within countries comes from which
# countries the hotspots are in, not from where they sit inside them. gini_clean drops the Gini
# layer's impossible values (Suriname and French Guiana carry 1.39; Guyana about 0.78).
ks_stratified <- function(d) {
  dplyr::bind_rows(dplyr::mutate(d$hot, hot = TRUE), dplyr::mutate(d$background, hot = FALSE)) |>
    dplyr::mutate(service = as.character(service),
                  gini = rast_adm1_gini_disp_2020_mean,
                  gini_clean = dplyr::if_else(gini > 0.75 & nev_name %in% c("Suriname", "France", "Guyana"),
                                              NA_real_, gini),
                  hdi = hdi_raster_predictions_2020_mean,
                  pop = GHS_POP_E2020_GLOBE_sum,
                  gdp_pc = dplyr::if_else(pop >= 1, rast_gdpTot_1990_2020_30arcsec_2020_sum / pop, NA_real_)) |>
    dplyr::group_by(service) |>
    dplyr::group_modify(function(g, ...) {
      dplyr::bind_rows(lapply(c("gini", "gini_clean", "hdi", "gdp_pc"), function(v) {
        dplyr::tibble(var = v, n_hot = sum(g$hot & is.finite(g[[v]])), n_bg = sum(!g$hot & is.finite(g[[v]])),
                      pooled = cliffs_delta(g[[v]][g$hot], g[[v]][!g$hot]),
                      within_region = cliffs_delta_within(g[[v]], g$hot, g$region_wb),
                      within_country = cliffs_delta_within(g[[v]], g$hot, g$nev_name),
                      pct_hot_in_lac = 100 * mean(g$region_wb[g$hot] == "Latin America & Caribbean", na.rm = TRUE),
                      pct_bg_in_lac = 100 * mean(g$region_wb[!g$hot] == "Latin America & Caribbean", na.rm = TRUE))
      }))
    }) |>
    dplyr::ungroup()
}
