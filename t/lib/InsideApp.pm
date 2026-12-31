# InsideApp.pm: does the user's part inside the installed program, for
# t/windows.t. Loaded with -M before main.pl. INSIDE_APP names what to do, and
# lines in the program's log that start with "InsideApp:" tell what was done.
package InsideApp;

use strict;
use warnings;

use File::Copy 'copy';    # stands in for the download of an update
use FindBin;              # finds the program's own folder
use lib $FindBin::Bin;    # the program's modules

use functions;            # loads the window, too
use support;              # the Contact Support window
use updates;              # looks for updates and downloads them

# The button that's pressed in each message, by the message's title.
my %press = (
    'Already Running!' => 'Ok',
    'Entry Added!'     => 'Ok',
    'Admin Login'      => 'Login',
    'Login Successful' => 'Ok',
    'Contact Support'  => 'Email Support',
    'Update Available' => 'Update Now',
    'Update Not Safe'  => 'Ok',
);

# What the user does once the window is open.
my %actions = (
    'nothing'   => sub { },
    'look'      => \&look,
    'print'     => \&add_and_print,
    'support'   => \&support::show_contact,
    'about'     => \&follow_link,
    'fetch'     => \&fetch_setup,
    'minimized' => sub { $gui::mw->after( 10_000, \&restore ) },
);
my $action = $ENV{INSIDE_APP};

##
# note_step
#
# Args:
#   $text (string): what to write to the program's log
##
sub note_step {
    my ($text) = @_;
    print "InsideApp: $text\n";
    return;
}

##
# press_button
#
# Presses the button of the message that's open, if there's one.
##
sub press_button {
    my $message = $gui::mw->grabCurrent or return;
    my $title   = $message->toplevel->title;
    my $button  = $press{$title} or return;
    $gui::admin_password = $ENV{INSIDE_PASSWORD} if $title eq 'Admin Login';
    note_step("presses $button in $title");
    $message->toplevel->Subwidget("B_$button")->invoke;
    return;
}

##
# look
#
# Lists the entries that the program shows, and logs in as the admin.
##
sub look {
    my $list = $gui::database_entries_listbox;
    for my $row ( 0 .. $list->index('end') - 1 ) {
        note_step( 'entry ' . join '|', ( $list->getRow($row) )[ 0 .. 2 ] );
    }
    functions::admin_login();
    note_step('done');
    return;
}

##
# add_and_print
#
# Adds an entry with special characters and prints its slip.
##
sub add_and_print {
    @gui::current_entries{ 'last name', 'first name', 'pet name' } =
      ( q{O'Brien & <Sons>}, "Ren\xe9e", 'Rex "The Dog"' );
    functions::save_entry();
    functions::print_entry();
    note_step('done');
    return;
}

##
# follow_link
#
# Clicks the link in the About window, and closes that window.
##
sub follow_link {
    $gui::mw->after(
        1000,
        sub {
            my $about = $gui::mw->grabCurrent->toplevel;
            $about->Walk(
                sub {
                    my ($widget) = @_;
                    return if $widget->class ne 'Label';
                    note_step( 'About says ' . $widget->cget('-text') );
                    $widget->eventGenerate('<Button-1>');
                }
            );
            $about->Subwidget('B_Ok')->invoke;
        }
    );
    support::show_about();
    note_step('done');
    return;
}

##
# fetch_setup
#
# Downloads the setup of 1.1 from GitHub, as the program downloads an update.
##
sub fetch_setup {
    updates::fetch(
        $ENV{INSIDE_FILE},
        updates::DOWNLOADS() . '/v1.1/Brians-Kennels-Setup-1.1.exe',
        sub { note_step("curl's code: @_") },
        qw(--connect-timeout 30 --speed-limit 1 --speed-time 60
          --max-filesize 300000000)
    );
    return;
}

##
# restore
#
# Shows the minimized window again.
##
sub restore {
    note_step('restores the window');
    $gui::mw->deiconify;
    return;
}

##
# copy_release
#
# Stands in for updates::fetch, with the files in the folder INSIDE_RELEASE.
#
# Args:
#   $file (string): the file to write
#   $url (string): its address; only the last part is used
#   $done (code): called with curl's exit code
##
sub copy_release {
    my ( $file, $url, $done ) = @_;
    my ($name) = $url =~ m{([^/]+)\z};
    note_step("gets $name");
    my $code = copy( "$ENV{INSIDE_RELEASE}/$name", $file ) ? 0 : 22;
    $gui::mw->after( 1000, sub { $done->($code) } );
    return;
}

# main.pl calls updates::check last, when the window is open.
my $check = \&updates::check;
{
    no warnings 'redefine';
    *updates::fetch = \&copy_release if $ENV{INSIDE_RELEASE};
    *updates::check = sub {
        note_step("starts: $action");
        $gui::mw->iconify if $action eq 'minimized';
        $gui::mw->after( 1000, $actions{$action} );

        # The program downloads only one file at a time.
        $check->() if $action ne 'fetch';
        return;
    };
}
$gui::mw->repeat( 500, \&press_button );
{    # DEBUG
    no warnings 'redefine';
    my $run = \&updates::run;
    *updates::run = sub {
        my ( $show, $done, @command ) = @_;
        note_step("runs @command");
        my $pid = $run->( $show, sub { note_step("ended @_: $command[0]"); $done->(@_) }, @command );
        note_step('pid ' . ($pid // 'none'));
        return $pid;
    };
}

1;
