# Horde & Hearth friends server (the home Linux PC)

This sets up one of Curtis's Linux PCs (Ubuntu, for example the HP Envy) to run the Horde & Hearth server all the
time, reachable from the internet so friends can play. Everything here is free: DuckDNS gives the PC a name, Let's
Encrypt gives the name a real certificate (so the normal game checks it like any website), systemd keeps the server
up. The kit lives in `realm/playtest/server`; the server download (`HordeAndHearth-server-linux.tar.gz` on the
GitHub release) holds it with the server programs.

## What you need

- The Linux PC, plugged in by cable if you can, set never to sleep (Settings > Power > Automatic Suspend: Off).
- A router you can log in to (its address is usually on a sticker: 192.168.1.1 or 192.168.0.1).
- A free DuckDNS account (duckdns.org, sign in with Google, GitHub or Reddit).

## Step 1: pick the name

On duckdns.org add a subdomain, for example `hordeandhearth` (any free one: the full name is then
`hordeandhearth.duckdns.org`). Tell the builder the name if it is not `hordeandhearth`: the game's downloads have the
name inside (`server.cfg`), so a new name needs a new release (or each friend edits `server.cfg`).

## Step 2: the token (stays on the PC, never in git)

The DuckDNS page shows your **token** at the top (it looks like `a1b2c3d4-....`). On the Linux PC, in a terminal:

```
sudo mkdir -p /etc/hordehearth
sudo nano /etc/hordehearth/duckdns.token        # paste the token, save with Ctrl+O, Enter, Ctrl+X
sudo chmod 600 /etc/hordehearth/duckdns.token
```

Anyone with the token can point your name elsewhere: do not post it, put it in a chat or in a screenshot.

## Step 3: install

Download `HordeAndHearth-server-linux.tar.gz` from the release page, then:

```
tar -xzf HordeAndHearth-server-linux.tar.gz
cd hordehearth-server
sudo ./install.sh --domain=hordeandhearth.duckdns.org --email=you@example.com --enable-ufw
```

(`--email` is optional: Let's Encrypt writes only if the certificate is about to run out, which the kit prevents.
`--enable-ufw` turns the firewall on with only the game's ports open, plus SSH if the PC runs it.) The script installs
everything to `/opt/realm`, gets the certificate (this takes a minute or two: it waits for DuckDNS's DNS), starts the
server and ends with `INSTALL ok`. Running it again is safe; it is also how you update (step 6).
`sudo ./install.sh --dry-run --domain=...` shows every change without making one.

## Step 4: the router

In the router's page look for "Port forwarding" (sometimes "Virtual server" or "NAT"). Forward to this PC's local
address (the install prints it; `hostname -I` shows it too):

| What      | Protocol | Ports       |
|-----------|----------|-------------|
| login     | TCP      | 7700        |
| fields    | UDP      | 7800-7815   |

The UDP range is one port for each of the six fields plus ten for vaults, the class trial and a second copy of a busy
field; `status.sh` prints the exact range for your settings. Also give the PC a fixed local address in the router
("DHCP reservation"), or the forwarding breaks when the PC gets a new one.

## Step 5: check

```
/opt/realm/kit/status.sh
```

prints the server up or down, players online, the certificate's days left, the last backup, whether the DuckDNS name
points at this house, the ports to forward, and `STATUS ok` when all is well. From outside (a phone on mobile data, or a
friend) the game should reach the login board.

Playing from the same house: the game connects to the DuckDNS name, which is the house's internet address. Most routers
pass that back inside ("NAT loopback"); if yours does not, the PCs at home cannot connect while friends outside can. Then
add a line `192.168.1.50 hordeandhearth.duckdns.org` (the server PC's local address) to the hosts file of the PCs at home
(Linux `/etc/hosts`, Windows `C:\Windows\System32\drivers\etc\hosts`, edited as administrator).

## Step 6: updating the server

Download the new `HordeAndHearth-server-linux.tar.gz`, unpack it and run `sudo ./install.sh` in it (no flags needed
now; the settings are kept in `/etc/hordehearth/kit.conf`). It installs the new release beside the old one, takes a
verified backup of the store first, switches, and restarts the server: heroes in fields are banked before it stops.
Going back: `sudo -u realm /opt/realm/ops.sh rollback` then `sudo systemctl restart hordehearth` (docs/realm/ops.md).

## What runs, and where

| Thing | Where |
|-------|-------|
| The server | `sudo systemctl status hordehearth` (start, stop, restart the same way). Starts on boot, restarts after a crash; a stop banks every hero in a field first. |
| Logs | `/opt/realm/logs/realm.log` (rotated, 110 MB at most), `journalctl -u hordehearth` |
| Settings | `/etc/hordehearth/kit.conf` (this kit), `/opt/realm/ops.conf` (the server's; install.sh writes the kit's values into it) |
| Store (heroes, items) | `/opt/realm/data/realm.db` |
| Backups | every hour to `/opt/realm/backups` (verified; 48 hourly and 14 daily kept). Nightly: a restore drill, and a copy to `HH_BACKUP_COPY_DIR` if you set one in kit.conf (best: another disk), keeping 14 nights. |
| DuckDNS update | every 5 minutes: `systemctl status hordehearth-duckdns.timer` |
| Certificate | `/opt/realm/tls`, renewed by acme.sh 30 days before it runs out (`hordehearth-cert.timer`, daily). The server restarts on the new one when nobody is connected (`hordehearth-cert-apply.timer`). `/opt/realm/kit/cert.sh show` |
| Flood limits | in ops.conf: 20 connections, 10 new connections per 10 s, 100 requests/s and 400 field packets/s per address; an address over a limit is shut out for 60 s |
| Invite codes | the server asks for them once its release has them (install.sh turns them on: `data/invites.txt`) |

Restore a backup: `sudo systemctl stop hordehearth`, `sudo -u realm /opt/realm/ops.sh restore`, `sudo systemctl start
hordehearth` (the newest backup; name a file to pick another). Kill switches (close logins, freeze trade) and the rest:
`/opt/realm/README.txt` and docs/realm/ops.md.

## If something is wrong

- `STATUS` says the name points elsewhere: the DuckDNS update failed. `journalctl -u hordehearth-duckdns` says why
  (KO = the token or the name is wrong).
- No certificate: `sudo -u realm /opt/realm/kit/cert.sh issue` and read its message.
- Friends cannot connect but `status.sh` is ok: the router forwarding (step 4), or the internet provider blocks
  incoming connections (some mobile and fibre providers share one address among many homes, "CGNAT": then the router's
  internet address differs from the one https://api.ipify.org shows, and only the provider can change that).
