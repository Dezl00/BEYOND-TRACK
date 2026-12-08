import 'package:beyond_track/request_form.dart';
import 'package:beyond_track/submissions.dart';
import 'package:flutter/material.dart';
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
  testWidgets(
    'save incomplete draft, restore it, edit the review and confirm submission',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      final api = FormApi()..locale = 'en';
      api.project.value = (id: 'north', name: 'North');
      addTearDown(api.client.close);
      final queue = MemoryDraft(api);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: TextButton(
                onPressed: () =>
                    openRequestForm(ctx, api, queue, 'north', false),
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
      await tap('Cancel');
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
      await tap('Submit');
      expect(find.text('Review request'), findsOneWidget);
      expect(find.text('Qty  2'), findsOneWidget);
      expect(queue.submitted, isNull);
      await tap('Edit');
      await tap('Submit');
      await tap('Confirm submission');
      expect(queue.submitted?['lines'], [
        {'materialId': 'steel', 'quantity': '2', 'notes': 'Grade A'},
      ]);
      expect(queue.saved, isNull);
    },
  );
}
