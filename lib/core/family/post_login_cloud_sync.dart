import '../supabase/supabase_credentials.dart';
import '../../data/models/app_family_member.dart';
import '../../data/models/app_profile.dart';
import '../../data/repositories/family_repository.dart';
import '../../data/repositories/profile_repository.dart';
import 'post_login_prefs.dart';

/// 与 [member_profile_setup_page] 中「家庭内可互相编辑」一致（缺省用该条）。
const String kDefaultEditPermissionMutual = '家庭内可互相编辑成员信息与衣物';

/// 同一邮箱/账号再登录时：若 [FamilyRepository]/[ProfileRepository] 在云端已有数据，
/// 则写回 [PostLoginPrefs]，避免换机、清数据或新安装后再次「加入家庭 / 完善姓名」。
Future<void> applyCloudStateToLocalPostLoginPrefs() async {
  if (!SupabaseCredentials.isConfigured) {
    return;
  }
  final FamilyRepository fam = FamilyRepository();
  final ProfileRepository profiles = ProfileRepository();
  try {
    await fam.trySyncFromLocalPrefs();
    if (await fam.isInHousehold()) {
      if (!await PostLoginPrefs.isFamilyOnboardingCompleted()) {
        final HouseholdContext? ctx = await fam.getMyHouseholdContext();
        if (ctx != null && _validHouseholdCode(ctx.code)) {
          final String? r = ctx.myRole;
          await PostLoginPrefs.setFamilyOnboardingCompleted(
            familyCode4: ctx.code,
            role: r == 'admin' ? PostLoginPrefs.roleAdmin : PostLoginPrefs.roleMember,
          );
          final String? hName = ctx.displayName?.trim();
          if (hName != null && hName.isNotEmpty) {
            await PostLoginPrefs.setFamilyCardName(hName);
          }
        }
      }
    }
    if (!await PostLoginPrefs.isMemberProfileCompleted()) {
      final AppProfile? p = await profiles.fetchCurrentProfile();
      if (p != null && _shouldRestoreMemberProfile(p)) {
        final String name = p.displayName!.trim();
        await PostLoginPrefs.setMemberProfileCompleted(
          displayName: name,
          heightCm: p.heightCm,
          weightKg: p.weightKg,
          editPermission:
              p.editPermission?.trim() ?? kDefaultEditPermissionMutual,
          avatarEmoji: p.avatarEmoji ?? '👤',
          avatarImageFilePath: null,
        );
      }
    }
  } catch (_) {
    // 保持空状态，由 PostLoginFlow 走引导
  }
}

bool _validHouseholdCode(String code) {
  final String t = code.trim();
  if (t.length != 4) {
    return false;
  }
  for (int i = 0; i < t.length; i++) {
    final int c = t.codeUnitAt(i);
    if (c < 0x30 || c > 0x39) {
      return false;
    }
  }
  return true;
}

bool _shouldRestoreMemberProfile(AppProfile p) {
  if (p.displayName == null || p.displayName!.trim().isEmpty) {
    return false;
  }
  if (p.editPermission != null && p.editPermission!.trim().isNotEmpty) {
    return true;
  }
  final String d = p.displayName!.trim();
  if (d == '用户') {
    return false;
  }
  return d.length >= 2;
}
