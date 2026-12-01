import 'ocr_engine_io.dart' if (dart.library.js_interop) 'ocr_engine_web.dart' as impl;
import 'text_recognizer.dart';

/// Motor OCR de la plataforma: Google ML Kit en Android/iOS y Tesseract.js en el navegador.
/// Ambos funcionan sin conexión y dentro del dispositivo.
TextRecognizerService createTextRecognizer() => impl.createTextRecognizer();
