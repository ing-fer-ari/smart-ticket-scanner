import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'vfs.dart';

Future<Vfs> openVfs() async {
  final docs = await getApplicationDocumentsDirectory();
  return IoVfs(p.join(docs.path, 'smart_ticket'));
}

/// Archivos reales del sistema (Android/iOS y pruebas).
class IoVfs implements Vfs {
  IoVfs(this.root);

  @override
  final String root;

  @override
  Future<Uint8List?> read(String path) async {
    final f = File(path);
    return await f.exists() ? f.readAsBytes() : null;
  }

  @override
  Future<void> write(String path, Uint8List data) async {
    final f = File(path);
    await f.parent.create(recursive: true);
    await f.writeAsBytes(data, flush: true);
  }

  @override
  Future<bool> exists(String path) => File(path).exists();

  @override
  Future<void> delete(String path) async {
    final f = File(path);
    if (await f.exists()) await f.delete();
  }

  @override
  Future<void> move(String from, String to) async {
    if (p.equals(from, to)) return;
    final src = File(from);
    await File(to).parent.create(recursive: true);
    final dest = File(to);
    if (await dest.exists()) await dest.delete();
    try {
      await src.rename(to);
    } on FileSystemException {
      await src.copy(to);
      await src.delete();
    }
  }

  @override
  Future<List<String>> list(String dir) async {
    final d = Directory(dir);
    if (!await d.exists()) return const [];
    return [
      await for (final e in d.list())
        if (e is File) e.path,
    ];
  }

  @override
  Future<int> size(String path) async {
    final f = File(path);
    return await f.exists() ? f.length() : 0;
  }
}
