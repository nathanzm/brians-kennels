@echo off
rem For GitHub's Windows runners: installs Inno Setup 7, builds the installer
rem with build_installer.bat, and checks that it installs, starts the program
rem and uninstalls. It changes installed programs, so it only runs there.
setlocal
if not "%GITHUB_ACTIONS%" == "true" (echo This runs on GitHub only. Use build_installer.bat instead. & exit /b 1)
set INNO_URL=https://github.com/jrsoftware/issrc/releases/download/is-7_1_1/innosetup-7.1.1-x64.exe
set INNO_SHA=8a5a6711c3766a6e5fb74f280ba0e3551e719ce94538d901fdbd1f8f9920b3f0
set SYS=%SystemRoot%\System32
set SILENT=/VERYSILENT /SUPPRESSMSGBOXES /NORESTART
set APP=%ProgramFiles(x86)%\Brian's Kennels
cd /d "%~dp0.." || exit /b 1
for /f "tokens=3" %%v in ('%SYS%\findstr.exe /b /c:"#define MyAppVersion" tools\brians_kennels_installation_script.iss') do set VERSION=%%~v
set SETUP=tools\Brians-Kennels-Setup-%VERSION%.exe

echo Installing Inno Setup
%SYS%\curl.exe -fsSLo "%TEMP%\inno.exe" %INNO_URL% || exit /b 1
%SYS%\certutil.exe -hashfile "%TEMP%\inno.exe" SHA256 | %SYS%\findstr.exe /i %INNO_SHA% >nul || (echo Wrong SHA-256: Inno Setup & exit /b 1)
start "" /wait "%TEMP%\inno.exe" %SILENT% /ALLUSERS || (echo Inno Setup didn't install. & exit /b 1)

call tools\build_installer.bat || exit /b 1

echo Installing the program over 1.0's files
mkdir "%APP%\media" "%APP%\tools" || exit /b 1
for %%f in (functions.pm gui.pm main.pl license.txt tools\MDBPlus.exe) do echo old>"%APP%\%%f"
start "" /wait "%SETUP%" %SILENT% "/LOG=%TEMP%\setup.log" || (type "%TEMP%\setup.log" & echo The installer failed. & exit /b 1)

pushd "%APP%" || (echo The installer installed nothing. & exit /b 1)

rem While it runs, the program has a marker file, which it removes at the end.
echo Starting the program
call "Brian's Kennels.bat"
for /l %%i in (1,1,60) do if not exist gdrive\*.instance %SYS%\ping.exe -n 2 127.0.0.1 >nul
%SYS%\ping.exe -n 11 127.0.0.1 >nul
%SYS%\taskkill.exe /im wperl.exe
for /l %%i in (1,1,30) do if exist gdrive\*.instance %SYS%\ping.exe -n 2 127.0.0.1 >nul
for %%f in (log\*.txt) do type %%f >>"%TEMP%\program.log"
type "%TEMP%\program.log"
if exist gdrive\*.instance (echo The program didn't close. & exit /b 1)
%SYS%\findstr.exe /c:"Monitoring database." "%TEMP%\program.log" >nul || (echo The program didn't start. & exit /b 1)
%SYS%\findstr.exe /i /c:"error" "%TEMP%\program.log" >nul && (echo The program reported an error. & exit /b 1)
popd

echo Uninstalling
start "" /wait "%APP%\unins000.exe" %SILENT%
for /l %%i in (1,1,60) do if exist "%APP%\unins000.exe" %SYS%\ping.exe -n 2 127.0.0.1 >nul
dir /b "%APP%" | %SYS%\findstr.exe /v /x "backup gdrive log" && (echo These program files are still there. & exit /b 1)
if not exist "%APP%\gdrive\database.csv" (echo The records are gone. & exit /b 1)
if not exist "%APP%\gdrive\config" (echo The admin password is gone. & exit /b 1)

>>"%GITHUB_OUTPUT%" echo version=%VERSION%
echo The installer works.
exit /b 0
