import 'package:path/path.dart' as p;
import 'package:sqflite_common/sqlite_api.dart';

import 'db_factory.dart';

/// Base de datos SQLite local. Todo queda en el dispositivo.
class AppDatabase {
  AppDatabase._(this.db);

  final Database db;

  static const fileName = 'smart_ticket_scanner.db';
  static const _version = 1;

  /// Abre (o crea) la base. `factory` y `path` permiten usar sqflite_common_ffi en pruebas.
  static Future<AppDatabase> open({DatabaseFactory? factory, String? path}) async {
    final f = factory ?? appDatabaseFactory();
    final dbPath = path ?? p.join(await f.getDatabasesPath(), fileName);
    final db = await f.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: _version,
        onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: _create,
        onUpgrade: _upgrade,
      ),
    );
    return AppDatabase._(db);
  }

  static Future<void> _create(Database db, int version) async {
    await db.execute('''
      CREATE TABLE receipts (
        id TEXT PRIMARY KEY,
        date TEXT,
        time TEXT,
        merchant TEXT NOT NULL DEFAULT '',
        amount_cents INTEGER,
        currency TEXT NOT NULL DEFAULT 'ARS',
        category TEXT,
        payment_method TEXT,
        cuit TEXT,
        receipt_number TEXT,
        receipt_type TEXT,
        vat_cents INTEGER,
        notes TEXT,
        image_file TEXT,
        processed_image_file TEXT,
        raw_text TEXT,
        custom_values TEXT NOT NULL DEFAULT '{}',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX idx_receipts_date ON receipts(date)');
    await db.execute('CREATE INDEX idx_receipts_merchant ON receipts(merchant)');
    await db.execute('CREATE INDEX idx_receipts_cuit_number ON receipts(cuit, receipt_number)');
    await db.execute('''
      CREATE TABLE settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
  }

  static Future<void> _upgrade(Database db, int oldVersion, int newVersion) async {
    // Migraciones futuras: if (oldVersion < 2) { ... }
  }

  Future<void> close() => db.close();
}
