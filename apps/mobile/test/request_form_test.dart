import 'package:beyond_track/request_form.dart';
import 'package:beyond_track/submissions.dart';
import 'package:flutter/material.dart';
import 'package:beyond_track/page_motion.dart';
import 'package:beyond_track/mobile_surfaces.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'sections_test.dart' show FakeApi;

class FormApi extends FakeApi {
  @override
  Future<Map<String, dynamic>> call(
    String path, [
    Map<String, dynamic>? data,
  ]) async {
    if (path.startsWith('/api/options?resource=materials')) {
      return {
        'items': [
          {'id': 'steel', 'name': 'Steel', 'unit_name': 'kg'},
        ],
        'next': null,
      };
    }
    return super.call(path, data);
  }
}

class MemoryDraft extends SubmissionQueue {
  MemoryDraft(FormApi api) : super(api, 'user', 'session');
  Map<String, dynamic>? saved, submitted;
  @override
  Future<Map<String, dynamic>?> draft() async => saved;
  @override
  Future<void> saveDraft(Map<String, dynamic> fields) async {
    saved = fields;
  }

  @override
  Future<void> discardDraft() async {
    saved = null;
  }

  @override
  Future<void> submit(Map<String, dynamic> fields) async {
    submitted = fields;
    saved = null;
  }
}

void main() {
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('right edge swipe respects draft confirmation on $platform', (
      t,
    ) async {
      final api = FormApi()..locale = 'en';
      addTearDown(api.client.close);
      final queue = MemoryDraft(api);
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            platform: platform,
            pageTransitionsTheme: PageTransitionsTheme(
              builders: {platform: const InteractivePageMotion()},
            ),
          ),
          builder: (c, w) => MediaQuery(
            data: MediaQuery.of(c).copyWith(disableAnimations: true),
            child: w!,
          ),
          home: const Scaffold(body: Text('Origin')),
        ),
      );
      final ctx = t.element(find.text('Origin'));
      openRequestForm(ctx, api, queue, 'north', false);
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).first, 'Keep me');
      await t.dragFrom(const Offset(790, 35), const Offset(-350, 0));
      await t.pumpAndSettle();
      expect(find.text('Leave this request?'), findsOneWidget);
      await t.tap(find.text('Save draft'));
      await t.pumpAndSettle();
      expect(queue.saved?['notes'], 'Keep me');
      expect(find.text('Origin'), findsOneWidget);
    });
  }
  testWidgets('save incomplete draft, restore it, edit and slide to submit', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    final api = FormApi()..locale = 'en';
    api.project.value = (id: 'north', name: 'North');
    addTearDown(api.client.close);
    final queue = MemoryDraft(api);
    await tester.pumpWidget(
      MaterialApp(
        builder: (c, w) => MediaQuery(
          data: MediaQuery.of(c).copyWith(disableAnimations: true),
          child: w!,
        ),
        home: Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              onPressed: () => openRequestForm(ctx, api, queue, 'north', false),
              child: const Text('Start'),
            ),
          ),
        ),
      ),
    );
    Future<void> tap(String text) async {
      await tester.tap(find.text(text).last);
      await tester.pumpAndSettle();
    }

    await tap('Start');
    await tester.enterText(find.byType(TextField).first, 'Foundation');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap('Save draft');
    expect(queue.saved?['notes'], 'Foundation');
    await tap('Start');
    expect(find.text('Foundation'), findsOneWidget);
    await tap('Add material');
    await tap('Steel');
    expect(find.text('kg'), findsNothing);
    await tester.tap(find.byTooltip('Increase quantity'));
    await tester.pump();
    await tester.enterText(find.byType(TextFormField).last, 'Grade A');
    expect(queue.submitted, isNull);
    final knob = find.descendant(
      of: find.byType(SlideToSend),
      matching: find.byType(GestureDetector),
    );
    await tester.drag(knob, const Offset(780, 0));
    await tester.pumpAndSettle();
    expect(queue.submitted?['lines'], [
      {'materialId': 'steel', 'quantity': '2', 'notes': 'Grade A'},
    ]);
    expect(queue.saved, isNull);
  });
}
