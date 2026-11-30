import 'package:tekartik_flutter_todo_scenario_app/todo_app.dart';

import 'src/exp1_setups.dart';

/// The sdb exp1 app, variant `idb`: the factories of idb_shim itself: IndexedDB on the web, a sembast file elsewhere.
Future<void> main() async {
  todoEnsureInitialized();
  await runTodoApp(await exp1IdbSetup('idb'));
}
