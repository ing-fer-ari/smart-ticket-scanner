# Smart Ticket Scanner — Arquitectura

## 1. Entorno de desarrollo (inspeccionado el 30/11/2026)

| Herramienta | Estado |
|---|---|
| Sistema operativo | Windows 10 Pro (x64) |
| Flutter / Dart | Flutter 3.50.1 / Dart 3.14 en `D:\dev\flutter` (canal stable). Material 3 vía `material_ui` (reemplazo de `flutter/material.dart` desde Flutter 3.47) |
| JDK | Temurin 17 en `D:\dev\jdk17` |
| Android SDK | `D:\dev\android-sdk` (cmdline-tools, platform-tools, platforms, build-tools) |
| Xcode / macOS | **No disponible.** El proyecto iOS se genera y configura, pero la compilación, firma e IPA requieren una Mac (ver `docs/COMPILACION.md`). |

## 2. Estrategia OCR

**Decisión: Google ML Kit Text Recognition (`google_mlkit_text_recognition`) en Android y en iOS.**

* Funciona 100 % *offline* en ambas plataformas. En Android usa el modelo latino **empaquetado** dentro del APK
  (no se descarga nada en tiempo de ejecución). En iOS usa el pod `GoogleMLKit/TextRecognition`, que también es local.
* Una única implementación garantiza el **mismo comportamiento** en ambos sistemas (mismo formato de líneas,
  mismas cajas delimitadoras), lo que permite que el analizador de comprobantes (`ReceiptParser`) sea idéntico.
* El reconocimiento está detrás de la interfaz `TextRecognizerService` (`lib/services/ocr/text_recognizer.dart`).
  Si en el futuro se quiere usar Apple Vision en iOS, alcanza con crear un adaptador
  `VisionTextRecognizer implements TextRecognizerService` (Platform Channel con `VNRecognizeTextRequest`)
  y elegirlo en `textRecognizerProvider` según `Platform.isIOS`. No se incluyó porque no puede compilarse ni
  probarse sin macOS, y ML Kit ya cumple el requisito multiplataforma offline.
* Limitación conocida: ML Kit para iOS no ofrece binarios para el **simulador arm64** de Apple Silicon;
  se prueba en dispositivo físico o en simulador con Rosetta.

### Pipeline de escaneo

```
Cámara / Galería
   │  (bytes originales → se guardan como "fotografía original")
   ▼
ImageProcessor.prepare        (isolate)  orientación EXIF, reescalado ≤ 2000 px
   │
DocumentDetector.detect       (isolate)  Otsu + componente brillante mayor → 4 esquinas sugeridas
   │
CropScreen                               el usuario ajusta esquinas / rota 90°
   │
ImageProcessor.enhance        (isolate)  corrección de perspectiva (rectificado),
   │                                     escala de grises, reducción de ruido, estiramiento de contraste, enfoque
   ▼
TextRecognizerService.recognize          ML Kit → líneas con cajas
   │
OrientationCheck                         si el texto viene rotado (ángulo de líneas) se rota y se reintenta
   │
OcrRows.group                            reconstruye renglones (etiqueta ↔ importe) por geometría
   │
ReceiptParser.parse          (Dart puro) reglas de contexto argentinas → campos + confianza
   ▼
ReviewScreen                             corrección manual, campos dudosos resaltados, detección de duplicados
```

### Reglas del importe TOTAL (resumen)

Cada importe del ticket es un candidato que recibe puntaje:

* `+` renglones con *TOTAL A PAGAR*, *IMPORTE TOTAL*, *TOTAL $*, *TOTAL*, *IMPORTE* (estaciones de servicio).
* `−` *SUBTOTAL*, *IVA*, *NETO GRAVADO*, *DESCUENTO/BONIF/AHORRO*, *PERCEPCIÓN*, *EFECTIVO/SU PAGO/VUELTO*,
  *PROPINA*, *CUOTAS*, *LITROS/PRECIO UNITARIO*, *TOTAL ITEMS*, porcentajes.
* `+` posición en la mitad inferior, coincidencia con el importe pagado con tarjeta/QR,
  coincidencia `subtotal − descuentos` o `neto + IVA`, repetición del mismo valor, decimales presentes.
* La confianza depende del puntaje y de la diferencia con el segundo candidato.

## 3. Dependencias (todas compatibles con Android e iOS)

| Paquete | Uso |
|---|---|
| `flutter_riverpod` | Estado |
| `sqflite` | Base de datos SQLite local |
| `camera` | Captura (simple y por lotes) |
| `image_picker` | Importar de galería |
| `google_mlkit_text_recognition` | OCR offline |
| `image` | Recorte, perspectiva, rotación, contraste, ruido (Dart puro) |
| `archive` | XLSX (escritor propio Office Open XML) y copias de seguridad .zip |
| `file_picker` | Selector nativo para guardar exportaciones y abrir copias de seguridad |
| `share_plus` | Hoja nativa de compartir |
| `permission_handler` | Estado de permisos y acceso a Ajustes del sistema |
| `path_provider`, `path`, `intl`, `uuid` | Utilidades |

Excel se genera con un escritor XLSX propio (`lib/services/export/xlsx_writer.dart`) para controlar
filtros automáticos, anchos de columna, formatos numéricos/fecha y hoja de resumen sin depender de librerías pagas.

## 4. Estructura de carpetas

```
lib/
├── main.dart / app.dart
├── core/            constantes, tema, formateadores, providers globales, rutas de archivos
├── models/          Receipt, AppSettings, SheetColumn, CustomField, ReceiptFilter, ParsedReceipt, DraftReceipt
├── database/        AppDatabase (sqflite, migraciones)
├── repositories/    ReceiptRepository, SettingsRepository
├── services/
│   ├── ocr/               TextRecognizerService, MlKitTextRecognizer, OcrRows, ReceiptParser, AmountParser, Cuit
│   ├── camera/            PermissionService
│   ├── image_processing/  ImageProcessor, DocumentDetector
│   ├── export/            XlsxWriter, CsvWriter, ExportService, FileOutputService
│   ├── backup/            BackupService
│   ├── storage/           ImageStorage
│   ├── scan_pipeline.dart
│   └── duplicate_detector.dart
├── features/
│   ├── home/  scanner/  batch_scanner/  history/  dashboard/  export/  settings/
├── widgets/         componentes reutilizables (insignia de confianza, visor de imagen, gráficos)
└── navigation/      AppRouter
```

## 5. Datos

* Tabla `receipts`: id (UUID), fecha, hora, comercio, importe (centavos, entero), moneda, categoría,
  método de pago, CUIT, número y tipo de comprobante, IVA (centavos), observaciones, archivos de imagen
  (original y procesada, **rutas relativas** para sobrevivir a cambios del contenedor en iOS),
  texto OCR, valores de campos personalizados (JSON), creado/actualizado.
* Tabla `settings`: configuración (columnas, formatos, categorías…) en JSON, así viaja en la copia de seguridad.
* Copia de seguridad: `.zip` con `receipts.json`, `settings.json` e `images/`. Restauración con *combinar* o *reemplazar*.
* Duplicados: mismo CUIT + número de comprobante, o misma fecha + mismo importe + comercio similar.
