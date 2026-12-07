import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../core/text_limits.dart';
import '../../core/theme/tampt_colors.dart';
import '../../core/theme/tampt_type.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/titik_susun.dart';
import 'session_answer.dart';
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
    this.onAnswer,
    this.onSkip,
    this.onFinalizeNow,
  });

  final SessionController controller;
  final VoidCallback onBack;
  final VoidCallback onMore;
  final VoidCallback onEditIdea;
  final ValueChanged<String>? onAnswer;
  final VoidCallback? onSkip;
  final VoidCallback? onFinalizeNow;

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
    final parts = splitAnswer(c.session?.draftAnswer ?? '', q.options);
    _selected = parts.option;
    _note.removeListener(_persist);
    _note.text = parts.note;
    _note.addListener(_persist);
  }

  String get _answer => combineAnswer(_selected, _note.text);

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

  @override
  Widget build(BuildContext context) {
    final tc = context.tc;
    final s = c.session!;
    final q = s.pendingQuestion!;
    final position = s.turns.length + 1;
    final limit = s.depth.limit;
    final overLimit = position > limit;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final answer = _answer;
    final canContinue = isValidAnswer(answer) && !c.busy;
    final canFinalize = !c.busy && (answer.isEmpty || canContinue);
    final noteLimit = answerNoteLimit(_selected);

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
                  StagePill(
                    label: 'Buat sekarang',
                    onPressed: canFinalize ? (widget.onFinalizeNow ?? c.finalizeNow) : null,
                  ),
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
                  leadingIcon: answerOptionIcon(o),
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
                child: AnswerField(
                  controller: _note,
                  focus: _noteFocus,
                  hint: answerNoteHint(q.options, _selected),
                  noteLimit: noteLimit,
                  tooLong: countChars(answer) > AppConfig.maxAnswerChars,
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
              SubtleTextButton(label: 'Lewati', onPressed: c.busy ? null : (widget.onSkip ?? c.skip)),
              const Spacer(),
              SizedBox(
                width: 220,
                child: PrimaryButton(
                  label: 'Lanjut',
                  busy: c.busy,
                  onPressed: canContinue ? () => (widget.onAnswer ?? c.answer)(answer) : null,
                ),
              ),
            ]),
          ),
        ),
      ],
    );
  }
}
