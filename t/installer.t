# installer.t: checks the Windows installer script and the launcher.
use strict;
use warnings;

use FindBin;
use Test::More;

my $repo = "$FindBin::Bin/..";

##
# lines
#
# Args:
#   $path (string): a file, relative to the repo
#
# Returns:
#   (list) its lines, without comments
##
sub lines {
    my ($path) = @_;
    open my $fh, '<', "$repo/$path" or die "$path: $!";
    my @lines = grep { !/^;/ } <$fh>;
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

subtest 'REQ-068, REQ-069: customer data survives upgrades and uninstalls' =>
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

subtest 'REQ-067: everything the app needs is installed, and nothing else' =>
  sub {
    my ($perl) = map { /set PATH=%~dp0([^\\]+)/ } lines(q{Brian's Kennels.bat});
    is_deeply [ sort keys %flags ],
      [
        sort '{#MyAppExeName}', 'gdrive\config',
        'gdrive\database.csv',  'gdrive\template.htm',
        'media\*',              'src\*',
        "$perl\\*",             "$perl\\c\\bin\\*.dll"
      ],
      'the app, its data files and the Perl the launcher uses';
    ok(
        (
            grep { /start wperl "%~dp0src\\main\.pl"/ }
              lines(q{Brian's Kennels.bat})
        ),
        'the launcher starts the installed program'
    );
  };

subtest 'REQ-070: an upgrade removes the previous Perl' => sub {
    my ($perl) = map { /set PATH=%~dp0([^\\]+)/ } lines(q{Brian's Kennels.bat});
    ok(
        (
            grep { $_ eq qq{Type: filesandordirs; Name: "{app}\\$perl*"\n} }
              @script
        ),
        'every version of its folder is deleted before the new one is copied'
    );
};

subtest 'REQ-071: a newer version is not replaced' => sub {
    my $script  = join '', @script;
    my ($id)    = $script =~ /^AppId=\{(\{.*\})$/m;
    my ($check) = $script =~ /^function InitializeSetup: Boolean;(.*?^end;)/ms;
    like $check, qr/Uninstall\\\Q$id\E_is1', 'DisplayVersion'/,
      'the installed version is looked up';
    like $check,
qr/ComparePackedVersion\(NewVersion, InstalledVersion\) < 0.*Result := False/s,
      'and stops an older installer';
};

subtest 'REQ-067: the build puts everything the app needs in that Perl' => sub {
    my $build  = join '', lines('tools/build_installer.bat');
    my ($perl) = $build =~ /^set PERL_FOLDER=(.*)$/m;
    ok $flags{"$perl\\*"}, 'it fills the folder that is installed';
    my @lists = qw(requirements-cpan-windows.txt requirements-cpan.txt);
    like $build, qr/in \(@lists\) do/, 'from both lists';
    my @bad =
      grep { !/^(?:#|[0-9a-f]{64}  \S+\.tar\.gz$)/ } map { lines($_) } @lists;
    is_deeply \@bad, [], 'which give a SHA-256 for every module';
};

done_testing;
