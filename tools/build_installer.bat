@echo off
rem Builds "Setup Brian's Kennels.exe" on 64-bit Windows 10 or later: downloads
rem Perl and the CPAN modules the program needs, checks each download against
rem its SHA-256, and runs Inno Setup 6. The folder's path can't have spaces.
setlocal
set PERL_FOLDER=strawberry-perl-5.32.0.1-64bit-portable
set PERL_SHA=3d83ba14b1cd007c656c86ab1c2197b812e709e3ed35fb3ddaebaf31e9cda13b
set ISCC=%ProgramFiles(x86)%\Inno Setup 6\ISCC.exe
set SYS=%SystemRoot%\System32
set DOWNLOAD=%TEMP%\brians-kennels-build
set PERL_CPANM_HOME=%DOWNLOAD%\cpanm

cd /d "%~dp0.." || exit /b 1
if not "%CD%" == "%CD: =%" (echo Move this folder to a path without spaces first. & exit /b 1)
if exist %PERL_FOLDER% (echo Delete the %PERL_FOLDER% folder first, so the build starts clean. & exit /b 1)
if not exist "%ISCC%" (echo Install Inno Setup 6 first: https://jrsoftware.org/isinfo.php & exit /b 1)
if not exist "%DOWNLOAD%" mkdir "%DOWNLOAD%"

echo Getting Perl
%SYS%\curl.exe -fsSLo "%DOWNLOAD%\perl.zip" https://strawberryperl.com/download/5.32.0.1/%PERL_FOLDER%.zip || exit /b 1
%SYS%\certutil.exe -hashfile "%DOWNLOAD%\perl.zip" SHA256 | %SYS%\findstr.exe /i %PERL_SHA% >nul || (echo Wrong SHA-256: Perl & exit /b 1)
mkdir %PERL_FOLDER%
%SYS%\tar.exe -xf "%DOWNLOAD%\perl.zip" -C %PERL_FOLDER% || exit /b 1

rem Only this Perl and its compiler. The mirror doesn't exist, so a module
rem missing from the lists fails here instead of being downloaded unchecked.
set PATH=%CD%\%PERL_FOLDER%\perl\site\bin;%CD%\%PERL_FOLDER%\perl\bin;%CD%\%PERL_FOLDER%\c\bin;%SYS%
for /f "eol=# tokens=1,2" %%a in (requirements-cpan-windows.txt requirements-cpan.txt) do (
    echo Installing %%b
    %SYS%\curl.exe -fsSLo "%DOWNLOAD%\module.tar.gz" https://cpan.metacpan.org/authors/id/%%b || exit /b 1
    %SYS%\certutil.exe -hashfile "%DOWNLOAD%\module.tar.gz" SHA256 | %SYS%\findstr.exe /i %%a >nul || (echo Wrong SHA-256: %%b & exit /b 1)
    call cpanm --quiet --notest --mirror file:///nonexistent --mirror-only "%DOWNLOAD%\module.tar.gz" || exit /b 1
)

echo Checking that the program loads
cd src
perl -I. -Mfunctions -e "POSIX::_exit(0)" || exit /b 1
cd ..

echo Building the installer
"%ISCC%" /Q tools\brians_kennels_installation_script.iss || exit /b 1
rmdir /s /q "%DOWNLOAD%"
echo Done: tools\Setup Brian's Kennels.exe
