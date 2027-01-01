# plan.t: checks that the test plan ties every requirement to automated tests,
# and names only tests that exist.
use strict;
use warnings;

use File::Basename 'basename';    # test file names without the folder
use FindBin;                      # finds the repo's folders
use Test::More;                   # test functions

my $repo = "$FindBin::Bin/..";

# where the tests run; all others run on Linux
my %system = ( 'windows.t' => 'Windows', 'crypto.t' => 'Linux, Windows' );

##
# content
#
# Args:
#   $path (string): a file
#
# Returns:
#   (string) its text
##
sub content {
    my ($path) = @_;
    open my $fh, '<', $path or die "$path: $!";
    my $text = do { local $/ = undef; <$fh> };
    close $fh or die "$path: $!";
    return $text;
}

##
# cited_tests
#
# Returns:
#   (list) a hash per test and requirement that it cites: the file, the title
#          as a pattern, in which a variable matches anything, and the ID
##
sub cited_tests {
    my @cited;
    for my $path ( glob "'$repo/t/*.t'" ) {
        my $text = content($path);
        while ( $text =~ /^\s*subtest\s+(['"])(REQ-.*?)(?<!\\)\1/gms ) {
            my ( $ids, $title ) = split /:\s+/, $2, 2;
            $title =~ s/\\(.)/$1/g;
            my $pattern = join '.+', map { quotemeta } split /\$\w+/, $title,
              -1;
            push @cited,
              map { { file => basename($path), title => $pattern, id => $_ } }
              $ids =~ /(REQ-\d+)/g;
        }
    }
    return @cited;
}

my @requirements =
  content("$repo/docs/requirements.md") =~ m{</a>(REQ-\d+) \| (?!Removed)}g;

# The plan's rows. Those of a test file name the file and the title.
my $plan = content("$repo/docs/test-plan.md");
my @rows;
for ( split /\n/, $plan ) {
    my ( $id, undef, $test, $kind, $runs_on ) =
/^\| \[(REQ-(\d+))\]\(requirements[.]md#req-\2\) \| (.*) \| (\w+) \| ([\w, ]+) \|$/
      or next;
    my ( $file, $title ) = $test =~ /^`(\w+[.]t)`: (.*)$/;
    push @rows,
      {
        id      => $id,
        test    => $test,
        file    => $file // '',
        title   => $title,
        kind    => $kind,
        runs_on => $runs_on,
      };
}
my @cited = cited_tests();

subtest 'every requirement has an automated test' => sub {
    cmp_ok scalar @requirements, '>', 100, 'the requirements are found';

    # The only check that isn't in t/ is the search for secrets.
    my %automated =
      map { $_->{id} => 1 }
      grep { $_->{file} || $_->{test} =~ m{^`standards / secrets`} } @rows;
    is_deeply [ grep { !$automated{$_} } @requirements ], [],
      'none is only checked by hand, or not at all';
    my %known = map { $_ => 1 } @requirements;
    is_deeply [ grep { !$known{$_} } map { $_->{id} } @rows, @cited ], [],
      'and no test is for a requirement that is gone';
};

subtest 'the plan and the tests agree' => sub {
    is scalar @rows, ( () = $plan =~ /^\| .*REQ-/mg ), 'every row can be read';
    my %step = map { $_ => 1 } $plan =~ /^- \[ \] \*\*(Manual \d+),/mg;
    is_deeply [
        grep { !$step{$_} }
        map { $_->{test} } grep { $_->{kind} eq 'Manual' } @rows
      ],
      [], 'every manual check in the table is described';
    my @missing = grep {
        my $row = $_;
        !grep {
                 $_->{file} eq $row->{file}
              && $_->{id} eq $row->{id}
              && $row->{title} =~ /^$_->{title}$/
        } @cited;
    } grep { $_->{file} } @rows;
    is_deeply [ map { "$_->{id} $_->{test}" } @missing ], [],
      'every test in the plan exists and cites the requirement';
    my @unplanned = grep {
        my $test = $_;
        !grep {
                 $_->{file} eq $test->{file}
              && $_->{id} eq $test->{id}
              && $_->{title} =~ /^$test->{title}$/
        } @rows;
    } @cited;
    is_deeply [ map { "$_->{id} $_->{file}: $_->{title}" } @unplanned ], [],
      'every test that cites a requirement is in the plan';
    my @wrong = grep { $_->{runs_on} ne ( $system{ $_->{file} } // 'Linux' ) }
      grep { $_->{file} } @rows;
    is_deeply [ map { "$_->{id} $_->{test}" } @wrong ], [],
      'the plan says on which system each test runs';
};

done_testing;
