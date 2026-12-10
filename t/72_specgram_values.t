use strict;
use warnings;
use Test::More;
use PDL;
use Test::PDL qw(is_pdl);
use PDL::Graphics::Cairo qw(subplots);

# Values of specgram, checked against the DFT definition rather than the code:
# a cosine of amplitude A with exactly k cycles per NFFT-sample frame and no
# window has power A^2 * NFFT / 4 in bins k and NFFT-k (two-sided), which the
# one-sided spectrum folds into A^2 * NFFT / 2 at bin k; every other bin is 0.

my ($N, $k, $A) = (64, 5, 3);
my $sig = $A * cos(2 * 3.141592653589793 * $k * sequence(10 * $N) / $N);

sub spec_of {
    my ($x, %o) = @_;
    my (undef, $ax) = subplots(1, 1, width => 200, height => 100);
    $ax->specgram($x, Fs => $N, NFFT => $N, window => 'none', scale => 'linear', %o);
    return $ax->_queue->[-1];
}

# one-sided, frames hop by NFFT/2: every frame sees the same tone
{
    my $q    = spec_of($sig);
    my $spec = $q->{spec};
    is_deeply [ $spec->dims ], [ $N / 2 + 1, 19 ], 'dims (nfreqs, nframes)';
    my $want = zeroes($N / 2 + 1);
    $want->set($k, $A**2 * $N / 2);
    is_pdl $spec, $want->dummy(1, 19)->copy, { atol => 1e-9, rtol => 0,
        test_name => 'one-sided power only at bin k, A^2 N / 2, in every frame' };
    is $q->{times}[0], 0.5, 'first frame centred at NFFT/2 samples';
    is $q->{times}[1], 1.0, 'frames hop by NFFT/2 samples';
}

# two-sided: half the power at k and at N-k; negative frequencies above N/2
{
    my $q    = spec_of($sig, sides => 'twosided', noverlap => 0);
    my $want = zeroes($N);
    $want->set($k, $A**2 * $N / 4);
    $want->set($N - $k, $A**2 * $N / 4);
    is_pdl $q->{spec}, $want->dummy(1, 10)->copy, { atol => 1e-9, rtol => 0,
        test_name => 'two-sided power at k and N-k, A^2 N / 4 each' };
    is $q->{freqs}[$N / 2], $N / 2, 'bin N/2 is +Fs/2';
    is $q->{freqs}[$N - $k], -$k, 'bin N-k is -k Hz';
}

# detrend => 'mean' removes a DC offset frame by frame
{
    my $q = spec_of($sig + 7, detrend => 'mean');
    ok $q->{spec}->slice('(0),:')->abs->max->sclr < 1e-9, 'detrend mean: DC bin is 0';
}

# frames start where they should: a click at sample s lands in the frames
# that cover s (hop 16) and in no other, and those frames' centre times are
# within NFFT/2 samples of s
for my $s (77, 200) {
    my $click = zeroes(8 * $N);
    $click->set($s, 1);
    my $q   = spec_of($click, noverlap => $N - 16);
    my $f   = sequence(indx, $q->{spec}->dim(1));
    my $hit = which($q->{spec}->slice('(0),:') > 0.5 / $N);
    is_pdl $hit, which(($f * 16 <= $s) & ($f * 16 + $N > $s)),
        "a click at sample $s shows only in the frames covering it";
    my $centre = pdl(@{ $q->{times} })->index($hit) * $N;   # Fs = N, so in samples
    ok +(abs($centre - $s) <= $N / 2)->all, "  and their centre times are within NFFT/2 of it";
}

# NFFT = 157464 = 2^3 * 3^9, a length PDL::FFT transforms wrongly, is right
# when PDL::FFTDispatcher is installed (specgram then uses it)
SKIP: {
    skip 'PDL::FFTDispatcher not installed', 1 unless eval { require PDL::FFTDispatcher; 1 };
    my $n    = 157464;
    my $tone = $A * cos(2 * 3.141592653589793 * $k * sequence($n) / $n);
    my (undef, $ax) = subplots(1, 1, width => 200, height => 100);
    $ax->specgram($tone, Fs => $n, NFFT => $n, window => 'none', scale => 'linear');
    my $want = zeroes($n / 2 + 1);
    $want->set($k, $A**2 * $n / 2);
    is_pdl $ax->_queue->[-1]{spec}->slice(':,(0)'), $want,
        { atol => 1e-6 * $A**2 * $n, rtol => 0, test_name => "NFFT $n: power only at bin k" };
}

# the fallback DFT (used if the FFT dies) gives the same spectrum
{
    require PDL::FFT;
    my $have_disp = eval { require PDL::FFTDispatcher; 1 };
    my $ref = spec_of($sig, NFFT => 100, Fs => 100, sides => 'twosided')->{spec};
    my ($alt, $calls) = (undef, 0);
    {
        no warnings 'redefine';
        local *PDL::FFT::fft = sub { $calls++; die "forced failure\n" };
        local *PDL::FFTDispatcher::fft_inplace = sub { $calls++; die "forced failure\n" }
            if $have_disp;
        $alt = spec_of($sig, NFFT => 100, Fs => 100, sides => 'twosided')->{spec};
    }
    is $calls, 1, 'the FFT was tried once and failed';
    is_pdl $alt, $ref, { atol => 1e-9 * $ref->abs->max->sclr, rtol => 0,
        test_name => 'matrix DFT fallback equals the FFT path' };
}

done_testing;
