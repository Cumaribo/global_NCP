# Hosting the change explorer on Hetzner Cloud, from zero

The explorer (`scripts/dashboard/app.R`) holds unpublished results, so it sits behind a password.
Plan: one small server for 2 to 3 months, then delete it (or hand it to WWF). Cost: a monthly fee of
roughly 10 to 20 euros for the size below (check the price on the order page; Hetzner changed prices in 2026).
Billing is by the hour, so deleting the server stops the charge.

What the app needs: about 9 GB of data (change tiles, grid, coastal points), one R process of about 0.5 to 1 GB shared by all visitors (R handles one calculation at a time, so
simultaneous users wait a few seconds), a domain name, and Docker.

## Part 1. Hetzner account (about 15 minutes, plus verification time)

1. Go to https://www.hetzner.com/cloud and press "Sign up". Use an email you read (verification mail).
2. Fill in name and address. Choose "Private" unless you invoice as a business.
3. Add a payment method (card or PayPal). Hetzner may ask for a photo ID or a small card check before it
   activates a new account. This can take a few hours to a day, so do this part first.
4. Log in to the Cloud Console: https://console.hetzner.cloud
5. Create a project (for example "ncp-explorer"). Everything below lives in this project.
6. Optional but useful: Project > Security > API tokens is not needed. Billing > set a cost alert if offered.

## Part 2. SSH key (once, on your Mac)

```
ssh-keygen -t ed25519 -C "ncp-explorer"      # press Enter for the default file; a passphrase is optional
cat ~/.ssh/id_ed25519.pub                      # copy the whole line
```
In the console: Project > Security > SSH keys > Add SSH key, paste the line, name it "mac".

## Part 3. Firewall (once)

Project > Firewalls > Create firewall, name "web". Inbound rules: TCP 22 (SSH), TCP 80, TCP 443, each from
any IPv4 and IPv6. No other inbound rules. Save.

## Part 4. The server

Project > Servers > Add server.
- Location: Falkenstein, Nuremberg or Helsinki (Germany or Finland).
- Image: Ubuntu 24.04.
- Type: the cheapest shared vCPU **x86** plan with 4 GB RAM and at least 40 GB disk (not the Arm "CAX"
  ones). 4 GB is enough for a handful of co-authors; 8 GB only makes simultaneous users faster.
- Networking: public IPv4 on (needed). IPv6 optional.
- SSH key: tick "mac". Firewall: tick "web". Backups: off (the data live on your Mac; a backup is 20% extra).
- Name: ncp-explorer. Create. After a minute the console shows the server's IPv4 address.

Test the login: `ssh root@<ip>` (answer "yes" to the fingerprint question), then `exit`.

## Part 5. A domain name for the HTTPS certificate

The password page needs HTTPS, and the certificate needs a name. Two options:
- **No domain (simplest):** use `<ip with dashes>.sslip.io`. For the address 203.0.113.5 the name is
  `203-0-113-5.sslip.io`. It points to that IP automatically and Caddy gets a real certificate for it.
- **Your own domain:** add an `A` record, for example `explorer.<your-domain>` > the server's IPv4, and wait
  a few minutes.

## Part 6. Install Docker on the server

```
ssh root@<ip>
curl -fsSL https://get.docker.com | sh
docker --version          # should print a version
exit
```

## Part 7. Send the app and the data (from your Mac, in the repo)

```
caffeinate -i deploy/explorer/make_bundle.sh root@<ip>
```
This copies about 9 GB (about a million small tile files, so expect 20 to 60 minutes the first time). It is
resumable: if it stops, run the same line again. `caffeinate` keeps the Mac awake. The land-cover tiles
(3.3 GB) are left out because the app does not use them yet.

## Part 8. Start it

```
ssh root@<ip>
cd /srv/explorer
cp .env.example .env
nano .env                  # set EXPLORER_DOMAIN, EXPLORER_USER and EXPLORER_PASSWORD_HASH (next line)
docker run --rm caddy:2 caddy hash-password --plaintext 'choose-a-password'   # paste the output as the hash
docker compose up -d --build     # first build: 10 to 15 minutes (R packages)
docker compose ps                # both services "running"
```
Open `https://<domain>`, log in, and click through every tab (Change maps, Hotspot map, Summary,
By sub-unit, Change in hotspots, About). If a page does not load: `docker compose logs -f app` and
`docker compose logs -f caddy`.

A hash that contains `$` characters is fine in `.env`. If Caddy rejects it, wrap the value in single quotes.

## Part 9. Share it

Send the link in the email to the co-authors and the password in a separate message. The page asks for the
user name and password every time the browser is closed.

## Update, stop, delete

- New app code or data: run `make_bundle.sh` again, then on the server `cd /srv/explorer && docker compose up -d --build`.
- Pause the app: `docker compose stop` (the server is still billed).
- End of the review period: Console > the server > Delete. This stops the billing. Also delete the firewall
  and the SSH key if you will not reuse them. The data are safe on your Mac.
- To move it to WWF or to a home server later: the same files work on any machine with Docker; only the
  domain and `.env` change.

## Notes

- The tiles are served by Caddy from disk, not by R, because there are about a million small files.
- The data are unpublished. Once the data deposit exists, the password can go.
