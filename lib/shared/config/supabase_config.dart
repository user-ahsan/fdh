/// Shared Supabase configuration constants.
/// Single source of truth for Supabase URL and anon key
/// used by both main.dart and background sync isolates.
class SupabaseConfig {

  SupabaseConfig._();
  static const String url = 'https://wvyufvouxqhmzaakvaca.supabase.co';
  static const String anonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Ind2eXVmdm91eHFobXphYWt2YWNhIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NTc5MjI5NDUsImV4cCI6MjA3MzQ5ODk0NX0.yQ15Eb1L-xy6lSLQbIfLhzDLn1xFwIvjshyR7mpNCio';

  /// Health endpoint for reachability probing.
  static const String healthEndpoint = '$url/auth/v1/health';
}
