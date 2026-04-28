import 'outfit_recommendation_result.dart';

String? _parseScene(Object? v) {
  if (v is! String) {
    return null;
  }
  final String t = v.trim();
  return t.isEmpty ? null : t;
}

List<String> _parseGarmentIds(Object? v) {
  if (v == null) {
    return <String>[];
  }
  if (v is List) {
    final List<String> out = <String>[];
    for (final dynamic x in v) {
      if (x == null) {
        continue;
      }
      final String t = x.toString().trim();
      if (t.isNotEmpty) {
        out.add(t);
      }
    }
    return out;
  }
  return <String>[];
}

class OutfitHistoryRow {
  const OutfitHistoryRow({
    required this.id,
    required this.title,
    required this.emoji,
    this.note,
    this.scene,
    this.createdAt,
    this.isSaved = false,
    this.garmentIds = const <String>[],
    this.outfitMeta,
    this.virtualTryonImageUrl,
    this.virtualTryonStoragePath,
    this.reason,
  });

  final String id;
  final String title;
  final String emoji;
  final String? note;
  /// 生成时主场景（[matchingScenes] 之一）；旧数据为 null 时仅在「全部」展示。
  final String? scene;
  final DateTime? createdAt;
  /// 为 true 时在「穿搭库」展示；生成记录默认为 false，需用户「加入穿搭库」。
  final bool isSaved;
  final List<String> garmentIds;
  final OutfitMeta? outfitMeta;
  final String? virtualTryonImageUrl;
  /// Private Storage path in bucket `outfit-tryon`；优先于 [virtualTryonImageUrl] 展示。
  final String? virtualTryonStoragePath;
  final String? reason;

  factory OutfitHistoryRow.fromJson(Map<String, dynamic> json) {
    OutfitMeta? meta;
    final dynamic om = json['outfit_meta'];
    if (om is Map) {
      meta = OutfitMeta.fromJson(
        Map<String, dynamic>.from(
          om.map((dynamic k, dynamic v) => MapEntry(k.toString(), v)),
        ),
      );
    }
    return OutfitHistoryRow(
      id: json['id'] as String,
      title: json['title'] as String? ?? '穿搭记录',
      emoji: json['emoji'] as String? ?? '👔',
      note: json['note'] as String?,
      scene: _parseScene(json['scene']),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
      isSaved: json['is_saved'] == true,
      garmentIds: _parseGarmentIds(json['garment_ids']),
      outfitMeta: meta,
      virtualTryonImageUrl: _strOrNull(json['virtual_tryon_image_url']),
      virtualTryonStoragePath: _strOrNull(json['virtual_tryon_storage_path']),
      reason: json['reason'] as String?,
    );
  }
}

String? _strOrNull(Object? v) {
  if (v == null) {
    return null;
  }
  final String t = v.toString().trim();
  if (t.isEmpty || t == 'null') {
    return null;
  }
  return t;
}
