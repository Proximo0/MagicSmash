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
7800 (UPnP, which nearly every home router has on; NAT-PMP otherwise), renews them every half hour, and closes them
when the server stops. If the router refuses (UPnP switched off), `status.sh` says `ports: NOT all open` and prints the
one-time steps: in the router's page either switch UPnP on, or forward those ports to the PC's local address and give
the PC a fixed address there ("DHCP reservation"). Every field, vault, the class trial and a second copy of a busy
field share the one UDP port.

Playing from the same house (not with `--reach=tailscale`, see below): the game connects to the DuckDNS name, which is the house's internet address. Most routers
pass that back inside ("NAT loopback"); if yours does not, the PCs at home cannot connect while friends outside can. Then
add a line `192.168.1.50 hordeandhearth.duckdns.org` (the server PC's local address) to the hosts file of the PCs at home
(Linux `/etc/hosts`, Windows `C:\Windows\System32\drivers\etc\hosts`, edited as administrator).

## Friends over Tailscale (when the internet line lets nothing in)

Some internet lines let no connection in from outside, whatever the router says: T-Mobile Home Internet and other
mobile or "5G home" lines share one internet address among many homes (CGNAT), and they have no UPnP. `status.sh`
then says the router's address is a private one or differs from the internet's. The way round it is Tailscale (free
for this): a private network between your PCs and your friends' PCs. The game still connects to
`hordeandhearth.duckdns.org` with the real certificate; that name simply points at the server's Tailscale address
(100.x.y.z) instead of the house, and only people on Tailscale with the server shared to them can reach it.

**Once, on the server PC** (Tailscale already runs on it: `tailscale ip -4` prints its 100.x address). Run the
install with `--reach=tailscale` (from the PC you control the cluster with; it keeps the store, the settings, the
token and the invite codes, and remembers the choice for every later update):

```
kubectl debug node/k8s-worker2 -q -it --image=ubuntu --profile=sysadmin -- chroot /host bash -c "curl -fsSL https://github.com/Proximo0/MagicSmash/releases/download/hh-friends/install_server.sh -o /tmp/hh-install.sh && bash /tmp/hh-install.sh --reach=tailscale"
```

It points the DuckDNS name at the Tailscale address (every 5 minutes, like before), switches off the router port
opener, lets the game's ports in on Tailscale only (ufw, `tailscale0`) and ends with `INSTALL ok`. `status.sh` then
shows `reach: tailscale (100.x.y.z), tailscale up` where the router line was. `--reach=public` goes back.
Until a release holds this option, take the script and the kit from the repository's main branch instead: replace the
`curl` address with `https://raw.githubusercontent.com/Proximo0/MagicSmash/main/realm/packaging/install_server.sh` and
add `--kit=main`. In the admin console, also choose **Disable key expiry** in the server PC's `...` menu, or
Tailscale signs it out after 180 days and nobody can connect.

**For each friend** (you do step 1, the friend does 2 to 4):

1. In the Tailscale admin console (https://login.tailscale.com/admin/machines) find the server PC, click the `...`
   menu at the end of its line, **Share...**, enter the friend's email address and send. (If you ever changed the
   access rules, "Access controls", from the default, they must let shared users reach TCP 7700 and UDP 7800.)
2. The friend installs Tailscale and signs in with any account (Google, Microsoft, GitHub or an email):
   Windows https://tailscale.com/download/windows, Linux https://tailscale.com/download/linux
   (`curl -fsSL https://tailscale.com/install.sh | sh`, then `sudo tailscale up`).
3. The friend opens the email from Tailscale and clicks **Accept**: the server PC now shows in their Tailscale.
4. The friend installs the game (the Windows installer or the Linux download from the hh-friends release), starts it,
   makes an account with the **invite code** you sent, and plays. Tailscale must be running whenever they play.

**Your own PCs at home** need Tailscale too: the name points at the 100.x address, which only Tailscale reaches, even
from the same house. Yours already run it (the same account as the server, so nothing to share). The hosts-file trick
in step 3 is not needed with Tailscale.

## Friends behind CGNAT: playit.gg (friends set up nothing)

For a line that lets nothing in (T-Mobile Home Internet: CGNAT, no UPnP) without asking friends to install anything:
playit.gg, a free tunnel service. Its small program (the "agent", from playit's own package repository) runs on the
server PC and keeps a connection out to playit.gg; playit gives you two internet addresses that lead back to the
server's two ports. Friends' games connect to those addresses; the login is still encrypted end to end with the real
certificate of `hordeandhearth.duckdns.org` (playit only passes the bytes on). The server's one UDP port carries every
field, so two tunnels are all it takes.

**On the server PC, once** (it keeps the store, the settings, the token and the invite codes, and remembers the choice):

1. Install with `--reach=playit` (from another PC: put `ssh -t hp '...'` round it as in step 2):
   ```
   curl -fsSL https://github.com/Proximo0/MagicSmash/releases/download/hh-friends/install_server.sh -o /tmp/hh-install.sh && sudo bash /tmp/hh-install.sh --reach=playit
   ```
   Until a release holds this option, take the script and kit from the branch instead: use
   `https://raw.githubusercontent.com/Proximo0/MagicSmash/hh-one-port/realm/packaging/install_server.sh` and add
   `--kit=hh-one-port` (the server programs must be a release with the one UDP port too: wait for that release).
   It installs the playit agent (`playit.service`), points `hordeandhearth.duckdns.org` at the PC's home address
   (192.168.12.22) for the PCs at home, stops the router port opener, and lets TCP 7700 and UDP 7800 in from the home
   network only.
2. **Claim the agent:** the install prints a link `https://playit.gg/claim/...` (or says to run `sudo playit setup`,
   which prints it). Open it in a browser, make a free playit.gg account or log in, press **Claim**.
3. **Make two tunnels** on playit.gg (**Tunnels**, **Add tunnel**), both to this PC, local address `127.0.0.1`:
   - **UDP**, local port **7800** (the fields);
   - **TCP**, local port **7700** (login, towns, chat). If plain TCP is marked Premium on the free plan, pick a TCP game
     type such as **Minecraft Java** and set the local port to 7700: it only carries bytes. (Or playit Premium.)
   Each tunnel then shows its address, like `abc-def.gl.at.ply.gg:41234`.
4. Tell the server both addresses:
   ```
   sudo /opt/realm/kit/set-public.sh --tcp=TCP_TUNNEL_ADDRESS --udp=UDP_TUNNEL_ADDRESS
   ```
   It writes them into `/etc/hordehearth/kit.conf`, sets what the server tells games, restarts it (heroes in fields are
   banked first) and prints the line the friends' games need: `connect = TCP_TUNNEL_ADDRESS`.
5. Give that address to the release: on GitHub, the repository's Settings > Secrets and variables > Actions >
   Variables, set **HH_SERVER_CONNECT** to the TCP tunnel address. Every download built after that (Windows installer,
   Linux download) has it in its `server.cfg`, so friends just install, make an account with the invite code and play.
   (A copy already installed: add the line `connect = TCP_TUNNEL_ADDRESS` to its `server.cfg`.)
6. `status.sh` shows `reach: playit.gg, agent up` and both tunnels where the router line was.

**Your own PCs at home** play directly, not through playit: install with `install_pc.sh --direct` (it drops the
`connect` line), and if the router hides private addresses from DNS add `192.168.12.22 hordeandhearth.duckdns.org` to
`/etc/hosts` (Windows: `C:\Windows\System32\drivers\etc\hosts`; delete the `connect` line of its `server.cfg`). The
server sees they are at home and keeps their field traffic at home too.

The tunnel addresses stay the same while the tunnels exist. Deleting and remaking a tunnel gives a new address: run
step 4 again (and 5 for the TCP one).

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
| Router ports | `systemctl status hordehearth-portmap` (starts and stops with the server; `journalctl -u hordehearth-portmap` shows what the router said); `HH_PORTMAP=no` in kit.conf turns it off, and `HH_REACH=tailscale` does not use it |
| Reach | `HH_REACH` in kit.conf: `public` (through the router), `tailscale` (Friends over Tailscale) or `playit` (Friends behind CGNAT: playit.gg, the tunnels in `HH_TUNNEL_TCP`/`HH_TUNNEL_UDP`); set by `install_server.sh --reach=` and `kit/set-public.sh` |
| playit agent | `systemctl status playit`, `journalctl -u playit` (with `HH_REACH=playit`) |
| Invite codes | `/opt/realm/data/invites.txt`, one a line, read at each sign-up (`kit/invite.sh`) |
| DuckDNS update | every 5 minutes: `systemctl status hordehearth-duckdns.timer` |
| Certificate | `/opt/realm/tls`, renewed by acme.sh 30 days before it runs out (`hordehearth-cert.timer`, daily). The server restarts on the new one when nobody is connected (`hordehearth-cert-apply.timer`). `/opt/realm/kit/cert.sh show` |
| Flood limits | in ops.conf: 20 connections, 10 new connections per 10 s, 100 requests/s per address, and 400 field packets/s per game connection (counted per connection, so it holds behind playit); one over a limit is shut out for 60 s |

Restore a backup: `sudo systemctl stop hordehearth`, `sudo -u realm /opt/realm/ops.sh restore`, `sudo systemctl start
hordehearth` (the newest backup; name a file to pick another). Kill switches (close logins, freeze trade) and the rest:
`/opt/realm/README.txt` and docs/realm/ops.md.

## If something is wrong

- `STATUS` says the name points elsewhere: the DuckDNS update failed. `journalctl -u hordehearth-duckdns` says why
  (KO = the token or the name is wrong).
- No certificate: `sudo -u realm /opt/realm/kit/cert.sh issue` and read its message.
- Friends cannot connect but `status.sh` is ok: the internet provider may block
  incoming connections (some mobile and fibre providers share one address among many homes, "CGNAT": then the router's
  internet address differs from the one https://api.ipify.org shows, and only the provider can change that). Use
  Friends over Tailscale.
- With Tailscale, a friend cannot connect: their Tailscale must be running and show the server PC (the share was
  accepted); `ping` the 100.x address from their PC to check.
- With playit, nobody from outside can connect: `status.sh` (agent up? tunnels set?), `journalctl -u playit`, and on
  playit.gg that both tunnels point at 127.0.0.1 ports 7700 (TCP) and 7800 (UDP). A friend's game can check the login
  path itself: `HordeAndHearth -- --check-server` prints `CHECK_SERVER ok` when the tunnel and certificate work.
