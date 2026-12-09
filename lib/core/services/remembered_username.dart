import 'package:shared_preferences/shared_preferences.dart';

/// Opt-in storage for the sign-in email so returning users do not have to
/// retype it (MA-777).
///
/// Only the username lives here. The password is never written to
/// preferences; silent login keeps using the encrypted value in secure
/// storage.
class RememberedUsername {
  static const String preferenceKey = 'remembered_username';

  /// SSO accepts trailing characters and mixed case, and the app already
  /// normalizes usernames for display in the profile tile, so the remembered
  /// value uses the same shape.
  static String normalize(String username) {
    final lowered = username.trim().toLowerCase();
    final match = RegExp(r'ucsd.edu').firstMatch(lowered);
    return match != null ? lowered.substring(0, match.end) : lowered;
  }

  /// Returns the stored username, or null when nothing usable is stored.
  /// A failure to read preferences is treated as "not remembered" rather
  /// than as an error the sign-in flow has to handle.
  static Future<String?> read() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final username = prefs.getString(preferenceKey);
      if (username == null || username.trim().isEmpty) return null;
      return username;
    } catch (e) {
      print('Failed to read remembered username: $e');
      return null;
    }
  }

  /// Stores [username] so it can prefill the next sign-in. Blank input is
  /// ignored so a stale value is never replaced with whitespace.
  static Future<void> save(String username) async {
    final normalized = normalize(username);
    if (normalized.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(preferenceKey, normalized);
    } catch (e) {
      print('Failed to save remembered username: $e');
    }
  }

  static Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(preferenceKey);
    } catch (e) {
      print('Failed to clear remembered username: $e');
    }
  }
}
