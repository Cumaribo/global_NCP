# ==============================================================================
# Land cover conversion hotspots (paper supplement, Figure 12A): top 5% of conversion for each of the five
# types; a cell in the top 5% for more than one type is "multiple drivers". Same classification as
# make_lcc_overview_map.R, redrawn for the paper: no title, no Antarctica, sized for a 2400 px wide panel.
# Output: outputs/plots/maps/lcc_conversion_hotspots_paper.png (2400 px wide); then
# analysis/plot_figure_lcc_combined.py stacks it with the overlap heat map as panel B.
# ==============================================================================
suppressPackageStartupMessages({ library(sf); library(ggplot2); library(dplyr); library(here)
  library(rnaturalearth); library(stringr) })
source(here("R", "paths.R"))

gpkg <- file.path(data_dir(), "processed", "hotspots", "drivers_by_group", "pct", "global", "hotspots_global_pct.gpkg")
d <- st_read(gpkg, quiet = TRUE) |>
  st_wrap_dateline(options = c("WRAPDATELINE=YES", "DATELINEOFFSET=180")) |>
  st_transform("EPSG:8857") |>
  mutate(hotspot_count = coalesce(as.numeric(hotspot_count), 0), hotspot_services = coalesce(hotspot_services, ""),
         Driver = case_when(
           hotspot_count > 1 ~ "Multiple types",
           str_detect(hotspot_services, "Forest_Loss") ~ "Forest loss",
           str_detect(hotspot_services, "Crop_Exp") ~ "Cropland expansion",
           str_detect(hotspot_services, "Urban_Exp") ~ "Urban expansion",
           str_detect(hotspot_services, "Grassland_Loss") ~ "Grassland loss",
           str_detect(hotspot_services, "Grassland_Gain") ~ "Grassland gain",
           TRUE ~ NA_character_),
         Driver = factor(Driver, levels = c("Forest loss", "Cropland expansion", "Urban expansion",
                                            "Grassland loss", "Grassland gain", "Multiple types"))) |>
  filter(!is.na(Driver))
message("conversion hotspot cells: ", nrow(d)); print(table(d$Driver))

world <- ne_countries(scale = "medium", returnclass = "sf") |> filter(name != "Antarctica") |> st_transform("EPSG:8857")
cols <- c("Forest loss" = "#2ca25f", "Cropland expansion" = "#e69138", "Urban expansion" = "#e41a1c",
          "Grassland loss" = "#fdbf6f", "Grassland gain" = "#ffff99", "Multiple types" = "#984ea3")

p <- ggplot() +
  geom_sf(data = world, fill = "gray95", color = "gray80", linewidth = 0.1) +
  geom_sf(data = d, aes(fill = Driver), color = NA) +
  scale_fill_manual(values = cols, name = NULL, drop = FALSE) +
  guides(fill = guide_legend(nrow = 1, byrow = TRUE)) +
  coord_sf(crs = "+proj=eqearth", ylim = c(-6.6e6, 8.5e6), expand = FALSE) +
  theme_void() +
  theme(legend.position = "bottom", legend.text = element_text(size = 8), legend.key.size = unit(0.35, "cm"), legend.margin = margin(0, 0, 0, 0),
        plot.background = element_rect(fill = "white", color = NA), plot.margin = margin(2, 2, 2, 2))
out <- here("outputs", "plots", "maps", "lcc_conversion_hotspots_paper.png")
ggsave(out, p, width = 8, height = 4.2, dpi = 300, bg = "white")
message("saved ", out)
