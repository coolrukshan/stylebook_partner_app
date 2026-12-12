import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sb_core/sb_core.dart';
import 'package:sb_ui/sb_ui.dart';

import '../../support/calendar_fakes.dart';
import 'calendar_screen_test.dart';

/// Eight bookings, so the day is longer than a short screen.
FakeCalendarRepository _busy() => FakeCalendarRepository(
  (c) => calendarOf([
    calStaff('st-1', 'Kasun', [
      calDay(
        bookings: [
          for (var i = 0; i < 8; i++)
            calBooking(id: 'k-$i', client: 'Client $i', start: '${9 + i}:00', end: '${9 + i}:45'),
        ],
      ),
    ]),
  ]),
);

/// Height of the scrolling area that holds [finder].
double _viewport(WidgetTester tester, Finder finder) => tester
    .getSize(
      find
          .ancestor(
            of: finder,
            matching: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down),
          )
          .last,
    )
    .height;

Finder get _page => find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first;

void main() {
  for (final (size, scale) in const [
    (Size(360, 640), 1.0),
    (Size(844, 390), 1.0),
    (Size(667, 375), 1.0),
    (Size(390, 844), 2.0),
    (Size(390, 844), 3.0),
    (Size(844, 390), 2.0),
  ]) {
    final name = '${size.width.toInt()}x${size.height.toInt()} at ${scale}x';

    testWidgets('inside the shell, $name: the header scrolls away with the list', (tester) async {
      await pumpCalendar(tester, shell: true, size: size, textScale: scale, repo: _busy());
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(tileOf('Client 7'), 100, scrollable: _page, maxScrolls: 200);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // The list gets the whole body, not what is left under a fixed header.
      expect(_viewport(tester, tileOf('Client 7')), greaterThan(size.height / 2));
      expect(find.byType(SbWeekStrip).hitTestable(), findsNothing, reason: 'the header scrolled away');
    });

    testWidgets('inside the shell, $name: the load error and Retry are reachable', (tester) async {
      await pumpCalendar(
        tester,
        shell: true,
        size: size,
        textScale: scale,
        repo: FakeCalendarRepository((c) => throw const ApiError(message: 'boom', code: 'INTERNAL_ERROR', status: 500)),
      );
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(find.text('Retry'), 100, scrollable: _page, maxScrolls: 200);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(_viewport(tester, find.text('Retry')), greaterThan(size.height / 2));
    });
  }

  for (final (size, scale) in const [(Size(932, 430), 1.0), (Size(1280, 800), 2.0)]) {
    final name = '${size.width.toInt()}x${size.height.toInt()} at ${scale}x';
    testWidgets('web layout, $name: no overflow and the grid keeps a usable height', (tester) async {
      await pumpCalendar(tester, shell: true, size: size, textScale: scale);
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byKey(const ValueKey('day-grid'))).height,
        greaterThanOrEqualTo(SbTokens.calendarMinBodyHeight),
      );
    });
  }

  testWidgets('web Day on a short screen: dragging the grid also scrolls the page', (tester) async {
    await pumpCalendar(tester, shell: true, size: const Size(932, 430), repo: _busy());
    final page = tester.state<ScrollableState>(_page).position;
    expect(page.maxScrollExtent, greaterThan(0));
    final grid = find.byKey(const ValueKey('day-grid'));
    Offset inGrid() => Offset(tester.getCenter(grid).dx, 380);

    for (var i = 0; i < 6; i++) {
      await tester.dragFrom(inGrid(), const Offset(0, -250));
      await tester.pumpAndSettle();
    }
    expect(page.pixels, page.maxScrollExtent);

    for (var i = 0; i < 6; i++) {
      await tester.dragFrom(inGrid(), const Offset(0, 250));
      await tester.pumpAndSettle();
    }
    expect(page.pixels, 0);
  });

  testWidgets('two bookings at 2:00 PM both show on a phone', (tester) async {
    await pumpCalendar(
      tester,
      shell: true,
      repo: FakeCalendarRepository(
        (c) => calendarOf([
          calStaff('st-1', 'Kasun', [
            calDay(
              bookings: [calBooking(id: 'a', client: 'First Client', start: '14:00', end: '14:45')],
            ),
          ]),
          calStaff('st-2', 'Dilan', [
            calDay(
              bookings: [calBooking(id: 'b', client: 'Second Client', start: '14:00', end: '14:30')],
            ),
          ]),
        ]),
      ),
    );
    expect(tileOf('First Client').hitTestable(), findsOneWidget);
    expect(tileOf('Second Client').hitTestable(), findsOneWidget);
    expect(find.text('2:00 PM'), findsNWidgets(2));
    // Same time: by staff name, Dilan first.
    expect(tester.getTopLeft(tileOf('Second Client')).dy, lessThan(tester.getTopLeft(tileOf('First Client')).dy));
  });

  group('web empty state', () {
    const web = Size(1280, 900);
    FakeCalendarRepository none(List<Map<String, dynamic>> staff) => FakeCalendarRepository((c) => calendarOf(staff));

    for (final (what, staff) in [
      ('no staff schedules', <Map<String, dynamic>>[]),
      (
        'no bookings',
        [
          calStaff('st-1', 'Kasun', [calDay()]),
        ],
      ),
    ]) {
      testWidgets('Day with $what says so and offers New booking', (tester) async {
        await pumpCalendar(tester, size: web, repo: none(staff));
        expect(find.text('No bookings on Thu 29 Oct'), findsOneWidget);
        expect(find.descendant(of: find.byType(SbEmptyState), matching: find.byType(SbPrimaryButton)), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('Week with $what says so', (tester) async {
        await pumpCalendar(tester, size: web, repo: none(staff));
        await tester.tap(viewOf('Week'));
        await tester.pumpAndSettle();
        expect(find.text('No bookings from Mon 26 Oct to Sun 1 Nov'), findsOneWidget);
      });
    }

    testWidgets('a specialist gets no New booking in it', (tester) async {
      await pumpCalendar(
        tester,
        size: web,
        who: user0(Role.specialist, staffId: 'st-1'),
        repo: none([]),
      );
      expect(find.byType(SbEmptyState), findsOneWidget);
      expect(find.byType(SbPrimaryButton), findsNothing);
    });

    testWidgets('a day with bookings has none', (tester) async {
      await pumpCalendar(tester, size: web);
      expect(find.byType(SbEmptyState), findsNothing);
    });
  });

  group('time off and days not worked', () {
    /// Dilan is on leave on Fri 30; nobody works on Sun 1 Nov.
    FakeCalendarRepository offRepo({bool bookings = true}) => FakeCalendarRepository((c) {
      final all = [
        calStaff('st-1', 'Kasun', [
          calDay(bookings: [if (bookings) calBooking()]),
          calDay(date: '2026-11-01', working: false),
        ]),
        calStaff('st-2', 'Dilan', [
          calDay(date: '2026-10-30', working: false, timeOff: 'Annual leave'),
          calDay(date: '2026-11-01', working: false),
        ]),
      ];
      return calendarOf([
        for (final s in all)
          if (c.staffId == null || s['staff_id'] == c.staffId) s,
      ]);
    });

    for (final (layout, size) in const [('phone', Size(390, 1600)), ('web', Size(1280, 900))]) {
      for (final view in const ['Week', 'List']) {
        testWidgets('$layout $view explains leave and a day nobody works', (tester) async {
          await pumpCalendar(tester, size: size, repo: offRepo());
          await tester.tap(viewOf(view));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          if (layout == 'web' && view == 'List') {
            expect(find.text('Off · Annual leave'), findsOneWidget);
            expect(find.descendant(of: find.byType(DataTable), matching: find.text('Dilan')), findsOneWidget);
          } else {
            expect(find.text('Dilan is off · Annual leave'), findsOneWidget);
          }
          if (view == 'Week') expect(find.text('No one is working'), findsOneWidget);
        });
      }
    }

    testWidgets('a filtered person shows Off and Not working without the name', (tester) async {
      await pumpCalendar(tester, size: const Size(390, 1600), repo: offRepo());
      await tester.tap(chipOf('Dilan'));
      await tester.pumpAndSettle();
      await tester.tap(viewOf('Week'));
      await tester.pumpAndSettle();
      expect(find.text('Off · Annual leave'), findsOneWidget);
      expect(find.text('Not working'), findsOneWidget);
    });

    testWidgets('a range with leave but no bookings shows both', (tester) async {
      await pumpCalendar(tester, size: const Size(390, 1600), repo: offRepo(bookings: false));
      await tester.tap(viewOf('Week'));
      await tester.pumpAndSettle();
      expect(find.text('No bookings from Mon 26 Oct to Sun 1 Nov'), findsOneWidget);
      expect(find.text('Dilan is off · Annual leave'), findsOneWidget);
    });
  });

  testWidgets('a short booking at closing time is wholly inside its column', (tester) async {
    await pumpCalendar(
      tester,
      size: const Size(1280, 1100),
      repo: FakeCalendarRepository(
        (c) => calendarOf([
          calStaff('st-1', 'Kasun', [
            calDay(
              bookings: [calBooking(client: 'Late Client', start: '17:50', end: '18:00')],
            ),
          ]),
        ]),
      ),
    );
    await tester.ensureVisible(tileOf('Late Client'));
    await tester.pumpAndSettle();
    final column = tester.getRect(find.byKey(const ValueKey('column-st-1')));
    final card = tester.getRect(tileOf('Late Client'));
    expect(card.height, greaterThanOrEqualTo(SbTokens.minTouch));
    expect(card.bottom, lessThanOrEqualTo(column.bottom));
  });

  testWidgets('gutter, day column and time column sizes come from tokens', (tester) async {
    await pumpCalendar(tester, size: const Size(1280, 900));
    final grid = tester.getRect(find.byKey(const ValueKey('day-grid')));
    expect(tester.getRect(find.byKey(const ValueKey('column-st-1'))).left - grid.left, SbTokens.calendarGutter);
    // Narrow enough that the seven days hit their minimum width.
    tester.view.physicalSize = const Size(900, 900);
    await tester.pumpAndSettle();
    await tester.tap(viewOf('Week'));
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byKey(const ValueKey('week-day')).first).width,
      greaterThanOrEqualTo(SbTokens.calendarDayMinWidth),
    );
    tester.view.physicalSize = const Size(390, 844);
    await tester.tap(viewOf('Day'));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(tileOf('Shehan R.')).dx - tester.getTopLeft(find.text('9:00 AM')).dx,
      SbTokens.calendarTimeColumn,
    );
  });

  testWidgets('table headings and cells use the app font', (tester) async {
    await pumpCalendar(tester, size: const Size(1280, 900));
    await tester.tap(viewOf('List'));
    await tester.pumpAndSettle();
    for (final label in ['Time', 'Client', 'Service', 'Staff', 'Status', 'Dulani P.']) {
      final text = tester.widget<RichText>(find.descendant(of: find.text(label), matching: find.byType(RichText)));
      expect(text.text.style!.fontFamily, startsWith('Manrope'), reason: label);
    }
  });
}
