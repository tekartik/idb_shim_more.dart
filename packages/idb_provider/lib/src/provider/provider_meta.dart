import 'package:collection/collection.dart';
import 'package:idb_shim/idb.dart';
import 'package:tekartik_common_utils/hash_code_utils.dart';

/// Key paths are equal: same String or same list of String (composite).
bool _keyPathEquals(Object? keyPath1, Object? keyPath2) =>
    const DeepCollectionEquality().equals(keyPath1, keyPath2);

/// The name and version of a database.
class ProviderDbMeta {
  /// The database name.
  final String name;

  /// The database version.
  final int version;

  /// Creates the meta of database [name] at [version], 1 by default.
  ProviderDbMeta(this.name, [int? version]) : version = version ?? 1;

  /// Returns a copy, [name] and [version] replaced when not null.
  ProviderDbMeta overrideMeta({String? name, int? version}) {
    name ??= this.name;
    version ??= this.version;
    return ProviderDbMeta(name, version);
  }

  @override
  int get hashCode => safeHashCode(name) * 17 + safeHashCode(version);

  @override
  bool operator ==(other) {
    if (other is ProviderDbMeta) {
      if (name != other.name) {
        return false;
      }
      if (version != other.version) {
        return false;
      }
      return true;
    }
    return false;
  }

  @override
  String toString() => '$name($version)';
}

/// An opened idb database.
class ProviderDb {
  Database? _database;

  /// The idb database, null once closed.
  Database? get database => _database;

  //Provider _provider;
  /// Wraps an opened idb database.
  ProviderDb(this._database);

  /// Creates the store of [meta], during an upgrade only.
  ProviderStore createStore(ProviderStoreMeta meta) {
    final objectStore = database!.createObjectStore(
      meta.name,
      keyPath: meta._keyPath,
      autoIncrement: meta.autoIncrement,
    );
    return ProviderStore(objectStore);
  }

  /// during onUpdateOnly
  /// return false if it does not exists
  bool deleteStore(String name) {
    // dev bug
    if (storeNames.contains(name)) {
      database!.deleteObjectStore(name);
      return true;
    }
    return false;
  }

  /// The names of the stores.
  Iterable<String> get storeNames {
    return database!.objectStoreNames;
  }

  ProviderDbMeta? _meta;

  /// The name and version of the database.
  ProviderDbMeta? get meta {
    _meta ??= ProviderDbMeta(database!.name, database!.version);

    return _meta;
  }

  /// The database version.
  int get version => meta!.version;

  /// Closes the database.
  void close() {
    database!.close();
    _database = null;
  }

  /// The factory that opened the database.
  IdbFactory get factory => _database!.factory;

  @override
  String toString() => '$_database';
}

/// A store row, without members.
class StoreRow<K, V> {}

/// The meta of the stores of a database.
class ProviderStoresMeta {
  /// The meta of each store.
  final Iterable<ProviderStoreMeta?> stores;

  /// Creates the meta of [stores].
  ProviderStoresMeta(this.stores);

  @override
  int get hashCode =>
      stores.length * 17 +
      (stores.isEmpty ? 0 : safeHashCode(stores.first.hashCode));

  @override
  bool operator ==(other) {
    if (other is ProviderStoresMeta) {
      return const UnorderedIterableEquality<Object?>().equals(
        stores,
        other.stores,
      );
    }
    return false;
  }

  @override
  String toString() => '$stores';
}

/// The name, key path, key generation and indexes of a store.
class ProviderStoreMeta {
  /// The store name.
  final String name;

  /// The key path, a String or, read from an existing store, a list of String
  /// (composite key path).
  final Object? _keyPath;

  /// Whether the store generates the keys.
  final bool autoIncrement;

  /// Creates the meta of store [name]; no key generation and no index by
  /// default.
  ProviderStoreMeta(
    String name, {
    String? keyPath,
    bool? autoIncrement,
    List<ProviderIndexMeta?>? indecies,
  }) : this._(name, keyPath, autoIncrement, indecies);

  ProviderStoreMeta._(
    this.name,
    this._keyPath,
    bool? autoIncrement,
    List<ProviderIndexMeta?>? indecies,
  ) : autoIncrement = (autoIncrement == true),
      indecies = (indecies == null) ? [] : indecies;

  /// The meta of the indexes.
  final List<ProviderIndexMeta?> indecies;

  /// The key path, throws for a composite key path (a list of String) read
  /// from an existing store.
  String? get keyPath => _keyPath as String?;

  /// Returns a copy with [indecies] as indexes.
  ProviderStoreMeta overrideIndecies(List<ProviderIndexMeta> indecies) {
    return ProviderStoreMeta._(name, _keyPath, autoIncrement, indecies);
  }

  @override
  int get hashCode {
    return safeHashCode(name);
  }

  @override
  bool operator ==(other) {
    if (other is ProviderStoreMeta) {
      if (other.name != name) {
        return false;
      }
      if (!_keyPathEquals(other._keyPath, _keyPath)) {
        return false;
      }
      if (other.autoIncrement != autoIncrement) {
        return false;
      }
      // order not important for index
      if (!(const UnorderedIterableEquality<Object?>().equals(
        indecies,
        other.indecies,
      ))) {
        return false;
      }
      return true;
    }
    return false;
  }

  @override
  String toString() =>
      '$name($_keyPath${autoIncrement ? ' auto' : ''}) $indecies';
}

/// Wraps an idb object store.
class ProviderStore {
  ProviderStoreMeta? _meta;

  /// The meta of the store and of its indexes, read once.
  ProviderStoreMeta? get meta {
    if (_meta == null) {
      final indecies = <ProviderIndexMeta?>[];
      for (final indexName in indexNames) {
        final index = this.index(indexName);
        indecies.add(index.meta);
      }
      _meta = ProviderStoreMeta._(
        objectStore.name,
        objectStore.keyPath,
        objectStore.autoIncrement,
        indecies,
      );
    }
    return _meta;
  }

  /// The idb object store.
  final ObjectStore objectStore;

  /// Wraps [objectStore].
  ProviderStore(this.objectStore);

  /// Creates the index of [meta], during an upgrade only.
  ProviderIndex createIndex(ProviderIndexMeta meta) {
    final index = objectStore.createIndex(
      meta.name,
      meta.keyPath,
      unique: meta.unique,
      multiEntry: meta.multiEntry,
    );
    return ProviderIndex(index);
  }

  /// Returns the number of records.
  Future<int> count() => objectStore.count();

  /// Returns the index [name].
  ProviderIndex index(String name) {
    final index = objectStore.index(name);
    return ProviderIndex(index);
  }

  /// Returns the value of [key], null if not found.
  Future<Object?> get(Object key) => objectStore.getObject(key);

  /// Adds or replaces [value], completes with its key.
  Future put(Object value, [Object? key]) => objectStore.put(value, key);

  /// Adds [value], completes with its key; fails if the key exists.
  Future add(Object value, [Object? key]) => objectStore.add(value, key);

  /// Deletes the record of [key].
  Future delete(Object key) => objectStore.delete(key);

  /// Deletes every record.
  Future clear() => objectStore.clear();

  /// The names of the indexes.
  List<String> get indexNames => objectStore.indexNames;
}

/// The name, key path and flags of an index.
class ProviderIndexMeta {
  /// The index name.
  final String name;

  /// The key path, a String or a list of String (composite).
  final Object keyPath;

  /// Whether two records cannot share a key.
  final bool unique;

  /// Whether an array key adds one entry per element.
  final bool multiEntry;

  /// Creates the meta of index [name] on [keyPath], not [unique] nor
  /// [multiEntry] by default.
  ProviderIndexMeta(this.name, this.keyPath, {bool? unique, bool? multiEntry})
    //
    : unique = (unique == true),
      multiEntry = (multiEntry == true);

  @override
  int get hashCode {
    // likely content will differ..
    return safeHashCode(name);
  }

  @override
  bool operator ==(other) {
    if (other is ProviderIndexMeta) {
      if (other.name != name) {
        return false;
      }
      if (!_keyPathEquals(other.keyPath, keyPath)) {
        return false;
      }
      if (other.unique != unique) {
        return false;
      }
      if (other.multiEntry != multiEntry) {
        return false;
      }
      return true;
    }
    return false;
  }

  @override
  String toString() =>
      '$name $keyPath${unique ? 'unique' : ''}${multiEntry ? 'multi' : ''}';
}

/// Wraps an idb index.
class ProviderIndex {
  ProviderIndexMeta? _meta;

  /// The meta of the index, read once.
  ProviderIndexMeta? get meta {
    _meta ??= ProviderIndexMeta(
      index.name,
      index.keyPath,
      unique: index.unique,
      multiEntry: index.multiEntry,
    );

    return _meta;
  }

  /// The idb index.
  final Index index;

  /// Wraps [index].
  ProviderIndex(this.index);

  /// Returns the number of records in the index.
  Future<int> count() => index.count();
}
