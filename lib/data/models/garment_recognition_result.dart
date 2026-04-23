import 'dart:convert';
import 'dart:typed_data';

/// AI / 后端返回的衣物字段（用于填充添加衣物表单）。
class GarmentRecognitionResult {
  const GarmentRecognitionResult({
    required this.typeLine,
    this.category,
    this.name,
    this.garmentTypeTags = const <String>[],
    this.keyAttributes = const <String>[],
    this.seasons = const <String>[],
    this.styles = const <String>[],
    this.warmth,
    this.sizeLabel,
    this.frequency,
    this.washStatus,
    this.color,
    this.material,
    this.confidence,
    this.masterImageBytes,
    this.masterMimeType,
  });

  /// 与现有保存逻辑一致，如：`衣服 - 休闲T恤`（若工作流已返回 [garmentTypeTags] 可逐步弱化）。
  final String typeLine;
  /// 顶层分类（六类之一），可与 [typeLine] 并存。
  final String? category;
  /// 工作流返回的短标题；可写入衣帽库 [Garment.name]（见 App 中识别后的保存逻辑）。
  final String? name;
  final List<String> garmentTypeTags;
  final List<String> keyAttributes;
  final List<String> seasons;
  final List<String> styles;
  final double? warmth;
  final String? sizeLabel;
  final String? frequency;
  final String? washStatus;
  final String? color;
  final String? material;
  final double? confidence;

  /// Coze 阶段 A 生成的主图（抠图/展示优化）；无则仅上传原图。
  final Uint8List? masterImageBytes;

  /// 主图 MIME，如 `image/png`；默认 `image/png`。
  final String? masterMimeType;

  factory GarmentRecognitionResult.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic> m = _unwrap(json);
    _mergeRootKeys(json, m);
    final String categoryRaw =
        (m['category'] ?? m['大类'] ?? '').toString().trim();
    final String name = (m['name'] ?? m['名称'] ?? m['title'] ?? '')
        .toString()
        .trim();
    final List<String> garmentTypeTags = _stringList(
      m['garment_type_tags'] ?? m['garmentTypeTags'] ?? m['衣物类型'],
    );
    final List<String> keyAttributes = _stringList(
      m['key_attributes'] ?? m['keyAttributes'] ?? m['关键属性'],
    );
    String typeLine = (m['type_detail'] ?? m['typeDetail'] ?? '')
        .toString()
        .trim();
    if (typeLine.isEmpty && categoryRaw.isNotEmpty) {
      typeLine =
          name.isNotEmpty ? '$categoryRaw - $name' : categoryRaw;
    }
    if (typeLine.isEmpty) {
      typeLine = '衣服 - 未命名';
    }

    final List<String> seasons = _stringList(m['seasons'] ?? m['季节']);
    final List<String> styles = _stringList(m['styles'] ?? m['风格']);

    final double? warmth = _parseDouble(m['warmth'] ?? m['温暖度']);

    final String? masterB64 = _optString(
      m['master_image_base64'] ?? m['主图_base64'],
    );
    Uint8List? masterBytes;
    if (masterB64 != null && masterB64.isNotEmpty) {
      try {
        masterBytes = base64Decode(masterB64);
      } catch (_) {
        masterBytes = null;
      }
    }
    final String? masterMt =
        _optString(m['master_mime_type'] ?? m['主图_mime_type']) ??
            (masterBytes != null ? 'image/png' : null);

    return GarmentRecognitionResult(
      typeLine: typeLine,
      category: categoryRaw.isNotEmpty ? categoryRaw : null,
      name: name.isNotEmpty ? name : null,
      garmentTypeTags: garmentTypeTags,
      keyAttributes: keyAttributes,
      seasons: seasons,
      styles: styles,
      warmth: warmth,
      sizeLabel: _optString(m['size_label'] ?? m['尺寸']),
      frequency: _optString(m['frequency'] ?? m['使用频率']),
      washStatus: _optString(m['wash_status'] ?? m['清洗状态']),
      color: _optString(m['color'] ?? m['颜色'] ?? m['colour']),
      material: _optString(m['material'] ?? m['材质'] ?? m['面料']),
      confidence: _parseDouble(m['confidence'] ?? m['准确率']),
      masterImageBytes: masterBytes,
      masterMimeType: masterMt,
    );
  }

  static Map<String, dynamic> _unwrap(Map<String, dynamic> json) {
    final dynamic data = json['data'] ?? json['result'] ?? json['output'];
    if (data is Map<String, dynamic>) {
      return data;
    }
    if (data is Map) {
      return Map<String, dynamic>.from(data);
    }
    return json;
  }

  /// 主图字段有时在响应最外层，与 `data` 并列。
  static void _mergeRootKeys(
    Map<String, dynamic> json,
    Map<String, dynamic> m,
  ) {
    const List<String> keys = <String>[
      'master_image_base64',
      'master_mime_type',
      '主图_base64',
      '主图_mime_type',
    ];
    for (final String k in keys) {
      if (json[k] != null && !m.containsKey(k)) {
        m[k] = json[k];
      }
    }
  }

  static List<String> _stringList(dynamic v) {
    if (v == null) {
      return const <String>[];
    }
    if (v is List) {
      return v.map((dynamic e) => e.toString().trim()).where((String s) => s.isNotEmpty).toList();
    }
    final String s = v.toString().trim();
    return s.isEmpty ? const <String>[] : <String>[s];
  }

  static String? _optString(dynamic v) {
    if (v == null) {
      return null;
    }
    final String s = v.toString().trim();
    return s.isEmpty ? null : s;
  }

  static double? _parseDouble(dynamic v) {
    if (v == null) {
      return null;
    }
    if (v is num) {
      return v.toDouble();
    }
    return double.tryParse(v.toString());
  }
}
