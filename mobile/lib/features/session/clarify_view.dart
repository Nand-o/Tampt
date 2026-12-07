import 'package:material_ui/material_ui.dart';

import '../../core/a11y.dart';
import '../../core/config.dart';
import '../../core/text_limits.dart';
import '../../core/theme/tampt_colors.dart';
import '../../core/theme/tampt_type.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/titik_susun.dart';
import '../../data/models.dart';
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
    this.keyboardOpen,
  });

  final SessionController controller;
  final VoidCallback onBack;
  final VoidCallback onMore;
  final VoidCallback onEditIdea;
  final ValueChanged<String>? onAnswer;
  final VoidCallback? onSkip;
  final VoidCallback? onFinalizeNow;
  final bool? keyboardOpen;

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
    final s = c.session;
    final q = s?.pendingQuestion;
    if (s == null || q == null || q.id == _questionId) return;
    _questionId = q.id;
    final parts = splitAnswer(s.draftAnswer ?? '', q.options);
    _selected = parts.option;
    _note.removeListener(_persist);
    _note.text = parts.note;
    _note.addListener(_persist);
    final position = s.turns.length + 1;
    final limit = s.depth.limit;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _questionId != q.id) return;
      announceOnce(context, 'Pertanyaan $position, hingga $limit. ${q.text}');
    });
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
    final skippedPositions = {
      for (final t in s.turns)
        if (t.outcome == TurnOutcome.skipped) t.position,
    };
    final keyboard = widget.keyboardOpen ?? (MediaQuery.viewInsetsOf(context).bottom > 0);
    final gutter = MediaQuery.sizeOf(context).width <= 360 ? 16.0 : 20.0;
    final answer = _answer;
    final canContinue = isValidAnswer(answer) && !c.busy;
    final canFinalize = !c.busy && (answer.isEmpty || canContinue);
    final noteLimit = answerNoteLimit(_selected);

    return Column(
      children: [
        SessionBand(
          onBack: widget.onBack,
          onMore: widget.onMore,
          bottomPadding: keyboard ? 8 : 20,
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
                        child: ProgressCapsules(
                          total: overLimit ? position : limit,
                          current: position,
                          skippedPositions: skippedPositions,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: StagePill(
                        label: 'Buat sekarang',
                        onPressed: canFinalize ? (widget.onFinalizeNow ?? c.finalizeNow) : null,
                      ),
                    ),
                  ),
                ]),
        ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(gutter, 20, gutter, 12),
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
                Semantics(
                  container: true,
                  button: true,
                  enabled: !c.busy,
                  label: 'Ubah idemu',
                  onTap: c.busy ? null : widget.onEditIdea,
                  child: ExcludeSemantics(
                    child: Material(
                      color: tc.surfaceSunken,
                      shape: const StadiumBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: c.busy ? null : widget.onEditIdea,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              child: Text('Ubah', style: TamptType.labelButton.copyWith(color: tc.accentStrong)),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ]),
              const SizedBox(height: 24),
              Semantics(
                header: true,
                child: Text(
                  q.text,
                  style: (q.text.length > 100 ? TamptType.displayQuestionLong : TamptType.displayQuestion)
                      .copyWith(color: tc.textPrimary),
                ),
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
            padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 8),
            child: Row(children: [
              SubtleTextButton(label: 'Lewati', onPressed: c.busy ? null : (widget.onSkip ?? c.skip)),
              const SizedBox(width: 12),
              Expanded(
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
