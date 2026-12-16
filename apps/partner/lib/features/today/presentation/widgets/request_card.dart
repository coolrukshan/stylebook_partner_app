import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sb_core/sb_core.dart';
import 'package:sb_ui/sb_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../application/request_card_controller.dart';
import '../../application/today_controller.dart';
import '../../data/models/today_models.dart';
import '../open_today_booking.dart';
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
    this.highlightToday = false,
    this.actionsEnabled = true,
  });

  final NeedsActionItem item;
  final String timeZone;
  final DateTime now;
  final bool isNext;
  final bool highlightToday;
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

    final day = bookingDayLabel(l10n, item.startTimeUtc, now, timeZone);
    final when = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          day.label,
          style: context.text.labelMedium!.copyWith(color: day.isToday ? SbColors.amber : SbColors.muted),
        ),
        Text(SbFormat.time(item.startTimeUtc, timeZone: timeZone), style: context.text.titleMedium),
        if (isNext) Text(l10n.nextBookingLabel, style: context.text.labelSmall!.copyWith(color: SbColors.amberDark)),
      ],
    );
    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: SbTokens.gap8,
          runSpacing: SbTokens.gap4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(item.clientName, style: context.text.titleMedium),
            if (item.isReturningClient)
              _Tag(l10n.tagReturning)
            else
              _Tag(l10n.tagNewClient, color: SbColors.info, background: SbColors.infoBg),
            if (item.isHomeVisit) _Tag(l10n.homeVisit),
          ],
        ),
        const SizedBox(height: SbTokens.gap4),
        Text(serviceLine(l10n, item), style: context.text.bodyMedium!.copyWith(color: SbColors.text2)),
        const SizedBox(height: SbTokens.gap4),
        Text(meta, style: context.text.bodySmall),
        if (item.expiresAt != null)
          Text(l10n.expiresIn(timeUntil(item.expiresAt!, now)), style: context.text.bodySmall),
      ],
    );

    final details = InkWell(onTap: () => openTodayBooking(context, item), child: summary);

    return SbCard(
      highlight: isNext || (highlightToday && day.isToday),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Large text: date and time move above the details instead of squeezing them.
          if (isLargeText(context)) ...[
            when,
            const SizedBox(height: SbTokens.gap8),
            details,
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: SbTokens.dateColumnWidth, child: when),
                Expanded(child: details),
              ],
            ),
          const SizedBox(height: SbTokens.gap12),
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            alignment: Alignment.topCenter,
            child: declining
                ? DeclinePanel(
                    busy: card.phase == CardPhase.declining,
                    enabled: actionsEnabled,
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
                      const SizedBox(width: SbTokens.gap8),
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
  const _Tag(this.text, {this.color = SbColors.text2, this.background = SbColors.soft});
  final String text;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: SbTokens.gap8, vertical: SbTokens.gap4 / 2),
    decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(SbTokens.rPill)),
    child: Text(text, style: context.text.labelSmall!.copyWith(color: color)),
  );
}
