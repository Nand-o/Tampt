import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../core/text_limits.dart';
import '../../core/theme/tampt_colors.dart';
import '../../core/theme/tampt_type.dart';

const _separator = ' — ';

String _answerPrefix(String? option) =>
    option == null ? '' : '$option$_separator';

({String? option, String note}) splitAnswer(String text, List<String> options) {
  for (final option in options) {
    if (text == option) return (option: option, note: '');
    final prefix = _answerPrefix(option);
    if (text.startsWith(prefix)) {
      return (option: option, note: text.substring(prefix.length));
    }
  }
  return (option: null, note: text);
}

String combineAnswer(String? option, String note) {
  final trimmed = note.trim();
  return trimmed.isEmpty ? option ?? '' : '${_answerPrefix(option)}$trimmed';
}

int answerNoteLimit(String? option) =>
    AppConfig.maxAnswerChars - countChars(_answerPrefix(option));

String answerNoteHint(List<String> options, String? selected) {
  if (options.isEmpty) return 'Tulis jawabanmu';
  return selected != null
      ? 'Tambah catatan (opsional)'
      : 'Atau tulis jawabanmu sendiri';
}

IconData? answerOptionIcon(
  String option, {
  IconData conceptIcon = Symbols.menu_book_rounded,
}) {
  final o = option.toLowerCase();
  if (o.contains('latihan') || o.contains('soal') || o.contains('kuis')) {
    return Symbols.quiz_rounded;
  }
  if (o.contains('ringkas') || o.contains('poin')) {
    return Symbols.format_list_bulleted_rounded;
  }
  if (o.contains('konsep') ||
      o.contains('penjelasan') ||
      o.contains('jelaskan')) {
    return conceptIcon;
  }
  if (o.contains('whatsapp') || o.contains('pesan') || o.contains('grup')) {
    return Symbols.chat_rounded;
  }
  if (o.contains('email') || o.contains('surat')) return Symbols.mail_rounded;
  if (o.contains('flutter') ||
      o.contains('python') ||
      o.contains('java') ||
      o.contains('kode')) {
    return Symbols.code_rounded;
  }
  if (o.contains('formal') || o.contains('santai') || o.contains('ramah')) {
    return Symbols.record_voice_over_rounded;
  }
  return null;
}

/// Input/Answer: field jawaban bebas (surface/sunken, border/control, counter data).
class AnswerField extends StatelessWidget {
  const AnswerField({
    super.key,
    required this.controller,
    required this.focus,
    required this.hint,
    required this.noteLimit,
    required this.tooLong,
    this.enabled = true,
    this.onChanged,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final String hint;
  final int noteLimit;
  final bool tooLong;
  final bool enabled;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    final border = tooLong ? c.feedbackError : c.borderControl;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          constraints: const BoxConstraints(minHeight: 58),
          padding: const EdgeInsets.fromLTRB(18, 10, 10, 10),
          decoration: BoxDecoration(
            color: c.surfaceSunken,
            borderRadius: BorderRadius.circular(TamptRadius.slab),
            border: Border.all(color: border, width: tooLong ? 1.5 : 1),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focus,
                  enabled: enabled,
                  onChanged: onChanged,
                  minLines: 1,
                  maxLines: 5,
                  textCapitalization: TextCapitalization.sentences,
                  style: TamptType.bodyDefault.copyWith(color: c.textPrimary),
                  decoration: InputDecoration.collapsed(
                    hintText: hint,
                    hintStyle: TamptType.bodyDefault.copyWith(
                      color: c.textSecondary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: enabled ? focus.requestFocus : null,
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: c.surfaceRaised,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Symbols.edit_rounded,
                    size: 18,
                    color: c.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            if (tooLong)
              Expanded(
                child: Text(
                  'Maksimal $noteLimit karakter.',
                  style: TamptType.support.copyWith(color: c.feedbackError),
                ),
              )
            else
              const Spacer(),
            Text(
              '${countChars(controller.text.trim())}/$noteLimit',
              style: TamptType.data.copyWith(
                color: tooLong ? c.feedbackError : c.textTertiary,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
