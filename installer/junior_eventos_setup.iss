; Inno Setup 6 — Junior Eventos (Windows)
; Requisito: https://jrsoftware.org/isdl.php
; Alinear MyAppVersion con pubspec.yaml (línea version: X.Y.Z+build → aquí X.Y.Z).
;
; Nombre del .exe del instalador: "Setup Junior Eventos v" + versión (| no es válido en nombres de archivo en Windows).
; ISPP reserva "checked" en [Tasks] Flags — la tarea desktopicon se marca por código abajo.

#define MyAppName "Junior Eventos"
#define MyShortcutName "Junior Eventos"
#define MyAppVersion "6.9.18"
#define MyAppPublisher "LM"
#define MyAppExeName "arguello_events.exe"
#define SourceIcon "..\\windows\\runner\\resources\\app_icon.ico"

[Setup]
AppId={{A7E2F9B1-4C3D-5E6F-8091-2B3C4D5E6F70}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
OutputDir=dist
OutputBaseFilename=Setup Junior Eventos v{#MyAppVersion}
SetupIconFile={#SourceIcon}
UninstallDisplayIcon={app}\{#MyAppExeName}
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
CloseApplications=yes
CloseApplicationsFilter=arguello_events.exe
PrivilegesRequired=admin
; Propiedades del Setup.exe en el explorador (icono = SetupIconFile arriba)
VersionInfoCompany={#MyAppPublisher}
VersionInfoProductName={#MyAppName}
VersionInfoProductVersion={#MyAppVersion}
VersionInfoProductTextVersion={#MyAppVersion}

[Languages]
Name: "spanish"; MessagesFile: "compiler:Languages\Spanish.isl"

[Tasks]
Name: "desktopicon"; Description: "Crear acceso directo Junior Eventos en el escritorio"; GroupDescription: "Accesos directos:"

[InstallDelete]
; La página del celular se reemplaza entera: que no queden archivos de otra versión.
Type: filesandordirs; Name: "{app}\puesto"
; La página del iPhone de la barra, igual.
Type: filesandordirs; Name: "{app}\barra_pagina"

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
; La página del celular de la puerta (build_installer.ps1 la arma en build\puesto).
; La central la busca en la carpeta "puesto" al lado del programa (paginaDelCelularProvider).
Source: "..\build\puesto\*"; DestDir: "{app}\puesto"; Excludes: "*.symbols"; Flags: ignoreversion recursesubdirs createallsubdirs
; EL FRENO: la línea de arriba se lleva lo que haya, también una carpeta a medio copiar. La 6.6.0 salió así
; (11-nov-2026): la página sin "assets", o sea sin la letra de los íconos (cuadraditos vacíos en el celular) y
; sin la del texto, que sin internet no deja dibujar nada. Estas tres van con su nombre: si falta una, el
; instalador NO compila ("Source file does not exist"). No sacarlas ni ponerles skipifsourcedoesntexist.
Source: "..\build\puesto\assets\FontManifest.json"; DestDir: "{app}\puesto\assets"; Flags: ignoreversion
Source: "..\build\puesto\assets\fonts\MaterialIcons-Regular.otf"; DestDir: "{app}\puesto\assets\fonts"; Flags: ignoreversion
Source: "..\build\puesto\assets\assets\fonts\Roboto-Regular.ttf"; DestDir: "{app}\puesto\assets\assets\fonts"; Flags: ignoreversion
; La página del iPhone de la encargada y del repositor de barra (28-nov-2026; build_installer.ps1 la arma en
; build\barra_pagina). La central de la barra la busca en "barra_pagina" al lado del programa
; (paginaDeLaBarraProvider). Con el mismo freno: las tres con su nombre.
Source: "..\build\barra_pagina\*"; DestDir: "{app}\barra_pagina"; Excludes: "*.symbols"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\build\barra_pagina\assets\FontManifest.json"; DestDir: "{app}\barra_pagina\assets"; Flags: ignoreversion
Source: "..\build\barra_pagina\assets\fonts\MaterialIcons-Regular.otf"; DestDir: "{app}\barra_pagina\assets\fonts"; Flags: ignoreversion
Source: "..\build\barra_pagina\assets\assets\fonts\Roboto-Regular.ttf"; DestDir: "{app}\barra_pagina\assets\assets\fonts"; Flags: ignoreversion

[Icons]
; Icono del acceso = app .exe (recursos) — coherente con el instalador (mismo app_icon en el build).
Name: "{group}\{#MyShortcutName}"; Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"; IconFilename: "{app}\{#MyAppExeName}"
Name: "{group}\Desinstalar {#MyAppName}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyShortcutName}"; Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"; IconFilename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
; Los celulares de la puerta entran a la notebook central por el wifi del router
; (CentralPuerta, puertos 8787 a 8796). Sin esta regla Windows los bloquea, y la red
; del router suele quedar como "pública": por eso profile=any. Se borra antes de
; crearla para no juntar una por cada instalación.
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""Junior Eventos - celulares de la puerta"""; Flags: runhidden; StatusMsg: "Preparando la puerta para los celulares..."
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall add rule name=""Junior Eventos - celulares de la puerta"" dir=in action=allow program=""{app}\{#MyAppExeName}"" protocol=TCP localport=8787-8796 profile=any enable=yes"; Flags: runhidden; StatusMsg: "Preparando la puerta para los celulares..."
; Las tablets de la barra entran a la notebook de la barra (la central de la barra,
; CentralBarra, puertos 8797 a 8806) y la buscan solas preguntando por la red (UDP 8777).
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""Junior Eventos - cajas de la barra"""; Flags: runhidden; StatusMsg: "Preparando la central de la barra..."
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall add rule name=""Junior Eventos - cajas de la barra"" dir=in action=allow program=""{app}\{#MyAppExeName}"" protocol=TCP localport=8797-8806 profile=any enable=yes"; Flags: runhidden; StatusMsg: "Preparando la central de la barra..."
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""Junior Eventos - buscar la central de la barra"""; Flags: runhidden; StatusMsg: "Preparando la central de la barra..."
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall add rule name=""Junior Eventos - buscar la central de la barra"" dir=in action=allow program=""{app}\{#MyAppExeName}"" protocol=UDP localport=8777 profile=any enable=yes"; Flags: runhidden; StatusMsg: "Preparando la central de la barra..."
Filename: "{app}\{#MyAppExeName}"; Description: "Abrir {#MyAppName}"; Flags: nowait postinstall skipifsilent

[UninstallRun]
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""Junior Eventos - celulares de la puerta"""; Flags: runhidden; RunOnceId: "BorrarReglaCelulares"
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""Junior Eventos - cajas de la barra"""; Flags: runhidden; RunOnceId: "BorrarReglaCajasBarra"
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""Junior Eventos - buscar la central de la barra"""; Flags: runhidden; RunOnceId: "BorrarReglaBuscarBarra"

[Code]
procedure InitializeWizard;
begin
  WizardSelectTasks('desktopicon');
end;
