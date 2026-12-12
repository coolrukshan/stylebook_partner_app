import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sb_ui/sb_ui.dart';

/// Pixel checks: a rounded clip can silently cut a highlighted row's border at the card corners.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  const scale = 8.0;
  const width = 200.0;

  for (final (name, row) in [('first', 0), ('last', 2)]) {
    testWidgets('highlighted $name row keeps its border round the card corners', (t) async {
      const boundary = Key('boundary');
      await t.pumpWidget(
        MaterialApp(
          theme: SbTheme.light(),
          home: Center(
            child: RepaintBoundary(
              key: boundary,
              child: SizedBox(
                width: width,
                // Unbounded height, as in the screen's list.
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SbDividedCard(
                      highlightIndex: row,
                      children: const [SizedBox(height: 20), SizedBox(height: 20), SizedBox(height: 20)],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      final render = t.renderObject<RenderRepaintBoundary>(find.byKey(boundary));
      late ByteData pixels;
      late int imageWidth;
      await t.runAsync(() async {
        final image = await render.toImage(pixelRatio: scale);
        imageWidth = image.width;
        pixels = (await image.toByteData())!;
      });

      // Middle of the corner arc, half a pixel inside the card's own 1 px border.
      const inner = SbTokens.rCard - SbTokens.strokeHairline;
      final inset = SbTokens.rCard - (inner - 0.5) * math.cos(math.pi / 4);
      final y = row == 0 ? inset : render.size.height - inset;
      for (final x in [inset, width - inset]) {
        final at = ((y * scale).floor() * imageWidth + (x * scale).floor()) * 4;
        final colour = Color.fromARGB(255, pixels.getUint8(at), pixels.getUint8(at + 1), pixels.getUint8(at + 2));
        for (final (got, want) in [
          (colour.r, SbColors.amberBorder.r),
          (colour.g, SbColors.amberBorder.g),
          (colour.b, SbColors.amberBorder.b),
        ]) {
          expect(got, closeTo(want, 0.02), reason: 'corner at x=$x shows $colour');
        }
      }
    });
  }
}
