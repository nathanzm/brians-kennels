# windows.t: tests the installer and the installed program on Windows. It
# changes installed programs, so it only runs on GitHub, where
# tools/ci_installer.bat starts it with the setup's path and version in the
# environment variables SETUP and VERSION.
use strict;
use warnings;

use Digest::SHA;                 # checks downloads
use File::Copy 'copy';           # puts files in place
use File::Glob 'bsd_glob';       # lists files in paths with spaces
use File::Path 'remove_tree';    # deletes what an uninstaller leaves
use File::Spec;                  # the temp folder that the program uses
use File::Temp 'tempdir';        # a folder to work in
use FindBin;                     # finds the repo's folders
use IO::Uncompress::Unzip;       # reads a support file
use JSON::PP ();                 # writes GitHub's answer
use POSIX 'WNOHANG';             # looks whether a program ended
use Test::More;                  # test functions

plan skip_all => 'needs a Windows computer of GitHub'
  if $^O ne 'MSWin32' || ( $ENV{GITHUB_ACTIONS} // '' ) ne 'true';
require Crypt::PBKDF2;           # hashes a password, as the program does
require Win32::GuiTest;          # reads and answers the setup's windows
require Win32::OLE;              # lists processes and Explorer's windows

my ( $setup, $version ) = @ENV{qw(SETUP VERSION)};
my $repo   = "$FindBin::Bin/..";
my $system = "$ENV{SystemRoot}/System32";
my $app    = slashes( $ENV{'ProgramFiles(x86)'} ) . "/Brian's Kennels";
my $perl   = "$app/strawberry-perl/perl/bin";
my $link =
    slashes( $ENV{ProgramData} )
  . "/Microsoft/Windows/Start Menu/Programs/Brian's Kennels/"
  . "Brian's Kennels.lnk";
my $tmp       = slashes( tempdir( CLEANUP => 1 ) );
my $output    = "$tmp/output.txt";                    # what programs print
my $setup_log = "$tmp/setup.log";
my $downloads = slashes( File::Spec->tmpdir ) . '/brians-kennels-update';
my $password  = 'made-up password';
my @silent    = qw(/VERYSILENT /SUPPRESSMSGBOXES /NORESTART);

# The published releases, and how often they hash the admin password.
my $releases = 'https://github.com/nathanzm/brians-kennels/releases/download';
my %release  = (
    '1.0' => {
        url => "$releases/v1.0/Setup.Brian.s.Kennels.exe",
        sha =>
          '0e380425258ed56f4d51f40d036cf9f3cbb8c92b11dffe10c032da360219f3c3',
        rounds => 46_385,
    },
    '1.1' => {
        url => "$releases/v1.1/Brians-Kennels-Setup-1.1.exe",
        sha =>
          '0cf2d931bda76e3a44ae9b70868ee73d0a7d430af0f197318d9c185b2ebacf97',
        rounds => 210_000,
    },
);

# No other Perl can be used from here on.
$ENV{PATH} = backslashes($system);
rename 'C:/Strawberry', 'C:/Strawberry.unused';
delete $ENV{OPENSSL_CONF};

my %known;    # process IDs from before the current subtest
my %seen;     # logs of runs that were waited for

################################################################################
#                             Files and processes                              #
################################################################################

##
# slashes
#
# Args:
#   $path (string): a Windows path
#
# Returns:
#   (string) the path with slashes instead of backslashes
##
sub slashes {
    my ($path) = @_;
    return $path =~ tr{\\}{/}r;
}

##
# backslashes
#
# Args:
#   $path (string): a path with slashes
#
# Returns:
#   (string) the path as Windows' own programs need it
##
sub backslashes {
    my ($path) = @_;
    return $path =~ tr{/}{\\}r;
}

##
# read_file
#
# Args:
#   $path (string): a file
#
# Returns:
#   (string) its bytes, or '' if it can't be read
##
sub read_file {
    my ($path) = @_;
    open my $fh, '<:raw', $path or return '';
    local $/ = undef;
    return scalar(<$fh>) // '';
}

##
# write_file
#
# Args:
#   $path (string): a file
#   $bytes (string): what it holds afterwards
##
sub write_file {
    my ( $path, $bytes ) = @_;
    open my $fh, '>:raw', $path or die "$path: $!\n";
    print {$fh} $bytes;
    close $fh or die "$path: $!\n";
    return;
}

##
# wait_until
#
# Looks once a second whether something happened, and dies if it takes too
# long.
#
# Args:
#   $what (string): what should happen
#   $seconds (number): how long it may take
#   $happened (code): returns true once it did
#
# Returns:
#   (any) what the code returned
##
sub wait_until {
    my ( $what, $seconds, $happened ) = @_;
    my $end = time + $seconds;
    while (1) {
        my $result = $happened->();
        return $result                             if $result;
        die "not within $seconds seconds: $what\n" if time > $end;
        sleep 1;
    }
}

##
# spawn
#
# Starts a program without waiting for it. What it prints goes to a file.
#
# Args:
#   @command (list): the program's full path and its arguments
#
# Returns:
#   (number) its process ID
##
sub spawn {
    my (@command) = @_;
    -e $command[0] or die "$command[0] is missing\n";
    open my $out, '>&',  \*STDOUT or die "STDOUT: $!\n";
    open my $err, '>&',  \*STDERR or die "STDERR: $!\n";
    open STDOUT,  '>>',  $output  or die "$output: $!\n";
    open STDERR,  '>>&', \*STDOUT or die "STDERR: $!\n";
    my $pid = system 1, @command;
    open STDOUT, '>&', $out or die "STDOUT: $!\n";
    open STDERR, '>&', $err or die "STDERR: $!\n";
    $pid > 0 or die "$command[0] doesn't start\n";
    return $pid;
}

##
# run
#
# Runs a program to its end, and ends it if it takes too long.
#
# Args:
#   $seconds (number): how long it may take
#   @command (list): the program's full path and its arguments
#
# Returns:
#   (number) its exit code
##
sub run {
    my ( $seconds, @command ) = @_;
    my $pid = spawn(@command);
    my $code;
    eval {
        wait_until(
            "$command[0] ends",
            $seconds,
            sub {
                waitpid( $pid, WNOHANG ) == $pid or return;
                $code = $? >> 8;
                return 1;
            }
        );
    } or do {
        my $error = $@;
        run( 30, "$system/taskkill.exe", qw(/f /t /pid), $pid );
        die $error;
    };
    return $code;
}

##
# processes
#
# Returns:
#   (list) a hash with the pid, name, path and command line of each process
##
sub processes {
    my $wmi = Win32::OLE->GetObject('winmgmts:')
      or die "Windows doesn't list its processes\n";
    return map {
        {
            pid  => $_->{ProcessId},
            name => $_->{Name},
            path => slashes( $_->{ExecutablePath} // '' ),
            line => $_->{CommandLine} // '',
        }
    } Win32::OLE::in( $wmi->ExecQuery('SELECT * FROM Win32_Process') );
}

##
# programs
#
# Returns:
#   (list) the process ID of each running instance of the installed program
##
sub programs {
    return map { $_->{pid} }
      grep { lc $_->{path} eq lc "$perl/wperl.exe" } processes();
}

##
# close_program
#
# Closes the program as its X button does. Dies if it has to be stopped.
##
sub close_program {
    my $close = sub {
        run( 30, "$system/taskkill.exe", @_, '/pid', $_ ) for programs();
    };
    $close->();
    return if eval {
        wait_until( 'it closes', 30, sub { !programs() } );
    };
    $close->('/f');
    die "the program didn't close\n";
}

##
# wait_for_browser
#
# Waits until a browser was started to show something.
#
# Args:
#   $what (string): a part of its address
##
sub wait_for_browser {
    my ($what) = @_;
    wait_until(
        "a browser shows $what",
        60,
        sub {
            return grep {
                $_->{name} =~ /^(?:msedge|chrome|firefox|iexplore)/i
                  && index( $_->{line}, $what ) >= 0
            } processes();
        }
    );
    pass "a browser shows $what";
    return;
}

##
# folders
#
# Returns:
#   (list) for each of Explorer's windows, a hash with the window, its address
#          and the path of the selected file
##
sub folders {
    my $open = Win32::OLE->new('Shell.Application')->Windows;
    return map {
        my $item = eval { $_->{Document}->SelectedItems->Item(0) };
        {
            window  => $_,
            address => $_->{LocationURL},
            file    => $item ? slashes( $item->{Path} ) : '',
        }
    } grep { defined } Win32::OLE::in($open);
}

################################################################################
#                                 The program                                  #
################################################################################

##
# logs
#
# Returns:
#   (list) the paths of the program's logs
##
sub logs {
    return bsd_glob("$app/log/*.txt");
}

##
# log_text
#
# Args:
#   $log (string): the path of a log
#
# Returns:
#   (string) its text so far
##
sub log_text {
    my ($log) = @_;
    return read_file($log) =~ s/\r//gr;
}

##
# wait_for_line
#
# Args:
#   $log (string): the path of a log
#   $line (regex): what has to be in it
#   $seconds (number, optional): how long that may take
#
# Returns:
#   (string) the log's text so far
##
sub wait_for_line {
    my ( $log, $line, $seconds ) = @_;
    return wait_until(
        "the log has $line",
        $seconds // 120,
        sub {
            my $text = log_text($log);
            return $text =~ $line ? $text : '';
        }
    );
}

##
# wait_for_program
#
# Waits until a run that wasn't waited for before has opened its window.
#
# Returns:
#   (string) the path of its log
##
sub wait_for_program {
    my $open = qr/^(?:Checking for an update|InsideApp: starts)/m;
    my $log  = wait_until(
        'the program opens',
        120,
        sub {
            my ($new) = grep { !$seen{$_} && log_text($_) =~ $open } logs();
            return $new;
        }
    );
    $seen{$log} = 1;
    sleep 2;    # it logs that just before it handles clicks
    return $log;
}

##
# start_inside
#
# Starts the installed program with InsideApp.pm in it.
#
# Args:
#   $action (string): what InsideApp.pm does
#   %more (hash): more environment variables for it
##
sub start_inside {
    my ( $action, %more ) = @_;
    local @ENV{ 'INSIDE_APP', keys %more } = ( $action, values %more );
    local $ENV{PATH} = backslashes("$perl;$app/strawberry-perl/c/bin;$system");
    spawn(
        "$perl/wperl.exe", "-I$repo/t/lib",
        '-MInsideApp',     "$app/src/main.pl"
    );
    return;
}

##
# inside
#
# Does the same as start_inside, and waits until the window is open.
#
# Returns:
#   (string) the path of the run's log
##
sub inside {
    my (@args) = @_;
    start_inside(@args);
    return wait_for_program();
}

##
# data
#
# Returns:
#   (list) the bytes of the installed records and of the admin password's file
##
sub data {
    return map { read_file("$app/gdrive/$_") } qw(database.csv config);
}

##
# put_data
#
# Replaces the installed records with one made-up entry, and the password.
#
# Args:
#   $rounds (number): how often the password is hashed
#
# Returns:
#   (list) the same as data
##
sub put_data {
    my ($rounds) = @_;
    my $header = read_file("$repo/gdrive/database.csv") =~ s/\s*\z/\r\n/r;
    write_file( "$app/gdrive/database.csv",
            $header
          . 'Tester,Ann,Rex,"1 Test Way",Quincy,MA,,555-0100,,,,,,,,,,'
          . "\r\n" );
    my $hash = Crypt::PBKDF2->new(
        hash_class => 'HMACSHA2',
        hash_args  => { sha_size => 512 },
        iterations => $rounds,
        salt_len   => 13
    )->generate($password);
    write_file( "$app/gdrive/config", $hash );
    return data();
}

##
# data_works
#
# Checks that the program shows the entry of put_data and takes its password.
##
sub data_works {
    my $log  = inside( 'look', INSIDE_PASSWORD => $password );
    my $text = wait_for_line( $log, qr/^InsideApp: done/m );
    like $text, qr/^InsideApp: entry Tester\|Ann\|Rex$/m, 'the entry is shown';
    like $text, qr/^InsideApp: presses Ok in Login Successful$/m,
      'the password works';
    close_program();
    return;
}

################################################################################
#                                  The setup                                   #
################################################################################

##
# install
#
# Args:
#   $file (string): the path of a setup, which is run without its window
#
# Returns:
#   (number) its exit code
##
sub install {
    my ($file) = @_;
    return run( 240, $file, @silent, '/LOG=' . backslashes($setup_log) );
}

##
# uninstall
#
# Uninstalls the program without a window.
##
sub uninstall {
    run( 120, "$app/unins000.exe", @silent );

    # It goes on as a copy of itself, which deletes the original at the end.
    wait_until( 'the program is uninstalled',
        120, sub { !-e "$app/unins000.exe" } );
    return;
}

##
# clean
#
# Removes the program and its data, whatever state an earlier subtest left.
##
sub clean {
    close_program();
    uninstall() if -e "$app/unins000.exe";
    remove_tree($app);
    !-e $app or die "$app can't be deleted\n";
    return;
}

##
# old_setup
#
# Args:
#   $old (string): the version of a published release
#
# Returns:
#   (string) the path of its setup, which is downloaded if it's missing
##
sub old_setup {
    my ($old) = @_;
    my $file  = "$tmp/$old.exe";
    my $sha   = sub {
        return -e $file
          ? Digest::SHA->new(256)->addfile( $file, 'b' )->hexdigest
          : '';
    };
    return $file if $sha->() eq $release{$old}{sha};
    run( 240, "$system/curl.exe", '-fsSLo', $file, $release{$old}{url} ) == 0
      or die "$old can't be downloaded\n";
    $sha->() eq $release{$old}{sha} or die "wrong SHA-256: $old\n";
    return $file;
}

##
# windows
#
# Returns:
#   (list) for each visible window, a reference to its handle and title
##
sub windows {
    return map { [ $_, Win32::GuiTest::GetWindowText($_) ] }
      grep     { Win32::GuiTest::IsWindowVisible($_) }
      Win32::GuiTest::GetChildWindows(0);
}

##
# answer_setup
#
# Presses buttons in the windows of a setup or an uninstaller until it's done.
#
# Args:
#   $done (code): returns true once it's done
#   @buttons (list): the buttons' texts; the first one that can be pressed is
#
# Returns:
#   (string) all texts that were shown
##
sub answer_setup {
    my ( $done, @buttons ) = @_;
    my %texts;
    wait_until(
        'the setup is done',
        240,
        sub {
            return 1 if $done->();
            for my $window ( grep { $_->[1] =~ /\b(?:Setup|Uninstall)\b/ }
                windows() )
            {
                my %text =
                  map  { $_ => Win32::GuiTest::WMGetText($_) =~ s/&//r }
                  grep { Win32::GuiTest::IsWindowVisible($_) }
                  Win32::GuiTest::GetChildWindows( $window->[0] );
                $texts{$_} = 1 for values %text;
                my ($button) = map {
                    my $name = $_;
                    grep {
                        $text{$_} eq $name
                          && Win32::GuiTest::IsWindowEnabled($_)
                    } keys %text;
                } @buttons;

                # 0xF5 is BM_CLICK.
                Win32::GuiTest::PostMessage( $button, 0xF5, 0, 0 ) if $button;
            }
            return 0;
        }
    );
    return join "\n", sort keys %texts;
}

################################################################################
#                                   Subtests                                   #
################################################################################

##
# checked
#
# Args:
#   $code (code): the checks of a subtest
#
# Returns:
#   (code) the same, which also closes the program, checks its logs, ends the
#          browsers that were opened, and shows what happened after a failure
##
sub checked {
    my ($code) = @_;
    return sub {
        my %old = map { $_ => 1 } logs();
        %known = map { $_->{pid} => 1 } processes();
        unlink $output, $setup_log;
        eval { $code->(); close_program(); 1 } or fail("it stopped: $@");

        my @open = map { $_->[1] } windows();
        push @open, map { "$_->{address} with $_->{file}" } folders();
        push @open, map { "$_->{name}: $_->{line}" }
          grep { !$known{ $_->{pid} } } processes();
        eval { close_program() };
        my @new = grep { !$old{$_} } logs();
        is_deeply [ grep { /error/i } map { split /\n/, log_text($_) } @new ],
          [], 'no log has an error';

        for my $process ( grep { !$known{ $_->{pid} } } processes() ) {
            next
              if $process->{name} !~
              /edge|chrome|firefox|iexplore|openwith|rundll32|setup|unins|_iu/i;
            eval {
                run( 30, "$system/taskkill.exe", qw(/f /t /pid),
                    $process->{pid} );
            };
        }

        # Nobody can look at this computer afterwards.
        return if Test::More->builder->is_passing;
        diag join "\n", 'Windows, folders and processes:',
          grep { length } @open;
        for my $file ( grep { -e } $output, $setup_log, @new ) {
            my @lines = split /\n/, log_text($file);
            splice @lines, 0, -60 if @lines > 60;
            diag join "\n", "---- $file", @lines;
        }
        return;
    };
}

subtest 'REQ-055, REQ-065, REQ-068, REQ-078: a new installation works' =>
  checked(
    sub {
        ok !-e 'C:/Strawberry', "the computer's own Perl can't be used";
        clean();
        is install($setup), 0, 'the setup succeeds';
        my $log = wait_for_program();
        pass 'the program opens by itself';
        is scalar( split /\n/, ( data() )[0] ), 1, 'without any entry';
        run( 30, "$system/icacls.exe", backslashes($app) );
        like read_file($output), qr/BUILTIN\\Users:\S*\(F\)/,
          'every Windows user may write to its folder, which it needs';
        my $text = wait_for_line( $log, qr/curl ended with code/ );
        unlike $text, qr/can't be started/, 'it asks GitHub for an update';
        is_deeply [
            grep   { !/^\Q$app\E/i }
              map  { $_->{path} }
              grep { !$known{ $_->{pid} } && $_->{name} =~ /^w?perl/i }
              processes()
          ],
          [], 'no other Perl runs';
        close_program();

        Win32::OLE->new('Shell.Application')
          ->ShellExecute( backslashes($link) );
        wait_for_program();
        is scalar( programs() ), 1, 'it also opens from the Start menu';
    }
  );


# DEBUG
sub shot {
    my ($name) = @_;
    my $ps = 'Add-Type -AssemblyName System.Windows.Forms,System.Drawing;'
      . '$b=[Windows.Forms.Screen]::PrimaryScreen.Bounds;'
      . '$i=New-Object Drawing.Bitmap $b.Width,$b.Height;'
      . '$g=[Drawing.Graphics]::FromImage($i);$g.CopyFromScreen(0,0,0,0,$i.Size);'
      . '$m=New-Object IO.MemoryStream;$i.Save($m,[Drawing.Imaging.ImageFormat]::Jpeg);'
      . "[IO.File]::WriteAllText('" . backslashes("$tmp/shot.txt") . "',[Convert]::ToBase64String(\$m.ToArray()))";
    write_file( "$tmp/shot.ps1", $ps );
    eval { run( 60, "$system/WindowsPowerShell/v1.0/powershell.exe", qw(-NoProfile -ExecutionPolicy Bypass -File), backslashes("$tmp/shot.ps1") ) };
    my $b = read_file("$tmp/shot.txt");
    print "SHOT $name ", length $b, "\n";
    print "SHOT-$name $_\n" for $b =~ /(.{1,4000})/g;
    unlink "$tmp/shot.txt";
}
sub look_at {
    my ( $name, $code ) = @_;
    my %before = map { $_->{pid} => 1 } processes();
    my %win = map { $_->[0] => 1 } windows();
    print "=== $name\n";
    eval { $code->(); 1 } or print "died: $@\n";
    sleep 12;
    print "new window: $_->[1]\n" for grep { !$win{ $_->[0] } } windows();
    print "new process: $_->{name} $_->{line}\n" for grep { !$before{ $_->{pid} } } processes();
    for my $f ( folders() ) {
        print "folder $f->{address} selected '$f->{file}'\n";
        my $sel = $f->{window}{Document}->SelectedItems;
        print "  selected ", ( $sel ? $sel->{Count} : 'undef' ), ' error ', Win32::OLE->LastError() // '', "\n";
        my $focus = $f->{window}{Document}{FocusedItem};
        print "  focus ", ( $focus ? $focus->{Path} : 'none' ), "\n";
        print "  items ", eval { $f->{window}{Document}->Folder->Items->{Count} } // 'undef', "\n";
        shot($name);
        $f->{window}->Quit;
        return;
    }
    shot($name);
    for my $p ( grep { !$before{ $_->{pid} } && $_->{name} =~ /edge|openwith|rundll32|perl/i } processes() ) {
        eval { run( 30, "$system/taskkill.exe", qw(/f /t /pid), $p->{pid} ) };
    }
}
{
    my $file = backslashes("$app/src/main.pl");
    my $exp  = "$ENV{SystemRoot}/explorer.exe";
    my @url  = ( "$system/rundll32.exe", 'url.dll,FileProtocolHandler' );
    my $web  = 'https://github.com/nathanzm/brians-kennels/releases/tag/v1.1';
    print "\nDEBUG\n";
    look_at( 'nothing', sub { } );
    look_at( 'select-list',   sub { spawn( $exp, '/select,', $file ) } );
    look_at( 'select-string', sub { system 1, qq{"$exp" /select,"$file"} } );
    look_at( 'web-rundll',    sub { spawn( @url, $web ) } );
    look_at( 'web-explorer',  sub { spawn( $exp, $web ) } );
    look_at( 'mail-none',     sub { spawn( @url, 'mailto:a@example.com?subject=x' ) } );
    add_mail_program("$tmp/mail.txt");
    look_at( 'mail-rundll', sub { spawn( @url, 'mailto:a@example.com?subject=x%20y' ) } );
    print "mail got: ", read_file("$tmp/mail.txt"), "\n";
    for my $key ( 'HKCR\https\shell\open\command', 'HKCR\mailto\shell\open\command',
        'HKCU\Software\Microsoft\Windows\Shell\Associations\UrlAssociations',
        'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\.htm',
        'HKLM\Software\RegisteredApplications' ) {
        unlink $output;
        run( 30, "$system/reg.exe", 'query', $key, '/s' );
        print "$key:\n", read_file($output), "\n";
    }
    unlink $output, "$tmp/mail.txt";
    print "END DEBUG\n";
}
# END DEBUG

subtest 'REQ-044: a second start shows the running program' => checked(
    sub {
        my $log = inside('nothing');
        start_inside('nothing');
        wait_for_line( $log, qr/^Showing the window[.]$/m );
        wait_until( 'the second one ends', 30, sub { programs() == 1 } );
        pass 'and ends';
    }
);

subtest 'REQ-093, REQ-098: the installed openssl signs and encrypts' =>
  checked(
    sub {
        local $ENV{TEST_OPENSSL} = "$app/strawberry-perl/c/bin/openssl.exe";
        local $ENV{PATH} =
          backslashes("$perl;$app/strawberry-perl/c/bin;$system");
        is run( 240, "$perl/perl.exe", "-I$app/src", "$repo/t/crypto.t" ), 0,
          'crypto.t passes with the installed Perl and modules';
    }
  );

subtest 'REQ-029, REQ-067: a slip opens in the browser' => checked(
    sub {
        my $slip = "$app/temp.htm";
        my $log  = inside('print');
        wait_for_line( $log, qr/^InsideApp: done/m );
        my $html = read_file($slip);
        like $html, qr/O'Brien &#38; &#60;Sons&#62;, Ren&#233;e/,
          'with the names as they were entered';
        like $html, qr/REX "THE DOG"/, 'and the pet';
        wait_for_browser( backslashes($slip) );
        close_program();
        ok !-e $slip, 'and is deleted when the program closes';
    }
);

subtest 'REQ-088, REQ-089: About links to the release notes' => checked(
    sub {
        my $log  = inside('about');
        my $text = wait_for_line( $log, qr/^InsideApp: done/m );
        like $text, qr/^InsideApp: About says Brian's Kennels \Q$version\E$/m,
          'it shows the version';
        wait_for_browser("/nathanzm/brians-kennels/releases/tag/v$version");
    }
);

##
# add_mail_program
#
# Makes Windows open emails with a script that only saves the address it gets.
#
# Args:
#   $file (string): where it saves that
##
sub add_mail_program {
    my ($file) = @_;
    write_file( "$tmp/mail.pl",
            'open my $file, ">", shift or die; print {$file} shift;'
          . ' close $file or die;' );
    my $command = join ' ',
      map { '\\"' . backslashes($_) =~ s/\\/\\\\/gr . '\\"' } $^X,
      "$tmp/mail.pl", $file, '%1';
    my $key = 'HKEY_CURRENT_USER\Software\Classes\mailto';
    write_file( "$tmp/mail.reg",
            "REGEDIT4\r\n\r\n[$key]\r\n\"URL Protocol\"=\"\"\r\n"
          . "\r\n[$key\\shell\\open\\command]\r\n\@=\"$command\"\r\n" );
    run( 30, "$system/reg.exe", 'import', backslashes("$tmp/mail.reg") ) == 0
      or die "no mail program can be added\n";
    return;
}

subtest 'REQ-092, REQ-098, REQ-100, REQ-104: a support file is made' =>
  checked(
    sub {
        my $openssl = "$app/strawberry-perl/c/bin/openssl.exe";
        write_file( "$tmp/req.cnf", "[req]\ndistinguished_name=dn\n[dn]\n" );
        is run(
            60,
            $openssl,
            qw(req -x509 -newkey rsa:2048 -nodes -days 2 -subj /CN=test),
            '-config' => "$tmp/req.cnf",
            '-keyout' => "$tmp/support.key",
            '-out'    => "$app/src/support_key.pem"
          ),
          0, 'a test key replaces the real one';

        my $mailbox = "$tmp/mail.txt";
        add_mail_program($mailbox);
        my $log = inside('support');
        wait_for_line( $log, qr/^InsideApp: presses Email Support/m );
        my $folder = wait_until(
            'Explorer shows the file',
            60,
            sub {
                my ($file)  = bsd_glob("$app/support/*.cms") or return;
                my ($shown) = grep { lc $_->{file} eq lc $file } folders();
                return $shown;
            }
        );
        pass 'Explorer shows it selected in its folder';
        $folder->{window}->Quit;
        my $mail =
          wait_until( 'an email opens', 60, sub { read_file($mailbox) } );
        $mail =~ s/%([0-9A-F]{2})/chr hex $1/gie;
        like $mail, qr{^mailto:support\@nathanzmorse[.]com[?]subject=Brian's[ ]
          Kennels[ ]\Q$version\E:[ ]help&body=Please[ ]drag}x,
          'and an email with the address, a subject and a text';

        my ($file) = bsd_glob("$app/support/*.cms");
        is run(
            60, $openssl,
            qw(cms -decrypt -binary -inform DER),
            '-in'    => $file,
            '-inkey' => "$tmp/support.key",
            '-out'   => "$tmp/support.zip"
          ),
          0, 'the private key opens it';
        my %content;
        my $zip = IO::Uncompress::Unzip->new("$tmp/support.zip")
          or die "it isn't a zip\n";
        do {
            local $/ = undef;
            $content{ $zip->getHeaderInfo->{Name} } = <$zip>;
        } while ( $zip->nextStream > 0 );
        is $content{'database.csv'}, ( data() )[0], 'it has the records';
        my ($name) = $log =~ m{([^/]+)\z};
        like $content{"log/$name"}, qr/Logging started/, 'and the logs';
        is_deeply [ grep { !m{^(?:database[.]csv|log/.+)$} } keys %content ],
          [], 'and nothing else';

        close_program();
        my $old = time - 2 * 24 * 60 * 60;
        utime $old, $old, $file or die "$file: $!\n";
        inside('nothing');
        ok !-e $file, 'the next start deletes it when it is old';
    }
  );

subtest 'the program downloads a release from GitHub' => checked(
    sub {
        my $file = "$tmp/1.1.exe";
        my $log  = inside( 'fetch', INSIDE_FILE => $file );
        my $text = wait_for_line( $log, qr/^InsideApp: curl's code/m );
        like $text, qr/^InsideApp: curl's code: 0$/m, 'curl succeeds';
        is(
            Digest::SHA->new(256)->addfile( $file, 'b' )->hexdigest,
            $release{'1.1'}{sha},
            'with the right file'
        );
    }
);

subtest 'REQ-072: an older setup changes nothing' => checked(
    sub {
        my $key = 'HKLM\Software\Microsoft\Windows\CurrentVersion\Uninstall\\'
          . '{601009C6-A7C7-4537-A35A-56C1BF44600D}_is1';
        my @before = map { read_file("$app/src/$_") } qw(updates.pm main.pl);
        for my $case ( [ '99.0', $setup ], [ $version, old_setup('1.1') ] ) {
            my ( $installed, $older ) = @{$case};
            run( 30, "$system/reg.exe", 'add', $key,
                qw(/v DisplayVersion /f /reg:32 /d), $installed ) == 0
              or die "the installed version can't be changed\n";
            isnt install($older), 0, "over $installed: it is refused";
        }
        is_deeply [ map { read_file("$app/src/$_") } qw(updates.pm main.pl) ],
          \@before, 'the program is the same';
    }
);

##
# make_release
#
# Makes the folder that InsideApp.pm downloads from: the real setup, signed by
# a key made here, and GitHub's answer.
##
sub make_release {
    my $folder = "$tmp/release";
    my $name   = "Brians-Kennels-Setup-$version.exe";
    my $keygen = "$system/OpenSSH/ssh-keygen.exe";
    mkdir $folder;
    copy( $setup, "$folder/$name" ) or die "$name: $!\n";
    for my $key (qw(right wrong)) {
        run( 60, $keygen, qw(-q -t ed25519 -N), '', '-f', "$tmp/$key" ) == 0
          or die "ssh-keygen made no key\n";
    }
    run( 60, $keygen, qw(-Y sign -f), "$tmp/right", '-n', $name,
        "$folder/$name" ) == 0
      or die "ssh-keygen made no signature\n";
    my @assets = map { { name => $_, size => -s "$folder/$_" } } $name,
      "$name.sig";
    write_file(
        "$folder/latest",
        JSON::PP->new->utf8->encode(
            { tag_name => "v$version", assets => \@assets }
        )
    );
    return;
}

##
# offer
#
# Makes the installed program think that it's 1.1, and lets it find the
# release of make_release.
#
# Args:
#   $action (string): what InsideApp.pm does
#   $key (string): the key that the program trusts: right or wrong
#
# Returns:
#   (string) the path of the run's log
##
sub offer {
    my ( $action, $key ) = @_;
    make_release() if !-e "$tmp/release/latest";
    my $code = read_file("$app/src/updates.pm");
    $code =~ s/^(use constant VERSION => ')[^']+/${1}1.1/m
      or die "updates.pm has no version\n";
    write_file( "$app/src/updates.pm", $code );
    copy( "$tmp/$key.pub", "$app/src/release_key.pub" ) or die "$key: $!\n";
    return inside( $action, INSIDE_RELEASE => "$tmp/release" );
}

subtest 'REQ-093, REQ-095, REQ-106: a setup signed by another never starts' =>
  checked(
    sub {
        my $log = offer( 'nothing', 'wrong' );
        wait_for_line( $log, qr/^InsideApp: presses Ok in Update Not Safe$/m );
        sleep 3;
        my $text = log_text($log);
        like $text,   qr/^InsideApp: gets \S+[.]exe$/m, 'it was downloaded';
        unlike $text, qr/Starting it[.]/,               "it isn't started";
        is scalar( programs() ), 1, 'the program stays open';
        is_deeply [ bsd_glob("$downloads/*") ], [], 'the download is deleted';
    }
  );

subtest 'REQ-069, REQ-086, REQ-087: the program installs an update' => checked(
    sub {
        my @before = put_data( $release{'1.1'}{rounds} );
        my $old    = offer( 'minimized', 'right' );
        my $text   = wait_for_line( $old, qr/^Removing instance file/m, 240 );
        like $text,
qr/^The latest version is .*^InsideApp: restores .*^Offering version/ms,
          'a minimized window gets the offer once it is restored';
        like $text,   qr/ is valid[.] Starting it[.]$/m, 'the setup is started';
        unlike $text, qr/The setup ended with code/, 'and closes the program';

        my $new = wait_for_program();
        wait_until(
            'the setup ends',
            120,
            sub {
                !grep { $_->{name} =~ /^Brians-Kennels-Setup/i } processes();
            }
        );
        is scalar( programs() ), 1, 'the program opens again, once';
        is read_file("$app/src/$_"), read_file("$repo/src/$_"), "$_ is new"
          for qw(updates.pm release_key.pub);
        is_deeply [ data() ], \@before, 'the records and password are kept';
        wait_for_line( $new, qr/curl ended with code/ );
        close_program();
        ok !-e $downloads, 'nothing is left in the temp folder';
    }
);

subtest 'REQ-070: the records and the password survive uninstalling' =>
  checked(
    sub {
        my @before = put_data(210_000);
        mkdir "$app/support";
        write_file( "$app/support/test.cms", 'x' );
        uninstall();
        is_deeply [ grep { !m{/(?:backup|gdrive|log)\z} } bsd_glob("$app/*") ],
          [], 'the program and the support files are gone';
        ok !-e $link, 'and so is the shortcut';
        is_deeply [ data() ], \@before, 'the records and password are kept';

        is install($setup), 0, 'it can be installed again';
        wait_for_program();
        close_program();
        data_works();
    }
  );

subtest 'REQ-070: all data is deleted after two questions' => checked(
    sub {
        spawn("$app/unins000.exe");
        my $texts = answer_setup(
            sub {
                return !-e $app
                  && !grep { $_->[1] =~ /\bUninstall\b/ } windows();
            },
            'Yes',
            'OK'
        );
        like $texts, qr/delete all customer records/, 'the first question';
        like $texts, qr/this cannot be undone/,       'the second question';
        ok !-e $app, "the program's folder is gone";
    }
);

for my $old ( sort keys %release ) {
    subtest "REQ-069, REQ-070, REQ-071, REQ-077: the upgrade from $old" =>
      checked(
        sub {
            clean();
            is install( old_setup($old) ), 0, "$old is installed";
            my @before = put_data( $release{$old}{rounds} );
            my @marks  = map { "$app/$_/old.txt" }
              grep { -d "$app/$_" } qw(media src strawberry-perl);
            write_file( $_, 'x' ) for @marks;

            my $pid = spawn( $setup, '/LOG=' . backslashes($setup_log) );
            my $texts =
              answer_setup( sub { return waitpid( $pid, WNOHANG ) != 0 },
                'Upgrade', 'Finish', 'Next', 'I accept the agreement' );
            like $texts, qr/^Ready to Upgrade$/m, 'the setup says what it does';
            like $texts,
              qr/^Click Upgrade to go from version \Q$old to $version\E[.]/m,
              'and names both versions';
            like $texts, qr/^Setup has upgraded .* \Q$old to $version\E[.]$/m,
              'also at the end';
            wait_for_program();
            close_program();

            is_deeply [ data() ], \@before, 'the data is unchanged';
            my $files = join '|', "Brian's Kennels[.]bat",
              qw(gdrive log media running[.]lock src strawberry-perl),
              'unins000[.]\w+';
            is_deeply [ grep { !m{/(?:$files)\z} } bsd_glob("$app/*") ], [],
              "nothing else of $old is left";
            is_deeply [ grep { -e } @marks ], [], 'also not in its folders';
            data_works();
            uninstall();
            is_deeply [ data() ], \@before, 'uninstalling keeps the data';
        }
      );
}
clean();

done_testing;
