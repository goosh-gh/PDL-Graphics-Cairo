# Methods and options that were accepted but had no effect, or a wrong one.
use strict;
use warnings;
use Test::More;
use PDL;
use PDL::Graphics::Cairo qw(figure);

# the pixels of a figure with one panel, as an ndarray (4 bytes, x, y), and the panel
sub shot {
  my ($code, %o) = @_;
  my $fig = figure(width => 300, height => 240);
  my $ax  = $o{polar} ? $fig->add_subplot(1, 1, 1, projection => 'polar') : $fig->axes;
  $code->($ax, $fig);
  my $driver = PDL::Graphics::Cairo::Driver::Cairo->new(
    file => ':memory:', width => 300, height => 240);
  $fig->_render_to($driver);
  my $surface = $driver->{surface};
  $surface->flush;
  my $img = zeroes(byte, 4, 300, 240);
  ${ $img->get_dataref } = $surface->get_data;
  $img->upd_data;
  return ($img, $ax);
}
sub same    { my ($p, $q) = map { (shot($_))[0] } @_; all($p == $q) }
sub differ  { !same(@_) }
# is the pixel at a data point of this color (blue, green, red)?
sub has_color {
  my ($img, $ax, $x, $y, @bgr) = @_;
  my ($px, $py) = map { int } $ax->data_to_pixel($x, $y);
  my $d = abs($img->slice("0:2,($px),($py)")->long - long(@bgr))->max;
  return $d <= 40;
}

my $x = sequence(6);
my $frame = sub { $_[0]->set_limits(0, 6, 0, 6); $_[0]->axhline(0) };

# ---- quiver ----
{
  ok differ(sub { $frame->(@_); $_[0]->quiver([3], [3], [1], [0]) }, $frame), 'quiver draws';
  my ($img, $ax) = shot(sub { $frame->(@_);
    $_[0]->quiver([1], [3], [2], [0], scale => 4, width => 3, color => 'red') });
  ok has_color($img, $ax, 2, 3, 0, 0, 255),    'quiver: length / scale plot widths, to the right';
  ok has_color($img, $ax, 5, 3, 255, 255, 255), 'quiver: nothing past the tip';
  ($img, $ax) = shot(sub { $frame->(@_); $_[0]->invert_yaxis;
    $_[0]->quiver([3], [3], [0], [1], scale => 4, width => 3, color => 'red') });
  ok has_color($img, $ax, 3, 2.5, 0, 0, 255), 'quiver: v is upwards on a reversed y axis too';
  ok eval { shot(sub { $_[0]->quiver([1, 2], [1, 2], [0, 'nan'], [0, 1]) }); 1 },
    'quiver: zero and NaN vectors are left out' or diag $@;
  ok !eval { figure()->axes->quiver([1], [1], [1], [1], pivot => 'x'); 1 }, 'quiver: unknown pivot dies';
}

# ---- eventplot ----
{
  my ($img, $ax) = shot(sub { $_[0]->eventplot([[1, 3], pdl(2, 4, 5)],
    colors => ['red', 'blue'], linewidths => 3) });
  ok has_color($img, $ax, 3, 1, 0, 0, 255), 'eventplot: first row';
  ok has_color($img, $ax, 4, 2, 255, 0, 0), 'eventplot: second row, of another length';
  ok has_color($img, $ax, 2, 1, 255, 255, 255), 'eventplot: no mark without an event';
  ($img, $ax) = shot(sub { $_[0]->eventplot([[1, 3], [2]], orientation => 'vertical',
    colors => 'red', linewidths => 3) });
  ok has_color($img, $ax, 1, 3, 0, 0, 255), 'eventplot: vertical';
}

# ---- step ----
{
  my @c = (lw => 3, color => 'red');
  my ($img, $ax) = shot(sub { $_[0]->step([0, 4], [0, 4], where => 'pre', @c) });
  ok has_color($img, $ax, 2, 4, 0, 0, 255), "step 'pre': y[1] before x[1]";
  ($img, $ax) = shot(sub { $_[0]->step([0, 4], [0, 4], where => 'post', @c) });
  ok has_color($img, $ax, 2, 0, 0, 0, 255), "step 'post': y[0] after x[0]";
  ($img, $ax) = shot(sub { $_[0]->step([0, 4], [0, 4], where => 'mid', @c) });
  ok has_color($img, $ax, 2, 2, 0, 0, 255), "step 'mid': the jump is halfway";
  ok same(sub { $_[0]->step($x, $x**2) }, sub { $_[0]->step($x, $x**2, where => 'pre') }),
    "step: 'pre' is the default";
  ok !eval { figure()->axes->step($x, $x, where => 'before'); 1 }, 'step: unknown where dies';
}

# ---- hlines, vlines ----
{
  my ($img, $ax) = shot(sub { $frame->(@_);
    $_[0]->hlines([2, 4], [1, 3], 5, color => 'red', lw => 3) });
  ok has_color($img, $ax, 2, 2, 0, 0, 255), 'hlines: first line';
  ok has_color($img, $ax, 2, 4, 255, 255, 255), 'hlines: the second begins at its own xmin';
  ok has_color($img, $ax, 5.6, 2, 255, 255, 255), 'hlines: ends at xmax';
  ($img, $ax) = shot(sub { $frame->(@_); $_[0]->vlines(3, 1, 2, color => 'red', lw => 3) });
  ok has_color($img, $ax, 3, 1.5, 0, 0, 255) && has_color($img, $ax, 3, 4, 255, 255, 255),
    'vlines: from ymin to ymax';
  ok same(sub { $frame->(@_); $_[0]->hlines(3, undef, undef) },
          sub { $frame->(@_); $_[0]->axhline(3) }), 'hlines without limits: the whole panel';
}

# ---- contourf with levels ----
{
  my $g = sequence(11);
  my $z = $g->dummy(0, 11)->copy;           # dims (y, x): z = x
  my $gray = PDL::Graphics::Cairo::ColorMap->new('gray');
  my $color = sub { map { int($_ * 255 + 0.5) } reverse $gray->rgb_at($_[0]) };
  my ($img, $ax) = shot(sub { $_[0]->contourf($g, $g, $z, levels => 2, cmap => 'gray') });
  ok has_color($img, $ax, 1, 5, $color->(0.25)) && has_color($img, $ax, 4.8, 5, $color->(0.25)),
    'contourf levels => 2: one color up to the middle';
  ok has_color($img, $ax, 5.2, 5, $color->(0.75)), 'contourf levels => 2: the other above it';
  ($img, $ax) = shot(sub { $_[0]->contourf($g, $g, $z, levels => [2, 6, 8], cmap => 'gray') });
  ok has_color($img, $ax, 3, 5, $color->(1/3)) && has_color($img, $ax, 7, 5, $color->(5/6)),
    'contourf: uneven levels';
  ok has_color($img, $ax, 1, 5, 255, 255, 255) && has_color($img, $ax, 9, 5, 255, 255, 255),
    'contourf: nothing outside the levels';
  ($img, $ax) = shot(sub { $_[0]->contourf($g, $g, $z, levels => 2, cmap => 'gray')->invert_xaxis });
  ok has_color($img, $ax, 1, 5, $color->(0.25)) && has_color($img, $ax, 9, 5, $color->(0.75)),
    'contourf with levels on a reversed axis';
  my $rev = $g->slice('-1:0');
  ok same(sub { $_[0]->contourf($g, $g, $z, levels => 4) },
          sub { $_[0]->contourf($rev, $rev, $z->slice('-1:0,-1:0'), levels => 4) }),
    'contourf: descending x and y give the same figure';
  my $bad = $z->copy; $bad->set(5, 5, 'nan'); my $flat = $z * 0;
  ok eval { shot(sub { $_[0]->contourf($g, $g, $bad, levels => 4, vmin => 0, vmax => 10) });
            shot(sub { $_[0]->contourf($g, $g, $flat, levels => 4) }); 1 },
    'contourf: NaN and constant data' or diag $@;
}

# ---- reversed x axis ----
for my $case ([invert_xaxis => sub { $_[0]->line($x, $x)->invert_xaxis }],
              ['xlim(high, low)' => sub { $_[0]->line($x, $x)->xlim(5, 0) }],
              ['log' => sub { $_[0]->semilogx($x + 1, $x)->invert_xaxis }]) {
  my ($name, $code) = @$case;
  my (undef, $ax) = shot($code);
  my ($p1) = $ax->data_to_pixel(1, 1);
  my ($p4) = $ax->data_to_pixel(4, 1);
  cmp_ok $p1, '>', $p4, "$name: x increases to the left";
  my ($lo, $hi) = $ax->get_xlim;
  cmp_ok $lo, '<', $hi, "$name: get_xlim is (low, high)";
  my ($fx, $fy) = $ax->data_to_image_frac(3, 2);
  cmp_ok abs($fx * 300 - ($ax->data_to_pixel(3, 2))[0]), '<', 1e-6, "$name: data_to_image_frac";
  my ($bx, $by) = $ax->image_frac_to_data($fx, $fy);
  ok abs($bx - 3) < 1e-6 && abs($by - 2) < 1e-6, "$name: image_frac_to_data is the reverse";
}
{
  my $twin;
  my (undef, $ax) = shot(sub { $_[0]->line($x, $x); $twin = $_[0]->twinx; $twin->line($x, $x**2);
                               $twin->invert_xaxis });
  is +($ax->data_to_pixel(1, 1))[0], ($twin->data_to_pixel(1, 1))[0],
    'a twin and its parent share the direction of the x axis';
  cmp_ok +($ax->data_to_pixel(1, 1))[0], '>', ($ax->data_to_pixel(4, 1))[0], '... and it is reversed';
}

# ---- margins ----
{
  my (undef, $ax) = shot(sub { $_[0]->line($x, $x * 7.3)->margins(0) });
  is_deeply [map { sprintf '%.6g', $_ } $ax->get_xlim, $ax->get_ylim], [0, 5, 0, 36.5], 'margins(0)';
  (undef, $ax) = shot(sub { $_[0]->line($x, $x)->margins(x => 0.1) });
  is_deeply [map { sprintf '%.6g', $_ } $ax->get_xlim], [-0.5, 5.5], 'margins(x => 0.1)';
}

# ---- figure background, pie, legends ----
{
  my ($img, $ax) = shot(sub { $_[0]->line($x, $x); $_[1]->set_facecolor('red') });
  is_deeply [$img->slice('0:2,(2),(2)')->list], [0, 0, 255], 'the figure has its color';
  ok has_color($img, $ax, 1, 4, 255, 255, 255), '... and the panel stays white';
}
ok differ(sub { $_[0]->pie([1, 2], shadow => 1) }, sub { $_[0]->pie([1, 2]) }), 'pie: shadow';
for my $m (qw(barh hexbin)) {
  my $ax = figure()->axes;
  $ax->$m($x, $x, label => 'a');
  is $ax->_legends->[0]{label}, 'a', "$m: label is in the legend";
}

# ---- array refs ----
for my $c ([scatter => [1, 2], [1, 2]], [bar => [1, 2], [1, 2], edgecolor => 'white'],
           [barh => [1, 2], [1, 2], edgecolor => 'white'], [hist => [1, 2, 2]],
           [errorbar => [1, 2], [1, 2], yerr => [1, 1]], [fill => [1, 2], [1, 2]],
           [fill_between => [1, 2], [0, 0], [1, 2], where => [1, 1]], [stem => [1, 2], [1, 2]],
           [imshow => [[1, 2], [3, 4]]], [boxplot => [[1, 2, 3], [2, 3, 4]]],
           [violinplot => [[1, 2, 3], [2, 3, 4]]], [qqplot => [1, 2, 3]], [hist_kde => [1, 2, 3]],
           [contour => [0, 1], [0, 1], [[0, 1], [1, 2]]], [hexbin => [1, 2], [1, 2]]) {
  my ($m, @arg) = @$c;
  ok eval { shot(sub { $_[0]->$m(@arg) }); 1 }, "$m takes array refs" or diag $@;
}

# ---- polar ----
{
  my @p = (polar => 1);
  my $t = sequence(50) / 8;
  my ($named) = shot(sub { $_[0]->plot($t, $t, color => 'steelblue') }, @p);
  my ($hex)   = shot(sub { $_[0]->plot($t, $t, color => [0.275, 0.510, 0.706]) }, @p);
  ok all($named == $hex), 'polar: color names';
  my $red = sub { my ($i) = @_; (($i->slice('(2)') > 200) & ($i->slice('(1)') < 60))->sum->sclr };
  # a bar of a quarter of the circle, up to the outer circle: a quarter of its area
  my ($bar)  = shot(sub { $_[0]->bar([0.8], [1], width => 1.5708, color => 'red', alpha => 1)
                            ->set_rmax(1)->grid(0) }, @p);
  my ($disc) = shot(sub { $_[0]->fill(zeroes(200)->xlinvals(0, 6.2832), ones(200), color => 'red',
                            alpha => 1)->set_rmax(1)->grid(0) }, @p);
  my $part = $red->($bar) / $red->($disc);
  ok $part > 0.22 && $part < 0.28, 'polar: a bar has the width it is given' or diag $part;
  my ($cw) = shot(sub { $_[0]->bar([0.8], [1], width => 1.5708, color => 'red', alpha => 1)
                          ->set_rmax(1)->set_theta_direction(-1)->grid(0) }, @p);
  $part = $red->($cw) / $red->($disc);
  ok $part > 0.22 && $part < 0.28, '... also clockwise' or diag $part;
  my @leg = map { my $loc = $_; (shot(sub { $_[0]->plot($t, $t, label => 'a')->legend(loc => $loc) }, @p))[0] }
    'upper right', 'lower left';
  ok !all($leg[0] == $leg[1]), 'polar: legend follows loc';
  ok eval { shot(sub { $_[0]->plot($t, $t)->set_facecolor('lightyellow') }, @p); 1 },
    'polar: set_facecolor takes a name' or diag $@;
}

done_testing;
