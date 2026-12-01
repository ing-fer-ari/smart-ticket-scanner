import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../../core/platform/heavy.dart';
import '../storage/vfs.dart';
import 'document_detector.dart';
import 'image_ops.dart';

class PreparedImage {
  const PreparedImage({required this.width, required this.height, this.suggestedQuad});
  final int width;
  final int height;
  final Quad? suggestedQuad;
}

/// Procesamiento de imagen en Dart puro (idéntico en Android, iOS y web).
/// Los archivos se leen y escriben con [Vfs]; el cálculo pesado corre con [runHeavy]
/// (otro isolate en el teléfono).
class ImageProcessor {
  static const maxSide = ImageOps.maxSide;

  static Vfs get _vfs => Vfs.instance;

  static Future<Uint8List> _read(String path) async {
    final bytes = await _vfs.read(path);
    if (bytes == null) throw const FormatException('No se encontró la imagen.');
    return bytes;
  }

  /// Aplica la orientación EXIF, reduce el tamaño y guarda en [outPath].
  /// Devuelve las dimensiones y las esquinas sugeridas del comprobante.
  static Future<PreparedImage> prepare(String srcPath, String outPath) async {
    final src = await _read(srcPath);
    final (out, info) = await runHeavy(() => _prepare(src));
    await _vfs.write(outPath, out);
    return info;
  }

  static (Uint8List, PreparedImage) _prepare(Uint8List bytes) {
    var im = img.decodeImage(bytes);
    if (im == null) throw const FormatException('No se pudo leer la imagen.');
    im = img.bakeOrientation(im);
    im = ImageOps.limit(im, maxSide);
    final info = PreparedImage(width: im.width, height: im.height, suggestedQuad: DocumentDetector.detect(im));
    return (img.encodeJpg(im, quality: 92), info);
  }

  /// Rota el archivo en múltiplos de 90° (sentido horario) y recalcula las esquinas.
  static Future<PreparedImage> rotateFile(String path, int quarterTurns) async {
    final src = await _read(path);
    final (out, info) = await runHeavy(() {
      var im = img.decodeImage(src);
      if (im == null) throw const FormatException('No se pudo leer la imagen.');
      im = img.copyRotate(im, angle: (quarterTurns % 4) * 90);
      final info = PreparedImage(width: im.width, height: im.height, suggestedQuad: DocumentDetector.detect(im));
      return (img.encodeJpg(im, quality: 92), info);
    });
    await _vfs.write(path, out);
    return info;
  }

  /// Recorte + corrección de perspectiva + mejora para OCR. Devuelve el tamaño final.
  static Future<(int, int)> enhance(String srcPath, String outPath, {Quad? quad, bool enhanceForOcr = true}) async {
    final src = await _read(srcPath);
    final (out, w, h) = await runHeavy(() {
      var im = img.decodeImage(src);
      if (im == null) throw const FormatException('No se pudo leer la imagen.');
      if (quad != null && !quad.isFull) im = rectify(im, quad);
      if (enhanceForOcr) im = enhanceImage(im);
      return (img.encodeJpg(im, quality: 92), im.width, im.height);
    });
    await _vfs.write(outPath, out);
    return (w, h);
  }

  static img.Image rectify(img.Image src, Quad q) => ImageOps.rectify(src, q);
  static img.Image enhanceImage(img.Image src) => ImageOps.enhanceImage(src);
  static img.Image stretchContrast(img.Image im) => ImageOps.stretchContrast(im);

  /// Rota un archivo procesado (para la corrección automática de orientación del OCR).
  static Future<void> rotateInPlace(String path, int degreesClockwise) async {
    final src = await _vfs.read(path);
    if (src == null) return;
    final out = await runHeavy(() {
      final im = img.decodeImage(src);
      return im == null ? null : img.encodeJpg(img.copyRotate(im, angle: degreesClockwise), quality: 92);
    });
    if (out != null) await _vfs.write(path, out);
  }
}
