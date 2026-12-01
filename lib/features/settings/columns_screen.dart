import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/providers.dart';
import '../../models/app_settings.dart';
import '../../models/receipt_field.dart';
import '../../widgets/common.dart';

/// Configuración de columnas de la planilla: crear, eliminar, renombrar,
/// reordenar, activar/desactivar y campos personalizados.
class ColumnsScreen extends ConsumerWidget {
  const ColumnsScreen({super.key});

  static const _uuid = Uuid();

  String _sourceLabel(AppSettings s, SheetColumn c) {
    final f = c.field;
    if (f != null) return 'Campo: ${f.label}';
    final cf = s.customFieldById(c.customFieldId ?? '');
    return cf == null ? 'Campo eliminado' : 'Campo personalizado: ${cf.name} (${cf.type.label.toLowerCase()})';
  }

  Future<void> _save(WidgetRef ref, AppSettings s) => ref.read(settingsProvider.notifier).save(s);

  Future<void> _rename(BuildContext context, WidgetRef ref, AppSettings s, SheetColumn c) async {
    final name = await textInputDialog(context, title: 'Nombre de la columna', initial: c.header, label: 'Encabezado');
    if (name == null || name.isEmpty) return;
    await _save(ref, s.copyWith(columns: [for (final x in s.columns) x.id == c.id ? x.copyWith(header: name) : x]));
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, AppSettings s, SheetColumn c) async {
    final ok = await confirmDialog(
      context,
      title: 'Eliminar columna',
      message: 'La columna "${c.header}" dejará de exportarse. Los datos guardados no se borran.',
      confirm: 'Eliminar',
      destructive: true,
    );
    if (!ok) return;
    await _save(ref, s.copyWith(columns: s.columns.where((x) => x.id != c.id).toList()));
  }

  Future<void> _add(BuildContext context, WidgetRef ref, AppSettings s) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(
              title: Text('Agregar columna', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
            ListTile(
              leading: const Icon(Icons.add_box_outlined),
              title: const Text('Nuevo campo personalizado'),
              subtitle: const Text('Texto, número o fecha que completás al revisar'),
              onTap: () => Navigator.pop(ctx, 'new'),
            ),
            const Divider(),
            for (final f in ReceiptField.values)
              ListTile(
                leading: const Icon(Icons.view_column_outlined),
                title: Text(f.label),
                subtitle: s.columns.any((c) => c.field == f) ? const Text('Ya está en la planilla') : null,
                onTap: () => Navigator.pop(ctx, 'field:${f.key}'),
              ),
            for (final cf in s.customFields)
              ListTile(
                leading: const Icon(Icons.dashboard_customize_outlined),
                title: Text(cf.name),
                subtitle: Text('Campo personalizado (${cf.type.label.toLowerCase()})'),
                onTap: () => Navigator.pop(ctx, 'custom:${cf.id}'),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !context.mounted) return;
    if (choice == 'new') {
      final f = await _editCustomField(context);
      if (f == null) return;
      await _save(
        ref,
        s.copyWith(
          customFields: [...s.customFields, f],
          columns: [
            ...s.columns,
            SheetColumn(id: 'col_${_uuid.v4()}', header: f.name, source: 'custom:${f.id}'),
          ],
        ),
      );
      return;
    }
    final header = choice.startsWith('field:')
        ? ReceiptField.fromKey(choice.substring(6))!.label
        : s.customFieldById(choice.substring(7))!.name;
    await _save(
      ref,
      s.copyWith(
        columns: [
          ...s.columns,
          SheetColumn(id: 'col_${_uuid.v4()}', header: header, source: choice),
        ],
      ),
    );
  }

  static Future<CustomField?> _editCustomField(BuildContext context, [CustomField? existing]) async {
    final name = TextEditingController(text: existing?.name ?? '');
    var type = existing?.type ?? CustomFieldType.text;
    final r = await showDialog<CustomField>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(existing == null ? 'Nuevo campo personalizado' : 'Editar campo'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Nombre', hintText: 'Ej.: Centro de costo, Proyecto'),
              ),
              const SizedBox(height: 16),
              SegmentedButton<CustomFieldType>(
                segments: [for (final t in CustomFieldType.values) ButtonSegment(value: t, label: Text(t.label))],
                selected: {type},
                onSelectionChanged: (v) => setState(() => type = v.first),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () {
                if (name.text.trim().isEmpty) return;
                Navigator.pop(
                  ctx,
                  existing?.copyWith(name: name.text.trim(), type: type) ??
                      CustomField(id: _uuid.v4(), name: name.text.trim(), type: type),
                );
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    return r;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Planilla'),
          actions: [
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'reset') {
                  final ok = await confirmDialog(
                    context,
                    title: 'Restablecer columnas',
                    message: 'Las columnas vuelven a la configuración inicial. Los campos personalizados se conservan.',
                    confirm: 'Restablecer',
                  );
                  if (ok) await _save(ref, s.copyWith(columns: AppSettings.defaultColumns()));
                }
              },
              itemBuilder: (_) => const [PopupMenuItem(value: 'reset', child: Text('Restablecer columnas'))],
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Columnas'),
              Tab(text: 'Campos personalizados'),
            ],
          ),
        ),
        floatingActionButton: Builder(
          builder: (ctx) => FloatingActionButton.extended(
            onPressed: () async {
              if (DefaultTabController.of(ctx).index == 0) {
                await _add(context, ref, s);
              } else {
                final f = await _editCustomField(context);
                if (f != null) await _save(ref, s.copyWith(customFields: [...s.customFields, f]));
              }
            },
            icon: const Icon(Icons.add),
            label: const Text('Agregar'),
          ),
        ),
        body: TabBarView(
          children: [
            ReorderableListView.builder(
              padding: const EdgeInsets.only(bottom: 96, top: 8),
              itemCount: s.columns.length,
              onReorderItem: (oldIndex, newIndex) {
                final cols = [...s.columns];
                cols.insert(newIndex, cols.removeAt(oldIndex));
                _save(ref, s.copyWith(columns: cols));
              },
              itemBuilder: (context, i) {
                final c = s.columns[i];
                return ListTile(
                  key: ValueKey(c.id),
                  leading: Switch(
                    value: c.enabled,
                    onChanged: (v) => _save(
                      ref,
                      s.copyWith(columns: [for (final x in s.columns) x.id == c.id ? x.copyWith(enabled: v) : x]),
                    ),
                  ),
                  title: Text(c.header, style: TextStyle(color: c.enabled ? null : Theme.of(context).disabledColor)),
                  subtitle: Text(_sourceLabel(s, c)),
                  onTap: () => _rename(context, ref, s, c),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Eliminar',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _delete(context, ref, s, c),
                      ),
                      ReorderableDragStartListener(index: i, child: const Icon(Icons.drag_handle)),
                    ],
                  ),
                );
              },
            ),
            s.customFields.isEmpty
                ? const EmptyState(
                    icon: Icons.dashboard_customize_outlined,
                    title: 'Sin campos personalizados',
                    message:
                        'Creá campos propios (por ejemplo "Proyecto" o "Reintegrable") para completarlos al revisar y exportarlos.',
                  )
                : ListView(
                    padding: const EdgeInsets.only(bottom: 96),
                    children: [
                      for (final f in s.customFields)
                        ListTile(
                          leading: Icon(switch (f.type) {
                            CustomFieldType.text => Icons.short_text,
                            CustomFieldType.number => Icons.tag,
                            CustomFieldType.date => Icons.event_note_outlined,
                          }),
                          title: Text(f.name),
                          subtitle: Text(f.type.label),
                          onTap: () async {
                            final edited = await _editCustomField(context, f);
                            if (edited != null) {
                              await _save(
                                ref,
                                s.copyWith(customFields: [for (final x in s.customFields) x.id == f.id ? edited : x]),
                              );
                            }
                          },
                          trailing: IconButton(
                            tooltip: 'Eliminar',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () async {
                              final ok = await confirmDialog(
                                context,
                                title: 'Eliminar campo',
                                message:
                                    'Se eliminará "${f.name}" y sus columnas. Los valores ya cargados dejarán de mostrarse.',
                                confirm: 'Eliminar',
                                destructive: true,
                              );
                              if (!ok) return;
                              await _save(
                                ref,
                                s.copyWith(
                                  customFields: s.customFields.where((x) => x.id != f.id).toList(),
                                  columns: s.columns.where((c) => c.customFieldId != f.id).toList(),
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
          ],
        ),
      ),
    );
  }
}
