; Aonia Windows Inno Setup 6 Script
; Passed via /D flags from tool/package_windows_inno.ps1:
;   AppVersion   e.g. 1.6.12
;   AppArch      e.g. x64 or arm64
;   StageDir     staged clean release directory
;   IconPath     path to app_icon.ico
;   LicensePath  path to LICENSE
;   OutDir       output directory
;   OutBaseName  output setup base filename (without .exe)

#ifndef AppVersion
  #define AppVersion "1.6.12"
#endif
#ifndef AppArch
  #define AppArch "x64"
#endif

[Setup]
AppId={{A7F5A0E2-6C8E-4D1B-9F7B-4A0E31A091A2}
AppName=Aonia
AppVersion={#AppVersion}
AppVerName=Aonia {#AppVersion}
AppPublisher=FerKim
AppPublisherURL=https://github.com/coferkim/Aonia
AppSupportURL=https://github.com/coferkim/Aonia/issues
AppUpdatesURL=https://github.com/coferkim/Aonia/releases
AppMutex=Local\Aonia.Main.Instance
; Per-user install under %LOCALAPPDATA%\Programs\Aonia so built-in aonia_updater.exe
; can self-update cleanly without requiring UAC elevation.
PrivilegesRequired=lowest
DefaultDirName={autopf}\Aonia
DefaultGroupName=Aonia
AllowNoIcons=yes
LicenseFile={#LicensePath}
SetupIconFile={#IconPath}
UninstallDisplayIcon={app}\aonia.exe
UninstallDisplayName=Aonia
OutputDir={#OutDir}
OutputBaseFilename={#OutBaseName}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=force
RestartApplications=no
#if AppArch == "arm64"
ArchitecturesAllowed=arm64
ArchitecturesInstallIn64BitMode=arm64
#else
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
#endif
VersionInfoVersion={#AppVersion}.0
VersionInfoProductName=Aonia
VersionInfoProductVersion={#AppVersion}
VersionInfoCompany=FerKim
VersionInfoDescription=Aonia 安装程序

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
#ifdef ChineseIsl
Name: "chinesesimplified"; MessagesFile: "{#ChineseIsl}"
#endif

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#StageDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Aonia"; Filename: "{app}\aonia.exe"
Name: "{autodesktop}\Aonia"; Filename: "{app}\aonia.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\aonia.exe"; Description: "{cm:LaunchProgram,Aonia}"; Flags: nowait postinstall skipifsilent
