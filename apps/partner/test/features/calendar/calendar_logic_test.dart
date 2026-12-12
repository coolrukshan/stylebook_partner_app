import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stylebook_partner/features/calendar/application/calendar_logic.dart';
import 'package:stylebook_partner/features/calendar/data/calendar_repository.dart';
import 'package:stylebook_partner/features/calendar/data/models/calendar_models.dart';

import '../../support/calendar_fakes.dart';

class _Adapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<List<int>>? body, Future<void>? cancel) async {
    requests.add(options);
    return ResponseBody.fromString(
      '{"from":"2026-10-29","to":"2026-10-29","view":"day","staff_schedules":[]}',
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  final thu = DateTime(2026, 10, 29);

  group('salon minute', () {
    test('a bare time is salon wall time', () {
      expect(parseSalonMinute('09:30', 'Asia/Colombo'), 570);
      expect(parseSalonMinute('14:00:00', 'Asia/Colombo'), 840);
    });
    test('a zoned timestamp is converted to the salon zone', () {
      expect(parseSalonMinute('2026-10-29T03:30:00Z', 'Asia/Colombo'), 540);
      expect(parseSalonMinute('2026-10-29T09:00:00+05:30', 'Asia/Colombo'), 540);
    });
    test('a timestamp without a zone is salon wall time', () {
      expect(parseSalonMinute('2026-10-29T16:15:00', 'Asia/Colombo'), 975);
    });
    test('an end past midnight is capped at the end of the day', () {
      final b = CalendarBooking.fromJson(calBooking(start: '23:30', end: '00:15'), 'Asia/Colombo');
      expect((b.startMinute, b.endMinute), (1410, 1440));
    });
  });

  group('rangeFor', () {
    test('day', () => expect(rangeFor(CalendarView.day, thu), (from: thu, to: thu)));
    test('week is Monday to Sunday, also from a Sunday', () {
      final week = (from: DateTime(2026, 10, 26), to: DateTime(2026, 11, 1));
      expect(rangeFor(CalendarView.week, thu), week);
      expect(rangeFor(CalendarView.week, DateTime(2026, 11, 1)), week);
    });
    test('list covers 31 days', () {
      expect(rangeFor(CalendarView.list, thu), (from: thu, to: DateTime(2026, 11, 28)));
    });
  });

  group('agenda', () {
    test('sorts by start then staff name and hides declined, expired and cancelled', () {
      final data = calendarOf([
        calStaff('st-1', 'Kasun', [
          calDay(
            bookings: [
              calBooking(id: 'b', client: 'B', start: '14:00', end: '14:45'),
              calBooking(id: 'x', client: 'X', status: 'cancelled'),
              calBooking(id: 'y', client: 'Y', status: 'declined'),
              calBooking(id: 'z', client: 'Z', status: 'expired'),
              calBooking(id: 'n', client: 'N', status: 'no_show', start: '15:00', end: '15:30'),
            ],
          ),
        ]),
        calStaff('st-2', 'Ishara', [
          calDay(
            bookings: [calBooking(id: 'a', client: 'A', start: '14:00', end: '15:00')],
          ),
        ]),
      ]);
      expect([for (final e in agendaFor(data, thu)) e.booking.clientName], ['A', 'B', 'N']);
    });

    test('a booking listed under two staff appears once', () {
      final data = calendarOf([
        calStaff('st-1', 'Kasun', [
          calDay(bookings: [calBooking()]),
        ]),
        calStaff('st-2', 'Dilan', [
          calDay(bookings: [calBooking()]),
        ]),
      ]);
      expect(agendaFor(data, thu), hasLength(1));
    });
  });

  test('overlapping bookings are split into lanes, the next free one takes the full width', () {
    CalendarBooking b(String id, String start, String end) =>
        CalendarBooking.fromJson(calBooking(id: id, start: start, end: end), 'Asia/Colombo');
    final slots = layoutLanes([b('1', '09:00', '10:00'), b('2', '09:30', '10:30'), b('3', '11:00', '11:30')]);
    expect([for (final s in slots) (s.booking.id, s.lane, s.lanes)], [('1', 0, 2), ('2', 1, 2), ('3', 0, 1)]);
  });

  test('hour bounds cover working hours and bookings outside them', () {
    final data = calendarOf([
      calStaff('st-1', 'Kasun', [
        calDay(
          bookings: [
            calBooking(start: '07:30', end: '08:15'),
            calBooking(id: 'l', start: '18:00', end: '19:10'),
          ],
        ),
      ]),
    ]);
    expect(hourBounds([data.schedules.first.days.first]), (start: 7, end: 20));
    expect(hourBounds(const []), (start: 9, end: 18));
  });

  test('hour bounds leave room for the shortest card at closing time', () {
    CalendarDay day(String start, String end) => calendarOf([
      calStaff('st-1', 'Kasun', [
        calDay(
          bookings: [calBooking(start: start, end: end)],
        ),
      ]),
    ]).schedules.first.days.first;
    expect(hourBounds([day('17:50', '18:00')], minMinutes: 28), (start: 9, end: 19));
    expect(hourBounds([day('17:30', '18:00')], minMinutes: 28), (start: 9, end: 18));
    expect(hourBounds([day('23:50', '23:59')], minMinutes: 28), (start: 9, end: 25));
  });

  test('the repository sends from, to, view and staff', () async {
    final adapter = _Adapter();
    final dio = Dio(BaseOptions(baseUrl: 'http://x'))..httpClientAdapter = adapter;
    final repo = CalendarRepository(dio: dio);
    await repo.fetch(
      from: DateTime(2026, 10, 26),
      to: DateTime(2026, 11, 1),
      view: CalendarView.week,
      staffId: 'st-1',
      timeZone: 'Asia/Colombo',
    );
    await repo.fetch(from: thu, to: thu, view: CalendarView.day, timeZone: 'Asia/Colombo');
    expect(adapter.requests.first.uri.path, '/v1/partner/calendar');
    expect(adapter.requests.first.uri.queryParametersAll, {
      'from': ['2026-10-26'],
      'to': ['2026-11-01'],
      'view': ['week'],
      'staff': ['st-1'],
    });
    expect(adapter.requests.last.uri.queryParameters.containsKey('staff'), isFalse);
  });
}
