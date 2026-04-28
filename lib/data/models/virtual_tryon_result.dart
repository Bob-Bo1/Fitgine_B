import 'dart:convert';

/// Coze 虚拟试穿工作流根 JSON（可包在 `data` / `result` 外层，与穿搭推荐同解包规则）。
class VirtualTryonResult {
  const VirtualTryonResult({
    required this.ok,
    this.errorCode,
    this.errorMessage,
    this.resultImageUrl,
    this.resultImageBase64,
    this.meta,
    this.rawError,
  });

  final bool ok;
  final String? errorCode;
  final String? errorMessage;
  final String? resultImageUrl;
  final String? resultImageBase64;
  final Map<String, Object?>? meta;
  final String? rawError;

  static VirtualTryonResult fromJson(Map<String, dynamic> m) {
    final bool o = m['ok'] == true;
    return VirtualTryonResult(
      ok: o,
      errorCode: _str(m['error_code']) ?? _str(m['errorCode']),
      errorMessage: _str(m['error_message']) ?? _str(m['errorMessage']),
      resultImageUrl:
          _str(m['result_image_url']) ?? _str(m['resultImageUrl']),
      resultImageBase64:
          _str(m['result_image_base64']) ?? _str(m['resultImageBase64']),
      meta: _meta(m['meta']),
    );
  }

  static String? _str(Object? v) {
    if (v == null) {
      return null;
    }
    final String t = v.toString().trim();
    if (t.isEmpty || t == 'null') {
      return null;
    }
    return t;
  }

  static Map<String, Object?>? _meta(Object? v) {
    if (v is! Map) {
      return null;
    }
    return v.map(
      (dynamic k, dynamic val) => MapEntry(k.toString(), val as Object?),
    );
  }

  static bool _looksLikeResult(Map<String, dynamic> m) {
    return m.containsKey('ok') ||
        m.containsKey('result_image_url') ||
        m.containsKey('resultImageUrl');
  }

  static Map<String, dynamic>? _unwrap(Map<String, dynamic> m) {
    for (final String k in <String>['data', 'result', 'output', 'body']) {
      final dynamic v = m[k];
      if (v is Map<String, dynamic>) {
        return v;
      }
      if (v is Map) {
        return Map<String, dynamic>.from(
          v.map(
            (dynamic k2, dynamic v2) => MapEntry(k2.toString(), v2),
          ),
        );
      }
    }
    return null;
  }

  static VirtualTryonResult? tryParseRoot(Map<String, dynamic> root) {
    Map<String, dynamic> m = Map<String, dynamic>.from(root);
    for (int i = 0; i < 6; i++) {
      if (_looksLikeResult(m)) {
        return fromJson(m);
      }
      final String? s = m['result']?.toString() ?? m['output']?.toString();
      if (s != null && s.trim().startsWith('{')) {
        try {
          final dynamic d = jsonDecode(s);
          if (d is Map<String, dynamic>) {
            m = d;
            continue;
          }
        } catch (_) {}
      }
      final Map<String, dynamic>? next = _unwrap(m);
      if (next == null) {
        break;
      }
      m = next;
    }
    if (_looksLikeResult(m)) {
      return fromJson(m);
    }
    return null;
  }
}
