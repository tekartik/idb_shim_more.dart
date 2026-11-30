/// Scenario tool of the sdb exp1 app: its variants, one per sdb
/// implementation, run by the shared todo scenarios
/// (`tekartik_flutter_todo_scenario`).
library;

import 'package:dev_build/shell.dart';
import 'package:path/path.dart';
import 'package:tekartik_flutter_todo_scenario/todo_scenario.dart';

/// The exp1 folder, found from the current directory or the script.
String get exp1Dir => todoFindDir(join('exp1_app', 'pubspec.yaml'));

const _allPlatforms = {'android', 'ios', 'macos', 'linux', 'windows', 'web'};

TodoVariant _variant(
  String name, {
  String? target,
  required int webPort,
  TodoHeldWrite heldWrite = TodoHeldWrite.rolledBack,
  Map<String, TodoHeldWrite> heldWriteByPlatform = const {},
  Set<String> onRequestPlatforms = const {},
  Set<String> noResetAfterHotRestartOn = const {},
}) => TodoVariant(
  name,
  _allPlatforms,
  dir: join(exp1Dir, 'exp1_app'),
  target: target,
  // The storage of a browser is per origin (port included): fixed ports.
  webPort: webPort,
  onRequestPlatforms: onRequestPlatforms,
  createArguments: const ['--org', 'com.tekartik.exp1'],
  heldWrite: heldWrite,
  heldWriteByPlatform: heldWriteByPlatform,
  noResetAfterHotRestartOn: noResetAfterHotRestartOn,
);

/// The variants: one app, one entry point per sdb implementation.
///
/// A held write (a transaction whose callback never returns) is committed
/// by the factories on the IndexedDB model, which end a transaction as soon
/// as nothing is pending, and rolled back by sdb_sembast, whose transaction
/// stays open.
final exp1Variants = [
  // The factories of idb_shim: IndexedDB on the web, a sembast file
  // elsewhere.
  _variant(
    'idb',
    target: 'lib/main_idb.dart',
    webPort: 8771,
    heldWrite: TodoHeldWrite.committed,
  ),
  // SQLite through idb_sqflite.
  _variant(
    'idb_sqflite',
    target: 'lib/main_idb_sqflite.dart',
    webPort: 8772,
    // On the web (sqlite in a worker): when asked, `-v all` leaves it out.
    onRequestPlatforms: const {'web'},
    heldWrite: TodoHeldWrite.committed,
  ),
  // sdb_sembast (experimental): sdb on sembast, without IndexedDB. On the
  // web, sembast_web cannot delete a database another connection has open:
  // after a hot restart, the one of the previous run.
  _variant(
    'sdb_sembast',
    target: 'lib/main_sdb_sembast.dart',
    webPort: 8773,
    noResetAfterHotRestartOn: const {'web'},
  ),
  // IndexedDB on the web, SQLite elsewhere.
  _variant('merged', webPort: 8774, heldWrite: TodoHeldWrite.committed),
];

/// The sqflite web binaries (`sqlite3.wasm`, `sqflite_sw.js`) of the app
/// for the web, used by the idb_sqflite variant: the setup rebuilds the worker
/// when the version of sqflite_common_ffi_web changed (a cached copy
/// otherwise).
Future<void> exp1Prepare(TodoVariant variant, String platform) async {
  if (platform == 'web') {
    await Shell(workingDirectory: variant.dir)
        .run('dart run sqflite_common_ffi_web:setup');
  }
}

/// The exp1 scenario tool.
final exp1ScenarioTool = todoScenarioTool(
  variants: exp1Variants,
  prepare: exp1Prepare,
  defaultVariant: 'merged',
);
