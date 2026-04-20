import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase/supabase_credentials.dart';
import '../models/outfit_history_row.dart';

class OutfitHistoryRepository {
  OutfitHistoryRepository({SupabaseClient? client})
      : _client = client ??
            (SupabaseCredentials.isConfigured
                ? Supabase.instance.client
                : null);

  final SupabaseClient? _client;

  Future<List<OutfitHistoryRow>> listRecent({int limit = 20}) async {
    final SupabaseClient? c = _client;
    final String? uid = c?.auth.currentUser?.id;
    if (c == null || uid == null) {
      return <OutfitHistoryRow>[];
    }
    final List<dynamic> rows = await c
        .from('outfit_history')
        .select()
        .eq('user_id', uid)
        .order('created_at', ascending: false)
        .limit(limit);
    return rows
        .whereType<Map<String, dynamic>>()
        .map(OutfitHistoryRow.fromJson)
        .toList();
  }

  Future<void> addSample({
    required String title,
    String emoji = '👔',
    String? note,
  }) async {
    final SupabaseClient? c = _client;
    final String? uid = c?.auth.currentUser?.id;
    if (c == null || uid == null) {
      return;
    }
    await c.from('outfit_history').insert(<String, dynamic>{
      'user_id': uid,
      'title': title,
      'emoji': emoji,
      'note': note,
    });
  }
}
