import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase/supabase_credentials.dart';
import '../../core/wardrobe/garment_constants.dart';
import '../models/garment.dart';

/// Private bucket; 原图 `{user_id}/{garment_id}_original.{ext}`，主图 `{user_id}/{garment_id}_master.{ext}`。
const String kGarmentImageBucket = 'garment-images';

class GarmentRepository {
  GarmentRepository({SupabaseClient? client})
      : _client = client ??
            (SupabaseCredentials.isConfigured
                ? Supabase.instance.client
                : null);

  final SupabaseClient? _client;

  /// Returns count per category key（衣服 / 裤子 / 外套 / 鞋 / 包）.
  Future<Map<String, int>> categoryCounts() async {
    final SupabaseClient? c = _client;
    final String? uid = c?.auth.currentUser?.id;
    if (c == null || uid == null) {
      return <String, int>{};
    }
    final List<dynamic> rows =
        await c.from('garments').select('category').eq('user_id', uid);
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
    final Map<String, dynamic>? row = await c
        .from('garments')
        .select()
        .eq('id', garmentId)
        .eq('user_id', uid)
        .maybeSingle();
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
    String? sizeLabel,
    double? warmth,
    List<String> seasons = const <String>[],
    List<String> styles = const <String>[],
    String? frequency,
    String? washStatus,
    String? color,
    String? material,
    String? memberLabel,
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
        sizeLabel: sizeLabel,
        warmth: warmth,
        seasons: seasons,
        styles: styles,
        frequency: frequency,
        washStatus: washStatus,
        color: color,
        material: material,
        memberLabel: memberLabel,
        imagePath: imagePath,
      ).toInsertJson(),
    };
    final Map<String, dynamic> row =
        await c.from('garments').insert(payload).select().single();
    return Garment.fromJson(row);
  }

  Future<void> setGarmentImagePaths(
    String garmentId, {
    required String originalPath,
    String? masterPath,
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
    await c.from('garments').update(patch).eq('id', garmentId).eq('user_id', uid);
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

  Future<String> createSignedImageUrl(
    String storagePath, {
    int expiresInSeconds = 3600,
  }) async {
    final SupabaseClient? c = _client;
    if (c == null) {
      throw StateError('Supabase not configured');
    }
    final String url = await c.storage
        .from(kGarmentImageBucket)
        .createSignedUrl(storagePath, expiresInSeconds);
    return url;
  }

  Future<void> deleteGarment(String garmentId) async {
    final SupabaseClient? c = _client;
    final String? uid = c?.auth.currentUser?.id;
    if (c == null || uid == null) {
      throw StateError('Not signed in');
    }
    final Map<String, dynamic>? row = await c
        .from('garments')
        .select('image_path,image_path_master')
        .eq('id', garmentId)
        .eq('user_id', uid)
        .maybeSingle();
    final String? imagePath = row?['image_path'] as String?;
    final String? imagePathMaster = row?['image_path_master'] as String?;
    final List<String> toRemove = <String>[];
    if (imagePath != null && imagePath.isNotEmpty) {
      toRemove.add(imagePath);
    }
    if (imagePathMaster != null && imagePathMaster.isNotEmpty) {
      toRemove.add(imagePathMaster);
    }
    if (toRemove.isNotEmpty) {
      await c.storage.from(kGarmentImageBucket).remove(toRemove);
    }
    await c.from('garments').delete().eq('id', garmentId).eq('user_id', uid);
  }

  /// [category] 与 `garments.category` 完全一致，传 null 表示全部。
  /// [onlyWearable] 为 true 时仅返回清洗状态为 [kWearableWashStatus] 的衣物。
  Future<List<Garment>> listForCurrentUser({
    int limit = 50,
    String? category,
    bool onlyWearable = false,
  }) async {
    final SupabaseClient? c = _client;
    final String? uid = c?.auth.currentUser?.id;
    if (c == null || uid == null) {
      return <Garment>[];
    }
    dynamic query = c.from('garments').select().eq('user_id', uid);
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
}
