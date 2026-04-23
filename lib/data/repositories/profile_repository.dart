import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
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

  static const String kProfileAvatarBucket = 'profile-avatars';

  /// 将个人头像本机文件上传至 [profile-avatars]；返回桶内 path（如 `uid/avatar.jpg`），失败则 null。
  Future<String?> uploadProfileAvatarFromFile(String localFilePath) async {
    final SupabaseClient? c = _client;
    final String? uid = c?.auth.currentUser?.id;
    if (c == null || uid == null) {
      return null;
    }
    final File f = File(localFilePath);
    if (!await f.exists()) {
      return null;
    }
    final String ext = p.extension(localFilePath);
    final String safe = ext.isEmpty ? '.jpg' : ext;
    final String objectPath = '$uid/avatar$safe';
    final Uint8List bytes = await f.readAsBytes();
    await c.storage.from(kProfileAvatarBucket).uploadBinary(
          objectPath,
          bytes,
          fileOptions: const FileOptions(
            upsert: true,
            contentType: 'image/jpeg',
          ),
        );
    return objectPath;
  }

  /// 同步本机「完善成员信息」字段到 [profiles] 与头像 Storage。
  Future<void> upsertMemberProfile({
    required String displayName,
    String? heightCm,
    String? weightKg,
    String? editPermission,
    String? avatarEmoji,
    String? avatarLocalFilePath,
    bool clearCustomAvatar = false,
  }) async {
    final SupabaseClient? c = _client;
    final String? uid = c?.auth.currentUser?.id;
    if (c == null || uid == null) {
      return;
    }
    final AppProfile? existing = await fetchCurrentProfile();
    String? avatarPath = existing?.avatarPath;
    if (clearCustomAvatar) {
      avatarPath = null;
    } else if (avatarLocalFilePath != null && avatarLocalFilePath.isNotEmpty) {
      final String? u = await uploadProfileAvatarFromFile(avatarLocalFilePath);
      if (u != null) {
        avatarPath = u;
      }
    }
    final Map<String, dynamic> row = <String, dynamic>{
      'id': uid,
      'display_name': displayName.trim(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
      'height_cm': heightCm != null && heightCm.trim().isNotEmpty
          ? heightCm.trim()
          : null,
      'weight_kg': weightKg != null && weightKg.trim().isNotEmpty
          ? weightKg.trim()
          : null,
      'edit_permission': editPermission,
      'avatar_emoji': (avatarEmoji != null && avatarEmoji.isNotEmpty)
          ? avatarEmoji
          : '👤',
      'avatar_path': avatarPath,
    };
    await c.from('profiles').upsert(row);
  }

  Future<String?> createSignedUrlProfileAvatar(String objectPath) async {
    final SupabaseClient? c = _client;
    if (c == null || objectPath.isEmpty) {
      return null;
    }
    return c.storage
        .from(kProfileAvatarBucket)
        .createSignedUrl(objectPath, 3600);
  }
}
