class AppProfile {
  const AppProfile({
    required this.id,
    this.displayName,
    this.updatedAt,
  });

  final String id;
  final String? displayName;
  final DateTime? updatedAt;

  factory AppProfile.fromJson(Map<String, dynamic> json) {
    return AppProfile(
      id: json['id'] as String,
      displayName: json['display_name'] as String?,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'] as String)
          : null,
    );
  }
}
