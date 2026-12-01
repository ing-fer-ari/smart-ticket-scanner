import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:smart_ticket_scanner/database/app_database.dart';
import 'package:smart_ticket_scanner/features/dashboard/dashboard_stats.dart';
import 'package:smart_ticket_scanner/models/app_settings.dart';
import 'package:smart_ticket_scanner/models/receipt.dart';
import 'package:smart_ticket_scanner/models/receipt_filter.dart';
import 'package:smart_ticket_scanner/repositories/receipt_repository.dart';
import 'package:smart_ticket_scanner/repositories/settings_repository.dart';
import 'package:smart_ticket_scanner/services/backup/backup_service.dart';
import 'package:smart_ticket_scanner/services/duplicate_detector.dart';
import 'package:smart_ticket_scanner/services/storage/image_storage.dart';
import 'package:smart_ticket_scanner/services/storage/vfs_io.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Receipt r(
  String id,
  DateTime? date,
  int? cents, {
  String merchant = 'Coto',
  String? category,
  String? pay,
  String? number,
  String? cuit,
  String currency = 'ARS',
}) => Receipt(
  id: id,
  date: date,
  merchant: merchant,
  amountCents: cents,
  category: category,
  paymentMethod: pay,
  receiptNumber: number,
  cuit: cuit,
  currency: currency,
  createdAt: DateTime(2026, 11, 30),
  updatedAt: DateTime(2026, 11, 30),
);

void main() {
  sqfliteFfiInit();
  late Directory tmp;
  late AppDatabase db;
  late ReceiptRepository repo;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('stc_test');
    db = await AppDatabase.open(factory: databaseFactoryFfi, path: p.join(tmp.path, 'test.db'));
    repo = ReceiptRepository(db);
    await repo.upsertAll([
      r(
        '1',
        DateTime(2026, 11, 14),
        1525050,
        category: 'Supermercado',
        pay: 'Efectivo',
        number: '0001-00000001',
        cuit: '30-68731043-4',
      ),
      r('2', DateTime(2026, 11, 3), 6305915, merchant: 'YPF', category: 'Combustible', pay: 'Tarjeta de débito'),
      r('3', DateTime(2026, 10, 21), 5200000, merchant: 'La Parrilla', category: 'Gastronomía'),
      r('4', DateTime(2026, 9, 12), 12550, merchant: 'Duty Free', currency: 'USD'),
    ]);
  });

  tearDown(() async {
    await db.close();
    await tmp.delete(recursive: true);
  });

  test('lista ordenada por fecha descendente', () async {
    final all = await repo.list();
    expect(all.map((e) => e.id), ['1', '2', '3', '4']);
  });

  test('filtros por mes, comercio, categoría, método, importe y texto', () async {
    expect((await repo.list(ReceiptFilter.month(2026, 11))).map((e) => e.id), ['1', '2']);
    expect((await repo.list(const ReceiptFilter(merchant: 'YPF'))).single.id, '2');
    expect((await repo.list(const ReceiptFilter(category: 'Gastronomía'))).single.id, '3');
    expect((await repo.list(const ReceiptFilter(paymentMethod: 'Efectivo'))).single.id, '1');
    expect((await repo.list(const ReceiptFilter(minCents: 5000000))).map((e) => e.id), ['2', '3']);
    expect((await repo.list(const ReceiptFilter(query: 'parri'))).single.id, '3');
    expect((await repo.list(const ReceiptFilter(query: '68731043'))).single.id, '1');
  });

  test('detección de duplicados', () async {
    final sameNumber = r('x', DateTime(2026, 11, 15), 999, number: '0001-00000001', cuit: '30-68731043-4');
    expect((await repo.findDuplicates(sameNumber)).single.receipt.id, '1');
    final sameDayAmount = r('y', DateTime(2026, 11, 3), 6305915, merchant: 'Y.P.F.');
    expect((await repo.findDuplicates(sameDayAmount)).single.reason, contains('fecha'));
    final different = r('z', DateTime(2026, 11, 3), 6305915, merchant: 'Farmacia Central');
    expect(await repo.findDuplicates(different), isEmpty);
    expect(DuplicateDetector.merchantSimilarity('COTO CICSA', 'Coto'), 1);
  });

  test('configuración persiste', () async {
    final s = SettingsRepository(db);
    expect((await s.load()).dateFormat, 'dd/MM/yyyy');
    await s.save(AppSettings.defaults().copyWith(dateFormat: 'yyyy-MM-dd', categories: ['A', 'B']));
    final loaded = await s.load();
    expect(loaded.dateFormat, 'yyyy-MM-dd');
    expect(loaded.categories, ['A', 'B']);
  });

  test('copia de seguridad y restauración', () async {
    final storage = ImageStorage(IoVfs(p.join(tmp.path, 'files')));
    await storage.write(storage.imageFilePath('1_original.jpg'), Uint8List.fromList([1, 2, 3]));
    await repo.update((await repo.getById('1'))!.copyWith(imageFile: '1_original.jpg'));
    final settings = SettingsRepository(db);
    final backup = BackupService(receipts: repo, settings: settings, storage: storage);

    final zip = await backup.create();
    expect(zip.name, startsWith('smart_ticket_backup_'));
    final info = await backup.inspect(zip.bytes);
    expect(info.receipts, 4);
    expect(info.images, 1);

    await repo.deleteAll();
    expect(await storage.deleteAllImages(), 1);
    final restored = await backup.restore(zip.bytes, replace: true);
    expect(restored.receipts, 4);
    expect((await repo.getById('1'))!.imageFile, '1_original.jpg');
    expect(await storage.read(storage.imageFilePath('1_original.jpg')), [1, 2, 3]);
    await expectLater(backup.inspect(Uint8List.fromList([1, 2, 3])), throwsA(isA<BackupException>()));
  });

  test('fotos: borrador, guardado definitivo y huérfanas', () async {
    final storage = ImageStorage(IoVfs(p.join(tmp.path, 'fotos')));
    final draft = await storage.saveDraft(Uint8List.fromList([9, 9]), 'orig');
    expect(await storage.exists(draft), isTrue);
    final name = await storage.commit(draft, 'abc', 'original');
    expect(name, 'abc_original.jpg');
    expect(await storage.exists(draft), isFalse);
    expect(await storage.read(storage.imagePath(name)), [9, 9]);
    await storage.write(storage.imageFilePath('viejo.jpg'), Uint8List.fromList([1]));
    expect(await storage.deleteOrphans({name}), 1);
    expect(await storage.totalImagesBytes(), 2);
    await storage.saveDraft(Uint8List.fromList([1]), 'x');
    await storage.clearDrafts();
    expect(await storage.vfs.list(storage.draftsDir), isEmpty);
  });

  test('estadísticas del dashboard', () async {
    final all = await repo.list();
    final s = DashboardStats.compute(all, currency: 'ARS', period: StatsPeriod.last12, now: DateTime(2026, 11, 30));
    expect(s.count, 3);
    expect(s.totalCents, 1525050 + 6305915 + 5200000);
    expect(s.currentMonthCents, 1525050 + 6305915);
    expect(s.monthly.length, 12);
    expect(s.monthly.last.cents, 1525050 + 6305915);
    expect(s.byCategory.first.key, 'Combustible');
    expect(s.currencies, {'ARS', 'USD'});
  });
}
