import 'dart:math' as math;

import '../data/models/calendar_models.dart';

/// Pure date, ordering and layout rules for the calendar. No slots or prices are computed.

/// Date arithmetic by calendar day, safe across clock changes.
DateTime addDays(DateTime d, int days) => DateTime(d.year, d.month, d.day + days);

DateTime mondayOf(DateTime d) => addDays(d, DateTime.monday - d.weekday);

({DateTime from, DateTime to}) rangeFor(CalendarView view, DateTime date) => switch (view) {
  CalendarView.day => (from: date, to: date),
  CalendarView.week => (from: mondayOf(date), to: addDays(mondayOf(date), 6)),
  CalendarView.list => (from: date, to: addDays(date, 30)),
};

/// Not shown until the backend offers a status filter (spec Gap 4).
const _hiddenStatuses = {'declined', 'expired', 'cancelled'};

bool isShown(CalendarBooking b) => !_hiddenStatuses.contains(b.status);

typedef CalendarEntry = ({CalendarBooking booking, String staffId, String staffName});

/// One day's bookings across staff, by start time then staff name. A booking listed under two
/// staff appears once.
List<CalendarEntry> agendaFor(PartnerCalendar data, DateTime date) {
  final entries =
      <CalendarEntry>[
        for (final s in data.schedules)
          for (final b in s.dayOn(date)?.bookings ?? const <CalendarBooking>[])
            if (isShown(b)) (booking: b, staffId: s.staffId, staffName: s.staffName),
      ]..sort((a, b) {
        final byStart = a.booking.startMinute.compareTo(b.booking.startMinute);
        return byStart != 0 ? byStart : a.staffName.compareTo(b.staffName);
      });
  final seen = <String>{};
  return [
    for (final e in entries)
      if (seen.add(e.booking.id)) e,
  ];
}

typedef LaneSlot = ({CalendarBooking booking, int lane, int lanes});

/// Side-by-side lanes for overlapping cards in one column. [minMinutes] is the shortest card the
/// grid draws, so short bookings do not end up on top of the next one.
List<LaneSlot> layoutLanes(List<CalendarBooking> bookings, {int minMinutes = 0}) {
  int endOf(CalendarBooking b) => math.max(b.endMinute, b.startMinute + minMinutes);
  final sorted = [...bookings]..sort((a, b) => a.startMinute.compareTo(b.startMinute));
  final result = <LaneSlot>[];
  var cluster = <(CalendarBooking, int)>[];
  var laneEnds = <int>[];
  var clusterEnd = 0;

  void flush() {
    result.addAll([for (final (b, lane) in cluster) (booking: b, lane: lane, lanes: laneEnds.length)]);
    cluster = [];
    laneEnds = [];
  }

  for (final b in sorted) {
    if (b.startMinute >= clusterEnd) flush();
    var lane = laneEnds.indexWhere((end) => end <= b.startMinute);
    if (lane < 0) {
      lane = laneEnds.length;
      laneEnds.add(endOf(b));
    } else {
      laneEnds[lane] = endOf(b);
    }
    cluster.add((b, lane));
    clusterEnd = math.max(clusterEnd, endOf(b));
  }
  flush();
  return result;
}

/// Whole hours the time grid must cover.
({int start, int end}) hourBounds(Iterable<CalendarDay> days) {
  int? first, last;
  void cover(int from, int to) {
    first = math.min(first ?? from, from);
    last = math.max(last ?? to, to);
  }

  for (final d in days) {
    final hours = d.workingHours;
    if (hours != null) cover(hours.startMinute, hours.endMinute);
    for (final b in d.bookings.where(isShown)) {
      cover(b.startMinute, b.endMinute);
    }
  }
  if (first == null) return (start: 9, end: 18);
  return (start: first! ~/ 60, end: (last! / 60).ceil());
}
