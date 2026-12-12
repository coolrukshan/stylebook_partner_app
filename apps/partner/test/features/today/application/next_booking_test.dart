import 'package:flutter_test/flutter_test.dart';
import 'package:stylebook_partner/features/today/application/next_booking.dart';
import 'package:stylebook_partner/features/today/data/models/today_models.dart';

import '../../../support/today_fakes.dart';

void main() {
  NeedsActionItem req(String id, String start, String end) =>
      NeedsActionItem.fromJson(needsJson(id: id, start: start, end: end));
  UpNextItem up(String id, String start, String end, {String status = 'confirmed'}) {
    final j = upNextJson(id: id, start: start)
      ..['end_time_utc'] = end
      ..['status'] = status;
    return UpNextItem.fromJson(j);
  }

  test('earliest unfinished booking by start time wins', () {
    final items = [
      req('late', '2026-10-29T08:00:00Z', '2026-10-29T08:30:00Z'),
      up('early', '2026-10-29T05:00:00Z', '2026-10-29T05:30:00Z'),
      req('mid', '2026-10-29T06:00:00Z', '2026-10-29T06:30:00Z'),
    ];
    expect(nextBookingId(items, kNow), 'early');
  });

  test('moves on when the earliest is completed or already in the chair', () {
    final done = up('early', '2026-10-29T05:00:00Z', '2026-10-29T05:30:00Z', status: 'completed');
    final next = req('mid', '2026-10-29T06:00:00Z', '2026-10-29T06:30:00Z');
    expect(nextBookingId([done, next], kNow), 'mid');
    final serving = up('early', '2026-10-29T05:00:00Z', '2026-10-29T05:30:00Z', status: 'in_service');
    expect(nextBookingId([serving, next], kNow), 'mid');
  });

  test('skips bookings that already ended before now, and returns null when nothing is left', () {
    final past = up('past', '2026-10-29T01:00:00Z', '2026-10-29T01:30:00Z');
    expect(nextBookingId([past], kNow), isNull);
    expect(nextBookingId(const [], kNow), isNull);
  });
}
