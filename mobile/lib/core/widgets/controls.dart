import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tampt_colors.dart';
import '../theme/tampt_type.dart';

/// Action/Button Primary: kapsul 56 dp, action/primary. Tanpa tanda panah.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.label, this.onPressed, this.icon, this.busy = false});
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    final enabled = onPressed != null && !busy;
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: label,
      onTap: enabled ? onPressed : null,
      child: ExcludeSemantics(
        child: Material(
          color: enabled ? c.actionPrimary : c.actionPrimary.withValues(alpha: 0.38),
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled ? onPressed : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (busy)
                      SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: c.actionOnPrimary),
                      )
                    else if (icon != null)
                      Icon(icon, size: 20, color: c.actionOnPrimary),
                    if (busy || icon != null) const SizedBox(width: 8),
                    Flexible(
                      child: Text(label,
                          overflow: TextOverflow.ellipsis,
                          style: TamptType.labelButton.copyWith(color: c.actionOnPrimary)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Action/Button TextSubtle: tombol teks 48 dp.
class SubtleTextButton extends StatelessWidget {
  const SubtleTextButton({super.key, required this.label, this.onPressed, this.color});
  final String label;
  final VoidCallback? onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        shape: const StadiumBorder(),
        foregroundColor: color ?? c.textSecondary,
        textStyle: TamptType.labelButton,
      ),
      child: Text(label),
    );
  }
}

/// Action/IconButton Sunken: lingkaran 56 dp di sebelah CTA.
class SunkenIconButton extends StatelessWidget {
  const SunkenIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.semanticsLabel,
    this.onPressed,
    this.size = 56,
  });
  final IconData icon;
  final String tooltip;
  final String? semanticsLabel;
  final VoidCallback? onPressed;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        container: true,
        button: true,
        enabled: onPressed != null,
        label: semanticsLabel ?? tooltip,
        onTap: onPressed,
        child: ExcludeSemantics(
          child: Material(
            color: c.surfaceSunken,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              child: SizedBox.square(dimension: size, child: Icon(icon, size: 22, color: c.textPrimary)),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tombol ikon transparan ≥48 dp di atas stage.
class StageIconButton extends StatelessWidget {
  const StageIconButton({super.key, required this.icon, required this.tooltip, this.onPressed, this.filled = false});
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        container: true,
        button: true,
        enabled: onPressed != null,
        label: tooltip,
        onTap: onPressed,
        child: ExcludeSemantics(
          child: Material(
            color: filled ? c.surfaceStagePill : Colors.transparent,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              child: SizedBox.square(dimension: 48, child: Icon(icon, size: 22, color: c.textOnStage)),
            ),
          ),
        ),
      ),
    );
  }
}

/// Action/StagePill: pil kontrol di atas stage Rimba (Riwayat, Buat sekarang), target sentuh ≥48 dp.
class StagePill extends StatelessWidget {
  const StagePill({super.key, required this.label, this.icon, this.onPressed, this.semanticsLabel});
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    final fg = onPressed == null ? c.textOnStage.withValues(alpha: 0.5) : c.textOnStage;
    return Semantics(
      container: true,
      button: true,
      enabled: onPressed != null,
      label: semanticsLabel ?? label,
      onTap: onPressed,
      child: ExcludeSemantics(
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onPressed,
            customBorder: const StadiumBorder(),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              child: Center(
                widthFactor: 1,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: EdgeInsets.fromLTRB(icon == null ? 16 : 14, 10, 16, 10),
                  decoration: BoxDecoration(color: c.surfaceStagePill, borderRadius: BorderRadius.circular(999)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (icon != null) ...[Icon(icon, size: 18, color: fg), const SizedBox(width: 6)],
                    Flexible(
                      child: Text(label, overflow: TextOverflow.ellipsis, style: TamptType.support.copyWith(color: fg)),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Choice/Slab: pilihan r20 min 64 dp. Selected berubah total (Tinta penuh + cek Mint; Dark: Mint penuh).
class ChoiceSlab extends StatelessWidget {
  const ChoiceSlab({
    super.key,
    required this.label,
    this.subtitle,
    this.leading,
    this.leadingIcon,
    this.leadingSpacing = 12,
    this.selected = false,
    this.onTap,
    this.destructive = false,
  });

  final String label;
  final String? subtitle;
  final Widget? leading;
  final IconData? leadingIcon;
  final double leadingSpacing;
  final bool selected;
  final VoidCallback? onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final c = context.tc;
    final fg = selected ? c.selectedOnFill : (destructive ? c.feedbackError : c.textPrimary);
    final sub = selected ? c.selectedOnFill.withValues(alpha: 0.78) : c.textSecondary;
    Widget? lead = leading;
    if (lead == null && leadingIcon != null) {
      lead = Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: selected ? c.surfaceOnSelectedWell : (destructive ? c.feedbackErrorTint : c.surfaceRaised),
        ),
        child: Icon(leadingIcon, size: 19,
            color: selected ? c.selectedCheck : (destructive ? c.feedbackError : c.accentStrong)),
      );
    }
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      child: Material(
        color: selected ? c.selectedFill : c.surfaceSunken,
        borderRadius: BorderRadius.circular(TamptRadius.slab),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onTap!();
                },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
              child: Row(children: [
                if (lead != null) ...[lead, SizedBox(width: leadingSpacing)],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(label, style: TamptType.labelOption.copyWith(color: fg)),
                      if (subtitle != null) Text(subtitle!, style: TamptType.support.copyWith(color: sub)),
                    ],
                  ),
                ),
                if (selected)
                  Container(
                    width: 28,
                    height: 28,
                    margin: const EdgeInsets.only(left: 8),
                    decoration: BoxDecoration(shape: BoxShape.circle, color: c.surfaceOnSelectedWell),
                    child: Icon(Symbols.check_rounded, size: 18, color: c.selectedCheck),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet Tampt dengan judul (title/sheet) dan deskripsi opsional.
Future<T?> showTamptSheet<T>(
  BuildContext context, {
  required String title,
  String? description,
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) {
      final c = ctx.tc;
      return Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(ctx).bottom),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(header: true, child: Text(title, style: TamptType.titleSheet.copyWith(color: c.textPrimary))),
              if (description != null) ...[
                const SizedBox(height: 8),
                Text(description, style: TamptType.support.copyWith(color: c.textSecondary)),
              ],
              const SizedBox(height: 16),
              builder(ctx),
            ],
          ),
        ),
      );
    },
  );
}

/// Dialog konfirmasi sederhana. Mengembalikan true bila dikonfirmasi.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = false,
}) async {
  final c = context.tc;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        SubtleTextButton(label: 'Batal', onPressed: () => Navigator.pop(ctx, false)),
        SubtleTextButton(
          label: confirmLabel,
          color: destructive ? c.feedbackError : c.accentStrong,
          onPressed: () => Navigator.pop(ctx, true),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Penghitung karakter gaya data (IBM Plex Mono 13) dengan pemisah ribuan Indonesia.
String formatCount(int n) {
  final s = n.toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
    buf.write(s[i]);
  }
  return buf.toString();
}
