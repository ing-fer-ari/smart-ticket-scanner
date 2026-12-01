import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

/// SQLite (WebAssembly) en la misma página, con los datos en IndexedDB. Sin worker compartido:
/// funciona igual en Safari del iPhone y en navegadores embebidos, y el volumen de datos es chico.
DatabaseFactory appDatabaseFactory() => databaseFactoryFfiWebNoWebWorker;
