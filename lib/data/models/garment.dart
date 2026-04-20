class Garment {
  const Garment({
    required this.id,
    required this.userId,
    required this.name,
    required this.category,
    this.typeDetail,
    this.sizeLabel,
    this.warmth,
    this.seasons = const <String>[],
    this.styles = const <String>[],
    this.frequency,
    this.washStatus,
    this.imagePath,
    this.createdAt,
  });

  final String id;
  final String userId;
  final String name;
  final String category;
  final String? typeDetail;
  final String? sizeLabel;
  final double? warmth;
  final List<String> seasons;
  final List<String> styles;
  final String? frequency;
  final String? washStatus;
  /// Storage object path in bucket `garment-images` (private; load via signed URL).
  final String? imagePath;
  final DateTime? createdAt;

  factory Garment.fromJson(Map<String, dynamic> json) {
    return Garment(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      name: json['name'] as String? ?? '未命名衣物',
      category: json['category'] as String,
      typeDetail: json['type_detail'] as String?,
      sizeLabel: json['size_label'] as String?,
      warmth: (json['warmth'] as num?)?.toDouble(),
      seasons: _stringList(json['seasons']),
      styles: _stringList(json['styles']),
      frequency: json['frequency'] as String?,
      washStatus: json['wash_status'] as String?,
      imagePath: json['image_path'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
    );
  }

  static List<String> _stringList(dynamic value) {
    if (value == null) {
      return const <String>[];
    }
    if (value is List) {
      return value.map((dynamic e) => e.toString()).toList();
    }
    return const <String>[];
  }

  Map<String, dynamic> toInsertJson() {
    return <String, dynamic>{
      'name': name,
      'category': category,
      if (typeDetail != null) 'type_detail': typeDetail,
      if (sizeLabel != null) 'size_label': sizeLabel,
      if (warmth != null) 'warmth': warmth,
      'seasons': seasons,
      'styles': styles,
      if (frequency != null) 'frequency': frequency,
      if (washStatus != null) 'wash_status': washStatus,
      if (imagePath != null) 'image_path': imagePath,
    };
  }
}
