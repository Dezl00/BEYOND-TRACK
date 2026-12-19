import 'package:beyond_track/device_notifications.dart';
import 'package:beyond_track/document_tools.dart';
import 'package:beyond_track/overview.dart';
import 'package:beyond_track/track_widgets.dart';
import 'package:flutter/cupertino.dart' show CupertinoSwitch;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'sections_test.dart' show FakeApi;

void main() {
  testWidgets('channel sound is separate from temporary silent mode', (
    t,
  ) async {
    final api = FakeApi();
    addTearDown(api.client.close);
    final push = DeviceNotifications(api);
    final messenger = t.binding.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(documents, null));
    for (final enabled in [false, true]) {
      messenger.setMockMethodCallHandler(documents, (call) async {
        expect(call.method, 'notificationSoundEnabled');
        return enabled;
      });
      expect(await push.soundEnabled(), enabled);
    }
    messenger.setMockMethodCallHandler(documents, (_) async {
      throw MissingPluginException();
    });
    expect(await push.soundEnabled(), isTrue);
  });

  testWidgets('Android tab history supports swipe and system back', (t) async {
    final api = FakeApi()..session = null;
    addTearDown(api.client.close);
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark().copyWith(platform: TargetPlatform.android),
        home: Overview(
          api: api,
          profile: const {'name': 'Demo', 'permissions': [], 'navigation': []},
          arabic: false,
          queue: null,
          account: const Text('Profile'),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.byType(GlassCapsule), findsOneWidget);
    for (final tab in ['sections', 'account']) {
      await t.tap(find.byKey(ValueKey('iosTab:$tab')));
      await t.pumpAndSettle();
    }
    await t.dragFrom(const Offset(790, 215), const Offset(-320, 0));
    await t.pumpAndSettle();
    expect(find.text('No additional sections'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Demo'), findsOneWidget);
  });

  testWidgets(
    'Android switches retain the iPhone touch area and disabled state',
    (t) async {
      bool value = false;
      for (final enabled in [true, false]) {
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: GlassSwitch(
                value: value,
                onChanged: enabled ? (next) => value = next : null,
              ),
            ),
          ),
        );
        expect(t.getSize(find.byType(GlassSwitch)), const Size(68, 48));
        await t.tap(find.byType(CupertinoSwitch));
        await t.pumpAndSettle();
        expect(value, isTrue);
      }
    },
  );

  testWidgets(
    'Android PDF uses the formatted Arabic template and closes on pause',
    (t) async {
      final api = FakeApi()..locale = 'ar';
      addTearDown(api.client.close);
      final messenger = t.binding.defaultBinaryMessenger;
      const printing = MethodChannel('net.nfet.printing');
      addTearDown(() {
        messenger.setMockMethodCallHandler(printing, null);
        messenger.setMockMethodCallHandler(documents, null);
      });
      final assets = await t.runAsync(
        () async => {
          for (final path in [
            'assets/brand/logo.svg',
            'assets/fonts/IBMPlexSansArabic-Regular.ttf',
            'assets/fonts/IBMPlexSansArabic-SemiBold.ttf',
          ])
            path: await rootBundle.load(path),
        },
      );
      final original = messenger.allMessagesHandler;
      addTearDown(() => messenger.allMessagesHandler = original);
      messenger.allMessagesHandler = (channel, handler, data) {
        if (channel == 'flutter/assets') {
          final asset = assets![const StringCodec().decodeMessage(data)];
          if (asset != null) return Future.value(asset);
        }
        return handler != null
            ? handler(data)
            : messenger.delegate.send(channel, data);
      };
      final pdf = Uint8List.fromList([37, 80, 68, 70]);
      Map? layout, saved, shared;
      messenger.setMockMethodCallHandler(printing, (call) async {
        switch (call.method) {
          case 'convertHtml':
            layout = call.arguments;
            await messenger.handlePlatformMessage(
              printing.name,
              printing.codec.encodeMethodCall(
                MethodCall('onHtmlRendered', {
                  'job': layout!['job'],
                  'doc': pdf,
                }),
              ),
              null,
            );
            return 1;
          case 'printingInfo':
            return {'canRaster': true};
          case 'sharePdf':
            shared = call.arguments;
            return 1;
          case 'rasterPdf':
            return 1;
          default:
            throw MissingPluginException();
        }
      });
      messenger.setMockMethodCallHandler(documents, (call) async {
        expect(call.method, 'saveFile');
        saved = call.arguments;
        return null;
      });
      await t.pumpWidget(
        const MaterialApp(home: Scaffold(body: Text('Origin'))),
      );
      final context = t.element(find.text('Origin'));
      previewDocument(
        context,
        api,
        'طلب/١٢',
        {'المشروع': 'A & B'},
        const [
          DocumentTable(
            'مواد',
            ['الصنف'],
            [
              ['<حديد>'],
            ],
          ),
        ],
      );
      await t.pump();
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      await t.pump();
      expect(layout?['width'], closeTo(595, 1));
      expect(layout?['height'], closeTo(842, 1));
      for (final fragment in [
        'dir="rtl"',
        'A &amp; B',
        '&lt;حديد&gt;',
        'طلب&#47;12',
        '<svg',
        '@font-face',
        '<table',
      ]) {
        expect(layout?['html'], contains(fragment));
      }
      await t.tap(find.text('حفظ'));
      await t.pump();
      expect(saved?['bytes'], pdf);
      expect(saved?['mime'], 'application/pdf');
      expect(saved?['name'], 'طلب-١٢.pdf');
      await t.tap(find.text('مشاركة'));
      await t.pump();
      expect(shared?['doc'], pdf);
      expect(find.byTooltip('طباعة'), findsOneWidget);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(find.text('Origin'), findsOneWidget);
    },
  );
}
