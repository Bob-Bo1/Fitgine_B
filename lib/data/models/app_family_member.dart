/// 同家庭一条成员行（与 UI 的 [MemberItem] 展示字段分离，角色由 [role] 映射样式）。
class AppFamilyMember {
  const AppFamilyMember({
    required this.userId,
    this.displayName,
    required this.role,
    this.isCurrentUser = false,
  });

  final String userId;
  final String? displayName;
  /// `admin` | `member`（与 household_member.role 一致）
  final String role;
  final bool isCurrentUser;

  bool get isAdmin => role == 'admin';

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'userId': userId,
      'displayName': displayName,
      'role': role,
      'isCurrentUser': isCurrentUser,
    };
  }

  static AppFamilyMember fromJson(Map<String, dynamic> json) {
    return AppFamilyMember(
      userId: json['userId'] as String? ?? json['user_id'] as String? ?? '',
      displayName: json['displayName'] as String? ?? json['display_name'] as String?,
      role: json['role'] as String? ?? 'member',
      isCurrentUser: json['isCurrentUser'] as bool? ?? false,
    );
  }
}

/// 当前用户所在家庭在云端的一条上下文（用于家庭管理页头）。
class HouseholdContext {
  const HouseholdContext({
    required this.householdId,
    required this.code,
    this.myRole,
    this.displayName,
    this.avatarPath,
  });

  final String householdId;
  final String code;
  final String? myRole;
  /// [household.display_name]
  final String? displayName;
  /// `household-media` 桶内对象路径；展示时用签名 URL。
  final String? avatarPath;
}

class HouseholdStats {
  const HouseholdStats({
    required this.memberCount,
    required this.garmentCount,
  });

  final int memberCount;
  final int garmentCount;
}
