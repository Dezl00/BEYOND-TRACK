import 'dart:async';
import 'package:beyond_track/api.dart';
import 'package:beyond_track/track_widgets.dart';
import 'package:beyond_track/requests_list.dart';
import 'package:beyond_track/account_settings.dart';
import 'package:beyond_track/page_cache.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:beyond_track/sections.dart';
import 'package:beyond_track/overview.dart';
import 'package:beyond_track/track_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

class MemoryCache extends PageCache {
  final entries = <String, ({Map<String, dynamic> body, DateTime expiry})>{};
  @override
  Future<({Map<String, dynamic> body, DateTime expiry})?> readEntry(
    String session,
    String path,
  ) async => entries['$session:$path'];
  @override
  Future<void> save(
    String session,
    String path,
    Map<String, dynamic> body,
    DateTime expires,
  ) async {
    entries['$session:$path'] = (body: body, expiry: expires);
  }

  @override
  Future<void> erase(String session) async {
    entries.removeWhere((k, v) => k.startsWith('$session:'));
  }
}

class FakeApi extends TrackApi {
  FakeApi() {
    session = 'test';
  }
  @override
  final cache = MemoryCache();
  Completer<void>? delay;
  final paths = <String>[];
  final recent = <Map<String, dynamic>>[];
  @override
  Future<Map<String, dynamic>> call(
    String path, [
    Map<String, dynamic>? data,
  ]) async {
    paths.add(path);
    if (delay != null) await delay!.future;
    if (path == '/api/commands' && data?['command'] == 'notification-read')
      return {};
    if (path.startsWith('/api/options?resource=boq')) {
      final level = Uri.parse(path).queryParameters['level']!;
      return {
        'items': [
          {'id': 'filter-' + level, 'name': 'Branch ' + level},
        ],
        'next': null,
      };
    }
    if (path.startsWith('/api/v1/pages/materials'))
      return {
        'items': [
          {
            'id': 'steel',
            'name': 'Steel',
            'code': 'M1',
            'quantity': '6.000',
            'unit_name': 'kg',
            'active': true,
          },
        ],
        'next': null,
      };
    if (path.startsWith('/api/v1/pages/notifications'))
      return {'items': [], 'next': null};
    if (path.startsWith('/api/options?resource=projects')) {
      return {
        'items': [
          {'id': 'north', 'name': 'North'},
        ],
        'next': null,
      };
    }
    if (path.startsWith('/api/v1/pages/dashboard'))
      return {'stats': {}, 'latest': recent};
    if (path.startsWith('/api/v1/pages/requests'))
      return {'items': [], 'next': null};
    if (path.startsWith('/api/v1/pages/reports')) {
      return {
        'context': {'name': 'North'},
        'overview': {'request_count': 8, 'receipt_count': 4, 'materials': 1},
        'data': {
          'items': [
            {'id': 'm1', 'name': 'Steel', 'requested': '7'},
          ],
          'next': null,
        },
      };
    }
    if (path.startsWith('/api/v1/pages/technical')) {
      return {
        'items': [
          {'id': 'q1', 'number': 'PO-21', 'project_name': 'North', 'status': 1},
        ],
        'next': null,
      };
    }
    if (path == '/api/requests/q1') {
      return {
        'number': 'PO-21',
        'status': 1,
        'version': 3,
        'project_name': 'North',
        'actions': {},
        'lines': [
          {'material_name': 'Steel', 'quantity': '7', 'unit_name': 'kg'},
        ],
        'history': {'items': []},
      };
    }
    throw StateError('unexpected request');
  }
}

class DetailApi extends FakeApi {
  @override
  Future<Map<String, dynamic>> page(
    String path, {
    bool force = false,
    void Function(Map<String, dynamic>)? preview,
  }) async {
    final id = path.split('/').last;
    return {
      ...await super.call('/api/requests/q1'),
      'id': id,
      'number': 'request-$id',
    };
  }
}

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'sessionExpiry': DateTime.now()
          .add(const Duration(hours: 1))
          .toIso8601String(),
    });
  });
  Widget shell(FakeApi api, List<String> allowed) => MaterialApp(
    home: Overview(
      api: api,
      profile: {
        'name': 'Employee One',
        'permissions': [],
        'navigation': [
          for (final k in allowed) {'key': k},
        ],
      },
      arabic: false,
      queue: null,
      account: const Text('Profile'),
    ),
  );
  Finder tab(String label) => find.descendant(
    of: find.byKey(const ValueKey('primaryNavigation')),
    matching: find.text(label),
  );
  testWidgets('swipe from account returns to the retained home tab', (
    tester,
  ) async {
    final api = FakeApi()..locale = 'en';
    addTearDown(api.client.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.iOS),
        home: Overview(
          api: api,
          profile: const {
            'name': 'Employee',
            'permissions': [],
            'navigation': [],
          },
          arabic: false,
          queue: null,
          account: const Text('Profile'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(tab('Account'));
    await tester.pumpAndSettle();
    expect(find.text('Profile'), findsOneWidget);
    await tester.dragFrom(const Offset(360, 215), const Offset(320, 0));
    await tester.pumpAndSettle();
    expect(find.text('Profile'), findsNothing);
    expect(find.text('Hello'), findsOneWidget);
  });
  testWidgets('changing the request ID discards the previous record', (
    t,
  ) async {
    final api = DetailApi()..locale = 'en';
    addTearDown(api.client.close);
    for (final id in ['a', 'b']) {
      await t.pumpWidget(
        MaterialApp(
          home: RequestDetail(api: api, id: id),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('request-$id'), findsWidgets);
      if (id == 'b') expect(find.text('request-a'), findsNothing);
    }
  });
  testWidgets('Arabic bottom tabs run right to left and open the account', (
    tester,
  ) async {
    final api = FakeApi()..locale = 'ar';
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Overview(
            api: api,
            profile: {
              'name': 'Employee',
              'permissions': [],
              'navigation': [
                {'key': 'settings'},
              ],
            },
            arabic: true,
            queue: null,
            account: const Text('Profile'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(tab('الرئيسية')).dx,
      greaterThan(tester.getCenter(tab('الحساب')).dx),
    );
    await tester.tap(tab('الحساب'));
    await tester.pumpAndSettle();
    expect(find.text('Profile'), findsOneWidget);
    api.client.close();
  });
  testWidgets(
    'primary tabs retain project, search and cached data; only account hides its header',
    (tester) async {
      final api = FakeApi()..locale = 'en';
      await tester.pumpWidget(
        shell(api, ['dashboard', 'requests', 'notifications', 'settings']),
      );
      await tester.pumpAndSettle();
      expect(find.text('Employee'), findsOneWidget);
      final bell = find.byIcon(Icons.notifications_none_rounded);
      expect(
        tester.getCenter(bell).dx,
        greaterThan(
          tester
              .getCenter(
                find.descendant(
                  of: find.byType(TrackHeader),
                  matching: find.byIcon(Icons.person_outline),
                ),
              )
              .dx,
        ),
      );
      await tester.tap(find.text('All projects'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('North'));
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      await tester.tap(tab('Requests'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'saved search');
      await tester.tap(tab('Account'));
      await tester.pumpAndSettle();
      expect(find.byType(TrackHeader), findsNothing);
      expect(find.text('Profile'), findsOneWidget);
      await tester.tap(tab('Requests'));
      await tester.pumpAndSettle();
      expect(find.text('saved search'), findsOneWidget);
      expect(find.text('North'), findsOneWidget);
      expect(
        api.paths.where(
          (path) => path == '/api/v1/pages/requests?project=north',
        ),
        hasLength(1),
      );
      api.client.close();
    },
  );
  testWidgets(
    'department-only role has a home and can open its assigned section without a dashboard grant',
    (tester) async {
      final api = FakeApi()..locale = 'en';
      await tester.pumpWidget(shell(api, ['technical', 'settings']));
      await tester.pumpAndSettle();
      expect(tab('Requests'), findsNothing);
      expect(find.text('Request statistics'), findsNothing);
      await tester.tap(tab('Sections'));
      await tester.pumpAndSettle();
      expect(find.text('Technical Office'), findsOneWidget);
      api.delay = Completer<void>();
      await tester.tap(find.text('Technical Office'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(SectionPage), findsOneWidget);
      expect(find.byType(SkeletonCards), findsOneWidget);
      api.delay!.complete();
      await tester.pumpAndSettle();
      expect(find.text('PO-21'), findsOneWidget);
      expect(api.paths, ['/api/v1/pages/technical']);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(tab('Account'));
      await tester.pumpAndSettle();
      expect(find.text('Profile'), findsOneWidget);
      api.client.close();
    },
  );
  testWidgets('directory respects server navigation and unit access', (
    tester,
  ) async {
    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SectionDirectory(
            profile: {
              'navigation': [
                {'key': 'boq'},
                {'key': 'settings'},
              ],
              'canManageUnits': false,
            },
            arabic: true,
            open: (key) => selected = key,
          ),
        ),
      ),
    );
    expect(find.text('المواد'), findsOneWidget);
    expect(find.text('وحدات القياس'), findsNothing);
    expect(find.text('الإعدادات'), findsNothing);
    expect(find.text('الحسابات'), findsNothing);
    await tester.tap(find.text('جدول الكميات'));
    expect(selected, 'boq');
  });
  testWidgets(
    'department queue and detail stay in Flutter with project context',
    (tester) async {
      final api = FakeApi()..locale = 'en';
      api.project.value = (id: 'north', name: 'North');
      await tester.pumpWidget(
        MaterialApp(
          home: SectionPage(api: api, section: 'technical'),
        ),
      );
      await tester.pumpAndSettle();
      expect(api.paths.single, '/api/v1/pages/technical?project=north');
      await tester.tap(find.text('PO-21'));
      await tester.pumpAndSettle();
      expect(api.paths.last, '/api/requests/q1');
      expect(find.text('Steel'), findsOneWidget);
      expect(find.text('Approve'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Technical Office'), findsOneWidget);
      api.client.close();
    },
  );
  testWidgets(
    'catalog rows, edit dialog, cascading filters and instant search',
    (tester) async {
      final api = FakeApi()..locale = 'en';
      await tester.pumpWidget(
        MaterialApp(
          home: SectionPage(
            api: api,
            section: 'materials',
            profile: const {
              'permissions': ['boq.edit', 'boq.create', 'boq.delete'],
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(DataTable), findsOneWidget);
      expect(find.text('6'), findsOneWidget);
      await tester.tap(find.byTooltip('Edit'));
      await tester.pumpAndSettle();
      expect(find.byType(BackButton), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      for (final (level, label) in [
        (1, 'Main'),
        (2, 'Secondary'),
        (3, 'Subsection'),
      ]) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Branch ' + level.toString()));
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsOneWidget);
        await tester.tap(find.text('Apply'));
        await tester.pumpAndSettle();
      }
      expect(
        api.paths.where(
          (path) =>
              path.contains('level=3') && path.contains('seconds=filter-2'),
        ),
        isNotEmpty,
      );
      await tester.enterText(find.byType(TextField), 'steel');
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pumpAndSettle();
      expect(api.paths.last, contains('q=steel'));
      expect(
        Uri.parse(api.paths.last).queryParameters,
        containsPair('leaves', 'filter-3'),
      );
      api.client.close();
    },
  );
  testWidgets('bell opens the notification page and marks messages read', (
    tester,
  ) async {
    final api = FakeApi()..locale = 'en';
    await tester.pumpWidget(shell(api, ['requests', 'notifications']));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    expect(find.text('Read all'), findsOneWidget);
    await tester.tap(find.text('Read all'));
    await tester.pumpAndSettle();
    expect(api.paths, contains('/api/commands'));
    expect(find.text('Read all'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byType(SectionPage), findsOneWidget);
    api.client.close();
  });
  for (final ar in [true, false]) {
    testWidgets(
      'narrow header and primary shortcuts follow ' + (ar ? 'RTL' : 'LTR'),
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 680);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final api = FakeApi()..locale = ar ? 'ar' : 'en';
        await tester.pumpWidget(
          MaterialApp(
            locale: Locale(api.locale),
            supportedLocales: const [Locale('ar'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: Overview(
              api: api,
              profile: {
                'name': 'Employee',
                'permissions': [],
                'navigation': [
                  for (final k in [
                    'dashboard',
                    'requests',
                    'technical',
                    'notifications',
                  ])
                    {'key': k},
                ],
              },
              arabic: ar,
              queue: null,
              account: const SizedBox(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final bell = tester
            .getCenter(find.byIcon(Icons.notifications_none_rounded))
            .dx;
        final account = tester
            .getCenter(
              find.descendant(
                of: find.byType(TrackHeader),
                matching: find.byIcon(Icons.person_outline),
              ),
            )
            .dx;
        expect(bell < account, ar);
        expect(find.text(ar ? 'أهلا' : 'Hello'), findsOneWidget);
        expect(find.text(ar ? 'مفتوحة' : 'Open'), findsOneWidget);
        api.client.close();
      },
    );
  }
  testWidgets(
    'home shows five aligned recent requests including mixed statuses',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 1100);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = FakeApi()..locale = 'en';
      addTearDown(api.client.close);
      api.recent.addAll([
        for (var i = 0; i < 6; i++)
          {
            'id': 'q$i',
            'number': 'PO-$i',
            'created_at': '2026-12-01',
            'status': i == 0 ? 16 : i,
          },
      ]);
      await tester.pumpWidget(shell(api, ['dashboard', 'requests']));
      await tester.pumpAndSettle();
      expect(find.byType(RequestListRow), findsNWidgets(5));
      expect(find.text('PO-5'), findsNothing);
      final badges = find.descendant(
        of: find.byType(RequestListRow),
        matching: find.byType(StatusBadge),
      );
      final first = tester.getRect(badges.first);
      for (var i = 1; i < 5; i++) {
        final rect = tester.getRect(badges.at(i));
        expect(rect.left, first.left);
        expect(rect.width, first.width);
      }
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('profile edit unlocks only name and username', (tester) async {
    final api = FakeApi()..locale = 'en';
    addTearDown(api.client.close);
    await tester.pumpWidget(
      MaterialApp(
        home: ProfileSettings(
          api: api,
          profile: const {
            'name': 'Employee',
            'username': 'employee',
            'job_title': 'Engineer',
            'email': 'employee@example.com',
            'phone': '+966555',
          },
        ),
      ),
    );
    final fields = find.byType(TextField);
    expect(
      tester.widgetList<TextField>(fields).every((f) => f.readOnly),
      isTrue,
    );
    await tester.tap(find.text('Edit'));
    await tester.pump();
    expect(tester.widgetList<TextField>(fields).map((f) => f.readOnly), [
      false,
      false,
      true,
      true,
      true,
    ]);
  });
  test('quantity formatting preserves fractional precision', () {
    expect(quantityText('6.000'), '6');
    expect(quantityText('0.015'), '0.015');
    expect(quantityText('600.200'), '600.2');
  });
  testWidgets('project report shows its native summary and consumption rows', (
    tester,
  ) async {
    final api = FakeApi()..locale = 'en';
    api.project.value = (id: 'north', name: 'North');
    await tester.pumpWidget(
      MaterialApp(
        home: SectionPage(api: api, section: 'reports'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('North'), findsNWidgets(2));
    expect(find.text('Requests  8'), findsOneWidget);
    expect(find.text('Steel'), findsOneWidget);
    api.client.close();
  });
}
