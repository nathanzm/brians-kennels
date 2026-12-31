# crypto.pm: checks the signature of a downloaded setup and encrypts support
# files, both with the openssl program.
package crypto;

use strict;
use warnings;

use Digest::SHA;                     # the hash that a signature covers
use File::Spec;                      # the null device
use File::Temp;                      # temporary folder that removes itself
use FindBin;                         # finds the program's own folder
use IO::Handle;                      # flushes output
use MIME::Base64 'decode_base64';    # reads keys and signatures
use POSIX ();                        # redirects what openssl inherits

# # # # # # # # #
#   Variables   #
# # # # # # # # #

# The openssl program, and the folder with release_key.pub and support_key.pem.
our $openssl = "$FindBin::Bin/../strawberry-perl/c/bin/openssl.exe";
our $keys    = $FindBin::Bin;

# # # # # # # # #
#   Functions   #
# # # # # # # # #

# signature_ok
#
# Description:
#	Checks a signature made with
#	"ssh-keygen -Y sign -f <key> -n <name> <file>" by the key in
#	release_key.pub.
#
# Precondition:
#	The signature is next to the signed file, with .sig at the end.
#
# Postcondition:
#	If the signature can't be checked, the reason is logged. A signature
#	that's only wrong isn't.
#
# Inputs:
#	String path of the signed file.
#	String name that it has to be signed for.
#
# Outputs:
#	Returns true only if the signature is valid. Anything that goes
#	wrong makes it false.
#
sub signature_ok {
    my ( $file, $name ) = @_;
    my $valid = eval { verify( $file, $name ) };
    print "The signature can't be checked: $@" if !defined $valid;
    return $valid;
}    # end signature_ok

# encrypt
#
# Description:
#	Writes data to a file that only the owner of the private key of
#	support_key.pem can open: CMS in DER, with AES-256-GCM and RSA-OAEP.
#	The data goes to openssl through a pipe, so it's never on disk
#	unencrypted.
#
# Precondition:
#	The certificate support_key.pem is in the keys folder.
#
# Postcondition:
#	The file is written. Dies if it can't be written; no file is left
#	then.
#
# Inputs:
#	String of the bytes to encrypt.
#	String path of the file to write.
#
# Outputs:
#	None.
#
sub encrypt {
    my ( $data, $file ) = @_;

    # openssl may end before it has read everything.
    local $SIG{PIPE} = 'IGNORE';

    my @command = (
        $openssl,
        qw(cms -encrypt -binary -aes-256-gcm -outform DER -out),
        $file,
        '-recip',
        "$keys/support_key.pem",
        qw(-keyopt rsa_padding_mode:oaep)
    );
    my $done = run_quietly(
        sub {
            open my $pipe, '|-', @command or return 0;
            binmode $pipe;
            my $sent = print {$pipe} $data;

            # openssl also reports success when the end of a small file doesn't
            # fit on the disk, so the file is read back.
            return
                 close($pipe)
              && $sent
              && system( $openssl, qw(cms -cmsout -noout -inform DER -in),
                $file ) == 0;
        }
    );
    if ( !$done ) {
        unlink $file;
        die "openssl couldn't encrypt the data into $file\n";
    }
    return;
}    # end encrypt

# verify
#
# Description:
#	Does the work of signature_ok, and may die instead of returning
#	false.
#
# Precondition:
#	The public key release_key.pub is in the keys folder, and the
#	signature is next to the signed file, with .sig at the end.
#
# Postcondition:
#	Nothing is left of the temporary files. Dies if a file can't be read
#	or written or isn't what it should be, or if there's no openssl.
#
# Inputs:
#	String path of the signed file.
#	String name that it has to be signed for.
#
# Outputs:
#	Returns true if the signature is valid, otherwise false.
#
sub verify {
    my ( $file, $name ) = @_;

    # An ssh-ed25519 public key is its type and its 32 bytes.
    my ($public) =
      read_bytes("$keys/release_key.pub") =~
      m{\Assh-ed25519[ ]+([A-Za-z0-9+/=]+)}
      or die "not an ssh-ed25519 key\n";
    my $prefix = pack 'N/a N', 'ssh-ed25519', 32;
    my ($key)  = decode_base64($public) =~ /\A\Q$prefix\E(.{32})\z/s
      or die "not an ssh-ed25519 key\n";

    # A signature file ends with the signature's type and its 64 bytes. Only
    # those bytes are used from it, so nothing else in it has to be trusted.
    my ($body) = read_bytes("$file.sig") =~ m{
        \A-----BEGIN[ ]SSH[ ]SIGNATURE-----
        ([A-Za-z0-9+/=\s]+)
        -----END[ ]SSH[ ]SIGNATURE-----\s*\z
    }x or die "not an SSH signature\n";
    $prefix = pack 'N/a N', 'ssh-ed25519', 64;
    my ($signature) = decode_base64($body) =~ /\Q$prefix\E(.{64})\z/s
      or die "not an ssh-ed25519 signature\n";

    # What ssh-keygen signs, and the public key as openssl reads it.
    my $hash = Digest::SHA->new(512)->addfile( $file, 'b' )->digest;
    my %part = (
        key       => pack( 'H*', '302a300506032b6570032100' ) . $key,
        message   => 'SSHSIG' . pack( '(N/a)4', $name, '', 'sha512', $hash ),
        signature => $signature,
    );
    my $folder = File::Temp->newdir;
    write_bytes( "$folder/$_", $part{$_} ) for keys %part;

    my @command = (
        $openssl,   qw(pkeyutl -verify -pubin -keyform DER -rawin),
        '-inkey',   "$folder/key",
        '-in',      "$folder/message",
        '-sigfile', "$folder/signature"
    );
    return run_quietly( sub { return system(@command) == 0 } );
}    # end verify

# run_quietly
#
# Description:
#	Runs code that starts openssl, with the environment and the standard
#	files that openssl should get. It inherits descriptors 0 to 2, which
#	needn't be Perl's STDIN, STDOUT and STDERR, and may be closed under
#	wperl. They point at the null device meanwhile, so nothing openssl
#	says is seen.
#
# Precondition:
#	None.
#
# Postcondition:
#	The descriptors and the environment are as they were. Dies if there's
#	no openssl.
#
# Inputs:
#	Reference to code that starts openssl and returns true if it
#	succeeded.
#
# Outputs:
#	Returns what the code returned.
#
sub run_quietly {
    my ($code) = @_;

    # Without this, Perl on Windows looks for a missing program with the shell.
    -f $openssl or die "$openssl is missing\n";

    # Other Windows programs set it to files that don't fit this openssl.
    local $ENV{OPENSSL_CONF} = File::Spec->devnull;

    # wperl has no console, so openssl would flash one. Without an argument,
    # the default comes back, which opening the slip needs. Windows only.
    my $show_window =
      defined &Win32::SetChildShowWindow
      ? \&Win32::SetChildShowWindow
      : sub { };

    STDOUT->flush;
    STDERR->flush;
    my $null  = POSIX::open( File::Spec->devnull, POSIX::O_RDWR() );
    my @saved = map { POSIX::dup($_) } 0 .. 2;
    POSIX::dup2( $null, $_ ) for 0 .. 2;
    $show_window->(0);
    my $result = $code->();
    $show_window->();
    POSIX::dup2( $saved[$_] // $null, $_ ) for 0 .. 2;
    POSIX::close($_) for grep { defined } @saved, $null;
    return $result;
}    # end run_quietly

# Helper function used wherever a whole file is read. Returns its bytes, and
# dies if it can't be opened or read.
sub read_bytes {
    my ($path) = @_;
    open my $fh, '<:raw', $path or die "$path: $!\n";
    local $/ = undef;
    my $bytes = <$fh>;

    # A failed read only shows when the file is closed.
    close $fh or die "$path: $!\n";
    return $bytes;
}

# Helper function used for the files that openssl reads. Dies if one can't be
# opened or written; a failed write only shows when the file is closed.
sub write_bytes {
    my ( $path, $bytes ) = @_;
    open my $fh, '>:raw', $path or die "$path: $!\n";
    print {$fh} $bytes;
    close $fh or die "$path: $!\n";
    return;
}

1;
