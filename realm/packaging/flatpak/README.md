# Horde & Hearth as a Flatpak

The Linux client packed as an app for the owner's own store: a self-hosted, GPG-signed Flatpak repository
(not Flathub). Asked for by Curtis on 11 Dec 2026 as the store's first private release; this is packaging only,
the game itself stays shelved (`docs/realm/SHELVED.md`).

| File | What it is |
| --- | --- |
| `io.github.proximo0.HordeAndHearth.yml` | The flatpak-builder manifest. Packs CI's client kit; Godot is not built here. |
| `horde-and-hearth.sh` | The launcher inside the app (`/app/bin/horde-and-hearth`): tells the client which gateway to knock on. |
| `io.github.proximo0.HordeAndHearth.metainfo.xml.in` | The store listing (AppStream); `build_repo.sh` fills the `@...@` fields. |
| `io.github.proximo0.HordeAndHearth.desktop` | The menu entry. |
| `icons/` | 256 px PNG and SVG: the title screen's own emblem (ring of runes round a flame, `ui/title_screen.gd`), same geometry and `UiKit` colours. No new art. |
| `build_repo.sh` | Kit in, signed repository and one-click files out. `HH_FLATPAK ok\|FAIL`. |
| `test_launcher.sh` | 12 checks of the launcher with a stand-in program. `LAUNCHER_TESTS ok\|FAIL`. |

## Build

Needs `flatpak flatpak-builder appstream appstream-compose ostree desktop-file-utils` (Ubuntu 24.04 names), the
signing key in the keyring, and Flathub reachable (the runtime and SDK come from there).

```sh
GATEWAY=play.example.org:7700 \
GPG_KEY=<the key's 40-digit fingerprint> \
REPO_URL=https://store.example.org/repo/ \
SCREENSHOT=picture.png \
realm/packaging/flatpak/build_repo.sh realm-client-linux.tar.gz
```

The kit is the `.tar.gz` inside CI's artifact `realm-client-linux-<ver>` (job `client-linux`), or one made by hand
(`realm/README.md`, "Linux builds"). The script stamps the kit's SHA-256 into a copy of the manifest (the manifest
in git carries zeros and refuses every kit), checks the listing, the desktop file and the manifest, builds, signs
the commit and the summary with `GPG_KEY`, checks the result with the public key alone, and leaves in
`build/hh-flatpak/site/`:

```
repo/                                          the OSTree repository: upload the whole folder
io.github.proximo0.HordeAndHearth.flatpakref   one click: installs the game and adds the store
proximo0.flatpakrepo                           adds the store only
media/io.github.proximo0.HordeAndHearth/       icon.png, screenshot-1.png (the listing links them)
```

The screenshot has to be reachable at its address (`media/.../screenshot-1.png` under the folder above `REPO_URL`)
**before** the build runs: the store's catalog entry is composed during the build, and a picture that cannot be
fetched then is left out of the listing (the script says so when that happens). Upload `media/` first.

`REPO=/path/to/the/store/repo` adds the game to a repository that already holds other apps. `--stage-only` stops
after the checks (no key, no Flathub). `--skip-build` signs and writes the files for an app already in `REPO`.
Every option: `build_repo.sh --help`.

An update is the same command with a newer kit, the same key and the same `REPO`: players' PCs fetch it by
themselves.

The key is never in git and never written by the script (it exports the public half only). Make it once, on the
PC that will sign, and keep an offline copy: `gpg --quick-generate-key "NAME (store signing key)" rsa4096 sign never`,
then `gpg --list-secret-keys --with-colons` shows the fingerprint (the `fpr` line).

## Reaching the server

The client knocks on `127.0.0.1:7700` unless it is started with `-- --gateway=host:port` (`main.gd`). The launcher
adds that argument from, first found: `HH_GATEWAY`, the player's
`~/.var/app/io.github.proximo0.HordeAndHearth/config/gateway.conf`, then the address `build_repo.sh` packed
(`/app/share/horde-and-hearth/gateway.conf`). Nothing in the package weakens TLS: that is decided in
`ui/gw_link.gd` alone.

**Route A, the release kit (what the store should ship).** A release build accepts only a certificate from the
public roots, made out for the name it connects to. So the server needs:

1. a DNS name that points at it (not a bare IP address);
2. a certificate for that name from a public authority (Let's Encrypt is free), given to the gateway:
   `tls_cert` and `tls_key` in `ops.conf` (`realm-gateway --tls-cert=fullchain.pem --tls-key=privkey.pem`);
3. `dev_login = yes` in `ops.conf` for now: the name spelled at the door is the only login the client has (Steam
   login is not built). It has no password, so anyone who has the app can enter under any name. Fit for a closed
   test among people Curtis trusts, not for a public listing;
4. the gateway's TCP port (7700) and the field hosts' UDP ports (`--field-port`, 7800 and up) open to players.

Then `GATEWAY=that.name:7700`.

**Route B, the debug kit (a private test only).** With no DNS name yet, the gateway can run with its own
self-signed certificate (`--dev-cert`, `tls_dev_cert`), and only a debug build of the client can trust it. Pack
CI's `realm-playtest-linux` kit and the certificate file (never the key):

```sh
GATEWAY=<the gateway's --public-host>:7700 DEV_CERT=realm.db.dev-cert.pem ... build_repo.sh realm-playtest-linux.tar.gz
```

The connection is still encrypted and the client trusts exactly that one certificate. But it is a debug build:
slower, and it also obeys `--plain`. `build_repo.sh` reads from the program itself whether a kit is release or
debug, refuses `DEV_CERT` with a release kit, and refuses a file that holds a private key.

## Checked on 11 Dec 2026, and not

Checked on the build machine (Ubuntu 24.04, Flatpak 1.14.6, flatpak-builder 1.4.2, AppStream 1.0.2) with a
throw-away signing key. Flathub could not be reached from there, so the SDK and the runtime were a **stand-in made
from that machine's own Ubuntu libraries**, named 26.08 so that the manifest finds them. With that, the real tools
ran from end to end:

- `build_repo.sh` from the kit to a signed repository: flatpak-builder ran the manifest in its sandbox, composed
  the catalog, exported and signed. The installed program and module are byte for byte the kit's: nothing was
  stripped.
- `flatpak install` from the written `.flatpakref` adds the remote and installs the app. A remote added with a
  different key is refused. With the zeros unstamped, flatpak-builder stops with "Wrong sha256 checksum".
- `flatpak run`, in the sandbox, on an X display: the launcher passes the packed gateway, the native module
  loads, the title shows that address, and saves went to `~/.var/app/<id>/data/godot/app_userdata/` (since 12 Dec the project names its own folder:
  `~/.var/app/<id>/data/horde-and-hearth/`).
- Route B in the sandbox: the debug kit, with a gateway's certificate packed, logs in to that gateway (started
  there with `--dev-login --dev-cert`) and reaches the hero builder. The release kit, run directly against the
  same gateway, is refused at the handshake, as it must be. Route A needs a real name and certificate: not tried.
- `appstreamcli validate` (one pedantic note: the id has capital letters) and `desktop-file-validate` pass.

Not checked: **the real Freedesktop 26.08 runtime** (its graphics, sound and shell), a real desktop (Wayland,
Xwayland, a sound server, a graphics card), and the click-through in GNOME Software and KDE Discover. First thing
to do on a PC that reaches Flathub: run `build_repo.sh`, install from the `.flatpakref`, play.

In a container with no system D-Bus, `flatpak run` stops with "Could not connect: No such file or directory". A
private bus standing in for it gets it going: `dbus-run-session`, with `DBUS_SYSTEM_BUS_ADDRESS` set to the
session bus's address.

## For Curtis to confirm

- **The app id** `io.github.proximo0.HordeAndHearth` is close to permanent once players have installed (saves
  and the store's records hang on it). With a domain of his own it would be `tld.domain.HordeAndHearth`: decide
  before the first player installs.
- **The age rating** (OARS, in the metainfo) is a first reading: fantasy violence moderate, dead bodies (the
  undead) mild, free chat between players. No money, no gambling.
- **The listing's words**, the AI line among them ("nearly all of the code and the pictures were written or
  drawn with AI tools"). AppStream has no field for that, so it is a sentence in the description and a `custom`
  value.
- **The store's name**: `STORE_TITLE` and `REMOTE_NAME` default to "Proximo0 Games" and `proximo0`.
