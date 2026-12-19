import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/a11y.dart';
import '../../core/theme/tampt_colors.dart';
import '../../core/theme/tampt_type.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/titik_susun.dart';
import '../../data/models.dart';
import 'session_band.dart';
import 'session_controller.dart';

/// Editor teks yang menyorot token [[...]] tanpa parser Markdown (R2-WYSIWYC).
class PlaceholderTextController extends TextEditingController {
  PlaceholderTextController({super.text, required this.highlight, required this.highlightBg});
  Color highlight;
  Color highlightBg;

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final children = <InlineSpan>[];
    var last = 0;
    for (final m in promptPlaceholderPattern.allMatches(text)) {
      if (m.start > last) children.add(TextSpan(text: text.substring(last, m.start)));
      children.add(TextSpan(
        text: m.group(0),
        style: TextStyle(color: highlight, backgroundColor: highlightBg, fontFamily: TamptType.mono, fontSize: 13),
      ));
      last = m.end;
    }
    if (last < text.length) children.add(TextSpan(text: text.substring(last)));
    return TextSpan(style: style, children: children);
  }
}

/// RES-01..06 · Hasil: kertas prompt verbatim, edit, salin, dan bagikan.
class ResultView extends StatefulWidget {
  const ResultView({
    super.key,
    required this.controller,
    required this.onBack,
    required this.onMore,
    this.keyboardOpen,
  });
  final SessionController controller;
  final VoidCallback onBack;
  final VoidCallback onMore;
  final bool? keyboardOpen;

  @override
  State<ResultView> createState() => _ResultViewState();
}

class _ResultViewState extends State<ResultView> with WidgetsBindingObserver {
  late final Session _shownSession;
  late final PlaceholderTextController _text;
  late String _lastText;
  final _focus = FocusNode();
  bool _editing = false;
  bool _refinementsOpen = false;
  bool _copied = false;
  Timer? _copiedTimer;
  Timer? _saveDebounce;
  String? _pendingEdit;

  SessionController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _shownSession = c.session!;
    _lastText = _shownSession.currentPrompt;
    _text = PlaceholderTextController(
      text: _lastText,
      highlight: Colors.transparent,
      highlightBg: Colors.transparent,
    );
    _text.addListener(_onChanged);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tc = context.tc;
    _text
      ..highlight = tc.feedbackAttention
      ..highlightBg = tc.feedbackAttentionTint;
  }

  void _onChanged() {
    final text = _text.text;
    if (text == _lastText) return;
    _lastText = text;
    _pendingEdit = text;
    _copiedTimer?.cancel();
    setState(() => _copied = false);
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 500), _flushEdits);
  }

  Future<void> _flushEdits() async {
    _saveDebounce?.cancel();
    _saveDebounce = null;
    final text = _pendingEdit;
    _pendingEdit = null;
    if (text == null) return;

    // AnimatedSwitcher can keep the editor mounted after a different result arrives.
    final active = c.session;
    if (active == null ||
        active.id != _shownSession.id ||
        active.revision != _shownSession.revision ||
        !identical(active.generatedResult, _shownSession.generatedResult)) {
      return;
    }
    try {
      await c.updateEditedPrompt(text);
    } catch (_) {
      if (!mounted || _lastText != text || _pendingEdit != null) return;
      _pendingEdit = text;
      if (ModalRoute.isCurrentOf(context) != true) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text('Perubahan belum tersimpan.'),
        action: SnackBarAction(label: 'Coba lagi', onPressed: _flushEdits),
      ));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) unawaited(_flushEdits());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_flushEdits());
    _copiedTimer?.cancel();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _toggleEdit() {
    setState(() => _editing = !_editing);
    if (_editing) {
      _focus.requestFocus();
    } else {
      _focus.unfocus();
      unawaited(_flushEdits());
    }
  }

  void _jumpTo(String placeholder) {
    final i = _text.text.indexOf(placeholder);
    setState(() => _editing = true);
    _focus.requestFocus();
    if (i >= 0) _text.selection = TextSelection(baseOffset: i, extentOffset: i + placeholder.length);
  }

  void _restoreOriginal() {
    _text.text = _shownSession.generatedResult!.prompt;
  }

  Future<void> _copy() async {
    final text = _text.text;
    if (text.trim().isEmpty) return;
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Gagal menyalin. Coba lagi atau gunakan Bagikan.')));
      }
      return;
    }
    if (!mounted || _text.text != text) return;
    HapticFeedback.lightImpact();
    setState(() => _copied = true);
    announceOnce(context, 'Prompt disalin');
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Prompt disalin. Tempel langsung ke AI pilihanmu.')));
    _copiedTimer?.cancel();
    _copiedTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  Future<void> _share() async {
    final text = _text.text;
    if (text.trim().isEmpty) return;
    try {
      await SharePlus.instance.share(ShareParams(text: text));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Gagal membuka bagikan. Salin prompt sebagai gantinya.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tc = context.tc;
    final s = _shownSession;
    final result = s.generatedResult!;
    final unresolved = result.visibleUnresolved(_text.text);
    final empty = _text.text.trim().isEmpty;
    final ready = !empty && unresolved.isEmpty;
    final edited = _text.text != result.prompt;
    final keyboard = widget.keyboardOpen ?? (MediaQuery.viewInsetsOf(context).bottom > 0);
    final compactEditBar = keyboard && _editing;
    final gutter = MediaQuery.sizeOf(context).width <= 360 ? 16.0 : 20.0;

    final meta = [
      if (s.purpose == Purpose.auto) ...[
        'Otomatis',
        'terdeteksi ${s.purposeResolved?.label ?? 'Umum'}'
      ] else
        s.purpose.label,
      s.depth.label,
      if (s.purpose != Purpose.auto) s.turns.isEmpty ? 'tanpa pertanyaan' : '${s.turns.length} pertanyaan',
      if (edited) 'Diedit',
    ].join(' · ');

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final usableHeight = MediaQuery.sizeOf(context).height - MediaQuery.paddingOf(context).vertical;
    final motifHeight = (textScale >= 1.5 || usableHeight < 700) ? 32.0 : 68.0;

    Widget buildPaper() => Container(
          padding: const EdgeInsets.fromLTRB(20, 16, 14, 8),
          decoration: BoxDecoration(
            color: tc.surfaceRaised,
            borderRadius: BorderRadius.circular(TamptRadius.paper),
            border: Border.all(color: _editing ? tc.accentStrong : tc.borderComposer, width: _editing ? 1.5 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: empty && !_editing
                    ? _EmptyPaper(onRestore: _restoreOriginal, onWrite: _toggleEdit)
                    : Scrollbar(
                        child: TextField(
                          controller: _text,
                          focusNode: _focus,
                          readOnly: !_editing,
                          showCursor: _editing,
                          expands: true,
                          maxLines: null,
                          minLines: null,
                          textAlignVertical: TextAlignVertical.top,
                          keyboardType: TextInputType.multiline,
                          style: TamptType.bodyPaper.copyWith(color: tc.textPrimary),
                          decoration: const InputDecoration.collapsed(hintText: 'Tulis promptmu di sini'),
                        ),
                      ),
              ),
              if (empty && _editing) _EmptyPaper(onRestore: _restoreOriginal),
              if (!compactEditBar)
                Align(
                  alignment: Alignment.centerRight,
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      onTap: _toggleEdit,
                      customBorder: const StadiumBorder(),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                        child: Center(
                          widthFactor: 1,
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 44),
                            padding: const EdgeInsets.fromLTRB(14, 10, 16, 10),
                            decoration: BoxDecoration(
                              color: tc.surfaceSunken,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(_editing ? Symbols.check_rounded : Symbols.edit_rounded,
                                  size: 20, color: tc.accentStrong),
                              const SizedBox(width: 8),
                              Text(_editing ? 'Selesai' : 'Edit',
                                  style: TamptType.labelButton.copyWith(color: tc.accentStrong)),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );

    final content = Column(
      children: [
        SessionBand(
          onBack: () {
            unawaited(_flushEdits());
            widget.onBack();
          },
          onMore: () {
            unawaited(_flushEdits());
            widget.onMore();
          },
          bottomPadding: keyboard ? 6 : 14,
          center: BandStatusPill(ready: ready),
          bottom: keyboard
              ? const SizedBox.shrink()
              : SizedBox(
                  height: motifHeight,
                  child: const TitikSusun(state: TitikState.tidy, seed: 88, animateLanding: true),
                ),
        ),
        Expanded(
          child: Padding(
            padding: EdgeInsets.fromLTRB(gutter, 10, gutter, 8),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final headerItems = <Widget>[
                  if (!keyboard) ...[
                    Row(children: [
                      PurposeGlyph(GlyphKind.forResolved(s.purposeResolved), size: 24),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(meta, style: TamptType.support.copyWith(color: tc.textSecondary)),
                      ),
                    ]),
                    const SizedBox(height: 4),
                    if (unresolved.isNotEmpty) _UnresolvedBanner(items: unresolved, onTap: _jumpTo),
                    if (result.refinements.isNotEmpty)
                      _RefinementRow(
                        items: result.refinements,
                        open: _refinementsOpen,
                        onToggle: () => setState(() => _refinementsOpen = !_refinementsOpen),
                      ),
                  ],
                ];

                final tight = textScale >= 1.5 || constraints.maxHeight < 280;
                if (tight) {
                  final paperHeight = math.max(140.0, constraints.maxHeight * 0.45);
                  return SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ...headerItems,
                        SizedBox(height: paperHeight, child: buildPaper()),
                      ],
                    ),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...headerItems,
                    Expanded(child: buildPaper()),
                  ],
                );
              },
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(gutter, compactEditBar ? 6 : 12, gutter, 8),
            child: Row(children: [
              if (compactEditBar) ...[
                SubtleTextButton(label: 'Selesai', color: tc.accentStrong, onPressed: _toggleEdit),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: PrimaryButton(
                  label: _copied ? 'Prompt disalin' : 'Salin prompt',
                  icon: _copied ? Symbols.check_rounded : Symbols.content_copy_rounded,
                  onPressed: empty ? null : _copy,
                ),
              ),
              if (!compactEditBar) ...[
                const SizedBox(width: 12),
                SunkenIconButton(
                  icon: Symbols.share_rounded,
                  tooltip: 'Bagikan',
                  semanticsLabel: 'Bagikan prompt',
                  onPressed: empty ? null : _share,
                ),
              ],
            ]),
          ),
        ),
      ],
    );
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) unawaited(_flushEdits());
      },
      child: content,
    );
  }
}

class _UnresolvedBanner extends StatelessWidget {
  const _UnresolvedBanner({required this.items, required this.onTap});
  final List<Unresolved> items;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(color: c.feedbackAttentionTint, borderRadius: BorderRadius.circular(TamptRadius.field)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Symbols.edit_note_rounded, size: 18, color: c.feedbackAttention),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${items.length} bagian masih kosong. Lengkapi sekarang atau setelah menyalin.',
              style: TamptType.support.copyWith(color: c.textPrimary),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final u in items)
            Tooltip(
              message: u.label,
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: () => onTap(u.placeholder),
                  customBorder: const StadiumBorder(),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                    child: Center(
                      widthFactor: 1,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: c.surfaceRaised.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: c.feedbackAttention),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(u.placeholder.replaceAll('[', '').replaceAll(']', ''),
                              semanticsLabel: 'Lengkapi ${u.label}',
                              style: TamptType.data.copyWith(color: c.feedbackAttention)),
                          const SizedBox(width: 6),
                          Icon(Symbols.arrow_downward_rounded, size: 14, color: c.feedbackAttention),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ]),
    );
  }
}

/// Result/RefinementRow: baris lipat "hal yang diperjelas" di luar kertas (tertutup bawaan).
class _RefinementRow extends StatelessWidget {
  const _RefinementRow({required this.items, required this.open, required this.onToggle});
  final List<String> items;
  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Semantics(
          button: true,
          expanded: open,
          child: InkWell(
            onTap: onToggle,
            borderRadius: BorderRadius.circular(8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(children: [
                AnimatedRotation(
                  turns: open ? 0.25 : 0,
                  duration: const Duration(milliseconds: 180),
                  child: Icon(Symbols.chevron_right_rounded, size: 20, color: c.textSecondary),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text('${items.length} hal yang diperjelas', style: TamptType.support.copyWith(color: c.textPrimary)),
                ),
              ]),
            ),
          ),
        ),
        if (open)
          Padding(
            padding: const EdgeInsets.only(left: 26, bottom: 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final r in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text('• $r', style: TamptType.support.copyWith(color: c.textSecondary)),
                ),
            ]),
          ),
      ]),
    );
  }
}

/// RES-04 · Kertas kosong.
class _EmptyPaper extends StatelessWidget {
  const _EmptyPaper({required this.onRestore, this.onWrite});
  final VoidCallback onRestore;
  final VoidCallback? onWrite;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    return Center(
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (onWrite != null) ...[
            Icon(Symbols.draft_rounded, size: 32, color: c.textTertiary),
            const SizedBox(height: 8),
            Text('Kertas kosong', style: TamptType.labelButton.copyWith(color: c.textPrimary)),
            const SizedBox(height: 4),
          ],
          Text('Prompt masih kosong. Tulis atau pulihkan teks dulu.',
              textAlign: TextAlign.center, style: TamptType.support.copyWith(color: c.textSecondary)),
          SubtleTextButton(label: 'Pulihkan hasil asli', color: c.accentStrong, onPressed: onRestore),
          if (onWrite != null) SubtleTextButton(label: 'Tulis sendiri', onPressed: onWrite),
        ]),
      ),
    );
  }
}
