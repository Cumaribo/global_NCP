#!/usr/bin/env bash
# Copy to the server only what the app reads (about 9 GB). The land-cover tiles (3.3 GB), lc_src and
# landcover_grid.rds are not used by the app yet, so they stay at home.
# Usage: deploy/explorer/make_bundle.sh user@server-ip
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
SERVER="$1"
ssh "$SERVER" 'mkdir -p /srv/explorer-data/data/processed/dashboard /srv/explorer-data/outputs/plots/output_plots_diff /srv/explorer/app'
rsync -avh --progress \
  --exclude 'tiles/lc_*' --exclude 'lc_src' --exclude 'landcover_grid.rds' --exclude 'lc_tiles.log' \
  data/processed/dashboard/ "$SERVER:/srv/explorer-data/data/processed/dashboard/"
rsync -avh outputs/plots/output_plots_diff/*_map_data.csv \
  "$SERVER:/srv/explorer-data/outputs/plots/output_plots_diff/"
# the app code and compose files
rsync -avh scripts/dashboard/app.R "$SERVER:/srv/explorer/app/"
rsync -avh deploy/explorer/ "$SERVER:/srv/explorer/"
