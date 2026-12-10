# ==============================================================================
# Socioeconomic variables on the analysis grid (paper Figure 8)
# ==============================================================================
#
# Maps the four variables used to profile hotspots (paper Section 2.3, Table 1, KS heatmap), with the
# same per-cell values the KS tests use (R/pipeline_ks.R): population and GDP summed per 100 km² cell,
# HDI and the subnational Gini coefficient as cell means, all for 2020. Restricted to the evaluated
# cells (data/processed/native_spc/universe_grid_fid.csv).
#
# Data: data/processed/10k_change_calc.gpkg
# Writes: outputs/plots/maps/global_socioeconomic_context_map.png
#
# ==============================================================================

library(sf)
library(ggplot2)
library(scales)
library(dplyr)
library(here)
library(patchwork)
library(rnaturalearth)

source(here("R", "paths.R"))

gpkg_path <- file.path(data_dir(), "processed", "10k_change_calc.gpkg")
universe <- read.csv(here("data", "processed", "native_spc", "universe_grid_fid.csv"))$grid_fid
out_file <- here("outputs", "plots", "maps", "global_socioeconomic_context_map.png")
dir.create(dirname(out_file), recursive = TRUE, showWarnings = FALSE)

q <- paste('SELECT grid_fid, geom, GHS_POP_E2020_GLOBE_sum AS pop,',
           'rast_gdpTot_1990_2020_30arcsec_2020_sum AS gdp,',
           'hdi_raster_predictions_2020_mean AS hdi, rast_adm1_gini_disp_2020_mean AS gini',
           'FROM "10k_change_calc"')
message("Reading ", gpkg_path)
d <- st_read(gpkg_path, query = q, quiet = TRUE) |> filter(grid_fid %in% universe)
message("  ", nrow(d), " evaluated cells")

# cells on the antimeridian stored with vertices at -180 and +180 would draw as lines across the map
width <- vapply(st_geometry(d), function(g) { b <- st_bbox(g); b[["xmax"]] - b[["xmin"]] }, numeric(1))
d <- d[width <= 180, ]
d <- st_transform(d, "EPSG:8857")
world <- ne_countries(scale = "medium", returnclass = "sf") |> st_transform("EPSG:8857")

panel <- function(col, title, legend, palette, log = FALSE, limits = NULL, labels = waiver()) {
  pd <- d |> filter(!is.na(.data[[col]]))
  if (log) pd <- pd |> filter(.data[[col]] > 0)
  ggplot() +
    geom_sf(data = world, fill = "gray90", color = "white", linewidth = 0.2) +
    geom_sf(data = pd, aes(fill = .data[[col]]), color = NA) +
    scale_fill_viridis_c(option = palette, name = legend, trans = if (log) "log10" else "identity",
                         limits = limits, oob = squish, labels = labels) +
    labs(title = title) +
    theme_void() +
    theme(plot.title = element_text(hjust = 0.5, face = "bold", size = 14),
          legend.position = "bottom", legend.title.position = "top",
          legend.title = element_text(hjust = 0.5, size = 11), legend.text = element_text(size = 10),
          legend.key.width = unit(2.2, "cm"), legend.key.height = unit(0.4, "cm"))
}

q01 <- function(x) quantile(x, c(0.01, 0.99), na.rm = TRUE)
short <- label_number(scale_cut = cut_short_scale())

p_pop <- panel("pop", "Population", "People per 100 km² cell, 2020 (log scale)", "inferno", log = TRUE,
               limits = c(1, NA), labels = short)
p_gdp <- panel("gdp", "Gross domestic product", "GDP per 100 km² cell, 2020, PPP US$ (log scale)", "plasma",
               log = TRUE, limits = c(1e4, NA), labels = short)
p_hdi <- panel("hdi", "Human Development Index", "HDI, 2020", "viridis", limits = q01(d$hdi))
p_gini <- panel("gini", "Income inequality", "Gini coefficient of disposable income, 2020", "magma",
                limits = q01(d$gini))

p <- (p_pop + p_gdp) / (p_hdi + p_gini) +
  plot_annotation(tag_levels = "A") & theme(plot.tag = element_text(face = "bold", size = 16))

ggsave(out_file, p, width = 16, height = 10, dpi = 300, bg = "white")
message("Saved ", out_file)
