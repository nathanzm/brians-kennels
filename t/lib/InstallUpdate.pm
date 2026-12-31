# InstallUpdate.pm: makes the installed program install an update by itself, for
# tools/ci_installer.bat. Loaded with -M before main.pl; the environment
# variable UPDATE_SETUP has the setup's path.
package InstallUpdate;

use strict;
use warnings;

use FindBin;              # finds the program's own folder
use lib $FindBin::Bin;    # the program's modules

use functions;            # loads the window, too
use updates;              # installs the update

# The setup that CI builds has no signature.
{
    no warnings 'redefine';
    *crypto::signature_ok = sub { return 1 };
}

# The program uses slashes in this path.
( my $setup = $ENV{UPDATE_SETUP} ) =~ tr{\\}{/};

# By then, the window is open and its first check for an update is over.
$gui::mw->after( 10_000, sub { updates::install($setup) } );

1;
