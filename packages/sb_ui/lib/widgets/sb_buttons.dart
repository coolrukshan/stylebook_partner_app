import 'package:flutter/material.dart';

import '../theme/sb_theme.dart';

/// Secondary action: white pill with a strong border. Used beside a [SbPrimaryButton].
class SbSecondaryButton extends StatelessWidget {
  const SbSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.expand = true,
    this.compact = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool expand;

  /// Narrower padding, for three buttons in one row.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: Opacity(
        opacity: enabled ? 1 : SbTokens.disabledOpacity,
        child: Material(
          color: SbColors.surface,
          shape: const StadiumBorder(side: BorderSide(color: SbColors.borderStrong)),
          child: InkWell(
            onTap: onPressed,
            customBorder: const StadiumBorder(),
            child: Container(
              width: expand ? double.infinity : null,
              constraints: const BoxConstraints(minHeight: SbTokens.buttonHeight),
              padding: EdgeInsets.symmetric(horizontal: compact ? SbTokens.gap8 : SbTokens.gap24),
              child: Center(
                widthFactor: expand ? null : 1,
                heightFactor: 1,
                child: Text(label, textAlign: TextAlign.center, style: context.text.labelLarge),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Confirm button for destructive actions (decline, delete). Danger fill, never black.
class SbDangerButton extends StatelessWidget {
  const SbDangerButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.expand = true,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: Opacity(
        opacity: enabled || loading ? 1 : SbTokens.disabledOpacity,
        child: Material(
          color: SbColors.danger,
          shape: const StadiumBorder(),
          child: InkWell(
            onTap: enabled ? onPressed : null,
            customBorder: const StadiumBorder(),
            child: Container(
              width: expand ? double.infinity : null,
              constraints: const BoxConstraints(minHeight: SbTokens.buttonHeight),
              padding: const EdgeInsets.symmetric(horizontal: SbTokens.gap24),
              child: Center(
                widthFactor: expand ? null : 1,
                heightFactor: 1,
                child: loading
                    ? const SizedBox.square(
                        dimension: SbTokens.iconSmall,
                        child: CircularProgressIndicator(strokeWidth: SbTokens.strokeThin, color: Colors.white),
                      )
                    : Text(
                        label,
                        textAlign: TextAlign.center,
                        style: context.text.labelLarge!.copyWith(color: Colors.white),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
