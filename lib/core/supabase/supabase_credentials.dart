/// Supabase 连接信息。
///
/// ## 配置方式（任选其一）
///
/// **方式 A（推荐本地开发）**：复制 `lib/core/supabase/supabase_credentials.example.dart`
/// 覆盖此文件，填入你的 Supabase 项目信息。
/// `.gitignore` 已排除此文件，不会提交到仓库。
///
/// **方式 B（CI / 多环境）**：使用 dart-define 注入
/// ```bash
/// flutter run --dart-define=SUPABASE_URL=https://你的项目.supabase.co \
///             --dart-define=SUPABASE_ANON_KEY=你的anon_key
/// ```
///
/// 获取方式：https://supabase.com/dashboard → 你的项目 → **Project Settings** → **API**
/// - **Project URL** → 填到 `SUPABASE_URL`
/// - **anon public** / **Publishable key** → 填到 `SUPABASE_ANON_KEY`
class SupabaseCredentials {
  SupabaseCredentials._();

  static const String url =
      'https://YOUR_PROJECT.supabase.co';

  static const String anonKey = 'YOUR_ANON_PUBLIC_KEY';

  static String get effectiveUrl =>
      String.fromEnvironment('SUPABASE_URL', defaultValue: url);

  static String get effectiveAnonKey =>
      String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: anonKey);

  static bool get isConfigured =>
      effectiveUrl.isNotEmpty && effectiveAnonKey.isNotEmpty;
}
