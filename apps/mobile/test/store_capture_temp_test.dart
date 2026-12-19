import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:beyond_track/main.dart' show trackColors;
import 'package:beyond_track/submissions.dart';
import 'package:beyond_track/track_widgets.dart';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'sections_test.dart' show FakeApi;
import 'package:beyond_track/overview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

class _EmptyQueue extends SubmissionQueue {
  _EmptyQueue(StoreApi api) : super(api, 'demo', 'test');
  @override
  Future<List<Map<String, Object?>>> items() async => [];
}

class StoreApi extends FakeApi {
  @override
  Future<Map<String, dynamic>> call(
    String path, [
    Map<String, dynamic>? data,
  ]) async {
    final rows = [
      for (final (id, code, project, status) in [
        ('q1', 'NR-024', 'مشروع النرجس', 1),
        ('q2', 'RW-016', 'مشروع الروضة', 3),
        ('q3', 'NR-023', 'مشروع النرجس', 5),
      ])
        {
          'id': id,
          'number': code,
          'project_name': project,
          'created_by_name': 'أحمد علي',
          'status': status,
          'created_at': '2026-11-24T10:30:00Z',
        },
    ];
    if (path.startsWith('/api/v1/pages/requests'))
      return {'items': rows, 'next': null};
    if (path.startsWith('/api/v1/pages/dashboard'))
      return {
        'stats': {'complete': 6, 'open': 12, 'waiting': 4, 'overdue': 2},
        'latest': rows,
      };
    if (path == '/api/requests/q1')
      return {
        ...rows.first,
        'version': 3,
        'actions': {},
        'lines': [
          {
            'material_name': 'حديد تسليح ١٦ مم',
            'quantity': '320',
            'unit_name': 'كجم',
          },
          {
            'material_name': 'أسمنت بورتلاندي',
            'quantity': '50',
            'unit_name': 'كيس',
          },
        ],
        'history': {'items': []},
      };
    return super.call(path, data);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Render store screenshots from Android app widgets', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(405, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      final manifest =
          jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
      for (final entry in manifest) {
        final loader = FontLoader(entry['family']);
        for (final font in entry['fonts']) {
          loader.addFont(rootBundle.load(font['asset']));
        }
        await loader.load();
      }
    });
    final api = StoreApi()..locale = 'ar';
    api.session = null;
    addTearDown(api.client.close);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: ThemeData(
            platform: TargetPlatform.android,
            actionIconTheme: ActionIconThemeData(
              backButtonIconBuilder: (_) =>
                  const Icon(Icons.arrow_back_ios_new_rounded),
            ),
            fontFamily: 'IBM Plex Sans Arabic',
            colorScheme: trackColors(false),
            scaffoldBackgroundColor: Colors.white,
            appBarTheme: const AppBarTheme(
              backgroundColor: trackBlue,
              foregroundColor: Colors.white,
              toolbarHeight: 72,
              elevation: 0,
            ),
          ),
          home: Overview(
            api: api,
            profile: {
              'name': 'أحمد علي',
              'permissions': ['requests.create'],
              'navigation': [
                for (final k in [
                  'dashboard',
                  'requests',
                  'notifications',
                  'settings',
                ])
                  {'key': k},
              ],
            },
            arabic: true,
            queue: _EmptyQueue(api),
            account: const SizedBox(),
          ),
        ),
      ),
    );
    Future<void> capture(String name) async {
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 8 / 3);
        final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        final output = Directory(
          const String.fromEnvironment(
            'STORE_MEDIA_DIR',
            defaultValue: 'build/store-media',
          ),
        )..createSync(recursive: true);
        File(
          '${output.path}/$name.png',
        ).writeAsBytesSync(bytes.buffer.asUint8List());
        image.dispose();
      });
    }

    await capture('01-dashboard');
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('primaryNavigation')),
        matching: find.byKey(const ValueKey('iosTab:requests')),
      ),
    );
    await capture('02-requests');
    await tester.tap(find.text('NR-024').first);
    await capture('03-request-details');
    expect(find.text('NR-024'), findsWidgets);
  });
}
