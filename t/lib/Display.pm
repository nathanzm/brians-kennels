# Display.pm: load this first in a test that opens windows. Without a display,
# it runs a virtual one until the test ends.
package Display;

use strict;
use warnings;

my $test = $$;
my $server;

if ( !$ENV{DISPLAY} ) {
    local $^F = 255;    # lets the server inherit the pipe
    pipe my $in, my $out or die "pipe: $!";
    $server = fork // die "fork: $!";
    if ( !$server ) {
        open STDERR, '>', '/dev/null' or die "stderr: $!";
        exec 'Xvfb', '-displayfd', fileno $out, '-nolisten', 'tcp'
          or exit 1;
    }
    close $out or die "pipe: $!";
    my $number = <$in> // die "Xvfb didn't start; is it installed?\n";
    chomp $number;
    $ENV{DISPLAY} = ":$number";
}

END {
    if ( $server && $$ == $test ) {
        local $? = 0;    # keeps the test's own exit code
        kill 'TERM', $server;
        waitpid $server, 0;
    }
}

1;
