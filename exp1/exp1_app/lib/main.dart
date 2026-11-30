import 'package:flutter/foundation.dart';
import 'package:tekartik_flutter_todo_scenario_app/todo_app.dart';

import 'src/exp1_setups.dart';

/// The sdb exp1 app, variant `merged`: what an app would ship, IndexedDB on
/// the web and SQLite (idb_sqflite) elsewhere.
Future<void> main() async {
  todoEnsureInitialized();
  await runTodoApp(
    kIsWeb ? await exp1IdbSetup('merged') : await exp1SqfliteSetup('merged'),
  );
}
