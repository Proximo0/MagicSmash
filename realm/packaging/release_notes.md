**Horde & Hearth @VERSION@**: a test build for Curtis's friends. It plays on Curtis's server (`@SERVER@`).

### Windows
1. Download **HordeAndHearth-Setup.exe** and run it.
2. Windows SmartScreen may say "Windows protected your PC": the game is not signed. Click **More info**, then
   **Run anyway**. Your browser may also ask whether to keep the file: choose Keep.
3. The installer needs no admin rights. It puts the game in your user folder, adds a Start menu entry and a desktop
   shortcut, and can be removed in Settings > Apps. A newer installer updates it in place.

### Linux
In a terminal: `curl -fsSL https://github.com/Proximo0/MagicSmash/releases/download/@TAG@/install_pc.sh | bash`
(installs or updates the game in `~/HordeAndHearth` with a menu entry and a desktop shortcut). By hand instead:
download **HordeAndHearth-linux.tar.gz**, `tar -xzf HordeAndHearth-linux.tar.gz`, run
`./horde-and-hearth/horde-and-hearth.sh` (or `./horde-and-hearth/install-desktop.sh` once for a menu entry).

### Playing
Make an account with the **invite code Curtis gives you** (ask him; it is not written here), a name and a password.
Nothing to set up on your router or firewall. If the game cannot reach the server, Curtis's PC may be off: try again
later.

The server address is in `server.cfg` in the game's folder (Windows: `%LOCALAPPDATA%\Programs\Horde and Hearth`).

### For the server PC
**install_server.sh** installs or updates the server in one go (it downloads **HordeAndHearth-server-linux.tar.gz**;
steps in its `hordehearth-server/README.md`). The downloads hold no keys, tokens or player data.

SHA-256 of every file: SHA256SUMS.txt.
