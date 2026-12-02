import 'package:material_ui/material_ui.dart';

import 'tampt_colors.dart';
import 'tampt_type.dart';

ThemeData buildTamptTheme(Brightness brightness) {
  final c = brightness == Brightness.dark ? TamptColors.dark : TamptColors.light;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.actionPrimary,
    onPrimary: c.actionOnPrimary,
    secondary: c.accentStrong,
    onSecondary: c.surfaceCanvas,
    error: c.feedbackError,
    onError: c.surfaceCanvas,
    surface: c.surfaceCanvas,
    onSurface: c.textPrimary,
    surfaceContainerLowest: c.surfaceRaised,
    surfaceContainerHighest: c.surfaceSunken,
    outline: c.borderControl,
    outlineVariant: c.borderHairline,
    scrim: c.scrim,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.surfaceCanvas,
    fontFamily: TamptType.sans,
    extensions: [c],
    splashFactory: InkSparkle.splashFactory,
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.accentStrong,
      selectionColor: c.accentDot.withValues(alpha: 0.4),
      selectionHandleColor: c.accentStrong,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surfaceRaised,
      modalBarrierColor: c.scrim,
      showDragHandle: true,
      dragHandleColor: c.borderControl,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(TamptRadius.sheet)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surfaceRaised,
      barrierColor: c.scrim,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(TamptRadius.sheet)),
      titleTextStyle: TamptType.titleSheet.copyWith(color: c.textPrimary),
      contentTextStyle: TamptType.bodyDefault.copyWith(color: c.textSecondary),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.actionPrimary,
      contentTextStyle: TamptType.support.copyWith(color: c.actionOnPrimary),
      actionTextColor: c.accentDot,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(TamptRadius.field)),
    ),
    dividerTheme: DividerThemeData(color: c.borderHairline, thickness: 1, space: 1),
  );
}
