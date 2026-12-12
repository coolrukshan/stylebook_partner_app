import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sb_core/sb_core.dart';
import 'package:sb_ui/sb_ui.dart';
import 'package:stylebook_partner/features/auth/application/providers.dart';
import 'package:stylebook_partner/features/calendar/data/models/calendar_models.dart';
import 'package:stylebook_partner/features/calendar/presentation/calendar_screen.dart';
import 'package:stylebook_partner/features/today/application/realtime_provider.dart';
import 'package:stylebook_partner/l10n/app_localizations.dart';

import '../../support/calendar_fakes.dart';
import '../../support/today_fakes.dart';

SessionUser _user(Role role, {String? staffId}) => SessionUser(
  id: 'u-1',
  fullName: 'Nimal Perera',
  role: role,
  salonId: 's-1',
  salonName: 'Elegance Salon',
  staffId: staffId,
);

class _Events implements TodayEventSource {
  final controller = StreamController<void>.broadcast();
  @override
  Stream<void> get events => controller.stream;
}

Future<FakeCalendarRepository> pumpCalendar(
  WidgetTester tester, {
  SessionUser? who,
  FakeCalendarRepository? repo,
  Size size = const Size(390, 844),
  double textScale = 1,
  TodayEventSource? events,
}) async {
  GoogleFonts.config.allowRuntimeFetching = false;
  final fake = repo ?? FakeCalendarRepository();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentUserProvider.overrideWithValue(who ?? _user(Role.owner)),
        ...todayTestOverrides(eventSource: events),
        ...calendarTestOverrides(fake),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: SbTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const CalendarScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return fake;
}

Finder _chip(String label) => find.widgetWithText(SbChoiceChip, label);
Finder _view(String label) => find.descendant(of: find.byType(SbSegmentedControl), matching: find.text(label));
Finder _stripDay(String day) => find.descendant(of: find.byType(SbWeekStrip), matching: find.text(day));
Finder _tile(String client) => find.widgetWithText(SbBookingTile, client);

void main() {
  final thu = DateTime(2026, 10, 29);

  group('phone', () {
    testWidgets('opens on today, Day view, Everyone, with one call', (tester) async {
      final repo = await pumpCalendar(tester);
      expect(find.text('Calendar'), findsOneWidget);
      expect(find.text('Thu 29 Oct'), findsOneWidget);
      expect(repo.calls, [(from: thu, to: thu, view: CalendarView.day, staffId: null)]);
      expect(tester.widget<SbChoiceChip>(_chip('Everyone')).selected, isTrue);
      expect(find.text('9:00 AM'), findsOneWidget);
      expect(find.text('Skin fade · Kasun · 45 min'), findsOneWidget);
      expect(find.text('Requested'), findsOneWidget);
    });

    testWidgets('another strip date updates the caption and keeps the old list until data arrives', (tester) async {
      final repo = await pumpCalendar(tester);
      final gate = Completer<void>();
      repo.gate = gate.future;
      await tester.tap(_stripDay('30'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Fri 30 Oct'), findsOneWidget);
      expect(_tile('Shehan R.'), findsOneWidget);
      expect(repo.calls.last.from, DateTime(2026, 10, 30));
      gate.complete();
      await tester.pumpAndSettle();
      expect(_tile('Shehan R.'), findsNothing);
      expect(find.text('No bookings on Fri 30 Oct'), findsOneWidget);
    });

    testWidgets('a staff chip filters and Everyone clears it', (tester) async {
      final repo = await pumpCalendar(tester);
      await tester.tap(_chip('Dilan'));
      await tester.pumpAndSettle();
      expect(repo.calls.last.staffId, 'st-2');
      expect(_tile('Shehan R.'), findsNothing);
      expect(_chip('Kasun'), findsOneWidget, reason: 'the other chips stay');
      await tester.tap(_chip('Everyone'));
      await tester.pumpAndSettle();
      expect(_tile('Shehan R.'), findsOneWidget);
    });

    testWidgets('Week asks for Monday to Sunday and groups by day', (tester) async {
      final repo = await pumpCalendar(tester);
      await tester.tap(_view('Week'));
      await tester.pumpAndSettle();
      expect(repo.calls.last, (
        from: DateTime(2026, 10, 26),
        to: DateTime(2026, 11, 1),
        view: CalendarView.week,
        staffId: null,
      ));
      expect(find.text('Thu 29 Oct'), findsNWidgets(2), reason: 'caption and day header');
    });

    testWidgets('a worker with a staff id opens on their own column', (tester) async {
      final repo = await pumpCalendar(tester, who: _user(Role.owner, staffId: 'st-2'));
      expect(repo.calls.first.staffId, 'st-2');
      expect(tester.widget<SbChoiceChip>(_chip('Dilan')).selected, isTrue);
      expect(_chip('Kasun'), findsOneWidget, reason: 'roster comes from an unfiltered call');
    });

    testWidgets('a specialist sees own bookings only, with no chips and no New booking', (tester) async {
      final repo = await pumpCalendar(tester, who: _user(Role.specialist, staffId: 'st-2'));
      await tester.tap(_view('Week'));
      await tester.pumpAndSettle();
      expect(repo.calls.map((c) => c.staffId).toSet(), {'st-2'});
      expect(find.byType(SbChoiceChip), findsNothing);
      expect(find.byType(SbFab), findsNothing);
    });

    testWidgets('a specialist without a staff id gets no salon-wide data', (tester) async {
      final repo = await pumpCalendar(tester, who: _user(Role.specialist));
      expect(repo.calls, isEmpty);
      expect(find.byType(SbEmptyState), findsOneWidget);
    });

    testWidgets('card and New booking say they are coming soon', (tester) async {
      await pumpCalendar(tester);
      await tester.tap(_tile('Shehan R.'));
      await tester.pump();
      expect(find.text('Coming soon'), findsOneWidget);
      expect(find.bySemanticsLabel('New booking'), findsOneWidget);
    });

    testWidgets('time off shows the reason', (tester) async {
      final repo = FakeCalendarRepository(
        (c) => calendarOf([
          calStaff('st-1', 'Kasun', [calDay(working: false, timeOff: 'Annual leave')]),
        ]),
      );
      await pumpCalendar(tester, repo: repo);
      expect(find.text('Kasun is off'), findsOneWidget);
      await tester.tap(_chip('Kasun'));
      await tester.pumpAndSettle();
      expect(find.text('Off · Annual leave'), findsOneWidget);
    });

    testWidgets('an error offers Retry', (tester) async {
      var fail = true;
      final repo = FakeCalendarRepository((c) {
        if (fail) throw const ApiError(message: 'boom', code: 'INTERNAL_ERROR', status: 500);
        return calendarOf(defaultStaff());
      });
      await pumpCalendar(tester, repo: repo);
      expect(find.byType(SbErrorBanner), findsOneWidget);
      fail = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(_tile('Shehan R.'), findsOneWidget);
    });

    testWidgets('a failed date change keeps the last good day and says which it is', (tester) async {
      final repo = FakeCalendarRepository((c) {
        if (c.from.day == 30) throw const ApiError(message: 'boom', code: 'INTERNAL_ERROR', status: 500);
        return calendarOf(defaultStaff());
      });
      await pumpCalendar(tester, repo: repo);
      await tester.tap(_stripDay('30'));
      await tester.pumpAndSettle();
      expect(find.byType(SbErrorBanner), findsOneWidget);
      expect(find.text('Showing Thu 29 Oct'), findsOneWidget);
      expect(_tile('Shehan R.'), findsOneWidget);
    });

    testWidgets('offline shows the cached day with a banner and disables New booking', (tester) async {
      var offline = false;
      final repo = FakeCalendarRepository((c) {
        if (offline) throw const ApiError(message: 'offline', isOffline: true);
        return calendarOf(defaultStaff());
      });
      await pumpCalendar(tester, repo: repo);
      offline = true;
      await tester.pump(const Duration(seconds: 61));
      await tester.pumpAndSettle();
      expect(_tile('Shehan R.'), findsOneWidget);
      expect(find.textContaining('Offline'), findsOneWidget);
      expect(tester.widget<SbFab>(find.byType(SbFab)).onPressed, isNull);
    });

    testWidgets('refetches every 60 s and on a push event', (tester) async {
      final events = _Events();
      final repo = await pumpCalendar(tester, events: events);
      await tester.pump(const Duration(seconds: 61));
      await tester.pumpAndSettle();
      expect(repo.calls, hasLength(2));
      events.controller.add(null);
      await tester.pumpAndSettle();
      expect(repo.calls, hasLength(3));
    });

    testWidgets('large text does not overflow and targets stay 44 px', (tester) async {
      await pumpCalendar(tester, textScale: 2);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(SbFab)).shortestSide, greaterThanOrEqualTo(44));
      expect(tester.getSize(_chip('Kasun')).height, greaterThanOrEqualTo(44));
    });
  });

  group('web', () {
    const size = Size(1280, 900);

    testWidgets('the toolbar is one row', (tester) async {
      await pumpCalendar(tester, size: size);
      expect(tester.getSize(find.byType(SbSegmentedControl)).width, lessThan(400));
      expect(
        tester.getCenter(find.byType(SbPrimaryButton)).dy,
        closeTo(tester.getCenter(find.byType(SbSegmentedControl)).dy, 1),
      );
    });

    testWidgets('offline keeps New booking visible but disabled', (tester) async {
      var offline = false;
      final repo = FakeCalendarRepository((c) {
        if (offline) throw const ApiError(message: 'offline', isOffline: true);
        return calendarOf(defaultStaff());
      });
      await pumpCalendar(tester, size: size, repo: repo);
      offline = true;
      await tester.pump(const Duration(seconds: 61));
      await tester.pumpAndSettle();
      expect(tester.widget<SbPrimaryButton>(find.byType(SbPrimaryButton)).onPressed, isNull);
    });

    testWidgets('Day view has a column per staff and places cards by start time', (tester) async {
      await pumpCalendar(tester, size: size);
      expect(find.byKey(const ValueKey('column-st-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('column-st-2')), findsOneWidget);
      final first = tester.getTopLeft(_tile('Shehan R.')).dy; // 9:00
      final second = tester.getTopLeft(_tile('Dulani P.')).dy; // 11:30
      expect(second - first, closeTo(2.5 * SbTokens.calendarHourHeight, 1));
      expect(find.byKey(const ValueKey('now-line')), findsOneWidget);
    });

    testWidgets('the now line is only drawn for today, and arrows move a day', (tester) async {
      final repo = await pumpCalendar(tester, size: size);
      await tester.tap(find.byTooltip('Next'));
      await tester.pumpAndSettle();
      expect(repo.calls.last.from, DateTime(2026, 10, 30));
      expect(find.byKey(const ValueKey('now-line')), findsNothing);
      await tester.tap(find.widgetWithText(SbSecondaryButton, 'Today'));
      await tester.pumpAndSettle();
      expect(find.text('Thu 29 Oct'), findsOneWidget);
    });

    testWidgets('Week shows seven days and arrows move a week', (tester) async {
      final repo = await pumpCalendar(tester, size: size);
      await tester.tap(_view('Week'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('week-day')), findsNWidgets(7));
      await tester.tap(find.byTooltip('Next'));
      await tester.pumpAndSettle();
      expect(repo.calls.last.from, DateTime(2026, 11, 2));
    });

    testWidgets('List is a table with time, client, service, staff and status', (tester) async {
      await pumpCalendar(tester, size: size);
      await tester.tap(_view('List'));
      await tester.pumpAndSettle();
      expect(find.byType(DataTable), findsOneWidget);
      expect(find.text('Dulani P.'), findsOneWidget);
      expect(find.text('Requested'), findsOneWidget);
    });
  });
}
