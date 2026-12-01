import 'package:sqflite_common/sqlite_api.dart';

import '../database/app_database.dart';
import '../models/receipt.dart';
import '../models/receipt_filter.dart';
import '../services/duplicate_detector.dart';

/// Acceso a los comprobantes guardados.
class ReceiptRepository {
  ReceiptRepository(this._database);

  final AppDatabase _database;
  Database get _db => _database.db;

  static String _d(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> insert(Receipt r) => _db.insert('receipts', r.toMap(), conflictAlgorithm: ConflictAlgorithm.abort);

  Future<void> upsert(Receipt r) => _db.insert('receipts', r.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> update(Receipt r) => _db.update('receipts', r.toMap(), where: 'id = ?', whereArgs: [r.id]);

  Future<void> delete(String id) => _db.delete('receipts', where: 'id = ?', whereArgs: [id]);

  Future<void> deleteMany(Iterable<String> ids) async {
    final batch = _db.batch();
    for (final id in ids) {
      batch.delete('receipts', where: 'id = ?', whereArgs: [id]);
    }
    await batch.commit(noResult: true);
  }

  Future<void> deleteAll() => _db.delete('receipts');

  Future<Receipt?> getById(String id) async {
    final rows = await _db.query('receipts', where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : Receipt.fromMap(rows.first);
  }

  Future<List<Receipt>> getByIds(Iterable<String> ids) async {
    final list = ids.toList();
    if (list.isEmpty) return const [];
    final result = <Receipt>[];
    // SQLite limita la cantidad de parámetros; se consulta por bloques.
    for (var i = 0; i < list.length; i += 500) {
      final chunk = list.sublist(i, i + 500 > list.length ? list.length : i + 500);
      final rows = await _db.query(
        'receipts',
        where: 'id IN (${List.filled(chunk.length, '?').join(',')})',
        whereArgs: chunk,
      );
      result.addAll(rows.map(Receipt.fromMap));
    }
    result.sort(_byDateDesc);
    return result;
  }

  static int _byDateDesc(Receipt a, Receipt b) {
    final da = a.date ?? a.createdAt;
    final db = b.date ?? b.createdAt;
    final c = db.compareTo(da);
    if (c != 0) return c;
    return (b.time ?? '').compareTo(a.time ?? '');
  }

  Future<List<Receipt>> list([ReceiptFilter filter = const ReceiptFilter()]) async {
    final where = <String>[];
    final args = <Object?>[];
    if (filter.query.trim().isNotEmpty) {
      final q = '%${filter.query.trim().toLowerCase()}%';
      where.add(
        '(LOWER(merchant) LIKE ? OR LOWER(IFNULL(notes, \'\')) LIKE ? OR IFNULL(cuit, \'\') LIKE ? '
        'OR IFNULL(receipt_number, \'\') LIKE ? OR LOWER(IFNULL(category, \'\')) LIKE ?)',
      );
      args.addAll([q, q, q, q, q]);
    }
    if (filter.from != null) {
      where.add('date >= ?');
      args.add(_d(filter.from!));
    }
    if (filter.to != null) {
      where.add('date <= ?');
      args.add(_d(filter.to!));
    }
    if (filter.merchant != null) {
      where.add('merchant = ?');
      args.add(filter.merchant);
    }
    if (filter.category != null) {
      where.add('category = ?');
      args.add(filter.category);
    }
    if (filter.paymentMethod != null) {
      where.add('payment_method = ?');
      args.add(filter.paymentMethod);
    }
    if (filter.minCents != null) {
      where.add('amount_cents >= ?');
      args.add(filter.minCents);
    }
    if (filter.maxCents != null) {
      where.add('amount_cents <= ?');
      args.add(filter.maxCents);
    }
    if (filter.currency != null) {
      where.add('currency = ?');
      args.add(filter.currency);
    }
    final rows = await _db.query(
      'receipts',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: "IFNULL(date, substr(created_at, 1, 10)) DESC, IFNULL(time, '') DESC, created_at DESC",
    );
    return rows.map(Receipt.fromMap).toList();
  }

  Future<List<String>> distinctMerchants() async {
    final rows = await _db.rawQuery(
      "SELECT merchant, COUNT(*) c FROM receipts WHERE merchant <> '' GROUP BY merchant ORDER BY c DESC, merchant",
    );
    return rows.map((r) => r['merchant'] as String).toList();
  }

  Future<int> count() async {
    final rows = await _db.rawQuery('SELECT COUNT(*) AS n FROM receipts');
    return (rows.first['n'] as num?)?.toInt() ?? 0;
  }

  /// Busca posibles duplicados de [r] entre los comprobantes guardados.
  Future<List<DuplicateMatch>> findDuplicates(Receipt r) async {
    final where = <String>[];
    final args = <Object?>[];
    if ((r.receiptNumber ?? '').isNotEmpty) {
      where.add('receipt_number = ?');
      args.add(r.receiptNumber);
    }
    if (r.date != null && r.amountCents != null) {
      where.add('(date = ? AND amount_cents = ?)');
      args.addAll([_d(r.date!), r.amountCents]);
    }
    if (where.isEmpty) return const [];
    final rows = await _db.query('receipts', where: '(${where.join(' OR ')}) AND id <> ?', whereArgs: [...args, r.id]);
    final result = <DuplicateMatch>[];
    for (final row in rows) {
      final existing = Receipt.fromMap(row);
      final reason = DuplicateDetector.check(r, existing);
      if (reason != null) result.add(DuplicateMatch(existing, reason));
    }
    return result;
  }

  /// Nombres de archivos de imagen referenciados (para limpiar huérfanos).
  Future<Set<String>> referencedImageFiles() async {
    final rows = await _db.query('receipts', columns: ['image_file', 'processed_image_file']);
    return {
      for (final r in rows) ...[r['image_file'], r['processed_image_file']].whereType<String>(),
    };
  }

  Future<void> clearAllImageReferences() => _db.update('receipts', {'image_file': null, 'processed_image_file': null});

  /// Inserta o reemplaza muchos comprobantes en una transacción.
  Future<void> upsertAll(List<Receipt> receipts) async {
    await _db.transaction((txn) async {
      final batch = txn.batch();
      for (final r in receipts) {
        batch.insert('receipts', r.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
    });
  }
}
