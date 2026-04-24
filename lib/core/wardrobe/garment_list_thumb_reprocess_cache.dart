import 'dart:collection';
import 'dart:typed_data';

/// [GarmentSignedImage] 重裁边后的缩略内存缓存，避免网格重复 [compute]。
class GarmentListThumbReprocessCache {
  GarmentListThumbReprocessCache._();

  static const int _maxEntries = 64;
  static final ListQueue<String> _order = ListQueue<String>();
  static final Map<String, Uint8List> _map = <String, Uint8List>{};

  static void clear() {
    _order.clear();
    _map.clear();
  }

  static Uint8List? get(String imagePath) {
    final String k = imagePath.trim();
    if (k.isEmpty) {
      return null;
    }
    return _map[k];
  }

  static void put(String imagePath, Uint8List bytes) {
    final String k = imagePath.trim();
    if (k.isEmpty) {
      return;
    }
    if (_map.length >= _maxEntries && !_map.containsKey(k)) {
      final String old = _order.removeFirst();
      _map.remove(old);
    }
    if (_map.containsKey(k)) {
      _order.remove(k);
    }
    _order.addLast(k);
    _map[k] = bytes;
  }
}
