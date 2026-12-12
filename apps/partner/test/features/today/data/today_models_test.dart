import 'package:flutter_test/flutter_test.dart';
import 'package:sb_ui/sb_ui.dart';
import 'package:stylebook_partner/features/today/data/models/today_models.dart';

import '../../../support/today_fakes.dart';

void main() {
  test('parses the full payload', () {
    final t = PartnerToday.fromJson(todayJson());
    expect(t.date, '2026-10-29');
    expect(t.timeZone, 'Asia/Colombo');
    expect(t.needsAction.single.clientName, 'Sarah Connor');
    expect(t.needsAction.single.isReturningClient, isTrue);
    expect(t.needsAction.single.expiresAt, DateTime.utc(2026, 10, 29, 4, 15));
    expect(t.needsAction.single.durationMinutes, 45);
    expect(t.inChair.single.status, 'in_service');
    expect(t.inChair.single.remainingMinutes, 15);
    expect(t.upNext.single.minutesUntilStart, 90);
    expect(t.stats.totalBookingsToday, 12);
    expect(t.stats.revenueTodayCents, 4500000);
  });

  test('missing optional fields fall back', () {
    final t = PartnerToday.fromJson({'date': '2026-10-29', 'time_zone': 'Asia/Colombo'});
    expect(t.needsAction, isEmpty);
    expect(t.inChair, isEmpty);
    expect(t.upNext, isEmpty);
    expect(t.stats.totalBookingsToday, 0);
    expect(t.isEmpty, isTrue);
    final n = NeedsActionItem.fromJson(needsJson(expires: null, bookingFor: null)..remove('location_type'));
    expect(n.expiresAt, isNull);
    expect(n.bookingForName, isNull);
    expect(n.locationType, 'salon');
    expect(n.isHomeVisit, isFalse);
  });

  test('status mapping', () {
    expect(sbStatusFromWire('checked_in'), SbStatus.checkedIn);
    expect(sbStatusFromWire('in_service'), SbStatus.inService);
    expect(sbStatusFromWire('no_show'), SbStatus.noShow);
    expect(sbStatusFromWire('unknown'), SbStatus.confirmed);
  });
}
