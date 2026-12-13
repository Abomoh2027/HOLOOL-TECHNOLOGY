/// Public, build-time Supabase configuration.
///
/// Supply these values with --dart-define when building the app. Only the
/// publishable key belongs in a client app; never use a secret/service-role key.
abstract final class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabasePublishableKey =
      String.fromEnvironment('SUPABASE_PUBLISHTABLE_KEY');

  static bool get isConfigured =>
      supabaseUrl.startsWith('https://') &&
      supabasePublishableKey.startsWith('sb_publishable_');
}
