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

  testWidgets('SbStatCard highlight is an amber outline with a dark number, as designed', (t) async {
    await pump(t, const SbStatCard(label: 'Needs your OK', value: '5', highlight: true));
    final box = t.widget<Container>(find.descendant(of: find.byType(SbStatCard), matching: find.byType(Container)));
    final decoration = box.decoration! as BoxDecoration;
    expect((decoration.border! as Border).top.color, SbColors.amber);
    expect(decoration.color, SbColors.amberSurface);
    expect(t.widget<Text>(find.text('5')).style!.color, SbColors.text);
  });

  testWidgets('SbPageBackground paints the partner glow behind transparent scaffolds', (t) async {
    await pump(t, const SbPageBackground(child: Scaffold(body: Text('x'))));
    final paint = t.widget<DecoratedBox>(
      find.descendant(of: find.byType(SbPageBackground), matching: find.byType(DecoratedBox)).first,
    );
    expect((paint.decoration as BoxDecoration).gradient, SbTokens.partnerGlow);
    expect(Theme.of(t.element(find.text('x'))).scaffoldBackgroundColor, Colors.transparent);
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

  group('SbSidebar follows style guide 2.3 on the light gradient', () {
    const items = [SbNavItem(icon: Icons.today, label: 'Today'), SbNavItem(icon: Icons.people, label: 'Staff')];

    Future<void> pumpSidebar(WidgetTester t) => pump(
      t,
      SizedBox(
        height: 600,
        child: SbSidebar(items: items, index: 0, onTap: (_) {}, title: 'Partner'),
      ),
      width: 1280,
    );

    Color textColor(WidgetTester t, String s) => t.widget<Text>(find.text(s)).style!.color!;
    Color iconColor(WidgetTester t, IconData i) => t.widget<Icon>(find.byIcon(i)).color!;
    BoxDecoration itemBox(WidgetTester t, String label) =>
        t.widget<Container>(find.ancestor(of: find.text(label), matching: find.byType(Container)).first).decoration!
            as BoxDecoration;

    testWidgets('title and inactive items are dark on the cream', (t) async {
      await pumpSidebar(t);
      expect(textColor(t, 'Partner'), SbColors.text);
      expect(textColor(t, 'Staff'), SbColors.text);
      expect(iconColor(t, Icons.people), SbColors.muted);
      expect(itemBox(t, 'Staff').color, Colors.transparent);
    });

    testWidgets('active item is a white card with amberDark 700 text and a shadow', (t) async {
      await pumpSidebar(t);
      final style = t.widget<Text>(find.text('Today')).style!;
      expect(style.color, SbColors.amberDark);
      expect(style.fontWeight, FontWeight.w700);
      expect(iconColor(t, Icons.today), SbColors.amberDark);
      final box = itemBox(t, 'Today');
      expect(box.color, SbColors.surface);
      expect(box.boxShadow!.single.offset, const Offset(0, 4));
      expect(box.boxShadow!.single.blurRadius, 14);
      expect(box.boxShadow!.single.color, const Color(0x2614100C));
    });

    testWidgets('has a right border', (t) async {
      await pumpSidebar(t);
      final outer = t.widget<Container>(
        find.descendant(of: find.byType(SbSidebar), matching: find.byType(Container)).first,
      );
      final border = (outer.decoration! as BoxDecoration).border! as Border;
      expect(border.right.color, SbColors.border);
    });
  });

  testWidgets('SbCountPill is black', (t) async {
    await pump(t, const SbCountPill(6));
    final box = t.widget<Container>(find.descendant(of: find.byType(SbCountPill), matching: find.byType(Container)));
    expect((box.decoration! as BoxDecoration).color, SbColors.ink);
  });

  testWidgets('SbSectionHeader puts the caption beside the title, at the right edge', (t) async {
    await pump(t, const SbSectionHeader(title: 'Needs', count: 2, caption: 'Changes'));
    expect(t.getTopLeft(find.text('Changes')).dy, lessThan(t.getBottomLeft(find.text('Needs')).dy));
    expect(t.getTopRight(find.text('Changes')).dx, closeTo(390, 1));
    expect(t.getTopLeft(find.text('Needs')).dx, 0);
  });

  testWidgets('SbStatCard puts the label above the value', (t) async {
    await pump(t, const SbStatCard(label: 'Bookings', value: '17'));
    expect(t.getTopLeft(find.text('Bookings')).dy, lessThan(t.getTopLeft(find.text('17')).dy));
  });

  group('SbReasonChips', () {
    Future<void> pumpChips(WidgetTester t, {ValueChanged<int>? onSelected}) => pump(
      t,
      SbReasonChips(reasons: const ['Fully booked', 'Other'], selected: 0, onSelected: onSelected ?? (_) {}),
    );

    BoxDecoration chip(WidgetTester t, String label) =>
        t
                .widget<AnimatedContainer>(
                  find.ancestor(of: find.text(label), matching: find.byType(AnimatedContainer)).first,
                )
                .decoration!
            as BoxDecoration;

    testWidgets('selected uses the amber tint, unselected does not', (t) async {
      await pumpChips(t);
      expect(chip(t, 'Fully booked').color, SbColors.amberTint);
      expect((chip(t, 'Fully booked').border! as Border).top.color, SbColors.amber);
      expect(t.widget<Text>(find.text('Fully booked')).style!.color, SbColors.amberDark);
      expect(chip(t, 'Other').color, SbColors.surface);
      expect((chip(t, 'Other').border! as Border).top.color, SbColors.borderStrong);
      expect(t.widget<Text>(find.text('Other')).style!.color, SbColors.text);
    });

    testWidgets('the tap area is at least 44 px, also at its edge', (t) async {
      final picked = <int>[];
      await pumpChips(t, onSelected: picked.add);
      final tap = find.ancestor(of: find.text('Other'), matching: find.byType(InkWell)).first;
      expect(t.getSize(tap).height, greaterThanOrEqualTo(44));
      await t.tapAt(t.getRect(tap).topCenter + const Offset(0, 1));
      expect(picked, [1]);
    });
  });

  testWidgets('SbCard highlight uses the amber surface and border', (t) async {
    await pump(t, const SbCard(highlight: true, child: Text('x')));
    final box = t.widget<DecoratedBox>(find.descendant(of: find.byType(SbCard), matching: find.byType(DecoratedBox)).first);
    final d = box.decoration as BoxDecoration;
    expect(d.color, SbColors.amberSurface);
    expect((d.border! as Border).top.color, SbColors.amberBorder);
  });

  testWidgets('SbDividedCard is one card with dividers and an optional highlighted row', (t) async {
    await pump(t, const SbDividedCard(highlightIndex: 1, children: [Text('a'), Text('b'), Text('c')]));
    expect(find.byType(SbCard), findsOneWidget);
    expect(find.byType(Divider), findsNWidgets(2));
    Color? rowColor(String s) => t
        .widget<ColoredBox>(find.ancestor(of: find.text(s), matching: find.byType(ColoredBox)).first)
        .color;
    expect(rowColor('b'), SbColors.amberSurface);
    expect(rowColor('a'), Colors.transparent);
  });
}
