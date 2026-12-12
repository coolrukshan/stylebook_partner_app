import 'package:intl/intl.dart';
import 'package:sb_core/sb_core.dart';
import 'package:sb_ui/sb_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../data/models/calendar_models.dart';

DateFormat _format(String pattern) {
  SbFormat.ensureInitialized();
  return DateFormat(pattern, 'en');
}

/// `Thu 29 Oct`, for a plain date.
String dayText(DateTime d) => _format('EEE d MMM').format(d);

String weekdayText(DateTime d) => _format('EEE').format(d);

/// `9:30 AM`, for minutes after midnight on the salon's clock.
String minuteText(int minute) => _format('h:mm a').format(DateTime(2000, 1, 1, minute ~/ 60, minute % 60));

SbStatus? statusOf(String wire) => switch (wire) {
  'requested' => SbStatus.requested,
  'confirmed' => SbStatus.confirmed,
  'checked_in' => SbStatus.checkedIn,
  'in_service' => SbStatus.inService,
  'completed' => SbStatus.completed,
  'declined' => SbStatus.declined,
  'expired' => SbStatus.expired,
  'cancelled' => SbStatus.cancelled,
  'no_show' => SbStatus.noShow,
  _ => null,
};

/// The status word; an unknown value is shown as sent.
String statusWord(AppLocalizations l10n, String wire) => switch (statusOf(wire)) {
  SbStatus.requested => l10n.calStatusRequested,
  SbStatus.confirmed => l10n.calStatusConfirmed,
  SbStatus.checkedIn => l10n.calStatusCheckedIn,
  SbStatus.inService => l10n.calStatusInService,
  SbStatus.completed => l10n.calStatusCompleted,
  SbStatus.declined => l10n.calStatusDeclined,
  SbStatus.expired => l10n.calStatusExpired,
  SbStatus.cancelled => l10n.calStatusCancelled,
  SbStatus.noShow => l10n.calStatusNoShow,
  null => wire,
};

String bookingLine(AppLocalizations l10n, CalendarBooking b, String staffName) =>
    l10n.serviceLine(b.services.join(' + '), staffName, b.durationMinutes);
