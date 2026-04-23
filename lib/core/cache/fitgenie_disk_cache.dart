import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 本机持久化 JSON（应用支持目录下 `fitgenie_supa_cache/`），仅由 [UserManagedCache.clearAll] 显式清理。
class FitgenieDiskCache {
  FitgenieDiskCache._();

  static const String _rootFolder = 'fitgenie_supa_cache';

  static Future<Directory> _root() async {
    final Directory d = await getApplicationSupportDirectory();
    final Directory r = Directory(p.join(d.path, _rootFolder));
    if (!r.existsSync()) {
      r.createSync(recursive: true);
    }
    return r;
  }

  static Future<String> _pathFor(String relativePath) async {
    final Directory root = await _root();
    return p.join(root.path, relativePath);
  }

  static Future<void> writeJson(
    String relativePath,
    Map<String, dynamic> data,
  ) async {
    try {
      final String full = await _pathFor(relativePath);
      final File f = File(full);
      final Directory parent = f.parent;
      if (!parent.existsSync()) {
        parent.createSync(recursive: true);
      }
      await f.writeAsString(jsonEncode(data), flush: true);
    } catch (_) {
      // 非致命
    }
  }

  static Future<Map<String, dynamic>?> readJson(String relativePath) async {
    try {
      final String full = await _pathFor(relativePath);
      final File f = File(full);
      if (!f.existsSync()) {
        return null;
      }
      final String s = f.readAsStringSync();
      final Object? o = jsonDecode(s);
      if (o is Map<String, dynamic>) {
        return o;
      }
      if (o is Map) {
        return o.map(
          (dynamic k, dynamic v) => MapEntry(k.toString(), v),
        );
      }
    } catch (_) {
      // ignore
    }
    return null;
  }

  /// 删除 [relativePath] 单文件，或 [prefix] 目录下所有内容。
  static Future<void> remove({String? relativeFile, String? prefix}) async {
    try {
      final Directory root = await _root();
      if (relativeFile != null) {
        final File f = File(p.join(root.path, relativeFile));
        if (f.existsSync()) {
          await f.delete();
        }
        return;
      }
      if (prefix != null) {
        final String abs = p.join(root.path, prefix);
        final Directory dir = Directory(abs);
        if (dir.existsSync()) {
          await dir.delete(recursive: true);
        }
      }
    } catch (_) {
      // ignore
    }
  }

  static Future<void> clearSupabaseCacheDirectory() async {
    try {
      final Directory d = await getApplicationSupportDirectory();
      final Directory r = Directory(p.join(d.path, _rootFolder));
      if (r.existsSync()) {
        await r.delete(recursive: true);
      }
    } catch (_) {
      // ignore
    }
  }
}
