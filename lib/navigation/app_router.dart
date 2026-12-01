import 'package:material_ui/material_ui.dart';

import '../features/batch_scanner/batch_screen.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/export/export_screen.dart';
import '../features/history/history_screen.dart';
import '../features/settings/settings_screen.dart';

/// Navegación centralizada de la app.
class AppRouter {
  static Future<T?> push<T>(BuildContext context, Widget page) =>
      Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

  static Future<void> history(BuildContext context) => push(context, const HistoryScreen());
  static Future<void> dashboard(BuildContext context) => push(context, const DashboardScreen());
  static Future<void> export(BuildContext context, {List<String>? receiptIds}) =>
      push(context, ExportScreen(receiptIds: receiptIds));
  static Future<void> settings(BuildContext context) => push(context, const SettingsScreen());
  static Future<void> batch(BuildContext context) => push(context, const BatchScreen());
}
