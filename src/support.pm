# support.pm: the Help menu's windows, and the support file that the user can
# email to the developer.
package support;

use strict;
use warnings;

use gui;        # the window that the dialogs belong to
use updates;    # the version, the last check and starting programs

use crypto;               # reads files and encrypts the support file
use Cwd 'abs_path';       # gives Explorer a plain path
use FindBin;              # finds the program's own folder
use IO::Compress::Zip;    # zips the support file in memory
use POSIX 'strftime';     # formats dates and times
use Tk::DialogBox;        # the About and Contact Support windows

# # # # # # # # #
#   Constants   #
# # # # # # # # #

# the address for help, also used by the update messages
use constant ADDRESS => 'support@nathanzmorse.com';

# Gmail's page for the link of an email, which follows encoded
use constant NEW_EMAIL => 'https://mail.google.com/mail/?extsrc=mailto&url=';

# the installed version's page on GitHub, with its release notes
use constant RELEASE_NOTES =>
  'https://github.com/nathanzm/brians-kennels/releases/tag/v';

# how long a support file is kept
use constant KEEP_SECONDS => 24 * 60 * 60;

# # # # # # # # #
#   Variables   #
# # # # # # # # #

# Where support files are saved. Nothing else is in this folder.
our $folder = "$FindBin::Bin/../support";

# # # # # # # # #
#   Functions   #
# # # # # # # # #

# show_about
#
# Description:
#	Shows the version, a link to its release notes and when an update
#	check last worked.
#
# Precondition:
#	The main window exists.
#
# Postcondition:
#	The window is closed again.
#
# Inputs:
#	None.
#
# Outputs:
#	None.
#
sub show_about {
    my $dialog = window( 'About', 'Ok' );
    add_text( $dialog, "Brian's Kennels " . updates::VERSION() );

    # A label that looks and works like a link.
    my $link = add_text( $dialog, "What's new in this version" );
    $link->configure( -foreground => 'blue', -cursor => 'hand2' );
    $link->bind( '<Button-1>',
        sub { open_address( RELEASE_NOTES . updates::VERSION() ) } );

    add_text( $dialog, last_check() );
    $dialog->Show;
    $dialog->destroy;
    return;
}    # end show_about

# show_contact
#
# Description:
#	Shows how to reach the developer, and sends a support file if the
#	user wants.
#
# Precondition:
#	The main window exists.
#
# Postcondition:
#	The window is closed again.
#
# Inputs:
#	None.
#
# Outputs:
#	None.
#
sub show_contact {
    my $dialog = window( 'Contact Support', 'Email Support', 'Close' );
    add_text( $dialog,
            'Email Support creates a support file and opens a new email. Drag '
          . 'the file into the email, describe the problem and send it. If no '
          . 'email opens, write to the address below.' );
    add_text( $dialog,
            "The file holds all customer records and logs. It's encrypted, so "
          . "only the developer can open it, and it's deleted after a day." );

    my $address = ADDRESS;
    $dialog->add(
        'Entry',
        -textvariable       => \$address,
        -state              => 'readonly',
        -readonlybackground => 'white',
        -font               => 'entries_font',
        -width              => length $address,
        -justify            => 'center'
    )->pack( -padx => 10, -pady => 5 );

    my $answer = $dialog->Show // '';
    $dialog->destroy;
    email_support() if $answer eq 'Email Support';
    return;
}    # end show_contact

# Helper function used for the Help menu's windows. Returns one with the
# title and buttons, the default one first, that isn't shown yet.
sub window {
    my ( $title, @buttons ) = @_;
    my $dialog = $gui::mw->DialogBox(
        -title          => $title,
        -buttons        => \@buttons,
        -default_button => $buttons[0]
    );
    $dialog->iconimage($gui::icon);
    return $dialog;
}

# Helper function used for adding a paragraph to such a window. Returns its
# widget.
sub add_text {
    my ( $dialog, $text ) = @_;
    return $dialog->add(
        'Label',
        -text       => $text,
        -font       => 'entries_font',
        -wraplength => 600,
        -justify    => 'left'
    )->pack( -anchor => 'w', -padx => 10, -pady => 5 );
}

# Helper function used for the About window. Returns a sentence about when
# an update check last worked.
sub last_check {
    my $time = $updates::last_success;
    defined $time
      or return 'No update check has worked since the program was opened.';

    # the same formats as the date and clock in the main window
    my $day = strftime( '%m/%d/%Y', localtime $time );
    $day = 'today' if $day eq strftime( '%m/%d/%Y', localtime );
    return "Last checked for updates: $day at "
      . strftime( '%I:%M %p', localtime $time );
}

# email_support
#
# Description:
#	Saves a support file, shows it in its folder and opens a new email in
#	Gmail.
#
# Precondition:
#	The main window exists.
#
# Postcondition:
#	If the file can't be created, the user is told and the reason is
#	logged. A folder or email that can't be opened is only logged.
#
# Inputs:
#	None.
#
# Outputs:
#	None.
#
sub email_support {
    my $file = eval { create_file() };
    if ( !defined $file ) {
        print "The support file couldn't be created: $@";
        updates::ask(
            'Support File Failed',
            "The support file couldn't be created. Please write to "
              . ADDRESS
              . ' and describe the problem.',
            'warning',
            'Ok'
        );
        return;
    }

    # explorer.exe needs a plain path with backslashes, in quotes of its own.
    # Its exit code means nothing.
    ( my $path = abs_path($file) ) =~ tr{/}{\\};
    updates::run( 1, sub { }, ( $ENV{SystemRoot} // '' ) . '/explorer.exe',
        qq{/select,"$path"} );

    my $subject = "Brian's Kennels " . updates::VERSION() . ': help';
    my $body = 'Please drag the support file from the folder that opened into '
      . 'this email, and describe the problem here:';
    my $link =
        'mailto:'
      . ADDRESS
      . '?subject='
      . encode($subject)
      . '&body='
      . encode($body);
    open_address( NEW_EMAIL . encode($link) );
    return;
}    # end email_support

# Helper function used for links, emails and slips. Opens an address or a file
# in the user's browser.
sub open_address {
    my ($address) = @_;
    updates::run( 1, sub { },
        ( $ENV{SystemRoot} // '' ) . '/System32/rundll32.exe',
        'url.dll,FileProtocolHandler', $address );
    return;
}

# Helper function used for the email's address. Returns ASCII text
# percent-encoded.
sub encode {
    my ($text) = @_;
    $text =~ s/([^A-Za-z0-9._~-])/sprintf '%%%02X', ord $1/ge;
    return $text;
}

# create_file
#
# Description:
#	Saves the records and logs as an encrypted zip. The zip is only in
#	memory until it's encrypted. Nothing else goes in, so never the admin
#	password.
#
# Precondition:
#	The database file exists.
#
# Postcondition:
#	A new support file is in the folder. Dies if it can't be created; no
#	file is left then.
#
# Inputs:
#	None.
#
# Outputs:
#	Returns the path of the new file.
#
sub create_file {
    my $data = crypto::read_bytes("$FindBin::Bin/../gdrive/database.csv");
    my $zip;
    my $writer = IO::Compress::Zip->new( \$zip, Name => 'database.csv' );
    $writer->write($data);

    my $logs = "$FindBin::Bin/../log";
    my @names;
    if ( opendir my $dir, $logs ) {
        @names = grep { -f "$logs/$_" } readdir $dir;
    }
    for my $name ( sort @names ) {
        $data = crypto::read_bytes("$logs/$name");
        $writer->newStream( Name => "log/$name" );
        $writer->write($data);
    }
    $writer->close;

    mkdir $folder;    # stays if it's there already
    my $file = "$folder/Brians-Kennels-Support-"
      . strftime( '%Y-%m-%d-%H%M%S.cms', localtime );
    crypto::encrypt( $zip, $file );
    return $file;
}    # end create_file

# delete_old_files
#
# Description:
#	Deletes support files that are more than a day old.
#
# Precondition:
#	None.
#
# Postcondition:
#	Failures are only logged.
#
# Inputs:
#	None.
#
# Outputs:
#	None.
#
sub delete_old_files {

    # The folder is missing until the first support file is made.
    opendir my $dir, $folder or return;
    for my $name ( readdir $dir ) {
        my $file    = "$folder/$name";
        my $changed = ( lstat $file )[9];
        next if !-f _ || time - $changed <= KEEP_SECONDS;
        unlink $file or print "$file can't be deleted: $!\n";
    }
    return;
}    # end delete_old_files

1;
