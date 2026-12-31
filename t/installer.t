# installer.t: checks the Windows installer script and the launcher.
use strict;
use warnings;

use FindBin;       # finds the repo's folders
use Test::More;    # test functions

my $repo = "$FindBin::Bin/..";

##
# lines
#
# Args:
#   $path (string): a file, relative to the repo
#
# Returns:
#   (list) its lines, without comments and Windows line ends
##
sub lines {
    my ($path) = @_;
    open my $fh, '<', "$repo/$path" or die "$path: $!";
    my @lines = map { s/\r\n/\n/r } grep { !/^;/ } <$fh>;
    close $fh or die "$path: $!";
    return @lines;
}

my @script = lines('tools/brians_kennels_installation_script.iss');
my %flags =
  map {
    /^Source: "\{#SourcePath\}\\\.\.\\([^"]+)".*Flags: (.*?)\s*$/
      ? ( $1 => $2 )
      : ()
  } @script;

subtest 'REQ-069, REQ-070: customer data survives upgrades and uninstalls' =>
  sub {
    for my $file ( 'gdrive\config', 'gdrive\database.csv' ) {
        is $flags{$file}, 'onlyifdoesntexist uninsneveruninstall',
          "$file is only created when missing, and stays";
    }
    ok(
        ( grep { /^UninstallLogMode=overwrite$/ } @script ),
        'an older uninstall list that names them is dropped'
    );
  };

subtest 'REQ-070: the user can have the data deleted too' => sub {
    my $script = join '', @script;
    my ($ask)  = $script =~ /^procedure CurUninstallStepChanged(.*?^end;)/ms;
    my @no =
      $ask =~
      /SuppressibleMsgBox\([^\n]*, MB_YESNO or MB_DEFBUTTON2, IDNO\) = IDYES/g;
    is scalar(@no), 2, 'after two questions, whose default is No';
    like $ask, qr/customer records.*backups.*logs.*admin password/,
      'which say what is deleted';
    my @deleted = $ask =~ /DelTree\(ExpandConstant\('\{app\}\\(\w+)'\)/g;
    is_deeply [ sort @deleted ], [qw(backup gdrive log)],
      'and only the folders with data are';
};

subtest 'REQ-068: everything the app needs is installed, and nothing else' =>
  sub {
    my ($perl) = map { /set PATH=%~dp0([^\\]+)/ } lines(q{Brian's Kennels.bat});
    is_deeply [ sort keys %flags ],
      [
        sort '{#MyAppExeName}', 'gdrive\config',
        'gdrive\database.csv',  'gdrive\template.htm',
        'media\*',              'src\*',
        "$perl\\*",             "$perl\\c\\bin\\*.dll",
        "$perl\\c\\bin\\openssl.exe"
      ],
      'the app, its data files, the Perl the launcher uses and openssl';
    ok(
        (
            grep {
/\\c\\bin\\openssl[.]exe"; DestDir: "\{app\}\\\Q$perl\E\\c\\bin";/
            } @script
        ),
        'openssl is next to the DLLs it uses'
    );
    ok(
        (
            grep { /start wperl "%~dp0src\\main\.pl"/ }
              lines(q{Brian's Kennels.bat})
        ),
        'the launcher starts the installed program'
    );
  };

subtest 'REQ-071: the previous version leaves no program files' => sub {
    my %deleted =
      map { /^Type: filesandordirs; Name: "\{app\}\\(.*)"$/ ? ( $1 => 1 ) : () }
      @script;
    ok $deleted{$_}, "$_ of 1.0 is deleted"
      for qw(functions.pm gui.pm main.pl license.txt tools);
    my ($perl) = map { /set PATH=%~dp0([^\\]+)/ } lines(q{Brian's Kennels.bat});
    ok $deleted{$_}, "$_ is deleted before the new one is copied"
      for 'src', 'media', "$perl*";
    ok !( grep { /gdrive|backup|log|\\[*]/ } keys %deleted ),
      'the records, their backups and the logs are not';
};

subtest 'batch files have Windows line ends' => sub {
    for my $path ( glob "'$repo/*.bat' $repo/tools/*.bat" ) {
        open my $fh, '<:raw', $path or die "$path: $!";
        my @bad = grep { !/\r\n\z/ } <$fh>;
        close $fh or die "$path: $!";
        is scalar(@bad), 0, "$path, so that Windows finds its labels";
    }
};

subtest 'REQ-072: a newer version is not replaced' => sub {
    my $script  = join '', @script;
    my ($id)    = $script =~ /^AppId=\{(\{.*\})$/m;
    my ($check) = $script =~ /^function InitializeSetup: Boolean;(.*?^end;)/ms;
    like $check, qr/Uninstall\\\Q$id\E_is1', 'DisplayVersion'/,
      'the installed version is looked up';
    like $check,
qr/ComparePackedVersion\(NewVersion, InstalledVersion\) < 0.*Result := False/s,
      'and stops an older installer';
};

subtest 'REQ-077: an upgrade and a reinstallation are called that' => sub {
    my $script  = join '', @script;
    my ($check) = $script =~ /^function InitializeSetup: Boolean;(.*?^end;)/ms;
    like $check,
qr/ComparePackedVersion\(NewVersion, InstalledVersion\) > 0 then.*?Action := 'Upgrade';.*?from version ' \+ Installed \+ ' to /s,
      'an older version is upgraded, and both versions are named';
    like $check,
qr/SamePackedVersion\(NewVersion, InstalledVersion\) then.*?Action := 'Reinstall';.*?Version ' \+ Installed \+ ' is already installed/s,
      'the same version is reinstalled, and named';
    my ($pages) =
      $script =~ /^procedure CurPageChanged\(CurPageID: Integer\);(.*?^end;)/ms;
    like $pages, qr/Action = '' then\s+Exit;/,
      'a new installation keeps the usual texts';
    like $pages, qr/wpReady:.*Action.*wpInstalling:.*Action.*wpFinished:/s,
      'the page before anything changes says it, and so do those after it';
};

subtest 'REQ-077, REQ-086: an update is installed without a question' => sub {
    my $script  = join '', @script;
    my ($check) = $script =~ /^function InitializeSetup: Boolean;(.*?^end;)/ms;
    my @boxes   = $check =~ /(\w*MsgBox\w*)\(/g;
    is_deeply \@boxes, ['SuppressibleMsgBox'], 'the setup has one message';
    like $check,
      qr/NewVersion, InstalledVersion\) < 0 then\s+begin\s+SuppressibleMsgBox/,
      'which only an older setup shows';
    unlike $script, qr/(?<!Suppressible)MsgBox\(|Create\w+Page\(/,
      'and nothing else asks';
};

subtest 'REQ-086: the setup can replace the running program' => sub {
    my @off =
      grep { /^\s*CloseApplications\s*=\s*(?!(?:yes|force)\s*$)/i } @script;
    is_deeply \@off, [], 'it closes the program first';
    ok !( grep { /^\s*CloseApplicationsFilter/i } @script ),
      'whatever files of it are open';
    for my $path (
        'tools/brians_kennels_installation_script.iss',
        'tools/build_installer.bat',
        'tools/ci_installer.bat',
        'src/updates.pm'
      )
    {
        ok !( grep { /NOCLOSEAPPLICATIONS/i } lines($path) ),
          "$path doesn't turn that off";
    }
};

subtest 'REQ-087: the program opens again after an update' => sub {
    my @run =
      map { /^Filename: "\{app\}\\\{#MyAppExeName\}";.*Flags: (.*?)\s*$/ }
      @script;
    my @silent = grep { /\bskipifnotsilent\b/ } @run;
    is scalar(@silent), 1, 'a silent installation starts it';
    like "@silent", qr/\brunasoriginaluser\b/,
      'as the user, not as the administrator';
    is scalar( grep { /\bskipifsilent\b/ } @run ), 1,
      'and a normal installation still offers to';
};

subtest 'the list of installed programs shows the icon' => sub {
    my ($icon) =
      map { /^UninstallDisplayIcon=\{app\}\\media\\(\S+)$/ } @script;
    ok $icon && -e "$repo/media/$icon", 'which is one of the installed files';
};

subtest 'REQ-068: the build puts everything the app needs in that Perl' => sub {
    my $build  = join '', lines('tools/build_installer.bat');
    my ($perl) = $build =~ /^set PERL_FOLDER=(.*)$/m;
    ok $flags{"$perl\\*"}, 'it fills the folder that is installed';
    like $build,
qr/ PERL_SHA% .*? rmdir [ ]\/s[ ]\/q[ ]%PERL_FOLDER% .*? mkdir[ ]%PERL_FOLDER% /sx,
      'which it empties first, once the new Perl is downloaded and checked';
    my @lists = qw(packages-cpan-windows.txt packages-cpan.txt);
    like $build, qr/in \(@lists\) do/, 'from both lists';
    my @bad =
      grep { !/^(?:#|[0-9a-f]{64}  \S+\.tar\.gz$)/ } map { lines($_) } @lists;
    is_deeply \@bad, [], 'which give a SHA-256 for every module';
};

subtest 'the setup has a file name that GitHub keeps' => sub {
    my ($name) = map { /^OutputBaseFilename=(.*)$/ } @script;
    like $name, qr/-\{#MyAppVersion\}$/, 'with the version';
    ( my $prefix = $name ) =~ s/\{.*//;
    like $prefix, qr/^[\w-]+$/, 'without characters that it replaces with dots';
    for my $path (
        '.github/workflows/ci.yml', '.github/workflows/release.yml',
        'tools/ci_installer.bat',   'README.md'
      )
    {
        like join( '', lines($path) ), qr/\Q$prefix\E/, "$path uses it";
    }
};

subtest 'REQ-073: every change has to build a working installer' => sub {
    my $ci = join '', lines('.github/workflows/ci.yml');
    like $ci, qr/^  pull_request:$/m, 'on every pull request';
    like $ci,
      qr/installer:.*build[.]yml.*windows.*run: tools\\ci_installer[.]bat/s,
      'the installer is built on Windows';
    my $check = join '', lines('tools/ci_installer.bat');
    my $at    = -1;
    for my $step (
        'call tools\build_installer.bat || exit /b 1',
        't\crypto.t',
        'start "" /wait "%SETUP%"',
        'taskkill',
        'start "" /wait "%APP%\unins000.exe"',
        'The installer works'
      )
    {
        my $next = index $check, $step;
        cmp_ok $next, '>', $at, $step;
        $at = $next;
    }
};

subtest 'REQ-086, REQ-087, REQ-110: CI updates the running program' => sub {
    my $check = join '', lines('tools/ci_installer.bat');

    # Once, CI starts it itself, so that the program installs an update.
    my $own = 'start "" "%APP%\strawberry-perl\perl\bin\wperl.exe" '
      . '-I"%REPO%\t\lib" -MInstallUpdate "%APP%\src\main.pl"';
    my @starts = $check =~
      /^(\s*(?:call|start)\b[^\n]*(?:Kennels[.]bat|wperl|main[.]pl).*)$/mg;
    is_deeply \@starts, [$own], 'otherwise only the setup starts the program';
    like $check, qr/^set UPDATE_SETUP=%SETUP%\n\Q$own\E$/m,
      'and that run is told which setup to install';
    my $start =
      quotemeta 'start "" /wait "%SETUP%" /SILENT /NOCANCEL /NORESTART';
    my $update = qr{^$start(?: "?/LOG=[^"|&\n]*"?)?[ \t]*(?=\|\||&|$)}m;
    like $check, $update, 'the update has the switches the program uses';

    # The script as it runs: up to its first label, with every call of a
    # subroutine replaced by what's in it.
    my ( $main, %subs ) = split /^:(\w+)[ \t]*\n/m, $check;
    my $flow = $main =~ s/\bcall :(\w+)/$subs{$1} \/\/ ''/ger;
    $flow =~ s/^rem\b.*\n//mg;
    my ( $before, $after ) = split $update, $flow, 2;
    $before //= '';
    $after  //= '';
    like $before, qr/start "" \/wait "%SETUP%".*Monitoring database[.]/s,
      'the first installation, whose program starts up before the update';
    like $after, qr/Removing instance file.*taskkill/s,
      'the first program has ended';
    like $after, qr/(?:[*][.]instance|Monitoring database[.]).*taskkill/s,
      'the new one is waited for, then closed';
    like $after, qr/taskkill.*unins000[.]exe"/s, 'and uninstalled';
    like $after, qr/\Q$own\E.*unins000[.]exe"/s,
      'the program installs its own update after the direct one';
};

##
# installed
#
# Returns:
#   (string) what ci_installer.bat does from the first installation on, without
#            comments
##
sub installed {
    my ( $main, %subs ) = split /^:(\w+)[ \t]*\n/m,
      join '', lines('tools/ci_installer.bat');
    my $flow = $main =~ s/\bcall :(\w+)/$subs{$1} \/\/ ''/ger;
    $flow =~ s/^rem\b.*\n//mg;
    my ( undef, $after ) =
      split /^start "" \/wait "%SETUP%" %SILENT%/m, $flow, 2;
    return $after // '';
}

subtest 'REQ-078, REQ-073: CI sees that the installed one can check' => sub {
    my ($first) = split /^start "" \/wait "%SETUP%" \/SILENT/m, installed();
    like $first, qr/set FIRST=%LOG%/, 'after the first start';
    like $first, qr/set FIRST=%LOG%.*curl ended with code.*goto fail/s,
      "the check's curl has to end, with any code";
    like $first, qr/set FIRST=%LOG%.*for \/l %%i in \(1,1,60\)/s,
      'which is waited for up to a minute';
    like $first, qr/findstr[^\n]*can't be started[^\n]*&&[^\n]*goto fail/,
      'and curl has to start';
};

subtest 'REQ-093, REQ-098, REQ-073: CI tests what is installed' => sub {
    my $after = installed();
    my ($before_test) = $after =~ /\A(.*?t\\crypto[.]t)/s;
    ok defined $before_test, 'the signature and encryption test runs again';
    $before_test //= '';
    like $after,
      qr/^set "?TEST_OPENSSL=%APP%\\strawberry-perl\\c\\bin\\openssl[.]exe"?$/m,
      'with the installed openssl';
    like $before_test, qr/TEST_OPENSSL=/, 'which is set before it runs';
    like $before_test, qr/%APP%\\strawberry-perl\\perl\\bin\b/,
      'with the installed Perl';
    my $run = qr/^[^\n]*-I"%APP%\\src"[^\n]*t\\crypto[.]t[^\n]*/m;
    like $after, qr/$run\|\|[^\n]*goto fail/,
      "and the installed program's modules, and a failure counts";
};

subtest 'REQ-074, REQ-075, REQ-076: a version tag makes a draft release' =>
  sub {
    my $release = join '', lines('.github/workflows/release.yml');
    like $release, qr/push:\s+tags: \["v[*]"\]/, 'on a version tag';
    like $release, qr/run: tools\\ci_installer[.]bat/,
      'with an installer that is built and checked like any change';
    like $release,
qr/needs: installer.*release[.]yml.*version: \$\{\{ needs[.]installer[.]outputs[.]version/s,
      'only if that works, and only for its version';
    like join( '', lines('tools/ci_installer.bat') ),
      qr/MyAppVersion.*set VERSION=.*GITHUB_OUTPUT%" echo version=%VERSION%/s,
      'which comes from the installer script';
  };

subtest 'REQ-080: the program and its setup have the same version' => sub {
    my ($setup) = map { /^#define MyAppVersion "(.*)"$/ } @script;
    my ($program) =
      map { /^use constant VERSION\s*=>\s*'(.*)';/ } lines('src/updates.pm');
    ok defined $setup, 'the setup has a version';
    is $program, $setup, 'and the program knows it';
};

subtest 'REQ-089: the release notes are installed with the program' => sub {
    my ($version) = map { /^#define MyAppVersion "(.*)"$/ } @script;
    open my $fh, '<:raw', "$repo/src/release_notes.txt"
      or die "release_notes.txt: $!";
    local $/ = undef;
    my $notes = <$fh>;
    close $fh or die "release_notes.txt: $!";
    like $notes, qr/\ABrian's Kennels \Q$version\E\r?\n/,
      'for the version of the setup';
    unlike $notes, qr/[^\x20-\x7e\r\n]/, 'in plain ASCII';
    ok $flags{'src\*'}, 'with the other files of src';
};

done_testing;
