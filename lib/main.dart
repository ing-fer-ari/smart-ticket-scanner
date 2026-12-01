import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/providers.dart';
import 'core/theme.dart';
import 'database/app_database.dart';
import 'repositories/settings_repository.dart';
import 'services/storage/image_storage.dart';
import 'services/storage/vfs.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Intl.defaultLocale = 'es_AR';
  await initializeDateFormatting('es_AR');

  final ProviderScope app;
  try {
    final db = await AppDatabase.open();
    await Vfs.open();
    final storage = await ImageStorage.create();
    // Los borradores y exportaciones de sesiones anteriores se descartan.
    await storage.clearDrafts();
    await storage.clearExports();
    final settings = await SettingsRepository(db).load();
    app = ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        imageStorageProvider.overrideWithValue(storage),
        initialSettingsProvider.overrideWithValue(settings),
      ],
      child: const SmartTicketApp(),
    );
  } catch (e, st) {
    debugPrint('No se pudo iniciar: $e\n$st');
    runApp(_StartupError('$e'));
    return;
  }
  runApp(app);
}

/// Pantalla en lugar de una página en blanco si no se puede abrir la base de datos.
class _StartupError extends StatelessWidget {
  const _StartupError(this.message);
  final String message;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.error_outline, size: 48),
                const SizedBox(height: 12),
                const Text(
                  'No se pudo iniciar Smart Ticket',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                const Text(
                  'No se pudo abrir el almacenamiento de datos del dispositivo. En el navegador, '
                  'revisá que no esté en modo privado y volvé a cargar la página.',
                ),
                const SizedBox(height: 16),
                SelectableText(message, style: const TextStyle(fontSize: 12)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
