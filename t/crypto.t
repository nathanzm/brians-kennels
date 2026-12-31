# crypto.t: checks the signatures on updates and the encryption of support
# files, with the real openssl program.
use strict;
use warnings;

# Sees files that are removed again. Before the modules that remove some.
BEGIN {
    *CORE::GLOBAL::unlink = sub {
        my @files = @_ ? @_ : $_;
        main::look(@files) if defined &main::look;
        return CORE::unlink(@files);
    };
}

use File::Copy qw(copy);       # copies the test data
use File::Find qw(find);       # lists every file the tests leave
use File::Temp qw(tempdir);    # a folder to work in
use FindBin;                   # finds the repo's folders
use Test::More;                # test functions

use lib "$FindBin::Bin/../src";
use crypto ();                 # what's tested

my $data    = "$FindBin::Bin/data";
my $openssl = $^O eq 'MSWin32'
  ? "$FindBin::Bin/../strawberry-perl/c/bin/openssl.exe"
  : '/usr/bin/openssl';
my $name = 'Brians-Kennels-Setup-1.2.exe';    # what data/setup.bin.sig signs

my $root = tempdir( CLEANUP => 1 );
my $tmp  = "$root/tmp";                       # the temp folder of the tests
mkdir $tmp or die "$tmp: $!";
local @ENV{qw(TMPDIR TEMP TMP)} = ($tmp) x 3;

my $secret = 'Rex, 12 Example Road, 555-0100';    # made-up customer data
my @leaks;    # files that held it in plain text

##
# read_file
#
# Args:
#   $path (string): a file
#
# Returns:
#   (string) its bytes
##
sub read_file {
    my ($path) = @_;
    open my $fh, '<:raw', $path or die "$path: $!";
    local $/ = undef;
    my $bytes = <$fh>;
    close $fh or die "$path: $!";
    return $bytes;
}

##
# write_file
#
# Args:
#   $path (string): a file
#   $bytes (string): what it holds afterwards
#
# Returns:
#   (string) the path
##
sub write_file {
    my ( $path, $bytes ) = @_;
    open my $fh, '>:raw', $path or die "$path: $!";
    print {$fh} $bytes or die "$path: $!";
    close $fh          or die "$path: $!";
    return $path;
}

##
# look
#
# Notes the files that hold the made-up customer data in plain text.
#
# Args:
#   @files (list): paths; what isn't a file is skipped
#
# Returns:
#   nothing
##
sub look {
    my (@files) = @_;
    push @leaks, grep { -f && index( read_file($_), $secret ) >= 0 } @files;
    return;
}

##
# quietly
#
# Runs code and catches everything it and the programs it starts print.
#
# Args:
#   $code (code): what to run
#
# Returns:
#   (list) whether it returned, its value or its error, and what it printed
##
sub quietly {
    my ($code) = @_;
    my $log = "$root/output.log";
    open my $out, '>&', \*STDOUT or die "STDOUT: $!";
    open my $err, '>&', \*STDERR or die "STDERR: $!";
    close STDOUT                or die "STDOUT: $!";
    open STDOUT, '>', $log      or die "$log: $!";
    close STDERR                or die "STDERR: $!";
    open STDERR, '>>&', \*STDOUT or die "STDERR: $!";
    my $value;
    my $returned = eval { $value = $code->(); 1 };
    my $error    = $@;
    close STDERR             or die "STDERR: $!";
    close STDOUT             or die "STDOUT: $!";
    open STDOUT, '>&', $out or die "STDOUT: $!";
    open STDERR, '>&', $err or die "STDERR: $!";
    return ( $returned, $returned ? $value : $error, read_file($log) );
}

##
# signed
#
# Args:
#   none
#
# Returns:
#   (string) a new folder with the signed file, its signature and the public
#            key, which signature_ok then uses
##
sub signed {
    my $dir = tempdir( DIR => $root );
    for my $file (qw(setup.bin setup.bin.sig release_key.pub)) {
        copy( "$data/$file", "$dir/$file" ) or die "$file: $!";
    }
    $crypto::keys    = $dir;
    $crypto::openssl = $openssl;
    return $dir;
}

##
# verdict
#
# Checks that signature_ok answers, without dying or printing anything.
#
# Args:
#   $dir (string): a folder of signed()
#   $want (boolean): the answer it has to give
#   $case (string): the test's name
#   $for (string, optional): the name to check the signature for
#
# Returns:
#   nothing
##
sub verdict {
    my ( $dir, $want, $case, $for ) = @_;
    my ( $returned, $value, $printed ) = quietly(
        sub {
            return crypto::signature_ok( "$dir/setup.bin", $for // $name );
        }
    );
    ok $returned,               "$case: no error" or diag $value;
    is !!( $returned && $value ), !!$want, $case;
    is $printed, '', "$case: nothing is printed";
    return;
}

subtest 'REQ-093: a valid signature is accepted' => sub {
    verdict( signed(), 1, 'the right file, key and name' );

    my $spaced = "$root/a folder";
    mkdir $spaced or die "$spaced: $!";
    my $dir = signed();
    for my $file (qw(setup.bin setup.bin.sig release_key.pub)) {
        copy( "$dir/$file", "$spaced/$file" ) or die "$file: $!";
    }
    $crypto::keys = $spaced;
    verdict( $spaced, 1, 'in a folder whose path has a space' );

    local $ENV{OPENSSL_CONF} =
      write_file( "$root/other.cnf", "[ not a config\n" );
    verdict( signed(), 1, "with another program's OPENSSL_CONF" );
};

subtest 'REQ-093: anything else is refused' => sub {
    my $setup = read_file("$data/setup.bin");
    my $sig   = read_file("$data/setup.bin.sig");

    my $dir   = signed();
    my $other = $setup;
    substr( $other, 10, 1 ) ^= "\x01";
    write_file( "$dir/setup.bin", $other );
    verdict( $dir, 0, 'one changed byte' );

    $dir = signed();
    write_file( "$dir/setup.bin", "$setup\0" );
    verdict( $dir, 0, 'one more byte' );

    $dir = signed();
    unlink "$dir/setup.bin" or die "setup.bin: $!";
    verdict( $dir, 0, 'the file is missing' );

    $dir = signed();
    copy( "$data/other_key.pub", "$dir/release_key.pub" ) or die "key: $!";
    verdict( $dir, 0, 'another key' );

    verdict( signed(), 0, "the next version's name",
        'Brians-Kennels-Setup-1.3.exe' );
    verdict( signed(), 0, 'an empty name', '' );

    my @lines = split /^/, $sig;
    my %bad   = (
        'empty'            => '',
        'random bytes'     => join( '', map { chr int rand 256 } 1 .. 300 ),
        'cut in half'      => substr( $sig, 0, length($sig) / 2 ),
        'without its end'  => join( '', @lines[ 0 .. $#lines - 1 ] ),
        'without any body' => $lines[0] . $lines[-1],
    );
    for my $case ( sort keys %bad ) {
        $dir = signed();
        write_file( "$dir/setup.bin.sig", $bad{$case} );
        verdict( $dir, 0, "the signature is $case" );
    }
    $dir = signed();
    unlink "$dir/setup.bin.sig" or die "setup.bin.sig: $!";
    verdict( $dir, 0, 'the signature is missing' );

    my $key  = read_file("$data/release_key.pub");
    my %keys = (
        'empty'           => '',
        'text'            => "no key\n",
        'not base64'      => "ssh-ed25519 !!!!\n",
        'cut short'       => substr( $key, 0, 40 ) . "\n",
        'of a wrong type' => "ssh-rsa AAAAB3NzaC1yc2EAAAADAQAB\n",
    );
    for my $case ( sort keys %keys ) {
        $dir = signed();
        write_file( "$dir/release_key.pub", $keys{$case} );
        verdict( $dir, 0, "the public key is $case" );
    }
    $dir = signed();
    unlink "$dir/release_key.pub" or die "release_key.pub: $!";
    verdict( $dir, 0, 'the public key is missing' );

    $dir             = signed();
    $crypto::openssl = "$dir/no openssl";
    verdict( $dir, 0, 'openssl is missing' );

    # Without an extension, Windows has no program to open it with.
    $dir             = signed();
    $crypto::openssl = write_file( "$dir/not a program", "text\n" );
    verdict( $dir, 0, "openssl isn't a program" );
};

##
# run_openssl
#
# Args:
#   @args (list): what to start openssl with
#
# Returns:
#   (boolean) whether it succeeded
##
sub run_openssl {
    my (@args) = @_;
    my ( undef, $status ) =
      quietly( sub { return system {$openssl} $openssl, @args; } );
    return $status == 0;
}

# Windows has no default config, so the keys are made with this one.
my $config = write_file( "$root/req.cnf",
    "[req]\ndistinguished_name = dn\n[dn]\n" );

##
# key_pair
#
# Args:
#   $dir (string): a folder
#   $base (string): the name of the certificate and key, without extension
#
# Returns:
#   nothing
##
sub key_pair {
    my ( $dir, $base ) = @_;
    run_openssl(
        qw(req -x509 -newkey rsa:2048 -nodes -days 2 -subj /CN=test),
        '-config', $config, '-keyout', "$dir/$base.key",
        '-out',    "$dir/$base.pem"
    ) or die 'openssl made no key';
    return;
}

my $keys = "$root/support keys";    # a space in the path
mkdir $keys or die "$keys: $!";
key_pair( $keys, 'support_key' );
key_pair( $keys, 'other' );

##
# encrypt
#
# Calls crypto::encrypt, which may not print anything.
#
# Args:
#   $bytes (string): what to encrypt
#   $file (string): where to
#
# Returns:
#   (list) whether it returned, and its error if not
##
sub encrypt {
    my ( $bytes, $file ) = @_;
    my ( $returned, $value, $printed ) =
      quietly( sub { return crypto::encrypt( $bytes, $file ); } );
    is $printed, '', 'encrypt prints nothing';
    return ( $returned, $returned ? '' : $value );
}

##
# decrypt
#
# Args:
#   $file (string): an encrypted file
#   $base (string): the name of the key pair to open it with
#
# Returns:
#   (string) the bytes in it, or undef when openssl refuses it
##
sub decrypt {
    my ( $file, $base ) = @_;
    my $plain = "$root/decrypted";
    my $ok    = run_openssl(
        qw(cms -decrypt -binary -inform DER),
        '-in',    $file,              '-recip', "$keys/$base.pem",
        '-inkey', "$keys/$base.key", '-out',   $plain
    );
    my $bytes = $ok ? read_file($plain) : undef;
    CORE::unlink($plain);    # the test's own copy
    return $bytes;
}

subtest 'REQ-098: only the private key of the certificate opens a file' =>
  sub {
    $crypto::keys    = $keys;
    $crypto::openssl = $openssl;
    my $dir = "$root/support files";
    mkdir $dir or die "$dir: $!";
    my %cases = (
        'binary data' => join( '', map { chr } 0 .. 255 ) . "\r\n\x1a\n",
        'no bytes'    => '',
        '3 MB'        => pack( 'N*', 1 .. 786_432 ),
    );
    for my $case ( sort keys %cases ) {
        my $file = "$dir/$case.cms";
        my ( $returned, $error ) = encrypt( $cases{$case}, $file );
        ok $returned, "$case is encrypted" or diag $error;
        my $plain = decrypt( $file, 'support_key' );
        ok defined $plain && $plain eq $cases{$case},
          "$case: the private key gives back the same bytes";
        is decrypt( $file, 'other' ), undef, "$case: another key doesn't";
    }

    my $file = "$dir/changed.cms";
    encrypt( $cases{'3 MB'}, $file );
    my $bytes = read_file($file);
    substr( $bytes, length($bytes) / 2, 1 ) ^= "\x01";
    write_file( $file, $bytes );
    is decrypt( $file, 'support_key' ), undef, "a changed file isn't decrypted";

    local $ENV{OPENSSL_CONF} =
      write_file( "$root/other.cnf", "[ not a config\n" );
    my ( $returned, $error ) = encrypt( 'x', "$dir/conf.cms" );
    ok $returned, "another program's OPENSSL_CONF doesn't matter"
      or diag $error;
  };

subtest 'REQ-099: the plain text is never in a file' => sub {
    $crypto::keys    = $keys;
    $crypto::openssl = $openssl;
    @leaks           = ();
    my ( $returned, $error ) =
      encrypt( "$secret\n" x 1000, "$root/secret.cms" );
    ok $returned, 'a support file is made' or diag $error;
    my @files;
    find( { no_chdir => 1, wanted => sub { push @files, $_ } }, $root );
    look(@files);
    is_deeply \@leaks, [], 'no file holds it, kept or removed';
};

subtest 'REQ-098, REQ-099: a file that cannot be encrypted is not written' =>
  sub {
    my $bad = tempdir( DIR => $root );
    write_file( "$bad/support_key.pem", "no certificate\n" );
    my $none  = tempdir( DIR => $root );
    my $text  = write_file( "$none/not a program", "text\n" );
    my %cases = (
        'the certificate is missing' => [ $none, $openssl ],
        'the certificate is garbage' => [ $bad,  $openssl ],
        'openssl is missing'         => [ $keys, "$none/no openssl" ],
        "openssl isn't a program"    => [ $keys, $text ],
        'the folder is missing'      => [ $keys, $openssl, 'no folder/' ],
    );
    @leaks = ();
    for my $case ( sort keys %cases ) {
        my ( $from, $program, $sub ) = @{ $cases{$case} };
        $crypto::keys    = $from;
        $crypto::openssl = $program;
        my $file = "$root/" . ( $sub // '' ) . 'failed.cms';
        my ( $returned, $error ) = encrypt( "$secret\n" x 100_000, $file );
        ok !$returned, "$case: it dies";
        like $error, qr/[[:alpha:]]{3}/, "$case: with a message";
        ok !-e $file, "$case: and leaves no file";
    }
    my @files;
    find( { no_chdir => 1, wanted => sub { push @files, $_ } }, $root );
    look(@files);
    is_deeply \@leaks, [], 'nor the plain text';
  };

done_testing;
