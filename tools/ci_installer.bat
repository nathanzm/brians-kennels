@echo off
rem For GitHub's Windows runners: installs Inno Setup 7, builds the installer
rem with build_installer.bat, and tests it and the program that it installs. It
rem changes installed programs, so it only runs there.
setlocal
if not "%GITHUB_ACTIONS%" == "true" (echo This runs on GitHub only. Use build_installer.bat instead. & exit /b 1)
set INNO_URL=https://github.com/jrsoftware/issrc/releases/download/is-7_1_1/innosetup-7.1.1-x64.exe
set INNO_SHA=8a5a6711c3766a6e5fb74f280ba0e3551e719ce94538d901fdbd1f8f9920b3f0
set SYS=%SystemRoot%\System32
cd /d "%~dp0.." || exit /b 1
for /f "tokens=3" %%v in ('%SYS%\findstr.exe /b /c:"#define MyAppVersion" tools\brians_kennels_installation_script.iss') do set VERSION=%%~v
set SETUP=%CD%\tools\Brians-Kennels-Setup-%VERSION%.exe

echo Installing Inno Setup
%SYS%\curl.exe -fsSLo "%TEMP%\inno.exe" %INNO_URL% || exit /b 1
%SYS%\certutil.exe -hashfile "%TEMP%\inno.exe" SHA256 | %SYS%\findstr.exe /i %INNO_SHA% >nul || (echo Wrong SHA-256: Inno Setup & exit /b 1)
start "" /wait "%TEMP%\inno.exe" /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /ALLUSERS || (echo Inno Setup didn't install. & exit /b 1)

call tools\build_installer.bat || exit /b 1

rem The tests run with the Perl that was built. windows.t reads SETUP and VERSION.
set PATH=%CD%\strawberry-perl\perl\site\bin;%CD%\strawberry-perl\perl\bin;%CD%\strawberry-perl\c\bin;%SYS%
echo Testing signatures and encryption
perl -Isrc t\crypto.t || exit /b 1
echo Testing the installer and the installed program
perl t\windows.t || exit /b 1

>>"%GITHUB_OUTPUT%" echo version=%VERSION%
echo The installer works.
