import 'dart:async';
import 'dart:convert';

import '../../data/models/app_family_member.dart';
import '../cache/fitgenie_disk_cache.dart';

/// 家庭管理页：内存 + 本机 JSON；无 TTL，仅 [UserManagedCache.clearAll] 或用户手动物理清理。
class FamilyManageCache {
  FamilyManageCache._();

  static final Map<String, FamilyManageSnapshot> _map =
      <String, FamilyManageSnapshot>{};

  static String _file(String userId) => 'family/$userId.json';

  static FamilyManageSnapshot? get(String? userId) {
    if (userId == null || userId.isEmpty) {
      return null;
    }
    return _map[userId];
  }

  static void primeMemory(String userId, FamilyManageSnapshot s) {
    _map[userId] = s;
  }

  static Future<FamilyManageSnapshot?> loadPersisted(String? userId) async {
    if (userId == null || userId.isEmpty) {
      return null;
    }
    final Map<String, dynamic>? j = await FitgenieDiskCache.readJson(_file(userId));
    return FamilyManageSnapshot.fromJson(j);
  }

  static void put(String? userId, FamilyManageSnapshot snapshot) {
    if (userId == null || userId.isEmpty) {
      return;
    }
    final FamilyManageSnapshot copy = FamilyManageSnapshot(
      summaryStatsLine: snapshot.summaryStatsLine,
      roleLine: snapshot.roleLine,
      useCloudHousehold: snapshot.useCloudHousehold,
      members: List<AppFamilyMember>.from(snapshot.members),
      isHouseholdAdmin: snapshot.isHouseholdAdmin,
      householdAvatarStoragePath: snapshot.householdAvatarStoragePath,
      householdAvatarSignedUrl: snapshot.householdAvatarSignedUrl,
      familyCardName: snapshot.familyCardName,
      memberListError: snapshot.memberListError,
    );
    _map[userId] = copy;
    // 落盘不保存会过期的 signed URL，仅保存 storage path，冷启动再签名。
    unawaited(
      FitgenieDiskCache.writeJson(
        _file(userId),
        <String, dynamic>{'v': 2, 'data': copy.toJsonForDisk()},
      ),
    );
  }

  static void clearMemory() {
    _map.clear();
  }

  /// 比较「业务数据」是否一致，不含会轮换的签名头像 URL 字符串，避免无意义 [setState]。
  static bool dataEqualsIgnoringAvatar(
    FamilyManageSnapshot a,
    FamilyManageSnapshot b,
  ) {
    return a.summaryStatsLine == b.summaryStatsLine &&
        a.roleLine == b.roleLine &&
        a.useCloudHousehold == b.useCloudHousehold &&
        a.isHouseholdAdmin == b.isHouseholdAdmin &&
        a.familyCardName == b.familyCardName &&
        a.memberListError == b.memberListError &&
        a.householdAvatarStoragePath == b.householdAvatarStoragePath &&
        _membersKey(a.members) == _membersKey(b.members);
  }

  static String _membersKey(List<AppFamilyMember> list) {
    final List<Map<String, dynamic>> maps =
        list.map((AppFamilyMember m) => m.toJson()).toList();
    maps.sort(
      (Map<String, dynamic> x, Map<String, dynamic> y) =>
          (x['userId'] as String? ?? '')
              .compareTo(y['userId'] as String? ?? ''),
    );
    return jsonEncode(maps);
  }
}

class FamilyManageSnapshot {
  const FamilyManageSnapshot({
    required this.summaryStatsLine,
    this.roleLine,
    required this.useCloudHousehold,
    required this.members,
    required this.isHouseholdAdmin,
    this.householdAvatarStoragePath,
    this.householdAvatarSignedUrl,
    required this.familyCardName,
    this.memberListError,
  });

  final String? summaryStatsLine;
  final String? roleLine;
  final bool useCloudHousehold;
  final List<AppFamilyMember> members;
  final bool isHouseholdAdmin;
  /// [household.avatar_path]（Storage 对象 key）；持久化时依赖此路径冷启动再签名，不长期依赖 [householdAvatarSignedUrl]。
  final String? householdAvatarStoragePath;
  final String? householdAvatarSignedUrl;
  final String familyCardName;
  final String? memberListError;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (summaryStatsLine != null) 'summaryStatsLine': summaryStatsLine,
      if (roleLine != null) 'roleLine': roleLine,
      'useCloudHousehold': useCloudHousehold,
      'members': members.map((AppFamilyMember m) => m.toJson()).toList(),
      'isHouseholdAdmin': isHouseholdAdmin,
      if (householdAvatarStoragePath != null)
        'householdAvatarStoragePath': householdAvatarStoragePath,
      if (householdAvatarSignedUrl != null)
        'householdAvatarSignedUrl': householdAvatarSignedUrl,
      'familyCardName': familyCardName,
      if (memberListError != null) 'memberListError': memberListError,
    };
  }

  /// 写入本机；不含会过期的 signed URL。
  Map<String, dynamic> toJsonForDisk() {
    final Map<String, dynamic> m = toJson();
    m.remove('householdAvatarSignedUrl');
    return m;
  }

  static FamilyManageSnapshot? fromJson(Map<String, dynamic>? j) {
    if (j == null) {
      return null;
    }
    final Map<String, dynamic> root;
    if (j.containsKey('data') && j['data'] is Map) {
      root = (j['data'] as Map).map(
        (dynamic k, dynamic v) => MapEntry(k.toString(), v),
      );
    } else {
      root = j;
    }
    try {
      final List<dynamic>? raw = root['members'] as List<dynamic>?;
      final List<AppFamilyMember> mem = raw
              ?.map(
                (dynamic e) {
                  if (e is Map<String, dynamic>) {
                    return AppFamilyMember.fromJson(e);
                  }
                  if (e is Map) {
                    return AppFamilyMember.fromJson(
                      e.map(
                        (dynamic k, dynamic v) => MapEntry(k.toString(), v),
                      ),
                    );
                  }
                  return null;
                },
              )
              .whereType<AppFamilyMember>()
              .toList() ??
          <AppFamilyMember>[];
      final String? storagePath =
          (root['householdAvatarStoragePath'] as String?)?.trim();
      final String? storageNonEmpty =
          storagePath != null && storagePath.isNotEmpty ? storagePath : null;
      String? signedFallback = root['householdAvatarSignedUrl'] as String?;
      if (storageNonEmpty != null) {
        // 有 Storage 路径时以路径为准，冷启动会重新签名，忽略磁盘中的旧 URL。
        signedFallback = null;
      }
      return FamilyManageSnapshot(
        summaryStatsLine: root['summaryStatsLine'] as String?,
        roleLine: root['roleLine'] as String?,
        useCloudHousehold: root['useCloudHousehold'] as bool? ?? true,
        members: mem,
        isHouseholdAdmin: root['isHouseholdAdmin'] as bool? ?? false,
        householdAvatarStoragePath: storageNonEmpty,
        householdAvatarSignedUrl: signedFallback,
        familyCardName: (root['familyCardName'] as String?)?.trim().isNotEmpty == true
            ? (root['familyCardName'] as String).trim()
            : '我的家庭',
        memberListError: root['memberListError'] as String?,
      );
    } catch (_) {
      return null;
    }
  }
}
