@echo off
rem Builds "Setup Brian's Kennels.exe" on 64-bit Windows 10 or later: downloads
rem Perl and the CPAN modules the program needs, checks each download against
rem its SHA-256, and runs Inno Setup 7. The folder's path can't have spaces.
setlocal
set PERL_URL=https://github.com/StrawberryPerl/Perl-Dist-Strawberry/releases/download/SP_54232_64bit/strawberry-perl-5.42.3.2-64bit-portable.zip
set PERL_SHA=102f1c85d0b12e3e03931e07bf755a12d556726fac2f1a5f18f64f09f74f1cca
set PERL_FOLDER=strawberry-perl
rem Tk as patched by the Strawberry Perl project. The one on CPAN doesn't
rem compile with this Perl, and cuts off 64-bit pointers on Windows.
set TK_URL=https://github.com/StrawberryPerl/Perl-Dist-Strawberry/releases/download/patched_cpan_modules/Tk-804.036_003.tar.gz
set TK_SHA=390b0d452a1c3c026c00aad6a2bb815f62dd0dbf8b24d2d142450cbd5a1ba14e
set ISCC=%ProgramFiles%\Inno Setup 7\ISCC.exe
set SYS=%SystemRoot%\System32
set DOWNLOAD=%TEMP%\brians-kennels-build
set PERL_CPANM_HOME=%DOWNLOAD%\cpanm

cd /d "%~dp0.." || exit /b 1
if not "%CD%" == "%CD: =%" (echo Move this folder to a path without spaces first. & exit /b 1)
if not exist "%ISCC%" (echo Install the 64-bit Inno Setup 7 first: https://jrsoftware.org/isinfo.php & exit /b 1)
if not exist "%DOWNLOAD%" mkdir "%DOWNLOAD%"

echo Getting Perl
%SYS%\curl.exe -fsSLo "%DOWNLOAD%\perl.zip" %PERL_URL% || exit /b 1
%SYS%\certutil.exe -hashfile "%DOWNLOAD%\perl.zip" SHA256 | %SYS%\findstr.exe /i %PERL_SHA% >nul || (echo Wrong SHA-256: Perl & exit /b 1)
rem Replace the Perl from an earlier build, so nothing old mixes with the new one.
if exist %PERL_FOLDER% rmdir /s /q %PERL_FOLDER%
if exist %PERL_FOLDER% (echo Close every program that uses the %PERL_FOLDER% folder first. & exit /b 1)
mkdir %PERL_FOLDER% || exit /b 1
%SYS%\tar.exe -xf "%DOWNLOAD%\perl.zip" -C %PERL_FOLDER% || exit /b 1

rem Only this Perl and its compiler. The mirror doesn't exist, so a module
rem missing from the lists fails here instead of being downloaded unchecked.
set PATH=%CD%\%PERL_FOLDER%\perl\site\bin;%CD%\%PERL_FOLDER%\perl\bin;%CD%\%PERL_FOLDER%\c\bin;%SYS%
call :install %TK_SHA% %TK_URL% || exit /b 1
for /f "eol=# tokens=1,2" %%a in (requirements-cpan-windows.txt requirements-cpan.txt) do (
    call :install %%a https://cpan.metacpan.org/authors/id/%%b || exit /b 1
)

echo Checking that the program loads
cd src
perl -I. -Mfunctions -e "POSIX::_exit(0)" || exit /b 1
cd ..

echo Building the installer
"%ISCC%" /Q tools\brians_kennels_installation_script.iss || exit /b 1
rmdir /s /q "%DOWNLOAD%"
echo Done: tools\Setup Brian's Kennels.exe
exit /b 0

rem Installs one module. Arguments: its SHA-256 and its URL.
:install
echo Installing %2
%SYS%\curl.exe -fsSLo "%DOWNLOAD%\module.tar.gz" %2 || exit /b 1
%SYS%\certutil.exe -hashfile "%DOWNLOAD%\module.tar.gz" SHA256 | %SYS%\findstr.exe /i %1 >nul || (echo Wrong SHA-256: %2 & exit /b 1)
call cpanm --quiet --notest --mirror file:///nonexistent --mirror-only "%DOWNLOAD%\module.tar.gz" || exit /b 1
