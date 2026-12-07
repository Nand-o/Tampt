import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

/// Umumkan peristiwa penting satu kali ke pembaca layar (pertanyaan baru, salin, laporan terkirim).
void announceOnce(BuildContext context, String message) {
  final view = View.maybeOf(context);
  if (view == null) return;
  unawaited(SemanticsService.sendAnnouncement(view, message, Directionality.of(context)));
}
