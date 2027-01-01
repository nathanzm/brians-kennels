#!/usr/bin/perl -w

# # # # # # # # # # # # # # # # # # # # # # # # # # # #
#
# Welcome to Brian's Kennels customer database program!
#
# Written by Nathan Morse.
# Started on: 10/18/2020
# Version 1 Released: 12/14/2020
# Version 2 Released: 12/26/2020
# Version 3 Released: 7/4/2022
#
# # # # # # # # # # # # # # # # # # # # # # # # # # # #

use strict;
use warnings;

# all other code expected to be in same dir as main
use FindBin;    # finds the program's own folder
use lib $FindBin::Bin;

use functions;    # what the program does
use gui;          # the window
use updates;      # looks for a newer version

use Try::Tiny;    # exception handling
use Tk;           # checking if splashscreen exists

my $already_running = 0;    # 1 if this is a second instance

try                         # catch any errors
{
    # # # # # # # # #
    #     Main      #
    # # # # # # # # #

    # start redirecting all output to logfile
    functions::start_logging() or die;

    # Check if there is already an instance of the program and
    # if there is, then quit and leave its files alone.
    $already_running = functions::check_already_running();
    return if $already_running;

    # start creation and monitoring of the instance file
    functions::monitor_instance();

    # populate the list box with database CSV file
    print "Initializing database.\n";
    functions::initialize_database();

    # start monitoring the database for any changes
    print "Monitoring database.\n";
    functions::monitor_database();

    # kill splashscreen
    $gui::splash_screen->Destroy();

    # bring mainwindow to front
    $gui::mw->deiconify();
    $gui::mw->raise();
    $gui::mw->update();

    # start looking for updates
    updates::check();

    gui::MainLoop();
}
catch    # display any unhandled error to user and quit
{
    print "Unexpected error caught in main. Displaying to user.\n";
    my $error = $_;

    # If error happened while still at splash screen
    if ( Exists($gui::splash_screen) ) {
        my $splash_error_dialog = $gui::splash_screen->Dialog(
            -font           => 'entries_font',
            -title          => 'Fatal Error!',
            -text           => "$error",
            -buttons        => ['Quit'],
            -default_button => 'Quit',
            -bitmap         => 'error'
        );

        # set icon
        my $icon = $splash_error_dialog->Photo( -file => gui::WINDOW_ICON );
        $splash_error_dialog->iconimage($icon);
        $splash_error_dialog->Show();
    }
    else    # unknown main window error; don't mess with icon
    {
        my $main_dialog = $gui::mw->Dialog(
            -font           => 'entries_font',
            -title          => 'Fatal Error!',
            -text           => "$error",
            -buttons        => ['Quit'],
            -default_button => 'Quit',
            -bitmap         => 'error'
        )->Show();
    }

    die "Error caught in main: $error";
}
finally    # cleanup no matter what
{
    return if $already_running;

    updates::stop();

    # remove instance file now that program is closed
    print "Removing instance file: " . functions::INSTANCE_FILE . "\n";
    unlink functions::INSTANCE_FILE
      or die "Unable to remove instance file "
      . functions::INSTANCE_FILE
      . ": $!\n";

    # now remove temp printout file if it was created
    if ( -e functions::TEMP_PRINTOUT ) {
        print "Removing temp printout file: " . functions::TEMP_PRINTOUT . "\n";
        unlink functions::TEMP_PRINTOUT
          or warn "Unable to temp printout file "
          . functions::TEMP_PRINTOUT
          . ": $!\n";
    }
}
