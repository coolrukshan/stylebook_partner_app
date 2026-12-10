import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sb_core/sb_core.dart';
import 'package:stylebook_partner/features/auth/application/providers.dart';
import 'package:stylebook_partner/features/booking_detail/data/models/booking_action.dart';
import 'package:stylebook_partner/features/today/application/request_card_controller.dart';
import 'package:stylebook_partner/features/today/application/today_controller.dart';
import 'package:stylebook_partner/features/today/application/today_scope_provider.dart';
import 'package:stylebook_partner/features/today/data/models/today_models.dart';

import '../../../support/today_fakes.dart';

SessionUser user(Role role, {String? staffId}) => SessionUser(
  id: 'u-1',
  fullName: 'Nimal Perera',
  role: role,
  salonId: 's-1',
  salonName: 'Elegance',
  staffId: staffId,
);

ProviderContainer make(
  SessionUser u, {
  FakeTodayRepository? today,
  FakeBookingActionsRepository? actions,
  DateTime? now,
}) {
  final c = ProviderContainer(
    overrides: [
      currentUserProvider.overrideWithValue(u),
      ...todayTestOverrides(today: today, actions: actions, now: now),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

Future<TodayState> load(ProviderContainer c) => c.read(todayControllerProvider.future);

void main() {
  group('staff_id rule', () {
    test('owner All staff omits it', () async {
      final repo = FakeTodayRepository();
      final c = make(user(Role.owner, staffId: 'st-me'), today: repo);
      await load(c);
      expect(repo.staffIds, [null]);
    });

    test('owner in Me scope sends own id and refetches once on change', () async {
      final repo = FakeTodayRepository();
      final c = make(user(Role.owner, staffId: 'st-me'), today: repo);
      await load(c);
      c.read(todayScopeProvider.notifier).select(TodayScope.me);
      await load(c);
      expect(repo.staffIds, [null, 'st-me']);
    });

    test('specialist always sends own id and cannot switch scope', () async {
      final repo = FakeTodayRepository();
      final c = make(user(Role.specialist, staffId: 'st-me'), today: repo);
      expect(c.read(todayScopeProvider), TodayScope.me);
      c.read(todayScopeProvider.notifier).select(TodayScope.allStaff);
      expect(c.read(todayScopeProvider), TodayScope.me);
      await load(c);
      expect(repo.staffIds, ['st-me']);
    });

    test('a null staffId is never sent, even in Me scope', () async {
      final repo = FakeTodayRepository();
      final c = make(user(Role.owner), today: repo);
      c.read(todayScopeProvider.notifier).select(TodayScope.me);
      await load(c);
      expect(repo.staffIds, [null]);
      expect(myBookingsUnavailable(user(Role.specialist)), isTrue);
      expect(myBookingsUnavailable(user(Role.specialist, staffId: 'x')), isFalse);
      expect(myBookingsUnavailable(user(Role.owner)), isFalse);
    });
  });

  test('loads once and keeps the data', () async {
    final repo = FakeTodayRepository();
    final c = make(user(Role.owner), today: repo);
    final s = await load(c);
    await load(c);
    expect(repo.calls, 1);
    expect(s.data.needsAction, hasLength(1));
    expect(s.fetchedAt, kNow);
    expect(s.isStale, isFalse);
  });

  test('a session epoch bump resets and refetches', () async {
    final repo = FakeTodayRepository();
    final c = make(user(Role.owner), today: repo);
    await load(c);
    c.read(sessionEpochProvider.notifier).increment();
    await load(c);
    expect(repo.calls, 2);
  });

  test('refresh keeps previous data and sets refreshError on failure', () async {
    final repo = FakeTodayRepository([
      PartnerToday.fromJson(todayJson()),
      const ApiError(message: 'boom', status: 500, isServer: true),
    ]);
    final c = make(user(Role.owner), today: repo);
    await load(c);
    await c.read(todayControllerProvider.notifier).refresh();
    final s = c.read(todayControllerProvider).requireValue;
    expect(s.data.needsAction, hasLength(1));
    expect(s.refreshError, isA<ApiError>());
  });

  test('offline falls back to the cached copy, marked stale', () async {
    final repo = FakeTodayRepository([PartnerToday.fromJson(todayJson()), ApiError.offline()]);
    final c = make(user(Role.owner), today: repo);
    await load(c);
    await c.read(todayControllerProvider.notifier).refresh();
    final s = c.read(todayControllerProvider).requireValue;
    expect(s.isStale, isTrue);
    expect(s.data.needsAction, hasLength(1));
  });

  test('error without any data surfaces as AsyncError', () async {
    final repo = FakeTodayRepository([const ApiError(message: 'boom', status: 500, isServer: true)]);
    final c = make(user(Role.owner), today: repo);
    await expectLater(load(c), throwsA(isA<ApiError>()));
  });

  test('a card past expires_at is hidden after the clock ticks', () async {
    final c = make(user(Role.owner));
    await load(c);
    expect(c.read(visibleNeedsActionProvider), hasLength(1)); // expires 04:15Z, now 03:30Z
    setNow(c, DateTime.utc(2026, 10, 29, 4, 16));
    expect(c.read(visibleNeedsActionProvider), isEmpty);
  });

  group('card actions', () {
    Future<(ProviderContainer, FakeTodayRepository, FakeBookingActionsRepository)> setup() async {
      final today = FakeTodayRepository([
        PartnerToday.fromJson(todayJson()),
        PartnerToday.fromJson(todayJson(needs: [])),
      ]);
      final actions = FakeBookingActionsRepository();
      final c = make(user(Role.owner), today: today, actions: actions);
      await load(c);
      return (c, today, actions);
    }

    test('accept success removes the card and refetches', () async {
      final (c, today, actions) = await setup();
      await c.read(requestCardControllerProvider('b-1').notifier).accept();
      expect(actions.calls.single.action, BookingAction.accept);
      expect(c.read(todayControllerProvider).requireValue.data.needsAction, isEmpty);
      expect(today.calls, 2);
    });

    test('double tap makes one call', () async {
      final (c, _, actions) = await setup();
      final gate = Completer<void>();
      actions.gate = gate.future;
      final n = c.read(requestCardControllerProvider('b-1').notifier);
      final first = n.accept();
      unawaited(n.accept());
      expect(c.read(requestCardControllerProvider('b-1')).phase, CardPhase.accepting);
      gate.complete();
      await first;
      expect(actions.calls, hasLength(1));
    });

    test('409 removes the card, shows the message and refetches', () async {
      final (c, today, actions) = await setup();
      actions.error = const ApiError(message: 'Already handled', status: 409, code: 'CONFLICT');
      await c.read(requestCardControllerProvider('b-1').notifier).accept();
      expect(c.read(todayControllerProvider).requireValue.data.needsAction, isEmpty);
      expect(c.read(todayNoticeProvider)!.kind, ActionFailureKind.conflict);
      expect(c.read(todayNoticeProvider)!.message, 'Already handled');
      expect(today.calls, 2);
    });

    test('403 keeps the card, notifies "not available", refetches, never retries', () async {
      final (c, today, actions) = await setup();
      actions.error = const ApiError(message: 'Forbidden', status: 403, code: 'FORBIDDEN');
      await c.read(requestCardControllerProvider('b-1').notifier).accept();
      expect(actions.calls, hasLength(1));
      expect(today.calls, 2);
      expect(c.read(todayNoticeProvider)!.kind, ActionFailureKind.notAvailable);
      expect(c.read(requestCardControllerProvider('b-1')).phase, CardPhase.idle);
    });

    test('OTP_REQUIRED after a cancelled step-up is a plain failure, no loop', () async {
      final (c, _, actions) = await setup();
      actions.error = const ApiError(message: 'Verify', status: 403, code: 'OTP_REQUIRED');
      await c.read(requestCardControllerProvider('b-1').notifier).accept();
      expect(actions.calls, hasLength(1));
    });

    test('idempotency key is reused after a network failure and renewed after a definitive answer', () async {
      final (c, _, actions) = await setup();
      final n = c.read(requestCardControllerProvider('b-1').notifier);
      actions.error = ApiError.offline();
      await n.accept();
      await n.accept();
      expect(actions.calls[1].key, actions.calls[0].key);
      actions.error = const ApiError(message: 'no', status: 409);
      await n.accept();
      actions.error = null;
      await n.accept();
      expect(actions.calls.last.key, isNot(actions.calls[0].key));
    });

    test('decline opens the panel, closes it, and confirms with a reason', () async {
      final (c, _, actions) = await setup();
      final n = c.read(requestCardControllerProvider('b-1').notifier);
      n.openDecline();
      expect(c.read(requestCardControllerProvider('b-1')).phase, CardPhase.decliningOpen);
      n.closeDecline();
      expect(c.read(requestCardControllerProvider('b-1')).phase, CardPhase.idle);
      n.openDecline();
      await n.decline('Fully booked');
      expect(actions.calls.single.action, BookingAction.decline);
      expect(actions.calls.single.reason, 'Fully booked');
    });

    test('422 stays in the decline panel with the message', () async {
      final (c, _, actions) = await setup();
      final n = c.read(requestCardControllerProvider('b-1').notifier);
      n.openDecline();
      actions.error = const ApiError(message: 'Reason too long', status: 422);
      await n.decline('x');
      final s = c.read(requestCardControllerProvider('b-1'));
      expect(s.phase, CardPhase.decliningOpen);
      expect(s.failure!.kind, ActionFailureKind.validation);
    });

    test('Start updates the in-chair row from the returned status', () async {
      final today = FakeTodayRepository([
        PartnerToday.fromJson(todayJson(chair: [chairJson(status: 'checked_in')])),
      ]);
      final actions = FakeBookingActionsRepository()..status = 'in_service';
      final c = make(user(Role.owner), today: today, actions: actions);
      await load(c);
      await c.read(requestCardControllerProvider('c-1').notifier).advance(BookingAction.start);
      expect(actions.calls.single.action, BookingAction.start);
      expect(today.calls, 2);
    });
  });
}
