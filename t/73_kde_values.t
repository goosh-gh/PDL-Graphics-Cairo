use strict;
use warnings;
use Test::More;
use PDL;
use Test::PDL qw(is_pdl);
use PDL::Graphics::Cairo qw(subplots);

# Values of the Gaussian KDE (Axes::_kde_sum, used by hist_kde and
# violinplot), checked against the normal density rather than the code.

my $PI = 4 * atan2(1, 1);
sub npdf { my ($x, $m, $s) = @_; exp(-0.5 * (($x - $m) / $s)**2) / ($s * sqrt(2 * $PI)) }

# one point: hist_kde draws the normal density with h = 1.06 (std falls back
# to 1, n^-0.2 = 1), centred on the point
{
    my (undef, $ax) = subplots(1, 1, width => 200, height => 100);
    $ax->hist_kde(pdl(3), kde_points => 41);
    my ($line) = grep { $_->{type} eq 'line' } @{ $ax->_queue };
    is_pdl $line->{y}, npdf($line->{x}, 3, 1.06),
        { atol => 1e-12, rtol => 0, test_name => 'hist_kde of one point is N(3, 1.06)' };
}

# two separate points: half the density of each
{
    my (undef, $ax) = subplots(1, 1, width => 200, height => 100);
    my $d = pdl(-2, 2);
    $ax->hist_kde($d, kde_points => 61);
    my ($line) = grep { $_->{type} eq 'line' } @{ $ax->_queue };
    my $h  = 1.06 * sqrt(8) * 2**(-0.2);   # sample sd (N-1) of (-2, 2) is sqrt(8)
    is_pdl $line->{y}, 0.5 * (npdf($line->{x}, -2, $h) + npdf($line->{x}, 2, $h)),
        { atol => 1e-12, rtol => 0, test_name => 'hist_kde of two points is the mean of two normals' };
}

# many identical points go through the chunked path (grid 200 -> 5000 per
# chunk) and sum to n times one point; mixed data equal the sum over subsets
{
    my $grid = sequence(200) / 20 - 5;
    my $one  = PDL::Graphics::Cairo::Axes::_kde_sum($grid, pdl(0.7), 0.3, sub { exp(-0.5 * $_[0]**2) });
    my $many = PDL::Graphics::Cairo::Axes::_kde_sum($grid, zeroes(20001) + 0.7, 0.3,
                                                    sub { exp(-0.5 * $_[0]**2) });
    is_pdl $many, 20001 * $one, { atol => 0, rtol => 1e-12,
        test_name => '20001 identical points (5 chunks) sum to 20001 x one point' };
    is_pdl $one, exp(-0.5 * (($grid - 0.7) / 0.3)**2),
        { atol => 1e-15, rtol => 0, test_name => 'u = (grid - x) / h, sign and scale' };

    my $data = sequence(12345) / 1000 - 6;
    my $all  = PDL::Graphics::Cairo::Axes::_kde_sum($grid, $data, 0.4, sub { exp(-0.5 * $_[0]**2) });
    my $parts = zeroes(200);
    $parts += PDL::Graphics::Cairo::Axes::_kde_sum($grid, $data->slice($_), 0.4, sub { exp(-0.5 * $_[0]**2) })
        for '0:4999', '5000:9999', '10000:12344';
    is_pdl $all, $parts, { atol => 0, rtol => 1e-12, test_name => 'the sum covers every data point once' };
}

done_testing;
