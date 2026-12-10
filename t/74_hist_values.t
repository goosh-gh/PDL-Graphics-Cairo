use strict;
use warnings;
use Test::More;
use PDL;
use Test::PDL qw(is_pdl);
use PDL::Graphics::Cairo qw(subplots);

# Values of hist (Axes::histogram), from data whose counts are known by hand.

sub hist_of {
    my ($x, %o) = @_;
    my (undef, $ax) = subplots(1, 1, width => 200, height => 100);
    $ax->hist($x, %o);
    return $ax->_queue->[-1];
}

# 0..10 in 5 bins of width 2: [0,2) [2,4) [4,6) [6,8) [8,10]; values on an
# edge go to the bin above it, the maximum to the last bin
{
    my $q = hist_of(pdl(0, 1, 2, 2, 3, 4, 7.9, 8, 10, 10), bins => 5);
    is_pdl $q->{edges},  pdl(0, 2, 4, 6, 8, 10), { atol => 0, rtol => 0, test_name => 'edges' };
    is_pdl $q->{counts}, pdl(2, 3, 1, 1, 3)->double, { atol => 0, rtol => 0,
        test_name => 'left-closed bins, last bin closed on the right' };
}

# integer data: the bin width is not truncated (0..25 in 7 bins is 25/7 wide)
# and the density is not zero
{
    my $x = sequence(long, 26);
    my $q = hist_of($x, bins => 7);
    ok abs($q->{edges}->at(-1) - 25) < 1e-12, 'long data: the last edge is the maximum';
    is $q->{counts}->sum->sclr, 26, 'long data: every value is counted';
    my $d = hist_of($x, bins => 7, density => 1);
    ok abs(($d->{counts} * (25 / 7))->sum->sclr - 1) < 1e-12, 'long data: the density integrates to 1';
}

# density integrates to 1 for double data too, and counts sum to n
{
    my $x = (sequence(1000) / 37) % 5 + sequence(1000) / 1000;
    my $q = hist_of($x, bins => 13);
    is $q->{counts}->sum->sclr, 1000, 'counts sum to n';
    my $d = hist_of($x, bins => 13, density => 1);
    my $bw = ($q->{edges}->at(1) - $q->{edges}->at(0));
    ok abs(($d->{counts} * $bw)->sum->sclr - 1) < 1e-12, 'the density integrates to 1';
}

# all values equal: width 1, everything in the first bin; one bin is 1-D
{
    my $q = hist_of(zeroes(20) + 3, bins => 4);
    is_pdl $q->{counts}, pdl(20, 0, 0, 0)->double, { atol => 0, rtol => 0, test_name => 'constant data' };
    is_pdl hist_of(pdl(1, 2, 3), bins => 1)->{counts}, pdl([3])->double,
        { atol => 0, rtol => 0, test_name => 'one bin gives a 1-element 1-D counts' };
}

done_testing;
