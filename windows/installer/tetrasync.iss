#ifndef MyAppVersion
  #define MyAppVersion "3.0.8"
#endif
#ifndef MyBuildNumber
  #define MyBuildNumber "5096"
#endif
#ifndef SourceDir
  #define SourceDir "..\..\build\windows\x64\runner\Release"
#endif
#ifndef OutputDir
  #define OutputDir "..\..\dist\windows"
#endif
#ifndef IconFile
  #define IconFile "..\runner\resources\app_icon.ico"
#endif

[Setup]
AppId={{8F6A9D24-4C3B-4A6A-9E12-7E5C48B0A311}
AppName=TetraSync
AppVersion={#MyAppVersion}
AppVerName=TetraSync v{#MyAppVersion} (b{#MyBuildNumber})
AppPublisher=TetraAcc
DefaultDirName={localappdata}\Programs\TetraSync
DefaultGroupName=TetraSync
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
Compression=lzma2/normal
SolidCompression=yes
WizardStyle=modern
SetupIconFile={#IconFile}
UninstallDisplayIcon={app}\TetraSync.exe
OutputDir={#OutputDir}
OutputBaseFilename=tetrasync-windows-x64-setup-v{#MyAppVersion}-b{#MyBuildNumber}
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\TetraSync"; Filename: "{app}\TetraSync.exe"; WorkingDir: "{app}"
Name: "{group}\Uninstall TetraSync"; Filename: "{uninstallexe}"
Name: "{autodesktop}\TetraSync"; Filename: "{app}\TetraSync.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\TetraSync.exe"; Description: "{cm:LaunchProgram,TetraSync}"; Flags: nowait postinstall skipifsilent

[Code]
function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  ResultCode: Integer;
  TaskKillPath: String;
begin
  TaskKillPath := ExpandConstant('{sys}\taskkill.exe');
  // Ask processes to close gracefully first, then force-terminate if still alive.
  Exec(TaskKillPath, '/IM TetraSync.exe', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  Exec(TaskKillPath, '/IM TetraSyncAgent.exe', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  Sleep(500);
  Exec(TaskKillPath, '/F /IM TetraSync.exe', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  Exec(TaskKillPath, '/F /IM TetraSyncAgent.exe', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  Sleep(400);
  Result := '';
end;
