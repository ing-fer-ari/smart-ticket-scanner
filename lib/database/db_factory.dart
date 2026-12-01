import 'package:sqflite_common/sqlite_api.dart';

import 'db_factory_io.dart' if (dart.library.js_interop) 'db_factory_web.dart' as impl;

/// Motor de base de datos según la plataforma: `sqflite` en el teléfono y SQLite compilado a
/// WebAssembly (guardado en IndexedDB) en el navegador.
DatabaseFactory appDatabaseFactory() => impl.appDatabaseFactory();
