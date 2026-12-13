import 'dart:io';

import 'package:beyond_track/api.dart';
import 'package:beyond_track/page_cache.dart';
import 'package:flutter_test/flutter_test.dart';

class OfflineCache extends PageCache {
  final entries = <String, Map<String, dynamic>>{};

  @override
  Future<Map<String, dynamic>?> read(String session, String path) async =>
      entries['$session:$path'];
}

class OfflineApi extends TrackApi {
  @override
  final OfflineCache cache = OfflineCache();

  @override
  Future<Map<String, dynamic>> call(
    String path, [
    Map<String, dynamic>? data,
  ]) => throw const SocketException('offline');
}

void main() {
  test(
    'offline inbox reports missing data instead of a false empty result',
    () async {
      final api = OfflineApi()..session = 'one';
      await expectLater(
        api.page('/api/v1/pages/notifications'),
        throwsA(isA<ApiFailure>()),
      );
    },
  );

  test(
    'offline search only returns matches from the selected project',
    () async {
      final api = OfflineApi()..session = 'one';
      api.cache.entries['one:ar:/api/v1/pages/materials?project=p'] = {
        'items': [
          {'name': 'Steel'},
          {'name': 'Wood'},
        ],
      };
      final result = await api.page('/api/v1/pages/materials?project=p&q=woo');
      expect(result['items'], [
        {'name': 'Wood'},
      ]);
      expect(
        api.page('/api/v1/pages/materials?project=other&q=woo'),
        throwsA(isA<ApiFailure>()),
      );
    },
  );

  test('offline changes are reported pending after durable enqueue', () async {
    final api = OfflineApi()..session = 'one';
    final queued = <Map<String, dynamic>>[];
    api.deferCommand = (command) async => queued.add(command);
    final command = {
      'command': 'preferences',
      'data': {'otpEnabled': false},
    };
    expect(await api.sendOrQueue(command), isFalse);
    expect(queued, [command]);
  });
}
