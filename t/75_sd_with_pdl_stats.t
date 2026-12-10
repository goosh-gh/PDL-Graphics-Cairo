#!/usr/bin/env perl
# t/75_sd_with_pdl_stats.t -- with PDL::Stats::Basic installed, the standard
# deviation and standard error of the statistics plots come from it
# (stdv_unbiased, se) and equal the values computed without it (t/61).
use strict;
use warnings;
use Test::More;
use PDL;

plan skip_all => 'PDL::Stats::Basic not installed' unless eval { require PDL::Stats::Basic; 1 };

use PDL::Graphics::Cairo qw(figure);

my @data = (
    pdl(2, 4, 4, 4, 5, 5, 7, 9),
    sin(sequence(1000) / 7) * 3 + sequence(1000) / 100,
    pdl(long, 1, 2, 3, 10),
    float(sequence(50) / 3),
);
for my $i (0 .. $#data) {
    my $d  = $data[$i]->double;
    my $n  = $d->nelem;
    my $sd = sqrt((($d - $d->avg) ** 2)->sum->sclr / ($n - 1));
    my $tol = $data[$i]->type == float ? 1e-6 : 1e-12;
    ok(abs(PDL::Graphics::Cairo::Axes::_sd($data[$i]) - $sd) <= $tol * $sd, "data $i: sd (N-1)");
    ok(abs(PDL::Graphics::Cairo::Axes::_se($data[$i]) - $sd / sqrt($n)) <= $tol * $sd, "data $i: se");
}
ok(abs(PDL::Graphics::Cairo::Axes::_sd(pdl(2, 4, 4, 4, 5, 5, 7, 9)) - sqrt(32 / 7)) < 1e-14,
   'the known example: sqrt(32/7)');

done_testing;
