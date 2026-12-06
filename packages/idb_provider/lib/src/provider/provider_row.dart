import 'package:collection/collection.dart';
import 'package:idb_shim/idb.dart';
import 'package:tekartik_common_utils/hash_code_utils.dart';

abstract class _BaseRow<K, V> {
  K? key;
  V? value;

  _BaseRow();
  _BaseRow.from(this.key, this.value);

  @override
  int get hashCode => safeHashCode(key);

  @override
  String toString() => '$key: $value';

  @override
  bool operator ==(Object other) {
    if (other is _BaseRow && other.runtimeType == runtimeType) {
      return (key == other.key) && (value == other.value);
    }
    return false;
  }
}

abstract class _BaseMapRow<K> extends _BaseRow<K, Map> {
  _BaseMapRow.from(K super.key, Map super.map) : super.from();

  @override
  int get hashCode => value?.hashCode ?? 0;
  @override
  bool operator ==(other) {
    if (other is _BaseMapRow) {
      return const MapEquality<Object?, Object?>().equals(value, other.value);
    }
    return false;
  }

  dynamic operator [](String key) => value![key];
}

/// A map row with a String key.
class StringMapRow extends _BaseMapRow<String> {
  /// Creates a row of a key and a map.
  StringMapRow.from(super.key, super.value) : super.from();
}

/// A map row with an int key.
class IntMapRow extends _BaseMapRow<int> {
  /// Creates a row of a key and a map.
  IntMapRow.from(super.key, super.value) : super.from();
}

/// Creates rows of type [T] from keys and values.
// ignore: library_private_types_in_public_api
abstract class ProviderRowFactory<T extends _BaseRow<K, V>, K, V> {
  /// Creates a row of [key] and [value].
  T newRow(K key, V value);

  /// Creates the row at the position of [cwv].
  T cursorWithValueRow(CursorWithValue cwv) =>
      newRow(cwv.primaryKey as K, cwv.value as V);
}

/// Creates [IntMapRow]s.
class IntMapProviderRowFactory extends ProviderRowFactory<IntMapRow, int, Map> {
  @override
  IntMapRow newRow(int key, Map value) {
    return IntMapRow.from(key, value);
  }
}

/// The [IntMapProviderRowFactory].
final IntMapProviderRowFactory intMapProviderRawFactory =
    IntMapProviderRowFactory();

/// Creates [StringMapRow]s.
class StringMapProviderRowFactory
    extends ProviderRowFactory<StringMapRow, String, Map> {
  @override
  StringMapRow newRow(String key, Map value) {
    return StringMapRow.from(key, value);
  }
}
