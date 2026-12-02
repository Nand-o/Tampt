import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/tampt_colors.dart';
import '../../core/theme/tampt_type.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/titik_susun.dart';
import '../../data/models.dart';
import 'session_band.dart';
import 'session_controller.dart';

final _placeholderRe = RegExp(r'\[\[[A-Z0-9_]+\]\]');

/// Editor teks yang menyorot token [[...]] tanpa parser Markdown (R2-WYSIWYC).
class PlaceholderTextController extends TextEditingController {
  PlaceholderTextController({super.text, required this.highlight, required this.highlightBg});
  Color highlight;
  Color highlightBg;

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final children = <InlineSpan>[];
    var last = 0;
    for (final m in _placeholderRe.allMatches(text)) {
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
  const ResultView({super.key, required this.controller, required this.onBack, required this.onMore});
  final SessionController controller;
  final VoidCallback onBack;
  final VoidCallback onMore;

  @override
  State<ResultView> createState() => _ResultViewState();
}

class _ResultViewState extends State<ResultView> {
  late PlaceholderTextController _text;
  final _focus = FocusNode();
  bool _editing = false;
  bool _refinementsOpen = false;
  bool _copied = false;
  Timer? _copiedTimer;
  Timer? _saveDebounce;

  SessionController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _text = PlaceholderTextController(
      text: c.session!.currentPrompt,
      highlight: Colors.transparent,
      highlightBg: Colors.transparent,
    );
    _text.addListener(_onChanged);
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
    setState(() {});
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 300), () => c.updateEditedPrompt(_text.text));
  }

  @override
  void dispose() {
    _saveDebounce?.cancel();
    if (_saveDebounce != null) c.updateEditedPrompt(_text.text);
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
    }
  }

  void _jumpTo(String placeholder) {
    final i = _text.text.indexOf(placeholder);
    setState(() => _editing = true);
    _focus.requestFocus();
    if (i >= 0) _text.selection = TextSelection(baseOffset: i, extentOffset: i + placeholder.length);
  }

  Future<void> _restoreOriginal() async {
    _text.text = c.session!.generatedResult!.prompt;
  }

  Future<void> _copy() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await Clipboard.setData(ClipboardData(text: _text.text));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Gagal menyalin. Coba lagi atau gunakan Bagikan.')));
      return;
    }
    HapticFeedback.lightImpact();
    setState(() => _copied = true);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Prompt disalin. Tempel langsung ke AI pilihanmu.')));
    _copiedTimer?.cancel();
    _copiedTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  Future<void> _share() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await SharePlus.instance.share(ShareParams(text: _text.text));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Gagal membuka bagikan. Salin prompt sebagai gantinya.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tc = context.tc;
    final s = c.session!;
    final result = s.generatedResult!;
    final unresolved = result.visibleUnresolved(_text.text);
    final ready = unresolved.isEmpty;
    final empty = _text.text.trim().isEmpty;
    final edited = _text.text != result.prompt;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;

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

    return Column(
      children: [
        SessionBand(
          onBack: widget.onBack,
          onMore: widget.onMore,
          bottomPadding: 14,
          center: BandStatusPill(ready: ready),
          bottom: keyboard
              ? const SizedBox.shrink()
              : const SizedBox(height: 32, child: TitikSusun(state: TitikState.tidy, seed: 88)),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!keyboard) ...[
                  Row(children: [
                    PurposeGlyph(GlyphKind.forResolved(s.purposeResolved), size: 24),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(meta,
                          overflow: TextOverflow.ellipsis, style: TamptType.support.copyWith(color: tc.textSecondary)),
                    ),
                  ]),
                  const SizedBox(height: 4),
                  if (!ready) _UnresolvedBanner(items: unresolved, onTap: _jumpTo),
                  if (result.refinements.isNotEmpty)
                    _RefinementRow(
                      items: result.refinements,
                      open: _refinementsOpen,
                      onToggle: () => setState(() => _refinementsOpen = !_refinementsOpen),
                    ),
                ],
                Expanded(
                  child: Container(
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
                        Align(
                          alignment: Alignment.centerRight,
                          child: Material(
                            color: tc.surfaceSunken,
                            shape: const StadiumBorder(),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: _toggleEdit,
                              child: Container(
                                height: 44,
                                padding: const EdgeInsets.only(left: 14, right: 16),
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
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            child: Row(children: [
              Expanded(
                child: PrimaryButton(
                  label: _copied ? 'Prompt disalin' : 'Salin prompt',
                  icon: _copied ? Symbols.check_rounded : Symbols.content_copy_rounded,
                  onPressed: empty ? null : _copy,
                ),
              ),
              const SizedBox(width: 12),
              SunkenIconButton(icon: Symbols.share_rounded, tooltip: 'Bagikan', onPressed: empty ? null : _share),
            ]),
          ),
        ),
      ],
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
                color: c.surfaceRaised.withValues(alpha: 0.6),
                shape: StadiumBorder(side: BorderSide(color: c.feedbackAttention)),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onTap(u.placeholder),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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
            child: SizedBox(
              height: 40,
              child: Row(children: [
                AnimatedRotation(
                  turns: open ? 0.25 : 0,
                  duration: const Duration(milliseconds: 180),
                  child: Icon(Symbols.chevron_right_rounded, size: 20, color: c.textSecondary),
                ),
                const SizedBox(width: 6),
                Text('${items.length} hal yang diperjelas', style: TamptType.support.copyWith(color: c.textPrimary)),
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
  const _EmptyPaper({required this.onRestore, required this.onWrite});
  final VoidCallback onRestore;
  final VoidCallback onWrite;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Symbols.draft_rounded, size: 32, color: c.textTertiary),
        const SizedBox(height: 8),
        Text('Kertas kosong', style: TamptType.labelButton.copyWith(color: c.textPrimary)),
        const SizedBox(height: 4),
        Text('Isi prompt sebelum menyalin atau membagikan.',
            textAlign: TextAlign.center, style: TamptType.support.copyWith(color: c.textSecondary)),
        const SizedBox(height: 12),
        SubtleTextButton(label: 'Kembalikan hasil awal', color: c.accentStrong, onPressed: onRestore),
        SubtleTextButton(label: 'Tulis sendiri', onPressed: onWrite),
      ]),
    );
  }
}
