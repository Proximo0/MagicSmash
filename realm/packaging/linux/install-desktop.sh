#!/bin/sh
# Puts Horde & Hearth in the applications menu (and on the desktop when there is one) for this user, pointing at this
# folder. Run it again after moving the folder; ./install-desktop.sh --remove takes the entries away.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
apps="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
entry="$apps/horde-and-hearth.desktop"
desk=$(xdg-user-dir DESKTOP 2>/dev/null || echo "$HOME/Desktop")
if [ "${1:-}" = --remove ]; then
	rm -f "$entry" "$desk/horde-and-hearth.desktop"
	echo "removed the menu entry"
	exit 0
fi
mkdir -p "$apps"
sed -e "s|@DIR@|$here|g" "$here/horde-and-hearth.desktop" >"$entry"
chmod +x "$entry" "$here/horde-and-hearth.sh" "$here/HordeAndHearth.x86_64"
if [ -d "$desk" ]; then
	cp "$entry" "$desk/horde-and-hearth.desktop"
	chmod +x "$desk/horde-and-hearth.desktop"
	# GNOME asks before it runs a desktop file it has not been told to trust.
	gio set "$desk/horde-and-hearth.desktop" metadata::trusted true 2>/dev/null || true
fi
if command -v update-desktop-database >/dev/null; then update-desktop-database "$apps" 2>/dev/null || true; fi
echo "Horde & Hearth is in the applications menu"
