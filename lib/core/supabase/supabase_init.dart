import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_credentials.dart';

/// 在 [main] 里 `await` 一次。未配置 URL/key 时跳过初始化，便于先做纯 UI。
Future<void> ensureSupabaseInitialized() async {
  if (!SupabaseCredentials.isConfigured) {
    debugPrint(
      '[Supabase] 未连接：请在 lib/core/supabase/supabase_credentials.dart 填写 url / anonKey，'
      '或使用 --dart-define=SUPABASE_URL / SUPABASE_ANON_KEY',
    );
    return;
  }

  await Supabase.initialize(
    url: SupabaseCredentials.effectiveUrl,
    anonKey: SupabaseCredentials.effectiveAnonKey,
  );

  if (kDebugMode) {
    await _probeSupabaseApi();
  }
}

/// 向 PostgREST 发一次「查不存在表」的请求：能收到典型错误即说明 URL/key/网络正常。
Future<void> _probeSupabaseApi() async {
  const String probeTable = '__fitgenie_connection_probe_do_not_create__';
  try {
    await Supabase.instance.client.from(probeTable).select().limit(1).maybeSingle();
    debugPrint('[Supabase] ✓ 初始化完成（探测表无数据或未报错）');
  } catch (e, stackTrace) {
    final String msg = e.toString().toLowerCase();
    final String stack = stackTrace.toString().toLowerCase();

    final bool looksLikeMissingTable = msg.contains('does not exist') ||
        msg.contains('schema cache') ||
        msg.contains('pgrst') ||
        msg.contains('42p01') ||
        msg.contains('permission denied for relation') ||
        stack.contains('postgrest');

    final bool looksLikeAuthOrNetwork = msg.contains('invalid api key') ||
        msg.contains('jwt') ||
        msg.contains('401') ||
        msg.contains('failed host lookup') ||
        msg.contains('socketexception') ||
        msg.contains('connection refused') ||
        msg.contains('handshake exception');

    if (looksLikeMissingTable) {
      debugPrint(
        '[Supabase] ✓ 已与项目 API 连通（探测表不存在，属正常现象）',
      );
    } else if (looksLikeAuthOrNetwork) {
      debugPrint(
        '[Supabase] ✗ 初始化后请求失败，请检查 URL、anon key、网络：$e',
      );
    } else {
      debugPrint('[Supabase] ? 无法自动判定，请人工核对控制台：$e');
    }
  }
}

/// 业务代码里使用：`SupabaseService.client`（已初始化时非空逻辑自行保证）
class SupabaseService {
  SupabaseService._();

  static SupabaseClient get client => Supabase.instance.client;
}
