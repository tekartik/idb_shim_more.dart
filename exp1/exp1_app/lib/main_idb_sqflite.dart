import 'package:tekartik_flutter_todo_scenario_app/todo_app.dart';

import 'src/exp1_setups.dart';

/// The sdb exp1 app, variant `idb_sqflite`: SQLite through idb_sqflite, on every platform.
Future<void> main() async {
  todoEnsureInitialized();
  await runTodoApp(await exp1SqfliteSetup('idb_sqflite'));
}
