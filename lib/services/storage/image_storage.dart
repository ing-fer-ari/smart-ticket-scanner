import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import 'vfs.dart';

/// Almacenamiento local de fotografías (archivos en el teléfono, IndexedDB en el navegador).
///
/// * `images/`: fotos de comprobantes guardados (nombres relativos en la base).
/// * `drafts/`: fotos de escaneos todavía no guardados (se limpian al iniciar).
/// * `exports/`: archivos generados para compartir.
class ImageStorage {
  ImageStorage(this.vfs, [String? root]) : root = root ?? vfs.root;

  final Vfs vfs;
  final String root;
  static const _uuid = Uuid();

  static Future<ImageStorage> create() async => ImageStorage(Vfs.instance);

  /// En el navegador las rutas usan "/"; en el teléfono, las del sistema.
  p.Context get _p => root.startsWith('/') && !root.contains(r'\') ? p.url : p.context;

  String get imagesDir => _p.join(root, 'images');
  String get draftsDir => _p.join(root, 'drafts');
  String get exportsDir => _p.join(root, 'exports');

  /// Ruta completa de una imagen guardada.
  String imageFilePath(String name) => _p.join(imagesDir, name);

  String? imagePath(String? name) => name == null ? null : imageFilePath(name);

  /// Nueva ruta temporal para un borrador.
  String newDraftPath(String suffix, {String ext = '.jpg'}) => _p.join(draftsDir, '${_uuid.v4()}_$suffix$ext');

  /// Guarda una foto recién tomada o importada como borrador.
  Future<String> saveDraft(Uint8List bytes, String suffix, {String ext = '.jpg'}) async {
    final dest = newDraftPath(suffix, ext: ext);
    await vfs.write(dest, bytes);
    return dest;
  }

  Future<Uint8List?> read(String? path) async => path == null ? null : vfs.read(path);
  Future<void> write(String path, Uint8List bytes) => vfs.write(path, bytes);
  Future<bool> exists(String path) => vfs.exists(path);

  /// Mueve una imagen de borrador a la carpeta definitiva y devuelve su nombre relativo.
  Future<String> commit(String draftPath, String receiptId, String kind) async {
    final ext = _p.extension(draftPath).isEmpty ? '.jpg' : _p.extension(draftPath);
    final name = '${receiptId}_$kind$ext';
    await vfs.move(draftPath, imageFilePath(name));
    return name;
  }

  Future<void> deleteImage(String? name) async {
    if (name == null) return;
    await vfs.delete(imageFilePath(name));
  }

  Future<void> deletePath(String? path) async {
    if (path == null) return;
    await vfs.delete(path);
  }

  Future<void> clearDrafts() => _clear(draftsDir);
  Future<void> clearExports() => _clear(exportsDir);

  Future<void> _clear(String dir) async {
    for (final f in await vfs.list(dir)) {
      try {
        await vfs.delete(f);
      } catch (_) {}
    }
  }

  /// Borra todas las fotos guardadas.
  Future<int> deleteAllImages() async {
    final files = await vfs.list(imagesDir);
    for (final f in files) {
      await vfs.delete(f);
    }
    return files.length;
  }

  /// Elimina imágenes que ya no pertenecen a ningún comprobante.
  Future<int> deleteOrphans(Set<String> referenced) async {
    var n = 0;
    for (final f in await vfs.list(imagesDir)) {
      if (!referenced.contains(_p.basename(f))) {
        await vfs.delete(f);
        n++;
      }
    }
    return n;
  }

  Future<int> totalImagesBytes() async {
    var total = 0;
    for (final f in await vfs.list(imagesDir)) {
      total += await vfs.size(f);
    }
    return total;
  }
}
