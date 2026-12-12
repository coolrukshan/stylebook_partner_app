import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sb_ui/sb_ui.dart';
import 'package:stylebook_partner/features/calendar/presentation/calendar_screen.dart';

import 'calendar_screen_test.dart' show pumpCalendar;

/// Golden files are rendered with the test font; regenerate with `flutter test --update-goldens`.
void main() {
  Future<void> golden(WidgetTester tester, String name) =>
      expectLater(find.byType(CalendarScreen), matchesGoldenFile('goldens/$name.png'));

  testWidgets('calendar_390', (tester) async {
    await pumpCalendar(tester);
    await golden(tester, 'calendar_390');
  });

  testWidgets('calendar_day_1280', (tester) async {
    await pumpCalendar(tester, size: const Size(1280, 900));
    await golden(tester, 'calendar_day_1280');
  });

  testWidgets('calendar_week_1280', (tester) async {
    await pumpCalendar(tester, size: const Size(1280, 900));
    await tester.tap(find.descendant(of: find.byType(SbSegmentedControl), matching: find.text('Week')));
    await tester.pumpAndSettle();
    await golden(tester, 'calendar_week_1280');
  });
}
