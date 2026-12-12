import 'package:flutter/material.dart';
import 'package:sb_ui/sb_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../data/models/calendar_models.dart';
import '../calendar_labels.dart';

/// Booking detail is P-04; until then a tap says so.
void openBooking(BuildContext context) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(AppLocalizations.of(context).comingSoon)));

class CalendarTile extends StatelessWidget {
  const CalendarTile({super.key, required this.booking, required this.staffName, this.subtitle, this.compact = false});
  final CalendarBooking booking;
  final String staffName;

  /// Replaces the "service · staff · minutes" line.
  final String? subtitle;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final line = bookingLine(l10n, booking, staffName);
    final word = statusWord(l10n, booking.status);
    return SbBookingTile(
      title: booking.clientName,
      subtitle: subtitle ?? line,
      status: statusOf(booking.status),
      // A request still needs an answer, so it says so in words.
      statusLabel: booking.status == 'requested' ? word : null,
      semanticLabel: '${booking.clientName}, $line, ${minuteText(booking.startMinute)}, $word',
      compact: compact,
      onTap: () => openBooking(context),
    );
  }
}
