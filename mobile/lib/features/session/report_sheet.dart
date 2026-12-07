import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../app_services.dart';
import '../../core/a11y.dart';
import '../../core/theme/tampt_colors.dart';
import '../../core/theme/tampt_type.dart';
import '../../core/widgets/controls.dart';
import '../../data/api/compose_api.dart';
import '../../data/models.dart';

Future<void> showReportSheet(BuildContext context, Session session) {
  final services = context.read<AppServices>();
  final question = session.status == SessionStatus.clarifying;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: false,
    enableDrag: false,
    showDragHandle: false,
    builder: (_) => _ReportSheet(
      services: services,
      sessionId: session.id,
      question: question,
      outputRef: question ? session.pendingQuestion!.outputRef : session.generatedResult!.outputRef,
      original: question ? session.pendingQuestion!.text : session.generatedResult!.prompt,
    ),
  );
}

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({
    required this.services,
    required this.sessionId,
    required this.question,
    required this.outputRef,
    required this.original,
  });

  final AppServices services;
  final String sessionId;
  final bool question;
  final String? outputRef;
  final String original;

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

enum _Step { reason, review, sending, failed, receipt }

class _ReportSheetState extends State<_ReportSheet> {
  final _clientReportId = const Uuid().v4();
  _Step _step = _Step.reason;
  ReportReason? _reason;
  bool _includeExcerpt = false;
  String? _reportId;
  bool _saveFailed = false;

  String? get _excerpt => _includeExcerpt ? widget.original : null;

  Future<void> _send() async {
    if (_step == _Step.sending) return;
    setState(() => _step = _Step.sending);
    // Jika server sudah memberi tanda terima, ulangi penyimpanan lokal saja.
    try {
      _reportId ??= await widget.services.api.report(
        clientReportId: _clientReportId,
        outputRef: widget.outputRef!,
        outputKind: widget.question ? 'question' : 'result',
        reason: _reason!,
        excerpt: _excerpt,
      );
    } catch (_) {
      if (mounted) setState(() => _step = _Step.failed);
      return;
    }
    try {
      await widget.services.sessions.patch(widget.sessionId, {'last_report_id': _reportId});
      _saveFailed = false;
    } catch (_) {
      _saveFailed = true;
    }
    if (mounted) {
      final firstReceipt = _step != _Step.receipt;
      setState(() => _step = _Step.receipt);
      if (firstReceipt && _reportId != null) {
        announceOnce(context, 'Laporan terkirim. Nomor referensi $_reportId.');
      }
    }
  }

  void _close() => Navigator.pop(context);

  @override
  Widget build(BuildContext context) {
    final tc = context.tc;
    final busy = _step == _Step.sending;
    final hasRef = widget.outputRef?.trim().isNotEmpty ?? false;
    final kind = widget.question ? 'Pertanyaan' : 'Hasil prompt';
    final support = TamptType.support.copyWith(color: tc.textSecondary);
    final List<Widget> content;
    final Widget actions;
    final String title;

    if (!hasRef) {
      title = 'Laporkan';
      content = [
        Text(
          'Keluaran lama ini belum memiliki referensi. Laporan untuk keluaran ini tidak bisa dikirim.',
          style: support,
        ),
      ];
      actions = PrimaryButton(label: 'Kembali', onPressed: _close);
    } else if (_step == _Step.reason) {
      title = 'Laporkan';
      content = [
        Text('Pilih alasan yang paling sesuai untuk ${kind.toLowerCase()} ini.', style: support),
        const SizedBox(height: 8),
        for (final reason in ReportReason.values)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: ChoiceSlab(
              label: reason.label,
              leadingIcon: switch (reason) {
                ReportReason.irrelevant => Symbols.fact_check_rounded,
                ReportReason.inaccurate => Symbols.rule_rounded,
                ReportReason.offensive => Symbols.report_rounded,
                ReportReason.harmful => Symbols.warning_rounded,
                ReportReason.personalInfo => Symbols.privacy_tip_rounded,
                ReportReason.other => Symbols.more_horiz_rounded,
              },
              selected: _reason == reason,
              onTap: () => setState(() => _reason = reason),
            ),
          ),
      ];
      actions = _actions(
        'Batal',
        _close,
        'Lanjut',
        _reason == null ? null : () => setState(() => _step = _Step.review),
      );
    } else if (_reportId != null) {
      title = 'Laporan terkirim';
      content = [
        Text(
          'Laporan terkirim. Nomor referensi $_reportId.',
          style: TamptType.bodyDefault.copyWith(color: tc.textSecondary),
        ),
        const SizedBox(height: 16),
        _panel([
          Row(
            children: [
              Expanded(
                child: Text(_reportId!, style: TamptType.data.copyWith(color: tc.textPrimary)),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Text('Nomor referensi', textAlign: TextAlign.end, style: support),
              ),
            ],
          ),
        ], vertical: 12),
        if (_saveFailed) ...[
          const SizedBox(height: 12),
          Text('Nomor referensi belum tersimpan di HP ini.', style: support),
          SubtleTextButton(label: 'Coba simpan lagi', onPressed: busy ? null : _send),
        ],
      ];
      actions = PrimaryButton(label: 'Kembali', onPressed: busy ? null : _close);
    } else {
      final failed = _step == _Step.failed;
      title = 'Yang akan dikirim';
      content = [
        if (failed)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: tc.feedbackErrorTint,
              borderRadius: BorderRadius.circular(TamptRadius.field),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Symbols.error_rounded, size: 20, color: tc.feedbackError),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Laporan belum terkirim. Coba lagi saat koneksi tersedia.',
                    style: TamptType.support.copyWith(color: tc.textPrimary),
                  ),
                ),
              ],
            ),
          )
        else
          Text('Hanya informasi di bawah yang dikirim ke peninjau keamanan.', style: support),
        const SizedBox(height: 16),
        _panel([
          _detail('Alasan', _reason!.label),
          const Divider(),
          _detail('Jenis keluaran', kind),
          const Divider(),
          _detail('Referensi keluaran', widget.outputRef!, mono: true),
        ]),
        const SizedBox(height: 16),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: CircleAvatar(
            radius: 18,
            backgroundColor: tc.surfaceSunken,
            child: Icon(Symbols.description_rounded, size: 20, color: tc.accentStrong),
          ),
          title: Text('Sertakan cuplikan teks', style: TamptType.bodyDefault.copyWith(color: tc.textPrimary)),
          value: _includeExcerpt,
          onChanged: _step == _Step.review ? (value) => setState(() => _includeExcerpt = value) : null,
        ),
        const Divider(),
        const SizedBox(height: 16),
        Text(
          'Mati secara bawaan. Peninjau hanya melihat cuplikan jika kamu menyalakannya. '
          'Cuplikan memakai teks asli dari AI.',
          style: support,
        ),
        if (_excerpt case final text?) ...[
          const SizedBox(height: 12),
          _panel([Text(text, style: TamptType.bodyPaper.copyWith(color: tc.textPrimary))]),
        ],
      ];
      actions = switch (_step) {
        _Step.sending => _actions('Kembali', null, 'Mengirim…', null, busy: true),
        _Step.failed => _actions('Batal', _close, 'Coba lagi', _send),
        _ => _actions('Kembali', () => setState(() => _step = _Step.reason), 'Kirim laporan', _send),
      };
    }

    return PopScope(
      canPop: !busy,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(color: tc.borderControl, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 20),
              Flexible(
                child: SingleChildScrollView(
                  key: ValueKey(title),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_reportId != null) ...[
                        Align(
                          alignment: Alignment.centerLeft,
                          child: CircleAvatar(
                            radius: 24,
                            backgroundColor: tc.accentTint,
                            child: Icon(Symbols.check_circle_rounded, color: tc.accentStrong),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      Semantics(
                        header: true,
                        liveRegion: true,
                        child: Text(title, style: TamptType.titleSheet.copyWith(color: tc.textPrimary)),
                      ),
                      const SizedBox(height: 8),
                      ...content,
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              actions,
            ],
          ),
        ),
      ),
    );
  }

  Widget _actions(String back, VoidCallback? onBack, String next, VoidCallback? onNext, {bool busy = false}) =>
      Row(
        children: [
          Expanded(
            child: SubtleTextButton(label: back, onPressed: onBack),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: PrimaryButton(label: next, busy: busy, onPressed: onNext),
          ),
        ],
      );

  Widget _panel(List<Widget> children, {double vertical = 8}) => Container(
    padding: EdgeInsets.symmetric(horizontal: 16, vertical: vertical),
    decoration: BoxDecoration(
      color: context.tc.surfaceSunken,
      borderRadius: BorderRadius.circular(TamptRadius.field),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
  );

  Widget _detail(String label, String value, {bool mono = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      children: [
        Expanded(
          flex: 2,
          child: Text(label, style: TamptType.support.copyWith(color: context.tc.textSecondary)),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 3,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: (mono ? TamptType.data : TamptType.labelOption).copyWith(color: context.tc.textPrimary),
          ),
        ),
      ],
    ),
  );
}
