import 'dart:async';
import 'package:flutter/foundation.dart';
import 'dart:convert';

import 'package:sqflite/sqflite.dart';
import 'api.dart';

class SubmissionQueue extends ChangeNotifier {
  SubmissionQueue(this.api, this.user, this.session);
  final TrackApi api;
  final String user, session;
  late final Future<Database> db = openDatabase(
    'track-submissions.db',
    version: 2,
    onCreate: (db, _) async {
      await db.execute(
        'CREATE TABLE queue(id TEXT PRIMARY KEY, owner TEXT NOT NULL, payload TEXT NOT NULL, issue TEXT)',
      );
      await db.execute(_draftTable);
    },
    onUpgrade: (db, from, _) async {
      if (from < 2) await db.execute(_draftTable);
    },
  );
  static const _draftTable =
      'CREATE TABLE drafts(owner TEXT PRIMARY KEY, payload TEXT NOT NULL)';
  Future<Map<String, dynamic>?> draft() async {
    final rows = await (await db).query(
      'drafts',
      where: 'owner=?',
      whereArgs: [user],
    );
    return rows.isEmpty
        ? null
        : jsonDecode(rows.single['payload'] as String) as Map<String, dynamic>;
  }

  Future<void> saveDraft(Map<String, dynamic> data) async {
    await (await db).insert('drafts', {
      'owner': user,
      'payload': jsonEncode(data),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> discardDraft() async {
    await (await db).delete('drafts', where: 'owner=?', whereArgs: [user]);
  }

  bool active = true, running = false;
  Future<Map<String, dynamic>?> pendingSettings(String command) async {
    final rows = await (await db).query(
      'queue',
      columns: ['payload'],
      where: 'owner=? AND issue IS NULL',
      whereArgs: [user],
      orderBy: 'rowid DESC',
    );
    for (final row in rows) {
      final payload = jsonDecode(row['payload'] as String);
      if (payload['command'] == command)
        return Map<String, dynamic>.from(payload['data']);
    }
    return null;
  }

  Future<void> enqueueCommand(Map<String, dynamic> command) async {
    if (!active || api.session != session) throw StateError('Session changed');
    await (await db).insert('queue', {
      'id': TrackApi.operationId(),
      'owner': user,
      'payload': jsonEncode({
        'command': command['command'],
        'data': command['data'],
      }),
    });
    if (active) notifyListeners();
  }

  String? lastSubmission;
  Future<void> submit(Map<String, dynamic> fields) async {
    if (!active || api.session != session) throw StateError('Session changed');
    final id = TrackApi.operationId();
    final payload = Map<String, dynamic>.of(fields);
    final draft = payload.remove('_draft');
    await (await db).transaction((tx) async {
      await tx.insert('queue', {
        'id': id,
        'owner': user,
        'payload': jsonEncode({
          ...payload,
          'submit': true,
          'submissionId': id,
          if (draft != null) '_draft': draft,
        }),
      });
      await tx.delete('drafts', where: 'owner=?', whereArgs: [user]);
    });
    lastSubmission = id;
    notifyListeners();
    unawaited(flush());
  }

  Future<List<Map<String, Object?>>> items() async {
    final entries = await (await db).query(
      'queue',
      where: 'owner=?',
      whereArgs: [user],
      orderBy: 'rowid',
    );
    return entries.map((row) {
      final data = jsonDecode(row['payload'] as String) as Map;
      return <String, Object?>{
        'id': row['id'],
        'issue': row['issue'],
        'command': data['command'] ?? 'request',
        'reference':
            data['_draft']?['projectName'] ??
            data['data']?['id'] ??
            data['projectId'],
      };
    }).toList();
  }

  Future<bool> recover(String id) async {
    if (!active || api.session != session) return false;
    final restored = await (await db).transaction((tx) async {
      if ((await tx.query(
        'drafts',
        where: 'owner=?',
        whereArgs: [user],
      )).isNotEmpty)
        return false;
      final rows = await tx.query(
        'queue',
        where: 'owner=? AND id=? AND issue IS NOT NULL',
        whereArgs: [user, id],
      );
      if (rows.isEmpty) return false;
      final data = jsonDecode(rows.single['payload'] as String) as Map;
      if (data.containsKey('command')) return false;
      final draft =
          data['_draft'] ??
          {
            'projectId': data['projectId'],
            'projectName': data['projectId'],
            'notes': data['notes'] ?? '',
            'requiredBy': data['requiredBy'] ?? '',
            'lines': [
              for (final line in data['lines'])
                {
                  'id': line['materialId'],
                  'name': line['materialId'],
                  'quantity': line['quantity'].toString(),
                  'notes': line['notes'] ?? '',
                },
            ],
          };
      await tx.insert('drafts', {'owner': user, 'payload': jsonEncode(draft)});
      await tx.delete(
        'queue',
        where: 'owner=? AND id=?',
        whereArgs: [user, id],
      );
      return true;
    });
    if (restored && active) notifyListeners();
    return restored;
  }

  Future<void> discard(String id) async {
    await (await db).delete(
      'queue',
      where: 'owner=? AND id=? AND issue IS NOT NULL',
      whereArgs: [user, id],
    );
  }

  Future<void> flush() async {
    if (running || !active || api.session != session) return;
    running = true;
    try {
      final database = await db;
      final entries = await database.query(
        'queue',
        where: 'owner=? AND issue IS NULL',
        whereArgs: [user],
        orderBy: 'rowid',
      );
      for (final item in entries) {
        if (!active || api.session != session) return;
        try {
          final payload =
              jsonDecode(item['payload'] as String) as Map<String, dynamic>;
          payload.remove('_draft');
          // Legacy offline notification edits included an unverified OTP default.
          if (payload['command'] == 'preferences' &&
              payload['data']?['preferences'] != null) {
            payload['data'].remove('otpEnabled');
          }
          if (payload['command'] == 'local-display') {
            await api.call(
              '/api/auth/display',
              Map<String, dynamic>.from(payload['data']),
            );
          } else
            await api.call(
              '/api/commands',
              payload.containsKey('command')
                  ? payload
                  : {'command': 'request', 'data': payload},
            );
          await database.delete(
            'queue',
            where: 'id=?',
            whereArgs: [item['id']],
          );
        } on ApiFailure catch (e) {
          if (e.status == 401 || e.status == 429 || e.status >= 500) return;
          await database.update(
            'queue',
            {'issue': e.message},
            where: 'id=?',
            whereArgs: [item['id']],
          );
        } catch (_) {
          return;
        }
      }
    } finally {
      running = false;
      if (active) notifyListeners();
    }
  }
}
