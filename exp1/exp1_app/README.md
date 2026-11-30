# exp1_app

The sdb exp1 todo app: one Flutter app, one entry point per sdb
implementation (`lib/main_idb.dart`, `lib/main_idb_sqflite.dart`,
`lib/main_sdb_sembast.dart`, and `lib/main.dart` for the merged variant).

The UI comes from `tekartik_flutter_todo_scenario_app`, the store from
[exp1_common](../exp1_common). See the [exp1 README](../README.md) to run it
and its scenarios. Platform folders are generated (`flutter create`), not
checked in.
