# records.t: adding, changing, selecting and clearing customer entries.
use strict;
use warnings;

use FindBin;                                 # finds the repo's folders
use Hash::Util qw(lock_hash unlock_hash);    # makes the form reject changes
use lib "$FindBin::Bin/lib";
use TestApp;                                 # the app in a temporary folder
use Test::More;                              # test functions

my @start = (
    row(
        0  => 'Adams',
        1  => 'Ann',
        2  => 'Rex',
        3  => '1 Elm St',
        4  => 'Boston',
        11 => 'Pug',
        12 => 'Dr Vee',
        17 => 'Tan'
    ),
    row( 0 => 'Baker', 1 => 'Bob', 2 => 'Fido', 13 => 'Shy' ),
    row( 0 => 'Clark', 1 => 'Cat', 2 => 'Spot' ),
);
load_app(@start);
my ( $db, $search, $admin ) = (
    $gui::database_entries_listbox,
    $gui::search_entries_listbox, $gui::admin_entries_listbox
);

################################################################################
#                                    Fields                                    #
################################################################################

subtest 'REQ-001: every field of an entry is kept' => sub {
    is_deeply [ rows($db) ], \@start, 'the list shows every column of the file';
    my @all = map { "value $_" } 0 .. 17;
    @all[ 10, 14, 15 ] = (
        '1/2/2024',
        'In: 1/3/24; Out: 1/4/24',
        'dhlpp-1/2/2030 rabies-1/2/2030'
    );
    write_db( @start, \@all );
    functions::reload_database();
    select_row( $db, 3 );
    fill( color => 'Blue' );
    answer('Ok');
    functions::save_entry();
    $all[17] = 'Blue';
    is_deeply [ ( read_db() )[3] ], [ \@all ],
      'a change to one field keeps the others';
    select_row( $db, 3 );
    my $notes = qq{Jos\x{e9} says "sit", then\nO\x{2019}Neil};
    $gui::notes_entry->Contents($notes);
    answer('Ok');
    functions::save_entry();
    functions::reload_database();
    is( ( rows($db) )[3][13],
        $notes, 'accents, quotes and line breaks survive' );
    write_db(@start);
    functions::reload_database();
    clear_shown();
};

################################################################################
#                                    Saving                                    #
################################################################################

subtest 'REQ-007: nothing changed' => sub {
    functions::save_entry();
    is last_title(), 'No Data Changed!', 'the user is told';
    clear_shown();
};

subtest 'REQ-002: required names' => sub {
    for my $missing ( 'last name', 'first name', 'pet name' ) {
        fill(
            'last name'  => 'Doe',
            'first name' => 'Dee',
            'pet name'   => 'Max',
            $missing     => ' '
        );
        functions::save_entry();
        is last_title(), 'Missing Required Fields!', "$missing is required";
        clear_shown();
    }
    is scalar( rows($db) ), 3, 'nothing was added';
};

subtest 'REQ-006: stray spaces do not make a new pet' => sub {
    functions::clear_all_fields();
    fill(
        'last name'  => ' Adams',
        'first name' => 'Ann ',
        'pet name'   => ' Rex '
    );
    functions::save_entry();
    is last_title(), 'Entry Already in Database!', 'typed again';
    functions::reload_database();
    clear_shown();
    write_db( row( 0 => 'Adams ', 1 => 'Ann', 2 => 'Rex' ) );
    functions::reload_database();
    select_row( $db, 0 );
    fill( city => 'Dover' );
    functions::save_entry();
    is_deeply [ map { @{$_}[ 0, 4 ] } read_db() ], [ 'Adams', 'Dover' ],
      'an entry stored with one is updated in place, without it';
    write_db(@start);
    functions::reload_database();
    clear_shown();
};

subtest 'REQ-006: a pet stored twice can be edited through either entry' =>
  sub {
    write_db(
        row( 0 => 'Adams', 1 => 'Ann', 2 => 'Rex' ),
        row( 0 => 'Adams', 1 => 'Ann', 2 => 'Rex ' ),
        row( 0 => 'Baker', 1 => 'Bob', 2 => 'Zed' )
    );
    functions::reload_database();
    select_row( $db, 1 );
    fill( city => 'Dover' );
    functions::save_entry();
    is last_title(), 'Entry Modified!', 'the second one is saved';
    is_deeply [ map { $_->[4] } read_db() ], [ '', 'Dover', '' ],
      'and only that one changes';
    select_row( $db, 2 );
    fill( 'last name' => 'Adams', 'first name' => 'Ann', 'pet name' => 'Rex' );
    functions::save_entry();
    is last_title(), 'Entry Already in Database!',
      'another pet still cannot take the name';
    functions::reload_database();
    write_db(@start);
    functions::reload_database();
    clear_shown();
  };

subtest 'REQ-001: a birth date is kept as written' => sub {
    for my $dob ( '2015', '5/2019', '1/2/2020 or so', '01-02-2020', '1/2/20' ) {
        write_db( row( 0 => 'Adams', 1 => 'Ann', 2 => 'Rex', 10 => $dob ) );
        functions::reload_database();
        select_row( $db, 0 );
        is $gui::current_entries{dob}, $dob, "the form shows $dob";
        fill( city => 'Dover' );
        functions::save_entry();
        is( ( read_db() )[0][10], $dob, 'and saving another field keeps it' );
    }
    select_row( $db, 0 );
    fill( dob => '' );
    functions::save_entry();
    is( ( read_db() )[0][10], '', 'it can be removed' );
    write_db(@start);
    functions::reload_database();
    clear_shown();
};

subtest 'REQ-001: shots the form cannot show are kept' => sub {
    my $shots = 'rabies-9/2 parvo-1/1/2030 civ-1/2/2030 Bordetella';
    write_db( row( 0 => 'Adams', 1 => 'Ann', 2 => 'Rex', 15 => $shots ) );
    functions::reload_database();
    for my $color (qw(Tan Red)) {
        select_row( $db, 0 );
        fill( color => $color );
        functions::save_entry();
        is(
            ( read_db() )[0][15],
            ' rabies-9/2 civ-1/2/2030 parvo-1/1/2030 Bordetella',
            'when the entry is saved'
        );
    }
    functions::clear_pet_data();
    fill( 'pet name' => 'Max' );
    functions::save_entry();
    is( ( grep { $_->[2] eq 'Max' } read_db() )[0][15],
        '', "but not for the owner's next pet" );
    write_db(@start);
    functions::reload_database();
    clear_shown();
};

subtest 'REQ-003, REQ-008: a new entry is added and saved' => sub {
    fill(
        'last name'  => 'Doe',
        'first name' => 'Dee',
        'pet name'   => 'Max',
        rabies       => '1/2/2030',
        fvrp         => '1/2/2030',
        bordetella   => '1/2/2030',
        civ          => '1/2/2030'
    );
    functions::save_entry();
    is last_title(), 'Entry Added!', 'the user is told';
    my @saved = read_db();
    is_deeply [ @{ $saved[3] }[ 0 .. 2 ] ], [qw(Doe Dee Max)],
      'it is in the file';
    is $saved[3][15],
      ' rabies-1/2/2030 fvrp-1/2/2030 bordetella-1/2/2030 civ-1/2/2030',
      'with its shots';
    clear_shown();
};

subtest 'REQ-003: another pet of the same owner is a new entry' => sub {
    fill( 'last name' => 'Doe', 'first name' => 'Dee', 'pet name' => 'Moe' );
    answer('Add New');
    functions::save_entry();
    is_deeply [ map { $_->[2] } read_db() ], [qw(Rex Fido Spot Max Moe)],
      'both are kept';
    answer('Yes');
    functions::admin_delete_entries();
    clear_shown();
};

subtest 'REQ-004: the selected entry is updated in place' => sub {
    select_row( $db, 1 );
    is $gui::current_entries{'pet name'}, 'Fido',
      'the form shows the selection';
    fill( city => 'Nashua' );
    functions::save_entry();
    is last_title(), 'Entry Modified!', 'the user is told';
    is( ( read_db() )[1][4], 'Nashua', 'the change is in the file' );
    is scalar( rows($db) ), 4, 'no entry was added';
    clear_shown();
};

subtest 'REQ-006: an existing pet is only changed from its own entry' => sub {
    functions::clear_all_fields();
    fill(
        'last name'  => 'ADAMS',
        'first name' => 'ann',
        'pet name'   => 'rex',
        city         => 'Elsewhere'
    );
    functions::save_entry();
    is last_title(), 'Entry Already in Database!',
      'a duplicate name is refused';
    is( ( rows($db) )[0][4], 'Boston', 'the entry is unchanged' );
    is $gui::status_label_text, 'Status: READY', 'and the app is ready again';
    clear_shown();

    select_row( $db, 0 );
    clear_shown();
    fill( 'in/out' => 'In: 1/1/24' );
    functions::save_entry();
    is last_title(), 'Entry Already in Database!',
      'a changed stay history is refused';
    answer('Yes');
    functions::clear_all_fields();
    clear_shown();
};

subtest 'REQ-004: updating from the search results and the admin list' => sub {
    $gui::search_entry_text = 'baker';
    functions::search_entries();
    fill( state => 'NH' );
    functions::save_entry();
    is( ( read_db() )[1][5],     'NH', 'a search result updates the database' );
    is( ( rows($search) )[0][5], 'NH', 'and the result itself' );

    fill( 'last name' => 'Evans', 'first name' => 'Eve', 'pet name' => 'Ace' );
    answer('Add New');
    functions::save_entry();
    is scalar( rows($db) ),     5, 'a new entry can start from a search result';
    is scalar( rows($search) ), 0, 'which leaves the search';

    select_row( $db, 0 );
    fill( 'in/out' => '' );
    functions::clear_all_fields();
    write_db(
        row( 0 => 'Adams', 1 => 'Ann', 2 => 'Rex',  14 => 'In: 1/2/24' ),
        row( 0 => 'Baker', 1 => 'Bob', 2 => 'Fido', 14 => 'In: 1/2/24' )
    );
    functions::reload_database();
    functions::admin_setup();
    select_row( $admin, 1 );
    fill( city => 'Keene' );
    functions::save_entry();
    is( ( read_db() )[1][4], 'Keene', 'the admin list updates the database' );
    is( ( rows($admin) )[1][4], 'Keene', 'and itself' );

    fill( 'last name' => 'Frost', 'first name' => 'Flo', 'pet name' => 'Bo' );
    answer('Add New');
    functions::save_entry();
    is $gui::listbox_tabs->raised, 'page1',
      'a new entry from the admin list returns to the main list';
    functions::admin_logout();
    select_row( $db, 0 );
    $db->selectionClear( 0, 'end' );
    $admin->selectionSet(0);
    fill( 'last name' => 'Green', 'first name' => 'Gil', 'pet name' => 'Jo' );
    answer('Add New');
    functions::save_entry();
    is( ( read_db() )[-1][0], 'Green', 'also when no longer logged in' );
    $admin->selectionClear( 0, 'end' );
    clear_shown();
    write_db(@start);
    functions::reload_database();
};

subtest 'REQ-004: sorting keeps the selected entry' => sub {
    my %list = (
        main   => sub { select_row( $db, 0 ); return $db },
        search => sub {
            $gui::search_selection  = 'all';
            $gui::search_entry_text = 'e';
            functions::search_entries();
            select_row( $search, 0 );
            return $search;
        },
    );
    for my $name ( sort keys %list ) {
        write_db( map { row( 0 => $_, 1 => 'Eve', 2 => "Pet $_" ) } qw(A B C) );
        functions::reload_database();
        my $list = $list{$name}->();
        $list->sort( 1, 2 );
        fill( city => 'Dover' );
        functions::save_entry();
        is last_title(), 'Entry Modified!', "$name: the entry is saved";
        is_deeply {
            map { @{$_}[ 0, 4 ] } read_db()
        }, { A => 'Dover', B => '', C => '' }, 'and no other one changes';
        functions::clear_search();
    }
    write_db(@start);
    functions::reload_database();
    clear_shown();
};

subtest 'REQ-005: a changed name renames the entry or adds a new one' => sub {
    my @pets = (
        row( 0 => 'Adams', 1 => 'Ann', 2 => 'Rex', 14 => 'In: 1/2/24' ),
        row( 0 => 'Baker', 1 => 'Bob', 2 => 'Ace', 14 => 'In: 1/3/24' )
    );
    my %list = (
        main   => sub { select_row( $db, 0 ); return $db },
        search => sub {
            $gui::search_selection  = 'all';
            $gui::search_entry_text = 'a';
            functions::search_entries();
            select_row( $search, 0 );
            return $search;
        },
        admin => sub {
            $gui::listbox_tabs->raise('page2');
            select_row( $admin, 0 );
            return $admin;
        },
    );
    my $start = sub {
        my ($name) = @_;
        $gui::listbox_tabs->raise('page1');
        functions::clear_search();
        write_db(@pets);
        functions::reload_database();
        my $list = $list{$name}->();
        fill( 'last name' => 'Zed' );
        clear_shown();
        return $list;
    };
    functions::admin_setup();
    for my $name (qw(main search admin)) {
        my $list = $start->($name);
        answer('Rename');
        functions::save_entry();
        is_deeply [ shown() ], [ 'Rename or Add?', 'Entry Modified!' ],
          "$name: the user is asked";
        is_deeply [ map { "@{$_}[ 0, 2, 14 ]" } read_db() ],
          [ 'Zed Rex In: 1/2/24', 'Baker Ace In: 1/3/24' ],
          'the entry is renamed and keeps its stays';
        is $gui::current_entries{'pet name'}, 'Rex', 'the form still shows it';
        my ($at) = @{ $list->curselection };
        is( ( $list->getRow($at) )[0], 'Zed', 'and so does the selection' );

        $start->($name);
        answer('Add New');
        functions::save_entry();
        is_deeply [ sort map { "@{$_}[ 0, 2, 14 ]" } read_db() ],
          [ 'Adams Rex In: 1/2/24', 'Baker Ace In: 1/3/24', 'Zed Rex ' ],
          "$name: a new entry starts without the other one's stays";

        for my $reply ( 'Cancel', undef ) {
            $start->($name);
            answer($reply);
            functions::save_entry();
            is_deeply [ read_db() ], \@pets, "$name: cancelling saves nothing";
            is $gui::current_entries{'last name'}, 'Zed',
              'and keeps what was typed';
        }
    }
    $start->('main');
    fill( 'last name' => 'baker', 'first name' => 'BOB', 'pet name' => 'ace' );
    functions::save_entry();
    is_deeply [ shown() ], ['Entry Already in Database!'],
      'the name of another entry is refused';
    for my $tab ( 'the admin tab', 'both tabs' ) {
        $start->('main');
        $gui::listbox_tabs->raise('page2');
        $gui::listbox_tabs->raise('page1') if $tab eq 'both tabs';
        answer('Rename');
        functions::save_entry();
        is_deeply [ map { "@{$_}[ 0, 2 ]" } read_db() ],
          [ 'Zed Rex', 'Baker Ace' ], "renaming works after opening $tab";
    }
    write_db( @pets, row( 0 => 'Clark', 1 => 'Cy', 2 => 'Max' ) );
    functions::reload_database();
    select_row( $db, 2 );
    $gui::listbox_tabs->raise('page2');
    fill( city => 'Dover' );
    functions::save_entry();
    is( ( read_db() )[2][4], 'Dover', 'and so does any other change' );
    is $gui::listbox_tabs->raised, 'page1',
      'which returns to the main list for a pet the admin tab does not list';
    $start->('main');
    answer( 'Yes', 'Cancel' );
    functions::admin_delete_entries();
    answer('Rename');
    functions::save_entry();
    is_deeply [ map { "@{$_}[ 0, 2 ]" } read_db() ],
      [ 'Zed Rex', 'Baker Ace' ], 'or after cancelling a deletion';
    $start->('main');
    fill( 'last name' => 'ADAMS' );
    functions::save_entry();
    is_deeply [ shown() ], ['Entry Modified!'],
      'capital letters are changed without asking';
    $start->('main');
    fill( 'last name' => 'Adams' );
    functions::clear_pet_data();
    fill( 'pet name' => 'Max' );
    functions::save_entry();
    is_deeply [ shown() ], ['Entry Added!'],
      'so is a new pet after the pet fields were cleared';
    answer('Yes');
    functions::admin_logout();
    write_db(@start);
    functions::reload_database();
    clear_shown();
};

subtest 'REQ-008: the user is told only after the entry is saved' => sub {
    for my $city (qw(Salem Dover)) {
        functions::clear_all_fields() if $city eq 'Salem';
        fill(
            'last name'  => 'Evans',
            'first name' => 'Ed',
            'pet name'   => 'Kit',
            city         => $city
        );
        my $saved;
        answer(
            sub {
                ($saved) = grep { $_->[2] eq 'Kit' } read_db();
                'Ok';
            }
        );
        functions::save_entry();
        is $saved->[4], $city, last_title();
    }
    write_db(@start);
    functions::reload_database();
    clear_shown();
};

subtest 'REQ-056, REQ-057: a failed save is reported' => sub {
    fill( 'last name' => 'Doe', 'first name' => 'Dee', 'pet name' => 'Max' );
    no warnings 'redefine';
    local *functions::store_shots = sub { die "broken\n" };
    like caught( \&functions::save_entry ), qr/save_entry: broken/,
      'the error reaches the user';
    functions::reload_database();
};

subtest 'REQ-056: shots that cannot be read are reported' => sub {
    lock_hash(%gui::current_entries);
    like caught( \&functions::store_shots ), qr/store_shots/,
      'the error reaches the user';
    unlock_hash(%gui::current_entries);
};

################################################################################
#                            Moving through the list                           #
################################################################################

subtest 'next and previous' => sub {
    $db->selectionClear( 0, 'end' );
    functions::next_entry();
    functions::previous_entry();
    is $db->curselection, undef, 'nothing happens without a selection';

    $gui::search_selection = 'all';
    my %prepare = (
        main   => [ $db, sub { } ],
        search => [
            $search,
            sub { $gui::search_entry_text = 'a'; functions::search_entries() }
        ],
        admin => [
            $admin,
            sub {
                functions::clear_search();
                $admin->insert( 'end', [ @{$_}, 0, '1/2/24' ] ) for @start;
            }
        ],
    );
    for my $name (qw(main search admin)) {
        my ( $listbox, $prepare ) = @{ $prepare{$name} };
        $prepare->();
        $db->selectionClear( 0, 'end' ) if $name ne 'main';
        select_row( $listbox, 0 );
        functions::previous_entry();
        is $listbox->curselection->[0], 0, "$name: previous stops at the first";
        functions::next_entry();
        is $listbox->curselection->[0], 1, "$name: next moves down";
        functions::previous_entry();
        is $listbox->curselection->[0], 0, "$name: previous moves up";
        my $last = $listbox->index('end') - 1;
        select_row( $listbox, $last );
        functions::next_entry();
        is $listbox->curselection->[0], $last, "$name: next stops at the last";
        select_row( $listbox, 0, 1 );
        functions::next_entry();
        functions::previous_entry();
        is scalar @{ $listbox->curselection }, 2,
          "$name: several selected rows stay selected";
        $listbox->selectionClear( 0, 'end' );
    }
    $admin->delete( 0, 'end' );
};

################################################################################
#                           Clearing and unsaved data                          #
################################################################################

subtest 'REQ-011: unsaved changes are never dropped silently' => sub {
    functions::reload_database();
    clear_shown();
    select_row( $db, 0 );
    fill( city => 'Changed' );
    for my $reply ( undef, 'Cancel' ) {
        answer($reply);
        select_row( $db, 1 );
        is $gui::current_entries{city}, 'Changed', 'cancel keeps the changes';
        is $db->curselection->[0],      0,         'and the selection';
        answer($reply);
        is functions::clear_all_fields(), 0, 'cancel stops clearing too';
    }
    answer('Yes');
    select_row( $db, 1 );
    is $gui::current_entries{'pet name'}, 'Fido', 'confirming moves on';

    functions::clear_all_fields();
    fill( city => 'New' );
    functions::reload_database();
    fill( city => 'New' );
    $db->selectionClear( 0, 'end' );
    answer('Cancel');
    select_row( $db, 1 );
    is $db->curselection, undef, 'cancel with no earlier selection leaves none';
    answer('Yes');
    is functions::clear_all_fields(), 1,  'confirming clears';
    is $gui::current_entries{city},   '', 'the form is empty';
    clear_shown();
};

subtest 'REQ-011: a new pet does not silently drop pet details' => sub {
    my $new_pet = sub { $gui::clear_pet_data_button->invoke };
    write_db(
        row(
            0  => 'Adams',
            1  => 'Ann',
            2  => 'Rex',
            13 => 'Shy',
            14 => 'In: 1/9/24'
        )
    );
    functions::reload_database();
    for my $change ( [ rabies => '1/2/2030' ], [ notes => '' ] ) {
        my ( $field, $value ) = @{$change};
        answer('Yes');
        functions::clear_all_fields();
        clear_shown();
        select_row( $db, 0 );
        fill( $field => $value );
        for my $reply ( undef, 'Cancel' ) {
            clear_shown();
            answer($reply);
            $new_pet->();
            is last_title(), 'Unsaved Data!', "$field: the user is asked";
            is $gui::current_entries{$field}, $value, 'cancel keeps the change';
            is $gui::current_entries{'pet name'}, 'Rex', 'and the pet';
            is $gui::city_entry->cget('-state'), 'disabled',
              'which stays locked';
        }
        answer('Yes');
        $new_pet->();
        is $gui::current_entries{'pet name'}, '',
          'confirming starts the new pet';
    }
    clear_shown();
    $new_pet->();
    is scalar( shown() ), 0, 'nothing is asked when no pet was entered yet';
    fill( 'pet name' => 'Zed' );
    answer('Cancel');
    $new_pet->();
    is $gui::current_entries{'pet name'}, 'Zed', 'one that was is asked about';

    answer('Yes');
    functions::clear_all_fields();
    write_db( row( 0 => 'Adams', 1 => 'Ann', 2 => 'Rex' ) );
    functions::reload_database();
    select_row( $db, 0 );
    fill( city => 'Dover' );
    clear_shown();
    $new_pet->();
    is scalar( shown() ), 0,
      'the owner stays, so changes to it are not asked about';
    is $gui::current_entries{city}, 'Dover', 'and are kept';
    write_db(@start);
    functions::reload_database();
    clear_shown();
};

subtest 'REQ-009: new pet for the same owner' => sub {
    select_row( $db, 0 );
    functions::clear_pet_data();
    is $gui::current_entries{'last name'}, 'Adams', 'the owner stays';
    is $gui::current_entries{$_}, '', "$_ is cleared"
      for 'pet name', 'breed', 'sex', 'vet', 'color', 'notes', 'in/out';
    functions::reload_database();
};

subtest 'REQ-009: new pet for the owner of a boarded one' => sub {
    my $boarded =
      row( 0 => 'Adams', 1 => 'Ann', 2 => 'Rex', 14 => 'In: 1/9/24' );
    write_db($boarded);
    functions::reload_database();
    select_row( $db, 0 );
    is $gui::city_entry->cget('-state'), 'disabled',
      'the boarded pet is locked';
    $gui::clear_pet_data_button->invoke;
    is $gui::current_entries{'last name'}, 'Adams', 'the owner stays';
    is $gui::city_entry->cget('-state'), 'normal',  'the new pet is not locked';
    fill( 'pet name' => 'Zed' );
    functions::save_entry();
    my ( $old, $new ) = sort { $a->[2] cmp $b->[2] } read_db();
    is_deeply $old, $boarded, 'the boarded pet is unchanged';
    is_deeply [ @{$new}[ 0 .. 2, 14 ] ], [ 'Adams', 'Ann', 'Zed', '' ],
      'the new one is added without stays';
    write_db();
    functions::reload_database();
    clear_shown();
};

subtest "REQ-020: a boarded pet's shots, birth date and notes can change" =>
  sub {
    write_db( row( 0 => 'Adams', 1 => 'Ann', 2 => 'Rex', 14 => 'In: 1/9/24' ) );
    functions::reload_database();
    select_row( $db, 0 );
    is $gui::city_entry->cget('-state'), 'disabled', 'other fields are locked';
    is $_->cget('-state'), 'normal', 'these are not'
      for $gui::rabies_entry, $gui::dob_entry,
      $gui::notes_entry->Subwidget('scrolled');
    fill( rabies => '1/2/2030', dob => '3/4/2020', notes => 'Shy' );
    functions::save_entry();
    is_deeply [ @{ ( read_db() )[0] }[ 10, 13, 14, 15 ] ],
      [ '3/4/2020', 'Shy', 'In: 1/9/24', ' rabies-1/2/2030' ],
      'and are saved';
    write_db();
    functions::reload_database();
    clear_shown();
  };

subtest 'REQ-010: known values are suggested' => sub {
    my %known = (
        Boston   => [ $gui::city_entry,  \@gui::autocomplete_city ],
        Pug      => [ $gui::breed_entry, \@gui::autocomplete_breed ],
        'Dr Vee' => [ $gui::vet_entry,   \@gui::autocomplete_vet ],
        Tan      => [ $gui::color_entry, \@gui::autocomplete_color ],
    );
    for my $value ( sort keys %known ) {
        my ( $widget, $values ) = @{ $known{$value} };
        push @{$values}, $value, ' ';
        functions::repopulate($widget);
        is_deeply $widget->{Configure}{all_choices_r}, [$value],
          "$value once, without blanks";
    }
};

################################################################################
#                               Handled failures                               #
################################################################################

subtest 'REQ-050: failures in form helpers are logged, not fatal' => sub {
    my @log;
    local $SIG{__WARN__} = sub { push @log, @_ };
    no warnings 'redefine';
    my $broken = sub { die "broken\n" };
    functions::add_autocomplete('text');
    functions::repopulate(undef);
    {
        local @gui::enable_disable_entries = ( \undef );
        functions::enable_disable_entries(1);
    }
    { local $gui::in_out_table; functions::parse_in_out_field('') }
    {
        local $gui::database_entries_listbox;
        functions::next_entry();
        functions::previous_entry();
    }
    {
        local $gui::notes_entry;
        functions::clear_pet_data();
        functions::unsaved_entries()
    }
    {
        local $gui::dhlpp_entry;
        functions::reset_date_entries();
        functions::parse_shots_fields('dhlpp-1/2/2030')
    }
    { local $gui::dob_entry; functions::parse_dob_field('1/2/2020') }
    functions::populate_entries(undef);
    {
        local *functions::unsaved_entries = $broken;
        functions::clear_all_fields();
        functions::search_entries()
    }
    {
        local $gui::search_entry_text      = 'x';
        local *functions::clear_all_fields = $broken;
        functions::search_entries()
    }
    { local $gui::status_bar; functions::clear_search() }
    for my $name (
        qw(add_autocomplete repopulate enable_disable_entries parse_in_out_field next_entry previous_entry
        clear_pet_data unsaved_entries reset_date_entries parse_shots_fields parse_dob_field populate_entries
        clear_all_fields search_entries clear_search)
      )
    {
        ok( ( grep { /in $name:/ } @log ), "$name logs the failure" );
    }
    ok( ( grep { /parsing shot: dhlpp-1\/2\/2030/ } @log ),
        'with the shot it was reading' );
    clear_shown();
};

done_testing;
