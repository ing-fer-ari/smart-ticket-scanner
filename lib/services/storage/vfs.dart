import 'dart:typed_data';

import 'vfs_io.dart' if (dart.library.js_interop) 'vfs_web.dart' as impl;

/// Archivos de la app (fotos, borradores, exportaciones) con rutas de texto.
///
/// * Teléfono: archivos reales en la carpeta de documentos de la app.
/// * Navegador: base de datos interna del navegador (IndexedDB), que queda en el dispositivo.
abstract class Vfs {
  /// Instancia de la app (se abre en `main`).
  static late Vfs instance;

  static Future<Vfs> open() async => instance = await impl.openVfs();

  /// Carpeta raíz de la app.
  String get root;

  Future<Uint8List?> read(String path);
  Future<void> write(String path, Uint8List data);
  Future<bool> exists(String path);
  Future<void> delete(String path);
  Future<void> move(String from, String to);

  /// Rutas completas de los archivos dentro de [dir] (sin subcarpetas).
  Future<List<String>> list(String dir);
  Future<int> size(String path);
}
