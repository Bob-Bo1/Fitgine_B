import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase/supabase_credentials.dart';
import '../models/app_profile.dart';

class ProfileRepository {
  ProfileRepository({SupabaseClient? client})
      : _client = client ??
            (SupabaseCredentials.isConfigured
                ? Supabase.instance.client
                : null);

  final SupabaseClient? _client;

  Future<AppProfile?> fetchCurrentProfile() async {
    final SupabaseClient? c = _client;
    if (c == null) {
      return null;
    }
    final String? uid = c.auth.currentUser?.id;
    if (uid == null) {
      return null;
    }
    final Map<String, dynamic>? row =
        await c.from('profiles').select().eq('id', uid).maybeSingle();
    if (row == null) {
      return null;
    }
    return AppProfile.fromJson(row);
  }

  Future<void> upsertDisplayName(String name) async {
    final SupabaseClient? c = _client;
    final String? uid = c?.auth.currentUser?.id;
    if (c == null || uid == null) {
      return;
    }
    await c.from('profiles').upsert(<String, dynamic>{
      'id': uid,
      'display_name': name,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
  }
}
