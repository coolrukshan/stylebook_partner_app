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
import 'package:stylebook_partner/features/today/data/today_repository.dart';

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

  group('idempotency key belongs to one action', () {
    const timeout = ApiError(message: 'timeout', isOffline: true);

    Future<(RequestCardController, FakeBookingActionsRepository)> setup(String id) async {
      final actions = FakeBookingActionsRepository()..error = timeout;
      final c = make(user(Role.owner), actions: actions);
      await load(c);
      return (c.read(requestCardControllerProvider(id).notifier), actions);
    }

    test('Start times out, then Complete sends a new key', () async {
      final (n, actions) = await setup('c-1');
      await n.advance(BookingAction.start);
      await n.advance(BookingAction.complete);
      expect(actions.calls[1].key, isNot(actions.calls[0].key));
    });

    test('Accept times out, then Decline sends a new key', () async {
      final (n, actions) = await setup('b-1');
      await n.accept();
      await n.decline('Fully booked');
      expect(actions.calls[1].key, isNot(actions.calls[0].key));
    });

    test('Decline retried with another reason sends a new key; the same reason reuses it', () async {
      final (n, actions) = await setup('b-1');
      await n.decline('Fully booked');
      await n.decline('Fully booked');
      await n.decline('Other reason');
      expect(actions.calls[1].key, actions.calls[0].key);
      expect(actions.calls[2].key, isNot(actions.calls[1].key));
    });
  });

  group('late responses are dropped', () {
    PartnerToday data({List<Map<String, dynamic>>? needs, List<Map<String, dynamic>>? chair}) =>
        PartnerToday.fromJson(todayJson(needs: needs, chair: chair));

    Future<(ProviderContainer, _ManualTodayRepository)> setup({List<Map<String, dynamic>>? chair}) async {
      final repo = _ManualTodayRepository();
      final c = ProviderContainer(
        overrides: [
          currentUserProvider.overrideWithValue(user(Role.owner, staffId: 'st-me')),
          ...todayTestOverrides(today: repo, actions: FakeBookingActionsRepository()..status = 'in_service'),
        ],
      );
      addTearDown(c.dispose);
      c.listen(todayControllerProvider, (_, _) {});
      final first = load(c);
      repo.pending[0].complete(data(chair: chair));
      await first;
      return (c, repo);
    }

    TodayState current(ProviderContainer c) => c.read(todayControllerProvider).requireValue;

    test('a refresh from the previous scope never overwrites the new scope', () async {
      final (c, repo) = await setup();
      final old = c.read(todayControllerProvider.notifier).refresh();
      c.read(todayScopeProvider.notifier).select(TodayScope.me);
      final mine = load(c);
      repo.pending[2].complete(data(needs: [needsJson(client: 'Mine')]));
      await mine;
      repo.pending[1].complete(data(needs: [needsJson(client: 'Everyone')]));
      await old;
      expect(current(c).data.needsAction.single.clientName, 'Mine');
    });

    test('a refresh in flight during Accept cannot bring the card back', () async {
      final (c, repo) = await setup();
      final old = c.read(todayControllerProvider.notifier).refresh();
      final accept = c.read(requestCardControllerProvider('b-1').notifier).accept();
      await pumpEventQueue();
      repo.pending[1].complete(data());
      await old;
      expect(current(c).data.needsAction, isEmpty);
      repo.pending[2].complete(data(needs: []));
      await accept;
      expect(current(c).data.needsAction, isEmpty);
    });

    test('a failed refresh in flight during Accept cannot bring the card back', () async {
      final (c, repo) = await setup();
      final old = c.read(todayControllerProvider.notifier).refresh();
      c.read(todayControllerProvider.notifier).removeNeedsAction('b-1');
      repo.pending[1].completeError(const ApiError(message: 'boom', status: 500, isServer: true));
      await old;
      expect(current(c).data.needsAction, isEmpty);
    });

    test('a refresh in flight during Start cannot undo the new status', () async {
      final (c, repo) = await setup(chair: [chairJson(status: 'checked_in')]);
      final old = c.read(todayControllerProvider.notifier).refresh();
      c.read(todayControllerProvider.notifier).applyStatus('c-1', 'in_service');
      repo.pending[1].complete(data(chair: [chairJson(status: 'checked_in')]));
      await old;
      expect(current(c).data.inChair.single.status, 'in_service');
    });

    test('of two refreshes the older one cannot win by finishing last', () async {
      final (c, repo) = await setup();
      final older = c.read(todayControllerProvider.notifier).refresh();
      final newer = c.read(todayControllerProvider.notifier).refresh();
      repo.pending[2].complete(data(needs: [needsJson(client: 'Newer')]));
      await newer;
      repo.pending[1].complete(data(needs: [needsJson(client: 'Older')]));
      await older;
      expect(current(c).data.needsAction.single.clientName, 'Newer');
    });

    test('a local change after a failed scope switch does not restore the old scope', () async {
      final (c, repo) = await setup();
      c.read(todayScopeProvider.notifier).select(TodayScope.me);
      final mine = load(c);
      repo.pending[1].completeError(const ApiError(message: 'boom', status: 500, isServer: true));
      await expectLater(mine, throwsA(isA<ApiError>()));
      c.read(todayControllerProvider.notifier).removeNeedsAction('b-1');
      c.read(todayControllerProvider.notifier).applyStatus('c-1', 'completed');
      expect(c.read(todayControllerProvider).hasError, isTrue);
    });
  });

  group('a superseded load never overwrites newer results', () {
    const boom = ApiError(message: 'boom', status: 500, isServer: true);
    PartnerToday named(String client) => PartnerToday.fromJson(todayJson(needs: [needsJson(client: client)]));

    /// The first load is still pending. [seen] records every client name that reached the screen.
    (ProviderContainer, _ManualTodayRepository, List<String>) start({FakeBookingActionsRepository? actions}) {
      final repo = _ManualTodayRepository();
      final c = ProviderContainer(
        overrides: [
          currentUserProvider.overrideWithValue(user(Role.owner, staffId: 'st-me')),
          ...todayTestOverrides(today: repo, actions: actions),
        ],
      );
      addTearDown(c.dispose);
      final seen = <String>[];
      c.listen(todayControllerProvider, (_, next) {
        if (next case AsyncData(:final value)) seen.addAll(value.data.needsAction.map((n) => n.clientName));
      }, fireImmediately: true);
      return (c, repo, seen);
    }

    AsyncValue<TodayState> now(ProviderContainer c) => c.read(todayControllerProvider);
    String client(ProviderContainer c) => now(c).requireValue.data.needsAction.single.clientName;
    Future<void> poll(ProviderContainer c) => c.read(todayControllerProvider.notifier).refresh();

    test('poll during the first load finishes first', () async {
      final (c, repo, seen) = start();
      final newer = poll(c);
      repo.pending[1].complete(named('Newer'));
      await newer;
      repo.pending[0].complete(named('Older'));
      await pumpEventQueue();
      expect(client(c), 'Newer');
      expect(seen, isNot(contains('Older')));
    });

    test('poll during the first load finishes last', () async {
      final (c, repo, seen) = start();
      final newer = poll(c);
      repo.pending[0].complete(named('Older'));
      await pumpEventQueue();
      repo.pending[1].complete(named('Newer'));
      await newer;
      await pumpEventQueue();
      expect(client(c), 'Newer');
      expect(seen, isNot(contains('Older')));
    });

    test('the old load failing after the newer one succeeded keeps the data', () async {
      final (c, repo, _) = start();
      final newer = poll(c);
      repo.pending[1].complete(named('Newer'));
      await newer;
      repo.pending[0].completeError(boom);
      await pumpEventQueue();
      expect(now(c).hasError, isFalse);
      expect(client(c), 'Newer');
    });

    test('the old load failing before the newer one succeeds is not shown', () async {
      final (c, repo, _) = start();
      final newer = poll(c);
      repo.pending[0].completeError(boom);
      await pumpEventQueue();
      expect(now(c).hasError, isFalse);
      repo.pending[1].complete(named('Newer'));
      await newer;
      await pumpEventQueue();
      expect(client(c), 'Newer');
    });

    test('a second poll started while the load waits for the first one wins', () async {
      final (c, repo, seen) = start();
      final first = poll(c);
      repo.pending[0].complete(named('Load'));
      await pumpEventQueue();
      final second = poll(c);
      repo.pending[1].complete(named('First poll'));
      await first;
      await pumpEventQueue();
      repo.pending[2].complete(named('Second poll'));
      await second;
      await pumpEventQueue();
      expect(client(c), 'Second poll');
      expect(seen.toSet(), {'Second poll'});
    });

    for (final loadFirst in [true, false]) {
      test(
        'Accept then a scope switch: the card stays gone (${loadFirst ? 'load' : 'refetch'} finishes first)',
        () async {
          final gate = Completer<void>();
          final actions = FakeBookingActionsRepository()..gate = gate.future;
          final (c, repo, _) = start(actions: actions);
          repo.pending[0].complete(named('Sarah'));
          await load(c);
          final accept = c.read(requestCardControllerProvider('b-1').notifier).accept();
          c.read(todayScopeProvider.notifier).select(TodayScope.me);
          await pumpEventQueue(); // the new scope's load starts before the accept is answered
          gate.complete();
          await pumpEventQueue();
          expect(repo.pending, hasLength(3));
          final before = named('Sarah'); // fetched before the accept
          final after = PartnerToday.fromJson(todayJson(needs: []));
          if (loadFirst) {
            repo.pending[1].complete(before);
            await pumpEventQueue();
            repo.pending[2].complete(after);
          } else {
            repo.pending[2].complete(after);
            await pumpEventQueue();
            repo.pending[1].complete(before);
          }
          await accept;
          await pumpEventQueue();
          expect(now(c).requireValue.data.needsAction, isEmpty);
        },
      );
    }
  });

  group('offline after a change', () {
    PartnerToday withCard() => PartnerToday.fromJson(todayJson(chair: [chairJson(status: 'checked_in')]));
    final offline = ApiError.offline();

    Future<(ProviderContainer, FakeTodayRepository)> setup(List<Object> results) async {
      final repo = FakeTodayRepository(results);
      final c = make(
        user(Role.owner, staffId: 'st-me'),
        today: repo,
        actions: FakeBookingActionsRepository()..status = 'in_service',
      );
      c.listen(todayControllerProvider, (_, _) {});
      await load(c);
      return (c, repo);
    }

    TodayState current(ProviderContainer c) => c.read(todayControllerProvider).requireValue;

    Future<void> switchTo(ProviderContainer c, TodayScope scope) async {
      c.read(todayScopeProvider.notifier).select(scope);
      try {
        await load(c);
      } on ApiError {
        // offline without a cache for that scope
      }
    }

    test('the accepted card does not come back from the cache; the data is marked stale', () async {
      final (c, _) = await setup([withCard(), offline]);
      await c.read(requestCardControllerProvider('b-1').notifier).accept();
      expect(current(c).data.needsAction, isEmpty);
      expect(current(c).isStale, isTrue);
    });

    test('the new status is kept too', () async {
      final (c, _) = await setup([withCard(), offline]);
      await c.read(requestCardControllerProvider('c-1').notifier).advance(BookingAction.start);
      expect(current(c).data.inChair.single.status, 'in_service');
      expect(current(c).isStale, isTrue);
    });

    test('a later rebuild from the cache does not restore the card or the old status', () async {
      final (c, _) = await setup([withCard(), offline]);
      await c.read(requestCardControllerProvider('b-1').notifier).accept();
      await c.read(requestCardControllerProvider('c-1').notifier).advance(BookingAction.start);
      await switchTo(c, TodayScope.me);
      await switchTo(c, TodayScope.allStaff);
      expect(current(c).isStale, isTrue);
      expect(current(c).data.needsAction, isEmpty);
      expect(current(c).data.inChair.single.status, 'in_service');
    });

    test('accepting in one scope also drops the card from the other scope cache', () async {
      final (c, _) = await setup([withCard(), withCard(), PartnerToday.fromJson(todayJson(needs: [])), offline]);
      await switchTo(c, TodayScope.me);
      await c.read(requestCardControllerProvider('b-1').notifier).accept(); // refetch is call 3
      await switchTo(c, TodayScope.allStaff);
      expect(current(c).isStale, isTrue);
      expect(current(c).data.needsAction, isEmpty);
    });

    // Behaviour check only: the rebuild also drops this refresh, so it passes without the
    // `scopeKey` comparison in `refresh()`, which stays as a second line of defence.
    test('a refresh right after a scope switch never keeps the other scope data', () async {
      PartnerToday named(String client) => PartnerToday.fromJson(todayJson(needs: [needsJson(client: client)]));
      final (c, _) = await setup([named('Mine'), named('Everyone'), offline]);
      // All staff first returns "Mine"; the scope on screen (Me) holds "Everyone".
      await switchTo(c, TodayScope.me);
      final seenUnderAll = <String>[];
      c.listen(todayControllerProvider, (_, next) {
        if (next case AsyncData(:final value) when c.read(todayScopeProvider) == TodayScope.allStaff) {
          seenUnderAll.add(value.data.needsAction.single.clientName);
        }
      });
      c.read(todayScopeProvider.notifier).select(TodayScope.allStaff);
      await c.read(todayControllerProvider.notifier).refresh();
      await pumpEventQueue();
      expect(seenUnderAll, isNot(contains('Everyone')));
    });

    test('an older fetch that finishes last does not end up in the cache', () async {
      final repo = _ManualTodayRepository();
      final d = ProviderContainer(
        overrides: [
          currentUserProvider.overrideWithValue(user(Role.owner)),
          ...todayTestOverrides(today: repo),
        ],
      );
      addTearDown(d.dispose);
      d.listen(todayControllerProvider, (_, _) {});
      PartnerToday named(String client) => PartnerToday.fromJson(todayJson(needs: [needsJson(client: client)]));
      repo.pending[0].complete(named('First'));
      await load(d);
      final older = d.read(todayControllerProvider.notifier).refresh();
      final newer = d.read(todayControllerProvider.notifier).refresh();
      repo.pending[2].complete(named('Newer'));
      await newer;
      repo.pending[1].complete(named('Older'));
      await older;
      d.read(sessionEpochProvider.notifier).increment(); // rebuild, now offline
      final rebuilt = load(d);
      repo.pending[3].completeError(offline);
      expect((await rebuilt).data.needsAction.single.clientName, 'Newer');
    });
  });
}

class _ManualTodayRepository implements TodayRepository {
  final pending = <Completer<PartnerToday>>[];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<PartnerToday> fetch({DateTime? date, String? staffId}) {
    pending.add(Completer<PartnerToday>());
    return pending.last.future;
  }
}
