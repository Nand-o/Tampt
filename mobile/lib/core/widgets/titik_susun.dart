import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/tampt_colors.dart';

/// Keadaan motif Titik Susun (01 · Fondasi, bagian 4).
enum TitikState {
  /// Mulai: awan titik asimetris + 1 titik mint berkedip pelan.
  cloud,

  /// Loading (MOT-04): titik bergerak menuju dua baris tanpa persentase palsu.
  composing,

  /// Hasil (MOT-05): mendarat ke dua baris (72% & 46%) + caret mint.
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
    this.animateLanding = false,
  });

  /// MOT-05: durasi mendarat Menyusun → Rapi (560 ms, M3 emphasizedDecelerate).
  static const mot05Duration = Duration(milliseconds: 560);
  static const mot05Curve = Cubic(0.05, 0.7, 0.1, 1.0);
  static const _ambientDuration = Duration(milliseconds: 4200);
  static const _morphDuration = Duration(milliseconds: 560);
  static const _maxDots = 200;

  final TitikState state;
  final int seed;
  final Color? dotColor;
  final double density;
  final String? semanticsLabel;

  /// Bila true pada [TitikState.tidy], mainkan transisi MOT-05 sekali dari acak ke dua baris rapi.
  final bool animateLanding;

  @override
  State<TitikSusun> createState() => _TitikSusunState();
}

class _TitikSusunState extends State<TitikSusun>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: widget.state == TitikState.tidy && widget.animateLanding
        ? TitikSusun.mot05Duration
        : TitikSusun._ambientDuration,
  );
  late final AnimationController _morph = AnimationController(
    vsync: this,
    duration: TitikSusun._morphDuration,
    value: 1.0,
  );
  final TitikGeometryCache _geometryCache = TitikGeometryCache();
  late List<TitikDot> _cloudDots;
  late List<TitikJitter> _jitterDots;
  TitikState? _fromState;
  bool _reduceMotion = false;
  bool _paused = false;
  bool _hasSynced = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _rebuildDots();
  }

  void _rebuildDots() {
    _cloudDots = TitikSusunPainter.generateCloud(widget.seed, TitikSusun._maxDots);
    _jitterDots = TitikSusunPainter.generateJitter(widget.seed, TitikSusun._maxDots);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextReduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final changed = !_hasSynced || nextReduce != _reduceMotion;
    _reduceMotion = nextReduce;
    _hasSynced = true;
    if (changed) _sync(restartLanding: !_anim.isCompleted);
  }

  @override
  void didUpdateWidget(TitikSusun old) {
    super.didUpdateWidget(old);
    if (old.seed != widget.seed) _rebuildDots();
    if (old.state != widget.state) {
      if (!_reduceMotion && !_paused) {
        _fromState = old.state;
        _morph.forward(from: 0);
      } else {
        _fromState = null;
        _morph.value = 1;
      }
      _sync(restartLanding: true);
    } else if (old.animateLanding != widget.animateLanding) {
      _sync(restartLanding: true);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _paused = true;
      _anim.stop();
      _morph.stop();
    } else if (state == AppLifecycleState.resumed) {
      _paused = false;
      _sync(restartLanding: false);
    }
  }

  void _sync({required bool restartLanding}) {
    if (_paused) {
      _anim.stop();
      _morph.stop();
      return;
    }
    if (_reduceMotion) {
      _anim.stop();
      _anim.value = 1;
      _morph.stop();
      _morph.value = 1;
      _fromState = null;
      return;
    }
    if (_fromState != null && !_morph.isCompleted && !_morph.isAnimating) {
      _morph.forward();
    }
    if (widget.state == TitikState.tidy) {
      if (widget.animateLanding) {
        _anim.duration = TitikSusun.mot05Duration;
        if (restartLanding) {
          _anim.forward(from: 0);
        } else if (!_anim.isCompleted && !_anim.isAnimating) {
          _anim.forward();
        }
      } else {
        _anim.stop();
        _anim.value = 1;
      }
      return;
    }
    final looping = widget.state == TitikState.cloud || widget.state == TitikState.composing;
    if (looping) {
      _anim.duration = TitikSusun._ambientDuration;
      if (!_anim.isAnimating) _anim.repeat();
    } else {
      _anim.stop();
      _anim.value = 1;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _anim.dispose();
    _morph.dispose();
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
              fromState: _fromState,
              seed: widget.seed,
              progress: _anim,
              morphProgress: _morph,
              geometryCache: _geometryCache,
              cloudDots: _cloudDots,
              jitterDots: _jitterDots,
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

class TitikJitter {
  const TitikJitter(this.dx, this.dy, this.alpha);
  final double dx, dy, alpha;
}

class TitikSusunPainter extends CustomPainter {
  TitikSusunPainter({
    required this.state,
    required this.seed,
    required this.progress,
    required this.dotColor,
    required this.accent,
    required this.halo,
    this.fromState,
    this.morphProgress,
    TitikGeometryCache? geometryCache,
    List<TitikDot>? cloudDots,
    List<TitikJitter>? jitterDots,
    this.reduceMotion = false,
    this.density = 1,
  })  : geometryCache = geometryCache ?? TitikGeometryCache(),
        cloudDots = cloudDots ?? generateCloud(seed, TitikSusun._maxDots),
        jitterDots = jitterDots ?? generateJitter(seed, TitikSusun._maxDots),
        super(
          repaint: Listenable.merge([
            progress,
            ?morphProgress,
          ]),
        );

  final TitikState state;
  final TitikState? fromState;
  final int seed;
  final Animation<double> progress;
  final Animation<double>? morphProgress;
  final TitikGeometryCache geometryCache;
  final List<TitikDot> cloudDots;
  final List<TitikJitter> jitterDots;
  final Color dotColor;
  final Color accent;
  final Color halo;
  final bool reduceMotion;
  final double density;

  static List<TitikDot> generateCloud(int seed, int n) {
    final rnd = math.Random(seed);
    double gauss() => (rnd.nextDouble() + rnd.nextDouble() + rnd.nextDouble()) / 3;
    return List.generate(n, (_) {
      final x = 0.02 + 0.96 * (rnd.nextDouble() + rnd.nextDouble()) / 2;
      final y = 0.08 + 0.84 * (0.5 + (gauss() - 0.5) * 2.2).clamp(0.0, 1.0);
      final centerBoost = 1 - ((x - 0.55).abs() * 1.6).clamp(0.0, 1.0);
      final r = 0.6 + rnd.nextDouble() * 1.0 + centerBoost * 1.2 * rnd.nextDouble();
      final a = 0.45 + rnd.nextDouble() * 0.55;
      return TitikDot(x, y, r, a);
    }, growable: false);
  }

  static List<TitikJitter> generateJitter(int seed, int n) {
    final rnd = math.Random(seed);
    return List.generate(
      n,
      (_) => TitikJitter(
        (rnd.nextDouble() - 0.5) * 3,
        (rnd.nextDouble() - 0.5) * 6,
        0.25 + rnd.nextDouble() * 0.3,
      ),
      growable: false,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width, h = size.height;
    final paint = Paint()..isAntiAlias = true;
    final t = reduceMotion ? 0.0 : progress.value;
    final morphT = (fromState != null && morphProgress != null && !reduceMotion)
        ? TitikSusun.mot05Curve.transform(morphProgress!.value)
        : 1.0;

    final targetFrame = _frameFor(state, w, h, t, rawProgress: progress.value);
    if (morphT < 1.0 && fromState != null) {
      final prevFrame = _frameFor(fromState!, w, h, t, rawProgress: progress.value);
      _paintMorphed(canvas, paint, prevFrame, targetFrame, morphT);
    } else {
      _paintFrame(canvas, paint, targetFrame);
    }
  }

  _TitikFrame _frameFor(
    TitikState s,
    double w,
    double h,
    double t, {
    required double rawProgress,
  }) {
    const step = 7.0;
    final row1 = math.max(1, (w * 0.72 / step).floor());
    final row2 = math.max(1, (w * 0.46 / step).floor());
    final totalTidy = math.min(row1 + row2, cloudDots.length);
    final rowY1 = h / 2 - 5, rowY2 = h / 2 + 5;
    const rowX0 = step / 2;
    Offset tidySlot(int i) => i < row1
        ? Offset(rowX0 + i * step, rowY1)
        : Offset(rowX0 + (i - row1) * step, rowY2);
    final tidyCaret = Offset(rowX0 + row2 * step, rowY2);

    switch (s) {
      case TitikState.cloud:
        return _buildPlanetFrame(w, h, t);
      case TitikState.composing:
        return _buildWaveformFrame(w, h, t);
      case TitikState.tidy:
        final badge = geometryCache._getCheckBadge(
          w,
          h,
          density,
          () => _buildCheckBadgeFrame(w, h, 0.0),
        );
        if (reduceMotion || rawProgress >= 1.0) {
          return badge;
        }
        // MOT-05: mendarat dari planet halftone ke lencana cek halftone 3D.
        final planet = geometryCache._getInitialPlanet(
          w,
          h,
          density,
          () => _buildPlanetFrame(w, h, 0.0),
        );
        final e = TitikSusun.mot05Curve.transform(rawProgress);
        final dots = List<_RenderedDot>.generate(badge.dots.length, (i) {
          final src = planet.dots.isNotEmpty
              ? planet.dots[i % planet.dots.length]
              : _RenderedDot(Offset(w * 0.5, h * 0.5), 1.4, 0.6);
          final to = badge.dots[i];
          return _RenderedDot(
            Offset.lerp(src.pos, to.pos, e)!,
            src.r + (to.r - src.r) * e,
            src.alpha + (to.alpha - src.alpha) * e,
            isAccent: to.isAccent && e > 0.5,
          );
        }, growable: false);
        final accentAt = Offset.lerp(planet.accentAt, badge.accentAt, e)!;
        return _TitikFrame(
          dots: dots,
          accentAt: accentAt,
          accentPulse: badge.accentPulse,
          showAccent: badge.showAccent,
        );
      case TitikState.disconnected:
        return geometryCache._getDisconnected(w, h, seed, () {
          final count = math.min(totalTidy, jitterDots.length);
          final dots = List<_RenderedDot>.generate(count, (i) {
            final j = jitterDots[i];
            return _RenderedDot(tidySlot(i) + Offset(j.dx, j.dy), 1.2, j.alpha);
          }, growable: false);
          return _TitikFrame(dots: dots, accentAt: tidyCaret, accentPulse: 0.0, showAccent: false);
        });
    }
  }

  _TitikFrame _buildPlanetFrame(double w, double h, double t) {
    final cx = w * 0.5;
    final cy = h * 0.5;
    final radius = math.max(18.0, math.min(h * 0.39, w * 0.24));
    final pitch = math.max(4.6, (radius / 8.5) / density.clamp(0.65, 1.2));
    final dots = <_RenderedDot>[];

    // Arah cahaya berputar halus sehingga shading 3D planet terus bergerak.
    final angle = t * math.pi * 2;
    final lx = math.cos(angle) * 0.62;
    final ly = -0.48 + math.sin(angle) * 0.14;
    final lz = math.sin(angle) * 0.45 + 0.55;
    final lLen = math.sqrt(lx * lx + ly * ly + lz * lz);
    final nlx = lx / lLen, nly = ly / lLen, nlz = lz / lLen;

    // 1. Bola planet halftone (grid terstruktur).
    final steps = (radius / pitch).floor();
    for (var gy = -steps; gy <= steps; gy++) {
      final dy = gy * pitch;
      for (var gx = -steps; gx <= steps; gx++) {
        final dx = gx * pitch;
        final distSq = dx * dx + dy * dy;
        if (distSq > radius * radius) continue;
        final nx = dx / radius;
        final ny = dy / radius;
        final nz = math.sqrt(math.max(0.0, 1.0 - nx * nx - ny * ny));
        final ndotl = (nx * nlx + ny * nly + nz * nlz).clamp(-0.2, 1.0);
        // Tekstur rotasi permukaan halus.
        final band = 0.5 + 0.5 * math.sin((nx * 3.0 + math.cos(angle) * 1.6) + ny * 2.2 + angle);
        final lum = (0.14 + 0.72 * math.max(0.0, ndotl) + 0.14 * band * math.max(0.0, nz)).clamp(0.0, 1.0);
        final dotR = pitch * (0.12 + 0.32 * lum);
        final alpha = (0.16 + 0.82 * lum).clamp(0.12, 0.98);
        dots.add(_RenderedDot(Offset(cx + dx, cy + dy), dotR, alpha));
      }
    }

    // 2. Cincin orbit elips miring di sekitar planet.
    const ringCount = 34;
    const tilt = -0.22;
    final cosTilt = math.cos(tilt), sinTilt = math.sin(tilt);
    final rx = radius * 1.62;
    final ry = radius * 0.34;
    for (var i = 0; i < ringCount; i++) {
      final theta = (i / ringCount) * math.pi * 2 + angle * 0.5;
      final ex = math.cos(theta) * rx;
      final ey = math.sin(theta) * ry;
      final px = cx + ex * cosTilt - ey * sinTilt;
      final py = cy + ex * sinTilt + ey * cosTilt;
      final inFront = math.sin(theta) >= 0;
      if (!inFront && ((px - cx) * (px - cx) + (py - cy) * (py - cy)) < radius * radius * 0.96) {
        continue;
      }
      dots.add(_RenderedDot(Offset(px, py), inFront ? 1.15 : 0.85, inFront ? 0.55 : 0.25));
    }

    // 3. Matriks titik halus di sisi kiri/kanan stage bila ruang lebar (nuansa Dola).
    if (w > 220) {
      final sidePitch = pitch * 1.55;
      final maxCols = ((w * 0.22) / sidePitch).floor();
      final maxRows = ((h * 0.72) / sidePitch).floor();
      for (var row = -maxRows ~/ 2; row <= maxRows ~/ 2; row++) {
        for (var col = 0; col < maxCols; col++) {
          final wave = 0.5 + 0.5 * math.sin(col * 0.9 + row * 0.7 + angle);
          if (wave < 0.45) continue;
          final y = cy + row * sidePitch;
          final fade = (1.0 - col / math.max(1, maxCols)).clamp(0.1, 1.0);
          final a = 0.08 + 0.14 * wave * fade;
          final r = 0.85 + 0.4 * wave;
          dots.add(_RenderedDot(Offset(w * 0.06 + col * sidePitch, y), r, a));
          dots.add(_RenderedDot(Offset(w * 0.94 - col * sidePitch, y), r, a));
        }
      }
    }

    // 4. Titik aksen mint mengorbit di cincin planet (tersembunyi saat di belakang planet).
    final orbitTheta = angle + 0.45;
    final ox = math.cos(orbitTheta) * rx;
    final oy = math.sin(orbitTheta) * ry;
    final accentPos = Offset(
      cx + ox * cosTilt - oy * sinTilt,
      cy + ox * sinTilt + oy * cosTilt,
    );
    final accentInFront = math.sin(orbitTheta) >= 0;
    final accentDistSq =
        (accentPos.dx - cx) * (accentPos.dx - cx) + (accentPos.dy - cy) * (accentPos.dy - cy);
    final accentBehindPlanet = !accentInFront && accentDistSq < radius * radius * 0.96;
    final accentPulse = reduceMotion ? 1.0 : 0.72 + 0.28 * math.sin(angle * 2).abs();
    return _TitikFrame(
      dots: dots,
      accentAt: accentPos,
      accentPulse: accentPulse,
      showAccent: !accentBehindPlanet,
    );
  }

  _TitikFrame _buildWaveformFrame(double w, double h, double t) {
    final cx = w * 0.5;
    final cy = h * 0.5;
    final spanW = math.min(w * 0.82, 260.0);
    final maxAmp = math.max(16.0, h * 0.36);
    const cols = 25;
    const rowsHalf = 5;
    final colStep = spanW / (cols - 1);
    final rowStep = math.max(4.4, maxAmp / (rowsHalf + 0.4));
    final phase = t * math.pi * 2;
    final dots = <_RenderedDot>[];

    var peakX = cx;
    var peakY = cy;
    var bestEnv = -1.0;

    for (var c = 0; c < cols; c++) {
      final u = c / (cols - 1);
      final x = cx - spanW / 2 + c * colStep;
      // Envelope simetris seperti equalizer/gelombang suara pada referensi.
      final bell = math.sin(u * math.pi);
      final wave = 0.42 +
          0.35 * math.sin(u * 9.0 - phase * 2.0).abs() +
          0.23 * math.cos(u * 5.0 + phase).abs();
      final env = (bell * wave).clamp(0.08, 1.0);
      final activeRows = (env * rowsHalf).round().clamp(1, rowsHalf);

      for (var r = -activeRows; r <= activeRows; r++) {
        final distFromCenter = r.abs() / math.max(1, activeRows);
        final dotR = 1.0 + 1.15 * (1.0 - distFromCenter * 0.65) * env;
        final alpha = (0.35 + 0.63 * (1.0 - distFromCenter * 0.55)).clamp(0.2, 0.98);
        dots.add(_RenderedDot(Offset(x, cy + r * rowStep), dotR, alpha));
      }

      if (bell > 0.4 && env > bestEnv) {
        bestEnv = env;
        peakX = x;
        peakY = cy - activeRows * rowStep;
      }
    }

    final pulse = reduceMotion ? 1.0 : 0.75 + 0.25 * math.sin(phase * 2).abs();
    return _TitikFrame(
      dots: dots,
      accentAt: Offset(peakX, peakY),
      accentPulse: pulse,
      showAccent: true,
    );
  }

  _TitikFrame _buildCheckBadgeFrame(double w, double h, double t) {
    final cx = w * 0.5;
    final cy = h * 0.5;
    final radius = math.max(18.0, math.min(h * 0.43, w * 0.22));
    final pitch = math.max(4.0, (radius / 7.5) / density.clamp(0.65, 1.2));
    final dots = <_RenderedDot>[];
    final phase = t * math.pi * 2;
    final pulse = reduceMotion ? 1.0 : 0.78 + 0.22 * math.sin(phase * 2).abs();

    // Jarak titik ke segmen garis centang (✓) di dalam koordinat ternormalisasi [-1..1].
    double distToSeg(double px, double py, double ax, double ay, double bx, double by) {
      final vx = bx - ax, vy = by - ay;
      final wx = px - ax, wy = py - ay;
      final lenSq = vx * vx + vy * vy;
      final proj = lenSq > 0 ? ((wx * vx + wy * vy) / lenSq).clamp(0.0, 1.0) : 0.0;
      final dx = px - (ax + proj * vx);
      final dy = py - (ay + proj * vy);
      return math.sqrt(dx * dx + dy * dy);
    }

    // 1. Bola/lencana halftone 3D dengan tanda centang mint di tengahnya.
    final steps = (radius / pitch).floor();
    for (var gy = -steps; gy <= steps; gy++) {
      final dy = gy * pitch;
      for (var gx = -steps; gx <= steps; gx++) {
        final dx = gx * pitch;
        if (dx * dx + dy * dy > radius * radius) continue;
        final nx = dx / radius;
        final ny = dy / radius;
        final nz = math.sqrt(math.max(0.0, 1.0 - nx * nx - ny * ny));

        // Cek apakah titik berada di jalur simbol centang ✓.
        final d1 = distToSeg(nx, ny, -0.44, 0.04, -0.10, 0.36);
        final d2 = distToSeg(nx, ny, -0.10, 0.36, 0.48, -0.32);
        final onCheck = math.min(d1, d2) < 0.17;

        if (onCheck) {
          dots.add(_RenderedDot(
            Offset(cx + dx, cy + dy),
            pitch * (0.34 + 0.08 * pulse),
            0.98,
            isAccent: true,
          ));
        } else {
          // Shading 3D halus pada lencana di belakang tanda centang.
          final ndotl = (nx * -0.45 + ny * -0.55 + nz * 0.70).clamp(0.0, 1.0);
          final ripple = 0.5 + 0.5 * math.sin(nz * 4.0 - phase);
          final lum = (0.14 + 0.52 * ndotl + 0.12 * ripple).clamp(0.0, 1.0);
          dots.add(_RenderedDot(
            Offset(cx + dx, cy + dy),
            pitch * (0.12 + 0.24 * lum),
            (0.16 + 0.52 * lum).clamp(0.12, 0.75),
          ));
        }
      }
    }

    // 2. Cincin orbit tipis mengelilingi lencana.
    const ringCount = 28;
    final ringR = radius * 1.24;
    for (var i = 0; i < ringCount; i++) {
      final theta = (i / ringCount) * math.pi * 2 + phase * 0.35;
      final px = cx + math.cos(theta) * ringR;
      final py = cy + math.sin(theta) * ringR;
      final shimmer = 0.22 + 0.28 * (0.5 + 0.5 * math.sin(theta * 2 - phase));
      dots.add(_RenderedDot(Offset(px, py), 0.95, shimmer));
    }

    // 3. Matriks titik halus di kiri/kanan bila ruang lebar.
    if (w > 220) {
      final sidePitch = pitch * 1.65;
      final maxCols = ((w * 0.20) / sidePitch).floor();
      final maxRows = ((h * 0.70) / sidePitch).floor();
      for (var row = -maxRows ~/ 2; row <= maxRows ~/ 2; row++) {
        for (var col = 0; col < maxCols; col++) {
          final wave = 0.5 + 0.5 * math.sin(col * 0.8 + row * 0.6 + phase);
          if (wave < 0.5) continue;
          final y = cy + row * sidePitch;
          final fade = (1.0 - col / math.max(1, maxCols)).clamp(0.1, 1.0);
          final a = 0.06 + 0.12 * wave * fade;
          dots.add(_RenderedDot(Offset(w * 0.06 + col * sidePitch, y), 0.85, a));
          dots.add(_RenderedDot(Offset(w * 0.94 - col * sidePitch, y), 0.85, a));
        }
      }
    }

    return _TitikFrame(
      dots: dots,
      accentAt: Offset(cx, cy),
      accentPulse: pulse,
      showAccent: false,
    );
  }

  void _paintFrame(Canvas canvas, Paint paint, _TitikFrame frame) {
    for (final d in frame.dots) {
      final base = d.isAccent ? accent : dotColor;
      paint.color = base.withValues(alpha: d.alpha.clamp(0.0, 1.0));
      canvas.drawCircle(d.pos, d.r, paint);
    }
    if (frame.showAccent) {
      _accent(canvas, frame.accentAt, paint, frame.accentPulse);
    }
  }

  void _paintMorphed(
    Canvas canvas,
    Paint paint,
    _TitikFrame from,
    _TitikFrame to,
    double t,
  ) {
    final count = math.max(from.dots.length, to.dots.length);
    for (var i = 0; i < count; i++) {
      final a = from.dots.isNotEmpty ? from.dots[i % from.dots.length] : to.dots[i];
      final b = to.dots.isNotEmpty ? to.dots[i % to.dots.length] : from.dots[i];
      final fadeOut = i >= to.dots.length ? (1.0 - t) : 1.0;
      final fadeIn = i >= from.dots.length ? t : 1.0;
      final pos = Offset.lerp(a.pos, b.pos, t)!;
      final r = (a.r + (b.r - a.r) * t).clamp(0.4, 5.0);
      final alpha = ((a.alpha + (b.alpha - a.alpha) * t) * fadeOut * fadeIn).clamp(0.0, 1.0);
      if (alpha <= 0.01) continue;
      final base = b.isAccent && t > 0.5 ? accent : dotColor;
      paint.color = base.withValues(alpha: alpha);
      canvas.drawCircle(pos, r, paint);
    }
    if (to.showAccent || from.showAccent) {
      final accentPos = Offset.lerp(from.accentAt, to.accentAt, t)!;
      final pulse = from.accentPulse + (to.accentPulse - from.accentPulse) * t;
      _accent(canvas, accentPos, paint, pulse);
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
      old.state != state ||
      old.fromState != fromState ||
      old.seed != seed ||
      old.dotColor != dotColor ||
      old.accent != accent ||
      old.reduceMotion != reduceMotion ||
      old.density != density;
}

class _RenderedDot {
  const _RenderedDot(this.pos, this.r, this.alpha, {this.isAccent = false});
  final Offset pos;
  final double r;
  final double alpha;
  final bool isAccent;
}

class _TitikFrame {
  const _TitikFrame({
    required this.dots,
    required this.accentAt,
    required this.accentPulse,
    required this.showAccent,
  });
  final List<_RenderedDot> dots;
  final Offset accentAt;
  final double accentPulse;
  final bool showAccent;
}

class TitikGeometryCache {
  String? _badgeKey;
  _TitikFrame? _badgeFrame;
  String? _planetKey;
  _TitikFrame? _planetFrame;
  String? _disconnectedKey;
  _TitikFrame? _disconnectedFrame;

  _TitikFrame _getCheckBadge(double w, double h, double density, _TitikFrame Function() build) {
    final key = '$w:$h:$density';
    if (_badgeKey == key && _badgeFrame != null) return _badgeFrame!;
    _badgeKey = key;
    return _badgeFrame = build();
  }

  _TitikFrame _getInitialPlanet(double w, double h, double density, _TitikFrame Function() build) {
    final key = '$w:$h:$density';
    if (_planetKey == key && _planetFrame != null) return _planetFrame!;
    _planetKey = key;
    return _planetFrame = build();
  }

  _TitikFrame _getDisconnected(double w, double h, int seed, _TitikFrame Function() build) {
    final key = '$w:$h:$seed';
    if (_disconnectedKey == key && _disconnectedFrame != null) return _disconnectedFrame!;
    _disconnectedKey = key;
    return _disconnectedFrame = build();
  }
}

/// Stepper progres klarifikasi bergaya garis titik-titik:
/// selesai (centang mint), dilewati (strip redup), aktif (ikon kilau AI), berikutnya (lingkaran kosong).
class ProgressCapsules extends StatelessWidget {
  const ProgressCapsules({
    super.key,
    required this.total,
    required this.current,
    this.skippedPositions = const {},
  });

  /// Jumlah langkah = batas pertanyaan mode.
  final int total;

  /// Posisi pertanyaan yang sedang tampil (1-based).
  final int current;

  /// Posisi pertanyaan (1-based) yang dilewati pengguna.
  final Set<int> skippedPositions;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    final compact = total > 3;
    final nodeSize = compact ? 22.0 : 24.0;
    final lineW = compact ? 16.0 : 28.0;

    return Semantics(
      label: 'Pertanyaan $current, hingga $total',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 1; i <= total; i++) ...[
              if (i > 1)
                SizedBox(
                  width: lineW,
                  height: nodeSize,
                  child: CustomPaint(
                    painter: _StepperLinePainter(
                      active: i <= current,
                      color: i <= current ? c.accentDot : c.textOnStage,
                    ),
                  ),
                ),
              _StepperNode(
                size: nodeSize,
                done: i < current,
                active: i == current,
                skipped: skippedPositions.contains(i),
                accent: c.accentDot,
                halo: c.accentDotHalo,
                onStage: c.textOnStage,
                stageBg: c.surfaceStage,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StepperNode extends StatelessWidget {
  const _StepperNode({
    required this.size,
    required this.done,
    required this.active,
    required this.skipped,
    required this.accent,
    required this.halo,
    required this.onStage,
    required this.stageBg,
  });

  final double size;
  final bool done;
  final bool active;
  final bool skipped;
  final Color accent;
  final Color halo;
  final Color onStage;
  final Color stageBg;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _StepperNodePainter(
          done: done,
          active: active,
          skipped: skipped,
          accent: accent,
          halo: halo,
          onStage: onStage,
          stageBg: stageBg,
        ),
      ),
    );
  }
}

class _StepperLinePainter extends CustomPainter {
  _StepperLinePainter({required this.active, required this.color});
  final bool active;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..isAntiAlias = true
      ..color = color.withValues(alpha: active ? 0.72 : 0.28);
    final y = size.height / 2;
    const spacing = 4.2;
    final count = math.max(2, (size.width / spacing).floor());
    final startX = (size.width - (count - 1) * spacing) / 2;
    for (var i = 0; i < count; i++) {
      canvas.drawCircle(Offset(startX + i * spacing, y), active ? 1.15 : 1.0, p);
    }
  }

  @override
  bool shouldRepaint(_StepperLinePainter old) => old.active != active || old.color != color;
}

class _StepperNodePainter extends CustomPainter {
  _StepperNodePainter({
    required this.done,
    required this.active,
    required this.skipped,
    required this.accent,
    required this.halo,
    required this.onStage,
    required this.stageBg,
  });

  final bool done;
  final bool active;
  final bool skipped;
  final Color accent;
  final Color halo;
  final Color onStage;
  final Color stageBg;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2 - 1.5;
    final p = Paint()..isAntiAlias = true;

    if (done && !skipped) {
      // Selesai dijawab: lingkaran mint solid + centang gelap.
      p
        ..style = PaintingStyle.fill
        ..color = accent;
      canvas.drawCircle(c, r, p);
      final check = Path()
        ..moveTo(c.dx - r * 0.42, c.dy + r * 0.02)
        ..lineTo(c.dx - r * 0.12, c.dy + r * 0.34)
        ..lineTo(c.dx + r * 0.45, c.dy - r * 0.30);
      p
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = stageBg;
      canvas.drawPath(check, p);
    } else if (done && skipped) {
      // Dilewati: lingkaran berongga + strip datar.
      p
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = onStage.withValues(alpha: 0.45);
      canvas.drawCircle(c, r, p);
      p.strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(c.dx - r * 0.36, c.dy), Offset(c.dx + r * 0.36, c.dy), p);
    } else if (active) {
      // Aktif sekarang: ikon kilau AI Tampt (bintang 4 sudut) dengan halo mint.
      p
        ..style = PaintingStyle.fill
        ..color = halo.withValues(alpha: 0.45);
      canvas.drawCircle(c, r + 2.5, p);

      final s = r * 0.92;
      final star = Path()
        ..moveTo(c.dx, c.dy - s)
        ..quadraticBezierTo(c.dx + s * 0.18, c.dy - s * 0.18, c.dx + s, c.dy)
        ..quadraticBezierTo(c.dx + s * 0.18, c.dy + s * 0.18, c.dx, c.dy + s)
        ..quadraticBezierTo(c.dx - s * 0.18, c.dy + s * 0.18, c.dx - s, c.dy)
        ..quadraticBezierTo(c.dx - s * 0.18, c.dy - s * 0.18, c.dx, c.dy - s)
        ..close();
      p.color = accent;
      canvas.drawPath(star, p);
    } else {
      // Berikutnya: lingkaran tipis + titik tengah redup.
      p
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..color = onStage.withValues(alpha: 0.32);
      canvas.drawCircle(c, r, p);
      p
        ..style = PaintingStyle.fill
        ..color = onStage.withValues(alpha: 0.25);
      canvas.drawCircle(c, r * 0.36, p);
    }
  }

  @override
  bool shouldRepaint(_StepperNodePainter old) =>
      old.done != done ||
      old.active != active ||
      old.skipped != skipped ||
      old.accent != accent ||
      old.onStage != onStage;
}
