import '../storage/vfs.dart';
import 'ocr_models.dart';
import 'tesseract_ocr.dart';
import 'text_recognizer.dart';

TextRecognizerService createTextRecognizer() => TesseractTextRecognizer();

/// Tesseract.js (modelo de español, archivos servidos por la propia app; ver `web/index.html`).
class TesseractTextRecognizer implements TextRecognizerService {
  TesseractTextRecognizer() {
    TesseractOcr.warmUp();
  }

  @override
  Future<OcrResult> recognize(String imagePath, {int width = 0, int height = 0}) async {
    final bytes = await Vfs.instance.read(imagePath);
    if (bytes == null) throw StateError('No se encontró la imagen a leer.');
    final (result, _) = await TesseractOcr.recognize(bytes, width: width, height: height);
    return result;
  }

  @override
  Future<void> dispose() async {}
}
