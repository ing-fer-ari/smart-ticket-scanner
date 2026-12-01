import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:share_plus/share_plus.dart';

import '../storage/image_storage.dart';

/// Archivo generado listo para guardar o compartir.
class OutputFile {
  const OutputFile(this.bytes, this.fileName, this.mimeType);
  final Uint8List bytes;
  final String fileName;
  final String mimeType;
}

/// Guarda o comparte archivos generados con los selectores nativos
/// (Storage Access Framework en Android, Archivos en iOS, descarga u hoja de compartir en el navegador).
class FileOutputService {
  FileOutputService(this.storage);

  final ImageStorage storage;

  /// "Guardar como". En el teléfono devuelve `false` si el usuario canceló; en el navegador
  /// el archivo se descarga (en el iPhone queda en Archivos › Descargas).
  Future<bool> saveAs({required Uint8List bytes, required String fileName, required String mimeType}) async {
    final uri = await FilePicker.saveFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: mimeType,
      dialogTitle: 'Guardar archivo',
    );
    return kIsWeb || uri != null;
  }

  /// Abre la hoja de compartir del sistema con el archivo (mail, WhatsApp, Drive…).
  Future<void> share({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
    String? subject,
    Rect? origin,
  }) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, name: fileName, mimeType: mimeType)],
        fileNameOverrides: [fileName],
        subject: subject,
        sharePositionOrigin: origin,
      ),
    );
  }

  /// Comparte varios archivos juntos (por ejemplo el CSV y el PDF de comprobantes en un mismo mail).
  Future<void> shareAll(List<OutputFile> files, {String? subject, Rect? origin}) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [for (final f in files) XFile.fromData(f.bytes, name: f.fileName, mimeType: f.mimeType)],
        fileNameOverrides: [for (final f in files) f.fileName],
        subject: subject,
        sharePositionOrigin: origin,
      ),
    );
  }

  /// Selector para abrir una copia de seguridad (.zip). Devuelve su contenido.
  Future<Uint8List?> pickBackupFile() async {
    final file = await FilePicker.pickFile(
      dialogTitle: 'Elegir copia de seguridad',
      type: FileType.custom,
      allowedExtensions: const ['zip'],
    );
    if (file == null) return null;
    return file.readAsBytes();
  }
}
