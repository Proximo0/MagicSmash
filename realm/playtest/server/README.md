# Horde & Hearth friends server (the home Linux PC)

This sets up one of Curtis's Linux PCs (Ubuntu, for example the HP Envy) to run the Horde & Hearth server all the
time, reachable from the internet so friends can play. Everything here is free: DuckDNS gives the PC a name, Let's
Encrypt gives the name a real certificate (so the normal game checks it like any website), systemd keeps the server
up. The kit lives in `realm/playtest/server`; the server download (`HordeAndHearth-server-linux.tar.gz` on the
GitHub release) holds it with the server programs, and `install_server.sh` (realm/packaging) fetches and runs it.

## What you need

- The Linux PC, plugged in by cable if you can, set never to sleep (Settings > Power > Automatic Suspend: Off), with
  SSH on if you set it up from another PC (`sudo apt install openssh-server`).
- A free DuckDNS account (duckdns.org, sign in with Google, GitHub or Reddit). That is the only account; friends need
  nothing but the game and an invite code.

## Step 1: the name (once, in a browser)

On duckdns.org add a subdomain, for example `hordeandhearth` (the full name is then `hordeandhearth.duckdns.org`).
Leave the page open: step 2 asks for the **token** shown at its top. The game's downloads name the server
(`server.cfg`); if your name is not `hordeandhearth`, tell the builder (the repository variable `HH_SERVER_HOST` sets
it for the next release) or each player edits `server.cfg`.

## Step 2: install (one command, from any PC)

```
ssh -t hp 'curl -fsSL https://github.com/Proximo0/MagicSmash/releases/download/hh-friends/install_server.sh -o /tmp/hh-install.sh && sudo bash /tmp/hh-install.sh --domain=hordeandhearth.duckdns.org'
```

(`hp` is how you reach the PC with ssh; on the PC itself leave out `ssh -t hp '...'`.) It asks for your sudo password
and, the first time, the DuckDNS token (paste it; it is not shown and goes only into `/etc/hordehearth/duckdns.token`,
readable by root and the server). Then it downloads the newest server, checks it, and installs everything to
`/opt/realm`: the server (starts on boot, restarts after a crash, a stop banks every hero), the router's ports, the
DuckDNS name, a Let's Encrypt certificate (a minute or two), backups, the firewall rules and `status.sh`. It ends with
`INSTALL ok` and prints **FIRST INVITE CODE: XXXX-XXXX**: send that code to your friends.
Options: `--enable-ufw` also switches the firewall on (SSH stays allowed); `--dry-run` shows every change without making
one. With the file at hand, `ssh hp 'sudo bash -s -- --domain=...' < install_server.sh` works too, but cannot ask for
the token or a password (put the token file there first).

## Step 3: check

```
ssh hp /opt/realm/kit/status.sh
```

prints the server up or down, players online, whether the router opened the ports, the certificate's days left, the
last backup, whether the DuckDNS name points at this house, the invite codes, and `STATUS ok` when all is well.

**The router.** Nobody forwards ports by hand: `hordehearth-portmap` asks the router to open TCP 7700 and UDP
7800-7815 (UPnP, which nearly every home router has on; NAT-PMP otherwise), renews them every half hour, and closes them
when the server stops. If the router refuses (UPnP switched off), `status.sh` says `ports: NOT all open` and prints the
one-time steps: in the router's page either switch UPnP on, or forward those ports to the PC's local address and give
the PC a fixed address there ("DHCP reservation"). The UDP range is one port for each of the six fields plus ten for
vaults, the class trial and a second copy of a busy field.

Playing from the same house: the game connects to the DuckDNS name, which is the house's internet address. Most routers
pass that back inside ("NAT loopback"); if yours does not, the PCs at home cannot connect while friends outside can. Then
add a line `192.168.1.50 hordeandhearth.duckdns.org` (the server PC's local address) to the hosts file of the PCs at home
(Linux `/etc/hosts`, Windows `C:\Windows\System32\drivers\etc\hosts`, edited as administrator).

## Invite codes and passwords

```
sudo /opt/realm/kit/invite.sh               # list the codes
sudo /opt/realm/kit/invite.sh new           # one more code (prints INVITE XXXX-XXXX)
sudo /opt/realm/kit/invite.sh remove CODE   # retire a code (accounts made with it stay)
sudo /opt/realm/kit/invite.sh password NAME # a friend forgot her password: her next sign-in sets a new one
```

## Updating the server

Run the step 2 command again (the name is kept, so `--domain` may be left out). It installs the newest release beside
the old one, takes a verified backup of the store first, switches, and restarts the server: heroes in fields are banked
before it stops. The store, the settings and the invite codes are kept.
Going back: `sudo -u realm /opt/realm/ops.sh rollback` then `sudo systemctl restart hordehearth` (docs/realm/ops.md).

## Your Linux PCs (to play)

```
ssh pc 'bash -s' < install_pc.sh
```

(or on the PC: `curl -fsSL https://github.com/Proximo0/MagicSmash/releases/download/hh-friends/install_pc.sh | bash`)
installs or updates the game in `~/HordeAndHearth` with a menu entry and a desktop shortcut, playing on the friends
server. It never touches `~/HordeAndHearthPlaytest`. Saved settings live outside the folder, so updates keep them.

## What runs, and where

| Thing | Where |
|-------|-------|
| The server | `sudo systemctl status hordehearth` (start, stop, restart the same way). Starts on boot, restarts after a crash; a stop banks every hero in a field first. |
| Logs | `/opt/realm/logs/realm.log` (rotated, 110 MB at most), `journalctl -u hordehearth` |
| Settings | `/etc/hordehearth/kit.conf` (this kit), `/opt/realm/ops.conf` (the server's; install.sh writes the kit's values into it) |
| Store (heroes, items) | `/opt/realm/data/realm.db` |
| Backups | every hour to `/opt/realm/backups` (verified; 48 hourly and 14 daily kept). Nightly: a restore drill, and a copy to `HH_BACKUP_COPY_DIR` if you set one in kit.conf (best: another disk), keeping 14 nights. |
| Router ports | `systemctl status hordehearth-portmap` (starts and stops with the server; `journalctl -u hordehearth-portmap` shows what the router said); `HH_PORTMAP=no` in kit.conf turns it off |
| Invite codes | `/opt/realm/data/invites.txt`, one a line, read at each sign-up (`kit/invite.sh`) |
| DuckDNS update | every 5 minutes: `systemctl status hordehearth-duckdns.timer` |
| Certificate | `/opt/realm/tls`, renewed by acme.sh 30 days before it runs out (`hordehearth-cert.timer`, daily). The server restarts on the new one when nobody is connected (`hordehearth-cert-apply.timer`). `/opt/realm/kit/cert.sh show` |
| Flood limits | in ops.conf: 20 connections, 10 new connections per 10 s, 100 requests/s and 400 field packets/s per address; an address over a limit is shut out for 60 s |

Restore a backup: `sudo systemctl stop hordehearth`, `sudo -u realm /opt/realm/ops.sh restore`, `sudo systemctl start
hordehearth` (the newest backup; name a file to pick another). Kill switches (close logins, freeze trade) and the rest:
`/opt/realm/README.txt` and docs/realm/ops.md.

## If something is wrong

- `STATUS` says the name points elsewhere: the DuckDNS update failed. `journalctl -u hordehearth-duckdns` says why
  (KO = the token or the name is wrong).
- No certificate: `sudo -u realm /opt/realm/kit/cert.sh issue` and read its message.
- Friends cannot connect but `status.sh` is ok: the internet provider may block
  incoming connections (some mobile and fibre providers share one address among many homes, "CGNAT": then the router's
  internet address differs from the one https://api.ipify.org shows, and only the provider can change that).
