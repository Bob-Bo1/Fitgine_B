import '../supabase/supabase_credentials.dart';
import '../../data/models/app_family_member.dart';
import '../../data/repositories/family_repository.dart';
import 'post_login_prefs.dart';

/// 衣橱成员筛选、添加衣物「归属人」下拉的「全部成员」固定文案。
const String kMemberFilterAll = '全部成员';

/// 从云端家庭（或本机资料）构建成员姓名列表，**不再使用**「爸爸/妈妈」等假数据。
class MemberOptionsHelper {
  MemberOptionsHelper._();

  /// 首项为 [kMemberFilterAll]，后续为同家庭各成员展示名；无云或尚无成员时仅 [kMemberFilterAll] 与本人名（若已设）。
  static Future<List<String>> loadPickerOptions() async {
    if (SupabaseCredentials.isConfigured) {
      final FamilyRepository repo = FamilyRepository();
      await repo.trySyncFromLocalPrefs();
      final List<AppFamilyMember> members =
          await repo.listMembersForDisplayWithFallback();
      if (members.isNotEmpty) {
        final List<String> labels = <String>[kMemberFilterAll];
        for (final AppFamilyMember m in members) {
          final String? d = m.displayName?.trim();
          final String label = (d != null && d.isNotEmpty) ? d : '成员';
          if (!labels.contains(label)) {
            labels.add(label);
          }
        }
        return labels;
      }
    }
    final String? mine = await PostLoginPrefs.getMyDisplayName();
    if (mine != null && mine.trim().isNotEmpty) {
      return <String>[kMemberFilterAll, mine.trim()];
    }
    return <String>[kMemberFilterAll, '我'];
  }

  /// 仅各成员名（无「全部成员」），[AppFamilyMember.isCurrentUser] 排在最前，用于首页成员筛选条。
  static Future<List<String>> loadWardrobeHomeMemberChips() async {
    if (SupabaseCredentials.isConfigured) {
      final FamilyRepository repo = FamilyRepository();
      await repo.trySyncFromLocalPrefs();
      final List<AppFamilyMember> members =
          await repo.listMembersForDisplayWithFallback();
      if (members.isNotEmpty) {
        final List<AppFamilyMember> meFirst = <AppFamilyMember>[];
        final List<AppFamilyMember> rest = <AppFamilyMember>[];
        for (final AppFamilyMember m in members) {
          if (m.isCurrentUser) {
            meFirst.add(m);
          } else {
            rest.add(m);
          }
        }
        rest.sort((AppFamilyMember a, AppFamilyMember b) {
          final String la = (a.displayName ?? '').trim();
          final String lb = (b.displayName ?? '').trim();
          if (la.isEmpty && lb.isEmpty) {
            return a.userId.compareTo(b.userId);
          }
          if (la.isEmpty) {
            return 1;
          }
          if (lb.isEmpty) {
            return -1;
          }
          return la.compareTo(lb);
        });
        final List<AppFamilyMember> ordered = <AppFamilyMember>[
          ...meFirst,
          ...rest,
        ];
        final List<String> labels = <String>[];
        final Set<String> used = <String>{};
        for (final AppFamilyMember m in ordered) {
          String label;
          final String? d = m.displayName?.trim();
          if (d != null && d.isNotEmpty) {
            label = d;
          } else {
            label = '成员';
          }
          if (used.contains(label)) {
            final String suffix = m.userId.length > 4
                ? m.userId.substring(0, 4)
                : m.userId;
            String candidate = '$label·$suffix';
            int n = 2;
            while (used.contains(candidate)) {
              candidate = '$label·$suffix($n)';
              n++;
            }
            label = candidate;
          }
          used.add(label);
          labels.add(label);
        }
        return labels;
      }
    }
    final String? mine = await PostLoginPrefs.getMyDisplayName();
    if (mine != null && mine.trim().isNotEmpty) {
      return <String>[mine.trim()];
    }
    return <String>['我'];
  }
}
