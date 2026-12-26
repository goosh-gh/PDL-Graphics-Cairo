package PDL::Graphics::Cairo::ColorMap;

# =============================================================
# viridis / plasma / jet / hot / cool / gray / RdBu
#   rgb_at($v)  $v in [0,1] → ($r,$g,$b)   0-1
# =============================================================

use strict;
use warnings;
use List::Util qw(min max);

# ---- ----
my %MAPS = (

    viridis => [
        [0.000, 0.267, 0.004, 0.329],
        [0.125, 0.283, 0.141, 0.458],
        [0.250, 0.254, 0.265, 0.530],
        [0.375, 0.207, 0.372, 0.553],
        [0.500, 0.164, 0.471, 0.558],
        [0.625, 0.128, 0.567, 0.551],
        [0.750, 0.135, 0.659, 0.518],
        [0.875, 0.267, 0.749, 0.441],
        [1.000, 0.993, 0.906, 0.144],
    ],

    plasma => [
        [0.000, 0.050, 0.030, 0.527],
        [0.200, 0.354, 0.020, 0.643],
        [0.400, 0.614, 0.049, 0.624],
        [0.600, 0.824, 0.243, 0.424],
        [0.800, 0.955, 0.534, 0.197],
        [1.000, 0.940, 0.975, 0.131],
    ],

    jet => [
        [0.00, 0.0, 0.0, 0.5],
        [0.10, 0.0, 0.0, 1.0],
        [0.35, 0.0, 1.0, 1.0],
        [0.50, 0.0, 1.0, 0.0],
        [0.65, 1.0, 1.0, 0.0],
        [0.90, 1.0, 0.0, 0.0],
        [1.00, 0.5, 0.0, 0.0],
    ],

    hot => [
        [0.00, 0.0, 0.0, 0.0],
        [0.33, 1.0, 0.0, 0.0],
        [0.67, 1.0, 1.0, 0.0],
        [1.00, 1.0, 1.0, 1.0],
    ],
    inferno => [
        [0.000, 0.000, 0.000, 0.016],
        [0.167, 0.180, 0.020, 0.220],
        [0.333, 0.490, 0.012, 0.376],
        [0.500, 0.796, 0.200, 0.196],
        [0.667, 0.976, 0.502, 0.082],
        [0.833, 0.988, 0.827, 0.267],
        [1.000, 0.988, 1.000, 0.643],
    ],

    magma => [
        [0.000, 0.000, 0.000, 0.016],
        [0.167, 0.161, 0.059, 0.263],
        [0.333, 0.416, 0.098, 0.490],
        [0.500, 0.675, 0.208, 0.514],
        [0.667, 0.890, 0.369, 0.467],
        [0.833, 0.988, 0.624, 0.502],
        [1.000, 0.988, 0.992, 0.749],
    ],

    cool => [
        [0.0, 0.0, 1.0, 1.0],
        [1.0, 1.0, 0.0, 1.0],
    ],

    gray => [
        [0.0, 0.0, 0.0, 0.0],
        [1.0, 1.0, 1.0, 1.0],
    ],

    coolwarm => [
        [0.000, 0.017, 0.263, 0.600],
        [0.167, 0.271, 0.459, 0.706],
        [0.333, 0.624, 0.761, 0.902],
        [0.500, 0.871, 0.875, 0.871],
        [0.667, 0.957, 0.647, 0.510],
        [0.833, 0.839, 0.188, 0.122],
        [1.000, 0.404, 0.000, 0.122],
    ],
    RdBu => [
        [0.0,  0.647, 0.0,   0.149],
        [0.25, 0.957, 0.647, 0.510],
        [0.5,  1.0,   1.0,   1.0  ],
        [0.75, 0.573, 0.773, 0.871],
        [1.0,  0.020, 0.443, 0.690],
    ],
);

sub new {
    my ($class, $name) = @_;
    $name //= 'viridis';
    die "Unknown colormap: $name" unless exists $MAPS{$name};
    return bless { name => $name, pts => $MAPS{$name} }, $class;
}

sub list { return sort keys %MAPS }

sub rgb_at {
    my ($self, $v) = @_;
    $v = max(0, min(1, $v));

    my $pts = $self->{pts};

    #

    return @{$pts->[0]}[1..3]  if $v <= $pts->[0][0];
    return @{$pts->[-1]}[1..3] if $v >= $pts->[-1][0];

    #

    for my $i (1 .. $#$pts) {
        my ($t0, $r0, $g0, $b0) = @{ $pts->[$i-1] };
        my ($t1, $r1, $g1, $b1) = @{ $pts->[$i]   };
        if ($v <= $t1) {
            my $f = ($v - $t0) / ($t1 - $t0);
            return ($r0 + $f*($r1-$r0),
                    $g0 + $f*($g1-$g0),
                    $b0 + $f*($b1-$b0));
        }
    }
    return @{$pts->[-1]}[1..3];
}

#  rgb_at
sub rgb_norm {
    my ($self, $val, $vmin, $vmax) = @_;
    my $v = ($vmax == $vmin) ? 0.5 : ($val - $vmin) / ($vmax - $vmin);
    return $self->rgb_at($v);
}

# rgb_norm_pdl($data, $vmin, $vmax) → ($r, $g, $b)
#   rgb_norm for a whole piddle at once. Returns three piddles with the
#   dims of $data. Elements that are not finite come back as NaN.
sub rgb_norm_pdl {
    my ($self, $data, $vmin, $vmax) = @_;
    require PDL::Lite;
    my $d = $data->double;
    my $v = ($vmax == $vmin) ? $d * 0 + 0.5 : ($d - $vmin) / ($vmax - $vmin);
    my $bad = !$d->isfinite;
    $v = $v->clip(0, 1)->copy;
    $v->where($bad) .= 0;           # interpol warns about NaN ("extrapolated")
    my $nan = PDL::Core::pdl('nan');
    my $pts = $self->{pts};
    my $t   = PDL::Core::pdl([ map { $_->[0] } @$pts ]);
    my @out;
    for my $k (1 .. 3) {
        my $c = PDL::Core::pdl([ map { $_->[$k] } @$pts ]);
        # piecewise linear between the control points, as in rgb_at
        my $o = PDL::Primitive::interpol($v, $t, $c);
        $o->where($bad) .= $nan;
        push @out, $o;
    }
    return @out;
}

# 256  RGB
sub lut {
    my ($self, $n) = @_;
    $n //= 256;
    return [map { [$self->rgb_at($_ / ($n-1))] } 0..$n-1];
}

1;

# ------------------------------------------------------------------
# The colours of contourf with levels: one colour per band, that of the middle of the band
# in the original colormap. The colorbar asks rgb_at, contourf band_colors. Internal.
package PDL::Graphics::Cairo::ColorMap::Banded;

use PDL;
our @ISA = 'PDL::Graphics::Cairo::ColorMap';

sub new {
    my ($class, %o) = @_;
    my ($lo, $hi) = map { ref $_ ? $_->sclr : $_ } @o{qw(vmin vmax)};
    $hi = $lo + 1 if $hi == $lo;
    my @e   = map { ($_ - $lo) / ($hi - $lo) } $o{edges}->list;
    my @rgb = map { my $t = ($e[$_] + $e[$_+1]) / 2;
                    [ $o{cmap}->rgb_at($t < 0 ? 0 : $t > 1 ? 1 : $t) ] } 0 .. $#e - 1;
    return bless { edges => \@e, rgb => \@rgb }, $class;
}

sub rgb_at {
    my ($self, $t) = @_;
    my $e = $self->{edges};
    my $i = 0;
    $i++ while $i < $#{ $self->{rgb} } && $t >= $e->[$i+1];
    return @{ $self->{rgb}[$i] };
}

# three ndarrays: red, green and blue of the bands
sub band_colors {
    my ($self) = @_;
    return pdl($self->{rgb})->xchg(0, 1)->dog;
}

1;

__END__

=head1 NAME

PDL::Graphics::Cairo::ColorMap - the named colormaps

=head1 SYNOPSIS

  use PDL::Graphics::Cairo::ColorMap;

  print join(' ', PDL::Graphics::Cairo::ColorMap->list), "\n";
  my $cmap = PDL::Graphics::Cairo::ColorMap->new('viridis');
  my ($r, $g, $b) = $cmap->rgb_at(0.5);

=head1 METHODS

=head2 new

=for ref

Make a colormap object from its name.

  my $cmap = PDL::Graphics::Cairo::ColorMap->new('plasma');

The default is C<'viridis'>. An unknown name dies.

=head2 list

=for ref

Return the names of the colormaps.

  my @names = PDL::Graphics::Cairo::ColorMap->list;

=head2 rgb_at

=for ref

Return the color at a position of the colormap, 0..1.

  my ($r, $g, $b) = $cmap->rgb_at(0.5);

=head2 rgb_norm

=for ref

Return the color of a value between two limits.

  my ($r, $g, $b) = $cmap->rgb_norm($value, $vmin, $vmax);

=head2 rgb_norm_pdl

=for ref

Return the colors of a whole ndarray of values.

  my ($r, $g, $b) = $cmap->rgb_norm_pdl($data, $vmin, $vmax);

Three ndarrays with the dims of the data, NaN where a value is not finite.

=head2 lut

=for ref

Return the colormap as a table of n colors (default 256).

  my $table = $cmap->lut(16);      # [[r, g, b], ...]

=cut
