import '../../core/wardrobe/garment_constants.dart';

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
    this.washStatus,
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
  /// 衣物类型多选（替代原「衣物类型」红框主数据）。
  final List<String> garmentTypeTags;
  /// 关键属性多选。
  final List<String> keyAttributes;
  final String? sizeLabel;
  final double? warmth;
  final List<String> seasons;
  final List<String> styles;
  final String? frequency;
  final String? washStatus;
  final String? color;
  final String? material;
  /// 家庭成员展示名（不含「全部成员」筛选项）；可多选。
  final List<String> memberLabels;
  /// 购买日期；未单独记录时可与 [createdAt] 同日。
  final DateTime? purchasedAt;
  /// 原图：bucket `garment-images` 内 Storage 路径（私有桶；通过签名 URL 加载）。
  final String? imagePath;

  /// 主图（抠图/展示优化）；为空时列表与详情大图使用 [imagePath]。
  final String? imagePathMaster;

  /// 独立缩略图（JPEG，上传时生成）。UI 中衣帽库/穿搭等与详情已统一用 [displayImagePath]，本字段可仍用于占库或他处。
  final String? imagePathThumb;

  final DateTime? createdAt;

  /// 兼容单选旧逻辑：取第一个；新数据请用 [memberLabels]。
  String? get memberLabel {
    if (memberLabels.isEmpty) {
      return null;
    }
    final String f = memberLabels.first.trim();
    return f.isEmpty ? null : f;
  }

  /// 详情/编辑顶部大图：主图优先，否则原图。
  String? get displayImagePath => imagePathMaster ?? imagePath;

  /// 衣帽库网格、穿搭小图等：与 [displayImagePath] **同一路径**，与详情共用签名 URL 与 [CachedNetworkImage] 缓存。
  String? get listDisplayImagePath => displayImagePath;

  /// 是否可作为默认穿搭候选（待清洗/送洗中排除）。
  bool get isWearable => washStatus == kWearableWashStatus;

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
      washStatus: json['wash_status'] as String?,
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

  /// 与 [fromJson] 对仗，供本机持久化缓存用。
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
      if (washStatus != null) 'wash_status': washStatus,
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
      if (washStatus != null) 'wash_status': washStatus,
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
