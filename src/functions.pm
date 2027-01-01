#!/usr/bin/perl -w

package functions;

use strict;
use warnings;

use gui;        # the window whose widgets are used here
use support;    # opens the slip

use Crypt::PBKDF2;                # hashes the admin password
use Cwd 'abs_path';               # gives the browser a plain path
use Data::Compare;                # finds unsaved changes in the form
use experimental 'switch';        # given/when
use Fcntl ':flock';               # lock for one running program per computer
use File::Basename;               # the database file's name, for its backups
use File::Copy qw(copy move);     # backups, and replacing the database
use File::Modified;               # notices changes to the shared files
use File::Path 'make_path';       # creates the backup and log folders
use FindBin;                      # finds the program's own folder
use List::MoreUtils qw(uniq);     # drops duplicates from lists
use List::Util      qw(first);    # finds the first match in a list
use POSIX 'strftime';             # formats dates and times
use Sys::Hostname;                # this computer's name, for its instance file
use Text::CSV;                    # reads and writes the database
use Time::Piece;                  # compares dates
use Tk::Dialog;                   # message boxes

# Try statements are a slight performance cost
# and also result in having to change the way
# functions that return something are structured.
# A specific known caveat is that if the user can
# spam selection in the MListBoxes, the validation
# of unsaved data can't be done fast enough before
# the next selection is made. This is why the MListBoxes
# are set to 'single' mode, but this can still happen
# with the next/previous buttons. I'm unsure if it's
# really because of Try though.
use Try::Tiny;    # exception handling

# # # # # # # # #
#   Constants   #
# # # # # # # # #

# Used to lookup/store data in entries hash as well
# as validate header data from database CSV. This
# represents the data we expect.
use constant DATABASE_HEADER => [
    'Last Name', 'First Name', 'Pet Name', 'Address',
    'City',      'State',      'Zip',      'Phone #1',
    'Phone #2',  'Phone #3',   'DOB',      'Breed',
    'Vet',       'Notes',      'In/Out',   'Shots',
    'Sex',       'Color'
];

# gdrive directory is used for backup by Google Drive so that
# way a saved database or other files can be transferred between
# different instances of the program. Can be used for communication.
use constant GDRIVE_DIR => "$FindBin::Bin/../gdrive";

# full path to database CVS file
use constant DATABASE_FILE => GDRIVE_DIR . '/database.csv';

# full path to the new database while it's being written; outside the
# gdrive directory so that an unfinished one is never synced
use constant NEW_DATABASE_FILE => "$FindBin::Bin/../database.new";

use constant INSTANCE_FILE => GDRIVE_DIR . '/running_' . hostname . '.instance';

# Locked while the program runs. The system unlocks it when the program
# ends, even after a crash. Outside the gdrive directory, so it isn't synced.
use constant LOCK_FILE => "$FindBin::Bin/../running.lock";

# full path to html file for print template
use constant PRINT_TEMPLATE => GDRIVE_DIR . '/template.htm';

# full path to temp entry printout htm
use constant TEMP_PRINTOUT => "$FindBin::Bin/../temp.htm";

# full path to BACKUP dir for archived databases
use constant BACKUP_DIR => "$FindBin::Bin/../backup";

# full path to log directory
use constant LOG_DIR => "$FindBin::Bin/../log";

# full path to config file
use constant CONFIG_FILE => GDRIVE_DIR . '/config';

# maximum number of items in a backup or log directory
use constant MAX_BACKUP => 20;

# milliseconds for repeating monitoring functions
use constant REPEAT_MILLISECONDS => 2000;

# # # # # # # # #
#   Variables   #
# # # # # # # # #

# For monitoring the database file and instance
my $monitored_database;    # set once database is initialized
my $monitored_instance;    # set once monitoring begins
my $lock;                  # handle of the lock file; closing it would unlock it

# monitoring of each instance file whose answer is awaited
my %monitored_requestees;

my $cancel_search = 0;     # cancel search if clear button is pressed

# number of the last search started; it replaces one that's still running
my $latest_search = 0;

our $currently_saving     = 0;    # 1 if in the process of saving
our $cancel_admin_request = 0;    # for cancelling admin save requests

# This variable is used for exceptions in
# buttons/functions that can be used by both a
# normal user and the admin.
# 0 when regular user, 1 for admin
my $admin_mode = 0;

#  encryption settings for password
my $encryption = Crypt::PBKDF2->new(
    hash_class => 'HMACSHA2',
    hash_args  => { sha_size => 512 },
    iterations => 210000,
    salt_len   => 13
);

# Used for checking for unsaved data.
# This array is populated with the contents
# of a row everytime it is selected. The
# index is used to bring the cursor back to
# the original selection.
my %original_selection       = ();
my $original_selection_index = -1;

# The row of the entry that's in the form, as it is in the database. Empty
# for a new entry, also after the pet's fields were cleared to add another pet.
my @form_entry = ();

# # # # # # # # #
#   Functions   #
# # # # # # # # #

# Helper function used for display current time in top left corner
# of GUI.
sub get_time {
    $gui::now_time = strftime( "%I:%M:%S %p", localtime() );
}

# Helper function used for retreiving current date displayed in
# top right corner of GUI.
sub get_date {
    $gui::now_date = localtime->strftime('%m/%d/%Y');
}

# Matches a shot from the shots cell and the text after its name, like
# "rabies-9/2". Used for text that isn't a full date.
my $shot_text_regex = qr/(dhlp|rabi|bord|civ|fvrp)[a-z]*(?![a-z])\W?(.+)/i;

# Helper function used for dates with a two digit year, like the
# ones from the old database. Returns the year with four digits.
sub full_year {
    my $year = $_[0];
    return $year if $year >= 100;

    # shots run out in the near future at most; anything later is last century
    return 2000 + $year > localtime->year + 10 ? 1900 + $year : 2000 + $year;
}

# Helper function used for sorting. Turns a date like 1/2/2020
# or 1/2/20 into a number that's higher for later dates.
sub date_key {
    my ( $m, $d, $y ) = $_[0] =~ /^(\d+)\/(\d+)\/(\d+)/;
    return sprintf "%04d%02d%02d", full_year($y), $m, $d;
}

# Helper function that takes an in/out dates cell and returns its stays from
# old to new, each as a reference to an array with the in and the out date.
# A missing date is an empty string.
sub get_stays {
    my ( @in_dates, @out_dates, $last_word, $open_stay );
    while ( $_[0] =~ /(In|Out):[; ]+(\d+\/\d+\/\d+)/g ) {
        $last_word = $1;
        if   ( $1 eq 'In' ) { push( @in_dates,  $2 ) }
        else                { push( @out_dates, $2 ) }
    }

    # Sort the dates; priority is year, month, day
    @in_dates  = sort { date_key($a) <=> date_key($b) } @in_dates;
    @out_dates = sort { date_key($a) <=> date_key($b) } @out_dates;

    # Some in dates are missing from old entries. A stay that was added after
    # all out dates is open, however many of those there are.
    if (    @in_dates
        and @in_dates <= @out_dates
        and $last_word eq 'In'
        and date_key( $in_dates[-1] ) >= date_key( $out_dates[-1] ) )
    {
        $open_stay = [ pop @in_dates, '' ];
    }

    my $last = $#in_dates < $#out_dates ? $#out_dates : $#in_dates;
    my @stays =
      map { [ $in_dates[$_] // '', $out_dates[$_] // '' ] } 0 .. $last;
    push( @stays, $open_stay ) if $open_stay;
    return @stays;
}

# Helper function used when printing. Takes an in/out dates cell
# and returns 1 if its last stay has no out date yet.
sub is_boarded {
    my @stays = get_stays( $_[0] );
    return ( @stays and $stays[-1][1] eq '' );
}

# Helper function used when printing. Returns a reference to a hash with the
# selected rows of the given MListBox that get a new stay today, or undef if
# the user cancels. The user decides for pets that are still checked in from
# another day, since nobody may have set their out date, and confirms a slip
# for several pets.
sub choose_new_stays {
    my $listbox = $_[0];
    my %new_stays;
    my %asked;    # the admin entries list a pet once for each open stay

    foreach my $row ( @{ $listbox->curselection } ) {
        my @data = $listbox->getRow($row);
        if ( not is_boarded( $data[14] ) ) {
            $new_stays{$row} = 1;
        }
        elsif ( index( $data[14], "In: $gui::now_date" ) == -1
            and not $asked{ join( "\n", @data[ 0 .. 2 ] ) }++ )
        {
            # the last one
            my ($in_date) = $data[14] =~ /.*In:[; ]+(\d+\/\d+\/\d+)/s;
            my $stay_dialog = $gui::mw->Dialog(
                -title => 'Pet Still Checked In',
                -font  => 'entries_font',
                -text  => "$data[2] is still checked in since $in_date. "
                  . "Do you want to print the slip again, or start a new "
                  . "stay today?",
                -buttons        => [ 'New Stay', 'Print Again', 'Cancel' ],
                -bitmap         => 'question',
                -default_button => 'New Stay'
            );
            $stay_dialog->iconimage($gui::icon);
            my $answer = $stay_dialog->Show() // 'Cancel';
            return               if $answer eq 'Cancel';
            $new_stays{$row} = 1 if $answer eq 'New Stay';
        }
    }

    # say what happens to each pet if there are several
    my %plan;
    foreach my $row ( @{ $listbox->curselection } ) {
        my $pet = ( $listbox->getRow($row) )[2];
        $plan{$pet} = 'new stay from today' if $new_stays{$row};
        $plan{$pet} //= 'already checked in';
    }
    if ( keys %plan > 1 ) {
        my $several_dialog = $gui::mw->Dialog(
            -title => 'Print One Slip for Several Pets?',
            -font  => 'entries_font',
            -text  => join( "\n",
                "One slip will be printed for these pets:",
                '',
                map { "$_: $plan{$_}" } sort keys %plan ),
            -buttons        => [ 'Print', 'Cancel' ],
            -bitmap         => 'question',
            -default_button => 'Print'
        );
        $several_dialog->iconimage($gui::icon);
        return if ( $several_dialog->Show() // 'Cancel' ) ne 'Print';
    }
    return \%new_stays;
}

# Helper function used to select an entry again. Returns the number of the
# first row of the given MListBox that refers to the given database row,
# or undef if there's none.
sub find_list_row {
    my ( $listbox, $database_row ) = @_;
    return $database_row if $listbox == $gui::database_entries_listbox;
    return first {
        ( $listbox->getRow($_) )[ scalar @{ +DATABASE_HEADER } ] ==
          $database_row
    } ( 0 .. $listbox->index('end') - 1 );
}

# Helper function used when saving an entry whose owner or pet name was
# changed. Takes the old and the new names. Returns 'Rename', 'Add New' or
# 'Cancel', or an empty string if there's nothing to ask.
sub ask_rename_or_add {
    my @old = @{ $_[0] };
    my @new = @{ $_[1] };
    s/^\s+|\s+$//g for @old;

    return '' if lc join( "\n", @old ) eq lc join( "\n", @new );

    # a name that's already taken is refused later
    foreach my $row ( 0 .. $gui::database_entries_listbox->index('end') - 1 ) {
        my @data = ( $gui::database_entries_listbox->getRow($row) )[ 0 .. 2 ];
        s/^\s+|\s+$//g for @data;
        return '' if lc join( "\n", @data ) eq lc join( "\n", @new );
    }

    my $rename_dialog = $gui::mw->Dialog(
        -title => 'Rename or Add?',
        -font  => 'entries_font',
        -text  =>
          "You changed $old[2] ($old[1] $old[0]) to $new[2] ($new[1] $new[0]). "
          . "Do you want to rename the entry, or add a new one and keep "
          . "the old one?",
        -buttons        => [ 'Rename', 'Add New', 'Cancel' ],
        -bitmap         => 'question',
        -default_button => 'Rename'
    );
    $rename_dialog->iconimage($gui::icon);
    return $rename_dialog->Show() // 'Cancel';
}

# Helper function used before printing. Sorting a list moves the selected
# row, so this looks up where it is now. If several are selected, then it's
# the one in the form, or the first one if that isn't selected any more.
sub find_selected_row {
    foreach my $listbox (@gui::mlistboxes) {
        my $selected = ${$listbox}->curselection;
        if ( $original_selection_index != -1 and defined $selected ) {
            $original_selection_index = first {
                join( "\n",
                    ( ${$listbox}->getRow($_) )[ 0 .. $#{ +DATABASE_HEADER } ] )
                  eq join( "\n", @form_entry )
            } @{$selected};
            $original_selection_index //= @{$selected}[0];
        }
    }
}

# Helper function used before changing the database entry that a search
# or admin entry refers to. Takes a reference to that row and returns the
# number of its database row, which may have moved since it was listed.
sub find_database_row {
    my @entry        = @{ $_[0] };
    my $index_column = scalar @{ +DATABASE_HEADER };
    my $wanted       = join( "\n", @entry[ 0 .. $index_column - 1 ] );

    foreach my $row ( $entry[$index_column],
        0 .. $gui::database_entries_listbox->index('end') - 1 )
    {
        return $row
          if join( "\n", $gui::database_entries_listbox->getRow($row) ) eq
          $wanted;
    }
    die "This entry has changed since it was listed. "
      . "Please search or open the admin entries again.\n";
}

# Helper function used when opening the admin entries. Returns 1 if
# any of them no longer matches the database row it refers to.
sub admin_entries_moved {
    foreach my $row ( 0 .. $gui::admin_entries_listbox->index('end') - 1 ) {
        my @entry = $gui::admin_entries_listbox->getRow($row);
        my @data  = $gui::database_entries_listbox->getRow( $entry[-2] );
        return 1
          if join( "\n", @data ) ne
          join( "\n", @entry[ 0 .. $#{ +DATABASE_HEADER } ] );
    }
    return 0;
}

# Helper function used for adding data to autocomplete for entries.
sub add_autocomplete {
    my $data_row = $_[0];

    try {
        push( @gui::autocomplete_city,  $data_row->[4] );     # city
        push( @gui::autocomplete_breed, $data_row->[11] );    # breed
        push( @gui::autocomplete_vet,   $data_row->[12] );    # vet
        push( @gui::autocomplete_color, $data_row->[17] );    # pet color
    }
    catch { warn "Error occurred in add_autocomplete: $_\n" };
}

# Helper function used for repopulating autocomplete for entries.
sub repopulate {
    my $widget = $_[0];

    try {

        my $autocomplete_data;    # reference to autocomplete data
        if ( $widget == $gui::city_entry ) {
            $autocomplete_data = \@gui::autocomplete_city;
        }
        elsif ( $widget == $gui::breed_entry ) {
            $autocomplete_data = \@gui::autocomplete_breed;
        }
        elsif ( $widget == $gui::vet_entry ) {
            $autocomplete_data = \@gui::autocomplete_vet;
        }
        else                      # color entry widget
        {
            $autocomplete_data = \@gui::autocomplete_color;
        }

        # remove any whitespace only's
        @{$autocomplete_data} = grep /\S/, @{$autocomplete_data};

        # remove duplicate data and re-populate entries
        @{$autocomplete_data} = uniq @{$autocomplete_data};

        # set the new autocomplete data
        $widget->configure( -choices => $autocomplete_data );

    }
    catch { warn "Error occurred in repopulate: $_\n" };
}

# check_already_running
#
# Description:
#	Checks if an instance of the program is already running.
#
# Precondition:
#	The program starts up.
#
# Postcondition:
#	If the lock file isn't locked by another instance, it's locked by this
#	one and the program proceeds as normal. If it is, the other instance is
#	asked to show its window and the program quits based on main's action.
#
# Inputs:
# 	None.
#
# Outputs:
#	Returns 1 if already running; 0 otherwise
#
sub check_already_running {

    my $already_running = 0;    # 1 if found instance

    try {

        open( $lock, '>>', LOCK_FILE )
          or die "Unable to open " . LOCK_FILE . ": $!\n";
        if ( not flock( $lock, LOCK_EX | LOCK_NB ) ) {
            $already_running = 1;
            warn "Program already running based on: " . LOCK_FILE . "\n";

            my $alert_user = $gui::mw->Dialog(
                -font  => 'entries_font',
                -title => 'Already Running!',
                -text  =>
                  "This program is already running! Press Ok to show its "
                  . "window. If it doesn't appear, restart the computer.",
                -buttons        => ['Ok'],
                -default_button => 'Ok',
                -bitmap         => 'warning'
            );

            # set icon
            $alert_user->iconimage($gui::icon);
            $alert_user->Show();

            # ask the running instance to show its window
            open( my $fh, '>', INSTANCE_FILE )
              or die "Unable to write to instance file "
              . INSTANCE_FILE
              . ": $!\n";
            print $fh 'SHOW';
            close $fh;
        }

    }
    catch { warn "Error occurred in check_already_running: $_\n" };

    return $already_running;

}    # end check_already_running

# start_logging
#
# Description:
#	Creates a logfile filled with any STDOUT and STDERR produced
#   by this program. It also additionally creates a running instances
#	file for communicating with other instances of the program.
#
# Precondition:
#	None.
#
# Postcondition:
#	All STDOUT will be redirected to a timestamped logfile.
#	If the log directory doesn't exist, it will be created.
#	If the log directory is filled with previous logs specified
# 	by max constant, then the oldest one will be deleted.
#
# Inputs:
#	None.
#
# Outputs:
#	Timestamped logfile in log directory specified by constant.
#
sub start_logging {
    try {

        # create backup dir if doesn't already exists
        make_path(LOG_DIR);

        # now find how many files are present
        opendir( my $dh, LOG_DIR )
          or die "Unable to open " . LOG_DIR . ": $!\n";

        # read the log directory
        my @log_files = grep !/^\./, readdir($dh);    # exclude '.' and '..'
        closedir($dh);

        # prepend paths
        @log_files = map { LOG_DIR . '/' . $_ } @log_files;

        # now sort by modified date
        @log_files = sort { ( stat $a )[9] <=> ( stat $b )[9] } @log_files;

        # log directory is maxed out, delete the oldest file
        if ( $#log_files >= MAX_BACKUP ) {
            warn "start_logging: deleting $log_files[0]\n";
            unlink $log_files[0]
              or die "Unable to delete oldest file $log_files[0] at "
              . LOG_DIR
              . ": $!\n";
        }

        # create new timestamped log and redirect all output
        my $timestamp = strftime( "%m-%d-%Y_%H-%M-%S_", localtime() );
        my $logfile   = LOG_DIR . '/' . $timestamp . 'log.txt';
        print "start_logging: creating $logfile\n";
        open my $log_fh, '>>', $logfile
          or die "Unable to open $logfile for writing: $!\n"
          . "Please check if this file is being used by another program.\n";

        # a support file needs the latest lines
        $log_fh->autoflush(1);
        *STDOUT = $log_fh;
        *STDERR = $log_fh;
        print "Logging started.\n";

    }
    catch {    # print and re-raise die

        print "Error occurred in start_logging: $_\n";
        die "Error occurred in start_logging: $_\n";

    };
}    # end start_logging

# read_database
#
# Description:
#	This function reads and checks the whole database file. Nothing
#	is changed in the program if that fails.
#
# Caveats:
#	Rows with nothing but commas, or only in/out dates, are left out.
#	A spreadsheet program adds the former when it saves the file.
#
# Precondition:
#	Database CSV file exists at path defined by constant.
#
# Postcondition:
#	The version that was read is the one being monitored for changes.
#
# Inputs:
#	None.
#
# Outputs:
#	List of array references, one for each entry.
#
sub read_database {
    my $line_number = 1;    # used for error reporting
    my @rows;

    try {

        my $csv = Text::CSV->new(
            {
                binary    => 1,
                auto_diag => 2,    # die on any parse errors
                sep_char  => ','
            }
        );

        open( my $fh, '<', DATABASE_FILE )
          or die "Unable to open "
          . DATABASE_FILE
          . ": $!\n"
          . "Please check if this file is being used by another program.\n";

        my $version = File::Modified->new( files => [DATABASE_FILE] );

        # Ensure header is valid;
        # keep case sensitive
        my @csv_header = $csv->header( $fh, { munge_column_names => 'none' } );
        for my $column ( 0 .. $#csv_header ) {
            if ( not defined @{ +DATABASE_HEADER }[$column]
                or $csv_header[$column] ne @{ +DATABASE_HEADER }[$column] )
            {
                die "Invalid header column detected: '$csv_header[$column]' "
                  . "while parsing column $column of "
                  . DATABASE_FILE . "\n";
            }
        }
        die "Invalid header columns: some are missing from "
          . DATABASE_FILE . "\n"
          if @csv_header < @{ +DATABASE_HEADER };

        while ( my $row = $csv->getline($fh) ) {
            $line_number++;
            if ( grep { defined $_ and /\S/ } @{$row}[ 0 .. 13, 15 .. 17 ] ) {
                push( @rows, $row );
            }
            else {
                print "Leaving out empty row $line_number.\n";
            }
        }
        close $fh;

        $monitored_database = $version;

    }
    catch {
        die "Error occurred in read_database while parsing line: "
          . "$line_number\n$_";
    };
    return @rows;
}    # end read_database

# initialize_database
#
# Description:
#	This function populates all the MListBoxes with headers and sets up
#	their initial formatting. The main database MListBox will be populated
#	with all entries from the CSV database file.
#
# Precondition:
#	Database CSV file exists at path defined by constant.
#
# Postcondition:
#	MListBoxes on GUI are populated with data.
#
# Inputs:
#	None.
#
# Outputs:
#	None.
#
sub initialize_database {
    try {

        my @rows = read_database();

        # Populate header for all MListBoxes
        foreach my $column_name ( @{ +DATABASE_HEADER } ) {
            foreach my $listbox (@gui::mlistboxes) {
                ${$listbox}->columnInsert(
                    'end',
                    -text           => $column_name,
                    -sortable       => 1,
                    -comparecommand => sub { uc $_[0] cmp uc $_[1] }
                    ,    # case insenstive sort
                    -resizeable => 1
                );
            }
        }

        # Insert index reference to last column that will be hidden
        # for search and admin listboxes. This column will contain a
        # reference to the row number in the original database entries
        # MListBox so that they can be referenced. Keep in mind these
        # need to be kept up-to-date for search and admin entries whenever
        # deleting entries because indexes change!
        foreach my $listbox (@gui::mlistboxes) {
            if ( $listbox != \$gui::database_entries_listbox ) {
                ${$listbox}->columnInsert(
                    'end',
                    -text       => 'index',
                    -sortable   => 0,
                    -resizeable => 0
                );

                ${$listbox}->columnHide('end');
            }
        }

        # add additional In Date: column to end of admin entries listbox
        $gui::admin_entries_listbox->columnInsert(
            'end',
            -text           => 'In Date',
            -sortable       => 1,
            -comparecommand => sub { date_key( $_[0] ) <=> date_key( $_[1] ) },
            -resizeable     => 1
        );

        # Hide unnecessary columns in admin view to simplify view.
        # Hide everything except last name, first name,
        # pet name, and new column 'In Date' in last column.
        $gui::admin_entries_listbox->columnHide( 3,
            scalar @{ +DATABASE_HEADER } );

        # start populating listbox row by row from csv
        foreach my $row (@rows) {
            $gui::database_entries_listbox->insert( 'end', \@{$row} );

            # add autocomplete data
            add_autocomplete($row);
        }

        # resize columns in in/out table; this for some reason doesn't
        # format correctly if done in GUI package
        $gui::in_out_table->columnPack( "0:90", "1:90" );

        # setup automatic selection clearing of mlistbox selections
        # clear selections in admin tab if any when locator tab is raised
        $gui::listbox_tabs->pageconfigure(
            'page1',
            -raisecmd => sub {
                $gui::admin_entries_listbox->selectionClear( 0, 'end' );
                $original_selection_index = -1;
            }
        );

        # clear selecions and search results in either locator tab listboxes
        # when admin tab is raised
        $gui::listbox_tabs->pageconfigure(
            'page2',
            -raisecmd => sub {
                $original_selection_index = -1;
                $gui::database_entries_listbox->selectionClear( 0, 'end' );

                # clear any search results, and cancel a search that's still
                # running
                clear_search();

                # Sorting or adding to the database list moves its rows, which
                # the admin entries refer to by number.
                populate_admin_listbox() if admin_entries_moved();
            }
        );

        # initialize all to empty to ensure everything is defined
        clear_all_fields();

        # Set status bar to READY; do not call to ->update() here since still
        # initializing
        $gui::status_label_text = 'Status: READY';
        $gui::status_percent    = 100;

    }
    catch {    # print and re-raise die

        print "Error occurred in initialize_database: $_";

        die "Error occurred in initialize_database: $_";

    };
}    # end initialize_database

# reload_database
#
# Description:
#	This function reloads the database on file. NOTE: calling this
#	will override any unsaved changes and there will be no prompt.
#
# Precondition:
#	initialize_database has been called prior to this point.
#
# Postcondition:
#	Main database MListBox is cleared along with any search results.
#	Main database MListBox is repopulated with CSV database and admin
#	entries are reloaded.
#
# Inputs:
#	None.
#
# Outputs:
#	None.
#
sub reload_database {
    try {

        print "Reloading database.\n";

        # read everything first, so that the entries stay if that fails
        my @rows = read_database();

        # Override any unsaved data prompts
        $gui::notes_entry->Contents('');    # notes text box entry
        %original_selection = ();
        for my $values ( values %gui::current_entries ) { $values = '' }

        clear_all_fields();
        clear_search();

        # clear autocomplete data
        @gui::autocomplete_city  = ();
        @gui::autocomplete_breed = ();
        @gui::autocomplete_vet   = ();
        @gui::autocomplete_color = ();

        # Start status bar at 0. For speed purposes, we are not going
        # to update the status bar while re-reading the database because
        # it takes significantly longer.
        $gui::status_percent    = 0;
        $gui::status_label_text = 'Status: RELOADING';
        $gui::status_bar->idletasks();

        # clear main database listbox
        $gui::database_entries_listbox->delete( 0, 'end' );

        foreach my $row (@rows) {
            $gui::database_entries_listbox->insert( 'end', \@{$row} );

            add_autocomplete($row);    # add autocomplete data
        }

        # repopulate admin section if active
        populate_admin_listbox() if $admin_mode;

        # Set status bar to READY
        $gui::status_label_text = 'Status: READY';
        $gui::status_percent    = 100;

        print "Done reloading database.\n";

    }
    catch {    # print and re-raise die

        print "Error occurred in reload_database: $_";

        die "Error occurred in reload_database: $_";

    };
}    # end reload_database

# monitor_database
#
# Description:
#	Monitors the database file for any changes and let's
#	the user know that the changes will be loaded unless
#	they are the admin.
#
# Precondition:
#	The modification date of the database file changes
#	since this instance has been running.
#
# Postcondition:
#	Dialog box indicating that the database file will
#	be reloaded. Then it will be reloaded. These steps
#	only happen if not in admin mode. This function is
#	repeated unless failure occurs in which a dialogue
#	will be displayed on further action. The user can then
#	quit or try to restart monitoring.
#
# Inputs:
#	None.
#
# Outputs:
#	None.
#
sub monitor_database {

    my $status = 1;    # success until exception caught

    try {

        # An open message has the grab. What it's about may still use the
        # current entries, so wait until it's closed.
        if (    not $currently_saving
            and not $gui::mw->grabCurrent
            and $monitored_database->changed )
        {
            print "Database change detected.\n";
            if ($admin_mode) {

                # Ask admin if they want to load the changes
                my $prompt_load = $gui::mw->Dialog(
                    -title => 'Database Changes Detected!',
                    -font  => 'entries_font',
                    -text  => "This will overwrite your changes. "
                      . "Do you want to load the other user's changes?",
                    -buttons        => [ 'Yes', 'No' ],
                    -default_button => 'No',
                    -bitmap         => 'warning'
                );
                $prompt_load->iconimage($gui::icon);
                my $user_reload_response = $prompt_load->Show();

                if ( defined $user_reload_response
                    and $user_reload_response eq 'Yes' )
                {
                    reload_database();    # load other user's changes
                }
            }
            else {
                # Here it was likely the admin that made the changes,
                # so just override them and let the user know.
                my $prompt_load = $gui::mw->Dialog(
                    -title => 'Database Changes Detected!',
                    -font  => 'entries_font',
                    -text  => 'The database was changed by another user. '
                      . 'Their changes will now be loaded.',
                    -buttons        => ['Ok'],
                    -default_button => 'Ok',
                    -bitmap         => 'warning'
                );
                $prompt_load->iconimage($gui::icon);
                $prompt_load->Show();

                reload_database();    # load admin's changes
            }

            $monitored_database->update();   # update monitoring to this version
        }

        # repeat in milliseconds
        $gui::mw->after( REPEAT_MILLISECONDS, \&monitor_database );

    }
    catch {
        my $error = $_;

        print "Error occurred in monitor_database: $error\n";
        my $failed_monitoring_dialog = $gui::mw->Dialog(
            -font    => 'entries_font',
            -title   => 'Database Monitoring Error!',
            -text    => "Cannot monitor database file for changes: $error",
            -buttons => [ 'Retry', 'Quit' ],
            -default_button => 'Retry',
            -bitmap         => 'error'
        );

        # set icon
        $failed_monitoring_dialog->iconimage($gui::icon);
        my $user_action = $failed_monitoring_dialog->Show();

        if ( not defined $user_action or $user_action eq 'Retry' ) {

            # repeat in milliseconds
            $gui::mw->after( REPEAT_MILLISECONDS, \&monitor_database );
        }
        else    # quit
        {
            $status = 0;
        }
    };
    exit if $status == 0;
}    # end monitor_database

# monitor_instance
#
# Description:
#	Creates and monitors the instance file for any save requests
#	by admin.
#
# Precondition:
#	The instance file is created.
#
# Postcondition:
#	Nothings is done if nothing is found in the instance file.
#	If save_reqest is found in the instance file, the current
#	user will be prompted to save any unsaved data (if any)
#	and then the database will be saved to disk for the admin
#	to load. Any errors the application will close. Any errors
#	and the user will be prompted to either retry or quit the app.
#
# Inputs:
# 	None.
#
# Outputs:
#	If there are unsaved changes detected, there will be message
#	written to instance file.
#
sub monitor_instance {

    my $status = 1;    # success until exception caught

    try {

        # If instance file doesn't already exist or instance not defined
        # just in case this one wasn't deleted before because of crash.
        if ( not -e INSTANCE_FILE or not defined $monitored_instance ) {

            # Create empty instance file in the gdrive directory for
            # communcation with other instances.
            print "Creating instance file: " . INSTANCE_FILE . "\n";
            open( my $fh, '>', functions::INSTANCE_FILE )
              or die "Unable to create instance file "
              . INSTANCE_FILE
              . ": $!\n"
              . "Please check if this file is being used by another program.\n";
            close $fh;

            # now set monitoring
            $monitored_instance =
              File::Modified->new( files => [INSTANCE_FILE] );
        }

        if ( $monitored_instance->changed ) {
            print "Instance file change detected. Getting request.\n";
            open( my $fh, '<', INSTANCE_FILE )
              or die "Unable to open for reading "
              . INSTANCE_FILE
              . ": $!\n"
              . "Please check if this file is being used by another program.\n";
            my $admin_command = <$fh>;
            close($fh);

           # An open message or list has the grab. Asking the user to save would
           # take it away from an open list, and clicks would stop working. So
           # that waits until it's closed.
            if (    $admin_command eq 'SAVE_REQUEST'
                and $gui::mw->grabCurrent
                and unsaved_entries() )
            {
                print "SAVE_REQUEST waits for an open message or list.\n";
            }
            elsif ( $admin_command eq 'SAVE_REQUEST' ) {
                print "SAVE_REQUEST found.\n";
                if ( unsaved_entries() == 1 ) {

                    # User has an unsaved entry. Let the admin know by writing
                    # to the instance file.
                    print "Unsaved entry detected! Writing to instance file.\n";
                    open( my $fh, '>', INSTANCE_FILE )
                      or die "Unable to write to instance file "
                      . INSTANCE_FILE
                      . ": $!\n"
                      . "Please check if this file is being used by another "
                      . "program.\n";
                    print $fh 'UNSAVED';
                    close $fh;

                    # Prompt the user to save:
                    my $prompt_save = $gui::mw->Dialog(
                        -font  => 'entries_font',
                        -title => 'Unsaved Entry Detected by Admin!',
                        -text  =>
                          "The admin is requesting that you save your work.",
                        -buttons        => ['Ok'],
                        -default_button => 'Ok',
                        -bitmap         => 'warning'
                    );

                    # set icon
                    $prompt_save->iconimage($gui::icon);
                    $prompt_save->Show();

                    # Don't update the monitoring here; we want to keep checking
                    # while waiting for user to save.
                }

                # No unsaved data; just save. Newer records on disk are loaded
                # first, because saving would replace them.
                elsif ( not $monitored_database->changed ) {

                    # alert the user with notification window
                    $gui::admin_notification->deiconify;
                    $gui::admin_notification->raise;

                    save_changed_database();    # save the database

                    open( my $fh, '>', INSTANCE_FILE )
                      or die "Unable to write to instance file "
                      . INSTANCE_FILE
                      . ": $!\n"
                      . "Please check if this file is being used by another "
                      . "program.\n";
                    print $fh 'SAVED';
                    close $fh;

                    $monitored_instance->update;
                }
            }
            elsif (
                $admin_command eq 'SHOW' )  # the user started the program again
            {
                print "Showing the window.\n";
                $gui::mw->deiconify;
                $gui::mw->raise;
                $gui::mw->focusForce;
                $monitored_instance->update;
            }
            elsif (
                $admin_command eq 'UNSAVED' )  # unsaved entry was found earlier
            {
                print "Waiting for user to save.\n";

                # now keep checking if the unsaved entries were saved
                if ( unsaved_entries() == 0
                    and not $monitored_database->changed )  # no unsaved anymore
                {
                    print "Unsaved data resolve by user per request!\n";

                    # alert the user with notification window
                    $gui::admin_notification->deiconify;
                    $gui::admin_notification->raise;

                    save_changed_database();                # save database

                    open( my $fh, '>', INSTANCE_FILE )
                      or die "Unable to write to instance file "
                      . INSTANCE_FILE
                      . ": $!\n"
                      . "Please check if this file is being used by another "
                      . "program.\n";
                    print $fh 'SAVED';
                    close $fh;

                    $monitored_instance->update;
                }
            }
            else {
                warn "Unrecognized command found in instance file: "
                  . "'$admin_command'\n";

                # don't keep checking invalid command
                $monitored_instance->update;
            }
        }

        # keep recalling;
        # repeat in milliseconds
        $gui::mw->after( REPEAT_MILLISECONDS, \&monitor_instance );
    }
    catch {
        my $error = $_;

        print "Error occurred in monitor_instance: $error\n";

        # Quitting from here while another message is open would leave the
        # program running without a window. Look again once it's closed.
        if ( $gui::mw->grabCurrent ) {
            $gui::mw->after( REPEAT_MILLISECONDS, \&monitor_instance );
            return;
        }
        my $failed_monitoring_dialog = $gui::mw->Dialog(
            -font  => 'entries_font',
            -title => 'Program Instance Monitoring Error!',
            -text  =>
              "Cannot monitor program instance for admin requests: $error",
            -buttons        => [ 'Retry', 'Quit' ],
            -default_button => 'Retry',
            -bitmap         => 'error'
        );

        # set icon
        $failed_monitoring_dialog->iconimage($gui::icon);
        my $user_action = $failed_monitoring_dialog->Show();

        if ( defined $user_action and $user_action eq 'Retry' ) {

            # repeat in milliseconds
            $gui::mw->after( REPEAT_MILLISECONDS, \&monitor_instance );
        }
        else    # quit
        {
            $status = 0;
        }
    };
    exit if $status == 0;
}    # end monitor_instance

# enable_disable_entries
#
# Description:
#	Function that makes all fields disabled or enable - except shots
#	which are always enabled. This is so no information can't be changed
#   once the dog is admitted to the kennel - except shot updates.
#	This doesn't apply to admin.
#
# Precondition:
#	The most recent in date for an entry has no outdate; AKA
#	the dog is still in the kennel, in which case, this function
#	should be passed 0 (false) for disable. Otherwise true (1)
#	for re-enabling.
#
# Postcondition:
#	All entries except shots are disabled- read-only and greyed out
#	or re-enabled if passed 1. Unless in admin mode.
#
# Inputs:
#	Boolean; 0 for disable, 1 for enable.
#
# Outputs:
#	None.
#
sub enable_disable_entries {
    my $enable = $_[0];

    try {

        foreach my $entry_widget (@gui::enable_disable_entries) {
            if ($enable) {
                ${$entry_widget}->configure( -state => 'normal' );
            }
            else {
                ${$entry_widget}->configure( -state => 'disabled' )
                  if not $admin_mode;
            }
        }

    }
    catch { warn "Error occurred in enable_disable_entries: $_\n"; };
}

# parse_in_out_field
#
# Description:
#	A helper function that parses a cell of data that
#	contains in/out dates. This function populates the
#   in/out data on the GUI and also determines if the dog
#  	is still in the kennel.
#
# Caveats:
#   Because of the way old database stored dates, sometimes
#   there are dates that are out of order. For example, 2 in
# 	dates in a row. This causes the GUI to shift.
#
# Precondition:
#	The MListBox has been created for in/out dates.
#
# Postcondition:
#	MListBox in/out dates on GUI is populated with dates.
#   If the dog is still in the kennel, all fields become
#	read only except the shot dates.
#
# Inputs:
#	string that contains cell of data.
#
# Outputs:
#	None.
#
sub parse_in_out_field {

    my $cell = $_[0];

    try {
        # clear any previous results in in/out table
        $gui::in_out_table->delete( 0, 'end' );

        my @stays = get_stays($cell);
        if (@stays)    # make sure there are dates
        {
            # start inserting dates into MListBox
            foreach my $stay (@stays) {
                $gui::in_out_table->insert( 'end', $stay );
            }

            # scroll to bottom of dates by default
            $gui::in_out_table->yview( moveto => 1.0 );

            # now determine if dog is still in kennel!
            if ( is_boarded($cell) )    # dog is still in kennel
            {
                enable_disable_entries(0);    # disable
            }
        }
    }
    catch { warn "Error occurred in parse_in_out_field: $_\n"; };
}

# next_entry
#
# Description:
#	Selects the next row in the currently displayed MListBox.
#	This works for both the searched entries, admin entries,
#	and regular database entries.
#
# Precondition:
#	The MListBoxes have been created.
#
# Postcondition:
#	The next row is selected in the currently visible MListBox
#	as well as the hidden ones, but these are unnaffected since
#	they are cleared before returning to visible.
#	The next row is selected if not at last and if a selection is
#	initially made.
#
# Inputs:
#	None.
#
# Outputs:
#	None.
#
sub next_entry {
    try {
        # go to next entry for full database MListBox
        if ( defined $gui::database_entries_listbox->curselection ) {

            # there can be multiple selections; only go next if one is selected
            if ( scalar @{ $gui::database_entries_listbox->curselection } == 1 )
            {
                my $current_selection_index =
                  @{ $gui::database_entries_listbox->curselection }[0];
                my $last_index =
                  $gui::database_entries_listbox->index('end') - 1;

                if (    $current_selection_index ne ''
                    and $current_selection_index != $last_index )
                {
                    $gui::database_entries_listbox->selectionClear(
                        $current_selection_index);
                    $gui::database_entries_listbox->selectionSet(
                        $current_selection_index + 1 );
                    populate_entries($gui::database_entries_listbox);
                }
            }
        }

        # go to next entry for search entries if any
        elsif ( defined $gui::search_entries_listbox->curselection ) {

            # there can be multiple selections; only go next if one is selected
            if ( scalar @{ $gui::search_entries_listbox->curselection } == 1 ) {
                my $current_selection_index =
                  @{ $gui::search_entries_listbox->curselection }[0];
                my $last_index = $gui::search_entries_listbox->index('end') - 1;

                if (    $current_selection_index ne ''
                    and $current_selection_index != $last_index )
                {
                    $gui::search_entries_listbox->selectionClear(
                        $current_selection_index);
                    $gui::search_entries_listbox->selectionSet(
                        $current_selection_index + 1 );
                    populate_entries($gui::search_entries_listbox);
                }
            }
        }

        # go to next entry for admin entries if any
        elsif ( defined $gui::admin_entries_listbox->curselection ) {

            # there can be multiple selections; only go next if one is selected
            if ( scalar @{ $gui::admin_entries_listbox->curselection } == 1 ) {
                my $current_selection_index =
                  @{ $gui::admin_entries_listbox->curselection }[0];
                my $last_index = $gui::admin_entries_listbox->index('end') - 1;

                if (    $current_selection_index ne ''
                    and $current_selection_index != $last_index )
                {
                    $gui::admin_entries_listbox->selectionClear(
                        $current_selection_index);
                    $gui::admin_entries_listbox->selectionSet(
                        $current_selection_index + 1 );
                    populate_entries($gui::admin_entries_listbox);
                }
            }
        }
    }
    catch { warn "Error occurred in next_entry: $_\n"; };
}

# previous_entry
#
# Description:
#	Selects the previous row in the currently displayed MListBox.
#	This works for both the searched entries, admin entries,
#	and regular database entries.
#
# Precondition:
#	The MListBoxes have been created.
#
# Postcondition:
#	The previous row is selected in the currently visible MListBox
#	as well as the hidden ones, but these are unnaffected since
#	they are cleared before returning to visible.
#	The next previous is selected if not at first and if a selection is
#	initially made.
#
# Inputs:
#	None.
#
# Outputs:
#	None.
#
sub previous_entry {
    try {
        # go to previous entry for full database MListBox
        if ( defined $gui::database_entries_listbox->curselection ) {

            # there can be multiple selections; only go next if one is selected
            if ( scalar @{ $gui::database_entries_listbox->curselection } == 1 )
            {
                my $current_selection_index =
                  @{ $gui::database_entries_listbox->curselection }[0];

                if (    $current_selection_index ne ''
                    and $current_selection_index != 0 )
                {
                    $gui::database_entries_listbox->selectionClear(
                        $current_selection_index);
                    $gui::database_entries_listbox->selectionSet(
                        $current_selection_index - 1 );
                    populate_entries($gui::database_entries_listbox);
                }
            }
        }

        # go to previous entry for search entries if any
        elsif ( defined $gui::search_entries_listbox->curselection ) {

            # there can be multiple selections; only go next if one is selected
            if ( scalar @{ $gui::search_entries_listbox->curselection } == 1 ) {
                my $current_selection_index =
                  @{ $gui::search_entries_listbox->curselection }[0];

                if (    $current_selection_index ne ''
                    and $current_selection_index != 0 )
                {
                    $gui::search_entries_listbox->selectionClear(
                        $current_selection_index);
                    $gui::search_entries_listbox->selectionSet(
                        $current_selection_index - 1 );
                    populate_entries($gui::search_entries_listbox);
                }
            }
        }

        # go to previous entry for admin entries if any
        elsif ( defined $gui::admin_entries_listbox->curselection ) {

            # there can be multiple selections; only go next if one is selected
            if ( scalar @{ $gui::admin_entries_listbox->curselection } == 1 ) {
                my $current_selection_index =
                  @{ $gui::admin_entries_listbox->curselection }[0];

                if (    $current_selection_index ne ''
                    and $current_selection_index != 0 )
                {
                    $gui::admin_entries_listbox->selectionClear(
                        $current_selection_index);
                    $gui::admin_entries_listbox->selectionSet(
                        $current_selection_index - 1 );
                    populate_entries($gui::admin_entries_listbox);
                }
            }
        }
    }
    catch { warn "Error occurred in previous_entry: $_\n"; };
}

# clear_pet_data
#
# Description:
#	Clears all pet data fields and dates. This is for creating
#	a new pet under the same owner.
#
# Precondition:
#	User presses clear pet data button.
#
# Postcondition:
#	All pet data entries are cleared including history, and can be changed,
#	unless there's unsaved pet data and user wants to cancel.
#
# Inputs:
#	None.
#
# Outputs:
#	None.
#
sub clear_pet_data {
    try {

        # Check if the pet's fields have unsaved changes and if user cancels.
        # The owner's fields stay, so changes to those aren't lost.
        unsaved_entries();    # stores the notes text
        foreach my $field (
            'pet name', 'breed',      'sex', 'vet',
            'color',    'notes',      'dob', 'dhlpp',
            'rabies',   'bordetella', 'civ', 'fvrp'
          )
        {
            my $saved = @form_entry ? $original_selection{$field} : '';
            next if ( $gui::current_entries{$field} // '' ) eq ( $saved // '' );

            my $user_response = $gui::unsaved_data_message->Show();
            return if not defined $user_response or $user_response eq 'Cancel';
            last;
        }

        @form_entry = ();    # what's typed next is another pet

        # clear entry fields
        $gui::current_entries{'pet name'} = '';
        $gui::current_entries{'breed'}    = '';
        $gui::current_entries{'sex'}      = '';
        $gui::current_entries{'vet'}      = '';
        $gui::current_entries{'color'}    = '';

        # notes text box entry
        $gui::notes_entry->Contents('');
        $gui::current_entries{'notes'} = '';

        # clear in/out history
        $gui::in_out_table->delete( 0, 'end' );
        $gui::current_entries{'in/out'} = '';

        # clear shot entries
        reset_date_entries();
        $gui::current_entries{'shots'} = '';

        enable_disable_entries(1);    # the new pet isn't boarded

    }
    catch { warn "Error occurred in clear_pet_data: $_\n"; };
}

# reset_date_entries
#
# Description:
#	Clears all date entries by restoring their original
#	white color.
#
# Precondition:
#	None.
#
# Postcondition:
#	Date fields are reset accordingly. Order matters.
#
# Inputs:
#	None.
#
# Outputs:
#	None.
#
sub reset_date_entries {
    try {

        # set to today's date by default
        get_date();    # make sure initialized
        my ( $m, $d, $y ) = ( $gui::now_date =~ m/(\d+)\/(\d+)\/(\d+)/ );
        $gui::dhlpp_entry->set( m => $m, d => $d, y => $y );
        $gui::rabies_entry->set( m => $m, d => $d, y => $y );
        $gui::bordetella_entry->set( m => $m, d => $d, y => $y );
        $gui::civ_entry->set( m => $m, d => $d, y => $y );
        $gui::fvrp_entry->set( m => $m, d => $d, y => $y );
        $gui::dob_entry->set( m => $m, d => $d, y => $y );

        # clear entries
        $gui::current_entries{'dhlpp'}      = '';
        $gui::current_entries{'rabies'}     = '';
        $gui::current_entries{'bordetella'} = '';
        $gui::current_entries{'civ'}        = '';
        $gui::current_entries{'fvrp'}       = '';
        $gui::current_entries{'dob'}        = '';

        # reset backgrounds
        $gui::dhlpp_entry->configure( -background => 'white' );
        $gui::rabies_entry->configure( -background => 'white' );
        $gui::bordetella_entry->configure( -background => 'white' );
        $gui::civ_entry->configure( -background => 'white' );
        $gui::fvrp_entry->configure( -background => 'white' );
        $gui::dob_entry->configure( -background => 'white' );

    }
    catch { warn "Error occurred in reset_date_entries: $_\n"; };
}

# validate_shot_entry
#
# Description:
#	Validates date entries and changes colors
# 	of entries for shots based on if expired.
#
# Caveats:
#	Some dates in the old database data contain
#	in-convertable dates. For example: 9/2.
#	This example requires a 4 digit year. Entries
#	like these are not colored.
#
# Precondition:
#	Shot fields are populated.
#
# Postcondition:
#	Shot fields are colored accordingly.
#
# Inputs:
#	Current shot entry widget.
#	The entry within the shot field.
#
# Outputs:
#	None.
#
sub validate_shot_entry {
    my $widget      = $_[0];
    my $chosen_date = $_[1];

    try {
        # create time objects to compare
        $chosen_date = Time::Piece->strptime( $chosen_date, '%m/%d/%Y' );
        my $today = Time::Piece->strptime( $gui::now_date, '%m/%d/%Y' );

        # check if shot is expiring today or already has
        if ( $chosen_date - $today <= 0 ) {
            $widget->configure( -background => 'red' );
        }
        else    # shot is still good
        {
            $widget->configure( -background => 'green' );
        }

    }
    catch {
        warn "Error occurred in validate_shot_entry: $_\n"
          . "While evaluating: $chosen_date\n\n";
        $widget->configure( -background => 'red' );
    };    # just assume invalid
}    # end validate_shot_entry

# validate_dob
#
# Description:
#	Validates DOB entry and if animal is older than
#   a certain number of years, colors the field.
#
# Caveats:
#	Some dates in the old database data contain
#	in-convertable dates. For example: 9/2.
#	This example requires a 4 digit year. Entries
#	like these are not colored.
#
# Precondition:
#	DOB field is populated.
#
# Postcondition:
#	DOB field is colored accordingly.
#
# Inputs:
#	Current DOB entry widget.
#	The entry within the DOB field.
#
# Outputs:
#	None.
#
sub validate_dob {
    my $widget      = $_[0];
    my $chosen_date = $_[1];

    # valid age range in seconds
    use constant AGE_MIN => 86400 * 7 * 17;      # 17 weeks
    use constant AGE_MAX => 86400 * 365 * 10;    # 10 years

    try {
        # create time objects to compare
        $chosen_date = Time::Piece->strptime( $chosen_date, '%m/%d/%Y' );
        my $today      = Time::Piece->strptime( $gui::now_date, '%m/%d/%Y' );
        my $difference = $today - $chosen_date;

        # check if animal is in age range
        if ( $difference <= AGE_MIN or $difference >= AGE_MAX ) {
            $widget->configure( -background => 'red' );
        }
        else    # dob is less than age limit
        {
            $widget->configure( -background => 'white' );
        }
    }
    catch {
        warn "Error occurred in validate_dob: $_\n"
          . "While evaluating: $chosen_date\n\n";
        $widget->configure( -background => 'red' );
    };    # just assume invalid
}    # end validate_dob

# parse_shots_fields
#
# Description:
#	A helper function that parses a cell of data that
#	contains shots with their expiration dates.
#
# Caveats:
#   It doesn't take into account the order of the contents
#	if there are duplicate shots. For example, it will only
#	populate the Rabies shot field with the last rabies date
#	found if there are multiple.
#
# Precondition:
#	The date entries have been created for shots.
#
# Postcondition:
#	Date entries for shots will be populated.
#
# Inputs:
#	string that contains cell of data.
#
# Outputs:
#	None.
#
sub parse_shots_fields {
    my $cell = $_[0];
    my $shot = '';      # used for error reporting later

    try {
        return if ( $cell eq '' );    # make sure cell isn't empty

        my @parse_shots = split ' ', $cell;    # split on space
        my $date_regex  = '(\d+)[/-](\d+)[/-](\d+)';
        foreach my $parse_shot (@parse_shots) {
            $shot = $parse_shot;

            # If there's no full date, show the text as it is so the user sees
            # it and it isn't lost when saving.
            if ( $shot !~ m/$date_regex/ and $shot =~ $shot_text_regex ) {
                my ( $name, $text ) = ( lc $1, $2 );
                my %shot_entries = (
                    dhlp => [ 'dhlpp',      $gui::dhlpp_entry ],
                    rabi => [ 'rabies',     $gui::rabies_entry ],
                    bord => [ 'bordetella', $gui::bordetella_entry ],
                    civ  => [ 'civ',        $gui::civ_entry ],
                    fvrp => [ 'fvrp',       $gui::fvrp_entry ]
                );
                my ( $entry, $widget ) = @{ $shot_entries{$name} };
                $gui::current_entries{$entry} = $text;
                $widget->configure( -background => 'red' );
            }
            if ( $shot =~ m/dhlp/i ) {

                # extract date (m/d/y) string
                if ( $shot =~ m/$date_regex/ ) {

                    # First validate the shot (this is a hack to later set the
                    # selection date to today after validating).
                    my ( $m, $d, $y ) = ( $1, $2, $3 );
                    $gui::dhlpp_entry->set(
                        m => $m,
                        d => $d,
                        y => full_year($y)
                    );

                    # Now reset the selection calendar to todays date; hack;
                    # don't validate todays date
                    $gui::dhlpp_entry->configure( -command => undef );
                    my ( $today_m, $today_d, $today_y ) =
                      ( $gui::now_date =~ m/(\d+)\/(\d+)\/(\d+)/ );
                    $gui::dhlpp_entry->set(
                        m => $today_m,
                        d => $today_d,
                        y => $today_y
                    );
                    $gui::current_entries{'dhlpp'} = "$m/$d/$y";
                    $gui::dhlpp_entry->configure(
                        -command => \&validate_shot_entry );    # reset
                }
            }
            if ( $shot =~ m/rabi/i ) {

                # extract date (m/d/y) string
                if ( $shot =~ m/$date_regex/ ) {
                    my ( $m, $d, $y ) = ( $1, $2, $3 );
                    $gui::rabies_entry->set(
                        m => $m,
                        d => $d,
                        y => full_year($y)
                    );

                    $gui::rabies_entry->configure( -command => undef );
                    my ( $today_m, $today_d, $today_y ) =
                      ( $gui::now_date =~ m/(\d+)\/(\d+)\/(\d+)/ );
                    $gui::rabies_entry->set(
                        m => $today_m,
                        d => $today_d,
                        y => $today_y
                    );
                    $gui::current_entries{'rabies'} = "$m/$d/$y";
                    $gui::rabies_entry->configure(
                        -command => \&validate_shot_entry );
                }
            }
            if ( $shot =~ m/bord/i ) {

                # extract date (m/d/y) string
                if ( $shot =~ m/$date_regex/ ) {
                    my ( $m, $d, $y ) = ( $1, $2, $3 );
                    $gui::bordetella_entry->set(
                        m => $m,
                        d => $d,
                        y => full_year($y)
                    );

                    $gui::bordetella_entry->configure( -command => undef );
                    my ( $today_m, $today_d, $today_y ) =
                      ( $gui::now_date =~ m/(\d+)\/(\d+)\/(\d+)/ );
                    $gui::bordetella_entry->set(
                        m => $today_m,
                        d => $today_d,
                        y => $today_y
                    );
                    $gui::current_entries{'bordetella'} = "$m/$d/$y";
                    $gui::bordetella_entry->configure(
                        -command => \&validate_shot_entry );
                }
            }
            if ( $shot =~ m/civ/i ) {

                # extract date (m/d/y) string
                if ( $shot =~ m/$date_regex/ ) {
                    my ( $m, $d, $y ) = ( $1, $2, $3 );
                    $gui::civ_entry->set(
                        m => $m,
                        d => $d,
                        y => full_year($y)
                    );

                    $gui::civ_entry->configure( -command => undef );
                    my ( $today_m, $today_d, $today_y ) =
                      ( $gui::now_date =~ m/(\d+)\/(\d+)\/(\d+)/ );
                    $gui::civ_entry->set(
                        m => $today_m,
                        d => $today_d,
                        y => $today_y
                    );
                    $gui::current_entries{'civ'} = "$m/$d/$y";
                    $gui::civ_entry->configure(
                        -command => \&validate_shot_entry );
                }
            }
            if ( $shot =~ m/fvrp/i ) {

                # extract date (m/d/y) string
                if ( $shot =~ m/$date_regex/ ) {
                    my ( $m, $d, $y ) = ( $1, $2, $3 );
                    $gui::fvrp_entry->set(
                        m => $m,
                        d => $d,
                        y => full_year($y)
                    );

                    $gui::fvrp_entry->configure( -command => undef );
                    my ( $today_m, $today_d, $today_y ) =
                      ( $gui::now_date =~ m/(\d+)\/(\d+)\/(\d+)/ );
                    $gui::fvrp_entry->set(
                        m => $today_m,
                        d => $today_d,
                        y => $today_y
                    );
                    $gui::current_entries{'fvrp'} = "$m/$d/$y";
                    $gui::fvrp_entry->configure(
                        -command => \&validate_shot_entry );
                }
            }
        }
    }
    catch {
        warn "Error occurred in parse_shots_fields: $_\n"
          . warn "While parsing shot: $shot\n\n";
    };
}

# parse_dob_field
#
# Description:
#	A helper function that parses a cell of data that
#	contains date of birth (DOB)
#
# Caveats:
#   Any pre-existing DOB fields with an invalid format.
#
# Precondition:
#	The date entry has been created for DOB.
#
# Postcondition:
#	Date entry for DOB will be populated.
#
# Inputs:
#	string that contains cell of data.
#
# Outputs:
#	None.
#
sub parse_dob_field {
    my $cell = $_[0];

    try {
        $gui::current_entries{'dob'} = $cell; # keep text that isn't a full date

        # make sure cell in date format
        my $date_regex = '(\d+)[/-](\d+)[/-](\d+)';
        return if not( $cell =~ m/$date_regex/ );

        # First validate the DOB (this is a hack to later set the
        # selection date to today after validating).
        my ( $m, $d, $y ) = ( $1, $2, $3 );
        $gui::dob_entry->set( m => $m, d => $d, y => full_year($y) );

        # Now reset the selection calendar to todays date; hack;
        # don't validate todays date
        $gui::dob_entry->configure( -command => undef );
        my ( $today_m, $today_d, $today_y ) =
          ( $gui::now_date =~ m/(\d+)\/(\d+)\/(\d+)/ );
        $gui::dob_entry->set( m => $today_m, d => $today_d, y => $today_y );
        $gui::current_entries{'dob'} = $cell;
        $gui::dob_entry->configure( -command => \&validate_dob );    # reset

    }
    catch {
        warn "Error occurred in parse_dob_field: $_\n"
          . warn "While parsing DOB: $cell\n\n";
    };
}

#
# populate_entries
#
# Description:
#	This function populates all entries/fields on the left
#   portion of the GUI with whatever row is selected in a
#   MListBox.
#
# Precondition:
#	MListBox has been populated already.
#
# Postcondition:
#	Left portion of GUI containing entries/feilds is populated
#	with data that has been selected by the user. If there are
#	multiple selections like in admin mode listbox, the last valid
#	single selection will remain populated.
#
# Inputs:
#	MListBox widget reference.
#
# Outputs:
#	None.
#
sub populate_entries {
    my $MListBox_Widget = $_[0];

    try {
        # Ensure there is valid selection; this prevents error if
        # user clicks on an empty listbox or is making a multiple selection
        # in the admin listbox.
        if ( defined $MListBox_Widget->curselection
            and scalar @{ $MListBox_Widget->curselection } == 1 )
        {
            # Re-enable any possible disabled entries.
            # If the dog is determined to be in the Kennel at
            # a later point in this function by parse_in_out_field,
            # they will be re-disabled.
            enable_disable_entries(1);

            # get current selection indices
            my $selected_row_index = $MListBox_Widget->curselection;

            # check if unsaved data found and user presses cancel;
            # proceed unless user cancels because of unsaved data
            my $proceed = 1;
            if ( unsaved_entries() == 1 ) {
                my $user_unsaved_response = $gui::unsaved_data_message->Show();
                if ( not defined $user_unsaved_response
                    or $user_unsaved_response eq 'Cancel' )
                {
                    # cancel current selection
                    $MListBox_Widget->selectionClear($selected_row_index);

                    # return original selection if there was one
                    if ( $original_selection_index != -1 ) {
                        $MListBox_Widget->selectionSet(
                            $original_selection_index);
                    }
                    $proceed = 0;
                }
            }
            if ($proceed) {

                # reset print options
                $gui::grooming_print  = 0;
                $gui::walk_print      = 0;
                $gui::playgroup_print = 0;

                # get current selection row data
                my @row = $MListBox_Widget->getRow($selected_row_index);

                # Use index of row for setting all data
                for my $index ( 0 .. $#{ +DATABASE_HEADER } ) {

                    # Populate fields from CSV database; DON'T FORGET TO MAKE
                    # HEADER ENTRIES LOWERCASE WHEN PUTTING INTO HASH
                    $gui::current_entries{ lc @{ +DATABASE_HEADER }[$index] } =
                      $row[$index];
                }

                # text box populate for notes
                $gui::notes_entry->Contents( $row[13] );

                # Table of in/out dates.
                # Not necessary to save to original data.
                parse_in_out_field( $row[14] );

                # date fields
                reset_date_entries;
                parse_shots_fields( $row[15] );
                parse_dob_field( $row[10] );

                # reset original data
                %original_selection       = %gui::current_entries;
                $original_selection_index = @{$selected_row_index}[0];
                @form_entry               = @row[ 0 .. $#{ +DATABASE_HEADER } ];
            }
        }
    }
    catch { warn "Error occurred in populate_entries: $_\n"; };
}

#
# clear_all_fields
#
# Description:
#	This function clears all entry fields and initializes
#   their values back to the same state as startup. It also
#	checks if there are modified values entered by the user and
#	confirms if the user still wants to navigate away.
#
# Precondition:
#	The user has pressed a clear button.
#
# Postcondition:
#	Left portion of GUI containing entries/feilds are emptied.
#
# Inputs:
#	None.
#
# Outputs:
#	Message box if there is unsaved data.
#	Returns 0 if unsaved data and user wants to cancel,
#	otherwise, returns 1.
#
sub clear_all_fields {
    my $status = 0;    # false unless successfully cleared

    try {

        # check if there is unsaved data and if user cancels action
        my $proceed = 1;   # proceed unless user cancels because of unsaved data
        if ( unsaved_entries() == 1 ) {
            my $user_proceed_action = $gui::unsaved_data_message->Show();
            $proceed = 0
              if ( not defined $user_proceed_action
                or $user_proceed_action eq 'Cancel' );
        }
        if ($proceed) {

            # reset print options
            $gui::grooming_print  = 0;
            $gui::walk_print      = 0;
            $gui::playgroup_print = 0;

            # re-enable any possible disabled entries
            enable_disable_entries(1);

            # starting fresh
            for my $values ( values %original_selection )   { $values = '' }
            for my $values ( values %gui::current_entries ) { $values = '' }

            $original_selection_index = -1;
            @form_entry               = ();

            # clear and reset date entries
            reset_date_entries;

            # clear any previous results in in/out table
            $gui::in_out_table->delete( 0, 'end' );

            $gui::notes_entry->Contents('');    # notes text box entry

            # clear any current selection
            $gui::database_entries_listbox->selectionClear( '0', 'end' );

            $status = 1;                        # successfully cleared
        }
    }
    catch { warn "Error occurred in clear_all_fields: $_\n"; };
    return $status;
}    # end clear_all_fields

#
# search_entries
#
# Description:
#	This function populates all entries/fields on the left
#   portion of the GUI with whatever row is associated with
#	what the user is trying to search for.
#
# Precondition:
#	User enters a string into search entry box and presses enter
#	or the search button next to it.
#
# Postcondition:
#	The original MListBox containing the database is hidden and
#	the new search MListBox is shown and populated with matching
#	search results. The first match is highlighted by default.
#
# Inputs:
#	Search entry text variable from GUI.
#
# Outputs:
#	None.
#
sub search_entries {
    try {
        # First check if user only entered whitespace
        if ( $gui::search_entry_text =~ m/^\s*$/ ) {

            # Show error message dialog to user and quit.
            my $empty_search_message = $gui::mw->Dialog(
                -title          => 'Empty Search Entered',
                -font           => 'entries_font',
                -text           => "Please enter a non-empty search.",
                -buttons        => ['Ok'],
                -default_button => 'Ok',
                -bitmap         => 'warning'
            );
            $empty_search_message->iconimage($gui::icon);
            $empty_search_message->Show();

            # user pressed "Ok" or closed -> do nothing.
        }
        else {
            # Clear entries populated in left portion of gui,
            # but don't do so if user decides to cancel because
            # of unsaved data.
            if ( clear_all_fields == 1 )    # otherwise don't do anything
            {
                $cancel_search = 0;         # reset to start search
                my $this_search = ++$latest_search;

                # start status bar at 0
                $gui::status_percent    = 0;
                $gui::status_label_text = 'Status: SEARCHING';
                $gui::status_bar->idletasks();

                # increment status bar by 100 / number of rows
                my $row_count = $gui::database_entries_listbox->index('end');
                my $status_increment = $row_count ? 100 / $row_count : 100;

                my $row = 0;

                # Clear any previous search results
                $gui::search_entries_listbox->delete( 0, 'end' );

                # hide populated MListbox
                $gui::database_entries_listbox->packForget();

                # Show search MListBox
                $gui::search_entries_listbox->pack(
                    -side   => 'top',
                    -anchor => 'n',
                    -expand => 'yes',
                    -fill   => 'both',
                    -padx   => 5,
                    -pady   => 5
                );

                # Populate search MListBox based on search criteria
                while ( my @data =
                    $gui::database_entries_listbox->getRow($row) )
                {
                    # if user presses clear button while searching, should
                    # cancel
                    last if $cancel_search;

                    # a new search has listed its own results
                    return if $this_search != $latest_search;
                    given ($gui::search_selection) {
                        when ('last_name') {

                            # check if search string starts a last name
                            if ( $data[0] =~ /^\Q$gui::search_entry_text\E/i ) {

                                # add the entry to the search MListBox with
                                # index at end
                                $gui::search_entries_listbox->insert( 'end',
                                    [ @data, $row ] );
                            }
                        }
                        when ('first_name') {

                            # check if search starts a first name
                            if ( $data[1] =~ /^\Q$gui::search_entry_text\E/i ) {
                                $gui::search_entries_listbox->insert( 'end',
                                    [ @data, $row ] );
                            }
                        }
                        when ('pet_name') {

                            # check if search starts a pet name
                            if ( $data[2] =~ /^\Q$gui::search_entry_text\E/i ) {
                                $gui::search_entries_listbox->insert( 'end',
                                    [ @data, $row ] );
                            }
                        }
                        when ('address') {
                            if (
                                index(
                                    lc $data[3], lc $gui::search_entry_text
                                ) != -1
                              )
                            {
                                $gui::search_entries_listbox->insert( 'end',
                                    [ @data, $row ] );
                            }
                        }
                        when ('phone') {

                            # phone 1, 2 or 3; list the entry once even if
                            # several match
                            if (
                                grep {
                                    index( lc $_, lc $gui::search_entry_text )
                                      != -1
                                } @data[ 7 .. 9 ]
                              )
                            {
                                $gui::search_entries_listbox->insert( 'end',
                                    [ @data, $row ] );
                            }
                        }
                        when ('in_date') {

                            # split on space and ;
                            my @parse_dates = split /[; ]/, $data[14];
                            @parse_dates = grep { $_ ne '' }
                              @parse_dates;    # get rid of empty elements

                            # parse each date in the field
                            for my $i ( 0 .. $#parse_dates ) {
                                if ( $parse_dates[$i] =~ 'In:' ) {

                                    # the next index should be a date
                                    if ( $parse_dates[ $i + 1 ] =~
                                        m/(^\d+\/\d+\/\d+)/ )
                                    {
                                        if (
                                            index(
                                                $1, $gui::search_entry_text
                                            ) != -1
                                          )    # if it matches user input
                                        {
                                            $gui::search_entries_listbox
                                              ->insert( 'end',
                                                [ @data, $row ] );

                                            # list the entry once even if
                                            # several dates match
                                            last;
                                        }
                                    }
                                }
                            }
                        }
                        when ('out_date') {

                            # split on space and ;
                            my @parse_dates = split /[; ]/, $data[14];
                            @parse_dates = grep { $_ ne '' }
                              @parse_dates;    # get rid of empty elements

                            # parse each date in the field
                            for my $i ( 0 .. $#parse_dates ) {
                                if ( $parse_dates[$i] =~ 'Out:' ) {

                                    # the next index should be a date
                                    if ( $parse_dates[ $i + 1 ] =~
                                        m/(^\d+\/\d+\/\d+)/ )
                                    {
                                        if (
                                            index(
                                                $1, $gui::search_entry_text
                                            ) != -1
                                          )    # if it matches user input
                                        {
                                            $gui::search_entries_listbox
                                              ->insert( 'end',
                                                [ @data, $row ] );

                                            # list the entry once even if
                                            # several dates match
                                            last;
                                        }
                                    }
                                }
                            }
                        }
                        when ('all')    # search everything in the row
                        {
                            if (
                                grep ( /\Q$gui::search_entry_text\E/i, @data ) )
                            {
                                $gui::search_entries_listbox->insert( 'end',
                                    [ @data, $row ] );
                            }
                        }
                    }

                    # increment status bar
                    $gui::status_percent =
                      $gui::status_percent + $status_increment;
                    $gui::status_bar->update();    # also lets the user cancel

                    $row++;                        # search next row
                }

                $gui::status_label_text = 'Status: SORTING RESULTS';

                # if the search was by last name, first name, or pet name, sort
                # the corresponding column.
                $gui::search_entries_listbox->sort( 0, 0 )
                  if $gui::search_selection eq 'last_name';
                $gui::search_entries_listbox->sort( 0, 1 )
                  if $gui::search_selection eq 'first_name';
                $gui::search_entries_listbox->sort( 0, 2 )
                  if $gui::search_selection eq 'pet_name';

                # Done searching; set status bar accordingly
                $gui::status_label_text = 'Status: READY';

                # done; resolves any fraction leftover
                $gui::status_percent = 100;
                $gui::status_bar->idletasks();

                # Check if no search entry found and display message
                if ( not $cancel_search
                    and $gui::search_entries_listbox->getRow(0) )
                {
                    # Highlight the first match automatically if the
                    # user didn't already select one while the searchbox
                    # was populating.
                    if ( not $gui::search_entries_listbox->curselection ) {
                        $gui::search_entries_listbox->selectionSet(0);
                    }
                    populate_entries($gui::search_entries_listbox);
                }
                elsif ( not $cancel_search ) {
                    my $nothing_found = $gui::mw->Dialog(
                        -title   => 'Not Found',
                        -font    => 'entries_font',
                        -text    => "No search entries matched your criteria.",
                        -buttons => ['Ok'],
                        -default_button => 'Ok',
                        -bitmap         => 'warning'
                    );
                    $nothing_found->iconimage($gui::icon);
                    $nothing_found->Show();

                    # nothing found -> user presses ok or closes. Do nothing.
                }
            }
        }    # search not empty and user didn't cancel any unsaved data (if any)
    }
    catch { warn "Error occurred in search_entries: $_\n"; };
}

#
# clear_search
#
# Description:
#	This function hides the search results MListBox and redisplays
#	the parsed database original MListBox
#
# Precondition:
#	User presses the Clear button.
#
# Postcondition:
#	The search results MListBox is hidden and the original MListBox
#	containing the database is redisplayed.
#
# Inputs:
#	None.
#
# Outputs:
#	None.
#
sub clear_search {
    try {

        $cancel_search = 1;    # cancel any ongoing search

        # reset status bar; this buttom may have been used to cancel ongoing
        # search
        $gui::status_label_text = 'Status: READY';
        $gui::status_bar->idletasks();

        $gui::search_entries_listbox->packForget();    # Hide search MListBox
            # Clear any previous search results
        $gui::search_entries_listbox->delete( 0, 'end' );
        $gui::search_entry_text = '';    # search box entry

        # redisplay MListBox containing original database
        $gui::database_entries_listbox->pack(
            -side   => 'top',
            -anchor => 'n',
            -expand => 'yes',
            -fill   => 'both',
            -padx   => 5,
            -pady   => 5
        );

    }
    catch { warn "Error occurred in clear_search: $_\n"; };
}

#
# unsaved_entries
#
# Description:
#	This function checks if the user changed any fields
# 	made from the original selection within MListBoxes.
#
# Precondition:
#	The user modifies any fields on the left portion of GUI
#	or doesn't at all.
#
# Postcondition:
#	If fields were modified, function returns 1 (true)
#
# Inputs:
#	None.
#
# Outputs:
#	Returns true for unsaved data, or false for no changes.
#
sub unsaved_entries {
    my $unsaved_changes = 0;    # false until found

    try {

        # First, store the notes_entry text into current entries has
        # since this widget's value cannot be referenced.
        $gui::current_entries{'notes'} = $gui::notes_entry->Contents();

        # Check if user entry selection data was changed
        if (%original_selection) {

            # If fields from selected row don't match the current entries,
            # then there are unsaved changes.
            my $comparison =
              Compare( \%gui::current_entries, \%original_selection );
            $unsaved_changes = 1 if $comparison == 0;
        }

        # User started making an unsaved entry from scratch.
        else {
            # If anything at all is stored in the current_entries hash
            # values other than undef then the user started inputting something.
            # Ignore empty string in which case the user entered something then
            # deleted it.
            for my $value ( values %gui::current_entries ) {
                $unsaved_changes = 1 if defined $value and $value ne '';
            }
        }

        # otherwise, there is either no unsaved data; default status of continue
    }
    catch { warn "Error occurred in unsaved_entries: $_\n"; };
    return $unsaved_changes;
}    # end unsaved_entries

#
# store_shots
#
# Description:
# 	Helper function that adds current shots fields in date entries
#	to the single "shots" key of the current_entries hash. This is
#	so all the shots can be stored and saved to one cell of the database.
#
# Precondition:
#	The user presses the Add/Save button.
#
# Postcondition:
#	The 'shots' key of the current_entries hash is populated with
#	all shot date fields in a format that can be parsed again.
#
# Inputs:
#	None.
#
# Outputs:
#	None.
#
sub store_shots {
    try {

        my $shots_cell = '';

        $shots_cell .= 'dhlpp-' . $gui::current_entries{'dhlpp'}
          if $gui::current_entries{'dhlpp'} ne '';

        $shots_cell .= ' rabies-' . $gui::current_entries{'rabies'}
          if $gui::current_entries{'rabies'} ne '';

        $shots_cell .= ' fvrp-' . $gui::current_entries{'fvrp'}
          if $gui::current_entries{'fvrp'} ne '';

        $shots_cell .= ' bordetella-' . $gui::current_entries{'bordetella'}
          if $gui::current_entries{'bordetella'} ne '';

        $shots_cell .= ' civ-' . $gui::current_entries{'civ'}
          if $gui::current_entries{'civ'} ne '';

        # keep anything that has no entry field to show it, like other shots
        foreach my $other ( split ' ', $gui::current_entries{'shots'} // '' ) {
            $shots_cell .= " $other" if $other !~ $shot_text_regex;
        }

        $gui::current_entries{'shots'} = $shots_cell;

    }
    catch { die "Error occurred in store_shots: $_\n"; };
}

#
# save_entry
#
# Description:
# 	Adds current fields to the MListBox displaying the database.
#   If the owner first and last name and pet name are the same,
#	the existing entry is updated. If the user changed them in an existing
#	entry, they choose between renaming it and adding a new one.
#
# Precondition:
#	The user modifies any fields on the left portion of GUI and
#   presses the Add/Save button.
#
# Postcondition:
#	The user is confirmed of their action with a dialog box.
# 	Any edited entry is refreshed in the search or admin list
#	box if applicable.
#
# Inputs:
#	None.
#
# Outputs:
#	None.
#
sub save_entry {
    try {

        my $cancel_action = 0;  # used for if entry already exists and in kennel

        # whatever mlistbox is currently being used; default is main database
        # one
        my $current_mlistbox = \$gui::database_entries_listbox;

        if ( unsaved_entries() == 0 )    # user didn't change anything
        {
            my $action_confirm = $gui::mw->Dialog(
                -title   => 'No Data Changed!',
                -font    => 'entries_font',
                -text    => "You haven't modified any fields to add/save.",
                -buttons => ['Ok'],
                -bitmap  => 'warning',
                -default_button => 'Ok'
            );
            $action_confirm->iconimage($gui::icon);
            $action_confirm->Show();    # just alert user and return
        }

        # Otherwise user made an entry; let's check if it already exists based
        # on first name, last name, and pet name.
        else {
            my $valid_entry = 1;    # used for checking minimum filled fields

            # remove stray spaces around the names, otherwise the same pet
            # could be added twice
            s/^\s+|\s+$//g
              for @gui::current_entries{ 'last name', 'first name',
                'pet name' };

            # Check that the user at least filled out last name, first name, and
            # pet
            for my $required_field ( 0 .. 2 ) {
                if (
                    $gui::current_entries{
                        lc @{ +DATABASE_HEADER }[$required_field]
                    } =~ /^\s*$/
                  )
                {
                    my $action_confirm = $gui::mw->Dialog(
                        -title => 'Missing Required Fields!',
                        -font  => 'entries_font',
                        -text  =>
                          "You must at least fill out last name, first name, "
                          . "and pet name.",
                        -buttons        => ['Ok'],
                        -bitmap         => 'warning',
                        -default_button => 'Ok'
                    );
                    $action_confirm->iconimage($gui::icon);
                    $action_confirm->Show();

                    $valid_entry = 0;
                    last;    # no further action will be done
                }
            }

            # proceed with at least minimum requirements
            if ( $valid_entry == 1 ) {

                # start status bar at 0
                $gui::status_percent    = 0;
                $gui::status_label_text = 'Status: ADDING ENTRY';
                $gui::status_bar->idletasks();

                # increment status bar by 100 / number of rows
                my $row_count = $gui::database_entries_listbox->index('end');
                my $status_increment = $row_count ? 100 / $row_count : 100;
                my $row              = 0;

                # Update the current_entries hash with the entries that have a
                # duplicate form of storage since they are stored in a cell
                # along with other similar data members, such as shots.
                store_shots();

                # create array of data to insert to MListBox row based on header
                # order
                my @insert_row = ();

                # if a pre-existing entry is found, it will be modified and this
                # value will become true so a new one is not inserted.
                my $pre_existing_entry = 0;
                my $action_confirm;    # shown once the entry is saved

                # find the entry that's in the form, and if its names were
                # changed, what the user wants
                my $form_row   = -1;    # its number in the database MListBox
                my $rename_row = -1;    # the same if it's to be renamed
                my $answer     = '';
                if (@form_entry) {
                    $form_row = find_database_row( [ @form_entry, 0 ] );
                    $answer   = ask_rename_or_add(
                        [ @form_entry[ 0 .. 2 ] ],
                        [
                            @gui::current_entries{
                                'last name',
                                'first name',
                                'pet name'
                            }
                        ]
                    );
                }
                if ( $answer eq 'Rename' ) {
                    $rename_row = $form_row;
                }
                elsif ( $answer eq 'Add New' ) {
                    $gui::current_entries{'in/out'} =
                      '';    # the stays belong to the other entry
                }
                elsif ( $answer eq 'Cancel' ) {
                    $cancel_action = 1;
                }

                # start checking the rows
                while ( not $cancel_action
                    and my @data =
                    $gui::database_entries_listbox->getRow($row) )
                {
                    # check if the entry already exists via last, first, and pet
                    # name;
                    # older entries may have stray spaces
                    s/^\s+|\s+$//g for @data[ 0 .. 2 ];
                    if (
                        $row == $rename_row
                        or
                        lc $gui::current_entries{ lc @{ +DATABASE_HEADER }[0] }
                        eq lc $data[0] and    # last name
                        lc $gui::current_entries{ lc @{ +DATABASE_HEADER }[1] }
                        eq lc $data[1] and    # first name
                        lc $gui::current_entries{ lc @{ +DATABASE_HEADER }[2] }
                        eq lc $data[2]        # pet name
                      )
                    {

                        # If the entry in the form is a second one for this pet,
                        # then go on to it.
                        if ( $form_row > $row ) {
                            my @selected = @form_entry[ 0 .. 2 ];
                            s/^\s+|\s+$//g for @selected;
                            if (
                                lc join( "\n", @selected ) eq lc
                                join( "\n", @data[ 0 .. 2 ] ) )
                            {
                                $row++;
                                next;
                            }
                        }

                        # Enforce that the user edits existing entries by
                        # selecting them. This prevents the user from clearing
                        # the date history for a pre-existing entry.
                        if (   $row != $form_row
                            or $data[14] ne $gui::current_entries{'in/out'} )
                        {
                            $gui::status_label_text =
                              'Status: NOT SAVED - AWAITING CONFIRMATION';
                            my $action_confirm = $gui::mw->Dialog(
                                -font  => 'entries_font',
                                -title => 'Entry Already in Database!',
                                -text => "This pet is already in the database. "
                                  . "Please select the existing entry "
                                  . "from the list "
                                  . "or search list and edit from there.",
                                -buttons        => ['Ok'],
                                -bitmap         => 'warning',
                                -default_button => 'Ok'
                            );
                            $action_confirm->iconimage($gui::icon);
                            $action_confirm->Show();

                            $cancel_action = 1;
                            last;
                        }
                        else {
                            # populate row to add
                            for my $column ( 0 .. $#{ +DATABASE_HEADER } ) {
                                push(
                                    @insert_row,
                                    $gui::current_entries{
                                        lc @{ +DATABASE_HEADER }[$column]
                                    }
                                );
                            }

                            # replace the entry in the database
                            $gui::database_entries_listbox->delete($row);
                            $gui::database_entries_listbox->insert( $row,
                                \@insert_row );
                            print "Updated existing entry: @insert_row\n";

                            # add autocomplete data
                            add_autocomplete( \@insert_row );

                            # Select it again in the list that's shown. If it
                            # isn't in there, then go back to the database
                            # entries.
                            # repopulate admin if applicable
                            populate_admin_listbox() if $admin_mode;
                            $current_mlistbox = \$gui::search_entries_listbox
                              if $gui::search_entries_listbox->manager;
                            $current_mlistbox = \$gui::admin_entries_listbox
                              if $gui::listbox_tabs->raised eq 'page2';
                            my $list_row =
                              find_list_row( ${$current_mlistbox}, $row );
                            if ( not defined $list_row ) {
                                clear_search();
                                $gui::listbox_tabs->raise('page1');
                                $current_mlistbox =
                                  \$gui::database_entries_listbox;
                                $list_row = $row;
                            }
                            if ( $current_mlistbox ==
                                \$gui::search_entries_listbox )
                            {
                                ${$current_mlistbox}->delete($list_row);
                                ${$current_mlistbox}
                                  ->insert( $list_row, [ @insert_row, $row ] );
                            }
                            ${$current_mlistbox}->selectionClear( 0, 'end' );
                            ${$current_mlistbox}->selectionSet($list_row);

                            # Reset original data so this isn't set as unsaved
                            # data when selecting different data.
                            %original_selection       = %gui::current_entries;
                            $original_selection_index = $list_row;

                            # show user confirmation
                            $action_confirm = $gui::mw->Dialog(
                                -font  => 'entries_font',
                                -title => 'Entry Modified!',
                                -text  => "Your entry was pre-existing "
                                  . "and was modified.",
                                -buttons        => ['Ok'],
                                -bitmap         => 'info',
                                -default_button => 'Ok'
                            );

                            $action_confirm->iconimage($gui::icon);

                            $pre_existing_entry = 1;
                            last;    # stop searching for more
                        }
                    }

                    # increment status bar
                    $gui::status_percent =
                      $gui::status_percent + $status_increment;
                    $gui::status_bar->idletasks();

                    $row++;    # check next row
                }

                # no pre-existing entry; add new one to main database mlistbox
                if ( not $pre_existing_entry and not $cancel_action ) {

                    # populate row to add
                    for my $column ( 0 .. $#{ +DATABASE_HEADER } ) {
                        push(
                            @insert_row,
                            $gui::current_entries{
                                lc @{ +DATABASE_HEADER }[$column]
                            }
                        );
                    }

                    # insert new entry at end of list while referencing last
                    # index;
                    # num of rows
                    my $last_index =
                      $gui::database_entries_listbox->index('end');
                    $gui::database_entries_listbox->insert( 'end',
                        \@insert_row );
                    print "Added new entry: @insert_row\n";

                    # add autocomplete data
                    add_autocomplete( \@insert_row );

                    # Reset original data so this isn't set as unsaved
                    # data when selecting different data.
                    %original_selection = %gui::current_entries;

                    # Force the user back to main database page if current in
                    # search or admin because any entries within search won't be
                    # updated with the new entry.
                    # it's shown
                    clear_search() if $gui::search_entries_listbox->manager;
                    if ( $gui::listbox_tabs->raised eq 'page2' ) {

                        # re-populate the admin section
                        populate_admin_listbox();

                        # force back to database entries
                        $gui::listbox_tabs->raise('page1');
                    }
                    $current_mlistbox = \$gui::database_entries_listbox;

                    # set selection to newly added/modified entry
                    $gui::database_entries_listbox->selectionClear( 0, 'end' );
                    $gui::database_entries_listbox->selectionSet('end');
                    $original_selection_index =
                      @{ $gui::database_entries_listbox->curselection }[0];

                    # Re-default-sort; note this doesn't change the row indices
                    $gui::status_label_text = 'Status: SORTING NEW ENTRY';
                    $gui::database_entries_listbox->sort();

                    $action_confirm = $gui::mw->Dialog(
                        -title          => 'Entry Added!',
                        -font           => 'entries_font',
                        -text           => "Your entry is new and was added.",
                        -buttons        => ['Ok'],
                        -bitmap         => 'info',
                        -default_button => 'Ok'
                    );
                    $action_confirm->iconimage($gui::icon);
                }

                # an entry was modified or saved as new
                if ( not $cancel_action ) {

                    # repopulate with saved entry
                    populate_entries( ${$current_mlistbox} );

                    # Done checking and adding; now save to database
                    # automatically. This will also update the status bar
                    # accordingly.
                    save_database();
                    $action_confirm->Show();    # just alert user and return
                }
                else    # action cancelled; just set status to ready.
                {
                    $gui::status_label_text = 'Status: READY';
                    $gui::status_percent    = 100;
                    $gui::status_bar->idletasks();
                }
            }    # new/modified entry is valid

        }    # user made saveable changes

    }
    catch { die "Error occurred in save_entry: $_\n"; };
}

#
# save_database
#
# Description:
#	Saves a new database based on the entries in the main database
#	MListBox. It also creates a backup directory of the previous
#	database while maintaining a constant amount of backups.
#	The previous database stays in place until the new one is
#	completely written, so that a crash can't leave half of it.
#
# Precondition:
#	The user presses the "Save" function in the menu or closes the
#	application. This function is also called when a save is requested
#	from admin to remote.
#
# Postcondition:
#	The new database file is saved at the default location and the previous
#	was put into the BACKUP folder.
#
# Inputs:
#	None.
#
# Outputs:
#	None.
#
sub save_database {
    my $line_number = 0;    # used for error reporting

    try {
        # check to make sure not currently saving so it doesn't get overloaded
        if ($currently_saving) {
            warn "Save called again while already saving.\n";

            # show dialog to user to wait
            my $already_saving_dialog = $gui::mw->Dialog(
                -title => 'Save Already In Process',
                -font  => 'entries_font',
                -text  => "The database is currently being saved. "
                  . "Please check status for when ready to proceed.",
                -buttons        => ['Ok'],
                -bitmap         => 'warning',
                -default_button => 'Ok'
            );
            $already_saving_dialog->iconimage($gui::icon);
            $already_saving_dialog->Show();
        }
        else {
            print "Saving database...\n";
            $currently_saving = 1;    # start saving process

            # Disable menu so save doesn't get interrupted
            $gui::menubar->entryconfigure( 1, -state => 'disabled' );
            $gui::menubar->entryconfigure( 2, -state => 'disabled' );

            # create backup dir if doesn't already exists
            make_path(BACKUP_DIR);

            # now find how many files are present
            opendir( my $dh, BACKUP_DIR )
              or die "Unable to open " . BACKUP_DIR . ": $!\n";

            # read the backup directory
            my @backup_files = grep !/^\./, readdir($dh); # exclude '.' and '..'
            closedir($dh);

            # prepend paths
            @backup_files = map { BACKUP_DIR . '/' . $_ } @backup_files;

            # now sort by modified date
            @backup_files =
              sort { ( stat $a )[9] <=> ( stat $b )[9] } @backup_files;

            # backup is maxed out, delete the oldest file
            if ( $#backup_files >= MAX_BACKUP ) {
                warn "save_database: deleting $backup_files[0]\n";
                unlink $backup_files[0]
                  or die "Unable to delete oldest file $backup_files[0] at "
                  . BACKUP_DIR
                  . ": $!\n";
            }

            # backup current database
            my $timestamp = strftime( "%m-%d-%Y_%H-%M-%S_", localtime() );
            my $database_backup =
              BACKUP_DIR . '/' . $timestamp . basename(DATABASE_FILE);
            copy( DATABASE_FILE, $database_backup )
              or die "Unable to backup current database file: $!\n"
              . "Please check if this file is being used by another program.\n";

            # open new database file
            my $csv = Text::CSV->new(
                {
                    binary   => 1,    # any text, such as line breaks in notes
                    sep_char => ','
                }
            );

            open( my $fh, '>', NEW_DATABASE_FILE )
              or die "Unable to open for writing "
              . NEW_DATABASE_FILE
              . ": $!\n"
              . "Please check if this file is being used by another program.\n";

            # start status bar at 0
            $gui::status_percent    = 0;
            $gui::status_label_text = 'Status: SAVING DATABASE';
            $gui::status_bar->idletasks();

            # increment status bar by 100 / number of rows
            my $row_count        = $gui::database_entries_listbox->index('end');
            my $status_increment = $row_count ? 100 / $row_count : 100;
            my $row              = 0;

            # write header
            $csv->say( $fh, \@{ +DATABASE_HEADER } )
              or die "Unable to write " . NEW_DATABASE_FILE . ": $!\n";

            # Write the rest of the rows from the main database MListBox
            # while updating the status bar.
            while ( my @data = $gui::database_entries_listbox->getRow($row) ) {
                $csv->say( $fh, \@data )
                  or die "Unable to write " . NEW_DATABASE_FILE . ": $!\n";

                # increment status bar
                $gui::status_percent = $gui::status_percent + $status_increment;
                $gui::status_bar->idletasks();

                $row++;
            }

            close $fh or die "Unable to write " . NEW_DATABASE_FILE . ": $!\n";

            # the new database is complete; replace the previous one with it
            move( NEW_DATABASE_FILE, DATABASE_FILE )
              or die "Unable to replace "
              . DATABASE_FILE
              . ": $!\n"
              . "Please check if this file is being used by another program.\n";

            $monitored_database->update();   # update monitoring to this version
            $currently_saving = 0;           # done saving

            $gui::menubar->entryconfigure( 1, -state => 'normal' );
            $gui::menubar->entryconfigure( 2, -state => 'normal' );

            # Done checking and adding; set status bar to done
            $gui::status_label_text = 'Status: READY';
            $gui::status_percent = 100;   # done; resolves any fraction leftover
            $gui::status_bar->idletasks();
            print "Done saving database!\n";
        }
    }
    catch    # print to log and re-raise die
    {
        print "Error occurred in save_database "
          . "while saving line: $line_number\n$_";

        # unfinished; the previous database is still in place
        unlink NEW_DATABASE_FILE;

        $currently_saving = 0;    # reset

        # restore menu
        print "Restoring menu bar.\n";
        $gui::menubar->entryconfigure( 1, -state => 'normal' );
        $gui::menubar->entryconfigure( 2, -state => 'normal' );

        die "Error occurred in save_database "
          . "while saving line: $line_number\n$_";
    };
}    # end of save_database

# save_changed_database
#
# Description:
#	Saves the database only if the file has other entries than the program.
#	Their order doesn't count: writing the same entries in another order
#	would make all other computers reload, which drops unsaved entries.
#
# Precondition:
#	The file hasn't changed since it was last read or saved.
#
# Postcondition:
#	The file has the same entries as the program.
#
# Inputs:
#	None.
#
# Outputs:
#	None.
#
sub save_changed_database {
    my $listbox = $gui::database_entries_listbox;
    my @rows = map { [ $listbox->getRow($_) ] } 0 .. $listbox->index('end') - 1;
    my ( $on_screen, $on_disk ) = map {
        join( "\n", sort map { join( "\t", @{$_} ) } @{$_} )
    } \@rows, [ read_database() ];

    save_database() if $on_screen ne $on_disk;
}    # end save_changed_database

#
# set_sub_data
#
# Description:
# 	Helper function to print_entry to set the subsitution data
#	for the html template based on whatever row of data is passed in.
#
# Precondition:
#	The user makes multiple selections in any MListBox and presses print.
#
# Postcondition:
#	The subsitution data is ready in hash to execute on html template.
#
# Inputs:
#	Array; contains the cells from a given row selecion of MListBox.
#	Hash; containing the keys of insertion for template and their
#	corresponding values to subsitute will be populated.
#
# Outputs:
#	Populated substitution.
#
# Helper function to set the sub data based on whatever
# row of data is passed in.
sub set_sub_data {
    my @row      = @{ $_[0] };
    my $sub_data = $_[1];

    try {

        #
        # Set customer data. We don't care that we're assigning
        # the same data repeatedly for customers since all customer data
        # is the same anyways and it's not worth double checking.
        #

        # last name, first name
        $sub_data->{'insert_customer_name'} = "$row[0], $row[1]";

        # address, city, state zipcode
        $sub_data->{'insert_address'} = "$row[3], $row[4], $row[5]  $row[6]";

        # phone 1 number
        $sub_data->{'insert_phone_number'} = $row[7];

        # today's date should be at top of printed slip regardless
        $sub_data->{'insert_in_date'} = $gui::now_date;

        # usual vet
        $sub_data->{'insert_veterinarian'} = $row[12];

        #
        # Now set the pet data. This data is appended to the current data
        # because there can be multiple pets on one slip. A comma is inserted
        # between each pet data set based on if there's no empty string
        #

        # pet name
        $sub_data->{'insert_pet_name'} .= ', '
          if $sub_data->{'insert_pet_name'} ne '';
        $sub_data->{'insert_pet_name'} .= uc "$row[2]";

        # shots
        $sub_data->{'insert_vaccines'} .= ', '
          if $sub_data->{'insert_vaccines'} ne '';
        $sub_data->{'insert_vaccines'} .= uc "$row[15]";

        # breed
        $sub_data->{'insert_breed'} .= ', '
          if $sub_data->{'insert_breed'} ne '';
        $sub_data->{'insert_breed'} .= uc "$row[11]";

        # DOB
        $sub_data->{'insert_dob'} .= ', ' if $sub_data->{'insert_dob'} ne '';
        $sub_data->{'insert_dob'} .= uc "$row[10]";

        # notes; just do a single space between each
        $sub_data->{'insert_notes'} .= " " if $sub_data->{'insert_notes'} ne '';
        $sub_data->{'insert_notes'} .= uc "$row[13]";

        # color
        $sub_data->{'insert_color'} .= ', '
          if $sub_data->{'insert_color'} ne '';
        $sub_data->{'insert_color'} .= uc "$row[17]";

        # sex
        $sub_data->{'insert_sex'} .= ', ' if $sub_data->{'insert_sex'} ne '';
        $sub_data->{'insert_sex'} .= uc "$row[16]";
    }
    catch { die "Error occurred in set_sub_data: $_\n"; };
}

#
# check_selection_owners
#
# Description:
#	Helper function to print_entry to ensure that the bulk of owner
#	information is the same among selections.
#
# Precondition:
#	The user makes multiple selections in any MListBox and presses print.
#
# Postcondition:
#	Error message if owner's last and first name along with address mismatch.
#
# Inputs:
#	Reference to MListBox widget that has selections.
#
# Outputs:
#	Returns 1 if there is a mismatch; 0 otherwise.
#
sub check_selection_owners {
    my $listbox_widget = $_[0];
    my $mismatch       = 0;       # 1 if mismatch found

    try {

        # dialog used for when user tries to print entries with mismatching
        # owners
        my $owner_mismatch_dialog = $gui::mw->Dialog(
            -title => 'Owners Mismatch',
            -font  => 'entries_font',
            -text  => "You must select only entries that have the "
              . "same owner information to print!",
            -buttons        => ['Ok'],
            -bitmap         => 'warning',
            -default_button => 'Ok'
        );
        $owner_mismatch_dialog->iconimage($gui::icon);

        my @data_rows;
        foreach my $row_index ( @{ $listbox_widget->curselection } ) {
            push( @data_rows, [ $listbox_widget->getRow($row_index) ] );
        }

        for my $row_index ( 0 .. $#data_rows - 1 ) {

            # if last name, first name, and address aren't the same for each
            # selection
            if (
                not @{ $data_rows[$row_index] }[ 0, 1, 3 ] ~~
                @{ $data_rows[ $row_index + 1 ] }[ 0, 1, 3 ] )
            {
                $owner_mismatch_dialog->Show();    # alert user
                $mismatch = 1;
                last;
            }
        }
    }
    catch { die "Error occurred in check_selection_owners: $_\n"; };
    return $mismatch;
}

#
# print_entry
#
# Description:
#	Prints boarding and/or groom slips for the currently selected
#	entry or entries. If multiple are selected, they must contain
#	the same owner information and will be printed on the same slip.
#	The number of copies will be based on the arrow keys next to
#	print button. If 'Groom' checkbox is checked, then a groom word
#	will be inserted in the appropriate location.
#
# Precondition:
#	The user presses the print button. This is done when a dog is
#	admitted to the Kennel. The html template for printing must also
#	exist at the specified constant path. The formatting on this can
#	be VERY touchy! The insertion words must also be present to replace
#	the correct text in the html.
#
# Postcondition:
#	Today's in date will be added to the date history for the selection.
#	The number of supplied copies will be sent to default html Windows
#	program for printing.
#
# Inputs:
#	None.
#
# Outputs:
#	Documents to print.
#
sub print_entry {
    try {

        my $owner_mismatch = 0;    # 1 if mismatching owners selected
        my $changes_made   = 0;    # 1 if any entries were updated
        my $no_selection   = 0;    # 1 if no selection was made in any MListBox
        my $new_stays;          # rows of pets that get a new stay
        my $admin_database_row; # database row of the first selected admin entry
        find_selected_row();

        # Create hash where insertion points for replacement
        # that are in the template are the keys, where the values
        # will be their replacements. Pet data is appended to empty
        # string because there can be multiple pets on one slip.
        my %sub_data = (
            'insert_customer_name' => undef,
            'insert_address'       => undef,
            'insert_in_date'       => undef,
            'insert_phone_number'  => undef,
            'insert_veterinarian'  => undef,
            'insert_vaccines'      => '',
            'insert_pet_name'      => '',
            'insert_breed'         => '',
            'insert_sex'           => '',
            'insert_color'         => '',
            'insert_dob'           => '',
            'insert_notes'         => ''
        );

        # user has unsaved data; make them save it!
        if ( unsaved_entries() == 1 ) {
            my $unsaved_dialog = $gui::mw->Dialog(
                -title   => 'Unsaved Data',
                -font    => 'entries_font',
                -text    => "You must save any unsaved data prior to printing!",
                -buttons => ['Ok'],
                -bitmap  => 'warning',
                -default_button => 'Ok'
            );
            $unsaved_dialog->iconimage($gui::icon);
            $unsaved_dialog->Show();    # just alert user and return
        }
        else {
            #
            # process database entries mlistbox selection(s)
            #
            if ( defined $gui::database_entries_listbox->curselection
                and $gui::database_entries_listbox->curselection )
            {
                # first let's check if all the owner information matches for
                # each selection.
                $owner_mismatch =
                  check_selection_owners($gui::database_entries_listbox);

                # don't proceed if there's a mismatch in selection
                if ( not $owner_mismatch ) {
                    $new_stays =
                      choose_new_stays($gui::database_entries_listbox)
                      or return;

                    foreach my $row_index (
                        @{ $gui::database_entries_listbox->curselection } )
                    {
                        my @row_data =
                          $gui::database_entries_listbox->getRow($row_index);

                        # setup data for printing
                        set_sub_data( \@row_data, \%sub_data );

                        # start a new stay today
                        if ( $new_stays->{$row_index} ) {

                            # delete user entry since we will be replacing it.
                            $gui::database_entries_listbox->delete($row_index);

                            # insert today's date into new row
                            $row_data[14] .= "; In: $gui::now_date";

                            # insert modified current entry where old one was
                            $gui::database_entries_listbox->insert( $row_index,
                                \@row_data );

                            $changes_made = 1;    # changes were made!

                            # clear selection(s) and reset to original selection
                            # index
                            $gui::database_entries_listbox->selectionClear( 0,
                                'end' );
                            $gui::database_entries_listbox->selectionSet(
                                $original_selection_index);
                        }
                    }
                }
            }

            #
            # process search entries mlistbox selection(s)
            #
            elsif ( defined $gui::search_entries_listbox->curselection
                and $gui::search_entries_listbox->curselection )
            {
                # first let's check if all the owner information matches for
                # each selection.
                # updates owner_mismatch
                $owner_mismatch =
                  check_selection_owners($gui::search_entries_listbox);

                # don't proceed if there's a mismatch in selection
                if ( not $owner_mismatch ) {
                    $new_stays = choose_new_stays($gui::search_entries_listbox)
                      or return;

                    # For those that are edited, the main database MListBox
                    # entries will need to be updated as well.
                    foreach my $row_index (
                        @{ $gui::search_entries_listbox->curselection } )
                    {
                        my @row_data =
                          $gui::search_entries_listbox->getRow($row_index);

                        # setup data for printing
                        set_sub_data( \@row_data, \%sub_data );

                        # start a new stay today
                        if ( $new_stays->{$row_index} ) {

                            # Now get the real index of the row to change in
                            # the main database MListBox.
                            my $main_database_entry_index =
                              find_database_row( \@row_data );

                            # delete user entry since we will be replacing it.
                            $gui::search_entries_listbox->delete($row_index);

                            # insert today's date into new row
                            $row_data[14] .= "; In: $gui::now_date";

                            # insert modified current entry where old one was
                            $gui::search_entries_listbox->insert( $row_index,
                                \@row_data );

                            # remove index reference at end before inseriton
                            pop @row_data;

                            # now delete and reinsert the 'real' entry in the
                            # database MListBox
                            $gui::database_entries_listbox->delete(
                                $main_database_entry_index);
                            $gui::database_entries_listbox->insert(
                                $main_database_entry_index, \@row_data );

                            $changes_made = 1;    # changes were made!

                            # clear selection(s) and reset to original selection
                            # index
                            $gui::search_entries_listbox->selectionClear( 0,
                                'end' );
                            $gui::search_entries_listbox->selectionSet(
                                $original_selection_index);
                        }
                    }
                }
            }

            # process admin entries mlistbox selection(s)
            elsif ( defined $gui::admin_entries_listbox->curselection
                and $gui::admin_entries_listbox->curselection )
            {
                # first let's check if all the owner information matches for
                # each selection.
                # updates owner_mismatch
                $owner_mismatch =
                  check_selection_owners($gui::admin_entries_listbox);

                # don't proceed if there's a mismatch in selection
                if ( not $owner_mismatch ) {
                    $new_stays = choose_new_stays($gui::admin_entries_listbox)
                      or return;

                    # find their rows in the main MListBox before changing any
                    # of them
                    my @selected_rows =
                      $gui::admin_entries_listbox->curselection;
                    my %database_rows = map {
                        $_ => find_database_row(
                            [ $gui::admin_entries_listbox->getRow($_) ] )
                    } @selected_rows;
                    $admin_database_row = $database_rows{ $selected_rows[0] };

                    foreach my $row_index (@selected_rows) {
                        my @row_data =
                          $gui::admin_entries_listbox->getRow($row_index);

                        # setup data for printing
                        set_sub_data( \@row_data, \%sub_data );

                        # start a new stay today
                        if ( $new_stays->{$row_index} ) {

                            # Change the 'real' entry in the database MListBox.
                            # The admin entries are repopulated afterwards.
                            my @new_row =
                              @row_data[ 0 .. $#{ +DATABASE_HEADER } ];
                            $new_row[14] .= "; In: $gui::now_date";
                            $gui::database_entries_listbox->delete(
                                $database_rows{$row_index} );
                            $gui::database_entries_listbox->insert(
                                $database_rows{$row_index}, \@new_row );

                            $changes_made = 1;    # changes were made!
                        }
                    }
                }
            }
            else {
                $no_selection = 1;

                my $no_selection_dialog = $gui::mw->Dialog(
                    -title   => 'No Selection',
                    -font    => 'entries_font',
                    -text    => "You must select at least one entry to print!",
                    -buttons => ['Ok'],
                    -bitmap  => 'warning',
                    -default_button => 'Ok'
                );
                $no_selection_dialog->iconimage($gui::icon);
                $no_selection_dialog->Show();    # just alert user and return
            }

            save_database() if $changes_made;   # auto-save if changes were made

            # bring user to print the slip if all owner selections match or just
            # 1 selected
            if ( not $owner_mismatch and not $no_selection ) {

                # read html file template
                open( my $read_file, '<', PRINT_TEMPLATE )
                  or die "Unable to open print template for reading "
                  . PRINT_TEMPLATE
                  . ": $!\n"
                  . "Please check if this file is being used by another "
                  . "program.\n";
                local $/;
                my $html = <$read_file>;    # read entire html file into string
                close $read_file;

                # Entries are plain text; encode anything that HTML or the
                # template's character set would change.
                s/([^ -~\n]|[&<>])/'&#' . ord ($1) . ';'/ge
                  for values %sub_data;

                # groom checkbox
                if ($gui::grooming_print) {
                    $sub_data{'insert_groom'} = 'GROOM';
                }
                else    # replace with space
                {
                    $sub_data{'insert_groom'} = '&nbsp;';
                }

                # walk checkbox
                if ($gui::walk_print) {
                    $sub_data{'insert_walk'} = 'WALK';
                }
                else {
                    $sub_data{'insert_walk'} = '&nbsp;';
                }

                # playgroup checkbox
                if ($gui::playgroup_print) {
                    $sub_data{'insert_playgroup'} = 'PLAYGROUP';
                }
                else {
                    $sub_data{'insert_playgroup'} = '&nbsp;';
                }

                # replace insertion points with content
                foreach my $key ( keys %sub_data ) {
                    $html =~ s/$key/$sub_data{$key}/g;
                }

                # now create the temp printout html
                open( my $write_file, '>', TEMP_PRINTOUT )
                  or die "Unable to open temp printout for writing "
                  . TEMP_PRINTOUT
                  . ": $!\n"
                  . "Please check if this file is being used by another "
                  . "program.\n";
                print $write_file $html;
                close $write_file;

                # open the html for printout in the browser, without waiting
                # until that is closed
                ( my $printout = abs_path(TEMP_PRINTOUT) ) =~ tr{/}{\\};
                support::open_address($printout);
            }

            # now reselect the last populated entry because it should be
            # grey'ed out if changed
            if ($changes_made) {
                populate_entries($gui::database_entries_listbox)
                  if defined $gui::database_entries_listbox->curselection;

                populate_entries($gui::search_entries_listbox)
                  if defined $gui::search_entries_listbox->curselection;

                populate_admin_listbox() if $admin_mode;

                if ( defined $admin_database_row ) {
                    $gui::admin_entries_listbox->selectionSet(
                        find_list_row(
                            $gui::admin_entries_listbox, $admin_database_row
                        )
                    );
                    populate_entries($gui::admin_entries_listbox);
                }
            }
        }
    }
    catch { die "Error occurred in print_entry: $_\n"; };
}

# # # # # # # # # # # # # # # # # #
#       admin functionality       #
# # # # # # # # # # # # # # # # # #

#
# populate_admin_listbox
#
# Description:
#	Populates the MListBox on the admin tab with entries that
#	are currently in the kennel.
#
# Precondition:
#	Admin is logged in and the tab is setup.
#
# Postcondition:
#	The MListBox on the admin tab is populated with entries
#	from the database MListBox that are in the kennel as determined
#	by last remaining in dates.
#
# Inputs:
#	None.
#
# Outputs:
#	None.
#
sub populate_admin_listbox {
    try {

        # start status bar at 0
        $gui::status_percent    = 0;
        $gui::status_label_text = 'Status: GETTING ADMIN ENTRIES';
        $gui::status_bar->idletasks();

        # increment status bar by 100 / number of rows
        my $row_count        = $gui::database_entries_listbox->index('end');
        my $status_increment = $row_count ? 100 / $row_count : 100;

        my $row = 0;

        # Clear any previous results
        $gui::admin_entries_listbox->delete( 0, 'end' );

        # Populate search MListBox based on searching for dogs that are still in
        # kennel
        while ( my @data = $gui::database_entries_listbox->getRow($row) ) {
            my $in_out_dates = $data[14];    # store cell in string

            if ( $in_out_dates ne '' )       # make sure not empty
            {
                # Now determine if the dog is still in the kennel. It's
                # possible that the dog was admitted multiple different
                # times (on different days) without having been checked out
                # yet, so for every out date where there isn't an in date,
                # create an entry in the admin panel.
                for my $stay ( get_stays($in_out_dates) ) {
                    if ( $stay->[1] eq '' ) {

                        # Create entry in admin panel with in date at end.
                        $gui::admin_entries_listbox->insert( 'end',
                            [ @data, $row, $stay->[0] ] );
                    }
                }

                # increment status bar
                $gui::status_percent = $gui::status_percent + $status_increment;
                $gui::status_bar->idletasks();

            }    # blank in/out dates cell

            $row++;    # next row

        }    # done parsing in/out dates field

        # re-pack/size non-hidden columns
        my $in_date_col =
          $gui::admin_entries_listbox->columnIndex('end');    # in date
        my $col_width = 110;
        my @repack    = (
            "0:$col_width", "1:$col_width",
            "2:$col_width", "$in_date_col:$col_width"
        );
        $gui::admin_entries_listbox->columnPack(@repack);

        # sort by last name by default
        $gui::status_label_text = 'Status: SORTING';
        $gui::admin_entries_listbox->sort( 0, 0 );

        # Done retrieving present entries; set status bar accordingly
        $gui::status_label_text = 'Status: READY';
        $gui::status_percent    = 100;    # done; resolves any fraction leftover
        $gui::status_bar->idletasks();

    }
    catch { die "Error occurred in populate_admin_listbox: $_\n"; };
}

#
# admin_setup
#
# Description:
#	Sets the appearance of the window for admin mode
#	and also sets up the admin tab.
#
# Precondition:
#	Admin logs in.
#
# Postcondition:
#	Admin tab is populated and enabled. Main window appearance
#	is colored and title bar is changed.
#
# Inputs:
#	None.
#
# Outputs:
#	None.
#
sub admin_setup {
    try {

        $admin_mode = 1;

        # enable/disable appropriate admin menu options;
        # now we're logged in
        $gui::menu_admin_login->configure( -state => 'disabled' );
        $gui::menu_admin_logout->configure( -state => 'normal' );
        $gui::menu_admin_request_save->configure( -state => 'normal' );

        # change appearance of outline and title
        $gui::mw->configure( -background => 'red' );
        $gui::title_frame->configure( -background => 'red', -borderwidth => 7 );
        $gui::time_label->configure( -background => 'green' );
        $gui::title->configure( -background => 'green' );
        $gui::title->configure( -text       => "Welcome, Brian!" );   # hey Dad!
        $gui::date_label->configure( -background => 'green' );

        # setup the admin tab
        $gui::listbox_tabs->pageconfigure( 'page2', -state => 'normal' );

        # setup admin-only delete button
        $gui::delete_entry_button->pack(
            -side   => 'left',
            -expand => 'yes',
            -fill   => 'none',
            -padx   => 5,
            -pady   => 5
        );

        # now populate the admin MListBox for setting out dates
        populate_admin_listbox();

    }
    catch { die "Error occurred in admin_setup: $_\n"; };
}

#
# generate_password
#
# Description:
#	Creates a new password hash and stores in CONFIG file
#
# Precondition:
#	The user verifies the password change with current password
#	and two duplicate new passwords for confirmation.
#
# Postcondition:
#	New password is set and stored encrypted in CONFIG file.
#
# Inputs:
#	None.
#
# Outputs:
#	None.
#
sub generate_password {
    try {

        # encrypt the password the user enters
        my $password_hash = $encryption->generate($gui::admin_password_new);

        # save encyrpted password to config file
        open( my $fh, '>', CONFIG_FILE )
          or die "Unable to open for writing "
          . CONFIG_FILE
          . ": $!\n"
          . "Please check if this file is being used by another program.\n";
        print $fh $password_hash;
        close $fh;

        # Show confirmation
        my $action_confirm = $gui::mw->Dialog(
            -font           => 'entries_font',
            -title          => 'Password Updated',
            -text           => "Your password was successfully changed!",
            -buttons        => ['Ok'],
            -default_button => 'Ok',
            -bitmap         => 'info'
        );
        $action_confirm->iconimage($gui::icon);
        $action_confirm->Show();

    }
    catch { die "Error occurred in generate_password: $_\n"; };
}

#
# validate_password
#
# Description:
#	Users current password field is validated against
#	the encrypted password stored in the CONFIG file.
#
# Precondition:
#	CONFIG file exists with encyrpted password in it.
#
# Postcondition:
#	Password is validated.
#
# Inputs:
#	None.
#
# Outputs:
#	Returns 1 for valid, 0 for invalid.
#
sub validate_password {

    # 1 if valid password detected, 0 if invalid
    my $valid_password = 0;

    try {

        # read encyrpted password from config file
        open( my $fh, '<', CONFIG_FILE )
          or die "Unable to open for reading "
          . CONFIG_FILE
          . ": $!\n"
          . "Please check if this file is being used by another program.\n";
        my $stored_hash_password = <$fh>;
        close $fh;

        if (
            $encryption->validate(
                $stored_hash_password, $gui::admin_password
            )
          )
        {
            $valid_password = 1;
        }

    }
    catch { die "Error occurred in validate_password: $_\n"; };
    return $valid_password;
}

#
# admin_login
#
# Description:
#	This function logs the user into admin mode if the
#	supplied password is valid.
#
# Precondition:
# 	User presses login from admin menu.
#
# Postcondition:
#	User is either logged in, or displayed the appropriate
#	error message or cancelled if they desire.
#
# Inputs:
#	None.
#
# Outputs:
#	None.
#
sub admin_login {
    try {

        $gui::admin_password     = '';
        $gui::admin_password_new = '';

        # Bring up login window and if the user presses
        # login, then validate the password.
        my $user_login_action = $gui::admin_login_window->Show();
        if ( defined $user_login_action and $user_login_action eq 'Login' ) {
            if ( validate_password() == 1 ) {

                # logged in success message
                my $login_success_message = $gui::mw->Dialog(
                    -font    => 'entries_font',
                    -title   => 'Login Successful',
                    -text    => "You are now successfully logged in as admin!",
                    -buttons => ['Ok'],
                    -bitmap  => 'info'
                );
                $login_success_message->iconimage($gui::icon);
                $login_success_message->Show();

                # create necessary admin section and modify GUI backgrounds
                admin_setup();
            }
            else    # invalid password message
            {
                my $invalid_password_action =
                  $gui::invalid_password_message->Show();
                if ( defined $invalid_password_action
                    and $invalid_password_action eq 'Retry' )
                {
                    admin_login();    # recall
                }
                else                  # user pressed cancel
                {
                    $gui::admin_login_window->withdraw();
                }
            }
        }

    }
    catch { die "Error occurred in admin_login: $_\n"; };
}

#
# admin_logout
#
# Description:
#	Logs admin out by resetting widgets back to their previous
#	settings and hiding the corresponding admin buttons/views.
#
# Precondition:
#	The user selects logout from the admin menu.
#
# Postcondition:
#	GUI widgets are set back to default state.
#
# Inputs:
#	None.
#
# Outputs:
#	None.
#
sub admin_logout {
    try {

        # ensure admin doesn't have unsaved data before clearing selections
        if ( clear_all_fields == 1 )    # otherwise don't do anything
        {
            $admin_mode = 0;

            # reset title bar and background colors and borders
            $gui::mw->configure( -background => $gui::default_background );
            $gui::title_frame->configure(
                -background  => $gui::default_background,
                -borderwidth => 2
            );
            $gui::time_label->configure(
                -background => $gui::default_background );
            $gui::title->configure( -background => $gui::default_background );
            $gui::title->configure( -text => "Welcome to Brian's Kennels!" );
            $gui::date_label->configure(
                -background => $gui::default_background );

            # disable admin tab and reselect locator tab
            $gui::listbox_tabs->pageconfigure( 'page2', -state => 'disabled' );
            $gui::listbox_tabs->raise('page1');

            # unpack admin-only delete button
            $gui::delete_entry_button->packForget;

            # reset menu options
            $gui::menu_admin_login->configure( -state => 'normal' );
            $gui::menu_admin_logout->configure( -state => 'disabled' );
            $gui::menu_admin_request_save->configure( -state => 'disabled' );
        }

    }
    catch { die "Error occurred in admin_logout: $_\n"; };
}

#
# admin_change_password
#
# Description:
#	Used to change the current password to a new one.
#
# Precondition:
#	The user selects change password from admin menu.
#	There is currently a valid password stored encyrpted
#	in the CONFIG file.
#
# Postcondition:
#	A dialog box for changing the password is shown and
#	the user must fill out the required fields appropriately.
#	Error messages will be used when data is not valid.
#
# Inputs:
#	None.
#
# Outputs:
#	None.
#
sub admin_change_password {
    try {

        $gui::admin_password             = '';
        $gui::admin_password_new         = '';
        $gui::admin_password_new_confirm = '';

        # Bring up login window and if the user presses
        # login, then validate the password.
        my $admin_change_password_action =
          $gui::admin_change_password_window->Show();
        if ( defined $admin_change_password_action
            and $admin_change_password_action eq 'Change' )
        {
            if ( validate_password() == 1 ) {
                if (    $gui::admin_password_new ne ''
                    and $gui::admin_password_new eq
                    $gui::admin_password_new_confirm )
                {
                    generate_password();
                }
                else    # new password is empty or both don't match
                {
                    my $non_matching_passwords_message = $gui::mw->Dialog(
                        -font  => 'entries_font',
                        -title => 'New Passwords Mismatch',
                        -text  =>
                          "Your new password can't be empty and needs to be "
                          . "confirmed by matching exactly!",
                        -buttons => [ 'Retry', 'Cancel' ],
                        -bitmap  => 'warning'
                    );
                    $non_matching_passwords_message->iconimage($gui::icon);
                    my $non_matching_passwords_confirmation =
                      $non_matching_passwords_message->Show();

                    if ( defined $non_matching_passwords_confirmation
                        and $non_matching_passwords_confirmation eq 'Retry' )
                    {
                        admin_change_password();    # recall
                    }
                    else                            # user decided to cancel
                    {
                        $gui::admin_change_password_window->withdraw();
                    }
                }
            }
            else    # invalid current password entered
            {
                my $invalid_password_action =
                  $gui::invalid_password_message->Show();
                if ( defined $invalid_password_action
                    and $invalid_password_action eq 'Retry' )
                {
                    admin_change_password();    # recall
                }
                else                            # user pressed cancel
                {
                    $gui::admin_change_password_window->withdraw();
                }
            }
        }

    }
    catch { die "Error occurred in admin_change_password: $_\n"; };
}

#
# admin_delete_entry
#
# Description:
#	Deletes the currently selected entry.
#
# Precondition:
#	The admin user hits the "Delete" button.
#
# Postcondition:
#	A confirmation dialog is displayed. If the admin
#	wants to proceed, the entry will be removed from the
#	main database MListBox.
#
# Inputs:
#	None.
#
# Outputs:
#	None.
#
sub admin_delete_entries {
    try {

        my $delete_confirm = $gui::mw->Dialog(
            -title => 'Delete All Selected Entries!',
            -font  => 'entries_font',
            -text  => "Are you sure you want to delete the currently selected "
              . "entry/entries?",
            -buttons        => [ 'Yes', 'Cancel' ],
            -bitmap         => 'warning',
            -default_button => 'Cancel'
        );
        $delete_confirm->iconimage($gui::icon);
        my $user_confirmation;    # used to confirm deletion

        if ( unsaved_entries() ) {
            my $user_unsaved_response = $gui::unsaved_data_message->Show();
            if ( not defined $user_unsaved_response
                or $user_unsaved_response eq 'Cancel' )
            {
                return;    # cancel
            }
        }

        #
        # Cycle through checking which MListBox has the selections to delete
        #

        if ( defined $gui::database_entries_listbox->curselection
            and $gui::database_entries_listbox->curselection )
        {
            $user_confirmation = $delete_confirm->Show();
            if ( defined $user_confirmation and $user_confirmation eq 'Yes' ) {

                # start status bar at 0
                $gui::status_percent    = 0;
                $gui::status_label_text = 'Status: DELETING';
                $gui::status_bar->idletasks();

                # increment status bar by 100 / number of selected rows
                my $status_increment = 100 /
                  scalar @{ $gui::database_entries_listbox->curselection };

                # store the row indices to delete
                my @rows_to_delete =
                  $gui::database_entries_listbox->curselection;

                # Start deleting selection of rows from end since
                # indices prior to deletion change as they're deleted
                for my $row_index ( reverse @rows_to_delete ) {
                    $gui::database_entries_listbox->delete($row_index);
                    print "Deleting database_entries_listbox[$row_index]\n";

                    # update status
                    $gui::status_percent =
                      $gui::status_percent + $status_increment;
                    $gui::status_bar->idletasks();
                }
            }
        }
        elsif ( defined $gui::search_entries_listbox->curselection
            and $gui::search_entries_listbox->curselection )
        {
            $user_confirmation = $delete_confirm->Show();
            if ( defined $user_confirmation and $user_confirmation eq 'Yes' ) {

                # start status bar at 0
                $gui::status_percent    = 0;
                $gui::status_label_text = 'Status: DELETING';
                $gui::status_bar->idletasks();

                # Increment status bar by 100 / (number of selected rows * 2)
                # * 2 for the rows in the original database listbox as well.
                my $status_increment = 100 / (
                    scalar @{ $gui::search_entries_listbox->curselection } *
                      2 );

                # store the row indices to delete
                my @search_rows_to_delete =
                  $gui::search_entries_listbox->curselection;

                # Start deleting selection of rows from end since
                # indices prior to deletion change as they're deleted.
                # Because of this, the main database MListBox indices
                # have to be deleted separately in reverse order.
                my @database_indices_to_delete = ();
                for my $row ( reverse @search_rows_to_delete ) {

                    # First we get the real index of the row to delete in
                    # the main database MListBox and store it for later.
                    my @search_row = $gui::search_entries_listbox->getRow($row);
                    push( @database_indices_to_delete,
                        find_database_row( \@search_row ) );

                    # delete from search MListBox as well so user can see
                    # updating
                    $gui::search_entries_listbox->delete($row);
                    print "Deleting search_entries_listbox[$row]\n";

                    # update status
                    $gui::status_percent =
                      $gui::status_percent + $status_increment;
                    $gui::status_bar->idletasks();
                }

                # sort the indexes in the main database MListBox for deletion
                @database_indices_to_delete =
                  sort { $a <=> $b } @database_indices_to_delete;

                # now delete the 'real' entries in the database MListBox
                for my $index ( reverse @database_indices_to_delete ) {
                    $gui::database_entries_listbox->delete($index);
                    print "Deleting database_entries_listbox[$index]\n";

                    # update status
                    $gui::status_percent =
                      $gui::status_percent + $status_increment;
                    $gui::status_bar->idletasks();
                }

                # Force the user back to main database page
                # because any entries within search won't be updated
                # with the new indices after the deletion phase.
                clear_search();
            }
        }    # end search entries deletion
        elsif ( defined $gui::admin_entries_listbox->curselection
            and $gui::admin_entries_listbox->curselection )
        {
            $user_confirmation = $delete_confirm->Show();
            if ( defined $user_confirmation and $user_confirmation eq 'Yes' ) {

                # start status bar at 0
                $gui::status_percent    = 0;
                $gui::status_label_text = 'Status: DELETING';
                $gui::status_bar->idletasks();

                # Increment status bar by 100 / (number of selected rows * 2)
                # * 2 for the rows in the original database listbox as well.
                my $status_increment = 100 /
                  ( scalar @{ $gui::admin_entries_listbox->curselection } * 2 );

                # store the row indices to delete
                my @admin_rows_to_delete =
                  $gui::admin_entries_listbox->curselection;

                # Start deleting selection of rows from end since
                # indices prior to deletion change as they're deleted.
                # Because of this, the main database MListBox indices
                # have to be deleted separately in reverse order.
                my @database_indices_to_delete = ();
                for my $row ( reverse @admin_rows_to_delete ) {

                    # First we get the real index of the row to delete in
                    # the main database MListBox and store it for later.
                    my @search_row = $gui::admin_entries_listbox->getRow($row);
                    push( @database_indices_to_delete,
                        find_database_row( \@search_row ) );

                    # delete admin MListBox so user can see updating
                    $gui::admin_entries_listbox->delete($row);

                    # update status
                    $gui::status_percent =
                      $gui::status_percent + $status_increment;
                    $gui::status_bar->idletasks();
                }

                # Remove duplicates since there can be duplicate entries in the
                # admin panel because of multiple in dates then sort the indexes
                # in the main database MListBox for deletion
                @database_indices_to_delete = uniq @database_indices_to_delete;
                @database_indices_to_delete =
                  sort { $a <=> $b } @database_indices_to_delete;

                # now delete the 'real' entries in the database MListBox
                for my $index ( reverse @database_indices_to_delete ) {
                    $gui::database_entries_listbox->delete($index);

                    # update status
                    $gui::status_percent =
                      $gui::status_percent + $status_increment;
                    $gui::status_bar->idletasks();
                }
            }
        }    # admin entries deletion
        else # nothing selected for delete
        {
            my $no_selection_dialog = $gui::mw->Dialog(
                -title   => 'No Selection for Deletion',
                -font    => 'entries_font',
                -text    => "You must select the entry or entries to delete!",
                -buttons => ['Ok'],
                -bitmap  => 'warning',
                -default_button => 'Ok'
            );
            $no_selection_dialog->iconimage($gui::icon);
            $no_selection_dialog->Show();
        }

        # Regardless of deletion type, admin entries need to be re-updated
        # because of all the indexes that have changed from the deletion
        # in the main database MListBox. This will also set the status to
        # ready when done.
        if ( defined $user_confirmation and $user_confirmation eq 'Yes' ) {
            populate_admin_listbox();
            save_database();

            # the user already agreed to lose unsaved data
            %original_selection = %gui::current_entries;
            clear_all_fields();
        }

    }
    catch { die "Error occurred in admin_delete_entries: $_\n"; };
}

#
# admin_set_out
#
# Description:
#	Sets the admitted entry/entries in the admin panel
#	as out of the kennel by adding out date based on
#	what date the admin has selected.
#
# Precondition:
#	The admin sets a date in the out_date_entry and selects
#	what entries in the admin panel that they would like to
#	set out.
#
# Postcondition:
#	The out date is added to the selected entries and stored
#	in the main database MListBox and removed from the admin
#	panel.
#
# Inputs:
#	None.
#
# Outputs:
#	None.
#
sub admin_set_out {
    try {

        # no out date chosen
        if ( $gui::admin_out_date eq '' ) {
            my $empty_date_dialog = $gui::mw->Dialog(
                -title          => 'No Out Date Set!',
                -font           => 'entries_font',
                -text           => "You must select an out date.",
                -buttons        => ['Ok'],
                -bitmap         => 'warning',
                -default_button => 'Ok'
            );
            $empty_date_dialog->iconimage($gui::icon);
            $empty_date_dialog->Show();
        }

        # no entries selected
        elsif ( not defined $gui::admin_entries_listbox->curselection ) {
            my $no_selection_dialog = $gui::mw->Dialog(
                -title          => 'No selection made!',
                -font           => 'entries_font',
                -text           => "You must select the entries to mark out.",
                -buttons        => ['Ok'],
                -bitmap         => 'warning',
                -default_button => 'Ok'
            );
            $no_selection_dialog->iconimage($gui::icon);
            $no_selection_dialog->Show();
        }

        # valid selection and out date chosen
        else {
            # check for unsaved data
            if ( unsaved_entries() ) {
                my $user_unsaved_response = $gui::unsaved_data_message->Show();
                if ( not defined $user_unsaved_response
                    or $user_unsaved_response eq 'Cancel' )
                {
                    return;    # cancel
                }
            }

            # start status bar at 0
            $gui::status_percent    = 0;
            $gui::status_label_text = 'Status: UPDATING OUT DATES';
            $gui::status_bar->idletasks();

            my $valid_out_date_set = 0;    # 1 if valid entry out date set

            # increment status bar by 100 / number of selected rows
            my $status_increment =
              100 / scalar @{ $gui::admin_entries_listbox->curselection };

            # store the row indices that are selected
            my @selected_rows = $gui::admin_entries_listbox->curselection;

            # find their rows in the main MListBox before changing any of them
            my %database_rows = map {
                $_ => find_database_row(
                    [ $gui::admin_entries_listbox->getRow($_) ] )
            } @selected_rows;

            # open stays that aren't selected
            my @other_stays =
              map  { [ $gui::admin_entries_listbox->getRow($_) ] }
              grep { not exists $database_rows{$_} }
              ( 0 .. $gui::admin_entries_listbox->index('end') - 1 );

            # Start processing selection of rows from end since
            # indices prior to deletion change as they're deleted
            for my $row ( reverse @selected_rows ) {
                my @row_data = $gui::admin_entries_listbox->getRow($row);

                # Let's check to make sure for each selected entry that the
                # out date to set is past the in date, otherwise that would be
                # invalid. In which case, let the admin know and continue on
                # with the other entries.

                # create time objects to compare
                ( my $in_date_text = $row_data[-1] ) =~
                  s/(\d+)$/full_year($1)/e;
                my $in_date =
                  Time::Piece->strptime( $in_date_text, '%m/%d/%Y' );
                my $chosen_date =
                  Time::Piece->strptime( $gui::admin_out_date, '%m/%d/%Y' );

                # invalid out date for this entry
                if ( $chosen_date - $in_date < 0 ) {
                    my $invalid_entry_selection = sprintf "%s, %s, %s",
                      @row_data[ 0 .. 2 ];
                    my $invalid_out_date_entry = $gui::mw->Dialog(
                        -title => 'Invalid Out Date for Selected Entry!',
                        -font  => 'entries_font',
                        -text  =>
                          "Out date must be on or after the in date for "
                          . "selected entry: "
                          . $invalid_entry_selection,
                        -buttons        => ['Ok'],
                        -bitmap         => 'warning',
                        -default_button => 'Ok'
                    );
                    $invalid_out_date_entry->iconimage($gui::icon);
                    $invalid_out_date_entry->Show();
                }

                # Out dates go with the in dates in order, so an older stay of
                # the same pet has to end first.
                elsif (
                    my $older_stay = first {
                        $_->[-2] == $row_data[-2]
                          and date_key( $_->[-1] ) < date_key( $row_data[-1] )
                    } @other_stays
                  )
                {
                    my $older_stay_dialog = $gui::mw->Dialog(
                        -title => 'Older Stay Still Open!',
                        -font  => 'entries_font',
                        -text  =>
                          "$row_data[2] ($row_data[1] $row_data[0]) is still "
                          . "checked in since $older_stay->[-1]. Please set "
                          . "the out date of that stay first.",
                        -buttons        => ['Ok'],
                        -bitmap         => 'warning',
                        -default_button => 'Ok'
                    );
                    $older_stay_dialog->iconimage($gui::icon);
                    $older_stay_dialog->Show();
                }
                else    # continue processing
                {
                    # First we add the outdate to the real row from the main
                    # MListBox that contains the database.
                    my $index_reference = $database_rows{$row};
                    my @new_row =
                      $gui::database_entries_listbox->getRow($index_reference);

                    # append out date to appropriate cell of original row
                    $new_row[14] .= "; Out: $gui::admin_out_date";

                    # delete original row and replace it with updated one
                    $gui::database_entries_listbox->delete($index_reference);
                    $gui::database_entries_listbox->insert( $index_reference,
                        \@new_row );

                    # delete from admin MListBox as well so user can see
                    # updating
                    $gui::admin_entries_listbox->delete($row);

                    $valid_out_date_set = 1;
                }

                # update status
                $gui::status_percent = $gui::status_percent + $status_increment;
                $gui::status_bar->idletasks();

            }    # processing selected rows

            # Done; force a clear on the current entries as well as
            # admin section because the entries may have changed (for
            # example if there are multiple entries of the same customer
            # because of multiple in dates).
            if ($valid_out_date_set) {

                # the user already agreed to lose unsaved data
                %original_selection = %gui::current_entries;
                clear_all_fields();
                populate_admin_listbox();
                save_database();
            }
        }

    }
    catch { die "Error occurred in admin_set_out: $_\n"; };
}

# monitor_requestees
#
# Description:
#	Recurively checks the instance files of all asked computers for changes
#	and alerts user based on the responses.
#
# Precondition:
#	The instance files have been set for monitoring.
#
# Postcondition:
#	If all computers have saved, the user is alerted and
#	the monitor_database will take over and load the changes.
#	Otherwise the user can cancel at anytime.
#
# Inputs:
# 	None.
#
# Outputs:
#	None.
#
sub monitor_requestees {
    try {

        print "Monitoring for requests.\n";
        foreach my $requestee_file ( sort keys %monitored_requestees ) {
            next if not $monitored_requestees{$requestee_file}->changed;

            print "Change of $requestee_file detected. Getting response.\n";
            open( my $fh, '<', $requestee_file )
              or die "Unable to open for reading $requestee_file: $!\n"
              . "Please check if this file is being used by another program.\n";
            my $response = <$fh>;
            close($fh);
            $monitored_requestees{$requestee_file}->update;

            if ( $response eq 'UNSAVED' ) {
                print "UNSAVED response received!\n";
                print "Waiting for SAVED response...\n";

                # alert the admin with notification window
                $gui::admin_requests_notification_label->configure(
                    -text => 'Detected unsaved work! '
                      . 'Prompting user to save. Waiting...' );
                $gui::admin_requests_notification->deiconify;
                $gui::admin_requests_notification->raise;
            }
            elsif ( $response eq 'SAVED' ) {
                print "SAVED response received!\n";
                delete $monitored_requestees{$requestee_file};
            }
            else {
                warn("Invalid response detected: $response\n");

                # alert the admin with notification window
                $gui::admin_requests_notification_label->configure(
                    -text => "Detected invalid response:\n$response" );
                $gui::admin_requests_notification->deiconify;
                $gui::admin_requests_notification->raise;
            }
        }

        if ( not %monitored_requestees )    # everyone has saved
        {
            # withdraw window
            $gui::admin_requests_notification->withdraw();

            my $success_confirmation = $gui::mw->Dialog(
                -font  => 'entries_font',
                -title => 'Save Request Successful!',
                -text  =>
                  "You will be prompted to load changes, if there are any.",
                -buttons        => ['Ok'],
                -default_button => 'Ok',
                -bitmap         => 'info'
            );
            $success_confirmation->iconimage($gui::icon);
            $success_confirmation->Show();

            # from here we leave this function and the monitor_database
            # will take care of the rest.

            $cancel_admin_request = 1;
        }

        # check for cancelling and repeat if desired
        $gui::mw->after( REPEAT_MILLISECONDS, \&monitor_requestees )
          if ( not $cancel_admin_request );
        $gui::admin_requests_notification->withdraw()
          if ($cancel_admin_request);

    }
    catch {
        $gui::admin_requests_notification->withdraw();
        die "Error occurred in monitor_requestees: $_\n";
    };
}    # end of monitor_requestees

# admin_request_save
#
# Description:
#	Checks for other running instances and requests saves from all of them.
#
# Precondition:
#	None.
#
# Postcondition:
#	The database is saved in all other running instances of program
#	and then loaded into the current one the admin is running.
#
# Inputs:
# 	None.
#
# Outputs:
#	None.
#
sub admin_request_save {
    $cancel_admin_request = 0;    # reset any previous cancels

    try {

        # gather all files in the gdrive directory and filter on instance files
        opendir( my $dh, GDRIVE_DIR )
          or die "Unable to open " . GDRIVE_DIR . ": $!\n";
        my @instance_files = grep /^running_.*\.instance$/, readdir($dh);
        closedir($dh);

        # prepend paths
        @instance_files = map { GDRIVE_DIR . '/' . $_ } @instance_files;

        # get the other current instances
        my @requestee_files = grep { $_ ne INSTANCE_FILE } @instance_files;

        if ( not @requestee_files )    # no other instances
        {
            print "No other current instances detected.\n";
            my $no_instances_dialog = $gui::mw->Dialog(
                -font           => 'entries_font',
                -title          => 'No Other Instances Running!',
                -text           => "Do you want to check again?",
                -buttons        => [ 'Check Again', 'Cancel' ],
                -default_button => 'Check Again',
                -bitmap         => 'info'
            );

            # set icon
            $no_instances_dialog->iconimage($gui::icon);
            my $user_response_recheck = $no_instances_dialog->Show();

            if ( defined $user_response_recheck
                and $user_response_recheck eq 'Check Again' )
            {
                admin_request_save();    # try checking again
            }  # otherwise if user closes or presses cancel, then don't proceed.
        }
        else {
            print "Other current instances detected: @requestee_files\n";

            %monitored_requestees = ();    # forget a cancelled request
            foreach my $requestee_file (@requestee_files) {
                open( my $fh, '>', $requestee_file )
                  or die "Unable to write to requestee instance file "
                  . $requestee_file
                  . ": $!\n"
                  . "Please check if this file is being used by another "
                  . "program.\n";
                print $fh 'SAVE_REQUEST';
                close $fh;

                # now monitor the requestee file
                $monitored_requestees{$requestee_file} =
                  File::Modified->new( files => [$requestee_file] );
            }

            print "Admin requested save!\n";

            $gui::admin_requests_notification_label->configure(
                -text => 'Requesting save from all other users...' );

            # alert the admin with notification window
            $gui::admin_requests_notification->deiconify;
            $gui::admin_requests_notification->raise;

            monitor_requestees();
        }

    }
    catch {
        $gui::admin_requests_notification->withdraw();
        die "Error occurred in admin_request_save: $_\n";
    };
}    # end of admin_request_save

1;
