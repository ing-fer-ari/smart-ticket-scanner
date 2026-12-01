import 'package:image_picker/image_picker.dart' show XFile;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../models/draft_receipt.dart';
import '../../services/duplicate_detector.dart';

class BatchSaveResult {
  const BatchSaveResult({required this.saved, required this.needsReview, required this.duplicates});
  final int saved;
  final int needsReview;
  final int duplicates;
}

/// Registros provisionales del escaneo múltiple.
///
/// Cada foto se procesa en orden (cola secuencial) para no saturar memoria ni el
/// motor OCR. Nada se guarda automáticamente: el usuario guarda individualmente o
/// en conjunto, y los datos dudosos o posibles duplicados requieren revisión.
class BatchController extends Notifier<List<DraftReceipt>> {
  Future<void> _queue = Future.value();

  @override
  List<DraftReceipt> build() => const [];

  DraftReceipt? byId(String id) {
    for (final d in state) {
      if (d.id == id) return d;
    }
    return null;
  }

  void _replace(String id, DraftReceipt d) {
    state = [for (final x in state) x.id == id ? d : x];
  }

  /// Agrega una foto y la encola para procesarla.
  void addCapture(XFile file) {
    final placeholderId = 'tmp_${DateTime.now().microsecondsSinceEpoch}';
    final placeholder = DraftReceipt(id: placeholderId, originalPath: file.path, status: DraftStatus.preparing);
    state = [...state, placeholder];
    _queue = _queue.then((_) => _process(placeholderId, file));
  }

  Future<void> _process(String placeholderId, XFile file) async {
    final pipeline = ref.read(scanPipelineProvider);
    var currentId = placeholderId;
    try {
      if (byId(placeholderId) == null) return; // descartado antes de empezar
      var d = await pipeline.prepare(file);
      if (byId(placeholderId) == null) {
        await pipeline.discard(d);
        return;
      }
      // Reemplaza el marcador por el borrador real.
      state = [for (final x in state) x.id == placeholderId ? d : x];
      currentId = d.id;
      d = await pipeline.process(d, ref.read(settingsProvider));
      if (byId(d.id) == null) {
        await pipeline.discard(d); // fue descartado mientras se procesaba
        return;
      }
      _replace(d.id, d);
    } catch (e) {
      final current = byId(currentId);
      if (current != null) {
        _replace(currentId, current.copyWith(status: DraftStatus.error, error: '$e'));
      }
    }
  }

  void update(DraftReceipt d) => _replace(d.id, d);

  /// Reintenta un borrador que falló.
  void retry(String id) {
    final d = byId(id);
    if (d == null || d.status != DraftStatus.error) return;
    if (d.workingPath == null) {
      state = state.where((x) => x.id != id).toList();
      addCapture(XFile(d.originalPath));
      return;
    }
    _replace(id, d.copyWith(status: DraftStatus.processing, error: null));
    _queue = _queue.then((_) async {
      try {
        final p = await ref.read(scanPipelineProvider).process(d, ref.read(settingsProvider));
        if (byId(id) != null) _replace(id, p);
      } catch (e) {
        final cur = byId(id);
        if (cur != null) _replace(id, cur.copyWith(status: DraftStatus.error, error: '$e'));
      }
    });
  }

  Future<void> remove(Iterable<String> ids) async {
    final set = ids.toSet();
    final removed = state.where((d) => set.contains(d.id)).toList();
    state = state.where((d) => !set.contains(d.id)).toList();
    final pipeline = ref.read(scanPipelineProvider);
    for (final d in removed) {
      if (!d.isSaved && !d.isBusy) await pipeline.discard(d);
    }
  }

  /// Guarda en conjunto los seleccionados que no tienen dudas ni posibles duplicados.
  Future<BatchSaveResult> saveEligible(Iterable<String> ids) async {
    final threshold = ref.read(settingsProvider).confidenceThreshold;
    final service = ref.read(receiptServiceProvider);
    final repo = ref.read(receiptRepositoryProvider);
    var saved = 0, review = 0, dups = 0;
    final savedInThisRun = <DraftReceipt>[];
    for (final id in ids) {
      final d = byId(id);
      if (d == null || d.isSaved || d.status != DraftStatus.ready || d.receipt == null) continue;
      if (d.hasDoubts(threshold)) {
        review++;
        continue;
      }
      final r = d.receipt!;
      final existing = await repo.findDuplicates(r);
      final inBatch = savedInThisRun.any((o) => DuplicateDetector.check(r, o.receipt!) != null);
      if (existing.isNotEmpty || inBatch) {
        dups++;
        continue;
      }
      final stored = await service.saveDraft(d, r);
      final done = d.copyWith(receipt: stored, status: DraftStatus.saved);
      _replace(d.id, done);
      savedInThisRun.add(done);
      saved++;
    }
    if (saved > 0) ref.read(dataRevisionProvider.notifier).bump();
    return BatchSaveResult(saved: saved, needsReview: review, duplicates: dups);
  }

  /// Quita del lote los ya guardados.
  void clearSaved() => state = state.where((d) => !d.isSaved).toList();

  Future<void> clearAll() => remove(state.map((d) => d.id).toList());
}

final batchProvider = NotifierProvider<BatchController, List<DraftReceipt>>(BatchController.new);
