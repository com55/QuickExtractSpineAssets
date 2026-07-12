; QuickExtractSpineAssets — Inno Setup script (per-user install, no admin required).
; Version is injected by CI: ISCC.exe /DMyAppVersion=1.2.3 QuickExtractSpineAssets.iss
; Packages the PyInstaller onedir output in dist\QuickExtractSpineAssets into a single Setup.exe.

#ifndef MyAppVersion
  #define MyAppVersion "0.0.0"
#endif

#define MyAppName "QuickExtractSpineAssets"
#define MyAppExeName "QuickExtractSpineAssets.exe"
#define MyAppContextVerb "Quick Extract"
#define MyAppPublisher "com55"
#define MyAppURL "https://github.com/com55/QuickExtractSpineAssets"

[Setup]
; AppId MUST stay constant across releases so upgrades replace in place (never change it).
AppId={{E2B33778-C276-4765-81E4-97D47421D813}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}
AppUpdatesURL={#MyAppURL}/releases
; Per-user install — no admin / no UAC.
PrivilegesRequired=lowest
DefaultDirName={localappdata}\{#MyAppName}
DisableDirPage=yes
DisableProgramGroupPage=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=installer
OutputBaseFilename=QuickExtractSpineAssets-Setup-x64
SetupIconFile=icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
VersionInfoVersion={#MyAppVersion}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
SetupMutex=QuickExtractSpineAssetsSetupMutex
CloseApplications=yes
RestartApplications=no
; Refresh Explorer context menus after shell registration changes.
ChangesAssociations=yes

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "contextmenu"; Description: "Add ""{#MyAppContextVerb}"" to the right-click menu for .bundle files"; GroupDescription: "Shell integration:"; Flags: checkedonce

[Files]
Source: "dist\QuickExtractSpineAssets\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs ignoreversion

[Registry]
; Per-user .bundle context menu (HKA -> HKCU under PrivilegesRequired=lowest).
; Works on Windows 10 and in Windows 11 "Show more options" / classic menu.
; MultiSelectModel=Document keeps the verb visible on multi-select and launches one
; process per selected file (Single would hide the verb for multiple files).
Root: HKA; Subkey: "Software\Classes\SystemFileAssociations\.bundle\shell\{#MyAppContextVerb}"; ValueType: string; ValueName: ""; ValueData: "{#MyAppContextVerb}"; Flags: uninsdeletekey; Tasks: contextmenu
Root: HKA; Subkey: "Software\Classes\SystemFileAssociations\.bundle\shell\{#MyAppContextVerb}"; ValueType: string; ValueName: "Icon"; ValueData: "{app}\{#MyAppExeName},0"; Tasks: contextmenu
Root: HKA; Subkey: "Software\Classes\SystemFileAssociations\.bundle\shell\{#MyAppContextVerb}"; ValueType: string; ValueName: "MultiSelectModel"; ValueData: "Document"; Tasks: contextmenu
Root: HKA; Subkey: "Software\Classes\SystemFileAssociations\.bundle\shell\{#MyAppContextVerb}\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#MyAppExeName}"" ""%1"""; Tasks: contextmenu

; "Open with" registration for .bundle — appears in the Open with submenu at the
; top level of the Windows 11 modern menu. Does NOT claim the default association.
Root: HKA; Subkey: "Software\Classes\Applications\{#MyAppExeName}"; ValueType: string; ValueName: "FriendlyAppName"; ValueData: "{#MyAppName}"; Flags: uninsdeletekey; Tasks: contextmenu
Root: HKA; Subkey: "Software\Classes\Applications\{#MyAppExeName}\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: "{app}\{#MyAppExeName},0"; Tasks: contextmenu
Root: HKA; Subkey: "Software\Classes\Applications\{#MyAppExeName}\SupportedTypes"; ValueType: string; ValueName: ".bundle"; ValueData: ""; Tasks: contextmenu
Root: HKA; Subkey: "Software\Classes\Applications\{#MyAppExeName}\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#MyAppExeName}"" ""%1"""; Tasks: contextmenu
Root: HKA; Subkey: "Software\Classes\.bundle\OpenWithList\{#MyAppExeName}"; ValueType: none; Flags: uninsdeletekey; Tasks: contextmenu

[Code]
{ Clean upgrade: run the previous version's uninstaller before installing new files. }

function GetUninstallString(): String;
var
  Key: String;
  S: String;
begin
  Key := 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{E2B33778-C276-4765-81E4-97D47421D813}_is1';
  S := '';
  if not RegQueryStringValue(HKCU, Key, 'UninstallString', S) then
    RegQueryStringValue(HKLM, Key, 'UninstallString', S);
  Result := S;
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  UnInstStr, OldExe: String;
  ResultCode, Waited: Integer;
begin
  if CurStep <> ssInstall then
    Exit;
  UnInstStr := GetUninstallString();
  if UnInstStr = '' then
    Exit;
  UnInstStr := RemoveQuotes(UnInstStr);
  OldExe := ExtractFilePath(UnInstStr) + '{#MyAppExeName}';
  if Exec(UnInstStr, '/VERYSILENT /NORESTART /SUPPRESSMSGBOXES', '', SW_HIDE, ewWaitUntilTerminated, ResultCode) then
  begin
    Waited := 0;
    while FileExists(OldExe) and (Waited < 100) do
    begin
      Sleep(200);
      Waited := Waited + 1;
    end;
  end;
end;
