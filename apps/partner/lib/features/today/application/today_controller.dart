import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sb_core/sb_core.dart';
import 'package:uuid/uuid.dart';

import '../../auth/application/providers.dart';
import '../../booking_detail/data/booking_actions_repository.dart';
import '../../booking_detail/data/models/booking_action.dart';
import '../data/models/today_models.dart';
import '../data/today_repository.dart';
import 'today_cache.dart';
import 'today_scope_provider.dart';

final todayRepositoryProvider = Provider<TodayRepository>((ref) => TodayRepository(dio: ref.watch(dioProvider)));

final bookingActionsRepositoryProvider = Provider<BookingActionsRepository>(
  (ref) => BookingActionsRepository(dio: ref.watch(dioProvider)),
);

/// Whether Decline can be offered. Off until the contract confirms how the reason is sent.
final declineEnabledProvider = Provider<bool>((ref) => kDeclineReasonSupported);

final todayCacheProvider = Provider<TodayCache>((ref) => InMemoryTodayCache());

/// Clock for fetch timestamps. Overridden in tests.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Ticks once a minute so expiry and the "Next" highlight stay current without a refetch.
class NowNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final timer = Timer.periodic(const Duration(minutes: 1), (_) => state = ref.read(clockProvider)().toUtc());
    ref.onDispose(timer.cancel);
    return ref.read(clockProvider)().toUtc();
  }
}

final nowProvider = NotifierProvider<NowNotifier, DateTime>(NowNotifier.new);

final uuidProvider = Provider<Uuid>((ref) => const Uuid());

class TodayState {
  const TodayState({
    required this.data,
    required this.fetchedAt,
    required this.scopeKey,
    this.isStale = false,
    this.refreshError,
  });

  /// Salon and staff filter [data] was loaded for.
  final String scopeKey;

  final PartnerToday data;
  final DateTime fetchedAt;

  /// True when [data] could not be reloaded because the device is offline.
  final bool isStale;

  /// Set when a refresh failed and the previous data is kept.
  final Object? refreshError;

  TodayState copyWith({PartnerToday? data, bool? isStale, Object? refreshError, bool clearError = false}) => TodayState(
    data: data ?? this.data,
    fetchedAt: fetchedAt,
    scopeKey: scopeKey,
    isStale: isStale ?? this.isStale,
    refreshError: clearError ? null : (refreshError ?? this.refreshError),
  );
}

/// Loads `/v1/partner/today` once per scope; refreshes keep the previous data on failure.
class TodayController extends AsyncNotifier<TodayState> {
  String _cacheKey(SessionUser user, String? staffId) => '${user.salonId}:${staffId ?? 'all'}';

  /// Bumped whenever the screen moves on (new scope or session, newer refresh, local change).
  /// A fetch that started under an older number is dropped.
  var _generation = 0;

  /// The most recently started fetch, for a load that was overtaken while in flight.
  Future<TodayState>? _latest;

  /// The data on screen. Null while loading or failed, even though Riverpod still holds the
  /// previous value then: it may belong to another scope or session.
  TodayState? get _current => switch (state) {
    AsyncData(:final value) => value,
    _ => null,
  };

  @override
  Future<TodayState> build() {
    final generation = ++_generation;
    ref.watch(sessionEpochProvider);
    final user = ref.watch(currentUserProvider);
    final scope = ref.watch(todayScopeProvider);
    if (user == null) throw const ApiError(message: 'Not signed in', code: 'UNAUTHENTICATED');
    final own = _latest = _fetch(user, todayStaffIdFor(user, scope), generation);
    return _settle(own, generation);
  }

  /// Riverpod applies whatever `build` returns, even after something newer reached the screen.
  /// So an overtaken load yields the newer data, or waits for the newest fetch.
  Future<TodayState> _settle(Future<TodayState> own, int generation) async {
    try {
      final result = await own;
      if (generation == _generation) return result;
    } catch (_) {
      if (generation == _generation) rethrow;
    }
    return _current ?? await _settle(_latest!, _generation);
  }

  Future<TodayState> _fetch(SessionUser user, String? staffId, int generation) async {
    final key = _cacheKey(user, staffId);
    final cache = ref.read(todayCacheProvider);
    try {
      final data = await ref.read(todayRepositoryProvider).fetch(staffId: staffId);
      final at = ref.read(clockProvider)();
      if (generation == _generation) cache.write(key, data, at);
      return TodayState(data: data, fetchedAt: at, scopeKey: key);
    } on ApiError catch (e) {
      final cached = e.isOffline ? cache.read(key) : null;
      if (cached != null) {
        return TodayState(data: cached.data, fetchedAt: cached.fetchedAt, scopeKey: key, isStale: true);
      }
      rethrow;
    }
  }

  /// Refetch. Keeps what is on screen when it fails (banner with Retry instead of a blank page).
  /// Only a [userRetry] swaps the error view for the skeleton; polls and resume stay quiet.
  Future<void> refresh({bool userRetry = false}) async {
    final user = ref.read(currentUserProvider);
    if (user == null) return;
    final previous = _current;
    final generation = ++_generation;
    final staffId = todayStaffIdFor(user, ref.read(todayScopeProvider));
    if (previous == null && userRetry) {
      state = const AsyncLoading<TodayState>();
    }
    try {
      final next = await (_latest = _fetch(user, staffId, generation));
      if (generation != _generation) return;
      // Offline: what is on screen is at least as new as the cache, as long as it is this scope's.
      final keep = next.isStale && previous?.scopeKey == next.scopeKey;
      state = AsyncData(keep ? previous!.copyWith(isStale: true, clearError: true) : next);
    } catch (e, st) {
      if (generation != _generation) return;
      state = previous == null ? AsyncError<TodayState>(e, st) : AsyncData(previous.copyWith(refreshError: e));
    }
  }

  /// Drops a request card locally (after accept / decline / 404 / 409).
  void removeNeedsAction(String bookingId) => _applyLocal(
    (data) => data.copyWith(
      needsAction: [
        for (final n in data.needsAction)
          if (n.bookingId != bookingId) n,
      ],
    ),
  );

  /// Applies the status returned by an in-chair action, then the caller refetches.
  void applyStatus(String bookingId, String status) => _applyLocal(
    (data) => data.copyWith(
      inChair: [
        for (final c in data.inChair)
          if (c.bookingId != bookingId)
            c
          else if (status != 'completed')
            InChairItem(
              bookingId: c.bookingId,
              clientName: c.clientName,
              services: c.services,
              startTimeUtc: c.startTimeUtc,
              endTimeUtc: c.endTimeUtc,
              totalCents: c.totalCents,
              status: status,
              staffId: c.staffId,
              staffName: c.staffName,
              elapsedMinutes: c.elapsedMinutes,
              remainingMinutes: c.remainingMinutes,
            ),
      ],
    ),
  );

  /// A change the API confirmed. It goes into the cache too (every scope), so an offline
  /// reload cannot bring the old state back.
  void _applyLocal(PartnerToday Function(PartnerToday data) change) {
    ref.read(todayCacheProvider).updateAll(change);
    final s = _current;
    if (s == null) return;
    _generation++;
    state = AsyncData(s.copyWith(data: change(s.data)));
  }
}

/// No automatic retry: a failure shows the banner with a Retry button instead of hammering the API.
final todayControllerProvider = AsyncNotifierProvider<TodayController, TodayState>(
  TodayController.new,
  retry: (_, _) => null,
);

/// Request cards still worth showing: the clock marks one expired when `expires_at` has passed
/// (the API decides for real after the next refetch).
final visibleNeedsActionProvider = Provider<List<NeedsActionItem>>((ref) {
  final data = ref.watch(todayControllerProvider).value?.data;
  final now = ref.watch(nowProvider);
  if (data == null) return const [];
  return [
    for (final n in data.needsAction)
      if (n.expiresAt == null || n.expiresAt!.isAfter(now)) n,
  ];
});

/// True for transport-level failures where the outcome of an action is unknown.
bool isTransportError(Object e) => e is DioException || (e is ApiError && (e.isOffline || e.isServer));
