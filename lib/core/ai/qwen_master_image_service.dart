import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'dashscope_credentials.dart';
import '../wardrobe/garment_image_processing.dart';

/// 北京地域多模态生成（图像编辑）；新加坡见阿里云文档 `dashscope-intl.aliyuncs.com`。
const String kDashScopeMultimodalGenerationBeijing =
    'https://dashscope.aliyuncs.com/api/v1/services/aigc/multimodal-generation/generation';

/// 默认：万相 `wan2.7-image`；可 `--dart-define=QWEN_IMAGE_MODEL=wan2.7-image-pro` 等覆盖。
const String kQwenImageModelDefault = 'wan2.7-image';

/// 主图编辑指令（中文，≤800 字）：透明底、单件、五类择一、电商展示角度见文内。
const String kMasterImageEditPrompt =
    '先判断原图主体属于哪一类：衣服（上装）、裤子、首饰、外套、鞋。一次只输出这一类里的一件商品，不要凭空画出原图没有的服饰或配饰，不要成套搭配。'
    '若画面里同时出现多件或多类，只保留视觉占比最大的那一件，其余去掉。若有人物，去掉人体，只保留这一件商品。'
    '【背景必须透明】整图须为带透明通道的 PNG 语义：仅保留紧贴商品外轮廓的像素，其余区域 alpha=0。'
    '不得出现与服装本体分离的色块、灰斑、水渍状、椭圆形或块状阴影、地面/台面接触影、外扩投影。商品下方禁止任何「孤立阴影」或装饰性灰团。'
    '禁止白底、灰底、浅色底、渐变底、棚拍幕布、墙面、地面、台面等实色或纹理背景。'
    '【构图与尺寸】采用「紧凑主图」：单件商品在画幅中尽量放大，主轮廓占据画面可见面积的主要部分（约七成以上），四周留白少，不要细长竖条或上下空洞很大的排版。长宽比宜接近 1:1 或 4:5，避免在过高画布上只放一小件。'
    '光线柔和均匀、主体视觉居中、材质清晰；衣服、裤子、首饰、外套用正视图（正面展示）；鞋用约 45° 俯视。'
    '保持款式与颜色真实，不添加水印、文字、标价或装饰框。';

/// 与 [kMasterImageEditPrompt] 配套的负面描述（英文便于多数图像模型解析）。
const String _kMasterImageNegativePrompt =
    'white background, gray background, beige background, cream background, '
    'solid backdrop, opaque background, studio background, gradient background, '
    'floor, wall, table, surface, environment, room, indoor scene, '
    'ground shadow, contact shadow, drop shadow, cast shadow, shadow puddle, '
    'product shadow, floating shadow, soft blob under garment, '
    'reflection on floor, isolated gray shape, stain, smudge, '
    'huge empty margins, tiny product, letterboxing, tall canvas with small item, '
    'human body, face, skin, hands, feet, hair, '
    'watermark, text, logo, price tag, frame, heavy blur, '
    'multiple garments, full outfit, coordinated look, extra clothing, lookbook, '
    'deformed product';

/// DashScope 万相图像 API 返回的「主图」结果（通常为 PNG 字节）。
class QwenMasterImageResult {
  const QwenMasterImageResult({
    required this.bytes,
    required this.mimeType,
  });

  final Uint8List bytes;
  final String mimeType;
}

/// 调用 DashScope 万相 [multimodal-generation](https://help.aliyun.com/zh/model-studio/wan-image-edit) 生成展示用主图。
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
        'negative_prompt': _kMasterImageNegativePrompt,
        'prompt_extend': false,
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
      throw Exception('万相图像 HTTP ${res.statusCode}: ${res.body}');
    }

    final dynamic decoded = jsonDecode(res.body);
    if (decoded is! Map<String, dynamic>) {
      throw FormatException('万相响应不是 JSON 对象: ${res.body}');
    }

    final String? url = _firstImageUrl(decoded);
    if (url == null || url.isEmpty) {
      final dynamic errCode = decoded['code'];
      final dynamic errMsg = decoded['message'] ?? decoded['msg'];
      if (errCode != null || errMsg != null) {
        throw Exception('万相: $errCode ${errMsg ?? ''}');
      }
      throw FormatException('万相响应中未找到输出图片 URL: ${res.body}');
    }

    final http.Response img = await http
        .get(Uri.parse(url))
        .timeout(const Duration(seconds: 90));
    if (img.statusCode < 200 || img.statusCode >= 300) {
      throw Exception('下载主图失败 HTTP ${img.statusCode}');
    }

    final Uint8List raw = img.bodyBytes;
    final Uint8List? jpeg = tryCompressMasterToJpeg(raw);
    if (jpeg != null) {
      return QwenMasterImageResult(
        bytes: jpeg,
        mimeType: 'image/jpeg',
      );
    }
    return QwenMasterImageResult(
      bytes: raw,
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
