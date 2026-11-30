import 'package:shared_preferences/shared_preferences.dart';

/// Non-secret "Remember Username" persistence, kept deliberately separate
/// from `UserDataProvider`'s authentication storage.
///
/// Encrypted password storage and silent login continue to live in
/// `UserDataProvider`; this service only remembers the username string and the
/// user's opt-in flag so login screens can prefill the email field.
class RememberedUsernameService {
  RememberedUsernameService();

  static const String _usernameKey = 'remembered_username';
  static const String _flagKey = 'remember_username_enabled';

  Future<String?> read() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_usernameKey);
  }

  Future<void> write(String username) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_usernameKey, username);
  }

  Future<bool> readOptIn() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_flagKey) ?? false;
  }

  Future<void> writeOptIn(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_flagKey, value);
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_usernameKey);
    await prefs.setBool(_flagKey, false);
  }
}
