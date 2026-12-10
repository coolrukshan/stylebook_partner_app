import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sb_ui/sb_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../application/request_card_controller.dart';
import '../../application/today_controller.dart';
import '../../data/models/today_models.dart';
import '../today_labels.dart';
import 'decline_panel.dart';

/// A booking request with Accept / Decline. Shown for every role on a request in the visible
/// list. The API is the enforcer: a 403 shows "Not available" and the card stays.
class RequestCard extends ConsumerWidget {
  const RequestCard({
    super.key,
    required this.item,
    required this.timeZone,
    required this.now,
    this.isNext = false,
    this.actionsEnabled = true,
  });

  final NeedsActionItem item;
  final String timeZone;
  final DateTime now;
  final bool isNext;
  final bool actionsEnabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final card = ref.watch(requestCardControllerProvider(item.bookingId));
    final controller = ref.read(requestCardControllerProvider(item.bookingId).notifier);
    final declineEnabled = ref.watch(declineEnabledProvider);
    final declining = card.phase == CardPhase.decliningOpen || card.phase == CardPhase.declining;
    final canAct = actionsEnabled && !card.busy;
    final meta = [
      minutesAgoLabel(l10n, item.createdAt, now),
      if (item.bookingForName != null) l10n.bookedFor(item.bookingForName!),
    ].join(' · ');

    return Container(
      decoration: BoxDecoration(
        color: isNext ? SbColors.amberSurface : SbColors.surface,
        borderRadius: BorderRadius.circular(SbTokens.rCard),
        border: Border.all(color: isNext ? SbColors.amberBorder : SbColors.border),
        boxShadow: SbTokens.shadowCard,
      ),
      padding: const EdgeInsets.all(SbTokens.gap16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: SbTokens.gap8,
            runSpacing: SbTokens.gap4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                bookingWhenLabel(l10n, item.startTimeUtc, now, timeZone),
                style: context.text.labelMedium!.copyWith(color: SbColors.amberDark),
              ),
              if (isNext) Text(l10n.nextBookingLabel, style: context.text.labelSmall!.copyWith(color: SbColors.amber)),
              if (item.expiresAt != null)
                Text(l10n.expiresIn(timeUntil(item.expiresAt!, now)), style: context.text.bodySmall),
            ],
          ),
          const SizedBox(height: SbTokens.gap8),
          Wrap(
            spacing: SbTokens.gap8,
            runSpacing: SbTokens.gap4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(item.clientName, style: context.text.titleMedium),
              _Tag(item.isReturningClient ? l10n.tagReturning : l10n.tagNewClient),
              if (item.isHomeVisit) _Tag(l10n.homeVisit),
            ],
          ),
          const SizedBox(height: SbTokens.gap4),
          Text(serviceLine(l10n, item), style: context.text.bodyMedium),
          const SizedBox(height: SbTokens.gap4),
          Text(meta, style: context.text.bodySmall),
          const SizedBox(height: SbTokens.gap12),
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            alignment: Alignment.topCenter,
            child: declining
                ? DeclinePanel(
                    busy: card.phase == CardPhase.declining,
                    errorText: card.failure?.kind == ActionFailureKind.validation ? card.failure!.message : null,
                    onBack: controller.closeDecline,
                    onConfirm: controller.decline,
                  )
                : Row(
                    children: [
                      Expanded(
                        child: SbPrimaryButton(
                          label: l10n.accept,
                          loading: card.phase == CardPhase.accepting,
                          onPressed: canAct ? controller.accept : null,
                        ),
                      ),
                      const SizedBox(width: SbTokens.gap12),
                      Expanded(
                        child: SbSecondaryButton(
                          label: l10n.decline,
                          onPressed: canAct && declineEnabled ? controller.openDecline : null,
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: SbTokens.gap8, vertical: SbTokens.gap4 / 2),
    decoration: BoxDecoration(color: SbColors.soft, borderRadius: BorderRadius.circular(SbTokens.rPill)),
    child: Text(text, style: context.text.labelSmall!.copyWith(color: SbColors.text2)),
  );
}
