# instances.t: computers sharing one database, and the single-instance check.
use strict;
use warnings;

use FindBin;             # finds the repo's folders
use lib "$FindBin::Bin/lib";
use TestApp;             # the app in a temporary folder
use Fcntl qw(:flock);    # holds the program's lock
use Test::More;          # test functions

my @start = ( row( 0 => 'Adams', 1 => 'Ann', 2 => 'Rex' ) );
my @other = ( @start, row( 0 => 'Baker', 1 => 'Bob', 2 => 'Zed' ) );
load_app(@start);
my $mine   = functions::INSTANCE_FILE;
my $theirs = "$ROOT/gdrive/running_other.instance";
my $third  = "$ROOT/gdrive/running_third.instance";

# Each check schedules the next one; count those instead of waiting for them.
my $scheduled = 0;
{
    no warnings 'redefine';
    my $after = Tk::Widget->can('after');
    *Tk::Widget::after = sub {
        my ( $widget, $time, @rest ) = @_;
        return $after->( $widget, $time, @rest )
          if $time ne functions::REPEAT_MILLISECONDS;
        $scheduled++;
        return;
    };
}

##
# repeats
#
# Args:
#   $code (code ref): a monitoring function
#
# Returns:
#   (bool) true if it scheduled itself to run again
##
sub repeats {
    my ($code) = @_;
    $scheduled = 0;
    $code->();
    return $scheduled == 1;
}

subtest 'REQ-056: a marker file that cannot be made' => sub {
    answer('Retry');
    no_file( $mine, \&functions::monitor_instance );
    is last_title(), 'Program Instance Monitoring Error!', 'the user is told';
    clear_shown();
};

################################################################################
#                               Shared database                                #
################################################################################

subtest 'REQ-039: changes from another computer are loaded' => sub {
    ok repeats( \&functions::monitor_database ),
      'the file is checked regularly';
    is scalar( shown() ), 0, 'without a message when nothing changed';
    write_db(@other);
    ok repeats( \&functions::monitor_database ),
      'checking goes on after a change';
    is last_title(), 'Database Changes Detected!', 'the user is told';
    is scalar( rows($gui::database_entries_listbox) ), 2,
      'and sees the new data';
    clear_shown();
};

subtest 'REQ-064: changes wait until an open message is closed' => sub {
    my $before = rows($gui::database_entries_listbox);
    write_db( $other[0] );
    {
        no warnings 'once';
        local *Tk::MainWindow::grabCurrent = sub { return $gui::mw };
        functions::monitor_database();
    }
    is scalar( rows($gui::database_entries_listbox) ), $before,
      'nothing is loaded behind it';
    functions::monitor_database();
    is scalar( rows($gui::database_entries_listbox) ), 1, 'then it is';
    write_db(@other);
    functions::monitor_database();
    clear_shown();
};

subtest 'REQ-040: the admin decides' => sub {
    functions::admin_setup();
    for my $reply ( undef, 'No' ) {
        clear_shown();
        write_db( $reply ? @start : () );
        answer($reply);
        functions::monitor_database();
        is last_title(), 'Database Changes Detected!', 'they are asked';
        is scalar( rows($gui::database_entries_listbox) ), 2,
          'and their own data can stay';
    }
    write_db( @other, @other );
    answer('Yes');
    functions::monitor_database();
    is scalar( rows($gui::database_entries_listbox) ), 4,
      'or the change is loaded';
    functions::admin_logout();
    clear_shown();
};

subtest 'REQ-059: losing the database file offers a retry' => sub {
    no warnings 'redefine';
    local *File::Modified::changed = sub { die "gone\n" };
    for my $reply ( undef, 'Retry' ) {
        answer($reply);
        ok repeats( \&functions::monitor_database ), 'checking goes on';
    }
    is last_title(), 'Database Monitoring Error!', 'the user is told';
    answer('Quit');
    ok exits( \&functions::monitor_database ), 'or the app closes';
    clear_shown();
};

################################################################################
#                           Answering save requests                            #
################################################################################

subtest 'REQ-042: a request saves the database' => sub {
    ok repeats( \&functions::monitor_instance ),
      'requests are checked regularly';
    ok -e $mine, 'through a marker file';
    functions::clear_all_fields();
    unlink "$ROOT/gdrive/database.csv";
    write_db();
    functions::monitor_database();
    spew( $mine, 'SAVE_REQUEST' );
    ok repeats( \&functions::monitor_instance ), 'checking goes on';
    is slurp($mine),                    'SAVED',  'the request is answered';
    is $gui::admin_notification->state, 'normal', 'and the user is told';
    find_button( $gui::admin_notification, 'Ok' )->invoke;
    is $gui::admin_notification->state, 'withdrawn',
      'until they close the note';
};

subtest 'REQ-042: a request never saves over newer records' => sub {
    write_db(@other);
    spew( $mine, 'SAVE_REQUEST' );
    ok repeats( \&functions::monitor_instance ), 'checking goes on';
    is scalar( read_db() ), 2,              'the newer records stay';
    is slurp($mine),        'SAVE_REQUEST', 'and the request waits';
    functions::monitor_database();
    functions::monitor_instance();
    is scalar( read_db() ), 2,       'until they are loaded';
    is slurp($mine),        'SAVED', 'then it is answered';

    fill( 'last name' => 'New' );
    spew( $mine, 'SAVE_REQUEST' );
    functions::monitor_instance();
    answer('Yes');
    functions::clear_all_fields();
    write_db(@start);
    functions::monitor_instance();
    is scalar( read_db() ), 1,         'the same after unsaved work';
    is slurp($mine),        'UNSAVED', 'where the admin waits longer';
    functions::monitor_database();
    functions::monitor_instance();
    is slurp($mine), 'SAVED', 'and then gets the answer';
};

subtest 'REQ-042: a request only writes records that differ' => sub {
    write_db( reverse @other );
    functions::monitor_database();
    my $before = slurp("$ROOT/gdrive/database.csv");
    $gui::database_entries_listbox->sort( 0, 0 );
    spew( $mine, 'SAVE_REQUEST' );
    functions::monitor_instance();
    is slurp($mine), 'SAVED', 'the request is answered';
    is slurp("$ROOT/gdrive/database.csv"), $before,
      'but another order alone makes nobody reload';

    $gui::database_entries_listbox->delete(0);
    spew( $mine, 'SAVE_REQUEST' );
    functions::monitor_instance();
    is scalar( read_db() ), 1, 'records that are not on disk yet are saved';
    clear_shown();
};

subtest 'REQ-043: unsaved work is asked about first' => sub {
    clear_shown();
    fill( 'last name' => 'New' );
    spew( $mine, 'SAVE_REQUEST' );
    functions::monitor_instance();
    is last_title(), 'Unsaved Entry Detected by Admin!',
      'the user is asked to save';
    is slurp($mine), 'UNSAVED', 'the admin learns why it takes longer';
    functions::monitor_instance();
    is slurp($mine), 'UNSAVED', 'it waits';
    answer('Yes');
    functions::clear_all_fields();
    functions::monitor_instance();
    is slurp($mine), 'SAVED', 'and saves once the work is saved or dropped';
};

subtest 'REQ-064: a request waits until an open message or list is closed' =>
  sub {
    clear_shown();
    fill( 'last name' => 'New' );
    spew( $mine, 'SAVE_REQUEST' );
    $gui::mw->deiconify;
    $gui::mw->update;
    $gui::title_frame->grab;    # inside the window, as an open list has it
    ok repeats( \&functions::monitor_instance ), 'checking goes on';
    is_deeply [ shown() ], [], 'no message comes in between';
    is slurp($mine),          'SAVE_REQUEST',    'and the request stays';
    is $gui::mw->grabCurrent, $gui::title_frame, 'the list keeps the input';
    $gui::title_frame->grabRelease;
    functions::monitor_instance();
    is last_title(), 'Unsaved Entry Detected by Admin!', 'it comes afterwards';
    answer('Yes');
    functions::clear_all_fields();
    functions::monitor_instance();
    is slurp($mine), 'SAVED', 'and is answered';
  };

subtest 'REQ-042: a message nobody answers does not hold up a request' => sub {
    clear_shown();
    spew( $mine, 'SAVE_REQUEST' );
    my $message = $gui::mw->Toplevel;    # such as the offer of an update
    $message->update;
    $message->grab;
    functions::monitor_instance();
    is slurp($mine), 'SAVED', 'without unsaved work, it is answered at once';
    is $gui::mw->grabCurrent, $message, 'and the message keeps the input';
    $message->grabRelease;
    $message->destroy;
};

subtest 'REQ-050: an unknown request is ignored' => sub {
    my @log;
    local $SIG{__WARN__} = sub { push @log, @_ };
    spew( $mine, 'HELLO' );
    ok repeats( \&functions::monitor_instance ), 'checking goes on';
    like "@log", qr/Unrecognized command/, 'and it is logged';
};

subtest 'REQ-059: losing the marker file offers a retry' => sub {
    clear_shown();
    answer('Retry');
    like no_file(
        $mine,
        sub { ok repeats( \&functions::monitor_instance ), 'checking goes on' }
      ),
      qr/^$/, 'after a retry';
    is last_title(), 'Program Instance Monitoring Error!', 'the user is told';
    for my $reply ( undef, 'Quit' ) {
        answer($reply);
        no warnings 'redefine';
        local *File::Modified::changed = sub { die "gone\n" };
        ok exits( \&functions::monitor_instance ), 'or the app closes';
    }

    # Another message is open, and quitting would hang the program.
    {
        no warnings 'redefine';
        local *File::Modified::changed = sub { die "gone\n" };
        clear_shown();
        $gui::title_frame->grab;
        ok repeats( \&functions::monitor_instance ), 'it looks again later';
        is_deeply [ shown() ], [], 'REQ-111: not while a message is open';
        $gui::title_frame->grabRelease;
    }

    # The marker can vanish between the check and the read.
    no warnings 'redefine';
    {
        local *File::Modified::changed = sub { unlink $mine; return 1 };
        answer('Retry');
        ok repeats( \&functions::monitor_instance ),
          'a marker that vanishes is an error too';
    }
    for my $case ( [ 'SAVE_REQUEST', 1 ], [ 'SAVE_REQUEST', 0 ],
        [ 'UNSAVED', 0 ] )
    {
        my ( $request, $unsaved ) = @{$case};
        spew( $mine, $request );
        local *functions::unsaved_entries =
          sub { unlink $mine; mkdir $mine; return $unsaved };
        local *functions::save_changed_database = sub { };
        clear_shown();
        answer('Retry');
        functions::monitor_instance();
        is last_title(), 'Program Instance Monitoring Error!',
          "$request: an unwritable answer is an error";
        rmdir $mine;
    }
    spew( $mine, '' );
    clear_shown();
};

################################################################################
#                            Asking for a save                                 #
################################################################################

subtest 'REQ-041: the admin asks another computer to save' => sub {
    for my $reply ( undef, 'Cancel' ) {
        answer($reply);
        functions::admin_request_save();
        is last_title(), 'No Other Instances Running!',
          'with nobody else there is nothing to ask';
    }
    answer( 'Check Again', 'Cancel' );
    clear_shown();
    answer( 'Check Again', 'Cancel' );
    functions::admin_request_save();
    is scalar( shown() ), 2, 'checking again is possible';

    spew( $theirs, '' );
    ok repeats( \&functions::admin_request_save ), 'then the answer is awaited';
    is slurp($theirs), 'SAVE_REQUEST', 'the other computer gets the request';
    my $label = $gui::admin_requests_notification_label;
    for my $case ( [ 'UNSAVED', qr/unsaved work/ ],
        [ 'HELLO', qr/invalid response:\nHELLO/ ] )
    {
        my ( $response, $text ) = @{$case};
        local $SIG{__WARN__} = sub { };
        spew( $theirs, $response );
        ok repeats( \&functions::monitor_requestees ),
          "$response: waiting goes on";
        like $label->cget('-text'), $text, 'and the admin is told';
    }
    spew( $theirs, 'SAVED' );
    clear_shown();
    ok !repeats( \&functions::monitor_requestees ), 'a save ends the wait';
    is last_title(), 'Save Request Successful!', 'the admin is told';

    functions::admin_request_save();
    find_button( $gui::admin_requests_notification, 'Cancel' )->invoke;
    ok !repeats( \&functions::monitor_requestees ),
      'the admin can also stop waiting';
};

subtest 'REQ-041: the admin asks all other computers' => sub {
    spew( $third, '' );
    clear_shown();
    ok repeats( \&functions::admin_request_save ), 'the answers are awaited';
    is slurp($_), 'SAVE_REQUEST', 'each computer gets the request'
      for $theirs, $third;
    spew( $third, 'SAVED' );
    ok repeats( \&functions::monitor_requestees ),
      'one answer does not end the wait';
    is scalar( shown() ), 0, 'or tell the admin that it is done';
    spew( $theirs, 'UNSAVED' );
    ok repeats( \&functions::monitor_requestees ), 'unsaved work neither';
    spew( $theirs, 'SAVED' );
    ok !repeats( \&functions::monitor_requestees ), 'the last answer does';
    is last_title(), 'Save Request Successful!', 'and the admin is told';

    functions::admin_request_save();
    find_button( $gui::admin_requests_notification, 'Cancel' )->invoke;
    functions::monitor_requestees();
    unlink $third;
    functions::admin_request_save();
    spew( $theirs, 'SAVED' );
    ok !repeats( \&functions::monitor_requestees ),
      'a computer from a cancelled request is not waited for';
};

subtest 'REQ-056: failures reach the user' => sub {
    functions::admin_request_save();
    {
        no warnings 'redefine';
        local *File::Modified::changed = sub { unlink $theirs; return 1 };
        like caught( \&functions::monitor_requestees ),
          qr/Unable to open for reading/, 'an answer that vanishes';
    }
    like no_file( $theirs, \&functions::admin_request_save ),
      qr/Unable to write to requestee/, 'a request that cannot be sent';
    rename "$ROOT/gdrive", "$ROOT/kept" or die $!;
    like caught( \&functions::admin_request_save ), qr/Unable to open/,
      'a missing data folder';
    rename "$ROOT/kept", "$ROOT/gdrive" or die $!;
};

################################################################################
#                               Single instance                                #
################################################################################

subtest 'REQ-044: one instance per computer' => sub {
    clear_shown();
    ok !functions::check_already_running(), 'the first start is fine';
    ok -e $mine, 'even with a marker file from before';
    open my $other, '>>', "$ROOT/running.lock" or die $!;
    ok !flock( $other, LOCK_EX | LOCK_NB ), 'and it is known to be running';
    close $other or die $!;
    my @log;
    local $SIG{__WARN__} = sub { push @log, @_ };
    no_file( "$ROOT/running.lock", \&functions::check_already_running );
    ok( ( grep { /check_already_running:/ } @log ), 'a failure is logged' );

    open $other, '>>', "$ROOT/running.lock" or die $!;
    ok flock( $other, LOCK_EX | LOCK_NB ), 'another one is running';
    my $refused;
    @log = ();
    no_file( $mine, sub { $refused = functions::check_already_running() } );
    ok $refused, 'the start is refused even if it cannot be reached';
    is last_title(), 'Already Running!', 'the user is told';
    ok( ( grep { /Unable to write to instance file/ } @log ), 'and why' );
    close $other or die $!;
};

subtest 'REQ-044: a second start shows the running window' => sub {
    $gui::mw->withdraw;
    spew( $mine, 'SHOW' );
    functions::monitor_instance();
    is $gui::mw->state, 'normal', 'even when it was hidden';
    $gui::mw->withdraw;
    functions::monitor_instance();
    is $gui::mw->state, 'withdrawn', 'once';
};

##
# find_button
#
# Args:
#   $parent (widget): where to look
#   $text (string): the button's text
#
# Returns:
#   (widget) the button
##
sub find_button {
    my ( $parent, $text ) = @_;
    my ($button) = grep { ref $_ eq 'Tk::Button' && $_->cget('-text') eq $text }
      $parent->children;
    return $button;
}

done_testing;
