#ifndef AppVersion
  #error AppVersion must be provided by build-installer.ps1
#endif
#ifndef BuildNumber
  #error BuildNumber must be provided by build-installer.ps1
#endif
#ifndef VstPayloadRoot
  #error VstPayloadRoot must point to the verified Release VST3 payload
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
; Never close a DAW automatically, including during silent updates.
CloseApplications=no
RestartApplications=no
MinVersion=10.0

[Languages]
Name: "italian"; MessagesFile: "compiler:Languages\Italian.isl"

[Tasks]
Name: "desktopicon"; Description: "Crea un collegamento sul Desktop"; Flags: unchecked
Name: "autostart"; Description: "Avvia Tunnel automaticamente con Windows"; Flags: unchecked
Name: "vst3"; Description: "Installa / aggiorna Tunnel Audio VST3 per REAPER (Windows x64)"; Flags: unchecked

[Files]
Source: "..\apps\tunnel\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\artifacts\Tunnel-runtime-files.txt"; DestDir: "{app}"; DestName: ".tunnel-runtime-files.txt"; Flags: ignoreversion
Source: "legacy-runtime-0.2.0.txt"; Flags: dontcopy
Source: "{#VstPayloadRoot}\TunnelAudio.vst3\*"; DestDir: "{code:GetVstDir}\TunnelAudio.vst3"; Tasks: vst3; Flags: ignoreversion recursesubdirs createallsubdirs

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
  VstDirPage: TInputDirWizardPage;

function WindowsGetTempFileName(Path, Prefix: String; Unique: Cardinal;
  Buffer: String): Cardinal;
  external 'GetTempFileNameW@kernel32.dll stdcall';

function GetVstDir(Param: String): String;
begin
  Result := RemoveBackslashUnlessRoot(Trim(VstDirPage.Values[0]));
end;

procedure InitializeWizard;
begin
  VstDirPage := CreateInputDirPage(wpSelectTasks,
    'Tunnel Audio VST3', 'Dove installare o aggiornare il plugin?',
    'Percorso standard VST3 dell''utente, utilizzabile da REAPER. Puoi scegliere ' +
    'un''altra cartella VST3 configurata nella DAW.'#13#10#13#10 +
    'Il setup aggiunge la cartella TunnelAudio.vst3 e ricordera'' il percorso ' +
    'per i prossimi aggiornamenti. Chiudi REAPER e le altre DAW prima di proseguire.'#13#10 +
    'Le cartelle di sistema (Program Files) richiedono permessi di scrittura; ' +
    'il setup non richiede automaticamente privilegi amministrativi.',
    False, '');
  VstDirPage.Add('Cartella VST3 (non la cartella del programma REAPER):');
  VstDirPage.Values[0] := ExpandConstant('{param:VST3DIR|}') ;
  if VstDirPage.Values[0] = '' then
    VstDirPage.Values[0] := GetPreviousData('Vst3Dir',
      ExpandConstant('{localappdata}\Programs\Common\VST3'));
end;

function ShouldSkipPage(PageID: Integer): Boolean;
begin
  Result := (PageID = VstDirPage.ID) and not WizardIsTaskSelected('vst3');
end;

procedure RegisterPreviousData(PreviousDataKey: Integer);
begin
  { Keep the last destination even if the optional task is deselected.
    Deselection neither deletes an existing plugin nor overwrites its files. }
  SetPreviousData(PreviousDataKey, 'Vst3Dir', GetVstDir(''));
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  Folder, PluginFile, Probe: String;
  Stream: TFileStream;
begin
  Result := '';
  if not WizardIsTaskSelected('vst3') then Exit;
  Folder := GetVstDir('');
  if (Length(Folder) < 3) or
     ((Copy(Folder, 2, 2) <> ':\') and (Copy(Folder, 1, 2) <> '\\')) or
     (CompareText(ExtractFileExt(Folder), '.vst3') = 0) then begin
    Result := 'Scegli il percorso completo della cartella che contiene i plugin, ' +
      'non la cartella TunnelAudio.vst3.';
    Exit;
  end;
  PluginFile := Folder + '\TunnelAudio.vst3\Contents\x86_64-win\TunnelAudio.vst3';
  if FileExists(PluginFile) then begin
    try
      { Open without truncating; fail while the DLL is mapped in a DAW.
        Never force-close REAPER, queue replacement at reboot or ignore locks. }
      Stream := TFileStream.Create(PluginFile, $0002 or $0010);
      Stream.Free;
    except
      Result := 'Impossibile aggiornare Tunnel Audio. Chiudi REAPER e le altre ' +
        'DAW (salvando il progetto), verifica i permessi della cartella e riprova.';
      Exit;
    end;
  end;
  if not ForceDirectories(Folder) then begin
    Result := 'Impossibile creare la cartella VST3. Scegli una cartella scrivibile, ' +
      'ad esempio il percorso standard dell''utente.';
    Exit;
  end;
  SetLength(Probe, 260);
  if WindowsGetTempFileName(Folder, 'tnl', 0, Probe) = 0 then begin
    Result := 'Cartella VST3 non scrivibile. Scegli il percorso standard dell''utente.';
    Exit;
  end;
  SetLength(Probe, Pos(#0, Probe) - 1);
  DeleteFile(Probe);
end;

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
