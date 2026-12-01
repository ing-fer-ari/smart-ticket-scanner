import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_ticket_scanner/core/providers.dart';
import 'package:smart_ticket_scanner/features/export/report_preview_screen.dart';
import 'package:smart_ticket_scanner/models/app_settings.dart';
import 'package:smart_ticket_scanner/models/expense_report_settings.dart';
import 'package:smart_ticket_scanner/models/receipt.dart';

void main() {
  setUpAll(() => initializeDateFormatting('es_AR'));

  testWidgets('la revisión muestra avisos y permite corregir una celda', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    final settings = AppSettings.defaults().copyWith(
      report: const ExpenseReportSettings(employeeName: 'Juan Pérez', cuil: '20-12345678-6', returnNumber: '26'),
    );
    final d = DateTime(2026, 6, 10);
    final receipts = [
      Receipt(id: '1', date: d, merchant: 'Doña Salta', amountCents: 86400, createdAt: d, updatedAt: d),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [initialSettingsProvider.overrideWithValue(settings)],
        // El efecto "sparkle" usa un shader que el entorno de pruebas no ejecuta.
        child: MaterialApp(
          theme: ThemeData(splashFactory: InkRipple.splashFactory),
          home: ReportPreviewScreen(receipts: receipts),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('_JUN_2026_GASTOS.csv'.substring(1)), findsOneWidget);
    expect(find.text('2 cosas para revisar'), findsOneWidget);
    expect(find.text('Sin medio de pago (Moneda)'), findsOneWidget);
    expect(find.text('Doña Salta'), findsWidgets); // sin rubro: item y observaciones con el comercio

    await tester.tap(find.text('Sin medio de pago (Moneda)'));
    await tester.pumpAndSettle();
    expect(find.text('Celda I12 · Moneda'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'TC CORPO');
    await tester.tap(find.text('Aplicar'));
    await tester.pumpAndSettle();

    expect(find.text('1 cosa para revisar (de 2)'), findsOneWidget);
    expect(find.byTooltip('Deshacer cambios'), findsOneWidget);
    expect(find.text('Guardar'), findsOneWidget);
    expect(find.text('Compartir'), findsOneWidget);
  });
}
