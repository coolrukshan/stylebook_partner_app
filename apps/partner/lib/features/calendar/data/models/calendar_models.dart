import 'package:sb_core/sb_core.dart';

/// `PartnerCalendarOut`. Times are kept as minutes after midnight on the salon's wall clock.

enum CalendarView { day, week, list }

final _zoned = RegExp(r'(Z|[+-]\d\d:?\d\d)$');

/// The contract types times as plain strings (spec Gap 3), so both shapes are accepted here and
/// nowhere else: a zoned timestamp is converted to [timeZone]; `HH:mm` or a timestamp without a
/// zone is already salon time.
int parseSalonMinute(String value, String timeZone) {
  if (value.contains('T')) {
    final parsed = DateTime.parse(value);
    final t = _zoned.hasMatch(value) ? SalonClock.toSalonTime(parsed, timeZone) : parsed;
    return t.hour * 60 + t.minute;
  }
  final parts = value.split(':');
  return int.parse(parts[0]) * 60 + int.parse(parts[1]);
}

class CalendarSpan {
  const CalendarSpan(this.startMinute, this.endMinute);
  final int startMinute;
  final int endMinute;

  factory CalendarSpan.fromJson(Map<String, dynamic> j, String tz) =>
      CalendarSpan(parseSalonMinute(j['start'] as String, tz), parseSalonMinute(j['end'] as String, tz));
}

class CalendarBooking {
  const CalendarBooking({
    required this.id,
    required this.status,
    required this.clientName,
    required this.startMinute,
    required this.endMinute,
    required this.services,
    required this.locationType,
    this.notes,
  });

  final String id;
  final String status;
  final String clientName;
  final int startMinute;
  final int endMinute;
  final List<String> services;
  final String locationType;
  final String? notes;

  /// Derived for display only; the API gives no duration.
  int get durationMinutes => endMinute - startMinute;

  factory CalendarBooking.fromJson(Map<String, dynamic> j, String tz) {
    final start = parseSalonMinute(j['start_time'] as String, tz);
    final end = parseSalonMinute(j['end_time'] as String, tz);
    return CalendarBooking(
      id: j['id'] as String,
      status: j['status'] as String,
      clientName: j['client_name'] as String,
      startMinute: start,
      // A booking that runs past midnight is cut at the end of its day.
      endMinute: end < start ? 24 * 60 : end,
      services: [for (final s in j['services'] as List) s as String],
      locationType: j['location_type'] as String,
      notes: j['notes'] as String?,
    );
  }
}

class CalendarDay {
  const CalendarDay({
    required this.date,
    required this.isWorking,
    this.workingHours,
    this.breaks = const [],
    this.timeOffReason,
    this.bookings = const [],
  });

  /// A plain date: midnight, no time zone.
  final DateTime date;
  final bool isWorking;
  final CalendarSpan? workingHours;
  final List<CalendarSpan> breaks;
  final String? timeOffReason;
  final List<CalendarBooking> bookings;

  bool get isOff => !isWorking || timeOffReason != null;

  factory CalendarDay.fromJson(Map<String, dynamic> j, String tz) {
    final d = DateTime.parse(j['date'] as String);
    final hours = j['working_hours'] as Map<String, dynamic>?;
    return CalendarDay(
      date: DateTime(d.year, d.month, d.day),
      isWorking: j['is_working'] as bool,
      workingHours: hours == null ? null : CalendarSpan.fromJson(hours, tz),
      breaks: [for (final b in j['breaks'] as List? ?? []) CalendarSpan.fromJson(b as Map<String, dynamic>, tz)],
      timeOffReason: (j['time_off'] as Map<String, dynamic>?)?['reason'] as String?,
      bookings: [for (final b in j['bookings'] as List? ?? []) CalendarBooking.fromJson(b as Map<String, dynamic>, tz)],
    );
  }
}

class StaffSchedule {
  const StaffSchedule({required this.staffId, required this.staffName, required this.days});
  final String staffId;
  final String staffName;
  final List<CalendarDay> days;

  CalendarDay? dayOn(DateTime date) {
    for (final d in days) {
      if (d.date == date) return d;
    }
    return null;
  }

  factory StaffSchedule.fromJson(Map<String, dynamic> j, String tz) => StaffSchedule(
    staffId: j['staff_id'] as String,
    staffName: j['staff_name'] as String,
    days: [for (final d in j['days'] as List? ?? []) CalendarDay.fromJson(d as Map<String, dynamic>, tz)],
  );
}

class PartnerCalendar {
  const PartnerCalendar(this.schedules);
  final List<StaffSchedule> schedules;

  factory PartnerCalendar.fromJson(Map<String, dynamic> j, {required String timeZone}) => PartnerCalendar([
    for (final s in j['staff_schedules'] as List? ?? []) StaffSchedule.fromJson(s as Map<String, dynamic>, timeZone),
  ]);
}
