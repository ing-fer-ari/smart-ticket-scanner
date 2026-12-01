import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../services/storage/vfs.dart';

/// Imagen guardada por la app (archivo en el teléfono, IndexedDB en el navegador).
@immutable
class VfsImage extends ImageProvider<VfsImage> {
  const VfsImage(this.path, {this.version = 0});

  final String path;

  /// Cambiarlo obliga a recargar (por ejemplo después de rotar la imagen).
  final int version;

  @override
  Future<VfsImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture<VfsImage>(this);

  @override
  ImageStreamCompleter loadImage(VfsImage key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1, debugLabel: path);

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    final bytes = await Vfs.instance.read(path);
    if (bytes == null || bytes.isEmpty) throw StateError('No se encontró la imagen $path');
    return decode(await ui.ImmutableBuffer.fromUint8List(bytes));
  }

  @override
  bool operator ==(Object other) => other is VfsImage && other.path == path && other.version == version;

  @override
  int get hashCode => Object.hash(path, version);
}
