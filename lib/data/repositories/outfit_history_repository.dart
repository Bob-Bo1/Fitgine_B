import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase/supabase_credentials.dart';
import '../models/outfit_history_row.dart';
import '../models/outfit_recommendation_result.dart';

const String kOutfitTryonBucket = 'outfit-tryon';

class _TryonCachedSignedUrl {
  _TryonCachedSignedUrl(this.url, this.validUntil);
  final String url;
  final DateTime validUntil;
}

final Map<String, _TryonCachedSignedUrl> _tryonSignedUrlMemoryCache =
    <String, _TryonCachedSignedUrl>{};
final Map<String, Future<String>> _tryonSignedUrlInFlight =
    <String, Future<String>>{};

Set<String> _garmentIdSetForCompare(Iterable<String> raw) {
  final Set<String> o = <String>{};
  for (final String x in raw) {
    final String t = x.trim();
    if (t.isNotEmpty) {
      o.add(t);
    }
  }
  return o;
}

/// Coze 远程图已拉取并写入 Storage 后的本地展示用签名 URL 与字节（省去相册再下载）。
class TryonImagePersistResult {
  TryonImagePersistResult({
    required this.displayImageUrl,
    required this.imageBytes,
  });

  final String displayImageUrl;
  final Uint8List imageBytes;
}

class OutfitHistoryRepository {
  OutfitHistoryRepository({SupabaseClient? client})
      : _client = client ??
            (SupabaseCredentials.isConfigured
                ? Supabase.instance.client
                : null);

  final SupabaseClient? _client;

  /// 与 [listForHistory] 相同，限制条数（智能穿搭横条等）。
  Future<List<OutfitHistoryRow>> listRecent({int limit = 20}) async {
    return listForHistory(limit: limit);
  }

  /// 穿搭库：仅用户已保存的记录。
  Future<List<OutfitHistoryRow>> listForLibrary({
    String? scene,
    int limit = 200,
  }) async {
    final SupabaseClient? c = _client;
    final String? uid = c?.auth.currentUser?.id;
    if (c == null || uid == null) {
      return <OutfitHistoryRow>[];
    }
    dynamic query = c
        .from('outfit_history')
        .select()
        .eq('user_id', uid)
        .eq('is_saved', true);
    if (scene != null && scene.isNotEmpty) {
      query = query.eq('scene', scene);
    }
    final List<dynamic> rows = await query
        .order('created_at', ascending: false)
        .limit(limit);
    return rows
        .whereType<Map<String, dynamic>>()
        .map(OutfitHistoryRow.fromJson)
        .toList();
  }

  /// 历史穿搭：全部生成记录（含未保存）。
  Future<List<OutfitHistoryRow>> listForHistory({
    String? scene,
    int limit = 200,
  }) async {
    final SupabaseClient? c = _client;
    final String? uid = c?.auth.currentUser?.id;
    if (c == null || uid == null) {
      return <OutfitHistoryRow>[];
    }
    dynamic query = c.from('outfit_history').select().eq('user_id', uid);
    if (scene != null && scene.isNotEmpty) {
      query = query.eq('scene', scene);
    }
    final List<dynamic> rows = await query
        .order('created_at', ascending: false)
        .limit(limit);
    return rows
        .whereType<Map<String, dynamic>>()
        .map(OutfitHistoryRow.fromJson)
        .toList();
  }

  /// 插入一条生成记录（默认未加入穿搭库）。返回行 id；失败返回 null。
  Future<String?> insertOutfit({
    required String title,
    String emoji = '👔',
    String? note,
    String? scene,
    List<String> garmentIds = const <String>[],
    OutfitMeta? outfitMeta,
    String? reason,
    bool isSaved = false,
  }) async {
    final SupabaseClient? c = _client;
    final String? uid = c?.auth.currentUser?.id;
    if (c == null || uid == null) {
      return null;
    }
    final Map<String, dynamic> row = <String, dynamic>{
      'user_id': uid,
      'title': title,
      'emoji': emoji,
      'note': note,
      'is_saved': isSaved,
    };
    if (scene != null && scene.trim().isNotEmpty) {
      row['scene'] = scene.trim();
    }
    final List<String> ids = <String>[];
    final Set<String> seen = <String>{};
    for (final String id in garmentIds) {
      final String t = id.trim();
      if (t.isNotEmpty && !seen.contains(t)) {
        seen.add(t);
        ids.add(t);
      }
    }
    if (ids.isNotEmpty) {
      row['garment_ids'] = ids;
    }
    if (outfitMeta != null) {
      row['outfit_meta'] = outfitMeta.toJson();
    }
    if (reason != null && reason.trim().isNotEmpty) {
      row['reason'] = reason.trim();
    }
    final Map<String, dynamic> inserted = await c
        .from('outfit_history')
        .insert(row)
        .select('id')
        .single();
    return inserted['id'] as String?;
  }

  /// 是否已有「已加入衣帽库」的记录与 [garmentIds] 衣物集合相同（无序比较）。
  Future<bool> anySavedOutfitMatchesGarmentIds(List<String> garmentIds) async {
    final Set<String> target = _garmentIdSetForCompare(garmentIds);
    if (target.isEmpty) {
      return false;
    }
    final List<OutfitHistoryRow> saved = await listForLibrary(limit: 500);
    for (final OutfitHistoryRow row in saved) {
      if (_garmentIdSetForCompare(row.garmentIds) == target) {
        return true;
      }
    }
    return false;
  }

  Future<String> createSignedOutfitTryonUrl(
    String storagePath, {
    int expiresInSeconds = 3600,
  }) async {
    final SupabaseClient? c = _client;
    if (c == null) {
      throw StateError('Supabase not configured');
    }
    final String key = storagePath.trim();
    if (key.isEmpty) {
      throw StateError('Empty storage path');
    }
    final DateTime now = DateTime.now();
    final _TryonCachedSignedUrl? hit = _tryonSignedUrlMemoryCache[key];
    if (hit != null && hit.validUntil.isAfter(now)) {
      return hit.url;
    }
    final Future<String>? waiting = _tryonSignedUrlInFlight[key];
    if (waiting != null) {
      return waiting;
    }
    final Future<String> created = () async {
      final String url = await c.storage
          .from(kOutfitTryonBucket)
          .createSignedUrl(key, expiresInSeconds);
      final int margin = expiresInSeconds > 600 ? 300 : 60;
      final int ttl = (expiresInSeconds - margin).clamp(60, expiresInSeconds);
      _tryonSignedUrlMemoryCache[key] = _TryonCachedSignedUrl(
        url,
        now.add(Duration(seconds: ttl)),
      );
      return url;
    }();
    _tryonSignedUrlInFlight[key] = created;
    try {
      return await created;
    } finally {
      _tryonSignedUrlInFlight.remove(key);
    }
  }

  /// 从 Coze 等处下载试穿图，写入 Storage，并更新 `outfit_history`（清除外链 URL）。
  Future<TryonImagePersistResult?> persistVirtualTryonFromRemoteUrl({
    required String outfitHistoryId,
    required String remoteImageUrl,
  }) async {
    final SupabaseClient? c = _client;
    final String? uid = c?.auth.currentUser?.id;
    if (c == null || uid == null) {
      return null;
    }
    final String hid = outfitHistoryId.trim();
    if (hid.isEmpty) {
      return null;
    }
    final String trimmedUrl = remoteImageUrl.trim();
    if (trimmedUrl.isEmpty) {
      return null;
    }
    final http.Response res = await http.get(Uri.parse(trimmedUrl));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      return null;
    }
    final Uint8List bytes = res.bodyBytes;
    if (bytes.isEmpty) {
      return null;
    }
    final String ext = _tryonExtFromResponse(res, trimmedUrl);
    final String contentType = _contentTypeForTryonExt(ext);
    final String path = '$uid/$hid/virtual_tryon.$ext';
    await c.storage.from(kOutfitTryonBucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            contentType: contentType,
            upsert: true,
          ),
        );
    await c.from('outfit_history').update(<String, dynamic>{
      'virtual_tryon_storage_path': path,
      'virtual_tryon_image_url': null,
    }).eq('id', hid).eq('user_id', uid);
    final String signed = await createSignedOutfitTryonUrl(path);
    return TryonImagePersistResult(
      displayImageUrl: signed,
      imageBytes: bytes,
    );
  }

  Future<OutfitHistoryRow?> getById(String id) async {
    final SupabaseClient? c = _client;
    final String? uid = c?.auth.currentUser?.id;
    if (c == null || uid == null || id.trim().isEmpty) {
      return null;
    }
    final Map<String, dynamic>? row = await c
        .from('outfit_history')
        .select()
        .eq('id', id.trim())
        .eq('user_id', uid)
        .maybeSingle();
    if (row == null) {
      return null;
    }
    return OutfitHistoryRow.fromJson(row);
  }

  /// 更新穿搭详情（标题、场景、扩展 meta）；不修改 `note` 列。成功则返回最新行。
  Future<OutfitHistoryRow?> updateOutfitDetails({
    required String id,
    required String title,
    String? scene,
    OutfitMeta? outfitMeta,
  }) async {
    final SupabaseClient? c = _client;
    final String? uid = c?.auth.currentUser?.id;
    if (c == null || uid == null || id.trim().isEmpty) {
      return null;
    }
    final String t = title.trim();
    if (t.isEmpty) {
      return null;
    }
    final Map<String, dynamic> patch = <String, dynamic>{
      'title': t,
    };
    final String? sc = scene?.trim();
    if (sc != null && sc.isNotEmpty) {
      patch['scene'] = sc;
    }
    if (outfitMeta != null) {
      patch['outfit_meta'] = outfitMeta.toJson();
    }
    await c.from('outfit_history').update(patch).eq('id', id).eq('user_id', uid);
    return getById(id);
  }

  Future<void> setSaved(String id, {required bool isSaved}) async {
    final SupabaseClient? c = _client;
    final String? uid = c?.auth.currentUser?.id;
    if (c == null || uid == null || id.trim().isEmpty) {
      return;
    }
    await c.from('outfit_history').update(<String, dynamic>{
      'is_saved': isSaved,
    }).eq('id', id).eq('user_id', uid);
  }

  Future<void> updateVirtualTryonUrl(String id, String? url) async {
    final SupabaseClient? c = _client;
    final String? uid = c?.auth.currentUser?.id;
    if (c == null || uid == null || id.trim().isEmpty) {
      return;
    }
    final String? v = url?.trim();
    await c.from('outfit_history').update(<String, dynamic>{
      'virtual_tryon_image_url': (v == null || v.isEmpty) ? null : v,
    }).eq('id', id).eq('user_id', uid);
  }

  /// 兼容旧调用：无衣物与 meta，仅标题/备注。
  Future<void> addSample({
    required String title,
    String emoji = '👔',
    String? note,
    String? scene,
  }) async {
    await insertOutfit(
      title: title,
      emoji: emoji,
      note: note,
      scene: scene,
    );
  }
}

String _tryonExtFromResponse(http.Response res, String url) {
  final String ct = res.headers['content-type']?.toLowerCase() ?? '';
  if (ct.contains('png')) {
    return 'png';
  }
  if (ct.contains('webp')) {
    return 'webp';
  }
  if (ct.contains('jpeg') || ct.contains('jpg')) {
    return 'jpg';
  }
  final String u = url.toLowerCase();
  if (u.contains('.png')) {
    return 'png';
  }
  if (u.contains('.webp')) {
    return 'webp';
  }
  return 'jpg';
}

String _contentTypeForTryonExt(String ext) {
  switch (ext) {
    case 'png':
      return 'image/png';
    case 'webp':
      return 'image/webp';
    default:
      return 'image/jpeg';
  }
}
