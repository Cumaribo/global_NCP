# Change explorer (scripts/dashboard/app.R) as a container. The data are NOT in the image: they are
# mounted from /srv/explorer-data on the server (see DEPLOY.md).
FROM rocker/r-ver:4.4.2

RUN apt-get update && apt-get install -y --no-install-recommends \
      libcurl4-openssl-dev libssl-dev libxml2-dev libfontconfig1-dev libfreetype6-dev \
      libpng-dev libharfbuzz-dev libfribidi-dev libtiff5-dev libjpeg-dev libuv1 \
    && rm -rf /var/lib/apt/lists/*

# Packages the app loads (here finds the project root through the .here file below)
RUN R -e "options(repos = c(CRAN = 'https://packagemanager.posit.co/cran/__linux__/jammy/latest')); \
          install.packages(c('shiny','bslib','leaflet','dplyr','ggplot2','patchwork','here','markdown'))"

WORKDIR /srv/explorer
COPY app/ /srv/explorer/scripts/dashboard/
RUN touch /srv/explorer/.here
# data/processed/dashboard and outputs/plots/output_plots_diff are mounted at run time

EXPOSE 3838
CMD ["R", "-e", "shiny::runApp('/srv/explorer/scripts/dashboard', host = '0.0.0.0', port = 3838)"]
