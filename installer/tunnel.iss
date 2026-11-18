#ifndef AppVersion
  #error AppVersion must be provided by build-installer.ps1
#endif
#ifndef BuildNumber
  #error BuildNumber must be provided by build-installer.ps1
#endif

[Setup]
AppId={{D95C2A34-EE1A-43C8-9783-D0303DF1B34A}
AppName=Tunnel
AppVersion={#AppVersion}
AppVerName=Tunnel {#AppVersion} (build {#BuildNumber})
AppPublisher=RS ecosystem
VersionInfoVersion={#AppVersion}.{#BuildNumber}
DefaultDirName={localappdata}\Programs\Tunnel
DefaultGroupName=Tunnel
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
AppMutex=Local\Tunnel.RSEcosystem
SetupMutex=Local\Tunnel.RSEcosystem.Setup
UsePreviousTasks=yes
DisableProgramGroupPage=yes
UninstallDisplayIcon={app}\tunnel.exe
SetupIconFile=..\apps\tunnel\windows\runner\resources\app_icon.ico
OutputDir=..\artifacts
OutputBaseFilename=Tunnel-Setup-{#AppVersion}-build{#BuildNumber}-x64
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes
RestartApplications=no
MinVersion=10.0

[Languages]
Name: "italian"; MessagesFile: "compiler:Languages\Italian.isl"

[Tasks]
Name: "desktopicon"; Description: "Crea un collegamento sul Desktop"; Flags: unchecked
Name: "autostart"; Description: "Avvia Tunnel automaticamente con Windows"; Flags: unchecked

[Files]
Source: "..\apps\tunnel\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Tunnel"; Filename: "{app}\tunnel.exe"; WorkingDir: "{app}"
Name: "{autodesktop}\Tunnel"; Filename: "{app}\tunnel.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Registry]
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "Tunnel"; ValueData: """{app}\tunnel.exe"""; Flags: uninsdeletevalue; Tasks: autostart
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueName: "Tunnel"; Flags: deletevalue; Tasks: not autostart

[Run]
Filename: "{app}\tunnel.exe"; WorkingDir: "{app}"; Description: "Avvia Tunnel"; Flags: nowait postinstall skipifsilent

; Deliberately no [UninstallDelete]: identities, pairings and received files
; live in Application Support, outside the installation directory.
