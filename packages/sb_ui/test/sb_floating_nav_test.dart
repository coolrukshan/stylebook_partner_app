import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sb_ui/sb_ui.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  for (final scale in [1.0, 2.0, 3.0]) {
    testWidgets('labelled floating nav fits a narrow phone at ${scale}x text', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: SbTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            bottomNavigationBar: SbFloatingNav(
              items: [
                for (final label in ['Today', 'Calendar', 'Staff', 'Gallery', 'More'])
                  SbNavItem(icon: Icons.today_outlined, label: label),
              ],
              index: 1,
              onTap: (_) {},
              showLabels: true,
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Calendar'), findsOneWidget);
    });
  }
}
