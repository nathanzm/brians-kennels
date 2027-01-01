#!/usr/bin/perl -w

package gui;

use strict;
use warnings;

use functions;    # what the buttons and menus do
use support;      # the Help menu's windows

use FindBin;      # finds the program's own folder

use Tk;                  # the window
use Tk::ChooseDate;      # date fields with a calendar
use Tk::Dialog;          # message boxes
use Tk::ErrorDialog;     # shows errors from buttons and menus
use Tk::JBrowseEntry;    # drop-down list for the sex
use Tk::LabEntry;        # password fields with a label
use Tk::MatchEntry;      # suggests values while typing
use Tk::Menu;            # menu bar
use Tk::MListbox;        # lists with several columns
use Tk::NoteBook;        # tabs
use Tk::Pane;            # scrolls the search choices
use Tk::PNG;             # loads the splash screen's image
use Tk::ProgressBar;     # progress in the status bar
use Tk::Splash;          # splash screen
use Tk::StayOnTop;       # keeps notes above other windows
use Tk::TextUndo;        # notes field with undo

# The public Tk::MListbox binds row events to a method name it doesn't define.
{
    no warnings 'once';
    *Tk::MListbox::bindCallback = \&Tk::MListbox::_bindCallback;
}

# While it sorts, Tk::MListbox shows a busy cursor, which also handles waiting
# clicks. Those could change the entries in the middle of saving them.
{
    no warnings 'once';
    *Tk::MListbox::Busy = *Tk::MListbox::Unbusy = sub { };
}

# The public Tk::ChooseDate pads the month with a space and then refuses it,
# so its calendar only opens from October to December. Pass it a plain number.
my $parse_calendar = \&Tk::ChooseDate::_parseCalendar;
{ no warnings 'redefine'; *Tk::ChooseDate::_parseCalendar = \&parse_calendar; }

sub parse_calendar {
    my ( $widget, $year, $month ) = @_;
    return $parse_calendar->( $widget, $year, $month + 0 );
}

# # # # # # # # #
#   Constants   #
# # # # # # # # #

use constant SPLASH_SCREEN_IMAGE => "$FindBin::Bin/../media/splash_screen.png";
use constant WINDOW_ICON         => "$FindBin::Bin/../media/brianskennels.bmp";

# # # # # # # # # # #
#  Global Variables #
# # # # # # # # # # #

# default background color
our $default_background;

# Brian's Kennels icon for windows
our $icon;

# for setting up time on left top screen
our $now_time;

# for setting up date on right top screen
our $now_date;

# Expected data in database file based on header.
our %current_entries = ( 'in/out' => '' );

# printing options
our $grooming_print  = 0;    # boolean
our $walk_print      = 0;
our $playgroup_print = 0;

our $search_entry_text = '';    # user search entry text
our $search_selection  = 0;     # checkboxes for search

our $status_label_text = 'Status: NOT READY';    # label for status bar
our $status_percent    = 0;                      # status bar value

# admin variables
our $admin_password             = '';
our $admin_password_new         = '';
our $admin_password_new_confirm = '';            # new passwords typed twice
our $admin_out_date             = '';

# # # # # # # # # #
#  Global Widgets #
# # # # # # # # # #

#
# widgets defined and populated at later point
#

# startup splash screen while other widgets load
our $splash_screen = Tk::Splash->Show(
    SPLASH_SCREEN_IMAGE,    # image
    undef,                  # width
    undef,                  # height
    '',                     # title; not shown since no decor (see below)
    1
);                          # no window manager decor

our $mw;                    # main window!

# titel bar; color changes for admin mode
our $title_frame;
our $time_label;
our $title;
our $date_label;

our $unsaved_data_message;    # dialog for unsaved data

# notification window for admin taking control
our $admin_notification;
our $admin_requests_notification;
our $admin_requests_notification_label;    # used to change text

# MListBoxes containing database rows
our $database_entries_listbox;             # contains parse CSV database
our $search_entries_listbox;               # contains found search entries
our $admin_entries_listbox;                # used for setting outdates by admin

# all listboxes used
our @mlistboxes = (
    \$database_entries_listbox, \$search_entries_listbox,
    \$admin_entries_listbox
);

# admin login/password windows and menu entries
our $menu_admin_login;
our $menu_admin_logout;
our $menu_admin_request_save;
our $listbox_tabs;
our $admin_login_window;
our $admin_change_password_window;
our $invalid_password_message;

# special admin delete button that appears on left
our $delete_entry_button;

# clear pet data button
our $clear_pet_data_button;

#
# Entries
#
our $last_name_entry;
our $first_name_entry;
our $address_entry;
our $city_entry;
our $state_entry;
our $zip_entry;
our $phone_1_entry;
our $phone_2_entry;
our $phone_3_entry;
our $pets_entry;
our $breed_entry;
our $sex_entry;
our $vet_entry;
our $color_entry;

# date entries for shots and DOB
our $dhlpp_entry;
our $rabies_entry;
our $bordetella_entry;
our $civ_entry;
our $fvrp_entry;
our $dob_entry;

our $notes_entry;    # text box entry

# Create array of widget references to easily enable/disable
# entry widgets. Dates/notes are not included because they should always be
# able to modify whether dog is in kennel or out.
our @enable_disable_entries = (
    \$last_name_entry, \$first_name_entry, \$address_entry,
    \$city_entry,      \$state_entry,      \$zip_entry,
    \$phone_1_entry,   \$phone_2_entry,    \$phone_3_entry,
    \$pets_entry,      \$breed_entry,      \$sex_entry,
    \$vet_entry,       \$color_entry
);

# Table displaying in/out dates
our $in_out_table;

our $status_bar;    # status bar in bottom right

# # # # # # # # #
#  Main Window  #
# # # # # # # # #

$mw = MainWindow->new(
    -title       => "Brian's Kennels, Grooming, & Training",
    -relief      => 'raised',
    -borderwidth => 5
);

# This protocol happens when the user closes the main window via 'X'
$mw->protocol( 'WM_DELETE_WINDOW' => \&close_window );

sub close_window {

    # Exiting while a message is open would leave the program running without a
    # window, because Tk goes on waiting for the answer. Show the message. Open
    # lists and calendars, and updates.pm between its messages, also hold the
    # input, but inside the main window.
    my $message = $mw->grabCurrent;
    if ( $message and $message->toplevel != $mw ) {
        $mw->deiconify;
        $message->toplevel->raise;
        return;
    }

    if ( not $functions::currently_saving ) {
        if ( functions::unsaved_entries() ) {

            # Windows can't show a message while the window is minimized.
            $mw->deiconify;
            my $unsaved_dialog = $gui::mw->Dialog(
                -title          => 'Unsaved Data',
                -font           => 'entries_font',
                -text           => "You have a new or modified unsaved entry!",
                -buttons        => [ 'Quit Anyways', 'Cancel' ],
                -bitmap         => 'warning',
                -default_button => 'Cancel'
            );
            $unsaved_dialog->iconimage($gui::icon);
            my $user_response = $unsaved_dialog->Show();

            # exit if user chooses to proceed despite unsaved data
            exit
              if ( defined $user_response
                and $user_response eq 'Quit Anyways' );
        }
        else    # no unsaved entries, just exit
        {
            exit;
        }
    }
    else {
        warn "Close attempted while saving!\n";
    }
}

# store default color for restoring later after logout of admin
$default_background = $mw->cget('-background');

$icon = $mw->Photo( -file => WINDOW_ICON );
$mw->iconimage($icon);

# show any errors that arise
$mw->ErrorDialog(
    -appendtraceback => 1,
    -cleanupcode     => sub { print $_[1] }
);

# hide mainwindow until done populating it
$mw->withdraw();

# create menu bar for mainwindow
$mw->configure( -menu => our $menubar = $mw->Menu );

# File:
my $menu_file = $menubar->cascade(
    -label   => '~File',
    -tearoff => 0
);

my $menu_file_save = $menu_file->command(
    -label   => 'Save',
    -command => \&functions::save_database
);

# Admin:
my $menu_admin = $menubar->cascade(
    -label   => '~Admin',
    -tearoff => 0
);

$menu_admin_login = $menu_admin->command(
    -label   => 'Login',
    -command => \&functions::admin_login
);

$menu_admin_logout = $menu_admin->command(
    -label   => 'Logout',
    -state   => 'disabled',                 # by default until login
    -command => \&functions::admin_logout
);

my $menu_admin_change_password = $menu_admin->command(
    -label   => 'Change Password',
    -command => \&functions::admin_change_password
);

# requesting save from other instances of program
$menu_admin_request_save = $menu_admin->command(
    -label   => 'Request Save',
    -state   => 'disabled',                       # by default until login
    -command => \&functions::admin_request_save
);

# Help:
my $menu_help = $menubar->cascade(
    -label   => '~Help',
    -tearoff => 0
);

$menu_help->command(
    -label   => 'About',
    -command => \&support::show_about
);

$menu_help->command(
    -label   => 'Contact Support',
    -command => \&support::show_contact
);

my $time_refresh_rate = 100;    # for refreshing date/time on GUI

# Arrays that will contain adata from database to
# use for autocompletion of fields while user types.
our @autocomplete_city;
our @autocomplete_breed;
our @autocomplete_vet;
our @autocomplete_color;

# # # # # # # # #
#     Fonts     #
# # # # # # # # #

my $global_font = 'Calibri';

# Main title
$mw->fontCreate(
    'title_font',
    -family => $global_font,
    -size   => 24,
    -weight => 'bold'
);

# Font for labels
$mw->fontCreate(
    'label_font',
    -family => $global_font,
    -size   => 14,
    -weight => 'bold'
);

# Font for sub-labels
$mw->fontCreate(
    'sublabel_font1',
    -family => $global_font,
    -size   => 12,
    -weight => 'bold'
);

# Font for sub-sub-labels
$mw->fontCreate(
    'sublabel_font2',
    -family => $global_font,
    -size   => 10,
    -weight => 'bold'
);

# Font for small print checkboxes
$mw->fontCreate(
    'checkbox_font',
    -family => $global_font,
    -size   => 8,
    -weight => 'bold'
);

# Font for entries
$mw->fontCreate(
    'entries_font',
    -family => $global_font,
    -size   => 14,
    -weight => 'normal'
);

# Font for notes
$mw->fontCreate(
    'notes_font',
    -family => $global_font,
    -size   => 11,
    -weight => 'normal'
);

# # # # # # # # #
#    Widgets    #
# # # # # # # # #

# Dialog used for prompting user for continue if unsaved data
$unsaved_data_message = $mw->Dialog(
    -title => 'Unsaved Data!',
    -font  => 'entries_font',
    -text  => "You have modified fields that are unsaved. "
      . "Are you sure you want to continue?",
    -buttons        => [ 'Yes', 'Cancel' ],
    -default_button => 'Cancel',
    -bitmap         => 'warning'
);
$unsaved_data_message->iconimage($icon);

# Message box used for admin taking control with actions
$admin_notification = $mw->Toplevel(
    -title       => "Save Requested by Admin!",
    -relief      => 'raised',
    -borderwidth => 5
);
$admin_notification->withdraw;    # hide until used
$admin_notification->iconimage($icon);
$admin_notification->geometry('+400+400');

# the notification text
$admin_notification->Label(
    -font => 'entries_font',
    -text => 'The database will now be saved automatically.'
)->pack(
    -side   => 'top',
    -expand => 'yes',
    -fill   => 'both',
    -padx   => 5,
    -pady   => 5
);

# ok button that withdraws the notification
$admin_notification->Button(
    -text    => 'Ok',
    -width   => 14,
    -command => sub { $admin_notification->withdraw(); },
    -font    => 'label_font'
)->pack(
    -side   => 'top',
    -expand => 'no',
    -fill   => 'none',
    -padx   => 5,
    -pady   => 5
);

# Message box used for admins own requests
$admin_requests_notification = $mw->Toplevel(
    -title       => "Admin Request",
    -relief      => 'raised',
    -borderwidth => 5
);
$admin_requests_notification->withdraw;               # hide until used
$admin_requests_notification->iconimage($icon);
$admin_requests_notification->geometry('+400+400');
$admin_requests_notification->overrideredirect(1);    # no decorations
$gui::admin_requests_notification->stayOnTop;         # keep on top

# the notification text
$admin_requests_notification_label =
  $admin_requests_notification->Label( -font => 'entries_font' )->pack(
    -side   => 'top',
    -expand => 'yes',
    -fill   => 'both',
    -padx   => 5,
    -pady   => 5
  );

# cancel button that simply deletes running instance files
$admin_requests_notification->Button(
    -text    => 'Cancel',
    -width   => 14,
    -command => sub {
        print "Cancelling admin request!\n";
        $functions::cancel_admin_request = 1;
    },
    -font => 'label_font'
)->pack(
    -side   => 'top',
    -expand => 'no',
    -fill   => 'none',
    -padx   => 5,
    -pady   => 5
);

#
# Create title frame with clock, title, date, and time
#
$title_frame = $mw->Frame(
    -relief      => 'raised',
    -borderwidth => 2
)->pack(
    -side   => 'top',
    -anchor => 'n',
    -expand => 'x',
    -fill   => 'x'
);

$time_label = $title_frame->Label(
    -textvariable => \$now_time,
    -font         => 'label_font'
)->pack(
    -expand => 'yes',
    -fill   => 'both',
    -side   => 'left'
);

# Keep time active
$time_label->repeat( $time_refresh_rate, \&functions::get_time );

# Middle title
$title = $title_frame->Label(
    -text => "Welcome to Brian's Kennels!",
    -font => 'title_font'
)->pack(
    -expand => 'yes',
    -fill   => 'both',
    -side   => 'left'
);

$date_label = $title_frame->Label(
    -textvariable => \$now_date,
    -font         => 'label_font'
)->pack(
    -expand => 'yes',
    -fill   => 'both',
    -side   => 'left'
);

# Keep date active
$date_label->repeat( $time_refresh_rate, \&functions::get_date );

# Create main content frame
my $content_frame = $mw->Frame()->pack(
    -side   => 'top',
    -anchor => 'n',
    -expand => 'yes',
    -fill   => 'both'
);

#
# Create main left/right frames with tabs on right
#
my $left_frame = $content_frame->Frame()->pack(
    -side   => 'left',
    -expand => 'yes',
    -fill   => 'both'
);

my $right_frame = $content_frame->Frame()->pack(
    -side   => 'left',
    -expand => 'yes',
    -fill   => 'both'
);

# Use notebook tab for right portion of GUI, which
# will also contain an admin tab when logged in.
$listbox_tabs = $right_frame->NoteBook( -font => 'sublabel_font1' )->pack(
    -side   => 'top',
    -anchor => 'n',
    -expand => 'yes',
    -fill   => 'both',
    -padx   => 5,
    -pady   => 5
);

# locator tab
my $customer_locator_tab =
  $listbox_tabs->add( 'page1', -label => 'Customer Locator' );

# admin tab
my $admin_tab = $listbox_tabs->add(
    'page2',
    -label => 'Admin',
    -state => 'disabled'
);    # by default until login

#
# Create owner information frame
#
my $owner_information_frame = $left_frame->Labelframe(
    -text => 'Owner Information',
    -font => 'sublabel_font1'
)->pack(
    -side   => 'top',
    -anchor => 'n',
    -expand => 'no',
    -fill   => 'none',
    -padx   => 5,
    -pady   => 5
);

# last and first name frame
my $last_first_name_frame = $owner_information_frame->Frame()->pack(
    -side   => 'top',
    -anchor => 'n',
    -expand => 'yes',
    -fill   => 'x'
);

# last name
my $last_name_label = $last_first_name_frame->Label(
    -font   => 'label_font',
    -text   => 'Last Name:',
    -width  => 9,
    -anchor => 'w'
)->pack(
    -side   => 'left',
    -anchor => 'nw',
    -padx   => 5,
    -pady   => 1
);

$last_name_entry = $last_first_name_frame->Entry(
    -textvariable => \$current_entries{'last name'},
    -font         => 'entries_font',
    -relief       => 'sunken',
    -width        => 20,
    -background   => 'white'
)->pack(
    -side   => 'left',
    -expand => 0,
    -fill   => 'none',
    -padx   => 5,
    -pady   => 1
);

# First name
my $first_name_label = $last_first_name_frame->Label(
    -font   => 'label_font',
    -text   => 'First Name:',
    -width  => 9,
    -anchor => 'e'
)->pack(
    -side => 'left',
    -padx => 5,
    -pady => 1
);

$first_name_entry = $last_first_name_frame->Entry(
    -textvariable => \$current_entries{'first name'},
    -font         => 'entries_font',
    -width        => 20,
    -relief       => 'sunken',
    -background   => 'white'
)->pack(
    -side   => 'left',
    -expand => 0,
    -fill   => 'none',
    -padx   => 5,
    -pady   => 1
);

# address and city frame
my $address_city_frame = $owner_information_frame->Frame()->pack(
    -side   => 'top',
    -anchor => 'n',
    -expand => 'yes',
    -fill   => 'x'
);

# Address
my $address_label = $address_city_frame->Label(
    -font   => 'label_font',
    -text   => 'Address:',
    -anchor => 'w'
)->pack(
    -side => 'left',
    -padx => 5,
    -pady => 1
);

$address_entry = $address_city_frame->Entry(
    -textvariable => \$current_entries{'address'},
    -font         => 'entries_font',
    -relief       => 'sunken',
    -width        => 22,
    -background   => 'white'
)->pack(
    -side   => 'left',
    -expand => 0,
    -fill   => 'none',
    -padx   => 5,
    -pady   => 1
);

# City
my $city_label = $address_city_frame->Label(
    -font   => 'label_font',
    -text   => 'City:',
    -anchor => 'w'
)->pack(
    -side => 'left',
    -padx => 5,
    -pady => 1
);

$city_entry = $address_city_frame->MatchEntry(
    -textvariable => \$current_entries{'city'},
    -choices      => \@autocomplete_city,
    -onecmd       => \&functions::repopulate,
    -ignorecase   => 1,
    -font         => 'entries_font',
    -relief       => 'sunken',
    -background   => 'white'
)->pack(
    -side   => 'left',
    -expand => 1,
    -fill   => 'x',
    -padx   => 5,
    -pady   => 1
);

# state and zip frame
my $state_zip_frame = $owner_information_frame->Frame()->pack(
    -side   => 'top',
    -anchor => 'n',
    -expand => 'yes',
    -fill   => 'x'
);

# State
my $state_label = $state_zip_frame->Label(
    -font   => 'label_font',
    -text   => 'State:',
    -anchor => 'w'
)->pack(
    -side => 'left',
    -padx => 5,
    -pady => 1
);

$state_entry = $state_zip_frame->Entry(
    -textvariable => \$current_entries{'state'},
    -font         => 'entries_font',
    -relief       => 'sunken',
    -width        => 24,
    -background   => 'white'
)->pack(
    -side   => 'left',
    -expand => 0,
    -fill   => 'none',
    -padx   => 5,
    -pady   => 1
);

# Zipcode
my $zip_label = $state_zip_frame->Label(
    -font   => 'label_font',
    -text   => 'ZIP:',
    -anchor => 'w'
)->pack(
    -side => 'left',
    -padx => 5,
    -pady => 1
);

$zip_entry = $state_zip_frame->Entry(
    -textvariable => \$current_entries{'zip'},
    -font         => 'entries_font',
    -relief       => 'sunken',
    -background   => 'white'
)->pack(
    -side   => 'left',
    -expand => 1,
    -fill   => 'x',
    -padx   => 5,
    -pady   => 1
);

#
# Phone numbers
#

my $phone_frame = $owner_information_frame->Frame()->pack(
    -side   => 'top',
    -anchor => 'n',
    -expand => 'yes',
    -fill   => 'x'
);

my $phone_1_label = $phone_frame->Label(
    -font   => 'label_font',
    -text   => 'Phone #1:',
    -anchor => 'w'
)->pack(
    -side => 'left',
    -padx => 5,
    -pady => 1
);

$phone_1_entry = $phone_frame->Entry(
    -textvariable => \$current_entries{'phone #1'},
    -font         => 'entries_font',
    -width        => 14,
    -relief       => 'sunken',
    -background   => 'white'
)->pack(
    -side   => 'left',
    -expand => 0,
    -fill   => 'none',
    -padx   => 5,
    -pady   => 1
);

my $phone_2_label = $phone_frame->Label(
    -font   => 'label_font',
    -text   => '#2:',
    -anchor => 'w'
)->pack(
    -side => 'left',
    -padx => 5,
    -pady => 1
);

$phone_2_entry = $phone_frame->Entry(
    -textvariable => \$current_entries{'phone #2'},
    -font         => 'entries_font',
    -width        => 14,
    -relief       => 'sunken',
    -background   => 'white'
)->pack(
    -side   => 'left',
    -expand => 0,
    -fill   => 'none',
    -padx   => 5,
    -pady   => 1
);

my $phone_3_label = $phone_frame->Label(
    -font   => 'label_font',
    -text   => '#3:',
    -anchor => 'w'
)->pack(
    -side => 'left',
    -padx => 5,
    -pady => 1
);

$phone_3_entry = $phone_frame->Entry(
    -textvariable => \$current_entries{'phone #3'},
    -font         => 'entries_font',
    -width        => 14,
    -relief       => 'sunken',
    -background   => 'white'
)->pack(
    -side   => 'left',
    -expand => 0,
    -fill   => 'none',
    -padx   => 5,
    -pady   => 1
);

#
# Pet information
#

# Create pet information frame
my $pet_information_frame = $left_frame->Labelframe(
    -text => 'Pet Information',
    -font => 'sublabel_font1'
)->pack(
    -side   => 'top',
    -anchor => 'n',
    -expand => 'no',
    -fill   => 'none',
    -padx   => 5,
    -pady   => 5
);

#
# Pet info entries
#

# pet name, breed, sex frame
my $pet_breed_sex_frame = $pet_information_frame->Frame()->pack(
    -side   => 'top',
    -anchor => 'n',
    -expand => 'yes',
    -fill   => 'x'
);

my $pets_label = $pet_breed_sex_frame->Label(
    -font   => 'label_font',
    -text   => 'Name:',
    -anchor => 'w'
)->pack(
    -side => 'left',
    -padx => 5,
    -pady => 1
);

$pets_entry = $pet_breed_sex_frame->Entry(
    -textvariable => \$current_entries{'pet name'},
    -font         => 'entries_font',
    -relief       => 'sunken',
    -width        => 18,
    -background   => 'white'
)->pack(
    -side   => 'left',
    -expand => 0,
    -fill   => 'none',
    -padx   => 5,
    -pady   => 1
);

my $breed_label = $pet_breed_sex_frame->Label(
    -font   => 'label_font',
    -text   => 'Breed:',
    -anchor => 'w'
)->pack(
    -side => 'left',
    -padx => 5,
    -pady => 1
);

$breed_entry = $pet_breed_sex_frame->MatchEntry(
    -textvariable => \$current_entries{'breed'},
    -choices      => \@autocomplete_breed,
    -onecmd       => \&functions::repopulate,
    -ignorecase   => 1,
    -width        => 17,
    -font         => 'entries_font',
    -relief       => 'sunken',
    -background   => 'white'
)->pack(
    -side   => 'left',
    -expand => 0,
    -fill   => 'none',
    -padx   => 5,
    -pady   => 1
);

my $sex_label = $pet_breed_sex_frame->Label(
    -font   => 'label_font',
    -text   => 'Sex:',
    -anchor => 'w'
)->pack(
    -side => 'left',
    -padx => 5,
    -pady => 1
);

$sex_entry = $pet_breed_sex_frame->JBrowseEntry(
    -textvariable => \$current_entries{'sex'},
    -choices      => [qw(M NM F SF)],
    -listfont     => 'entries_font',
    -font         => 'entries_font',
    -relief       => 'sunken',
    -width        => 4,
    -background   => 'white'
)->pack(
    -side   => 'left',
    -expand => 0,
    -fill   => 'none',
    -padx   => 5,
    -pady   => 1
);

# vet, dob, and color frame
my $vet_dob_color_frame = $pet_information_frame->Frame()->pack(
    -side   => 'top',
    -anchor => 'n',
    -expand => 'yes',
    -fill   => 'x'
);

my $vet_label = $vet_dob_color_frame->Label(
    -font   => 'label_font',
    -text   => 'Vet:',
    -anchor => 'w'
)->pack(
    -side => 'left',
    -padx => 5,
    -pady => 1
);

$vet_entry = $vet_dob_color_frame->MatchEntry(
    -textvariable => \$current_entries{'vet'},
    -choices      => \@autocomplete_vet,
    -onecmd       => \&functions::repopulate,
    -ignorecase   => 1,
    -width        => 16,
    -font         => 'entries_font',
    -relief       => 'sunken',
    -background   => 'white'
)->pack(
    -side   => 'left',
    -expand => 0,
    -fill   => 'none',
    -padx   => 5,
    -pady   => 1
);

my $dob_label = $vet_dob_color_frame->Label(
    -font   => 'label_font',
    -text   => 'DOB:',
    -anchor => 'w'
)->pack(
    -side => 'left',
    -padx => 5,
    -pady => 1
);

$dob_entry = $vet_dob_color_frame->ChooseDate(
    -textvariable => \$current_entries{'dob'},
    -activelabel  => 1,
    -dateformat   => 1,
    -command      => \&functions::validate_dob,
    -font         => 'entries_font',
    -relief       => 'sunken',
    -background   => 'white'
)->pack(
    -side   => 'left',
    -expand => 0,
    -fill   => 'none',
    -padx   => 5,
    -pady   => 1
);

my $color_label = $vet_dob_color_frame->Label(
    -font   => 'label_font',
    -text   => 'Color:',
    -anchor => 'w'
)->pack(
    -side => 'left',
    -padx => 5,
    -pady => 1
);

$color_entry = $vet_dob_color_frame->MatchEntry(
    -textvariable => \$current_entries{'color'},
    -choices      => \@autocomplete_color,
    -onecmd       => \&functions::repopulate,
    -ignorecase   => 1,
    -width        => 15,
    -font         => 'entries_font',
    -relief       => 'sunken',
    -background   => 'white'
)->pack(
    -side   => 'left',
    -expand => 0,
    -fill   => 'none',
    -padx   => 5,
    -pady   => 1
);

# create frame that holds shots and in/out history on top of eachother
my $shots_in_out_notes_frame = $pet_information_frame->Frame()->pack(
    -side   => 'left',
    -anchor => 'n',
    -expand => 'yes',
    -fill   => 'y',
    -padx   => 5,
    -pady   => 5
);

# Create entries for Shots
my $row_iterator      = 0;
my $column_iterator   = 0;
my $shots_entry_frame = $shots_in_out_notes_frame->Labelframe(
    -text   => 'Shots:',
    -font   => 'sublabel_font2',
    -relief => 'sunken'
)->pack(
    -side   => 'left',
    -expand => 'no',
    -fill   => 'both',
    -padx   => 5,
    -pady   => 5
);

# Create labels for shots
my @shot_labels = (qw(DHLPP: Rabies: Bordetella: CIV: FVRP:));
foreach my $shot_label (@shot_labels) {
    my $label = $shots_entry_frame->Label(
        -font   => 'label_font',
        -text   => $shot_label,
        -anchor => 'w'
    )->grid(
        -row    => $row_iterator++,
        -column => $column_iterator,
        -sticky => 'nesw'
    );
}

# now create shot date entries for each row
$row_iterator    = 0;
$column_iterator = 1;

$dhlpp_entry = $shots_entry_frame->ChooseDate(
    -textvariable => \$current_entries{'dhlpp'},
    -activelabel  => 1,
    -dateformat   => 1,
    -command      => \&functions::validate_shot_entry,
    -font         => 'entries_font',
    -relief       => 'sunken',
    -background   => 'white'
)->grid(
    -row    => $row_iterator++,
    -column => $column_iterator,
    -sticky => 'nesw'
);

$rabies_entry = $shots_entry_frame->ChooseDate(
    -textvariable => \$current_entries{'rabies'},
    -activelabel  => 1,
    -dateformat   => 1,
    -command      => \&functions::validate_shot_entry,
    -font         => 'entries_font',
    -relief       => 'sunken',
    -background   => 'white'
)->grid(
    -row    => $row_iterator++,
    -column => $column_iterator,
    -sticky => 'nesw'
);

$bordetella_entry = $shots_entry_frame->ChooseDate(
    -textvariable => \$current_entries{'bordetella'},
    -activelabel  => 1,
    -dateformat   => 1,
    -command      => \&functions::validate_shot_entry,
    -font         => 'entries_font',
    -relief       => 'sunken',
    -background   => 'white'
)->grid(
    -row    => $row_iterator++,
    -column => $column_iterator,
    -sticky => 'nesw'
);

$civ_entry = $shots_entry_frame->ChooseDate(
    -textvariable => \$current_entries{'civ'},
    -activelabel  => 1,
    -dateformat   => 1,
    -command      => \&functions::validate_shot_entry,
    -font         => 'entries_font',
    -relief       => 'sunken',
    -background   => 'white'
)->grid(
    -row    => $row_iterator++,
    -column => $column_iterator,
    -sticky => 'nesw'
);

$fvrp_entry = $shots_entry_frame->ChooseDate(
    -textvariable => \$current_entries{'fvrp'},
    -activelabel  => 1,
    -dateformat   => 1,
    -command      => \&functions::validate_shot_entry,
    -font         => 'entries_font',
    -relief       => 'sunken',
    -background   => 'white'
)->grid(
    -row    => $row_iterator++,
    -column => $column_iterator,
    -sticky => 'nesw'
);

# create a button to clear all selected dates
my $clear_shot_entries_button = $shots_entry_frame->Button(
    -text    => 'Clear Shot Entries',
    -command => \&functions::reset_date_entries,
    -font    => 'label_font'
)->grid(
    -row        => $row_iterator,
    -column     => 0,
    -columnspan => 2,
    -sticky     => 'nesw'
);

# Create frame for in/out dates and clear pet data button
my $in_out_clear_pet_frame = $shots_in_out_notes_frame->Frame()->pack(
    -side   => 'left',
    -anchor => 'n',
    -expand => 'yes',
    -fill   => 'y',
    -padx   => 5,
    -pady   => 5
);

# Create listbox of history of in/out
my $in_out_label_frame = $in_out_clear_pet_frame->Labelframe(
    -text   => 'In/Out History:',
    -font   => 'sublabel_font2',
    -relief => 'sunken'
)->pack(
    -side   => 'top',
    -expand => 'yes',
    -fill   => 'both',
    -padx   => 5,
    -pady   => 5
);

$in_out_table = $in_out_label_frame->Scrolled(
    "MListbox",
    -sortable   => 0,
    -moveable   => 0,
    -resizeable => 1,
    -selectmode => 'extended',
    -scrollbars => 'e',
    -height     => 14,
    -font       => 'sublabel_font2'
)->pack(
    -side   => 'top',
    -anchor => 'n',
    -expand => 'yes',
    -fill   => 'both',
    -padx   => 5,
    -pady   => 5
);

$clear_pet_data_button = $in_out_clear_pet_frame->Button(
    -text    => 'New Pet Entry',
    -command => \&functions::clear_pet_data,
    -width   => 5,
    -font    => 'label_font'
)->pack(
    -side   => 'bottom',
    -expand => 'no',
    -fill   => 'x',
    -padx   => 5,
    -pady   => 5
);

# add headers to in/out table
for my $column_name ( 'In Date', 'Out Date' ) {
    $in_out_table->columnInsert( 'end', -text => $column_name );
}

#
# Create scrollbar entry for Notes
#
my $notes_entry_frame = $shots_in_out_notes_frame->Labelframe(
    -text   => 'Notes:',
    -font   => 'sublabel_font2',
    -relief => 'sunken'
)->pack(
    -side   => 'left',
    -expand => 'yes',
    -fill   => 'both',
    -padx   => 5,
    -pady   => 5
);

$notes_entry = $notes_entry_frame->Scrolled(
    "TextUndo",
    -wrap       => 'word',
    -width      => 21,
    -height     => 5,
    -scrollbars => "e",
    -font       => 'notes_font',
    -relief     => 'sunken'
)->pack(
    -side   => 'top',
    -expand => 'yes',
    -fill   => 'both',
    -padx   => 5,
    -pady   => 5
);

#
# Action buttons
#

# Create action button frame
my $owner_action_frame = $left_frame->Frame()->pack(
    -side   => 'bottom',
    -expand => 'yes',
    -fill   => 'x',
    -anchor => 's',
    -padx   => 5,
    -pady   => 5
);

my $previous_button = $owner_action_frame->Button(
    -text    => 'Previous',
    -command => \&functions::previous_entry,
    -width   => 8,
    -font    => 'label_font'
)->pack(
    -side   => 'left',
    -expand => 0,
    -fill   => 'none',
    -padx   => 5,
    -pady   => 5
);

my $next_button = $owner_action_frame->Button(
    -text    => 'Next',
    -command => \&functions::next_entry,
    -width   => 8,
    -font    => 'label_font'
)->pack(
    -side   => 'left',
    -expand => 0,
    -fill   => 'none',
    -padx   => 5,
    -pady   => 5
);

my $clear_entries_button = $owner_action_frame->Button(
    -text    => 'Clear',
    -command => \&functions::clear_all_fields,
    -width   => 8,
    -font    => 'label_font'
)->pack(
    -side   => 'left',
    -expand => 0,
    -fill   => 'none',
    -padx   => 5,
    -pady   => 5
);

my $add_save_button = $owner_action_frame->Button(
    -text    => 'Add/Save',
    -width   => 8,
    -command => \&functions::save_entry,
    -font    => 'label_font'
)->pack(
    -side   => 'left',
    -expand => 0,
    -fill   => 'none',
    -padx   => 5,
    -pady   => 5
);

# Create frame for print options
my $print_options_frame = $owner_action_frame->Frame(
    -borderwidth => 1,
    -relief      => 'sunken'
)->pack(
    -side   => 'left',
    -expand => 1,
    -fill   => 'x',
    -padx   => 5,
    -pady   => 5
);

my $print_button = $print_options_frame->Button(
    -text    => 'Print',
    -command => \&functions::print_entry,
    -font    => 'label_font'
)->pack(
    -side   => 'left',
    -expand => 1,
    -fill   => 'x',
    -padx   => 5,
    -pady   => 5
);

# put groom and walk next to eachother
my $groom_walk_checkbox_frame = $print_options_frame->Frame()->pack(
    -side   => 'top',
    -anchor => 'w',
    -expand => 0,
    -padx   => 0,
    -pady   => 0
);

my $groom_print_checkbox = $groom_walk_checkbox_frame->Checkbutton(
    -text     => 'Groom',
    -font     => 'checkbox_font',
    -variable => \$grooming_print
)->pack(
    -side   => 'left',
    -expand => 0,
    -padx   => 0,
    -pady   => 0
);

my $walk_print_checkbox = $groom_walk_checkbox_frame->Checkbutton(
    -text     => 'Walk',
    -font     => 'checkbox_font',
    -variable => \$walk_print
)->pack(
    -side   => 'left',
    -expand => 0,
    -padx   => 0,
    -pady   => 0
);

my $playgroup_print_checkbox = $print_options_frame->Checkbutton(
    -text     => 'Playgroup',
    -font     => 'checkbox_font',
    -variable => \$playgroup_print
)->pack(
    -side   => 'top',
    -anchor => 'nw',
    -expand => 0,
    -padx   => 0,
    -pady   => 0
);

#
# Customer locator/query section
#

my $locator_frame = $customer_locator_tab->Frame()->pack(
    -side   => 'top',
    -expand => 'yes',
    -fill   => 'both',
    -padx   => 5,
    -pady   => 5
);

my $search_frame = $locator_frame->Frame()->pack(
    -side   => 'top',
    -anchor => 'n',
    -expand => 'yes',
    -fill   => 'both',
    -padx   => 5,
    -pady   => 5
);

# Search entry field
my $search_entry = $search_frame->Entry(
    -font         => 'entries_font',
    -textvariable => \$search_entry_text,
    -relief       => 'sunken'
)->pack(
    -side   => 'left',
    -expand => 'yes',
    -fill   => 'x',
    -padx   => 5,
    -pady   => 5
);
$search_entry->bind( '<Return>', \&functions::search_entries );

# Search button
my $search_button = $search_frame->Button(
    -text    => 'Search',
    -command => \&functions::search_entries,
    -font    => 'label_font'
)->pack(
    -side   => 'left',
    -expand => 'no',
    -fill   => 'none',
    -padx   => 5,
    -pady   => 5
);

# Clear button
my $clear_search_button = $search_frame->Button(
    -text    => 'Clear',
    -command => \&functions::clear_search,
    -font    => 'label_font'
)->pack(
    -side   => 'left',
    -expand => 'no',
    -fill   => 'none',
    -padx   => 5,
    -pady   => 5
);

#
# Search field checkboxes
#
my $search_checkbuttons_frame = $locator_frame->Labelframe(
    -text => 'Search by',
    -font => 'sublabel_font2'
)->pack(
    -side   => 'top',
    -anchor => 'n',
    -expand => 'yes',
    -fill   => 'x',
    -padx   => 5,
    -pady   => 5
);

# in case the checkboxes don't fit on the fucking screen
my $search_checkbuttons_scroll_frame =
  $search_checkbuttons_frame->Scrolled( 'Pane', -scrollbars => 's' )->pack(
    -side   => 'top',
    -anchor => 'n',
    -expand => 'yes',
    -fill   => 'x',
    -padx   => 5,
    -pady   => 5
  );

my $last_name_checkbox = $search_checkbuttons_scroll_frame->Checkbutton(
    -text     => 'Last Name',
    -font     => 'sublabel_font2',
    -onvalue  => 'last_name',
    -offvalue => 'last_name',         # makes so can't select twice
    -variable => \$search_selection
)->pack(
    -side   => 'left',
    -expand => 'yes'
);
$last_name_checkbox->invoke();        # select last name by default

my $first_name_checkbox = $search_checkbuttons_scroll_frame->Checkbutton(
    -text     => 'First Name',
    -font     => 'sublabel_font2',
    -onvalue  => 'first_name',
    -offvalue => 'first_name',        # makes so can't select twice
    -variable => \$search_selection
)->pack(
    -side   => 'left',
    -expand => 'yes'
);

my $pet_name_checkbox = $search_checkbuttons_scroll_frame->Checkbutton(
    -text     => 'Pet Name',
    -font     => 'sublabel_font2',
    -onvalue  => 'pet_name',
    -offvalue => 'pet_name',          # makes so can't select twice
    -variable => \$search_selection
)->pack(
    -side   => 'left',
    -expand => 'yes'
);

my $address_checkbox = $search_checkbuttons_scroll_frame->Checkbutton(
    -text     => 'Address',
    -font     => 'sublabel_font2',
    -onvalue  => 'address',
    -offvalue => 'address',           # makes so can't select twice
    -variable => \$search_selection
)->pack(
    -side   => 'left',
    -expand => 'yes'
);

my $phone_checkbox = $search_checkbuttons_scroll_frame->Checkbutton(
    -text     => 'Phone',
    -font     => 'sublabel_font2',
    -onvalue  => 'phone',
    -offvalue => 'phone',             # makes so can't select twice
    -variable => \$search_selection
)->pack(
    -side   => 'left',
    -expand => 'yes'
);

my $in_date_checkbox = $search_checkbuttons_scroll_frame->Checkbutton(
    -text     => 'In date',
    -font     => 'sublabel_font2',
    -onvalue  => 'in_date',
    -offvalue => 'in_date',           # makes so can't select twice
    -variable => \$search_selection
)->pack(
    -side   => 'left',
    -expand => 'yes'
);

my $out_date_checkbox = $search_checkbuttons_scroll_frame->Checkbutton(
    -text     => 'Out date',
    -font     => 'sublabel_font2',
    -onvalue  => 'out_date',
    -offvalue => 'out_date',          # makes so can't select twice
    -variable => \$search_selection
)->pack(
    -side   => 'left',
    -expand => 'yes'
);

my $all_checkbox = $search_checkbuttons_scroll_frame->Checkbutton(
    -text     => 'All',
    -font     => 'sublabel_font2',
    -onvalue  => 'all',
    -offvalue => 'all',               # makes so can't select twice
    -variable => \$search_selection
)->pack(
    -side   => 'left',
    -expand => 'yes'
);

#
# Database entries list box
#
$database_entries_listbox = $locator_frame->Scrolled(
    "MListbox",
    -selectmode => 'extended',
    -scrollbars => 'se',
    -height     => 14,
    -font       => 'sublabel_font2'
)->pack(
    -side   => 'top',
    -anchor => 'n',
    -expand => 'yes',
    -fill   => 'both',
    -padx   => 5,
    -pady   => 5
);

# MListBox to contain matched search entries; hidden until used
$search_entries_listbox = $locator_frame->Scrolled(
    "MListbox",
    -selectmode => 'extended',
    -scrollbars => 'se',
    -height     => 14,
    -font       => 'sublabel_font2'
);

# Status bar at bottom.
my $status_frame = $right_frame->Frame()->pack(
    -side   => 'bottom',
    -anchor => 's',
    -expand => 'yes',
    -fill   => 'x',
    -padx   => 5,
    -pady   => 5
);

my $status_label = $status_frame->Label(
    -font         => 'sublabel_font1',
    -textvariable => \$status_label_text,
    -anchor       => 'n'
)->pack(
    -side   => 'left',
    -expand => 'no',
    -fill   => 'y',
    -padx   => 5,
    -pady   => 5
);

$status_bar = $status_frame->ProgressBar(
    -colors   => [ 0, 'green' ],
    -gap      => 0,                 # continuous bar
    -variable => \$status_percent
)->pack(
    -side   => 'left',
    -anchor => 'n',
    -expand => 'yes',
    -fill   => 'both',
    -padx   => 5,
    -pady   => 5
);

#
# Admin login/password windows
#
$admin_login_window = $mw->DialogBox(
    -title   => 'Admin Login',
    -buttons => [ 'Login', 'Cancel' ]
);

$admin_login_window->iconimage($icon);

my $admin_login_password_labentry = $admin_login_window->add(
    'LabEntry',
    -font         => 'entries_font',
    -labelFont    => 'entries_font',
    -background   => 'white',              # entry color
    -textvariable => \$admin_password,
    -label        => 'Password',
    -show         => '*',                  # hide characters
    -labelPack    => [ -side => 'left' ]
)->pack(
    -side   => 'top',
    -anchor => 'center',
    -expand => 'yes',
    -fill   => 'both',
    -padx   => 5,
    -pady   => 5
);

# for some reason this has to be set separately otherwise background will match entry
$admin_login_password_labentry->configure(
    -labelBackground => $default_background );

# set cursor in first entry field by default
$admin_login_window->configure( -focus => $admin_login_password_labentry );

$admin_change_password_window = $mw->DialogBox(
    -title   => 'Admin Change Password',
    -buttons => [ 'Change', 'Cancel' ]
);
$admin_change_password_window->iconimage($icon);

# current password entry
my $admin_change_current_labentry = $admin_change_password_window->add(
    'LabEntry',
    -font         => 'entries_font',
    -labelFont    => 'entries_font',
    -background   => 'white',
    -textvariable => \$admin_password,
    -label        => 'Current Password            ',
    -show         => '*',                              # hide characters
    -labelPack    => [ -side => 'left' ]
)->pack(
    -side   => 'top',
    -anchor => 'center',
    -expand => 'yes',
    -fill   => 'both',
    -padx   => 5,
    -pady   => 5
);

# for some reason this has to be set separately otherwise background will match entry
$admin_change_current_labentry->configure(
    -labelBackground => $default_background );

# set cursor in first entry field by default
$admin_change_password_window->configure(
    -focus => $admin_change_current_labentry );

# new password entry
my $admin_change_password_new_labentry = $admin_change_password_window->add(
    'LabEntry',
    -font         => 'entries_font',
    -labelFont    => 'entries_font',
    -background   => 'white',
    -textvariable => \$admin_password_new,
    -label        => 'New Password                  ',
    -show         => '*',                                # hide characters
    -labelPack    => [ -side => 'left' ]
)->pack(
    -side   => 'top',
    -anchor => 'center',
    -expand => 'yes',
    -fill   => 'both',
    -padx   => 5,
    -pady   => 5
);

# for some reason this has to be set separately otherwise background will match entry
$admin_change_password_new_labentry->configure(
    -labelBackground => $default_background );

# confirmation password entry
my $admin_change_password_confirm_labentry = $admin_change_password_window->add(
    'LabEntry',
    -font         => 'entries_font',
    -labelFont    => 'entries_font',
    -background   => 'white',
    -textvariable => \$admin_password_new_confirm,
    -label        => 'Confirm New Password  ',
    -show         => '*',                            # hide characters
    -labelPack    => [ -side => 'left' ]
)->pack(
    -side   => 'top',
    -anchor => 'center',
    -expand => 'yes',
    -fill   => 'both',
    -padx   => 5,
    -pady   => 5
);

# for some reason this has to be set separately otherwise background will match entry
$admin_change_password_confirm_labentry->configure(
    -labelBackground => $default_background );

$invalid_password_message = $gui::mw->Dialog(
    -title          => 'Invalid Current Password',
    -font           => 'entries_font',
    -text           => "The current password you entered is invalid!",
    -buttons        => [ 'Retry', 'Cancel' ],
    -default_button => 'Retry',
    -bitmap         => 'warning'
);
$invalid_password_message->iconimage($gui::icon);

#
# Admin tab
#

my $admin_frame = $admin_tab->Frame()->pack(
    -side   => 'top',
    -expand => 'yes',
    -fill   => 'both',
    -padx   => 5,
    -pady   => 5
);

my $admin_actions_frame = $admin_frame->Frame()->pack(
    -side   => 'top',
    -expand => 'yes',
    -fill   => 'both',
    -padx   => 5,
    -pady   => 5
);

my $out_date_label = $admin_actions_frame->Label(
    -font   => 'label_font',
    -text   => 'Out Date:',
    -anchor => 'w'
)->pack(
    -side   => 'left',
    -expand => 'no',
    -fill   => 'x',
    -padx   => 5,
    -pady   => 5
);

my $out_date_entry = $admin_actions_frame->ChooseDate(
    -textvariable => \$admin_out_date,
    -activelabel  => 1,
    -dateformat   => 1,
    -font         => 'entries_font',
    -relief       => 'sunken',
    -anchor       => 'w',
    -background   => 'white'
)->pack(
    -side   => 'left',
    -expand => 'yes',
    -fill   => 'x',
    -padx   => 5,
    -pady   => 5
);

my $set_out_button = $admin_actions_frame->Button(
    -text    => 'Set Out',
    -command => \&functions::admin_set_out,
    -width   => 5,
    -font    => 'label_font'
)->pack(
    -side   => 'left',
    -expand => 'yes',
    -fill   => 'x',
    -padx   => 5,
    -pady   => 5
);

# feature added to the left portion of GUI when in admin mode
$delete_entry_button = $owner_action_frame->Button(
    -text             => 'Delete',
    -command          => \&functions::admin_delete_entries,
    -activebackground => 'red',
    -font             => 'label_font'
);

# MListBox for selecting outdate
$admin_entries_listbox = $admin_frame->Scrolled(
    "MListbox",
    -selectmode => 'extended',
    -scrollbars => 'se',
    -height     => 14,
    -font       => 'sublabel_font2'
)->pack(
    -side   => 'top',
    -anchor => 'n',
    -expand => 'yes',
    -fill   => 'both',
    -padx   => 5,
    -pady   => 5
);

#
# All MListBox mouse scroll settings and bindings
#

# bindings upon single/initial selection of a row
foreach my $listbox (@gui::mlistboxes) {

    # Make click on entry populate the left portion of GUI
    ${$listbox}->bindRows( '<<ListboxSelect>>',
        sub { functions::populate_entries( ${$listbox} ) } );
}

# enable mouse scrolling over ALL MListBoxes only while mouse is actively over
my $locator_scroll = 0;    # used to determine if mouse actively over mlistbox
my $dates_scroll   = 0;
my $admin_scroll   = 0;
$mw->bind( '<MouseWheel>' => [ \&scroll_lists, Ev('D') ] );

sub scroll_lists {
    if ($locator_scroll) {
        $database_entries_listbox->yview( 'scroll', -( $_[1] / 120 ) * 3,
            'units' );
        $search_entries_listbox->yview( 'scroll', -( $_[1] / 120 ) * 3,
            'units' );
    }
    if ($dates_scroll) {
        $in_out_table->yview( 'scroll', -( $_[1] / 120 ) * 3, 'units' );
    }
    if ($admin_scroll) {
        $admin_entries_listbox->yview( 'scroll', -( $_[1] / 120 ) * 3,
            'units' );
    }
}

# Bind mouse leave/enter actions for locator_frame
$locator_frame->bind( '<Leave>' => sub { $locator_scroll = 0 } );
$locator_frame->bind( '<Enter>' => sub { $locator_scroll = 1 } );

# Bind mouse leave/enter actions for in/out table
$in_out_label_frame->bind( '<Leave>' => sub { $dates_scroll = 0 } );
$in_out_label_frame->bind( '<Enter>' => sub { $dates_scroll = 1 } );

# Bind mouse leave/enter actions for admin_frame
$admin_frame->bind( '<Leave>' => sub { $admin_scroll = 0 } );
$admin_frame->bind( '<Enter>' => sub { $admin_scroll = 1 } );

1;
