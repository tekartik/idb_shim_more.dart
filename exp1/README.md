# exp1: one todo app, every sdb implementation

A small todo app (lists and their tasks) on the sdb api of
[idb_shim](https://pub.dev/packages/idb_shim), run on every sdb
implementation, with a scenario tool checking it end to end: hot reload, hot
restart and restart with a write in progress, and two tabs of one browser.

The app, its UI and the scenarios are shared with the other storage
experiments (`tekartik_flutter_todo_scenario_app` and
`tekartik_flutter_todo_scenario` in
[app_build.dart](https://github.com/tekartik/app_build.dart)); this folder
holds what is specific to sdb.

## Layout

| Package | Content |
|---|---|
| [exp1_common](exp1_common) | `SdbTodoStore`: the todo store on sdb, the same code for every `SdbFactory` |
| [exp1_app](exp1_app) | the Flutter app, one entry point per implementation |
| [exp1_support](exp1_support) | the variants and the scenario tool |

| Variant | Entry point | Web | Elsewhere |
|---|---|---|---|
| `idb` | `lib/main_idb.dart` | `sdbFactoryWeb` (IndexedDB) | `sdbFactoryIo` (a sembast file) |
| `idb_sqflite` | `lib/main_idb_sqflite.dart` | idb_sqflite on sqflite_common_ffi_web (SQLite wasm in a worker) | idb_sqflite on the sqflite plugin (Android, iOS, macOS) or sqflite_ffi (Linux, Windows) |
| `sdb_sembast` | `lib/main_sdb_sembast.dart` | sdb_sembast on sembast_web | sdb_sembast on a sembast file |
| `merged` | `lib/main.dart` | `sdbFactoryWeb` | idb_sqflite |

## Database

Two stores with generated int keys and one index
([sdb_todo_store.dart](exp1_common/lib/src/sdb_todo_store.dart)):

- `todo_list`: `{name, created}`
- `task`: `{listId, title, done, created}`, index `list_id` on `listId`

The store uses sdb the way an app would:

- the lists and their counts are read in one read-only transaction on both
  stores (`inStoresTransaction`), the tasks of a list through the index
  (`taskListIndex.record(listId).findRecords`): in an index, the records of
  a key come in primary key order, the order the tasks were added;
- a list is deleted with its tasks in one transaction, the tasks through
  the index (`taskListIndex.record(id).delete(txn)`);
- a task is marked done by a read then a write in one transaction;
- with `watch: true` (the `idb` variant on the web) the store listens to
  `onSnapshots` of both stores, which also emit for the changes of the
  other tabs: the app then needs nothing else to follow them.

## Run the app

Platform folders are not checked in:

```bash
cd exp1_app
flutter create --org com.tekartik.exp1 --platforms linux,web .
# web, idb_sqflite variant: SQLite wasm binary and the sqflite worker
dart run sqflite_common_ffi_web:setup
flutter run -d linux -t lib/main_idb_sqflite.dart
```

The scenario tool does both for you. The lists page menu has two dev
actions: *Reset demo data* and *Hold a write*, which adds a task in a
transaction whose callback never returns.

## Scenario tool

```bash
cd exp1_support
# variants, scenarios and connected devices
dart run tool/scenario_run.dart --list
# all scenarios of the merged variant on the host desktop
dart run tool/scenario_run.dart
# every variant in Chrome, but idb_sqflite (on request there)
dart run tool/scenario_run.dart -v all -d chrome
# SQLite in Chrome, when asked
dart run tool/scenario_run.dart -v idb_sqflite -d chrome
# two windows of one Chrome, on the desktop to watch them
dart run tool/scenario_run.dart -v idb -d chrome -s two-tabs --chrome visible
```

The scenarios (`crud`, `hot-reload`, `hot-restart`, `restart`, `two-tabs`)
and the options are described in
[tekartik_flutter_todo_scenario](https://github.com/tekartik/app_build.dart/tree/main/packages/flutter_todo_scenario).
Each variant has its fixed web port (8771 to 8774): the storage of a browser
is per origin, port included.

## Results

2026-11-30, Flutter 3.50.1 stable, Linux desktop and Chrome 157: every
scenario passes with every variant (16 runs on Linux, 20 in Chrome).

| Variant | A held write, after a restart | Note |
|---|---|---|
| `idb` | committed | |
| `idb_sqflite` | committed | on the web: on request |
| `sdb_sembast` | rolled back | on the web: no reset after a hot restart |
| `merged` | committed | |

- **A held write is committed** by the factories on the IndexedDB model
  (idb_shim on the web and on a file, idb_sqflite): a transaction ends as
  soon as nothing is pending in it, whatever its callback does. It is
  rolled back by sdb_sembast, whose transaction stays open until its
  callback returns. Do not count on a callback that never returns to keep a
  write out of an sdb database.
- **No store stays locked**: after a hot restart or a restart with a write
  held, every variant opens and writes again.
- **sdb_sembast on the web**: the reset (delete) asked after a hot restart
  never completes, sembast_web waits for the connection of the previous
  run, still open in the page. The scenario says so and restarts the app
  (`noResetAfterHotRestartOn`).
- **idb_sqflite on the web** (SQLite wasm in a worker) passes everything,
  two tabs included, without being worth every run: `-v all` leaves it out
  in a browser, `-v idb_sqflite -d chrome` runs it.
