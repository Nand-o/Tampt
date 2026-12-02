import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../theme/tampt_colors.dart';
import '../theme/tampt_type.dart';

/// Brand/LogoMark: speech-squircle berisi titik ide → dua baris → caret mint.
class LogoMark extends StatelessWidget {
  const LogoMark({super.key, this.size = 32, this.onStage = true});
  final double size;
  final bool onStage;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
        !onStage
            ? 'assets/brand/logomark_on_canvas.svg'
            : size <= 40
                ? 'assets/brand/logomark_on_stage_32.svg'
                : 'assets/brand/logomark_on_stage.svg',
        width: size,
        height: size,
        excludeFromSemantics: true,
      );
}

/// Brand/LogoLockup: LogoMark 32 dp + wordmark "Tampt" (IBM Plex Mono SemiBold 20, T pertama Bold).
class LogoLockup extends StatelessWidget {
  const LogoLockup({super.key, this.onStage = true});
  final bool onStage;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    return Semantics(
      label: 'Tampt',
      header: true,
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            LogoMark(size: 32, onStage: onStage),
            const SizedBox(width: 10),
            Text.rich(
              TextSpan(children: [
                TextSpan(text: 'T', style: TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(text: 'ampt'),
              ]),
              style: TamptType.wordmark.copyWith(color: onStage ? c.textOnStage : c.textPrimary),
            ),
          ],
        ),
      ),
    );
  }
}

/// Glyph yang dipakai untuk tujuan efektif atau pilihan tujuan.
enum GlyphKind {
  auto('glyph_auto'),
  learning('glyph_learning'),
  writing('glyph_writing'),
  coding('glyph_coding'),
  general('glyph_general');

  const GlyphKind(this.asset);
  final String asset;

  static GlyphKind forPurpose(Purpose p) => switch (p) {
        Purpose.auto => auto,
        Purpose.learning => learning,
        Purpose.writing => writing,
        Purpose.coding => coding,
      };

  static GlyphKind forResolved(ResolvedPurpose? p) => switch (p) {
        ResolvedPurpose.learning => learning,
        ResolvedPurpose.writing => writing,
        ResolvedPurpose.coding => coding,
        ResolvedPurpose.general => general,
        null => auto,
      };
}

/// Brand/PurposeGlyph: emblem geometris 28 dp di lingkaran accent-tint.
class PurposeGlyph extends StatelessWidget {
  const PurposeGlyph(this.kind, {super.key, this.size = 28, this.background, this.color});
  final GlyphKind kind;
  final double size;
  final Color? background;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: background ?? c.accentTint, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: SvgPicture.asset(
        'assets/brand/${kind.asset}.svg',
        width: size * 16 / 28,
        height: size * 16 / 28,
        colorFilter: ColorFilter.mode(color ?? c.accentStrong, BlendMode.srcIn),
        excludeFromSemantics: true,
      ),
    );
  }
}
