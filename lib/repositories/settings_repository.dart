import 'dart:convert';

import 'package:sqflite_common/sqlite_api.dart';

import '../database/app_database.dart';
import '../models/app_settings.dart';

/// Persistencia de la configuración (se mantiene entre sesiones).
class SettingsRepository {
  SettingsRepository(this._database);

  final AppDatabase _database;
  static const _key = 'app_settings';

  Future<AppSettings> load() async {
    final rows = await _database.db.query('settings', where: 'key = ?', whereArgs: [_key], limit: 1);
    if (rows.isEmpty) return AppSettings.defaults();
    try {
      final decoded = jsonDecode(rows.first['value'] as String);
      if (decoded is Map) return AppSettings.fromJson(decoded.cast<String, Object?>());
    } catch (_) {
      // Configuración corrupta: se vuelve a los valores por defecto.
    }
    return AppSettings.defaults();
  }

  Future<void> save(AppSettings s) => _database.db.insert('settings', {
    'key': _key,
    'value': jsonEncode(s.toJson()),
  }, conflictAlgorithm: ConflictAlgorithm.replace);
}
