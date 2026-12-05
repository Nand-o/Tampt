import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/tampt_colors.dart';
import '../../core/theme/tampt_type.dart';
import '../../core/widgets/controls.dart';

/// Session/Band: band Rimba di Klarifikasi dan Hasil (FocusBar + baris titik).
class SessionBand extends StatelessWidget {
  const SessionBand({
    super.key,
    required this.onBack,
    required this.center,
    required this.bottom,
    this.onMore,
    this.bottomPadding = 20,
  });

  final VoidCallback onBack;
  final Widget center;
  final Widget bottom;
  final VoidCallback? onMore;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    return Container(
      decoration: BoxDecoration(
        color: c.surfaceStage,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(TamptRadius.stage)),
      ),
      padding: EdgeInsets.only(bottom: bottomPadding),
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: [
                    StageIconButton(icon: Symbols.arrow_back_rounded, tooltip: 'Kembali', onPressed: onBack),
                    Expanded(child: Center(child: center)),
                    if (onMore != null)
                      StageIconButton(icon: Symbols.more_vert_rounded, tooltip: 'Opsi sesi', onPressed: onMore)
                    else
                      const SizedBox(width: 48),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 4),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: bottom),
          ],
        ),
      ),
    );
  }
}

/// Status di tengah FocusBar (mis. "Pertanyaan 2 · hingga 3").
class BandStatusText extends StatelessWidget {
  const BandStatusText(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: TamptType.data.copyWith(color: context.tc.textOnStageMuted), overflow: TextOverflow.ellipsis);
}

/// Pil status hasil di band: Siap digunakan / Perlu dilengkapi.
class BandStatusPill extends StatelessWidget {
  const BandStatusPill({super.key, required this.ready});
  final bool ready;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 6, 14, 6),
        decoration: BoxDecoration(
          color: ready ? c.surfaceStagePill : c.feedbackAttentionStagePill,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(ready ? Symbols.check_circle_rounded : Symbols.edit_note_rounded,
              size: 18, color: ready ? c.accentDot : c.feedbackAttentionOnStage),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              ready ? 'Siap digunakan' : 'Perlu dilengkapi',
              overflow: TextOverflow.ellipsis,
              style: TamptType.labelButton.copyWith(color: ready ? c.textOnStage : c.feedbackAttentionOnStage),
            ),
          ),
        ]),
      ),
    );
  }
}
