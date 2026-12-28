# health.t: vaccination dates, age and the stay history in the form.
use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/lib";
use TestApp;
use Test::More;
use Time::Piece;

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

subtest 'REQ-017, REQ-018: vaccination dates are marked' => sub {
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
        is $gui::current_entries{$name}, '', "$name without a date stays empty";
    }
    my @log;
    local $SIG{__WARN__} = sub { push @log, @_ };
    functions::validate_shot_entry( $gui::civ_entry, 'soon' );
    is $gui::civ_entry->cget('-background'), 'red',
      'an unreadable date counts as expired';
    ok scalar(@log), 'and is logged';
};

subtest 'REQ-019: age outside the accepted range is marked' => sub {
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

subtest 'REQ-020: stay history' => sub {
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

subtest 'REQ-021: a boarded pet is locked' => sub {
    functions::parse_in_out_field('In: 1/9/24');
    is $gui::city_entry->cget('-state'), 'disabled',
      'owner and pet fields cannot change';
    is $gui::clear_pet_data_button->cget('-state'), 'disabled',
      'nor can a new pet be started';
    functions::enable_disable_entries(1);
    is $gui::city_entry->cget('-state'), 'normal',
      'until another entry is chosen';
    functions::admin_setup();
    functions::enable_disable_entries(0);
    is $gui::city_entry->cget('-state'), 'normal',
      'the admin can always change them';
};

done_testing;
