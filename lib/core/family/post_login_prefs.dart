import 'package:shared_preferences/shared_preferences.dart';

/// 首次登录流程的本地持久化（后续可换 Supabase 家庭/成员表）。
class PostLoginPrefs {
  PostLoginPrefs._();

  static const String kFamilyOnboardingCompleted =
      'fitgenie_post_login_family_onboarding_completed';
  static const String kMemberProfileCompleted =
      'fitgenie_post_login_member_profile_completed';
  static const String kFamilyCode = 'fitgenie_post_login_family_code';
  static const String kFamilyRole = 'fitgenie_post_login_family_role';
  static const String kMyDisplayName = 'fitgenie_post_login_my_display_name';
  static const String kMyHeightCm = 'fitgenie_post_login_my_height_cm';
  static const String kMyWeightKg = 'fitgenie_post_login_my_weight_kg';
  static const String kMyEditPermission = 'fitgenie_post_login_my_edit_permission';
  static const String kAvatarEmoji = 'fitgenie_post_login_avatar_emoji';
  static const String kAvatarImagePath = 'fitgenie_post_login_avatar_image_path';
  /// 家庭管理页「我的家庭」卡片的自定义名称（默认文案「我的家庭」）。
  static const String kFamilyCardName = 'fitgenie_family_card_display_name';
  /// 家庭管理页「我的家庭」卡片左侧图（相册导入），本地文件路径。
  static const String kFamilyCardImagePath = 'fitgenie_family_card_image_path';

  static const String roleAdmin = 'admin';
  static const String roleMember = 'member';

  static const List<String> _allKeys = <String>[
    kFamilyOnboardingCompleted,
    kMemberProfileCompleted,
    kFamilyCode,
    kFamilyRole,
    kMyDisplayName,
    kMyHeightCm,
    kMyWeightKg,
    kMyEditPermission,
    kAvatarEmoji,
    kAvatarImagePath,
    kFamilyCardName,
    kFamilyCardImagePath,
  ];

  /// 登出时调用，避免换账号仍视为已完成引导。
  static Future<void> clearAll() async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    for (final String k in _allKeys) {
      await p.remove(k);
    }
  }

  static Future<bool> isFamilyOnboardingCompleted() async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    return p.getBool(kFamilyOnboardingCompleted) ?? false;
  }

  static Future<bool> isMemberProfileCompleted() async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    return p.getBool(kMemberProfileCompleted) ?? false;
  }

  static Future<void> setFamilyOnboardingCompleted({
    required String familyCode4,
    required String role,
  }) async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    await p.setBool(kFamilyOnboardingCompleted, true);
    await p.setString(kFamilyCode, familyCode4);
    await p.setString(kFamilyRole, role);
  }

  static Future<String?> getFamilyCode() async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    return p.getString(kFamilyCode);
  }

  static Future<String?> getFamilyRole() async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    return p.getString(kFamilyRole);
  }

  static Future<void> setMemberProfileCompleted({
    required String displayName,
    String? heightCm,
    String? weightKg,
    required String editPermission,
    String avatarEmoji = '👤',
    String? avatarImageFilePath,
  }) async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    await p.setBool(kMemberProfileCompleted, true);
    await p.setString(kMyDisplayName, displayName.trim());
    if (heightCm != null && heightCm.trim().isNotEmpty) {
      await p.setString(kMyHeightCm, heightCm.trim());
    } else {
      await p.remove(kMyHeightCm);
    }
    if (weightKg != null && weightKg.trim().isNotEmpty) {
      await p.setString(kMyWeightKg, weightKg.trim());
    } else {
      await p.remove(kMyWeightKg);
    }
    await p.setString(kMyEditPermission, editPermission);
    await p.setString(kAvatarEmoji, avatarEmoji);
    if (avatarImageFilePath != null && avatarImageFilePath.trim().isNotEmpty) {
      await p.setString(kAvatarImagePath, avatarImageFilePath.trim());
    } else {
      await p.remove(kAvatarImagePath);
    }
  }

  static Future<String?> getMyDisplayName() async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    return p.getString(kMyDisplayName);
  }

  static Future<String?> getMyHeightCm() async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    return p.getString(kMyHeightCm);
  }

  static Future<String?> getMyWeightKg() async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    return p.getString(kMyWeightKg);
  }

  static Future<String?> getMyEditPermission() async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    return p.getString(kMyEditPermission);
  }

  static Future<String?> getAvatarEmoji() async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    return p.getString(kAvatarEmoji);
  }

  static Future<String?> getAvatarImagePath() async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    return p.getString(kAvatarImagePath);
  }

  static Future<String?> getFamilyCardName() async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    return p.getString(kFamilyCardName);
  }

  static Future<void> setFamilyCardName(String name) async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    final String t = name.trim();
    if (t.isEmpty) {
      await p.remove(kFamilyCardName);
    } else {
      await p.setString(kFamilyCardName, t);
    }
  }

  static Future<String?> getFamilyCardImagePath() async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    return p.getString(kFamilyCardImagePath);
  }

  static Future<void> setFamilyCardImagePath(String? filePath) async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    if (filePath != null && filePath.trim().isNotEmpty) {
      await p.setString(kFamilyCardImagePath, filePath.trim());
    } else {
      await p.remove(kFamilyCardImagePath);
    }
  }
}
