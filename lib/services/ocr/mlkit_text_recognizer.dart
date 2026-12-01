import 'dart:math' as math;

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'ocr_models.dart';
import 'text_recognizer.dart';

/// Adaptador de Google ML Kit Text Recognition (modelo latino, en el dispositivo).
/// Android: modelo empaquetado en el APK. iOS: framework MLKitTextRecognition.
class MlKitTextRecognizer implements TextRecognizerService {
  TextRecognizer? _recognizer;

  TextRecognizer get _r => _recognizer ??= TextRecognizer(script: TextRecognitionScript.latin);

  @override
  Future<OcrResult> recognize(String imagePath, {int width = 0, int height = 0}) async {
    final result = await _r.processImage(InputImage.fromFilePath(imagePath));
    final lines = <OcrLine>[];
    for (final block in result.blocks) {
      for (final line in block.lines) {
        final box = line.boundingBox;
        lines.add(
          OcrLine(
            text: line.text,
            left: box.left,
            top: box.top,
            right: box.right,
            bottom: box.bottom,
            corners: line.cornerPoints.map((p) => math.Point<double>(p.x.toDouble(), p.y.toDouble())).toList(),
          ),
        );
      }
    }
    return OcrResult(lines: lines, imageWidth: width, imageHeight: height);
  }

  @override
  Future<void> dispose() async {
    await _recognizer?.close();
    _recognizer = null;
  }
}
