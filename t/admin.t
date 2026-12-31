# admin.t: the password, the list of boarded pets, checking out and deleting.
use strict;
use warnings;

use FindBin;       # finds the repo's folders
use lib "$FindBin::Bin/lib";
use TestApp;       # the app in a temporary folder
use Test::More;    # test functions

my @start = (
    row(
        0  => 'Adams',
        1  => 'Ann',
        2  => 'Rex',
        14 => 'In: 1/2/2024; Out: 1/5/2024; In: 3/1/2024; In: 2/1/2024'
    ),
    row(
        0  => 'Baker',
        1  => 'Bob',
        2  => 'Zed',
        14 => 'In: 1/2/2024; Out: 1/5/2024; In: x; Out: x'
    ),
    row( 0 => 'Clark', 1 => 'Cat', 2 => 'Bo', 14 => 'In: 4/1/2024' ),
    row(
        0  => 'Davis',
        1  => 'Dan',
        2  => 'Max',
        14 => 'Out: 5/1/2024; Out: 4/1/2024'
    ),
);
load_app(@start);
my ( $db, $search, $admin ) = (
    $gui::database_entries_listbox,
    $gui::search_entries_listbox, $gui::admin_entries_listbox
);
my $config = "$ROOT/gdrive/config";

##
# type_password
#
# Args:
#   $button (string): the button to press afterwards
#   @typed (list): current, new and repeated new password
#
# Returns:
#   (code ref) a reply for answer()
##
sub type_password {
    my ( $button, @typed ) = @_;
    return sub {
        (
            $gui::admin_password, $gui::admin_password_new,
            $gui::admin_password_new_confirm
        ) = @typed;
        return $button;
    };
}

##
# reset_app
#
# Puts the starting rows back and forgets earlier dialogs.
##
sub reset_app {
    write_db(@start);
    functions::reload_database();
    clear_shown();
    return;
}

################################################################################
#                                   Password                                   #
################################################################################

subtest 'REQ-030: admin mode needs the password' => sub {
    for my $reply ( undef, 'Cancel' ) {
        answer($reply);
        functions::admin_login();
        is $gui::title->cget('-text'), "Welcome to Brian's Kennels!",
          'closing the window does nothing';
    }
    for my $reply ( undef, 'Cancel' ) {
        answer( type_password( 'Login', 'wrong' ), $reply );
        functions::admin_login();
        is last_title(), 'Invalid Current Password',
          'a wrong password is refused';
        is $gui::menu_admin_logout->cget('-state'), 'disabled',
          'admin mode stays off';
    }
    answer(
        type_password( 'Login', 'wrong' ), 'Retry',
        type_password( 'Login', 'admin' ), 'Ok'
    );
    functions::admin_login();
    is last_title(), 'Login Successful', 'the right one works after a retry';
    is $gui::title->cget('-text'), 'Welcome, Brian!',     'admin mode is on';
    is $gui::menu_admin_logout->cget('-state'), 'normal', 'with its menu';
};

subtest 'REQ-038: logging out' => sub {
    select_row( $db, 3 );
    fill( city => 'New' );
    answer('Cancel');
    functions::admin_logout();
    is $gui::title->cget('-text'), 'Welcome, Brian!',
      'unsaved changes can stop it';
    answer('Yes');
    functions::admin_logout();
    is $gui::menu_admin_request_save->cget('-state'), 'disabled',
      'the admin menu is off';
    is $gui::listbox_tabs->pagecget( 'page2', '-state' ), 'disabled',
      'and the admin list';
    clear_shown();
};

subtest 'REQ-036, REQ-037, REQ-045, REQ-052: changing the password' => sub {
    my $before = slurp($config);
    for my $reply ( undef, 'Cancel' ) {
        answer($reply);
        functions::admin_change_password();
        answer( type_password( 'Change', 'wrong', 'new', 'new' ), $reply );
        functions::admin_change_password();
        is last_title(), 'Invalid Current Password',
          'the current password is needed';
        answer( type_password( 'Change', 'admin', 'new', 'other' ), $reply );
        functions::admin_change_password();
        is last_title(), 'New Passwords Mismatch',
          'the new one must match its repeat';
        clear_shown();
        answer( type_password( 'Change', 'admin', '', '' ), $reply );
        functions::admin_change_password();
        is last_title(), 'New Passwords Mismatch', 'and cannot be empty';
    }
    is slurp($config), $before, 'nothing changed so far';
    answer(
        type_password( 'Change', 'wrong', 'new', 'new' ),
        'Retry',
        type_password( 'Change', 'admin', 'new', 'other' ),
        'Retry',
        type_password( 'Change', 'admin', 'new-secret', 'new-secret' )
    );
    my $logged = '';
    open my $log, '>', \$logged or die $!;
    {
        local ( *STDOUT, *STDERR ) = ( $log, $log );
        functions::admin_change_password();
        print "end\n";
    }
    close $log or die $!;
    like $logged, qr/end/, 'output was captured';
    unlike $logged, qr/new-secret|wrong|other|PBKDF2/,
      'and has no password or hash in it';
    is last_title(), 'Password Updated', 'retrying until it is right works';
    my $after = slurp($config);
    like $after, qr/^\{X-PBKDF2\}HMACSHA2\+512:/,
      'only a salted hash is stored';
    unlike $after, qr/new-secret/, 'never the password';
    $gui::admin_password = 'new-secret';
    ok functions::validate_password(), 'the new password works';
    $gui::admin_password = 'admin';
    ok !functions::validate_password(), 'the old one does not';
    spew( $config, $before );
    clear_shown();
};

subtest 'REQ-046: typed passwords are hidden' => sub {
    my $fields = 0;
    my @queue =
      ( $gui::admin_login_window, $gui::admin_change_password_window );
    while ( my $widget = shift @queue ) {
        push @queue, $widget->children;
        next if ref $widget ne 'Tk::Entry';
        $fields++;
        is $widget->cget('-show'), '*', 'a password field shows stars';
    }
    is $fields, 4, 'all four fields were checked';
};

################################################################################
#                                 Boarded pets                                 #
################################################################################

subtest 'REQ-031: the admin sees who is boarded' => sub {
    reset_app();
    functions::admin_setup();
    is_deeply [ map { "$_->[0] $_->[-1]" } rows($admin) ],
      [ 'Adams 2/1/2024', 'Adams 3/1/2024', 'Clark 4/1/2024' ],
      'one row per open stay, with its in date';
};

subtest 'REQ-032, REQ-033: checking pets out' => sub {
    $gui::admin_out_date = '';
    functions::admin_set_out();
    is last_title(), 'No Out Date Set!', 'a date is needed';
    $gui::admin_out_date = '02/15/2024';
    functions::admin_set_out();
    is last_title(), 'No selection made!', 'so is a pet';

    select_row( $admin, 2 );
    functions::admin_set_out();
    is last_title(), 'Invalid Out Date for Selected Entry!',
      'the date cannot be before the stay began';
    is_deeply [ read_db() ], \@start, 'nothing is saved';

    for my $reply ( undef, 'Cancel' ) {
        fill( city => 'New' );
        answer($reply);
        functions::admin_set_out();
        is_deeply [ read_db() ], \@start, 'unsaved changes can stop it';
    }
    clear_shown();
    write_db( row( 0 => 'Adams', 1 => 'Ann', 2 => 'Rex', 14 => 'In: 1/2/2024' ),
        row( 0 => 'Davis', 1 => 'Dan', 2 => 'Max' ) );
    functions::reload_database();
    select_row( $admin, 0 );
    fill( city => 'New' );
    answer('Yes');
    functions::admin_set_out();
    is(
        ( read_db() )[0][14],
        'In: 1/2/2024; Out: 02/15/2024',
        'the out date is saved'
    );
    is scalar( rows($admin) ), 0, 'and the pet leaves the list';
    write_db( row( 0 => 'Adams', 1 => 'Ann', 2 => 'Rex', 14 => 'In: 1/2/24' ) );
    functions::reload_database();
    select_row( $admin, 0 );
    functions::admin_set_out();
    is(
        ( read_db() )[0][14],
        'In: 1/2/24; Out: 02/15/2024',
        'an in date with a two-digit year works too'
    );
    reset_app();
};

subtest 'REQ-032, REQ-035: only the pet that was picked is changed' => sub {
    my @three = (
        row( 0 => 'Adams', 1 => 'Ann', 2 => 'Rex', 14 => 'In: 1/2/24' ),
        row( 0 => 'Baker', 1 => 'Bob', 2 => 'Ace', 14 => 'In: 1/3/24' ),
        row( 0 => 'Clark', 1 => 'Cat', 2 => 'Max' )
    );
    my %action = (
        'checking out' => sub {
            $gui::admin_out_date = '02/15/2024';
            functions::admin_set_out();
        },
        'deleting' => sub {
            answer('Yes');
            functions::admin_delete_entries();
        },
    );
    for my $name ( sort keys %action ) {
        write_db(@three);
        functions::reload_database();
        $gui::listbox_tabs->raise('page2');
        $db->delete(0);
        select_row( $admin, 0 );
        like caught( $action{$name} ), qr/changed since it was listed/,
          "$name a pet that is gone is refused";
        is_deeply [ read_db() ], \@three, 'and nothing is saved';
        clear_shown();
    }

    write_db(@three);
    functions::reload_database();
    $gui::listbox_tabs->raise('page2');
    functions::clear_all_fields();
    fill( 'last name' => 'Davis', 'first name' => 'Di', 'pet name' => 'Fay' );
    functions::save_entry();
    is $gui::listbox_tabs->raised, 'page1',
      'adding a pet returns to the main list, where it is selected';
    $gui::listbox_tabs->raise('page2');
    select_row( $admin, 1 );
    answer('Yes');
    functions::admin_delete_entries();
    is_deeply [ map { $_->[2] } read_db() ], [qw(Rex Max Fay)],
      'so deleting from the admin list takes the pet picked there';
    $gui::listbox_tabs->raise('page1');
    reset_app();
};

subtest 'REQ-034: the oldest open stay is checked out first' => sub {
    my $open = 'In: 12/1/2023; In: 1/20/2024';
    for my $case (
        [ [1],      ['Older Stay Still Open!'], $open,                    3 ],
        [ [0],      [],                         "$open; Out: 02/15/2024", 2 ],
        [ [ 0, 1 ], [], "$open; Out: 02/15/2024; Out: 02/15/2024",        1 ]
      )
    {
        my ( $rows, $messages, $stays, $left ) = @{$case};
        write_db(
            row( 0 => 'Adams', 1 => 'Ann', 2 => 'Rex', 14 => $open ),
            row( 0 => 'Baker', 1 => 'Bob', 2 => 'Ace', 14 => 'In: 11/1/23' )
        );
        functions::reload_database();
        select_row( $admin, @{$rows} );
        clear_shown();
        $gui::admin_out_date = '02/15/2024';
        functions::admin_set_out();
        is_deeply [ shown() ], $messages, "rows @{$rows}: messages";
        is( ( read_db() )[0][14], $stays, 'out dates' );
        is scalar( rows($admin) ), $left, 'stays still open';
    }
    is_deeply [ map { $_->[2] } rows($admin) ], ['Ace'],
      'another pet does not matter';
    reset_app();
};

subtest 'REQ-031: in dates sort by date' => sub {
    write_db( map { row( 0 => $_, 14 => "In: $_" ) }
          qw(12/1/2025 01/05/2026 2/1/25) );
    functions::reload_database();
    $admin->sort( 0, $admin->columnIndex('end') );
    is_deeply [ map { $_->[-1] } rows($admin) ],
      [qw(2/1/25 12/1/2025 01/05/2026)], 'oldest first';
    reset_app();
};

subtest 'REQ-032, REQ-035: the admin list follows the main list' => sub {
    my %change = (
        'sorting it'   => sub { $db->sort( 0, 2 ) },
        'adding to it' => sub {
            functions::clear_all_fields();
            fill(
                'last name'  => 'Aaron',
                'first name' => 'Al',
                'pet name'   => 'Fay'
            );
            functions::save_entry();
        },
    );
    my %action = (
        'checks out' => sub {
            $gui::admin_out_date = '02/15/2024';
            functions::admin_set_out();
            return map { $_->[2] } grep { $_->[14] =~ /Out/ } read_db();
        },
        'deletes' => sub {
            answer('Yes');
            functions::admin_delete_entries();
            my %left = map { $_->[2] => 1 } read_db();
            return grep { !$left{$_} } qw(Rex Ace Max);
        },
    );
    for my $change ( sort keys %change ) {
        for my $action ( sort keys %action ) {
            $gui::listbox_tabs->raise('page1');
            write_db(
                row( 0 => 'Adams', 1 => 'Ann', 2 => 'Rex', 14 => 'In: 1/2/24' ),
                row( 0 => 'Baker', 1 => 'Bob', 2 => 'Ace' ),
                row( 0 => 'Clark', 1 => 'Cat', 2 => 'Max' )
            );
            functions::reload_database();
            $change{$change}->();
            clear_shown();
            $gui::listbox_tabs->raise('page2');
            select_row( $admin, 0 );
            is $gui::current_entries{'pet name'}, 'Rex', 'the pet is picked';
            is_deeply [ $action{$action}->() ], ['Rex'],
              "after $change, the admin $action that pet";
        }
    }
    $gui::listbox_tabs->raise('page1');
    reset_app();
};

################################################################################
#                                   Deleting                                   #
################################################################################

subtest 'REQ-035: deleting needs confirmation' => sub {
    functions::admin_delete_entries();
    is last_title(), 'No Selection for Deletion', 'and a selection';
    fill( city => 'New' );
    for my $reply ( undef, 'Cancel' ) {
        answer($reply);
        functions::admin_delete_entries();
        is last_title(), 'Unsaved Data!', 'unsaved changes can stop it';
    }
    answer('Yes');
    functions::admin_delete_entries();
    reset_app();
    my %prepare = (
        main   => sub { select_row( $db, 0, 2 ) },
        search => sub {
            $gui::search_selection  = 'all';
            $gui::search_entry_text = 'a';
            functions::search_entries();
            select_row( $search, 0, 2 );
        },
        admin => sub { select_row( $admin, 0, 1, 2 ) },
    );
    for my $name (qw(main search admin)) {
        for my $reply ( undef, 'Cancel' ) {
            $prepare{$name}->();
            answer($reply);
            functions::admin_delete_entries();
            is_deeply [ read_db() ], \@start,
              "$name: nothing is deleted without a yes";
        }
        $prepare{$name}->();
        answer('Yes');
        functions::admin_delete_entries();
        is_deeply [ map { $_->[0] } read_db() ], [qw(Baker Davis)],
          "$name: the selected entries are gone";
        reset_app();
    }
};

################################################################################
#                                   Failures                                   #
################################################################################

subtest 'REQ-056: failures reach the user' => sub {
    like no_file( $config, \&functions::generate_password ),
      qr/Unable to open for writing/, 'an unwritable password file';
    rename $config, "$config.kept" or die $!;
    like caught( \&functions::validate_password ),
      qr/Unable to open for reading/, 'a missing password file';
    rename "$config.kept", $config or die $!;
    no warnings 'redefine';
    {
        local *functions::clear_all_fields = sub { die "broken\n" };
        like caught( \&functions::admin_logout ), qr/admin_logout: broken/,
          'logging out'
    }
    {
        local $gui::admin_login_window;
        like caught( \&functions::admin_login ), qr/admin_login/, 'logging in'
    }
    {
        local $gui::admin_change_password_window;
        like caught( \&functions::admin_change_password ),
          qr/admin_change_password/, 'changing the password'
    }
    {
        local $gui::title_frame;
        like caught( \&functions::admin_setup ), qr/admin_setup/,
          'entering admin mode'
    }
    {
        local $gui::status_bar;
        like caught( \&functions::populate_admin_listbox ),
          qr/populate_admin_listbox/, 'listing boarded pets'
    }
    {
        local $gui::mw;
        like caught( \&functions::admin_delete_entries ),
          qr/admin_delete_entries/, 'deleting'
    }
    {
        local $gui::admin_entries_listbox;
        like caught( \&functions::admin_set_out ), qr/admin_set_out/,
          'checking out'
    }
};

done_testing;
