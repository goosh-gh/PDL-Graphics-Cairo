use strict;
use warnings;
use Test::More;
use PDL;
use PDL::Graphics::Cairo qw(figure);

# add_subplot で形の違うグリッドを混ぜる(matplotlib の
#   fig.add_subplot(2,2,1); fig.add_subplot(2,2,2); fig.add_subplot(2,1,2)
# と同じ。上段に 2 枚、下段に横いっぱいの 1 枚)。
# 以前は tight_layout と subplots_adjust が図全体の行数・列数(最後に呼んだ
# subplot の 2x1)でパネルを並べ直したため、上段の 2 枚が同じ場所(上段の
# 横いっぱい)に重なった(2026-12-21)。

sub mixed {
    my $fig = figure(width => 900, height => 600);
    my $a1 = $fig->add_subplot(2, 2, 1);
    my $a2 = $fig->add_subplot(2, 2, 2);
    my $a3 = $fig->add_subplot(2, 1, 2);
    $_->line(sequence(10), sequence(10)) for $a1, $a2, $a3;
    $a1->set_title('left');
    $a2->set_title('right');
    return ($fig, $a1, $a2, $a3);
}

sub check {
    my ($how, $a1, $a2, $a3) = @_;
    cmp_ok $a1->fig_x + $a1->width, '<=', $a2->fig_x + 0.5,
        "$how: the two top panels do not overlap";
    is $a1->fig_y, $a2->fig_y, "$how: the two top panels are in one row";
    ok abs($a1->width - $a2->width) < 0.5, "$how: the two top panels are equally wide";
    cmp_ok $a3->width, '>', $a1->width + $a2->width, "$how: the bottom panel spans both columns";
    cmp_ok $a3->fig_y, '>=', $a1->fig_y + $a1->height, "$how: the bottom panel is below";
    ok abs($a3->fig_x - $a1->fig_x) < 0.5, "$how: the bottom panel starts at the left column";
}

{
    my ($fig, @ax) = mixed();
    check('as placed', @ax);
}
{
    my ($fig, @ax) = mixed();
    $fig->tight_layout;
    check('tight_layout', @ax);
}
{
    my ($fig, @ax) = mixed();
    $fig->subplots_adjust(left => 0.1, right => 0.95, wspace => 0.3, hspace => 0.3);
    check('subplots_adjust', @ax);
}
{
    my ($fig, @ax) = mixed();
    my $png = '/tmp/pgc_t77_mixed.png';
    $fig->save($png);    # save applies tight_layout by itself
    check('save', @ax);
    unlink $png;
}

# a figure from subplots() is placed as before
{
    my $fig = figure(width => 600, height => 400);
    my @ax = map { $fig->add_subplot(2, 2, $_) } 1 .. 4;
    $fig->tight_layout;
    is $ax[0]->fig_y, $ax[1]->fig_y, '2x2: row 0';
    is $ax[2]->fig_y, $ax[3]->fig_y, '2x2: row 1';
    is $ax[0]->fig_x, $ax[2]->fig_x, '2x2: column 0';
    cmp_ok $ax[1]->fig_x, '>', $ax[0]->fig_x + $ax[0]->width, '2x2: column 1 right of column 0';
}

done_testing;
