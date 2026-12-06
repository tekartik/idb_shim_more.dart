import 'package:idb_shim/idb.dart';
import 'package:tekartik_common_utils/common_utils_import.dart';
import 'package:tekartik_idb_provider/provider.dart';

/// A transaction on an index of a store.
class ProviderIndexTransaction<K, V> extends Object
    with ProviderSourceTransactionMixin<K, V?> {
  /// Completes when the transaction completes.
  Future get completed => _store!.completed;

  ProviderStoreTransaction<K, V>? _store;

  /// The transaction on the store of the index.
  ProviderStoreTransaction<K, V>? get store => _store;

  /// Creates a transaction on the index [indexName] of a store transaction.
  ProviderIndexTransaction.fromStoreTransaction(this._store, String indexName) {
    _index = _store!.store!.index(indexName);
  }
  //ProviderIndex get index => _index;
  //ProviderStore get store => this;
  //ProviderStore get store => super._store;

  @override
  Future<V?> get(K key) async {
    return await _index.index.get(key!) as V?;
  }

  /// Returns the primary key of the first record of the index key [key], null
  /// if none.
  Future getKey(K key) {
    return _index.index.getKey(key!);
  }

  late ProviderIndex _index;

  /// Creates a transaction on the index [indexName] of [storeName], read-only
  /// unless [readWrite].
  ProviderIndexTransaction(
    Provider provider,
    String storeName,
    String indexName, [
    bool readWrite = false,
  ]) //
  {
    _store = ProviderStoreTransaction(provider, storeName, readWrite);
    _index = _store!.store!.index(indexName);
  }

  @override
  Future<int> count() => _index.count();

  @override
  Stream<CursorWithValue> openRawCursor({K? key, String? direction}) {
    return _index.index.openCursor(
      //
      key: key,
      direction: direction,
    );
  }

  // @override
  /// Opens a key cursor, on [key] when set, in the idb [direction].
  Stream<Cursor> openRawKeyCursor({K? key, String? direction}) {
    return _index.index.openKeyCursor(
      //
      key: key,
      direction: direction,
    );
  }

  /// Opens a key cursor, on [key] when set, in reverse order if [reverse],
  /// skipping [offset] records and stopping after [limit].
  Stream<Cursor> openKeyCursor({
    K? key,
    bool reverse = false,
    int? limit,
    int? offset,
  }) {
    final direction = reverse ? idbDirectionPrev : null;
    final stream = openRawKeyCursor(key: key, direction: direction);
    return _limitOffsetStream(stream, limit: limit, offset: offset);
  }

  //@override
  /// Opens a cursor, on [key] when set, in reverse order if [reverse], skipping
  /// [offset] records and stopping after [limit].
  Stream<CursorWithValue> openCursor({
    K? key,
    bool reverse = false,
    int? limit,
    int? offset,
  }) {
    final direction = reverse ? idbDirectionPrev : null;
    final stream = openRawCursor(key: key, direction: direction);
    return _limitOffsetStream(stream, limit: limit, offset: offset);
  }
}

/// A store transaction on untyped keys and values.
class RawProviderStoreTransaction
    extends ProviderStoreTransaction<Object, Object> {
  /// Creates a transaction on [storeName], read-only unless [readWrite].
  RawProviderStoreTransaction(
    super.provider,
    super.storeName, [
    super.readWrite,
  ]);
}

/// A transaction on a store, its keys [K] and its values [V].
class ProviderStoreTransaction<K, V>
    extends ProviderStoreTransactionBase<K, V> {
  /// Creates a transaction on [storeName], read-only unless [readWrite].
  @protected
  ProviderStoreTransaction(super.provider, super.storeName, [super.readWrite]);

  /// Creates the transaction on [storeName] of [list].
  @protected
  ProviderStoreTransaction.fromList(
    ProviderTransactionList list,
    String storeName,
  ) : super._() {
    _transaction = list._transaction;
    _mode = list._mode;
    _store = ProviderStore(_transaction!.objectStore(storeName));
  }
}

/// A mixin without members.
class WriteTransactionMixin {}

/// Adds, puts and gets the values of a store.
abstract class ProviderWritableSourceTransactionMixin<K, V>
    implements
        ProviderSourceTransaction<K, V>,
        ProviderWritableSourceTransaction<K, V> {
  late ProviderStore _store;

  @override
  Future<K> add(V value, [K? key]) async {
    return await _store.objectStore.add(value!, key) as K;
  }

  @override
  Future<K> put(V value, [K? key]) async {
    return await _store.objectStore.put(value!, key) as K;
  }

  @override
  Future<V?> get(K key) async {
    return await _store.objectStore.getObject(key!) as V?;
  }
}

/// A store or an index, read by key.
abstract class ProviderSourceTransaction<K, V> {
  /// Get an object by key
  Future<V?> get(K key);
}

/// Counts and cursors of a store or an index.
mixin ProviderSourceTransactionMixin<K, V>
    implements ProviderSourceTransaction<K, V> {
  //Future<V?> get(K key);
  /// Returns the number of records.
  Future<int> count();

  /// Opens a cursor in the idb [direction].
  Stream<CursorWithValue> openRawCursor({String? direction});

  Stream<T> _limitOffsetStream<T extends Cursor>(
    Stream<T> rawStream, {
    int? limit,
    int? offset,
  }) {
    final ctlr = StreamController<T>(sync: true);

    var count = 0;
    // Skipped once, by the first advance.
    var toSkip = offset ?? 0;

    void close() {
      if (!ctlr.isClosed) {
        ctlr.close();
      }
    }

    void onCursorValue(T c) {
      if (toSkip > 0) {
        var skip = toSkip;
        toSkip = 0;
        c.advance(skip);
      } else {
        if (limit != null) {
          if (count >= limit) {
            // stop here
            close();
            return;
          }
        }
        ctlr.add(c);
        count++;
        c.next();
      }
    }

    rawStream.listen(
      onCursorValue,
      onDone: () {
        close();
      },
    );

    //}).asFuture() {
    return ctlr.stream;
  }
}

/// A store, read and written by key.
abstract class ProviderWritableSourceTransaction<K, V>
    implements ProviderSourceTransaction<K, V> {
  /// Add an object
  Future<K> add(V value, [K? key]);

  /// Put an object
  Future<K> put(V value, [K? key]);
}

/// The base of the store transactions.
class ProviderStoreTransactionBase<K, V> extends ProviderTransaction
    with
        ProviderStoreTransactionMixin<K, V>,
        ProviderSourceTransactionMixin<K, V> {
  ProviderStore? _store;

  // not recommended though
  //@deprecated
  @override
  ProviderStore? get store => _store;

  ProviderStoreTransactionBase._();

  /// Creates a transaction on [storeName], read-only unless [readWrite].
  ProviderStoreTransactionBase(
    Provider provider,
    String storeName, [
    bool readWrite = false,
  ]) {
    _mode = readWrite ? idbModeReadWrite : idbModeReadOnly;

    try {
      _transaction = provider.db!.database!.transaction(storeName, _mode!);
    } catch (e) {
      // typically db might have been closed so add some debug information
      if (provider.isClosed) {
        // ignore: avoid_print
        print('database has been closed');
      }
      rethrow;
    }
    _store = ProviderStore(_transaction!.objectStore(storeName));
  }

  @override
  Stream<CursorWithValue> openRawCursor({String? direction}) {
    return store!.objectStore.openCursor(
      //
      direction: direction,
    );
  }

  /// Opens a cursor, in reverse order if [reverse], skipping [offset] records
  /// and stopping after [limit].
  Stream<CursorWithValue> openCursor({
    bool reverse = false,
    int? limit,
    int? offset,
  }) {
    final direction = reverse ? idbDirectionPrev : null;
    final stream = openRawCursor(direction: direction);
    return _limitOffsetStream(stream, limit: limit, offset: offset);
  }
}

/// Reads and writes the store of a transaction.
mixin ProviderStoreTransactionMixin<K, V> {
  /// The store of the transaction.
  ProviderStore? get store;

  /// Returns a transaction on the index [name] of the store.
  ProviderIndexTransaction<K, V> index(String name) =>
      ProviderIndexTransaction.fromStoreTransaction(
        this as ProviderStoreTransaction<K, V>,
        name,
      );

  /// Returns the number of records.
  Future<int> count() => store!.count();

  /// Returns the value of [key], null if not found.
  Future<V?> get(K key) async {
    final value = await store!.get(key!);
    return value as V?;
  }

  /// Adds [value], completes with its key; fails if the key exists.
  Future<K> add(V value, [K? key]) async =>
      (await store!.add(value!, key)) as K;

  /// Adds or replaces [value], completes with its key.
  Future<K> put(V value, [K? key]) async =>
      (await store!.put(value!, key)) as K;

  /// Deletes the record of [key].
  Future delete(K key) => store!.delete(key!);

  /// Deletes every record.
  Future clear() => store!.clear();
}

//class _ProviderStoreInTransactionList extends Object with ProviderStoreTransactionMixin {
//  final ProviderStore store;
//  _ProviderStoreInTransactionList(this.store);
//}

/// A transaction on several stores.
class ProviderTransactionList extends ProviderTransaction {
  /// Creates a transaction on [storeNames], read-only unless [readWrite].
  ProviderTransactionList(
    Provider provider,
    Iterable<String> storeNames, [
    bool readWrite = false,
  ]) {
    _mode = readWrite ? idbModeReadWrite : idbModeReadOnly;
    _transaction = provider.db!.database!.transactionList(
      storeNames.toList(),
      _mode!,
    );
  }

  /// Returns the transaction on [storeName], part of this one.
  ProviderStoreTransaction store(String storeName) {
    return ProviderStoreTransaction.fromList(this, storeName);
  }

  /// Returns the transaction on the index [indexName] of [storeName].
  ProviderIndexTransaction index(String storeName, String indexName) =>
      store(storeName).index(indexName);
}

/// An idb transaction and its mode.
class ProviderTransaction {
  //Provider _provider;
  Transaction? _transaction;
  String? _mode;

  /// Whether the transaction is read-write.
  bool get readWrite => _mode == idbModeReadWrite;

  /// Whether the transaction is read-only.
  bool get readOnly => _mode == idbModeReadOnly;

  /// Completes when the transaction completes.
  Future<void> get completed => _transaction!.completed;

  //
  //  Future<int> add(Map<String, dynamic> data) {
  //    if (_store != null) {
  //      return _store.add(data);
  //    }
  //    // should crash then
  //    return null;
  //  }
  //
  //  Future<Map<String, dynamic>> getById(int id) {
  //    if (_index != null) {
  //      return _index.get(id);
  //
  //    } else if (_store != null) {
  //      return _store.getObject(id);
  //    }
  //    // should crash then
  //    return null;
  //  }
}
