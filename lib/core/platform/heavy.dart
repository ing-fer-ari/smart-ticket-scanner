import 'heavy_io.dart' if (dart.library.js_interop) 'heavy_web.dart' as impl;

/// Ejecuta un cálculo pesado sin trabar la interfaz: en el teléfono corre en otro isolate;
/// en el navegador (que no tiene isolates) corre después de dejar dibujar la pantalla.
Future<T> runHeavy<T>(T Function() task) => impl.runHeavy(task);
