import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/tampt_colors.dart';
import '../../core/theme/tampt_type.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/titik_susun.dart';
import '../../data/api/compose_api.dart';
import '../../data/models.dart';

/// Kerangka stage besar untuk keadaan Menunggu, Gangguan, dan Draf.
class _StageLayout extends StatelessWidget {
  const _StageLayout({
    required this.onBack,
    required this.dots,
    required this.label,
    required this.message,
    this.body,
    this.actions,
  });

  final VoidCallback onBack;
  final Widget dots;
  final String label;
  final String message;
  final Widget? body;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    final gutter = MediaQuery.sizeOf(context).width <= 360 ? 16.0 : 20.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: c.surfaceStage,
                    borderRadius: const BorderRadius.vertical(bottom: Radius.circular(TamptRadius.stage)),
                  ),
                  child: SafeArea(
                    bottom: false,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 0, 8, 0),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: StageIconButton(icon: Symbols.arrow_back_rounded, tooltip: 'Kembali', onPressed: onBack),
                        ),
                      ),
                      Padding(padding: EdgeInsets.fromLTRB(gutter, 24, gutter, 24), child: SizedBox(height: 144, child: dots)),
                      Padding(
                        padding: EdgeInsets.fromLTRB(gutter, 16, gutter, 32),
                        child: Semantics(
                          liveRegion: true,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(label, style: TamptType.displayStageCompact.copyWith(color: c.textOnStage)),
                            const SizedBox(height: 8),
                            Text(message, style: TamptType.support.copyWith(color: c.textOnStageMuted)),
                          ]),
                        ),
                      ),
                    ]),
                  ),
                ),
                if (body != null) Padding(padding: EdgeInsets.fromLTRB(gutter, 24, gutter, 16), child: body),
              ],
            ),
          ),
        ),
        if (actions != null)
          SafeArea(top: false, child: Padding(padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 8), child: actions)),
      ],
    );
  }
}

/// SYS-01 / SYS-02 · Menunggu.
class WaitingView extends StatelessWidget {
  const WaitingView({super.key, required this.composing, required this.onBack});
  final bool composing;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    return _StageLayout(
      onBack: onBack,
      dots: TitikSusun(
        state: composing ? TitikState.composing : TitikState.cloud,
        seed: composing ? 42 : 8,
        semanticsLabel: composing ? 'Menyusun prompt' : 'Memeriksa idemu',
      ),
      label: composing ? 'Menyusun prompt' : 'Memeriksa idemu',
      message: composing
          ? 'Merangkai tujuan, konteks, dan format dari jawabanmu menjadi prompt yang siap dipakai.'
          : 'Melihat apakah ada detail penting yang perlu diperjelas sebelum menyusun prompt.',
      body: Text(
        'Pertanyaan dan jawabanmu tersimpan di HP ini. Kamu boleh keluar dari layar ini.',
        style: TamptType.support.copyWith(color: c.textSecondary),
      ),
    );
  }
}

/// ERR-05 dan pemulihan ketika sesi gagal dibuka atau disimpan.
class SessionRecoveryView extends StatelessWidget {
  const SessionRecoveryView({
    super.key,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
    required this.onBack,
    this.onLater,
    this.localNote,
  });

  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;
  final VoidCallback onBack;
  final VoidCallback? onLater;
  final String? localNote;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    return _StageLayout(
      onBack: onBack,
      dots: const TitikSusun(state: TitikState.disconnected, seed: 42, semanticsLabel: 'Terputus'),
      label: title,
      message: message,
      body: localNote == null
          ? null
          : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Symbols.verified_user_rounded, size: 18, color: c.accentStrong),
              const SizedBox(width: 8),
              Expanded(child: Text(localNote!, style: TamptType.support.copyWith(color: c.textSecondary))),
            ]),
      actions: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PrimaryButton(label: actionLabel, onPressed: onAction),
          if (onLater != null) ...[
            const SizedBox(height: 4),
            Center(child: SubtleTextButton(label: 'Nanti', onPressed: onLater)),
          ],
        ],
      ),
    );
  }
}

/// ERR-01..04 dan generasi dimatikan · Gangguan saat menyusun. Konteks lokal tetap aman.
class ErrorView extends StatelessWidget {
  const ErrorView({
    super.key,
    required this.error,
    required this.onBack,
    required this.onRetry,
    required this.onEditInput,
    this.errorAt,
    this.onHelp,
    this.onOpenHistory,
  });

  final ApiException error;
  final VoidCallback onBack;
  final VoidCallback onRetry;
  final VoidCallback onEditInput;
  final DateTime? errorAt;
  final VoidCallback? onHelp;
  final VoidCallback? onOpenHistory;

  /// Format jam coba lagi dalam waktu lokal (`HH.mm`), dibulatkan naik bila masih pada menit yang sama.
  static String formatRetryLocalTime(DateTime base, Duration retryAfter) {
    final localBase = base.toLocal();
    var target = localBase.add(retryAfter);
    if (retryAfter > Duration.zero &&
        target.year == localBase.year &&
        target.month == localBase.month &&
        target.day == localBase.day &&
        target.hour == localBase.hour &&
        target.minute == localBase.minute) {
      target = target.add(const Duration(minutes: 1));
    }
    final h = target.hour.toString().padLeft(2, '0');
    final m = target.minute.toString().padLeft(2, '0');
    return '$h.$m';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    final hasRetryAfter = error.retryAfter != null && error.retryAfter! > Duration.zero;
    final (label, message) = switch (error.kind) {
      ApiFailureKind.offline => ('Gangguan koneksi', 'Koneksi terputus. Idemu tetap tersimpan di HP ini.'),
      ApiFailureKind.timeout => ('Terlalu lama', 'Penyusunan terlalu lama. Idemu tetap tersimpan.'),
      ApiFailureKind.quota => (
          'Batas kuota',
          hasRetryAfter
              ? 'Batas penyusunan tercapai. Coba lagi pukul '
                  '${formatRetryLocalTime(errorAt ?? DateTime.now(), error.retryAfter!)}.'
              : 'Batas penyusunan tercapai. Coba lagi nanti.'
        ),
      ApiFailureKind.blocked => (
          'Permintaan ditolak',
          'Permintaan ini belum bisa diproses. Ubah idemu, lalu coba lagi.',
        ),
      ApiFailureKind.access => ('Akses belum terverifikasi', 'Tampt belum bisa memverifikasi aplikasi ini.'),
      ApiFailureKind.invalid => (
          error.code == 'PAYLOAD_TOO_LARGE' ? 'Permintaan terlalu besar' : 'Permintaan tidak valid',
          error.message.trim().isNotEmpty
              ? error.message
              : 'Permintaan ini belum bisa diproses. Ubah permintaanmu lalu coba lagi.',
        ),
      ApiFailureKind.disabled => (
          'Sedang dihentikan',
          'Penyusunan prompt sedang dihentikan sementara oleh server. '
              'Riwayat, editor, dan salin prompt tetap bisa digunakan.',
        ),
      ApiFailureKind.model when error.code == 'BAD_RESPONSE' => ('Gangguan respons', error.message),
      ApiFailureKind.model when error.code == 'MODEL_INVALID_OUTPUT' => (
          'Hasil belum lengkap',
          'Model memberi jawaban yang tidak lengkap. Idemu tetap tersimpan.',
        ),
      ApiFailureKind.model => ('Hasil belum lengkap', 'Layanan sedang bermasalah. Idemu tetap tersimpan.'),
    };

    final Widget actions = switch (error.kind) {
      ApiFailureKind.blocked || ApiFailureKind.invalid => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PrimaryButton(label: 'Ubah permintaan', onPressed: onEditInput),
            const SizedBox(height: 4),
            Center(child: SubtleTextButton(label: 'Coba lagi', onPressed: onRetry)),
          ],
        ),
      ApiFailureKind.access => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PrimaryButton(label: 'Coba lagi', icon: Symbols.refresh_rounded, onPressed: onRetry),
            if (onHelp != null) ...[
              const SizedBox(height: 4),
              Center(child: SubtleTextButton(label: 'Bantuan', onPressed: onHelp)),
            ],
          ],
        ),
      ApiFailureKind.disabled => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (onOpenHistory != null) ...[
              PrimaryButton(label: 'Buka Riwayat', icon: Symbols.history_rounded, onPressed: onOpenHistory),
              const SizedBox(height: 4),
              Center(child: SubtleTextButton(label: 'Coba lagi', onPressed: onRetry)),
            ] else
              PrimaryButton(label: 'Coba lagi', icon: Symbols.refresh_rounded, onPressed: onRetry),
          ],
        ),
      ApiFailureKind.quota => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PrimaryButton(label: 'Coba lagi', icon: Symbols.refresh_rounded, onPressed: onRetry),
            const SizedBox(height: 4),
            Center(
              child: SubtleTextButton(
                label: onOpenHistory != null ? 'Buka Riwayat' : 'Ubah permintaan',
                onPressed: onOpenHistory ?? onEditInput,
              ),
            ),
          ],
        ),
      ApiFailureKind.offline || ApiFailureKind.timeout || ApiFailureKind.model => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PrimaryButton(label: 'Coba lagi', icon: Symbols.refresh_rounded, onPressed: onRetry),
            const SizedBox(height: 4),
            Center(child: SubtleTextButton(label: 'Ubah permintaan', onPressed: onEditInput)),
          ],
        ),
    };

    return _StageLayout(
      onBack: onBack,
      dots: const TitikSusun(state: TitikState.disconnected, seed: 42, semanticsLabel: 'Terputus'),
      label: label,
      message: message,
      body: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Symbols.verified_user_rounded, size: 18, color: c.accentStrong),
        const SizedBox(width: 8),
        Expanded(
          child: Text('Idemu, jawaban, dan pengaturan tetap tersimpan di HP ini.',
              style: TamptType.support.copyWith(color: c.textSecondary)),
        ),
      ]),
      actions: actions,
    );
  }
}

/// REV-04 · Draf menunggu aksi (setelah revisi atau dibuka dari riwayat).
class DraftView extends StatelessWidget {
  const DraftView({super.key, required this.session, required this.onBack, required this.onContinue, required this.onEdit});
  final Session session;
  final VoidCallback onBack;
  final VoidCallback onContinue;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    final answered = session.turns.length;
    return _StageLayout(
      onBack: onBack,
      dots: const TitikSusun(state: TitikState.cloud, seed: 18),
      label: 'Draf tersimpan',
      message: answered == 0
          ? 'Idemu siap diproses. Tekan Lanjut saat kamu siap.'
          : 'Konteks sampai jawaban ke-$answered dipakai. Tekan Lanjut untuk meneruskan klarifikasi.',
      body: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(TamptRadius.slab)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PurposeGlyph(GlyphKind.forPurpose(session.purpose)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${session.purpose.label} · ${session.depth.label}',
                  style: TamptType.support.copyWith(color: c.textSecondary)),
              const SizedBox(height: 4),
              Text(session.initialInput, style: TamptType.bodyDefault.copyWith(color: c.textPrimary)),
            ]),
          ),
        ]),
      ),
      actions: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PrimaryButton(label: 'Lanjut', onPressed: onContinue),
        const SizedBox(height: 4),
        Center(child: SubtleTextButton(label: 'Ubah idemu', onPressed: onEdit)),
      ]),
    );
  }
}
