use strict;
use warnings;
use Test::More;
use PDL;
use PDL::Graphics::Cairo::Driver::Cairo;

# README は scatter のマーカーを `o s ^ v < > d + x p h * P X` の 14 種類と
# 書いているが、Driver::Cairo::marker は o s ^ d + x の 6 種類しか描かず、
# 残りの 8 種類は何も描かなかった(PGPLOT の記号 2・3 と gnuplot の pt 3 は
# '*' に置き換わるので、これも何も出なかった)。'+' と 'x' は scatter の
# 線幅 0.5 で描かれて薄かった(2026-12-21)。
# 期待値は形の幾何から決める: 1 個だけ描いて、塗られた画素の数と、その
# 重心が中心からどちらにずれるか(三角形は底辺の側、など)を見る。

my ($W, $H, $CX, $CY, $R) = (60, 60, 30, 30, 10);

# draw one black marker on white; return (count, mean dx, mean dy) of the
# pixels darker than 50% (dx, dy from the centre, y down)
sub ink {
    my ($style, %o) = @_;
    my $d = PDL::Graphics::Cairo::Driver::Cairo->new(width => $W, height => $H, file => ':memory:');
    $d->set_color(0, 0, 0);
    $d->set_linewidth($o{lw} // 0.5);
    $d->marker($CX, $CY, $R, $style, 1);
    my $s = $d->{surface};
    $s->flush;
    my $p = zeroes(byte, 4, $W, $H);
    ${ $p->get_dataref } = substr($s->get_data, 0, $W * $H * 4);
    $p->upd_data;
    my $dark = $p->slice('0:2')->maximum < 128;          # (W, H)
    my $n = $dark->sum;
    return (0, 0, 0) unless $n;
    my $x = xvals($W, $H) + 0.5 - $CX;
    my $y = yvals($W, $H) + 0.5 - $CY;
    return ($n, ($dark * $x)->sum / $n, ($dark * $y)->sum / $n);
}

my $pi   = 3.14159265358979;
my $disc = $pi * $R**2;                       # 314

# every documented style draws something, about as much as its shape's area
my %area = (
    o => $disc,              s => 4 * $R**2,         d => 2 * $R**2,
    '^' => 2 * $R**2,        v => 2 * $R**2,         '<' => 2 * $R**2,  '>' => 2 * $R**2,
    p => 2.5 * $R**2 * sin(2*$pi/5),               # regular pentagon, circumradius R
    h => 3 * $R**2 * sin(2*$pi/6),                 # regular hexagon
    '*' => 5 * $R * 0.4 * $R * sin($pi/5),         # 10 triangles R, 0.4R, 36 degrees
    P => (2*$R) * (2*$R/3) * 2 - (2*$R/3)**2,      # two bars minus the overlap
    X => (2*$R) * (2*$R/3) * 2 - (2*$R/3)**2,
);
for my $st (sort keys %area) {
    my ($n) = ink($st);
    my $a = $area{$st};
    ok $n > 0.8 * $a && $n < 1.25 * $a,
        sprintf("'%s' covers %d pixels (shape area %.0f)", $st, $n, $a);
}

# triangles point the way their name says: the ink's centroid lies towards
# the base, 1/3 of the way from the centre (R/3 = 3.3 px)
{
    my (undef, $ux, $uy) = ink('^');
    my (undef, $dx, $dy) = ink('v');
    my (undef, $lx, $ly) = ink('<');
    my (undef, $rx, $ry) = ink('>');
    cmp_ok $uy, '>',  2, "'^' points up (ink below the centre, dy=$uy)";
    cmp_ok $dy, '<', -2, "'v' points down (ink above the centre, dy=$dy)";
    cmp_ok $lx, '>',  2, "'<' points left (ink right of the centre, dx=$lx)";
    cmp_ok $rx, '<', -2, "'>' points right (ink left of the centre, dx=$rx)";
    ok abs($ux) < 0.5 && abs($dx) < 0.5 && abs($ly) < 0.5 && abs($ry) < 0.5,
        'triangles are symmetric about their axis';
}

# '+' and 'x' are lines: two strokes of length 2R (cross: 2R*sqrt 2) at
# least 1 px wide even when the current line width is 0.5 (scatter's)
{
    my ($np) = ink('+', lw => 0.5);
    my ($nx) = ink('x', lw => 0.5);
    cmp_ok $np, '>=', 2 * (2*$R) - 4, "'+' with line width 0.5 drawn 1 px wide ($np pixels)";
    cmp_ok $nx, '>=', 2 * (2*$R*sqrt(2)) * 0.6, "'x' with line width 0.5 drawn about 1 px wide ($nx pixels)";
    my ($np3) = ink('+', lw => 3);
    cmp_ok $np3, '>', 1.5 * $np, "'+' keeps a wider line width (lw 3: $np3 pixels)";
    my (undef, $cx, $cy) = ink('X');
    ok abs($cx) < 0.5 && abs($cy) < 0.5, "'X' is centred";
}

# an unknown style is drawn as a circle, with a warning
{
    my @w;
    local $SIG{__WARN__} = sub { push @w, @_ };
    my ($n) = ink('Q');
    ok $n > 0.8 * $disc && $n < 1.25 * $disc, "unknown 'Q' drawn as a circle ($n pixels)";
    like "@w", qr/marker 'Q' is not known/, 'unknown style warns';
}

# 'none' and friends draw nothing, without a warning (examples/example_png.pl
# ex12 draws a line with marker => 'none')
{
    my @w;
    local $SIG{__WARN__} = sub { push @w, @_ };
    for my $st ('none', 'None', '', ' ') {
        my ($n) = ink($st);
        is $n, 0, "marker '$st' draws nothing";
    }
    is scalar(@w), 0, 'no warning for none';
}

done_testing;
