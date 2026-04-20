/// AI / 后端返回的衣物字段（用于填充添加衣物表单）。
class GarmentRecognitionResult {
  const GarmentRecognitionResult({
    required this.typeLine,
    this.seasons = const <String>[],
    this.styles = const <String>[],
    this.warmth,
    this.sizeLabel,
    this.frequency,
    this.washStatus,
    this.color,
    this.material,
    this.confidence,
  });

  /// 与现有保存逻辑一致，如：`衣服 - 休闲T恤`
  final String typeLine;
  final List<String> seasons;
  final List<String> styles;
  final double? warmth;
  final String? sizeLabel;
  final String? frequency;
  final String? washStatus;
  final String? color;
  final String? material;
  final double? confidence;

  factory GarmentRecognitionResult.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic> m = _unwrap(json);
    final String category =
        (m['category'] ?? m['大类'] ?? '').toString().trim();
    final String name = (m['name'] ?? m['名称'] ?? m['title'] ?? '')
        .toString()
        .trim();
    String typeLine = (m['type_detail'] ?? m['typeDetail'] ?? '')
        .toString()
        .trim();
    if (typeLine.isEmpty && category.isNotEmpty) {
      typeLine =
          name.isNotEmpty ? '$category - $name' : category;
    }
    if (typeLine.isEmpty) {
      typeLine = '衣服 - 未命名';
    }

    final List<String> seasons = _stringList(m['seasons'] ?? m['季节']);
    final List<String> styles = _stringList(m['styles'] ?? m['风格']);

    final double? warmth = _parseDouble(m['warmth'] ?? m['温暖度']);

    return GarmentRecognitionResult(
      typeLine: typeLine,
      seasons: seasons,
      styles: styles,
      warmth: warmth,
      sizeLabel: _optString(m['size_label'] ?? m['尺寸']),
      frequency: _optString(m['frequency'] ?? m['使用频率']),
      washStatus: _optString(m['wash_status'] ?? m['清洗状态']),
      color: _optString(m['color'] ?? m['颜色'] ?? m['colour']),
      material: _optString(m['material'] ?? m['材质'] ?? m['面料']),
      confidence: _parseDouble(m['confidence'] ?? m['准确率']),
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
