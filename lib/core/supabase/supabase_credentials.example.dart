/// 复制此文件为 `supabase_credentials.dart` 并填入你的 Supabase 项目信息。
/// 获取方式：https://supabase.com/dashboard → 你的项目 → **Project Settings** → **API**
/// - **Project URL** → 填到 `url`
/// - **anon public** / **Publishable key** → 填到 `anonKey`
///
/// 或使用 dart-define 注入：
/// ```bash
/// flutter run --dart-define=SUPABASE_URL=https://你的项目.supabase.co \
///             --dart-define=SUPABASE_ANON_KEY=你的key
/// ```
class SupabaseCredentials {
  SupabaseCredentials._();

  static const String url = 'https://YOUR_PROJECT.supabase.co';
  static const String anonKey = 'YOUR_ANON_PUBLIC_KEY';

  static String get effectiveUrl =>
      String.fromEnvironment('SUPABASE_URL', defaultValue: url);

  static String get effectiveAnonKey =>
      String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: anonKey);

  static bool get isConfigured =>
      effectiveUrl.isNotEmpty && effectiveAnonKey.isNotEmpty;
}
