import '../../core/wardrobe/garment_constants.dart';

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
    this.color,
    this.material,
    this.memberLabel,
    this.imagePath,
    this.imagePathMaster,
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
  final String? color;
  final String? material;
  final String? memberLabel;
  /// 原图：bucket `garment-images` 内 Storage 路径（私有桶；通过签名 URL 加载）。
  final String? imagePath;

  /// 主图（抠图/展示优化）；为空时列表与详情大图使用 [imagePath]。
  final String? imagePathMaster;

  final DateTime? createdAt;

  /// 列表/详情顶部大图：主图优先，否则原图。
  String? get displayImagePath => imagePathMaster ?? imagePath;

  /// 是否可作为默认穿搭候选（待清洗/送洗中排除）。
  bool get isWearable => washStatus == kWearableWashStatus;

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
      color: json['color'] as String?,
      material: json['material'] as String?,
      memberLabel: json['member_label'] as String?,
      imagePath: json['image_path'] as String?,
      imagePathMaster: json['image_path_master'] as String?,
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

  /// 与 [fromJson] 对仗，供本机持久化缓存用。
  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'user_id': userId,
      'name': name,
      'category': category,
      if (typeDetail != null) 'type_detail': typeDetail,
      if (sizeLabel != null) 'size_label': sizeLabel,
      if (warmth != null) 'warmth': warmth,
      'seasons': seasons,
      'styles': styles,
      if (frequency != null) 'frequency': frequency,
      if (washStatus != null) 'wash_status': washStatus,
      if (color != null) 'color': color,
      if (material != null) 'material': material,
      if (memberLabel != null) 'member_label': memberLabel,
      if (imagePath != null) 'image_path': imagePath,
      if (imagePathMaster != null) 'image_path_master': imagePathMaster,
      if (createdAt != null) 'created_at': createdAt!.toUtc().toIso8601String(),
    };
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
      if (color != null) 'color': color,
      if (material != null) 'material': material,
      if (memberLabel != null) 'member_label': memberLabel,
      if (imagePath != null) 'image_path': imagePath,
      if (imagePathMaster != null) 'image_path_master': imagePathMaster,
    };
  }
}
