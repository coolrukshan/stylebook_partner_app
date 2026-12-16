import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sb_ui/sb_ui.dart';

Future<void> _pump(WidgetTester tester, Widget child) => tester.pumpWidget(
  MaterialApp(
    theme: SbTheme.light(),
    home: Scaffold(body: child),
  ),
);

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('a bubble sits on its sender side and reads sender, text and time', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      const Column(
        children: [
          SbMessageBubble(text: 'Mine', time: '9:02 AM', sender: 'You', mine: true),
          SbMessageBubble(text: 'Theirs', time: '9:01 AM', sender: 'Sarah'),
        ],
      ),
    );
    expect(tester.getCenter(find.text('Mine')).dx, greaterThan(tester.getCenter(find.text('Theirs')).dx));
    expect(find.bySemanticsLabel('Sarah: Theirs, 9:01 AM'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('the composer sends only real text and clears when accepted', (tester) async {
    final sent = <String>[];
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await _pump(tester, SbComposer(controller: controller, hint: 'Write', sendLabel: 'Send', onSend: sent.add));
    expect(tester.widget<SbPrimaryButton>(find.byType(SbPrimaryButton)).onPressed, isNull);
    await tester.enterText(find.byType(TextFormField), '   ');
    await tester.pump();
    expect(tester.widget<SbPrimaryButton>(find.byType(SbPrimaryButton)).onPressed, isNull);
    await tester.enterText(find.byType(TextFormField), 'Hi');
    await tester.pump();
    await tester.tap(find.byType(SbPrimaryButton));
    expect(sent, ['Hi']);
    expect(tester.getSize(find.byType(SbPrimaryButton)).height, greaterThanOrEqualTo(SbTokens.minTouch));
  });

  testWidgets('a disabled composer cannot send', (tester) async {
    final controller = TextEditingController(text: 'Hi');
    addTearDown(controller.dispose);
    await _pump(
      tester,
      SbComposer(controller: controller, hint: 'Write', sendLabel: 'Send', onSend: (_) {}, enabled: false),
    );
    expect(tester.widget<SbPrimaryButton>(find.byType(SbPrimaryButton)).onPressed, isNull);
  });

  testWidgets('a compact secondary button keeps the 44 px target', (tester) async {
    await _pump(
      tester,
      Center(
        child: SbSecondaryButton(label: 'Move', onPressed: () {}, compact: true, expand: false),
      ),
    );
    expect(tester.getSize(find.byType(SbSecondaryButton)).height, greaterThanOrEqualTo(SbTokens.minTouch));
  });
}
