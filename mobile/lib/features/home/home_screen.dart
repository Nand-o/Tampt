import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../app_services.dart';
import '../../core/config.dart';
import '../../core/text_limits.dart';
import '../../core/theme/tampt_colors.dart';
import '../../core/theme/tampt_type.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/titik_susun.dart';
import '../../data/models.dart';
import '../../data/settings_store.dart';
import 'home_sheets.dart';

class Example {
  const Example(this.label, this.glyph, this.text);
  final String label;
  final GlyphKind glyph;
  final String text;
}

const examples = [
  Example('Latihan JOIN untuk kuis', GlyphKind.learning, 'Bantu aku belajar JOIN buat kuis.'),
  Example('Pengumuman jadwal latihan', GlyphKind.writing,
      'Buat prompt untuk pengumuman latihan presentasi di grup kelompok.'),
  Example('Daftar Flutter tidak berubah', GlyphKind.coding,
      'Daftar Flutter saya tidak terpembarui ketika tombol refresh ditekan.'),
];

/// HOM-01..04 · Mulai.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final SettingsStore _settings = context.read<SettingsStore>();
  late final TextEditingController _text = TextEditingController(text: _settings.homeDraft);
  final _focus = FocusNode();
  String? _error;
  bool _starting = false;

  @override
  void initState() {
    super.initState();
    _settings.addListener(_syncDraft);
    _text.addListener(() {
      _settings.setHomeDraft(_text.text);
      final input = _text.text.trim();
      if (_error != null && input.isNotEmpty && countChars(input) <= AppConfig.maxInputChars) {
        setState(() => _error = null);
      } else {
        setState(() {});
      }
    });
  }

  void _syncDraft() {
    if (_text.text == _settings.homeDraft) return;
    _error = null;
    _text.text = _settings.homeDraft;
  }

  @override
  void dispose() {
    _settings.removeListener(_syncDraft);
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _useExample(Example e) async {
    final current = _text.text.trim();
    if (current.isNotEmpty && current != e.text) {
      final ok = await confirmDialog(
        context,
        title: 'Ganti dengan contoh?',
        message: 'Teks yang sudah kamu tulis akan diganti. Contoh tetap bisa kamu sunting.',
        confirmLabel: 'Ganti',
      );
      if (!ok || !mounted) return;
    }
    _text.text = e.text;
    _text.selection = TextSelection.collapsed(offset: e.text.length);
    _focus.requestFocus();
  }

  Future<void> _continue() async {
    if (_starting) return;
    final draft = _text.text;
    final input = draft.trim();
    if (input.isEmpty) {
      setState(() => _error = 'Tulis dulu idemu, atau pilih salah satu contoh.');
      _focus.requestFocus();
      return;
    }
    if (countChars(input) > AppConfig.maxInputChars) {
      setState(() => _error = 'Maksimal ${formatCount(AppConfig.maxInputChars)} karakter. Ringkas teksnya dulu.');
      return;
    }
    _focus.unfocus();
    setState(() {
      _starting = true;
      _error = null;
    });
    final sessionId = const Uuid().v4();
    try {
      await _settings.setHomeDraft(draft);
      if (!mounted) return;
      if (!await ensureDataNoticeAccepted(context)) return;
      if (!mounted) return;
      final now = DateTime.now();
      final session = Session(
        id: sessionId,
        initialInput: input,
        purpose: _settings.homePurpose,
        depth: _settings.homeDepth,
        status: SessionStatus.draft,
        revision: 0,
        createdAt: now,
        updatedAt: now,
      );
      final saved = await context.read<AppServices>().sessions.save(session, allowCreate: true);
      if (!saved) throw StateError('Sesi baru tidak tersimpan.');
    } catch (_) {
      if (mounted) setState(() => _error = 'Draf belum bisa disimpan di HP ini. Coba lagi.');
      return;
    } finally {
      if (mounted) setState(() => _starting = false);
    }
    if (!mounted) return;
    if (_text.text == draft) _text.clear();
    context.push('/session/$sessionId', extra: true);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final width = MediaQuery.sizeOf(context).width;
    final gutter = width <= 360 ? 16.0 : 20.0;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: c.surfaceCanvas,
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Stack(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 0),
                        child: _Stage(compact: keyboard, compactType: width <= 360, gutter: gutter),
                      ),
                    ],
                  ),
                  Transform.translate(
                    offset: const Offset(0, -28),
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: gutter),
                      child: _Composer(
                        controller: _text,
                        focus: _focus,
                        error: _error,
                        purpose: _settings.homePurpose,
                        depth: _settings.homeDepth,
                        onPurpose: () async {
                          final p = await showPurposeSheet(context, _settings.homePurpose);
                          if (p != null) await _settings.setHomeOptions(purpose: p);
                          if (mounted) setState(() {});
                        },
                        onDepth: () async {
                          final d = await showDepthSheet(context, _settings.homeDepth);
                          if (d != null) await _settings.setHomeOptions(depth: d);
                          if (mounted) setState(() {});
                        },
                      ),
                    ),
                  ),
                  if (!keyboard) _Examples(gutter: gutter, onSelect: _useExample),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 8),
              child: PrimaryButton(label: 'Lanjut', busy: _starting, onPressed: _continue),
            ),
          ),
        ],
      ),
      ),
    );
  }
}

/// Brand/Stage: panel Rimba atas. Full di HOM-01, compact saat keyboard terbuka (HOM-02).
class _Stage extends StatelessWidget {
  const _Stage({required this.compact, required this.compactType, required this.gutter});
  final bool compact;
  final bool compactType;
  final double gutter;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    return Container(
      decoration: BoxDecoration(
        color: c.surfaceStage,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(TamptRadius.stage)),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 4),
              child: Row(
                children: [
                  const Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: LogoLockup(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: StagePill(
                        label: 'Riwayat',
                        icon: Symbols.history_rounded,
                        onPressed: () => context.push('/history'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  StageIconButton(
                    icon: Symbols.settings_rounded,
                    tooltip: 'Pengaturan',
                    filled: true,
                    onPressed: () => context.push('/settings'),
                  ),
                ],
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: compact
                  ? const SizedBox(height: 40, width: double.infinity)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: EdgeInsets.fromLTRB(gutter, 4, gutter, 0),
                          child: const SizedBox(
                            height: 144,
                            child: TitikSusun(state: TitikState.cloud, seed: 8),
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.fromLTRB(gutter, 4, gutter + 8, 44),
                          child: Semantics(
                            header: true,
                            child: Text(
                              'Apa yang ingin\nkamu minta dari AI?',
                              style: (compactType ? TamptType.displayStageCompact : TamptType.displayStage)
                                  .copyWith(color: c.textOnStage),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Input/Composer: TextField multiline + pil Tujuan & Kedalaman + penghitung.
class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.focus,
    required this.error,
    required this.purpose,
    required this.depth,
    required this.onPurpose,
    required this.onDepth,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final String? error;
  final Purpose purpose;
  final Depth depth;
  final VoidCallback onPurpose;
  final VoidCallback onDepth;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    final len = countChars(controller.text.trim());
    final over = len > AppConfig.maxInputChars;
    final near = !over && len >= AppConfig.maxInputChars - 50;
    final hasError = error != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 14),
          decoration: BoxDecoration(
            color: c.surfaceRaised,
            borderRadius: BorderRadius.circular(TamptRadius.paper),
            border: Border.all(color: hasError ? c.feedbackError : c.borderComposer, width: hasError ? 1.5 : 1),
            boxShadow: TamptShadow.composer,
          ),
          child: Column(
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 84),
                child: TextField(
                  controller: controller,
                  focusNode: focus,
                  minLines: 3,
                  maxLines: 8,
                  keyboardType: TextInputType.multiline,
                  textCapitalization: TextCapitalization.sentences,
                  style: TamptType.bodyComposer.copyWith(color: c.textPrimary),
                  decoration: InputDecoration.collapsed(
                    hintText: 'Tulis idemu, atau tempel prompt lama.',
                    hintStyle: TamptType.bodyComposer.copyWith(color: c.textSecondary),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 5,
                      children: [
                        _SettingPill(
                          icon: Symbols.grain_rounded,
                          label: purpose.label,
                          semantics: 'Tujuan: ${purpose.label}. Ubah tujuan',
                          onTap: onPurpose,
                        ),
                        _SettingPill(
                          icon: Symbols.more_horiz_rounded,
                          label: depth.label,
                          semantics: 'Kedalaman: ${depth.label}. Ubah kedalaman',
                          onTap: onDepth,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${formatCount(len)}/${formatCount(AppConfig.maxInputChars)}',
                    semanticsLabel: '$len dari ${AppConfig.maxInputChars} karakter',
                    style: TamptType.data.copyWith(
                      color: over ? c.feedbackError : (near ? c.feedbackAttention : c.textTertiary),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (hasError)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Semantics(
              liveRegion: true,
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Symbols.error_rounded, size: 18, color: c.feedbackError),
                const SizedBox(width: 6),
                Expanded(child: Text(error!, style: TamptType.support.copyWith(color: c.feedbackError))),
              ]),
            ),
          ),
      ],
    );
  }
}

/// Choice/Chip pengaturan di dalam composer (36 dp, area sentuh 48 dp).
class _SettingPill extends StatelessWidget {
  const _SettingPill({required this.icon, required this.label, required this.semantics, required this.onTap});
  final IconData icon;
  final String label;
  final String semantics;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    return Semantics(
      container: true,
      button: true,
      label: semantics,
      onTap: onTap,
      child: ExcludeSemantics(
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Center(
              widthFactor: 1,
              child: Container(
                constraints: const BoxConstraints(minHeight: 36),
                padding: const EdgeInsets.fromLTRB(9, 6, 6, 6),
                decoration: BoxDecoration(color: c.surfaceSunken, borderRadius: BorderRadius.circular(999)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, size: 15, color: c.accentStrong),
                  const SizedBox(width: 3),
                  Flexible(child: Text(label, overflow: TextOverflow.ellipsis, style: TamptType.support.copyWith(color: c.textPrimary))),
                  Icon(Symbols.keyboard_arrow_down_rounded, size: 16, color: c.textSecondary),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Examples extends StatelessWidget {
  const _Examples({required this.gutter, required this.onSelect});
  final double gutter;
  final ValueChanged<Example> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    return Padding(
      padding: const EdgeInsets.only(top: 0, bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: gutter),
            child: Text('Coba mulai dari', style: TamptType.support.copyWith(color: c.textSecondary)),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: gutter),
            child: Row(
              children: [
                for (final e in examples) ...[
                  Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      onTap: () => onSelect(e),
                      customBorder: const StadiumBorder(),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Center(
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 40),
                            padding: const EdgeInsets.fromLTRB(8, 6, 16, 6),
                            decoration: BoxDecoration(
                              color: c.surfaceSunken,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(children: [
                              PurposeGlyph(e.glyph),
                              const SizedBox(width: 8),
                              Text(e.label, style: TamptType.support.copyWith(color: c.textPrimary)),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
