@rem = '--*-Perl-*--
@set "ErrorLevel="
@if "%OS%" == "Windows_NT" @goto WinNT
@perl -x -S "%0" %1 %2 %3 %4 %5 %6 %7 %8 %9
@set ErrorLevel=%ErrorLevel%
@goto endofperl
:WinNT
@perl -x -S %0 %*
@set ErrorLevel=%ErrorLevel%
@if NOT "%COMSPEC%" == "%SystemRoot%\system32\cmd.exe" @goto endofperl
@if %ErrorLevel% == 9009 @echo You do not have Perl in your PATH.
@goto endofperl
@rem ';
#!perl
#line 16
#!/bin/csh

# convert binary files to ascii, so they can be viewed or diffed

set dosconvert = 0
set macconvert = 0
if ("q$1" == "q-m") then
  set macconvert = 1
  shift
endif
if ("q$1" == "q-d") then
  set dosconvert = 1
  shift
endif

while ($#argv > 0)
  if ($dosconvert == 1) then
    perl -pe's/\r\n/\n/gs;s/\r/\n/gs' "$1" | cat -v >! "$1.ascii"
  else
    if ($macconvert == 1) then
      perl -pe's/\r/\n/gs' "$1" | cat -v >! "$1.ascii"
    else
      cat -v "$1" >! "$1.ascii"
    endif
  endif
  shift
end
__END__
:endofperl
@set "ErrorLevel=" & @goto _undefined_label_ 2>NUL || @"%COMSPEC%" /d/c @exit %ErrorLevel%
