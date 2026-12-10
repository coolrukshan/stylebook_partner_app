import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sb_ui/sb_ui.dart';

Future<void> pump(WidgetTester t, Widget w, {double width = 390}) async {
  GoogleFonts.config.allowRuntimeFetching = false;
  t.view.physicalSize = Size(width, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      theme: SbTheme.light(),
      home: Scaffold(body: Center(child: w)),
    ),
  );
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('SbStatCard shows value and label, exposes one semantics label', (t) async {
    await pump(t, const SbStatCard(label: 'Bookings', value: '12'));
    expect(find.text('12'), findsOneWidget);
    expect(find.bySemanticsLabel('Bookings: 12'), findsOneWidget);
  });

  testWidgets('SbSecondaryButton taps and disables', (t) async {
    var n = 0;
    await pump(t, SbSecondaryButton(label: 'Decline', onPressed: () => n++));
    await t.tap(find.text('Decline'));
    expect(n, 1);
    await pump(t, const SbSecondaryButton(label: 'Decline', onPressed: null));
    await t.tap(find.text('Decline'), warnIfMissed: false);
    expect(n, 1);
    expect(t.getSize(find.byType(SbSecondaryButton)).height, greaterThanOrEqualTo(44));
  });

  testWidgets('SbDangerButton: disabled when null, loading blocks taps', (t) async {
    var n = 0;
    await pump(t, SbDangerButton(label: 'Confirm decline', onPressed: () => n++));
    await t.tap(find.text('Confirm decline'));
    expect(n, 1);
    await pump(t, SbDangerButton(label: 'Confirm decline', onPressed: () => n++, loading: true));
    expect(find.text('Confirm decline'), findsNothing);
    await t.tap(find.byType(SbDangerButton));
    expect(n, 1);
    await pump(t, const SbDangerButton(label: 'Confirm decline', onPressed: null));
    await t.tap(find.text('Confirm decline'), warnIfMissed: false);
    expect(n, 1);
  });

  testWidgets('SbPrimaryButton compact keeps a 44 px target', (t) async {
    await pump(t, SbPrimaryButton(label: 'Start', onPressed: () {}, compact: true, expand: false));
    final h = t.getSize(find.byType(SbPrimaryButton)).height;
    expect(h, greaterThanOrEqualTo(44));
    expect(h, lessThan(52));
  });

  testWidgets('SbCountPill, SbSectionHeader', (t) async {
    await pump(t, const SbSectionHeader(title: 'Needs your OK', count: 2, caption: 'Tap to respond'));
    expect(find.text('Needs your OK'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('Tap to respond'), findsOneWidget);
  });

  testWidgets('SbSectionHeader pushes the trailing widget to the right edge', (t) async {
    await pump(t, const SbSectionHeader(title: 'Up next', trailing: Text('Calendar')));
    expect(t.getTopRight(find.text('Calendar')).dx, closeTo(390 / 1, 1));
    expect(t.getTopLeft(find.text('Up next')).dx, 0);
  });

  testWidgets('SbEmptyState shows title, message, action', (t) async {
    await pump(
      t,
      SbEmptyState(
        title: 'No bookings today',
        message: 'Quiet',
        action: SbPrimaryButton(label: 'New booking', onPressed: () {}),
      ),
    );
    expect(find.text('No bookings today'), findsOneWidget);
    expect(find.text('Quiet'), findsOneWidget);
    expect(find.text('New booking'), findsOneWidget);
  });

  testWidgets('SbSkeleton renders with size', (t) async {
    await pump(t, const SbSkeleton(width: 100, height: 20));
    expect(t.getSize(find.byType(SbSkeleton)), const Size(100, 20));
  });

  test('SbAvatar.initialsOf', () {
    expect(SbAvatar.initialsOf('Nimal Perera'), 'NP');
    expect(SbAvatar.initialsOf('nimal'), 'N');
    expect(SbAvatar.initialsOf('  '), '?');
    expect(SbAvatar.initialsOf('A B C'), 'AC');
  });

  testWidgets('SbAvatar semantics label', (t) async {
    await pump(t, const SbAvatar(name: 'Nimal Perera', semanticLabel: 'Account, Nimal Perera'));
    expect(find.text('NP'), findsOneWidget);
    expect(find.bySemanticsLabel('Account, Nimal Perera'), findsOneWidget);
  });

  testWidgets('SbReasonChips selects by index', (t) async {
    int? picked;
    await pump(
      t,
      SbReasonChips(reasons: const ['Fully booked', 'Other'], selected: null, onSelected: (i) => picked = i),
    );
    await t.tap(find.text('Other'));
    expect(picked, 1);
  });

  testWidgets('SbTabs and SbSegmentedControl report taps', (t) async {
    int? tab;
    int? seg;
    await pump(
      t,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SbTabs(labels: const ['Booking requests', 'Reschedule'], index: 0, onChanged: (i) => tab = i),
          SbSegmentedControl(
            labels: const ['All staff', 'Me'],
            index: 0,
            onChanged: (i) => seg = i,
            semanticLabel: 'Scope',
          ),
        ],
      ),
    );
    await t.tap(find.text('Reschedule'));
    await t.tap(find.text('Me'));
    expect(tab, 1);
    expect(seg, 1);
    expect(t.getSize(find.text('Me').first).height, greaterThan(0));
  });

  testWidgets('SbSidebar lists items and reports taps', (t) async {
    int? tapped;
    await pump(
      t,
      SizedBox(
        height: 600,
        child: SbSidebar(
          items: const [
            SbNavItem(icon: Icons.today, label: 'Today'),
            SbNavItem(icon: Icons.people, label: 'Staff'),
          ],
          index: 0,
          onTap: (i) => tapped = i,
        ),
      ),
      width: 1280,
    );
    await t.tap(find.text('Staff'));
    expect(tapped, 1);
  });

  testWidgets('showSbSheet opens content', (t) async {
    await pump(
      t,
      Builder(
        builder: (c) => TextButton(
          onPressed: () => showSbSheet<void>(c, builder: (_) => const Text('Sheet body')),
          child: const Text('open'),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.text('Sheet body'), findsOneWidget);
  });

  testWidgets('SbStatusPill label override', (t) async {
    await pump(t, const SbStatusPill(SbStatus.requested, label: 'Pending'));
    expect(find.text('Pending'), findsOneWidget);
  });
}
