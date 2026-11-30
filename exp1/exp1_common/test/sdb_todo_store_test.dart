import 'dart:io';

import 'package:idb_shim/sdb.dart';
import 'package:path/path.dart';
import 'package:sdb_exp1_common/sdb_exp1_common.dart';
import 'package:tekartik_flutter_todo_scenario/todo_store_test.dart';
import 'package:test/test.dart';

void main() {
  group('memory', () {
    var factory = newSdbFactoryMemory();
    todoStoreTests(() => SdbTodoStore(factory));
  });

  group('io (sembast file)', () {
    var name = join(
      Directory.systemTemp.path,
      'sdb_exp1_common_test',
      exp1DbName,
    );
    todoStoreTests(() => SdbTodoStore(sdbFactoryIo, name: name));
  });

  test('changes are told when watching', () async {
    var factory = newSdbFactoryMemory();
    expect(SdbTodoStore(factory).externalChanges, isNull);

    var store = SdbTodoStore(factory, watch: true);
    await store.open();
    var changes = 0;
    var subscription = store.externalChanges!.listen((_) => changes++);
    // Both stores emit once at first.
    await Future<void>.delayed(const Duration(milliseconds: 100));
    var initial = changes;
    expect(initial, greaterThan(0));

    var listId = await store.addList('List');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(changes, greaterThan(initial));
    var afterList = changes;
    await store.addTask(listId, 'Task');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(changes, greaterThan(afterList));

    await subscription.cancel();
    await store.close();
  });
}
