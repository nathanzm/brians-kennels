# updates.t: looking for, offering, downloading and installing updates, with
# stand-ins for curl and for the setup, and the real openssl program. Closing
# the program ends it, so each of those cases runs this file again by itself.
use strict;
use warnings;

use FindBin;    # finds the repo's folders
use lib "$FindBin::Bin/lib", "$FindBin::Bin/../src";

# Loaded before TestApp, which replaces "system": the signatures are checked.
use crypto ();

BEGIN { $ENV{SystemRoot} = 'C:/Windows' }    # where curl is by default

use Time::HiRes qw(sleep time);              # limits the waits

# The program's clock can be moved ahead, so that nothing has to wait for an
# hour. Before the modules load. The "time" of this file stays the real one.
our $ahead;

BEGIN {
    $ahead = 0;
    no warnings qw(redefine prototype);
    *CORE::GLOBAL::time = sub () { return CORE::time() + $main::ahead };
    my $fine = \&Time::HiRes::time;
    *Time::HiRes::time = sub () { return $fine->() + $main::ahead };
}

use TestApp;                             # the app in a temporary folder
use FakeGitHub;                          # curl, the setup and releases
use File::Spec;                          # the temp folder
use JSON::PP ();                         # writes GitHub's answers
use Scalar::Util 'looks_like_number';    # checks sizes
use Test::More;                          # test functions

load_app( row( 0 => 'Adams', 1 => 'Ann', 2 => 'Rex' ) );
require updates;
my @default = ( $updates::curl, $updates::folder );
github();
use_fakes();

# As after the start: an update waits while the window can't be seen.
$gui::mw->deiconify;
$gui::mw->update;

# The stand-ins need none of the test's modules, but another run of this test
# does.
my $perl5opt = delete $ENV{PERL5OPT} // '';

# The checks that are planned for later; they're run here instead of waited for.
my @hourly;

# What each message's Exit method was called with.
my %closed;
{
    no warnings qw(once redefine);
    my $after = Tk::Widget->can('after');
    *Tk::Widget::after = sub {
        push @hourly, $_[2] if $_[1] eq '3600000';
        goto &{$after};
    };
    require Tk::DialogBox;
    my $exit = Tk::DialogBox->can('Exit');
    *Tk::DialogBox::Exit = sub {
        $closed{ $_[0] } = $_[1];
        goto &{$exit};
    };
}

my $SETUP = 'Brians-Kennels-Setup-1.3.exe';
my $SITE  = 'https://github.com/nathanzm/brians-kennels/releases/download';
my @CURL  = qw(-q --silent --fail --location --proto =https
  --proto-redir =https);
my %TEXT = (
    offer => "Version 1.3 of Brian's Kennels is ready. Updates fix problems "
      . "that can affect your records, so please update now. It takes a few "
      . "minutes, and your records and settings are kept.\n\nWhen Windows asks "
      . "whether to allow an app from an unknown publisher, choose Yes. It may "
      . "also ask for an administrator's password.",
    download => "Downloading version 1.3. The program closes and opens again "
      . "by itself.",
    install => "Installing version 1.3. The program closes and opens again by "
      . "itself.",
    failed => "The update wasn't installed, and you can keep working. The "
      . "program offers it again later. If this keeps happening, write to "
      . "support\@nathanzmorse.com.",
    unsafe => "Version 1.3 couldn't be verified, so nothing was installed. "
      . "Please report this to support\@nathanzmorse.com.",
);
my @seen;    # the messages, as they looked when they appeared

################################################################################
#                                   Helpers                                    #
################################################################################

##
# pump
#
# Handles events until something is true.
#
# Args:
#   $until (code ref): what to wait for
#   $limit (number, optional): the most seconds to wait
#
# Returns:
#   (bool) false if the time ran out
##
sub pump {
    my ( $until, $limit ) = @_;
    my $end = time + ( $limit // 10 );
    while ( time < $end ) {
        $gui::mw->update;
        return 1 if $until->();
        sleep 0.02;
    }
    return 0;
}

##
# rest
#
# Args:
#   $seconds (number): how long to handle events
##
sub rest {
    my ($seconds) = @_;
    pump( sub { 0 }, $seconds );
    return;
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
#   $dialog (widget): a message
#
# Returns:
#   (hash ref) its title, text, usable buttons and default button
##
sub describe {
    my ($dialog) = @_;
    my ( @text, @buttons, $default );
    for my $widget ( widgets($dialog) ) {
        if ( ref $widget eq 'Tk::Button' ) {
            next if $widget->cget('-state') eq 'disabled' || !$widget->manager;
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
    return {
        title   => $dialog->cget('-title'),
        text    => join( "\n", grep { defined && $_ ne '' } @text ),
        buttons => \@buttons,
        default => $default,
    };
}

##
# note_and
#
# Args:
#   $answer (string or code ref): the button to press, or what returns it
#
# Returns:
#   (code ref) a reply that notes the message first
##
sub note_and {
    my ($answer) = @_;
    return sub {
        my ($dialog) = @_;
        push @seen, describe($dialog);
        return ref $answer ? $answer->($dialog) : $answer;
    };
}

##
# progress
#
# A reply that keeps a progress message open while events are handled.
#
# Args:
#   $until (code ref, optional): ends the wait, though nothing closed it
#   $press (string, optional): the button that's pressed then
#
# Returns:
#   (code ref) the reply
##
sub progress {
    my ( $until, $press ) = @_;
    return note_and(
        sub {
            my ($dialog) = @_;
            delete $closed{$dialog};
            pump(
                sub {
                    exists $closed{$dialog} || ( $until && $until->($dialog) );
                },
                20
            );
            return exists $closed{$dialog} ? $closed{$dialog} : $press;
        }
    );
}

##
# installing
#
# A reply for the message during the installation.
#
# Args:
#   $code (int): the setup's exit code
#   $meanwhile (code ref, optional): what to do while the setup runs
#
# Returns:
#   (code ref) the reply
##
sub installing {
    my ( $code, $meanwhile ) = @_;
    my $done;
    return progress(
        sub {
            my ($dialog) = @_;
            return if $done || !setup_calls();
            $done = 1;
            $meanwhile->($dialog) if $meanwhile;
            end_setup($code);
            return;
        }
    );
}

##
# check
#
# Runs one check and waits until what it leads to is over, or can't go on.
#
# Args:
#   @replies (list): for the messages that it shows
##
sub check {
    my (@replies) = @_;
    clear_shown();
    @seen = ();
    answer(@replies);
    my $ended = curl_ends();
    updates::check();
    pump( sub { curl_ends() > $ended } );
    pump(
        sub {
            @seen >= @replies || last_title() =~ /^Update (?:Failed|Not)/;
        },
        30
    ) if @replies;
    rest(1.5);
    return;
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
    my $file = "$FAKE/log.txt";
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
    return slurp($file);
}

##
# downloads
#
# Returns:
#   (list) the exact arguments of the two downloads of version 1.3, in order
##
sub downloads {
    return map {
        [
            @CURL,
            qw(--connect-timeout 30 --speed-limit 1 --speed-time 60
              --max-filesize 300000000 --user-agent Brians-Kennels --output),
            "$updates::folder/$SETUP$_",
            "$SITE/v1.3/$SETUP$_"
        ]
    } '.sig', '';
}

##
# files
#
# Returns:
#   (list) which of the two downloads are on disk
##
sub files {
    return grep { -e } map { "$updates::folder/$SETUP$_" } '', '.sig';
}

##
# stopped
#
# Returns:
#   (bool) true once no curl runs any more
##
sub stopped {
    return pump(
        sub {
            !grep { alive($_) } curl_pids();
        },
        3
    );
}

##
# type
#
# Presses a key in a field of the main window, as the user does.
#
# Args:
#   $key (string): its keysym
##
sub type {
    my ($key) = @_;
    $gui::last_name_entry->focusForce;
    $gui::mw->update;
    $gui::last_name_entry->eventGenerate( '<KeyPress>', -keysym => $key );
    $gui::mw->update;
    return;
}

##
# hiding
#
# A reply that notes whether the window can be seen behind the message, and
# then minimizes it.
#
# Args:
#   $seen (array ref): gets 1 if it can be seen, otherwise 0
#   $reply (string or code ref): the button to press, or what returns it
#
# Returns:
#   (code ref) the reply
##
sub hiding {
    my ( $seen, $reply ) = @_;
    return sub {
        my ($dialog) = @_;
        $gui::mw->idletasks;
        push @{$seen}, $gui::mw->viewable ? 1 : 0;
        $gui::mw->withdraw;
        $gui::mw->update;
        return ref $reply ? $reply->($dialog) : note_and($reply)->($dialog);
    };
}

##
# close_now
#
# A reply that closes the program, as Windows does, while the message is open.
#
# Args:
#   $until (code ref, optional): what to wait for first
#   $ended (scalar ref): set to true if the message was ended by that
#
# Returns:
#   (code ref) the reply
##
sub close_now {
    my ( $ended, $until ) = @_;
    return note_and(
        sub {
            my ($dialog) = @_;
            pump($until) if $until;
            delete $closed{$dialog};
            $gui::mw->protocol('WM_DELETE_WINDOW')->Call;
            ${$ended} = exists $closed{$dialog};
            return $closed{$dialog};
        }
    );
}

##
# close_during
#
# Closes the program at one point of an update. Nothing can be tested after
# this in the same process.
#
# Args:
#   $when (string): 'offer', 'download' or 'installation'
##
sub close_during {
    my ($when) = @_;
    publish('1.3');
    hold( $SETUP, 'hang' ) if $when eq 'download';
    my $ended;
    my %replies = (
        offer    => [ close_now( \$ended ) ],
        download => [
            note_and('Update Now'),
            close_now( \$ended, sub { -s "$updates::folder/$SETUP" } )
        ],
        installation => [
            note_and('Update Now'), progress(),
            close_now( \$ended, sub { setup_calls() } )
        ],
    );
    my @replies = @{ $replies{$when} };
    ok exits( sub { check(@replies) } ), 'the program closes';
    ok $ended,                           'after the message has ended';
    is_deeply [ shown() ],
      [ 'Update Available', ('Updating') x ( @replies - 1 ) ],
      'without a question or another message';

    if ( $when eq 'offer' ) {
        is scalar( curl_calls() ), 1, 'nothing is downloaded';
    }
    elsif ( $when eq 'download' ) {
        ok stopped(), 'curl is ended';
    }
    if ( $when eq 'installation' ) {
        my ($pid) = setup_pids();
        ok $pid && alive($pid), 'the setup goes on running';
        end_setup(0);
    }
    else {
        is scalar( setup_calls() ), 0, 'nothing is installed';
    }
    return;
}

if ( $ENV{CLOSE_DURING} ) {
    close_during( $ENV{CLOSE_DURING} );
    done_testing;
    exit;
}

################################################################################
#                                   Versions                                   #
################################################################################

subtest 'REQ-080, REQ-096: the version and where things are' => sub {
    is updates::VERSION(), '1.2',                   'the installed version';
    is $default[0], 'C:/Windows/System32/curl.exe', 'the curl of Windows';
    is $default[1], File::Spec->tmpdir . '/brians-kennels-update',
      "a folder in the user's temp folder";
};

subtest 'REQ-080: only a newer version is an update' => sub {
    ok !updates::is_newer($_), "$_ is not" for qw(1.2 1.2.0 1.1 1.0 0.9 1.1.9);
    ok updates::is_newer($_),  "$_ is" for qw(1.3 1.9 1.10 1.2.1 2.0 10.0 1.20);
};

################################################################################
#                                GitHub's answer                               #
################################################################################

my %good = (
    tag_name => 'v1.3',
    assets   => [
        { name => $SETUP, size => 1234 }, { name => "$SETUP.sig", size => 99 }
    ]
);
my $json = JSON::PP->new->utf8->canonical->allow_nonref;

##
# read_answer
#
# Args:
#   $answer (data): what GitHub's JSON holds
#
# Returns:
#   (list) what read_release returned, or undef and its error
##
sub read_answer {
    my ($answer) = @_;
    my $release = eval { updates::read_release( $json->encode($answer) ) };
    return ( $release, $@ );
}

subtest 'REQ-080, REQ-094: a usable answer' => sub {
    my ($release) = read_answer( \%good );
    is $release->{version}, '1.3', 'the version';
    is $release->{size},    1234,  "the setup's size";
    ok $release->{complete}, 'both files are there';
    for my $tag (qw(v1.10 v1.2.1 v2.0 v9999.9999.9999)) {
        ($release) = read_answer( { %good, tag_name => $tag } );
        is $release->{version}, substr( $tag, 1 ), $tag;
    }
    for my $case (
        [ 'no signature', [ $good{assets}[0] ] ],
        [ 'no setup',     [ $good{assets}[1] ] ],
        [ 'no files',     [] ],
      )
    {
        ($release) = read_answer( { %good, assets => $case->[1] } );
        ok $release && !$release->{complete}, "$case->[0]: not complete";
    }
    ($release) = read_answer( { %good, tag_name => 'v1.4' } );
    ok $release && !$release->{complete}, 'files of another version';
};

subtest 'REQ-097, REQ-108: an unusable answer is refused' => sub {
    for my $case (
        [ 'a login page', '<html><body>Sign in to the Wi-Fi</body></html>' ],
        [ 'nothing',      '' ],
        [ 'broken JSON',  '{"tag_name":"v1.3",' ],
        [ 'random bytes', join( '', map { chr int rand 256 } 1 .. 200 ) ],
        [ 'a list',       '[{"tag_name":"v1.3"}]' ],
        [ 'a string',     '"v1.3"' ],
        [ 'a number',     '13' ],
        [ 'null',         'null' ],
        [ 'no tag',       '{"assets":[]}' ],
      )
    {
        ok !eval { updates::read_release( $case->[1] ); 1 }, $case->[0];
    }

    # The last two have digits of another script, which "\d" also matches.
    my @tags = (
        'v1.3-beta', '1.3',
        "v1.3\n",    'v1.3.4.5',
        'v1',        'V1.3',
        ' v1.3',     '',
        undef,       13,
        ['v1.3'], { v => '1.3' },
        'v1.<b>',           'v1..3',
        'v1.3/../../x',     '<script>v1.3</script>',
        "v\x{662}.\x{660}", "v2.\x{660}",
        'v10000.0',         'v1.10000',
        'v1.3.10000',       'v00001.3',
        'v99999999999999999999.1',
    );
    for my $tag (@tags) {
        my ( $release, $error ) = read_answer( { %good, tag_name => $tag } );
        ok !$release && $error,
          'tag ' . JSON::PP->new->ascii->allow_nonref->encode($tag);
    }

    # What's odd about the files doesn't matter, as long as nothing breaks and
    # nothing half is taken for complete.
    for my $assets (
        undef, 'x', 5, {},
        [ 1, 'x', undef, [], {} ],
        [ { name => [] }, { name => {} } ]
      )
    {
        my ( $release, $error ) = read_answer( { %good, assets => $assets } );
        ok $error || !$release->{complete}, 'assets ' . $json->encode($assets);
    }
    my ( $release, $error ) = read_answer(
        { %good, assets => [ 1, undef, [], {}, @{ $good{assets} } ] } );
    ok $error || $release->{complete}, 'odd entries beside the files';
    for my $size ( 'big', undef, [], {} ) {
        ( $release, $error ) = read_answer(
            {
                %good,
                assets =>
                  [ { name => $SETUP, size => $size }, $good{assets}[1] ]
            }
        );
        ok $error
          || !$release->{complete}
          || looks_like_number( $release->{size} ),
          'size ' . $json->encode($size);
    }
};

##
# junk
#
# Returns:
#   (data) something that doesn't belong in an answer
##
sub junk {
    my @junk = (
        undef,    0,
        -1,       1.5,
        '',       'abc',
        'v1.3',   'v9.9.9',
        "v1.3\n", '<b>EVIL</b>',
        [],     {},
        [ [] ], { name => [] },
        \1,           "\x{663}",
        'x' x 10_000, 'v99999999999999999999.1',
        $SETUP,       "$SETUP.sig",
    );
    return $junk[ rand @junk ];
}

##
# mutate
#
# Changes something somewhere in a copy of an answer.
#
# Args:
#   $node (data): the answer or a part of it
#
# Returns:
#   (data) the changed copy
##
sub mutate {
    my ($node) = @_;
    return junk() if !ref $node || rand() < 0.05;
    if ( ref $node eq 'HASH' ) {
        my %copy = %{$node};
        my @keys = sort keys %copy;
        my $key  = @keys && rand() < 0.9 ? $keys[ rand @keys ] : 'other';
        if   ( rand() < 0.15 ) { delete $copy{$key} }
        else                   { $copy{$key} = mutate( $copy{$key} ) }
        return \%copy;
    }
    return junk() if ref $node ne 'ARRAY';
    my @copy = @{$node};
    my $at   = int rand( @copy + 1 );
    if ( rand() < 0.15 ) { splice @copy, $at, 1 if $at < @copy }
    else                 { $copy[$at] = mutate( $copy[$at] ) }
    return \@copy;
}

subtest 'REQ-097: random answers never break anything' => sub {
    my $seed = $ENV{FUZZ_SEED} // int rand 1_000_000;
    srand $seed;
    clear_shown();
    my @bad;
    for ( 1 .. 500 ) {
        my $answer = \%good;
        $answer = mutate($answer) for 0 .. rand 3;
        my $bytes = $json->encode($answer);
        if ( rand() < 0.3 ) {
            substr( $bytes, int rand length $bytes, int rand 3 ) =
              rand() < 0.5 ? '' : chr int rand 256;
        }
        my $release;
        next if !eval { $release = updates::read_release($bytes); 1 };
        push @bad, $bytes
          if ref $release ne 'HASH'
          || ( $release->{version} // '' ) !~
          /\A[0-9]{1,4}(?:\.[0-9]{1,4}){1,2}\z/
          || ( $release->{complete}
            && !looks_like_number( $release->{size} ) );
    }
    is scalar(@bad), 0, 'each one is refused or read properly'
      or diag "seed $seed: $bad[0]";
    is scalar( shown() ), 0, 'and shows nothing';
};

################################################################################
#                                   Checking                                   #
################################################################################

subtest 'REQ-079, REQ-096, REQ-105, REQ-108: a check without internet' => sub {
    mkdir $updates::folder or die $!;
    spew( "$updates::folder/old.exe", 'old' );
    my $log = logged( sub { check() } );
    is scalar( curl_calls() ), 1, 'the check asks at once';
    is scalar(@hourly),        1, 'and plans the next one in an hour';
    ok !-e "$updates::folder/old.exe", 'what was downloaded before is removed';
    is scalar( shown() ),      0,     'nothing is shown';
    is $updates::last_success, undef, 'it did not succeed';
    like $log,   qr/update/i, 'it is logged';
    unlike $log, qr/error/i,  'without the word that stops a build';

    logged(
        sub {
            Tk::Callback->new( $hourly[-1] )->Call;
            pump( sub { curl_ends() > 1 } );
            rest(1.5);
        }
    );
    is scalar( curl_calls() ), 2, 'an hour later it asks again';
    is scalar(@hourly),        2, 'and plans the one after';
};

subtest 'REQ-108: a check that fails is only logged' => sub {
    for my $case (
        [ 'a login page', '<html>Sign in</html>' ],
        [ 'broken JSON',  '{' ],
        [ 'no version',   '{"message":"Not Found"}' ],
      )
    {
        serve( 'latest', $case->[1] );
        my $log = logged( sub { check() } );
        is scalar( shown() ),      0,     "$case->[0]: nothing is shown";
        is $updates::last_success, undef, "$case->[0]: no success";
        like $log,   qr/update/i, "$case->[0]: logged";
        unlike $log, qr/error/i,  "$case->[0]: not as an error";
    }
    local $updates::curl = "$FAKE/no curl";
    my $planned = @hourly;
    clear_shown();
    my $log = logged(
        sub {
            updates::check();
            rest(2);
        }
    );
    is scalar( shown() ),      0,            'without curl: nothing is shown';
    is $updates::last_success, undef,        'no success';
    is scalar(@hourly),        $planned + 1, 'and the next check is planned';
    like $log,   qr/update/i, 'logged';
    unlike $log, qr/error/i,  'not as an error';
};

subtest 'REQ-048, REQ-080, REQ-102: what a check asks' => sub {
    forget();
    publish('1.2');
    my $before = int time;
    my $log    = logged( sub { check() } );
    is_deeply [ curl_calls() ], [
        [
            @CURL,
            qw(--max-time 30 --max-filesize 1000000
              --user-agent Brians-Kennels --output),
            "$updates::folder/latest.json",
            'https://api.github.com/repos/nathanzm/brians-kennels/'
              . 'releases/latest'
        ]
      ],
      'the latest release, and nothing about this computer or its records';
    is scalar( shown() ), 0, 'the installed version is not offered';
    ok defined $updates::last_success
      && $updates::last_success >= $before
      && $updates::last_success <= time, 'the check succeeded';
    like $log, qr/1\.2\b/, 'the result is logged';
    publish('1.1');
    check();
    is scalar( shown() ), 0, 'an older one is not either';
};

subtest 'REQ-079, REQ-109: checking does not hold anything up' => sub {
    forget();
    publish('1.2');
    hold( 'latest', 'wait' );
    my $planned = @hourly;
    my $start   = time;
    updates::check();
    cmp_ok time - $start, '<', 1, 'the check returns at once';
    my ( $clicked, $longest ) = ( 0, 0 );
    $gui::mw->after( 100, sub { $clicked = 1 } );
    my $last = time;
    pump(
        sub {
            $longest = time - $last if time - $last > $longest;
            $last    = time;
            return 0;
        },
        1.5
    );
    ok $clicked, 'clicks are handled while GitHub is slow';
    cmp_ok $longest, '<', 1, 'all the time';
    updates::check();
    rest(0.5);
    is scalar( curl_calls() ), 1,            'only one check runs at a time';
    is scalar(@hourly),        $planned + 2, 'the next one is still planned';
    unserve('latest.wait');
    pump( sub { curl_ends() } );
    rest(1.5);
};

################################################################################
#                                   Offering                                   #
################################################################################

subtest 'REQ-094, REQ-095: a release without its files is not offered' => sub {
    for my $case (
        [ 'no signature',       assets => [$SETUP] ],
        [ 'no setup',           assets => ["$SETUP.sig"] ],
        [ 'no files',           assets => [] ],
        [ 'a setup of nothing', size   => 0 ],
      )
    {
        my ( $name, %change ) = @{$case};
        forget();
        publish( '1.3', %change );
        my $log = logged( sub { check( note_and('Ok') ) } );
        is_deeply [ shown() ], ['Update Not Safe'], "$name: a warning";
        is $seen[0]{text}, $TEXT{unsafe}, 'that says what to do';
        is_deeply $seen[0]{buttons}, ['Ok'], 'with one button';
        is scalar( curl_calls() ), 1, 'nothing is downloaded';
        like $log, qr/1\.3/, 'and it is logged';
    }
    $gui::current_entries{city} = 'New';
    check();
    is scalar( shown() ), 0, 'not on top of unsaved work';
    answer( note_and('Ok') );
    $gui::current_entries{city} = '';
    pump( sub { @seen }, 5 );
    rest(0.5);
    is_deeply [ shown() ], ['Update Not Safe'], 'but afterwards';
};

subtest 'REQ-081: an update is offered at a free moment' => sub {
    forget();
    publish('1.3');
    my @busy = (
        [
            'unsaved changes',
            sub { $gui::current_entries{city} = 'New' },
            sub { $gui::current_entries{city} = '' }
        ],
        [
            'a save going on',
            sub { $functions::currently_saving = 1 },
            sub { $functions::currently_saving = 0 }
        ],
    );
    for my $case (@busy) {
        my ( $name, $start, $end ) = @{$case};
        $start->();
        check();
        is scalar( shown() ), 0, "$name: no offer";
        my $calls = curl_calls();
        updates::check();
        rest(1);
        is scalar( curl_calls() ), $calls, 'and no second check meanwhile';
        answer( note_and('Later') );
        $end->();
        pump( sub { @seen }, 5 );
        rest(0.5);
        is_deeply [ shown() ], ['Update Available'], 'then it comes';
    }

    # One of the program's own kind, which holds the input as when it's shown.
    my $open = $gui::mw->Dialog(
        -title   => 'Another Message',
        -text    => 'Something else',
        -buttons => ['Ok']
    );
    $open->Popup;
    $gui::mw->update;
    $open->grab;
    check();
    is $gui::mw->grabCurrent, $open, 'a message is open';
    is scalar( shown() ),     0,     'an open message: no offer';
    answer( note_and('Later') );
    $open->grabRelease;
    $open->destroy;
    pump( sub { @seen }, 5 );
    rest(0.5);
    is_deeply [ shown() ], ['Update Available'], 'then it comes';
};

subtest 'REQ-082, REQ-083, REQ-084, REQ-097: the offer' => sub {
    forget();
    publish('1.3');
    my $calls;
    my $log = logged(
        sub {
            check(
                note_and(
                    sub {
                        updates::check();
                        rest(1);
                        $calls = curl_calls();
                        return 'Later';
                    }
                )
            );
        }
    );
    is $calls, 1, 'no check while it is open';
    is_deeply $seen[0],
      {
        title   => 'Update Available',
        text    => $TEXT{offer},
        buttons => [ 'Update Now', 'Later' ],
        default => 'Update Now',
      },
      'it urges, and names only the version';
    like $log, qr/Later/, 'the answer is logged';
    for my $reply ( undef, 'Later' ) {
        check( note_and($reply) );
        is_deeply [ shown() ], ['Update Available'],
          'the next check offers it again';
    }
    is scalar( grep { $_->[-1] !~ /latest$/ } curl_calls() ), 0,
      'nothing is downloaded without a yes';
    is scalar( setup_calls() ), 0, 'or installed';
};

subtest 'REQ-081, REQ-106: nothing is offered in a minimized window' => sub {
    for my $case (
        [ 'Update Available', 'Later' ],
        [ 'Update Not Safe',  'Ok', assets => [] ],
      )
    {
        my ( $title, $button, %change ) = @{$case};
        forget();
        publish( '1.3', %change );
        $gui::mw->withdraw;
        $gui::mw->update;
        check();
        rest(2);
        is scalar( shown() ), 0, "$title: waits while it's minimized";
        answer( note_and($button) );
        $gui::mw->deiconify;
        pump( sub { @seen }, 5 );
        rest(0.5);
        is_deeply [ shown() ], [$title], "$title: comes once it's back";
    }
};

subtest 'REQ-095, REQ-107: a minimized window comes back for a message' => sub {
    forget();
    publish('1.3');
    my @seen_window;
    check(
        hiding( \@seen_window, 'Update Now' ),
        hiding( \@seen_window, progress() ),
        hiding( \@seen_window, installing(2) ),
        hiding( \@seen_window, 'Ok' )
    );
    is_deeply [ shown() ],
      [ 'Update Available', 'Updating', 'Updating', 'Update Failed' ],
      'all messages of a failed installation';
    is_deeply \@seen_window, [ 1, 1, 1, 1 ],
      'the window is back for the download, the installation and the failure';

    forget();
    publish( '1.3', tamper => 1 );
    @seen_window = ();
    $gui::mw->deiconify;
    $gui::mw->update;
    check(
        hiding( \@seen_window, 'Update Now' ),
        hiding( \@seen_window, progress() ),
        hiding( \@seen_window, 'Ok' )
    );
    is last_title(), 'Update Not Safe', 'a wrong signature';
    is_deeply \@seen_window, [ 1, 1, 1 ], 'the window is back for the warning';
    $gui::mw->deiconify;
    $gui::mw->update;
};

subtest 'REQ-081, REQ-109: no offer right after a key press' => sub {
    forget();
    publish('1.3');
    clear_shown();
    @seen = ();
    answer( note_and('Later') );

    type('q');
    isnt $gui::current_entries{'last name'}, '', 'typing still fills the field';
    $gui::current_entries{'last name'} = '';
    type('Tab');
    isnt $gui::mw->focusCurrent, $gui::last_name_entry,
      'and Tab still moves on';

    type('Shift_L');
    my $pressed = time;
    updates::check();
    pump( sub { @seen }, $pressed + 2 - time );
    is scalar( shown() ), 0,
      'no offer yet, which Enter could accept by accident';
    ok pump( sub { @seen }, 10 ), 'but soon after';
    rest(0.5);
    is_deeply [ shown() ], ['Update Available'], 'once';
};

################################################################################
#                                 Downloading                                  #
################################################################################

subtest 'REQ-085: the download can be cancelled' => sub {
    forget();
    publish('1.3');
    hold( $SETUP, 'hang' );
    my $partial = sub { -s "$updates::folder/$SETUP" };
    check( note_and('Update Now'), progress( $partial, 'Cancel' ) );
    is_deeply [ shown() ], [ 'Update Available', 'Updating' ],
      'and nothing more is said';
    is $seen[1]{text}, $TEXT{download}, 'what is going on';
    is_deeply $seen[1]{buttons}, ['Cancel'], 'with a way out';
    ok stopped(), 'curl is ended';
    is_deeply [ files() ], [], 'and nothing of the download stays';
    is scalar( setup_calls() ), 0, 'nothing is installed';

    unserve("$SETUP.hang");
    check( note_and('Later') );
    is_deeply [ shown() ], ['Update Available'],
      'REQ-084: the next check offers it again';
};

subtest 'REQ-106, REQ-107: a download that fails' => sub {
    for my $case (
        [ 'no signature to get', sub { unserve("$SETUP.sig") } ],
        [ 'no setup to get',     sub { unserve($SETUP) } ],
        [ 'a short setup',       sub { publish( '1.3', size => 100_000 ) } ],
        [ 'a long setup',        sub { publish( '1.3', size => 100 ) } ],
      )
    {
        my ( $name, $break ) = @{$case};
        forget();
        publish('1.3');
        $break->();
        check( note_and('Update Now'), progress(), note_and('Ok') );
        is_deeply [ shown() ],
          [ 'Update Available', 'Updating', 'Update Failed' ],
          "$name: the user is told";
        is $seen[-1]{text}, $TEXT{failed}, 'how to go on';
        is_deeply $seen[-1]{buttons}, ['Ok'], 'with one button';
        is scalar( setup_calls() ), 0, 'and nothing is installed';
    }
};

subtest 'REQ-093, REQ-095: a wrong signature' => sub {
    for my $case (
        [ 'a changed setup', sub { publish( '1.3', tamper => 1 ) } ],
        [
            "another version's signature",
            sub {
                publish( '1.3', signed_name => 'Brians-Kennels-Setup-1.4.exe' );
            }
        ],
        [ 'no signature', sub { serve( "$SETUP.sig", "not one\n" ) } ],
      )
    {
        my ( $name, $break ) = @{$case};
        forget();
        publish('1.3');
        $break->();
        my $log = logged(
            sub {
                check( note_and('Update Now'), progress(), note_and('Ok') );
            }
        );
        is_deeply [ shown() ],
          [ 'Update Available', 'Updating', 'Update Not Safe' ],
          "$name: the user is warned";
        is $seen[-1]{text}, $TEXT{unsafe}, 'and asked to report it';
        ok !-e "$updates::folder/$SETUP", 'the file is removed';
        is scalar( setup_calls() ), 0, 'and never started';
        like $log, qr/signature/i, 'it is logged';
    }
};

################################################################################
#                                 Installing                                   #
################################################################################

subtest 'REQ-085, REQ-086, REQ-093, REQ-096, REQ-110: an installation' => sub {
    forget();
    publish('1.3');
    hold( $SETUP, 'slow' );
    my @verified;
    my $verify = \&crypto::signature_ok;
    no warnings 'redefine';
    local *crypto::signature_ok = sub {
        my @what = @_;
        my $ok   = $verify->(@what);
        push @verified, [ @what, !!$ok, scalar setup_calls() ];
        return $ok;
    };

    my @fractions;
    my $sample = sub {
        my ($dialog) = @_;
        my ($bar)    = grep { ref $_ eq 'Tk::ProgressBar' } widgets($dialog)
          or return;
        my ( $from, $to ) = map { $bar->cget($_) } '-from', '-to';
        push @fractions, ( ( $bar->value // $from ) - $from ) / ( $to - $from );
        return;
    };
    my %during;
    my $meanwhile = sub {
        my ($dialog) = @_;
        my $handler  = $dialog->protocol('WM_DELETE_WINDOW');
        my $before   = $dialog->{selected_button} // 'nothing';
        $handler->Call if ref $handler;
        rest(0.3);
        $during{closable} =
            !ref $handler
          || exists $closed{$dialog}
          || ( $dialog->{selected_button} // 'nothing' ) ne $before;
        my $calls = curl_calls();
        updates::check();
        rest(0.5);
        $during{checked} = curl_calls() - $calls;
        updates::stop();
        rest(0.5);
        my ($pid) = setup_pids();
        $during{alive} = alive($pid);
    };
    my $log = logged(
        sub {
            check(
                note_and('Update Now'),      progress($sample),
                installing( 0, $meanwhile ), note_and('Ok')
            );
        }
    );

    is_deeply [ shown() ],
      [ 'Update Available', 'Updating', 'Updating', 'Update Failed' ],
      'a setup that ends by itself has failed';
    my @calls = curl_calls();
    is_deeply [ @calls[ 1, 2 ] ], [ downloads() ],
      'the signature, then the setup, from addresses built from the version';
    is_deeply \@verified, [ [ "$updates::folder/$SETUP", $SETUP, !!1, 0 ] ],
      'the signature is checked before anything runs';
    is_deeply [ setup_calls() ],
      [ [ "$updates::folder/$SETUP", '/SILENT', '/NOCANCEL', '/NORESTART' ] ],
      'the setup runs without questions';
    my %between = map { $_ => 1 } grep { $_ > 0 && $_ < 1 } @fractions;
    cmp_ok scalar( keys %between ), '>=', 2, 'the progress bar moves';
    is_deeply \@fractions, [ sort { $a <=> $b } @fractions ], 'forward';
    is $seen[2]{text}, $TEXT{install}, 'what is going on';
    is_deeply $seen[2]{buttons}, [], 'there is nothing to press';
    ok !$during{closable}, 'the message cannot be closed';
    is $during{checked}, 0, 'no check runs meanwhile';
    ok $during{alive}, 'a running setup is never ended';
    like $log, qr/Update Now/, 'the answer is logged';
    like $log, qr/download/i,  'the download';
    like $log, qr/signature/i, 'the signature';
    like $log, qr/setup/i,     'and the start of the setup';
};

subtest 'REQ-060, REQ-110: closing with unsaved changes can be refused' => sub {
    forget();
    publish('1.3');
    my ( $ended, $exited );
    $exited = exits(
        sub {
            check(
                note_and('Update Now'),
                progress(),
                close_now(
                    \$ended,
                    sub {
                        return if !setup_calls();
                        fill( city => 'New' );
                        return 1;
                    }
                ),
                note_and('Cancel')
            );
        }
    );
    ok !$exited, 'the program stays open';
    ok $ended,   'the message of the installation has ended';
    is_deeply [ shown() ],
      [ 'Update Available', 'Updating', 'Updating', 'Unsaved Data' ],
      'after the question about the changes';
    end_setup(0);
    rest(1.5);
    is scalar( shown() ), 4, 'and nothing more is said';
    $gui::current_entries{city} = '';
    check( note_and('Later') );
    is_deeply [ shown() ], ['Update Available'], 'a later check works';
};

subtest 'REQ-105, REQ-106, REQ-107: a setup that fails' => sub {
    forget();
    publish('1.3');
    my $log = logged(
        sub {
            check(
                note_and('Update Now'), progress(),
                installing(2),          note_and('Ok')
            );
        }
    );
    is last_title(),    'Update Failed', 'exit code 2: the user is told';
    is $seen[-1]{text}, $TEXT{failed},   'how to go on';
    ok scalar(
        grep { /setup/i && /(?<![\w.\/-])2(?![\w\/-])/ } split /\n/, $log
      ),
      'the exit code is logged';

    forget();
    publish('1.3');
    my $verify = \&crypto::signature_ok;
    {
        no warnings 'redefine';
        local *crypto::signature_ok = sub {
            my @what = @_;
            my $ok   = $verify->(@what);
            unlink $what[0];    # as a virus scanner does
            return $ok;
        };

        # A setup that can't start may or may not get its own message first.
        my $any;
        $any = sub {
            my ($dialog) = @_;
            return progress()->($dialog)
              if $dialog->cget('-title') eq 'Updating';
            return note_and(
                $dialog->cget('-title') eq 'Update Failed'
                ? 'Ok'
                : 'Update Now'
            )->($dialog);
        };
        check( $any, $any, $any, $any );
    }
    is last_title(), 'Update Failed', 'a removed setup: the user is told';
    is scalar( setup_calls() ), 0,    'and nothing runs';

    clear_shown();
    my $entries = () = read_db();
    functions::clear_all_fields();
    fill( 'last name' => 'New', 'first name' => 'Ned', 'pet name' => 'Pip' );
    answer('Ok');
    functions::save_entry();
    is scalar( () = read_db() ), $entries + 1,
      'the program goes on working, and saves';
    functions::clear_all_fields();
    check( note_and('Later') );
    is_deeply [ shown() ], ['Update Available'], 'and offers it again';
};

subtest 'REQ-080, REQ-084: an offer that waited an hour is not followed' =>
  sub {
    forget();
    publish('1.3');
    $gui::current_entries{city} = 'New';
    check();
    my ( $planned, $asked ) = ( scalar @hourly, scalar curl_calls() );
    unserve();    # the release is withdrawn
    $ahead += 3600;
    $gui::current_entries{city} = '';
    ok pump( sub { curl_calls() > $asked }, 5 ), 'a new check starts at once';
    rest(1.5);
    my @calls = curl_calls();
    is scalar(@calls), $asked + 1, 'one check, and no download';
    like $calls[-1][-1], qr{/releases/latest\z}, 'of the latest release';
    is scalar( shown() ), 0,        'the old release is not offered';
    is scalar(@hourly),   $planned, 'the hourly checks go on as before';

    publish('1.3');
    $gui::current_entries{city} = 'New';
    check();
    publish('1.4');    # takes its place
    $ahead += 3600;
    answer( note_and('Later') );
    $gui::current_entries{city} = '';
    pump( sub { @seen }, 10 );
    rest(0.5);
    is_deeply [ shown() ], ['Update Available'], 'one offer';
    like $seen[0] && $seen[0]{text}, qr/\AVersion 1\.4 /,
      'of what the new check found';

    forget();
    publish('1.3');
    $gui::current_entries{city} = 'New';
    check();
    $ahead += 3500;
    answer( note_and('Later') );
    $gui::current_entries{city} = '';
    pump( sub { @seen }, 5 );
    rest(0.5);
    is_deeply [ shown() ], ['Update Available'], 'not yet an hour: offered';
    is scalar( curl_calls() ), 1, 'without another check';
  };

subtest 'REQ-080, REQ-084: an offer answered after an hour' => sub {
    forget();
    publish('1.3');
    my $planned;
    check(
        note_and(
            sub {
                unserve();    # the release is withdrawn
                $ahead += 3600;
                $planned = @hourly;
                return 'Update Now';
            }
        ),
        note_and('Ok')
    );
    my @calls = curl_calls();
    is_deeply [ shown() ], [ 'Update Available', 'Update Failed' ],
      'REQ-107: a user who agreed is told that there is no update';
    is scalar(@calls), 2, 'a new check, and no download';
    like $calls[-1][-1], qr{/releases/latest\z}, 'of the latest release';
    is scalar( setup_calls() ), 0,        'nothing is installed';
    is scalar(@hourly),         $planned, 'the hourly checks go on as before';

    forget();
    publish('1.3');
    check( note_and( sub { $ahead += 3500; return 'Update Now' } ),
        progress( sub { 1 }, 'Cancel' ) );
    is_deeply [ shown() ], [ 'Update Available', 'Updating' ],
      'not yet an hour: downloaded';

    forget();
    publish('1.3');
    check( note_and( sub { $ahead += 3600; return 'Update Now' } ),
        note_and('Later') );
    is_deeply [ shown() ], [ 'Update Available', 'Update Available' ],
      'a release that is still there is offered again';
    forget();
    unserve();
    check();
    is_deeply [ shown() ], [], 'and later checks fail silently as usual';
};

subtest 'REQ-106: closing the program ends curl' => sub {
    forget();
    publish('1.3');
    hold( 'latest', 'wait' );
    updates::check();
    ok pump( sub { curl_pids() } ), 'a check is going on';
    my ($pid) = curl_pids();
    updates::stop();
    ok stopped(),            'and is ended';
    ok !-e $updates::folder, 'with nothing left in the temp folder';
    rest(1);
    ok !alive($pid), 'for good';
};

subtest 'REQ-086, REQ-109: only the setup shows a window' => sub {
    my @calls;
    no warnings qw(once redefine);
    local *Win32::SetChildShowWindow =
      sub { push @calls, @_ ? $_[0] : 'default'; return };
    for my $show ( 0, 1 ) {
        @calls = ();
        my $code;
        updates::run( $show, sub { ($code) = @_ }, '/bin/true' );
        is_deeply \@calls, [ $show, 'default' ],
          $show ? 'shown' : 'hidden, and slips open as usual afterwards';
        ok pump( sub { defined $code } ) && $code == 0, 'and it runs';
    }
};

for my $when (qw(offer download installation)) {
    subtest "REQ-106, REQ-110: the program is closed during the $when" => sub {
        local $ENV{CLOSE_DURING} = $when;
        local $ENV{PERL5OPT}     = $perl5opt;
        open my $run, '-|', $^X, __FILE__ or die $!;
        my @output = <$run>;
        ok close($run), 'all of it works' or diag @output;
    };
}

done_testing;
