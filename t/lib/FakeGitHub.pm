# FakeGitHub.pm: stand-ins for curl and for the setup of a release, and a
# release key made for the test, so that updates run without a network.
package FakeGitHub;

use strict;
use warnings;

use Digest::SHA 'sha512';            # the hash that a signature covers
use Exporter 'import';               # shares the functions below
use File::Path qw(make_path);        # creates folders
use File::Temp 'tempdir';            # temporary folders
use JSON::PP ();                     # writes GitHub's answers
use MIME::Base64 'encode_base64';    # writes keys and signatures

our @EXPORT = qw(
  $FAKE $OPENSSL github use_fakes publish serve unserve hold sign
  curl_calls setup_calls curl_ends curl_pids setup_pids end_setup alive forget
);

our $FAKE;                           # the folder of the stand-ins
our $OPENSSL = '/usr/bin/openssl';
my ( $owner, @folders ) = ($$);

################################################################################
#                                  Stand-ins                                   #
################################################################################

# Both note how they're started. curl answers with the file in serve/ that has
# the address's last part as its name, and fails without one. A file beside it
# makes it wait (.wait, while it exists), stop halfway (.hang) or write slowly
# (.slow).
my $CURL = <<'END';
use strict;
use warnings;

sub note {
    my ( $file, $line ) = @_;
    open my $fh, '>>', "$dir/$file" or die $!;
    print {$fh} "$line\n";
    close $fh or die $!;
}

note( 'curl.calls', join "\x1f", @ARGV );
note( 'curl.pids', $$ );
my ($at)   = grep { $ARGV[$_] eq '--output' } 0 .. $#ARGV;
my $out    = $ARGV[ $at + 1 ];
my ($name) = $ARGV[-1] =~ m{([^/]+)$};
my $source = "$dir/serve/$name";

sub finish {
    my ($code) = @_;
    note( 'curl.ends', $code );
    exit $code;
}

my $limit = time + 30;
select undef, undef, undef, 0.05 while -e "$source.wait" && time < $limit;
open my $in, '<:raw', $source or finish(22);
my $bytes = do { local $/; <$in> };
open my $fh, '>:raw', $out or finish(23);
chmod 0755, $out;    # a downloaded stand-in setup has to run
$| = 1;
select( ( select($fh), $| = 1 )[0] );
if ( -e "$source.hang" ) {
    print {$fh} substr $bytes, 0, int( length($bytes) / 2 );
    sleep 30;
    finish(28);
}
my $pieces = -e "$source.slow" ? 6 : 1;
my $size   = int( length($bytes) / $pieces ) + 1;
for my $piece ( 0 .. $pieces - 1 ) {
    print {$fh} substr $bytes, $piece * $size, $size
      if $piece * $size < length $bytes;
    select undef, undef, undef, 0.7 if $pieces > 1;
}
close $fh or finish(23);
finish(0);
END

# The setup runs until the test gives it an exit code.
my $SETUP = <<'END';
use strict;
use warnings;

sub note {
    my ( $file, $line ) = @_;
    open my $fh, '>>', "$dir/$file" or die $!;
    print {$fh} "$line\n";
    close $fh or die $!;
}

note( 'setup.calls', join "\x1f", $0, @ARGV );
note( 'setup.pids', $$ );
my $limit = time + 30;
select undef, undef, undef, 0.05 while !-s "$dir/setup.end" && time < $limit;
open my $fh, '<', "$dir/setup.end" or exit 1;
exit 0 + <$fh>;
END

################################################################################
#                                  Functions                                   #
################################################################################

##
# github
#
# Makes new stand-ins and a new release key in their own folder, with nothing
# to serve.
#
# Returns:
#   (string) the folder, also in $FAKE
##
sub github {
    $FAKE = tempdir( CLEANUP => 1 );
    push @folders, $FAKE;
    make_path("$FAKE/serve");
    put( "$FAKE/curl", "#!$^X\nmy \$dir = '$FAKE';\n$CURL" );
    chmod 0755, "$FAKE/curl" or die $!;
    openssl( qw(genpkey -algorithm ed25519 -out), "$FAKE/key.pem" );
    openssl(
        qw(pkey -pubout -outform DER -in), "$FAKE/key.pem",
        '-out',                            "$FAKE/key.der"
    );
    my $key = pack 'N/a N/a', 'ssh-ed25519', substr get("$FAKE/key.der"), -32;
    put( "$FAKE/release_key.pub",
        'ssh-ed25519 ' . encode_base64( $key, '' ) . " test\n" );
    return $FAKE;
}

##
# use_fakes
#
# Points the loaded app at the stand-ins. The update folder doesn't exist yet.
##
sub use_fakes {
    no warnings 'once';
    $updates::curl   = "$FAKE/curl";
    $updates::folder = "$FAKE/update";
    $crypto::openssl = $OPENSSL;
    $crypto::keys    = $FAKE;
    return;
}

##
# sign
#
# Signs as "ssh-keygen -Y sign -n <name>" does, with the test's key.
#
# Args:
#   $bytes (string): what to sign
#   $name (string): the name to sign it for
#
# Returns:
#   (string) the signature file's content
##
sub sign {
    my ( $bytes, $name ) = @_;
    put( "$FAKE/message",
        'SSHSIG' . pack( '(N/a)4', $name, '', 'sha512', sha512($bytes) ) );
    openssl(
        qw(pkeyutl -sign -rawin -inkey), "$FAKE/key.pem",
        '-in',                           "$FAKE/message",
        '-out',                          "$FAKE/signature"
    );
    my $blob = 'SSHSIG' . pack 'N/a N/a', 'ssh-ed25519', get("$FAKE/signature");
    return
        "-----BEGIN SSH SIGNATURE-----\n"
      . encode_base64($blob)
      . "-----END SSH SIGNATURE-----\n";
}

##
# publish
#
# Serves a release as the latest one. Its answer also holds text and addresses
# that the program must neither show nor use.
#
# Args:
#   $version (string): such as '1.3'
#   %change (hash): what's different from a good release: assets (array ref of
#       file names), size (the setup's, in the answer), signed_name, tamper
#       (true changes the setup after it's signed)
#
# Returns:
#   (string) the setup's file name
##
sub publish {
    my ( $version, %change ) = @_;
    my $name  = "Brians-Kennels-Setup-$version.exe";
    my $setup = "#!$^X\n# version $version\nmy \$dir = '$FAKE';\n$SETUP"
      . ( '#' . ( 'x' x 70 ) . "\n" ) x 900;
    my $signature = sign( $setup, $change{signed_name} // $name );
    $setup =~ s/# version/# Version/ if $change{tamper};
    serve( $name,       $setup );
    serve( "$name.sig", $signature );
    my %size   = ( $name => $change{size} // length $setup );
    my @assets = map {
        {
            name                 => $_,
            size                 => $size{$_} // length $signature,
            browser_download_url => 'https://evil.example/EVIL.exe',
        }
    } @{ $change{assets} // [ $name, "$name.sig" ] };
    serve(
        'latest',
        JSON::PP->new->utf8->encode(
            {
                tag_name => "v$version",
                name     => 'EVIL name',
                body     => '<b>EVIL text</b>',
                html_url => 'https://evil.example/',
                assets   => \@assets,
            }
        )
    );
    return $name;
}

##
# serve
#
# Args:
#   $name (string): the last part of an address
#   $bytes (string): what curl gets from it
##
sub serve {
    my ( $name, $bytes ) = @_;
    put( "$FAKE/serve/$name", $bytes );
    return;
}

##
# unserve
#
# Args:
#   @names (list): what curl can't get any more; all of it without any
##
sub unserve {
    my @names = @_;
    unlink @names
      ? map { "$FAKE/serve/$_" } @names
      : glob "$FAKE/serve/*";
    return;
}

##
# hold
#
# Args:
#   $name (string): a served file
#   $how (string): 'wait', 'hang' or 'slow'
##
sub hold {
    my ( $name, $how ) = @_;
    put( "$FAKE/serve/$name.$how", '' );
    return;
}

##
# curl_calls
#
# Returns:
#   (list) array refs of the arguments of each start of curl
##
sub curl_calls {
    return map { [ split /\x1f/ ] } lines('curl.calls');
}

##
# setup_calls
#
# Returns:
#   (list) array refs, one per start of a setup: its path, then its arguments
##
sub setup_calls {
    return map { [ split /\x1f/ ] } lines('setup.calls');
}

##
# curl_ends, curl_pids, setup_pids
#
# Returns:
#   (list) exit codes of the curls that ended by themselves; the process IDs
##
sub curl_ends  { return lines('curl.ends') }
sub curl_pids  { return lines('curl.pids') }
sub setup_pids { return lines('setup.pids') }

##
# end_setup
#
# Args:
#   $code (int): the exit code of the running setup, or of the next one
##
sub end_setup {
    my ($code) = @_;
    put( "$FAKE/setup.end", "$code\n" );
    return;
}

##
# forget
#
# Forgets the noted starts, what's served and the setup's exit code.
##
sub forget {
    unlink map { "$FAKE/$_" }
      qw(curl.calls curl.ends curl.pids setup.calls setup.pids setup.end);
    unserve();
    return;
}

##
# alive
#
# Args:
#   $pid (int): a process
#
# Returns:
#   (bool) true if it's running
##
sub alive {
    my ($pid) = @_;
    open my $fh, '<', "/proc/$pid/stat" or return 0;
    return ( <$fh> // '' ) !~ /\) [ZX] /;
}

##
# openssl
#
# Args:
#   @args (list): what to start openssl with
##
sub openssl {
    my (@args) = @_;
    CORE::system( $OPENSSL, @args ) == 0 or die "openssl $args[0] failed";
    return;
}

##
# put, get, lines
#
# Write, read, and read the lines of a file.
##
sub put {
    my ( $path, $bytes ) = @_;
    open my $fh, '>:raw', $path or die "$path: $!";
    print {$fh} $bytes;
    close $fh or die "$path: $!";
    return;
}

sub get {
    my ($path) = @_;
    open my $fh, '<:raw', $path or die "$path: $!";
    local $/ = undef;
    return <$fh>;
}

sub lines {
    my ($file) = @_;
    my @lines;
    if ( open my $fh, '<', "$FAKE/$file" ) { chomp( @lines = <$fh> ) }
    return @lines;
}

# No stand-in outlives the test.
END {
    if ( $$ == $owner ) {
        local $?;
        for my $folder (@folders) {
            local $FAKE = $folder;
            kill 'KILL', grep { alive($_) } curl_pids(), setup_pids();
        }
    }
}

1;
