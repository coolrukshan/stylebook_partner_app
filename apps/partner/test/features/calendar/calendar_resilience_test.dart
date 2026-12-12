import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sb_core/sb_core.dart';
import 'package:sb_ui/sb_ui.dart';
import 'package:stylebook_partner/features/auth/application/providers.dart';
import 'package:stylebook_partner/features/calendar/application/calendar_providers.dart';
import 'package:stylebook_partner/features/calendar/data/models/calendar_models.dart';

import '../../support/calendar_fakes.dart';
import '../../support/today_fakes.dart';
import 'calendar_screen_test.dart';

const _offline = ApiError(message: 'offline', isOffline: true);
const _boom = ApiError(message: 'boom', code: 'INTERNAL_ERROR', status: 500);

/// Leaves the Calendar tab, runs [meanwhile], and comes back.
Future<void> leaveAndReturn(WidgetTester tester, [FutureOr<void> Function()? meanwhile]) async {
  await tester.tap(find.text('Today').last);
  await tester.pumpAndSettle();
  await meanwhile?.call();
  await tester.tap(find.text('Calendar').last);
  await tester.pumpAndSettle();
}

Future<void> lifecycle(WidgetTester tester, List<AppLifecycleState> states) async {
  for (final s in states) {
    tester.binding.handleAppLifecycleStateChanged(s);
  }
  await tester.pump();
}

const _toBackground = [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused];
const _toForeground = [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed];

void main() {
  final thu = DateTime(2026, 10, 29);
  final fri = DateTime(2026, 10, 30);
  final nextDay = kNow.add(const Duration(days: 1));

  group('following today', () {
    testWidgets('returning to the Calendar tab reloads', (tester) async {
      final repo = await pumpCalendar(tester, shell: true);
      expect(repo.calls, hasLength(1));
      await leaveAndReturn(tester);
      expect(repo.calls, hasLength(2));
    });

    testWidgets('returning on a new day moves to the new today', (tester) async {
      var now = kNow;
      final repo = await pumpCalendar(tester, shell: true, clock: () => now);
      await leaveAndReturn(tester, () => now = nextDay);
      expect(repo.calls.last.from, fri);
      expect(find.text('Fri 30 Oct'), findsOneWidget);
    });

    testWidgets('a date the user picked stays put', (tester) async {
      var now = kNow;
      final repo = await pumpCalendar(tester, shell: true, clock: () => now);
      await tester.tap(stripDay('31'));
      await tester.pumpAndSettle();
      await leaveAndReturn(tester, () => now = nextDay);
      expect(repo.calls.last.from, DateTime(2026, 10, 31));
      expect(find.text('Sat 31 Oct'), findsOneWidget);
    });

    testWidgets('picking today again follows today again', (tester) async {
      var now = kNow;
      final repo = await pumpCalendar(tester, shell: true, clock: () => now);
      await tester.tap(stripDay('31'));
      await tester.pumpAndSettle();
      await tester.tap(stripDay('29'));
      await tester.pumpAndSettle();
      await leaveAndReturn(tester, () => now = nextDay);
      expect(repo.calls.last.from, fri);
    });

    testWidgets('app resume moves to the new today', (tester) async {
      var now = kNow;
      final repo = await pumpCalendar(tester, clock: () => now);
      await lifecycle(tester, _toBackground);
      now = nextDay;
      await lifecycle(tester, _toForeground);
      await tester.pumpAndSettle();
      expect(repo.calls.last.from, fri);
      expect(find.text('Fri 30 Oct'), findsOneWidget);
    });
  });

  testWidgets('no polling while the app is paused; it starts again on resume', (tester) async {
    final repo = await pumpCalendar(tester);
    await lifecycle(tester, _toBackground);
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 61));
      await tester.pump();
    }
    expect(repo.calls, hasLength(1));
    await lifecycle(tester, _toForeground);
    await tester.pumpAndSettle();
    expect(repo.calls, hasLength(2), reason: 'one reload on resume');
    await tester.pump(const Duration(seconds: 61));
    await tester.pumpAndSettle();
    expect(repo.calls, hasLength(3), reason: 'polling again');
  });

  testWidgets('a restored window without focus polls again', (tester) async {
    final repo = await pumpCalendar(tester);
    await lifecycle(tester, [AppLifecycleState.inactive, AppLifecycleState.hidden]);
    await lifecycle(tester, [AppLifecycleState.inactive]);
    await tester.pump(const Duration(seconds: 61));
    await tester.pumpAndSettle();
    expect(repo.calls, hasLength(2));
    await lifecycle(tester, [AppLifecycleState.resumed]);
    await tester.pumpAndSettle();
  });

  testWidgets('pull to refresh keeps spinning until the reload finishes', (tester) async {
    final repo = await pumpCalendar(tester);
    final gate = Completer<void>();
    repo.gate = gate.future;
    await tester.fling(tileOf('Shehan R.'), const Offset(0, 400), 1000);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(repo.calls, hasLength(2));
    expect(find.byType(RefreshProgressIndicator), findsOneWidget);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.byType(RefreshProgressIndicator), findsNothing);
  });

  testWidgets('a failed pull to refresh ends the spinner and shows the error', (tester) async {
    var fail = false;
    await pumpCalendar(tester, repo: FakeCalendarRepository((c) => fail ? throw _boom : calendarOf(defaultStaff())));
    fail = true;
    await tester.fling(tileOf('Shehan R.'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(RefreshProgressIndicator), findsNothing);
    expect(find.byType(SbErrorBanner), findsOneWidget);
  });

  group('offline', () {
    testWidgets('New booking is disabled with nothing cached', (tester) async {
      await pumpCalendar(tester, repo: FakeCalendarRepository((c) => throw _offline));
      expect(tester.widget<SbFab>(find.byType(SbFab)).onPressed, isNull);
    });

    testWidgets('New booking is disabled on web with nothing cached', (tester) async {
      await pumpCalendar(tester, size: const Size(1280, 900), repo: FakeCalendarRepository((c) => throw _offline));
      for (final b in tester.widgetList<SbPrimaryButton>(find.byType(SbPrimaryButton))) {
        expect(b.onPressed, isNull);
      }
      expect(find.byType(SbPrimaryButton), findsWidgets);
    });

    testWidgets('a day with no answer of its own comes from the cached week', (tester) async {
      var offline = false;
      final repo = FakeCalendarRepository((c) {
        if (offline) throw _offline;
        return calendarOf([
          calStaff('st-1', 'Kasun', [
            calDay(bookings: [calBooking()]),
            if (c.view == CalendarView.week)
              calDay(
                date: '2026-10-30',
                bookings: [calBooking(id: 'k-9', client: 'Friday Client')],
              ),
          ]),
        ]);
      });
      await pumpCalendar(tester, repo: repo);
      await tester.tap(viewOf('Week'));
      await tester.pumpAndSettle();
      offline = true;
      await tester.tap(viewOf('Day'));
      await tester.pumpAndSettle();
      await tester.tap(stripDay('30'));
      await tester.pumpAndSettle();
      expect(tileOf('Friday Client'), findsOneWidget);
      expect(tileOf('Shehan R.'), findsNothing);
      expect(find.textContaining('Offline'), findsOneWidget);
      expect(tester.widget<SbFab>(find.byType(SbFab)).onPressed, isNull);
    });

    test('the cached week is never shared across accounts, salons or staff filters', () async {
      var offline = false;
      final repo = FakeCalendarRepository((c) => offline ? throw _offline : calendarOf(defaultStaff()));
      final container = ProviderContainer(
        overrides: [
          currentUserProvider.overrideWithValue(user0(Role.owner)),
          ...todayTestOverrides(),
          ...calendarTestOverrides(repo),
        ],
      );
      addTearDown(container.dispose);
      Future<CalendarResult> load(String owner, CalendarView view, DateTime from, DateTime to, String? staffId) {
        final p = calendarProvider((owner: owner, from: from, to: to, view: view, staffId: staffId));
        container.listen(p, (_, _) {}, onError: (_, _) {});
        return container.read(p.future);
      }

      await load('s-1:u-1', CalendarView.week, DateTime(2026, 10, 26), DateTime(2026, 11, 1), null);
      offline = true;
      final hit = await load('s-1:u-1', CalendarView.day, fri, fri, null);
      expect(hit.isStale, isTrue);
      for (final (owner, staffId, day) in [
        ('s-1:u-2', null, thu),
        ('s-2:u-1', null, thu),
        ('s-1:u-1', 'st-1', thu),
        ('s-1:u-1', null, DateTime(2026, 11, 2)),
      ]) {
        await expectLater(
          load(owner, CalendarView.day, day, day, staffId),
          throwsA(anything),
          reason: '$owner $staffId $day',
        );
      }
    });
  });

  group('staff roster', () {
    FakeCalendarRepository failingRoster(bool Function() fail, {bool everything = false}) =>
        FakeCalendarRepository((c) {
          if (fail() && (everything || c.staffId == null)) throw _boom;
          return calendarOf([
            for (final s in defaultStaff())
              if (c.staffId == null || s['staff_id'] == c.staffId) s,
          ]);
        });

    testWidgets('a failed roster call is tried again by the poll', (tester) async {
      var fail = true;
      await pumpCalendar(
        tester,
        who: user0(Role.owner, staffId: 'st-2'),
        repo: failingRoster(() => fail),
      );
      expect(chipOf('Kasun'), findsNothing);
      fail = false;
      await tester.pump(const Duration(seconds: 61));
      await tester.pumpAndSettle();
      expect(chipOf('Kasun'), findsOneWidget);
    });

    testWidgets('Retry reloads the roster too', (tester) async {
      var fail = true;
      await pumpCalendar(
        tester,
        who: user0(Role.owner, staffId: 'st-2'),
        repo: failingRoster(() => fail, everything: true),
      );
      fail = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(chipOf('Kasun'), findsOneWidget);
    });
  });

  group('403', () {
    const forbidden = ApiError(message: 'Forbidden', code: 'FORBIDDEN', status: 403);

    testWidgets('resets the staff filter and says why', (tester) async {
      final repo = FakeCalendarRepository((c) {
        if (c.staffId == 'st-1') throw forbidden;
        return calendarOf(defaultStaff());
      });
      await pumpCalendar(tester, repo: repo);
      await tester.tap(chipOf('Kasun'));
      await tester.pumpAndSettle();
      expect(tester.widget<SbChoiceChip>(chipOf('Everyone')).selected, isTrue);
      expect(tileOf('Shehan R.'), findsOneWidget);
      expect(find.text('You cannot view that calendar, so the filter was reset.'), findsOneWidget);
      await tester.tap(chipOf('Dilan'));
      await tester.pumpAndSettle();
      expect(find.text('You cannot view that calendar, so the filter was reset.'), findsNothing);
    });

    for (final (what, next) in [('date', stripDay('30')), ('view', viewOf('Week'))]) {
      testWidgets('the reset banner goes away with the next $what change', (tester) async {
        final repo = FakeCalendarRepository((c) {
          if (c.staffId == 'st-1') throw forbidden;
          return calendarOf(defaultStaff());
        });
        await pumpCalendar(tester, repo: repo);
        await tester.tap(chipOf('Kasun'));
        await tester.pumpAndSettle();
        await tester.tap(next);
        await tester.pumpAndSettle();
        expect(find.text('You cannot view that calendar, so the filter was reset.'), findsNothing);
      });
    }

    testWidgets('does not loop when every filter is refused', (tester) async {
      final repo = FakeCalendarRepository((c) => throw forbidden);
      await pumpCalendar(
        tester,
        who: user0(Role.owner, staffId: 'st-2'),
        repo: repo,
      );
      final asked = repo.calls.length;
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(repo.calls, hasLength(asked));
      expect(find.byType(SbErrorBanner), findsOneWidget);
    });

    testWidgets('a refused Everyone goes back to the own column once', (tester) async {
      final repo = FakeCalendarRepository((c) {
        if (c.staffId == null) throw forbidden;
        return calendarOf(defaultStaff());
      });
      await pumpCalendar(
        tester,
        who: user0(Role.owner, staffId: 'st-2'),
        repo: repo,
      );
      await tester.tap(chipOf('Everyone'));
      await tester.pumpAndSettle();
      expect(repo.calls.last.staffId, 'st-2');
    });
  });

  testWidgets('429 holds the poll, push events and pull to refresh until retryAfter', (tester) async {
    var limited = true;
    final events = FakeEvents();
    final repo = FakeCalendarRepository((c) {
      if (limited) throw const ApiError(message: 'slow down', code: 'RATE_LIMITED', status: 429, retryAfter: 150);
      return calendarOf(defaultStaff());
    });
    await pumpCalendar(tester, repo: repo, events: events);
    expect(repo.calls, hasLength(1));
    await tester.pump(const Duration(seconds: 61));
    await tester.pumpAndSettle();
    events.controller.add(null);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 61));
    await tester.pumpAndSettle();
    expect(repo.calls, hasLength(1));
    expect(find.text('Retry'), findsNothing, reason: 'nothing to press while waiting');
    limited = false;
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    expect(repo.calls, hasLength(2), reason: 'one call when the wait is over');
    expect(tileOf('Shehan R.'), findsOneWidget);
  });

  for (final wait in [0, 1]) {
    testWidgets('429 with retryAfter $wait retries once, after a pause, then waits for the poll', (tester) async {
      var limited = true;
      final repo = FakeCalendarRepository((c) {
        if (limited) throw ApiError(message: 'slow down', code: 'RATE_LIMITED', status: 429, retryAfter: wait);
        return calendarOf(defaultStaff());
      });
      Future<void> run(int seconds) async {
        for (var i = 0; i < seconds; i++) {
          await tester.pump(const Duration(seconds: 1));
        }
      }

      await pumpCalendar(tester, repo: repo);
      await run(3);
      expect(repo.calls, hasLength(1), reason: 'not straight away');
      await run(30);
      expect(repo.calls, hasLength(2), reason: 'one automatic retry');
      await run(30);
      expect(repo.calls, hasLength(3), reason: 'then the 60 s poll');
      await run(20);
      expect(repo.calls, hasLength(3));

      // A good answer allows one automatic retry again.
      limited = false;
      await run(45);
      expect(tileOf('Shehan R.'), findsOneWidget);
      limited = true;
      await run(60);
      final refused = repo.calls.length;
      await run(10);
      expect(repo.calls.length, refused);
    });
  }
}
