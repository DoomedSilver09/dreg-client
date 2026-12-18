; Inno Setup script. Built in CI with:  ISCC.exe /DAppVersion=1.2.0 packaging\windows\installer.iss
; Paths are relative to this file. Keep AppId unchanged forever: it lets new versions install over old ones.
#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif

[Setup]
AppId={{8F3C2A51-6B1E-4C8D-9E2F-5A7B3D1C0E42}
AppName=Digitales Register (dreg-client)
AppVersion={#AppVersion}
AppPublisher=dreg-client contributors
DefaultDirName={autopf}\dreg-client
DefaultGroupName=dreg-client
DisableProgramGroupPage=yes
OutputDir=..\..\dist
OutputBaseFilename=dreg-client-{#AppVersion}-setup
Compression=lzma2
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
UninstallDisplayIcon={app}\dreg_client.exe
CloseApplications=yes

[Languages]
Name: "german"; MessagesFile: "compiler:Languages\German.isl"
Name: "italian"; MessagesFile: "compiler:Languages\Italian.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Digitales Register"; Filename: "{app}\dreg_client.exe"
Name: "{autodesktop}\Digitales Register"; Filename: "{app}\dreg_client.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\dreg_client.exe"; Description: "{cm:LaunchProgram,Digitales Register}"; Flags: nowait postinstall skipifsilent
