import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/tampt_colors.dart';

/// Keadaan motif Titik Susun (01 · Fondasi, bagian 4).
enum TitikState {
  /// Mulai: awan titik asimetris + 1 titik mint berkedip pelan.
  cloud,

  /// Loading (MOT-04): titik bergerak menuju dua baris tanpa persentase palsu.
  composing,

  /// Hasil (MOT-05): dua baris (72% & 46%) + caret mint.
  tidy,

  /// Error: komposisi beku meredup tanpa mint.
  disconnected,
}

/// Motif fungsional merek yang menggantikan spinner dan progress bar generik.
/// Seed deterministik sehingga komposisi sama di setiap render.
class TitikSusun extends StatefulWidget {
  const TitikSusun({
    super.key,
    required this.state,
    this.seed = 8,
    this.dotColor,
    this.density = 1,
    this.semanticsLabel,
  });

  final TitikState state;
  final int seed;
  final Color? dotColor;
  final double density;
  final String? semanticsLabel;

  @override
  State<TitikSusun> createState() => _TitikSusunState();
}

class _TitikSusunState extends State<TitikSusun> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _sync();
  }

  @override
  void didUpdateWidget(TitikSusun old) {
    super.didUpdateWidget(old);
    if (old.state != widget.state) _sync();
  }

  void _sync() {
    final animated = !_reduceMotion && (widget.state == TitikState.cloud || widget.state == TitikState.composing);
    if (animated) {
      if (!_anim.isAnimating) _anim.repeat(reverse: widget.state == TitikState.composing);
    } else {
      _anim.stop();
      _anim.value = 1;
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    return Semantics(
      label: widget.semanticsLabel,
      image: widget.semanticsLabel != null,
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: TitikSusunPainter(
              state: widget.state,
              seed: widget.seed,
              progress: _anim,
              reduceMotion: _reduceMotion,
              dotColor: widget.dotColor ?? c.textOnStage,
              accent: c.accentDot,
              halo: c.accentDotHalo,
              density: widget.density,
            ),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

class TitikDot {
  const TitikDot(this.x, this.y, this.r, this.a);
  final double x, y, r, a;
}

class TitikSusunPainter extends CustomPainter {
  TitikSusunPainter({
    required this.state,
    required this.seed,
    required this.progress,
    required this.dotColor,
    required this.accent,
    required this.halo,
    this.reduceMotion = false,
    this.density = 1,
  }) : super(repaint: progress);

  final TitikState state;
  final int seed;
  final Animation<double> progress;
  final Color dotColor;
  final Color accent;
  final Color halo;
  final bool reduceMotion;
  final double density;

  static List<TitikDot> cloud(int seed, int n) {
    final rnd = math.Random(seed);
    double gauss() => (rnd.nextDouble() + rnd.nextDouble() + rnd.nextDouble()) / 3;
    return List.generate(n, (_) {
      final x = 0.02 + 0.96 * (rnd.nextDouble() + rnd.nextDouble()) / 2;
      final y = 0.08 + 0.84 * (0.5 + (gauss() - 0.5) * 2.2).clamp(0.0, 1.0);
      final centerBoost = 1 - ((x - 0.55).abs() * 1.6).clamp(0.0, 1.0);
      final r = 0.6 + rnd.nextDouble() * 1.0 + centerBoost * 1.2 * rnd.nextDouble();
      final a = 0.45 + rnd.nextDouble() * 0.55;
      return TitikDot(x, y, r, a);
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width, h = size.height;
    final step = 7.0;
    final row1 = math.max(1, (w * 0.72 / step).floor());
    final row2 = math.max(1, (w * 0.46 / step).floor());
    final rowY1 = h / 2 - 5, rowY2 = h / 2 + 5;
    final rowX0 = step / 2; // R2: baris rapi rata kiri seperti ikon Tampt
    Offset slot(int i) => i < row1
        ? Offset(rowX0 + i * step, rowY1)
        : Offset(rowX0 + (i - row1) * step, rowY2);
    final caret = Offset(rowX0 + row2 * step, rowY2);

    final paint = Paint()..isAntiAlias = true;
    final t = progress.value;

    switch (state) {
      case TitikState.cloud:
        final dots = cloud(seed, (160 * density).round());
        for (final d in dots) {
          paint.color = dotColor.withValues(alpha: d.a);
          canvas.drawCircle(Offset(d.x * w, d.y * h), d.r, paint);
        }
        final pulse = reduceMotion ? 1.0 : 0.6 + 0.4 * math.sin(t * math.pi * 2).abs();
        _accent(canvas, Offset(w * 0.6, h * 0.5), paint, pulse);
      case TitikState.composing:
        final total = row1 + row2;
        final dots = cloud(seed, total);
        final e = reduceMotion ? 1.0 : Curves.easeInOutCubic.transform(t);
        for (var i = 0; i < total; i++) {
          final d = dots[i];
          final from = Offset(d.x * w, d.y * h);
          final to = slot(i);
          // Titik bergerak dengan sedikit selisih waktu agar terasa organik.
          final lag = ((i * 37) % 11) / 30;
          final k = ((e - lag) / (1 - lag)).clamp(0.0, 1.0);
          paint.color = dotColor.withValues(alpha: 0.55 + 0.45 * k);
          canvas.drawCircle(Offset.lerp(from, to, k)!, 1.2 + (d.r - 1.2) * (1 - k), paint);
        }
        _accent(canvas, Offset.lerp(Offset(w * 0.6, h * 0.5), caret, e)!, paint, 1);
      case TitikState.tidy:
        for (var i = 0; i < row1 + row2; i++) {
          paint.color = dotColor;
          canvas.drawCircle(slot(i), 1.5, paint);
        }
        _accent(canvas, caret, paint, 1);
      case TitikState.disconnected:
        final rnd = math.Random(seed);
        for (var i = 0; i < row1 + row2; i++) {
          final jitter = Offset((rnd.nextDouble() - 0.5) * 3, (rnd.nextDouble() - 0.5) * 6);
          paint.color = dotColor.withValues(alpha: 0.25 + rnd.nextDouble() * 0.3);
          canvas.drawCircle(slot(i) + jitter, 1.2, paint);
        }
    }
  }

  void _accent(Canvas canvas, Offset at, Paint paint, double pulse) {
    paint.color = halo.withValues(alpha: halo.a * pulse);
    canvas.drawCircle(at, 7, paint);
    paint.color = accent;
    canvas.drawCircle(at, 3.2, paint);
  }

  @override
  bool shouldRepaint(TitikSusunPainter old) =>
      old.state != state || old.seed != seed || old.dotColor != dotColor || old.density != density;
}

/// Kapsul progres klarifikasi: kelompok selesai rapi, kelompok aktif + mint, kelompok berikutnya acak.
class ProgressCapsules extends StatelessWidget {
  const ProgressCapsules({super.key, required this.total, required this.current});

  /// Jumlah kapsul = batas pertanyaan mode.
  final int total;

  /// Posisi pertanyaan yang sedang tampil (1-based).
  final int current;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    final compact = total > 3;
    final w = compact ? 44.0 : 60.0;
    return Semantics(
      label: 'Pertanyaan $current dari maksimal $total',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 1; i <= total; i++) ...[
            if (i > 1) SizedBox(width: compact ? 6 : 10),
            SizedBox(
              width: i == current ? w + 4 : w,
              child: Container(
                height: 34,
                decoration: BoxDecoration(
                  color: c.surfaceStagePill,
                  borderRadius: BorderRadius.circular(999),
                  border: i == current ? Border.all(color: c.accentDot.withValues(alpha: 0.7), width: 1.2) : null,
                ),
                padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 10, vertical: 8),
                child: CustomPaint(
                  painter: _CapsulePainter(
                    kind: i < current ? 0 : (i == current ? 1 : 2),
                    seed: 23 + i * 7,
                    dot: c.textOnStage,
                    accent: c.accentDot,
                    halo: c.accentDotHalo,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CapsulePainter extends CustomPainter {
  _CapsulePainter({required this.kind, required this.seed, required this.dot, required this.accent, required this.halo});
  final int kind; // 0 selesai, 1 aktif, 2 berikutnya
  final int seed;
  final Color dot, accent, halo;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..isAntiAlias = true;
    final rnd = math.Random(seed);
    const n = 6;
    final step = math.min(6.0, size.width / (n + 2));
    final x0 = (size.width - (n - 1) * step) / 2;
    for (var row = 0; row < 2; row++) {
      for (var i = 0; i < n; i++) {
        var o = Offset(x0 + i * step, size.height / 2 + (row == 0 ? -3.5 : 3.5));
        if (kind != 0) o += Offset((rnd.nextDouble() - 0.5) * 4, (rnd.nextDouble() - 0.5) * 5);
        p.color = dot.withValues(alpha: kind == 2 ? 0.55 : 0.95);
        canvas.drawCircle(o, 1.3, p);
      }
    }
    if (kind == 1) {
      final at = Offset(x0 + n * step, size.height / 2 + 3.5);
      p.color = halo;
      canvas.drawCircle(at, 5, p);
      p.color = accent;
      canvas.drawCircle(at, 2.6, p);
    }
  }

  @override
  bool shouldRepaint(_CapsulePainter old) => old.kind != kind || old.dot != dot;
}
