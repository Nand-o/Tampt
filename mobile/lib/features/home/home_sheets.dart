import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../core/theme/tampt_colors.dart';
import '../../core/theme/tampt_type.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/controls.dart';
import '../../data/models.dart';

const purposeSubtitles = {
  Purpose.auto: 'Tampt memilih jalur yang paling cocok',
  Purpose.learning: 'Materi, tingkat paham, bentuk latihan',
  Purpose.writing: 'Audiens, pesan, nada',
  Purpose.coding: 'Konteks kode, masalah, batas perubahan',
};

/// CFG-01 · Sheet tujuan.
Future<Purpose?> showPurposeSheet(BuildContext context, Purpose current) {
  return showTamptSheet<Purpose>(
    context,
    title: 'Pilih tujuan',
    builder: (ctx) => Column(
      children: [
        for (final p in Purpose.values) ...[
          ChoiceSlab(
            label: p.label,
            subtitle: purposeSubtitles[p],
            selected: p == current,
            leading: PurposeGlyph(
              GlyphKind.forPurpose(p),
              size: 36,
              background: p == current ? ctx.tc.surfaceOnSelectedWell : ctx.tc.surfaceRaised,
              color: p == current ? ctx.tc.selectedCheck : null,
            ),
            onTap: () => Navigator.pop(ctx, p),
          ),
          const SizedBox(height: 8),
        ],
      ],
    ),
  );
}

/// CFG-02 · Sheet kedalaman. Mengubah kedalaman tidak menjalankan permintaan.
Future<Depth?> showDepthSheet(BuildContext context, Depth current, {String? note}) {
  return showTamptSheet<Depth>(
    context,
    title: 'Kedalaman pertanyaan',
    description: note ?? 'Mengubah kedalaman mengatur batas pertanyaan tanpa menjalankan permintaan.',
    builder: (ctx) => Column(
      children: [
        for (final d in Depth.values) ...[
          ChoiceSlab(
            label: d.label,
            subtitle: 'Hingga ${d.limit} pertanyaan${d == Depth.balanced ? ' · bawaan' : ''}',
            selected: d == current,
            leading: DepthDots(count: d.limit, selected: d == current),
            onTap: () => Navigator.pop(ctx, d),
          ),
          const SizedBox(height: 8),
        ],
      ],
    ),
  );
}

/// Pil kecil berisi 1/3/5 titik sebagai penanda kedalaman.
class DepthDots extends StatelessWidget {
  const DepthDots({super.key, required this.count, this.selected = false});
  final int count;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    final dot = selected ? c.selectedCheck : c.accentStrong;
    return Container(
      width: 64,
      height: 32,
      decoration: BoxDecoration(
        color: selected ? c.surfaceOnSelectedWell : c.surfaceRaised,
        borderRadius: BorderRadius.circular(999),
      ),
      alignment: Alignment.center,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < count; i++)
            Container(
              width: 5,
              height: 5,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
            ),
        ],
      ),
    );
  }
}

/// DATA-01 · Pemberitahuan sebelum panggilan model pertama. Mengembalikan true bila dilanjutkan.
Future<bool> showDataNoticeSheet(BuildContext context, {VoidCallback? onOpenPolicy}) async {
  final ok = await showTamptSheet<bool>(
    context,
    title: 'Sebelum menyusun',
    builder: (ctx) {
      final c = ctx.tc;
      Widget card(IconData icon, String title, String body) => Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: c.surfaceSunken, borderRadius: BorderRadius.circular(TamptRadius.slab)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: c.surfaceRaised, shape: BoxShape.circle),
                child: Icon(icon, size: 19, color: c.accentStrong),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: TamptType.labelButton.copyWith(color: c.textPrimary)),
                  const SizedBox(height: 4),
                  Text(body, style: TamptType.support.copyWith(color: c.textSecondary)),
                ]),
              ),
            ]),
          );
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        card(Symbols.cloud_upload_rounded, 'Yang dikirim',
            'Teks idemu dan jawabanmu dikirim untuk diproses AI. Hindari data pribadi, rahasia, atau materi yang tidak boleh dibagikan.'),
        const SizedBox(height: 10),
        card(Symbols.smartphone_rounded, 'Yang tetap di HP ini',
            'Draf, riwayat, dan hasil tetap di HP ini dan bisa dibuka tanpa internet.'),
        if (onOpenPolicy != null || AppConfig.privacyPolicyUrl.isNotEmpty) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onOpenPolicy,
              style: TextButton.styleFrom(foregroundColor: c.accentStrong, padding: EdgeInsets.zero),
              icon: const Icon(Symbols.open_in_new_rounded, size: 18),
              iconAlignment: IconAlignment.end,
              label: Text('Baca kebijakan privasi', style: TamptType.labelButton),
            ),
          ),
        ],
        const SizedBox(height: 16),
        PrimaryButton(label: 'Lanjutkan', onPressed: () => Navigator.pop(ctx, true)),
        const SizedBox(height: 4),
        Center(child: SubtleTextButton(label: 'Nanti saja', onPressed: () => Navigator.pop(ctx, false))),
      ]);
    },
  );
  return ok ?? false;
}
