import 'package:flutter/foundation.dart';
import 'package:idb_shim/sdb.dart';
import 'package:idb_sqflite/sdb_sqflite.dart' show sdbFactoryFromSqflite;
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sdb_exp1_common/sdb_exp1_common.dart';
import 'package:sembast/sembast_io.dart' show databaseFactoryIo;
import 'package:sembast_web/sembast_web.dart' show databaseFactoryWeb;
import 'package:sqflite/sqflite.dart' show databaseFactorySqflitePlugin;
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart'
    show databaseFactoryFfiWeb;
import 'package:sqflite_ffi/sqflite_ffi.dart' show sqfliteDatabaseFactoryFfi;
import 'package:tekartik_flutter_todo_scenario_app/todo_app.dart';
import 'package:tekartik_sdb_sembast/sdb_sembast.dart';

/// A database file of the app, in its own folder of the application
/// support directory: every implementation has its own.
Future<String> _dbFile(String folder) async {
  var dir = await getApplicationSupportDirectory();
  return join(dir.path, folder, exp1DbName);
}

/// The factories of idb_shim itself: IndexedDB on the web
/// (`sdbFactoryWeb`), a sembast file elsewhere (`sdbFactoryIo`).
///
/// On the web the store listens to the streams of sdb, which also emit for
/// the changes of the other tabs.
Future<TodoAppSetup> exp1IdbSetup(String variant) async {
  if (kIsWeb) {
    return TodoAppSetup(
      variant: variant,
      implementation: 'idb_shim sdbFactoryWeb (IndexedDB)',
      store: SdbTodoStore(sdbFactoryWeb, watch: true),
    );
  }
  return TodoAppSetup(
    variant: variant,
    implementation: 'idb_shim sdbFactoryIo (sembast file)',
    store: SdbTodoStore(sdbFactoryIo, name: await _dbFile('sdb_io')),
  );
}

/// SQLite through idb_sqflite: the sqflite plugin on Android, iOS and
/// macOS, sqflite_ffi on Linux and Windows, sqflite_common_ffi_web (wasm in
/// a shared worker) on the web.
Future<TodoAppSetup> exp1SqfliteSetup(String variant) async {
  if (kIsWeb) {
    return TodoAppSetup(
      variant: variant,
      implementation: 'idb_sqflite on sqflite_common_ffi_web (wasm, worker)',
      store: SdbTodoStore(sdbFactoryFromSqflite(databaseFactoryFfiWeb)),
    );
  }
  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
    case TargetPlatform.iOS:
    case TargetPlatform.macOS:
      return TodoAppSetup(
        variant: variant,
        implementation: 'idb_sqflite on the sqflite plugin',
        store: SdbTodoStore(
          sdbFactoryFromSqflite(databaseFactorySqflitePlugin),
        ),
      );
    case TargetPlatform.linux:
    case TargetPlatform.windows:
    case TargetPlatform.fuchsia:
      // The default databases path of sqflite_ffi is in the current
      // directory.
      var factory = sqfliteDatabaseFactoryFfi;
      var supportDir = await getApplicationSupportDirectory();
      await factory.setDatabasesPath(join(supportDir.path, 'sdb_sqflite'));
      return TodoAppSetup(
        variant: variant,
        implementation: 'idb_sqflite on sqflite_ffi (sqlite3 bundled)',
        store: SdbTodoStore(sdbFactoryFromSqflite(factory)),
      );
  }
}

/// sdb without IndexedDB, on sembast (sdb_sembast, experimental): sembast_web
/// on the web, a sembast file elsewhere.
Future<TodoAppSetup> exp1SembastSetup(String variant) async {
  if (kIsWeb) {
    return TodoAppSetup(
      variant: variant,
      implementation: 'sdb_sembast on sembast_web (IndexedDB)',
      store: SdbTodoStore(sdbFactorySembastFrom(databaseFactoryWeb)),
    );
  }
  return TodoAppSetup(
    variant: variant,
    implementation: 'sdb_sembast on sembast io (file)',
    store: SdbTodoStore(
      sdbFactorySembastFrom(databaseFactoryIo),
      name: await _dbFile('sdb_sembast'),
    ),
  );
}
