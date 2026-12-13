import 'dart:async';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:beyond_track/main.dart' show trackColors;
import 'package:beyond_track/date_filters.dart';
import 'package:beyond_track/account_settings.dart';
import 'package:beyond_track/sections.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:beyond_track/mobile_surfaces.dart';
import 'package:beyond_track/option_sheet.dart';
import 'package:beyond_track/requests_list.dart';
import 'package:beyond_track/document_tools.dart';
import 'package:beyond_track/api.dart';

class OptionsApi extends TrackApi {
  final paths = <String>[];
  @override
  Future<Map<String, dynamic>> page(
    String path, {
    bool force = false,
    void Function(Map<String, dynamic>)? preview,
  }) async {
    paths.add(path);
    if (path.startsWith('/api/options'))
      return {
        'items': [
          {'id': 'a', 'name': 'Alpha'},
          {'id': 'b', 'name': 'Beta'},
        ],
        'next': null,
      };
    return {
      'items': List.generate(
        24,
        (i) => {
          'id': 'r$i',
          'number': 'PO-$i',
          'created_at': '2026-12-09',
          'status': 0,
        },
      ),
      'next': null,
    };
  }
}

class SettingsApi extends OptionsApi {
  final commands = <Map<String, dynamic>>[];
  Map<String, dynamic> data(String path) {
    if (path.endsWith('security'))
      return {
        'otpEnabled': false,
        'current': 's',
        'sessions': {'items': [], 'next': null},
      };
    final policies = [
      for (var i = 0; i < 3; i++)
        {
          'type': i,
          'in_app': true,
          'email': true,
          'whatsapp': false,
          'forced': false,
        },
    ];
    if (path.endsWith('system'))
      return {
        'settings': {
          'otp_required': false,
          'default_theme': 0,
          'read_notification_days': 30,
          'whatsapp_enabled': false,
        },
        'policies': policies,
      };
    return {'preferences': [], 'policies': policies};
  }

  @override
  Map<String, dynamic>? snapshot(String path) => data(path);
  @override
  Future<Map<String, dynamic>> page(
    String path, {
    bool force = false,
    void Function(Map<String, dynamic>)? preview,
  }) async => data(path);
  @override
  Future<bool> sendOrQueue(Map<String, dynamic> command) async {
    commands.add(command);
    return true;
  }
}

class UsersApi extends OptionsApi {
  final commands = <Map<String, dynamic>>[];
  final user = <String, dynamic>{
    'id': 'u',
    'name': 'Employee',
    'email': 'user@example.com',
    'username': 'employee',
    'job_title': 'Engineer',
    'role_id': 'r',
    'role_name': 'Role',
    'locked': false,
    'project_ids': <String>[],
    'projects': <Map>[],
  };
  @override
  Future<Map<String, dynamic>> page(
    String path, {
    bool force = false,
    void Function(Map<String, dynamic>)? preview,
  }) async {
    if (path.startsWith('/api/v1/pages/users'))
      return {
        'items': [Map.of(user)],
        'next': null,
      };
    return super.page(path, force: force, preview: preview);
  }

  @override
  Future<Map<String, dynamic>> call(
    String path, [
    Map<String, dynamic>? data,
  ]) async {
    commands.add(data!);
    if (data['command'] == 'user') user['name'] = data['data']['name'];
    if (data['command'] == 'activation')
      user['locked'] = data['data']['active'] != true;
    return {'id': 'u'};
  }
}

class SecurityApi extends SettingsApi {
  @override
  Future<Map<String, dynamic>> call(
    String path, [
    Map<String, dynamic>? data,
  ]) async {
    commands.add(data!);
    return {};
  }
}

void main() {
  testWidgets('security saves only explicit OTP state when tapping the row', (
    t,
  ) async {
    final api = SecurityApi()..locale = 'en';
    addTearDown(api.client.close);
    await t.pumpWidget(
      MaterialApp(
        home: AccountSettings(
          api: api,
          section: 'security',
          title: 'Security',
          owner: false,
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Two-step verification'));
    await t.pumpAndSettle();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(api.commands.single['data'], {'otpEnabled': true});
  });
  for (final ar in [true, false])
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets('custom period at 375 pixels ar=$ar scale=$scale', (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(375, 812);
        addTearDown(t.view.reset);
        final api = OptionsApi()..locale = ar ? 'ar' : 'en';
        addTearDown(api.client.close);
        await t.pumpWidget(
          MaterialApp(
            locale: Locale(api.locale),
            supportedLocales: const [Locale('ar'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: ThemeData(
              colorScheme: trackColors(ar),
              platform: TargetPlatform.iOS,
            ),
            builder: (c, w) => MediaQuery(
              data: MediaQuery.of(
                c,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: w!,
            ),
            home: Scaffold(
              body: RequestsList(
                api: api,
                project: 'p',
                arabic: ar,
                open: (_) {},
                active: true,
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        await t.tap(find.byType(PeriodButton));
        await t.pumpAndSettle();
        final custom = find.text(ar ? 'فترة مخصصة' : 'Custom range');
        await t.scrollUntilVisible(
          custom,
          100,
          scrollable: find
              .descendant(
                of: find.byType(TrackDateSheet),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await t.pumpAndSettle();
        await t.tap(custom);
        await t.pumpAndSettle();
        await t.tap(find.text(ar ? 'تطبيق' : 'Apply'));
        await t.pumpAndSettle();
        expect(Uri.parse(api.paths.last).queryParameters, contains('from'));
        expect(find.byType(PeriodButton), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }

  testWidgets(
    'employee activation and editing stay in one sheet with a fixed save button',
    (tester) async {
      final api = UsersApi()..locale = 'en';
      addTearDown(api.client.close);
      await tester.pumpWidget(
        MaterialApp(
          home: SectionPage(
            api: api,
            section: 'users',
            profile: const {
              'permissions': ['users.edit', 'users.create', 'users.delete'],
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('All projects'), findsNothing);
      expect(find.byType(FloatingActionButton), findsNothing);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(api.commands.last['data']['active'], false);
      await tester.tap(find.text('Employee'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      final name = find.widgetWithText(TextFormField, 'Employee');
      await tester.enterText(name, 'Updated employee');
      expect(find.text('Save').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(api.commands.last['command'], 'user');
      expect(api.commands.last['data']['name'], 'Updated employee');
      expect(find.byType(BottomSheet), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'notification preferences include system controls with numeric theme and no project header',
    (tester) async {
      final api = SettingsApi()..locale = 'en';
      addTearDown(api.client.close);
      await tester.pumpWidget(
        MaterialApp(
          home: AccountSettings(
            api: api,
            section: 'notification-preferences',
            title: 'Notifications',
            owner: true,
            manageSystem: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('All projects'), findsNothing);
      await tester.scrollUntilVisible(
        find.byType(DropdownButtonFormField<int>),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        tester
            .widget<DropdownButtonFormField<int>>(
              find.byType(DropdownButtonFormField<int>),
            )
            .initialValue,
        0,
      );
      await tester.scrollUntilVisible(
        find.text('Save'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(api.commands, hasLength(1));
      expect(api.commands.single['data'], isNot(contains('otpEnabled')));
      expect(api.commands.last['command'], 'preferences');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('multi selection stays open and returns only on apply', (
    tester,
  ) async {
    final api = OptionsApi()..locale = 'en';
    addTearDown(api.client.close);
    List<Map>? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showTrackSheet<List<Map>>(
                  context,
                  OptionSheet(
                    api: api,
                    resource: 'projects',
                    title: 'Projects',
                    multi: true,
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alpha'));
    await tester.tap(find.text('Beta'));
    await tester.pump();
    expect(result, isNull);
    expect(
      tester
          .widgetList<Checkbox>(find.byType(Checkbox))
          .every((c) => c.value == true),
      isTrue,
    );
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(result!.map((r) => r['id']), ['a', 'b']);
  });
  testWidgets(
    'date filter reaches API and controls remain fixed while scrolling',
    (tester) async {
      final api = OptionsApi()..locale = 'en';
      addTearDown(api.client.close);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RequestsList(
              api: api,
              project: 'p',
              arabic: false,
              open: (_) {},
              active: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final y = tester.getTopLeft(find.byType(TextField)).dy;
      await tester.drag(find.byType(ListView).last, const Offset(0, -500));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byType(TextField)).dy, y);
      await tester.tap(find.byTooltip('Filter by date'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Today'));
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      final p = Uri.parse(api.paths.last).queryParameters;
      expect(p['from'], isNotNull);
      expect(p['from'], p['to']);
      expect(p['project'], 'p');
      await tester.tap(find.byTooltip('Filter by date'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
      expect(
        Uri.parse(api.paths.last).queryParameters.containsKey('from'),
        isFalse,
      );
    },
  );
  for (final rtl in [false, true])
    testWidgets(
      'slide requires completed gesture and prevents duplicate submission $rtl',
      (tester) async {
        var calls = 0;
        final completion = Completer<void>();
        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
              child: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: 340,
                    child: SlideToSend(
                      label: 'Slide',
                      onSubmit: () async {
                        calls++;
                        await completion.future;
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final knob = find.descendant(
          of: find.byType(SlideToSend),
          matching: find.byType(GestureDetector),
        );
        await tester.drag(knob, Offset(rtl ? -80 : 80, 0));
        await tester.pump();
        expect(calls, 0);
        await tester.drag(knob, Offset(rtl ? -310 : 310, 0));
        await tester.pump();
        expect(calls, 1);
        await tester.drag(knob, Offset(rtl ? -310 : 310, 0));
        await tester.pump();
        expect(calls, 1);
        completion.complete();
        await tester.pump();
      },
    );
  test('print html preserves logo color and A4 portrait', () {
    final html = documentHtml(
      'Request',
      true,
      '<svg><path fill="#0759ea"/></svg>',
      {},
      [],
      fontCss: '',
    );
    expect(html, contains('A4 portrait'));
    expect(html, contains('fill="#0759ea"'));
    expect(html, isNot(contains('fill:#111!important')));
  });
}
