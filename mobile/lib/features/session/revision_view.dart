import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../core/text_limits.dart';
import '../../core/theme/tampt_colors.dart';
import '../../core/theme/tampt_type.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/controls.dart';
import '../../data/models.dart';
import 'session_answer.dart';

/// REV-01 · Idemu dan jawaban klarifikasi yang sudah tercatat.
class RevisionReviewView extends StatelessWidget {
  const RevisionReviewView({
    super.key,
    required this.session,
    required this.onEditIdea,
    required this.onSave,
  });

  final Session session;
  final Future<bool> Function(BuildContext) onEditIdea;
  final Future<bool> Function(int, String) onSave;

  Future<void> _editAnswer(BuildContext context, Turn turn) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => RevisionAnswerView(
          turn: turn,
          replacesEditedPrompt: session.isEdited,
          onSave: (answer) => onSave(turn.position, answer),
        ),
      ),
    );
    if (saved == true && context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    final resolved = session.purposeResolved;
    final glyph = resolved == null
        ? GlyphKind.forPurpose(session.purpose)
        : GlyphKind.forResolved(resolved);
    return _RevisionLayout(
      title: 'Tinjau jawabanmu',
      onBack: () => Navigator.of(context).pop(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(
              color: c.surfaceRaised,
              border: Border.all(color: c.borderComposer),
              borderRadius: BorderRadius.circular(TamptRadius.paper),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    PurposeGlyph(glyph, size: 24),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${resolved?.label ?? session.purpose.label} · ${session.depth.label}',
                        style: TamptType.support.copyWith(
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                    _EditButton(
                      label: 'Ubah ide atau tujuan',
                      onPressed: () async {
                        final saved = await onEditIdea(context);
                        if (saved && context.mounted) {
                          Navigator.of(context).pop();
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  '"${session.initialInput}"',
                  style: TamptType.labelOption.copyWith(color: c.textPrimary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Jawaban klarifikasi',
            style: TamptType.support.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 18),
          if (session.turns.isEmpty)
            Text(
              'Belum ada jawaban klarifikasi.',
              style: TamptType.bodyDefault.copyWith(color: c.textSecondary),
            ),
          for (final turn in session.turns) ...[
            _ReviewedTurn(turn: turn, onEdit: () => _editAnswer(context, turn)),
            Divider(height: 1, color: c.borderHairline),
          ],
        ],
      ),
    );
  }
}

class _ReviewedTurn extends StatelessWidget {
  const _ReviewedTurn({required this.turn, required this.onEdit});
  final Turn turn;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    final skipped = turn.outcome == TurnOutcome.skipped || turn.answer == null;
    final scheme = Theme.of(context).brightness == Brightness.dark
        ? 'dark'
        : 'light';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Pertanyaan ${turn.position}',
                  style: TamptType.data.copyWith(color: c.textTertiary),
                ),
              ),
              _EditButton(
                label: 'Ubah jawaban ke-${turn.position}',
                onPressed: onEdit,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            turn.question,
            style: TamptType.support.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 6),
          if (skipped)
            Row(
              children: [
                SizedBox.square(
                  dimension: 8,
                  child: SvgPicture.asset(
                    'assets/brand/skipped_$scheme.svg',
                    excludeFromSemantics: true,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Dilewati',
                    style: TamptType.labelOption.copyWith(
                      color: c.textTertiary,
                    ),
                  ),
                ),
              ],
            )
          else
            Text(
              turn.answer!,
              style: TamptType.labelOption.copyWith(color: c.textPrimary),
            ),
        ],
      ),
    );
  }
}

class _EditButton extends StatelessWidget {
  const _EditButton({required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        backgroundColor: c.surfaceSunken,
        foregroundColor: c.accentStrong,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        minimumSize: const Size(48, 48),
        textStyle: TamptType.support,
        shape: const StadiumBorder(),
      ),
      child: Text('Ubah', semanticsLabel: label),
    );
  }
}

/// REV-02 · Sunting satu jawaban, lalu simpan cabang baru.
class RevisionAnswerView extends StatefulWidget {
  const RevisionAnswerView({
    super.key,
    required this.turn,
    required this.replacesEditedPrompt,
    required this.onSave,
  });

  final Turn turn;
  final bool replacesEditedPrompt;
  final Future<bool> Function(String) onSave;

  @override
  State<RevisionAnswerView> createState() => _RevisionAnswerViewState();
}

class _RevisionAnswerViewState extends State<RevisionAnswerView> {
  late final TextEditingController _note;
  final _focus = FocusNode();
  String? _selected;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final draft = splitAnswer(widget.turn.answer ?? '', widget.turn.options);
    _selected = draft.option;
    _note = TextEditingController(text: draft.note);
  }

  @override
  void dispose() {
    _note.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _save(String answer) async {
    if (_saving) return;
    _focus.unfocus();
    setState(() => _saving = true);
    final saved = await widget.onSave(answer);
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved) {
      Navigator.of(context).pop(true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Perubahan belum tersimpan. Coba lagi.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    final turn = widget.turn;
    final answer = combineAnswer(_selected, _note.text);
    final canSave = !_saving && answer != turn.answer && isValidAnswer(answer);
    final cancel = _saving ? null : () => Navigator.of(context).pop();
    return PopScope(
      canPop: !_saving,
      child: _RevisionLayout(
        title: 'Ubah jawaban',
        onBack: cancel,
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: c.feedbackAttentionTint,
                borderRadius: BorderRadius.circular(TamptRadius.field),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Symbols.warning_amber_rounded,
                    size: 20,
                    color: c.feedbackAttention,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pertanyaan setelah ini dan hasilnya akan disusun ulang.',
                          style: TamptType.support.copyWith(
                            color: c.textPrimary,
                          ),
                        ),
                        if (widget.replacesEditedPrompt) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Hasil yang sudah kamu edit akan diganti.',
                            style: TamptType.support.copyWith(
                              color: c.textPrimary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              turn.question,
              style: (turn.question.length > 100 ? TamptType.displayQuestionLong : TamptType.displayQuestion)
                  .copyWith(color: c.textPrimary),
            ),
            const SizedBox(height: 18),
            for (final option in turn.options) ...[
              ChoiceSlab(
                label: option,
                leadingIcon: answerOptionIcon(
                  option,
                  conceptIcon: Symbols.auto_stories_rounded,
                ),
                leadingSpacing: 0,
                selected: _selected == option,
                onTap: _saving
                    ? null
                    : () => setState(
                        () => _selected = _selected == option ? null : option,
                      ),
              ),
              const SizedBox(height: 8),
            ],
            AnswerField(
              controller: _note,
              focus: _focus,
              hint: answerNoteHint(turn.options, _selected),
              noteLimit: answerNoteLimit(_selected),
              tooLong: countChars(answer) > AppConfig.maxAnswerChars,
              enabled: !_saving,
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
        actions: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              SubtleTextButton(label: 'Batal', onPressed: cancel),
              const SizedBox(width: 8),
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 224),
                  child: PrimaryButton(
                    label: 'Simpan perubahan',
                    busy: _saving,
                    onPressed: canSave ? () => _save(answer) : null,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RevisionLayout extends StatelessWidget {
  const _RevisionLayout({
    required this.title,
    required this.onBack,
    required this.body,
    this.actions,
  });
  final String title;
  final VoidCallback? onBack;
  final Widget body;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: c.surfaceCanvas,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 20, 8),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: onBack,
                      tooltip: 'Kembali',
                      color: c.textPrimary,
                      icon: const Icon(Symbols.arrow_back_rounded, size: 22),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          title,
                          style: TamptType.titleSheet.copyWith(
                            color: c.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(child: body),
              ?actions,
            ],
          ),
        ),
      ),
    );
  }
}
