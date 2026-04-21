// 将本地照片编码为与 App 一致的 Coze 识别请求 JSON，用于真实识别效果测试。
// 成功响应可能含 master_image_base64 / master_mime_type（工作流两阶段：原图→主图→属性）。
//
// 用法（在项目根目录）：
//   dart run tool/coze_test_payload.dart path/to/photo.jpg
//   dart run tool/coze_test_payload.dart path/to/photo.jpg --out tool/coze_last_payload.json
//
// 将输出复制到 Postman / 扣子 HTTP 调试，或：
//   dart run tool/coze_test_payload.dart photo.jpg | clip   # Windows 剪贴板
//
// 配合 curl（需自行设置环境变量或替换占位符）：
//   $env:COZE_TOKEN="Bearer_xxx"; dart run tool/coze_test_payload.dart photo.jpg --curl https://xxx.coze.site/run

import 'dart:convert';
import 'dart:io';

const String _defaultUserId = '11111111-1111-4111-8111-111111111111';
const String _defaultGarmentId = '22222222-2222-4222-8222-222222222222';

void main(List<String> args) {
  final _Args p = _parseArgs(args);
  if (p.help || p.imagePath == null) {
    stderr.writeln('''
用法: dart run tool/coze_test_payload.dart <图片路径> [选项]

将本地 JPEG/PNG/WebP 转为与客户端一致的 JSON（image_base64 + mime_type + user_id + garment_id …）。

选项:
  --user-id <uuid>       默认 $_defaultUserId
  --garment-id <uuid>    默认 $_defaultGarmentId
  --locale <tag>         默认 zh-CN
  --no-family            不传 family_member_labels
  --out <file>           同时写入文件（勿提交含真实 Token 的响应）
  --curl <workflow_url>  额外打印一条 curl 示例（需环境变量 COZE_TOKEN）
  -h, --help             显示此说明
''');
    exit(p.help ? 0 : 64);
  }

  final File file = File(p.imagePath!);
  if (!file.existsSync()) {
    stderr.writeln('文件不存在: ${p.imagePath}');
    exit(1);
  }

  final List<int> bytes = file.readAsBytesSync();
  if (bytes.isEmpty) {
    stderr.writeln('文件为空');
    exit(1);
  }

  final String mime = _mimeFromPath(p.imagePath!);
  final String b64 = base64Encode(bytes);

  final Map<String, dynamic> payload = <String, dynamic>{
    'image_base64': b64,
    'mime_type': mime,
    'user_id': p.userId,
    'garment_id': p.garmentId,
    'locale': p.locale,
  };
  if (!p.noFamily) {
    payload['family_member_labels'] = <String>['爸爸', '妈妈'];
  }

  const JsonEncoder enc = JsonEncoder.withIndent('  ');
  final String json = enc.convert(payload);

  stdout.writeln(json);

  if (p.outPath != null) {
    File(p.outPath!).writeAsStringSync(json);
    stderr.writeln('已写入: ${p.outPath}');
  }

  if (p.curlUrl != null) {
    final String? token = Platform.environment['COZE_TOKEN']?.trim();
    if (token == null || token.isEmpty) {
      stderr.writeln(
        '未设置环境变量 COZE_TOKEN，跳过 curl 示例。PowerShell: \$env:COZE_TOKEN="你的Token"',
      );
    } else {
      final File tmp = File(
        '${Directory.systemTemp.path}${Platform.pathSeparator}'
        'coze_payload_${DateTime.now().millisecondsSinceEpoch}.json',
      );
      tmp.writeAsStringSync(json);
      stderr.writeln('');
      stderr.writeln('以下已将请求体写入临时文件（避免命令行过长），可直接执行：');
      stderr.writeln(
        'curl -sS -X POST "${p.curlUrl}" ^'
        '\n  -H "Content-Type: application/json; charset=utf-8" ^'
        '\n  -H "Authorization: Bearer %COZE_TOKEN%" ^'
        '\n  --data-binary "@${tmp.path}"',
      );
      stderr.writeln('');
      stderr.writeln('cmd.exe 请先: set COZE_TOKEN=你的Token');
      stderr.writeln('临时文件: ${tmp.path}（可手动删除）');
    }
  }
}

String _mimeFromPath(String path) {
  final String lower = path.toLowerCase();
  if (lower.endsWith('.png')) {
    return 'image/png';
  }
  if (lower.endsWith('.webp')) {
    return 'image/webp';
  }
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
    return 'image/jpeg';
  }
  return 'image/jpeg';
}

class _Args {
  _Args({
    this.help = false,
    this.imagePath,
    this.userId = _defaultUserId,
    this.garmentId = _defaultGarmentId,
    this.locale = 'zh-CN',
    this.noFamily = false,
    this.outPath,
    this.curlUrl,
  });

  final bool help;
  final String? imagePath;
  final String userId;
  final String garmentId;
  final String locale;
  final bool noFamily;
  final String? outPath;
  final String? curlUrl;
}

_Args _parseArgs(List<String> args) {
  if (args.isEmpty) {
    return _Args();
  }
  bool help = false;
  String? imagePath;
  String userId = _defaultUserId;
  String garmentId = _defaultGarmentId;
  String locale = 'zh-CN';
  bool noFamily = false;
  String? outPath;
  String? curlUrl;

  final List<String> rest = <String>[];
  for (int i = 0; i < args.length; i++) {
    final String a = args[i];
    if (a == '-h' || a == '--help') {
      help = true;
    } else if (a == '--user-id' && i + 1 < args.length) {
      userId = args[++i];
    } else if (a == '--garment-id' && i + 1 < args.length) {
      garmentId = args[++i];
    } else if (a == '--locale' && i + 1 < args.length) {
      locale = args[++i];
    } else if (a == '--no-family') {
      noFamily = true;
    } else if (a == '--out' && i + 1 < args.length) {
      outPath = args[++i];
    } else if (a == '--curl' && i + 1 < args.length) {
      curlUrl = args[++i];
    } else if (!a.startsWith('-')) {
      rest.add(a);
    }
  }
  if (rest.isNotEmpty) {
    imagePath = rest.first;
  }
  return _Args(
    help: help,
    imagePath: imagePath,
    userId: userId,
    garmentId: garmentId,
    locale: locale,
    noFamily: noFamily,
    outPath: outPath,
    curlUrl: curlUrl,
  );
}
