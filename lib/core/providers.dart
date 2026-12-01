import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/app_database.dart';
import '../models/app_settings.dart';
import '../models/receipt.dart';
import '../models/receipt_filter.dart';
import '../repositories/receipt_repository.dart';
import '../repositories/settings_repository.dart';
import '../services/backup/backup_service.dart';
import '../services/camera/permission_service.dart';
import '../services/export/file_output_service.dart';
import '../services/ocr/ocr_engine.dart';
import '../services/ocr/text_recognizer.dart';
import '../services/receipt_service.dart';
import '../services/scan_pipeline.dart';
import '../services/storage/image_storage.dart';
import 'formatters.dart';

// ------------------------------------------------------------- infraestructura
/// Se sobrescriben en `main()` después de abrir la base y las carpetas.
final databaseProvider = Provider<AppDatabase>((ref) => throw UnimplementedError('databaseProvider'));
final imageStorageProvider = Provider<ImageStorage>((ref) => throw UnimplementedError('imageStorageProvider'));
final initialSettingsProvider = Provider<AppSettings>((ref) => AppSettings.defaults());

final receiptRepositoryProvider = Provider((ref) => ReceiptRepository(ref.watch(databaseProvider)));
final settingsRepositoryProvider = Provider((ref) => SettingsRepository(ref.watch(databaseProvider)));

final textRecognizerProvider = Provider<TextRecognizerService>((ref) {
  final r = createTextRecognizer();
  ref.onDispose(r.dispose);
  return r;
});

final scanPipelineProvider = Provider(
  (ref) => ScanPipeline(storage: ref.watch(imageStorageProvider), recognizer: ref.watch(textRecognizerProvider)),
);

final receiptServiceProvider = Provider(
  (ref) => ReceiptService(ref.watch(receiptRepositoryProvider), ref.watch(imageStorageProvider)),
);

final fileOutputProvider = Provider((ref) => FileOutputService(ref.watch(imageStorageProvider)));

final backupServiceProvider = Provider(
  (ref) => BackupService(
    receipts: ref.watch(receiptRepositoryProvider),
    settings: ref.watch(settingsRepositoryProvider),
    storage: ref.watch(imageStorageProvider),
  ),
);

final permissionServiceProvider = Provider((ref) => PermissionService());

// ------------------------------------------------------------------- config
class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() => ref.watch(initialSettingsProvider);

  Future<void> save(AppSettings s) async {
    state = s;
    await ref.read(settingsRepositoryProvider).save(s);
  }

  Future<void> reload() async {
    state = await ref.read(settingsRepositoryProvider).load();
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

final formattersProvider = Provider((ref) => Formatters(ref.watch(settingsProvider)));

// ------------------------------------------------------------------- datos
/// Se incrementa cada vez que cambian los comprobantes, para refrescar las vistas.
class DataRevision extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final dataRevisionProvider = NotifierProvider<DataRevision, int>(DataRevision.new);

class HistoryFilterNotifier extends Notifier<ReceiptFilter> {
  @override
  ReceiptFilter build() => const ReceiptFilter();
  void set(ReceiptFilter f) => state = f;
  void clear() => state = const ReceiptFilter();
}

final historyFilterProvider = NotifierProvider<HistoryFilterNotifier, ReceiptFilter>(HistoryFilterNotifier.new);

final historyProvider = FutureProvider<List<Receipt>>((ref) async {
  ref.watch(dataRevisionProvider);
  final filter = ref.watch(historyFilterProvider);
  return ref.watch(receiptRepositoryProvider).list(filter);
});

final allReceiptsProvider = FutureProvider<List<Receipt>>((ref) async {
  ref.watch(dataRevisionProvider);
  return ref.watch(receiptRepositoryProvider).list();
});

final merchantsProvider = FutureProvider<List<String>>((ref) async {
  ref.watch(dataRevisionProvider);
  return ref.watch(receiptRepositoryProvider).distinctMerchants();
});
