# The examples, tests and tools draw the same random numbers on every run.
#
# grandom and random of PDL are seeded with srandom, which was called srand before
# PDL 2.090; since then a plain srand seeds only Perl's rand.  Some versions of PDL also
# replace a plain srand, so Perl's own functions are written CORE::srand and CORE::rand.
use strict;
use warnings;
use Test::More;
use PDL;

my $pdl_seed = q{(PDL->can('srandom') || PDL->can('srand'))->(};

for my $file (sort glob('examples/*.pl t/*.t tools/*.pl')) {
  next if $file eq 't/79_random_seed.t';
  open my $fh, '<', $file or die "$file: $!";
  my $code = join '', grep !/^\s*#/, <$fh>;
  close $fh;
  $code =~ s/\s#.*//g;
  my $pdl    = $code =~ /(?<![\w:\$])g?random\s*\(/;
  my $perl   = $code =~ /(?<![\w\$>{])rand\s*\(/;
  my @plain  = $code =~ /(?<![\w:\$>{])(s?rand)\s*\(/g;
  next if !$pdl and !$perl and !@plain;
  is "@plain", '', "$file: srand and rand are written with CORE::";
  ok $code =~ /\Q$pdl_seed\E/,          "$file: seeds the random numbers of PDL"  if $pdl;
  ok $code =~ /\bCORE::srand\(\d+\)/,  "$file: seeds the random numbers of Perl" if $perl;
}

# the seed works in this version of PDL
my @x = map { (PDL->can('srandom') || PDL->can('srand'))->(12345); grandom(50) } 1 .. 2;
ok all($x[0] == $x[1]), 'the same seed gives the same grandom';

done_testing;
