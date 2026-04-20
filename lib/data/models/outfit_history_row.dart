class OutfitHistoryRow {
  const OutfitHistoryRow({
    required this.id,
    required this.title,
    required this.emoji,
    this.note,
    this.createdAt,
  });

  final String id;
  final String title;
  final String emoji;
  final String? note;
  final DateTime? createdAt;

  factory OutfitHistoryRow.fromJson(Map<String, dynamic> json) {
    return OutfitHistoryRow(
      id: json['id'] as String,
      title: json['title'] as String? ?? '穿搭记录',
      emoji: json['emoji'] as String? ?? '👔',
      note: json['note'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
    );
  }
}
