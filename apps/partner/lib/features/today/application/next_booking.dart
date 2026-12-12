import '../data/models/today_models.dart';

const _terminal = {'completed', 'cancelled', 'declined', 'expired', 'no_show'};

/// Id of the booking to highlight as "Next": the earliest by start time that is still ahead of
/// the specialist. Finished bookings and the one already in the chair do not count, and
/// neither does one that already ended before [now]. Pure, so it is tested with a fixed [now].
String? nextBookingId(Iterable<TodayBooking> bookings, DateTime now) {
  TodayBooking? best;
  for (final b in bookings) {
    if (_terminal.contains(b.status) || b.status == 'in_service') continue;
    if (b.endTimeUtc.isBefore(now)) continue;
    if (best == null || b.startTimeUtc.isBefore(best.startTimeUtc)) best = b;
  }
  return best?.bookingId;
}
