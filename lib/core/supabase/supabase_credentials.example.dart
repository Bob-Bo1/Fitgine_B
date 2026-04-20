/// 复制此文件为 `supabase_credentials.dart` 并填入真实值（该文件可加入 .gitignore）。
/// 或全程使用：`flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`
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
