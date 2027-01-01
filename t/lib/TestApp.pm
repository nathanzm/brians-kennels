# TestApp.pm: loads the real app against a throwaway folder and scripts the
# parts that would block or leave the process: dialogs and system.
package TestApp;

use strict;
use warnings;

use Display;    # virtual display

use Cwd 'abs_path';                          # absolute paths
use Exporter 'import';                       # shares the functions below
use File::Basename 'dirname';                # finds the repo from this file
use File::Path qw(make_path remove_tree);    # creates and removes folders
use File::Temp 'tempdir';                    # temporary folders
use FindBin;                                 # finds the repo's folders

our @EXPORT = qw(
  $ROOT @SYSTEM answer shown last_title clear_shown row write_db read_db load_app
  spew slurp exits rows select_row fill no_file caught
);

our ( $ROOT, @SYSTEM );
my ( @answers, @shown );

################################################################################
#                                    Setup                                     #
################################################################################

BEGIN {
    # The app finds its data folders relative to src/, so point it at a copy.
    $ROOT = tempdir( CLEANUP => 1 );
    my $repo = abs_path( dirname(__FILE__) . '/../..' );
    make_path( "$ROOT/src", "$ROOT/gdrive" );
    symlink "$repo/media", "$ROOT/media" or die "symlink: $!";
    system(
        'cp',                        "$repo/gdrive/config",
        "$repo/gdrive/template.htm", "$ROOT/gdrive"
      ) == 0
      or die 'copy failed';
    unshift @INC, "$repo/src";

    no warnings 'once';
    $FindBin::Bin = "$ROOT/src";

    *CORE::GLOBAL::system = sub { push @SYSTEM, @_; return 0 };

    # Builds the window, so it needs a display.
    require functions;
}

################################################################################
#                                  Functions                                   #
################################################################################

##
# answer
#
# Queues the replies for the next dialogs, in order. A code reference runs
# first and its return value is the reply; undef means the window was closed.
#
# Args:
#   @_ (list): replies
##
sub answer { push @answers, @_; return }

##
# shown
#
# Returns:
#   (list) the titles of the dialogs shown since clear_shown
##
sub shown {
    return map { $_->{title} } @shown;
}

##
# last_title
#
# Returns:
#   (string) the title of the last dialog shown, or ''
##
sub last_title { return @shown ? $shown[-1]{title} : '' }

##
# clear_shown
#
# Forgets the dialogs shown so far and any replies still queued.
##
sub clear_shown { @shown = (); @answers = (); return }

##
# row
#
# Builds a database row, blank except for the given columns.
#
# Args:
#   %set (hash): column index => value
#
# Returns:
#   (array ref) the 18 columns
##
sub row {
    my %set = @_;
    return [ map { $set{$_} // '' } 0 .. 17 ];
}

##
# spew
#
# Writes a file, replacing it. Its time moves on so that the app's change
# check sees it even within the same second.
#
# Args:
#   $path (string): the file
#   $text (string): its new content
##
sub spew {
    my ( $path, $text ) = @_;
    my $next = ( ( stat $path )[9] // time ) + 5;
    open my $fh, '>', $path or die "$path: $!";
    print {$fh} $text;
    close $fh or die "$path: $!";
    utime $next, $next, $path;
    return;
}

##
# slurp
#
# Args:
#   $path (string): the file
#
# Returns:
#   (string) its content
##
sub slurp {
    my ($path) = @_;
    open my $fh, '<', $path or die "$path: $!";
    local $/ = undef;
    return scalar <$fh>;
}

##
# write_db
#
# Writes the app's database file.
#
# Args:
#   @rows (list): array refs from row()
##
sub write_db {
    my @rows = @_;
    require Text::CSV;
    my $csv    = Text::CSV->new( { binary => 1 } );
    my @header = (
        'Last Name', 'First Name', 'Pet Name', 'Address',
        'City',      'State',      'Zip',      'Phone #1',
        'Phone #2',  'Phone #3',   'DOB',      'Breed',
        'Vet',       'Notes',      'In/Out',   'Shots',
        'Sex',       'Color'
    );
    my $text = '';
    for my $line ( \@header, @rows ) {
        $csv->combine( @{$line} ) or die 'bad row';
        $text .= $csv->string . "\n";
    }
    spew( "$ROOT/gdrive/database.csv", $text );
    return;
}

##
# read_db
#
# Returns:
#   (list) array refs, one per saved row, without the header
##
sub read_db {
    my $csv = Text::CSV->new( { binary => 1 } );
    open my $fh, '<', "$ROOT/gdrive/database.csv" or die $!;
    my $all = $csv->getline_all($fh);
    shift @{$all};
    return @{$all};
}

##
# load_app
#
# Reads the database, as main.pl does, and replaces the dialogs' Show with the
# scripted one.
#
# Args:
#   @rows (list): array refs from row() to start with
##
sub load_app {
    my @rows = @_;
    write_db(@rows);
    no warnings 'redefine';
    *Tk::DialogBox::Show = sub {
        my ($dialog) = @_;
        push @shown, { title => $dialog->cget('-title') };
        my $reply = shift @answers;
        return ref $reply ? $reply->($dialog) : $reply;
    };

    # Opening the slip would start a browser. Only slips are files.
    no warnings 'redefine';
    my $open = \&support::open_address;
    *support::open_address = sub {
        goto &{$open} if $_[0] !~ /[.]htm\z/;
        push @SYSTEM, @_;
        return;
    };
    functions::initialize_database();
    $gui::splash_screen->Destroy;
    return;
}

##
# exits
#
# Args:
#   $code (code ref): what to run
#
# Returns:
#   (bool) true if it tried to exit the program
##
sub exits {
    my ($code) = @_;
    return caught($code) =~ /^_TK_EXIT_/;    # how Tk's own exit unwinds
}

##
# caught
#
# Args:
#   $code (code ref): what to run
#
# Returns:
#   (string) the error it died with, or ''
##
sub caught {
    my ($code) = @_;
    return eval { $code->(); 1 } ? '' : $@;
}

##
# rows
#
# Args:
#   $listbox (widget): one of the app's lists
#
# Returns:
#   (list) array refs of its rows, in display order
##
sub rows {
    my ($listbox) = @_;
    return map { [ $listbox->getRow($_) ] } 0 .. $listbox->index('end') - 1;
}

##
# select_row
#
# Selects rows the way a click does, and loads them into the form.
#
# Args:
#   $listbox (widget): one of the app's lists
#   @index (list): row numbers
##
sub select_row {
    my ( $listbox, @index ) = @_;
    $listbox->selectionClear( 0, 'end' );
    $listbox->selectionSet($_) for @index;
    functions::populate_entries($listbox);
    return;
}

##
# fill
#
# Types values into the form.
#
# Args:
#   %set (hash): lowercase field name => value
##
sub fill {
    my %set = @_;
    $gui::current_entries{$_} = $set{$_} for keys %set;
    $gui::notes_entry->Contents( $set{notes} ) if defined $set{notes};
    return;
}

##
# no_file
#
# Runs code while a path is a folder, so opening it for writing or removing
# it as a file fails, then puts the original back.
#
# Args:
#   $path (string): the file to block
#   $code (code ref): what to run
#
# Returns:
#   (string) the error the code died with, or ''
##
sub no_file {
    my ( $path, $code ) = @_;
    my $kept = -e $path;
    if ($kept) { rename $path, "$path.kept" or die "$path: $!" }
    make_path("$path/in");
    my $error = caught($code);
    remove_tree($path);
    if ($kept) { rename "$path.kept", $path or die "$path: $!" }
    return $error;
}

END {
    # Tk aborts if its windows outlive the interpreter. Closing the tabs calls
    # the app on lists that are already gone, so turn that off first.
    # A test may have closed the program already.
    if ( Tk::Exists($gui::mw) ) {
        $gui::listbox_tabs->pageconfigure( $_, -raisecmd => sub { } )
          for qw(page1 page2);
        $gui::mw->destroy;
    }
}

1;
