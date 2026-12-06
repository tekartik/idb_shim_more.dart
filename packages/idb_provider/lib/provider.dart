library;

import 'package:idb_shim/idb_client.dart';
import 'package:tekartik_common_utils/common_utils_import.dart';
import 'package:tekartik_idb_provider/provider.dart';

export 'package:tekartik_idb_provider/src/provider/provider_meta.dart';
export 'package:tekartik_idb_provider/src/provider/provider_row.dart';
export 'package:tekartik_idb_provider/src/provider/provider_transaction.dart';

/// A provider whose stores, added by [addStore] and [addStores], are created
/// when the database is created or upgraded.
class DynamicProvider extends Provider {
  final List<ProviderStoreMeta?> _storeMetas = [];

  @override
  void onUpdateDatabase(VersionChangeEvent e) {
    for (var meta in _storeMetas) {
      var store = db!.createStore(meta!);
      for (var indexMeta in meta.indecies) {
        store.createIndex(indexMeta!);
      }
    }
  }

  /// Adds a store to create on upgrade, to call before [ready].
  void addStore(ProviderStoreMeta? storeMeta) {
    _storeMetas.add(storeMeta);
  }

  /// Adds the stores of [storesMeta] to create on upgrade, to call before
  /// [ready].
  void addStores(ProviderStoresMeta storesMeta) {
    for (final storeMeta in storesMeta.stores) {
      addStore(storeMeta);
    }
  }

  /// Creates a provider on [idbFactory] without a database name and version:
  /// [init] sets them.
  DynamicProvider.noMeta(IdbFactory? idbFactory) {
    _idbFactory = idbFactory;
  }

  /// Creates a provider on [idbFactory] opening the database of [meta].
  DynamicProvider(IdbFactory? idbFactory, [ProviderDbMeta? meta]) {
    _idbFactory = idbFactory;
    _databaseMeta = meta;
  }
}

/// Opens an idb database and creates its transactions; a subclass creates the
/// stores in [onUpdateDatabase].
abstract class Provider {
  IdbFactory? _idbFactory;
  ProviderDb? _db;
  ProviderDbMeta? _databaseMeta;

  /// The factory opening the database.
  IdbFactory? get idbFactory => _idbFactory;

  /// The opened database, null before [ready] completes or after [close].
  ProviderDb? get db => _db;

  /// Creates a provider; [init], [db] or [database] sets its database.
  Provider();

  /// Creates a provider on the opened [idbDatabase].
  Provider.fromIdb(Database idbDatabase) {
    _setDatabase(idbDatabase);
    _databaseMeta = db!.meta;
  }

  //AppProvider(this.idbFactory);
  /// Sets the factory, the name and the version of the database to open.
  void init(IdbFactory? idbFactory, String dbName, int dbVersion) {
    _idbFactory = idbFactory;
    _databaseMeta = ProviderDbMeta(dbName, dbVersion);
  }

  // when everything ready
  void _setDatabase(Database db) {
    _db = ProviderDb(db);
  }

  /// Sets an opened database before [ready] is called: the provider takes
  /// ownership of it. Null resets the provider.
  set db(ProviderDb? db) {
    if (db == null) {
      _db = null;
      _ready = null;
      _readyCompleter = null;
    } else {
      if (_ready != null) {
        throw StateError(
          'ready should not have been called before setting the db',
        );
      } else {
        _readyCompleter = Completer.sync();
        _db = db;
        _idbFactory = db.factory;
        _databaseMeta = _db!.meta;

        _ready = _readyCompleter!.future;
        _readyCompleter!.complete(this);
      }
    }
  }

  /// The idb database of [db].
  Database? get database => db!.database;

  /// Sets an opened idb database before [ready] is called: the provider takes
  /// ownership of it. Null resets the provider.
  set database(Database? db) {
    if (db == null) {
      _db = null;
      _ready = null;
      _readyCompleter = null;
    } else {
      if (_ready != null) {
        throw StateError(
          'ready should not have been called before setting the db',
        );
      } else {
        _readyCompleter = Completer.sync();
        _setDatabase(db);
        _idbFactory = db.factory;
        _databaseMeta = _db!.meta;

        _ready = _readyCompleter!.future;
        _readyCompleter!.complete(this);
      }
    }
  }

  // during onUpdateOnly

  /// Closes the database; [ready] opens it again.
  void close() {
    if (db != null) {
      db!.close();
      _db = null;
      _ready = null;
      _readyCompleter = null;
    }
  }

  /// Deletes the records of every store, in one transaction.
  Future clear() {
    final storeNames = db!.database!.objectStoreNames.toList(growable: false);
    var globalTrans = ProviderTransactionList(this, storeNames, true);
    final futures = <Future<Object?>>[];
    for (final storeName in storeNames) {
      var trans = globalTrans.store(storeName);
      futures.add(trans.clear());
    }
    return Future.wait(futures).then<Object?>((_) {
      return globalTrans.completed;
    });
  }

  /// Whether the database is neither opened nor being opened.
  bool get isClosed => (_db == null) && (_ready == null);

  /// Creates or upgrades the stores when the database version changes, [db] is
  /// set.
  void onUpdateDatabase(VersionChangeEvent e);

  void _onUpdateDatabase(VersionChangeEvent e) {
    _setDatabase(e.database);
    onUpdateDatabase(e);
  }

  Future<ProviderStoresMeta>? _storesMeta;

  /// The meta of the stores of the opened database, read once.
  Future<ProviderStoresMeta>? get storesMeta {
    _storesMeta ??= Future.sync(() {
      final metas = <ProviderStoreMeta?>[];

      var storeNames = db!.storeNames.toList();
      final txn = transactionList(storeNames);
      for (final storeName in storeNames) {
        metas.add(txn.store(storeName).store!.meta);
      }
      return txn.completed.then((_) {
        final meta = ProviderStoresMeta(metas);
        return meta;
      });
    });

    return _storesMeta;
  }

  //      Database db = e.database;
  //      int version = e.oldVersion;
  //
  //      if (e.oldVersion == 1) {
  //        db.deleteObjectStore(FILES_STORE);
  //
  //        // dev bug
  //        if (db.objectStoreNames.contains(METAS_STORE)) {
  //          db.deleteObjectStore(METAS_STORE);
  //        }
  //      }
  //
  //      var objectStore = db.createObjectStore(FILES_STORE, autoIncrement: true);
  //      Index index = objectStore.createIndex(NAME_INDEX, NAME_FIELD, unique: true);
  //
  //
  //      var metaStrore = db.createObjectStore(METAS_STORE, autoIncrement: true);
  //      Index fileIndex = metaStrore.createIndex(FILE_ID_INDEX, FILE_ID_FIELD, unique: true);
  //    }

  //  Stream<CursorWithValue> Future<List<MetaRow>> metaCursorToList(Stream<CursorWithValue> stream) {
  //      List<MetaRow> list = new List();
  //      return stream.listen((CursorWithValue cwv) {
  //        MetaRow row = new MetaRow.fromCursor(cwv);
  //
  //        list.add(row);
  //        cwv.next();
  //      }).asFuture(list);
  //    }

  /// Closes then deletes the database.
  Future delete() {
    close();
    return idbFactory!.deleteDatabase(_databaseMeta!.name);
  }

  Future<Provider>? _ready;
  Completer<Provider>? _readyCompleter;

  /// Whether the database is opened.
  bool get isReady => _readyCompleter != null && _readyCompleter!.isCompleted;

  /// Opens the database on first access, completes with this provider once
  /// opened.
  Future<Provider>? get ready {
    if (_ready == null) {
      _readyCompleter = Completer.sync();

      _ready = _readyCompleter!.future;

      runZonedGuarded(
        () {
          return _idbFactory!
              .open(
                _databaseMeta!.name,
                version: _databaseMeta!.version,
                onUpgradeNeeded: _onUpdateDatabase,
              )
              .then((Database db) {
                _setDatabase(db);
                _readyCompleter!.complete(this);
              });
        },
        (e, StackTrace st) {
          // ignore: avoid_print
          print('open failed');
          // ignore: avoid_print
          print(e);
          // ignore: avoid_print
          print(st);
          _readyCompleter!.completeError(e, st);
        },
      );
    }
    return _ready;
  }

  /// Returns a transaction on [storeName], read-only unless [readWrite].
  ProviderStoreTransaction storeTransaction(
    String storeName, [
    bool readWrite = false,
  ]) {
    return ProviderStoreTransaction(this, storeName, readWrite);
  }

  /// Returns a transaction on the index [indexName] of [storeName], read-only
  /// unless [readWrite].
  ProviderIndexTransaction indexTransaction(
    String storeName,
    String indexName, [
    bool readWrite = false,
  ]) {
    return ProviderIndexTransaction(this, storeName, indexName, readWrite);
  }

  /// Returns a transaction on [storeNames], read-only unless [readWrite].
  ProviderTransactionList transactionList(
    List<String> storeNames, [
    bool readWrite = false,
  ]) {
    return ProviderTransactionList(this, storeNames, readWrite);
  }

  /// Returns a debug map, with the database name once opened.
  Map toMap() {
    final map = <String, Object?>{};
    if (_db != null) {
      map['db'] = _db!.database!.name;
    }
    return map;
  }

  @override
  String toString() => toMap().toString();
}
