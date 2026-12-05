import 'package:material_ui/material_ui.dart';

/// Gaya teks Tampt R2. Plus Jakarta Sans untuk antarmuka, IBM Plex Mono untuk suara Tampt & data.
abstract final class TamptType {
  static const sans = 'PlusJakartaSans';
  static const mono = 'IBMPlexMono';

  static TextStyle _t(String family, FontWeight w, double size, double line, [double lsPercent = 0]) =>
      TextStyle(
        fontFamily: family,
        fontWeight: w,
        fontSize: size,
        height: line / size,
        letterSpacing: size * lsPercent / 100,
        leadingDistribution: TextLeadingDistribution.even,
      );

  static final displayStage = _t(mono, FontWeight.w500, 30, 38, -1);

  /// R2-BP-360: layar ≤360 dp memakai 26/33.
  static final displayStageCompact = _t(mono, FontWeight.w500, 26, 33, -1);
  static final displayQuestion = _t(mono, FontWeight.w500, 22, 30);

  /// Dipakai otomatis bila pertanyaan > 100 karakter agar tetap lega di layar HP.
  static final displayQuestionLong = _t(sans, FontWeight.w600, 20, 28);
  static final wordmark = _t(mono, FontWeight.w600, 20, 24, -2);
  static final data = _t(mono, FontWeight.w400, 13, 16).copyWith(
    fontFeatures: const [FontFeature.tabularFigures()],
  );
  static final bodyComposer = _t(sans, FontWeight.w400, 18, 26);
  static final bodyDefault = _t(sans, FontWeight.w400, 16, 24);
  static final bodyPaper = _t(sans, FontWeight.w400, 16, 26);
  static final support = _t(sans, FontWeight.w400, 14, 20);
  static final labelButton = _t(sans, FontWeight.w600, 16, 20);
  static final labelOption = _t(sans, FontWeight.w500, 17, 24);
  static final titleSheet = _t(sans, FontWeight.w600, 20, 26);
  static final titleScreen = _t(sans, FontWeight.w700, 26, 32, -1);
}

abstract final class TamptRadius {
  static const pill = 999.0;
  static const stage = 32.0;
  static const sheet = 28.0;
  static const paper = 24.0;
  static const slab = 20.0;
  static const field = 16.0;
}

abstract final class TamptShadow {
  static const composer = [BoxShadow(color: Color(0x1A121A16), offset: Offset(0, 8), blurRadius: 24)];
  static const sheet = [BoxShadow(color: Color(0x1F121A16), offset: Offset(0, -8), blurRadius: 24)];
}
