# Linux desktop entry (the plain build, not the flatpak)

`horde-and-hearth.desktop` names the icon `horde-and-hearth`: install `realm/client/art/app_icon_<size>.png` as
`~/.local/share/icons/hicolor/<size>x<size>/apps/horde-and-hearth.png` (16 to 512) and the desktop file in
`~/.local/share/applications/`, with `Exec=` pointing at the exported `HordeAndHearth.x86_64`. The icon is drawn by
`tools/town/app_icon.py` (a hearth with its fire); the game window takes it from `project.godot` (`config/icon`),
the Windows exe from `app_icon.ico` (`export_presets.cfg`, `application/icon`).
