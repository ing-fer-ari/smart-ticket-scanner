import '../models/draft_receipt.dart';
import '../models/receipt.dart';
import '../repositories/receipt_repository.dart';
import 'storage/image_storage.dart';

/// Operaciones de alto nivel sobre comprobantes (base + archivos de imagen).
class ReceiptService {
  ReceiptService(this.repo, this.storage);

  final ReceiptRepository repo;
  final ImageStorage storage;

  /// Guarda un borrador: mueve sus fotos a la carpeta definitiva e inserta el registro.
  Future<Receipt> saveDraft(DraftReceipt draft, Receipt values) async {
    final now = DateTime.now();
    final original = await storage.commit(draft.originalPath, draft.id, 'original');
    String? processed;
    if (draft.processedPath != null) {
      processed = await storage.commit(draft.processedPath!, draft.id, 'procesada');
    }
    await storage.deletePath(draft.workingPath);
    final r = values.copyWith(imageFile: original, processedImageFile: processed, createdAt: now, updatedAt: now);
    await repo.insert(r);
    return r;
  }

  Future<Receipt> update(Receipt r) async {
    final updated = r.copyWith(updatedAt: DateTime.now());
    await repo.update(updated);
    return updated;
  }

  Future<void> delete(Receipt r) async {
    await repo.delete(r.id);
    await storage.deleteImage(r.imageFile);
    await storage.deleteImage(r.processedImageFile);
  }

  Future<void> deleteMany(List<Receipt> list) async {
    await repo.deleteMany(list.map((r) => r.id));
    for (final r in list) {
      await storage.deleteImage(r.imageFile);
      await storage.deleteImage(r.processedImageFile);
    }
  }

  /// Elimina las fotografías de un comprobante y conserva los datos.
  Future<Receipt> deletePhotos(Receipt r) async {
    await storage.deleteImage(r.imageFile);
    await storage.deleteImage(r.processedImageFile);
    final updated = r.copyWith(imageFile: null, processedImageFile: null, updatedAt: DateTime.now());
    await repo.update(updated);
    return updated;
  }

  /// Elimina todas las fotografías guardadas (los datos se conservan).
  Future<int> deleteAllPhotos() async {
    await repo.clearAllImageReferences();
    return storage.deleteAllImages();
  }

  Future<void> deleteAll() async {
    await repo.deleteAll();
    await storage.deleteAllImages();
  }

  Future<int> cleanOrphanImages() async => storage.deleteOrphans(await repo.referencedImageFiles());
}
