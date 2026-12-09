import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';

class PageCache {
  late final Future<Database> _database = openDatabase(
    'track-pages.db',
    version: 2,
    onCreate: (db, _) async {
      await db.execute(
        'CREATE TABLE pages (scope TEXT, path TEXT, body TEXT NOT NULL, expires INTEGER NOT NULL, PRIMARY KEY(scope,path))',
      );
      await db.execute(receiptsTable);
    },
    onUpgrade: (db, old, _) async {
      if (old < 2) await db.execute(receiptsTable);
    },
  );
  static const receiptsTable =
      'CREATE TABLE receipts(scope TEXT, id TEXT, PRIMARY KEY(scope,id))';
  Future<void> markRead(String session, Iterable<String> ids) async {
    final selected = ids.toSet(), owner = scope(session);
    if (selected.isEmpty) return;
    await (await _database).transaction((tx) async {
      final batch = tx.batch();
      for (final id in selected) {
        batch.insert('receipts', {
          'scope': owner,
          'id': id,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      final pages = await tx.query(
        'pages',
        where: 'scope=? AND path LIKE ?',
        whereArgs: [owner, '%:/api/v1/pages/notifications%'],
      );
      final now = DateTime.now().toUtc().toIso8601String();
      for (final page in pages) {
        final body = jsonDecode(page['body'] as String);
        for (final row in body['items'] ?? []) {
          if (selected.contains(row['id'])) row['read_at'] ??= now;
        }
        batch.update(
          'pages',
          {'body': jsonEncode(body)},
          where: 'scope=? AND path=?',
          whereArgs: [owner, page['path']],
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<List<String>> receipts(String session) async =>
      (await (await _database).query(
        'receipts',
        where: 'scope=?',
        whereArgs: [scope(session)],
      )).map((r) => r['id'] as String).toList();
  Future<void> synced(String session, String id) async {
    await (await _database).delete(
      'receipts',
      where: 'scope=? AND id=?',
      whereArgs: [scope(session), id],
    );
  }

  String scope(String session) =>
      sha256.convert(utf8.encode(session)).toString();
  Future<void> save(
    String session,
    String path,
    Map<String, dynamic> body,
    DateTime expires,
  ) async {
    final db = await _database;
    await db.insert('pages', {
      'scope': scope(session),
      'path': path,
      'body': jsonEncode(body),
      'expires': expires.millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<Map<String, dynamic>?> read(String session, String path) async {
    return (await readEntry(session, path))?.body;
  }

  Future<({Map<String, dynamic> body, DateTime expiry})?> readEntry(
    String session,
    String path,
  ) async {
    final result = await (await _database).query(
      'pages',
      columns: ['body', 'expires'],
      where: 'scope=? AND path=? AND expires>?',
      whereArgs: [scope(session), path, DateTime.now().millisecondsSinceEpoch],
      limit: 1,
    );
    if (result.isEmpty) return null;
    return (
      body: jsonDecode(result.single['body'] as String) as Map<String, dynamic>,
      expiry: DateTime.fromMillisecondsSinceEpoch(
        result.single['expires'] as int,
      ),
    );
  }

  Future<void> erase(String session) async {
    await (await _database).delete(
      'pages',
      where: 'scope=? OR expires<=?',
      whereArgs: [scope(session), DateTime.now().millisecondsSinceEpoch],
    );
  }
}
