# storage.t: reading and saving the database, backups and logs.
use strict;
use warnings;

use FindBin;                     # finds the repo's folders
use lib "$FindBin::Bin/lib";
use TestApp;                     # the app in a temporary folder
use Cwd 'abs_path';              # finds the program's source files
use File::Basename 'dirname';    # finds the repo from this file
use Test::More;                  # test functions

my $database = "$ROOT/gdrive/database.csv";

##
# fill_folder
#
# Creates 21 files with rising dates, one more than the app keeps.
#
# Args:
#   $folder (string): where
##
sub fill_folder {
    my ($folder) = @_;
    mkdir $folder;
    for my $number ( 1 .. 21 ) {
        my $path = sprintf '%s/%02d', $folder, $number;
        spew( $path, 'old' );
        utime $number, $number, $path;
    }
    return;
}

################################################################################
#                                   Loading                                    #
################################################################################

subtest 'REQ-047, REQ-056, REQ-057: a damaged database is refused' => sub {
    like caught( \&functions::initialize_database ), qr/Unable to open/,
      'missing';
    for my $header (
        'Last Name,Surname',
        join( ',', @{ +functions::DATABASE_HEADER }, 'Extra' ),
        join( ',', @{ +functions::DATABASE_HEADER }[ 0 .. 16 ] )
      )
    {
        spew( $database, "$header\n" );
        like caught( \&functions::initialize_database ),
          qr/Invalid header column/, 'unexpected columns';
    }
};

subtest 'REQ-055: a new installation starts empty' => sub {
    load_app();
    is scalar( rows($gui::database_entries_listbox) ), 0, 'without entries';
    is $gui::status_label_text, 'Status: READY',          'and is ready';
    functions::populate_admin_listbox();
    $gui::search_selection  = 'all';
    $gui::search_entry_text = 'x';
    functions::search_entries();
    is last_title(), 'Not Found', 'searching works';
    functions::clear_search();
    functions::save_database();
    fill( 'last name' => 'Adams', 'first name' => 'Ann', 'pet name' => 'Rex' );
    functions::save_entry();
    is scalar( read_db() ), 1, 'the first entry can be saved';
};

subtest 'REQ-047, REQ-056, REQ-057: a database damaged later is refused' =>
  sub {
    my $good = slurp($database);
    unlink $database;
    like caught( \&functions::reload_database ), qr/Unable to open/, 'missing';
    for my $header (
        'Last Name,Surname',
        join( ',', @{ +functions::DATABASE_HEADER }, 'Extra' ),
        join( ',', @{ +functions::DATABASE_HEADER }[ 0 .. 16 ] )
      )
    {
        spew( $database, "$header\n" );
        like caught( \&functions::reload_database ), qr/Invalid header column/,
          'unexpected columns';
    }
    spew( $database, $good );
    functions::reload_database();
  };

################################################################################
#                                    Saving                                    #
################################################################################

subtest 'REQ-053, REQ-054: saving keeps recent backups' => sub {
    my $before = slurp($database);
    my $folder = "$ROOT/backup";
    unlink glob "$folder/*";
    functions::save_database();
    my ($backup) = glob "$folder/*";
    is slurp($backup), $before, 'the previous version is kept';
    unlink $backup;
    fill_folder($folder);
    functions::save_database();
    my @kept = glob "$folder/*";
    is scalar(@kept), 21, 'their number is limited';
    ok !-e "$folder/01", 'the oldest goes first';
};

subtest 'REQ-063: empty rows are left out' => sub {
    my $pet   = row( 0 => 'Adams', 1 => 'Ann', 2 => 'Rex' );
    my $named = row( 0 => 'Baker' );
    write_db(
        row(), $pet,
        row( 14 => '; Out: 1/2/2024' ),
        row( 2  => ' ' ), $named
    );
    spew( $database, slurp($database) . "\n\n" );
    functions::reload_database();
    is_deeply [ rows($gui::database_entries_listbox) ], [ $pet, $named ],
      'after a spreadsheet program added some';
    functions::save_database();
    is_deeply [ read_db() ], [ $pet, $named ], 'and the next save drops them';
};

subtest 'REQ-062: a failed reload keeps the entries' => sub {
    my @before = rows($gui::database_entries_listbox);
    my $good   = slurp($database);
    spew( $database, $good . qq{"cut off} );
    like caught( \&functions::reload_database ), qr/read_database/,
      'a damaged file is refused';
    is_deeply [ rows($gui::database_entries_listbox) ], \@before,
      'and nothing is lost from the list';
    spew( $database, $good );
    functions::reload_database();
};

subtest 'REQ-064: nothing else happens during a save or a sort' => sub {
    my $db = $gui::database_entries_listbox;
    $gui::mw->deiconify;
    $gui::mw->update;
    for my $case (
        [ 'saving' => \&functions::save_database ],
        [ 'listing the boarded pets', \&functions::populate_admin_listbox ],
        [ 'sorting' => sub { $db->sort( 0, 2 ) } ]
      )
    {
        my ( $name, $code ) = @{$case};
        my $clicked = 0;
        $gui::mw->after( 0, sub { $clicked++ } );
        $code->();
        is $clicked, 0, "a click while $name waits";
        $gui::mw->update;
        is $clicked, 1, 'until it is done';
    }
};

subtest 'REQ-062: the records on disk are complete throughout a save' => sub {
    write_db( map { row( 0 => "Owner $_", 1 => 'Al', 2 => 'Rex' ) } 1 .. 5 );
    functions::reload_database();
    functions::save_database();
    my $whole = slurp($database);
    my ( $steps, $damaged ) = ( 0, 0 );
    {
        no warnings qw(once redefine);
        local *Tk::ProgressBar::update = sub {
            $steps++;
            $damaged++ if !-e $database || slurp($database) ne $whole;
        };
        functions::save_database();
    }
    cmp_ok $steps, '>', 5, 'the file was read at every step';
    is $damaged, 0, 'so a crash at any of them loses no entry';
    ok !-e "$ROOT/database.new", 'nothing is left behind';
};

subtest 'REQ-064: a save during a save is refused' => sub {
    clear_shown();
    local $functions::currently_saving = 1;
    functions::save_database();
    is last_title(), 'Save Already In Process', 'with a message';
};

subtest 'REQ-056, REQ-057, REQ-062: a failed save reaches the user' => sub {
    my $folder = "$ROOT/backup";
    my $good   = slurp($database);
    unlink glob "$folder/*";
    {
        no warnings 'redefine';
        local *functions::make_path = sub { rmdir $folder };
        like caught( \&functions::save_database ), qr/Unable to open/,
          'no backup folder';
    }
    fill_folder($folder);
    unlink "$folder/01";
    mkdir "$folder/01";
    utime 1, 1, "$folder/01";
    like caught( \&functions::save_database ), qr/Unable to delete oldest/,
      'an old backup that cannot go';
    rmdir "$folder/01";
    unlink $database;
    like caught( \&functions::save_database ), qr/Unable to backup/,
      'nothing to back up';
    spew( $database, $good );
    my $new = "$ROOT/database.new";
    like no_file( $new, \&functions::save_database ),
      qr/Unable to open for writing/, 'an unwritable new file';
    symlink '/dev/full', $new or die $!;
    like caught( \&functions::save_database ), qr/Unable to write/,
      'a full disk';
    ok !-l $new, 'and the unfinished file is removed';
    {
        no warnings 'redefine';
        local *functions::move = sub { return 0 };
        like caught( \&functions::save_database ), qr/Unable to replace/,
          'a database that cannot be replaced';
    }
    for my $lines ( 0, 1 ) {
        no warnings qw(once redefine);
        my $left = $lines;
        local *Text::CSV::say = sub { return $left-- > 0 };
        like caught( \&functions::save_database ), qr/Unable to write/,
          "writing stops after $lines lines";
        is slurp($database), $good, 'and the previous records stay';
    }
    is $gui::menubar->entrycget( 1, '-state' ), 'normal',
      'the menu works again';
    ok !$functions::currently_saving, 'and so does saving';
    spew( $database, $good );
    functions::save_database();
};

subtest 'REQ-048, REQ-102: only curl uses the network, to reach GitHub' => sub {
    require updates;
    my @network =
      grep { m{^(?:IO/Socket|LWP|HTTP|Net|Mojo)\b} } keys %INC;
    is_deeply \@network, [], 'the app loads no networking code';

    # TestApp's src/ is empty: these are the repo's files.
    my $src = dirname( abs_path(__FILE__) ) . '/../src';
    my ( %address, @curl, @mail );
    for my $path ( glob "'$src/*.p[lm]'" ) {
        my $code = slurp($path) =~ s/^\s*#.*\n//mgr;      # without comments
        my ($file) = $path =~ m{([^/]+)$};
        $address{$_} = 1 for $code =~ m{\b(?:https?|ftp)://[^\s'"]+}g;
        push @mail, map { $file } $code =~ /\bmailto:/g;
        push @curl, $file if $code      =~ /curl[.]exe/;
    }
    my $ours  = qr{^https://(?:api[.]github[.]com/repos|github[.]com)/}x;
    my @other = grep { !m{${ours}nathanzm/brians-kennels(?:/|$)} }
      sort keys %address;
    ok scalar( keys %address ), 'the program has addresses';
    is_deeply \@other, [], 'and all of them are those of the releases';
    is_deeply \@curl,  ['updates.pm'], 'which only the updater reaches';

    # It opens the user's mail program; the program sends nothing itself.
    is_deeply \@mail, ['support.pm'], 'one address for the mail program';
};

################################################################################
#                                     Logs                                     #
################################################################################

subtest 'REQ-049, REQ-051: logs' => sub {
    my $folder = "$ROOT/log";
    open my $out, '>&', \*STDOUT or die $!;
    open my $err, '>&', \*STDERR or die $!;
    my @errors;
    my $log = sub {
        my $error = caught( \&functions::start_logging );
        STDOUT->flush;
        *STDOUT = $out;
        *STDERR = $err;
        push @errors, $error;
        return;
    };
    $log->();
    my ($file) = glob "$folder/*";
    my $text = slurp($file);
    fill_folder($folder);
    $log->();
    my $removed = !-e "$folder/01";
    my $count   = () = glob "$folder/*";
    unlink "$folder/02";
    mkdir "$folder/02";
    utime 2, 2, "$folder/02";
    spew( "$folder/99", '' );
    $log->();
    rmdir "$folder/02";
    {
        no warnings 'redefine';
        local *functions::make_path = sub { rename $folder, "$folder.kept" };
        $log->();
    }
    rename "$folder.kept", $folder;
    unlink glob "$folder/*";
    {
        no warnings 'redefine';
        local *functions::strftime = sub { 'missing/folder/' };
        $log->();
    }
    is $errors[0], '', 'a log is started';
    like $text, qr/Logging started/, 'and written to';
    ok $removed, 'the oldest is removed';
    cmp_ok $count, '<=', 22, 'their number is limited';
    like $errors[2], qr/Unable to delete oldest/,
      'an old log that cannot go stops the start';
    like $errors[3], qr/Unable to open/, 'so does a missing folder';
    like $errors[4], qr/for writing/,    'and an unwritable log';
};

subtest 'REQ-092: the log is written as the program runs' => sub {
    open my $out, '>&', \*STDOUT or die $!;
    open my $err, '>&', \*STDERR or die $!;
    unlink glob "$ROOT/log/*";
    my $error = caught( \&functions::start_logging );
    print STDOUT "a printed line\n";
    print STDERR "a warning\n";
    my ($file) = glob "$ROOT/log/*";
    my $text = $file ? slurp($file) : '';      # before anything flushes
    *STDOUT = $out;
    *STDERR = $err;
    is $error, '', 'a log is started';
    like $text, qr/a printed line/, 'what is printed is in it at once';
    like $text, qr/a warning/,      'and so is a warning';
};

################################################################################
#                              Files that are shared                           #
################################################################################

# Computers that share the records don't all update at the same time, so every
# 1.x version has to read and write exactly this.
subtest 'REQ-112: the shared files keep their format' => sub {
    my $records = <<'CSV';
"Last Name","First Name","Pet Name",Address,City,State,Zip,"Phone #1","Phone #2","Phone #3",DOB,Breed,Vet,Notes,In/Out,Shots,Sex,Color
"O""Neil, Jr.",Ann,Rex,"1 Main St",Nashua,NH,03060,555-0100,,,1/2/2020,Lab,,"Bites
often","In: 1/2/2024 Out: 1/3/2024; ","rabies: 1/2/2027; ",M,Black
CSV
    spew( "$ROOT/gdrive/database.csv", $records );
    functions::reload_database();
    spew( "$ROOT/gdrive/database.csv", '' );
    functions::save_database();
    is slurp("$ROOT/gdrive/database.csv"), $records, 'the records';

    answer('Ok');
    $gui::admin_password = $gui::admin_password_new = 'made up';
    functions::generate_password();
    my $hash = qr/[{]X-PBKDF2[}]HMACSHA2[+]512:AAM0UA:[^:]{20}:[^:]{88}/;
    like slurp("$ROOT/gdrive/config"), qr/\A$hash\z/, 'the password file';
    ok functions::validate_password(), 'which can be read again';

    my $code  = slurp( dirname( abs_path(__FILE__) ) . '/../src/functions.pm' );
    my %words = map { $_ => 1 } $code =~ /print \$fh '(\w+)'/g;
    is_deeply [ sort keys %words ], [qw(SAVED SAVE_REQUEST SHOW UNSAVED)],
      'the words in the marker files';
};

done_testing;
