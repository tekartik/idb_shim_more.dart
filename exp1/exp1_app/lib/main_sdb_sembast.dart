import 'package:tekartik_flutter_todo_scenario_app/todo_app.dart';

import 'src/exp1_setups.dart';

/// The sdb exp1 app, variant `sdb_sembast`: sdb without IndexedDB, on sembast (sdb_sembast).
Future<void> main() async {
  todoEnsureInitialized();
  await runTodoApp(await exp1SembastSetup('sdb_sembast'));
}
