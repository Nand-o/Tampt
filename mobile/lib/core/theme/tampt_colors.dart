import 'package:material_ui/material_ui.dart';

/// Token warna semantik Tampt R2 (palet Rimba & Kertas), sumber: variabel Figma `--tampt-*`.
@immutable
class TamptColors extends ThemeExtension<TamptColors> {
  const TamptColors({
    required this.surfaceCanvas,
    required this.surfaceRaised,
    required this.surfaceSunken,
    required this.surfaceStage,
    required this.surfaceStageElevated,
    required this.surfaceStagePill,
    required this.surfaceOnSelectedWell,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.textOnStage,
    required this.textOnStageMuted,
    required this.accentStrong,
    required this.accentTint,
    required this.accentDot,
    required this.accentDotHalo,
    required this.actionPrimary,
    required this.actionOnPrimary,
    required this.selectedFill,
    required this.selectedOnFill,
    required this.selectedCheck,
    required this.borderComposer,
    required this.borderHairline,
    required this.borderControl,
    required this.feedbackError,
    required this.feedbackErrorTint,
    required this.feedbackAttention,
    required this.feedbackAttentionTint,
    required this.feedbackAttentionOnStage,
    required this.feedbackAttentionStagePill,
    required this.scrim,
  });

  final Color surfaceCanvas;
  final Color surfaceRaised;
  final Color surfaceSunken;
  final Color surfaceStage;
  final Color surfaceStageElevated;
  final Color surfaceStagePill;
  final Color surfaceOnSelectedWell;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color textOnStage;
  final Color textOnStageMuted;
  final Color accentStrong;
  final Color accentTint;
  final Color accentDot;
  final Color accentDotHalo;
  final Color actionPrimary;
  final Color actionOnPrimary;
  final Color selectedFill;
  final Color selectedOnFill;
  final Color selectedCheck;
  final Color borderComposer;
  final Color borderHairline;
  final Color borderControl;
  final Color feedbackError;
  final Color feedbackErrorTint;
  final Color feedbackAttention;
  final Color feedbackAttentionTint;
  final Color feedbackAttentionOnStage;
  final Color feedbackAttentionStagePill;
  final Color scrim;

  static const light = TamptColors(
    surfaceCanvas: Color(0xFFF4F5EF),
    surfaceRaised: Color(0xFFFFFFFF),
    surfaceSunken: Color(0xFFE8EBE3),
    surfaceStage: Color(0xFF123A2B),
    surfaceStageElevated: Color(0xFF1A4B38),
    surfaceStagePill: Color(0x1FF4F5EF),
    surfaceOnSelectedWell: Color(0x1FF4F5EF),
    textPrimary: Color(0xFF121A16),
    textSecondary: Color(0xFF4A544E),
    textTertiary: Color(0xFF5E6862),
    textOnStage: Color(0xFFF4F5EF),
    textOnStageMuted: Color(0xFFA8C9B9),
    accentStrong: Color(0xFF1B6A47),
    accentTint: Color(0xFFDCF2E5),
    accentDot: Color(0xFF8EE6BA),
    accentDotHalo: Color(0x2E8EE6BA),
    actionPrimary: Color(0xFF121A16),
    actionOnPrimary: Color(0xFFF4F5EF),
    selectedFill: Color(0xFF121A16),
    selectedOnFill: Color(0xFFF4F5EF),
    selectedCheck: Color(0xFF8EE6BA),
    borderComposer: Color(0x00FFFFFF),
    borderHairline: Color(0xFFD3D9D0),
    borderControl: Color(0xFF7A847D),
    feedbackError: Color(0xFFA3242E),
    feedbackErrorTint: Color(0xFFFBE3E1),
    feedbackAttention: Color(0xFF855400),
    feedbackAttentionTint: Color(0xFFFAEFD3),
    feedbackAttentionOnStage: Color(0xFFF0C46A),
    feedbackAttentionStagePill: Color(0x29F0C46A),
    scrim: Color(0x7A121A16),
  );

  static const dark = TamptColors(
    surfaceCanvas: Color(0xFF0D1411),
    surfaceRaised: Color(0xFF161F1B),
    surfaceSunken: Color(0xFF1D2823),
    surfaceStage: Color(0xFF113627),
    surfaceStageElevated: Color(0xFF1A4B38),
    surfaceStagePill: Color(0x1FF4F5EF),
    surfaceOnSelectedWell: Color(0x1F121A16),
    textPrimary: Color(0xFFEDF1EC),
    textSecondary: Color(0xFFAEBAB3),
    textTertiary: Color(0xFF8F9C95),
    textOnStage: Color(0xFFEDF1EC),
    textOnStageMuted: Color(0xFFA8C9B9),
    accentStrong: Color(0xFF8EE6BA),
    accentTint: Color(0xFF173A2A),
    accentDot: Color(0xFF8EE6BA),
    accentDotHalo: Color(0x2E8EE6BA),
    actionPrimary: Color(0xFFEDF1EC),
    actionOnPrimary: Color(0xFF121A16),
    selectedFill: Color(0xFF8EE6BA),
    selectedOnFill: Color(0xFF121A16),
    selectedCheck: Color(0xFF121A16),
    borderComposer: Color(0xFF28332D),
    borderHairline: Color(0xFF28332D),
    borderControl: Color(0xFF7E8B83),
    feedbackError: Color(0xFFFFADA6),
    feedbackErrorTint: Color(0xFF3D1D1C),
    feedbackAttention: Color(0xFFF0C46A),
    feedbackAttentionTint: Color(0xFF3A2E12),
    feedbackAttentionOnStage: Color(0xFFF0C46A),
    feedbackAttentionStagePill: Color(0x29F0C46A),
    scrim: Color(0x99000000),
  );

  @override
  TamptColors copyWith() => this;

  @override
  TamptColors lerp(TamptColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return TamptColors(
      surfaceCanvas: l(surfaceCanvas, other.surfaceCanvas),
      surfaceRaised: l(surfaceRaised, other.surfaceRaised),
      surfaceSunken: l(surfaceSunken, other.surfaceSunken),
      surfaceStage: l(surfaceStage, other.surfaceStage),
      surfaceStageElevated: l(surfaceStageElevated, other.surfaceStageElevated),
      surfaceStagePill: l(surfaceStagePill, other.surfaceStagePill),
      surfaceOnSelectedWell: l(surfaceOnSelectedWell, other.surfaceOnSelectedWell),
      textPrimary: l(textPrimary, other.textPrimary),
      textSecondary: l(textSecondary, other.textSecondary),
      textTertiary: l(textTertiary, other.textTertiary),
      textOnStage: l(textOnStage, other.textOnStage),
      textOnStageMuted: l(textOnStageMuted, other.textOnStageMuted),
      accentStrong: l(accentStrong, other.accentStrong),
      accentTint: l(accentTint, other.accentTint),
      accentDot: l(accentDot, other.accentDot),
      accentDotHalo: l(accentDotHalo, other.accentDotHalo),
      actionPrimary: l(actionPrimary, other.actionPrimary),
      actionOnPrimary: l(actionOnPrimary, other.actionOnPrimary),
      selectedFill: l(selectedFill, other.selectedFill),
      selectedOnFill: l(selectedOnFill, other.selectedOnFill),
      selectedCheck: l(selectedCheck, other.selectedCheck),
      borderComposer: l(borderComposer, other.borderComposer),
      borderHairline: l(borderHairline, other.borderHairline),
      borderControl: l(borderControl, other.borderControl),
      feedbackError: l(feedbackError, other.feedbackError),
      feedbackErrorTint: l(feedbackErrorTint, other.feedbackErrorTint),
      feedbackAttention: l(feedbackAttention, other.feedbackAttention),
      feedbackAttentionTint: l(feedbackAttentionTint, other.feedbackAttentionTint),
      feedbackAttentionOnStage: l(feedbackAttentionOnStage, other.feedbackAttentionOnStage),
      feedbackAttentionStagePill: l(feedbackAttentionStagePill, other.feedbackAttentionStagePill),
      scrim: l(scrim, other.scrim),
    );
  }
}

extension TamptThemeX on BuildContext {
  TamptColors get tc => Theme.of(this).extension<TamptColors>()!;
}
