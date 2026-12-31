# updates.pm: looks for a newer version on GitHub, and downloads and installs
# it. Everything from GitHub is untrusted until its signature has been checked.
package updates;

use strict;
use warnings;

use functions;    # unsaved changes and running saves
use gui;          # the window that the messages belong to
use support;      # the support address and old support files

use crypto;             # checks the signature
use File::Spec;         # the temporary folder and the null device
use IPC::Open3;         # starts a program without a shell
use JSON::PP ();        # reads GitHub's answer
use POSIX 'WNOHANG';    # looks whether a program ended without waiting for it
use Tk::Dialog;         # message boxes
use Tk::ProgressBar;    # progress of the download
use version;            # compares version numbers

# # # # # # # # #
#   Constants   #
# # # # # # # # #

# The installed version; the same as MyAppVersion in the setup's script.
use constant VERSION => '1.2';

# where GitHub tells the latest release, and where its files are
use constant LATEST_RELEASE =>
  'https://api.github.com/repos/nathanzm/brians-kennels/releases/latest';
use constant DOWNLOADS =>
  'https://github.com/nathanzm/brians-kennels/releases/download';

# How often to check for an update, to look whether it can be offered, and to
# look whether a program ended.
use constant CHECK_MILLISECONDS => 3_600_000;
use constant OFFER_MILLISECONDS => 2000;
use constant ENDED_MILLISECONDS => 500;

# How long after a key press nothing is offered, because Enter would accept it.
use constant KEY_SECONDS => 3;

# # # # # # # # #
#   Variables   #
# # # # # # # # #

# The curl that comes with Windows, and the folder for downloads.
our $curl   = ( $ENV{SystemRoot} // '' ) . '/System32/curl.exe';
our $folder = File::Spec->tmpdir . '/brians-kennels-update';

our $last_success;    # time of the last check with a usable answer

my $busy     = 0;     # 1 from the start of a check to the end of its update
my $last_key = 0;     # time of the last key press
my $curl_pid;         # process ID of curl while it runs

# 1 if the user agreed to an offer that was too old, until it's looked up again
my $agreed_late = 0;

# # # # # # # # #
#   Functions   #
# # # # # # # # #

# check
#
# Description:
#	Looks for an update now and every hour, and deletes old support files.
#
# Caveats:
#	Looking for an update is skipped while an earlier check or its
#	update is still going on.
#
# Precondition:
#	The main window exists.
#
# Postcondition:
#	The next check is planned, and key presses are noted.
#
# Inputs:
#	None.
#
# Outputs:
#	None.
#
sub check {
    $gui::mw->after( CHECK_MILLISECONDS, \&check );

    # Keys that already do something in every widget, such as Tab, are missed.
    $gui::mw->bind( 'all', '<KeyPress>', sub { $last_key = time } );
    support::delete_old_files();
    ask_github() if !$busy;
    return;
}    # end check

# ask_github
#
# Description:
#	Asks GitHub for the latest release in the background.
#
# Precondition:
#	No other check or update is going on.
#
# Postcondition:
#	finish_check runs once curl ended.
#
# Inputs:
#	None.
#
# Outputs:
#	None.
#
sub ask_github {
    $busy = 1;
    print "Checking for an update.\n";
    empty_folder();
    my $file = "$folder/latest.json";
    fetch(
        $file, LATEST_RELEASE,
        sub { finish_check( $file, @_ ) },
        qw(--max-time 30 --max-filesize 1000000)
    );
    return;
}    # end ask_github

# finish_check
#
# Description:
#	Offers the release that a check found, if it's an update.
#
# Caveats:
#	The log mustn't call a failed check an error, because it's normal
#	without an internet connection.
#
# Precondition:
#	curl has ended.
#
# Postcondition:
#	The result is logged, and the time of a check that worked is kept. If
#	the user already agreed to an update and there's none, they're told.
#
# Inputs:
#	String path of the file with GitHub's answer.
#	Integer exit code of curl.
#
# Outputs:
#	None.
#
sub finish_check {
    my ( $file, $code ) = @_;
    my $release =
      $code == 0 && eval { read_release( crypto::read_bytes($file) ) };
    if ($release) {
        $last_success = time;
        print "The latest version is $release->{version}.\n";
        return offer($release) if is_newer( $release->{version} );
    }
    else {
        print "The check got no usable answer.\n";
    }
    report_failure() if $agreed_late;
    $agreed_late = 0;
    $busy        = 0;
    return;
}    # end finish_check

# read_release
#
# Description:
#	Reads the version from GitHub's answer, and whether the release has
#	the files that an update needs. Nothing else in it is used.
#
# Precondition:
#	None.
#
# Postcondition:
#	Dies if it isn't an answer about a release with a version number.
#
# Inputs:
#	String of GitHub's answer, as bytes.
#
# Outputs:
#	Returns a reference to a hash with the version, the size of the
#	setup in bytes (undef if it's unknown) and complete, which is true if
#	there's a setup and a signature.
#
sub read_release {
    my ($json) = @_;
    my $answer = eval { JSON::PP->new->utf8->decode($json) };
    ref($answer) eq 'HASH'
      && ( $answer->{tag_name} // '' ) =~
      /^v([0-9]{1,4}(?:\.[0-9]{1,4}){1,2})\z/
      or die "not a release\n";
    my $version = $1;

    # Without a list of files, there are none.
    my @files = eval { @{ $answer->{assets} } };
    my %size  = map { ( $_->{name} // '' ) => $_->{size} // '' }
      grep { ref($_) eq 'HASH' } @files;
    my $setup = setup_name($version);
    my ($size) = ( $size{$setup} // '' ) =~ /^([1-9][0-9]*)\z/;
    return {
        version  => $version,
        size     => $size,
        complete => defined $size && exists $size{"$setup.sig"},
    };
}    # end read_release

# Helper function used for comparing versions such as 1.3 or 1.2.1. Returns
# true if the given one is newer than the installed one.
sub is_newer {
    my ($version) = @_;
    return version->parse("v$version") > version->parse( 'v' . VERSION );
}

# Helper function that returns the name of a version's setup, which its
# signature is also made for.
sub setup_name {
    my ($version) = @_;
    return "Brians-Kennels-Setup-$version.exe";
}

# Helper function used for offers. Returns true if the last answer from GitHub
# is so old that the release may have been withdrawn.
sub is_outdated {
    return time - $last_success >= CHECK_MILLISECONDS / 1000;
}

# offer
#
# Description:
#	Offers an update, or warns about one without a setup or signature, as
#	soon as that doesn't disturb the user. Then it installs the update if
#	the user agrees.
#
# Caveats:
#	If that takes too long, GitHub is asked again instead.
#
# Precondition:
#	The release is newer than the installed version, and comes from the
#	last answer.
#
# Postcondition:
#	If the user is busy or can't see the window, this function is repeated
#	later. Otherwise the next check can start, unless the update closed
#	the program.
#
# Inputs:
#	Reference to a hash from read_release.
#
# Outputs:
#	None.
#
sub offer {
    my ($release) = @_;

    # An open message has the grab.
    if (   $functions::currently_saving
        || $gui::mw->grabCurrent
        || !$gui::mw->viewable
        || time - $last_key <= KEY_SECONDS
        || functions::unsaved_entries() )
    {
        $gui::mw->after( OFFER_MILLISECONDS, sub { offer($release) } );
        return;
    }
    return ask_github() if is_outdated();

    # Keep clicks and keys away from the form between two messages, too. The
    # update goes on if the grab fails.
    my $focus = $gui::mw->focusLastfor;
    $gui::mw->focus;
    eval { $gui::title_frame->grab };
    $agreed_late = 0;

    my $version = $release->{version};
    if ( !$release->{complete} ) {
        print "Version $version lacks its setup or its signature.\n";
        warn_unsafe($version);
    }
    else {
        print "Offering version $version.\n";
        my $answer = ask(
            'Update Available',
            "Version $version of Brian's Kennels is ready. Updates fix "
              . 'problems that can affect your records, so please update now. '
              . 'It takes a few minutes, and your records and settings are '
              . "kept.\n\nWhen Windows asks whether to allow an app from an "
              . 'unknown publisher, choose Yes. It may also ask for an '
              . "administrator's password.",
            'info',
            'Update Now',
            'Later'
        );
        print "The user's answer: $answer\n";
        if ( $answer eq 'Update Now' ) {
            $agreed_late = is_outdated();
            download($release) if !$agreed_late;
        }
    }

    $gui::title_frame->grabRelease;
    $focus->focus;
    $busy = 0;
    ask_github() if $agreed_late;
    return;
}    # end offer

# download
#
# Description:
#	Downloads an update while the user can only cancel, and installs it.
#
# Precondition:
#	The release has a setup and a signature.
#
# Postcondition:
#	If it returns, the update wasn't installed and the downloaded files
#	are deleted.
#
# Inputs:
#	Reference to a hash from read_release.
#
# Outputs:
#	None.
#
sub download {
    my ($release) = @_;
    my $version   = $release->{version};
    my $name      = setup_name($version);
    my $setup     = "$folder/$name";
    my $url       = DOWNLOADS . "/v$version/$name";
    my @limits    = qw(--connect-timeout 30 --speed-limit 1 --speed-time 60
      --max-filesize 300000000);
    print "Downloading version $version.\n";

    my $percent = 0;
    my $dialog  = message(
        'Updating',
        "Downloading version $version. "
          . 'The program closes and opens again by itself.',
        'info',
        'Cancel'
    );
    $dialog->add(
        'ProgressBar',
        -colors   => [ 0, 'green' ],
        -gap      => 0,                # continuous bar
        -variable => \$percent
    )->pack(
        -side   => 'bottom',
        -fill   => 'x',
        -padx   => 5,
        -pady   => 5,
        -before => $dialog->Subwidget('bitmap')
    );

    my $code;    # set once the downloads ended
    fetch(
        "$setup.sig",
        "$url.sig",
        sub {
            my ($failed) = @_;
            if ($failed) {
                $code = $failed;
            }
            else {
                fetch( $setup, $url, sub { ($code) = @_ }, @limits );
            }
        },
        @limits
    );
    my $ended = show_until(
        $dialog,
        sub {
            $percent = 100 * ( -s $setup // 0 ) / $release->{size};
            return defined $code;
        }
    );

    if ( !$ended ) {
        print "The user cancelled the download.\n";
        stop();
    }
    elsif ( $code || ( -s $setup // 0 ) != $release->{size} ) {
        print "The download isn't complete.\n";
        report_failure();
    }
    else {
        install($setup);
    }
    return;
}    # end download

# install
#
# Description:
#	Starts a downloaded setup if its signature is valid. The user can't
#	change anything until the setup closes the program.
#
# Precondition:
#	The setup is downloaded, and its signature is next to it, with .sig
#	at the end.
#
# Postcondition:
#	It only returns if the update didn't work and the user was told, or
#	if the user refused to close the program because of unsaved changes.
#
# Inputs:
#	String path of the setup.
#
# Outputs:
#	None.
#
sub install {
    my ($setup) = @_;
    my ( $name, $version ) = $setup =~ m{([^/]+-([0-9.]+)\.exe)\z};
    if ( !crypto::signature_ok( $setup, $name ) ) {
        print "The signature of $name isn't valid.\n";
        warn_unsafe($version);
        return;
    }

    print "The signature of $name is valid. Starting it.\n";
    my $code;    # set once the setup ended
    run( 1, sub { ($code) = @_ }, $setup, qw(/SILENT /NOCANCEL /NORESTART) );
    my $dialog = message(
        'Updating',
        "Installing version $version. "
          . 'The program closes and opens again by itself.',
        'info',
        'Ok'
    );

    # Exit needs a button, but the user must not have one. Closing the message
    # presses the button, which does nothing while it's disabled.
    $dialog->Subwidget('B_Ok')->configure( -state => 'disabled' );
    $dialog->Subwidget('bottom')->packForget;
    show_until( $dialog, sub { return defined $code } ) or return;

    print "The setup ended with code $code.\n";
    report_failure();
    return;
}    # end install

# stop
#
# Description:
#	Ends curl if it's running, and deletes the folder for downloads. A
#	running setup goes on, and is deleted by the next check.
#
# Precondition:
#	None.
#
# Postcondition:
#	Nothing is left of the downloads, except a running setup. The
#	program's exit code is unchanged.
#
# Inputs:
#	None.
#
# Outputs:
#	None.
#
sub stop {
    if ($curl_pid) {
        print "Stopping curl.\n";
        local $? = 0;            # the program's exit code while it closes
        kill 'KILL', $curl_pid;
        waitpid $curl_pid, 0;    # its files can't be deleted before it ended
        undef $curl_pid;
    }
    empty_folder();
    rmdir $folder;
    return;
}    # end stop

# fetch
#
# Description:
#	Downloads a file from GitHub in the background.
#
# Precondition:
#	No other download is running.
#
# Postcondition:
#	The code is called once with curl's exit code when curl ended.
#
# Inputs:
#	String path of the file to write.
#	String address of the file.
#	Reference to the code to call.
#	List of curl's options for the time and size it may take.
#
# Outputs:
#	None.
#
sub fetch {
    my ( $file, $url, $done, @limits ) = @_;
    $curl_pid = run(
        0,
        sub {
            my ($code) = @_;
            print "$url: curl ended with code $code.\n";
            undef $curl_pid;
            $done->($code);
        },
        $curl,
        qw(-q --silent --fail --location --proto =https --proto-redir =https),
        @limits,
        qw(--user-agent Brians-Kennels --output),
        $file,
        $url
    );
    return;
}    # end fetch

# run
#
# Description:
#	Starts a program in the background, without a shell.
#
# Precondition:
#	The main window exists.
#
# Postcondition:
#	The code is called once with the exit code when the program ended, or
#	with another code than 0 if it can't start.
#
# Inputs:
#	Boolean; 0 to hide the program's window, 1 to show it. Windows only.
#	Reference to the code to call.
#	List of the program's full path and its arguments.
#
# Outputs:
#	Returns the program's process ID, or undef if it can't start.
#
sub run {
    my ( $show, $done, @command ) = @_;

    # Without an argument, the default comes back, which opening the slip needs.
    my $show_window =
      defined &Win32::SetChildShowWindow
      ? \&Win32::SetChildShowWindow
      : sub { };
    $show_window->($show);
    my $pid = eval {

        # Perl on Windows looks for a missing program with the shell.
        -f $command[0] or die "no such program\n";
        open my $in, '<', File::Spec->devnull;
        open3( '<&' . fileno($in), '>&STDOUT', '>&STDERR', @command );
    };
    $show_window->();

    if ($pid) {
        $gui::mw->after( ENDED_MILLISECONDS, sub { wait_for( $pid, $done ) } );
    }
    else {
        print "$command[0] can't be started.\n";
        $gui::mw->after( ENDED_MILLISECONDS, sub { $done->(255) } );
    }
    return $pid;
}    # end run

# wait_for
#
# Description:
#	Looks whether a program ended, and looks again later if it didn't.
#
# Precondition:
#	The program was started by run.
#
# Postcondition:
#	The code is called once with the exit code when the program ended.
#
# Inputs:
#	Integer process ID of the program.
#	Reference to the code to call.
#
# Outputs:
#	None.
#
sub wait_for {
    my ( $pid, $done ) = @_;
    if ( waitpid( $pid, WNOHANG ) == 0 ) {
        $gui::mw->after( ENDED_MILLISECONDS, sub { wait_for( $pid, $done ) } );
        return;
    }

    # A killed program has the exit code 0, but $? tells. $? is -1 if there's no
    # such program, so that's a failure, too.
    $done->( ( $? >> 8 & 255 ) || $? );
    return;
}    # end wait_for

# Helper function used before and after downloads. Makes sure that their folder
# is there, without old files. What can't be deleted, such as a setup that's
# still running, stays until next time.
sub empty_folder {
    mkdir $folder;
    opendir( my $files, $folder );
    unlink map { "$folder/$_" } readdir $files;
    return;
}

# Helper function that tells the user that the given version can't be trusted.
sub warn_unsafe {
    my ($version) = @_;
    empty_folder();
    ask(
        'Update Not Safe',
        "Version $version couldn't be verified, so nothing was installed. "
          . 'Please report this to '
          . support::ADDRESS() . '.',
        'warning',
        'Ok'
    );
    return;
}

# Helper function that tells the user that the update they agreed to didn't
# work.
sub report_failure {
    empty_folder();
    ask(
        'Update Failed',
        "The update wasn't installed, and you can keep working. The program "
          . 'offers it again later. If this keeps happening, write to '
          . support::ADDRESS() . '.',
        'warning',
        'Ok'
    );
    return;
}

# Helper function used for all messages here. Takes the title, the text, the
# name of the picture and the buttons, the default one first. Returns the
# message, which isn't shown yet.
sub message {
    my ( $title, $text, $bitmap, @buttons ) = @_;
    my $dialog = $gui::mw->Dialog(
        -title          => $title,
        -font           => 'entries_font',
        -text           => $text,
        -buttons        => \@buttons,
        -default_button => $buttons[0],
        -bitmap         => $bitmap
    );
    $dialog->iconimage($gui::icon);
    return $dialog;
}

# Helper function that shows a message and waits for the answer. Takes the same
# as message. Returns the button, or an empty string if the message was closed.
sub ask {
    my $dialog = message(@_);
    return show($dialog) // '';
}

# Helper function that shows a message from the function message until the given
# code returns true. Returns true then, or false if the user closed the message.
sub show_until {
    my ( $dialog, $happened ) = @_;
    my $ended = 0;
    $dialog->repeat(
        ENDED_MILLISECONDS,
        sub {
            return if !$happened->();
            $ended = 1;
            $dialog->Exit;    # Show then returns the default button
        }
    );
    show($dialog);
    return $ended;
}

# show
#
# Description:
#	Shows a message until it's answered or the program is closed.
#
# Caveats:
#	Tk goes on waiting for the answer forever if the program exits while a
#	message is open. So closing the program ends the message first. On
#	Windows, Tk also waits until the message can be seen, which it can't
#	while the main window is minimized.
#
# Precondition:
#	The message comes from the function message and wasn't shown yet.
#
# Postcondition:
#	The main window isn't minimized any more, and the message is
#	destroyed. The program is closed if the user or the setup wanted to
#	close it, unless there are unsaved changes and the user cancels.
#
# Inputs:
#	Widget of the message.
#
# Outputs:
#	Returns the button, or undef if the message or the program was closed.
#
sub show {
    my ($dialog) = @_;
    my $closing = 0;     # 1 once the program should close
    $gui::mw->protocol(
        'WM_DELETE_WINDOW' => sub { $closing = 1; $dialog->Exit } );
    $gui::mw->deiconify;
    my $answer = $dialog->Show;
    $dialog->destroy;
    $gui::mw->protocol( 'WM_DELETE_WINDOW' => \&gui::close_window );
    if ($closing) {
        undef $answer;    # Exit makes it the default button
        gui::close_window();
    }
    return $answer;
}    # end show

1;
