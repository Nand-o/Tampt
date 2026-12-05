import 'config.dart';

/// Hitung Unicode code point seperti validator panjang di backend.
int countChars(String text) => text.runes.length;

bool isValidAnswer(String answer) =>
    answer.trim().isNotEmpty && countChars(answer) <= AppConfig.maxAnswerChars;
