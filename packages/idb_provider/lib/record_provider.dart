library;

import 'dart:async';

import 'package:collection/collection.dart';
import 'package:tekartik_idb_provider/provider.dart';

/// The field names in the database entries of the synced records.
abstract class DbField {
  /// The remote version, the remote tag once synced.
  static const String syncVersion = 'syncVersion';

  /// The local version, incremented on each change.
  static const String version = 'version';

  /// Set (to 1, a bool cannot be indexed) while local changes are not synced.
  static const String dirty = 'dirty';

  /// Set when the record is deleted locally, until the sync.
  static const String deleted = 'deleted';

  /// The remote id.
  static const String syncId = 'syncId';

  /// The kind of record.
  static const String kind = 'kind';
}

/// A record stored as a map entry, its key [id] of type [K].
abstract class DbRecordBase<K> {
  /// Nullable key
  K? get id;

  set id(K? id);

  /// Writes the fields of the record in [entry].
  void fillDbEntry(Map entry);

  /// Reads the fields of the record from [entry].
  void fillFromDbEntry(Map entry);

  /// Returns the map stored in the database.
  Map<String, Object?> toDbEntry() {
    final entry = <String, Object?>{};
    fillDbEntry(entry);

    return entry;
  }

  /// Sets [key] in [map] to [value], removes it when [value] is null.
  void set(Map map, String key, Object? value) {
    if (value != null) {
      map[key] = value;
    } else {
      map.remove(key);
    }
  }

  @override
  String toString() {
    final map = <String, Object?>{};
    fillDbEntry(map);
    if (id != null) {
      map['_id'] = id.toString();
    }
    return map.toString();
  }

  @override
  int get hashCode =>
      const MapEquality<Object?, Object?>().hash(toDbEntry()) + id.hashCode;

  @override
  bool operator ==(Object other) {
    if (other is DbRecordBase) {
      return (const MapEquality<String, Object?>().equals(
            toDbEntry(),
            other.toDbEntry(),
          )) &&
          id == other.id;
    }
    return false;
  }
}

/// A record with a dynamic key.
abstract class DbRecord extends DbRecordBase {
  /*
  get id;

  set id(var id);

  @override
  bool operator ==(o) {
    return (super == (o) && id == o.id);
  }
  */
}

/// A record synced with a remote copy: version, sync info, dirty and deleted
/// flags.
abstract class DbSyncedRecordBase<T> extends DbRecordBase<T> {
  //String get kind;

  /// The local version, incremented on each change.
  int? version;

  String? _syncId;
  String? _syncVersion;

  /// The remote id, null if never synced.
  String? get syncId => _syncId;

  /// The remote version, the remote tag once synced.
  String? get syncVersion => _syncVersion;

  /// Sets [syncId] and [syncVersion].
  void setSyncInfo(String? syncId, String? syncVersion) {
    _syncId = syncId;
    _syncVersion = syncVersion;
  }

  bool? _deleted;

  /// Whether the record is deleted locally, until the deletion is synced.
  bool get deleted => _deleted == true;

  set deleted(bool deleted) => _deleted = deleted;

  bool? _dirty;

  /// Whether the record has local changes not synced yet.
  bool get dirty => _dirty == true;

  set dirty(bool dirty) => _dirty = dirty;

  @override
  void fillFromDbEntry(Map entry) {
    // type = entry[FIELD_TYPE]; already done
    version = entry[DbField.version] as int?;
    _syncId = entry[DbField.syncId] as String?;
    _syncVersion = entry[DbField.syncVersion] as String?;
    _deleted = entry[DbField.deleted] as bool?;
    _dirty = entry[DbField.dirty] == 1;
  }

  @override
  void fillDbEntry(Map entry) {
    set(entry, DbField.version, version);
    set(entry, DbField.syncId, syncId);
    set(entry, DbField.syncVersion, syncVersion);
    set(entry, DbField.deleted, deleted ? true : null);
    set(entry, DbField.dirty, dirty ? 1 : null);
    //set(entry, DbField.kind, kind);
  }
}

/// A synced record with an int key.
abstract class DbSyncedRecord extends DbSyncedRecordBase<int> {}

/// A record put in a store.
class DbRecordProviderPutEvent extends DbRecordProviderEvent {
  /// The record put, its id set.
  DbRecordBase? record;
}

/// A record deleted from a store.
class DbRecordProviderDeleteEvent extends DbRecordProviderEvent {
  /// The key of the deleted record.
  dynamic key;
}

/// A store cleared (not tested).
class DbRecordProviderClearEvent extends DbRecordProviderEvent {}

/// A change of a record provider, notified by [DbRecordBaseProvider.onChange]
/// once its transaction completes.
class DbRecordProviderEvent {
  bool? _syncing;

  /// Whether the change comes from the sync.
  bool? get syncing => _syncing;

  set syncing(bool? syncing) => _syncing = syncing == true;
}

/// A transaction on the store of a record provider,
/// [DbRecordProviderReadTransaction] or [DbRecordProviderWriteTransaction].
abstract class DbRecordProviderTransaction<K>
    extends ProviderStoreTransaction<K, Map> {
  DbRecordBaseProvider _provider;

  /// Creates a write transaction if [readWrite], a read transaction otherwise.
  factory DbRecordProviderTransaction(
    DbRecordBaseProvider provider,
    String storeName, [
    bool? readWrite = false,
  ]) {
    if (readWrite == true) {
      return DbRecordProviderWriteTransaction(provider, storeName);
    } else {
      return DbRecordProviderReadTransaction(provider, storeName);
    }
  }

  /*
  @deprecated // discouraged
  Future<Map> get(K key) async => (await super.get(key);
  */

  DbRecordProviderTransaction._fromList(
    this._provider,
    ProviderTransactionList list,
    String storeName,
  ) : super.fromList(list, storeName);

  DbRecordProviderTransaction._(
    DbRecordBaseProvider provider,
    String storeName, [
    bool readWrite = false,
  ]) : _provider = provider,
       super(provider.provider, storeName, readWrite);
}

/// A read-only transaction on the store of a record provider.
class DbRecordProviderReadTransaction<T extends DbRecordBase?, K>
    extends DbRecordProviderTransaction<K> {
  /// Creates a read-only transaction on [storeName].
  DbRecordProviderReadTransaction(
    DbRecordBaseProvider provider,
    String storeName,
  ) : super._(provider, storeName, false);

  /// Creates the transaction on [storeName] of a transaction list.
  DbRecordProviderReadTransaction.fromList(
    super.provider,
    super.list,
    super.storeName,
  ) : super._fromList();
}

/// A read-write transaction on the store of a record provider: [putRecord],
/// [deleteRecord] and [clearRecords] write, their changes are notified once
/// [completed].
class DbRecordProviderWriteTransaction<T extends DbRecordBase, K>
    extends DbRecordProviderTransaction<K> {
  bool get _hasListener => _provider._hasListener;

  /// The changes notified once the transaction completes.
  List<DbRecordProviderEvent> changes = [];

  /// Creates a read-write transaction on [storeName].
  DbRecordProviderWriteTransaction(
    DbRecordBaseProvider provider,
    String storeName,
  ) : super._(provider, storeName, true);

  /// Creates the transaction on [storeName] of a write transaction list.
  DbRecordProviderWriteTransaction.fromList(
    super.provider,
    super.list,
    super.storeName,
  ) : super._fromList();

  /// Puts [record] and sets its id, [syncing] marks the change event.
  Future<T> putRecord(T record, {bool? syncing}) {
    return super.put(record.toDbEntry(), record.id as K?).then((var key) {
      record.id = key;
      if (_hasListener) {
        changes.add(
          DbRecordProviderPutEvent()
            ..record = record
            ..syncing = syncing,
        );
      }
      return record;
    });
  }

  // ignore: avoid_shadowing_type_parameters
  Future<K> _throwError<K>() async => throw UnsupportedError(
    'use putRecord, deleteRecord and clearRecords API',
  );

  @Deprecated('not supported, use record API')
  @override
  Future<K> add(Map value, [K? key]) => _throwError<K>();

  @Deprecated('not supported, use record API')
  @override
  Future<K> put(Map value, [K? key]) => _throwError<K>();

  @Deprecated('not supported, use record API')
  @override
  Future delete(K key) => _throwError();

  @Deprecated('not supported, use record API')
  @override
  Future clear() => _throwError();

  /// Deletes the record of [key], [syncing] marks the change event.
  Future deleteRecord(K key, {bool? syncing}) {
    return super.delete(key).then((_) {
      if (_hasListener) {
        changes.add(
          DbRecordProviderDeleteEvent()
            ..key = key
            ..syncing = syncing,
        );
      }
    });
  }

  /// Deletes every record of the store, [syncing] marks the change event.
  Future clearRecords({bool? syncing}) {
    return super.clear().then((_) {
      if (_hasListener) {
        changes.add(DbRecordProviderClearEvent()..syncing = syncing);
      }
    });
  }

  @override
  Future get completed {
    // delayed notification
    return super.completed.then((_) {
      if (_hasListener && changes.isNotEmpty) {
        for (final ctlr in _provider._onChangeCtlrs) {
          ctlr.add(changes);
        }
      }
    });
  }
}

/// A record provider is a provider of a given object type
/// in one store
abstract class DbRecordBaseProvider<T extends DbRecordBase, K> {
  /// The provider of the database.
  late Provider provider;

  /// The name of the store.
  String get store;

  /// A new read-only transaction on [store].
  DbRecordProviderReadTransaction<T, K> get readTransaction =>
      DbRecordProviderReadTransaction<T, K>(this, store);

  /// A new read-write transaction on [store].
  DbRecordProviderWriteTransaction<T, K> get writeTransaction =>
      DbRecordProviderWriteTransaction<T, K>(this, store);

  /// Same as [readTransaction].
  DbRecordProviderReadTransaction<T, K> get storeReadTransaction =>
      readTransaction;

  /// Same as [writeTransaction].
  DbRecordProviderWriteTransaction<T, K> get storeWriteTransaction =>
      writeTransaction;

  /// Returns a new transaction on [store], read-write if [readWrite].
  DbRecordProviderTransaction storeTransaction(bool? readWrite) =>
      DbRecordProviderTransaction<K>(this, store, readWrite);

  /// Returns the record of [id], null if not found.
  Future<T?> get(K id) async {
    var txn = provider.storeTransaction(store);
    final record = await _txnGet(txn, id);
    await txn.completed;
    return record;
  }

  /// Creates the record of [entry] with key [id].
  T? fromEntry(Map? entry, K? id);

  //@deprecated
  /// Returns the record of [id] in [txn], null if not found.
  Future<T?> txnGet(ProviderStoreTransaction txn, K id) => _txnGet(txn, id);

  Future<T?> _txnGet(ProviderStoreTransaction txn, K id) async {
    var entry = await txn.get(id);
    return fromEntry(entry as Map?, id);
  }

  /// Returns the record of the index key [id] in [txn], null if not found.
  Future<T?> indexGet(ProviderIndexTransaction txn, dynamic id) {
    return txn.get(id).then((Object? entry) {
      return txn.getKey(id).then((Object? primaryId) {
        return fromEntry(entry as Map?, primaryId as K?);
      });
    });
  }

  /// Returns the transaction on [store] of [txnList].
  DbRecordProviderReadTransaction txnListReadTransaction(
    DbRecordProviderTransactionList txnList,
  ) => DbRecordProviderReadTransaction.fromList(this, txnList, store);

  /// Returns the transaction on [store] of the write list [txnList].
  DbRecordProviderWriteTransaction txnListWriteTransaction(
    DbRecordProviderWriteTransactionList txnList,
  ) => DbRecordProviderWriteTransaction.fromList(this, txnList, store);

  // Listener
  final List<StreamController> _onChangeCtlrs = [];

  /// The changes of each completed write transaction, a new stream on each
  /// access, closed by [close].
  Stream<List<DbRecordProviderEvent>> get onChange {
    var ctlr = StreamController<List<DbRecordProviderEvent>>(sync: true);
    _onChangeCtlrs.add(ctlr);
    return ctlr.stream;
  }

  /// Closes the [onChange] streams.
  void close() {
    for (final ctlr in _onChangeCtlrs) {
      ctlr.close();
    }
    // A later write must not add to the closed controllers.
    _onChangeCtlrs.clear();
  }

  bool get _hasListener => _onChangeCtlrs.isNotEmpty;
}

/// A record provider of [DbRecord]s.
abstract class DbRecordProvider<T extends DbRecord, K>
    extends DbRecordBaseProvider<T, K> {
  /// Puts [record] in its own transaction, sets its id.
  Future<T> put(T record) async {
    // Typed (storeTransaction(true) is not a <T, K> transaction).
    var txn = writeTransaction;
    record = await txnPut(txn, record);
    await txn.completed;
    return record;
  }

  /// Puts [record] in [txn], sets its id.
  Future<T> txnPut(DbRecordProviderWriteTransaction txn, T record) async =>
      (await txn.putRecord(record)) as T;

  /// Deletes the record of [key] in its own transaction.
  Future delete(K key) async {
    var txn = storeTransaction(true);
    await txnDelete(txn as DbRecordProviderWriteTransaction, key);
    await txn.completed;
  }

  /// Deletes the record of [key] in [txn].
  Future txnDelete(DbRecordProviderWriteTransaction txn, K key) =>
      txn.deleteRecord(key);

  /// Deletes every record in its own transaction.
  Future clear() async {
    var txn = storeTransaction(true);
    await txnClear(txn as DbRecordProviderWriteTransaction);
    return txn.completed;
  }

  // Future txnClear(DbRecordProviderWriteTransaction txn) async { await txn.clearRecords(); }
  /// Deletes every record in [txn].
  Future txnClear(DbRecordProviderWriteTransaction txn) => txn.clearRecords();
}

/// A record provider of synced records: a local change marks the record dirty
/// and increments its version, the delete of a synced record marks it deleted
/// until the sync.
abstract class DbSyncedRecordProvider<T extends DbSyncedRecordBase, K>
    extends DbRecordBaseProvider<T, K> {
  /// The index on [DbField.dirty].
  static const String dirtyIndex = DbField.dirty;

  /// The index on [DbField.syncId].
  static const String syncIdIndex = DbField.syncId;

  /// Returns a transaction on the index [indexName], read-write if [readWrite].
  ProviderIndexTransaction indexTransaction(
    String indexName, [
    bool? readWrite,
  ]) => ProviderIndexTransaction.fromStoreTransaction(
    storeTransaction(readWrite),
    indexName,
  );

  /// Deletes the record of [id] in its own transaction, as [txnDelete].
  Future delete(K id, {bool? syncing}) async {
    var txn = storeTransaction(true);
    await txnDelete(
      txn as DbRecordProviderWriteTransaction,
      id,
      syncing: syncing,
    );
    await txn.completed;
  }

  /// Deletes the record of [id] in [txn], without the sync rules.
  Future txnRawDelete(DbRecordProviderWriteTransaction txn, K id) =>
      txn.deleteRecord(id);

  /// Deletes the record of [id] in [txn]: removed if never synced or when
  /// [syncing], otherwise marked deleted and dirty, its version incremented.
  Future txnDelete(
    DbRecordProviderWriteTransaction txn,
    K id, {
    bool? syncing,
  }) {
    return txnGet(txn, id).then((T? existing) {
      if (existing != null) {
        // Not synced yet or from sync adapter
        if (existing.syncId == null || (syncing == true)) {
          return txnRawDelete(txn, id);
        } else if (!existing.deleted) {
          existing.deleted = true;
          existing.dirty = true;
          existing.version = existing.version! + 1;
          return txnRawPut(txn, existing);
        }
      }
      return null;
    });
  }

  /// Returns the record of the remote id [syncId], null if none.
  Future<T?> getBySyncId(String syncId) async {
    final txn = indexTransaction(syncIdIndex);
    final id = await txn.getKey(syncId) as K?;
    T? record;
    if (id != null) {
      record = await txnGet(txn.store!, id);
    }
    await txn.completed;
    return record;
  }

  /// Puts [record] in [txn] as is, without the sync rules.
  Future<T?> txnRawPut(DbRecordProviderWriteTransaction txn, T record) async {
    return (await txn.putRecord(record)) as T?;
  }

  /// Puts [record] in [txn], not deleted, its version incremented (1 when new).
  /// When [syncing] it is not dirty; otherwise it is dirty and keeps the sync
  /// info of the existing record.
  Future<T?> txnPut(
    DbRecordProviderWriteTransaction txn,
    T record, {
    bool? syncing,
  }) {
    syncing = syncing == true;
    // remove deleted if set
    record.deleted = false;
    // never update sync info
    // dirty for not sync only
    if (syncing) {
      record.dirty = false;
    } else {
      // try to retrieve existing sync info
      // list.setSyncInfo(null, null);
      record.setSyncInfo(null, null);
      record.dirty = true;
    }
    Future<T?> doInsert() {
      record.version = 1;
      return txnRawPut(txn, record);
    }

    if (record.id != null) {
      return txnGet(txn, record.id as K).then((T? existingRecord) {
        if (existingRecord != null) {
          // if not syncing keep existing syncId and syncVersion
          if (syncing != true) {
            record.setSyncInfo(
              existingRecord.syncId,
              existingRecord.syncVersion,
            );
          }
          record.version = existingRecord.version! + 1;
          return txnRawPut(txn, record);
        } else {
          return doInsert();
        }
      });
    } else {
      return doInsert();
    }
  }

  /// Deletes every record in its own transaction, during a sync only: [syncing]
  /// must be true.
  Future clear({bool? syncing}) async {
    if (syncing != true) {
      throw UnimplementedError('force the syncing field to true');
    }
    var txn = storeTransaction(true);
    await txnClear(txn as DbRecordProviderWriteTransaction, syncing: syncing);
    return txn.completed;
  }

  /// Deletes every record in [txn], during a sync only: [syncing] must be true.
  Future txnClear(DbRecordProviderWriteTransaction txn, {bool? syncing}) {
    if (syncing != true) {
      throw UnimplementedError('force the syncing field to true');
    }
    return txn.clearRecords();
  }

  /// TODO: Put won't change data (which one) if local version has changed
  Future<T> put(T record, {bool? syncing}) async {
    var txn = storeTransaction(true);

    record =
        (await txnPut(
              txn as DbRecordProviderWriteTransaction,
              record,
              syncing: syncing,
            ))
            as T;
    await txn.completed;
    return record;
  }

  /// during sync, update the sync version
  /// if the local version has changed since, keep the dirty flag
  /// other data is not touched
  /// the dirty flag is only cleared if the local version has not changed
  Future updateSyncInfo(T record, String syncId, String syncVersion) async {
    var txn = storeTransaction(true);
    var existingRecord = await txnGet(txn, record.id as K);
    if (existingRecord != null) {
      // Check version before changing the dirty flag
      if (record.version == existingRecord.version) {
        existingRecord.dirty = false;
      }
      record = existingRecord;
    }
    record.setSyncInfo(syncId, syncVersion);
    await txnRawPut(txn as DbRecordProviderWriteTransaction, record);
    await txn.completed;
  }

  /// Returns the first record with local changes not synced, null if none.
  Future<T?> getFirstDirty() async {
    var txn = indexTransaction(dirtyIndex);
    var id = await txn.getKey(1) as K?; // 1 is dirty
    T? record;
    if (id != null) {
      record = await txnGet(txn.store!, id);
    }
    await txn.completed;
    return record;
  }

  /*
  // Delete all records with synchronisation information
  Future txnDeleteSyncedRecord(DbRecordProviderWriteTransaction txn) {
    ProviderIndexTransaction index =
        ProviderIndexTransaction.fromStoreTransaction(txn, syncIdIndex);
    index.openCursor().listen((idb.CursorWithValue cwv) {
      //print('deleting: ${cwv.primaryKey}');
      cwv.delete();
    });
  }
  */
}

/// A transaction on the stores of several record providers.
abstract class DbRecordProviderTransactionList extends ProviderTransactionList {
  DbRecordProvidersMixin _provider;

  /// Creates a write transaction list if [readWrite], a read one otherwise.
  factory DbRecordProviderTransactionList(
    DbRecordProvidersMixin provider,
    List<String> storeNames, [
    bool readWrite = false,
  ]) {
    if (readWrite) {
      return DbRecordProviderWriteTransactionList(provider, storeNames);
    } else {
      return DbRecordProviderReadTransactionList(provider, storeNames);
    }
  }

  //  DbRecordBaseProvider getRecordProvider(String storeName) =>      _provider.getRecordProvider(storeName);

  DbRecordProviderTransactionList._(
    DbRecordProvidersMixin provider,
    List<String> storeNames, [
    bool readWrite = false,
  ]) : _provider = provider,
       super(provider as Provider, storeNames, readWrite);
}

/// A read-only transaction on the stores of several record providers.
class DbRecordProviderReadTransactionList
    extends DbRecordProviderTransactionList {
  /// Creates a read-only transaction on [storeNames], the record providers of
  /// [provider].
  DbRecordProviderReadTransactionList(
    DbRecordProvidersMixin provider,
    List<String> storeNames,
  ) : super._(provider, storeNames, false);

  @override
  DbRecordProviderReadTransaction store(String storeName) {
    return DbRecordProviderReadTransaction.fromList(
      _provider.getRecordProvider(storeName)!,
      this,
      storeName,
    );
  }
}

/// A read-write transaction on the stores of several record providers.
class DbRecordProviderWriteTransactionList
    extends DbRecordProviderTransactionList {
  /// Creates a read-write transaction on [storeNames], the record providers of
  /// [provider].
  DbRecordProviderWriteTransactionList(
    DbRecordProvidersMixin provider,
    List<String> storeNames,
  ) : super._(provider, storeNames, true);

  @override
  DbRecordProviderTransaction store(String storeName) {
    return DbRecordProviderWriteTransaction.fromList(
      _provider.getRecordProvider(storeName)!,
      this,
      storeName,
    );
  }
}

/// Record providers by store name.
mixin DbRecordProvidersMapMixin {
  /// The record provider of each store name.
  late Map<String, DbRecordBaseProvider?> providerMap;

  /// Sets [provider] in every record provider.
  void initAll(Provider provider) {
    for (final recordProvider in providerMap.values) {
      recordProvider!.provider = provider;
    }
  }

  /// Returns the record provider of [storeName], null if none.
  DbRecordBaseProvider? getRecordProvider(String storeName) =>
      providerMap[storeName];

  /// Closes every record provider.
  void closeAll() {
    for (final recordProvider in recordProviders) {
      recordProvider.close();
    }
  }

  /// The record providers.
  Iterable<DbRecordBaseProvider> get recordProviders =>
      providerMap.values.cast<DbRecordBaseProvider>();
}

/// Transaction lists on the stores of record providers, mixed in a [Provider].
mixin DbRecordProvidersMixin {
  /// Returns a read-only transaction on [storeNames].
  DbRecordProviderReadTransactionList dbRecordProviderReadTransactionList(
    List<String> storeNames,
  ) => DbRecordProviderReadTransactionList(this, storeNames);

  /// Returns a read-write transaction on [storeNames].
  DbRecordProviderWriteTransactionList writeTransactionList(
    List<String> storeNames,
  ) => DbRecordProviderWriteTransactionList(this, storeNames);

  /// Same as [writeTransactionList].
  DbRecordProviderWriteTransactionList dbRecordProviderWriteTransactionList(
    List<String> storeNames,
  ) => writeTransactionList(storeNames);

  /// Returns the record provider of [storeName], null if none.
  DbRecordBaseProvider? getRecordProvider(String storeName);

  /// The record providers.
  Iterable<DbRecordBaseProvider> get recordProviders;
}
