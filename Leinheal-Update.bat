@echo off
chcp 65001 >nul
setlocal EnableDelayedExpansion
title Leinheal'n Update

rem ============================================================
rem  Leinheal'n Auto-Update
rem  Holt die neueste Version von GitHub und kopiert sie in den
rem  AddOns-Ordner. Deine Einstellungen (WTF-Ordner) bleiben.
rem ============================================================

rem --- HIER deinen GitHub-Namen und den Repo-Namen eintragen ---
set "GH_USER=finger187"
set "GH_REPO=Leinhealn"
set "GH_BRANCH=main"
rem -------------------------------------------------------------

set "CFG=%~dp0Leinheal-Update.cfg"
set "ADDONS="

if exist "%CFG%" (
    set /p ADDONS=<"%CFG%"
)

if not defined ADDONS (
    echo.
    echo Erster Start: Wo liegt dein AddOns-Ordner von WoW Forever?
    echo Beispiel: C:\Program Files ^(x86^)\World of Warcraft\_forever_\Interface\AddOns
    echo Tipp: Ordner im Explorer oeffnen, oben in die Adresszeile klicken, kopieren.
    echo.
    set /p ADDONS=Pfad einfuegen und Enter druecken:
    set "ADDONS=!ADDONS:"=!"
    if not exist "!ADDONS!" (
        echo.
        echo Den Ordner gibt es nicht: "!ADDONS!"
        pause
        exit /b 1
    )
    > "%CFG%" echo !ADDONS!
    echo Gespeichert. Beim naechsten Mal wird nicht mehr gefragt.
)

if not exist "%ADDONS%" (
    echo Der gespeicherte AddOns-Ordner existiert nicht mehr: "%ADDONS%"
    echo Loesche Leinheal-Update.cfg und starte neu.
    pause
    exit /b 1
)

set "TMPDIR=%TEMP%\LeinhealUpdate"
set "ZIP=%TMPDIR%\lh.zip"
if exist "%TMPDIR%" rmdir /s /q "%TMPDIR%"
mkdir "%TMPDIR%"

echo.
echo Lade neueste Version ...
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ProgressPreference='SilentlyContinue'; [Net.ServicePointManager]::SecurityProtocol='Tls12';" ^
  "Invoke-WebRequest -UseBasicParsing -Uri 'https://github.com/%GH_USER%/%GH_REPO%/archive/refs/heads/%GH_BRANCH%.zip' -OutFile '%ZIP%';" ^
  "Expand-Archive -Force -Path '%ZIP%' -DestinationPath '%TMPDIR%'"
if errorlevel 1 (
    echo.
    echo Download fehlgeschlagen. Internet da? Stimmt GH_USER oben in der Datei?
    pause
    exit /b 1
)

set "SRC=%TMPDIR%\%GH_REPO%-%GH_BRANCH%\Leinhealn"
if not exist "%SRC%\Leinhealn.toc" (
    echo.
    echo Im Download fehlt der Ordner "Leinhealn". Repo-Aufbau pruefen.
    pause
    exit /b 1
)

echo Kopiere nach "%ADDONS%\Leinhealn" ...
robocopy "%SRC%" "%ADDONS%\Leinhealn" /MIR /NFL /NDL /NJH /NJS /NP >nul
if errorlevel 8 (
    echo Kopieren fehlgeschlagen. Ist WoW-Ordner schreibgeschuetzt?
    pause
    exit /b 1
)

for /f "tokens=2 delims=:" %%V in ('findstr /b /c:"## Version:" "%ADDONS%\Leinhealn\Leinhealn.toc"') do set "VER=%%V"
rmdir /s /q "%TMPDIR%"

echo.
echo Fertig! Leinheal'n Version%VER% ist installiert.
echo Im Spiel /reload eingeben (oder WoW neu starten).
echo.
pause
