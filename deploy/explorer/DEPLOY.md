# Hosting the change explorer on a Hetzner Cloud server

The explorer (`scripts/dashboard/app.R`) holds the unpublished results, so it sits behind a password.
Needs: about 9 GB of data (change tiles, grid, coastal points), 1 R process of about 450 MB RAM per visitor
session, and a domain name (or the server's IP with a self-signed certificate).

## One-time server setup

1. Hetzner Cloud console: new project, new server. Ubuntu 24.04, a plan with 8 GB RAM or more and at least
   40 GB disk (a 4 vCPU / 8 GB plan carries a few simultaneous visitors; check the current price list,
   prices changed in 2026). Add your SSH key. Location: Falkenstein, Nuremberg or Helsinki.
2. Firewall: allow 22, 80 and 443 only.
3. Point a domain (an `A` record, for example `explorer.<your-domain>`) at the server's IP.
4. On the server: `curl -fsSL https://get.docker.com | sh`.

## Deploy

1. From this repo on your machine: `deploy/explorer/make_bundle.sh root@<server-ip>` (rsync, resumable;
   the first run moves about 9 GB).
2. On the server, in `/srv/explorer`: `cp .env.example .env`, fill in the domain, the user name and the hash
   (`docker run --rm caddy:2 caddy hash-password --plaintext '<password>'`).
3. `docker compose up -d --build`. The first build takes 10 to 15 minutes (R packages).
4. Open `https://<domain>`, log in, check every tab (Change maps, Hotspot map, Summary, By sub-unit,
   Change in hotspots, About).

## Update

After changing `app.R` or the data: run `make_bundle.sh` again, then on the server
`docker compose up -d --build`. Logs: `docker compose logs -f app`.

## Notes

- The tiles are served by Caddy from disk, not by R, because there are about 1.6 million small files.
- The land-cover tiles are left out until the land-cover module is built (about 3.3 GB more).
- Share the link and the password in separate messages. Remove the server when the review round is over
  (a stopped server is still billed; delete it), or keep it for the portfolio and the land-cover module.
- The data are unpublished. Once the data deposit exists (Zenodo), the password can go.
