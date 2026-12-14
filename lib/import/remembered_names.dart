import 'package:shared_preferences/shared_preferences.dart';

/// Remembers the last username used on each site, in the app's private
/// storage on the device, so it doesn't have to be typed again.
class RememberedNames {
  const RememberedNames._();

  static String _key(String site) => 'import.username.${site.toLowerCase()}';

  /// The username last used on [site], or null.
  static Future<String?> load(String site) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_key(site));
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(String site, String username) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key(site), username);
    } catch (_) {
      // Only a convenience.
    }
  }
}
