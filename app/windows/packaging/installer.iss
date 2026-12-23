; Display branding vs install identity are intentionally separate (see #702 / ADR-0010).
#define MyAppDisplayName "Eromi"
#define MyAppName "hentai_library"
#ifndef MyAppVersion
  #define MyAppVersion "0.0.1"
#endif
#ifndef OutputDir
  #define OutputDir "..\..\..\dist"
#endif
#define MyAppPublisher "Eromi"
#define MyAppExeName "hentai_library.exe"
#define MySourceDir "..\..\build\windows\x64\runner\Release"
#define MyAppId "{{8FCD170B-6A2A-47A9-8FB9-89B84DABEEA5}"

[Setup]
AppId={#MyAppId}
AppName={#MyAppDisplayName}
UninstallDisplayName={#MyAppDisplayName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppDisplayName}
UsePreviousGroup=no
OutputDir={#OutputDir}
OutputBaseFilename=eromi_Setup_{#MyAppVersion}_x64
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=admin
ShowLanguageDialog=no
LanguageDetectionMethod=uilanguage
SetupIconFile=..\..\assets\icons\windows\app_icon.ico

[Languages]
Name: "chinesesimp"; MessagesFile: "ChineseSimplified.isl"

[Tasks]
Name: "desktopicon"; Description: "创建桌面快捷方式"; GroupDescription: "附加任务:"; Flags: unchecked

[Files]
Source: "{#MySourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[InstallDelete]
; Drop previous brand shortcut labels on in-place upgrade.
Type: files; Name: "{autoprograms}\{#MyAppName}\{#MyAppName}.lnk"
Type: files; Name: "{autodesktop}\{#MyAppName}.lnk"
Type: dirifempty; Name: "{autoprograms}\{#MyAppName}"

[Icons]
Name: "{group}\{#MyAppDisplayName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{autodesktop}\{#MyAppDisplayName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "启动 {#MyAppDisplayName}"; Flags: nowait postinstall skipifsilent
