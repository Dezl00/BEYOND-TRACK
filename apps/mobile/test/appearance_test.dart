import 'package:beyond_track/main.dart';
import 'package:beyond_track/theme_reveal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'neutral outlines and fills share a single achromatic color per mode',
    () {
      for (final dark in [true, false]) {
        final scheme = trackColors(dark);
        expect(scheme.surface, dark ? Colors.black : Colors.white);
        expect(scheme.onSurface, dark ? Colors.white : Colors.black);
        final neutral = scheme.outlineVariant;
        expect([
          scheme.surfaceContainerLow,
          scheme.surfaceContainerHighest,
          scheme.outline,
          scheme.surfaceContainer,
          scheme.secondaryContainer,
        ], everyElement(neutral));
        expect(neutral.r, neutral.g);
        expect(neutral.b, neutral.g);
        expect(neutral.a, 1);
        expect(
          scheme.onSurface.computeLuminance() - neutral.computeLuminance(),
          dark ? greaterThan(.7) : lessThan(-.7),
        );
      }
    },
  );

  testWidgets(
    'reveal changes the live screen immediately and releases its overlay',
    (tester) async {
      final key = GlobalKey<ThemeRevealState>();
      final dark = ValueNotifier(false);
      await tester.pumpWidget(
        MaterialApp(
          home: ThemeReveal(
            key: key,
            child: ValueListenableBuilder<bool>(
              valueListenable: dark,
              builder: (_, value, _) =>
                  ColoredBox(color: value ? Colors.black : Colors.white),
            ),
          ),
        ),
      );
      key.currentState!.start();
      dark.value = true;
      await tester.pump();
      expect(
        tester.widget<ColoredBox>(find.byType(ColoredBox).last).color,
        Colors.black,
      );
      expect(key.currentState!.previous, isNotNull);
      await tester.pump(const Duration(milliseconds: 321));
      expect(key.currentState!.previous, isNull);
      dark.dispose();
    },
  );
}
