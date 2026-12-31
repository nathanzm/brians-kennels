# main.t: runs the program itself, start to finish, in its own process.
use strict;
use warnings;

use Cwd 'abs_path';            # absolute paths
use Fcntl qw(:flock);          # holds the program's lock
use File::Path 'make_path';    # creates folders
use File::Temp 'tempdir';      # temporary folders
use FindBin;
use lib "$FindBin::Bin/lib";
use Display;                   # virtual display
use Test::More;                # test functions

my $repo = abs_path("$FindBin::Bin/..");

##
# run_app
#
# Runs main.pl in a fresh data folder. Real windows open; a timer inside the
# app presses the given buttons.
#
# Args:
#   $setup (code ref): prepares the folder, which it gets as its argument
#   $script (string): Perl code to run inside the app before main.pl
#
# Returns:
#   (list) exit code, folder, log text
##
sub run_app {
    my ( $setup, $script ) = @_;
    my $home = tempdir( CLEANUP => 1 );
    make_path( "$home/src", "$home/gdrive" );
    symlink "$repo/media", "$home/media" or die $!;

    # Only these: a working copy can also hold real customer data.
    my @data = map { "$repo/gdrive/$_" } qw(config database.csv template.htm);
    system 'cp', @data, "$home/gdrive";
    $setup->($home);
    open my $fh, '>', "$home/Before.pm" or die $!;
    print {$fh} <<"PERL";
package main;
use lib '$repo/src';
use FindBin;
BEGIN { \$FindBin::Bin = '$home/src' }
use functions;
sub press { my (\$text, \@from) = \@_; while (my \$w = shift \@from) {
    return \$w->invoke if ref \$w eq 'Tk::Button' && \$w->cget('-text') eq \$text && \$w->viewable;
    push \@from, \$w->children } }
\$gui::mw->repeat(200, sub { for my \$button (qw(Ok Quit)) {
    press(\$button, grep { Tk::Exists(\$_) } \$gui::splash_screen, \$gui::mw) } });
$script
1;
PERL
    close $fh or die $!;

    # Through PERL5OPT, so that the coverage tool, when used, loads first.
    local $ENV{PERL5OPT} = join ' ', $ENV{PERL5OPT} // (), "-I$home",
      '-MBefore';
    my $code = system( 'timeout', '60', $^X, "$repo/src/main.pl" ) >> 8;
    my $log  = '';

    for my $file ( glob "$home/log/*" ) {
        open my $in, '<', $file or die $!;
        local $/ = undef;
        $log .= <$in>;
    }
    return ( $code, $home, $log );
}

##
# marker
#
# Args:
#   $home (string): the data folder
#
# Returns:
#   (list) the running-instance files in it
##
sub marker { my ($home) = @_; return glob "$home/gdrive/*.instance" }

subtest 'REQ-049, REQ-067: a normal run' => sub {
    my ( $code, $home, $log ) = run_app(
        sub { },
        q{$gui::mw->after(1500, sub { open my $f, '>', functions::TEMP_PRINTOUT; close $f; $gui::mw->destroy });}
    );
    is $code,                   0,     'ends without an error';
    is scalar( marker($home) ), undef, 'the running marker is removed';
    ok !-e "$home/temp.htm", 'and so is the printed slip';
    like $log, qr/Monitoring database/, 'the run is logged';
};

my $close_soon = q{$gui::mw->after(1500, sub { $gui::mw->destroy });};

subtest 'REQ-058: starting after a crash' => sub {
    my $crash = q{$gui::mw->after(1500, sub { kill 'KILL', $$ });};
    my ( $code, $home, $log ) = run_app( sub { }, $crash );
    my ($left) = marker($home);
    ok $left && -e "$home/running.lock", 'and left its files behind';
    my $same_files = sub {
        system 'cp', $left,                "$_[0]/gdrive";
        system 'cp', "$home/running.lock", $_[0];
    };
    ( $code, $home, $log ) = run_app( $same_files, $close_soon );
    is $code, 0, 'the next start works';
    unlike $log, qr/already running/,     'at the first try';
    like $log,   qr/Monitoring database/, 'and loads the records';
};

subtest 'REQ-044: a second start on the same computer' => sub {
    my $running;
    my $setup = sub {
        open $running, '>>', "$_[0]/running.lock" or die $!;
        flock $running, LOCK_EX or die $!;
        open my $slip, '>', "$_[0]/temp.htm" or die $!;
        close $slip or die $!;
    };
    my ( $code, $home, $log ) = run_app( $setup, $close_soon );
    is $code, 0, 'is refused without an error';
    like $log,   qr/already running/,     'the user is told';
    unlike $log, qr/Monitoring database/, 'the records are not opened';
    my ($request) = marker($home);
    open my $in, '<', $request or die $!;
    is scalar(<$in>), 'SHOW', 'the running one is asked to show its window';
    close $in or die $!;
    ok -e "$home/temp.htm", 'and its slip stays';
};

subtest 'REQ-050, REQ-056, REQ-057: an unreadable database stops the start' =>
  sub {
    my $broken = sub { unlink "$_[0]/gdrive/database.csv" };
    my ( $code, $home, $log ) = run_app( $broken, '' );
    isnt $code, 0, 'with an error';
    like $log, qr/Displaying to user.*Unable to open/s, 'that the user sees';
    ( $code, $home, $log ) =
      run_app( $broken, q{$gui::splash_screen->Destroy;} );
    isnt $code, 0, 'also once the splash screen is gone';
    like $log, qr/Displaying to user/, 'that the user sees';
  };

subtest 'REQ-049, REQ-050: no run without a log' => sub {
    my ($code) =
      run_app( sub { }, 'no warnings; *functions::start_logging = sub { 0 };' );
    isnt $code, 0, 'the start stops with an error';
};

subtest 'REQ-050: cleaning up can fail' => sub {
    my ( $code, $home, $log ) = run_app(
        sub { },
        q{$gui::mw->after(1500, sub { mkdir functions::TEMP_PRINTOUT; unlink functions::INSTANCE_FILE; mkdir functions::INSTANCE_FILE; $gui::mw->destroy });}
    );
    like $log, qr/Unable to remove instance file/, 'the marker';
    ( $code, $home, $log ) = run_app(
        sub { },
        q{$gui::mw->after(1500, sub { mkdir functions::TEMP_PRINTOUT; $gui::mw->destroy });}
    );
    like $log, qr/Unable to temp printout file/, 'the slip';
};

done_testing;
