import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:stylebook_partner/features/calendar/application/calendar_providers.dart';
import 'package:stylebook_partner/features/calendar/data/calendar_repository.dart';
import 'package:stylebook_partner/features/calendar/data/models/calendar_models.dart';

/// 2026-10-29 is the Thursday that `kNow` (9:00 AM Colombo) falls on.
Map<String, dynamic> calBooking({
  String id = 'k-1',
  String client = 'Shehan R.',
  String status = 'confirmed',
  String start = '09:00',
  String end = '09:45',
  List<String> services = const ['Skin fade'],
}) => {
  'id': id,
  'status': status,
  'client_name': client,
  'start_time': start,
  'end_time': end,
  'services': services,
  'location_type': 'salon',
  'notes': null,
};

Map<String, dynamic> calDay({
  String date = '2026-10-29',
  bool working = true,
  String? timeOff,
  List<Map<String, dynamic>> bookings = const [],
  List<Map<String, dynamic>> breaks = const [],
}) => {
  'date': date,
  'is_working': working,
  'working_hours': working ? {'start': '09:00', 'end': '18:00'} : null,
  'breaks': breaks,
  'time_off': timeOff == null ? null : {'reason': timeOff},
  'bookings': bookings,
};

Map<String, dynamic> calStaff(String id, String name, List<Map<String, dynamic>> days) => {
  'staff_id': id,
  'staff_name': name,
  'days': days,
};

/// Kasun and Dilan on Thu 29 Oct.
List<Map<String, dynamic>> defaultStaff() => [
  calStaff('st-1', 'Kasun', [
    calDay(bookings: [calBooking()]),
  ]),
  calStaff('st-2', 'Dilan', [
    calDay(
      bookings: [calBooking(id: 'k-2', client: 'Dulani P.', status: 'requested', start: '11:30', end: '12:15')],
    ),
  ]),
];

PartnerCalendar calendarOf(List<Map<String, dynamic>> staff) =>
    PartnerCalendar.fromJson({'staff_schedules': staff}, timeZone: 'Asia/Colombo');

typedef CalendarCall = ({DateTime from, DateTime to, CalendarView view, String? staffId});

/// Answers from [respond]; records every call.
class FakeCalendarRepository implements CalendarRepository {
  FakeCalendarRepository([this.respond]);

  /// Return a [PartnerCalendar] or throw. Defaults to [defaultStaff], filtered by staff id.
  PartnerCalendar Function(CalendarCall call)? respond;
  final calls = <CalendarCall>[];
  Future<void>? gate;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<PartnerCalendar> fetch({
    required DateTime from,
    required DateTime to,
    required CalendarView view,
    String? staffId,
    required String timeZone,
  }) async {
    final call = (from: from, to: to, view: view, staffId: staffId);
    calls.add(call);
    if (gate != null) await gate;
    final r = respond;
    if (r != null) return r(call);
    return calendarOf([
      for (final s in defaultStaff())
        if (staffId == null || s['staff_id'] == staffId) s,
    ]);
  }
}

List<Override> calendarTestOverrides(FakeCalendarRepository repo) => [
  calendarRepositoryProvider.overrideWithValue(repo),
];
