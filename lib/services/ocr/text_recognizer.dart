import 'ocr_models.dart';

/// Interfaz del motor de reconocimiento de texto.
///
/// La app usa [MlKitTextRecognizer] en Android e iOS (offline en ambos). Para
/// usar otro motor (por ejemplo Apple Vision vía Platform Channel) alcanza con
/// implementar esta interfaz y registrarla en `textRecognizerProvider`.
abstract class TextRecognizerService {
  Future<OcrResult> recognize(String imagePath, {int width = 0, int height = 0});
  Future<void> dispose();
}
