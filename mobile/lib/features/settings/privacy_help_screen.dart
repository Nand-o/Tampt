import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app_services.dart';
import '../../core/config.dart';
import '../../core/theme/tampt_colors.dart';
import '../../core/theme/tampt_type.dart';
import '../history/history_screen.dart';

enum _HelpTarget { privacy, support }

/// SET-04 · Privasi & bantuan: ringkasan alur data lokal, tautan kebijakan, kontak dukungan, dan fallback salin.
class PrivacyHelpScreen extends StatefulWidget {
  const PrivacyHelpScreen({super.key});

  @override
  State<PrivacyHelpScreen> createState() => _PrivacyHelpScreenState();
}

class _PrivacyHelpScreenState extends State<PrivacyHelpScreen> {
  final _feedbackKey = GlobalKey();
  _HelpTarget? _failedTarget;
  _HelpTarget? _unavailableTarget;
  String? _copiedAddress;
  String? _copyError;
  bool _opening = false;

  void _scrollFeedbackIntoView() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _feedbackKey.currentContext;
      if (!mounted || ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  Future<void> _open(_HelpTarget target, ExternalEndpoint endpoint) async {
    if (_opening) return;
    if (!endpoint.isAvailable) {
      setState(() {
        _failedTarget = null;
        _unavailableTarget = target;
        _copiedAddress = null;
        _copyError = null;
      });
      _scrollFeedbackIntoView();
      return;
    }
    setState(() {
      _opening = true;
      _unavailableTarget = null;
      _copyError = null;
    });
    final opened = await context.read<AppServices>().linkLauncher.open(endpoint.uri!);
    if (!mounted) return;
    setState(() {
      _opening = false;
      _failedTarget = opened ? null : target;
      if (opened) _copiedAddress = null;
    });
    if (!opened) _scrollFeedbackIntoView();
  }

  Future<void> _copyAddress(String address, {required bool showSnackBar}) async {
    setState(() => _copyError = null);
    try {
      await Clipboard.setData(ClipboardData(text: address));
    } catch (_) {
      if (!mounted) return;
      setState(() => _copyError = 'Alamat belum tersalin. Coba lagi.');
      if (showSnackBar) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Alamat belum tersalin. Coba lagi.')),
        );
      }
      return;
    }
    if (!mounted) return;
    setState(() => _copiedAddress = address);
    if (showSnackBar) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Alamat disalin.')),
      );
    }
  }

  String _endpointSubtitle(ExternalEndpoint endpoint) => switch (endpoint.status) {
        LinkStatus.configured => endpoint.address!,
        LinkStatus.debugPlaceholder => 'Placeholder uji (debug) · ${endpoint.address!}',
        LinkStatus.unavailable => 'Belum tersedia',
      };

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    final links = context.read<AppServices>().links;
    final failedEndpoint = switch (_failedTarget) {
      _HelpTarget.privacy => links.privacyPolicy,
      _HelpTarget.support => links.supportEmail,
      null => null,
    };

    final dark = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: c.surfaceCanvas,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            const ScreenHeader(title: 'Privasi & bantuan'),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _SummaryCard(
                    icon: Symbols.smartphone_rounded,
                    title: 'Data lokal di perangkat',
                    body: 'Draf, jawaban, riwayat, dan hasil edit disimpan di HP ini tanpa akun, '
                        'bisa dibuka offline, dan dapat dihapus di Pengaturan.',
                  ),
                  const SizedBox(height: 10),
                  const _SummaryCard(
                    icon: Symbols.cloud_upload_rounded,
                    title: 'Pemrosesan AI',
                    body: 'Ide dan jawaban dikirim ke server Tampt saat menyusun, lalu diteruskan ke '
                        'model Gemini pada lingkungan Gemini. Log server tidak mencatat isi prompt. '
                        'Hindari data pribadi atau rahasia.',
                  ),
                  const SizedBox(height: 10),
                  const _SummaryCard(
                    icon: Symbols.flag_rounded,
                    title: 'Laporan keluaran',
                    body: 'Laporan menyertakan alasan, jenis, dan referensi keluaran. Cuplikan teks AI asli '
                        'hanya ikut jika kamu nyalakan secara eksplisit. Hapus riwayat di HP tidak menghapus '
                        'laporan terkirim.',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            _LinkRow(
              icon: Symbols.open_in_new_rounded,
              label: 'Baca kebijakan privasi lengkap',
              subtitle: _endpointSubtitle(links.privacyPolicy),
              unavailable: !links.privacyPolicy.isAvailable,
              copyTooltip: 'Salin alamat kebijakan privasi',
              onTap: _opening ? null : () => _open(_HelpTarget.privacy, links.privacyPolicy),
              onCopy: links.privacyPolicy.isAvailable
                  ? () => _copyAddress(links.privacyPolicy.address!, showSnackBar: true)
                  : null,
            ),
            _LinkRow(
              icon: Symbols.mail_rounded,
              label: 'Hubungi dukungan Kelompok 8',
              subtitle: _endpointSubtitle(links.supportEmail),
              unavailable: !links.supportEmail.isAvailable,
              copyTooltip: 'Salin email dukungan',
              onTap: _opening ? null : () => _open(_HelpTarget.support, links.supportEmail),
              onCopy: links.supportEmail.isAvailable
                  ? () => _copyAddress(links.supportEmail.address!, showSnackBar: true)
                  : null,
            ),
            if (_failedTarget != null && failedEndpoint != null && failedEndpoint.isAvailable)
              Padding(
                key: _feedbackKey,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: ExternalLinkFallbackPanel(
                  message: _failedTarget == _HelpTarget.privacy
                      ? 'Tautan kebijakan privasi belum bisa dibuka. Salin alamat di bawah untuk membukanya di '
                          'browser, atau coba lagi saat koneksi tersedia.'
                      : 'Aplikasi email belum bisa dibuka. Salin email dukungan di bawah untuk menghubungi tim.',
                  endpoint: failedEndpoint,
                  copied: _copiedAddress == failedEndpoint.address,
                  copyError: _copyError,
                  onCopy: () => _copyAddress(failedEndpoint.address!, showSnackBar: false),
                  onRetry: _opening ? null : () => _open(_failedTarget!, failedEndpoint),
                ),
              ),
            if (_unavailableTarget != null)
              Padding(
                key: _feedbackKey,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: Semantics(
                  liveRegion: true,
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: c.feedbackAttentionTint,
                      borderRadius: BorderRadius.circular(TamptRadius.field),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Symbols.info_rounded, size: 20, color: c.feedbackAttention),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _unavailableTarget == _HelpTarget.privacy
                                ? 'Tautan kebijakan privasi belum tersedia pada build ini. Ringkasan kebijakan '
                                    'di atas tetap bisa dibaca.'
                                : 'Kontak bantuan belum tersedia pada build ini.',
                            style: TamptType.support.copyWith(color: c.textPrimary),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: c.accentTint,
                  borderRadius: BorderRadius.circular(TamptRadius.field),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Symbols.info_rounded, size: 20, color: c.accentStrong),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Jika tautan tidak bisa dibuka saat offline, ringkasan kebijakan di atas tetap bisa dibaca.',
                        style: TamptType.support.copyWith(color: c.textPrimary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

/// Panel fallback bersama saat tautan eksternal gagal dibuka (dipakai di DATA-01 dan SET-04).
class ExternalLinkFallbackPanel extends StatelessWidget {
  const ExternalLinkFallbackPanel({
    super.key,
    required this.message,
    required this.endpoint,
    required this.copied,
    required this.copyError,
    required this.onCopy,
    this.onRetry,
  });

  final String message;
  final ExternalEndpoint endpoint;
  final bool copied;
  final String? copyError;
  final VoidCallback onCopy;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    final address = endpoint.address!;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: c.feedbackAttentionTint,
          borderRadius: BorderRadius.circular(TamptRadius.field),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Symbols.link_off_rounded, size: 20, color: c.feedbackAttention),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(message, style: TamptType.support.copyWith(color: c.textPrimary)),
                ),
              ],
            ),
            if (endpoint.isPlaceholder) ...[
              const SizedBox(height: 6),
              Text(
                'Placeholder uji (debug), bukan alamat resmi tim.',
                style: TamptType.support.copyWith(color: c.feedbackAttention),
              ),
            ],
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: c.surfaceRaised,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.borderHairline),
              ),
              child: SelectableText(
                address,
                style: TamptType.data.copyWith(color: c.textPrimary),
              ),
            ),
            if (copyError != null) ...[
              const SizedBox(height: 6),
              Text(copyError!, style: TamptType.support.copyWith(color: c.feedbackError)),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                TextButton.icon(
                  onPressed: onCopy,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    foregroundColor: c.accentStrong,
                    textStyle: TamptType.labelButton,
                  ),
                  icon: Icon(copied ? Symbols.check_rounded : Symbols.content_copy_rounded, size: 18),
                  label: Text(copied ? 'Alamat disalin' : 'Salin alamat'),
                ),
                if (onRetry != null)
                  TextButton(
                    onPressed: onRetry,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      foregroundColor: c.textPrimary,
                      textStyle: TamptType.labelButton,
                    ),
                    child: const Text('Coba buka lagi'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.icon, required this.title, required this.body});
  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(TamptRadius.paper),
        border: Border.all(color: c.borderComposer),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: c.accentTint, shape: BoxShape.circle),
            child: Icon(icon, size: 19, color: c.accentStrong),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TamptType.labelOption.copyWith(color: c.textPrimary)),
                const SizedBox(height: 3),
                Text(body, style: TamptType.support.copyWith(color: c.textSecondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.unavailable,
    required this.copyTooltip,
    required this.onTap,
    required this.onCopy,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final bool unavailable;
  final String copyTooltip;
  final VoidCallback? onTap;
  final VoidCallback? onCopy;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.borderHairline))),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(color: c.surfaceSunken, shape: BoxShape.circle),
                        child: Icon(icon, size: 19, color: unavailable ? c.textTertiary : c.accentStrong),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(label, style: TamptType.bodyDefault.copyWith(color: c.textPrimary)),
                              const SizedBox(height: 2),
                              Text(
                                subtitle,
                                style: TamptType.support.copyWith(
                                  color: unavailable ? c.textTertiary : c.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (onCopy == null) ...[
                        const SizedBox(width: 4),
                        Icon(Symbols.chevron_right_rounded, color: c.textSecondary),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (onCopy != null) ...[
            Container(width: 1, height: 24, color: c.borderHairline),
            IconButton(
              tooltip: copyTooltip,
              onPressed: onCopy,
              icon: Icon(Symbols.content_copy_rounded, size: 19, color: c.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}
