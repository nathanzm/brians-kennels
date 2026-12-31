# search.t: finding entries.
use strict;
use warnings;

use FindBin;       # finds the repo's folders
use lib "$FindBin::Bin/lib";
use TestApp;       # the app in a temporary folder
use Test::More;    # test functions

my @start = (
    row(
        0  => 'Baker',
        1  => 'Bob',
        2  => 'Zed',
        3  => '1 Elm St',
        7  => '603-1',
        14 => 'In: 1/2/24; Out: 1/5/24'
    ),
    row(
        0  => 'Adams',
        1  => 'Zoe',
        2  => 'Max',
        3  => '2 Oak St',
        8  => '603-2',
        14 => 'In: 2/2/24; Out: ?; In: ?'
    ),
    row(
        0  => 'Barnes',
        1  => 'Al',
        2  => 'Ace',
        3  => '3 Elm St',
        9  => '603-3',
        17 => 'Blue'
    ),
);
load_app(@start);
my $results = $gui::search_entries_listbox;

##
# find
#
# Args:
#   $field (string): the "Search by" choice
#   $text (string): what to look for
#
# Returns:
#   (list) the last names found, in display order
##
sub find {
    my ( $field, $text ) = @_;
    clear_shown();
    $gui::search_selection  = $field;
    $gui::search_entry_text = $text;
    functions::search_entries();
    return map { $_->[0] } rows($results);
}

subtest 'REQ-012: names match from their start, sorted' => sub {
    is_deeply [ find( last_name  => 'ba' ) ], [qw(Baker Barnes)], 'last name';
    is_deeply [ find( first_name => 'z' ) ],  ['Adams'],          'first name';
    is_deeply [ find( pet_name   => 'a' ) ],  ['Barnes'],         'pet name';
    is_deeply [ find( last_name  => 'aker' ) ], [], 'not in the middle';
};

subtest 'REQ-012: other fields match anywhere' => sub {
    is_deeply [ find( address => 'elm' ) ], [qw(Baker Barnes)], 'address';
    is_deeply [ find( phone => '603' ) ], [qw(Baker Adams Barnes)],
      'any phone number';
    is_deeply [ find( in_date  => '2/2/24' ) ], ['Adams'],  'in date';
    is_deeply [ find( out_date => '1/5' ) ],    ['Baker'],  'out date';
    is_deeply [ find( in_date  => '9/9' ) ],    [],         'no such in date';
    is_deeply [ find( out_date => '9/9' ) ],    [],         'no such out date';
    is_deeply [ find( all      => 'blue' ) ],   ['Barnes'], 'any field';
};

subtest 'REQ-012: search text is taken literally' => sub {
    write_db(
        row( 0 => 'Lee (Smith)', 1 => 'A.J.', 2 => 'C*', 7 => '(603) 1' ),
        row( 0 => 'Lee', 1 => 'AbJ', 2 => 'Cc' ),
    );
    functions::reload_database();
    is_deeply [ find( last_name  => 'lee (' ) ], ['Lee (Smith)'], 'last name';
    is_deeply [ find( first_name => 'a.j' ) ],   ['Lee (Smith)'], 'first name';
    is_deeply [ find( pet_name   => 'c*' ) ],    ['Lee (Smith)'], 'pet name';
    is_deeply [ find( all        => '(603' ) ],  ['Lee (Smith)'], 'any field';
    is $gui::status_label_text, 'Status: READY', 'the search finishes';
};

subtest 'REQ-012: an entry is listed once, however often it matches' => sub {
    my @two = (
        row(
            0  => 'Adams',
            7  => '603-1',
            8  => '603-2',
            9  => '603-3',
            14 => 'In: 1/1/24; Out: 1/2/24; In: 1/3/24; Out: 1/4/24'
        ),
        row( 0 => 'Baker' ),
    );
    write_db(@two);
    functions::reload_database();
    is_deeply [ find( in_date  => '/24' ) ], ['Adams'], 'in date';
    is_deeply [ find( out_date => '/24' ) ], ['Adams'], 'out date';
    is_deeply [ find( phone    => '603' ) ], ['Adams'], 'phone';
    $results->selectionSet( 0, 'end' );
    answer('Yes');
    functions::admin_delete_entries();
    is_deeply [ map { $_->[0] } read_db() ], ['Baker'],
      'so deleting all matches deletes nothing else';
    write_db(@start);
    functions::reload_database();
};

subtest 'REQ-012: the first match is shown' => sub {
    find( last_name => 'baker' );
    is $gui::current_entries{'pet name'}, 'Zed', 'in the form';
    is scalar( shown() ),                 0,     'without a message';
};

subtest 'REQ-012: a row picked while searching stays selected' => sub {
    no warnings 'redefine';
    my $update = Tk::ProgressBar->can('update');
    local *Tk::ProgressBar::update =
      sub { $results->selectionSet(1) if $results->index('end') > 1 };
    find( last_name => 'ba' );
    is $results->curselection->[0], 1, 'the pick is kept';
};

subtest 'REQ-013: an empty search is refused' => sub {
    find( last_name => '  ' );
    is last_title(), 'Empty Search Entered', 'with a message';
};

subtest 'REQ-014: no match' => sub {
    is_deeply [ find( last_name => 'nobody' ) ], [], 'nothing is listed';
    is last_title(), 'Not Found', 'with a message';
};

subtest 'REQ-015: a search can be cancelled' => sub {
    no warnings 'redefine';
    my $calls = 0;
    local *Tk::ProgressBar::update =
      sub { functions::clear_search() if ++$calls == 2 };
    is_deeply [ find( all => 'a' ) ], [], 'nothing stays listed';
    is scalar( shown() ),       0,  'without a message';
    is $gui::search_entry_text, '', 'and the search text is cleared';
};

subtest 'REQ-012: a new search replaces a running one' => sub {
    no warnings 'redefine';
    for my $text (qw(ba nobody)) {
        my $calls = 0;
        clear_shown();
        local *Tk::ProgressBar::update =
          sub { find( last_name => $text ) if ++$calls == 2 };
        find( all => 'a' );
        my @expected = $text eq 'ba' ? qw(Baker Barnes) : ();
        is_deeply [ map { $_->[0] } rows($results) ], \@expected,
          "$text: only the new results are listed";
        is scalar( shown() ), @expected ? 0 : 1, 'and reported once';
    }
};

subtest 'REQ-011: unsaved changes stop a search' => sub {
    functions::clear_search();
    functions::clear_all_fields();
    select_row( $gui::database_entries_listbox, 0 );
    fill( city => 'New' );
    is_deeply [ find( last_name => 'ba' ) ], [], 'until the user agrees';
    is last_title(), 'Unsaved Data!', 'which they are asked';
};

subtest 'REQ-012: opening the admin list ends the search' => sub {
    functions::reload_database();
    find( last_name => 'ba' );
    $gui::listbox_tabs->pageconfigure( 'page2', -state => 'normal' );
    $gui::listbox_tabs->raise($_) for qw(page1 page2);
    is scalar( rows($results) ), 0, 'no results are left';
    $gui::listbox_tabs->raise('page1');
    {
        no warnings qw(once redefine);
        local *Tk::ProgressBar::update =
          sub { $gui::listbox_tabs->raise('page2') if ( $_[1] // '' ) eq '' };
        find( last_name => 'ba' );
    }
    is scalar( rows($results) ), 0, 'nor when it was still running';
    $gui::listbox_tabs->raise($_) for qw(page1 page2);
};

subtest 'an unknown search field finds nothing' => sub {
    functions::reload_database();
    is_deeply [ find( other => 'ba' ) ], [], 'nothing is listed';
};

done_testing;
