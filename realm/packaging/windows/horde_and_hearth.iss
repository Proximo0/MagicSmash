; Horde & Hearth Windows installer (Inno Setup 6, free: jrsoftware.org). Built by the realm workflow's friends-windows
; job:  ISCC.exe /DAppVersion=V /DSourceDir=DIR /DOutputDir=DIR horde_and_hearth.iss
; SourceDir holds the release export (HordeAndHearth.exe, realm_godot.dll) and server.cfg. Installs for this user
; only (no admin prompt) to %LOCALAPPDATA%\Programs\Horde and Hearth, with a Start menu entry, a desktop shortcut and
; an uninstaller (Settings > Apps). Unsigned: Windows SmartScreen asks once (More info, Run anyway).

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef SourceDir
  #define SourceDir "..\..\..\build\realm-client"
#endif
#ifndef OutputDir
  #define OutputDir "..\..\..\build"
#endif

[Setup]
; The id ties every later installer to the same installed game (an update replaces it). Never change it.
AppId={{877D0E16-9140-4D24-829F-38A092C99C28}
AppName=Horde and Hearth
AppVersion={#AppVersion}
AppVerName=Horde and Hearth {#AppVersion}
AppPublisher=Proximo0
AppPublisherURL=https://github.com/Proximo0/MagicSmash
DefaultDirName={autopf}\Horde and Hearth
DefaultGroupName=Horde and Hearth
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir={#OutputDir}
OutputBaseFilename=HordeAndHearth-Setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
UninstallDisplayIcon={app}\HordeAndHearth.exe
UninstallDisplayName=Horde and Hearth
CloseApplications=yes

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Horde and Hearth"; Filename: "{app}\HordeAndHearth.exe"; WorkingDir: "{app}"
Name: "{autodesktop}\Horde and Hearth"; Filename: "{app}\HordeAndHearth.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\HordeAndHearth.exe"; WorkingDir: "{app}"; Description: "{cm:LaunchProgram,Horde and Hearth}"; Flags: nowait postinstall skipifsilent
