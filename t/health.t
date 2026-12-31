# health.t: vaccination dates, age and the stay history in the form.
use strict;
use warnings;

use FindBin;        # finds the repo's folders
use lib "$FindBin::Bin/lib";
use TestApp;        # the app in a temporary folder
use Test::More;     # test functions
use Time::Piece;    # dates relative to today

load_app( row( 0 => 'Adams', 1 => 'Ann', 2 => 'Rex' ) );
functions::get_date();
functions::get_time();
like $gui::now_time, qr/^\d\d:\d\d:\d\d [AP]M$/, 'the clock shows the time';

my %shot = (
    dhlpp      => $gui::dhlpp_entry,
    rabies     => $gui::rabies_entry,
    bordetella => $gui::bordetella_entry,
    civ        => $gui::civ_entry,
    fvrp       => $gui::fvrp_entry,
);

##
# day
#
# Args:
#   $offset (int): days from today
#
# Returns:
#   (string) that date as the app writes it, m/d/yyyy
##
sub day {
    my ($offset) = @_;
    my $date =
      Time::Piece->strptime( $gui::now_date, '%m/%d/%Y' ) + 86400 * $offset;
    return join '/', $date->mon, $date->mday, $date->year;
}

subtest 'REQ-016, REQ-017: vaccination dates are marked' => sub {
    for my $name ( sort keys %shot ) {
        for my $case ( [ 1, 'green' ], [ 0, 'red' ], [ -1, 'red' ] ) {
            my ( $offset, $color ) = @{$case};
            functions::reset_date_entries();
            functions::parse_shots_fields( "$name-" . day($offset) );
            is $gui::current_entries{$name}, day($offset),
              "$name shows its date";
            is $shot{$name}->cget('-background'), $color,
              "$name, $offset days from today, is $color";
        }
        functions::reset_date_entries();
        functions::parse_shots_fields("$name-soon");
        is $gui::current_entries{$name}, 'soon',
          "$name without a readable date is shown as written";
        is $shot{$name}->cget('-background'), 'red', 'and marked';
        functions::reset_date_entries();
        my ( $m, $d, $y ) = split m{/}, day(400);
        functions::parse_shots_fields( "$name-$m/$d/" . $y % 100 );
        is $gui::current_entries{$name}, "$m/$d/" . $y % 100,
          "$name shows a two-digit year as written";
        is $shot{$name}->cget('-background'), 'green', 'and understands it';
    }
    my @log;
    local $SIG{__WARN__} = sub { push @log, @_ };
    functions::validate_shot_entry( $gui::civ_entry, 'soon' );
    is $gui::civ_entry->cget('-background'), 'red',
      'an unreadable date counts as expired';
    ok scalar(@log), 'and is logged';
};

subtest 'REQ-018: age outside the accepted range is marked' => sub {
    my $weeks = 7;
    for my $case (
        [ 17 * $weeks,     'red' ],
        [ 17 * $weeks + 1, 'white' ],
        [ 3649,            'white' ],
        [ 3650,            'red' ]
      )
    {
        my ( $age, $color ) = @{$case};
        functions::reset_date_entries();
        functions::parse_dob_field( day( -$age ) );
        is $gui::dob_entry->cget('-background'), $color,
          "$age days old is $color";
    }
    functions::parse_dob_field('unknown');
    local $SIG{__WARN__} = sub { };
    functions::validate_dob( $gui::dob_entry, 'unknown' );
    is $gui::dob_entry->cget('-background'), 'red',
      'an unreadable date is marked';
};

subtest 'REQ-018: a two-digit birth year is understood' => sub {
    my ( $m, $d, $y ) = split m{/}, day(-700);
    functions::parse_dob_field( "$m/$d/" . $y % 100 );
    is $gui::dob_entry->cget('-background'), 'white', 'as this century';
};

subtest 'the date picker opens in every month' => sub {
    for my $month ( 1 .. 12 ) {
        $gui::rabies_entry->set( m => $month, d => 1, y => 2024 );
        my %days =
          $gui::rabies_entry->_parseCalendar( $gui::rabies_entry->{_year},
            $gui::rabies_entry->{_month} );
        ok scalar( keys %days ), "month $month has days to pick";
    }
    functions::reset_date_entries();
};

subtest 'REQ-019: stay history' => sub {
    functions::parse_in_out_field(
        'In: 5/1/24; Out: 5/3/24 In: 1/9/24; Out: 1/10/24');
    is_deeply [ rows($gui::in_out_table) ],
      [ [ '1/9/24', '1/10/24' ], [ '5/1/24', '5/3/24' ] ], 'oldest first';
    is $gui::city_entry->cget('-state'), 'normal',
      'the form stays open for changes';
    functions::parse_in_out_field('Out: 1/10/24; In: x; Out: x');
    is_deeply [ map { $_->[1] } rows($gui::in_out_table) ], ['1/10/24'],
      'an out date alone is shown';
    functions::parse_in_out_field('no dates');
    is scalar( rows($gui::in_out_table) ), 0,
      'text without dates shows nothing';
};

subtest 'REQ-019: stays sort by date, however the year is written' => sub {
    functions::parse_in_out_field('In: 3/1/24; In: 1/5/2023; In: 2/1/98');
    is_deeply [ map { $_->[0] } rows($gui::in_out_table) ],
      [ '2/1/98', '1/5/2023', '3/1/24' ], 'and 98 is 1998';
    functions::enable_disable_entries(1);
};

subtest 'REQ-020: a boarded pet is locked' => sub {
    functions::parse_in_out_field('In: 1/9/24');
    is $gui::city_entry->cget('-state'), 'disabled',
      'owner and pet fields cannot change';
    is $gui::clear_pet_data_button->cget('-state'), 'normal',
      'but a new pet can be started';
    functions::enable_disable_entries(1);
    is $gui::city_entry->cget('-state'), 'normal',
      'until another entry is chosen';
    functions::admin_setup();
    functions::enable_disable_entries(0);
    is $gui::city_entry->cget('-state'), 'normal',
      'the admin can always change them';
};

done_testing;
