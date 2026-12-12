import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sb_ui/sb_ui.dart';

Widget _host(Widget child) => MaterialApp(
  theme: SbTheme.light(),
  home: Scaffold(
    body: Center(child: SizedBox(width: 350, child: child)),
  ),
);

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('week strip shows seven days, reports taps and marks the selected one', (tester) async {
    int? tapped;
    await tester.pumpWidget(
      _host(
        SbWeekStrip(
          days: [for (var i = 0; i < 7; i++) (weekday: 'D$i', day: '$i', semanticLabel: 'day $i')],
          selected: 2,
          onSelected: (i) => tapped = i,
        ),
      ),
    );
    await tester.tap(find.text('D4'));
    expect(tapped, 4);
    expect(
      tester.getSemantics(find.text('D2')),
      isSemantics(label: 'day 2', isButton: true, isSelected: true, hasTapAction: true),
    );
    expect(tester.getSize(find.byType(InkWell).first).height, greaterThanOrEqualTo(SbTokens.minTouch));
  });

  testWidgets('booking tile tints by status, checked in like in service', (tester) async {
    Color tint(SbStatus s) => SbBookingTile.colors(SbTokens.light(), s).$2;
    expect(tint(SbStatus.confirmed), SbColors.infoBg);
    expect(tint(SbStatus.requested), SbColors.warningBg);
    expect(tint(SbStatus.completed), SbColors.successBg);
    expect(tint(SbStatus.checkedIn), tint(SbStatus.inService));
  });

  testWidgets('a short grid card shows whole lines only, keeping the status word', (tester) async {
    Widget tile(double height) => _host(
      SizedBox(
        height: height,
        child: const SbBookingTile(
          title: 'Isuru T.',
          subtitle: 'Beard trim',
          statusLabel: 'Requested',
          status: SbStatus.requested,
          semanticLabel: 'Isuru T., Beard trim, Requested',
          compact: true,
        ),
      ),
    );
    await tester.pumpWidget(tile(46));
    expect(find.text('Isuru T.'), findsOneWidget);
    expect(find.text('Requested'), findsOneWidget);
    expect(find.text('Beard trim'), findsNothing);

    await tester.pumpWidget(tile(96));
    expect(find.text('Beard trim'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a shrink-wrapped segmented control is only as wide as its labels', (tester) async {
    await tester.pumpWidget(
      _host(
        Align(
          alignment: Alignment.centerLeft,
          child: SbSegmentedControl(
            labels: const ['Day', 'Week', 'List'],
            index: 0,
            onChanged: (_) {},
            shrinkWrap: true,
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(SbSegmentedControl)).width, lessThan(350));
    for (final label in ['Day', 'Week', 'List']) {
      expect(tester.renderObject<RenderParagraph>(find.text(label)).didExceedMaxLines, isFalse, reason: label);
    }
  });
}
