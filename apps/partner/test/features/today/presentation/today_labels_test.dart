import 'package:flutter_test/flutter_test.dart';
import 'package:sb_core/sb_core.dart';
import 'package:stylebook_partner/features/today/data/models/today_models.dart';
import 'package:stylebook_partner/features/today/presentation/today_labels.dart';
import 'package:stylebook_partner/l10n/app_localizations_en.dart';

import '../../../support/today_fakes.dart';

void main() {
  final l10n = AppLocalizationsEn();

  group('bookingDayLabel uses the salon day, never the device zone', () {
    ({String label, bool isToday}) day(DateTime start) => bookingDayLabel(l10n, start, kNow, 'Asia/Colombo');

    // 2026-10-29 03:30 UTC = 9:00 AM Colombo (UTC+5:30).
    test('same salon day -> "Today"', () {
      expect(day(DateTime.utc(2026, 10, 29, 10, 30)), (label: 'Today', isToday: true));
    });

    test('18:30Z is already tomorrow in Colombo (00:00 on the 30th) though it is the 29th in UTC', () {
      expect(day(DateTime.utc(2026, 10, 29, 18, 30)), (label: 'Fri 30 Oct', isToday: false));
    });

    test('a later day shows the date', () {
      expect(day(DateTime.utc(2026, 11, 3, 5, 0)), (label: 'Tue 3 Nov', isToday: false));
    });
  });

  test('todayDateTitle formats the API date as a plain date', () {
    expect(todayDateTitle('2026-10-29'), 'Thu 29 Oct');
    expect(todayDateTitle('nope'), 'nope');
  });

  test('time zone: response wins, then the session, then Colombo', () {
    final data = PartnerToday.fromJson(todayJson(timeZone: 'Asia/Kolkata'));
    const user = SessionUser(
      id: 'u',
      fullName: 'n',
      role: Role.owner,
      salonId: 's',
      salonName: 'S',
      timeZone: 'Asia/Dubai',
    );
    expect(todayTimeZone(data, user), 'Asia/Kolkata');
    expect(todayTimeZone(null, user), 'Asia/Dubai');
    expect(todayTimeZone(null, null), 'Asia/Colombo');
    const plain = SessionUser(id: 'u', fullName: 'n', role: Role.owner, salonId: 's', salonName: 'S');
    expect(todayTimeZone(null, plain), 'Asia/Colombo');
  });

  test('minutesAgoLabel never goes negative; timeUntil counts down', () {
    expect(minutesAgoLabel(l10n, DateTime.utc(2026, 10, 29, 3, 5), kNow), '25 min ago');
    expect(minutesAgoLabel(l10n, DateTime.utc(2026, 10, 29, 4, 0), kNow), '0 min ago');
    expect(timeUntil(DateTime.utc(2026, 10, 29, 4, 15), kNow), '45:00');
  });
}
