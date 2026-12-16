import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sb_core/sb_core.dart';

import '../../auth/application/providers.dart';
import '../../calendar/application/calendar_providers.dart';
import '../../today/application/today_controller.dart';
import '../data/booking_detail_repository.dart';
import '../data/models/booking_action.dart';
import '../data/models/booking_detail.dart';

final bookingDetailRepositoryProvider = Provider<BookingDetailRepository>(
  (ref) => BookingDetailRepository(dio: ref.watch(dioProvider)),
);

/// How often an open booking is refetched. Null turns polling off (tests).
final bookingPollIntervalProvider = Provider<Duration?>((ref) => const Duration(seconds: 60));

/// Last good answer per salon and booking, for offline reading.
final bookingDetailCacheProvider = Provider<Map<String, BookingDetail>>((ref) {
  ref.watch(sessionEpochProvider);
  return {};
});

/// The client's history. It never blocks the booking: a failure just leaves it out.
final clientSummaryProvider = FutureProvider.autoDispose.family<ClientSummary?, String>((ref, userId) async {
  ref.watch(sessionEpochProvider);
  try {
    return await ref.watch(bookingDetailRepositoryProvider).fetchClient(userId);
  } on ApiError {
    return null;
  }
}, retry: (_, _) => null);

/// The buttons to show: what the API allows, narrowed by role. A specialist acts on their own
/// booking only; without a `staff_id` that cannot be told, so the API decides.
List<BookingAction> visibleActions(BookingDetail booking, SessionUser? user) {
  if (user == null) return const [];
  final staffId = user.staffId;
  if (user.role == Role.specialist && staffId != null && !booking.segments.any((s) => s.staffId == staffId)) {
    return const [];
  }
  return [
    for (final action in BookingAction.values)
      if (booking.allowedActions.contains(action.wire)) action,
  ];
}

class BookingDetailState {
  const BookingDetailState(
    this.detail, {
    this.busy,
    this.failure,
    this.fieldError,
    this.isStale = false,
    this.updatedElsewhere = false,
  });

  final BookingDetail detail;

  /// The action in flight.
  final BookingAction? busy;

  /// Why the last action failed.
  final String? failure;

  /// The API's complaint about the decline reason (422).
  final String? fieldError;

  /// Served from the cache because the device is offline.
  final bool isStale;

  /// The status changed without an action from this screen.
  final bool updatedElsewhere;

  BookingDetailState withBusy(BookingAction action) =>
      BookingDetailState(detail, busy: action, updatedElsewhere: updatedElsewhere);
}

/// One booking. Guards double taps and owns the idempotency key of the current attempt.
class BookingDetailController extends AsyncNotifier<BookingDetailState> {
  BookingDetailController(this.bookingId);
  final String bookingId;

  ({BookingAction action, String? reason, String key})? _attempt;

  /// Bumped by every refresh and action. An answer asked for under an older number is out of date.
  var _generation = 0;

  /// The reason an action failed, until a refetch has shown it: a plain refresh may overtake
  /// the one that was started to carry it.
  String? _pendingFailure;

  String get _cacheKey => '${ref.read(currentUserProvider)?.salonId}:$bookingId';

  @override
  Future<BookingDetailState> build() async {
    ref.watch(sessionEpochProvider);
    final every = ref.watch(bookingPollIntervalProvider);
    if (every != null) {
      final timer = Timer.periodic(every, (_) => reload());
      ref.onDispose(timer.cancel);
    }
    return _fetch(++_generation);
  }

  Future<BookingDetailState> _fetch(int generation) async {
    final cache = ref.read(bookingDetailCacheProvider);
    try {
      final detail = await ref.read(bookingDetailRepositoryProvider).fetch(bookingId);
      if (generation == _generation) cache[_cacheKey] = detail;
      return BookingDetailState(detail);
    } on ApiError catch (e) {
      if (e.status == 404 || e.status == 403) cache.remove(_cacheKey);
      final cached = e.isOffline ? cache[_cacheKey] : null;
      if (cached == null) rethrow;
      return BookingDetailState(cached, isStale: true);
    }
  }

  /// Refetch, keeping what is on screen if it fails. [failure] is shown with the new data; an
  /// earlier message and the "Updated" note are dropped.
  Future<void> reload({String? failure}) async {
    final before = state.value;
    // While loading, the load in flight is already the newest answer.
    if (state.isLoading || before?.busy != null) return;
    final generation = ++_generation;
    _pendingFailure = failure ?? _pendingFailure;
    try {
      final next = await _fetch(generation);
      if (!ref.mounted || generation != _generation) return;
      final changed = before != null && before.detail.status != next.detail.status;
      final message = _pendingFailure;
      _pendingFailure = null;
      state = AsyncData(
        BookingDetailState(
          next.detail,
          isStale: next.isStale,
          failure: message,
          updatedElsewhere: message == null && changed,
        ),
      );
    } catch (e, st) {
      if (!ref.mounted || generation != _generation) return;
      // Gone or no longer ours: the screen closes. Anything else keeps the booking shown.
      final gone = e is ApiError && (e.status == 404 || e.status == 403);
      if (gone || before == null) state = AsyncError(e, st);
    }
  }

  Future<void> retry() async {
    state = const AsyncLoading();
    ref.invalidateSelf();
  }

  Future<void> perform(BookingAction action, {String? reason}) async {
    final before = state.value;
    if (before == null || before.busy != null) return;
    _generation++;
    _pendingFailure = null;
    state = AsyncData(before.withBusy(action));
    final last = _attempt;
    final key = last != null && last.action == action && last.reason == reason ? last.key : ref.read(uuidProvider).v4();
    _attempt = (action: action, reason: reason, key: key);
    final keepAlive = ref.keepAlive(); // closing the sheet must not drop the outcome
    try {
      final result = await ref
          .read(bookingActionsRepositoryProvider)
          .perform(bookingId, action, reason: reason, idempotencyKey: key);
      _attempt = null;
      final json = result.json;
      final detail = json == null ? before.detail : BookingDetail.fromJson(json);
      ref.read(bookingDetailCacheProvider)[_cacheKey] = detail;
      state = AsyncData(BookingDetailState(detail));
      _applyToToday(action, result.status);
      _refreshLists();
    } catch (e) {
      // Keep the key only when the outcome is unknown: the retry is the same attempt.
      if (!isTransportError(e)) _attempt = null;
      final message = e is ApiError ? e.message : '$e';
      final status = e is ApiError ? e.status : null;
      if (status == 422) {
        state = AsyncData(BookingDetailState(before.detail, fieldError: message));
        return;
      }
      state = AsyncData(BookingDetailState(before.detail, failure: message));
      final moved = status == 409 || status == 404 || status == 403;
      // Also when the outcome is unknown: the action may have gone through.
      if (moved || isTransportError(e)) _refreshLists();
      if (moved) await reload(failure: message);
    } finally {
      keepAlive.close();
    }
  }

  // The suggested replacement for `exists` is not in this Riverpod version.
  // ignore: deprecated_member_use
  bool get _todayOpen => ref.exists(todayControllerProvider);

  /// Shows a confirmed action on Today before it refetches.
  void _applyToToday(BookingAction action, String status) {
    if (!_todayOpen) return;
    final today = ref.read(todayControllerProvider.notifier);
    if (action == BookingAction.accept || action == BookingAction.decline) {
      today.removeNeedsAction(bookingId);
    } else {
      today.applyStatus(bookingId, status);
    }
  }

  /// Today and Calendar show the same booking.
  void _refreshLists() {
    ref.invalidate(calendarProvider);
    if (_todayOpen) unawaited(ref.read(todayControllerProvider.notifier).refresh());
  }
}

final bookingDetailProvider = AsyncNotifierProvider.autoDispose
    .family<BookingDetailController, BookingDetailState, String>(BookingDetailController.new, retry: (_, _) => null);
