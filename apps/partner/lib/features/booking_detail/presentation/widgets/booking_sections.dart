import 'package:flutter/material.dart';
import 'package:sb_core/sb_core.dart';
import 'package:sb_ui/sb_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../calendar/presentation/calendar_labels.dart';
import '../../data/models/booking_detail.dart';
import '../open_booking.dart';

/// Everything below the actions. A section with nothing to say is left out.
class BookingSections extends StatelessWidget {
  const BookingSections({super.key, required this.booking, this.history});
  final BookingDetail booking;
  final ClientSummary? history;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final b = booking;
    final client = <Widget>[
      if (b.clientName case final name?)
        Row(
          children: [
            SbAvatar(name: name),
            const SizedBox(width: SbTokens.gap12),
            Expanded(child: Text(name, style: context.text.titleMedium)),
          ],
        ),
      if (history case final h?) Text(l10n.visitsCount(h.visitCount)),
      if (b.hairType case final hair?) Text(l10n.hairType(hair)),
      if (b.clientNotes case final notes?) ...[Text(l10n.salonNotes, style: context.text.labelMedium), Text(notes)],
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (b.partySize > 1)
          Padding(
            padding: const EdgeInsets.only(top: SbTokens.gap12),
            child: Text(l10n.partyOf(b.partySize), style: context.text.titleMedium),
          ),
        if (client.isNotEmpty) SbSection(title: l10n.sectionClient, children: client),
        SbSection(
          title: l10n.sectionServices,
          children: [
            for (final s in b.segments) _AmountRow(label: '${s.serviceName} · ${s.staffName}', cents: s.priceCents),
          ],
        ),
        if (b.plan.length > 1)
          SbSection(
            title: l10n.sectionVisitPlan,
            children: [
              for (final s in b.plan) Text('${minuteText(s.startMinute)} · ${s.serviceName} · ${s.staffName}'),
            ],
          ),
        if (b.isHomeVisit)
          SbSection(
            title: l10n.homeVisit,
            children: [
              if (b.address case final address?) Text(address),
              if (b.travelFeeCents > 0) _AmountRow(label: l10n.travelFeeLabel, cents: b.travelFeeCents),
            ],
          ),
        if (b.patchTestDate case final date?)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SbTextLink(
              text: l10n.patchTestOn(dayText(date)),
              onTap: () {
                final id = b.patchTestBookingId;
                if (id != null) openBooking(context, id);
              },
            ),
          ),
        if (b.referencePhotoUrl case final url? when _safeToLoad(url))
          SbSection(
            title: l10n.sectionReferencePhoto,
            children: [
              Image.network(
                url,
                semanticLabel: l10n.sectionReferencePhoto,
                errorBuilder: (_, _, _) => Text(l10n.photoUnavailable),
              ),
            ],
          ),
        if (b.notes case final notes? when notes.isNotEmpty)
          SbSection(title: l10n.sectionNotes, children: [Text(notes)]),
        SbSection(
          title: l10n.sectionPayment,
          children: [
            _AmountRow(label: l10n.totalLabel, cents: b.totalCents),
            if (b.depositCents > 0) _AmountRow(label: l10n.depositLabel, cents: b.depositCents),
            if (b.cancellationFeeCents > 0)
              _AmountRow(
                label: b.status == 'no_show' ? l10n.noShowFeeLabel : l10n.feeLabel,
                cents: b.cancellationFeeCents,
              ),
          ],
        ),
      ],
    );
  }
}

/// Encrypted links only, apart from the local development server.
bool _safeToLoad(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null) return false;
  return uri.scheme == 'https' || (uri.scheme == 'http' && uri.host == 'localhost');
}

class _AmountRow extends StatelessWidget {
  const _AmountRow({required this.label, required this.cents});
  final String label;
  final int cents;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(label)),
      const SizedBox(width: SbTokens.gap8),
      Text(SbFormat.money(cents), style: context.text.labelLarge),
    ],
  );
}
