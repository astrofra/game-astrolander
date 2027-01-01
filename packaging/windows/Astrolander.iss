#ifndef Payload
  #error Run python tools/hg/build.py --installer to prepare the Windows payload.
#endif

[Setup]
AppId=Astrofra.Astrolander.Harfang
AppName=Astrolander
AppVersion=0.1.0
AppVerName=Astrolander (HARFANG Edition)
AppPublisher=Astrofra
AppPublisherURL=https://github.com/astrofra/game-astrolander
VersionInfoVersion=0.1.0.0
VersionInfoDescription=Astrolander for Windows
DefaultDirName={localappdata}\Programs\Astrolander
DefaultGroupName=Astrolander
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
DisableProgramGroupPage=yes
AllowNoIcons=yes
WizardStyle=modern
SetupIconFile=Astrolander.ico
UninstallDisplayIcon={app}\Astrolander.ico
OutputBaseFilename=Astrolander-Setup-x64
Compression=lzma2/normal
SolidCompression=yes
CloseApplications=no
SetupLogging=yes

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"
Name: "fr"; MessagesFile: "compiler:Languages\French.isl"
Name: "es"; MessagesFile: "compiler:Languages\Spanish.isl"
Name: "it"; MessagesFile: "compiler:Languages\Italian.isl"
Name: "jp"; MessagesFile: "compiler:Languages\Japanese.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#Payload}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Astrolander"; Filename: "{app}\Astrolander.exe"; WorkingDir: "{app}"; IconFilename: "{app}\Astrolander.ico"
Name: "{autodesktop}\Astrolander"; Filename: "{app}\Astrolander.exe"; WorkingDir: "{app}"; IconFilename: "{app}\Astrolander.ico"; Tasks: desktopicon

[Run]
Filename: "{app}\Astrolander.exe"; WorkingDir: "{app}"; Description: "{cm:LaunchProgram,Astrolander}"; Flags: nowait postinstall skipifsilent
