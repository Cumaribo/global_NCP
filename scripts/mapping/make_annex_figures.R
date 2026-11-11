# Annex figures in the paper's current style (full names, WWF orange, no in-figure titles):
#   - ES hotspot x land cover conversion driver overlap heatmap, drawn from
#     outputs/tables/hotspot_driver_overlap_by_service.csv (built by the targets pipeline)
#   - KS statistic heatmap, labelled with Cliff's Delta (replaces the separate KS and directionality
#     figures; the Cliff's Delta values are also the Results table)
#
# Usage: Rscript scripts/mapping/make_annex_figures.R [out_root]   (default outputs/plots)

suppressMessages({library(dplyr); library(tidyr); library(readr); library(ggplot2); library(here)})
setwd(here())
source("R/paths.R")

args <- commandArgs(trailingOnly = TRUE)
out_root <- if (length(args)) args[1] else "outputs/plots"

orange <- "#F07D00"
services <- c(N_export = "Nitrogen export", Sed_export = "Sediment export", C_Risk = "Coastal risk",
              Pollination = "Pollination", Nature_Access = "Nature access")
base_theme <- theme_minimal(base_size = 10) +
  theme(panel.grid = element_blank(), axis.text = element_text(size = 9))

# --- driver overlap -------------------------------------------------------------------------------
# Table built by the targets pipeline (driver_overlap target, R/pipeline_attribution.R): share of each
# service's hotspot cells that are also in the top 5% of a land cover conversion driver.
drv <- c(Forest_Loss = "Forest loss", Crop_Exp = "Cropland expansion", Urban_Exp = "Urban expansion",
         Grassland_Loss = "Grassland loss", Grassland_Gain = "Grassland gain")
ov <- read_csv("outputs/tables/hotspot_driver_overlap_by_service.csv", show_col_types = FALSE) |>
  select(service, driver, pct) |>
  mutate(service = factor(services[service], levels = rev(services)), driver = factor(drv[driver], levels = drv))
print(ov |> pivot_wider(names_from = driver, values_from = pct), width = Inf)
p <- ggplot(ov, aes(driver, service, fill = pct)) +
  geom_tile(colour = "white", linewidth = 0.6) +
  geom_text(aes(label = sprintf("%.1f%%", pct)), size = 3.2) +
  scale_fill_gradient(low = "#FFF4E8", high = "#C25E00", name = "Hotspot cells\nalso in a conversion\nhotspot (%)") +
  scale_x_discrete(position = "top", labels = scales::label_wrap(12)) +
  labs(x = NULL, y = NULL) + base_theme
dir.create(file.path(out_root, "drivers"), recursive = TRUE, showWarnings = FALSE)
ggsave(file.path(out_root, "drivers", "heatmap_driver_overlap_pct.png"), p, width = 8, height = 3.4, dpi = 300, bg = "white")

# --- KS heatmap labelled with Cliff's Delta -------------------------------------------------------
vars <- c(GHS_POP_E2020_GLOBE_sum = "Population", rast_gdpTot_1990_2020_30arcsec_2020_sum = "GDP (total)",
          hdi_raster_predictions_2020_mean = "HDI", rast_adm1_gini_disp_2020_mean = "Income inequality (GINI)",
          fields_mehrabi_2017_mean = "Field size")
ks <- read_csv(file.path(data_dir(), "processed", "tables", "ks_results_hot_vs_non.csv"), show_col_types = FALSE) |>
  filter(service %in% names(services), var %in% names(vars)) |>
  mutate(service = factor(services[service], levels = services), var = factor(vars[var], levels = rev(vars)),
         label = sprintf("%+.2f%s", cliffs_delta, ifelse(p_adj < 0.05, "", " (ns)")))
p <- ggplot(ks, aes(service, var, fill = D)) +
  geom_tile(colour = "white", linewidth = 0.6) +
  geom_text(aes(label = label), size = 3.2) +
  scale_fill_gradient(low = "#FFF4E8", high = "#C25E00", name = "KS statistic (D)") +
  scale_x_discrete(position = "top") +
  labs(x = NULL, y = NULL) + base_theme
dir.create(file.path(out_root, "ks"), recursive = TRUE, showWarnings = FALSE)
ggsave(file.path(out_root, "ks", "ks_heatmap.png"), p, width = 8, height = 3.2, dpi = 300, bg = "white")

message("done")
