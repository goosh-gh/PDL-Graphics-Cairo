package PDL::Graphics::Cairo::LabelCairo;
# ============================================================================
# PDL::Graphics::Cairo::LabelCairo
#   電極ラベルの Helvetica アウトラインを cairo(text_path)で取り、
#   LabelGeom で三角形に分けて、GS3D のエクスポート(.obj / .usda)に入れる
#   「焼き込み塗り面テキスト」の world 三角(scene->{labels3d})を作る。
#
#   既定の配置は radial: 各ラベルを、頭中心 → 電極の外向き法線に垂直な面に置く。
#   外から見て鏡像にならず(right × up = 外向き法線)、文字の上は +Z(頭頂)側。
#   mode => 'camera' と right / up を渡すと、その基底の平面に置く。
#
#   本モジュールは Perl Cairo バインディングと Helvetica フォントに依存するため、
#   t/ のヘッドレス検証には含めていない。三角化・配置・OBJ/USDA 出力側
#   (LabelGeom / SceneExport)は t/33・t/34 で検証している。
# ============================================================================
use strict;
use warnings;
use Carp;
use PDL::Graphics::Cairo::LabelGeom qw(tessellate_text billboard_tris);


# ----------------------------------------------------------------------------
# text_to_contours($text, %opt) -> { contours => \@contours, width => $w, height => $h }
#   cairo で $text を "Helvetica" の塗りパスにし、平坦化して閉輪郭の配列へ。
#   輪郭 = [[x,y],...](y-up・mm)。width / height は cairo の text_extents の値。
#   opt: font(既定 Helvetica), size_mm(既定 6)。
#   セット(outer/hole の判定)は LabelGeom::tessellate_text が包含関係で行う。
# ----------------------------------------------------------------------------
sub text_to_contours {
    my ($text, %opt) = @_;
    require Cairo;
    my $font = $opt{font}    // 'Helvetica';
    my $size = $opt{size_mm} // 6;

    my $surf = Cairo::ImageSurface->create('argb32', 4, 4);
    my $cr   = Cairo::Context->create($surf);
    $cr->select_font_face($font, 'normal', 'normal');
    $cr->set_font_size($size);

    # 水平センタリング用に幅を測る(anchor=center 時に使用)。
    my $ext = $cr->text_extents($text);
    my $w   = $ext->{width};

    $cr->new_path;
    $cr->move_to(0, 0);
    $cr->text_path($text);
    my $path = $cr->copy_path_flat;    # ベジエ → 線分に平坦化

    # Perl Cairo の path は要素 { type, points } の配列(バインディングにより
    # $path 直下 or $path->{path})。両対応で取り出す。
    my $segs = (ref $path eq 'HASH' && $path->{path}) ? $path->{path} : $path;

    my (@contours, @cur);
    for my $seg (@$segs) {
        my $type = $seg->{type};
        my $pts  = $seg->{points} || [];
        if ($type eq 'move-to') {
            push @contours, [@cur] if @cur >= 3;
            @cur = ([ $pts->[0][0], -$pts->[0][1] ]);   # cairo は y 下向き → 反転
        }
        elsif ($type eq 'line-to') {
            push @cur, [ $pts->[0][0], -$pts->[0][1] ];
        }
        elsif ($type eq 'close-path') {
            push @contours, [@cur] if @cur >= 3;
            @cur = ();
        }
        # 'curve-to' は copy_path_flat では出ない
    }
    push @contours, [@cur] if @cur >= 3;

    return { contours => \@contours, width => $w, height => $ext->{height} };
}

# ---- 小さなベクトル演算(radial 配置用) ----
sub _sub3  { my($a,$b)=@_; [ $a->[0]-$b->[0], $a->[1]-$b->[1], $a->[2]-$b->[2] ] }
sub _add3  { my($a,$b)=@_; [ $a->[0]+$b->[0], $a->[1]+$b->[1], $a->[2]+$b->[2] ] }
sub _scale { my($v,$s)=@_; [ $v->[0]*$s, $v->[1]*$s, $v->[2]*$s ] }
sub _len   { my($v)=@_; sqrt($v->[0]**2+$v->[1]**2+$v->[2]**2) }
sub _norm  { my($v)=@_; my $l=_len($v)||1e-9; [ $v->[0]/$l, $v->[1]/$l, $v->[2]/$l ] }
sub _cross { my($a,$b)=@_;
    [ $a->[1]*$b->[2]-$a->[2]*$b->[1],
      $a->[2]*$b->[0]-$a->[0]*$b->[2],
      $a->[0]*$b->[1]-$a->[1]*$b->[0] ] }

# ----------------------------------------------------------------------------
# electrode_labels_to_geom(%args) -> \@labels3d   ([{ tris=>..., color=>... }])
#   %args:
#     labels     => \@str          電極ラベル(scene->{labels})
#     points     => \@[x,y,z]      電極 world 座標(mm)。labels と同順・同数
#     size_mm    => 8              文字の大きさ
#     color      => [1,1,0.78]     ラベル色
#     font       => 'Helvetica'
#     mode       => 'radial'       'radial' | 'camera'
#     center     => [x,y,z]        radial の頭中心。省略時は points の重心
#     offset_out => 6              radial で電極から外向きに浮かせる距離(mm)
#     right, up  => [x,y,z]        camera モードの基底(単位・直交)
#   各ラベルを個別に tessellate し、電極の外側に文字の中心が来るように置く。
# ----------------------------------------------------------------------------
sub electrode_labels_to_geom {
    my (%a) = @_;
    my $labels = $a{labels} or croak "labels required";
    my $points = $a{points} or croak "points required";
    my $size   = $a{size_mm}    // 8;
    my $color  = $a{color}      // [1, 1, 0.78];
    my $font   = $a{font}       // 'Helvetica';
    my $mode   = $a{mode}       // 'radial';   # 'radial'(既定) | 'camera'
    my $offout = $a{offset_out} // 6;          # 表面から外向きに浮かせる mm
    my $center = $a{center};
    my ($cR, $cU) = ($a{right}, $a{up});       # camera モード用の固定基底

    # radial: center 未指定なら電極重心を頭中心とみなす
    if ($mode eq 'radial' && !$center) {
        my @c = (0,0,0); my $n = 0;
        for my $p (@$points) { next unless $p;
            $c[0]+=$p->[0]; $c[1]+=$p->[1]; $c[2]+=$p->[2]; $n++; }
        $center = $n ? [ $c[0]/$n, $c[1]/$n, $c[2]/$n ] : [0,0,0];
    }

    my @out;
    for my $i (0 .. $#$labels) {
        my $text = $labels->[$i];
        next unless defined $text && length $text;
        my $p = $points->[$i] or next;

        my $r = text_to_contours($text, font => $font, size_mm => $size);
        my $contours = $r->{contours};
        next unless @$contours;

        my ($origin, $right, $up);
        if ($mode eq 'camera' && $cR && $cU) {
            # エクスポート時のカメラ平面に貼る(その角度で giza と一致)。
            ($right, $up, $origin) = ($cR, $cU, $p);
        } else {
            # 各電極から外向きに向いた面(頭中心 → 電極 = 外向き法線)。
            # up は MNI +Z を基準に面内へ。表面から offset_out だけ浮かせる。
            my $n  = _norm(_sub3($p, $center));
            my $u0 = [0,0,1];
            my $rr = _cross($u0, $n);
            if (_len($rr) < 1e-6) { $u0 = [0,1,0]; $rr = _cross($u0, $n); } # 極付近の縮退回避
            $right  = _norm($rr);
            $up     = _norm(_cross($n, $right));
            $origin = _add3($p, _scale($n, $offout));
        }

        # 水平・垂直センタリング(電極の外側に文字の中心が来るように)
        my $dx = -$r->{width}  / 2;
        my $dy = -$r->{height} / 2;
        my @shifted = map {
            [ map { [ $_->[0] + $dx, $_->[1] + $dy ] } @$_ ]
        } @$contours;

        my $tris2d = tessellate_text(\@shifted);
        next unless @$tris2d;
        push @out, { tris => billboard_tris($tris2d, $origin, $right, $up), color => $color };
    }
    return \@out;
}

1;

__END__

=encoding utf-8

=head1 GS3D での使われ方

Driver::GS3D の C<_export_scene> が、書き出しの直前に電極ラベルと picked seed の
ラベル(C<N:label>)を C<electrode_labels_to_geom>(radial)で作り、
C<scene-E<gt>{labels3d}> に入れる。シーンに labels か seeds があれば有効で、
C<$self-E<gt>{export_labels} = 0> で止められる。文字の大きさは
C<$self-E<gt>{export_label_size}>(mm、既定 6)。cairo か Helvetica が使えずに
失敗しても eval で握り、メッシュと電極は書き出す。

=head1 確認済み

Mac(cairo のフォントバックエンド atsui)、2026-12-09〜10:

=over

=item * C<select_font_face('Helvetica')> は Helvetica.ttc に解決される
(送り幅が Helvetica の AFM と一致)。

=item * C<text_to_contours> の輪郭と C<label_to_world_tris> の三角形は、
カメラ基底 4 通りで正立('F' で判定)。三角形の表はすべて視点側を向く。

=item * giza-server から書き出した .usda を Keynote で読み込み、回して見て、
ラベルの向きに問題がない。

=back

=cut
