# support.pm: the Help menu's windows, and the support file that the user can
# email to the developer.
package support;

use strict;
use warnings;

use gui;        # the window that the dialogs belong to
use updates;    # the version, the last check and starting programs

use crypto;               # encrypts the support file
use FindBin;              # finds the program's own folder
use IO::Compress::Zip;    # zips the support file in memory
use POSIX 'strftime';     # formats dates and times
use Tk::DialogBox;        # the About and Contact Support windows
use Tk::ROText;           # shows the release notes

# the desktop's folder; only Windows has this module
eval { require Win32 };

# # # # # # # # #
#   Constants   #
# # # # # # # # #

# the address for help, also used by the update messages
use constant ADDRESS => 'support@nathanzmorse.com';

# The names of support files, and how long one is kept.
use constant FILE_NAME => qr{
    \ABrians-Kennels-Support-\d{4}-\d\d-\d\d-\d{6}\.cms\z
}xa;
use constant KEEP_SECONDS => 24 * 60 * 60;

# # # # # # # # #
#   Variables   #
# # # # # # # # #

# Where support files are saved.
our $folder = desktop_folder();

# # # # # # # # #
#   Functions   #
# # # # # # # # #

# Helper function used for finding the Windows desktop. Returns its folder,
# or the home folder if there's none.
sub desktop_folder {
    defined &Win32::GetFolderPath or return $ENV{HOME};
    return Win32::GetFolderPath( Win32::CSIDL_DESKTOPDIRECTORY() )
      || $ENV{USERPROFILE};
}

# show_about
#
# Description:
#	Shows the version, its release notes and when an update check last
#	worked.
#
# Precondition:
#	The main window exists.
#
# Postcondition:
#	The window is closed again. If the release notes can't be read, it
#	says so, and the reason is logged.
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

    my $notes = eval { read_file("$FindBin::Bin/release_notes.txt") };
    if ( defined $notes ) {
        my $field = $dialog->Subwidget('top')->Scrolled(
            'ROText',
            -scrollbars => 'oe',
            -font       => 'entries_font',
            -width      => 90,
            -height     => 15,
            -wrap       => 'word'
        )->pack( -fill => 'both', -expand => 1, -padx => 10, -pady => 5 );
        $field->insert( 'end', $notes );
    }
    else {
        print "The release notes can't be read: $@";
        add_text( $dialog, "The release notes can't be shown." );
    }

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
            'Email Support saves a support file on your desktop and opens a '
          . 'new email. Drag the file into the email, describe the problem '
          . 'and send it.' );
    add_text( $dialog,
            "The file holds all customer records and the program's logs, with "
          . "names, addresses and phone numbers. It's encrypted, so only the "
          . 'developer can open it. The program deletes it from your desktop '
          . 'after a day.' );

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

# Helper function used for adding a paragraph to such a window.
sub add_text {
    my ( $dialog, $text ) = @_;
    $dialog->add(
        'Label',
        -text       => $text,
        -font       => 'entries_font',
        -wraplength => 600,
        -justify    => 'left'
    )->pack( -anchor => 'w', -padx => 10, -pady => 5 );
    return;
}

# Helper function used for the About window. Returns a sentence about when
# an update check last worked.
sub last_check {
    my $time = $updates::last_success;
    defined $time
      or return 'No update check has worked since the program was opened.';

    my @then = localtime $time;
    my $day =
      strftime( '%Y%m%d', @then ) eq strftime( '%Y%m%d', localtime )
      ? 'today'
      : strftime( '%B', @then ) . " $then[3]";
    return sprintf 'Last checked for updates: %s, %d:%02d', $day, @then[ 2, 1 ];
}

# email_support
#
# Description:
#	Saves a support file, shows it in its folder and opens a new email.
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

    # explorer.exe only understands backslashes. Its exit code means nothing.
    ( my $path = $file ) =~ tr{/}{\\};
    my $windows = $ENV{SystemRoot} // '';
    updates::run( 1, sub { }, "$windows/explorer.exe", '/select,', $path );

    my $subject = "Brian's Kennels " . updates::VERSION() . ': help';
    my $body    = 'Please drag the support file from your desktop into this '
      . 'email, and describe the problem here:';
    updates::run(
        1,
        sub { },
        "$windows/System32/rundll32.exe",
        'url.dll,FileProtocolHandler',
        'mailto:'
          . ADDRESS
          . '?subject='
          . encode($subject)
          . '&body='
          . encode($body)
    );
    return;
}    # end email_support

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
    my $data = read_file("$FindBin::Bin/../gdrive/database.csv");
    my $zip;
    my $writer = IO::Compress::Zip->new( \$zip, Name => 'database.csv' );
    $writer->write($data);

    my $logs = "$FindBin::Bin/../log";
    my @names;
    if ( opendir my $dir, $logs ) {
        @names = grep { -f "$logs/$_" } readdir $dir;
    }
    for my $name ( sort @names ) {
        $data = read_file("$logs/$name");
        $writer->newStream( Name => "log/$name" );
        $writer->write($data);
    }
    $writer->close;

    my $file = "$folder/Brians-Kennels-Support-"
      . strftime( '%Y-%m-%d-%H%M%S.cms', localtime );
    crypto::encrypt( $zip, $file );
    return $file;
}    # end create_file

# Helper function used for the support file and the release notes. Returns a
# file's bytes, and dies if it can't be opened or read.
sub read_file {
    my ($path) = @_;
    open my $fh, '<:raw', $path or die "$path: $!\n";
    local $/ = undef;
    my $bytes = <$fh>;

    # A failed read only shows when the file is closed.
    close $fh or die "$path: $!\n";
    return $bytes;
}

# delete_old_files
#
# Description:
#	Deletes support files that are more than a day old.
#
# Precondition:
#	None.
#
# Postcondition:
#	Only files with a support file's name are deleted. Failures are only
#	logged.
#
# Inputs:
#	None.
#
# Outputs:
#	None.
#
sub delete_old_files {
    my @names;
    if ( opendir my $dir, $folder ) {
        @names = grep { $_ =~ FILE_NAME } readdir $dir;
    }
    else {
        print "$folder can't be searched for old support files: $!\n";
    }

    for my $name (@names) {
        my $file    = "$folder/$name";
        my $changed = ( lstat $file )[9];
        next if !-f _ || time - $changed <= KEEP_SECONDS;
        unlink $file or print "$file can't be deleted: $!\n";
    }
    return;
}    # end delete_old_files

1;
