# window.t: closing the main window and scrolling the lists.
use strict;
use warnings;

use FindBin;       # finds the repo's folders
use lib "$FindBin::Bin/lib";
use TestApp;       # the app in a temporary folder
use Test::More;    # test functions

load_app(
    map { row( 0 => "Name $_", 1 => 'Ann', 2 => 'Rex', 14 => 'In: 1/2/2024' ) }
      10 .. 60 );
my $mw = $gui::mw;
$mw->geometry('1500x900+0+0');
$mw->deiconify;
$mw->update;

# What pressing the window's X runs.
my $close = sub { $mw->protocol('WM_DELETE_WINDOW')->Call };

################################################################################
#                                   Closing                                    #
################################################################################

subtest 'REQ-111: a message keeps the program open' => sub {
    my $message = $gui::mw->Toplevel;
    $gui::mw->deiconify;
    $message->update;
    $message->grab;
    ok !exits($close), 'closing does nothing while one is open';
    $message->grabRelease;
    $message->destroy;
    ok exits($close), 'and works again afterwards';

    # As an open list or calendar does, and updates.pm between its messages.
    $gui::title_frame->grab;
    is $gui::mw->grabCurrent, $gui::title_frame, 'a part of the window';
    ok exits($close), 'does not keep it open';
    $gui::title_frame->grabRelease;
};

subtest 'REQ-060, REQ-061: closing the window' => sub {
    {
        local $functions::currently_saving = 1;
        local $SIG{__WARN__} = sub { };
        ok !exits($close), 'waits while saving';
    }
    fill( city => 'New' );
    for my $reply ( undef, 'Cancel' ) {
        answer($reply);
        ok !exits($close), 'stays open with unsaved changes';
        is last_title(), 'Unsaved Data', 'after asking';
    }
    answer('Quit Anyways');
    ok exits($close), 'closes when confirmed';
    answer('Yes');
    functions::clear_all_fields();
    ok exits($close), 'closes at once with nothing unsaved';
};

################################################################################
#                                  Scrolling                                   #
################################################################################

subtest 'the mouse wheel scrolls the list under the pointer' => sub {
    my %list = (
        stays => [ $gui::in_out_table, sub { $gui::in_out_table->parent } ],
        main  => [
            $gui::database_entries_listbox,
            sub { $gui::database_entries_listbox->parent }
        ],
        admin => [
            $gui::admin_entries_listbox,
            sub { $gui::admin_entries_listbox->parent }
        ],
    );
    $gui::in_out_table->insert( 'end', [ $_, $_ ] ) for 1 .. 60;
    functions::admin_setup();
    for my $name ( sort keys %list ) {
        my ( $listbox, $area ) = ( $list{$name}[0], $list{$name}[1]->() );
        $gui::listbox_tabs->raise( $name eq 'admin' ? 'page2' : 'page1' );
        $listbox->yview( moveto => 0 );
        $mw->update;
        my $wheel = sub {
            $mw->eventGenerate( '<MouseWheel>', -delta => -120 );
            $mw->update;
            return ( $listbox->yview )[0];
        };
        $area->eventGenerate('<Leave>');
        is $wheel->(), 0, "$name: not while the pointer is elsewhere";
        $area->eventGenerate('<Enter>');
        cmp_ok $wheel->(), '>', 0, "$name: while the pointer is over it";
        $area->eventGenerate('<Leave>');
    }
};

subtest 'choosing a row fills the form' => sub {
    functions::admin_logout();
    my $listbox = $gui::database_entries_listbox;
    $mw->update;
    my $column = $listbox->columnGet(0)->Subwidget('listbox');
    my @click  = ( -x => 5, -y => ( $column->bbox(3) )[1] + 2 );
    $column->eventGenerate( $_, @click )
      for '<ButtonPress-1>', '<ButtonRelease-1>';
    $mw->update;
    is $gui::current_entries{'last name'}, 'Name 13', 'with that entry';
};

subtest 'REQ-050, REQ-056: an error in a button or menu is shown and logged' =>
  sub {
    my $logged = '';
    open my $out, '>&', \*STDOUT or die $!;
    close STDOUT or die $!;
    open STDOUT, '>', \$logged or die $!;
    clear_shown();
    answer('OK');
    Tk::Error( $mw, 'broken' );
    close STDOUT or die $!;
    open STDOUT, '>&', $out or die $!;
    is scalar( shown() ), 1, 'in a window';
    like $logged, qr/broken/, 'and in the log';
  };

done_testing;
