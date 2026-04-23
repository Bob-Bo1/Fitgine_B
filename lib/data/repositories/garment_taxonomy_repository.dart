import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase/supabase_credentials.dart';
import '../../core/wardrobe/default_garment_taxonomy.dart';

/// 按家庭的衣物类型/关键属性候选项表 [public.garment_taxonomy]。
class GarmentTaxonomyRepository {
  GarmentTaxonomyRepository({SupabaseClient? client})
      : _client = client ??
            (SupabaseCredentials.isConfigured
                ? Supabase.instance.client
                : null);

  final SupabaseClient? _client;

  /// 读 JSON `data`；无行则返回 [kDefaultGarmentTaxonomyJson]（未写库）。
  Future<Map<String, dynamic>> getDataForHousehold(String householdId) async {
    final SupabaseClient? c = _client;
    if (c == null || householdId.trim().isEmpty) {
      return Map<String, dynamic>.from(kDefaultGarmentTaxonomyJson);
    }
    final Map<String, dynamic>? row = await c
        .from('garment_taxonomy')
        .select('data')
        .eq('household_id', householdId.trim())
        .maybeSingle();
    if (row == null) {
      return Map<String, dynamic>.from(kDefaultGarmentTaxonomyJson);
    }
    final Object? d = row['data'];
    if (d is Map<String, dynamic>) {
      return mergeTaxonomyWithDefaults(d);
    }
    if (d is Map) {
      return mergeTaxonomyWithDefaults(
        d.map((dynamic k, dynamic v) => MapEntry(k.toString(), v)),
      );
    }
    return Map<String, dynamic>.from(kDefaultGarmentTaxonomyJson);
  }

  /// 无行则插入默认；有则原样返回 merged 数据。
  Future<Map<String, dynamic>> ensureRowForHousehold(String householdId) async {
    final Map<String, dynamic> current = await getDataForHousehold(householdId);
    final SupabaseClient? c = _client;
    if (c == null || householdId.trim().isEmpty) {
      return current;
    }
    final Map<String, dynamic>? existing = await c
        .from('garment_taxonomy')
        .select('household_id')
        .eq('household_id', householdId.trim())
        .maybeSingle();
    if (existing != null) {
      return current;
    }
    try {
      await c.from('garment_taxonomy').insert(<String, dynamic>{
        'household_id': householdId.trim(),
        'data': kDefaultGarmentTaxonomyJson,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (_) {
      // 并发插入等：再读一次
    }
    return getDataForHousehold(householdId);
  }

  Future<void> upsertDataForHousehold({
    required String householdId,
    required Map<String, dynamic> data,
  }) async {
    final SupabaseClient? c = _client;
    if (c == null || householdId.trim().isEmpty) {
      throw StateError('Supabase or household id missing');
    }
    final Map<String, dynamic> merged = mergeTaxonomyWithDefaults(data);
    await c.from('garment_taxonomy').upsert(<String, dynamic>{
      'household_id': householdId.trim(),
      'data': merged,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
  }
}
