import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'dashscope_credentials.dart';

/// 北京地域多模态生成（图像编辑）；新加坡见阿里云文档 `dashscope-intl.aliyuncs.com`。
const String kDashScopeMultimodalGenerationBeijing =
    'https://dashscope.aliyuncs.com/api/v1/services/aigc/multimodal-generation/generation';

/// 默认：`qwen-image-2.0`；可 `--dart-define=QWEN_IMAGE_MODEL=qwen-image-2.0-pro`。
const String kQwenImageModelDefault = 'qwen-image-2.0';

/// 主图编辑指令（中文，≤800 字）。
const String kMasterImageEditPrompt =
    '将图中衣物作为唯一主体：去除杂乱背景，改为干净白底或透明背景效果，衣物完整居中，构图适合手机购物 App 列表与详情页展示，类似电商商品图。保持真实颜色与款式，不添加水印、文字、价格标签或装饰边框。';

/// 千问图像 API 返回的「主图」结果（通常为 PNG 字节）。
class QwenMasterImageResult {
  const QwenMasterImageResult({
    required this.bytes,
    required this.mimeType,
  });

  final Uint8List bytes;
  final String mimeType;
}

/// 调用 DashScope [multimodal-generation](https://help.aliyun.com/zh/model-studio/) 生成展示用主图。
///
/// 入参为 `data:{mime};base64,...`；出参为临时 URL，服务内会 [http.get] 拉取为字节。
class QwenMasterImageService {
  QwenMasterImageService();

  String get _endpoint {
    const String v = String.fromEnvironment(
      'DASHSCOPE_ENDPOINT',
      defaultValue: kDashScopeMultimodalGenerationBeijing,
    );
    final String t = v.trim();
    return t.isNotEmpty ? t : kDashScopeMultimodalGenerationBeijing;
  }

  String get _model {
    const String v = String.fromEnvironment(
      'QWEN_IMAGE_MODEL',
      defaultValue: kQwenImageModelDefault,
    );
    final String t = v.trim();
    return t.isNotEmpty ? t : kQwenImageModelDefault;
  }

  /// 基于原图生成主图；失败时由调用方决定是否降级为仅用原图识别。
  Future<QwenMasterImageResult> generateMasterImage({
    required Uint8List imageBytes,
    required String mimeType,
  }) async {
    if (!DashScopeCredentials.isConfigured) {
      throw StateError('DASHSCOPE_API_KEY 未配置');
    }
    final String key = DashScopeCredentials.effectiveApiKey;
    final String mt = mimeType.trim().isEmpty ? 'image/jpeg' : mimeType.trim();
    final String dataUri =
        'data:$mt;base64,${base64Encode(imageBytes)}';

    final Map<String, dynamic> body = <String, dynamic>{
      'model': _model,
      'input': <String, dynamic>{
        'messages': <Map<String, dynamic>>[
          <String, dynamic>{
            'role': 'user',
            'content': <Map<String, String>>[
              <String, String>{'image': dataUri},
              <String, String>{'text': kMasterImageEditPrompt},
            ],
          },
        ],
      },
      'parameters': <String, dynamic>{
        'n': 1,
        'negative_prompt': ' ',
        'prompt_extend': true,
        'watermark': false,
      },
    };

    final http.Response res = await http
        .post(
          Uri.parse(_endpoint),
          headers: <String, String>{
            'Content-Type': 'application/json; charset=utf-8',
            'Accept': 'application/json',
            'Authorization': 'Bearer $key',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 180));

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('千问图像 HTTP ${res.statusCode}: ${res.body}');
    }

    final dynamic decoded = jsonDecode(res.body);
    if (decoded is! Map<String, dynamic>) {
      throw FormatException('千问响应不是 JSON 对象: ${res.body}');
    }

    final String? url = _firstImageUrl(decoded);
    if (url == null || url.isEmpty) {
      final dynamic errCode = decoded['code'];
      final dynamic errMsg = decoded['message'] ?? decoded['msg'];
      if (errCode != null || errMsg != null) {
        throw Exception('千问: $errCode ${errMsg ?? ''}');
      }
      throw FormatException('千问响应中未找到输出图片 URL: ${res.body}');
    }

    final http.Response img = await http
        .get(Uri.parse(url))
        .timeout(const Duration(seconds: 90));
    if (img.statusCode < 200 || img.statusCode >= 300) {
      throw Exception('下载主图失败 HTTP ${img.statusCode}');
    }

    return QwenMasterImageResult(
      bytes: img.bodyBytes,
      mimeType: 'image/png',
    );
  }

  String? _firstImageUrl(Map<String, dynamic> json) {
    final dynamic output = json['output'];
    if (output is! Map<String, dynamic>) {
      return null;
    }
    final List<dynamic>? choices = output['choices'] as List<dynamic>?;
    if (choices == null || choices.isEmpty) {
      return null;
    }
    final dynamic first = choices.first;
    if (first is! Map<String, dynamic>) {
      return null;
    }
    final dynamic message = first['message'];
    if (message is! Map<String, dynamic>) {
      return null;
    }
    final List<dynamic>? content = message['content'] as List<dynamic>?;
    if (content == null) {
      return null;
    }
    for (final dynamic item in content) {
      if (item is Map<String, dynamic>) {
        final dynamic im = item['image'];
        if (im != null) {
          final String s = im.toString().trim();
          if (s.startsWith('http://') || s.startsWith('https://')) {
            return s;
          }
        }
      }
    }
    return null;
  }
}
