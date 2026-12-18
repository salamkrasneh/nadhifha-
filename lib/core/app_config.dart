class AppConfig {
  const AppConfig._();

  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://rrvilnqmgqatbmarxlcq.supabase.co',
  );
  static const supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InJydmlsbnFtZ3FhdGJtYXJ4bGNxIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTc1MDc3MzcsImV4cCI6MjExMzA4MzczN30.svh4yxXDMw3Ef0NZBm0CJClLk9idQYfG3oaZ-MpqsPY',
  );

  static bool get isConfigured =>
      supabaseUrl.startsWith('https://') && supabaseAnonKey.isNotEmpty;

  static String get missingMessage {
    final missing = <String>[];
    if (!supabaseUrl.startsWith('https://')) {
      missing.add('SUPABASE_URL (رابط مشروع Supabase)');
    }
    if (supabaseAnonKey.isEmpty) {
      missing.add('SUPABASE_ANON_KEY (المفتاح العام anon key)');
    }
    return missing.isEmpty
        ? ''
        : 'القيم الناقصة: ${missing.join('، ')}.';
  }
}
