import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/family/post_login_prefs.dart';
import '../../core/supabase/supabase_credentials.dart';
import '../models/app_family_member.dart';

class FamilyRepository {
  FamilyRepository({SupabaseClient? client})
      : _client = client ??
            (SupabaseCredentials.isConfigured
                ? Supabase.instance.client
                : null);

  final SupabaseClient? _client;

  String? get _userId => _client?.auth.currentUser?.id;

  /// 创建家庭 [code4] 为 4 位数字；成功返回 household id。
  Future<String?> createHouseholdWithCode(String code4) async {
    final SupabaseClient? c = _client;
    if (c == null) {
      return null;
    }
    final dynamic res = await c.rpc('create_household', params: <String, dynamic>{
      'p_code': code4,
    });
    if (res is String) {
      return res;
    }
    return res?.toString();
  }

  /// 加入已存在的家庭。成功返回 household id（已在该家庭时亦返回 id）。
  Future<String?> joinHouseholdWithCode(String code4) async {
    final SupabaseClient? c = _client;
    if (c == null) {
      return null;
    }
    final dynamic res = await c.rpc('join_household', params: <String, dynamic>{
      'p_code': code4,
    });
    if (res is String) {
      return res;
    }
    return res?.toString();
  }

  static String mapRpcError(Object e) {
    if (e is PostgrestException) {
      final String m = e.message;
      if (m.contains('code_taken')) {
        return '该家庭码已被使用，请换一组数字';
      }
      if (m.contains('code_not_found')) {
        return '未找到该家庭码，请向管理员确认';
      }
      if (m.contains('already_in_household') ||
          m.contains('already_in_another_household')) {
        return '你已加入过家庭，无法重复创建或加入';
      }
      if (m.contains('invalid_code')) {
        return '家庭码需为 4 位数字';
      }
      if (m.contains('not_authenticated')) {
        return '未登录，请重新登录后重试';
      }
      if (m.contains('not_household_admin')) {
        return '仅家庭管理员可修改家庭名称与家庭头像';
      }
      if (m.contains('not_in_household')) {
        return '你尚未加入家庭';
      }
      return m;
    }
    return e.toString();
  }

  /// 当前用户是否已有 household 成员行（云端）。
  Future<bool> isInHousehold() async {
    final SupabaseClient? c = _client;
    final String? uid = _userId;
    if (c == null || uid == null) {
      return false;
    }
    final Map<String, dynamic>? row = await c
        .from('household_member')
        .select('id')
        .eq('user_id', uid)
        .maybeSingle();
    return row != null;
  }

  /// 当前用户家庭：id、code、本人在成员表中的 role。
  Future<HouseholdContext?> getMyHouseholdContext() async {
    final SupabaseClient? c = _client;
    final String? uid = _userId;
    if (c == null || uid == null) {
      return null;
    }
    final Map<String, dynamic>? memberRow = await c
        .from('household_member')
        .select('household_id, role')
        .eq('user_id', uid)
        .maybeSingle();
    if (memberRow == null) {
      return null;
    }
    final String? hid = memberRow['household_id'] as String?;
    final String? myRole = memberRow['role'] as String?;
    if (hid == null) {
      return null;
    }
    final Map<String, dynamic>? h = await c
        .from('household')
        .select('id, code, display_name, avatar_path')
        .eq('id', hid)
        .maybeSingle();
    if (h == null) {
      return null;
    }
    return HouseholdContext(
      householdId: h['id'] as String,
      code: h['code'] as String? ?? '????',
      myRole: myRole,
      displayName: (h['display_name'] as String?)?.trim(),
      avatarPath: (h['avatar_path'] as String?)?.trim(),
    );
  }

  static const String kHouseholdMediaBucket = 'household-media';

  /// 上传家庭头像到 Storage，返回桶内 path（如 `{householdId}/avatar.jpg`）。
  Future<String?> uploadHouseholdAvatarFile({
    required String householdId,
    required String localFilePath,
  }) async {
    final SupabaseClient? c = _client;
    if (c == null) {
      return null;
    }
    final File f = File(localFilePath);
    if (!await f.exists()) {
      return null;
    }
    final String ext = p.extension(localFilePath);
    final String safe = ext.isEmpty ? '.jpg' : ext;
    final String objectPath = '$householdId/avatar$safe';
    final Uint8List bytes = await f.readAsBytes();
    await c.storage.from(kHouseholdMediaBucket).uploadBinary(
          objectPath,
          bytes,
          fileOptions: const FileOptions(
            upsert: true,
            contentType: 'image/jpeg',
          ),
        );
    return objectPath;
  }

  Future<void> updateHouseholdBranding({
    required String displayName,
    String? avatarStoragePath,
    bool setAvatar = false,
  }) async {
    final SupabaseClient? c = _client;
    if (c == null) {
      return;
    }
    await c.rpc(
      'update_household_branding',
      params: <String, dynamic>{
        'p_display_name': displayName,
        'p_avatar_path': avatarStoragePath,
        'p_set_avatar': setAvatar,
      },
    );
  }

  /// 为 `household-media` 桶内路径生成短时效读链接。
  Future<String?> createSignedUrlHouseholdMedia(String objectPath) async {
    final SupabaseClient? c = _client;
    if (c == null || objectPath.isEmpty) {
      return null;
    }
    return c.storage
        .from(kHouseholdMediaBucket)
        .createSignedUrl(objectPath, 3600);
  }

  /// 从本机 [PostLoginPrefs] 中的家庭名/本机家庭头像路径，尝试写入云（已加入家庭且为管理员时）。
  Future<void> syncLocalHouseholdBrandingFromPrefs() async {
    final SupabaseClient? c = _client;
    if (c == null) {
      return;
    }
    if (!await isInHousehold()) {
      return;
    }
    final HouseholdContext? ctx = await getMyHouseholdContext();
    if (ctx == null || ctx.myRole != 'admin') {
      return;
    }
    final String? localName = await PostLoginPrefs.getFamilyCardName();
    final String? localImg = await PostLoginPrefs.getFamilyCardImagePath();
    String? nextPath = ctx.avatarPath;
    if (localImg != null &&
        localImg.isNotEmpty &&
        File(localImg).existsSync()) {
      final String? uploaded = await uploadHouseholdAvatarFile(
        householdId: ctx.householdId,
        localFilePath: localImg,
      );
      if (uploaded != null) {
        nextPath = uploaded;
      }
    }
    final String name = (localName != null && localName.trim().isNotEmpty)
        ? localName.trim()
        : (ctx.displayName ?? '我的家庭');
    try {
      await updateHouseholdBranding(
        displayName: name,
        avatarStoragePath: nextPath,
        setAvatar: nextPath != null && nextPath != ctx.avatarPath,
      );
    } catch (_) {
      // 迁移非致命
    }
  }

  /// 列出同家庭所有成员（含 [profiles] 的 display_name）。
  Future<List<AppFamilyMember>> listMembersForMyHousehold() async {
    final SupabaseClient? c = _client;
    final String? uid = _userId;
    if (c == null || uid == null) {
      return <AppFamilyMember>[];
    }
    final Map<String, dynamic>? me = await c
        .from('household_member')
        .select('household_id')
        .eq('user_id', uid)
        .maybeSingle();
    if (me == null) {
      return <AppFamilyMember>[];
    }
    final String hid = me['household_id'] as String;
    final List<dynamic> rows = await c
        .from('household_member')
        .select(
          'user_id, role, profiles(display_name)',
        )
        .eq('household_id', hid)
        .order('joined_at');
    final List<AppFamilyMember> out = <AppFamilyMember>[];
    for (final dynamic r in rows) {
      if (r is! Map<String, dynamic>) {
        continue;
      }
      final String? userId = r['user_id'] as String?;
      final String? role = r['role'] as String?;
      if (userId == null || role == null) {
        continue;
      }
      String? displayName;
      final dynamic p = r['profiles'];
      if (p is Map<String, dynamic>) {
        displayName = p['display_name'] as String?;
      }
      out.add(
        AppFamilyMember(
          userId: userId,
          displayName: displayName,
          role: role,
          isCurrentUser: userId == uid,
        ),
      );
    }
    return out;
  }

  /// 在 [listMembersForMyHousehold] 为空时，若用户已完成家庭引导/成员资料，则补一条**本人**，
  /// 避免云端尚未写入 `household_member` 时家庭管理页与筛选无成员可展示。
  Future<List<AppFamilyMember>> listMembersForDisplayWithFallback() async {
    final List<AppFamilyMember> list = await listMembersForMyHousehold();
    if (list.isNotEmpty) {
      return list;
    }
    final SupabaseClient? c = _client;
    final String? uid = _userId;
    if (c == null || uid == null) {
      return <AppFamilyMember>[];
    }
    final bool onboardingDone = await PostLoginPrefs.isFamilyOnboardingCompleted();
    final bool profileDone = await PostLoginPrefs.isMemberProfileCompleted();
    final String? code = await PostLoginPrefs.getFamilyCode();
    if (!onboardingDone && !profileDone && (code == null || code.length != 4)) {
      return <AppFamilyMember>[];
    }
    String? display = (await PostLoginPrefs.getMyDisplayName())?.trim();
    if (display == null || display.isEmpty) {
      final Map<String, dynamic>? row = await c
          .from('profiles')
          .select('display_name')
          .eq('id', uid)
          .maybeSingle();
      display = (row?['display_name'] as String?)?.trim();
    }
    final String? rolePref = await PostLoginPrefs.getFamilyRole();
    final String role =
        rolePref == PostLoginPrefs.roleAdmin ? 'admin' : 'member';
    return <AppFamilyMember>[
      AppFamilyMember(
        userId: uid,
        displayName: display,
        role: role,
        isCurrentUser: true,
      ),
    ];
  }

  Future<int> _countGarmentsForUserIds(List<String> uids) async {
    final SupabaseClient? c = _client;
    if (c == null || uids.isEmpty) {
      return 0;
    }
    if (uids.length == 1) {
      return c
          .from('garments')
          .count(CountOption.exact)
          .eq('user_id', uids[0]);
    }
    return c
        .from('garments')
        .count(CountOption.exact)
        .inFilter('user_id', uids);
  }

  /// 同家庭下所有用户衣物总数（[garments] 的 user_id in 集）。
  Future<int> countGarmentsForMyHousehold() async {
    final List<AppFamilyMember> members = await listMembersForDisplayWithFallback();
    return _countGarmentsForUserIds(
      members.map((AppFamilyMember m) => m.userId).toList(),
    );
  }

  /// 成员数 + 家庭衣物数（无家庭时全 0）。
  /// 若已持有 [listMembersForDisplayWithFallback] 的结果，请传入 [members] 避免重复查询成员表。
  Future<HouseholdStats> getHouseholdStats({List<AppFamilyMember>? members}) async {
    final List<AppFamilyMember> list =
        members ?? await listMembersForDisplayWithFallback();
    if (list.isEmpty) {
      return const HouseholdStats(memberCount: 0, garmentCount: 0);
    }
    final int g = await _countGarmentsForUserIds(
      list.map((AppFamilyMember m) => m.userId).toList(),
    );
    return HouseholdStats(
      memberCount: list.length,
      garmentCount: g,
    );
  }

  /// 若本机 [PostLoginPrefs] 已有家庭码但云端无成员行，则按 prefs 的 admin/member 尝试 [create] / [join]。
  /// 用于老用户从「仅本机」迁移到云端，失败不抛异常。
  Future<void> trySyncFromLocalPrefs() async {
    final SupabaseClient? c = _client;
    if (c == null) {
      return;
    }
    if (await isInHousehold()) {
      return;
    }
    final String? code = await PostLoginPrefs.getFamilyCode();
    if (code == null || code.length != 4) {
      return;
    }
    final String? role = await PostLoginPrefs.getFamilyRole();
    try {
      if (role == PostLoginPrefs.roleAdmin) {
        await createHouseholdWithCode(code);
      } else {
        await joinHouseholdWithCode(code);
      }
    } catch (_) {
      if (role == PostLoginPrefs.roleAdmin) {
        try {
          await joinHouseholdWithCode(code);
        } catch (_) {
          // 放弃
        }
      } else {
        try {
          await createHouseholdWithCode(code);
        } catch (_) {
          // 放弃
        }
      }
    }
  }
}
