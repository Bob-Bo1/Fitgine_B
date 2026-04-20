/// Supabase 连接信息。
///
/// 获取方式：https://supabase.com/dashboard → 你的项目 → **Project Settings** → **API**
/// - **Project URL** → 填到 [url]
/// - **anon public** 或 **Publishable key** → 填到 [anonKey]
///
/// 注意：`String.fromEnvironment` 的第一个参数只能是 **dart-define 变量名**（如 `SUPABASE_URL`），
/// 不能把真实 URL/key 写进括号里，否则永远读不到，会退回默认的空字符串。
///
/// 安全提示：不要把真实 key 提交到公开仓库；可用 `--dart-define=SUPABASE_URL=...` 覆盖。
class SupabaseCredentials {
  SupabaseCredentials._();

  /// 默认直连（开发时填写）；也可用 `--dart-define=SUPABASE_URL=...` 覆盖
  static const String url = 'https://mdspcfmuctifqsjwecwp.supabase.co';

  /// 默认 anon / publishable key；也可用 `--dart-define=SUPABASE_ANON_KEY=...` 覆盖
  static const String anonKey =
      'sb_publishable_oTTzInGRucsvbF0sKKFWNQ_AZZ0_xha';

  static String get effectiveUrl =>
      String.fromEnvironment('SUPABASE_URL', defaultValue: url);

  static String get effectiveAnonKey =>
      String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: anonKey);

  static bool get isConfigured =>
      effectiveUrl.isNotEmpty && effectiveAnonKey.isNotEmpty;
}
