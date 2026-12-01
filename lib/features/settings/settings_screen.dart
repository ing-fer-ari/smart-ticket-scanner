import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../core/providers.dart';
import '../../models/app_settings.dart';
import '../../services/backup/backup_service.dart';
import '../../widgets/common.dart';
import 'columns_screen.dart';
import 'expense_report_screen.dart';
import 'options_list_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _save(WidgetRef ref, AppSettings s) => ref.read(settingsProvider.notifier).save(s);

  Future<T?> _choose<T>(BuildContext context, String title, List<(T, String)> options, T current) {
    return showDialog<T>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(title),
        children: [
          RadioGroup<T>(
            groupValue: current,
            onChanged: (v) => Navigator.pop(ctx, v),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [for (final (value, label) in options) RadioListTile<T>(value: value, title: Text(label))],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final sample = DateTime(2026, 3, 14, 18, 42, 7);
    String dateSample(String f) => '$f  →  ${DateFormat(f, 'es_AR').format(sample)}';
    String timeSample(String f) => '$f  →  ${DateFormat(f, 'es_AR').format(sample)}';
    String sepName(String v) => switch (v) {
      ',' => 'Coma (,)',
      '.' => 'Punto (.)',
      ';' => 'Punto y coma (;)',
      ' ' => 'Espacio',
      '\t' => 'Tabulación',
      _ => 'Ninguno',
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Configuración')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          const SectionTitle('Planillas Excel y CSV'),
          ListTile(
            leading: const Icon(Icons.request_quote_outlined),
            title: const Text('Informe de gastos (CSV)'),
            subtitle: Text(
              s.report.hasEmployeeData
                  ? '${s.report.employeeName} · columnas por categoría'
                  : 'Completá tus datos de empleado',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ExpenseReportScreen())),
          ),
          ListTile(
            leading: const Icon(Icons.view_column_outlined),
            title: const Text('Columnas y campos personalizados'),
            subtitle: Text(
              '${s.columns.where((c) => c.enabled).length} columnas activas · ${s.customFields.length} campos propios',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ColumnsScreen())),
          ),
          ListTile(
            leading: const Icon(Icons.label_outline),
            title: const Text('Categorías'),
            subtitle: Text('${s.categories.length} categorías'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => OptionsListScreen(
                  title: 'Categorías',
                  itemLabel: 'categoría',
                  initial: s.categories,
                  defaults: kDefaultCategories,
                  onChanged: (l) => _save(ref, ref.read(settingsProvider).copyWith(categories: l)),
                ),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.payments_outlined),
            title: const Text('Métodos de pago'),
            subtitle: Text('${s.paymentMethods.length} métodos'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => OptionsListScreen(
                  title: 'Métodos de pago',
                  itemLabel: 'opción',
                  initial: s.paymentMethods,
                  defaults: kDefaultPaymentMethods,
                  onChanged: (l) => _save(ref, ref.read(settingsProvider).copyWith(paymentMethods: l)),
                ),
              ),
            ),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.summarize_outlined),
            title: const Text('Hoja de resumen mensual en Excel'),
            value: s.includeMonthlySummary,
            onChanged: (v) => _save(ref, s.copyWith(includeMonthlySummary: v)),
          ),
          const SectionTitle('Formatos regionales'),
          ListTile(
            leading: const Icon(Icons.event_outlined),
            title: const Text('Formato de fecha'),
            subtitle: Text(dateSample(s.dateFormat)),
            onTap: () async {
              final v = await _choose(context, 'Formato de fecha', [
                for (final f in kDateFormats) (f, dateSample(f)),
              ], s.dateFormat);
              if (v != null) await _save(ref, s.copyWith(dateFormat: v));
            },
          ),
          ListTile(
            leading: const Icon(Icons.schedule),
            title: const Text('Formato de hora'),
            subtitle: Text(timeSample(s.timeFormat)),
            onTap: () async {
              final v = await _choose(context, 'Formato de hora', [
                for (final f in kTimeFormats) (f, timeSample(f)),
              ], s.timeFormat);
              if (v != null) await _save(ref, s.copyWith(timeFormat: v));
            },
          ),
          ListTile(
            leading: const Icon(Icons.pin_outlined),
            title: const Text('Separador decimal'),
            subtitle: Text(
              '${sepName(s.decimalSeparator)} · ejemplo ${Formatters.formatNumber(15250.5, decimalSeparator: s.decimalSeparator, thousandsSeparator: s.thousandsSeparator)}',
            ),
            onTap: () async {
              final v = await _choose(context, 'Separador decimal', [
                (',', sepName(',')),
                ('.', sepName('.')),
              ], s.decimalSeparator);
              if (v == null) return;
              // Evita que decimal y miles sean iguales.
              var thousands = s.thousandsSeparator;
              if (thousands == v) thousands = v == ',' ? '.' : ',';
              await _save(ref, s.copyWith(decimalSeparator: v, thousandsSeparator: thousands));
            },
          ),
          ListTile(
            leading: const Icon(Icons.more_horiz),
            title: const Text('Separador de miles'),
            subtitle: Text(sepName(s.thousandsSeparator)),
            onTap: () async {
              final opts = [
                '.',
                ',',
                ' ',
                '',
              ].where((o) => o != s.decimalSeparator).map((o) => (o, sepName(o))).toList();
              final v = await _choose(context, 'Separador de miles', opts, s.thousandsSeparator);
              if (v != null) await _save(ref, s.copyWith(thousandsSeparator: v));
            },
          ),
          ListTile(
            leading: const Icon(Icons.currency_exchange),
            title: const Text('Moneda predeterminada'),
            subtitle: Text(s.defaultCurrency),
            onTap: () async {
              final v = await _choose(context, 'Moneda predeterminada', [
                for (final c in kCurrencies) (c, c),
              ], s.defaultCurrency);
              if (v != null) await _save(ref, s.copyWith(defaultCurrency: v));
            },
          ),
          ListTile(
            leading: const Icon(Icons.table_rows_outlined),
            title: const Text('Separador CSV'),
            subtitle: Text(sepName(s.csvSeparator)),
            onTap: () async {
              final v = await _choose(context, 'Separador CSV', [
                (';', '${sepName(';')} — recomendado con decimal coma'),
                (',', sepName(',')),
                ('\t', sepName('\t')),
              ], s.csvSeparator);
              if (v != null) await _save(ref, s.copyWith(csvSeparator: v));
            },
          ),
          SwitchListTile(
            secondary: const Icon(Icons.text_fields),
            title: const Text('CSV compatible con Excel (UTF-8 con BOM)'),
            subtitle: const Text('Excel muestra bien acentos y la ñ'),
            value: s.csvBom,
            onChanged: (v) => _save(ref, s.copyWith(csvBom: v)),
          ),
          const SectionTitle('Reconocimiento'),
          ListTile(
            leading: const Icon(Icons.rule),
            title: const Text('Umbral de datos dudosos'),
            subtitle: Text('Se resaltan los campos con confianza menor al ${(s.confidenceThreshold * 100).round()} %'),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Slider(
              value: s.confidenceThreshold,
              min: 0.5,
              max: 0.95,
              divisions: 9,
              label: '${(s.confidenceThreshold * 100).round()} %',
              onChanged: (v) => _save(ref, s.copyWith(confidenceThreshold: v)),
            ),
          ),
          const SectionTitle('Datos y privacidad'),
          const _DataSection(),
          const SectionTitle('Acerca de'),
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('Smart Ticket Scanner 1.0.0'),
            subtitle: Text(
              'El reconocimiento de texto funciona sin conexión con el motor local del dispositivo. '
              'Ninguna imagen ni dato se envía a servidores externos.',
            ),
          ),
        ],
      ),
    );
  }
}

class _DataSection extends ConsumerWidget {
  const _DataSection();

  Future<void> _backup(BuildContext context, WidgetRef ref, {required bool share}) async {
    try {
      final file = await runWithProgress(
        context,
        'Creando copia de seguridad…',
        () => ref.read(backupServiceProvider).create(),
      );
      final out = ref.read(fileOutputProvider);
      final name = file.name;
      if (share) {
        await out.share(
          bytes: file.bytes,
          fileName: name,
          mimeType: 'application/zip',
          subject: 'Copia de seguridad Smart Ticket',
        );
      } else {
        final ok = await out.saveAs(bytes: file.bytes, fileName: name, mimeType: 'application/zip');
        if (ok && context.mounted) showSnack(context, 'Copia guardada: $name');
      }
    } catch (e) {
      if (context.mounted) showSnack(context, 'No se pudo crear la copia: $e', error: true);
    }
  }

  Future<void> _restore(BuildContext context, WidgetRef ref) async {
    final svc = ref.read(backupServiceProvider);
    final zip = await ref.read(fileOutputProvider).pickBackupFile();
    if (zip == null || !context.mounted) return;
    try {
      final info = await svc.inspect(zip);
      if (!context.mounted) return;
      final fmt = ref.read(formattersProvider);
      final mode = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Restaurar copia de seguridad'),
          content: Text(
            'Copia del ${info.createdAt == null ? 'fecha desconocida' : fmt.date(info.createdAt)} '
            'con ${info.receipts} comprobantes y ${info.images} imágenes.\n\n'
            '"Combinar" agrega o actualiza comprobantes. "Reemplazar" borra los datos actuales primero.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            TextButton(onPressed: () => Navigator.pop(ctx, 'merge'), child: const Text('Combinar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, 'replace'), child: const Text('Reemplazar')),
          ],
        ),
      );
      if (mode == null || !context.mounted) return;
      if (mode == 'replace') {
        final ok = await confirmDialog(
          context,
          title: '¿Reemplazar todo?',
          message: 'Se borrarán todos los comprobantes y fotos actuales antes de restaurar.',
          confirm: 'Reemplazar',
          destructive: true,
        );
        if (!ok || !context.mounted) return;
      }
      final r = await runWithProgress(context, 'Restaurando…', () => svc.restore(zip, replace: mode == 'replace'));
      await ref.read(settingsProvider.notifier).reload();
      ref.read(dataRevisionProvider.notifier).bump();
      if (context.mounted) showSnack(context, 'Restaurados ${r.receipts} comprobantes y ${r.images} imágenes.');
    } on BackupException catch (e) {
      if (context.mounted) showSnack(context, e.message, error: true);
    } catch (e) {
      if (context.mounted) showSnack(context, 'No se pudo restaurar: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      children: [
        ListTile(
          leading: const Icon(Icons.backup_outlined),
          title: const Text('Crear copia de seguridad'),
          subtitle: const Text('Archivo .zip con comprobantes, fotos y configuración'),
          onTap: () => showModalBottomSheet<void>(
            context: context,
            showDragHandle: true,
            builder: (ctx) => SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: const Icon(Icons.save_alt),
                    title: const Text('Guardar en el dispositivo'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _backup(context, ref, share: false);
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.ios_share),
                    title: const Text('Compartir / enviar a otra app'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _backup(context, ref, share: true);
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.settings_backup_restore),
          title: const Text('Restaurar copia de seguridad'),
          onTap: () => _restore(context, ref),
        ),
        ListTile(
          leading: const Icon(Icons.cleaning_services_outlined),
          title: const Text('Limpiar imágenes huérfanas'),
          subtitle: const Text('Borra archivos que ya no pertenecen a ningún comprobante'),
          onTap: () async {
            final n = await ref.read(receiptServiceProvider).cleanOrphanImages();
            if (context.mounted) {
              showSnack(context, n == 0 ? 'No había imágenes huérfanas.' : 'Se borraron $n imágenes.');
            }
          },
        ),
        ListTile(
          leading: const Icon(Icons.hide_image_outlined),
          title: const Text('Eliminar todas las fotografías'),
          subtitle: const Text('Conserva los datos de los comprobantes'),
          onTap: () async {
            final ok = await confirmDialog(
              context,
              title: 'Eliminar fotografías',
              message: 'Se borrarán todas las fotos guardadas. Los datos se conservan. No se puede deshacer.',
              confirm: 'Eliminar',
              destructive: true,
            );
            if (!ok) return;
            final n = await ref.read(receiptServiceProvider).deleteAllPhotos();
            ref.read(dataRevisionProvider.notifier).bump();
            if (context.mounted) showSnack(context, 'Se eliminaron $n archivos de imagen.');
          },
        ),
        ListTile(
          leading: Icon(Icons.delete_forever_outlined, color: Theme.of(context).colorScheme.error),
          title: Text('Eliminar todos los comprobantes', style: TextStyle(color: Theme.of(context).colorScheme.error)),
          subtitle: const Text('Borra datos y fotos. La configuración se conserva.'),
          onTap: () async {
            final count = await ref.read(receiptRepositoryProvider).count();
            if (!context.mounted) return;
            final ok = await confirmDialog(
              context,
              title: 'Eliminar todo',
              message:
                  'Se eliminarán $count comprobantes y sus fotos. Esta acción no se puede deshacer. '
                  'Te recomendamos crear una copia de seguridad antes.',
              confirm: 'Eliminar todo',
              destructive: true,
            );
            if (!ok) return;
            await ref.read(receiptServiceProvider).deleteAll();
            ref.read(dataRevisionProvider.notifier).bump();
            if (context.mounted) showSnack(context, 'Se eliminaron todos los comprobantes.');
          },
        ),
        if (!kIsWeb)
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: const Text('Permisos de la app'),
            subtitle: const Text('Cámara: sólo para fotografiar comprobantes. Galería: selector del sistema.'),
            trailing: const Icon(Icons.open_in_new),
            onTap: () => ref.read(permissionServiceProvider).openSystemSettings(),
          ),
      ],
    );
  }
}
