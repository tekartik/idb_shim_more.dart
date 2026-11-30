import 'dart:async';

import 'package:idb_shim/sdb.dart';
import 'package:tekartik_flutter_todo_scenario_app/todo_store.dart';

/// Database name.
const exp1DbName = 'exp1.db';

/// The todo lists: `{name, created}`.
final todoListStore = SdbStoreRef<int, SdbModel>('todo_list');

/// The tasks: `{listId, title, done, created}`.
final taskStore = SdbStoreRef<int, SdbModel>('task');

/// The tasks by todo list. In an index, the records of a key come in
/// primary key order: the tasks of a list in the order they were added.
final taskListIndex = taskStore.index<int>('list_id');

/// Two stores with generated keys, and the index of the tasks of a list.
final exp1Schema = SdbDatabaseSchema(
  stores: [
    todoListStore.schema(autoIncrement: true),
    taskStore.schema(
      autoIncrement: true,
      indexes: [taskListIndex.schema(keyPath: 'listId')],
    ),
  ],
);

/// The todo lists and their tasks in an sdb database.
///
/// The same code runs on every implementation, only the [factory] changes:
/// IndexedDB on the web, sembast files, SQLite through idb_sqflite, sembast
/// through sdb_sembast.
class SdbTodoStore implements TodoStore {
  /// The sdb factory of the variant.
  final SdbFactory factory;

  /// Database name, a file path for the factories storing in files.
  final String name;

  /// True to say when the data changes ([externalChanges]) from the streams
  /// of sdb, which on the web also emit for the changes of the other tabs.
  final bool watch;

  SdbDatabase? _db;

  /// Todo store in the database [name] of [factory].
  SdbTodoStore(this.factory, {this.name = exp1DbName, this.watch = false});

  /// The open database.
  SdbDatabase get db => _db ?? (throw StateError('$name not open'));

  @override
  String get path => name;

  @override
  bool get isOpen => _db != null;

  @override
  Future<bool> open() async {
    var created = false;
    _db = await factory.openDatabase(
      name,
      options: SdbOpenDatabaseOptions(
        version: 1,
        schema: exp1Schema,
        onVersionChange: (event) {
          created = event.oldVersion == 0;
        },
      ),
    );
    return created;
  }

  @override
  Future<void> close() async {
    var db = _db;
    _db = null;
    await db?.close();
  }

  @override
  Future<void> delete() async {
    await close();
    await factory.deleteDatabase(name);
  }

  /// A list with its counts, the tasks read through the index.
  Future<TodoList> _list(
    SdbClient client,
    SdbRecordSnapshot<int, SdbModel> record,
  ) async {
    var tasks = await taskListIndex.record(record.key).findRecords(client);
    return TodoList(
      id: record.key,
      name: record.value['name'] as String,
      taskCount: tasks.length,
      doneCount: tasks.where((task) => task.value['done'] == true).length,
    );
  }

  /// The lists and their counts are read in one transaction on both stores.
  @override
  Future<List<TodoList>> getLists() => db.inStoresTransaction(
    [todoListStore, taskStore],
    SdbTransactionMode.readOnly,
    (txn) async {
      var lists = <TodoList>[];
      for (var record in await todoListStore.findRecords(txn)) {
        lists.add(await _list(txn, record));
      }
      return lists..sort((a, b) => a.name.compareTo(b.name));
    },
  );

  @override
  Future<TodoList?> getList(int id) => db.inStoresTransaction(
    [todoListStore, taskStore],
    SdbTransactionMode.readOnly,
    (txn) async {
      var record = await todoListStore.record(id).get(txn);
      return record == null ? null : _list(txn, record);
    },
  );

  @override
  Future<List<Task>> getTasks(int listId) async {
    var records = await taskListIndex.record(listId).findRecords(db);
    return [
      for (var record in records)
        Task(
          id: record.key,
          listId: listId,
          title: record.value['title'] as String,
          done: record.value['done'] == true,
        ),
    ];
  }

  @override
  Future<int> addList(String name) => todoListStore.add(db, {
    'name': name,
    'created': DateTime.now().millisecondsSinceEpoch,
  });

  /// The list and its tasks are deleted in one transaction, the tasks
  /// through the index.
  @override
  Future<void> deleteList(int id) => db.inStoresTransaction(
    [todoListStore, taskStore],
    SdbTransactionMode.readWrite,
    (txn) async {
      await todoListStore.record(id).delete(txn);
      await taskListIndex.record(id).delete(txn);
    },
  );

  SdbModel _taskValue(int listId, String title) => {
    'listId': listId,
    'title': title,
    'done': false,
    'created': DateTime.now().millisecondsSinceEpoch,
  };

  @override
  Future<int> addTask(int listId, String title) =>
      taskStore.add(db, _taskValue(listId, title));

  /// Read then written in one transaction.
  @override
  Future<void> setTaskDone(int id, bool done) => db.inStoreTransaction(
    taskStore,
    SdbTransactionMode.readWrite,
    (txn) async {
      var value = await taskStore.record(id).getValue(txn);
      if (value != null) {
        await taskStore.record(id).put(txn, {...value, 'done': done});
      }
    },
  );

  @override
  Future<void> deleteTask(int id) => taskStore.record(id).delete(db);

  /// A task added in a transaction whose callback never returns.
  ///
  /// What it becomes depends on the implementation: IndexedDB commits a
  /// transaction as soon as no request is pending (the task is written),
  /// a sembast or a SQLite transaction stays open (nothing is written, and
  /// the database stays locked for the other writes).
  @override
  Future<void> holdWrite(int listId) async {
    var written = Completer<void>();
    unawaited(
      db.inStoreTransaction(taskStore, SdbTransactionMode.readWrite, (
        txn,
      ) async {
        await taskStore.add(txn, _taskValue(listId, todoHeldTaskTitle));
        written.complete();
        await Completer<void>().future;
      }),
    );
    await written.future;
  }

  /// Every read goes to the database: nothing to load.
  @override
  Future<void> reload() async {}

  /// With [watch], emits when one of the two stores changes: its own
  /// changes, and on the web those of the other tabs.
  @override
  Stream<void>? get externalChanges {
    if (!watch) {
      return null;
    }
    late StreamController<void> controller;
    var subscriptions = <StreamSubscription<void>>[];
    controller = StreamController<void>(
      onListen: () {
        var db = this.db;
        for (var changes in [
          todoListStore.onSnapshots(db),
          taskStore.onSnapshots(db),
        ]) {
          subscriptions.add(changes.listen((_) => controller.add(null)));
        }
      },
      onCancel: () async {
        for (var subscription in subscriptions) {
          await subscription.cancel();
        }
      },
    );
    return controller.stream;
  }
}
