# Smart Ticket Scanner

![altona Diagnostics](assets/images/altona_logo.png)

Aplicación Flutter (Android + iOS, un único código) para escanear tickets, facturas y comprobantes argentinos,
reconocer sus datos **sin conexión**, revisarlos, guardarlos en SQLite y exportarlos a Excel o CSV.

## Funciones

| Área | Qué hace |
|---|---|
| Escaneo | Cámara con guía y flash, importación desde galería, detección automática de bordes, recorte con 4 esquinas y corrección de perspectiva, rotación manual y automática, escala de grises, reducción de ruido, contraste y enfoque. |
| OCR | Google ML Kit en el dispositivo + motor de reglas para comprobantes argentinos: fecha, hora, **total** (distingue subtotal, IVA, descuentos, efectivo/vuelto, propina, cuotas, litros), moneda, comercio, CUIT (con dígito verificador), Nº y tipo de comprobante (A/B/C, tique, NC, códigos AFIP), IVA y método de pago. Confianza por campo. |
| Revisión | Imagen procesada/original con zoom + formulario editable; los datos dudosos se resaltan; volver a recortar y releer; detección de duplicados; GUARDAR / CANCELAR. |
| Escaneo múltiple | Fotos consecutivas procesadas en cola, registros provisionales, revisión individual, guardado en conjunto (los dudosos y posibles duplicados no se guardan solos), exportación de los seleccionados. |
| Historial | Búsqueda y filtros por fecha, mes, comercio, categoría, importe, método de pago y moneda; selección múltiple para exportar o eliminar. |
| Estadísticas | Total, cantidad, promedio, mes actual, evolución mensual, gastos por categoría y por comercio. |
| Planillas | Columnas configurables (crear, eliminar, renombrar, reordenar, activar), campos personalizados (texto/número/fecha), categorías y métodos de pago editables, formatos de fecha/hora, separadores decimal, de miles y CSV. |
| Exportación | XLSX (encabezados, importes y fechas nativos, filtros, ancho automático, fila fija, hoja de resumen mensual). CSV con el formato del **informe de gastos "viático y acomodación"** (mismas celdas que la planilla de la empresa: datos del empleado, período, No. de devolución, "x" por columna acomodación / viático-Km / comida / otro, moneda, pesos, totales y firmas; archivo `AJF_JUN_2026_GASTOS.csv`) o como tabla por columnas (coma o punto y coma, UTF-8 con BOM, decimal configurable). Guardar con el selector nativo o compartir. |
| Datos | Copia de seguridad .zip, restauración (combinar o reemplazar), borrar fotos, borrar registros, limpiar imágenes huérfanas. Todo local. |

## Documentación

* [Arquitectura, estrategia OCR y dependencias](docs/ARQUITECTURA.md)
* [Compilación Android/iOS, firma y distribución](docs/COMPILACION.md)

## Desarrollo

```powershell
flutter pub get
flutter analyze
flutter test
flutter run
```
