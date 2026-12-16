import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sb_ui/sb_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../today/presentation/today_labels.dart' show isLargeText;
import '../../application/move_providers.dart';

/// Asks before marking a no-show. Nothing is sent until the red button.
class NoShowPanel extends ConsumerWidget {
  const NoShowPanel({
    super.key,
    required this.busy,
    required this.enabled,
    required this.onConfirm,
    required this.onBack,
  });
  final bool busy;

  /// False while offline or another action runs.
  final bool enabled;
  final VoidCallback onConfirm;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final rules = ref.watch(noShowPercentProvider);
    final percent = rules.value;
    // Not before the fee has been shown; a failed request leaves it out and does not block.
    final confirm = SbDangerButton(
      label: l10n.confirmNoShow,
      loading: busy || rules.isLoading,
      onPressed: enabled ? onConfirm : null,
    );
    final back = SbSecondaryButton(label: l10n.back, onPressed: busy ? null : onBack);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.noShowConfirmText, style: context.text.bodyMedium),
        if (percent != null) ...[
          const SizedBox(height: SbTokens.gap4),
          // The platform may cap the salon's percent, hence "up to".
          Text(percent == 0 ? l10n.noShowNoFee : l10n.noShowFeeUpTo(percent), style: context.text.labelMedium),
        ],
        const SizedBox(height: SbTokens.gap12),
        if (isLargeText(context)) ...[
          confirm,
          const SizedBox(height: SbTokens.gap8),
          back,
        ] else
          Row(
            children: [
              Expanded(child: confirm),
              const SizedBox(width: SbTokens.gap8),
              Expanded(child: back),
            ],
          ),
      ],
    );
  }
}
