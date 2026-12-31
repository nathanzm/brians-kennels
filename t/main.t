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
use FakeGitHub;                # curl, the setup and releases
use Test::More;                # test functions
use Time::HiRes 'sleep';       # short waits

my $repo = abs_path("$FindBin::Bin/..");

##
# run_app
#
# Runs main.pl in a fresh data folder. Real windows open; a timer inside the
# app presses the given buttons. curl is a stand-in, which has nothing to serve
# unless github() was called and given a release before.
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
    github() if !$FAKE;
    open my $fh, '>', "$home/Before.pm" or die $!;
    print {$fh} <<"PERL";
package main;
use lib '$repo/src';
use FindBin;
BEGIN { \$FindBin::Bin = '$home/src' }
use functions;
# The program never reaches the network, and its stand-ins load none of this.
require updates;
require crypto;
\$updates::curl = '$FAKE/curl';
\$updates::folder = '$FAKE/update';
\$crypto::openssl = '$OPENSSL';
\$crypto::keys = '$FAKE';
delete \$ENV{PERL5OPT};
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

subtest 'REQ-049, REQ-066, REQ-067: a normal run' => sub {
    my ( $code, $home, $log ) = run_app(
        sub { },
q{$gui::mw->after(1500, sub { open my $f, '>', functions::TEMP_PRINTOUT; close $f; $gui::mw->destroy });}
    );
    is $code,                   0,     'ends without an error';
    is scalar( marker($home) ), undef, 'the running marker is removed';
    ok !-e "$home/temp.htm", 'and so is the printed slip';
    like $log, qr/Monitoring database/, 'the run is logged';
};

subtest 'REQ-111: closing the window while a message is open' => sub {
    my ( $code, $home, $log ) = run_app(
        sub { },
        q{$gui::mw->after(1500, sub {
            $gui::mw->after(50, sub {
                print 'Message open: ', !!$gui::mw->grabCurrent, "\n";
                $gui::mw->protocol('WM_DELETE_WINDOW')->Call;
                print "Still running\n";
            });
            functions::search_entries();
        });
        $gui::mw->after(4000, sub {
            $gui::mw->protocol('WM_DELETE_WINDOW')->Call });}
    );
    like $log, qr/Message open: 1\nStill running/, 'does nothing';
    is $code, 0, 'and closes the program once the message is answered';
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

##
# new_github
#
# Stand-ins for one run, with a release of version 1.3.
#
# Returns:
#   (string) the setup's file name
##
sub new_github {
    github();
    return publish('1.3');
}

# Presses "Update Now", then closes the window as Windows does, once the given
# stand-in runs. Notes which message holds the input then.
sub update_and_close {
    my ($runs) = @_;
    return <<"PERL";
\$gui::mw->repeat(200, sub { press('Update Now', \$gui::mw) });
my \$closed;
\$gui::mw->repeat(300, sub {
    return if \$closed || !-s '$FAKE/$runs';
    \$closed = 1;
    my \$grab = \$gui::mw->grabCurrent;
    print 'Holding the input: ', \$grab ? \$grab->toplevel->title : 'none', "\\n";
    \$gui::mw->protocol('WM_DELETE_WINDOW')->Call;
});
PERL
}

##
# minimize_and_close
#
# Presses "Update Now", minimizes the window during the download of the setup,
# which waits until then, and closes the program once the setup runs.
#
# Args:
#   $name (string): the setup's file name
#
# Returns:
#   (string) the code for inside the app
##
sub minimize_and_close {
    my ($name) = @_;
    return <<"PERL";
\$gui::mw->repeat(200, sub { press('Update Now', \$gui::mw) });
my (\$hidden, \$closed);
\$gui::mw->repeat(300, sub {
    if (!\$hidden) {
        open my \$calls, '<', '$FAKE/curl.calls' or return;
        my \@calls = <\$calls>;
        return if \@calls < 3;
        \$hidden = 1;
        \$gui::mw->withdraw;
        print "Minimized during the download\\n";
        unlink '$FAKE/serve/$name.wait';
    }
    elsif (!\$closed && -s '$FAKE/setup.pids') {
        \$closed = 1;
        print 'Back in view: ', (\$gui::mw->viewable ? 'yes' : 'no'), "\\n";
        \$gui::mw->protocol('WM_DELETE_WINDOW')->Call;
    }
});
PERL
}

##
# gone
#
# Args:
#   @pids (list): processes
#
# Returns:
#   (bool) true if none of them runs within a few seconds
##
sub gone {
    my (@pids) = @_;
    for ( 1 .. 30 ) {
        return 1 if !grep { alive($_) } @pids;
        sleep 0.1;
    }
    return 0;
}

subtest 'REQ-078: the program looks for an update when it starts' => sub {
    github();
    my ( $code, $home, $log ) =
      run_app( sub { }, q{$gui::mw->after(3000, sub { $gui::mw->destroy });} );
    is $code, 0, 'a run without internet ends without an error';
    my @calls = curl_calls();
    is scalar(@calls), 1, 'one check';
    is $calls[0] && $calls[0][-1],
      'https://api.github.com/repos/nathanzm/brians-kennels/releases/latest',
      'of the latest release';
    unlike $log, qr/error/i, 'REQ-108: whose failure is not an error';
    ok !-e "$FAKE/update", 'and nothing is left in the temp folder';
};

subtest 'REQ-083: closing the program while an update is offered' => sub {
    new_github();
    my $close = <<'PERL';
my $closed;
$gui::mw->repeat(300, sub {
    my $grab = $gui::mw->grabCurrent;
    return if $closed || !$grab || $grab->toplevel->title ne 'Update Available';
    $closed = 1;
    print "Closing during the offer\n";
    $gui::mw->protocol('WM_DELETE_WINDOW')->Call;
});
PERL
    my ( $code, $home, $log ) = run_app( sub { }, $close );
    like $log, qr/Closing during the offer/, 'the offer was open';
    is $code,                   0, 'the program closes';
    is scalar( curl_calls() ),  1, 'nothing is downloaded';
    is scalar( setup_calls() ), 0, 'or installed';
};

subtest 'REQ-106: closing the program during a download ends curl' => sub {
    my $name = new_github();
    hold( $name, 'hang' );
    my $half = "update/$name";
    my ( $code, $home, $log ) =
      run_app( sub { }, update_and_close($half) );
    is $code,                  0, 'the program closes';
    is scalar( curl_calls() ), 3, 'during the download of the setup';
    ok gone( curl_pids() ), 'and curl is ended';
    is scalar( setup_calls() ), 0, 'nothing is installed';
};

subtest 'REQ-086, REQ-093, REQ-110: an update, in the real program' => sub {
    my $name = new_github();
    my ( $code, $home, $log ) =
      run_app( sub { }, update_and_close('setup.pids') );
    is $code, 0, 'the setup can close the program';
    is_deeply [ setup_calls() ],
      [ [ "$FAKE/update/$name", qw(/SILENT /NOCANCEL /NORESTART) ] ],
      'the verified setup runs';
    like $log, qr/Holding the input: Updating/,
      'and nothing in the window can be changed meanwhile';
    my ($pid) = setup_pids();
    ok $pid && alive($pid), 'the setup goes on after the program';
    end_setup(0);
    ok $pid && gone($pid), 'until it is done';
};

subtest 'REQ-106, REQ-110: an update while the window is minimized' => sub {
    my $name = new_github();
    hold( $name, 'wait' );
    my ( $code, $home, $log ) =
      run_app( sub { }, minimize_and_close($name) );
    like $log, qr/Minimized during the download/, 'it was minimized';
    like $log, qr/Back in view: yes/,             'the window comes back';
    is $code,                   0, 'and the setup can close the program';
    is scalar( setup_calls() ), 1, 'the setup runs';
    my ($pid) = setup_pids();
    end_setup(0);
    ok $pid && gone($pid), 'until it is done';
};

done_testing;
