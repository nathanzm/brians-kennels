@echo off

if not "%1" == "/SETENV" setlocal

set PATH=%~dp0strawberry-perl-5.32.0.1-64bit-portable\perl\site\bin;%~dp0strawberry-perl-5.32.0.1-64bit-portable\perl\bin;%~dp0strawberry-perl-5.32.0.1-64bit-portable\c\bin;%PATH%

set TERM=
set PERL_JSON_BACKEND=
set PERL_YAML_BACKEND=
set PERL5LIB=
set PERL5OPT=
set PERL_MM_OPT=
set PERL_MB_OPT=

if "%1" == "/SETENV" goto END

if not "%1" == "" "%~dp0strawberry-perl-5.32.0.1-64bit-portable\perl\bin\wperl.exe" %* & goto ENDLOCAL

echo ----------------------------------------------
echo  Starting Up Brian's Kennels Program!
echo ----------------------------------------------
perl -MConfig -e "printf("""Perl executable: %%s\nPerl version   : %%vd / $Config{archname}\n\n""", $^X, $^V)" 2>nul
if ERRORLEVEL==1 echo FATAL ERROR: 'perl' does not work; check if your strawberry pack is complete!

start wperl "%~dp0src\main.pl"

:ENDLOCAL
endlocal

:END
