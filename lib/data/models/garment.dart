class Garment {
  const Garment({
    required this.id,
    required this.userId,
    required this.name,
    required this.category,
    this.typeDetail,
    this.garmentTypeTags = const <String>[],
    this.keyAttributes = const <String>[],
    this.sizeLabel,
    this.warmth,
    this.seasons = const <String>[],
    this.styles = const <String>[],
    this.frequency,
    this.color,
    this.material,
    this.memberLabels = const <String>[],
    this.purchasedAt,
    this.imagePath,
    this.imagePathMaster,
    this.imagePathThumb,
    this.createdAt,
  });

  final String id;
  final String userId;
  final String name;
  final String category;
  final String? typeDetail;
  final List<String> garmentTypeTags;
  final List<String> keyAttributes;
  final String? sizeLabel;
  final double? warmth;
  final List<String> seasons;
  final List<String> styles;
  final String? frequency;
  final String? color;
  final String? material;
  final List<String> memberLabels;
  final DateTime? purchasedAt;
  final String? imagePath;
  final String? imagePathMaster;
  final String? imagePathThumb;
  final DateTime? createdAt;

  String? get memberLabel {
    if (memberLabels.isEmpty) {
      return null;
    }
    final String f = memberLabels.first.trim();
    return f.isEmpty ? null : f;
  }

  String? get displayImagePath => imagePathMaster ?? imagePath;

  String? get listDisplayImagePath => displayImagePath;

  factory Garment.fromJson(Map<String, dynamic> json) {
    return Garment(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      name: json['name'] as String? ?? '未命名衣物',
      category: json['category'] as String,
      typeDetail: json['type_detail'] as String?,
      garmentTypeTags: _stringList(json['garment_type_tags']),
      keyAttributes: _stringList(json['key_attributes']),
      sizeLabel: json['size_label'] as String?,
      warmth: (json['warmth'] as num?)?.toDouble(),
      seasons: _stringList(json['seasons']),
      styles: _stringList(json['styles']),
      frequency: json['frequency'] as String?,
      color: json['color'] as String?,
      material: json['material'] as String?,
      memberLabels: _memberLabelsFromJson(json),
      purchasedAt: json['purchased_at'] != null
          ? DateTime.tryParse(json['purchased_at'] as String)
          : null,
      imagePath: json['image_path'] as String?,
      imagePathMaster: json['image_path_master'] as String?,
      imagePathThumb: json['image_path_thumb'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
    );
  }

  static List<String> _memberLabelsFromJson(Map<String, dynamic> json) {
    final List<String> fromArr = _stringList(json['member_labels']);
    if (fromArr.isNotEmpty) {
      return fromArr;
    }
    final String? old = json['member_label'] as String?;
    final String t = old?.trim() ?? '';
    if (t.isNotEmpty) {
      return <String>[t];
    }
    return const <String>[];
  }

  static List<String> _stringList(dynamic value) {
    if (value == null) {
      return const <String>[];
    }
    if (value is List) {
      return value
          .map((dynamic e) => e.toString().trim())
          .where((String s) => s.isNotEmpty)
          .toList();
    }
    return const <String>[];
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'user_id': userId,
      'name': name,
      'category': category,
      if (typeDetail != null) 'type_detail': typeDetail,
      'garment_type_tags': garmentTypeTags,
      'key_attributes': keyAttributes,
      if (sizeLabel != null) 'size_label': sizeLabel,
      if (warmth != null) 'warmth': warmth,
      'seasons': seasons,
      'styles': styles,
      if (frequency != null) 'frequency': frequency,
      if (color != null) 'color': color,
      if (material != null) 'material': material,
      'member_labels': memberLabels,
      if (purchasedAt != null) 'purchased_at': purchasedAt!.toUtc().toIso8601String(),
      if (imagePath != null) 'image_path': imagePath,
      if (imagePathMaster != null) 'image_path_master': imagePathMaster,
      if (imagePathThumb != null) 'image_path_thumb': imagePathThumb,
      if (createdAt != null) 'created_at': createdAt!.toUtc().toIso8601String(),
    };
  }

  Map<String, dynamic> toInsertJson() {
    return <String, dynamic>{
      'name': name,
      'category': category,
      if (typeDetail != null) 'type_detail': typeDetail,
      'garment_type_tags': garmentTypeTags,
      'key_attributes': keyAttributes,
      if (sizeLabel != null) 'size_label': sizeLabel,
      if (warmth != null) 'warmth': warmth,
      'seasons': seasons,
      'styles': styles,
      if (frequency != null) 'frequency': frequency,
      if (color != null) 'color': color,
      if (material != null) 'material': material,
      'member_labels': memberLabels,
      if (purchasedAt != null) 'purchased_at': purchasedAt!.toUtc().toIso8601String(),
      if (imagePath != null) 'image_path': imagePath,
      if (imagePathMaster != null) 'image_path_master': imagePathMaster,
      if (imagePathThumb != null) 'image_path_thumb': imagePathThumb,
    };
  }
}
