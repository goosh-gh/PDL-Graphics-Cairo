use strict;
use warnings;
use Test::More;
use PDL;
use PDL::Graphics::Cairo qw(figure style);

# the same random numbers on every run
(PDL->can('srandom') || PDL->can('srand'))->(12345);

# scatter の s は matplotlib と同じく点の面積(pt^2)。既定は matplotlib の
# rcParams['lines.markersize'] ** 2 = 6 ** 2 = 36 で、半径は sqrt(36/pi) = 3.385。
# 4 だった頃は半径 1.13 で、線に重ねると点に見えなかった(2026-12-21)。

style('default');
my $pi = 3.14159265358979;
my $r36 = sqrt(36 / $pi);

# 1. 既定の s と凡例の半径
{
    my $fig = figure(width => 300, height => 200);
    my $ax  = $fig->axes();
    $ax->scatter(pdl(1, 2), pdl(1, 2), label => 'pts');
    is $ax->_queue->[-1]{size}, 36, 'scatter: default s = 36 (matplotlib)';
    ok abs($ax->_legends->[-1]{radius} - $r36) < 1e-6,
        'legend marker radius = sqrt(36/pi), same as the points';

    $ax->scatter(pdl(1), pdl(1), s => 100, label => 'big');
    ok abs($ax->_legends->[-1]{radius} - sqrt(100 / $pi)) < 1e-6,
        'legend marker radius follows s';
}

# 2. qqplot と極座標の scatter も同じ既定
{
    my $fig = figure(width => 300, height => 200);
    my $ax  = $fig->axes();
    $ax->qqplot(grandom(30));
    my ($sc) = grep { $_->{type} eq 'scatter' } @{ $ax->_queue };
    is $sc->{size}, 36, 'qqplot: default s = 36';

    my $fp = figure(width => 300, height => 300);
    my $pa = $fp->add_subplot(1, 1, 1, projection => 'polar');
    $pa->scatter(pdl(0.5), pdl(1), label => 'p');
    is $pa->_queue->[-1]{size}, 36, 'polar scatter: default s = 36';
    ok abs($pa->_legends->[-1]{radius} - $r36) < 1e-6,
        'polar legend marker radius = sqrt(36/pi)';
}

# 3. 描いた点の大きさ: 1 点だけ描いて、塗られた画素の数を円の面積と比べる。
#    半径 3.385(+ 線幅 0.5 の半分)なら面積は約 36〜42 画素。
#    4 のままなら半径 1.13 で約 4〜6 画素。
{
    my $png = '/tmp/pgc_t76_scatter_one_point.png';
    my $fig = figure(width => 100, height => 100);
    my $ax  = $fig->axes();
    $ax->scatter(pdl(0), pdl(0), color => 'black', alpha => 1);
    $ax->set_xlim(-1, 1);
    $ax->set_ylim(-1, 1);
    $ax->axis('off');
    $fig->save($png);

    my $surf = Cairo::ImageSurface->create_from_png($png);
    my ($w, $h, $stride) = ($surf->get_width, $surf->get_height, $surf->get_stride);
    my $img = pdl(byte, [ unpack 'C*', $surf->get_data ])->reshape($stride, $h);
    $img = $img->slice('0:' . (4 * $w - 1))->reshape(4, $w, $h);   # B G R A
    my $dark = ($img->slice('0:2')->maximum < 128)->sum;
    ok $dark >= 25 && $dark <= 60, "one default point covers $dark dark pixels (about 40 expected)";
    unlink $png;
}

done_testing;
