import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app_services.dart';
import '../../core/config.dart';
import '../../core/text_limits.dart';
import '../../core/theme/tampt_colors.dart';
import '../../core/theme/tampt_type.dart';
import '../../core/widgets/controls.dart';
import '../../data/models.dart';
import '../home/home_sheets.dart';
import 'clarify_view.dart';
import 'report_sheet.dart';
import 'result_view.dart';
import 'revision_view.dart';
import 'session_controller.dart';
import 'status_views.dart';

class SessionScreen extends StatelessWidget {
  const SessionScreen({super.key, required this.sessionId, this.autoStart = false});
  final String sessionId;

  /// true bila baru dibuat dari beranda: langsung kirim aksi pertama.
  final bool autoStart;

  @override
  Widget build(BuildContext context) {
    final services = context.read<AppServices>();
    return ChangeNotifierProvider(
      key: ValueKey(sessionId),
      create: (_) {
        final c = SessionController(repository: services.sessions, api: services.api, clock: services.clock);
        c.load(sessionId).then((s) {
          if (autoStart && s != null && s.status == SessionStatus.draft && services.settings.noticeAccepted) {
            c.resume();
          }
        });
        return c;
      },
      child: _SessionBody(sessionId: sessionId),
    );
  }
}

class _SessionBody extends StatefulWidget {
  const _SessionBody({required this.sessionId});
  final String sessionId;

  @override
  State<_SessionBody> createState() => _SessionBodyState();
}

class _SessionBodyState extends State<_SessionBody> {
  bool _checkingNotice = false;

  void _back(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  Future<void> _runWithNotice(Future<void> Function() action) async {
    if (_checkingNotice) return;
    _checkingNotice = true;
    try {
      if (!await ensureDataNoticeAccepted(context)) return;
    } finally {
      _checkingNotice = false;
    }
    if (!mounted) return;
    await action();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<SessionController>();
    final s = c.session;
    final tc = context.tc;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    Widget body;
    if (c.loading) {
      body = const Center(child: CircularProgressIndicator(semanticsLabel: 'Memuat sesi'));
    } else if (c.storageFailed) {
      body = SessionRecoveryView(
        title: 'Gangguan penyimpanan',
        message: s == null ? 'Sesi belum bisa dibuka dari HP ini.' : 'Draf belum bisa disimpan di HP ini.',
        actionLabel: 'Coba lagi',
        onAction: s == null ? () => c.load(widget.sessionId) : () => _runWithNotice(c.resume),
        onBack: () => _back(context),
      );
    } else if (s == null) {
      body = SessionRecoveryView(
        title: 'Sesi tidak ditemukan.',
        message: 'Sesi ini mungkin sudah dihapus dari HP ini.',
        actionLabel: 'Ke Riwayat',
        onAction: () => context.go('/history'),
        onBack: () => _back(context),
      );
    } else if (c.busy) {
      final composing = c.busyIntent == ComposeIntent.finalize || s.turns.length + 1 >= s.depth.limit;
      body = WaitingView(composing: composing, onBack: () => _back(context));
    } else if (c.error != null) {
      body = ErrorView(
        error: c.error!,
        errorAt: c.errorAt,
        onBack: () => _back(context),
        onRetry: () => _runWithNotice(c.resume),
        onEditInput: () => _editIdea(context, c),
        onHelp: () => context.push('/settings/privacy'),
        onOpenHistory: () => context.push('/history'),
      );
    } else if (s.pendingAction != null) {
      body = SessionRecoveryView(
        title: 'Penyusunan terakhir belum selesai.',
        message: 'Idemu dan jawaban yang tersimpan akan dipakai saat kamu mencoba lagi.',
        localNote: 'Idemu, jawaban, dan pengaturan tetap tersimpan di HP ini.',
        actionLabel: 'Coba lagi',
        onAction: () => _runWithNotice(c.resume),
        onLater: () => _back(context),
        onBack: () => _back(context),
      );
    } else if (s.status == SessionStatus.completed && s.generatedResult != null) {
      body = ResultView(
        key: ValueKey('result-${s.revision}-${s.generatedResult!.outputRef}'),
        controller: c,
        onBack: () => _back(context),
        onMore: () => _resultMenu(context, c),
        keyboardOpen: keyboardOpen,
      );
    } else if (s.status == SessionStatus.clarifying && s.pendingQuestion != null) {
      body = ClarifyView(
        controller: c,
        onBack: () => _back(context),
        onMore: () => _clarifyMenu(context, c),
        onEditIdea: () => _editIdea(context, c),
        onAnswer: (answer) => _runWithNotice(() => c.answer(answer)),
        onSkip: () => _runWithNotice(c.skip),
        onFinalizeNow: () => _runWithNotice(c.finalizeNow),
        keyboardOpen: keyboardOpen,
      );
    } else {
      body = DraftView(
        session: s,
        onBack: () => _back(context),
        onContinue: () => _runWithNotice(c.resume),
        onEdit: () => _editIdea(context, c),
      );
    }
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: tc.surfaceCanvas,
        // Hasil dan aksi Salin tampil sejak frame pertama. Titik Susun
        // menjalankan animasi pendaratannya sendiri di dalam ResultView.
        body: body is ResultView
            ? body
            : AnimatedSwitcher(duration: const Duration(milliseconds: 220), child: body),
      ),
    );
  }

  /// CL-06 · Menu lainnya.
  Future<void> _clarifyMenu(BuildContext context, SessionController c) async {
    final s = c.session!;
    final action = await showTamptSheet<String>(
      context,
      title: 'Opsi sesi',
      builder: (ctx) => Column(children: [
        ChoiceSlab(
          label: 'Tinjau jawabanmu',
          leadingIcon: Symbols.history_edu_rounded,
          onTap: () => Navigator.pop(ctx, 'review'),
        ),
        const SizedBox(height: 8),
        ChoiceSlab(
          label: 'Ubah kedalaman',
          subtitle: 'Saat ini ${s.depth.label} · hingga ${s.depth.limit} pertanyaan',
          leadingIcon: Symbols.tune_rounded,
          onTap: () => Navigator.pop(ctx, 'depth'),
        ),
        const SizedBox(height: 8),
        ChoiceSlab(
          label: 'Ubah ide atau tujuan',
          subtitle: 'Klarifikasi dimulai ulang dari ide yang baru',
          leadingIcon: Symbols.history_edu_rounded,
          onTap: () => Navigator.pop(ctx, 'idea'),
        ),
        const SizedBox(height: 8),
        ChoiceSlab(
          label: 'Laporkan pertanyaan ini',
          leadingIcon: Symbols.flag_rounded,
          onTap: () => Navigator.pop(ctx, 'report'),
        ),
      ]),
    );
    if (!context.mounted) return;
    switch (action) {
      case 'review':
        await _review(context, c);
      case 'depth':
        final d = await showDepthSheet(
          context,
          s.depth,
          note: 'Jawabanmu tetap dipakai. Batas baru berlaku pada aksi berikutnya.',
        );
        if (d != null && d != s.depth) {
          await c.setDepth(d);
          if (context.mounted && c.visibleQuestionCount >= d.limit) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Batas ${d.label} tercapai. Jawab pertanyaan ini untuk menyusun hasil.')),
            );
          }
        }
      case 'idea':
        await _editIdea(context, c);
      case 'report':
        await showReportSheet(context, s);
    }
  }

  Future<void> _resultMenu(BuildContext context, SessionController c) async {
    final s = c.session!;
    final action = await showTamptSheet<String>(
      context,
      title: 'Opsi hasil',
      builder: (ctx) => Column(children: [
        ChoiceSlab(
          label: 'Perbaiki konteks',
          leadingIcon: Symbols.history_edu_rounded,
          onTap: () => Navigator.pop(ctx, 'review'),
        ),
        const SizedBox(height: 8),
        ChoiceSlab(
          label: 'Laporkan hasil',
          leadingIcon: Symbols.flag_rounded,
          onTap: () => Navigator.pop(ctx, 'report'),
        ),
        const SizedBox(height: 8),
        ChoiceSlab(
          label: 'Mulai sesi baru',
          subtitle: 'Hasil ini tetap tersimpan di Riwayat',
          leadingIcon: Symbols.add_rounded,
          onTap: () => Navigator.pop(ctx, 'new'),
        ),
      ]),
    );
    if (!context.mounted) return;
    if (action == 'new') {
      context.go('/');
    } else if (action == 'review') {
      await _review(context, c);
    } else if (action == 'report') {
      await showReportSheet(context, s);
    }
  }

  Future<void> _review(BuildContext context, SessionController c) async {
    final s = c.session;
    if (s == null || c.busy) return;
    await Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => RevisionReviewView(
        session: s,
        onEditIdea: (reviewContext) => _editIdea(reviewContext, c),
        onSave: c.reviseAnswer,
      ),
    ));
  }

  /// REV-03 · Ubah ide atau tujuan. Turn turunan dibuang setelah konfirmasi.
  Future<bool> _editIdea(BuildContext context, SessionController c) async {
    final s = c.session;
    if (s == null || c.busy) return false;
    final hasContext = s.turns.isNotEmpty || s.generatedResult != null;
    final draft = await showTamptSheet<({String input, Purpose purpose})>(
      context,
      title: 'Ubah ide atau tujuan',
      description: hasContext
          ? (s.isEdited
              ? 'Jawaban sebelumnya dan hasil yang sudah kamu edit akan diganti oleh klarifikasi baru.'
              : 'Jawaban sebelumnya akan dihapus dan klarifikasi dimulai ulang.')
          : null,
      builder: (_) => _EditIdeaSheetBody(
        initialInput: s.initialInput,
        initialPurpose: s.purpose,
        hasContext: hasContext,
      ),
    );
    if (draft == null || !context.mounted) return false;
    final revised = await c.reviseInput(input: draft.input, purpose: draft.purpose);
    if (!revised && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Perubahan belum tersimpan. Coba lagi.')));
    }
    return revised;
  }
}

class _EditIdeaSheetBody extends StatefulWidget {
  const _EditIdeaSheetBody({
    required this.initialInput,
    required this.initialPurpose,
    required this.hasContext,
  });

  final String initialInput;
  final Purpose initialPurpose;
  final bool hasContext;

  @override
  State<_EditIdeaSheetBody> createState() => _EditIdeaSheetBodyState();
}

class _EditIdeaSheetBodyState extends State<_EditIdeaSheetBody> {
  late final TextEditingController _text = TextEditingController(text: widget.initialInput);
  late Purpose _purpose = widget.initialPurpose;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tc = context.tc;
    final len = countChars(_text.text.trim());
    final invalid = len == 0 || len > AppConfig.maxInputChars;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        decoration: BoxDecoration(color: tc.surfaceSunken, borderRadius: BorderRadius.circular(TamptRadius.slab)),
        child: Column(children: [
          TextField(
            controller: _text,
            minLines: 3,
            maxLines: 6,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            style: TamptType.bodyDefault.copyWith(color: tc.textPrimary),
            decoration: const InputDecoration.collapsed(hintText: 'Tulis idemu'),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              '${formatCount(len)}/${formatCount(AppConfig.maxInputChars)}',
              style: TamptType.data.copyWith(
                color: len > AppConfig.maxInputChars ? tc.feedbackError : tc.textTertiary,
              ),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final p in Purpose.values)
          ChoiceChip(
            label: Text(p.label),
            selected: p == _purpose,
            onSelected: (_) => setState(() => _purpose = p),
            showCheckmark: false,
            labelStyle: TamptType.support.copyWith(color: p == _purpose ? tc.selectedOnFill : tc.textPrimary),
            selectedColor: tc.selectedFill,
            backgroundColor: tc.surfaceSunken,
            side: BorderSide.none,
            shape: const StadiumBorder(),
          ),
      ]),
      const SizedBox(height: 16),
      PrimaryButton(
        label: widget.hasContext ? 'Mulai ulang klarifikasi' : 'Simpan',
        onPressed: invalid ? null : () => Navigator.pop(context, (input: _text.text, purpose: _purpose)),
      ),
      Center(child: SubtleTextButton(label: 'Batal', onPressed: () => Navigator.pop(context))),
    ]);
  }
}
