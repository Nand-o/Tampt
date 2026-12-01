import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../core/theme/tampt_colors.dart';
import '../../core/theme/tampt_type.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/titik_susun.dart';
import 'session_band.dart';
import 'session_controller.dart';

/// CL-01..06 · Klarifikasi: satu pertanyaan, opsi bila berguna, serta jawaban bebas.
class ClarifyView extends StatefulWidget {
  const ClarifyView({
    super.key,
    required this.controller,
    required this.onBack,
    required this.onMore,
    required this.onEditIdea,
  });

  final SessionController controller;
  final VoidCallback onBack;
  final VoidCallback onMore;
  final VoidCallback onEditIdea;

  @override
  State<ClarifyView> createState() => _ClarifyViewState();
}

class _ClarifyViewState extends State<ClarifyView> {
  final _note = TextEditingController();
  final _noteFocus = FocusNode();
  String? _selected;
  String? _questionId;

  SessionController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _restore(); // juga memasang listener catatan
  }

  @override
  void didUpdateWidget(ClarifyView old) {
    super.didUpdateWidget(old);
    _restore();
  }

  /// Pulihkan pilihan dan catatan dari draf jawaban tersimpan saat pertanyaan berganti.
  void _restore() {
    final q = c.session?.pendingQuestion;
    if (q == null || q.id == _questionId) return;
    _questionId = q.id;
    final draft = c.session?.draftAnswer ?? '';
    _selected = null;
    var note = draft;
    for (final o in q.options) {
      if (draft == o || draft.startsWith('$o — ')) {
        _selected = o;
        note = draft.length > o.length ? draft.substring(o.length + 3) : '';
        break;
      }
    }
    _note.removeListener(_persist);
    _note.text = note;
    _note.addListener(_persist);
  }

  String get _answer {
    final note = _note.text.trim();
    if (_selected != null && note.isNotEmpty) return '$_selected — $note';
    return _selected ?? note;
  }

  bool get _tooLong => _note.text.length > AppConfig.maxAnswerChars;

  void _persist() {
    setState(() {});
    c.setDraftAnswer(_answer);
  }

  @override
  void dispose() {
    _note.dispose();
    _noteFocus.dispose();
    super.dispose();
  }

  IconData? _iconFor(String option) {
    final o = option.toLowerCase();
    if (o.contains('latihan') || o.contains('soal') || o.contains('kuis')) return Symbols.quiz_rounded;
    if (o.contains('ringkas') || o.contains('poin')) return Symbols.format_list_bulleted_rounded;
    if (o.contains('konsep') || o.contains('penjelasan') || o.contains('jelaskan')) return Symbols.menu_book_rounded;
    if (o.contains('whatsapp') || o.contains('pesan') || o.contains('grup')) return Symbols.chat_rounded;
    if (o.contains('email') || o.contains('surat')) return Symbols.mail_rounded;
    if (o.contains('flutter') || o.contains('python') || o.contains('java') || o.contains('kode')) {
      return Symbols.code_rounded;
    }
    if (o.contains('formal') || o.contains('santai') || o.contains('ramah')) return Symbols.record_voice_over_rounded;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final tc = context.tc;
    final s = c.session!;
    final q = s.pendingQuestion!;
    final position = s.turns.length + 1;
    final limit = s.depth.limit;
    final overLimit = position > limit;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final canContinue = _answer.isNotEmpty && !_tooLong && !c.busy;

    return Column(
      children: [
        SessionBand(
          onBack: widget.onBack,
          onMore: widget.onMore,
          center: BandStatusText(
            overLimit ? 'Pertanyaan $position · batas ${s.depth.label} tercapai' : 'Pertanyaan $position · hingga $limit',
          ),
          bottom: keyboard
              ? const SizedBox.shrink()
              : Row(children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: ProgressCapsules(total: overLimit ? position : limit, current: position),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  StagePill(label: 'Buat sekarang', onPressed: c.busy ? null : c.finalizeNow),
                ]),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            children: [
              Row(children: [
                PurposeGlyph(GlyphKind.forResolved(s.purposeResolved)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Idemu: "${s.initialInput}"',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TamptType.support.copyWith(color: tc.textSecondary)),
                ),
                const SizedBox(width: 8),
                Material(
                  color: tc.surfaceSunken,
                  shape: const StadiumBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: c.busy ? null : widget.onEditIdea,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      child: Text('Ubah', semanticsLabel: 'Ubah idemu',
                          style: TamptType.labelButton.copyWith(color: tc.accentStrong)),
                    ),
                  ),
                ),
              ]),
              const SizedBox(height: 24),
              Semantics(
                header: true,
                liveRegion: true,
                child: Text(q.text, style: TamptType.displayQuestion.copyWith(color: tc.textPrimary)),
              ),
              const SizedBox(height: 24),
              for (final o in q.options) ...[
                ChoiceSlab(
                  label: o,
                  leadingIcon: _iconFor(o),
                  selected: _selected == o,
                  onTap: () {
                    setState(() => _selected = _selected == o ? null : o);
                    c.setDraftAnswer(_answer);
                  },
                ),
                const SizedBox(height: 8),
              ],
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: _AnswerField(
                  controller: _note,
                  focus: _noteFocus,
                  hint: q.options.isEmpty ? 'Tulis jawabanmu' : (_selected != null ? 'Tambah catatan (opsional)' : 'Atau tulis jawabanmu sendiri'),
                  tooLong: _tooLong,
                  onSubmitted: canContinue ? () => c.answer(_answer) : null,
                ),
              ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            child: Row(children: [
              SubtleTextButton(label: 'Lewati', onPressed: c.busy ? null : c.skip),
              const Spacer(),
              SizedBox(
                width: 220,
                child: PrimaryButton(
                  label: 'Lanjut',
                  busy: c.busy,
                  onPressed: canContinue ? () => c.answer(_answer) : null,
                ),
              ),
            ]),
          ),
        ),
      ],
    );
  }
}

/// Input/Answer: field jawaban bebas (surface/sunken, border/control, counter data).
class _AnswerField extends StatelessWidget {
  const _AnswerField({
    required this.controller,
    required this.focus,
    required this.hint,
    required this.tooLong,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final String hint;
  final bool tooLong;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    final border = tooLong ? c.feedbackError : c.borderControl;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        constraints: const BoxConstraints(minHeight: 58),
        padding: const EdgeInsets.fromLTRB(18, 10, 10, 10),
        decoration: BoxDecoration(
          color: c.surfaceSunken,
          borderRadius: BorderRadius.circular(TamptRadius.slab),
          border: Border.all(color: border, width: tooLong ? 1.5 : 1),
        ),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focus,
              minLines: 1,
              maxLines: 5,
              textCapitalization: TextCapitalization.sentences,
              style: TamptType.bodyDefault.copyWith(color: c.textPrimary),
              decoration: InputDecoration.collapsed(
                hintText: hint,
                hintStyle: TamptType.bodyDefault.copyWith(color: c.textSecondary),
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: focus.requestFocus,
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: c.surfaceRaised, shape: BoxShape.circle),
              child: Icon(Symbols.edit_rounded, size: 18, color: c.textSecondary),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 6),
      Row(children: [
        if (tooLong)
          Expanded(
            child: Text('Maksimal ${AppConfig.maxAnswerChars} karakter.',
                style: TamptType.support.copyWith(color: c.feedbackError)),
          )
        else
          const Spacer(),
        Text('${controller.text.length}/${AppConfig.maxAnswerChars}',
            style: TamptType.data.copyWith(color: tooLong ? c.feedbackError : c.textTertiary)),
      ]),
    ]);
  }
}
