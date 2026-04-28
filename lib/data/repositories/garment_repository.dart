import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase/supabase_credentials.dart';
import '../../core/wardrobe/garment_constants.dart';
import '../models/garment.dart';

/// Private bucket; 原图 `{owner_user_id}/{garment_id}_original.{ext}`，同家庭成员可经 RLS/Storage 策略访问他人在其文件夹下的对象。
const String kGarmentImageBucket = 'garment-images';

/// 列表页仅需展示与排序字段，减小 PostgREST 响应体。
const String kGarmentListSelectColumns =
    'id, user_id, name, category, garment_type_tags, key_attributes, member_labels, image_path, image_path_master, image_path_thumb, created_at, purchased_at';

class _CachedSignedUrl {
  _CachedSignedUrl(this.url, this.validUntil);
  final String url;
  final DateTime validUntil;
}

/// 同一路径的签名 URL 短缓存 + 进行中去重，减轻衣帽库等大量缩略图时的 Supabase 压力。
final Map<String, _CachedSignedUrl> _garmentSignedUrlMemoryCache =
    <String, _CachedSignedUrl>{};
final Map<String, Future<String>> _garmentSignedUrlInFlight =
    <String, Future<String>>{};

class GarmentRepository {
  GarmentRepository({SupabaseClient? client})
      : _client = client ??
            (SupabaseCredentials.isConfigured
                ? Supabase.instance.client
                : null);

  final SupabaseClient? _client;

  /// Returns count per category key（衣服 / 裤子 / 外套 / 鞋 / 包）.
  /// 行级可见性由 RLS 决定：本人及同家庭衣物。
  Future<Map<String, int>> categoryCounts() async {
    final SupabaseClient? c = _client;
    final String? uid = c?.auth.currentUser?.id;
    if (c == null || uid == null) {
      return <String, int>{};
    }
    final List<dynamic> rows = await c.from('garments').select('category');
    final Map<String, int> out = <String, int>{};
    for (final dynamic row in rows) {
      if (row is! Map<String, dynamic>) {
        continue;
      }
      final String? cat = row['category'] as String?;
      if (cat == null || cat.isEmpty) {
        continue;
      }
      out[cat] = (out[cat] ?? 0) + 1;
    }
    return out;
  }

  Future<Garment?> getById(String garmentId) async {
    final SupabaseClient? c = _client;
    final String? uid = c?.auth.currentUser?.id;
    if (c == null || uid == null) {
      return null;
    }
    final Map<String, dynamic>? row =
        await c.from('garments').select().eq('id', garmentId).maybeSingle();
    if (row == null) {
      return null;
    }
    return Garment.fromJson(row);
  }

  Future<Garment> insertGarment({
    String? id,
    required String name,
    required String category,
    String? typeDetail,
    List<String> garmentTypeTags = const <String>[],
    List<String> keyAttributes = const <String>[],
    String? sizeLabel,
    double? warmth,
    List<String> seasons = const <String>[],
    List<String> styles = const <String>[],
    String? frequency,
    String? washStatus,
    String? color,
    String? material,
    List<String> memberLabels = const <String>[],
    DateTime? purchasedAt,
    String? imagePath,
  }) async {
    final SupabaseClient? c = _client;
    final String? uid = c?.auth.currentUser?.id;
    if (c == null || uid == null) {
      throw StateError('Not signed in');
    }
    final String? resolvedId = id?.trim();
    final Map<String, dynamic> payload = <String, dynamic>{
      'user_id': uid,
      if (resolvedId != null && resolvedId.isNotEmpty) 'id': resolvedId,
      ...Garment(
        id: '',
        userId: uid,
        name: name,
        category: category,
        typeDetail: typeDetail,
        garmentTypeTags: garmentTypeTags,
        keyAttributes: keyAttributes,
        sizeLabel: sizeLabel,
        warmth: warmth,
        seasons: seasons,
        styles: styles,
        frequency: frequency,
        washStatus: washStatus,
        color: color,
        material: material,
        memberLabels: memberLabels,
        purchasedAt: purchasedAt,
        imagePath: imagePath,
      ).toInsertJson(),
    };
    final Map<String, dynamic> row =
        await c.from('garments').insert(payload).select().single();
    return Garment.fromJson(row);
  }

  /// 更新已存在衣物（不含 `user_id` 变更）；由 RLS 校验是否可改。
  Future<Garment> updateGarment({
    required String id,
    required String name,
    required String category,
    String? typeDetail,
    List<String> garmentTypeTags = const <String>[],
    List<String> keyAttributes = const <String>[],
    String? sizeLabel,
    double? warmth,
    List<String> seasons = const <String>[],
    List<String> styles = const <String>[],
    String? frequency,
    String? washStatus,
    String? color,
    String? material,
    List<String> memberLabels = const <String>[],
    DateTime? purchasedAt,
  }) async {
    final SupabaseClient? c = _client;
    if (c == null) {
      throw StateError('Supabase not configured');
    }
    if (c.auth.currentUser == null) {
      throw StateError('Not signed in');
    }
    final Map<String, dynamic> patch = <String, dynamic>{
      'name': name,
      'category': category,
      'type_detail': typeDetail,
      'garment_type_tags': garmentTypeTags,
      'key_attributes': keyAttributes,
      'size_label': sizeLabel,
      'warmth': warmth,
      'seasons': seasons,
      'styles': styles,
      'frequency': frequency,
      'wash_status': washStatus,
      'color': color,
      'material': material,
      'member_labels': memberLabels,
      'purchased_at': purchasedAt?.toUtc().toIso8601String(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    patch.removeWhere((String _, dynamic v) => v == null);
    final Map<String, dynamic> row = await c
        .from('garments')
        .update(patch)
        .eq('id', id)
        .select()
        .single();
    return Garment.fromJson(row);
  }

  Future<void> setGarmentImagePaths(
    String garmentId, {
    required String originalPath,
    String? masterPath,
    String? thumbPath,
  }) async {
    final SupabaseClient? c = _client;
    final String? uid = c?.auth.currentUser?.id;
    if (c == null || uid == null) {
      throw StateError('Not signed in');
    }
    final Map<String, dynamic> patch = <String, dynamic>{
      'image_path': originalPath,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (masterPath != null && masterPath.trim().isNotEmpty) {
      patch['image_path_master'] = masterPath.trim();
    }
    if (thumbPath != null && thumbPath.trim().isNotEmpty) {
      patch['image_path_thumb'] = thumbPath.trim();
    }
    await c.from('garments').update(patch).eq('id', garmentId);
  }

  /// Uploads bytes to [storagePath] and returns the same path for storing on [Garment.imagePath].
  Future<void> uploadGarmentImageBytes({
    required String storagePath,
    required Uint8List bytes,
    required String contentType,
  }) async {
    final SupabaseClient? c = _client;
    if (c == null) {
      throw StateError('Supabase not configured');
    }
    await c.storage.from(kGarmentImageBucket).uploadBinary(
          storagePath,
          bytes,
          fileOptions: FileOptions(
            contentType: contentType,
            upsert: true,
          ),
        );
  }

  /// 已登录会话从 [kGarmentImageBucket] 下载对象（虚拟试穿：避免 Coze 服务器拉 Supabase 外链超时）。
  Future<Uint8List> downloadGarmentStorageObject(String storagePath) async {
    final SupabaseClient? c = _client;
    if (c == null) {
      throw StateError('Supabase not configured');
    }
    final String key = storagePath.trim();
    if (key.isEmpty) {
      throw StateError('Empty storage path');
    }
    return c.storage.from(kGarmentImageBucket).download(key);
  }

  /// 供「仅手动清除」时配合磁盘图片缓存使用。
  static void clearSignedUrlMemoryCache() {
    _garmentSignedUrlMemoryCache.clear();
    _garmentSignedUrlInFlight.clear();
  }

  Future<String> createSignedImageUrl(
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
    final _CachedSignedUrl? hit = _garmentSignedUrlMemoryCache[key];
    if (hit != null && hit.validUntil.isAfter(now)) {
      return hit.url;
    }
    final Future<String>? waiting = _garmentSignedUrlInFlight[key];
    if (waiting != null) {
      return waiting;
    }
    final Future<String> created = () async {
      final String url = await c.storage
          .from(kGarmentImageBucket)
          .createSignedUrl(key, expiresInSeconds);
      final int margin = expiresInSeconds > 600 ? 300 : 60;
      final int ttl = (expiresInSeconds - margin).clamp(60, expiresInSeconds);
      _garmentSignedUrlMemoryCache[key] = _CachedSignedUrl(
        url,
        now.add(Duration(seconds: ttl)),
      );
      return url;
    }();
    _garmentSignedUrlInFlight[key] = created;
    try {
      return await created;
    } finally {
      _garmentSignedUrlInFlight.remove(key);
    }
  }

  Future<void> deleteGarment(String garmentId) async {
    final SupabaseClient? c = _client;
    final String? uid = c?.auth.currentUser?.id;
    if (c == null || uid == null) {
      throw StateError('Not signed in');
    }
    final Map<String, dynamic>? row = await c
        .from('garments')
        .select('image_path,image_path_master,image_path_thumb')
        .eq('id', garmentId)
        .maybeSingle();
    final String? imagePath = row?['image_path'] as String?;
    final String? imagePathMaster = row?['image_path_master'] as String?;
    final String? imagePathThumb = row?['image_path_thumb'] as String?;
    final List<String> toRemove = <String>[];
    if (imagePath != null && imagePath.isNotEmpty) {
      toRemove.add(imagePath);
    }
    if (imagePathMaster != null && imagePathMaster.isNotEmpty) {
      toRemove.add(imagePathMaster);
    }
    if (imagePathThumb != null && imagePathThumb.isNotEmpty) {
      toRemove.add(imagePathThumb);
    }
    if (toRemove.isNotEmpty) {
      await c.storage.from(kGarmentImageBucket).remove(toRemove);
    }
    await c.from('garments').delete().eq('id', garmentId);
  }

  /// [category] 与 `garments.category` 完全一致，传 null 表示全部。
  /// [onlyWearable] 为 true 时仅返回清洗状态为 [kWearableWashStatus] 的衣物（需行内含 `wash_status`）。
  /// 行级结果含本人与同家庭成员导入的衣物（由 Supabase RLS 控制）。
  /// [listViewOnly] 为 true 时只请求列表所需列，略减负载；为 false 时全列。
  Future<List<Garment>> listForCurrentUser({
    int limit = 50,
    String? category,
    bool onlyWearable = false,
    bool listViewOnly = true,
  }) async {
    final SupabaseClient? c = _client;
    final String? uid = c?.auth.currentUser?.id;
    if (c == null || uid == null) {
      return <Garment>[];
    }
    final String select = listViewOnly ? kGarmentListSelectColumns : '*';
    dynamic query = c.from('garments').select(select);
    if (category != null && category.isNotEmpty) {
      query = query.eq('category', category);
    }
    if (onlyWearable) {
      query = query.eq('wash_status', kWearableWashStatus);
    }
    final List<dynamic> rows = await query
        .order('created_at', ascending: false)
        .limit(limit);
    return rows
        .whereType<Map<String, dynamic>>()
        .map(Garment.fromJson)
        .toList();
  }

  /// 按 id 批量拉取（同家庭 RLS 下可见的衣物）；[ids] 去重、空表返回空列表。
  Future<List<Garment>> listByIds(List<String> ids) async {
    final List<String> unique = <String>[];
    final Set<String> seen = <String>{};
    for (final String id in ids) {
      final String t = id.trim();
      if (t.isEmpty || seen.contains(t)) {
        continue;
      }
      seen.add(t);
      unique.add(t);
    }
    if (unique.isEmpty) {
      return <Garment>[];
    }
    final SupabaseClient? c = _client;
    if (c == null) {
      return <Garment>[];
    }
    if (c.auth.currentUser?.id == null) {
      return <Garment>[];
    }
    final List<dynamic> rows = await c
        .from('garments')
        .select()
        .inFilter('id', unique);
    return rows
        .whereType<Map<String, dynamic>>()
        .map(Garment.fromJson)
        .toList();
  }

  /// 当前用户在 [garments] 上可见行数（与 RLS 一致，仅计数不拉全表）。
  Future<int> countForCurrentUser() async {
    final SupabaseClient? c = _client;
    if (c == null) {
      return 0;
    }
    if (c.auth.currentUser?.id == null) {
      return 0;
    }
    final int n = await c
        .from('garments')
        .count(CountOption.exact);
    return n;
  }
}
