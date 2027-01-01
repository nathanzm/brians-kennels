# printing.t: printing boarding slips.
use strict;
use warnings;

use FindBin;       # finds the repo's folders
use lib "$FindBin::Bin/lib";
use TestApp;       # the app in a temporary folder
use Test::More;    # test functions

functions::get_date();
my $today = $gui::now_date;
my @owner = ( 0 => 'Adams', 1 => 'Ann', 3 => '1 Elm St', 7 => '603-1' );
my @start = (
    row(
        @owner,
        2  => 'Rex',
        10 => '1/1/2020',
        11 => 'Pug',
        13 => 'Shy',
        15 => 'civ-1/2/2030',
        16 => 'M',
        17 => 'Tan'
    ),
    row( @owner, 2 => 'Ace', 14 => "In: $today" ),
    row( 0 => 'Baker', 1 => 'Bob', 2 => 'Zed' ),
    row( @owner, 2 => 'Bo' ),
);
load_app(@start);
my ( $db, $search, $admin ) = (
    $gui::database_entries_listbox,
    $gui::search_entries_listbox, $gui::admin_entries_listbox
);

##
# reset_app
#
# Puts the starting rows back and forgets earlier dialogs and slips.
##
sub reset_app {
    write_db(@start);
    functions::reload_database();
    clear_shown();
    @SYSTEM = ();
    unlink "$ROOT/temp.htm";
    return;
}

subtest 'REQ-021: printing checks the pet in' => sub {
    select_row( $db, 0 );
    functions::print_entry();
    like( ( read_db() )[0][14], qr/In: \Q$today\E/,
        'today is added and saved' );
    is $gui::city_entry->cget('-state'), 'disabled',
      'the pet now counts as boarded';
    my $slip = slurp("$ROOT/temp.htm");
    like $slip, qr/\Q$_\E/, "the slip has $_"
      for 'Adams, Ann', 'REX', 'PUG', 'SHY', '1 Elm St', '603-1', $today;
    is_deeply \@SYSTEM, [ "$ROOT/temp.htm" =~ tr{/}{\\}r ],
      'and opens for printing';

    clear_shown();
    functions::print_entry();
    my $stays = () = ( read_db() )[0][14] =~ /In:/g;
    is $stays, 1, 'a second print on the same day adds nothing';
    reset_app();
};

subtest 'REQ-021: a pet that left today can come back today' => sub {
    my $stay = "In: 1/2/2024; Out: $today";
    my %list = (
        main   => sub { select_row( $db, 0 ) },
        search => sub {
            $gui::search_selection  = 'pet_name';
            $gui::search_entry_text = 'rex';
            functions::search_entries();
        },
    );
    for my $name ( sort keys %list ) {
        write_db( row( @owner, 2 => 'Rex', 14 => $stay ) );
        functions::reload_database();
        $list{$name}->();
        functions::print_entry() for 1 .. 2;
        is(
            ( read_db() )[0][14],
            "$stay; In: $today",
            "$name: the new stay is recorded once"
        );
    }
    reset_app();
};

subtest 'REQ-022: printing asks before it adds a stay to an open one' => sub {
    my %list = (
        main   => sub { select_row( $db, 0 ) },
        search => sub {
            $gui::search_selection  = 'pet_name';
            $gui::search_entry_text = 'rex';
            functions::search_entries();
        },
        admin => sub {
            functions::admin_setup();
            $gui::listbox_tabs->raise('page2');
            select_row( $admin, 1 );
        },
    );
    my $open = 'In: 1/2/2024';
    for my $name (qw(main search admin)) {
        for my $case (
            [ 'Print Again', 1, $open ],
            [ 'New Stay',    1, "$open; In: $today" ],
            [ 'Cancel',      0, $open ],
            [ undef,         0, $open ]
          )
        {
            my ( $reply, $printed, $stays ) = @{$case};
            $gui::listbox_tabs->raise('page1');
            write_db(
                row( 0 => 'Abel', 1 => 'Al', 2 => 'Bix', 14 => 'In: 1/3/24' ),
                row( @owner, 2 => 'Rex', 14 => $open ) );
            functions::reload_database();
            $list{$name}->();
            select_row( $db, 1 ) if $name eq 'main';
            clear_shown();
            @SYSTEM = ();
            my $default;
            answer(
                sub {
                    $default = $_[0]->{default_button}->cget('-text');
                    return $reply;
                }
            );
            functions::print_entry();
            my $button = $reply // 'closing it';
            is $default, 'New Stay', 'a new stay is the default';
            is_deeply [ shown() ], ['Pet Still Checked In'],
              "$name: the user is asked";
            is scalar(@SYSTEM), $printed, "$button: slips printed";
            is( ( read_db() )[1][14], $stays, 'and the stays are right' );
            is $gui::current_entries{'pet name'}, 'Rex',
              'the same pet stays in the form';
        }
        functions::clear_search();
    }
    functions::admin_logout();
    $gui::listbox_tabs->raise('page1');
    write_db( row( @owner, 2 => 'Rex', 14 => "$open; In: $today" ) );
    functions::reload_database();
    select_row( $db, 0 );
    clear_shown();
    functions::print_entry();
    is_deeply [ shown() ], [], 'nothing is asked when it was checked in today';
    reset_app();
};

subtest 'REQ-022: a pet listed with two open stays is asked about once' => sub {
    write_db( row( @owner, 2 => 'Rex', 14 => 'In: 1/2/2024; In: 1/9/2024' ) );
    functions::reload_database();
    functions::admin_setup();
    $gui::listbox_tabs->raise('page2');
    select_row( $admin, 0, 1 );
    clear_shown();
    answer( 'New Stay', 'New Stay' );
    functions::print_entry();
    is scalar( shown() ), 1, 'one question, as for one pet';
    is(
        ( read_db() )[0][14],
        "In: 1/2/2024; In: 1/9/2024; In: $today",
        'one new stay'
    );
    $gui::listbox_tabs->raise('page1');
    functions::admin_logout();
    reset_app();
};

subtest 'REQ-021: sorting before printing keeps the pet in the form' => sub {
    select_row( $db, 0 );
    my $pet = $gui::current_entries{'pet name'};
    $db->sort( 1, 2 );
    isnt( ( $db->getRow(0) )[2], $pet, 'the row moved' );
    functions::print_entry();
    is $gui::current_entries{'pet name'}, $pet, 'the same pet is shown';
    is_deeply [ sort map { $_->[2] } grep { $_->[14] ne '' } read_db() ],
      [ 'Ace', $pet ], 'and only that pet is checked in';
    reset_app();
};

subtest 'REQ-021: a missing in date does not hide a new stay' => sub {
    for my $stays ( 'Out: 1/9/24', 'In: 1/1/24; Out: 1/2/24 Out: 1/4/24' ) {
        write_db( row( @owner, 2 => 'Rex', 14 => $stays ) );
        functions::reload_database();
        select_row( $db, 0 );
        functions::print_entry() for 1 .. 2;
        is(
            ( read_db() )[0][14],
            "$stays; In: $today",
            "$stays: checked in once"
        );
        is $gui::city_entry->cget('-state'), 'disabled', 'the pet is locked';
        is_deeply [ ( rows($gui::in_out_table) )[-1] ], [ [ $today, '' ] ],
          'the open stay is shown';
        functions::admin_setup();
        is_deeply [ map { $_->[-1] } rows($admin) ], [$today],
          'and the admin can check it out';
        functions::admin_logout();
    }
    write_db(
        map { row( @owner, 2 => $_->[0], 14 => $_->[1] ) }
          [ 'Ace', 'In: 12/30/19; Out: 1/2/19' ],
        [ 'Bo', 'Out: 1/9/24; In: 1/8/24' ]
    );
    functions::reload_database();
    functions::admin_setup();
    is_deeply [ rows($admin) ], [], 'old stays with a wrong date stay closed';
    functions::admin_logout();
    reset_app();
};

subtest 'REQ-023: one slip for several pets of one owner' => sub {
    my %list = (
        main   => sub { return $db },
        search => sub {
            $gui::search_selection  = 'last_name';
            $gui::search_entry_text = 'adams';
            functions::search_entries();
            return $search;
        },
    );
    for my $name ( sort keys %list ) {
        write_db( map { row( @owner, 2 => $_ ) } qw(Ace Bo Cy Dot) );
        functions::reload_database();
        my $list = $list{$name}->();
        select_row( $list, 1 );
        $list->selectionSet( 2, 3 );
        $list->sort( 1, 2 );
        answer('Print');
        functions::print_entry();
        like slurp("$ROOT/temp.htm"), qr/DOT, CY, BO/, "$name: all are named";
        my %stays = map { $_->[2] => $_->[14] } read_db();
        my $new   = "; In: $today";
        is_deeply \%stays, { Ace => '', Bo => $new, Cy => $new, Dot => $new },
          'all are checked in, and no other';
        is $gui::current_entries{'pet name'}, 'Bo',
          'the form keeps its pet, even after sorting';
        is $gui::city_entry->cget('-state'), 'disabled', 'which is locked';
        functions::clear_search();
    }

    select_row( $db, 1 );
    $db->selectionSet( 0, 2 );
    $db->selectionClear(1);
    answer('Print');
    functions::print_entry();
    isnt $gui::current_entries{'pet name'}, 'Cy',
      'a pet that is not selected any more leaves the form';
    reset_app();
};

subtest 'REQ-024: a slip for several pets is confirmed' => sub {
    my $text;
    for my $reply ( undef, 'Cancel', 'Print' ) {
        reset_app();
        select_row( $db, 0 );
        $db->selectionSet(1);
        answer( sub { $text = $_[0]->cget('-text'); return $reply } );
        functions::print_entry();
        my $printed = ( $reply // '' ) eq 'Print';
        is_deeply [ shown() ], ['Print One Slip for Several Pets?'],
          'the user is asked';
        is scalar(@SYSTEM), $printed ? 1 : 0, 'only yes prints';
        is(
            ( read_db() )[0][14],
            $printed ? "; In: $today" : '',
            'and checks in'
        );
    }
    like $text, qr/^Rex: new stay/m,           'who is checked in';
    like $text, qr/^Ace: already checked in/m, 'and who already was';

    write_db(
        row( @owner, 2 => 'Rex', 14 => 'In: 1/2/24' ),
        row( @owner, 2 => 'Ace', 14 => 'In: 1/2/24' )
    );
    functions::reload_database();
    clear_shown();
    select_row( $db, 0 );
    $db->selectionSet(1);
    answer( 'New Stay', 'Print Again',
        sub { $text = $_[0]->cget('-text'); return 'Print' } );
    functions::print_entry();
    like $text, qr/^Ace: already.*^Rex: new stay/ms,
      'after the questions about open stays';
    reset_app();
};

subtest 'REQ-025: pets of different owners are refused' => sub {
    select_row( $db, 0 );
    $db->selectionSet(2);
    functions::print_entry();
    is last_title(),    'Owners Mismatch', 'with a message';
    is scalar(@SYSTEM), 0,                 'nothing is printed';
    is_deeply [ rows($db) ], \@start, 'nobody is checked in';
    reset_app();
};

subtest 'REQ-026, REQ-027: when printing is refused' => sub {
    functions::print_entry();
    is last_title(), 'No Selection', 'nothing selected';
    fill( city => 'New' );
    functions::print_entry();
    is last_title(),    'Unsaved Data', 'unsaved changes';
    is scalar(@SYSTEM), 0,              'nothing is printed';
    reset_app();
};

subtest 'REQ-029: the slip shows text as entered' => sub {
    write_db(
        row(
            0  => 'A<b>',
            1  => 'Ann',
            2  => 'Rex',
            12 => "O\x{2019}Neil & Jos\x{e9}",
            13 => "one\ntwo"
        )
    );
    functions::reload_database();
    select_row( $db, 0 );
    functions::print_entry();
    my $slip = slurp("$ROOT/temp.htm");
    like $slip, qr/A&#60;b&#62;, Ann/,            'not as HTML';
    like $slip, qr/O&#8217;Neil &#38; Jos&#233;/, 'in any character set';
    like $slip, qr/ONE\nTWO/,                     'and keeps line breaks';
    reset_app();
};

subtest 'REQ-028: chosen services are marked' => sub {
    select_row( $db, 1 );
    functions::print_entry();
    unlike slurp("$ROOT/temp.htm"), qr/GROOM|WALK|PLAYGROUP|insert_/,
      'none by default';
    ( $gui::grooming_print, $gui::walk_print, $gui::playgroup_print ) =
      ( 1, 1, 1 );
    functions::print_entry();
    like slurp("$ROOT/temp.htm"), qr/$_/, "$_ when chosen"
      for qw(GROOM WALK PLAYGROUP);
    reset_app();
};

subtest 'REQ-021: printing from the search results' => sub {
    $gui::search_selection  = 'pet_name';
    $gui::search_entry_text = 'rex';
    functions::search_entries();
    functions::print_entry() for 1 .. 2;
    is( ( read_db() )[0][14],     "; In: $today", 'checks the pet in once' );
    is( ( rows($search) )[0][14], "; In: $today", 'and updates the result' );
    $gui::search_selection  = 'all';
    $gui::search_entry_text = 'e';
    functions::search_entries();
    $search->selectionSet( 0, 'end' );
    clear_shown();
    functions::print_entry();
    is last_title(), 'Owners Mismatch', 'different owners are refused here too';
    reset_app();
};

subtest 'REQ-021: printing from the admin list' => sub {
    write_db( row( @owner, 2 => 'Rex', 14 => 'In: 1/2/24' ),
        $start[1], row( 0 => 'Baker', 1 => 'Bob', 2 => 'Zed' ) );
    functions::reload_database();
    functions::admin_setup();
    $gui::listbox_tabs->raise('page2');
    $gui::listbox_tabs->raise('page1');
    select_row( $db, 2 );
    functions::print_entry();
    is $gui::current_entries{'pet name'}, 'Zed',
      'printing from the main list keeps that pet in the form';
    is( ( rows($admin) )[-1][2], 'Zed', 'and adds it to the admin list' );
    $db->selectionClear( 0, 'end' );
    select_row( $admin, 0, $admin->index('end') - 1 );
    clear_shown();
    functions::print_entry();
    is last_title(), 'Owners Mismatch', 'different owners are refused here too';
    functions::admin_logout();
    reset_app();
};

subtest 'REQ-056: failures reach the user' => sub {
    select_row( $db, 1 );
    rename "$ROOT/gdrive/template.htm", "$ROOT/gdrive/kept" or die $!;
    like caught( \&functions::print_entry ), qr/Unable to open print template/,
      'a missing template';
    rename "$ROOT/gdrive/kept", "$ROOT/gdrive/template.htm" or die $!;
    like no_file( "$ROOT/temp.htm", \&functions::print_entry ),
      qr/Unable to open temp printout/, 'an unwritable slip';
    like caught( sub { functions::set_sub_data( [], [] ) } ), qr/set_sub_data/,
      'bad slip data';
    like caught( sub { functions::check_selection_owners(undef) } ),
      qr/check_selection_owners/, 'an unreadable selection';
};

done_testing;
