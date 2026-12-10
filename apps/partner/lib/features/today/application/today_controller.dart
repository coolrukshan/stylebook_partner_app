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
  const TodayState({required this.data, required this.fetchedAt, this.isStale = false, this.refreshError});

  final PartnerToday data;
  final DateTime fetchedAt;

  /// True when [data] came from the offline cache.
  final bool isStale;

  /// Set when a refresh failed and the previous data is kept.
  final Object? refreshError;

  TodayState copyWith({PartnerToday? data, bool? isStale, Object? refreshError, bool clearError = false}) => TodayState(
    data: data ?? this.data,
    fetchedAt: fetchedAt,
    isStale: isStale ?? this.isStale,
    refreshError: clearError ? null : (refreshError ?? this.refreshError),
  );
}

/// Loads `/v1/partner/today` once per scope; refreshes keep the previous data on failure.
class TodayController extends AsyncNotifier<TodayState> {
  String _cacheKey(SessionUser user, String? staffId) => '${user.salonId}:${staffId ?? 'all'}';

  @override
  Future<TodayState> build() async {
    ref.watch(sessionEpochProvider);
    final user = ref.watch(currentUserProvider);
    final scope = ref.watch(todayScopeProvider);
    if (user == null) throw const ApiError(message: 'Not signed in', code: 'UNAUTHENTICATED');
    return _fetch(user, todayStaffIdFor(user, scope));
  }

  Future<TodayState> _fetch(SessionUser user, String? staffId) async {
    final key = _cacheKey(user, staffId);
    final cache = ref.read(todayCacheProvider);
    try {
      final data = await ref.read(todayRepositoryProvider).fetch(staffId: staffId);
      final at = ref.read(clockProvider)();
      cache.write(key, data, at);
      return TodayState(data: data, fetchedAt: at);
    } on ApiError catch (e) {
      final cached = e.isOffline ? cache.read(key) : null;
      if (cached != null) return TodayState(data: cached.data, fetchedAt: cached.fetchedAt, isStale: true);
      rethrow;
    }
  }

  /// Refetch. Keeps what is on screen when it fails (banner with Retry instead of a blank page).
  Future<void> refresh() async {
    final user = ref.read(currentUserProvider);
    if (user == null) return;
    final previous = state.value;
    final staffId = todayStaffIdFor(user, ref.read(todayScopeProvider));
    if (previous == null) {
      state = const AsyncLoading<TodayState>();
    }
    try {
      final next = await _fetch(user, staffId);
      state = AsyncData(next);
    } catch (e, st) {
      state = previous == null ? AsyncError<TodayState>(e, st) : AsyncData(previous.copyWith(refreshError: e));
    }
  }

  /// Drops a request card locally (after accept / decline / 404 / 409).
  void removeNeedsAction(String bookingId) {
    final s = state.value;
    if (s == null) return;
    state = AsyncData(
      s.copyWith(
        data: s.data.copyWith(
          needsAction: [
            for (final n in s.data.needsAction)
              if (n.bookingId != bookingId) n,
          ],
        ),
      ),
    );
  }

  /// Applies the status returned by an in-chair action, then the caller refetches.
  void applyStatus(String bookingId, String status) {
    final s = state.value;
    if (s == null) return;
    final chair = <InChairItem>[
      for (final c in s.data.inChair)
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
    ];
    state = AsyncData(s.copyWith(data: s.data.copyWith(inChair: chair)));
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
