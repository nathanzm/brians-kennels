# support.t: the Help menu, and the support file that the user sends, with the
# real openssl program. Nothing is started: the commands are only noted.
use strict;
use warnings;

# Sees files that are removed again, and can refuse to remove one. Before the
# modules that remove some.
our ( $refused, @removed );

BEGIN {
    *CORE::GLOBAL::unlink = sub {
        my @files = @_ ? @_ : $_;
        my @gone =
          grep { !defined $main::refused || $_ ne $main::refused } @files;
        for my $file ( grep { -f } @gone ) {
            open my $fh, '<:raw', $file or next;
            read $fh, my $start, 4;
            push @main::removed, $file if ( $start // '' ) eq "PK\x03\x04";
        }
        $! = 13 if @gone < @files;    # permission denied
        return CORE::unlink(@gone);
    };
}

use FindBin;    # finds the repo's folders
use lib "$FindBin::Bin/lib", "$FindBin::Bin/../src";

# Loaded before TestApp, which replaces "system": openssl has to run.
use crypto ();

BEGIN { $ENV{SystemRoot} = 'C:/Windows' }    # where the commands are

# The repository. TestApp points FindBin at its copy of the app.
my $REPO;
BEGIN { $REPO = "$FindBin::Bin/.." }

use TestApp;                                 # the app in a temporary folder
use File::Find qw(find);                     # lists every file
use File::Path qw(make_path remove_tree);    # creates and removes folders
use File::Temp qw(tempdir);                  # temporary folders
use IO::Uncompress::Unzip ();                # opens support files
use POSIX                 qw(strftime);      # formats dates
use Test::More;                              # test functions
use Time::Local qw(timelocal);               # builds times of day

load_app( row( 0 => 'Adams', 1 => 'Ann', 2 => 'Rex' ) );
require updates;
require support;
my $default_folder = $support::folder;

my $root    = tempdir( CLEANUP => 1 );
my $openssl = '/usr/bin/openssl';
my $ADDRESS = 'support@nathanzmorse.com';
my $NAME    = qr/Brians-Kennels-Support-\d{4}-\d\d-\d\d-\d{6}[.]cms/;

# The temporary folder of the program.
mkdir "$root/tmp" or die $!;
local @ENV{qw(TMPDIR TEMP TMP)} = ("$root/tmp") x 3;

# A key pair for the support files.
my $keys = "$root/keys";
mkdir $keys or die $!;
put( "$root/req.cnf", "[req]\ndistinguished_name = dn\n[dn]\n" );
{
    open my $err, '>&', \*STDERR    or die $!;    # openssl shows its progress
    open STDERR,  '>',  '/dev/null' or die $!;
    my $failed = CORE::system( $openssl,
        qw(req -x509 -newkey rsa:2048 -nodes -days 2 -subj /CN=test),
        '-config',
        "$root/req.cnf",
        '-keyout',
        "$keys/support_key.key",
        '-out',
        "$keys/support_key.pem"
    );
    open STDERR, '>&', $err or die $!;
    die 'openssl made no key' if $failed;
}
$crypto::openssl = $openssl;
$crypto::keys    = $keys;

# Instead of starting programs: what would be started, and how that goes.
my @runs;
my $run_result = sub { return 0 };
{
    no warnings qw(redefine once);
    *updates::run = sub {
        my ( $show, $done, @command ) = @_;
        push @runs,
          {
            show    => $show,
            command => \@command,
            files   => [ there($support::folder) ],
          };
        my $code = $run_result->(@command);
        $done->($code) if $done;
        return 1;
    };
}

$gui::mw->deiconify;
$gui::mw->update;

################################################################################
#                                   Helpers                                    #
################################################################################

##
# put
#
# Args:
#   $path (string): a file
#   $bytes (string): what it holds afterwards
##
sub put {
    my ( $path, $bytes ) = @_;
    open my $fh, '>:raw', $path or die "$path: $!";
    print {$fh} $bytes;
    close $fh or die "$path: $!";
    return;
}

##
# get
#
# Args:
#   $path (string): a file
#
# Returns:
#   (string) its bytes
##
sub get {
    my ($path) = @_;
    open my $fh, '<:raw', $path or die "$path: $!";
    local $/ = undef;
    return scalar <$fh> // '';
}

##
# there
#
# Args:
#   $folder (string): a folder, which may be missing
#
# Returns:
#   (list) the names in it, sorted
##
sub there {
    my ($folder) = @_;
    opendir my $dh, $folder or return;
    my @names = sort grep { !/\A[.][.]?\z/ } readdir $dh;
    closedir $dh;
    return @names;
}

##
# logged
#
# Args:
#   $code (code ref): what to run
#
# Returns:
#   (string) what the program logged meanwhile
##
sub logged {
    my ($code) = @_;
    my $file = "$root/output.log";
    STDOUT->flush;
    open my $out, '>&', \*STDOUT or die $!;
    open my $err, '>&', \*STDERR or die $!;
    close STDOUT or die $!;
    open STDOUT, '>', $file or die $!;
    STDOUT->autoflush(1);
    close STDERR or die $!;
    open STDERR, '>>&', \*STDOUT or die $!;
    my $done  = eval { $code->(); 1 };
    my $error = $@;
    close STDERR or die $!;
    close STDOUT or die $!;
    open STDOUT, '>&', $out or die $!;
    open STDERR, '>&', $err or die $!;
    die $error if !$done;
    return get($file);
}

##
# widgets
#
# Args:
#   $parent (widget): where to look
#
# Returns:
#   (list) all widgets in it
##
sub widgets {
    my ($parent) = @_;
    return map { $_, widgets($_) } $parent->children;
}

##
# describe
#
# Args:
#   $dialog (widget): a window
#
# Returns:
#   (hash ref) its title, the text of its labels on one line, its buttons and
#              the default one
##
sub describe {
    my ($dialog) = @_;
    my ( @text, @buttons, $default );
    for my $widget ( widgets($dialog) ) {
        if ( ref $widget eq 'Tk::Button' ) {
            push @buttons, $widget->cget('-text');
            $default = $widget->cget('-text')
              if $widget->cget('-default') eq 'active'
              || $widget == ( $dialog->{default_button} // 0 );
        }
        elsif ( ref($widget) =~ /^Tk::(?:Label|Message)$/ ) {
            my $variable = $widget->cget('-textvariable');
            push @text, $variable ? ${$variable} : $widget->cget('-text');
        }
    }
    my $text = join ' ', grep { defined && $_ ne '' } @text;
    $text =~ s/\s+/ /g;
    return {
        title   => $dialog->cget('-title'),
        text    => $text,
        buttons => [ sort @buttons ],
        default => $default,
    };
}

##
# value
#
# Args:
#   $field (widget): an entry or a text field
#
# Returns:
#   (string) what it holds
##
sub value {
    my ($field) = @_;
    return $field->isa('Tk::Text')
      ? $field->get( '1.0', 'end - 1 chars' )
      : $field->get;
}

##
# select_all
#
# Args:
#   $field (widget): an entry or a text field
##
sub select_all {
    my ($field) = @_;
    if ( $field->isa('Tk::Text') ) {
        $field->tagAdd( 'sel', '1.0', 'end - 1 chars' );
        $field->markSet( 'insert', '1.2' );
    }
    else {
        $field->selectionRange( 0, 'end' );
        $field->icursor(2);
    }
    return;
}

##
# meddle
#
# Does what a user does to change a field: typing, deleting, pasting and
# cutting, with and without a selection.
#
# Args:
#   $field (widget): an entry or a text field, in a window that's shown
##
sub meddle {
    my ($field) = @_;
    $field->focusForce;
    $field->update;
    for my $selected ( 0, 1 ) {
        for my $action (qw(x BackSpace Delete <<Paste>> <<Cut>>)) {
            select_all($field);
            if ( !$selected ) {
                if ( $field->isa('Tk::Text') ) {
                    $field->tagRemove( 'sel', '1.0', 'end' );
                }
                else { $field->selectionClear }
            }
            $field->clipboardClear;
            $field->clipboardAppend('pasted');
            if ( $action =~ /^<</ ) { $field->eventGenerate($action) }
            else { $field->eventGenerate( '<KeyPress>', -keysym => $action ) }
            $field->update;
        }
    }
    return;
}

##
# can_meddle
#
# Shows that meddle does change a field that allows it, so that a field that
# stays as it is means something.
#
# Args:
#   $dialog (widget): a window that's shown
##
sub can_meddle {
    my ($dialog) = @_;
    my $probe = $dialog->Entry->pack;
    $probe->insert( 0, 'abcdef' );
    $probe->update;
    meddle($probe);
    isnt $probe->get, 'abcdef', 'typing and pasting reach a normal field';
    $probe->destroy;
    return;
}

##
# window
#
# Opens a window and looks at it while it's there.
#
# Args:
#   $open (code ref): what opens it
#   $look (code ref, optional): gets the window while it's shown
#   $press (string, optional): the button that's pressed; closed without one
#
# Returns:
#   (hash ref) the window, as describe saw it
##
sub window {
    my ( $open, $look, $press ) = @_;
    my $seen = {};
    clear_shown();
    answer(
        sub {
            my ($dialog) = @_;
            $seen = describe($dialog);
            if ($look) {
                $dialog->deiconify;
                $dialog->update;
                $look->($dialog);
                $dialog->withdraw;
            }
            return $press;
        }
    );
    $open->();
    return $seen;
}

##
# email
#
# Presses Email Support, and Ok on a message that follows.
#
# Returns:
#   (list) the message as describe saw it, or undef; what was logged
##
sub email {
    my $message;
    @runs = ();
    clear_shown();
    answer( 'Email Support',
        sub { $message = describe( $_[0] ); return 'Ok' } );
    my $log = logged( sub { support::show_contact() } );
    return ( $message, $log );
}

##
# fresh
#
# Gives the program an empty support folder, a database and two logs.
#
# Returns:
#   (string) the support folder
##
sub fresh {
    remove_tree( "$ROOT/log", "$ROOT/gdrive/database.csv" );
    make_path("$ROOT/log");
    put( "$ROOT/gdrive/database.csv", "Last Name\nAdams\n" );
    put( "$ROOT/log/one_log.txt",     "first\n" );
    put( "$ROOT/log/two_log.txt",     "second\n" );
    $support::folder = tempdir( DIR => $root );
    $run_result      = sub { return 0 };
    return $support::folder;
}

##
# unpack_file
#
# Args:
#   $file (string): a support file
#
# Returns:
#   (hash ref) name => bytes of each file in it; undef if it can't be opened
##
sub unpack_file {
    my ($file) = @_;
    my $plain = "$root/decrypted";
    CORE::system( $openssl, qw(cms -decrypt -binary -inform DER),
        '-in',    $file,
        '-recip', "$keys/support_key.pem",
        '-inkey', "$keys/support_key.key",
        '-out',   $plain
    ) == 0 or return;
    my $zip = get($plain);
    CORE::unlink($plain);    # the test's own copy
    my $reader = IO::Uncompress::Unzip->new( \$zip ) or return;
    my %files;
    my $status = 1;

    while ( $status > 0 ) {
        my $name = $reader->getHeaderInfo->{Name};
        die "$name is in the zip twice\n" if exists $files{$name};
        my ( $bytes, $part, $length ) = ('');
        $bytes .= $part while ( $length = $reader->read($part) ) > 0;
        return if $length < 0;
        $files{$name} = $bytes;
        $status = $reader->nextStream;
    }
    return $status < 0 ? undef : \%files;
}

##
# decode
#
# Args:
#   $text (string): percent-encoded
#
# Returns:
#   (string) decoded
##
sub decode {
    my ($text) = @_;
    $text =~ s/%([0-9A-Fa-f]{2})/chr hex $1/ge;
    return $text;
}

################################################################################
#                                     Menu                                     #
################################################################################

##
# entries
#
# Args:
#   $menu (widget): a menu
#
# Returns:
#   (list) [ label, index ] of its entries
##
sub entries {
    my ($menu) = @_;
    return map { [ $menu->entrycget( $_, '-label' ), $_ ] }
      grep     { $menu->type($_) !~ /^(?:tearoff|separator)$/ }
      0 .. $menu->index('end');
}

subtest 'REQ-088, REQ-091: the Help menu' => sub {
    my @bar = entries($gui::menubar);
    is_deeply [ map { $_->[0] } @bar ], [qw(File Admin Help)],
      'Help comes after Admin';
    my ($help) = grep { $_->[0] eq 'Help' } @bar;
  SKIP: {
        skip 'there is no Help menu', 3 if !$help;
        my $menu  = $gui::menubar->entrycget( $help->[1], '-menu' );
        my @items = entries($menu);
        is_deeply [ map { $_->[0] } @items ], [ 'About', 'Contact Support' ],
          'with its two entries';
        for my $item (@items) {
            my $seen = window( sub { $menu->invoke( $item->[1] ) } );
            is $seen->{title}, $item->[0], "$item->[0] opens its window";
        }
    }
};

################################################################################
#                                    About                                     #
################################################################################

##
# about
#
# Args:
#   $look (code ref, optional): gets the window while it's shown
#
# Returns:
#   (hash ref) the About window
##
sub about {
    my ($look) = @_;
    return window( \&support::show_about, $look, 'Ok' );
}

subtest 'REQ-088, REQ-089: the version and its release notes' => sub {
    @runs = ();
    my $seen = about(
        sub {
            my ($dialog) = @_;
            my ($link)   = grep {
                     $_->isa('Tk::Label')
                  && $_->cget('-text') eq "What's new in this version"
            } widgets($dialog);
            ok $link, 'a link to what is new' or return;
            is scalar @runs, 0, 'nothing is opened before a click';
            $link->eventGenerate('<Button-1>');
            $dialog->update;
        }
    );
    is $seen->{title}, 'About', 'the title';
    like $seen->{text}, qr/Brian's Kennels 1[.]2\b/, 'the version';
    is_deeply $seen->{buttons}, ['Ok'], 'an Ok button';
    is scalar @runs, 1, 'a click opens one address';
    is_deeply $runs[0]{command},
      [
        ( $ENV{SystemRoot} // '' ) . '/System32/rundll32.exe',
        'url.dll,FileProtocolHandler',
        'https://github.com/nathanzm/brians-kennels/releases/tag/v1.2'
      ],
      'the page of the installed version, in the browser';
};

subtest 'REQ-090: when a check last succeeded' => sub {
    my @today = (localtime)[ 3 .. 5 ];
    my @yesterday =
      ( localtime( timelocal( 0, 0, 12, @today ) - 86_400 ) )[ 3 .. 5 ];
    my $old   = (localtime)[5] - 1;
    my %cases = (
        'today at 09:14 AM' => timelocal( 0, 14, 9, @today ),
        strftime( '%m/%d/%Y', 0, 0, 12, @yesterday )
          . ' at 09:14 AM' => timelocal( 0, 14, 9, @yesterday ),
        "03/05/@{[ $old + 1900 ]} at 02:05 PM" =>
          timelocal( 0, 5, 14, 5, 2, $old ),
    );
    for my $want ( sort keys %cases ) {
        local $updates::last_success = $cases{$want};
        like about()->{text}, qr/Last checked for updates: \Q$want\E(?!\d)/,
          $want;
    }
    local $updates::last_success = undef;
    my $text = about()->{text};
    like $text,
      qr/No update check has worked since the program was opened[.]/, 'never';
    unlike $text, qr/Last checked/, 'and no time';
};

################################################################################
#                               Contact Support                                #
################################################################################

subtest 'REQ-091, REQ-103: what the window says' => sub {
    my $folder = fresh();
    my $before = join ',', there("$ROOT/gdrive");
    @runs = ();
    is support::ADDRESS(), $ADDRESS, 'the address';
    my $seen = window(
        \&support::show_contact,
        sub {
            my ($dialog) = @_;
            my @fields = grep {
                ( $_->isa('Tk::Entry') || $_->isa('Tk::Text') )
                  && value($_) =~ /\A\Q$ADDRESS\E\n?\z/
            } widgets($dialog);
            is scalar @fields, 1, 'the address is in a field';
            is_deeply [ there($folder) ], [], 'no file is made yet';
            is scalar @runs, 0, 'and nothing is started';
            return if !@fields;
            my $field = $fields[0];
            isnt $field->cget('-state'), 'disabled', 'it can be selected';
            $field->clipboardClear;
            $field->clipboardAppend('nothing');
            $field->focusForce;
            select_all($field);
            $field->eventGenerate('<<Copy>>');
            $field->update;
            is $field->clipboardGet, $ADDRESS, 'and copied';
            can_meddle($dialog);
            meddle($field);
            is value($field) =~ s/\n\z//r, $ADDRESS, 'but not changed';
        },
        'Close'
    );
    is $seen->{title}, 'Contact Support', 'the title';
    for my $paragraph (
          'Email Support creates a support file and opens a new email. Drag '
        . 'the file into the email, describe the problem and send it. If no '
        . 'email opens, write to the address below.',
        "The file holds all customer records and logs. It's encrypted, so "
        . "only the developer can open it, and it's deleted after a day."
      )
    {
        like $seen->{text}, qr/\Q$paragraph\E/, substr $paragraph, 0, 30;
    }
    is_deeply $seen->{buttons}, [ 'Close', 'Email Support' ], 'the buttons';
    is $seen->{default}, 'Email Support', 'Email Support is the default';

    is_deeply [ there($folder) ], [], 'Close makes no file';
    window( \&support::show_contact );
    is_deeply [ there($folder) ], [], 'nor does closing the window';
    is scalar @runs,                       0,       'and nothing is started';
    is join( ',', there("$ROOT/gdrive") ), $before, 'gdrive is as it was';
};

################################################################################
#                               The support file                               #
################################################################################

subtest 'REQ-092, REQ-098, REQ-100: what the file holds' => sub {
    my $folder = fresh();
    my $secret = "Zo\xc3\xab, 12 \"Example\" Road, 555-0100";    # made up
    my %want   = (
        'database.csv' => "Last Name,Notes\r\n\"O'Zo\xc3\xab\","
          . "\"$secret, \"\"q\"\"\"\n\xff\x00\x1a",
        'log/one_log.txt'   => "$secret\r\nsecond line, \"quoted\"\n",
        'log/two_log.txt'   => join( '', map { chr } 0 .. 255 ),
        'log/empty_log.txt' => '',
        'log/big_log.txt'   => "a line of the log\n" x 100_000,
    );
    put( "$ROOT/gdrive/database.csv", $want{'database.csv'} );
    put( "$ROOT/$_", $want{$_} ) for grep { m{^log/} } keys %want;

    # Nothing of this belongs in the file.
    make_path( "$ROOT/backup", "$ROOT/gdrive/old" );
    my @others = (
        "$ROOT/backup/database.csv",          "$ROOT/gdrive/database.csv.bak",
        "$ROOT/gdrive/customer_database.csv", "$ROOT/gdrive/old/database.csv",
        "$ROOT/gdrive/database.instance",
    );
    put( $_, "NOT FOR SUPPORT\n" ) for @others;

    my @before;
    find( { no_chdir => 1, wanted => sub { push @before, $_ } }, $ROOT );
    @removed = ();
    @SYSTEM  = ();

    my $start = time;
    my $file;
    logged( sub { $file = support::create_file() } );
    my $end = time;

    my @made = there($folder);
    is scalar @made, 1,                  'one file';
    is $file,        "$folder/$made[0]", 'and its path is returned';
    like $made[0], qr/\A$NAME\z/, 'with the right name';
    my %now = map { ( strftime( '%Y-%m-%d-%H%M%S', localtime $_ ) => 1 ) }
      $start .. $end;
    ok( ( grep { "Brians-Kennels-Support-$_.cms" eq $made[0] } keys %now ),
        'which says when it was made' );

    my @after;
    find( { no_chdir => 1, wanted => sub { push @after, $_ } }, $ROOT );
    is_deeply [ sort @after ], [ sort @before ],
      'nothing is added to the folders of the app';
    is_deeply [ there("$root/tmp") ], [], 'nor to the temporary folder';
    is_deeply \@removed, [], 'REQ-099: no zip was written and removed';
    unlike get($file), qr/555-0100|NOT FOR SUPPORT|PK\x03\x04/,
      'the file is not in plain text';

    my $got = unpack_file($file);
    ok $got, 'the private key opens it' or return;
    is_deeply [ sort keys %{$got} ], [ sort keys %want ],
      'the database and every log, and nothing else';
    for my $name ( sort keys %want ) {
        ok defined $got->{$name} && $got->{$name} eq $want{$name},
          "$name, byte for byte";
    }
    remove_tree( "$ROOT/backup", "$ROOT/gdrive/old" );
    CORE::unlink( @others[ 1, 2, 4 ] );
};

subtest 'REQ-092: the log of the running program' => sub {
    fresh();
    my ( $file, $line );
    {
        local ( *STDOUT, *STDERR );
        no warnings;    # the line about the new log has nowhere to go
        functions::start_logging();
        $line = 'the latest line of this run';
        print "$line\n";
        $file = support::create_file();
    }
    my $got = unpack_file($file);
    ok $got, 'the file opens' or return;
    my @logs = grep { m{^log/} } keys %{$got};
    is scalar @logs, 3, 'with the two old logs and the new one';
    ok( ( grep { index( $got->{$_}, $line ) >= 0 } @logs ),
        'which has its latest line' );
};

subtest 'REQ-092, REQ-048: Email Support' => sub {
    my $folder = fresh();
    put( "$ROOT/gdrive/database.csv",
        "Last Name,Address\nZyxwv,9 Quux Road\n" );
    @SYSTEM = ();
    my ($message) = email();
    is $message, undef, 'no message';
    my @made = there($folder);
    is scalar @made, 1, 'one file';
    like $made[0] // '', qr/\A$NAME\z/, 'with the right name';
    is scalar @runs,   2, 'two programs are started';
    is scalar @SYSTEM, 0, 'and none another way';
    return if @runs != 2 || !@made;

    ( my $path = "$folder/$made[0]" ) =~ tr{/}{\\};
    is_deeply $runs[0]{command},
      [ 'C:/Windows/explorer.exe', qq{/select,"$path"} ],
      'first the file is shown in its folder';
    is_deeply $runs[0]{files}, \@made, 'once it is there';

    my @command = @{ $runs[1]{command} };
    my $address = pop @command;
    is_deeply \@command,
      [ 'C:/Windows/System32/rundll32.exe', 'url.dll,FileProtocolHandler' ],
      'then the browser is opened';
    ok $runs[0]{show} && $runs[1]{show}, 'both with their windows visible';
    my $safe = qr/(?:[A-Za-z0-9._~-]|%[0-9A-F]{2})*/i;
    my ($link) =
      $address =~
      m{\Ahttps://mail[.]google[.]com/mail/[?]extsrc=mailto&url=($safe)\z};
    my $mailto = decode( $link // '' );
    my ( $subject, $body ) =
      $mailto =~ /\Amailto:\Q$ADDRESS\E[?]subject=($safe)&body=($safe)\z/;
    ok defined $body, 'to the address, with a subject and text, encoded'
      or diag $address;
    is decode( $subject // '' ), "Brian's Kennels 1.2: help", 'the subject';
    is decode( $body // '' ),
'Please drag the support file from the folder that opened into this email, and '
      . 'describe the problem here:', 'the text';
    unlike decode( decode($address) ), qr/Zyxwv|Quux/,
      'REQ-102: no customer data in it';
};

subtest 'REQ-092: an empty or missing log folder' => sub {
    my $folder = fresh();
    CORE::unlink( glob "$ROOT/log/*" );
    my ($message) = email();
    is $message, undef, 'empty: no message';
    my @made = there($folder);
    is scalar @made, 1, 'empty: a file is made';
    my $got = @made ? unpack_file("$folder/$made[0]") : undef;
    is_deeply [ sort keys %{ $got // {} } ], ['database.csv'],
      'empty: with the database';

    $folder = fresh();
    remove_tree("$ROOT/log");
    ($message) = email();
    is $message, undef, 'missing: no message';
    @made = there($folder);
    is scalar @made, 1, 'missing: a file is made';
    $got = @made ? unpack_file("$folder/$made[0]") : undef;
    is_deeply [ sort keys %{ $got // {} } ], ['database.csv'],
      'missing: with the database';
    is scalar @runs, 2, 'missing: and sent as usual';
};

##
# fails
#
# Presses Email Support when no support file can be made.
#
# Args:
#   $case (string): the test's name
#   $reason (regex): what the log has to say
##
sub fails {
    my ( $case, $reason ) = @_;
    my $folder = $support::folder;
    my @before = there($folder);
    my ( $message, $log ) = email();
    is_deeply [ @{ $message // {} }{qw(title text)} ],
      [
        'Support File Failed',
        "The support file couldn't be created. Please write to $ADDRESS and "
          . 'describe the problem.'
      ],
      "$case: it says so";
    like $log, $reason, "$case: the reason is logged";
    is_deeply [ there($folder) ],     \@before, "$case: no file is left";
    is_deeply [ there("$root/tmp") ], [],       "$case: nor a temporary one";
    is scalar @runs, 0, "$case: nothing is opened";

    my $made = eval {
        logged( sub { support::create_file() } );
        1;
    };
    my $error = $@;
    ok !$made, "$case: create_file dies";
    like $error, qr/[[:alpha:]]{3}/, "$case: with a message";
    is_deeply [ there($folder) ], \@before, "$case: and leaves no file";
    return;
}

subtest 'REQ-092, REQ-099: a support file that cannot be made' => sub {
    fresh();
    CORE::unlink("$ROOT/gdrive/database.csv");
    fails( 'no database', qr/database/i );

    fresh();
    CORE::unlink("$ROOT/gdrive/database.csv");
    make_path("$ROOT/gdrive/database.csv");
    fails( "a database that can't be read", qr/database/i );

    fresh();
    {
        local $crypto::keys = tempdir( DIR => $root );
        fails( 'no certificate', qr/openssl|encrypt|support_key/i );
    }

    my $reason = qr/openssl|encrypt|folder|Brians-Kennels-Support/i;
    fresh();
    $support::folder = "$root/a file";
    put( $support::folder, "text\n" );
    fails( 'a file where the folder should be', $reason );

    my $folder = fresh();
    chmod 0555, $folder or die $!;
  SKIP: {
        skip 'this user can write anywhere', 1 if -w $folder || $> == 0;
        fails( 'a read-only folder', $reason );
    }
    chmod 0755, $folder or die $!;

    fresh();
    my ($message) = email();
    is $message,     undef, 'the program goes on: the next one works';
    is scalar @runs, 2,     'and is sent';
};

subtest 'REQ-092: a folder and an email that cannot be opened' => sub {
    my $folder = fresh();
    $run_result = sub { return 255 };    # what run gives a missing program
    my ($message) = email();
    is $message,                 undef, 'the file was made, so no message';
    is scalar( there($folder) ), 1,     'and it stays';
    is scalar @runs,             2,     'the email is tried after the folder';
};

################################################################################
#                                Old files gone                                #
################################################################################

##
# aged
#
# Args:
#   $path (string): a file or folder
#   $hours (number): how long ago it last changed
##
sub aged {
    my ( $path, $hours ) = @_;
    my $time = time - $hours * 3600;
    utime $time, $time, $path or die "$path: $!";
    return;
}

##
# old_file
#
# Args:
#   $path (string): a file to make
#   $hours (number, optional): its age, 25 without one
##
sub old_file {
    my ( $path, $hours ) = @_;
    put( $path, "x\n" );
    aged( $path, $hours // 25 );
    return;
}

my $OLD = 'Brians-Kennels-Support-2020-01-02-030405.cms';

subtest 'REQ-092: support files have a folder of their own' => sub {
    is $default_folder, "$ROOT/src/../support", 'next to the program';
    fresh();
    $support::folder = "$root/new";
    my ($message) = email();
    is $message, undef,                      'which is made when it is needed';
    is scalar( there($support::folder) ), 1, 'for the first file';
};

subtest 'REQ-104: support files that are a day old go' => sub {

    # A name that would confuse a file pattern.
    local $support::folder = "$root/a folder [1] {a} *";
    my $folder = $support::folder;
    mkdir $folder or die "$folder: $!";
    old_file("$folder/$OLD");
    my $young = 'Brians-Kennels-Support-2020-01-02-030406.cms';
    old_file( "$folder/$young", 23 );
    mkdir "$folder/sub" or die $!;
    old_file("$folder/sub/$OLD");
    aged( "$folder/sub", 25 );

    logged( sub { support::delete_old_files() } );
    is_deeply [ there($folder) ], [ sort $young, 'sub' ],
      'the old one is gone, a newer one and a folder stay';
};

subtest 'REQ-104: what cannot be deleted does no harm' => sub {
    local $support::folder = "$root/no folder";
    ok eval {
        logged( sub { support::delete_old_files() } );
        1;
    }, 'a missing folder' or diag $@;
    ok !-e $support::folder, 'which stays missing';

    $support::folder = tempdir( DIR => $root );
    my @files =
      map { "$support::folder/Brians-Kennels-Support-2020-01-0$_-030405.cms" }
      1 .. 3;
    old_file($_) for @files;
    local $refused = $files[1];
    my $log;
    ok eval {
        $log = logged( sub { support::delete_old_files() } );
        1;
    }, "a file that can't be deleted" or diag $@;
    is_deeply [ grep { -e } @files ], [ $files[1] ], 'the others are';
    like $log // '', qr/Brians-Kennels-Support-2020-01-02/, 'it is logged';
};

subtest 'REQ-104: every check for an update deletes them' => sub {
    local $support::folder = tempdir( DIR => $root );
    local $updates::folder = "$root/update";
    local $updates::curl   = "$root/no curl";
    $run_result = sub { return 7 };
    for my $when ( 'at the start', 'an hour later' ) {
        old_file("$support::folder/$OLD");
        logged( sub { updates::check() } );
        ok !-e "$support::folder/$OLD", $when;
    }

    # A check that hasn't ended yet.
    no warnings 'redefine';
    local *updates::run = sub { return 1 };
    for my $when ( 'while a check starts', 'while it is still going on' ) {
        old_file("$support::folder/$OLD");
        logged( sub { updates::check() } );
        ok !-e "$support::folder/$OLD", $when;
    }
};

done_testing;
