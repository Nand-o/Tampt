import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app_services.dart';
import '../../core/config.dart';
import '../../core/theme/tampt_colors.dart';
import '../../core/theme/tampt_type.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/controls.dart';
import '../../data/settings_store.dart';
import '../history/history_screen.dart';

/// SET-01..04 · Pengaturan.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int? _count;
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    _loadCount();
  }

  Future<void> _loadCount() async {
    try {
      final n = (await context.read<AppServices>().sessions.list()).length;
      if (mounted) setState(() => _count = n);
    } catch (_) {
      if (mounted) setState(() => _count = null);
    }
  }

  static String _themeLabel(ThemeMode m) => switch (m) {
        ThemeMode.light => 'Terang',
        ThemeMode.dark => 'Gelap',
        ThemeMode.system => 'Ikuti sistem',
      };

  Future<void> _pickTheme(SettingsStore settings) async {
    final picked = await showTamptSheet<ThemeMode>(
      context,
      title: 'Tampilan',
      builder: (ctx) => Column(children: [
        for (final (m, icon) in [
          (ThemeMode.system, Symbols.brightness_auto_rounded),
          (ThemeMode.light, Symbols.light_mode_rounded),
          (ThemeMode.dark, Symbols.dark_mode_rounded),
        ]) ...[
          ChoiceSlab(
            label: _themeLabel(m),
            leadingIcon: icon,
            selected: settings.themeMode == m,
            onTap: () => Navigator.pop(ctx, m),
          ),
          const SizedBox(height: 8),
        ],
      ]),
    );
    if (picked != null) await settings.setThemeMode(picked);
  }

  String _dataSummary({required bool hasDraft}) => [
        if (_count != null && (_count != 0 || !hasDraft)) '$_count item',
        if (hasDraft) '1 draf di Beranda',
      ].join(' + ');

  Future<void> _deleteAll() async {
    if (_deleting) return;
    final services = context.read<AppServices>();
    final summary = _dataSummary(hasDraft: services.settings.homeDraft.isNotEmpty);
    final scope = _count == null ? 'Semua draf dan hasil' : summary;
    final ok = await confirmDialog(
      context,
      title: 'Hapus semua draf dan hasil di HP ini?',
      message: '$scope akan dihapus dan tidak bisa dikembalikan. '
          'Laporan yang sudah terkirim mengikuti kebijakan privasi.',
      confirmLabel: 'Hapus semua',
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _deleting = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await services.deleteLocalData();
      if (mounted) {
        messenger.showSnackBar(const SnackBar(content: Text('Semua draf dan hasil dihapus dari HP ini.')));
      }
    } catch (_) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(
          content: const Text('Gagal menghapus data lokal.'),
          action: SnackBarAction(label: 'Coba lagi', onPressed: _deleteAll),
        ));
      }
    }
    if (mounted) {
      await _loadCount();
      if (mounted) setState(() => _deleting = false);
    }
  }

  void _privacy() {
    showTamptSheet<void>(
      context,
      title: 'Privasi & bantuan',
      builder: (ctx) {
        final c = ctx.tc;
        TextStyle body() => TamptType.bodyDefault.copyWith(color: c.textSecondary);
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Draf, jawaban, dan hasil disimpan di HP ini. Saat kamu menekan Lanjut, Jawab, Lewati, atau Buat sekarang, '
              'teks idemu dan jawabanmu dikirim ke server Tampt untuk diproses model AI (Gemini).', style: body()),
          const SizedBox(height: 12),
          Text('Server mencatat data teknis (ID permintaan, kode hasil, waktu proses) tanpa isi prompt. '
              'Laporan yang kamu kirim berisi alasan dan cuplikan yang kamu setujui.', style: body()),
          const SizedBox(height: 12),
          Text('Hindari memasukkan data pribadi, rahasia, atau materi yang tidak berhak kamu bagikan.', style: body()),
          if (AppConfig.privacyPolicyUrl.isNotEmpty) ...[
            const SizedBox(height: 12),
            SelectableText('Kebijakan privasi: ${AppConfig.privacyPolicyUrl}',
                style: TamptType.support.copyWith(color: c.accentStrong)),
          ],
          if (AppConfig.supportEmail.isNotEmpty) ...[
            const SizedBox(height: 8),
            SelectableText('Kontak bantuan: ${AppConfig.supportEmail}',
                style: TamptType.support.copyWith(color: c.accentStrong)),
          ],
          const SizedBox(height: 16),
        ]);
      },
    );
  }

  void _aboutAi() {
    showTamptSheet<void>(
      context,
      title: 'Tentang pemrosesan AI',
      builder: (ctx) {
        final c = ctx.tc;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            'Tampt bertanya hanya bila detail tertentu akan mengubah hasil, lalu menyusun prompt yang bisa kamu periksa '
            'sebelum dipakai. Pertanyaan dan prompt dibuat oleh AI, jadi tinjau dulu isinya. Bagian yang belum diketahui '
            'ditandai sebagai isian seperti [[TEKS_SUMBER]], bukan dikarang.',
            style: TamptType.bodyDefault.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 16),
        ]);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    final settings = context.watch<SettingsStore>();
    final hasDraft = settings.homeDraft.isNotEmpty;
    final summary = _dataSummary(hasDraft: hasDraft);
    Widget section(String title) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
          child: Semantics(header: true, child: Text(title, style: TamptType.labelButton.copyWith(color: c.textPrimary))),
        );
    final page = Scaffold(
      backgroundColor: c.surfaceCanvas,
      body: SafeArea(
        child: ListView(children: [
          ScreenHeader(title: 'Pengaturan', backEnabled: !_deleting),
          section('Tampilan'),
          _SettingRow(
            icon: Symbols.palette_rounded,
            label: 'Tampilan',
            value: _themeLabel(settings.themeMode),
            onTap: () => _pickTheme(settings),
          ),
          section('Data di HP ini'),
          _SettingRow(
            icon: Symbols.delete_rounded,
            label: 'Hapus semua draf dan hasil',
            value: _deleting ? 'Menghapus…' : summary,
            destructive: true,
            onTap: !_deleting && (hasDraft || (_count ?? 0) > 0) ? _deleteAll : null,
          ),
          section('Privasi & bantuan'),
          _SettingRow(icon: Symbols.shield_rounded, label: 'Privasi & bantuan', onTap: _privacy),
          _SettingRow(icon: Symbols.help_rounded, label: 'Tentang pemrosesan AI', onTap: _aboutAi),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
            child: Row(children: [
              const LogoMark(size: 28, onStage: false),
              const SizedBox(width: 12),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Tampt · versi 0.2', style: TamptType.data.copyWith(color: c.textSecondary)),
                Text('Kelompok 8 · Ilmu Komputer FMIPA UNJ', style: TamptType.support.copyWith(color: c.textSecondary)),
              ]),
            ]),
          ),
        ]),
      ),
    );
    return PopScope(canPop: !_deleting, child: page);
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({required this.icon, required this.label, this.value, this.onTap, this.destructive = false});
  final IconData icon;
  final String label;
  final String? value;
  final VoidCallback? onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    final fg = destructive ? c.feedbackError : c.textPrimary;
    return InkWell(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 20),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.borderHairline))),
        child: Row(children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: destructive ? c.feedbackErrorTint : c.surfaceSunken,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 19, color: destructive ? c.feedbackError : c.accentStrong),
          ),
          const SizedBox(width: 14),
          Expanded(child: Text(label, style: TamptType.bodyDefault.copyWith(color: fg))),
          if (value != null && value!.isNotEmpty)
            Flexible(
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(value!, textAlign: TextAlign.end, style: TamptType.support.copyWith(color: c.textSecondary)),
              ),
            ),
          const SizedBox(width: 4),
          Icon(Symbols.chevron_right_rounded, color: c.textSecondary),
        ]),
      ),
    );
  }
}
