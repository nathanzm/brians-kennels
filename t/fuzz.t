# fuzz.t: random user actions on made-up entries. After every action, the
# records on disk must be the same as before, except for what the action was
# meant to change. Clicks also arrive in the middle of actions. Updates are
# offered among them, with stand-ins for curl and the setup, and the Help
# windows are opened.
#
# FUZZ_SESSIONS sets how many sessions run. A failure shows its seed; run it
# again with FUZZ_SEED.
use strict;
use warnings;

use FindBin;    # finds the repo's folders
use lib "$FindBin::Bin/lib", "$FindBin::Bin/../src";

# Loaded before TestApp, which replaces "system": the signatures are checked.
use crypto ();

BEGIN { $ENV{SystemRoot} = 'C:/Windows' }    # for the support file's commands

# The repository. TestApp points FindBin at its copy of the app.
my $REPO;
BEGIN { $REPO = "$FindBin::Bin/.." }

use TestApp;                                 # the app in a temporary folder
use FakeGitHub;                              # curl, the setup and releases
use File::Copy qw(copy);                     # copies the support certificate
use Test::More;                              # test functions
use Time::HiRes 'sleep';                     # short waits

my $SESSIONS = $ENV{FUZZ_SESSIONS} // 20;
my $STEPS    = 100;

# The zip code is each entry's ID. No action edits it.
my $ID    = 6;
my $STAYS = 14;

load_app();
require updates;
github();
use_fakes();
delete $ENV{PERL5OPT};    # the stand-ins need none of the test's modules

# As after the start: an update waits while the window can't be seen.
$gui::mw->deiconify;
$gui::mw->update;

# A support file can be made, and goes to a folder of the test.
require support;
$support::folder = "$FAKE/desktop";
mkdir $support::folder or die "$support::folder: $!";
mkdir "$ROOT/log"      or die "$ROOT/log: $!";
copy( "$REPO/src/support_key.pem", "$FAKE/support_key.pem" )
  or die "support_key.pem: $!";

# Showing that file and opening the email start nothing.
{
    no warnings 'redefine';
    my $run = \&updates::run;
    *updates::run = sub {
        my ( $show, $done, @command ) = @_;
        goto &{$run}          if $command[0] !~ /(?:explorer|rundll32)[.]exe\z/;
        $done->( int rand 2 ) if $done;
        return 1;
    };
}
my %offers;    # title of an update's message => how often shown
my %closed;    # what a message's Exit method was called with
{
    no warnings qw(once redefine);
    require Tk::DialogBox;
    my $exit = Tk::DialogBox->can('Exit');
    *Tk::DialogBox::Exit = sub {
        $closed{ $_[0] } = $_[1];
        goto &{$exit};
    };
}
my ( $db, $search, $admin ) = (
    $gui::database_entries_listbox,
    $gui::search_entries_listbox, $gui::admin_entries_listbox
);
my $form = \%gui::current_entries;

my $next_id = 1000;
my @trace;       # what happened in this session
my %before;      # ID => row, as last seen on disk
my %meant;       # IDs that the current action may change
my %deleted;     # IDs that it may delete
my %promised;    # ID => names that the user was told are saved

################################################################################
#                                   Helpers                                    #
################################################################################

##
# pick
#
# Returns:
#   (scalar) one of the arguments, at random
##
sub pick { return $_[ rand @_ ] }

##
# new_id
#
# Returns:
#   (int) an unused ID, whose entry the current action may change
##
sub new_id { $meant{ ++$next_id } = 1; return $next_id }

##
# shown_list
#
# Returns:
#   (widget) the list that the user sees
##
sub shown_list {
    return $admin if $gui::listbox_tabs->raised eq 'page2';
    return $search->manager ? $search : $db;
}

##
# selected_ids
#
# Returns:
#   (list) IDs of the rows selected in that list, and of the form's entry
##
sub selected_ids {
    my $list = shown_list();
    my $rows = $list->curselection // [];
    return $form->{zip}, map { ( $list->getRow($_) )[$ID] } @{ $rows || [] };
}

##
# is_admin
#
# Returns:
#   (bool) true in admin mode
##
sub is_admin {
    return $gui::menu_admin_logout->cget('-state') eq 'normal';
}

##
# is_locked
#
# Returns:
#   (bool) true if the form's fields can't be changed
##
sub is_locked { return $gui::city_entry->cget('-state') eq 'disabled' }

##
# reply
#
# Presses a random button of any message, and closes some without one.
#
# Args:
#   $dialog (widget): the message
#
# Returns:
#   (string) the button's text, or undef
##
sub reply {
    my ($dialog) = @_;
    answer( \&reply );
    my $title  = $dialog->cget('-title');
    my $button = pick(
        map    { $_->cget('-text') }
          grep { ref $_ eq 'Tk::Button' }
          $dialog->Subwidget('bottom')->children
    );
    $button = undef if rand() < 0.05;
    push @trace, "  ERROR message shown: $title" if $title =~ /^Error/;
    $offers{$title}++ if $title =~ /^Updat/;

    # A progress message stays open until the download or the setup ends,
    # unless it's cancelled.
    if ( $title eq 'Updating' && !( $button && rand() < 0.4 ) ) {
        delete $closed{$dialog};
        for ( 1 .. 500 ) {
            last if exists $closed{$dialog};
            $gui::mw->update;
            sleep 0.02;
        }
        $button = $closed{$dialog};
    }
    if ( $title =~ /^Entry (?:Added|Modified)!/ ) {
        $promised{ $form->{zip} } = join '|',
          @{$form}{ 'last name', 'first name', 'pet name', 'city' };
    }
    if ( ( $button // '' ) eq 'Add New' ) { $form->{zip} = new_id() }

    # Not loading the other computer's changes loses them, as documented.
    if ( $title =~ /^Database Changes/ && is_admin() ) { $button = 'Yes' }
    push @trace, "  [$title: " . ( $button // 'closed' ) . ']';
    return $button;
}

################################################################################
#                                   Actions                                    #
################################################################################

##
# add_elsewhere
#
# Adds an entry on another computer.
#
# Returns:
#   (int) its ID
##
sub add_elsewhere {
    my $id = new_id();
    write_db( read_db(),
        row( 0 => 'Other', 1 => "F$id", 2 => "P$id", $ID => $id ) );
    return $id;
}

##
# look_for_update
#
# Serves something at random as the latest release and checks for it. The user
# goes on meanwhile, so the offer comes whenever the program finds a moment.
##
sub look_for_update {
    unserve();
    end_setup( pick( 0, 1, 2 ) );
    my $kind = pick(qw(good good good tampered incomplete older junk none));
    push @trace, "  update: $kind";
    publish('1.3')                 if $kind eq 'good';
    publish( '1.3', tamper => 1 )  if $kind eq 'tampered';
    publish( '1.3', assets => [] ) if $kind eq 'incomplete';
    publish('1.1')                 if $kind eq 'older';
    serve( 'latest', pick( '', '<html>', '{"tag_name":"v9"}', '[1]' ) )
      if $kind eq 'junk';
    unserve('Brians-Kennels-Setup-1.3.exe') if rand() < 0.1;
    updates::check();
    act('meanwhile: ') if rand() < 0.5;

    for ( 1 .. 50 ) {    # long enough for curl to end and be noticed
        sleep 0.02;
        $gui::mw->update;
    }
    return;
}

##
# help_window
#
# Opens one of the Help windows, whose buttons are pressed at random. Sometimes
# the support file can't be made.
##
sub help_window {
    local $crypto::keys = rand() < 0.2 ? "$FAKE/none" : $crypto::keys;
    pick( \&support::show_about, \&support::show_contact )->();
    return;
}

# Name => how often it's picked, and what it does.
my %actions = (
    select => [
        10,
        sub {
            my $list = shown_list();
            my $rows = $list->index('end') or return;
            select_row( $list, int rand $rows );
        }
    ],
    'select several' => [
        2,
        sub {
            my $list = shown_list();
            my $rows = $list->index('end') or return;
            select_row( $list, map { int rand $rows } 1 .. 3 );
        }
    ],
    sort => [ 4, sub { shown_list()->sort( undef, pick( 0 .. 2 ) ) } ],
    edit =>
      [ 8, sub { is_locked() or $form->{city} = 'City ' . int rand 1000 } ],
    rename => [
        7,
        sub {
            return if is_locked() || $form->{zip} eq '';
            $meant{ $form->{zip} } = 1;
            my $field = pick( 'last name', 'first name', 'pet name' );
            $form->{$field} = pick(qw(Adams Baker Zed)) . int rand 50;
            functions::save_entry();
        }
    ],
    save => [ 8, sub { $meant{ $form->{zip} } = 1; functions::save_entry() } ],
    'add entry' => [
        4,
        sub {
            functions::clear_all_fields() or return;
            my $id = new_id();
            fill(
                'last name'  => pick(qw(Adams Baker Clark)),
                'first name' => "F$id",
                'pet name'   => "P$id",
                zip          => $id
            );
            functions::save_entry();
        }
    ],
    'add pet' => [
        3,
        sub {
            functions::clear_pet_data();
            return if $form->{'pet name'} ne '';    # cancelled
            my $id = new_id();
            fill( 'pet name' => "P$id", zip => $id );
            functions::save_entry() if rand() < 0.7;
        }
    ],
    clear    => [ 2, \&functions::clear_all_fields ],
    next     => [ 2, \&functions::next_entry ],
    previous => [ 2, \&functions::previous_entry ],
    print    => [
        7,
        sub {
            my ( $shown, @ids ) = selected_ids();
            @meant{ selected_ids() } = ();
            @SYSTEM = ();
            functions::print_entry();
            @SYSTEM or return;
            my %stays = map { $_->[$ID] => $_->[$STAYS] } read_db();
            for my $id (@ids) {
                my $in  = () = $stays{$id} =~ /In:/g;
                my $out = () = $stays{$id} =~ /Out:/g;
                die "$id is not boarded: $stays{$id}\n"
                  if $in <= $out && $stays{$id} !~ m{In: [\d/]+$};
            }
            die "the form switched to a pet that isn't on the slip\n"
              if !grep { $_ eq $form->{zip} } '', $shown, @ids;
        }
    ],
    search => [
        4,
        sub {
            return if shown_list() == $admin;
            $gui::search_selection  = pick(qw(all last_name phone in_date));
            $gui::search_entry_text = pick( 'a', '6', '1', 'zzz' );
            functions::search_entries();
        }
    ],
    'clear search' => [ 2, \&functions::clear_search ],
    login          => [ 3, sub { is_admin() or functions::admin_setup() } ],
    logout         => [ 1, sub { is_admin() and functions::admin_logout() } ],
    'switch tab'   => [
        5,
        sub {
            is_admin() or return;
            $gui::listbox_tabs->raise(
                shown_list() == $admin ? 'page1' : 'page2' );
        }
    ],
    'check out' => [
        6,
        sub {
            return if shown_list() != $admin;
            @meant{ selected_ids() } = ();
            $gui::admin_out_date = pick( '12/31/2098', '12/31/2098', '' );
            functions::admin_set_out();
        }
    ],
    delete => [
        2,
        sub {
            is_admin() or return;
            @deleted{ selected_ids() } = ();
            functions::admin_delete_entries();
        }
    ],
    'save all'       => [ 1, \&functions::save_database ],
    'other computer' => [ 2, \&add_elsewhere ],
    'update'         => [ 2, \&look_for_update ],
    'help'           => [ 3, \&help_window ],
    'save request'   => [
        2,
        sub {
            my $new = rand() < 0.5 && add_elsewhere();
            spew( functions::INSTANCE_FILE, 'SAVE_REQUEST' );
            functions::monitor_instance();
            die "the request overwrote $new\n"
              if $new && !grep { $_->[$ID] == $new } read_db();
        }
    ],
);
my @bag = map { ($_) x $actions{$_}[0] } sort keys %actions;

##
# act
#
# Does one random action.
#
# Args:
#   $when (string): for the trace
##
sub act {
    my ($when) = @_;
    my $name = pick(@bag);
    push @trace, "$when$name (form: $form->{zip})";
    my $error = caught( $actions{$name}[1] );
    if ($error) { push @trace, "  ERROR $error" }
    return;
}

################################################################################
#                                   Checking                                   #
################################################################################

##
# problems
#
# Compares the records on disk with those before the action.
#
# Returns:
#   (list) descriptions of what's wrong
##
sub problems {
    my ( %seen, %names, @bad );
    @bad = grep { /ERROR/ } @trace;
    for my $row ( read_db() ) {
        my $id   = $row->[$ID];
        my $text = join '|', @{$row};
        my $old  = $before{$id};
        push @bad, "wrong number of columns: $text" if @{$row} != 18;
        push @bad, "a name is missing: $text"
          if grep { $_ eq '' } @{$row}[ 0 .. 2 ];
        push @bad, "stored twice: $text"
          if $seen{$id}++ || $names{ lc join '|', @{$row}[ 0 .. 2 ] }++;
        push @bad, "changed by mistake: $old->{text} => $text"
          if $old && $old->{text} ne $text && !exists $meant{$id};
        push @bad, "stays lost: $old->{text} => $text"
          if $old && index( $row->[$STAYS], $old->{stays} ) != 0;
        push @bad, "stays of another entry: $text"
          if !$old && $id > 1000 && $row->[$STAYS] !~ m{^(?:; In: [\d/]+)?$};
        push @bad, "not what was saved: $text"
          if exists $promised{$id}
          && $promised{$id} ne join '|', @{$row}[ 0 .. 2, 4 ];
        $before{$id} = { text => $text, stays => $row->[$STAYS] };
    }
    for my $id ( grep { !$seen{$_} } keys %{ { %before, %promised } } ) {
        push @bad, "lost: $id" if !exists $deleted{$id};
        delete $before{$id};
    }
    return @bad;
}

##
# session
#
# Runs one session from a fresh set of entries.
#
# Args:
#   $seed (int): the same one repeats the session
#
# Returns:
#   (list) what went wrong, with the last actions; empty if nothing did
##
sub session {
    my ($seed) = @_;
    srand $seed;
    clear_shown();
    answer('Yes');
    functions::admin_logout() if is_admin();
    write_db(
        map {
            row(
                0      => pick(qw(Adams Baker Clark)),
                1      => "F$_",
                2      => "P$_",
                4      => 'Quincy',
                $ID    => $_,
                7      => "617-$_",
                8      => "617-9$_",
                $STAYS => pick( '', "In: 1/$_/2024", "Out: 1/$_/2024" ),
                15     => 'rabies-1/2/2030'
            )
        } 11 .. 16
    );
    functions::reload_database();
    clear_shown();
    answer( \&reply );
    ( $next_id, @trace, %before, %promised ) = (1000);
    problems();

    for my $step ( 1 .. $STEPS ) {
        ( %meant, %deleted, %promised ) = ();

        # A click that's waiting is handled as soon as the program lets it:
        # after the action, or in the middle of it.
        my $done = 0;
        my $click;
        if ( rand() < 0.3 ) {
            $click = $gui::mw->after( 0,
                sub { act( $done ? 'then ' : 'during that: ' ) } );
        }
        act('');
        $done = 1;
        $gui::mw->update;
        functions::monitor_database();
        functions::monitor_instance();
        my @bad = problems() or next;
        return "seed $seed, step $step:", @bad, 'after:',
          @trace[ ( @trace > 20 ? -20 : -@trace ) .. -1 ];
    }
    return;
}

################################################################################
#                                     Runs                                     #
################################################################################

subtest 'REQ-001, REQ-021, REQ-064: random actions never damage the records' =>
  sub {
    no warnings 'redefine';

    # The monitors are called after every action instead of every two seconds.
    my $after = Tk::Widget->can('after');
    local *Tk::Widget::after = sub {
        return
          if $_[1] eq functions::REPEAT_MILLISECONDS
          && caller() eq 'functions';
        goto &{$after};
    };
    $gui::mw->deiconify;
    $gui::mw->update;
    my $first = $ENV{FUZZ_SEED} // int rand 1_000_000;
    for my $seed ( $first .. $first + $SESSIONS - 1 ) {
        my @failure = session($seed);
        ok !@failure, "seed $seed" or diag join "\n", @failure;
        last if @failure;
    }
    updates::stop();
    end_setup(0);
  };

subtest 'REQ-081: updates were offered along the way' => sub {
    plan skip_all => 'too few sessions' if $SESSIONS < 20;
    ok $offers{'Update Available'}, 'so the sessions covered them';
};

done_testing;
