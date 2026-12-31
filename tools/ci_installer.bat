@echo off
rem For GitHub's Windows runners: installs Inno Setup 7, builds the installer
rem with build_installer.bat, and checks that it installs, starts the program,
rem updates it while it runs and uninstalls. It changes installed programs, so it
rem only runs there.
setlocal
if not "%GITHUB_ACTIONS%" == "true" (echo This runs on GitHub only. Use build_installer.bat instead. & exit /b 1)
set INNO_URL=https://github.com/jrsoftware/issrc/releases/download/is-7_1_1/innosetup-7.1.1-x64.exe
set INNO_SHA=8a5a6711c3766a6e5fb74f280ba0e3551e719ce94538d901fdbd1f8f9920b3f0
set SYS=%SystemRoot%\System32
set SILENT=/VERYSILENT /SUPPRESSMSGBOXES /NORESTART
set APP=%ProgramFiles(x86)%\Brian's Kennels
cd /d "%~dp0.." || exit /b 1
for /f "tokens=3" %%v in ('%SYS%\findstr.exe /b /c:"#define MyAppVersion" tools\brians_kennels_installation_script.iss') do set VERSION=%%~v
set SETUP=%CD%\tools\Brians-Kennels-Setup-%VERSION%.exe

echo Installing Inno Setup
%SYS%\curl.exe -fsSLo "%TEMP%\inno.exe" %INNO_URL% || exit /b 1
%SYS%\certutil.exe -hashfile "%TEMP%\inno.exe" SHA256 | %SYS%\findstr.exe /i %INNO_SHA% >nul || (echo Wrong SHA-256: Inno Setup & exit /b 1)
start "" /wait "%TEMP%\inno.exe" %SILENT% /ALLUSERS || (echo Inno Setup didn't install. & exit /b 1)

call tools\build_installer.bat || exit /b 1

rem The part of the program that needs openssl, with the Perl that was built.
echo Testing signatures and encryption
setlocal
set PATH=%CD%\strawberry-perl\perl\site\bin;%CD%\strawberry-perl\perl\bin;%CD%\strawberry-perl\c\bin;%SYS%
strawberry-perl\perl\bin\perl.exe -Isrc t\crypto.t || (echo The test failed. & exit /b 1)
endlocal

echo Installing the program over 1.0's files
mkdir "%APP%\media" "%APP%\tools" || exit /b 1
for %%f in (functions.pm gui.pm main.pl license.txt tools\MDBPlus.exe) do echo old>"%APP%\%%f"
start "" /wait "%SETUP%" %SILENT% "/LOG=%TEMP%\setup.log" || (echo The installer failed. & goto fail)

pushd "%APP%" || (echo The installer installed nothing. & goto fail)

rem A silent installation opens the program by itself.
echo Waiting for the program
set FIRST=
call :wait_for_program || (echo The program didn't start. & goto fail)
set FIRST=%LOG%

rem The switches that the program starts an update with.
echo Updating the program while it runs
start "" /wait "%SETUP%" /SILENT /NOCANCEL /NORESTART "/LOG=%TEMP%\update.log"
if not "%ERRORLEVEL%" == "0" (echo The update failed. & goto fail)
%SYS%\findstr.exe /c:"Removing instance file" "%FIRST%" >nul || (echo The update didn't close the program. & goto fail)
call :wait_for_program || (echo The program didn't open again. & goto fail)

echo Closing the program
%SYS%\taskkill.exe /im wperl.exe
for /l %%i in (1,1,30) do if exist gdrive\*.instance %SYS%\ping.exe -n 2 127.0.0.1 >nul
if exist gdrive\*.instance (echo The program didn't close. & goto fail)
%SYS%\findstr.exe /i /c:"error" log\*.txt >nul && (echo The program reported an error. & goto fail)
popd

echo Uninstalling
start "" /wait "%APP%\unins000.exe" %SILENT%
for /l %%i in (1,1,60) do if exist "%APP%\unins000.exe" %SYS%\ping.exe -n 2 127.0.0.1 >nul
dir /b "%APP%" | %SYS%\findstr.exe /v /x "backup gdrive log" && (echo These program files are still there. & goto fail)
if not exist "%APP%\gdrive\database.csv" (echo The records are gone. & goto fail)
if not exist "%APP%\gdrive\config" (echo The admin password is gone. & goto fail)

>>"%GITHUB_OUTPUT%" echo version=%VERSION%
echo The installer works.
exit /b 0

rem Waits up to a minute until a run other than FIRST has logged that it's ready,
rem and sets LOG to that run's log. The window appears just after that line.
:wait_for_program
set LOG=
for /l %%i in (1,1,60) do (
    for %%f in (log\*.txt) do if not "%%f" == "%FIRST%" %SYS%\findstr.exe /c:"Monitoring database." %%f >nul && set LOG=%%f
    if not defined LOG %SYS%\ping.exe -n 2 127.0.0.1 >nul
)
if not defined LOG exit /b 1
%SYS%\ping.exe -n 6 127.0.0.1 >nul
exit /b 0

rem Nobody can look at this computer afterwards, so this prints the logs. The
rem program is closed first, so that its log shows how it ends.
:fail
%SYS%\taskkill.exe /im wperl.exe >nul 2>&1
%SYS%\ping.exe -n 11 127.0.0.1 >nul
for %%f in ("%TEMP%\setup.log" "%TEMP%\update.log" "%APP%\log\*.txt") do if exist "%%~f" (echo ---- %%~f & type "%%~f")
exit /b 1
