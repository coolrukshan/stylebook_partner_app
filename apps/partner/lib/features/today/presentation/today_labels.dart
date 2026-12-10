import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:sb_core/sb_core.dart';

import '../../../l10n/app_localizations.dart';
import '../data/models/today_models.dart';
import '../application/request_card_controller.dart';

/// "Today 4:00 PM" when [startUtc] falls on the salon's current day, else `Tue 27 Oct, 10:30 AM`.
/// Both days are computed in the salon time zone, never the device's.
String bookingWhenLabel(AppLocalizations l10n, DateTime startUtc, DateTime nowUtc, String timeZone) {
  final start = SalonClock.toSalonTime(startUtc, timeZone);
  final now = SalonClock.toSalonTime(nowUtc, timeZone);
  if (start.year == now.year && start.month == now.month && start.day == now.day) {
    return l10n.todayAt(SbFormat.time(startUtc, timeZone: timeZone));
  }
  return SbFormat.dateTime(startUtc, timeZone: timeZone);
}

/// Header title date from the API's `date` (`2026-10-29`): `Thu 29 Oct`. Parsed as a plain date.
String todayDateTitle(String ymd) {
  SbFormat.ensureInitialized();
  final d = DateTime.tryParse(ymd);
  if (d == null) return ymd;
  return DateFormat('EEE d MMM', 'en').format(DateTime(d.year, d.month, d.day));
}

/// The salon time zone to render in: the response wins, then the session, then Colombo.
String todayTimeZone(PartnerToday? data, SessionUser? user) =>
    (data?.timeZone.isNotEmpty ?? false) ? data!.timeZone : (user?.timeZone ?? SessionUser.defaultTimeZone);

String minutesAgoLabel(AppLocalizations l10n, DateTime createdAt, DateTime nowUtc) {
  final m = nowUtc.difference(createdAt).inMinutes;
  return l10n.minutesAgo(m < 0 ? 0 : m);
}

/// Time until [at] as `m:ss` (see `SbFormat.countdown`).
String timeUntil(DateTime at, DateTime nowUtc) => SbFormat.countdown(at.difference(nowUtc).inSeconds);

String serviceLine(AppLocalizations l10n, TodayBooking b, {bool withDuration = true}) => withDuration
    ? l10n.serviceLine(b.serviceNames, b.staffNames, b.durationMinutes)
    : l10n.serviceStaffLine(b.serviceNames, b.staffNames);

/// Localised text for a failed load or action. Controllers keep the raw error; copy lives here.
String errorText(AppLocalizations l10n, Object error) {
  if (error is ApiError) {
    if (error.isOffline) return l10n.errOffline;
    if (error.isServer) return l10n.errServer;
    return error.message;
  }
  return l10n.errServer;
}

String noticeText(AppLocalizations l10n, TodayNotice n) => switch (n.kind) {
  ActionFailureKind.notAvailable => l10n.actionNotAvailable,
  ActionFailureKind.conflict => n.message.isEmpty ? l10n.actionConflict : n.message,
  _ => n.message.isEmpty ? l10n.errServer : n.message,
};

/// True when the user's text scale is large enough that side-by-side rows must stack.
bool isLargeText(BuildContext context) => MediaQuery.textScalerOf(context).scale(14) > 14 * 1.3;
