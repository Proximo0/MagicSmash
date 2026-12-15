# Linux desktop entry (the plain build, not the flatpak)

`horde-and-hearth.desktop` is a template for the Linux download (`pack.sh`): `install_pc.sh` and `install-desktop.sh`
replace `@DIR@` with the folder the game was unpacked to, so `Exec=` runs `horde-and-hearth.sh` (which starts the
exported `HordeAndHearth.x86_64`) and `Icon=` is the `icon.png` packed beside it, the largest
`realm/client/art/app_icon_<size>.png` (16 to 512). The icon is drawn by `tools/town/app_icon.py` (a hearth with its
fire); the game window takes it from `project.godot` (`config/icon`), the Windows exe from `app_icon.ico`
(`export_presets.cfg`, `application/icon`).
