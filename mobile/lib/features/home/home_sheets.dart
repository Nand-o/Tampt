import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app_services.dart';
import '../../core/config.dart';
import '../../core/theme/tampt_colors.dart';
import '../../core/theme/tampt_type.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/controls.dart';
import '../../data/models.dart';
import '../../data/settings_store.dart';
import '../settings/privacy_help_screen.dart';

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

/// Pastikan versi pemberitahuan data terbaru sudah disetujui sebelum panggilan compose (UC-12).
Future<bool> ensureDataNoticeAccepted(BuildContext context) async {
  final settings = context.read<SettingsStore>();
  if (settings.noticeAccepted) return true;
  final ok = await showDataNoticeSheet(context);
  if (!ok || !context.mounted) return false;
  await settings.acceptNotice();
  return true;
}

/// DATA-01 · Pemberitahuan sebelum panggilan model pertama. Mengembalikan true bila dilanjutkan.
Future<bool> showDataNoticeSheet(BuildContext context, {VoidCallback? onOpenPolicy}) async {
  final services = context.read<AppServices>();
  final ok = await showTamptSheet<bool>(
    context,
    title: 'Sebelum menyusun',
    builder: (ctx) => _DataNoticeBody(services: services, onOpenPolicy: onOpenPolicy),
  );
  return ok ?? false;
}

class _DataNoticeBody extends StatefulWidget {
  const _DataNoticeBody({required this.services, this.onOpenPolicy});
  final AppServices services;
  final VoidCallback? onOpenPolicy;

  @override
  State<_DataNoticeBody> createState() => _DataNoticeBodyState();
}

class _DataNoticeBodyState extends State<_DataNoticeBody> {
  bool _opening = false;
  bool _launchFailed = false;
  bool _showUnavailable = false;
  bool _copied = false;
  String? _copyError;

  Future<void> _openPolicy(ExternalEndpoint policy) async {
    if (widget.onOpenPolicy != null) {
      widget.onOpenPolicy!();
      return;
    }
    if (_opening) return;
    if (!policy.isAvailable) {
      setState(() {
        _showUnavailable = true;
        _launchFailed = false;
        _copyError = null;
      });
      return;
    }
    setState(() {
      _opening = true;
      _showUnavailable = false;
      _copyError = null;
    });
    final opened = await widget.services.linkLauncher.open(policy.uri!);
    if (!mounted) return;
    setState(() {
      _opening = false;
      _launchFailed = !opened;
      if (opened) _copied = false;
    });
  }

  Future<void> _copyAddress(String address) async {
    setState(() => _copyError = null);
    try {
      await Clipboard.setData(ClipboardData(text: address));
    } catch (_) {
      if (mounted) setState(() => _copyError = 'Alamat belum tersalin. Coba lagi.');
      return;
    }
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    final policy = widget.services.links.privacyPolicy;

    Widget card(IconData icon, String title, String body) => Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: c.surfaceSunken, borderRadius: BorderRadius.circular(TamptRadius.slab)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: c.accentTint, shape: BoxShape.circle),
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

    final statusNote = widget.onOpenPolicy == null
        ? switch (policy.status) {
            LinkStatus.configured => null,
            LinkStatus.debugPlaceholder => 'Placeholder uji (debug)',
            LinkStatus.unavailable => 'Belum tersedia',
          }
        : null;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      card(
        Symbols.cloud_upload_rounded,
        'Yang dikirim',
        'Teks idemu dan jawabanmu dikirim ke server Tampt saat menyusun. Pada lingkungan Gemini, '
            'konteks diteruskan ke model Gemini. Hindari data pribadi atau rahasia.',
      ),
      const SizedBox(height: 10),
      card(
        Symbols.smartphone_rounded,
        'Yang tetap di HP ini',
        'Draf, riwayat, dan hasil tetap di HP ini dan bisa dibuka tanpa internet.',
      ),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: _opening ? null : () => _openPolicy(policy),
          style: TextButton.styleFrom(
            minimumSize: const Size(48, 48),
            foregroundColor: c.accentStrong,
            padding: const EdgeInsets.only(right: 8),
          ),
          icon: const Icon(Symbols.open_in_new_rounded, size: 18),
          iconAlignment: IconAlignment.end,
          label: Text('Baca kebijakan privasi', style: TamptType.labelButton),
        ),
      ),
      if (statusNote != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(statusNote, style: TamptType.support.copyWith(color: c.textTertiary)),
        ),
      if (_launchFailed && policy.isAvailable) ...[
        const SizedBox(height: 8),
        ExternalLinkFallbackPanel(
          message: 'Tautan kebijakan privasi belum bisa dibuka. Salin alamat di bawah atau baca ringkasan '
              'di Pengaturan.',
          endpoint: policy,
          copied: _copied,
          copyError: _copyError,
          onCopy: () => _copyAddress(policy.address!),
          onRetry: _opening ? null : () => _openPolicy(policy),
        ),
      ],
      if (_showUnavailable) ...[
        const SizedBox(height: 8),
        Semantics(
          liveRegion: true,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: c.feedbackAttentionTint,
              borderRadius: BorderRadius.circular(TamptRadius.field),
            ),
            child: Text(
              'Tautan kebijakan privasi belum tersedia pada build ini. Ringkasan kebijakan tetap bisa dibaca '
              'di Pengaturan, bagian Privasi & bantuan.',
              style: TamptType.support.copyWith(color: c.textPrimary),
            ),
          ),
        ),
      ],
      const SizedBox(height: 16),
      PrimaryButton(label: 'Lanjutkan', onPressed: () => Navigator.pop(context, true)),
      const SizedBox(height: 4),
      Center(child: SubtleTextButton(label: 'Nanti saja', onPressed: () => Navigator.pop(context, false))),
    ]);
  }
}
