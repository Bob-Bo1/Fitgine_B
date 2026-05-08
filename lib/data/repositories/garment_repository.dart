import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase/supabase_credentials.dart';
import '../models/garment.dart';

const String kGarmentImageBucket = 'garment-images';

const String kGarmentListSelectColumns =
    'id, user_id, name, category, garment_type_tags, key_attributes, member_labels, image_path, image_path_master, image_path_thumb, created_at, purchased_at';

class _CachedSignedUrl {
  _CachedSignedUrl(this.url, this.validUntil);
  final String url;
  final DateTime validUntil;
}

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

  Future<List<Garment>> listForCurrentUser({
    int limit = 50,
    String? category,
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
    final List<dynamic> rows = await query
        .order('created_at', ascending: false)
        .limit(limit);
    return rows
        .whereType<Map<String, dynamic>>()
        .map(Garment.fromJson)
        .toList();
  }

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
