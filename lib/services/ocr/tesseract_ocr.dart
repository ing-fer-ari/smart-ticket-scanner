import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'ocr_models.dart';

@JS('stsOcr')
external JSPromise<JSString> _stsOcr(JSUint8Array bytes);

@JS('stsOcrWarmUp')
external void _stsOcrWarmUp();

@JS('stsOcrProgress')
external set _stsOcrProgress(JSFunction? f);

/// OCR en el navegador con Tesseract.js (ver `web/index.html`). Todo corre en el dispositivo.
class TesseractOcr {
  /// Empieza a cargar el motor y el modelo de español en segundo plano.
  static void warmUp() => _stsOcrWarmUp();

  /// Avisos de progreso del motor ("loading language traineddata", "recognizing text"…).
  static set onProgress(void Function(String status, double progress)? f) {
    _stsOcrProgress = f == null ? null : ((JSString s, JSNumber p) => f(s.toDart, p.toDartDouble)).toJS;
  }

  /// Reconoce el texto de la imagen (PNG o JPG). Devuelve las líneas con sus cajas
  /// y la confianza media de Tesseract (0–100).
  static Future<(OcrResult, double)> recognize(Uint8List image, {required int width, required int height}) async {
    final json = (await _stsOcr(image.toJS).toDart).toDart;
    final data = jsonDecode(json) as Map<String, Object?>;
    double n(Object? v) => (v as num?)?.toDouble() ?? 0;
    final lines = [
      for (final l in (data['lines'] as List? ?? const []).cast<Map<String, Object?>>())
        OcrLine(
          text: l['text'] as String? ?? '',
          left: n(l['x0']),
          top: n(l['y0']),
          right: n(l['x1']),
          bottom: n(l['y1']),
        ),
    ];
    return (OcrResult(lines: lines, imageWidth: width, imageHeight: height), n(data['confidence']));
  }
}
