import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'sections_test.dart' show FakeApi;
import 'package:beyond_track/overview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

class StoreApi extends FakeApi {
  @override
  Future<Map<String, dynamic>> call(String path, [Map<String, dynamic>? data]) async {
    final rows = [
      for (final (id, code, project, status) in [
        ('q1', 'NR-024', 'مشروع النرجس', 1),
        ('q2', 'RW-016', 'مشروع الروضة', 3),
        ('q3', 'NR-023', 'مشروع النرجس', 5),
      ])
        {'id': id, 'number': code, 'project_name': project, 'status': status, 'created_at': '2026-11-24T10:30:00Z'},
    ];
    if (path.startsWith('/api/v1/pages/requests')) return {'items': rows, 'next': null};
    if (path.startsWith('/api/v1/pages/dashboard')) return {'stats': {'total': 24}, 'latest': rows};
    if (path == '/api/requests/q1') return {
      ...rows.first, 'version': 3, 'actions': {},
      'lines': [
        {'material_name': 'حديد تسليح ١٦ مم', 'quantity': '320', 'unit_name': 'كجم'},
        {'material_name': 'أسمنت بورتلاندي', 'quantity': '50', 'unit_name': 'كيس'},
      ], 'history': {'items': []},
    };
    return super.call(path, data);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Render store screenshots from Android app widgets', (tester) async {
    tester.view.physicalSize = const Size(405,720);
    tester.view.devicePixelRatio = 1;
    print('test entered');
    final api = StoreApi()..locale = 'ar';
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(key: key, child: MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(fontFamily: 'IBMPlexSansArabic', colorSchemeSeed: const Color(0xff2650a0)),
      home: Overview(api: api, profile: {'name':'أحمد علي','permissions':[], 'navigation':[
        for (final k in ['dashboard','requests','notifications','settings']) {'key':k}
      ]}, arabic:true, queue:null, account:const SizedBox()),
    )));
    Future<void> capture(String name) async {
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 8 / 3);
        final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        File('../../google-play-media/$name.png').writeAsBytesSync(bytes.buffer.asUint8List());
        image.dispose();
      });
    }
    print('dashboard mounted');
    await capture('01-dashboard');
    print('dashboard captured');
    await tester.tap(find.descendant(of: find.byKey(const ValueKey('primaryNavigation')), matching: find.byIcon(Icons.description_outlined)));
    await capture('02-requests');
    await tester.tap(find.text('NR-024').first);
    await capture('03-request-details');
    api.client.close();
  });
}



