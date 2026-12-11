# Cell-level check for the Sahel belt (West and Central Africa, 0-25 N): within the 8-12 N and 15-18 N bands,
# compare grid cells that gained cropland (>= 10% of the cell, ESA CCI) with all other cells: area-weighted share of
# land where nitrogen export rose / fell strongly (>= 20% relative change). The grid cell is the unit of analysis;
# whole-band averages (sahel_profile.csv) mix both kinds of cell. Same inputs and weights as analysis/sahel_profile.R.
# Output: outputs/tables/change_map_stats_native/sahel_cells_by_cropland.csv. Run from the repo root.
# stands out in the change maps).
#
# For 0.5-degree latitude bands between 0 and 25 N, 17 W to 40 E, area-weighted shares of land with
# strong adverse / favourable change per service (native-pixel aggregates, as in
# analysis/change_map_stats_native.R), next to land cover change in the same bands (10 km grid,
# ESA CCI): share of the cell that switched between natural and transformed (cropland or urban) cover,
# and that became cropland. The natural/transformed switch misses change WITHIN natural cover, so a
# second table gives, per 1-degree band, grassland gain and loss, forest loss and gain and cropland gain
# from the granular metrics (10k_lcc_granular_metrics.gpkg): the 15-18 N band is a grassland gain.
#
# Output: outputs/tables/change_map_stats_native/sahel_profile.csv, sahel_landcover_by_band.csv
# Run from the repo root: Rscript analysis/sahel_profile.R

suppressPackageStartupMessages({library(terra); library(sf); library(dplyr); library(tidyr); library(readr); library(here)})

source(here::here("R", "paths.R"))
nat <- file.path(data_dir(), "processed", "native_spc")
d <- readRDS(file.path(data_dir(), "processed", "dashboard", "grid_dashboard.rds")) |> select(grid_fid)
lcc <- st_read(file.path(data_dir(), "processed", "10k_lcc_granular_metrics.gpkg"),
               query = paste('SELECT grid_fid, Expansion_Gain_Cropland_2020_1992 AS crop_gain',
                             'FROM "10k_lcc_granular_metrics"'), quiet = TRUE) |> st_drop_geometry()
lco <- st_read(file.path(data_dir(), "processed", "10k_lcc_metrics.gpkg"),
               query = 'SELECT grid_fid, Gain_Overall_2020_1992 AS lc_gain, Loss_Overall_2020_1992 AS lc_loss FROM "10k_lcc_metrics"',
               quiet = TRUE) |> st_drop_geometry()
lcc <- full_join(lcc, lco, by = "grid_fid")
cw <- read.csv(file.path(data_dir(), "processed", "lc_grid_fid_to_master_fid_crosswalk.csv")); cw <- cw[cw$valid_match, ]
lcc$master_fid <- cw$master_fid[match(lcc$grid_fid, cw$lc_grid_fid)]
lcc <- lcc[!is.na(lcc$master_fid) & !duplicated(lcc$master_fid), ] |> select(-grid_fid)
attrs <- d |> left_join(lcc, by = c("grid_fid" = "master_fid"))

files <- c(n_export = "n_export_agg_f18.tif")
lk_all <- rast(file.path(nat, "grid_fid_005deg.tif"))
prof <- bind_rows(lapply(names(files), function(svc) {
  a <- rast(file.path(nat, files[[svc]]))
  lk <- crop(lk_all, ext(a), snap = "near"); ext(lk) <- ext(a)
  e <- ext(-17, 40, 0, 25)
  v <- as.data.frame(c(crop(lk, e), crop(a[[c(3, 4, 5)]], e)), xy = TRUE, na.rm = FALSE)
  names(v) <- c("x", "y", "grid_fid", "adv", "fav", "n")
  v |> filter(!is.na(grid_fid), n > 0, grid_fid %in% attrs$grid_fid) |>
    left_join(attrs, by = "grid_fid") |>
    mutate(service = svc, band = floor(y * 2) / 2, w = n * cos(y * pi / 180))
}))

prof$band_grp <- ifelse(prof$y >= 8 & prof$y < 12, "8-12 N", ifelse(prof$y >= 15 & prof$y < 18, "15-18 N", NA))
prof$crop <- ifelse(is.na(prof$crop_gain), NA, ifelse(prof$crop_gain >= 10, "new cropland >= 10% of cell", "less or none"))
res <- prof |> filter(!is.na(band_grp), !is.na(crop)) |> group_by(band_grp, crop) |>
  summarise(share_of_band_land = NA_real_, pct_rose_strongly = 100 * sum(adv * w) / sum(w), pct_fell_strongly = 100 * sum(fav * w) / sum(w), wsum = sum(w), .groups = "drop") |>
  group_by(band_grp) |> mutate(share_of_band_land = 100 * wsum / sum(wsum)) |> ungroup() |> select(-wsum)
write_csv(res, here("outputs", "tables", "change_map_stats_native", "sahel_cells_by_cropland.csv"))
print(as.data.frame(res))
