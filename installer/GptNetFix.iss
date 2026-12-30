; GptNetFix Inno Setup 6 script
#define MyAppName "GptNetFix"
#define MyAppVersion "1.0.7"
#define MyAppExeName "GptNetFix.exe"

[Setup]
AppId={{A6E41C9F-3F5D-4A67-9E2B-7C41B9D0E6A2}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher=GptNetFix
AppComments=GPT 网络一键修复：ChatGPT 实时语音 / Codex / Skydive
DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppName}
DisableDirPage=no
DisableProgramGroupPage=yes
DisableWelcomePage=no
AllowNoIcons=yes
PrivilegesRequired=admin
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\dist
OutputBaseFilename=GptNetFix-Setup-{#MyAppVersion}
SetupIconFile=..\assets\GptNetFix.ico
UninstallDisplayName={#MyAppName}
UninstallDisplayIcon={app}\{#MyAppExeName}
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
ShowLanguageDialog=no
CloseApplications=yes
VersionInfoCompany=GptNetFix
VersionInfoDescription=GptNetFix Installer
VersionInfoProductName=GptNetFix
VersionInfoProductVersion=1.0.7.0
VersionInfoTextVersion=1.0.7

[Languages]
Name: "chinesesimplified"; MessagesFile: "ChineseSimplified.isl"

[Tasks]
Name: "desktopicon"; Description: "创建桌面快捷方式(&D)"; GroupDescription: "附加任务："; Flags: checkedonce

[InstallDelete]
Type: files; Name: "{userdesktop}\gptNetFix.lnk"

[Files]
Source: "..\build\app\GptNetFix.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\build\app\launch.vbs"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\engine\GptNetFix.ps1"; DestDir: "{app}\engine"; Flags: ignoreversion
Source: "..\engine\GptNetFix.pbprofile"; DestDir: "{app}\engine"; Flags: ignoreversion
Source: "..\engine\InstallTasks.ps1"; DestDir: "{app}\engine"; Flags: ignoreversion
Source: "..\engine\UninstallTasks.ps1"; DestDir: "{app}\engine"; Flags: ignoreversion
Source: "..\vendor\ProxyBridge-Setup-4.4.0.exe"; DestDir: "{tmp}"; Flags: deleteafterinstall
Source: "..\vendor\ProxyBridge-LICENSE.txt"; DestDir: "{app}\licenses"; DestName: "ProxyBridge-LICENSE.txt"; Flags: ignoreversion
Source: "..\README.md"; DestDir: "{app}\docs"; DestName: "使用说明.md"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\GptNetFix"; Filename: "{sys}\wscript.exe"; Parameters: """{app}\launch.vbs"""; WorkingDir: "{app}"; IconFilename: "{app}\{#MyAppExeName}"; Comment: "GptNetFix 网络修复"
Name: "{autodesktop}\GptNetFix"; Filename: "{sys}\wscript.exe"; Parameters: """{app}\launch.vbs"""; WorkingDir: "{app}"; IconFilename: "{app}\{#MyAppExeName}"; Comment: "GptNetFix 网络修复"; Tasks: desktopicon

[UninstallDelete]
Type: filesandordirs; Name: "{localappdata}\GptNetFix"

[Run]
Filename: "{tmp}\ProxyBridge-Setup-4.4.0.exe"; Parameters: "/S"; StatusMsg: "正在安装内置网络组件（ProxyBridge）..."; Flags: waituntilterminated runhidden; Check: not ProxyBridgeInstalled
Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; Parameters: "-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File ""{app}\engine\InstallTasks.ps1"""; StatusMsg: "正在配置 GptNetFix..."; Flags: waituntilterminated runhidden

[UninstallRun]
Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; Parameters: "-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File ""{app}\engine\UninstallTasks.ps1"""; Flags: waituntilterminated runhidden; RunOnceId: "GptNetFixUninstallTasks"

[Code]
function ProxyBridgeInstalled(): Boolean;
begin
  Result := FileExists(ExpandConstant('{pf}\ProxyBridge\ProxyBridge_CLI.exe'));
end;

