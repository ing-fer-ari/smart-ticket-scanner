import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../models/app_settings.dart';
import '../../models/draft_receipt.dart';
import '../../models/receipt.dart';
import '../../models/receipt_field.dart';
import '../../services/duplicate_detector.dart';
import '../../services/ocr/cuit.dart';
import '../../widgets/common.dart';
import 'crop_screen.dart';

enum ReviewMode { newDraft, batchDraft, existing }

/// Resultado de la revisión de un borrador.
class ReviewResult {
  const ReviewResult({this.saved, required this.draft});
  final Receipt? saved;
  final DraftReceipt draft;
}

/// Pantalla de revisión: imagen + datos detectados editables, con los dudosos resaltados.
class ReviewScreen extends ConsumerStatefulWidget {
  const ReviewScreen.draft({super.key, required DraftReceipt this.draft, this.mode = ReviewMode.newDraft})
    : receipt = null;

  const ReviewScreen.existing({super.key, required Receipt this.receipt}) : draft = null, mode = ReviewMode.existing;

  final DraftReceipt? draft;
  final Receipt? receipt;
  final ReviewMode mode;

  @override
  ConsumerState<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends ConsumerState<ReviewScreen> {
  final _merchant = TextEditingController();
  final _amount = TextEditingController();
  final _cuit = TextEditingController();
  final _number = TextEditingController();
  final _vat = TextEditingController();
  final _notes = TextEditingController();
  final Map<String, TextEditingController> _custom = {};

  DraftReceipt? _draft;
  late Receipt _base;
  DateTime? _date;
  String? _time;
  String _currency = 'ARS';
  String? _category;
  String? _payment;
  String? _type;
  Map<ReceiptField, double> _confidence = const {};
  final Set<ReceiptField> _edited = {};
  bool _showOriginal = false;
  bool _saving = false;
  bool _submitted = false;
  int _formVersion = 0;

  bool get _isDraft => widget.mode != ReviewMode.existing;

  @override
  void initState() {
    super.initState();
    _draft = widget.draft;
    final now = DateTime.now();
    _base =
        widget.receipt ??
        widget.draft!.receipt ??
        Receipt(
          id: widget.draft!.id,
          createdAt: now,
          updatedAt: now,
          currency: ref.read(settingsProvider).defaultCurrency,
        );
    _confidence = widget.draft?.confidence ?? const {};
    _load(_base);
    for (final c in [_merchant, _amount, _cuit, _number, _vat]) {
      c.addListener(() => setState(() {}));
    }
  }

  void _load(Receipt r, {bool onlyUnedited = false}) {
    final fmt = ref.read(formattersProvider);
    bool take(ReceiptField f) => !onlyUnedited || !_edited.contains(f);
    if (take(ReceiptField.merchant)) _merchant.text = r.merchant;
    if (take(ReceiptField.amount)) _amount.text = fmt.moneyInput(r.amountCents);
    if (take(ReceiptField.cuit)) _cuit.text = r.cuit ?? '';
    if (take(ReceiptField.receiptNumber)) _number.text = r.receiptNumber ?? '';
    if (take(ReceiptField.vat)) _vat.text = fmt.moneyInput(r.vatCents);
    if (!onlyUnedited) _notes.text = r.notes ?? '';
    if (take(ReceiptField.date)) _date = r.date;
    if (take(ReceiptField.time)) _time = r.time;
    if (take(ReceiptField.currency)) _currency = r.currency;
    if (take(ReceiptField.category)) _category = r.category;
    if (take(ReceiptField.paymentMethod)) _payment = r.paymentMethod;
    if (take(ReceiptField.receiptType)) _type = r.receiptType;
    for (final f in ref.read(settingsProvider).customFields) {
      _custom.putIfAbsent(f.id, TextEditingController.new);
      if (!onlyUnedited) _custom[f.id]!.text = r.customValues[f.id] ?? '';
    }
  }

  @override
  void dispose() {
    for (final c in [_merchant, _amount, _cuit, _number, _vat, _notes, ..._custom.values]) {
      c.dispose();
    }
    super.dispose();
  }

  // --------------------------------------------------------- dudas y valores
  double get _threshold => ref.read(settingsProvider).confidenceThreshold;

  bool _isDoubtful(ReceiptField f) {
    if (!_isDraft || _edited.contains(f)) return false;
    final c = _confidence[f];
    if (c != null && c < _threshold) return true;
    // Campos esenciales no detectados.
    return switch (f) {
      ReceiptField.amount => _amount.text.trim().isEmpty,
      ReceiptField.date => _date == null,
      ReceiptField.merchant => _merchant.text.trim().isEmpty,
      ReceiptField.paymentMethod => _payment == null,
      _ => false,
    };
  }

  int get _doubtCount => [...ReceiptField.detectable].where(_isDoubtful).length;

  void _markEdited(ReceiptField f) {
    if (_edited.add(f)) setState(() {});
  }

  Receipt _collect() {
    return _base.copyWith(
      date: _date,
      time: _time,
      merchant: _merchant.text.trim(),
      amountCents: Formatters.parseMoney(_amount.text),
      currency: _currency,
      category: _category,
      paymentMethod: _payment,
      cuit: _cuit.text.trim().isEmpty ? null : Cuit.format(_cuit.text),
      receiptNumber: _number.text.trim().isEmpty ? null : _number.text.trim(),
      receiptType: _type,
      vatCents: Formatters.parseMoney(_vat.text),
      notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      customValues: {
        for (final e in _custom.entries)
          if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim(),
      },
    );
  }

  // ------------------------------------------------------------- acciones
  /// Guarda el método de pago elegido para proponerlo en el próximo escaneo.
  Future<void> _rememberPayment(String? method) async {
    final s = ref.read(settingsProvider);
    if (method == null || method == s.lastPaymentMethod) return;
    await ref.read(settingsProvider.notifier).save(s.copyWith(lastPaymentMethod: method));
  }

  /// Selector deslizable de métodos de pago (lo que va en la columna "Moneda" del informe).
  Widget _paymentSelector(AppSettings settings) {
    final t = Theme.of(context);
    final options = [...settings.paymentMethods];
    if (_payment != null && !options.contains(_payment)) options.add(_payment!);
    final doubtful = _isDoubtful(ReceiptField.paymentMethod);
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.fromLTRB(12, 10, 0, 10),
      decoration: BoxDecoration(
        color: doubtful ? AppTheme.doubt(context) : t.colorScheme.surfaceContainerLow,
        border: doubtful ? Border.all(color: AppTheme.doubtBorder(context), width: 1.5) : null,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.payments_outlined, size: 20, color: t.colorScheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  doubtful ? 'Método de pago: elegí uno' : 'Método de pago',
                  style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (options.isEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Text(
                'No hay métodos cargados. Agregalos en Configuración › Métodos de pago.',
                style: t.textTheme.bodySmall,
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(right: 12),
              child: Row(
                children: [
                  for (final o in options)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(o),
                        selected: _payment == o,
                        onSelected: (sel) {
                          setState(() => _payment = sel ? o : null);
                          _markEdited(ReceiptField.paymentMethod);
                        },
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    setState(() => _submitted = true);
    final r = _collect();
    if (r.amountCents == null || r.date == null) {
      showSnack(context, 'Completá al menos la fecha y el importe.', error: true);
      return;
    }
    if ((r.cuit ?? '').isNotEmpty && !Cuit.isValid(r.cuit!)) {
      final ok = await confirmDialog(
        context,
        title: 'CUIT inválido',
        message: 'El dígito verificador del CUIT ${r.cuit} no coincide. ¿Guardar de todos modos?',
        confirm: 'Guardar igual',
      );
      if (!ok || !mounted) return;
    }
    final dups = await ref.read(receiptRepositoryProvider).findDuplicates(r);
    if (!mounted) return;
    if (dups.isNotEmpty && !await _confirmDuplicate(dups)) return;

    setState(() => _saving = true);
    try {
      final service = ref.read(receiptServiceProvider);
      if (_isDraft) {
        final saved = await service.saveDraft(_draft!, r);
        await _rememberPayment(r.paymentMethod);
        ref.read(dataRevisionProvider.notifier).bump();
        if (!mounted) return;
        Navigator.pop(
          context,
          ReviewResult(
            saved: saved,
            draft: _draft!.copyWith(receipt: saved, status: DraftStatus.saved, reviewed: true),
          ),
        );
      } else {
        await service.update(r);
        ref.read(dataRevisionProvider.notifier).bump();
        if (mounted) Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) showSnack(context, 'No se pudo guardar: $e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<bool> _confirmDuplicate(List<DuplicateMatch> dups) async {
    final fmt = ref.read(formattersProvider);
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.copy_all_outlined),
        title: const Text('Posible duplicado'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Ya hay comprobantes guardados que parecen el mismo:'),
            const SizedBox(height: 12),
            for (final d in dups.take(3))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${d.receipt.merchant.isEmpty ? 'Sin comercio' : d.receipt.merchant} · '
                  '${fmt.money(d.receipt.amountCents, currency: d.receipt.currency)}',
                ),
                subtitle: Text('${fmt.date(d.receipt.date)} — ${d.reason}'),
              ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Guardar igual')),
        ],
      ),
    );
    return r ?? false;
  }

  Future<void> _cancel() async {
    switch (widget.mode) {
      case ReviewMode.newDraft:
        final ok = await confirmDialog(
          context,
          title: 'Descartar escaneo',
          message: 'Se perderán la foto y los datos detectados.',
          confirm: 'Descartar',
          destructive: true,
        );
        if (!ok) return;
        await ref.read(scanPipelineProvider).discard(_draft!);
        if (mounted) Navigator.pop(context);
      case ReviewMode.batchDraft:
        // Conserva el registro provisional (con lo que se haya recortado de nuevo).
        Navigator.pop(context, ReviewResult(draft: _draft!.copyWith(receipt: _collect())));
      case ReviewMode.existing:
        Navigator.pop(context, false);
    }
  }

  Future<void> _recrop() async {
    final processed = await Navigator.push<DraftReceipt>(
      context,
      MaterialPageRoute(
        builder: (_) => CropScreen(draft: _draft!, confirmLabel: 'Volver a leer'),
      ),
    );
    if (processed == null || !mounted) return;
    setState(() {
      _draft = processed;
      _formVersion++;
      _confidence = processed.confidence;
      if (processed.receipt != null) _load(processed.receipt!, onlyUnedited: true);
    });
    showSnack(context, 'Datos leídos nuevamente. Se conservaron los campos que corregiste.');
  }

  Future<void> _deletePhotos() async {
    final ok = await confirmDialog(
      context,
      title: 'Eliminar fotografía',
      message: 'Se borrarán las imágenes de este comprobante. Los datos se conservan.',
      confirm: 'Eliminar',
      destructive: true,
    );
    if (!ok) return;
    final updated = await ref.read(receiptServiceProvider).deletePhotos(_base);
    ref.read(dataRevisionProvider.notifier).bump();
    if (!mounted) return;
    setState(() => _base = updated);
    showSnack(context, 'Fotografía eliminada.');
  }

  Future<void> _deleteReceipt() async {
    final ok = await confirmDialog(
      context,
      title: 'Eliminar comprobante',
      message: 'Se borrarán los datos y las fotos. Esta acción no se puede deshacer.',
      confirm: 'Eliminar',
      destructive: true,
    );
    if (!ok) return;
    await ref.read(receiptServiceProvider).delete(_base);
    ref.read(dataRevisionProvider.notifier).bump();
    if (mounted) Navigator.pop(context, true);
  }

  // ------------------------------------------------------------- imágenes
  String? get _processedPath =>
      _isDraft ? _draft?.processedPath : ref.read(imageStorageProvider).imagePath(_base.processedImageFile);

  String? get _originalPath =>
      _isDraft ? _draft?.originalPath : ref.read(imageStorageProvider).imagePath(_base.imageFile);

  // -------------------------------------------------------------------- UI
  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final title = switch (widget.mode) {
      ReviewMode.existing => 'Comprobante',
      _ => 'Revisar datos',
    };
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) _cancel();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(title),
          actions: [
            if (_isDraft)
              IconButton(tooltip: 'Recortar / rotar', onPressed: _recrop, icon: const Icon(Icons.crop_rotate)),
            if (!_isDraft)
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'photo') _deletePhotos();
                  if (v == 'delete') _deleteReceipt();
                },
                itemBuilder: (_) => [
                  if (_base.imageFile != null || _base.processedImageFile != null)
                    const PopupMenuItem(value: 'photo', child: Text('Eliminar fotografía')),
                  const PopupMenuItem(value: 'delete', child: Text('Eliminar comprobante')),
                ],
              ),
          ],
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, c) {
              final wide = c.maxWidth >= 840;
              final form = _form(settings);
              if (wide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 5,
                      child: Padding(padding: const EdgeInsets.all(16), child: _imagePanel(expand: true)),
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(flex: 6, child: form),
                  ],
                );
              }
              return form;
            },
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(onPressed: _saving ? null : _cancel, child: const Text('CANCELAR')),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                        : const Text('GUARDAR'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _imagePanel({bool expand = false}) {
    final t = Theme.of(context);
    final processed = _processedPath;
    final original = _originalPath;
    final path = _showOriginal || processed == null ? original : processed;
    final image = ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Material(
        color: t.colorScheme.surfaceContainerHighest,
        child: InkWell(
          onTap: path == null
              ? null
              : () => Navigator.push(context, MaterialPageRoute(builder: (_) => ImageViewerScreen(path: path))),
          child: LocalImage(path: path, fit: BoxFit.contain, cacheWidth: 1400),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (expand) Expanded(child: image) else SizedBox(height: 260, child: image),
        if (processed != null && original != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Procesada'), icon: Icon(Icons.auto_fix_high, size: 18)),
                ButtonSegment(value: true, label: Text('Original'), icon: Icon(Icons.photo_outlined, size: 18)),
              ],
              selected: {_showOriginal},
              onSelectionChanged: (s) => setState(() => _showOriginal = s.first),
            ),
          ),
      ],
    );
  }

  InputDecoration _decoration(ReceiptField f, {String? label, Widget? prefix, String? errorText}) {
    final doubtful = _isDoubtful(f);
    final conf = _confidence[f];
    return InputDecoration(
      labelText: label ?? f.label,
      prefix: prefix,
      filled: doubtful,
      fillColor: doubtful ? AppTheme.doubt(context) : null,
      enabledBorder: doubtful
          ? OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: AppTheme.doubtBorder(context), width: 1.5),
            )
          : null,
      helperText: doubtful ? (conf == null ? 'No detectado: completalo' : 'Dato dudoso: verificalo') : null,
      errorText: errorText,
      suffixIcon: conf != null && _isDraft && !_edited.contains(f)
          ? Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Center(
                widthFactor: 1,
                child: ConfidenceBadge(confidence: conf, threshold: _threshold),
              ),
            )
          : null,
    );
  }

  Widget _form(AppSettings settings) {
    final fmt = ref.watch(formattersProvider);
    final t = Theme.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 840;
    const gap = SizedBox(height: 14);

    List<DropdownMenuItem<String?>> items(List<String> options, String? current, {String none = 'Sin especificar'}) {
      final all = [...options];
      if (current != null && !all.contains(current)) all.add(current);
      return [
        DropdownMenuItem<String?>(value: null, child: Text(none)),
        for (final o in all)
          DropdownMenuItem<String?>(
            value: o,
            child: Text(o, overflow: TextOverflow.ellipsis),
          ),
      ];
    }

    final amountError = _submitted && Formatters.parseMoney(_amount.text) == null ? 'Ingresá el importe' : null;
    final dateError = _submitted && _date == null ? 'Elegí la fecha' : null;
    final cuitText = _cuit.text.trim();
    final cuitHint = cuitText.isNotEmpty && !Cuit.isValid(cuitText) ? 'Dígito verificador inválido' : null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        _paymentSelector(settings),
        if (!wide) ...[_imagePanel(), const SizedBox(height: 16)],
        if (_isDraft && _doubtCount > 0)
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.doubt(context),
              border: Border.all(color: AppTheme.doubtBorder(context)),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: AppTheme.doubtBorder(context)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _doubtCount == 1
                        ? 'Hay 1 dato resaltado para revisar.'
                        : 'Hay $_doubtCount datos resaltados para revisar.',
                  ),
                ),
              ],
            ),
          ),
        // Fecha y hora
        Row(
          children: [
            Expanded(
              child: TextField(
                readOnly: true,
                controller: TextEditingController(text: fmt.date(_date)),
                decoration: _decoration(
                  ReceiptField.date,
                  errorText: dateError,
                ).copyWith(prefixIcon: const Icon(Icons.event_outlined)),
                onTap: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: _date ?? DateTime.now(),
                    firstDate: DateTime(2000),
                    lastDate: DateTime.now().add(const Duration(days: 366)),
                  );
                  if (d != null) {
                    setState(() => _date = d);
                    _markEdited(ReceiptField.date);
                  }
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                readOnly: true,
                controller: TextEditingController(text: fmt.time(_time)),
                decoration: _decoration(ReceiptField.time).copyWith(prefixIcon: const Icon(Icons.schedule)),
                onTap: () async {
                  final cur = Formatters.parseTime(_time);
                  final tod = await showTimePicker(
                    context: context,
                    initialTime: cur == null ? TimeOfDay.now() : TimeOfDay(hour: cur.hour, minute: cur.minute),
                    builder: (ctx, child) => MediaQuery(
                      data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: !settings.timeFormat.contains('a')),
                      child: child!,
                    ),
                  );
                  if (tod != null) {
                    setState(
                      () => _time =
                          '${tod.hour.toString().padLeft(2, '0')}:${tod.minute.toString().padLeft(2, '0')}:${(cur?.second ?? 0).toString().padLeft(2, '0')}',
                    );
                    _markEdited(ReceiptField.time);
                  }
                },
              ),
            ),
          ],
        ),
        gap,
        TextField(
          controller: _merchant,
          textCapitalization: TextCapitalization.words,
          decoration: _decoration(ReceiptField.merchant).copyWith(prefixIcon: const Icon(Icons.storefront_outlined)),
          onChanged: (_) => _markEdited(ReceiptField.merchant),
        ),
        gap,
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: TextField(
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,\-]'))],
                style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                decoration: _decoration(
                  ReceiptField.amount,
                  label: 'Importe total',
                  errorText: amountError,
                ).copyWith(prefixText: '${Formatters.symbolFor(_currency)} '),
                onChanged: (_) => _markEdited(ReceiptField.amount),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: DropdownButtonFormField<String>(
                key: ValueKey('currency$_formVersion'),
                initialValue: kCurrencies.contains(_currency) ? _currency : null,
                isExpanded: true,
                decoration: _decoration(ReceiptField.currency),
                items: [for (final c in kCurrencies) DropdownMenuItem(value: c, child: Text(c))],
                onChanged: (v) {
                  if (v == null) return;
                  setState(() => _currency = v);
                  _markEdited(ReceiptField.currency);
                },
              ),
            ),
          ],
        ),
        gap,
        DropdownButtonFormField<String?>(
          key: ValueKey('category$_formVersion'),
          initialValue: _category,
          isExpanded: true,
          decoration: _decoration(
            ReceiptField.category,
            label: 'Rubro (categoría)',
          ).copyWith(prefixIcon: const Icon(Icons.label_outline)),
          items: items(settings.categories, _category, none: 'Sin rubro'),
          onChanged: (v) {
            setState(() => _category = v);
            _markEdited(ReceiptField.category);
          },
        ),
        gap,
        TextField(
          controller: _cuit,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9\-]'))],
          decoration: _decoration(ReceiptField.cuit).copyWith(
            prefixIcon: const Icon(Icons.badge_outlined),
            hintText: '30-12345678-9',
            helperText: cuitHint,
            helperStyle: cuitHint == null ? null : TextStyle(color: t.colorScheme.error),
          ),
          onChanged: (_) => _markEdited(ReceiptField.cuit),
        ),
        gap,
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                controller: _number,
                decoration: _decoration(ReceiptField.receiptNumber, label: 'Nº comprobante'),
                onChanged: (_) => _markEdited(ReceiptField.receiptNumber),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<String?>(
                key: ValueKey('type$_formVersion'),
                initialValue: _type,
                isExpanded: true,
                decoration: _decoration(ReceiptField.receiptType, label: 'Tipo'),
                items: items(kReceiptTypes, _type),
                onChanged: (v) {
                  setState(() => _type = v);
                  _markEdited(ReceiptField.receiptType);
                },
              ),
            ),
          ],
        ),
        gap,
        TextField(
          controller: _vat,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
          decoration: _decoration(ReceiptField.vat).copyWith(prefixText: '${Formatters.symbolFor(_currency)} '),
          onChanged: (_) => _markEdited(ReceiptField.vat),
        ),
        for (final f in settings.customFields) ...[gap, _customField(f)],
        gap,
        TextField(
          controller: _notes,
          minLines: 2,
          maxLines: 5,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: ReceiptField.notes.label, alignLabelWithHint: true),
        ),
        if ((_draft?.parsed?.rawText ?? _base.rawText ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Texto reconocido'),
            subtitle: const Text('Útil para copiar datos que no se detectaron'),
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: t.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SelectableText(
                  _draft?.parsed?.rawText ?? _base.rawText ?? '',
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _customField(CustomField f) {
    final c = _custom.putIfAbsent(f.id, TextEditingController.new);
    switch (f.type) {
      case CustomFieldType.date:
        final d = DateTime.tryParse(c.text);
        return TextField(
          readOnly: true,
          controller: TextEditingController(text: d == null ? '' : ref.read(formattersProvider).date(d)),
          decoration: InputDecoration(
            labelText: f.name,
            prefixIcon: const Icon(Icons.event_note_outlined),
            suffixIcon: c.text.isEmpty
                ? null
                : IconButton(icon: const Icon(Icons.clear), onPressed: () => setState(() => c.text = '')),
          ),
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: d ?? DateTime.now(),
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
            );
            if (picked != null) {
              setState(
                () => c.text =
                    '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}',
              );
            }
          },
        );
      case CustomFieldType.number:
        return TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,\-]'))],
          decoration: InputDecoration(labelText: f.name, prefixIcon: const Icon(Icons.tag)),
        );
      case CustomFieldType.text:
        return TextField(
          controller: c,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: f.name, prefixIcon: const Icon(Icons.short_text)),
        );
    }
  }
}
