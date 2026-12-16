import 'package:flutter/material.dart';
import 'package:sb_core/sb_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sb_ui/sb_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../booking_detail/data/models/booking_action.dart';
import '../../application/request_card_controller.dart';
import '../../data/models/today_models.dart';
import '../open_today_booking.dart';
import '../today_labels.dart';

/// "In the chair now": Start for a checked-in booking, Complete for one in service.
class InChairSection extends StatelessWidget {
  const InChairSection({
    super.key,
    required this.items,
    required this.timeZone,
    required this.actionsEnabled,
    this.nextId,
  });
  final String? nextId;
  final List<InChairItem> items;
  final String timeZone;
  final bool actionsEnabled;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SbSectionHeader(title: l10n.inChairTitle),
        for (final item in items) ...[
          _InChairRow(
            item: item,
            timeZone: timeZone,
            actionsEnabled: actionsEnabled,
            isNext: item.bookingId == nextId,
          ),
          const SizedBox(height: SbTokens.gap12),
        ],
      ],
    );
  }
}

class _InChairRow extends ConsumerWidget {
  const _InChairRow({required this.item, required this.timeZone, required this.actionsEnabled, required this.isNext});
  final bool isNext;
  final InChairItem item;
  final String timeZone;
  final bool actionsEnabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final card = ref.watch(requestCardControllerProvider(item.bookingId));
    final action = switch (item.status) {
      'checked_in' => BookingAction.start,
      'in_service' => BookingAction.complete,
      _ => null,
    };
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(item.clientName, style: context.text.titleMedium),
        if (isNext) Text(l10n.nextBookingLabel, style: context.text.labelSmall!.copyWith(color: SbColors.amberDark)),
        Text(
          '${serviceLine(l10n, item, withDuration: false)} · ${l10n.untilTime(SbFormat.time(item.endTimeUtc, timeZone: timeZone))}',
          style: context.text.bodySmall,
        ),
      ],
    );
    final info = InkWell(onTap: () => openTodayBooking(context, item), child: details);
    final button = action == null
        ? null
        : SbPrimaryButton(
            label: action == BookingAction.start ? l10n.start : l10n.complete,
            compact: true,
            expand: false,
            loading: card.phase == CardPhase.working,
            onPressed: actionsEnabled && !card.busy
                ? () => ref.read(requestCardControllerProvider(item.bookingId).notifier).advance(action)
                : null,
          );
    // Large text: the button drops under the details instead of squeezing them.
    if (isLargeText(context)) {
      return SbCard(
        highlight: isNext,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SbAvatar(name: item.staffName ?? item.clientName),
                const SizedBox(width: SbTokens.gap12),
                Expanded(child: info),
              ],
            ),
            if (button != null) ...[const SizedBox(height: SbTokens.gap12), button],
          ],
        ),
      );
    }
    return SbCard(
      highlight: isNext,
      child: Row(
        children: [
          SbAvatar(name: item.staffName ?? item.clientName),
          const SizedBox(width: SbTokens.gap12),
          Expanded(child: info),
          if (button != null) ...[const SizedBox(width: SbTokens.gap8), button],
        ],
      ),
    );
  }
}
