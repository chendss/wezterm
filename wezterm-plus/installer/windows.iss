#define MyAppName "WezTerm Plus"
#define MyAppVersion GetEnv("WEZTERM_PLUS_VERSION")
#define MyAppPublisher "WezTerm Plus"
#define MyAppExeName "WezTermPlus.exe"
#define StagingDir GetEnv("WEZTERM_PLUS_STAGING")
#define OutputDir GetEnv("WEZTERM_PLUS_DIST")

#if MyAppVersion == ""
  #define MyAppVersion "0.1.0"
#endif
#if StagingDir == ""
  #define StagingDir "..\\build\\windows\\stage"
#endif
#if OutputDir == ""
  #define OutputDir "..\\dist"
#endif

; Generated from dependencies.lock.json by scripts/assemble-windows.py.
#include AddBackslash(StagingDir) + "..\downloads.iss"

[Setup]
AppId={{8F3C2A11-7B64-4E9A-9D21-A1B2C3D4E5F6}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppCopyright=Unofficial distribution; not affiliated with Wez Furlong
DefaultDirName={localappdata}\Programs\WezTermPlus
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir={#OutputDir}
OutputBaseFilename=WezTermPlus-v{#MyAppVersion}-windows-x64-setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
UninstallDisplayIcon={app}\{#MyAppExeName}
SetupIconFile={#AddBackslash(StagingDir)}..\wezterm.ico
; Makes Explorer drop icons cached from earlier versions.
ChangesAssociations=yes
CloseApplications=yes
RestartApplications=no
UsePreviousAppDir=yes
DirExistsWarning=no
AllowNoIcons=yes
SetupLogging=yes
VersionInfoProductName={#MyAppName}
VersionInfoVersion={#MyAppVersion}

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a &desktop shortcut"; GroupDescription: "Additional shortcuts:"; Flags: unchecked
Name: "contextmenu"; Description: "Add ""Open in WezTerm Plus"" to the Explorer context menu"; GroupDescription: "Additional shortcuts:"

; The launcher carries the Git/Clink detection and unpacking logic shared with runtime.
[Files]
Source: "{#StagingDir}\{#MyAppExeName}"; DestDir: "{tmp}"; Flags: dontcopy
Source: "{#StagingDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"
Name: "{group}\Uninstall {#MyAppName}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon; WorkingDir: "{app}"

; The trailing "\." keeps a drive root such as C:\ from escaping the closing quote.
[Registry]
Root: HKA; Subkey: "Software\Classes\Directory\shell\WezTermPlus"; ValueType: string; ValueData: "{code:ContextMenuLabel}"; Flags: uninsdeletekey; Tasks: contextmenu
Root: HKA; Subkey: "Software\Classes\Directory\shell\WezTermPlus"; ValueType: string; ValueName: "Icon"; ValueData: "{app}\{#MyAppExeName}"; Tasks: contextmenu
Root: HKA; Subkey: "Software\Classes\Directory\shell\WezTermPlus\command"; ValueType: string; ValueData: """{app}\{#MyAppExeName}"" --cwd ""%V\."""; Tasks: contextmenu
Root: HKA; Subkey: "Software\Classes\Directory\Background\shell\WezTermPlus"; ValueType: string; ValueData: "{code:ContextMenuLabel}"; Flags: uninsdeletekey; Tasks: contextmenu
Root: HKA; Subkey: "Software\Classes\Directory\Background\shell\WezTermPlus"; ValueType: string; ValueName: "Icon"; ValueData: "{app}\{#MyAppExeName}"; Tasks: contextmenu
Root: HKA; Subkey: "Software\Classes\Directory\Background\shell\WezTermPlus\command"; ValueType: string; ValueData: """{app}\{#MyAppExeName}"" --cwd ""%V\."""; Tasks: contextmenu
Root: HKA; Subkey: "Software\Classes\Drive\shell\WezTermPlus"; ValueType: string; ValueData: "{code:ContextMenuLabel}"; Flags: uninsdeletekey; Tasks: contextmenu
Root: HKA; Subkey: "Software\Classes\Drive\shell\WezTermPlus"; ValueType: string; ValueName: "Icon"; ValueData: "{app}\{#MyAppExeName}"; Tasks: contextmenu
Root: HKA; Subkey: "Software\Classes\Drive\shell\WezTermPlus\command"; ValueType: string; ValueData: """{app}\{#MyAppExeName}"" --cwd ""%V\."""; Tasks: contextmenu

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "Launch {#MyAppName}"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
Type: filesandordirs; Name: "{app}\wezterm"
Type: filesandordirs; Name: "{app}\clink"
Type: filesandordirs; Name: "{app}\clink-completions"
Type: filesandordirs; Name: "{app}\git"
Type: filesandordirs; Name: "{app}\config"
Type: filesandordirs; Name: "{app}\licenses"
Type: files; Name: "{app}\tools.ini"

[Code]
var
  UseSystemGit, UseSystemClink: Boolean;
  FetchGit, FetchClink: Boolean;
  GitInfo, ClinkInfo, GitUrl, ClinkUrl: String;
  DownloadPage: TDownloadWizardPage;
  InstallFailed: Boolean;

function HasSwitch(const Name: String): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to ParamCount do
    if CompareText(ParamStr(I), Name) = 0 then
      Result := True;
end;

function ReadTool(const Report, Tool: String; var Info: String): Boolean;
begin
  Result := GetIniString('tools', Tool, 'private', Report) = 'system';
  if Result then
    Info := GetIniString('tools', Tool + '_version', '', Report) + ' (' +
      GetIniString('tools', Tool + '_dir', '', Report) + ')';
end;

function Detect(const AppDir: String): String;
var
  Code: Integer;
begin
  Result := ExpandConstant('{tmp}\detect.ini');
  DeleteFile(Result);
  if not (Exec(ExpandConstant('{tmp}\{#MyAppExeName}'), '--detect-tools "' + Result + '" "' + AppDir + '"',
    ExpandConstant('{tmp}'), SW_HIDE, ewWaitUntilTerminated, Code) and (Code = 0)) then
    Result := '';
end;

function InitializeSetup(): Boolean;
var
  Report: String;
begin
  Result := True;
  UseSystemGit := False;
  UseSystemClink := False;
  GitUrl := '{#GitUrl}';
  ClinkUrl := '{#ClinkUrl}';

  ExtractTemporaryFile('{#MyAppExeName}');
  Report := Detect('');
  if Report = '' then
  begin
    Log('WezTermPlus: tool detection failed');
    if GetEnv('WEZTERM_PLUS_DOWNLOAD_MIRROR') <> '' then
    begin
      SuppressibleMsgBox('WEZTERM_PLUS_DOWNLOAD_MIRROR must be a valid HTTPS URL.', mbCriticalError, MB_OK, IDOK);
      Result := False;
    end;
    Exit;
  end;
  GitUrl := GetIniString('tools', 'git_url', GitUrl, Report);
  ClinkUrl := GetIniString('tools', 'clink_url', ClinkUrl, Report);

  if HasSwitch('/DOWNLOADALL') then
    Log('WezTermPlus: /DOWNLOADALL, skipping installed Git and Clink')
  else
  begin
    UseSystemGit := ReadTool(Report, 'git', GitInfo);
    UseSystemClink := ReadTool(Report, 'clink', ClinkInfo);
  end;

  if UseSystemGit then Log('WezTermPlus: using installed Git ' + GitInfo)
  else Log('WezTermPlus: private Git required');
  if UseSystemClink then Log('WezTermPlus: using installed Clink ' + ClinkInfo)
  else Log('WezTermPlus: private Clink required');
end;

procedure InitializeWizard;
begin
  DownloadPage := CreateDownloadPage(SetupMessage(msgWizardPreparing), SetupMessage(msgPreparingDesc), nil);
  DownloadPage.ShowBaseNameInsteadOfUrl := True;
end;

function ToolLine(const Name: String; UseSystem: Boolean; const Info, Offer: String): String;
begin
  if UseSystem then
    Result := Name + ': use installed ' + Info
  else
    Result := Name + ': download ' + Offer;
end;

function UpdateReadyMemo(Space, NewLine, MemoUserInfoInfo, MemoDirInfo, MemoTypeInfo,
  MemoComponentsInfo, MemoGroupInfo, MemoTasksInfo: String): String;
begin
  Result := MemoDirInfo + NewLine + NewLine;
  if MemoTasksInfo <> '' then
    Result := Result + MemoTasksInfo + NewLine + NewLine;
  Result := Result + 'Git and Clink:' + NewLine +
    Space + ToolLine('Git', UseSystemGit, GitInfo, '{#GitVersion} (about {#GitMB} MB)') + NewLine +
    Space + ToolLine('Clink', UseSystemClink, ClinkInfo, '{#ClinkVersion} (about {#ClinkMB} MB)') + NewLine;
end;

{ Download before anything is installed, so a failure leaves the machine unchanged. }
function NextButtonClick(CurPageID: Integer): Boolean;
var
  Report, Error: String;
  Done: Boolean;
begin
  Result := True;
  if CurPageID <> wpReady then
    Exit;

  FetchGit := not UseSystemGit;
  FetchClink := not UseSystemClink;
  if not (FetchGit or FetchClink) then
    Exit;

  Report := Detect(RemoveBackslashUnlessRoot(WizardDirValue));
  if Report <> '' then
  begin
    if GetIniString('tools', 'git_current', '0', Report) = '1' then FetchGit := False;
    if GetIniString('tools', 'clink_current', '0', Report) = '1' then FetchClink := False;
  end;
  if not (FetchGit or FetchClink) then
  begin
    Log('WezTermPlus: previously downloaded components are current');
    Exit;
  end;

  Done := False;
  while not Done do
  begin
    DownloadPage.Clear;
    if FetchClink then
    begin
      Log('WezTermPlus: downloading ' + ClinkUrl);
      DownloadPage.Add(ClinkUrl, '{#ClinkFilename}', '{#ClinkSha256}');
    end;
    if FetchGit then
    begin
      Log('WezTermPlus: downloading ' + GitUrl);
      DownloadPage.Add(GitUrl, '{#GitFilename}', '{#GitSha256}');
    end;
    Error := '';
    DownloadPage.Show;
    try
      try
        DownloadPage.Download;
        Done := True;
      except
        if DownloadPage.AbortedByUser then
        begin
          Log('WezTermPlus: download aborted by user');
          Result := False;
          Exit;
        end;
        Error := DownloadPage.LastBaseNameOrUrl + ': ' + GetExceptionMessage;
      end;
    finally
      DownloadPage.Hide;
    end;
    if not Done then
    begin
      Log('WezTermPlus: download failed: ' + Error);
      if SuppressibleMsgBox('Could not download a required component.' + #13#10#13#10 + Error + #13#10#13#10 +
        'Check your network connection and try again.', mbCriticalError, MB_RETRYCANCEL, IDCANCEL) <> IDRETRY then
      begin
        Result := False;
        Exit;
      end;
    end;
  end;
end;

procedure Unpack(const Kind, FileName: String);
var
  Code: Integer;
begin
  WizardForm.StatusLabel.Caption := 'Unpacking ' + FileName + '...';
  Log('WezTermPlus: unpacking ' + FileName);
  if not (Exec(ExpandConstant('{tmp}\{#MyAppExeName}'),
    '--install-tool ' + Kind + ' "' + ExpandConstant('{tmp}\') + FileName + '" "' + RemoveBackslashUnlessRoot(ExpandConstant('{app}')) + '"',
    ExpandConstant('{tmp}'), SW_HIDE, ewWaitUntilTerminated, Code) and (Code = 0)) then
  begin
    InstallFailed := True;
    Log('WezTermPlus: unpacking ' + FileName + ' failed');
    SuppressibleMsgBox('Could not unpack ' + FileName + '. WezTerm Plus will offer to download it again on the next start.',
      mbError, MB_OK, IDOK);
  end;
end;

function ContextMenuLabel(Param: String): String;
begin
  { Primary language 4 is Chinese. }
  if (GetUILanguage and $3FF) = 4 then
    Result := '在 WezTerm Plus 中打开'
  else
    Result := 'Open in WezTerm Plus';
end;

procedure RemoveContextMenu;
begin
  RegDeleteKeyIncludingSubkeys(HKA, 'Software\Classes\Directory\shell\WezTermPlus');
  RegDeleteKeyIncludingSubkeys(HKA, 'Software\Classes\Directory\Background\shell\WezTermPlus');
  RegDeleteKeyIncludingSubkeys(HKA, 'Software\Classes\Drive\shell\WezTermPlus');
end;

function ToolSource(UseSystem: Boolean): String;
begin
  if UseSystem then Result := 'system' else Result := 'private';
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  Ini: String;
begin
  if CurStep = ssPostInstall then
  begin
    { An earlier install may have added the menu that is now unchecked. }
    if not WizardIsTaskSelected('contextmenu') then
      RemoveContextMenu;
    Ini := ExpandConstant('{app}\tools.ini');
    SetIniString('tools', 'git', ToolSource(UseSystemGit), Ini);
    SetIniString('tools', 'clink', ToolSource(UseSystemClink), Ini);
    if FetchClink then Unpack('clink', '{#ClinkFilename}');
    if FetchGit then Unpack('git', '{#GitFilename}');
  end;
end;

function GetCustomSetupExitCode: Integer;
begin
  if InstallFailed then Result := 20 else Result := 0;
end;

function InitializeUninstall(): Boolean;
begin
  Result := True;
end;
