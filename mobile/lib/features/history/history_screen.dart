import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app_services.dart';
import '../../core/theme/tampt_colors.dart';
import '../../core/theme/tampt_type.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/titik_susun.dart';
import '../../data/models.dart';

/// HIS-01..04 · Riwayat lokal. Dapat dipakai tanpa koneksi.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<Session>? _items;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final items = await context.read<AppServices>().sessions.list();
    if (mounted) setState(() => _items = items);
  }

  Future<void> _delete(Session s) async {
    final ok = await confirmDialog(
      context,
      title: 'Hapus item ini?',
      message: 'Draf, jawaban, dan hasil untuk "${_short(s.initialInput)}" akan dihapus dari HP ini.',
      confirmLabel: 'Hapus',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await context.read<AppServices>().sessions.delete(s.id);
      messenger.showSnackBar(const SnackBar(content: Text('Item dihapus dari HP ini.')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Gagal menghapus. Coba lagi.')));
    }
    await _reload();
  }

  static String _short(String s) => s.length > 40 ? '${s.substring(0, 40)}…' : s;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    final items = _items;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: c.surfaceCanvas,
      body: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _ScreenHeader(
            title: 'Riwayat',
            subtitle: 'Tersimpan di HP ini · ${items?.length ?? 0} item',
          ),
          Expanded(
            child: items == null
                ? const SizedBox.shrink()
                : items.isEmpty
                    ? const _EmptyHistory()
                    : RefreshIndicator(
                        onRefresh: _reload,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                          children: _grouped(items),
                        ),
                      ),
          ),
        ]),
      ),
      ),
    );
  }

  List<Widget> _grouped(List<Session> items) {
    final c = context.tc;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    String group(DateTime d) {
      final day = DateTime(d.year, d.month, d.day);
      if (day == today) return 'Hari ini';
      if (day == today.subtract(const Duration(days: 1))) return 'Kemarin';
      return '${d.day} ${_months[d.month - 1]} ${d.year}';
    }

    final out = <Widget>[];
    String? current;
    for (final s in items) {
      final g = group(s.updatedAt);
      if (g != current) {
        current = g;
        out.add(Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 4),
          child: Semantics(header: true, child: Text(g, style: TamptType.labelButton.copyWith(color: c.textPrimary))),
        ));
      }
      out.add(_HistoryTile(
        session: s,
        onOpen: () async {
          await context.push('/session/${s.id}');
          _reload();
        },
        onDelete: () => _delete(s),
      ));
    }
    return out;
  }
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.session, required this.onOpen, required this.onDelete});
  final Session session;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    final s = session;
    final time = '${s.updatedAt.hour.toString().padLeft(2, '0')}.${s.updatedAt.minute.toString().padLeft(2, '0')}';
    final purpose = s.purposeResolved?.label ?? s.purpose.label;
    final needs = s.status == SessionStatus.completed && s.needsInput;
    final String state;
    if (s.status == SessionStatus.completed) {
      state = needs ? 'Perlu dilengkapi' : (s.isEdited ? 'Selesai · Diedit' : 'Selesai');
    } else if (s.status == SessionStatus.clarifying) {
      state = 'Pertanyaan ${s.turns.length + 1} dari ${s.depth.limit}';
    } else {
      state = 'Draf';
    }
    final meta = [purpose, if (s.status != SessionStatus.clarifying) s.depth.label, state, time].join(' · ');
    final done = s.status == SessionStatus.completed;
    final dotColor = needs ? c.feedbackAttention : c.accentStrong;

    return Semantics(
      button: true,
      label: '${s.initialInput}. $meta',
      child: InkWell(
        onTap: onOpen,
        child: Container(
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.borderHairline))),
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(top: 7, right: 14),
              child: _StatusDot(
                status: s.status,
                color: done ? dotColor : c.accentStrong,
              ),
            ),
            Expanded(
              child: ExcludeSemantics(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.initialInput,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TamptType.bodyDefault.copyWith(color: c.textPrimary)),
                  const SizedBox(height: 4),
                  Text(meta, style: TamptType.support.copyWith(color: needs ? c.feedbackAttention : c.textSecondary)),
                ]),
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Opsi item',
              icon: Icon(Symbols.more_vert_rounded, color: c.textSecondary),
              onSelected: (v) {
                if (v == 'delete') onDelete();
                if (v == 'open') onOpen();
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'open', child: Text(done ? 'Buka hasil' : 'Lanjutkan')),
                PopupMenuItem(value: 'delete', child: Text('Hapus', style: TextStyle(color: c.feedbackError))),
              ],
            ),
          ]),
        ),
      ),
    );
  }
}

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.status, required this.color});
  final SessionStatus status;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final done = status == SessionStatus.completed;
    final clarifying = status == SessionStatus.clarifying;
    return ClipOval(
      child: Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: done ? color : Colors.transparent,
          border: Border.all(color: color, width: 1.5),
        ),
        child: clarifying
            ? Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: 0.5,
                  heightFactor: 1,
                  child: ColoredBox(color: color),
                ),
              )
            : null,
      ),
    );
  }
}

class _EmptyHistory extends StatelessWidget {
  const _EmptyHistory();

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 176,
            height: 64,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(color: c.surfaceStage, borderRadius: BorderRadius.circular(TamptRadius.slab)),
            child: const TitikSusun(state: TitikState.cloud, seed: 18, density: 0.25),
          ),
          const SizedBox(height: 20),
          Text('Belum ada riwayat', style: TamptType.titleSheet.copyWith(color: c.textPrimary)),
          const SizedBox(height: 8),
          Text('Prompt yang kamu susun akan tersimpan di HP ini, bisa dibuka tanpa internet.',
              textAlign: TextAlign.center, style: TamptType.bodyDefault.copyWith(color: c.textSecondary)),
          const SizedBox(height: 20),
          SizedBox(width: 200, child: PrimaryButton(label: 'Mulai menyusun', onPressed: () => context.go('/'))),
        ]),
      ),
    );
  }
}

/// Header layar sekunder: tombol kembali + title/screen (+ subjudul).
class _ScreenHeader extends StatelessWidget {
  const _ScreenHeader({required this.title, this.subtitle});
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) => ScreenHeader(title: title, subtitle: subtitle);
}

class ScreenHeader extends StatelessWidget {
  const ScreenHeader({super.key, required this.title, this.subtitle, this.backEnabled = true});
  final String title;
  final String? subtitle;
  final bool backEnabled;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 20, 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        IconButton(
          tooltip: 'Kembali',
          icon: Icon(Symbols.arrow_back_rounded, color: c.textPrimary),
          onPressed: backEnabled ? () => context.canPop() ? context.pop() : context.go('/') : null,
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Semantics(header: true, child: Text(title, style: TamptType.titleScreen.copyWith(color: c.textPrimary))),
              if (subtitle != null) Text(subtitle!, style: TamptType.support.copyWith(color: c.textSecondary)),
            ]),
          ),
        ),
      ]),
    );
  }
}
