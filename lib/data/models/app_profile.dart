class AppProfile {
  const AppProfile({
    required this.id,
    this.displayName,
    this.updatedAt,
    this.heightCm,
    this.weightKg,
    this.editPermission,
    this.avatarEmoji,
    this.avatarPath,
  });

  final String id;
  final String? displayName;
  final DateTime? updatedAt;
  final String? heightCm;
  final String? weightKg;
  final String? editPermission;
  final String? avatarEmoji;
  /// `profile-avatars` 桶内对象路径。
  final String? avatarPath;

  factory AppProfile.fromJson(Map<String, dynamic> json) {
    return AppProfile(
      id: json['id'] as String,
      displayName: json['display_name'] as String?,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'] as String)
          : null,
      heightCm: _optionalStringField(json['height_cm']),
      weightKg: _optionalStringField(json['weight_kg']),
      editPermission: json['edit_permission'] as String?,
      avatarEmoji: json['avatar_emoji'] as String?,
      avatarPath: json['avatar_path'] as String?,
    );
  }

  static String? _optionalStringField(dynamic v) {
    if (v == null) {
      return null;
    }
    if (v is String) {
      final String t = v.trim();
      return t.isEmpty ? null : t;
    }
    final String t = v.toString().trim();
    return t.isEmpty ? null : t;
  }
}
