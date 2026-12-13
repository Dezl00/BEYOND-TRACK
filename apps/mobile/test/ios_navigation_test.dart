import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:beyond_track/overview.dart';
import 'package:beyond_track/track_widgets.dart';
import 'package:beyond_track/request_form.dart';
import 'package:beyond_track/submissions.dart';
import 'package:native_glass_navbar/native_glass_navbar.dart';
import 'sections_test.dart' show FakeApi;

class _Queue extends SubmissionQueue {
  _Queue(FakeApi api) : super(api, 'user', 'test');
  @override
  Future<List<Map<String, Object?>>> items() async => [];
  @override
  Future<Map<String, dynamic>?> draft() async => null;
}

void main() {
  for (final width in [320.0, 390.0, 430.0, 844.0]) {
    testWidgets(
      'centered iOS bar and independent circle at $width with mirrored leading action',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, width == 844 ? 390 : 812);
        addTearDown(tester.view.reset);
        final api = FakeApi()..session = null;
        addTearDown(api.client.close);
        final queue = _Queue(api);
        Future<void> show(bool ar, bool allowed) async {
          api.locale = ar ? 'ar' : 'en';
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(platform: TargetPlatform.iOS),
              builder: (c, w) => MediaQuery(
                data: MediaQuery.of(c).copyWith(
                  disableAnimations: true,
                  padding: EdgeInsets.only(
                    bottom: 34,
                    left: width == 844 ? 44 : 0,
                  ),
                ),
                child: w!,
              ),
              home: Overview(
                api: api,
                queue: queue,
                account: const Text('Profile'),
                arabic: ar,
                profile: {
                  'name': 'Test',
                  'navigation': [
                    {'key': 'requests'},
                  ],
                  'permissions': [if (allowed) 'requests.create'],
                },
              ),
            ),
          );
          await tester.pumpAndSettle();
        }

        final add = find.byKey(const ValueKey('iosAddRequest'));
        final nav = find.byType(NativeGlassNavBar);
        for (final ar in [true, false]) {
          await show(ar, true);
          final bar = tester.getRect(nav);
          final button = tester.getRect(add);
          expect(
            bar.expandToInclude(button).center.dx,
            closeTo(width / 2, .01),
          );
          expect(bar.height, 58);
          expect(
            bar.bottom,
            closeTo(tester.view.physicalSize.height - 34 - 6, .01),
          );
          expect(button.height, bar.height);
          expect(button.center.dy, bar.center.dy);
          expect(
            ar ? button.left - bar.right : bar.left - button.right,
            closeTo(6, .01),
          );
          expect(button.width, bar.height);
          expect(tester.widget<NativeGlassNavBar>(nav).actionButton, isNull);
          expect(
            tester.widget<GlassHeaderButton>(add).semanticLabel,
            ar ? 'طلب جديد' : 'New request',
          );
          for (final key in ['home', 'requests', 'sections', 'account']) {
            final slot = tester.getRect(find.byKey(ValueKey('iosTab:$key')));
            expect(slot.width, closeTo(bar.width / 4, .01));
            expect(slot.center.dy, button.center.dy);
          }
          if (width == 390) {
            await tester.tap(find.byKey(const ValueKey('iosTab:account')));
            await tester.pumpAndSettle();
            await tester.tap(add);
            await tester.pumpAndSettle();
            expect(find.byType(RequestForm), findsOneWidget);
            await tester.pageBack();
            await tester.pumpAndSettle();
            expect(find.text('Profile'), findsOneWidget);
          }
        }
        await show(false, false);
        expect(add, findsNothing);
        expect(tester.widget<NativeGlassNavBar>(nav).actionButton, isNull);
        expect(
          tester.getSize(find.byKey(const ValueKey('iosTab:home'))).width,
          closeTo(tester.getSize(nav).width / 4, .01),
        );
      },
    );
  }
}
