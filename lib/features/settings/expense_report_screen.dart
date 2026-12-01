import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../models/expense_report_settings.dart';
import '../../widgets/brand_logo.dart';
import '../../widgets/common.dart';

/// Datos del empleado y asignación de categorías a las columnas del informe de gastos.
class ExpenseReportScreen extends ConsumerStatefulWidget {
  const ExpenseReportScreen({super.key});

  @override
  ConsumerState<ExpenseReportScreen> createState() => _ExpenseReportScreenState();
}

class _ExpenseReportScreenState extends ConsumerState<ExpenseReportScreen> {
  late final ExpenseReportSettings _initial = ref.read(settingsProvider).report;
  late final _name = TextEditingController(text: _initial.employeeName);
  late final _position = TextEditingController(text: _initial.position);
  late final _cuil = TextEditingController(text: _initial.cuil);
  late final _department = TextEditingController(text: _initial.department);
  late final _supervisor = TextEditingController(text: _initial.supervisor);
  late final _employeeNumber = TextEditingController(text: _initial.employeeNumber);
  late final _returnNumber = TextEditingController(text: _initial.returnNumber);
  late final _prefix = TextEditingController(text: _initial.filePrefix);
  Timer? _debounce;

  List<TextEditingController> get _all => [
    _name,
    _position,
    _cuil,
    _department,
    _supervisor,
    _employeeNumber,
    _returnNumber,
    _prefix,
  ];

  ExpenseReportSettings _fromFields(ExpenseReportSettings base) => base.copyWith(
    employeeName: _name.text.trim(),
    position: _position.text.trim(),
    cuil: _cuil.text.trim(),
    department: _department.text.trim(),
    supervisor: _supervisor.text.trim(),
    employeeNumber: _employeeNumber.text.trim(),
    returnNumber: _returnNumber.text.trim(),
    filePrefix: _prefix.text.trim(),
  );

  Future<void> _save({ExpenseReportSettings Function(ExpenseReportSettings)? change}) {
    final s = ref.read(settingsProvider);
    var r = _fromFields(s.report);
    if (change != null) r = change(r);
    return ref.read(settingsProvider.notifier).save(s.copyWith(report: r));
  }

  void _scheduleSave() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), _save);
  }

  /// Guarda lo último escrito si todavía no se guardó (al salir de la pantalla).
  void _flush() {
    if (_debounce?.isActive ?? false) {
      _debounce!.cancel();
      _save();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    for (final c in _all) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _field(TextEditingController c, String label, {String? hint, TextInputType? keyboard}) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
    child: TextField(
      controller: c,
      keyboardType: keyboard,
      textCapitalization: keyboard == null ? TextCapitalization.words : TextCapitalization.none,
      decoration: InputDecoration(labelText: label, hintText: hint, border: const OutlineInputBorder()),
      onChanged: (_) => _scheduleSave(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final t = Theme.of(context);
    return PopScope(
      onPopInvokedWithResult: (_, _) => _flush(),
      child: Scaffold(
        appBar: AppBar(title: const Text('Informe de gastos')),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Center(child: BrandLogo(height: 44)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                'Estos datos completan el encabezado de la planilla "viático y acomodación" que se exporta como CSV.',
                style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
              ),
            ),
            const SectionTitle('Empleado'),
            _field(_name, 'Nombre'),
            _field(_position, 'Posición', hint: 'Ej.: FSE'),
            _field(_cuil, 'No. CUIL', hint: '20-12345678-9', keyboard: TextInputType.text),
            _field(_department, 'Departamento'),
            _field(_supervisor, 'Superior'),
            _field(_employeeNumber, 'No. empleado', keyboard: TextInputType.number),
            const SectionTitle('Informe'),
            _field(_returnNumber, 'No. de devolución', keyboard: TextInputType.number),
            _field(
              _prefix,
              'Prefijo del archivo',
              hint: 'Ej.: AJF → AJF_JUN_2026_GASTOS.csv',
              keyboard: TextInputType.text,
            ),
            const SectionTitle('Columna de cada categoría'),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                'Dónde se marca la "x" de cada comprobante según su categoría.',
                style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
              ),
            ),
            for (final cat in s.categories)
              ListTile(
                title: Text(cat),
                trailing: DropdownButton<ExpenseColumn>(
                  value: s.report.columnFor(cat),
                  underline: const SizedBox.shrink(),
                  items: [for (final col in ExpenseColumn.values) DropdownMenuItem(value: col, child: Text(col.label))],
                  onChanged: (col) {
                    if (col == null) return;
                    _save(change: (r) => r.copyWith(categoryColumns: {...r.categoryColumns, cat: col.key}));
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
