import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sqflite_common/sqlite_api.dart';

import '../../database/db_factory.dart';
import 'vfs.dart';

Future<Vfs> openVfs() async {
  final db = await appDatabaseFactory().openDatabase(
    'smart_ticket_files.db',
    options: OpenDatabaseOptions(
      version: 1,
      onCreate: (db, _) =>
          db.execute('CREATE TABLE files (path TEXT PRIMARY KEY, data BLOB NOT NULL, size INTEGER NOT NULL)'),
    ),
  );
  return WebVfs(db);
}

/// En el navegador los "archivos" se guardan como filas de una base SQLite que vive en
/// IndexedDB, dentro del dispositivo. Se mantiene en memoria lo último usado para que las
/// imágenes se muestren rápido.
class WebVfs implements Vfs {
  WebVfs(this._db);

  final Database _db;
  final _cache = <String, Uint8List>{};
  static const _cacheLimit = 24;

  @override
  String get root => '/smart_ticket';

  String _norm(String path) => p.url.normalize(path);

  void _remember(String path, Uint8List data) {
    _cache.remove(path);
    _cache[path] = data;
    while (_cache.length > _cacheLimit) {
      _cache.remove(_cache.keys.first);
    }
  }

  @override
  Future<Uint8List?> read(String path) async {
    final key = _norm(path);
    final hit = _cache[key];
    if (hit != null) return hit;
    final rows = await _db.query('files', columns: ['data'], where: 'path = ?', whereArgs: [key]);
    if (rows.isEmpty) return null;
    final data = rows.first['data'];
    final bytes = data is Uint8List ? data : Uint8List.fromList((data as List).cast<int>());
    _remember(key, bytes);
    return bytes;
  }

  @override
  Future<void> write(String path, Uint8List data) async {
    final key = _norm(path);
    await _db.insert('files', {
      'path': key,
      'data': data,
      'size': data.length,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    _remember(key, data);
  }

  @override
  Future<bool> exists(String path) async {
    final key = _norm(path);
    if (_cache.containsKey(key)) return true;
    final rows = await _db.query('files', columns: ['path'], where: 'path = ?', whereArgs: [key]);
    return rows.isNotEmpty;
  }

  @override
  Future<void> delete(String path) async {
    final key = _norm(path);
    _cache.remove(key);
    await _db.delete('files', where: 'path = ?', whereArgs: [key]);
  }

  @override
  Future<void> move(String from, String to) async {
    final a = _norm(from);
    final b = _norm(to);
    if (a == b) return;
    await _db.delete('files', where: 'path = ?', whereArgs: [b]);
    await _db.update('files', {'path': b}, where: 'path = ?', whereArgs: [a]);
    final hit = _cache.remove(a);
    if (hit != null) _remember(b, hit);
  }

  @override
  Future<List<String>> list(String dir) async {
    final prefix = '${_norm(dir)}/';
    final rows = await _db.query('files', columns: ['path'], where: 'path LIKE ?', whereArgs: ['$prefix%']);
    return [
      for (final r in rows)
        if (!(r['path'] as String).substring(prefix.length).contains('/')) r['path'] as String,
    ];
  }

  @override
  Future<int> size(String path) async {
    final rows = await _db.query('files', columns: ['size'], where: 'path = ?', whereArgs: [_norm(path)]);
    return rows.isEmpty ? 0 : (rows.first['size'] as int? ?? 0);
  }
}
