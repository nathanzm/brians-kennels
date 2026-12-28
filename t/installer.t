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

subtest 'REQ-062, REQ-063: customer data survives upgrades and uninstalls' =>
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

subtest 'REQ-061: everything the app needs is installed, and nothing else' =>
  sub {
    my ($perl) = map { /set PATH=%~dp0([^\\]+)/ } lines(q{Brian's Kennels.bat});
    is_deeply [ sort keys %flags ],
      [
        sort '{#MyAppExeName}', 'gdrive\config',
        'gdrive\database.csv',  'gdrive\template.htm',
        'media\*',              'src\*',
        "$perl\\*"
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

done_testing;
