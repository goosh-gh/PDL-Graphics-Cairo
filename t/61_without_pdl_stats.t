#!/usr/bin/env perl
# t/61_without_pdl_stats.t -- the statistics plots work without PDL::Stats.
# PDL::Stats::Basic is made unloadable by an @INC hook before P:G:C is loaded.
# Standard deviations are sample standard deviations (divided by N-1): for
# 2,4,4,4,5,5,7,9 the sum of squared deviations is 32, so sd = sqrt(32/7).
use strict;
use warnings;
use Test::More;

BEGIN {
    unshift @INC, sub {
        my (undef, $file) = @_;
        die "PDL::Stats hidden by t/61\n" if $file =~ m{^PDL/Stats};
        return;
    };
}
use PDL;
use PDL::Graphics::Cairo qw(figure);

ok(!eval { require PDL::Stats::Basic; 1 }, 'PDL::Stats::Basic cannot be loaded in this test');

my $x = pdl(2, 4, 4, 4, 5, 5, 7, 9);
ok(abs(PDL::Graphics::Cairo::Axes::_sd($x) - sqrt(32 / 7)) < 1e-14, 'sd of 2,4,4,4,5,5,7,9 is sqrt(32/7)');
ok(abs(PDL::Graphics::Cairo::Axes::_se($x) - sqrt(32 / 7) / sqrt(8)) < 1e-14, 'se is sd / sqrt(N)');
is(PDL::Graphics::Cairo::Axes::_sd(pdl(long, 3, 3, 3)), 0, 'constant data: 0 (integer input)');
is(PDL::Graphics::Cairo::Axes::_sd(pdl(5)), 0, 'one value: 0');
ok(abs(PDL::Graphics::Cairo::Axes::_sd(pdl(long, 1, 2)) - sqrt(0.5)) < 1e-14, 'integer input is not truncated');

my $data   = sin(sequence(200) / 7) * 3 + sequence(200) / 100;
my @groups = map { $data + $_ } 0 .. 2;
my %call = (
    qqplot         => sub { $_[0]->qqplot($data) },
    hist_kde       => sub { $_[0]->hist_kde($data) },
    boxplot        => sub { $_[0]->boxplot(\@groups) },
    violinplot     => sub { $_[0]->violinplot(\@groups) },
    violin         => sub { $_[0]->violin($data) },
    errorbar_stats => sub { my $ax = shift; $ax->errorbar_stats(\@groups, type => $_) for qw(sem sd ci95 iqr) },
);
for my $m (sort keys %call) {
    my $f  = figure(width => 300, height => 200);
    my $ax = $f->axes;
    ok(eval { $call{$m}->($ax); $f->to_png; 1 }, "$m draws without PDL::Stats") or diag $@;
}

# errorbar_stats: the bars are sd (N-1), se = sd / sqrt(N), 1.96 se
{
    my $f  = figure(width => 300, height => 200);
    my $ax = $f->axes;
    my @g  = ($x, $x * 2);
    my %got;
    for my $type (qw(sd sem ci95)) {
        $ax->errorbar_stats(\@g, type => $type);
        $got{$type} = pdl($ax->_queue->[-1]{yerr})->flat;
    }
    my $sd = pdl(sqrt(32 / 7), 2 * sqrt(32 / 7));
    ok(($got{sd}   - $sd)->abs->max->sclr < 1e-12, 'errorbar_stats sd');
    ok(($got{sem}  - $sd / sqrt(8))->abs->max->sclr < 1e-12, 'errorbar_stats sem');
    ok(($got{ci95} - 1.96 * $sd / sqrt(8))->abs->max->sclr < 1e-12, 'errorbar_stats ci95');
}

# violin is violinplot
is(\&PDL::Graphics::Cairo::Axes::violin, \&PDL::Graphics::Cairo::Axes::violinplot, 'violin is violinplot');

done_testing;
