import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:stylebook_partner/features/booking_detail/data/booking_actions_repository.dart';
import 'package:stylebook_partner/features/booking_detail/data/models/booking_action.dart';
import 'package:stylebook_partner/features/booking_detail/data/models/move_request.dart';
import 'package:stylebook_partner/features/today/application/realtime_provider.dart';
import 'package:stylebook_partner/features/today/application/today_controller.dart';
import 'package:stylebook_partner/features/today/data/models/today_models.dart';
import 'package:stylebook_partner/features/today/data/today_repository.dart';

/// Fixed "now" used by every Today test: 2026-10-29 03:30 UTC = 9:00 AM in Colombo.
final kNow = DateTime.utc(2026, 10, 29, 3, 30);

Map<String, dynamic> serviceJson({
  String name = 'Haircut & Blowdry',
  String staff = 'Alice Stylist',
  String staffId = 'st-1',
  int minutes = 45,
}) => {'service_name': name, 'staff_name': staff, 'staff_id': staffId, 'duration_minutes': minutes};

Map<String, dynamic> needsJson({
  String id = 'b-1',
  String client = 'Sarah Connor',
  String start = '2026-10-29T04:30:00Z',
  String end = '2026-10-29T05:15:00Z',
  String? expires = '2026-10-29T04:15:00Z',
  bool returning = true,
  String? bookingFor,
  String location = 'salon',
  String staffId = 'st-1',
}) => {
  'booking_id': id,
  'client_name': client,
  'services': [serviceJson(staffId: staffId)],
  'start_time_utc': start,
  'end_time_utc': end,
  'total_cents': 350000,
  'status': 'requested',
  'expires_at': expires,
  'is_returning_client': returning,
  'booking_for_name': bookingFor,
  'location_type': location,
  'created_at': '2026-10-29T03:05:00Z',
};

Map<String, dynamic> chairJson({
  String id = 'c-1',
  String status = 'in_service',
  String client = 'John Doe',
  String staffId = 'st-2',
  String start = '2026-10-29T03:00:00Z',
  String end = '2026-10-29T04:30:00Z',
}) => {
  'booking_id': id,
  'client_name': client,
  'services': [serviceJson(name: 'Beard Trim', staff: 'Bob Barber', staffId: staffId, minutes: 30)],
  'start_time_utc': start,
  'end_time_utc': end,
  'total_cents': 200000,
  'status': status,
  'staff_id': staffId,
  'staff_name': 'Bob Barber',
  'elapsed_minutes': 15,
  'remaining_minutes': 15,
};

Map<String, dynamic> upNextJson({
  String id = 'u-1',
  String client = 'Ann Lee',
  String start = '2026-10-29T05:00:00Z',
  String end = '2026-10-29T05:45:00Z',
  String staffId = 'st-1',
}) => {
  'booking_id': id,
  'client_name': client,
  'services': [serviceJson(staffId: staffId)],
  'start_time_utc': start,
  'end_time_utc': end,
  'total_cents': 100000,
  'status': 'confirmed',
  'staff_id': staffId,
  'staff_name': 'Alice Stylist',
  'minutes_until_start': 90,
};

Map<String, dynamic> todayJson({
  List<Map<String, dynamic>>? needs,
  List<Map<String, dynamic>>? chair,
  List<Map<String, dynamic>>? upNext,
  String timeZone = 'Asia/Colombo',
  int total = 12,
  int revenue = 4500000,
}) => {
  'date': '2026-10-29',
  'time_zone': timeZone,
  'needs_action': needs ?? [needsJson()],
  'in_chair': chair ?? [chairJson()],
  'up_next': upNext ?? [upNextJson()],
  'stats': {
    'total_bookings_today': total,
    'completed_today': 4,
    'revenue_today_cents': revenue,
    'cancellations_today': 0,
    'no_shows_today': 0,
    'walk_ins_today': 1,
  },
};

/// Scriptable Today repository. Each fetch pops the next result; the last one repeats.
class FakeTodayRepository implements TodayRepository {
  FakeTodayRepository([List<Object>? results]) : results = results ?? [PartnerToday.fromJson(todayJson())];

  final List<Object> results; // PartnerToday or an Object to throw
  final staffIds = <String?>[];
  int get calls => staffIds.length;
  Future<void>? gate;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<PartnerToday> fetch({DateTime? date, String? staffId}) async {
    staffIds.add(staffId);
    if (gate != null) await gate;
    final i = (calls - 1).clamp(0, results.length - 1);
    final r = results[i];
    if (r is PartnerToday) return r;
    throw r;
  }
}

class FakeBookingActionsRepository implements BookingActionsRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  Object? error;
  String status = 'confirmed';

  /// The booking returned with the result, for screens that redraw from it.
  Map<String, dynamic>? json;
  Future<void>? gate;
  final calls = <({String id, BookingAction action, String? reason, String key})>[];
  final moves = <MoveRequest?>[];

  @override
  Future<BookingActionResult> perform(
    String bookingId,
    BookingAction action, {
    String? reason,
    required String idempotencyKey,
    MoveRequest? move,
  }) async {
    calls.add((id: bookingId, action: action, reason: reason, key: idempotencyKey));
    moves.add(move);
    if (gate != null) await gate;
    if (error != null) throw error!;
    return BookingActionResult(bookingId: bookingId, status: status, json: json);
  }
}

class _FixedNow extends NowNotifier {
  _FixedNow(this.value);
  final DateTime value;
  @override
  DateTime build() => value;
  void set(DateTime t) => state = t;
}

/// Overrides that keep Today tests off the network and free of timers.
List<Override> todayTestOverrides({
  TodayRepository? today,
  FakeBookingActionsRepository? actions,
  DateTime? now,
  bool declineEnabled = true,
  TodayEventSource? eventSource,
  DateTime Function()? clock,
}) => [
  todayRepositoryProvider.overrideWithValue(today ?? FakeTodayRepository()),
  bookingActionsRepositoryProvider.overrideWithValue(actions ?? FakeBookingActionsRepository()),
  nowProvider.overrideWith(() => _FixedNow(now ?? kNow)),
  declineEnabledProvider.overrideWithValue(declineEnabled),
  clockProvider.overrideWithValue(clock ?? () => now ?? kNow),
  if (eventSource == null)
    todayAutoRefreshProvider.overrideWithValue(null)
  else ...[
    todayEventSourceProvider.overrideWithValue(eventSource),
    // Push events only: the 60 s poll timer stays out of tests.
    todayAutoRefreshProvider.overrideWith((ref) {
      final sub = eventSource.events.listen((_) => ref.read(todayControllerProvider.notifier).refresh());
      ref.onDispose(sub.cancel);
    }),
  ],
];

/// Moves the fixed clock (tick) in a test.
void setNow(ProviderContainer c, DateTime t) => (c.read(nowProvider.notifier) as _FixedNow).set(t);
