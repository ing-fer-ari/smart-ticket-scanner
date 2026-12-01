import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

import '../../models/app_settings.dart';
import '../../models/receipt.dart';
import '../../repositories/receipt_repository.dart';
import '../../repositories/settings_repository.dart';
import '../storage/image_storage.dart';

class BackupInfo {
  const BackupInfo({required this.receipts, required this.images, required this.createdAt});
  final int receipts;
  final int images;
  final DateTime? createdAt;
}

class BackupFile {
  const BackupFile({required this.name, required this.bytes});
  final String name;
  final Uint8List bytes;
}

class BackupException implements Exception {
  const BackupException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Copia de seguridad local en un archivo .zip:
/// `manifest.json`, `receipts.json`, `settings.json` e `images/`.
class BackupService {
  BackupService({required this.receipts, required this.settings, required this.storage});

  final ReceiptRepository receipts;
  final SettingsRepository settings;
  final ImageStorage storage;

  static const appId = 'smart_ticket_scanner';
  static const formatVersion = 1;

  /// Genera la copia de seguridad (.zip) en memoria.
  Future<BackupFile> create({bool includeImages = true}) async {
    final all = await receipts.list();
    final s = await settings.load();
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final name =
        'smart_ticket_backup_${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}.zip';

    final images = <String, Uint8List>{};
    if (includeImages) {
      for (final r in all) {
        for (final f in [r.imageFile, r.processedImageFile]) {
          if (f == null || images.containsKey(f)) continue;
          final bytes = await storage.read(storage.imageFilePath(f));
          if (bytes != null) images[f] = bytes;
        }
      }
    }

    final archive = Archive()
      ..addFile(
        ArchiveFile.string(
          'manifest.json',
          jsonEncode({
            'app': appId,
            'format': formatVersion,
            'createdAt': now.toIso8601String(),
            'receipts': all.length,
            'images': images.length,
          }),
        ),
      )
      ..addFile(ArchiveFile.string('receipts.json', jsonEncode(all.map((r) => r.toMap()).toList())))
      ..addFile(ArchiveFile.string('settings.json', jsonEncode(s.toJson())));
    for (final e in images.entries) {
      // Las fotos ya están comprimidas (JPG): se guardan sin volver a comprimir.
      archive.addFile(ArchiveFile.bytes('images/${e.key}', e.value)..compression = CompressionType.none);
    }
    return BackupFile(name: name, bytes: Uint8List.fromList(ZipEncoder().encode(archive)));
  }

  Archive _decode(Uint8List zip) {
    try {
      return ZipDecoder().decodeBytes(zip);
    } catch (_) {
      throw const BackupException('El archivo no es una copia de seguridad válida (.zip).');
    }
  }

  Map<String, Object?> _manifest(Archive a) {
    final m = a.findFile('manifest.json');
    if (m == null) throw const BackupException('El archivo no contiene un manifiesto de copia de seguridad.');
    final decoded = jsonDecode(utf8.decode(m.readBytes() ?? const []));
    if (decoded is! Map || decoded['app'] != appId) {
      throw const BackupException('El archivo no fue generado por Smart Ticket Scanner.');
    }
    if ((decoded['format'] as num? ?? 0) > formatVersion) {
      throw const BackupException('La copia de seguridad es de una versión más nueva de la app.');
    }
    return decoded.cast<String, Object?>();
  }

  Future<BackupInfo> inspect(Uint8List zip) async {
    final m = _manifest(_decode(zip));
    return BackupInfo(
      receipts: (m['receipts'] as num?)?.toInt() ?? 0,
      images: (m['images'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.tryParse(m['createdAt'] as String? ?? ''),
    );
  }

  /// Restaura. Con [replace] se borra todo lo actual; si no, se combinan por id.
  Future<BackupInfo> restore(Uint8List zip, {required bool replace}) => _restore(_decode(zip), replace: replace);

  Future<BackupInfo> _restore(Archive a, {required bool replace}) async {
    final m = _manifest(a);

    final rf = a.findFile('receipts.json');
    if (rf == null) throw const BackupException('La copia de seguridad no contiene comprobantes.');
    final list = jsonDecode(utf8.decode(rf.readBytes() ?? const []));
    if (list is! List) throw const BackupException('Formato de comprobantes inválido.');
    final restored = list.whereType<Map>().map((e) => Receipt.fromMap(e.cast<String, Object?>())).toList();

    AppSettings? restoredSettings;
    final sf = a.findFile('settings.json');
    if (sf != null) {
      final sj = jsonDecode(utf8.decode(sf.readBytes() ?? const []));
      if (sj is Map) restoredSettings = AppSettings.fromJson(sj.cast<String, Object?>());
    }

    if (replace) {
      await receipts.deleteAll();
      await storage.deleteAllImages();
    }

    var images = 0;
    for (final f in a.files) {
      if (!f.isFile || !f.name.startsWith('images/')) continue;
      final base = p.basename(f.name);
      // Protección contra rutas maliciosas: sólo nombres simples.
      if (base.isEmpty || base.contains('..') || base != f.name.substring(7)) continue;
      final bytes = f.readBytes();
      if (bytes == null) continue;
      await storage.write(storage.imageFilePath(base), Uint8List.fromList(bytes));
      images++;
    }
    await receipts.upsertAll(restored);
    if (restoredSettings != null) await settings.save(restoredSettings);

    return BackupInfo(
      receipts: restored.length,
      images: images,
      createdAt: DateTime.tryParse(m['createdAt'] as String? ?? ''),
    );
  }
}
