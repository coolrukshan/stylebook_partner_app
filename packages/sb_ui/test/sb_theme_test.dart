import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sb_ui/sb_ui.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('data tables use the app text styles, not the Material default font', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: SbTheme.light(),
        home: Scaffold(
          body: DataTable(
            columns: const [DataColumn(label: Text('Head'))],
            rows: const [
              DataRow(cells: [DataCell(Text('Cell'))]),
            ],
          ),
        ),
      ),
    );
    for (final label in ['Head', 'Cell']) {
      final text = tester.widget<RichText>(find.descendant(of: find.text(label), matching: find.byType(RichText)));
      expect(text.text.style!.fontFamily, startsWith('Manrope'), reason: label);
    }
  });
}
