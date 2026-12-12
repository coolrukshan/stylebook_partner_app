import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sb_core/sb_core.dart';

import '../../auth/application/providers.dart';
import '../../today/application/today_controller.dart' show clockProvider;
import '../data/calendar_repository.dart';
import '../data/models/calendar_models.dart';
import 'calendar_logic.dart';

final calendarRepositoryProvider = Provider<CalendarRepository>(
  (ref) => CalendarRepository(dio: ref.watch(dioProvider)),
);

/// Today on the salon's clock, as a plain date.
DateTime salonToday(DateTime now, String timeZone) {
  final t = SalonClock.toSalonTime(now.toUtc(), timeZone);
  return DateTime(t.year, t.month, t.day);
}

class CalendarSelection {
  const CalendarSelection({required this.date, required this.view, this.staffId, this.followsToday = true});
  final DateTime date;
  final CalendarView view;

  /// Null = Everyone.
  final String? staffId;

  /// False once another date than today is picked; then a new day leaves [date] alone.
  final bool followsToday;
}

/// Opens on Day, today, the signed-in worker's own column (Everyone without a `staff_id`).
/// A specialist is always held to their own id.
class CalendarSelectionNotifier extends Notifier<CalendarSelection> {
  @override
  CalendarSelection build() {
    ref.watch(sessionEpochProvider);
    ref.watch(currentUserProvider);
    return _initial();
  }

  SessionUser? get _user => ref.read(currentUserProvider);

  DateTime get _today => salonToday(ref.read(clockProvider)(), _user?.timeZone ?? SessionUser.defaultTimeZone);

  CalendarSelection _initial() => CalendarSelection(date: _today, view: CalendarView.day, staffId: _user?.staffId);

  void selectDate(DateTime date) =>
      state = CalendarSelection(date: date, view: state.view, staffId: state.staffId, followsToday: date == _today);

  void goToToday() => selectDate(_today);

  /// Moves on to the new day when the screen was showing today.
  void syncToday() {
    if (state.followsToday && state.date != _today) goToToday();
  }

  /// Moves by the unit of the current view.
  void step(int direction) => selectDate(
    addDays(
      state.date,
      direction *
          switch (state.view) {
            CalendarView.day => 1,
            CalendarView.week => 7,
            CalendarView.list => 31,
          },
    ),
  );

  /// Coming back to Day returns to today's own column.
  void selectView(CalendarView view) {
    if (view == state.view) return;
    state = view == CalendarView.day
        ? _initial()
        : CalendarSelection(date: state.date, view: view, staffId: state.staffId, followsToday: state.followsToday);
  }

  void selectStaff(String? staffId) {
    if (_user?.role == Role.specialist) return;
    state = CalendarSelection(date: state.date, view: state.view, staffId: staffId, followsToday: state.followsToday);
  }
}

final calendarSelectionProvider = NotifierProvider<CalendarSelectionNotifier, CalendarSelection>(
  CalendarSelectionNotifier.new,
);

/// One request. [owner] keeps one account's answers from ever being shown to another.
typedef CalendarQuery = ({String owner, DateTime from, DateTime to, CalendarView view, String? staffId});

class CalendarResult {
  const CalendarResult({required this.query, required this.data, required this.fetchedAt, this.isStale = false});
  final CalendarQuery query;
  final PartnerCalendar data;
  final DateTime fetchedAt;

  /// Served from the cache because the device is offline.
  final bool isStale;
}

/// Last good answer per request, in memory (a drift store would replace it).
final calendarCacheProvider = Provider<Map<CalendarQuery, CalendarResult>>((ref) => {});

/// The newest cached answer that covers [query]: the same request, or for a day, a week of the same
/// account, salon and staff filter that contains it.
CalendarResult? _cached(Map<CalendarQuery, CalendarResult> cache, CalendarQuery query) {
  var best = cache[query];
  if (query.view != CalendarView.day) return best;
  for (final r in cache.values) {
    final q = r.query;
    final covers =
        q.view == CalendarView.week &&
        q.owner == query.owner &&
        q.staffId == query.staffId &&
        !query.from.isBefore(q.from) &&
        !query.from.isAfter(q.to);
    if (covers && (best == null || r.fetchedAt.isAfter(best.fetchedAt))) best = r;
  }
  return best;
}

/// No automatic retry: a failure shows a Retry button.
final calendarProvider = FutureProvider.autoDispose.family<CalendarResult, CalendarQuery>((ref, query) async {
  ref.watch(sessionEpochProvider);
  final cache = ref.watch(calendarCacheProvider);
  final timeZone = ref.watch(currentUserProvider)?.timeZone ?? SessionUser.defaultTimeZone;
  try {
    final data = await ref
        .watch(calendarRepositoryProvider)
        .fetch(from: query.from, to: query.to, view: query.view, staffId: query.staffId, timeZone: timeZone);
    return cache[query] = CalendarResult(query: query, data: data, fetchedAt: ref.read(clockProvider)());
  } on ApiError catch (e) {
    final cached = e.isOffline ? _cached(cache, query) : null;
    if (cached == null) rethrow;
    return CalendarResult(query: query, data: cached.data, fetchedAt: cached.fetchedAt, isStale: true);
  }
}, retry: (_, _) => null);
