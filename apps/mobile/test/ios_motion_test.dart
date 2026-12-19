import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:beyond_track/page_motion.dart';
import 'package:beyond_track/date_filters.dart';

void main() {
  test('inclusive Riyadh ranges roll over at local midnight', () {
    final before = DateTime.utc(2026, 12, 13, 20, 59);
    final after = DateTime.utc(2026, 12, 13, 21);
    expect(
      dateRangeFor('today', null, at: before)!.start,
      DateTime(2026, 12, 13),
    );
    expect(dateRangeFor('week', null, at: after)!.start, DateTime(2026, 12, 8));
    expect(dateRangeFor('month', null, at: after)!.end, DateTime(2026, 12, 14));
  });
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    for (final rtl in [true, false]) {
      for (final start in [8.0, 100.0, 195.0, 380.0]) {
        testWidgets(
          '$platform back gesture respects right edge from $start rtl=$rtl',
          (t) async {
            t.view.devicePixelRatio = 1;
            t.view.physicalSize = const Size(390, 844);
            addTearDown(t.view.reset);
            const a = ValueKey('a'), b = ValueKey('b');
            await t.pumpWidget(
              MaterialApp(
                theme: ThemeData(
                  platform: platform,
                  pageTransitionsTheme: PageTransitionsTheme(
                    builders: {platform: const InteractivePageMotion()},
                  ),
                ),
                builder: (c, w) => Directionality(
                  textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
                  child: w!,
                ),
                home: const Scaffold(key: a),
              ),
            );
            final ctx = t.element(find.byKey(a));
            Navigator.of(ctx).push(
              trackPageRoute<void>(
                ctx,
                builder: (_) => const Scaffold(
                  key: b,
                  body: Align(
                    alignment: Alignment.topCenter,
                    child: BackSwipeExclusion(
                      child: SizedBox(width: 390, height: 80),
                    ),
                  ),
                ),
              ),
            );
            await t.pumpAndSettle();
            final sign = start > 200 ? -1.0 : 1.0;
            double pos(Key k) =>
                t.getTopLeft(find.byKey(k, skipOffstage: false)).dx;
            await t.dragFrom(Offset(start, 40), Offset(sign * 170, 0));
            await t.pumpAndSettle();
            expect(pos(b), 0);
            for (final commit in [false, true]) {
              final g = await t.startGesture(Offset(start, 300));
              final steps = commit ? 6 : 3;
              for (var i = 0; i < steps; i++) {
                await g.moveBy(Offset(sign * 25, 0));
                await t.pump(const Duration(milliseconds: 32));
              }
              final held = pos(b);
              if (start < 342) {
                expect(held, 0);
                await g.up();
                await t.pumpAndSettle();
                expect(find.byKey(b), findsOneWidget);
                continue;
              }
              expect(held, closeTo(steps * 25 * sign, .01));
              expect(pos(a), closeTo(-sign * .30 * (390 - steps * 25), .01));
              await t.pump(const Duration(milliseconds: 250));
              await g.up();
              await t.pump();
              expect(pos(b), closeTo(held, .01));
              await t.pump(const Duration(milliseconds: 16));
              expect(
                pos(b).abs(),
                commit ? greaterThan(held.abs()) : lessThan(held.abs()),
              );
              await t.pumpAndSettle();
              expect(find.byKey(b), commit ? findsNothing : findsOneWidget);
              expect(Navigator.of(ctx).userGestureInProgress, isFalse);
            }
            if (start >= 342) expect(pos(a), 0);
          },
        );
      }
    }
  }
}
