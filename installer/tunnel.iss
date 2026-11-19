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
Source: "..\artifacts\Tunnel-runtime-files.txt"; DestDir: "{app}"; DestName: ".tunnel-runtime-files.txt"; Flags: ignoreversion
Source: "legacy-runtime-0.2.0.txt"; Flags: dontcopy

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

[Code]
var
  PreviousRuntimeFiles: TArrayOfString;

function IsManagedRuntimePath(const Relative: String): Boolean;
begin
  { Never allow absolute paths, traversal, alternate streams or arbitrary
    user documents in a modified manifest. Only the application runtime. }
  Result := False;
  if (Relative = '') or (Pos('..', Relative) > 0) or
     (Pos(':', Relative) > 0) or (Pos('/', Relative) > 0) or
     (Copy(Relative, 1, 1) = '\') then Exit;
  Result := (CompareText(Relative, 'tunnel.exe') = 0) or
    (CompareText(Relative, 'native_assets.json') = 0) or
    ((ExtractFileDir(Relative) = '') and
     (CompareText(ExtractFileExt(Relative), '.dll') = 0)) or
    (CompareText(Copy(Relative, 1, 5), 'data\') = 0);
end;

function IsCurrentRuntimeFile(const Relative: String;
  const CurrentFiles: TArrayOfString): Boolean;
var
  Index: Integer;
begin
  Result := False;
  for Index := 0 to GetArrayLength(CurrentFiles) - 1 do
    if CompareText(Relative, CurrentFiles[Index]) = 0 then begin
      Result := True;
      Exit;
    end;
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  CurrentFiles: TArrayOfString;
  Index: Integer;
  Relative, Filename, Parent, AppDir: String;
begin
  AppDir := ExpandConstant('{app}');
  if CurStep = ssInstall then begin
    if not LoadStringsFromFile(AppDir + '\.tunnel-runtime-files.txt',
      PreviousRuntimeFiles) then begin
      { Known inventory for setups predating managed manifests. }
      ExtractTemporaryFile('legacy-runtime-0.2.0.txt');
      LoadStringsFromFile(ExpandConstant('{tmp}\legacy-runtime-0.2.0.txt'),
        PreviousRuntimeFiles);
    end;
  end;
  if CurStep = ssPostInstall then begin
    { Remove obsolete files only after all new files were installed. No
      recursive deletion: personal files and non-empty folders are retained. }
    if not LoadStringsFromFile(AppDir + '\.tunnel-runtime-files.txt',
      CurrentFiles) then Exit;
    for Index := 0 to GetArrayLength(PreviousRuntimeFiles) - 1 do begin
      Relative := PreviousRuntimeFiles[Index];
      if IsManagedRuntimePath(Relative) and
         not IsCurrentRuntimeFile(Relative, CurrentFiles) then begin
        Filename := AppDir + '\' + Relative;
        if FileExists(Filename) then begin
          if DeleteFile(Filename) then
            Log('Removed obsolete Tunnel runtime: ' + Relative)
          else
            Log('Could not remove obsolete Tunnel runtime: ' + Relative);
        end;
        Parent := ExtractFileDir(Filename);
        while (CompareText(Parent, AppDir) <> 0) and
          (Length(Parent) > Length(AppDir)) do begin
          if not RemoveDir(Parent) then Break;
          Parent := ExtractFileDir(Parent);
        end;
      end;
    end;
  end;
end;
