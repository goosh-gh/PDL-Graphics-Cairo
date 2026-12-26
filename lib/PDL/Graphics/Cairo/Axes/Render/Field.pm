package PDL::Graphics::Cairo::Axes;

# Drawing of the queued plot commands: arrows (quiver) and event marks (eventplot).
# Part of PDL::Graphics::Cairo::Axes, as the other files of Axes/Render: the subs below are
# methods of the same package, and _render_cmd (Axes.pm) calls them through %RENDER.

use strict;
use warnings;
no warnings "redefine";

# The direction of an arrow is that of (u, v) on the screen, v upwards, also on a reversed
# or logarithmic axis (matplotlib's angles='uv'). Its length is |(u, v)| / scale plot widths.
sub _render_quiver {
    my ($self, $b, $tr, $cmd, $ml,$mt,$mr,$mb) = @_;
    my ($u, $v) = map { $_->double->flat } @$cmd{qw(u v)};
    my ($x, $y) = map { $_->double->flat } $tr->x($cmd->{x}), $tr->y($cmd->{y});
    my $mag  = sqrt($u**2 + $v**2);
    my $keep = which($mag->isfinite & ($mag > 0) & $x->isfinite & $y->isfinite);
    my $n    = $keep->nelem or return;
    ($x, $y, $u, $v, $mag) = map { $_->index($keep) } $x, $y, $u, $v, $mag;

    # without a scale: the mean arrow is as long as the distance of neighbours on a square
    # grid of n points, at most a tenth of the width
    my $pw    = $mr - $ml;
    my $scale = $cmd->{scale} // $mag->avg * _max(10, sqrt($n));
    my $len   = $mag / $scale * $pw;
    my ($dx, $dy) = ($u / $mag, -$v / $mag);        # unit vector on the screen, y down
    my $back  = { tail => 0, mid => 0.5, tip => 1 }->{ $cmd->{pivot} };
    my ($x0, $y0) = ($x - $back * $len * $dx, $y - $back * $len * $dy);
    my ($x1, $y1) = ($x0 + $len * $dx, $y0 + $len * $dy);

    # head: a triangle, shorter on short arrows; the shaft ends inside it
    my $lw   = $cmd->{lw};
    my $head = (0.35 * $len)->clip(undef, 5 + 3 * $lw);
    my $half = 0.4 * $head;
    my ($bx, $by) = ($x1 - $head * $dx, $y1 - $head * $dy);
    my @p = map { [ $_->list ] } $x0, $y0, $x1, $y1, $bx, $by,
        $bx - $half * $dy, $by + $half * $dx, $bx + $half * $dy, $by - $half * $dx;

    $b->set_color(@{ $cmd->{color} }, $cmd->{alpha});
    $b->set_linewidth($lw);
    for my $i (0 .. $n - 1) {
        my ($xa, $ya, $xt, $yt, $xb, $yb, $xl, $yl, $xr, $yr) = map { $_->[$i] } @p;
        $b->line_seg($xa, $ya, $xb, $yb);
        $b->filled_polygon_xy([$xt, $xl, $xr], [$yt, $yl, $yr]);
    }
}

sub _render_eventplot {
    my ($self, $b, $tr, $cmd, $ml,$mt,$mr,$mb) = @_;
    my ($lo, $hi) = map { $cmd->{ypos} + $_ * $cmd->{linelengths} / 2 } -1, 1;
    my $vertical = $cmd->{orientation} eq 'vertical';
    my $events   = $cmd->{events}->double;
    $events = $events->where($events->isfinite);
    $b->set_color(@{ $cmd->{color} });
    $b->set_linewidth($cmd->{linewidths});
    $b->set_linestyle('solid');
    if ($vertical) {
        my ($x1, $x2) = $tr->x(pdl($lo, $hi))->list;
        $b->line_seg($x1, $_, $x2, $_) for $tr->y($events)->list;
    } else {
        my ($y1, $y2) = $tr->y(pdl($lo, $hi))->list;
        $b->line_seg($_, $y1, $_, $y2) for $tr->x($events)->list;
    }
}

1;
